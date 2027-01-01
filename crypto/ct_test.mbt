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
test "ct_select_picks_the_mask_side" {
  let a = b"\x01\x02\x03\x04"
  let b = b"\xff\xfe\xfd\xfc"
  let left = @crypto.ct_select(true, a[:], b[:])
  assert_true(left == a)
  let right = @crypto.ct_select(false, a[:], b[:])
  assert_true(right == b)
}

///|
test "ct_select_requires_equal_lengths" {
  let rejected = try {
    let _ = @crypto.ct_select(true, b"\x00", b"\x00\x00")
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
test "ct_select_matches_plain_branch" {
  // Deterministic LCG so the check reproduces without any seed file.
  let mut state = 0x12345678U
  for round in 0..<64 {
    let length = round % 17
    let left : FixedArray[Byte] = FixedArray::make(length, b'\x00')
    let right : FixedArray[Byte] = FixedArray::make(length, b'\x00')
    for i in 0..<length {
      state = state * 1103515245U + 12345U
      left[i] = (state >> 16).to_byte()
      state = state * 1103515245U + 12345U
      right[i] = (state >> 16).to_byte()
    }
    let cond = round % 3 == 0
    let got = @crypto.ct_select(
      cond,
      left.unsafe_reinterpret_as_bytes()[:],
      right.unsafe_reinterpret_as_bytes()[:],
    )
    let want = if cond {
      left.unsafe_reinterpret_as_bytes()
    } else {
      right.unsafe_reinterpret_as_bytes()
    }
    assert_true(got == want)
  }
}

///|
test "ct_select_returns_a_fresh_buffer" {
  let a = Bytes::make(8, b'\x01')
  let b = Bytes::make(8, b'\x02')
  let selected = @crypto.ct_select(true, a[:], b[:])
  // The result must not alias either input.
  @crypto.zeroize(selected)
  assert_true(@crypto.is_zeroized(selected[:]))
  for i in 0..<8 {
    assert_eq(a[i], b'\x01')
    assert_eq(b[i], b'\x02')
  }
}
