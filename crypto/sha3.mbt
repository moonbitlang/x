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

//
// SHA-3 / SHAKE (FIPS 202) — 纯 MoonBit，无 FFI。
// 这是 ML-KEM（FIPS 203）的前置依赖：G=SHA3-512、H=SHA3-256、J/PRF=SHAKE256、XOF=SHAKE128。

///|
let sha3_rate_224 : Int32 = 144

///|
let sha3_rate_256 : Int32 = 136

///|
let sha3_rate_384 : Int32 = 104

///|
let sha3_rate_512 : Int32 = 72

///|
let shake_rate_128 : Int32 = 168

///|
let shake_rate_256 : Int32 = 136

///|
const NOT64 : UInt64 = 0xFFFFFFFFFFFFFFFFUL

///|
/// Keccak-f[1600] 的 ρ 偏移量，索引 = x + 5*y。
let keccak_rho : Array[Int32] = [
  0, 1, 62, 28, 27, 36, 44, 6, 55, 20, 3, 10, 43, 25, 39, 41, 45, 15, 21, 8, 18,
  2, 61, 56, 14,
]

///|
let keccak_rc : Array[UInt64] = [
  0x0000000000000001UL, 0x0000000000008082UL, 0x800000000000808AUL, 0x8000000080008000UL,
  0x000000000000808BUL, 0x0000000080000001UL, 0x8000000080008081UL, 0x8000000000008009UL,
  0x000000000000008AUL, 0x0000000000000088UL, 0x0000000080008009UL, 0x000000008000000AUL,
  0x000000008000808BUL, 0x800000000000008BUL, 0x8000000000008089UL, 0x8000000000008003UL,
  0x8000000000008002UL, 0x8000000000000080UL, 0x000000000000800AUL, 0x800000008000000AUL,
  0x8000000080008081UL, 0x8000000000008080UL, 0x0000000080000001UL, 0x8000000080008008UL,
]

///|
fn keccak_rot(x : UInt64, n : Int32) -> UInt64 {
  if n == 0 {
    x
  } else {
    (x << n) | (x >> (64 - n))
  }
}

///|
/// 就地做 Keccak-f[1600]。`a` 长度必须为 25。
fn keccak_f(a : Array[UInt64]) -> Unit {
  let c : Array[UInt64] = Array::make(5, 0UL)
  let b : Array[UInt64] = Array::make(25, 0UL)
  for round in 0..<24 {
    // θ
    for x in 0..<5 {
      c[x] = a[x] ^ a[x + 5] ^ a[x + 10] ^ a[x + 15] ^ a[x + 20]
    }
    for x in 0..<5 {
      let d = c[(x + 4) % 5] ^ keccak_rot(c[(x + 1) % 5], 1)
      for y in 0..<5 {
        a[x + 5 * y] = a[x + 5 * y] ^ d
      }
    }
    // ρ + π: B[y][2x+3y] = rot(A[x][y], r[x][y])
    for x in 0..<5 {
      for y in 0..<5 {
        let idx = x + 5 * y
        b[y + 5 * ((2 * x + 3 * y) % 5)] = keccak_rot(a[idx], keccak_rho[idx])
      }
    }
    // χ
    for x in 0..<5 {
      for y in 0..<5 {
        a[x + 5 * y] = b[x + 5 * y] ^
          ((b[(x + 1) % 5 + 5 * y] ^ NOT64) & b[(x + 2) % 5 + 5 * y])
      }
    }
    // ι
    a[0] = a[0] ^ keccak_rc[round]
  }
}

///|
/// 海绵结构：吸收 `input`，按 `pad` 补位，挤出 `out_len` 字节。
fn keccak_sponge(
  input : Bytes,
  rate : Int32,
  pad : Byte,
  out_len : Int32,
) -> Bytes {
  let st : Array[UInt64] = Array::make(25, 0UL)
  let mut pos = 0
  let n = input.length()
  let pad_u = pad.to_int().to_uint64()
  for i in 0..<n {
    let sh = pos % 8 * 8
    st[pos / 8] = st[pos / 8] ^ (input[i].to_int().to_uint64() << sh)
    pos = pos + 1
    if pos == rate {
      keccak_f(st)
      pos = 0
    }
  }
  st[pos / 8] = st[pos / 8] ^ (pad_u << (pos % 8 * 8))
  st[(rate - 1) / 8] = st[(rate - 1) / 8] ^ (0x80UL << ((rate - 1) % 8 * 8))
  keccak_f(st)
  let out = @buffer.Buffer()
  let mut out_pos = 0
  for _ in 0..<out_len {
    out.write_byte((st[out_pos / 8] >> (out_pos % 8 * 8)).to_byte())
    out_pos = out_pos + 1
    if out_pos == rate {
      keccak_f(st)
      out_pos = 0
    }
  }
  out.to_bytes()
}

