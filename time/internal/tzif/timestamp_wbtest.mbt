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
test "short TZif timestamps report the start of the field relative to the file" {
  let input = b"prefixTZif\x00\x00\x00\x00\x00\x00\x00"
  let origin = input[6:].start_offset()
  for width in [4, 8] {
    try read_time(input[10:10 + width - 1], width, origin) catch {
      ParseError(offset, _) => assert_eq(offset, 4)
    } noraise {
      _ => fail("expected a truncated timestamp")
    }
  }
}
