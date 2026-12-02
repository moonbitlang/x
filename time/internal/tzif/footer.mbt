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
priv struct FooterParser {
  bytes : BytesView
  base : Int32
  version : Version
  mut pos : Int32
}

///|
/// `FooterParser` is the target of `lexscan`: it scans `bytes` from `pos`
/// and writes the end of the match back to `pos`.
impl @lexbuf.BytesScannable for FooterParser with fn scan_input(self) {
  self.bytes
}

///|
impl @lexbuf.BytesScannable for FooterParser with fn scan_cursor(self) {
  self.pos
}

///|
impl @lexbuf.BytesScannable for FooterParser with fn set_scan_cursor(
  self,
  cursor,
) {
  self.pos = cursor
}

///|
fn FooterParser::designation(self : FooterParser) -> String raise ParseError {
  let quoted = lexscan self {
    reb"^<" => true
    _ => false
  }
  let start = self.pos
  let taken = if quoted {
    lexscan self {
      reb"^[[:alnum:]\+\-]*" as name => name
    }
  } else {
    lexscan self {
      reb"^[[:alpha:]]*" as name => name
    }
  }
  guard self.pos - start >= 3 else {
    raise ParseError(
      self.base + start,
      "footer designation must contain at least three characters",
    )
  }
  if quoted {
    self.expect(b'>')
  }
  String::from_array([ for byte in taken => byte.to_int().unsafe_to_char() ])
}

///|
fn FooterParser::expect(
  self : FooterParser,
  byte : Byte,
) -> Unit raise ParseError {
  guard self.bytes.get(self.pos) == Some(byte) else {
    raise ParseError(self.base + self.pos, "unexpected footer delimiter")
  }
  self.pos += 1
}

///|
fn FooterParser::number(
  self : FooterParser,
  minimum : Int32,
  maximum : Int32,
) -> Int32 raise ParseError {
  let start = self.pos
  let digits = lexscan self {
    reb"^[[:digit:]]+" as digits => digits
    _ => b""
  }
  let mut value = 0
  for byte in digits {
    let digit = byte.to_int() - b'0'.to_int()
    guard value <= (maximum - digit) / 10 else {
      raise ParseError(self.base + start, "footer number out of range")
    }
    value = value * 10 + digit
    guard value <= maximum else {
      raise ParseError(self.base + start, "footer number out of range")
    }
  }
  guard digits.length() > 0 && value >= minimum else {
    raise ParseError(self.base + start, "missing or out-of-range footer number")
  }
  value
}

///|
fn FooterParser::clock(
  self : FooterParser,
  maximum_hour : Int32,
  signed : Bool,
) -> Int32 raise ParseError {
  let sign = if signed {
    lexscan self {
      reb"^-" => -1
      reb"^\+" => 1
      _ => 1
    }
  } else {
    1
  }
  let hours = self.number(0, maximum_hour)
  let minutes = lexscan self {
    reb"^:" => self.number(0, 59)
    _ => 0
  }
  let seconds = lexscan self {
    reb"^:" => self.number(0, 59)
    _ => 0
  }
  sign * (hours * 3600 + minutes * 60 + seconds)
}

///|
fn FooterParser::rule(self : FooterParser) -> Rule raise ParseError {
  let day = lexscan self {
    reb"^J" => JulianNoLeap(self.number(1, 365))
    reb"^M" => {
      let month = self.number(1, 12)
      self.expect(b'.')
      let week = self.number(1, 5)
      self.expect(b'.')
      let weekday = self.number(0, 6)
      MonthWeekDay(month~, week~, weekday~)
    }
    _ => DayOfYear(self.number(0, 365))
  }
  let time = lexscan self {
    reb"^/" => {
      let extended = self.version == V3 || self.version == V4
      self.clock(if extended { 167 } else { 24 }, extended)
    }
    _ => 7200
  }
  { day, time, }
}

///|
fn parse_footer(
  bytes : BytesView,
  base : Int32,
  version : Version,
) -> PosixTz raise ParseError {
  let parser : FooterParser = { bytes, base, version, pos: 0, }
  let standard_designation = parser.designation()
  // POSIX spells the offset to add to local time to obtain UT, the opposite
  // of the offset in each TZif local time type. Normalize that sign here.
  let standard_offset = -parser.clock(24, true)
  let daylight = if parser.pos == bytes.length() {
    None
  } else {
    let designation = parser.designation()
    let offset = match bytes.get(parser.pos) {
      Some(b'0'..<=b'9' | b'+' | b'-') => -parser.clock(24, true)
      _ => standard_offset + 3600
    }
    let rules = lexscan parser {
      reb"^," => {
        let start = parser.rule()
        parser.expect(b',')
        let end = parser.rule()
        Some((start, end))
      }
      _ => None
    }
    Some({ designation, offset, rules, })
  }
  guard parser.pos == bytes.length() else {
    raise ParseError(base + parser.pos, "trailing or invalid footer bytes")
  }
  { standard_designation, standard_offset, daylight, }
}
