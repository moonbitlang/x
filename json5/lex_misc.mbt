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
fn read_char(ctx : ParseContext) -> Char? {
  if ctx.offset < ctx.end_offset {
    let c = ctx.input.code_unit_at(ctx.offset).to_int()
    ctx.offset += 1
    if c >= 0xD800 && c <= 0xDBFF && ctx.offset < ctx.end_offset {
      let c2 = ctx.input.code_unit_at(ctx.offset).to_int()
      match @unicode.utf16_pair_to_char(c, c2) {
        Some(ch) => {
          ctx.offset += 1
          return Some(ch)
        }
        _ => ()
      }
    }
    Some(Int32::unsafe_to_char(c))
  } else {
    None
  }
}

///|
fn lex_skip_whitespace(ctx : ParseContext) -> Unit raise ParseError {
  let input = ctx.input
  let end = ctx.end_offset
  let mut i = ctx.offset
  while i < end {
    let c = input.code_unit_at(i).to_int()
    if c == 32 || c == 10 || c == 13 || c == 9 || c == 11 || c == 12 {
      i += 1
      continue
    }
    if c == 47 {
      ctx.offset = i + 1
      lex_comment(ctx)
      i = ctx.offset
      continue
    }
    if c >= 0x80 &&
      !(c >= 0xD800 && c <= 0xDFFF) &&
      @unicode.non_ascii_whitespace.contains(Int32::unsafe_to_char(c)) {
      i += 1
      continue
    }
    break
  }
  ctx.offset = i
}

///|
fn lex_after_array_value(ctx : ParseContext) -> Token raise ParseError {
  lex_skip_whitespace(ctx)
  if ctx.offset < ctx.end_offset {
    let c = ctx.input.code_unit_at(ctx.offset).to_int()
    if c == 93 {
      ctx.offset += 1
      return RBracket
    }
    if c == 44 {
      ctx.offset += 1
      return Comma
    }
    invalid_char(ctx)
  } else {
    parse_error(InvalidEof)
  }
}

///|
fn lex_after_property_name(ctx : ParseContext) -> Token raise ParseError {
  lex_skip_whitespace(ctx)
  if ctx.offset < ctx.end_offset {
    let c = ctx.input.code_unit_at(ctx.offset).to_int()
    if c == 58 {
      ctx.offset += 1
      return Colon
    }
    invalid_char(ctx)
  } else {
    parse_error(InvalidEof)
  }
}

///|
fn lex_after_object_value(ctx : ParseContext) -> Token raise ParseError {
  lex_skip_whitespace(ctx)
  if ctx.offset < ctx.end_offset {
    let c = ctx.input.code_unit_at(ctx.offset).to_int()
    if c == 125 {
      ctx.offset += 1
      return RBrace
    }
    if c == 44 {
      ctx.offset += 1
      return Comma
    }
    invalid_char(ctx)
  } else {
    parse_error(InvalidEof)
  }
}

///|
fn lex_assert_char(ctx : ParseContext, c : Char) -> Unit raise ParseError {
  match read_char(ctx) {
    Some(c2) => if c == c2 { () } else { invalid_char(ctx, shift=-1) }
    None => parse_error(InvalidEof)
  }
}

///|
fn lex_comment(ctx : ParseContext) -> Unit raise ParseError {
  let input = ctx.input
  let end = ctx.end_offset
  if ctx.offset >= end {
    parse_error(InvalidEof)
  }
  let c = input.code_unit_at(ctx.offset).to_int()
  if c == 47 {
    let mut i = ctx.offset + 1
    while i < end {
      let ch = input.code_unit_at(i).to_int()
      if ch == 10 || ch == 13 || ch == 0x2028 || ch == 0x2029 {
        ctx.offset = i
        return ()
      }
      i += 1
    }
    ctx.offset = end
  } else if c == 42 {
    let mut i = ctx.offset + 1
    while i < end {
      if input.code_unit_at(i).to_int() == 42 {
        if i + 1 < end && input.code_unit_at(i + 1).to_int() == 47 {
          ctx.offset = i + 2
          return ()
        }
      }
      i += 1
    }
    ctx.offset = end
    parse_error(InvalidEof)
  } else {
    invalid_char(ctx)
  }
}