///|
/// SHA3-256，输出 32 字节。
pub fn sha3_256(data : BytesView) -> Bytes {
  keccak_sponge(data.to_owned(), sha3_rate_256, b'\x06', 32)
}

///|
/// SHA3-512，输出 64 字节。
pub fn sha3_512(data : BytesView) -> Bytes {
  keccak_sponge(data.to_owned(), sha3_rate_512, b'\x06', 64)
}

///|
/// SHA3-384，输出 48 字节。
pub fn sha3_384(data : BytesView) -> Bytes {
  keccak_sponge(data.to_owned(), sha3_rate_384, b'\x06', 48)
}

///|
/// SHA3-224，输出 28 字节。
pub fn sha3_224(data : BytesView) -> Bytes {
  keccak_sponge(data.to_owned(), sha3_rate_224, b'\x06', 28)
}

///|
/// SHAKE128 可扩展输出，`out_len` 字节（FIPS 202 无长度上限，这里只受内存限制）。
pub fn shake128(data : BytesView, out_len : Int32) -> Bytes {
  keccak_sponge(data.to_owned(), shake_rate_128, b'\x1f', out_len)
}

///|
/// SHAKE256 可扩展输出，`out_len` 字节。
pub fn shake256(data : BytesView, out_len : Int32) -> Bytes {
  keccak_sponge(data.to_owned(), shake_rate_256, b'\x1f', out_len)
}

///|
/// 可增量喂数据的 SHA3-256。`update` / `finalize` 不抛错：调用顺序由使用者保证
/// （`finalize` 只应调用一次），这样它能直接当 `CryptoHasher` 风格的积木用。

///|
pub struct Sha3_256 {
  state : Array[UInt64]
  mut pos : Int32
  mut finalized : Bool
}

///|
pub fn Sha3_256::new() -> Sha3_256 {
  { state: Array::make(25, 0UL), pos: 0, finalized: false, }
}

///|
fn Sha3_256::absorb(self : Sha3_256, data : BytesView) -> Unit {
  let n = data.length()
  for i in 0..<n {
    let sh = self.pos % 8 * 8
    self.state[self.pos / 8] = self.state[self.pos / 8] ^
      (data[i].to_int().to_uint64() << sh)
    self.pos = self.pos + 1
    if self.pos == sha3_rate_256 {
      keccak_f(self.state)
      self.pos = 0
    }
  }
}

///|
pub fn Sha3_256::update(self : Sha3_256, data : BytesView) -> Unit {
  self.absorb(data)
}

///|
pub fn Sha3_256::finalize(self : Sha3_256) -> Bytes {
  self.finalized = true
  self.state[self.pos / 8] = self.state[self.pos / 8] ^
    (0x06UL << (self.pos % 8 * 8))
  self.state[(sha3_rate_256 - 1) / 8] = self.state[(sha3_rate_256 - 1) / 8] ^
    (0x80UL << ((sha3_rate_256 - 1) % 8 * 8))
  keccak_f(self.state)
  let out = @buffer.Buffer()
  for i in 0..<32 {
    out.write_byte((self.state[i / 8] >> (i % 8 * 8)).to_byte())
  }
  out.to_bytes()
}

///|
pub struct Sha3_512 {
  state : Array[UInt64]
  mut pos : Int32
  mut finalized : Bool
}

///|
pub fn Sha3_512::new() -> Sha3_512 {
  { state: Array::make(25, 0UL), pos: 0, finalized: false, }
}

///|
pub fn Sha3_512::update(self : Sha3_512, data : BytesView) -> Unit {
  let n = data.length()
  for i in 0..<n {
    let sh = self.pos % 8 * 8
    self.state[self.pos / 8] = self.state[self.pos / 8] ^
      (data[i].to_int().to_uint64() << sh)
    self.pos = self.pos + 1
    if self.pos == sha3_rate_512 {
      keccak_f(self.state)
      self.pos = 0
    }
  }
}

