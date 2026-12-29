// Copyright 2025 International Digital Economy Academy
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
/// Output of `aes_gcm_encrypt`: the ciphertext and its 16-byte tag.
pub struct GcmSealed {
  ciphertext : Bytes
  tag : Bytes
}

///|
/// An element of GF(2^128) in GCM's representation, carried as two 64-bit
/// halves (most significant first).
priv struct Gf128 {
  hi : UInt64
  lo : UInt64
}

///|
fn Gf128::zero() -> Gf128 {
  Gf128::{ hi: 0UL, lo: 0UL }
}

///|
fn Gf128::from_block(block : Array[Byte]) -> Gf128 {
  let mut hi = 0UL
  let mut lo = 0UL
  for i in 0..<8 {
    hi = (hi << 8) | block[i].to_uint64()
  }
  for i in 0..<8 {
    lo = (lo << 8) | block[8 + i].to_uint64()
  }
  Gf128::{ hi: hi, lo: lo }
}

///|
fn Gf128::to_block(self : Gf128) -> Array[Byte] {
  let block : Array[Byte] = Array::make(16, b'\x00')
  for i in 0..<8 {
    block[i] = (self.hi >> ((7 - i) * 8)).land(0xFFUL).to_byte()
    block[8 + i] = (self.lo >> ((7 - i) * 8)).land(0xFFUL).to_byte()
  }
  block
}

///|
fn Gf128::xor(self : Gf128, other : Gf128) -> Gf128 {
  Gf128::{ hi: self.hi ^ other.hi, lo: self.lo ^ other.lo }
}

///|
/// Multiplies by x, i.e. shifts right by one bit and applies GCM's reduction
/// polynomial when the dropped bit was set.
fn Gf128::mul_x(self : Gf128) -> Gf128 {
  let dropped = self.lo & 1UL
  let hi = self.hi >> 1
  let lo = (self.lo >> 1) | ((self.hi & 1UL) << 63)
  if dropped == 1UL {
    Gf128::{ hi: hi ^ 0xE100000000000000UL, lo: lo }
  } else {
    Gf128::{ hi: hi, lo: lo }
  }
}

///|
/// Carry-less multiplication in GF(2^128). Bit-serial and data independent:
/// always 128 iterations, one branch per bit on a mask.
fn Gf128::mul(self : Gf128, other : Gf128) -> Gf128 {
  let mut z = Gf128::zero()
  let mut v = other
  let mut mask = 0x8000000000000000UL
  for _ in 0..<64 {
    if (self.hi & mask) != 0UL {
      z = z.xor(v)
    }
    v = v.mul_x()
    mask = mask >> 1
  }
  mask = 0x8000000000000000UL
  for _ in 0..<64 {
    if (self.lo & mask) != 0UL {
      z = z.xor(v)
    }
    v = v.mul_x()
    mask = mask >> 1
  }
  z
}

///|
/// Absorbs `data` into the GHASH accumulator, zero-padding the last block.
fn ghash_absorb(acc : Gf128, h : Gf128, data : BytesView) -> Gf128 {
  let n = data.length()
  let mut y = acc
  let mut off = 0
  while off < n {
    let block : Array[Byte] = Array::make(16, b'\x00')
    let mut i = 0
    while i < 16 && off + i < n {
      block[i] = data[off + i]
      i = i + 1
    }
    y = y.xor(Gf128::from_block(block)).mul(h)
    off = off + 16
  }
  y
}

///|
/// Length of `n` bytes expressed in bits, for GHASH's length block.
fn bit_length(n : Int) -> UInt64 {
  n.to_uint64() << 3
}

///|
/// Turns a 12-byte nonce into the J0 counter block: nonce || 0x00000001.
fn gcm_j0(nonce : BytesView) -> Gf128 {
  let block : Array[Byte] = Array::make(16, b'\x00')
  for i in 0..<12 {
    block[i] = nonce[i]
  }
  block[15] = b'\x01'
  Gf128::from_block(block)
}

