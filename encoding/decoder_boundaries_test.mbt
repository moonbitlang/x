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
test "UTF8 accepts valid scalars and rejects surrogates and overlong forms" {
  for
    (bytes, expected) in [
      (b"\xe0\xa0\x80", "\u{800}"),
      (b"\xed\x9f\xbf", "\u{d7ff}"),
      (b"\xf1\x80\x80\x80", "\u{40000}"),
    ] {
    assert_eq(@encoding.decoder(UTF8).decode(bytes), expected)
  }
  for bytes in [b"\xed\xa0\x80", b"\xf0\x8f\xbf\xbf"] {
    let err = @test.expect_error(() => @encoding.decoder(UTF8).decode(bytes))
    assert_true(err is @encoding.MalformedError(_))
  }
}

///|
test "UTF8 validates the scalar range starting with F4" {
  assert_eq(@encoding.decoder(UTF8).decode(b"\xf4\x80\x80\x80"), "\u{100000}")
  assert_eq(@encoding.decoder(UTF8).decode(b"\xf4\x8f\xbf\xbf"), "\u{10ffff}")
  for bytes in [b"\xf4A\x80\x80", b"\xf4\x90\x80\x80"] {
    let err = @test.expect_error(() => @encoding.decoder(UTF8).decode(bytes))
    assert_true(err is @encoding.MalformedError(_))
  }
}

///|
test "UTF8 rejects an invalid byte at each continuation position" {
  for
    bytes in [
      b"\xe1A\x80", b"\xe1\x80A", b"\xf1A\x80\x80", b"\xf1\x80A\x80", b"\xf1\x80\x80A",
    ] {
    let err = @test.expect_error(() => @encoding.decoder(UTF8).decode(bytes))
    assert_true(err is @encoding.MalformedError(_))
  }
}

///|
test "UTF8 distinguishes incomplete input from a malformed byte in a stream" {
  let err = @test.expect_error(() => {
    @encoding.decoder(UTF8).decode(b"A\xe2\x82")
  })
  assert_true(err is @encoding.TruncatedError(_))
  let decoder = @encoding.decoder(UTF8)
  let malformed = @test.expect_error(() => decoder.consume(b"\x80B"))
  assert_true(malformed is @encoding.MalformedError(_))
  // The next chunk must not discard bytes following the error.
  assert_eq(decoder.consume(b"C"), "BC")
  // Finalization also drains unconsumed bytes without a new chunk.
  let err = @test.expect_error(() => decoder.consume(b"\xffD"))
  assert_true(err is @encoding.MalformedError(_))
  assert_eq(decoder.finish(), "D")
  assert_eq(decoder.finish(), "")
  let out = StringBuilder()
  let err = @test.expect_error(() => {
    @encoding.decoder(UTF8).decode_to(b"\xff", out, stream=true)
  })
  assert_true(err is @encoding.MalformedError(_))
}

///|
test "UTF8 finalization reports a pending sequence exactly once" {
  let strict = @encoding.decoder(UTF8)
  assert_eq(strict.consume(b"A\xe2\x82"), "A")
  let err = @test.expect_error(() => strict.finish())
  assert_true(
    err is @encoding.MalformedError(_) || err is @encoding.TruncatedError(_),
  )
  assert_eq(strict.finish(), "")
  let lossy = @encoding.decoder(UTF8)
  assert_eq(lossy.lossy_consume(b"A\xe2\x82"), "A")
  assert_eq(lossy.lossy_finish(), "\u{fffd}")
  assert_eq(lossy.lossy_finish(), "")
  assert_eq(@encoding.decoder(UTF8).decode_lossy(b"A\xe2\x82"), "A\u{fffd}")
}

///|
test "lossy decoding to a builder carries partial characters between chunks" {
  let out = StringBuilder()
  let decoder = @encoding.decoder(UTF8)
  decoder.decode_lossy_to(b"A\xf0\x9f", out, stream=true)
  assert_eq(out.to_string(), "A")
  decoder.decode_lossy_to(b"\x98\x80B\xe2", out)
  assert_eq(out.to_string(), "A\u{1f600}B\u{fffd}")
}

///|
test "UTF16 preserves the original byte order of a truncated surrogate pair" {
  for
    (encoding, bytes) in [
      (@encoding.UTF16LE, b"\x3d\xd8\x00"),
      (UTF16BE, b"\xd8\x3d\xde"),
    ] {
    let decoder = @encoding.decoder(encoding)
    assert_eq(decoder.consume(bytes), "")
    let err = @test.expect_error(() => decoder.finish())
    guard err is @encoding.MalformedError(invalid) else {
      fail("expected malformed UTF16")
    }
    assert_eq(invalid, bytes)
    assert_eq(@encoding.decoder(encoding).decode_lossy(bytes), "\u{fffd}")
  }
}

///|
test "UTF16 replaces isolated surrogates without consuming the following scalar" {
  for
    (encoding, bytes) in [
      (@encoding.UTF16LE, b"\x00\xdc\x00\xd8A\x00"),
      (UTF16BE, b"\xdc\x00\xd8\x00\x00A"),
    ] {
    assert_eq(
      @encoding.decoder(encoding).decode_lossy(bytes),
      "\u{fffd}\u{fffd}A",
    )
  }
}

