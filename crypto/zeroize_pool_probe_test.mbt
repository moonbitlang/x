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
/// Two buffers this code owns, holding equal bytes, must be independent
/// allocations: zeroing one leaves the other intact.
///
/// Deliberately *not* covered here: zeroing a byte literal (`b"\x11\x22"`).
/// A literal is not caller-owned memory — on the native backend it lives in
/// read-only data, so writing through it faults. That is exactly why `zeroize`
/// documents that it takes a buffer the caller owns.
test "zeroize_equal_content_buffers_stay_independent" {
  let probe = Bytes::make(4, b'\x11')
  let sibling = Bytes::make(4, b'\x11')
  assert_true(probe == sibling)
  @crypto.zeroize(probe)
  assert_true(@crypto.is_zeroized(probe[:]))
  assert_false(@crypto.is_zeroized(sibling[:]))
  assert_true(sibling == b"\x11\x11\x11\x11")
}
