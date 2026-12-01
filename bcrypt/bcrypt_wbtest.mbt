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
test "bcrypt base64 round trip" {
  let salt = b"\x71\xD7\x9F\x82\x18\xA3\x92\x59\xA7\xA2\x9A\xAB\xB2\xDB\xAF\xC3"
  let encoded = bcrypt_base64_encode(salt.exact_view(), 16)
  assert_eq(encoded, "abcdefghijklmnopqrstuu")
  assert_eq(bcrypt_base64_decode(encoded, 16), salt)
  assert_eq(
    bcrypt_base64_decode("......................", 16),
    Bytes::make(16, (0).to_byte()),
  )
}

///|
test "stream_to_word wraps input" {
  let (word, offset) = stream_to_word(b"abc".exact_view(), 0)
  assert_eq(word, 0x61626361U)
  assert_eq(offset, 1)
}

///|
test "error display" {
  inspect(InvalidCost(3), content="InvalidCost(3)")
  inspect(InvalidSaltLength(5), content="InvalidSaltLength(5)")
  inspect(InvalidHashFormat, content="InvalidHashFormat")
  inspect(UnsupportedVersion("2a"), content="UnsupportedVersion(2a)")
  inspect(InvalidBase64, content="InvalidBase64")
}