///|
/// XORs `data` with the GCM key stream starting at counter value `first`.
fn gcm_ctr_apply(
  schedule : AesSchedule,
  nonce : BytesView,
  first : UInt64,
  data : BytesView,
) -> Bytes raise CryptoError {
  let n = data.length()
  let out : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  let mut ctr = first
  let mut off = 0
  while off < n {
    let state : Array[Byte] = Array::make(16, b'\x00')
    for i in 0..<12 {
      state[i] = nonce[i]
    }
    let c = ctr & 0xFFFFFFFFUL
    state[12] = (c >> 24).land(0xFFUL).to_byte()
    state[13] = (c >> 16).land(0xFFUL).to_byte()
    state[14] = (c >> 8).land(0xFFUL).to_byte()
    state[15] = c.land(0xFFUL).to_byte()
    schedule.encrypt_block_in_place(state)
    let mut i = 0
    while i < 16 && off + i < n {
      out[off + i] = data[off + i] ^ state[i]
      i = i + 1
    }
    ctr = (ctr + 1UL) & 0xFFFFFFFFUL
    off = off + 16
  }
  Bytes::from_array(out)
}

///|
/// Encrypts one block with the AES key: used for H = E_K(0^128) and E_K(J0).
fn gcm_encrypt_block(
  schedule : AesSchedule,
  block : Array[Byte],
) -> Gf128 raise CryptoError {
  schedule.encrypt_block_in_place(block)
  Gf128::from_block(block)
}

///|
/// Computes the GCM tag: GHASH(A || C || len(A) || len(C)) xor E_K(J0).
fn gcm_tag(
  schedule : AesSchedule,
  h : Gf128,
  j0 : Gf128,
  aad : BytesView,
  ciphertext : BytesView,
) -> Bytes raise CryptoError {
  let mut y = ghash_absorb(Gf128::zero(), h, aad)
  y = ghash_absorb(y, h, ciphertext)
  let lens = Gf128::{
    hi: bit_length(aad.length()),
    lo: bit_length(ciphertext.length()),
  }
  y = y.xor(lens).mul(h)
  let e = gcm_encrypt_block(schedule, j0.to_block())
  Bytes::from_array(y.xor(e).to_block())
}

///|
/// Prepares the shared per-key material: the AES schedule and H = E_K(0^128).
fn gcm_setup(key : BytesView) -> (AesSchedule, Gf128) raise CryptoError {
  let schedule = aes_schedule(key)
  let h = gcm_encrypt_block(schedule, Array::make(16, b'\x00'))
  (schedule, h)
}

///|
/// Encrypts with AES-GCM (NIST SP 800-38D, 128-bit tag, 12-byte nonce).
///
/// The `nonce` must be unique for every call with the same `key`: repeating it
/// leaks the XOR of both plaintexts and allows tag forgery.
pub fn aes_gcm_encrypt(
  key : BytesView,
  nonce : BytesView,
  plaintext : BytesView,
  aad : BytesView,
) -> GcmSealed raise CryptoError {
  guard nonce.length() == 12 else {
    raise InvalidCrypto(msg="AES-GCM requires a 12-byte nonce")
  }
  let (schedule, h) = gcm_setup(key)
  let ciphertext = gcm_ctr_apply(schedule, nonce, 2UL, plaintext)
  let tag = gcm_tag(schedule, h, gcm_j0(nonce), aad, ciphertext[:])
  GcmSealed::{ ciphertext: ciphertext, tag: tag }
}

///|
/// Decrypts with AES-GCM and verifies the tag in constant time. Raises
/// `InvalidCrypto(msg="AES-GCM authentication failed")` when the tag does not
/// match; no plaintext is returned in that case.
pub fn aes_gcm_decrypt(
  key : BytesView,
  nonce : BytesView,
  ciphertext : BytesView,
  tag : BytesView,
  aad : BytesView,
) -> Bytes raise CryptoError {
  guard nonce.length() == 12 else {
    raise InvalidCrypto(msg="AES-GCM requires a 12-byte nonce")
  }
  guard tag.length() == 16 else {
    raise InvalidCrypto(msg="AES-GCM tag must be 16 bytes")
  }
  let (schedule, h) = gcm_setup(key)
  let expected = gcm_tag(schedule, h, gcm_j0(nonce), aad, ciphertext)
  guard constant_time_equal(expected[:], tag) else {
    raise InvalidCrypto(msg="AES-GCM authentication failed")
  }
  gcm_ctr_apply(schedule, nonce, 2UL, ciphertext)
}

///|
/// Compares two byte strings without early exit (used for the GCM tag).
fn constant_time_equal(a : BytesView, b : BytesView) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut acc = 0U
  for i in 0..<a.length() {
    acc = acc | (a[i].to_uint() ^ b[i].to_uint())
  }
  acc == 0U
}
