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
test "signed products distinguish the positive and negative Int64 limits" {
  let half = 1L << 62
  for
    (a, b, fits) in [
      (0L, @int64.MIN_VALUE, true),
      (@int64.MIN_VALUE, 0L, true),
      (@int64.MIN_VALUE, 1L, true),
      (@int64.MIN_VALUE, -1L, false),
      (@int64.MAX_VALUE, 1L, true),
      (half, 2L, false),
      (-half, 2L, true),
      (half, -2L, true),
      (-half, -2L, false),
      (half + 1, -2L, false),
      (3037000499L, 3037000499L, true),
      (3037000500L, 3037000500L, false),
    ] {
    assert_eq(int64_product_fits(a, b), fits)
    assert_eq(int64_product_fits(b, a), fits)
  }
}

///|
test "continued fraction comparison handles exact quotients at either depth" {
  for
    (a, b, c, d) in [
      (1UL, 1UL, 3UL, 2UL),
      (2UL, 5UL, 1UL, 2UL),
      (3UL, 5UL, 2UL, 3UL),
    ] {
    assert_true(compare_positive_fractions(a, b, c, d) < 0)
    assert_true(compare_positive_fractions(c, d, a, b) > 0)
  }
  assert_eq(compare_positive_fractions(2, 4, 3, 6), 0)
}

///|
test "Int32 conversions check both bounds after reduction" {
  for
    (value, expected) in [
      (-2147483649N, None),
      (-2147483648N, Some(@int.MIN_VALUE)),
      (2147483647N, Some(@int.MAX_VALUE)),
      (2147483648N, None),
    ] {
    assert_eq((Integral::from_bigint(value) : Int32?), expected)
  }
  assert_true(new(@int.MIN_VALUE, -1) is None)
  assert_true(new(1, @int.MIN_VALUE) is None)
  assert_eq(new(2, @int.MIN_VALUE), new(-1, 1073741824))
}

///|
test "BigInt magnitudes retain all digits for either sign" {
  let large = 100000000000000000000000000000001N
  assert_eq(Integral::abs(-large), large)
  assert_eq(Integral::abs(large), large)
  assert_eq(Integral::abs(0N), 0N)
}

///|
test "fallback comparison preserves value when both signs are reversed" {
  // Exercise the defensive cross-product path before sign normalization.
  // Public constructors normally move the sign into the numerator.
  for (n, d) in [(3L, 2L), (-5L, 7L), (@int64.MAX_VALUE, 3L)] {
    let normalized = new(n, d).unwrap()
    let reversed : Rational64 = { numerator: -n, denominator: -d, }
    assert_eq(Compare::compare(normalized, reversed), 0)
    assert_eq(Compare::compare(reversed, normalized), 0)
  }
}

///|
test "zero prints without a denominator even before reduction" {
  let zero : Rational64 = { numerator: 0, denominator: 7, }
  assert_eq(Show::to_string(zero), "0")
}

///|
test "common divisor stops at a zero remainder" {
  assert_eq(gcd(15L, 0L), 15L)
  assert_eq(gcd(0L, 15L), 15L)
  assert_eq(gcd(42L, 30L), 6L)
}