///|
pub fn Sha3_512::finalize(self : Sha3_512) -> Bytes {
  self.finalized = true
  self.state[self.pos / 8] = self.state[self.pos / 8] ^
    (0x06UL << (self.pos % 8 * 8))
  self.state[(sha3_rate_512 - 1) / 8] = self.state[(sha3_rate_512 - 1) / 8] ^
    (0x80UL << ((sha3_rate_512 - 1) % 8 * 8))
  keccak_f(self.state)
  let out = @buffer.Buffer()
  for i in 0..<64 {
    out.write_byte((self.state[i / 8] >> (i % 8 * 8)).to_byte())
  }
  out.to_bytes()
}

///|
/// SHAKE256 可增量抽象（`out_len` 在构造时定死），ML-KEM 的 PRF 直接用一次性版本。
pub struct Shake256 {
  state : Array[UInt64]
  mut pos : Int32
  mut finalized : Bool
}

///|
pub fn Shake256::new() -> Shake256 {
  { state: Array::make(25, 0UL), pos: 0, finalized: false, }
}

///|
pub fn Shake256::update(self : Shake256, data : BytesView) -> Unit {
  let n = data.length()
  for i in 0..<n {
    let sh = self.pos % 8 * 8
    self.state[self.pos / 8] = self.state[self.pos / 8] ^
      (data[i].to_int().to_uint64() << sh)
    self.pos = self.pos + 1
    if self.pos == shake_rate_256 {
      keccak_f(self.state)
      self.pos = 0
    }
  }
}

///|
/// 一次性挤出 `out_len` 字节（等价于 `shake256(input, out_len)`）。
pub fn Shake256::squeeze(self : Shake256, out_len : Int32) -> Bytes {
  self.finalized = true
  self.state[self.pos / 8] = self.state[self.pos / 8] ^
    (0x1fUL << (self.pos % 8 * 8))
  self.state[(shake_rate_256 - 1) / 8] = self.state[(shake_rate_256 - 1) / 8] ^
    (0x80UL << ((shake_rate_256 - 1) % 8 * 8))
  keccak_f(self.state)
  let out = @buffer.Buffer()
  let mut out_pos = 0
  for _ in 0..<out_len {
    out.write_byte((self.state[out_pos / 8] >> (out_pos % 8 * 8)).to_byte())
    out_pos = out_pos + 1
    if out_pos == shake_rate_256 {
      keccak_f(self.state)
      out_pos = 0
    }
  }
  out.to_bytes()
}

///|
/// SHAKE128 的流式挤出（ML-KEM 的 XOF 需要一个能连续取字节的源）。
pub struct Shake128 {
  state : Array[UInt64]
  mut pos : Int32
  mut started : Bool
}

///|
pub fn Shake128::new() -> Shake128 {
  { state: Array::make(25, 0UL), pos: 0, started: false, }
}

///|
pub fn Shake128::update(self : Shake128, data : BytesView) -> Unit {
  let n = data.length()
  for i in 0..<n {
    let sh = self.pos % 8 * 8
    self.state[self.pos / 8] = self.state[self.pos / 8] ^
      (data[i].to_int().to_uint64() << sh)
    self.pos = self.pos + 1
    if self.pos == shake_rate_128 {
      keccak_f(self.state)
      self.pos = 0
    }
  }
}

///|
/// 连续挤出 `n` 字节；多次调用等价于一次挤出总长度的前缀，符合 SHAKE 的前缀性质。
pub fn Shake128::squeeze_more(self : Shake128, n : Int32) -> Bytes {
  if !self.started {
    self.started = true
    self.state[self.pos / 8] = self.state[self.pos / 8] ^
      (0x1fUL << (self.pos % 8 * 8))
    self.state[(shake_rate_128 - 1) / 8] = self.state[(shake_rate_128 - 1) / 8] ^
      (0x80UL << ((shake_rate_128 - 1) % 8 * 8))
    keccak_f(self.state)
    self.pos = 0
  }
  let out = @buffer.Buffer()
  for _ in 0..<n {
    out.write_byte((self.state[self.pos / 8] >> (self.pos % 8 * 8)).to_byte())
    self.pos = self.pos + 1
    if self.pos == shake_rate_128 {
      keccak_f(self.state)
      self.pos = 0
    }
  }
  out.to_bytes()
}
