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
/// Returns `a` when `cond` is true and `b` otherwise, by masking instead of
/// branching on `a` or `b`.
///
/// Both inputs must have the same length; the result is a fresh buffer, so the
/// two candidates are never aliased by the output. `cond` itself is a public
/// bit (typically a rejected/valid verdict), so branching on it is fine.
pub fn ct_select(
  cond : Bool,
  a : BytesView,
  b : BytesView,
) -> Bytes raise CryptoError {
  guard a.length() == b.length() else {
    raise InvalidCrypto(msg="ct_select requires equally long inputs")
  }
  let mask = if cond { 0xFFU } else { 0x00U }
  let inv_mask = 0xFFU ^ mask
  let length = a.length()
  let out : FixedArray[Byte] = FixedArray::make(length, b'\x00')
  for i in 0..<length {
    let x = a[i].to_uint()
    let y = b[i].to_uint()
    out[i] = ((x & mask) | (y & inv_mask)).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}
