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
test "zeroize_literal_backed_buffer_does_not_corrupt_siblings" {
  let probe = b"\x11\x22\x33\x44"
  let sibling = b"\x11\x22\x33\x44"
  assert_true(probe == sibling)
  @crypto.zeroize(probe)
  assert_true(@crypto.is_zeroized(probe[:]))
  // A second, equal literal must still read back unchanged: literals are
  // allocated per expression, not shared from a mutable constant pool.
  assert_true(sibling == b"\x11\x22\x33\x44")
}
