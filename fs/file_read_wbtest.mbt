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
#cfg(any(target="native", target="wasm", target="js"))
test "read_all handles stale hints short reads and streaming fallback" {
  for len in [0, 1, 4095, 4096, 4097, 65536, 65537] {
    let input = Bytes::makei(len, i => (i % 251).to_byte())
    for hint in [-1, 0, 1, 4096, len, len + 17] {
      let mut position = 0
      let output = read_all_with_hint(
        (buffer, offset) => {
          let n = Int32::min(
            997,
            Int32::min(buffer.length() - offset, len - position),
          )
          for i in 0..<n {
            buffer[offset + i] = input[position + i]
          }
          position += n
          n
        },
        if hint > 0 {
          Some(hint)
        } else {
          None
        },
      )
      assert_eq(output, input)
      assert_eq(position, len)
    }
  }
}

///|
#cfg(any(target="native", target="wasm", target="js"))
test "read_all probes EOF after the size hint" {
  let requests = []
  let input = b"cdef"
  let mut position = 0
  let output = read_all_with_hint(
    (buffer, offset) => {
      requests.push(buffer.length() - offset)
      let n = Int32::min(buffer.length() - offset, input.length() - position)
      for i in 0..<n {
        buffer[offset + i] = input[position + i]
      }
      position += n
      n
    },
    Some(4),
  )
  assert_eq(output, input)
  debug_inspect(requests, content="[4, 1]")
}

///|
#cfg(any(target="native", target="wasm", target="js"))
test "read_all stops immediately at EOF even with a positive size hint" {
  let mut calls = 0
  let result = read_all_with_hint(
    (_, _) => {
      calls += 1
      0
    },
    Some(17),
  )
  assert_eq(result, b"")
  assert_eq(calls, 1)
}

///|
#cfg(any(target="native", target="wasm", target="js"))
test "a byte range must fit in the remaining buffer" {
  check_range(8, 8, 0)
  check_range(8, 3, 5)
  for (offset, len) in [(3, 6), (8, 1), (1, 2147483647)] {
    try check_range(8, offset, len) catch {
      Failure::Failure(message) => assert_eq(message, "invalid buffer range")
      err => raise err
    } noraise {
      _ => fail("accepted an out-of-bounds range")
    }
  }
}

///|
#cfg(any(target="native", target="wasm", target="js"))
test "read_all reuses the same chunk across short reads" {
  for hint in [None, Some(1)] {
    let requests = []
    let mut position = 0
    let result = read_all_with_hint(
      (buffer, offset) => {
        requests.push((buffer.length(), offset))
        if position == 4 {
          return 0
        }
        buffer[offset] = position.to_byte()
        position += 1
        1
      },
      hint,
    )
    assert_eq(result, b"\x00\x01\x02\x03")
    if hint is Some(_) {
      let chunk = GROWING_FILE_CHUNK_SIZE
      assert_eq(requests, [(1, 0), (1, 0), (chunk, 0), (chunk, 1), (chunk, 2)])
    } else {
      let chunk = STREAM_CHUNK_SIZE
      assert_eq(requests, [
        (chunk, 0),
        (chunk, 1),
        (chunk, 2),
        (chunk, 3),
        (chunk, 4),
      ])
    }
  }
}

///|
#cfg(all(target="native", not(platform="windows")))
test "closing an invalid descriptor propagates the OS error" {
  // -1 cannot name an open POSIX file descriptor.
  guard FileHandle(-1L).close() is Some(error) else {
    fail("missing close error")
  }
  guard error is @os_error.OsError(_, raw_code=code, context~) else {
    raise error
  }
  assert_true(code != 0)
  assert_eq(context, "close")
}

///|
#cfg(all(target="native", not(platform="windows")))
test "empty reads and writes validate access without invoking the OS" {
  // The invalid descriptor makes an accidental OS request observable.
  let file : File = {
    handle: Some(FileHandle(-1L)),
    mode: ReadWrite,
    append: false,
    read_position: 3,
    write_position: 5,
  }
  let bytes : FixedArray[Byte] = [0xaa]
  assert_eq(file.read_into(bytes.mut_view(start=1)), 0)
  assert_eq(file.write_once(b"a", offset=1, len=0), 0)
  assert_eq(file.read_position, 3L)
  assert_eq(file.write_position, 5L)
  assert_eq(bytes[0], b'\xaa')
}
