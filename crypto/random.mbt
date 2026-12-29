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
/// Fills `length` bytes from the platform entropy source: WASI
/// `random_get` on `wasm`, the OS CSPRNG on `native`, and
/// `crypto.getRandomValues` on JS.
///
/// Raises `InvalidCrypto(msg="platform entropy source unavailable")` when the
/// host cannot supply entropy. There is **no** fallback to a weak PRNG: a
/// silent downgrade would be worse than a hard failure for keys and nonces.
pub fn random_bytes(length : Int32) -> Bytes raise CryptoError {
  guard length >= 0 else {
    raise InvalidCrypto(msg="random length must be non-negative")
  }
  match @env.rand(length) {
    Some(bytes) => bytes
    None => raise InvalidCrypto(msg="platform entropy source unavailable")
  }
}

///|
/// A fresh 12-byte nonce, the size AES-GCM requires.
///
/// Call it once per message: reusing a nonce under the same key breaks GCM
/// confidentiality and authenticity at the same time.
pub fn random_gcm_nonce() -> Bytes raise CryptoError {
  random_bytes(12)
}
