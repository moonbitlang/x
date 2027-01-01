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

// 低阶点（small-order / neutral element）实测：X25519 的梯子对它们是全函数，
// 输出恒为 32 个零字节，与标量无关 —— 也就是"没有共享秘密"，而不是"弱共享秘密"。
// RFC 7748 §6.1 要求调用方拒绝全零输出；`x25519_shared` 就是这条拒绝本身。

///|
fn nib(c : UInt16) -> Int32 {
  let n = c.to_int()
  if n >= 48 && n <= 57 {
    n - 48
  } else if n >= 97 && n <= 102 {
    n - 87
  } else {
    n - 55
  }
}

///|
fn hx(s : String) -> Bytes {
  let n = s.length() / 2
  let raw : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    raw[i] = (nib(s[2 * i]) * 16 + nib(s[2 * i + 1])).to_byte()
  }
  Bytes::from_array(raw)
}

///|
let scalar_a : String = "77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a"

///|
let scalar_b : String = "5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb"

///|
/// 已知的低阶/中性点：0、1、p、p+1，以及两个 order-8 点（libsodium 的 blacklist）。
let small_order_u : Array[String] = [
  "0000000000000000000000000000000000000000000000000000000000000000", "0100000000000000000000000000000000000000000000000000000000000000",
  "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", "eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
  "e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800", "5f9c95bca3508c24b1d0b1559c83ef5b04445cc4581c8e86d8224eddd09f1157",
]

///|
test "x25519/low-order: 输出恒为零，与标量无关（实测）" {
  let a = hx(scalar_a)
  let b = hx(scalar_b)
  let zero = "0000000000000000000000000000000000000000000000000000000000000000"
  for u_hex in small_order_u {
    let u = hx(u_hex.replace_all(old=" ", new=""))
    assert_true(bytes_to_hex_string(x25519(a[:], u[:])[:]) == zero)
    assert_true(bytes_to_hex_string(x25519(b[:], u[:])[:]) == zero)
  }
}

///|
test "x25519_shared: 拒绝全零输出，且给出可读原因" {
  let a = hx(scalar_a)
  for u_hex in small_order_u {
    let u = hx(u_hex.replace_all(old=" ", new=""))
    let msg = try {
      let _ = x25519_shared(a[:], u[:])
      "no-error"
    } catch {
      InvalidCrypto(msg~) => msg
      DecryptFailed => "decrypt-failed"
    }
    assert_true(msg.contains("all zero"))
  }
}

///|
test "x25519_shared: 长度不对报调用方错误，而不是静默返回空" {
  let a = hx(scalar_a)
  let msg = try {
    let _ = x25519_shared(a[:31], hx(scalar_a)[:])
    "no-error"
  } catch {
    InvalidCrypto(msg~) => msg
    DecryptFailed => "decrypt-failed"
  }
  assert_true(msg.contains("32-byte"))
}

///|
test "零共享秘密意味着可预测的会话密钥（第三方算得出）" {
  // 攻击者只发一个小阶点，自己不掌握任何私钥；两次握手里的两个不同标量
  // 都会得到同一个全零秘密，因此 HKDF 出来的密钥完全一样。
  let a = hx(scalar_a)
  let b = hx(scalar_b)
  let u = hx(small_order_u[4])
  let ss_a = x25519(a[:], u[:])
  let ss_b = x25519(b[:], u[:])
  assert_true(bytes_to_hex_string(ss_a[:]) == bytes_to_hex_string(ss_b[:]))
  let info = b"moonseal/session/v3"
  let k_a = hkdf(SHA256::new(), ss_a[:], b"salt", info, 32)
  let k_b = hkdf(SHA256::new(), ss_b[:], b"salt", info, 32)
  // 第三方不需要任何秘密，只要手里有"全零 + 同一个 info"就能算出同样的密钥
  let k_third_party = hkdf(
    SHA256::new(),
    hx("0000000000000000000000000000000000000000000000000000000000000000")[:],
    b"salt",
    info,
    32,
  )
  assert_true(bytes_to_hex_string(k_a[:]) == bytes_to_hex_string(k_b[:]))
  assert_true(
    bytes_to_hex_string(k_a[:]) == bytes_to_hex_string(k_third_party[:]),
  )
  println("predictable session key = \{bytes_to_hex_string(k_a[:])}")
}

///|
test "x25519_shared: 正常路径与 RFC 7748 §5.2 向量一致" {
  let k = hx("a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4")
  let u = hx("e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c")
  let want = "c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552"
  assert_true(bytes_to_hex_string(x25519_shared(k[:], u[:])[:]) == want)
}
