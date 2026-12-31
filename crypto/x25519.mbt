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

//
// X25519 (RFC 7748, the Montgomery ladder over Curve25519) - pure MoonBit, no FFI.
//
// Prime-field arithmetic: an element is 16 16-bit limbs (value = sum of limb[i]*2^(16i)); multiplication is
// a schoolbook product accumulated in Int64 (16 terms of 2^32 stay far below 2^63), then folded with 2^255 = 19 and reduced.
// The common 5x51 limb layout is not used because it needs 128-bit intermediate products and MoonBit only has 64-bit integers today.
// Performance is not the goal of this package (correctness comes first); a full 255-step ladder runs in milliseconds here.

///|
const MASK16 : Int64 = 0xFFFFL

///|
/// Internal representation: 17 limbs, the first 16 carry the value and the 17th absorbs carry overflow.
fn fe_zero() -> Array[Int64] {
  Array::make(17, 0L)
}

///|
fn fe_one() -> Array[Int64] {
  let r = fe_zero()
  r[0] = 1L
  r
}

///|
/// 32 little-endian bytes to limbs. `mask_top` applies to the u coordinate (RFC 7748 requires clearing the top bit).
fn fe_from_bytes(b : BytesView, mask_top : Bool) -> Array[Int64] {
  let r = fe_zero()
  for i in 0..<16 {
    let lo = b[i * 2].to_int().to_int64()
    let hi = b[i * 2 + 1].to_int().to_int64()
    r[i] = lo | (hi << 8)
  }
  if mask_top {
    r[15] = r[15] & 0x7FFFL
  }
  r
}

///|
/// Limbs to 32 little-endian bytes. The value must already be `fe_canonical`.
fn fe_to_bytes(v : Array[Int64]) -> Bytes {
  let out = @buffer.Buffer()
  for i in 0..<16 {
    out.write_byte((v[i] & 0xFFL).to_byte())
    out.write_byte(((v[i] >> 8) & 0xFFL).to_byte())
  }
  out.to_bytes()
}

///|
/// Carry normalisation: each limb is clamped to 16 bits, overflow lands in limb16, then it is folded back with 2^256 = 38.
fn fe_carry(v : Array[Int64]) -> Unit {
  for i in 0..<16 {
    let c = v[i] >> 16
    v[i] = v[i] & MASK16
    v[i + 1] = v[i + 1] + c
  }
  let c = v[16]
  v[16] = 0L
  v[0] = v[0] + 38L * c
}

///|
/// Limb form of p = 2^255 - 19.
fn fe_p() -> Array[Int64] {
  let p = Array::make(16, MASK16)
  p[0] = 0xFFEDL
  p[15] = 0x7FFFL
  p
}

///|
/// v >= p ?
fn fe_ge_p(v : Array[Int64]) -> Bool {
  let p = fe_p()
  let mut i = 15
  while i >= 0 {
    if v[i] > p[i] {
      return true
    }
    if v[i] < p[i] {
      return false
    }
    i = i - 1
  }
  true
}

///|
/// v -= p with borrow; the caller guarantees v >= p.
fn fe_sub_p(v : Array[Int64]) -> Unit {
  let p = fe_p()
  let mut borrow = 0L
  for i in 0..<16 {
    let mut t = v[i] - p[i] - borrow
    if t < 0L {
      t = t + 0x10000L
      borrow = 1L
    } else {
      borrow = 0L
    }
    v[i] = t
  }
}

///|
/// Normalise, fold and reduce; the result is unique and below p.
fn fe_canonical(v : Array[Int64]) -> Unit {
  for _ in 0..<3 {
    fe_carry(v)
  }
  let mut cnt = 0
  while fe_ge_p(v) && cnt < 4 {
    fe_sub_p(v)
    cnt = cnt + 1
  }
}

///|
fn fe_add(a : Array[Int64], b : Array[Int64]) -> Array[Int64] {
  let r = fe_zero()
  for i in 0..<16 {
    r[i] = a[i] + b[i]
  }
  fe_canonical(r)
  r
}

///|
/// a - b mod p (add 2p first so it stays non-negative).
fn fe_sub(a : Array[Int64], b : Array[Int64]) -> Array[Int64] {
  let p = fe_p()
  let r = fe_zero()
  for i in 0..<16 {
    r[i] = a[i] + 2L * p[i] - b[i]
  }
  fe_canonical(r)
  r
}

///|
fn fe_mul(a : Array[Int64], b : Array[Int64]) -> Array[Int64] {
  let acc = Array::make(33, 0L)
  for i in 0..<16 {
    let ai = a[i]
    if ai != 0L {
      for j in 0..<16 {
        acc[i + j] = acc[i + j] + ai * b[j]
      }
    }
  }
  // Folding: 2^256 = 38, so acc[k] (k>=16) moves to position k-16 scaled by 38
  let r = fe_zero()
  for i in 0..<16 {
    r[i] = acc[i]
  }
  for i in 16..<31 {
    r[i - 16] = r[i - 16] + 38L * acc[i]
  }
  fe_canonical(r)
  r
}

///|
fn fe_sq(a : Array[Int64]) -> Array[Int64] {
  fe_mul(a, a)
}

