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
fn is_ascii_ident_start(c : Int32) -> Bool {
  (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c == 95 || c == 36
}

///|
fn is_ascii_ident_continue(c : Int32) -> Bool {
  (c >= 97 && c <= 122) ||
  (c >= 65 && c <= 90) ||
  (c >= 48 && c <= 57) ||
  c == 95 ||
  c == 36
}

///|
fn lex_property_name(ctx : ParseContext) -> Token raise ParseError {
  lex_skip_whitespace(ctx)
  if ctx.offset >= ctx.end_offset {
    parse_error(InvalidEof)
  }
  let c = ctx.input.code_unit_at(ctx.offset).to_int()
  if c == 125 {
    ctx.offset += 1
    return RBrace
  }
  if c == 34 {
    ctx.offset += 1
    return String(lex_string(ctx, '"'))
  }
  if c == 39 {
    ctx.offset += 1
    return String(lex_string(ctx, '\''))
  }
  if is_ascii_ident_start(c) {
    let start = ctx.offset
    ctx.offset = start + 1
    return String(lex_ident(ctx, start))
  }
  if c == 92 {
    ctx.offset += 1
    lex_assert_char(ctx, 'u')
    let ch_i = lex_hex_digits(ctx, 4)
    let ch = Int32::unsafe_to_char(ch_i)
    if ch is ('$' | '_' | 'a'..<='z' | 'A'..<='Z' | '0'..<='9') ||
      (ch > '\u{7f}' && @unicode.non_ascii_id_start.contains(ch)) {
      let buffer = StringBuilder()
      buffer.write_char(ch)
      return String(lex_ident(ctx, ctx.offset, buffer~))
    } else {
      parse_error(
        InvalidIdentEscape(offset_to_position(ctx.input, ctx.offset - 6)),
      )
    }
  }
  match read_char(ctx) {
    Some(ch) => {
      if ch > '\u{7f}' && @unicode.non_ascii_id_start.contains(ch) {
        let start = if ch.to_int() > 0xFFFF {
          ctx.offset - 2
        } else {
          ctx.offset - 1
        }
        return String(lex_ident(ctx, start))
      }
      invalid_char(ctx, shift=-1)
    }
    None => parse_error(InvalidEof)
  }
}

///|
fn lex_ident(
  ctx : ParseContext,
  start : Int32,
  buffer? : StringBuilder,
) -> String raise ParseError {
  let input = ctx.input
  let end = ctx.end_offset
  let mut start = start
  let mut i = ctx.offset
  let mut buf = buffer
  while i < end {
    let c = input.code_unit_at(i).to_int()
    if is_ascii_ident_continue(c) {
      i += 1
      continue
    }
    if c == 92 {
      let b = match buf {
        Some(b) => b
        None => {
          let nb = StringBuilder(capacity=i - start + 16)
          buf = Some(nb)
          nb
        }
      }
      if i > start {
        b.write_view(input[start:i])
      }
      ctx.offset = i + 1
      lex_assert_char(ctx, 'u')
      let ch_i = lex_hex_digits(ctx, 4)
      let ch = Int32::unsafe_to_char(ch_i)
      if ch is ('$' | '_' | 'a'..<='z' | 'A'..<='Z' | '0'..<='9') ||
        (ch > '\u{7f}' && @unicode.non_ascii_id_continue.contains(ch)) {
        b.write_char(ch)
        i = ctx.offset
        start = i
        continue
      } else {
        parse_error(
          InvalidIdentEscape(offset_to_position(ctx.input, ctx.offset - 6)),
        )
      }
    }
    if c >= 0x80 {
      ctx.offset = i
      match read_char(ctx) {
        Some(ch) if ch > '\u{7f}' && @unicode.non_ascii_id_continue.contains(ch) => {
          i = ctx.offset
          continue
        }
        _ => break
      }
    }
    break
  }
  ctx.offset = i
  match buf {
    None => if i > start { input[start:i].to_owned() } else { "" }
    Some(b) => {
      if i > start {
        b.write_view(input[start:i])
      }
      b.to_string()
    }
  }
}
