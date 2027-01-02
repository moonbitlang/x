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
let exact_pow10 : FixedArray[Double] = [
  1.0, 1.0e1, 1.0e2, 1.0e3, 1.0e4, 1.0e5, 1.0e6, 1.0e7, 1.0e8, 1.0e9, 1.0e10, 1.0e11,
  1.0e12, 1.0e13, 1.0e14, 1.0e15, 1.0e16, 1.0e17, 1.0e18, 1.0e19, 1.0e20, 1.0e21,
  1.0e22,
]

///|
fn matches_ascii_literal(
  input : String,
  start : Int32,
  end : Int32,
  lit : String,
) -> Bool {
  let len = lit.length()
  if start + len > end {
    return false
  }
  for k in 0..<len {
    if input.code_unit_at(start + k) != lit.code_unit_at(k) {
      return false
    }
  }
  true
}

///|
fn lex_number_or_special(
  ctx : ParseContext,
  start : Int32,
) -> Token raise ParseError {
  let input = ctx.input
  let end = ctx.end_offset
  let first = input.code_unit_at(start).to_int()
  let has_sign = first == 45 || first == 43
  let neg = first == 45
  let mut j = if has_sign { start + 1 } else { start }
  if j >= end {
    ctx.offset = start + 1
    no_valid_token(ctx)
  }
  let c0 = input.code_unit_at(j).to_int()
  if has_sign {
    if c0 == 73 && matches_ascii_literal(input, j, end, "Infinity") {
      ctx.offset = j + 8
      return Number(if neg { @double.neg_infinity } else { @double.infinity })
    }
    if c0 == 78 && matches_ascii_literal(input, j, end, "NaN") {
      ctx.offset = j + 3
      return Number(@double.not_a_number)
    }
  }
  if c0 == 48 && j + 1 < end {
    let c1 = input.code_unit_at(j + 1).to_int()
    if c1 == 120 || c1 == 88 {
      ctx.offset = j + 2
      return Number(lex_hexadecimal(ctx, neg~))
    }
  }
  let mut acc = 0L
  let mut digits = 0
  let mut frac_digits = 0
  let mut has_dot = false
  let mut has_exp = false
  if c0 == 48 {
    digits = 1
    j += 1
  } else if c0 >= 49 && c0 <= 57 {
    while j < end {
      let d = input.code_unit_at(j).to_int()
      if d < 48 || d > 57 {
        break
      }
      if digits < 16 {
        acc = acc * 10L + (d - 48).to_int64()
      }
      digits += 1
      j += 1
    }
  } else if c0 == 46 {
    if j + 1 >= end {
      ctx.offset = start + 1
      no_valid_token(ctx)
    }
    let d1 = input.code_unit_at(j + 1).to_int()
    if d1 < 48 || d1 > 57 {
      ctx.offset = start + 1
      no_valid_token(ctx)
    }
    has_dot = true
    acc = (d1 - 48).to_int64()
    digits = 1
    frac_digits = 1
    j += 2
    while j < end {
      let d = input.code_unit_at(j).to_int()
      if d < 48 || d > 57 {
        break
      }
      if digits < 16 {
        acc = acc * 10L + (d - 48).to_int64()
      }
      digits += 1
      frac_digits += 1
      j += 1
    }
  } else {
    ctx.offset = start + 1
    no_valid_token(ctx)
  }
  if !has_dot && j < end && input.code_unit_at(j).to_int() == 46 {
    has_dot = true
    j += 1
    while j < end {
      let d = input.code_unit_at(j).to_int()
      if d < 48 || d > 57 {
        break
      }
      if digits < 16 {
        acc = acc * 10L + (d - 48).to_int64()
      }
      digits += 1
      frac_digits += 1
      j += 1
    }
  }
  if j < end {
    let ce = input.code_unit_at(j).to_int()
    if ce == 101 || ce == 69 {
      let mut k = j + 1
      if k < end {
        let cs = input.code_unit_at(k).to_int()
        if cs == 43 || cs == 45 {
          k += 1
        }
      }
      if k < end {
        let d0 = input.code_unit_at(k).to_int()
        if d0 >= 48 && d0 <= 57 {
          k += 1
          while k < end {
            let d = input.code_unit_at(k).to_int()
            if d < 48 || d > 57 {
              break
            }
            k += 1
          }
          has_exp = true
          j = k
        }
      }
    }
  }
  ctx.offset = j
  // Clinger's IEEE-754 exact fast path: both mantissa (<=15 digits < 2^53)
  // and 10^frac_digits (<=22) are exact in binary64, so a single division
  // produces the exact correctly-rounded IEEE-754 double.
  if !has_exp && digits <= 15 && frac_digits <= 22 {
    let mag = if frac_digits == 0 {
      acc.to_double()
    } else {
      acc.to_double() / exact_pow10[frac_digits]
    }
    let val = if neg { if acc == 0L { -0.0 } else { -mag } } else { mag }
    return Number(val)
  }
  Number(lex_number_end(ctx, start, j))
}

