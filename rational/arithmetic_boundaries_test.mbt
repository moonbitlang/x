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
test "division and reciprocals preserve a positive reduced denominator" {
  let left = @rational.new(5L, 7L).unwrap()
  for sign in [-1L, 1L] {
    let right = @rational.new(sign * 2, 3L).unwrap()
    let quotient = @rational.new(sign * 15, 14L).unwrap()
    let reciprocal = @rational.new(sign * 3, 2L).unwrap()
    assert_eq(left / right, quotient)
    assert_eq(left.div_checked(right), quotient)
    assert_eq(right.reciprocal(), reciprocal)
    assert_eq(right.reciprocal_checked(), reciprocal)
    assert_eq(right * reciprocal, @rational.new(1L, 1L).unwrap())
  }
}

///|
test "Int32 comparison widens products before comparing nearby fractions" {
  let lo = @rational.new(2147483645, 2147483646).unwrap()
  let hi = @rational.new(2147483646, 2147483647).unwrap()
  assert_true(lo < hi)
  assert_true(hi > lo)
  assert_true(-hi < -lo)
}

///|
test "very large fractions compare exactly on either side of a half" {
  let half = @rational.new(1L, 2L).unwrap()
  let below = @rational.new(4611686018427387903L, 9223372036854775807L).unwrap()
  let above = @rational.new(4611686018427387904L, 9223372036854775807L).unwrap()
  assert_true(below < half)
  assert_true(above > half)
  assert_true(-below > -half)
  assert_true(-above < -half)
}

///|
test "from_double keeps a close approximation when the next denominator would overflow" {
  // These continued fractions reach the Int64 bound in the multiplication
  // and in the addition of the previous denominator, respectively.
  for value in [0.05452661525578313, 0.0009119944263093619] {
    let fraction = @rational.from_double(value)
    let actual = fraction.numerator().to_double() /
      fraction.denominator().to_double()
    assert_true(fraction.denominator() > 0)
    assert_true((actual - value).abs() < value * 1.0e-15)
  }
}

///|
test "truncation keeps the sign and discards only the fractional part" {
  for (n, expected) in [(-7N, -2N), (-1N, 0N), (0N, 0N), (7N, 2N)] {
    let value = @rational.new(n, 3N).unwrap()
    assert_eq(value.trunc(), expected)
  }
}

///|
test "Int32 truncation does not negate the minimum numerator" {
  let value = @rational.new(-2147483648, 3).unwrap()
  assert_eq(value.trunc(), -715827882)
  assert_eq(value.trunc(), value.ceil())
}

///|
test "Int64 truncation does not negate the minimum numerator" {
  let value = @rational.new(-9223372036854775808L, 3L).unwrap()
  assert_eq(value.trunc(), -3074457345618258602L)
  assert_eq(value.trunc(), value.ceil())
}

///|
test "Rational32 arithmetic avoids intermediate overflow and divide by zero" {
  let one = @rational.new(1, 1).unwrap()
  // 1/2^16 + (2^16 - 1)/2^16 = 1 (raw cross-products wrap to 0/0 in Int32)
  let a : @rational.Rational32 = @rational.new(1, 65536).unwrap()
  let b : @rational.Rational32 = @rational.new(65535, 65536).unwrap()
  assert_eq(a + b, one)
  assert_eq(b - -a, one)
  // 1/2^30 + 3/2^30 = 1/2^28
  assert_eq(
    @rational.new(1, 1 << 30).unwrap() + @rational.new(3, 1 << 30).unwrap(),
    @rational.new(1, 1 << 28).unwrap(),
  )
  // 1/2^16 + 3/2^16 = 1/2^14 (previously produced invalid 1/0)
  let sum = @rational.new(1, 65536).unwrap() + @rational.new(3, 65536).unwrap()
  assert_eq(sum, @rational.new(1, 16384).unwrap())
  assert_true(sum.denominator() > 0)
  // Mul / Div with large coprime cancellation
  let x : @rational.Rational32 = @rational.new(65536, 3).unwrap()
  let y : @rational.Rational32 = @rational.new(3, 65536).unwrap()
  assert_eq(x * y, one)
  assert_eq(x / x, one)
  assert_eq(x.div_checked(x), one)
  assert_eq(-x / x, @rational.new(-1, 1).unwrap())
}

///|
test "Rational64 arithmetic avoids intermediate overflow and divide by zero" {
  let one = @rational.new(1L, 1L).unwrap()
  let a : @rational.Rational64 = @rational.new(1L, 4294967296L).unwrap()
  let b : @rational.Rational64 = @rational.new(4294967295L, 4294967296L).unwrap()
  assert_eq(a + b, one)
  assert_eq(b - -a, one)
  assert_eq(
    @rational.new(1L, 1L << 62).unwrap() + @rational.new(3L, 1L << 62).unwrap(),
    @rational.new(1L, 1L << 60).unwrap(),
  )
  let x : @rational.Rational64 = @rational.new(4294967296L, 3L).unwrap()
  let y : @rational.Rational64 = @rational.new(3L, 4294967296L).unwrap()
  assert_eq(x * y, one)
  assert_eq(x / x, one)
  assert_eq(x.div_checked(x), one)
}

///|
#panic
test "panic Rational32 mul overflows unrepresentable result" {
  let big : @rational.Rational32 = @rational.new(65536, 1).unwrap()
  ignore(big * big)
}

///|
#panic
test "panic Rational32 div overflows unrepresentable result" {
  let big : @rational.Rational32 = @rational.new(65536, 1).unwrap()
  let small : @rational.Rational32 = @rational.new(1, 65536).unwrap()
  ignore(big / small)
}
