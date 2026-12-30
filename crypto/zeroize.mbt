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
/// Reinterprets a `Bytes` as the mutable array behind it, without copying.
///
/// `Bytes` is immutable at the type level but is backed by a `FixedArray[Byte]`,
/// and the core library only ships the array-to-bytes direction of that cast.
/// `Bytes` values in this package are always freshly built buffers handed to the
/// caller, never views over a literal or another buffer, so writing through this
/// alias only touches the caller's own allocation.
fn bytes_as_mutable(bytes : Bytes) -> FixedArray[Byte] = "%identity"

///|
/// Overwrites every byte of `target` with zero, in place.
///
/// Use this on key material, shared secrets and plaintext buffers once they are
/// no longer needed. The write goes through the buffer itself, so any alias of
/// the same allocation observes the zeros as well, and nothing is copied.
///
/// This is a best-effort primitive: MoonBit offers no volatile store, so an
/// optimiser is free to drop a zeroing pass whose result is never read again.
/// Treat it as defense in depth, not as a guarantee.
///
/// The buffer must be one the caller owns. Do **not** pass a byte literal:
/// literals are not caller-owned memory, and on the native backend they live in
/// read-only data, where the store faults instead of zeroing anything. Build the
/// buffer you intend to wipe (`Bytes::make`, a decoded hex string, a decrypted
/// plaintext) rather than handing over a constant.
pub fn zeroize(target : Bytes) -> Unit {
  let raw = bytes_as_mutable(target)
  let length = target.length()
  for i in 0..<length {
    raw[i] = b'\x00'
  }
}

///|
/// Returns whether every byte of `target` is zero. The scan never exits early,
/// so it does not leak the position of the first non-zero byte.
pub fn is_zeroized(target : BytesView) -> Bool {
  let mut acc = 0U
  for i in 0..<target.length() {
    acc = acc | target[i].to_uint()
  }
  acc == 0U
}
