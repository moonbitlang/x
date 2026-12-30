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

// Cross-backend KAT baseline (XC-08).
//
// Every helper exercised below is compiled twice: the SIMD build on
// native/wasm and the scalar build on wasm-gc/js. The same fixed vectors run on
// all four targets, so a divergence between the two builds shows up as a red
// test instead of a silently different keystream. Vectors are anchored to
// independent byte values (hex constants computed outside MoonBit), not to the
// output of the code under test.

///|
/// Deterministic byte pattern used by every vector in this file:
/// `pattern[i] = (i * 37 + 11) & 0xff`. Kept separate from the helpers so the
/// input is reproducible on any backend.
fn cb_kat_pattern(length : Int32) -> FixedArray[Byte] {
  let out = FixedArray::make(length, b'\x00')
  for i in 0..<length {
    out.unsafe_set(i, ((i * 37 + 11) & 0xff).to_byte())
  }
  out
}

///|
fn cb_kat_u32_hex(words : FixedArray[UInt32]) -> String {
  let arr : Array[UInt32] = []
  for i in 0..<words.length() {
    arr.push(words.unsafe_get(i))
  }
  uints_to_hex_string(arr.iter())
}

///|
test "cross-backend: parse_be_u32x16_into" {
  let bytes = cb_kat_pattern(70)
  let words : FixedArray[UInt32] = FixedArray::make(16, 0U)
  // Aligned: 16 big-endian words over bytes[0..64).
  parse_be_u32x16_into(bytes, 0, words)
  assert_eq(
    cb_kat_u32_hex(words),
    "0b30557a9fc4e90e33587da2c7ec11365b80a5caef14395e83a8cdf2173c6186abd0f51a3f6489aed3f81d42678cb1d6fb20456a8fb4d9fe23486d92b7dc0126",
  )
  // Unaligned: the SIMD build loads 16-byte groups from offset 3, the scalar
  // build reads byte by byte; both must produce the same words.
  parse_be_u32x16_into(bytes, 3, words)
  assert_eq(
    cb_kat_u32_hex(words),
    "7a9fc4e90e33587da2c7ec11365b80a5caef14395e83a8cdf2173c6186abd0f51a3f6489aed3f81d42678cb1d6fb20456a8fb4d9fe23486d92b7dc01264b7095",
  )
}

///|
test "cross-backend: parse_le_u32x16_into" {
  let bytes = cb_kat_pattern(70)
  let words : FixedArray[UInt32] = FixedArray::make(16, 0U)
  parse_le_u32x16_into(bytes, 0, words)
  assert_eq(
    cb_kat_u32_hex(words),
    "7a55300b0ee9c49fa27d58333611ecc7caa5805b5e3914eff2cda88386613c171af5d0abae89643f421df8d3d6b18c676a4520fbfed9b48f926d48232601dcb7",
  )
  parse_le_u32x16_into(bytes, 3, words)
  assert_eq(
    cb_kat_u32_hex(words),
    "e9c49f7a7d58330e11ecc7a2a5805b363914efcacda8835e613c17f2f5d0ab8689643f1a1df8d3aeb18c67424520fbd6d9b48f6a6d4823fe01dcb79295704b26",
  )
}

///|
test "cross-backend: parse_be_u64x16_into round-trips" {
  let bytes = cb_kat_pattern(131)
  let words : FixedArray[UInt64] = FixedArray::make(16, 0UL)
  // Aligned: parse 16 big-endian u64 words, serialize back, and require the
  // original 128 bytes. Identity is the measurable claim; the anchor below
  // pins the same bytes to a constant so a parser that "round-trips" by
  // reading and writing the same wrong thing still fails.
  parse_be_u64x16_into(bytes, 0, words)
  let out = FixedArray::make(128, b'\x00')
  let arr : Array[UInt64] = []
  for i in 0..<16 {
    arr.push(words.unsafe_get(i))
  }
  arr_u64_to_u8be_into(arr.iter(), out, 0)
  assert_eq(
    bytes_to_hex_string(out),
    "0b30557a9fc4e90e33587da2c7ec11365b80a5caef14395e83a8cdf2173c6186abd0f51a3f6489aed3f81d42678cb1d6fb20456a8fb4d9fe23486d92b7dc01264b7095badf04294e7398bde2072c51769bc0e50a2f54799ec3e80d32577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b6085aacff4193e6388add2f71c4166",
  )
  // Unaligned: bytes[3..131) must survive the same round trip.
  parse_be_u64x16_into(bytes, 3, words)
  for i in 0..<16 {
    arr[i] = words.unsafe_get(i)
  }
  arr_u64_to_u8be_into(arr.iter(), out, 0)
  let src = FixedArray::make(128, b'\x00')
  for i in 0..<128 {
    src.unsafe_set(i, bytes.unsafe_get(i + 3))
  }
  assert_eq(bytes_to_hex_string(out), bytes_to_hex_string(src))
}

///|
test "cross-backend: xor_bytes_with_splat_in_place" {
  // Lengths that hit the tail, the 16-byte loop, and both: the SIMD build
  // processes whole vectors then the remaining bytes, the scalar build never
  // enters the vector path. Same expected bytes for every length.
  for length in [0, 1, 15, 16, 17, 32, 33] {
    let bytes = cb_kat_pattern(length)
    xor_bytes_with_splat_in_place(bytes, length, b'\x5a')
    for i in 0..<length {
      let expected = (cb_kat_pattern(length).unsafe_get(i).to_int() ^ 0x5a).to_byte()
      assert_eq(bytes.unsafe_get(i), expected)
    }
  }
  // Anchored vector: pattern(17) ^ 0x5a.
  let bytes = cb_kat_pattern(17)
  xor_bytes_with_splat_in_place(bytes, 17, b'\x5a')
  assert_eq(bytes_to_hex_string(bytes), "516a0f20c59eb354690227f89db64b6c01")
}