///|
/// Constant-time swap (`swap` is 0 or 1).
fn fe_cswap(a : Array[Int64], b : Array[Int64], swap : Int32) -> Unit {
  let mask = 0L - swap.to_int64()
  for i in 0..<17 {
    let t = mask & (a[i] ^ b[i])
    a[i] = a[i] ^ t
    b[i] = b[i] ^ t
  }
}

///|
/// Inversion as a^(p-2) with a fixed square-and-multiply window, bit by bit, 255 rounds.
fn fe_invert(a : Array[Int64]) -> Array[Int64] {
  // p-2 = 2^255 - 21; instead of hard-coding its bit pattern, walk the exponent bit by bit.
  // e = 2^255 - 21
  let e = Array::make(32, 0)
  // 2^255 - 21 = 0x7FFF...FFEB
  for i in 0..<32 {
    e[i] = 0xFF
  }
  e[0] = 0xEB
  e[31] = 0x7F
  let mut r = fe_one()
  let mut started = false
  let mut i = 255
  while i >= 0 {
    if started {
      r = fe_sq(r)
    }
    let bit = (e[i / 8] >> (i % 8)) & 1
    if bit == 1 {
      if started {
        r = fe_mul(r, a)
      } else {
        r = a.copy()
        started = true
      }
    }
    i = i - 1
  }
  fe_canonical(r)
  r
}

///|
/// X25519(scalar, u): the Montgomery ladder of RFC 7748 Section 5.
pub fn x25519(scalar : BytesView, u : BytesView) -> Bytes {
  guard scalar.length() == 32 && u.length() == 32 else {
    return Bytes::make(0, b'\x00')
  }
  let k = FixedArray::make(32, b'\x00')
  for i in 0..<32 {
    k[i] = scalar[i]
  }
  k[0] = (k[0].to_int() & 248).to_byte()
  k[31] = ((k[31].to_int() & 127) | 64).to_byte()
  let x1 = fe_from_bytes(u, true)
  let mut x2 = fe_one()
  let mut z2 = fe_zero()
  let mut x3 = x1.copy()
  let mut z3 = fe_one()
  let mut swap = 0
  let mut t = 254
  while t >= 0 {
    let kt = (k[t / 8].to_int() >> (t % 8)) & 1
    if (swap ^ kt) == 1 {
      fe_cswap(x2, x3, 1)
      fe_cswap(z2, z3, 1)
    }
    swap = kt
    let a = fe_add(x2, z2)
    let aa = fe_sq(a)
    let b = fe_sub(x2, z2)
    let bb = fe_sq(b)
    let e = fe_sub(aa, bb)
    let c = fe_add(x3, z3)
    let d = fe_sub(x3, z3)
    let da = fe_mul(d, a)
    let cb = fe_mul(c, b)
    x3 = fe_sq(fe_add(da, cb))
    z3 = fe_mul(x1, fe_sq(fe_sub(da, cb)))
    x2 = fe_mul(aa, bb)
    let a24e = fe_mul(fe_from_small(121665L), e)
    z2 = fe_mul(e, fe_add(aa, a24e))
    t = t - 1
  }
  if swap == 1 {
    fe_cswap(x2, x3, 1)
    fe_cswap(z2, z3, 1)
  }
  let inv = fe_invert(z2)
  let out = fe_mul(x2, inv)
  fe_canonical(out)
  fe_to_bytes(out)
}

///|
fn fe_from_small(x : Int64) -> Array[Int64] {
  let r = fe_zero()
  r[0] = x
  fe_canonical(r)
  r
}

///|
/// X25519 against the base point (`u = 9`), i.e. public-key derivation.
pub fn x25519_base(scalar : BytesView) -> Bytes {
  let u = FixedArray::make(32, b'\x00')
  u[0] = b'\x09'
  x25519(scalar, Bytes::from_array(u)[:])
}

///|
/// X25519 for key agreement, with the RFC 7748 Section 6.1 guard applied.
///
/// The ladder itself is a total function: for a public key of small order (or the
/// neutral element) it returns 32 zero bytes, and every scalar maps there. A
/// zero shared secret is not a weak secret, it is *no* secret — an attacker who
/// sends a small-order `u` knows the result before the handshake starts. RFC 7748
/// Section 6.1 therefore requires the caller to reject the all-zero output, and
/// this function is that rejection so callers cannot forget it.
///
/// Use `x25519` directly only for test vectors or when the input is trusted.
pub fn x25519_shared(
  scalar : BytesView,
  u : BytesView,
) -> Bytes raise CryptoError {
  guard scalar.length() == 32 && u.length() == 32 else {
    raise InvalidCrypto(
      msg="X25519 needs a 32-byte scalar and a 32-byte public key",
    )
  }
  let ss = x25519(scalar, u)
  guard !is_all_zero(ss[:]) else {
    raise InvalidCrypto(
      msg="X25519 shared secret is all zero (small-order public key)",
    )
  }
  ss
}

///|
fn is_all_zero(b : BytesView) -> Bool {
  let mut acc = 0
  for i in 0..<b.length() {
    acc = acc | b[i].to_int()
  }
  acc == 0
}
