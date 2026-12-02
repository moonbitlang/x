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
fn lex_value(
  ctx : ParseContext,
  allow_rbracket~ : Bool = false,
) -> Token raise ParseError {
  for ;; {
    lexscan ctx with longest {
      re"^[\t\u000B\u000C \n\r\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF]" =>
        continue
      re"^//[^\n\r\u2028\u2029]*" => continue
      re"^/[*]([^*]|[*]+[^*/])*[*]+/" => continue
      re"^/[*]([^*]|[*]+[^*/])*[*]*$" => parse_error(InvalidEof)
      re"^[{]" => return LBrace
      re"^\[" => return LBracket
      re"^\]" =>
        if allow_rbracket {
          return RBracket
        } else {
          invalid_char(ctx, shift=-1)
        }
      re"^null" => return Null
      re"^true" => return True
      re"^false" => return False
      re"^\+?0[xX]" => return Number(lex_hexadecimal(ctx, neg=false))
      re"^-0[xX]" => return Number(lex_hexadecimal(ctx, neg=true))
      re"^[+\-]?((0|[1-9][0-9]*)(\.[0-9]*)?|\.[0-9]+)([eE][+\-]?[0-9]+)?" as lit => {
        let n = lex_number_end(
          ctx,
          lit.start_offset(),
          lit.start_offset() + lit.length(),
        )
        return Number(n)
      }
      re"^\+?Infinity" => return Number(@double.infinity)
      re"^-Infinity" => return Number(@double.neg_infinity)
      re"^[+\-]?NaN" => return Number(@double.not_a_number)
      re"^\"" => return String(lex_string(ctx, '"'))
      re"^'" => return String(lex_string(ctx, '\''))
      re"^." => no_valid_token(ctx)
      re"^$" => parse_error(InvalidEof)
    }
  }
}
