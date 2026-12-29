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
fn lex_hexadecimal(ctx : ParseContext, neg~ : Bool) -> Double raise ParseError {
  let input = ctx.input
  let end = ctx.end_offset
  if ctx.offset >= end {
    parse_error(InvalidEof)
  }
  let c = input.code_unit_at(ctx.offset).to_int()
  let d0 = if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 65 && c <= 70 {
    c - 55
  } else if c >= 97 && c <= 102 {
    c - 87
  } else {
    invalid_char(ctx)
  }
  let mut i = ctx.offset + 1
  let mut n = d0.to_double()
  while i < end {
    let ch = input.code_unit_at(i).to_int()
    if ch >= 48 && ch <= 57 {
      n = n * 16.0 + (ch - 48).to_double()
      i += 1
    } else if ch >= 65 && ch <= 70 {
      n = n * 16.0 + (ch - 55).to_double()
      i += 1
    } else if ch >= 97 && ch <= 102 {
      n = n * 16.0 + (ch - 87).to_double()
      i += 1
    } else {
      break
    }
  }
  ctx.offset = i
  if neg {
    -n
  } else {
    n
  }
}

///|
fn lex_number_end(
  ctx : ParseContext,
  start : Int32,
  end : Int32,
) -> Double raise ParseError {
  // parse_double already accepts a StringView; only materialize an
  // owned String for the error payload (the cold path). Saves one
  // allocation + memcpy per number on the happy path.
  let view = ctx.input[start:end]
  @string.parse_double(view) catch {
    _ =>
      parse_error(
        InvalidNumber(offset_to_position(ctx.input, start), view.to_owned()),
      )
  }
}
