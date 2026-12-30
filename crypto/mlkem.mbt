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
// ML-KEM-768 (FIPS 203) - pure MoonBit, no FFI.
//
// Design stance: correctness and readability first; no Montgomery or precomputation tricks.
// - NTT / NTT^{-1} follow FIPS 203 Alg. 9/10 exactly (zeta = 17, BitRev7 order, inverse scaled by 3303).
// - Polynomial multiplication is a negacyclic schoolbook product in the **normal** domain instead of mirroring the Kyber reference `basemul`:
// the sampled A-hat is mapped back with one NTT^{-1} to A, the product is transformed again before encoding,
// which is byte-exact with the reference implementation (over the Kyber ring the NTT is an exact transform, no rounding).
// - Cross-implementation evidence: byte-level interop with `cryptography` 51.0.1 MLKEM768 in both directions (see mlkem_wbtest.mbt).

///|
const MLKEM_K : Int32 = 3

///|
const MLKEM_ETA1 : Int32 = 2

///|
const MLKEM_ETA2 : Int32 = 2

///|
const MLKEM_DU : Int32 = 10

///|
const MLKEM_DV : Int32 = 4

///|
const MLKEM_POLY_BYTES : Int32 = 384

///|
pub suberror MlKemError {
  MlKemRandomUnavailable(msg~ : String)
}

///|
/// Reduce a coefficient into [0, q).
fn mlkem_mod_q(v : Int64) -> Int32 {
  let m = v % 3329L
  if m < 0L {
    (m + 3329L).to_int()
  } else {
    m.to_int()
  }
}

///|
fn mlkem_mod_q_int(v : Int32) -> Int32 {
  mlkem_mod_q(v.to_int64())
}

///|
fn mlkem_pow_mod(base : Int32, e : Int32) -> Int32 {
  let mut result = 1L
  let mut b = mlkem_mod_q_int(base).to_int64()
  let mut k = e
  while k > 0 {
    if k % 2 == 1 {
      result = result * b % 3329L
    }
    b = b * b % 3329L
    k = k / 2
  }
  result.to_int()
}

///|
fn mlkem_bitrev7(i : Int32) -> Int32 {
  let mut r = 0
  for b in 0..<7 {
    if ((i >> b) & 1) == 1 {
      r = r | (1 << (6 - b))
    }
  }
  r
}

///|
/// Table of zeta^i (i = 1..127); index 0 is unused.
fn mlkem_zetas() -> Array[Int32] {
  let t = Array::make(128, 0)
  for i in 1..<128 {
    t[i] = mlkem_pow_mod(17, mlkem_bitrev7(i))
  }
  t
}

///|
/// FIPS 203 Alg. 9: NTT. In place; input and output coefficients are all in [0, q).
fn mlkem_ntt(f : Array[Int32]) -> Unit {
  let zetas = mlkem_zetas()
  let mut i = 1
  let mut len = 128
  while len >= 2 {
    let mut start = 0
    while start < 256 {
      let zeta = zetas[i].to_int64()
      i = i + 1
      for j in start..<(start + len) {
        let t = zeta * f[j + len].to_int64() % 3329L
        let tt = t.to_int()
        let x = f[j]
        f[j] = (x + tt) % 3329
        f[j + len] = (x - tt + 3329) % 3329
      }
      start = start + 2 * len
    }
    len = len / 2
  }
}

///|
/// FIPS 203 Alg 10：NTT^{-1}。
fn mlkem_intt(f : Array[Int32]) -> Unit {
  let zetas = mlkem_zetas()
  let mut i = 127
  let mut len = 2
  while len <= 128 {
    let mut start = 0
    while start < 256 {
      let zeta = zetas[i].to_int64()
      i = i - 1
      for j in start..<(start + len) {
        let t = f[j]
        f[j] = (t + f[j + len]) % 3329
        f[j + len] = (zeta * ((f[j + len] - t + 3329) % 3329).to_int64() % 3329L).to_int()
      }
      start = start + 2 * len
    }
    len = len * 2
  }
  for j in 0..<256 {
    f[j] = (f[j].to_int64() * 3303L % 3329L).to_int()
  }
}

///|
fn mlkem_poly_zero() -> Array[Int32] {
  Array::make(256, 0)
}

