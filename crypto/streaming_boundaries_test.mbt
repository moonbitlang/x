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
test "a complete 64-byte block can be finalized without more input" {
  // OpenSSL digests of bytes 0..63.
  let block = Bytes::makei(64, i => i.to_byte())
  assert_eq(
    @crypto.bytes_to_hex_string(@crypto.md4(block)),
    "2de6578f0e7898fa17acd84b79685d3a",
  )
  assert_eq(
    @crypto.bytes_to_hex_string(@crypto.ripemd160(block)),
    "2581f5e9f957b44b0fa24d31996de47409dd1e0f",
  )
}

///|
// OpenSSL digests of bytes 0..119. Padding requires a second block for
// both 64-byte and 128-byte hash functions at this length.
test "hash padding across a block boundary matches OpenSSL" {
  let input = Bytes::makei(120, i => i.to_byte())
  for
    (hasher, expected) in (
      [
        (@crypto.MD4::new(), "c5bb35660e3d0a286a96ea3aa4922b3c"),
        (@crypto.MD5::new(), "b7ba1efc6022e9ed272f00b8831e26e6"),
        (@crypto.RIPEMD160::new(), "b89cdc109009f1982c8b34fca446953584d3f6c4"),
        (
          @crypto.SHA256::new(),
          "f52b23db1fbb6ded89ef42a23ce0c8922c45f25c50b568a93bf1c075420bbb7c",
        ),
        (
          @crypto.SHA512::new(),
          "9636708964c5ff6600510319e07bf3fcfcb1f4058fec278efb677964ba1e140c" +
          "1632505452f802e99bcf09da3d456dc3868d149a0788a730e49d239ce7415145",
        ),
        (
          @crypto.SM3::new(),
          "6babee35e6a1515af9d6255109c24f3c08897829422c6225d235fd4c8527e9ec",
        ),
      ] : Array[(&@crypto.CryptoHasher, String)]) {
    hasher.update(input[:5])
    hasher.update(input[5:])
    let digest = FixedArray::make(hasher.size(), b'\x00')
    hasher.finalize_into(digest, offset=0)
    assert_eq(@crypto.bytes_to_hex_string(digest), expected)
  }
}

///|
test "hash iterators and split updates agree across complete blocks" {
  let input = Bytes::makei(129, i => i.to_byte())
  let md4 = @crypto.MD4::new()
  let ripemd = @crypto.RIPEMD160::new()
  let sha512 = @crypto.SHA512::new()
  for chunk in [input[:1], input[1:]] {
    md4.update(chunk)
    ripemd.update(chunk)
    sha512.update(chunk)
  }
  assert_eq(md4.finalize(), @crypto.md4_from_iter(input.iter()))
  assert_eq(ripemd.finalize(), @crypto.ripemd160_from_iter(input.iter()))
  assert_eq(sha512.finalize(), @crypto.sha512_from_iter(input.iter()))
}

///|
test "ChaCha20 matches OpenSSL for a nonzero counter and a 96-bit nonce" {
  // OpenSSL chacha20 IV = 07 00 00 00 followed by the twelve nonce bytes.
  let key = Bytes::makei(32, i => i.to_byte())
  let nonce = Bytes::makei(12, i => i.to_byte())
  let input = Bytes::makei(129, i => i.to_byte())
  let expected = "f7661987e741326809574d1449bb026ea825f8c08d4daede8b4df7fa8a462976" +
    "a0f7f24ce3679508205f944042e99345ba842cf53ad40a33af1f60dce06c8229" +
    "1e4a729fdc59ebc578dc02134650bb4920d812bccb5e43e321af94adac3f1a55" +
    "ff366dcf3abf673029b9956e18baef7d972c9b242ac823d4382559416237cfd9b4"
  for split in [0, 1, 63, 64, 65] {
    let cipher = @crypto.ChaCha::chacha20(key, nonce, counter=7)
    let output = FixedArray::make(131, b'\xaa')
    cipher.transform_checked(input[:split], output, offset=1)
    cipher.transform_checked(input[split:], output, offset=split + 1)
    assert_eq(output[0], b'\xaa')
    assert_eq(output[130], b'\xaa')
    assert_eq(
      @crypto.bytes_to_hex_string(Bytes::from_array(output[1:130])),
      expected,
    )
  }
}

///|
test "ChaCha checks output bounds before consuming buffered bytes" {
  let key = Bytes::make(32, b'\x00')
  let nonce = Bytes::make(12, b'\x00')
  let cipher = @crypto.ChaCha::chacha20(key, nonce, counter=0xfffffffe)
  let input = Bytes::makei(128, i => i.to_byte())
  let output = FixedArray::make(128, b'\xaa')
  cipher.transform_checked(input[:1], output)
  for (data, offset) in [(b"", -1), (b"", 129), (b"ab", 127)] {
    let err = @test.expect_error(() => {
      cipher.transform_checked(data, output, offset~)
    })
    assert_true(err is InvalidOutputRange)
  }
  // There are 63 buffered bytes and exactly one more block available.
  let err = @test.expect_error(() => cipher.transform_checked(input, output))
  assert_true(err is CounterExhausted)
  for i in 1..<128 {
    assert_eq(output[i], b'\xaa')
  }
  cipher.transform_checked(input[1:], output, offset=1)
  let expected = FixedArray::make(128, b'\x00')
  @crypto.ChaCha::chacha20(key, nonce, counter=0xfffffffe).transform_checked(
    input, expected,
  )
  assert_eq(output, expected)
}

///|
#warnings("-deprecated")
test "legacy ChaCha block APIs agree with streaming across a partial last block" {
  let key = Bytes::make(32, b'\x00')
  let words = FixedArray::make(8, 0U)
  let nonce = Bytes::make(12, b'\x00')
  let input = Bytes::makei(65, i => i.to_byte())
  // An exact final block still fits at the maximum counter.
  let last = @crypto.ChaCha::chacha20(key, nonce, counter=0xffffffff)
  let block = FixedArray::make(64, b'\x00')
  last.transform_checked(input[:64], block)
  assert_eq(@crypto.chacha20(words, 0xffffffff, input[:64]), block)
  for
    (cipher, expected) in [
      (
        @crypto.ChaCha::chacha8(key, nonce, counter=7),
        @crypto.chacha8(words, 7, input),
      ),
      (
        @crypto.ChaCha::chacha12(key, nonce, counter=7),
        @crypto.chacha12(words, 7, input),
      ),
      (
        @crypto.ChaCha::chacha20(key, nonce, counter=7),
        @crypto.chacha20(words, 7, input),
      ),
    ] {
    let output = FixedArray::make(input.length(), b'\x00')
    cipher.transform_checked(input, output)
    assert_eq(output, expected)
  }
}

///|
#panic
#warnings("-deprecated")
test "panic legacy ChaCha rejects a block past the final counter" {
  let words = FixedArray::make(8, 0U)
  ignore(@crypto.chacha20(words, 0xffffffff, Bytes::make(65, b'\x00')))
}
