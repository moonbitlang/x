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

// Vectors generated from the specification test vectors by an independent Python reference implementation; do not edit by hand.
// 期望值来自 Python 参考实现（hashlib / cryptography），见向量文件的 meta。

///|
test "hybrid_combine_case0" {
  let pq : Bytes = b"\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11" +
    b"\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11"
  let cl : Bytes = b"\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22" +
    b"\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22"
  let label : Bytes = b"\x6d\x6f\x6f\x6e\x73\x65\x61\x6c\x2d\x76\x31\x7c\x7c\x30\x78\x30" +
    b"\x34\x7c\x7c\x68\x79\x62\x72\x69\x64"
  let k = @crypto.hybrid_kem_combine(pq[:], cl[:], label[:]) catch {
    _ => Bytes::make(0, b'\x00')
  }
  assert_true(
    @crypto.bytes_to_hex_string(k[:]) ==
    "c9cb2e53580b01adb9c984df8fa06b06453b826f1196ca5cc34d7896d625b0b3",
  )
}

///|
test "hybrid_combine_case1" {
  let pq : Bytes = b"\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11" +
    b"\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11"
  let cl : Bytes = b"\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22" +
    b"\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22"
  let label : Bytes = b"\x6d\x6f\x6f\x6e\x73\x65\x61\x6c\x2d\x76\x31\x7c\x7c\x30\x78\x30" +
    b"\x34"
  let k = @crypto.hybrid_kem_combine(pq[:], cl[:], label[:]) catch {
    _ => Bytes::make(0, b'\x00')
  }
  assert_true(
    @crypto.bytes_to_hex_string(k[:]) ==
    "3ecdcf97d9be76b836dc9f414b77420359b70b5ae1ab38eb0e83426e7548ab85",
  )
}

///|
test "hybrid_combine_case2" {
  let pq : Bytes = b"\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11" +
    b"\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11\x11"
  let cl : Bytes = b"\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22" +
    b"\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22\x22"
  let label : Bytes = b""
  let k = @crypto.hybrid_kem_combine(pq[:], cl[:], label[:]) catch {
    _ => Bytes::make(0, b'\x00')
  }
  assert_true(
    @crypto.bytes_to_hex_string(k[:]) ==
    "195ac55c85e0302389db17a16363c0e5a26254adca85b15b76ace642e6f27651",
  )
}