///|
fn mlkem_poly_add(a : Array[Int32], b : Array[Int32]) -> Array[Int32] {
  let r = mlkem_poly_zero()
  for i in 0..<256 {
    r[i] = (a[i] + b[i]) % 3329
  }
  r
}

///|
fn mlkem_poly_sub(a : Array[Int32], b : Array[Int32]) -> Array[Int32] {
  let r = mlkem_poly_zero()
  for i in 0..<256 {
    r[i] = (a[i] - b[i] + 3329) % 3329
  }
  r
}

///|
/// Negacyclic convolution (mod x^256 + 1): multiply two normal-domain polynomials.
fn mlkem_poly_mul(a : Array[Int32], b : Array[Int32]) -> Array[Int32] {
  let acc = Array::make(256, 0L)
  for i in 0..<256 {
    let ai = a[i]
    if ai != 0 {
      let ai64 = ai.to_int64()
      for j in 0..<256 {
        let p = ai64 * b[j].to_int64()
        let idx = i + j
        if idx < 256 {
          acc[idx] = acc[idx] + p
        } else {
          acc[idx - 256] = acc[idx - 256] - p
        }
      }
    }
  }
  let r = mlkem_poly_zero()
  for i in 0..<256 {
    r[i] = mlkem_mod_q(acc[i])
  }
  r
}

///|
fn mlkem_poly_add_assign(a : Array[Int32], b : Array[Int32]) -> Unit {
  for i in 0..<256 {
    a[i] = (a[i] + b[i]) % 3329
  }
}

///|
/// Bit packing: concatenate every coefficient of `coeffs` as `d` bits, little-endian.
fn mlkem_bit_enc(coeffs : Array[Int32], d : Int32) -> Bytes {
  let out = @buffer.Buffer()
  let mut acc = 0
  let mut nbits = 0
  let mask = (1 << d) - 1
  for c in coeffs {
    acc = acc | ((c & mask) << nbits)
    nbits = nbits + d
    while nbits >= 8 {
      out.write_byte((acc & 0xFF).to_byte())
      acc = acc >> 8
      nbits = nbits - 8
    }
  }
  out.to_bytes()
}

///|
fn mlkem_bit_dec(data : BytesView, d : Int32, count : Int32) -> Array[Int32] {
  let r = Array::make(count, 0)
  let mask = (1 << d) - 1
  let mut acc = 0
  let mut nbits = 0
  let mut pos = 0
  for i in 0..<count {
    while nbits < d {
      acc = acc | (data[pos].to_int() << nbits)
      pos = pos + 1
      nbits = nbits + 8
    }
    r[i] = acc & mask
    acc = acc >> d
    nbits = nbits - d
  }
  r
}

///|
fn mlkem_compress(x : Int32, d : Int32) -> Int32 {
  (((x.to_int64() << d) + 1664L) / 3329L).to_int() & ((1 << d) - 1)
}

///|
fn mlkem_decompress(y : Int32, d : Int32) -> Int32 {
  ((y.to_int64() * 3329L + (1L << (d - 1))) >> d).to_int()
}

///|
fn mlkem_compress_poly(p : Array[Int32], d : Int32) -> Array[Int32] {
  let r = mlkem_poly_zero()
  for i in 0..<256 {
    r[i] = mlkem_compress(p[i], d)
  }
  r
}

///|
fn mlkem_decompress_poly(p : Array[Int32], d : Int32) -> Array[Int32] {
  let r = mlkem_poly_zero()
  for i in 0..<256 {
    r[i] = mlkem_decompress(p[i], d)
  }
  r
}

///|
fn mlkem_get_bit(b : BytesView, pos : Int32) -> Int32 {
  (b[pos / 8].to_int() >> (pos % 8)) & 1
}

///|
/// FIPS 203 Alg. 8: centered binomial sampling from 64*eta bytes.
fn mlkem_cbd(prf : BytesView, eta : Int32) -> Array[Int32] {
  let r = mlkem_poly_zero()
  for i in 0..<256 {
    let mut a = 0
    let mut b = 0
    for j in 0..<eta {
      a = a + mlkem_get_bit(prf, 2 * eta * i + j)
      b = b + mlkem_get_bit(prf, 2 * eta * i + eta + j)
    }
    r[i] = (a - b + 3329) % 3329
  }
  r
}

