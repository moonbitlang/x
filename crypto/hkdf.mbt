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
/// HKDF-Extract (RFC 5869 §2.2): PRK = HMAC(salt, IKM).
///
/// An empty `salt` is allowed and means "salt of HashLen zero bytes", exactly
/// as the RFC specifies.
pub fn[T : CryptoHasher] hkdf_extract(
  hash : T,
  salt : BytesView,
  ikm : BytesView,
) -> Bytes {
  Bytes::from_array(hmac(hash, salt, ikm))
}

///|
/// HKDF-Expand (RFC 5869 §2.3): fills `length` bytes from `prk` and `info`.
///
/// Raises `InvalidCrypto` when `length` exceeds 255 * HashLen, the bound that
/// keeps the 1-byte block counter from wrapping.
pub fn[T : CryptoHasher] hkdf_expand(
  hash : T,
  prk : BytesView,
  info : BytesView,
  length : Int32,
) -> Bytes raise CryptoError {
  let hash_len = hash.size().to_int()
  guard length >= 0 else {
    raise InvalidCrypto(msg="HKDF length must be non-negative")
  }
  guard length <= 255 * hash_len else {
    raise InvalidCrypto(msg="HKDF length exceeds 255 * HashLen")
  }
  let out = @buffer.Buffer()
  let mut prev : Bytes = b""
  let mut produced = 0
  let mut counter = 1
  while produced < length {
    let block = @buffer.Buffer()
    block.write_bytesview(prev[:])
    block.write_bytesview(info)
    block.write_byte(counter.to_uint64().to_byte())
    let mac = hmac(hash, prk, block.to_bytes()[:])
    prev = Bytes::from_array(mac)
    out.write_bytesview(prev[:])
    produced = produced + hash_len
    counter = counter + 1
  }
  let full = out.to_bytes()
  let trimmed : FixedArray[Byte] = FixedArray::make(length, b'\x00')
  let mut i = 0
  while i < length {
    trimmed[i] = full[i]
    i = i + 1
  }
  Bytes::from_array(trimmed)
}

///|
/// One-shot HKDF (extract then expand) for the common "derive `length` bytes
/// from an input keying material" case.
pub fn[T : CryptoHasher] hkdf(
  hash : T,
  ikm : BytesView,
  salt : BytesView,
  info : BytesView,
  length : Int32,
) -> Bytes raise CryptoError {
  let prk = hkdf_extract(hash, salt, ikm)
  hkdf_expand(hash, prk[:], info, length)
}
