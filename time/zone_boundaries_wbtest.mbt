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
test "local zone errors omit an empty OS message" {
  let empty = LocalZoneError(2, context="read", message="")
  let detail = LocalZoneError(2, context="read", message="missing")
  assert_eq(empty.to_string(), "LocalZoneError(read, OS error 2)")
  assert_eq(detail.to_string(), "LocalZoneError(read: missing, OS error 2)")
}

///|
test "transition searches clip recorded and recurring changes to their scopes" {
  let spring = PlainDateTime::of(2024, 3, 10, hour=7).to_unix_second()
  let autumn = PlainDateTime::of(2024, 11, 3, hour=6).to_unix_second()
  let middle = PlainDateTime::of(2024, 7, 1).to_unix_second()
  let rule = eastern_windows_rule()
  let data : ZoneData = {
    offsets: [utc_offset, ZoneOffset::of(hours=1)],
    transitions: [(middle, 1)],
    past: Some((spring + 1, rule)),
    future: Some((autumn - 1, rule)),
  }
  assert_eq(data.transitions_near(2024, spring, autumn), [
    spring,
    spring + 1,
    middle,
    autumn - 1,
    autumn,
  ])
  assert_eq(data.transitions_near(2024, middle, middle), [middle])
  assert_eq(data.transitions_near(2024, spring, spring), [spring])
  assert_eq(data.transitions_near(2024, autumn, autumn), [autumn])
  // The historical table takes precedence over both seasonal changes.
  let recorded = {
    ..data,
    past: Some((spring - 1, rule)),
    future: Some((autumn + 1, rule)),
  }
  assert_eq(recorded.transitions_near(2024, spring, autumn), [middle])
}

///|
test "dated Windows records resolve skipped and repeated January midnights" {
  let plus_one = ZoneOffset::of(hours=1)
  let plus_two = ZoneOffset::of(hours=2)
  // Local January 1, 1970 has wall-clock value zero.
  let skipped = WindowsRecord::Dated(utc_offset, [(-1800L, plus_one)])
  assert_eq(skipped.year_boundary(1970), -1800L)
  let repeated = WindowsRecord::Dated(plus_one, [(-1800L, utc_offset)])
  assert_eq(repeated.year_boundary(1970), 0L)
  let later = WindowsRecord::Dated(plus_one, [(7200L, plus_two)])
  assert_eq(later.year_boundary(1970), -3600L)
}

///|
test "Windows absolute transition dates validate month lengths and end of day" {
  let jan1 = { ..windows_no_date, year: 1970, month: 1, day: 1, second: 17, }
  assert_true(jan1.to_transition() is Some(Once(17L)))
  let end = { ..jan1, hour: 23, minute: 59, second: 59, millisecond: 999, }
  assert_true(end.to_transition() is Some(Once(86400L)))
  for
    invalid in [
      { ..jan1, month: 2, day: 29, },
      { ..end, hour: 22, },
      { ..end, minute: 58, },
      { ..end, second: 58, },
      { ..end, millisecond: 998, },
    ] {
    @test.assert_raise(() => invalid.to_transition())
  }
}

///|
test "fixed Windows records expose numeric abbreviations even at UTC" {
  for (bias, expected) in [(0, "+00"), (-330, "+05:30"), (300, "-05:00")] {
    let info = {
      ..eastern_windows_record,
      bias,
      standard_date: windows_no_date,
      daylight_date: windows_no_date,
    }
    let zone = Zone::from_windows_rules("Fixed", None, [info])
    assert_eq(zone.lookup_offset(0).abbreviation(), expected)
    assert_true(zone.is_fixed())
    let data = zone.stored_data()
    assert_true(data.transitions.is_empty())
    assert_true(data.past is None && data.future is None)
  }
}

///|
test "Windows year boundary markers do not add duplicate seasonal transitions" {
  let all_year : WindowsRule = {
    standard: ZoneOffset::of(hours=-5),
    daylight: ZoneOffset::of(hours=-4, dst=true),
    start: YearBoundary,
    end: YearBoundary,
  }
  let january = PlainDateTime::of(2024, 1, 1).to_unix_second()
  assert_true(all_year.offset_in_year(2024, january).is_dst())
  assert_eq(all_year.year_boundary(2024), january + 4 * 3600)
  assert_eq(Recurring::Windows(all_year).transitions_near(2024), [
    PlainDateTime::of(2023, 1, 1, hour=4).to_unix_second(),
    january + 4 * 3600,
    PlainDateTime::of(2025, 1, 1, hour=4).to_unix_second(),
  ])
  let early_end = {
    ..all_year,
    end: MonthWeekDay(month=3, week=1, weekday=0, second=0),
  }
  assert_false(early_end.ending_offset(2023).is_dst())
  assert_eq(early_end.year_boundary(2024), january + 5 * 3600)
}