///|
/// FIPS 203 Alg. 7: SampleNTT (rejection sampling, XOF = SHAKE128(rho||j||i)).
fn mlkem_sample_ntt(rho : BytesView, j : Int32, i : Int32) -> Array[Int32] {
  let xof = Shake128::new()
  let seed = @buffer.Buffer()
  seed.write_bytesview(rho)
  seed.write_byte(j.to_byte())
  seed.write_byte(i.to_byte())
  xof.update(seed.to_bytes()[:])
  let r = mlkem_poly_zero()
  let mut filled = 0
  while filled < 256 {
    let blk = xof.squeeze_more(168)
    let mut k = 0
    while k + 3 <= blk.length() && filled < 256 {
      let b0 = blk[k].to_int()
      let b1 = blk[k + 1].to_int()
      let b2 = blk[k + 2].to_int()
      let d1 = b0 | ((b1 & 0x0F) << 8)
      let d2 = (b1 >> 4) | (b2 << 4)
      if d1 < 3329 {
        r[filled] = d1
        filled = filled + 1
      }
      if d2 < 3329 && filled < 256 {
        r[filled] = d2
        filled = filled + 1
      }
      k = k + 3
    }
  }
  r
}

///|
fn mlkem_prf(sigma : BytesView, n : Int32, out_len : Int32) -> Bytes {
  let buf = @buffer.Buffer()
  buf.write_bytesview(sigma)
  buf.write_byte(n.to_byte())
  shake256(buf.to_bytes()[:], out_len)
}

///|
/// Sample the whole matrix A in the normal domain: A[i][j] = NTT^{-1}(SampleNTT(rho, j, i)).
fn mlkem_expand_matrix(rho : BytesView) -> Array[Array[Array[Int32]]] {
  let rows : Array[Array[Array[Int32]]] = []
  for i in 0..<MLKEM_K {
    let row : Array[Array[Int32]] = []
    for j in 0..<MLKEM_K {
      let p = mlkem_sample_ntt(rho, j, i)
      mlkem_intt(p)
      row.push(p)
    }
    rows.push(row)
  }
  rows
}

///|
fn mlkem_mat_vec(
  row : Array[Array[Int32]],
  v : Array[Array[Int32]],
) -> Array[Int32] {
  let acc = mlkem_poly_zero()
  for j in 0..<v.length() {
    mlkem_poly_add_assign(acc, mlkem_poly_mul(row[j], v[j]))
  }
  acc
}

///|
fn mlkem_encode_poly(p : Array[Int32], d : Int32) -> Bytes {
  mlkem_bit_enc(mlkem_compress_poly(p, d), d)
}

///|
fn mlkem_decode_poly(b : BytesView, d : Int32) -> Array[Int32] {
  mlkem_decompress_poly(mlkem_bit_dec(b, d, 256), d)
}

///|
fn mlkem_concat(parts : Array[Bytes]) -> Bytes {
  let buf = @buffer.Buffer()
  for p in parts {
    buf.write_bytesview(p[:])
  }
  buf.to_bytes()
}

///|
/// K-PKE encryption (FIPS 203 Alg. 14). `ek` = t-hat||rho, `m` = 32-byte message, `r` = 32-byte seed.
fn mlkem_kpke_encrypt(ek : BytesView, m : BytesView, r : BytesView) -> Bytes {
  let t : Array[Array[Int32]] = []
  for i in 0..<MLKEM_K {
    let p = mlkem_bit_dec(
      ek[i * MLKEM_POLY_BYTES:(i + 1) * MLKEM_POLY_BYTES],
      12,
      256,
    )
    mlkem_intt(p)
    t.push(p)
  }
  let rho = ek[MLKEM_K * MLKEM_POLY_BYTES:MLKEM_K * MLKEM_POLY_BYTES + 32]
  let mat = mlkem_expand_matrix(rho)
  let y : Array[Array[Int32]] = []
  for i in 0..<MLKEM_K {
    y.push(mlkem_cbd(mlkem_prf(r, i, 64 * MLKEM_ETA1)[:], MLKEM_ETA1))
  }
  let e1 : Array[Array[Int32]] = []
  for i in 0..<MLKEM_K {
    e1.push(
      mlkem_cbd(mlkem_prf(r, MLKEM_K + i, 64 * MLKEM_ETA2)[:], MLKEM_ETA2),
    )
  }
  let e2 = mlkem_cbd(mlkem_prf(r, 2 * MLKEM_K, 64 * MLKEM_ETA2)[:], MLKEM_ETA2)
  // u = Aᵀ·y + e1
  let u : Array[Bytes] = []
  for i in 0..<MLKEM_K {
    let col : Array[Array[Int32]] = []
    for j in 0..<MLKEM_K {
      col.push(mat[j][i])
    }
    let ui = mlkem_poly_add(mlkem_mat_vec(col, y), e1[i])
    u.push(mlkem_encode_poly(ui, MLKEM_DU))
  }
  // v = tᵀ·y + e2 + Decompress₁(ByteDecode₁(m))
  let mut v = mlkem_mat_vec(t, y)
  v = mlkem_poly_add(v, e2)
  let mu = mlkem_decompress_poly(mlkem_bit_dec(m, 1, 256), 1)
  v = mlkem_poly_add(v, mu)
  u.push(mlkem_encode_poly(v, MLKEM_DV))
  mlkem_concat(u)
}

