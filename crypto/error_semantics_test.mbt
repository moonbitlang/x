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
/// Distinguishes the two failure modes a caller of `aes_gcm_decrypt` can see:
/// `DecryptFailed` for an authentication failure, `InvalidCrypto` for a
/// malformed argument.
fn gcm_failure_kind(
  ciphertext : BytesView,
  tag : BytesView,
) -> String {
  try {
    let _ = @crypto.aes_gcm_decrypt(
      b"\xfe\xff\xe9\x92\x86\x65\x73\x1c\x6d\x6a\x8f\x94\x67\x30\x83\x08", b"\xca\xfe\xba\xbe\xfa\xce\xdb\xad\xde\xca\xf8\x88",
      ciphertext, tag, b"\xfe\xed\xfa\xce\xde\xad\xbe\xef\xfe\xed\xfa\xce\xde\xad\xbe\xef\xab\xad\xda\xd2",
    )
    "decrypted"
  } catch {
    @crypto.DecryptFailed => "decrypt_failed"
    @crypto.InvalidCrypto(_) => "invalid"
  }
}

///|
test "tampered_tag_raises_decrypt_failed" {
  let kind = gcm_failure_kind(
    b"\x42\x83\x1e\xc2\x21\x77\x74\x24\x4b\x72\x21\xb7\x84\xd0\xd4\x9c\xe3\xaa\x21\x2f\x2c\x02\xa4\xe0\x35\xc1\x7e\x23\x29\xac\xa1\x2e\x21\xd5\x14\xb2\x54\x66\x93\x1c\x7d\x8f\x6a\x5a\xac\x84\xaa\x05\x1b\xa3\x0b\x39\x6a\x0a\xac\x97\x3d\x58\xe0\x91",
    b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00",
  )
  assert_eq(kind, "decrypt_failed")
}

///|
test "tampered_ciphertext_raises_the_same_payload_free_error" {
  let kind = gcm_failure_kind(
    b"\x43\x83\x1e\xc2\x21\x77\x74\x24\x4b\x72\x21\xb7\x84\xd0\xd4\x9c\xe3\xaa\x21\x2f\x2c\x02\xa4\xe0\x35\xc1\x7e\x23\x29\xac\xa1\x2e\x21\xd5\x14\xb2\x54\x66\x93\x1c\x7d\x8f\x6a\x5a\xac\x84\xaa\x05\x1b\xa3\x0b\x39\x6a\x0a\xac\x97\x3d\x58\xe0\x91",
    b"\x5b\xc9\x4f\xbc\x32\x21\xa5\xdb\x94\xfa\xe9\x5a\xe7\x12\x1a\x47",
  )
  // Same verdict whether the tag or the ciphertext was modified, so the error
  // itself leaks nothing about which input was tampered with.
  assert_eq(kind, "decrypt_failed")
}

///|
test "malformed_tag_raises_invalid_crypto" {
  let kind = gcm_failure_kind(
    b"\x42\x83\x1e\xc2\x21\x77\x74\x24\x4b\x72\x21\xb7\x84\xd0\xd4\x9c", b"\x00\x00\x00",
  )
  assert_eq(kind, "invalid")
}

///|
test "decrypt_failed_carries_no_payload" {
  // `DecryptFailed` has no fields, so a caller cannot stringify it into a
  // message that would distinguish tag mismatch from ciphertext mismatch.
  let raised = try {
    let _ = @crypto.aes_gcm_decrypt(
      b"\xfe\xff\xe9\x92\x86\x65\x73\x1c\x6d\x6a\x8f\x94\x67\x30\x83\x08", b"\xca\xfe\xba\xbe\xfa\xce\xdb\xad\xde\xca\xf8\x88",
      b"\x42\x83\x1e\xc2\x21\x77\x74\x24\x4b\x72\x21\xb7\x84\xd0\xd4\x9c\xe3\xaa\x21\x2f\x2c\x02\xa4\xe0\x35\xc1\x7e\x23\x29\xac\xa1\x2e\x21\xd5\x14\xb2\x54\x66\x93\x1c\x7d\x8f\x6a\x5a\xac\x84\xaa\x05\x1b\xa3\x0b\x39\x6a\x0a\xac\x97\x3d\x58\xe0\x91",
      b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00", b"",
    )
    false
  } catch {
    @crypto.DecryptFailed => true
    _ => false
  }
  assert_true(raised)
}
