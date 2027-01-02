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
// Bound the number of retries so a broken rejection loop cannot hang the test.
priv struct CorpusSource {
  generator : @random.Rand
  mut remaining : Int32
}

///|
impl @random.Source for CorpusSource with fn next(self) {
  guard! self.remaining > 0
  self.remaining -= 1
  self.generator.uint64()
}

///|
test "benchmark character sampling skips surrogates but retains other scalars" {
  let seed = Bytes::make(32, b'a')
  let source : CorpusSource = {
    generator: @random.Rand::chacha8(seed~),
    remaining: 8192,
  }
  let sampled = @random.Rand(generator=source)
  let raw = @random.Rand::chacha8(seed~)
  let mut skipped = 0
  for _ in 0..<4096 {
    let code = raw.int(limit=UPPER)
    if code is (0xd800..<=0xdfff) {
      skipped += 1
      continue
    }
    assert_eq(random_chars(sampled).to_int(), code)
  }
  assert_true(skipped > 0)
}