///|
/// K-PKE decryption (FIPS 203 Alg. 15); returns a 32-byte message.
fn mlkem_kpke_decrypt(dk_pke : BytesView, ct : BytesView) -> Bytes {
  let s : Array[Array[Int32]] = []
  for i in 0..<MLKEM_K {
    let p = mlkem_bit_dec(
      dk_pke[i * MLKEM_POLY_BYTES:(i + 1) * MLKEM_POLY_BYTES],
      12,
      256,
    )
    mlkem_intt(p)
    s.push(p)
  }
  let u : Array[Array[Int32]] = []
  for i in 0..<MLKEM_K {
    u.push(mlkem_decode_poly(ct[i * 320:(i + 1) * 320], MLKEM_DU))
  }
  let v = mlkem_decode_poly(ct[MLKEM_K * 320:MLKEM_K * 320 + 128], MLKEM_DV)
  let mut w = v
  for i in 0..<MLKEM_K {
    w = mlkem_poly_sub(w, mlkem_poly_mul(s[i], u[i]))
  }
  mlkem_bit_enc(mlkem_compress_poly(w, 1), 1)
}

///|
fn mlkem_bytes_eq(a : BytesView, b : BytesView) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i in 0..<a.length() {
    diff = diff | (a[i].to_int() ^ b[i].to_int())
  }
  diff == 0
}

///|
/// Derive an ML-KEM-768 key pair from a 64-byte seed (d||z); returns (pk, sk).
/// pk = 1184 B and sk = 2400 B, the fixed layout of FIPS 203 Section 7.2.
pub fn mlkem768_keygen_from_seed(seed : BytesView) -> (Bytes, Bytes) {
  let d = seed[0:32]
  let z = seed[32:64]
  let gin = @buffer.Buffer()
  gin.write_bytesview(d)
  gin.write_byte(b'\x03')
  let g = sha3_512(gin.to_bytes()[:])
  let rho = g[0:32]
  let sigma = g[32:64]
  let mat = mlkem_expand_matrix(rho[:])
  let s : Array[Array[Int32]] = []
  let e : Array[Array[Int32]] = []
  for i in 0..<MLKEM_K {
    s.push(mlkem_cbd(mlkem_prf(sigma[:], i, 64 * MLKEM_ETA1)[:], MLKEM_ETA1))
    e.push(
      mlkem_cbd(
        mlkem_prf(sigma[:], MLKEM_K + i, 64 * MLKEM_ETA1)[:],
        MLKEM_ETA1,
      ),
    )
  }
  let sk_parts : Array[Bytes] = []
  let pk_parts : Array[Bytes] = []
  for i in 0..<MLKEM_K {
    sk_parts.push(mlkem_bit_enc(mlkem_ntt_copy(s[i]), 12))
  }
  for i in 0..<MLKEM_K {
    let ti = mlkem_poly_add(mlkem_mat_vec(mat[i], s), e[i])
    pk_parts.push(mlkem_bit_enc(mlkem_ntt_copy(ti), 12))
  }
  pk_parts.push(rho.to_owned())
  let pk = mlkem_concat(pk_parts)
  let h = sha3_256(pk[:])
  let sk = mlkem_concat([mlkem_concat(sk_parts), pk, h, z.to_owned()])
  (pk, sk)
}

///|
fn mlkem_ntt_copy(p : Array[Int32]) -> Array[Int32] {
  let r = mlkem_poly_zero()
  for i in 0..<256 {
    r[i] = p[i]
  }
  mlkem_ntt(r)
  r
}

