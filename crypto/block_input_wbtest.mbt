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
test "word readers respect an input block's byte offset and endianness" {
  let bytes = FixedArray::makei(256, i => i.to_byte())
  let words = FixedArray::make(16, 0U)
  parse_be_u32x16_into(bytes, 128, words)
  assert_eq(words[0], 0x80818283U)
  assert_eq(words[15], 0xbcbdbebfU)
  parse_le_u32x16_into(bytes, 128, words)
  assert_eq(words[0], 0x83828180U)
  assert_eq(words[15], 0xbfbebdbcU)
  let wide = FixedArray::make(16, 0UL)
  parse_be_u64x16_into(bytes, 128, wide)
  assert_eq(wide[0], 0x8081828384858687UL)
  assert_eq(wide[15], 0xf8f9fafbfcfdfeffUL)
}

///|
test "SHA512 iterator counts one full block across a bit length carry" {
  let ctx = SHA512::new()
  ctx.len_low = 0xfffffffffffffc00UL
  ctx.update_from_iter(Bytes::make(127, b'\x00').iter())
  assert_eq(ctx.len_high, 0UL)
  assert_eq(ctx.len_low, 0xfffffffffffffc00UL)
  ctx.update_from_iter(b"\x00".iter())
  assert_eq(ctx.len_high, 1UL)
  assert_eq(ctx.len_low, 0UL)
}