///|
#cfg(target="js")
test "JS host and stored zones distinguish fixed offsets from changing rules" {
  let host = get_js_timezone(id="UTC").to_zone()
  assert_false(host.is_fixed())
  assert_true(utc_zone.is_fixed())
  let zone : Zone = {
    id: "history",
    rules: Stored({
      offsets: [utc_offset],
      transitions: [],
      past: Some((0L, Fixed(utc_offset))),
      future: None,
    }),
  }
  assert_true(zone.is_fixed())
  let seasonal : Zone = {
    id: "seasonal",
    rules: Stored({
      offsets: [utc_offset],
      transitions: [],
      past: None,
      future: Some((0L, eastern_windows_rule())),
    }),
  }
  assert_false(seasonal.is_fixed())
  let historical : Zone = {
    id: "historical",
    rules: Stored({
      offsets: [utc_offset, ZoneOffset::of(hours=1)],
      transitions: [(0L, 1)],
      past: None,
      future: None,
    }),
  }
  assert_false(historical.is_fixed())
}

///|
test "overlapping gaps choose the nearest adjustment in each direction" {
  // Hours relative to the Unix epoch. The forward jumps at -2 and 0
  // both skip midnight. The two backward jumps are not gaps.
  let zone : Zone = {
    id: "Overlapping gaps",
    rules: Stored({
      offsets: [-1, -2, 3, -3, 1].map(h => ZoneOffset::of(hours=h)),
      transitions: [(-10800L, 1), (-7200L, 2), (-3600L, 3), (0L, 4)],
      past: None,
      future: None,
    }),
  }
  let midnight = PlainDateTime::of(1970, 1, 1)
  // The two gaps project to local hours -5 and -4, or +3 and +4.
  for
    (policy, instant, wall) in [
      (Disambiguation::Earlier, -3600L, -14400L),
      (Later, 7200L, 10800L),
      (Compatible, 7200L, 10800L),
    ] {
    let value = ZonedDateTime::from_plain(
      midnight,
      zone~,
      disambiguation=policy,
    )
    assert_eq(value.to_unix_second(), instant)
    assert_eq(value.datetime.to_unix_second(), wall)
  }
  @test.assert_raise(() => {
    ZonedDateTime::from_plain(midnight, zone~, disambiguation=Reject)
  })
}

///|
test "UTC formatting requires both the UTC label and UTC rules" {
  let renamed = fixed_zone("Greenwich", 0)
  let shifted = fixed_zone("UTC", 3600)
  assert_false(renamed == utc_zone)
  assert_false(shifted == utc_zone)
  for
    (zone, suffix) in [
      (utc_zone, "Z"),
      (renamed, "Z[UTC]"),
      (shifted, "+01:00[UTC]"),
    ] {
    let value = ZonedDateTime::from_unix_second(0, zone~)
    assert_true(value.to_string().has_suffix(suffix))
  }
}

///|
test "an empty recorded interval falls back to UTC between two rules" {
  let data : ZoneData = {
    offsets: [],
    transitions: [],
    past: Some((-1L, Fixed(ZoneOffset::of(hours=-1)))),
    future: Some((1L, Fixed(ZoneOffset::of(hours=1)))),
  }
  assert_eq(data.lookup_offset(-2).seconds(), -3600)
  assert_eq(data.lookup_offset(-1), utc_offset)
  assert_eq(data.lookup_offset(0), utc_offset)
  assert_eq(data.lookup_offset(1).seconds(), 3600)
}

///|
test "offset component validation enforces the inclusive eighteen-hour limit" {
  assert_eq(create_id(0), "Z")
  for h in [-18, 18] {
    let sign = h / 18
    validate_offset(h, 0, 0)
    @test.assert_raise(() => validate_offset(h, sign, 0))
    @test.assert_raise(() => validate_offset(h, 0, sign))
  }
}

///|
test "a later clock change cannot move a skipped New Year midnight" {
  let record = WindowsRecord::Dated(utc_offset, [
    (-1800L, ZoneOffset::of(hours=1)),
    (5400L, ZoneOffset::of(hours=2)),
  ])
  assert_eq(record.year_boundary(1970), -1800L)
}

///|
test "a Windows year begins at midnight under the preceding year's final offset" {
  // In 2024 the first Monday precedes the first Sunday. In 2026 the
  // order is reversed, so the end-of-year offsets differ.
  let rule : WindowsRule = {
    standard: utc_offset,
    daylight: ZoneOffset::of(hours=1, dst=true),
    start: MonthWeekDay(month=1, week=1, weekday=0, second=0),
    end: MonthWeekDay(month=1, week=1, weekday=1, second=0),
  }
  assert_eq(
    rule.year_boundary(2025),
    PlainDateTime::of(2024, 12, 31, hour=23).to_unix_second(),
  )
  // Negative daylight saving leaves an extra hour of 2023 after 00:00 UTC.
  // The first Sunday precedes the first Thursday only in 2023 here.
  let winter : WindowsRule = {
    standard: utc_offset,
    daylight: ZoneOffset::of(hours=-1, dst=true),
    start: MonthWeekDay(month=1, week=1, weekday=4, second=0),
    end: MonthWeekDay(month=1, week=1, weekday=0, second=0),
  }
  let boundary = PlainDateTime::of(2024, 1, 1, hour=1).to_unix_second()
  assert_eq(winter.lookup_offset(boundary - 1).seconds(), -3600)
  assert_eq(winter.lookup_offset(boundary).seconds(), 0)
}