///|
/// Generate an ML-KEM-768 key pair from platform entropy. Raises when entropy is unavailable (fail-closed); never falls back to a weak PRNG.
pub fn mlkem768_keygen() -> (Bytes, Bytes) raise MlKemError {
  let seed = random_bytes(64) catch {
    _ =>
      raise MlKemRandomUnavailable(msg="no platform entropy for ML-KEM keygen")
  }
  mlkem768_keygen_from_seed(seed[:])
}

///|
/// Encapsulate: returns (32-byte shared secret, 1088-byte ciphertext).
pub fn mlkem768_encapsulate(pk : BytesView) -> (Bytes, Bytes) raise MlKemError {
  guard pk.length() == 1184 else {
    raise MlKemRandomUnavailable(msg="ML-KEM-768 pk must be 1184 bytes")
  }
  let m = random_bytes(32) catch {
    _ =>
      raise MlKemRandomUnavailable(msg="no platform entropy for ML-KEM encaps")
  }
  mlkem768_encapsulate_deterministic(pk, m[:])
}

///|
/// Deterministic encapsulation (`m` is supplied by the caller; only for test vectors and interop).
pub fn mlkem768_encapsulate_deterministic(
  pk : BytesView,
  m : BytesView,
) -> (Bytes, Bytes) {
  let h = sha3_256(pk)
  let gin = @buffer.Buffer()
  gin.write_bytesview(m)
  gin.write_bytesview(h[:])
  let g = sha3_512(gin.to_bytes()[:])
  let key = g[0:32]
  let r = g[32:64]
  let ct = mlkem_kpke_encrypt(pk, m, r[:])
  (key.to_owned(), ct)
}

///|
/// Decapsulate: **never raises**. A malformed ct/sk yields a 32-byte pseudorandom value instead (FIPS 203 implicit rejection).
/// The `c' == c` comparison runs in constant time (no early exit, no data-dependent branching).
pub fn mlkem768_decapsulate(sk : BytesView, ct : BytesView) -> Bytes {
  guard sk.length() == 2400 && ct.length() == 1088 else {
    // A bad length takes the same pseudorandom-output path, so a caller cannot tell the cases apart
    let fallback = @buffer.Buffer()
    fallback.write_bytesview(ct[:64])
    fallback.write_bytesview(sk[:64])
    return shake256(fallback.to_bytes()[:], 32)
  }
  let dk_pke = sk[0:1152]
  let ek = sk[1152:2336]
  let h = sk[2336:2368]
  let z = sk[2368:2400]
  let m = mlkem_kpke_decrypt(dk_pke, ct)
  let gin = @buffer.Buffer()
  gin.write_bytesview(m[:])
  gin.write_bytesview(h)
  let g = sha3_512(gin.to_bytes()[:])
  let key = g[0:32]
  let r = g[32:64]
  let ct2 = mlkem_kpke_encrypt(ek, m[:], r[:])
  if mlkem_bytes_eq(ct2[:], ct) {
    return key.to_owned()
  }
  // Implicit rejection: K = SHAKE256(z || c)
  let rej = @buffer.Buffer()
  rej.write_bytesview(z)
  rej.write_bytesview(ct)
  shake256(rej.to_bytes()[:], 32)
}

///|
/// Hybrid KEM combiner (PQ-03): two shared secrets plus a domain label produce a 32-byte session key.
///
/// K = HKDF-SHA256(ikm = ss_pq ‖ ss_cl, salt = "", info = label, 32)
/// Both secrets feed ikm, so breaking either one alone does not expose K (unless HKDF itself breaks); the label separates domains and
/// must be pinned by the specification (for example `b"moonseal-v1||0x04||hybrid"`); implementations must not invent their own.
pub fn hybrid_kem_combine(
  ss_pq : BytesView,
  ss_cl : BytesView,
  label : BytesView,
) -> Bytes raise CryptoError {
  guard ss_pq.length() > 0 && ss_cl.length() > 0 else {
    raise InvalidCrypto(msg="hybrid_kem_combine: empty shared secret")
  }
  let ikm = @buffer.Buffer()
  ikm.write_bytesview(ss_pq)
  ikm.write_bytesview(ss_cl)
  hkdf(SHA256::new(), ikm.to_bytes()[:], b"", label, 32)
}
