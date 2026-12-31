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

// FIPS 203 §7.2 要求对**第三方送来的**封装公钥做 modulus check：
// 12 位系数必须是 Z_q 的规范代表（0..3328）。非规范编码（如 3329）解码出来
// 仍然是一个合法多项式，但 `H(ek)` 变了 —— 接收方用自己存的规范 ek 算出的
// `H(ek)` 对不上，于是解封装永远走隐式拒绝，握手**静默失败**。
// 先测后改：本文件先量"现在的实现接不接"，再钉"加了检查后拒在哪"。

///|
/// 给出一个真公钥，把第 0 号 12 位系数的编码改成 3329（= q，非规范）。
fn pk_with_noncanonical_coeff(pk : BytesView) -> Bytes {
  let raw : FixedArray[Byte] = FixedArray::make(pk.length(), b'\x00')
  for i in 0..<pk.length() {
    raw[i] = pk[i]
  }
  // ByteEncode12：coeff0 = byte0 || (byte1 & 0x0f) << 8
  raw[0] = b'\x01'
  raw[1] = ((raw[1].to_int() & 0xf0) | 0x0d).to_byte()
  Bytes::from_array(raw)
}

///|
test "MLKEM-ek/modulus: 非规范 ek 现在被接受，后果是静默失配（实测）" {
  let (pk, dk) = mlkem768_keygen_from_seed(ek_seed64())
  let bad = pk_with_noncanonical_coeff(pk[:])
  assert_true(bad.length() == pk.length())
  // 先确认这个编码确实读成 3329（不是我们自己写错字节）
  let coeff0 = bad[0].to_int() + (bad[1].to_int() & 0x0f) * 256
  assert_eq(coeff0, 3329)
  // 当前实现：照单全收
  let m = ek_hx(
    "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff",
  )
  let (ss_sender, ct) = mlkem768_encapsulate_deterministic(bad[:], m[:])
  let ss_receiver = mlkem768_decapsulate(dk[:], ct[:])
  // 发送方拿到的密钥，接收方永远得不到：不是报错，是"两边密钥不一样"
  let same = bytes_to_hex_string(ss_sender[:]) ==
    bytes_to_hex_string(ss_receiver[:])
  assert_true(!same)
  println(
    "sender \{bytes_to_hex_string(ss_sender[:])} vs receiver \{bytes_to_hex_string(ss_receiver[:])}",
  )
}

///|
test "MLKEM-ek/modulus: 规范 ek 通过检查，非规范 ek 被检查抓住" {
  let (pk, _dk) = mlkem768_keygen_from_seed(ek_seed64())
  assert_true(mlkem768_ek_is_canonical(pk[:]))
  let bad = pk_with_noncanonical_coeff(pk[:])
  assert_true(!mlkem768_ek_is_canonical(bad[:]))
  // 逐字节翻：把每个字节都试一遍，只有翻出"非规范系数"的那些才会被判 False，
  // 说明检查不是只看头三个字节。
  let mut rejected = 0
  for i in 0..<pk.length() {
    let raw : FixedArray[Byte] = FixedArray::make(pk.length(), b'\x00')
    for j in 0..<pk.length() {
      raw[j] = pk[j]
    }
    raw[i] = (raw[i].to_int() ^ 0x0f).to_byte()
    if !mlkem768_ek_is_canonical(Bytes::from_array(raw)[:]) {
      rejected = rejected + 1
    }
  }
  println("byte flips rejected by modulus check = \{rejected} / \{pk.length()}")
  assert_true(rejected > 0)
}

///|
test "MLKEM-ek/modulus: 随机化封装在非规范 ek 上报错而不是静默" {
  let (pk, _dk) = mlkem768_keygen_from_seed(ek_seed64())
  let bad = pk_with_noncanonical_coeff(pk[:])
  let verdict = try {
    let _ = mlkem768_encapsulate(bad[:])
    "accepted"
  } catch {
    MlKemInvalidKey(msg~) => msg
    MlKemRandomUnavailable(msg~) => "random:" + msg
  }
  assert_true(verdict.contains("non-canonical"))
  // 正常公钥不受影响：要么给出 (ss, ct)，要么在无宿主熵的后端上报"没有熵"
  // ——但绝不能报成"密钥非法"。
  let good = try {
    let (ss, ct) = mlkem768_encapsulate(pk[:])
    if ss.length() == 32 && ct.length() == 1088 {
      "ok"
    } else {
      "wrong-shape"
    }
  } catch {
    MlKemInvalidKey(msg~) => "invalid-key:" + msg
    MlKemRandomUnavailable(msg~) =>
      if msg.contains("entropy") {
        "no-entropy"
      } else {
        "random-other"
      }
  }
  assert_true(good == "ok" || good == "no-entropy")
  println("canonical ek path = \{good}")
}

///|
fn ek_seed64() -> Bytes {
  Bytes::make(64, b'\x5a')
}

///|
fn ek_hx(s : String) -> Bytes {
  let n = s.length() / 2
  let raw : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let hi = ek_nib(s[2 * i])
    let lo = ek_nib(s[2 * i + 1])
    raw[i] = (hi * 16 + lo).to_byte()
  }
  Bytes::from_array(raw)
}

///|
fn ek_nib(c : UInt16) -> Int32 {
  let n = c.to_int()
  if n >= 48 && n <= 57 {
    n - 48
  } else if n >= 97 && n <= 102 {
    n - 87
  } else {
    n - 55
  }
}