///|
test "Windows absolute dates stay inside the chosen record's calendar window" {
  let fixed = {
    ..eastern_windows_record,
    daylight_date: windows_no_date,
    standard_date: windows_no_date,
  }
  let dated = {
    ..eastern_windows_record,
    daylight_date: {
      ..windows_no_date,
      year: 2024,
      month: 3,
      day: 10,
      hour: 2,
    },
    standard_date: {
      ..windows_no_date,
      year: 2024,
      month: 11,
      day: 3,
      hour: 2,
    },
  }
  let summer = PlainDateTime::of(2024, 7, 1).to_unix_second()
  // The dated rule belongs to 2023. The next record disables DST in 2024.
  let bounded = Zone::from_windows_rules("Bounded", Some(2023), [dated, fixed])
  assert_eq(bounded.lookup_offset(summer).seconds(), -18000)
  let sole = Zone::from_windows_rules("One year", None, [dated])
  assert_eq(sole.lookup_offset(summer).seconds(), -14400)
  let data = sole.stored_data()
  // One leading year is retained because UTC and local years can differ.
  let first = PlainDateTime::of(2023, 1, 1, hour=5).to_unix_second()
  assert_eq(data.past.map(pair => pair.0), Some(first))
  assert_eq(data.transitions.map(pair => pair.0), [
    first,
    PlainDateTime::of(2024, 3, 10, hour=7).to_unix_second(),
    PlainDateTime::of(2024, 11, 3, hour=6).to_unix_second(),
  ])
  let extended = Zone::from_windows_rules("Extended", Some(2020), [dated])
  let start = PlainDateTime::of(2020, 1, 1, hour=5).to_unix_second()
  assert_eq(extended.stored_data().past.map(pair => pair.0), Some(start))
}

///|
test "only a year-specific January 1 end becomes a permanent boundary marker" {
  let january = { ..windows_no_date, month: 1, day: 1, weekday: 0, }
  let info = { ..eastern_windows_record, standard_date: january, }
  // The first Sunday was January 1 in 2023 but January 7 in 2024.
  let current = Zone::from_windows_rules("Recurring", None, [info])
  let annual = Zone::from_windows_rules("Annual", Some(2023), [info])
  let second = PlainDateTime::of(2024, 1, 3).to_unix_second()
  assert_true(current.lookup_offset(second).is_dst())
  assert_false(annual.lookup_offset(second).is_dst())
  // A rule without a year range must not use year zero's January 1 (Saturday).
  let saturday = { ..info, standard_date: { ..january, weekday: 6, }, }
  let recurring = Zone::from_windows_rules("Saturday", None, [saturday])
  let end = PlainDateTime::of(2024, 1, 6, hour=4).to_unix_second()
  assert_true(recurring.lookup_offset(end - 1).is_dst())
  assert_false(recurring.lookup_offset(end).is_dst())
}

///|
test "mixed Windows rules resume at the next annual event in UTC order" {
  let sunday = { ..windows_no_date, month: 1, day: 1, weekday: 0, }
  let once = {
    ..windows_no_date,
    year: 2022,
    month: 12,
    day: 31,
    hour: 23,
    minute: 30,
  }
  let winter : WindowsTimeZoneInfo = {
    bias: 0,
    standard_bias: 0,
    daylight_bias: 60,
    daylight_date: sunday,
    standard_date: once,
  }
  let summer = {
    ..winter,
    daylight_bias: -60,
    daylight_date: once,
    standard_date: sunday,
  }
  // In both cases the first Sunday in January 2023 precedes the one-off
  // event by thirty minutes in UTC. The next occurrence is January 7, 2024.
  let january = PlainDateTime::of(2023, 1, 1).to_unix_second()
  let next = PlainDateTime::of(2024, 1, 7).to_unix_second()
  for
    (record, change, next_event, before, during) in [
      (winter, january + 1800, next, -3600, 0),
      (summer, january - 1800, next - 3600, 0, 3600),
    ] {
    for first in [None, Some(2022)] {
      let zone = Zone::from_windows_rules("New Year", first, [record])
      assert_eq(zone.lookup_offset(0).seconds(), before)
      assert_eq(zone.lookup_offset(change - 1).seconds(), before)
      assert_eq(zone.lookup_offset(change).seconds(), during)
      assert_eq(zone.lookup_offset(next_event - 1).seconds(), during)
      assert_eq(zone.lookup_offset(next_event).seconds(), before)
      assert_eq(zone.lookup_offset(next + 366 * 86400).seconds(), before)
    }
  }
}
