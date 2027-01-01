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
// Entropy is available on native (OS CSPRNG), wasm (WASI random_get) and js
// (crypto.getRandomValues). The wasm-gc backend has no host entropy call at
// all, so there the contract under test is "fail closed", not "produce bytes".

///|
#cfg(not(target="wasm-gc"))
test "random_bytes_length" {
  assert_true(@crypto.random_bytes(0).length() == 0)
  assert_true(@crypto.random_bytes(1).length() == 1)
  assert_true(@crypto.random_bytes(32).length() == 32)
  assert_true(@crypto.random_bytes(4096).length() == 4096)
}

///|
#cfg(not(target="wasm-gc"))
test "random_bytes_differ_between_calls" {
  // Two 32-byte draws colliding would need 2^-256 luck; if this ever fails,
  // the source is not drawing fresh entropy.
  let a = @crypto.random_bytes(32)
  let b = @crypto.random_bytes(32)
  assert_true(
    @crypto.bytes_to_hex_string(a[:]) != @crypto.bytes_to_hex_string(b[:]),
  )
}

///|
#cfg(not(target="wasm-gc"))
test "random_bytes_not_all_zero" {
  let a = @crypto.random_bytes(32)
  let mut acc = 0
  for i in 0..<a.length() {
    acc = acc | a[i].to_int()
  }
  assert_true(acc != 0)
}

///|
#cfg(not(target="wasm-gc"))
test "random_bytes_spread_across_bytes" {
  // A source stuck on one value would leave some of these bytes constant;
  // 512 draws make that visible without pretending to be a statistical test.
  let seen = Array::make(256, false)
  let mut distinct = 0
  for _ in 0..<512 {
    let b = @crypto.random_bytes(1)
    let v = b[0].to_int()
    if !seen[v] {
      seen[v] = true
      distinct = distinct + 1
    }
  }
  assert_true(distinct > 128)
}

///|
test "random_bytes_rejects_negative_length" {
  let rejected = try {
    let _ = @crypto.random_bytes(-1)
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
#cfg(not(target="wasm-gc"))
test "random_gcm_nonce_fits_gcm" {
  let key = b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f"
  let nonce = @crypto.random_gcm_nonce()
  assert_true(nonce.length() == 12)
  let enc = @crypto.aes_gcm_encrypt(key, nonce, b"moonseal", b"header")
  let pt = @crypto.aes_gcm_decrypt(
    key,
    nonce,
    enc.ciphertext,
    enc.tag,
    b"header",
  )
  assert_true(
    @crypto.bytes_to_hex_string(pt[:]) ==
    @crypto.bytes_to_hex_string(b"moonseal"[:]),
  )
}

///|
#cfg(not(target="wasm-gc"))
test "random_gcm_nonce_is_fresh" {
  let a = @crypto.random_gcm_nonce()
  let b = @crypto.random_gcm_nonce()
  assert_true(
    @crypto.bytes_to_hex_string(a[:]) != @crypto.bytes_to_hex_string(b[:]),
  )
}

///|
#cfg(target="wasm-gc")
test "random_bytes_fails_closed_without_entropy" {
  // No host entropy call on this backend: the function must raise rather than
  // return bytes from a weak generator.
  let a = try {
    let _ = @crypto.random_bytes(32)
    false
  } catch {
    _ => true
  }
  let b = try {
    let _ = @crypto.random_gcm_nonce()
    false
  } catch {
    _ => true
  }
  assert_true(a && b)
}
