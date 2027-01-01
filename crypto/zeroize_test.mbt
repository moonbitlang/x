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
test "zeroize_clears_buffer_in_place" {
  let secret = Bytes::make(32, b'\xaa')
  let view_taken_before = secret[:]
  @crypto.zeroize(secret)
  assert_true(@crypto.is_zeroized(secret[:]))
  // The zeroing writes through the buffer, so a view taken earlier sees it too.
  assert_true(@crypto.is_zeroized(view_taken_before))
  for i in 0..<32 {
    assert_eq(secret[i], b'\x00')
  }
}

///|
test "zeroize_handles_empty_buffer" {
  let empty = Bytes::make(0, b'\x00')
  @crypto.zeroize(empty)
  assert_true(@crypto.is_zeroized(empty[:]))
}

///|
test "is_zeroized_detects_any_non_zero_byte" {
  let all_zero = Bytes::make(64, b'\x00')
  assert_true(@crypto.is_zeroized(all_zero[:]))
  for pos in [0, 1, 31, 62, 63] {
    let probe : FixedArray[Byte] = FixedArray::make(64, b'\x00')
    probe[pos] = b'\x01'
    assert_false(@crypto.is_zeroized(probe.unsafe_reinterpret_as_bytes()[:]))
    probe[pos] = b'\x80'
    assert_false(@crypto.is_zeroized(probe.unsafe_reinterpret_as_bytes()[:]))
  }
}

///|
test "zeroize_key_material_after_encryption" {
  let key = Bytes::make(32, b'\x01')
  let _ = @crypto.aes_gcm_encrypt(
    key[:],
    b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00",
    b"payload",
    b"aad",
  )
  assert_false(@crypto.is_zeroized(key[:]))
  @crypto.zeroize(key)
  assert_true(@crypto.is_zeroized(key[:]))
}

///|
test "zeroize_is_idempotent" {
  let buffer = Bytes::make(16, b'\xff')
  @crypto.zeroize(buffer)
  @crypto.zeroize(buffer)
  assert_true(@crypto.is_zeroized(buffer[:]))
}

///|
test "zeroize_does_not_touch_sibling_buffers" {
  // Two independent allocations must not share storage, otherwise zeroing one
  // would silently destroy the other.
  let first = Bytes::make(8, b'\x11')
  let second = Bytes::make(8, b'\x22')
  @crypto.zeroize(first)
  assert_true(@crypto.is_zeroized(first[:]))
  assert_false(@crypto.is_zeroized(second[:]))
  for i in 0..<8 {
    assert_eq(second[i], b'\x22')
  }
}
