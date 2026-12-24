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
test "multiplication at the signed limits permits representable products" {
  assert_eq(checked_mul_int64(@int64.MIN_VALUE, 1), @int64.MIN_VALUE)
  assert_eq(checked_mul_int64(@int64.MAX_VALUE, -1), -@int64.MAX_VALUE)
  assert_eq(checked_mul_int64(@int64.MIN_VALUE, 0), 0L)
}

///|
test "floor preserves both infinities and NaN" {
  let zero = 0.0
  assert_true(floor(1.0 / zero).is_pos_inf())
  assert_true(floor(-1.0 / zero).is_neg_inf())
  assert_true(floor(zero / zero).is_nan())
}
