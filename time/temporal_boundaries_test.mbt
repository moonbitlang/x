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
test "minute and nanosecond arithmetic carry across midnight" {
  let time = @time.PlainTime::of(23, 47, 12, 345)
  let next = @time.PlainTime::of(0, 13, 12, 345)
  assert_eq(time.add_minutes(26), next)
  assert_eq(next.add_minutes(-26), time)
  let end = @time.PlainDateTime::of(
    2024,
    2,
    29,
    hour=23,
    minute=59,
    second=59,
    nanosecond=999999999,
  )
  let march = @time.PlainDateTime::of(2024, 3, 1)
  assert_eq(end.add_nanoseconds(1), march)
  assert_eq(march.add_nanoseconds(-1), end)
}

///|
test "a negative component makes a mixed period negative" {
  assert_true(@time.Period::of(years=1, months=-1, days=1).is_neg())
  assert_true(@time.Period::of(years=1, months=1, days=-1).is_neg())
  assert_false(@time.Period::of(days=1).is_neg())
}

///|
test "duration seconds must contain a number" {
  @test.assert_raise(() => (@string.FromStr::from_str("PTS") : @time.Duration))
  assert_eq(
    (@string.FromStr::from_str("PT.5S") : @time.Duration),
    @time.Duration::of(nanoseconds=500000000),
  )
}

///|
test "zone offset validates each component before converting hours to seconds" {
  for sign in [-1, 1] {
    assert_eq(@time.ZoneOffset::of(hours=sign * 18).seconds(), sign * 64800)
    for
      (hours, minutes, seconds) in [
        (sign, -sign, 0),
        (sign, 0, -sign),
        (sign * 18, 0, sign),
        // Multiplication by 3600 would wrap to zero in Int32.
        (sign * 1073741824, 0, 0),
      ] {
      @test.assert_raise(() => @time.ZoneOffset::of(hours~, minutes~, seconds~))
    }
  }
  assert_false(@time.ZoneOffset::of(hours=1).is_dst())
  let zero = @time.ZoneOffset::from_seconds(0, abbrev="GMT", dst=true)
  assert_eq(zero.abbreviation(), "UTC")
  assert_false(zero.is_dst())
}
