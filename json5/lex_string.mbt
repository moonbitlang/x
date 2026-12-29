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
fn lex_string(ctx : ParseContext, quote : Char) -> String raise ParseError {
  let input = ctx.input
  let end = ctx.end_offset
  let quote_u = quote.to_int()
  let mut start = ctx.offset
  let mut i = ctx.offset
  let mut buf : StringBuilder? = None
  while i < end {
    let c = input.code_unit_at(i).to_int()
    if c == quote_u {
      ctx.offset = i + 1
      match buf {
        None => return if i > start { input[start:i].to_owned() } else { "" }
        Some(b) => {
          if i > start {
            b.write_view(input[start:i])
          }
          return b.to_string()
        }
      }
    }
    if c == 10 || c == 13 {
      ctx.offset = i
      invalid_char(ctx)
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
      match read_char(ctx) {
        Some('\n' | '\u{2028}' | '\u{2029}') => ()
        Some('\r') =>
          if ctx.offset < end && input.code_unit_at(ctx.offset).to_int() == 10 {
            ctx.offset += 1
          }
        Some('b') => b.write_char('\b')
        Some('f') => b.write_char('\u{0C}')
        Some('n') => b.write_char('\n')
        Some('r') => b.write_char('\r')
        Some('t') => b.write_char('\t')
        Some('v') => b.write_char('\u{0B}')
        Some('\'') => b.write_char('\'')
        Some('"') => b.write_char('"')
        Some('\\') => b.write_char('\\')
        Some('0') => {
          if ctx.offset < end {
            let nxt = input.code_unit_at(ctx.offset).to_int()
            if nxt >= 48 && nxt <= 57 {
              invalid_char(ctx)
            }
          }
          b.write_char('\u{00}')
        }
        Some('x') => {
          let h = lex_hex_digits(ctx, 2)
          b.write_char(Int32::unsafe_to_char(h))
        }
        Some('u') => {
          let h = lex_hex_digits(ctx, 4)
          b.write_char(Int32::unsafe_to_char(h))
        }
        Some(ec) => {
          if ec is ('1'..<='9') {
            invalid_char(ctx, shift=-1)
          }
          b.write_char(ec)
        }
        None => parse_error(InvalidEof)
      }
      i = ctx.offset
      start = i
      continue
    }
    i += 1
  }
  ctx.offset = end
  parse_error(InvalidEof)
}

///|
fn lex_hex_digits(ctx : ParseContext, n : Int32) -> Int32 raise ParseError {
  let input = ctx.input
  let end = ctx.end_offset
  let mut i = ctx.offset
  let mut r = 0
  for _ in 0..<n {
    if i >= end {
      ctx.offset = i
      parse_error(InvalidEof)
    }
    let c = input.code_unit_at(i).to_int()
    i += 1
    if c >= 48 && c <= 57 {
      r = (r << 4) | (c - 48)
    } else if c >= 65 && c <= 70 {
      r = (r << 4) | (c - 55)
    } else if c >= 97 && c <= 102 {
      r = (r << 4) | (c - 87)
    } else {
      ctx.offset = i
      invalid_char(ctx, shift=-1)
    }
  }
  ctx.offset = i
  r
}