///|
test "UTF16 decodes a surrogate pair across every byte boundary" {
  for
    (encoding, bytes) in [
      (@encoding.UTF16LE, b"\x3d\xd8\x00\xde"),
      (UTF16BE, b"\xd8\x3d\xde\x00"),
    ] {
    for split in 1..<4 {
      let decoder = @encoding.decoder(encoding)
      assert_eq(decoder.consume(bytes[:split]), "")
      assert_eq(decoder.decode(bytes[split:]), "\u{1f600}")
    }
    let out = StringBuilder()
    let decoder = @encoding.decoder(encoding)
    decoder.decode_lossy_to(bytes[:1], out, stream=true)
    assert_eq(out.to_string(), "")
    decoder.decode_lossy_to(b"", out)
    assert_eq(out.to_string(), "\u{fffd}")
  }
}

///|
test "an incomplete UTF16 code unit is not padded into a scalar" {
  for encoding in [@encoding.UTF16BE, UTF16LE] {
    let decoder = @encoding.decoder(encoding)
    let out = StringBuilder()
    decoder.decode_to(b"\x00", out, stream=true)
    let err = @test.expect_error(() => decoder.decode_to(b"", out))
    guard err is @encoding.MalformedError(bytes) else {
      fail("expected malformed UTF16")
    }
    assert_eq(bytes, b"\x00")
    assert_eq(out.to_string(), "")
    assert_eq(@encoding.decoder(encoding).decode_lossy(b"\x00"), "\u{fffd}")
  }
}

///|
test "streaming UTF16BE immediately rejects a complete isolated low surrogate" {
  let decoder = @encoding.decoder(UTF16BE)
  let err = @test.expect_error(() => decoder.consume(b"\x00A\xdc\x00"))
  guard err is @encoding.MalformedError(bytes) else {
    fail("expected malformed UTF16BE")
  }
  assert_eq(bytes, b"\xdc\x00")
}

///|
test "strict streaming reports malformed UTF8 split between chunks" {
  // E0 80 80 is an overlong encoding of U+0000.
  let decoder = @encoding.decoder(UTF8)
  assert_eq(decoder.consume(b"\xe0"), "")
  let err = @test.expect_error(() => decoder.consume(b"\x80\x80"))
  assert_true(err is @encoding.MalformedError(_))
}

///|
test "lossy streaming replaces a split malformed UTF8 sequence exactly once" {
  let decoder = @encoding.decoder(UTF8)
  let text = decoder.lossy_consume(b"A\xe0") +
    decoder.lossy_consume(b"\x80\x80B") +
    decoder.lossy_finish()
  assert_eq(text, "A\u{fffd}B")
}

///|
test "strict decoding to a builder reports malformed input after a split scalar" {
  let decoder = @encoding.decoder(UTF8)
  let out = StringBuilder()
  decoder.decode_to(b"\xe2\x82", out, stream=true)
  let err = @test.expect_error(() => {
    decoder.decode_to(b"\xac\xffB", out, stream=true)
  })
  assert_true(err is @encoding.MalformedError(_))
  assert_eq(out.to_string(), "\u{20ac}")
}

///|
test "lossy decoding to a builder replaces malformed input after a split scalar" {
  let decoder = @encoding.decoder(UTF8)
  let out = StringBuilder()
  decoder.decode_lossy_to(b"\xe2\x82", out, stream=true)
  decoder.decode_lossy_to(b"\xac\xffB", out, stream=true)
  decoder.decode_lossy_to(b"", out)
  assert_eq(out.to_string(), "\u{20ac}\u{fffd}B")
}

///|
test "empty streaming chunks preserve a partial character until more bytes arrive" {
  let strict = @encoding.decoder(UTF8)
  let lossy = @encoding.decoder(UTF8)
  let out = StringBuilder()
  let replacement = StringBuilder()
  for part in [b"\xe2", b"", b"\x82", b""] {
    assert_eq(strict.consume(part), "")
    assert_eq(lossy.lossy_consume(part), "")
  }
  strict.decode_to(b"", out, stream=true)
  lossy.decode_lossy_to(b"", replacement, stream=true)
  strict.decode_to(b"\xac", out)
  lossy.decode_lossy_to(b"\xac", replacement)
  assert_eq(out.to_string(), "\u{20ac}")
  assert_eq(replacement.to_string(), "\u{20ac}")
}

///|
test "streaming UTF16 rejects isolated low surrogates split between bytes" {
  for
    (encoding, bytes) in [
      (@encoding.UTF16LE, b"\x00\xdc"),
      (UTF16BE, b"\xdc\x00"),
    ] {
    let strict = @encoding.decoder(encoding)
    assert_eq(strict.consume(bytes[:1]), "")
    let err = @test.expect_error(() => strict.consume(bytes[1:]))
    guard err is @encoding.MalformedError(invalid) else {
      fail("expected malformed UTF16")
    }
    assert_eq(invalid, bytes)
    let lossy = @encoding.decoder(encoding)
    assert_eq(lossy.lossy_consume(bytes[:1]), "")
    assert_eq(lossy.lossy_consume(bytes[1:]), "\u{fffd}")
    assert_eq(lossy.lossy_finish(), "")
  }
}
