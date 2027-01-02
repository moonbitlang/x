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
priv enum ParseFrame {
  Object(Map[String, Json], String)
  Array(Array[Json])
}

///|
pub fn parse(input : String) -> Json raise ParseError {
  let ctx = ParseContext::make(input)
  let val = parse_value(ctx)
  lex_skip_whitespace(ctx)
  if ctx.offset >= ctx.end_offset {
    val
  } else {
    invalid_char(ctx)
  }
}

///|
fn parse_value(ctx : ParseContext) -> Json raise ParseError {
  let stack : Array[ParseFrame] = []
  let mut tok = lex_value(ctx)
  for ;; {
    // Dispatch `tok`: either descend into a container or produce a completed `Json` value.
    let mut completed : Json = match tok {
      Null => Json::null()
      True => Json::boolean(true)
      False => Json::boolean(false)
      Number(n) => Json::number(n)
      String(s) => Json::string(s)
      LBrace => {
        let map = Map([])
        match lex_property_name(ctx) {
          RBrace => Json::object(map)
          String(name) => {
            match lex_after_property_name(ctx) {
              Colon => ()
              _ => abort("unreachable")
            }
            stack.push(Object(map, name))
            tok = lex_value(ctx)
            continue
          }
          _ => abort("unreachable")
        }
      }
      LBracket => {
        let vec = []
        let next = lex_value(ctx, allow_rbracket=true)
        match next {
          RBracket => Json::array(vec)
          _ => {
            stack.push(Array(vec))
            tok = next
            continue
          }
        }
      }
      _ => abort("unreachable")
    }
    // Deliver `completed` up the stack until we either need to parse another value or finish root.
    for ;; {
      match stack.pop() {
        None => return completed
        Some(Object(map, name)) => {
          map.set(name, completed)
          match lex_after_object_value(ctx) {
            Comma =>
              match lex_property_name(ctx) {
                RBrace => completed = Json::object(map)
                String(next_name) => {
                  match lex_after_property_name(ctx) {
                    Colon => ()
                    _ => abort("unreachable")
                  }
                  stack.push(Object(map, next_name))
                  tok = lex_value(ctx)
                  break
                }
                _ => abort("unreachable")
              }
            RBrace => completed = Json::object(map)
            _ => abort("unreachable")
          }
        }
        Some(Array(vec)) => {
          vec.push(completed)
          match lex_after_array_value(ctx) {
            Comma => {
              let next = lex_value(ctx, allow_rbracket=true)
              match next {
                RBracket => completed = Json::array(vec)
                _ => {
                  stack.push(Array(vec))
                  tok = next
                  break
                }
              }
            }
            RBracket => completed = Json::array(vec)
            _ => abort("unreachable")
          }
        }
      }
    }
  }
}
