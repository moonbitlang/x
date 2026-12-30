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
// X25519（RFC 7748，Curve25519 的 Montgomery 阶梯）——纯 MoonBit，无 FFI。
//
// 素域实现：把元素拆成 16 个 16-bit limb（值 = Σ limb[i]·2^(16i)），乘法走
// schoolbook + Int64 累加（16 项 × 2^32 远低于 2^63），再靠 2^255 ≡ 19 折叠加取模。
// 没用 5×51 limb 是因为那需要 128-bit 中间积，而 MoonBit 目前只有 64-bit 整型。
// 性能不是本库的目标（正确性优先），阶梯 255 轮全跑在本机是毫秒级。

///|
const MASK16 : Int64 = 0xFFFFL

///|
/// 内部表示：17 个 limb，前 16 个是数值，第 17 个是进位溢出槽。
fn fe_zero() -> Array[Int64] {
  Array::make(17, 0L)
}

///|
fn fe_one() -> Array[Int64] {
  let r = fe_zero()
  r[0] = 1L
  r
}

///|
/// 32 字节小端 → limb。`mask_top` 用于 u 坐标（RFC 7748 要求清掉最高位）。
fn fe_from_bytes(b : BytesView, mask_top : Bool) -> Array[Int64] {
  let r = fe_zero()
  for i in 0..<16 {
    let lo = b[i * 2].to_int().to_int64()
    let hi = b[i * 2 + 1].to_int().to_int64()
    r[i] = lo | (hi << 8)
  }
  if mask_top {
    r[15] = r[15] & 0x7FFFL
  }
  r
}

///|
/// limb → 32 字节小端。调用前必须已 `fe_canonical`。
fn fe_to_bytes(v : Array[Int64]) -> Bytes {
  let out = @buffer.Buffer()
  for i in 0..<16 {
    out.write_byte((v[i] & 0xFFL).to_byte())
    out.write_byte(((v[i] >> 8) & 0xFFL).to_byte())
  }
  out.to_bytes()
}

///|
/// 进位归一：limb 收进 16 bit，溢出到 limb16；再按 2^256 ≡ 38 折回低位。
fn fe_carry(v : Array[Int64]) -> Unit {
  for i in 0..<16 {
    let c = v[i] >> 16
    v[i] = v[i] & MASK16
    v[i + 1] = v[i + 1] + c
  }
  let c = v[16]
  v[16] = 0L
  v[0] = v[0] + 38L * c
}

///|
/// p = 2^255 - 19 的 limb 形式。
fn fe_p() -> Array[Int64] {
  let p = Array::make(16, MASK16)
  p[0] = 0xFFEDL
  p[15] = 0x7FFFL
  p
}

///|
/// v >= p ?
fn fe_ge_p(v : Array[Int64]) -> Bool {
  let p = fe_p()
  let mut i = 15
  while i >= 0 {
    if v[i] > p[i] {
      return true
    }
    if v[i] < p[i] {
      return false
    }
    i = i - 1
  }
  true
}

///|
/// v -= p（带借位），调用前保证 v >= p。
fn fe_sub_p(v : Array[Int64]) -> Unit {
  let p = fe_p()
  let mut borrow = 0L
  for i in 0..<16 {
    let mut t = v[i] - p[i] - borrow
    if t < 0L {
      t = t + 0x10000L
      borrow = 1L
    } else {
      borrow = 0L
    }
    v[i] = t
  }
}

///|
/// 归一 + 折叠 + 取模，结果唯一且 < p。
fn fe_canonical(v : Array[Int64]) -> Unit {
  for _ in 0..<3 {
    fe_carry(v)
  }
  let mut cnt = 0
  while fe_ge_p(v) && cnt < 4 {
    fe_sub_p(v)
    cnt = cnt + 1
  }
}

///|
fn fe_add(a : Array[Int64], b : Array[Int64]) -> Array[Int64] {
  let r = fe_zero()
  for i in 0..<16 {
    r[i] = a[i] + b[i]
  }
  fe_canonical(r)
  r
}

///|
/// a - b mod p（先加 2p 保证非负）。
fn fe_sub(a : Array[Int64], b : Array[Int64]) -> Array[Int64] {
  let p = fe_p()
  let r = fe_zero()
  for i in 0..<16 {
    r[i] = a[i] + 2L * p[i] - b[i]
  }
  fe_canonical(r)
  r
}