///|
fn lex_value(
  ctx : ParseContext,
  allow_rbracket~ : Bool = false,
) -> Token raise ParseError {
  let input = ctx.input
  let end = ctx.end_offset
  let mut i = ctx.offset
  while i < end {
    let c = input.code_unit_at(i).to_int()
    if c == 32 || c == 10 || c == 13 || c == 9 || c == 11 || c == 12 {
      i += 1
      continue
    }
    if c == 47 && i + 1 < end {
      let c2 = input.code_unit_at(i + 1).to_int()
      if c2 == 47 {
        i += 2
        while i < end {
          let ch = input.code_unit_at(i).to_int()
          if ch == 10 || ch == 13 || ch == 0x2028 || ch == 0x2029 {
            break
          }
          i += 1
        }
        continue
      }
      if c2 == 42 {
        i += 2
        let mut closed = false
        while i < end {
          if input.code_unit_at(i).to_int() == 42 &&
            i + 1 < end &&
            input.code_unit_at(i + 1).to_int() == 47 {
            i += 2
            closed = true
            break
          }
          i += 1
        }
        if !closed {
          ctx.offset = end
          parse_error(InvalidEof)
        }
        continue
      }
    }
    if c >= 0x80 &&
      !(c >= 0xD800 && c <= 0xDFFF) &&
      @unicode.non_ascii_whitespace.contains(Int32::unsafe_to_char(c)) {
      i += 1
      continue
    }
    break
  }
  if i >= end {
    ctx.offset = end
    parse_error(InvalidEof)
  }
  let c = input.code_unit_at(i).to_int()
  match c {
    123 => {
      ctx.offset = i + 1
      LBrace
    }
    91 => {
      ctx.offset = i + 1
      LBracket
    }
    93 =>
      if allow_rbracket {
        ctx.offset = i + 1
        RBracket
      } else {
        ctx.offset = i
        invalid_char(ctx)
      }
    34 => {
      ctx.offset = i + 1
      String(lex_string(ctx, '"'))
    }
    39 => {
      ctx.offset = i + 1
      String(lex_string(ctx, '\''))
    }
    116 =>
      if matches_ascii_literal(input, i, end, "true") {
        ctx.offset = i + 4
        True
      } else {
        ctx.offset = i + 1
        no_valid_token(ctx)
      }
    102 =>
      if matches_ascii_literal(input, i, end, "false") {
        ctx.offset = i + 5
        False
      } else {
        ctx.offset = i + 1
        no_valid_token(ctx)
      }
    110 =>
      if matches_ascii_literal(input, i, end, "null") {
        ctx.offset = i + 4
        Null
      } else {
        ctx.offset = i + 1
        no_valid_token(ctx)
      }
    73 =>
      if matches_ascii_literal(input, i, end, "Infinity") {
        ctx.offset = i + 8
        Number(@double.infinity)
      } else {
        ctx.offset = i + 1
        no_valid_token(ctx)
      }
    78 =>
      if matches_ascii_literal(input, i, end, "NaN") {
        ctx.offset = i + 3
        Number(@double.not_a_number)
      } else {
        ctx.offset = i + 1
        no_valid_token(ctx)
      }
    43 | 45 | 46 | 48 | 49 | 50 | 51 | 52 | 53 | 54 | 55 | 56 | 57 =>
      lex_number_or_special(ctx, i)
    _ => {
      ctx.offset = i + 1
      no_valid_token(ctx)
    }
  }
}