///|
fn fe_mul(a : Array[Int64], b : Array[Int64]) -> Array[Int64] {
  let acc = Array::make(33, 0L)
  for i in 0..<16 {
    let ai = a[i]
    if ai != 0L {
      for j in 0..<16 {
        acc[i + j] = acc[i + j] + ai * b[j]
      }
    }
  }
  // 折叠：2^256 ≡ 38，故 acc[k] (k>=16) 折到 k-16 位并乘 38
  let r = fe_zero()
  for i in 0..<16 {
    r[i] = acc[i]
  }
  for i in 16..<31 {
    r[i - 16] = r[i - 16] + 38L * acc[i]
  }
  fe_canonical(r)
  r
}

///|
fn fe_sq(a : Array[Int64]) -> Array[Int64] {
  fe_mul(a, a)
}

///|
/// 常量时间交换（`swap` 取 0/1）。
fn fe_cswap(a : Array[Int64], b : Array[Int64], swap : Int32) -> Unit {
  let mask = 0L - swap.to_int64()
  for i in 0..<17 {
    let t = mask & (a[i] ^ b[i])
    a[i] = a[i] ^ t
    b[i] = b[i] ^ t
  }
}

///|
/// 求逆：a^(p-2)，平方-乘法固定窗口（逐位），255 轮。
fn fe_invert(a : Array[Int64]) -> Array[Int64] {
  // p-2 = 2^255 - 21，其二进制：bit1=1? 直接按字节展开太脆，改用通用指数位表。
  // e = 2^255 - 21
  let e = Array::make(32, 0)
  // 2^255 - 21 = 0x7FFF...FFEB
  for i in 0..<32 {
    e[i] = 0xFF
  }
  e[0] = 0xEB
  e[31] = 0x7F
  let mut r = fe_one()
  let mut started = false
  let mut i = 255
  while i >= 0 {
    if started {
      r = fe_sq(r)
    }
    let bit = (e[i / 8] >> (i % 8)) & 1
    if bit == 1 {
      if started {
        r = fe_mul(r, a)
      } else {
        r = a.copy()
        started = true
      }
    }
    i = i - 1
  }
  fe_canonical(r)
  r
}

///|
/// X25519(scalar, u)：RFC 7748 §5 的 Montgomery 阶梯。
pub fn x25519(scalar : BytesView, u : BytesView) -> Bytes {
  guard scalar.length() == 32 && u.length() == 32 else {
    return Bytes::make(0, b'\x00')
  }
  let k = FixedArray::make(32, b'\x00')
  for i in 0..<32 {
    k[i] = scalar[i]
  }
  k[0] = (k[0].to_int() & 248).to_byte()
  k[31] = ((k[31].to_int() & 127) | 64).to_byte()
  let x1 = fe_from_bytes(u, true)
  let mut x2 = fe_one()
  let mut z2 = fe_zero()
  let mut x3 = x1.copy()
  let mut z3 = fe_one()
  let mut swap = 0
  let mut t = 254
  while t >= 0 {
    let kt = (k[t / 8].to_int() >> (t % 8)) & 1
    if (swap ^ kt) == 1 {
      fe_cswap(x2, x3, 1)
      fe_cswap(z2, z3, 1)
    }
    swap = kt
    let a = fe_add(x2, z2)
    let aa = fe_sq(a)
    let b = fe_sub(x2, z2)
    let bb = fe_sq(b)
    let e = fe_sub(aa, bb)
    let c = fe_add(x3, z3)
    let d = fe_sub(x3, z3)
    let da = fe_mul(d, a)
    let cb = fe_mul(c, b)
    x3 = fe_sq(fe_add(da, cb))
    z3 = fe_mul(x1, fe_sq(fe_sub(da, cb)))
    x2 = fe_mul(aa, bb)
    let a24e = fe_mul(fe_from_small(121665L), e)
    z2 = fe_mul(e, fe_add(aa, a24e))
    t = t - 1
  }
  if swap == 1 {
    fe_cswap(x2, x3, 1)
    fe_cswap(z2, z3, 1)
  }
  let inv = fe_invert(z2)
  let out = fe_mul(x2, inv)
  fe_canonical(out)
  fe_to_bytes(out)
}

///|
fn fe_from_small(x : Int64) -> Array[Int64] {
  let r = fe_zero()
  r[0] = x
  fe_canonical(r)
  r
}

///|
/// X25519 基点版：`u = 9`，即公钥派生。
pub fn x25519_base(scalar : BytesView) -> Bytes {
  let u = FixedArray::make(32, b'\x00')
  u[0] = b'\x09'
  x25519(scalar, Bytes::from_array(u)[:])
}
