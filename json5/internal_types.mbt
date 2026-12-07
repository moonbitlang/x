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
priv struct ParseContext {
  mut offset : Int32
  input : String
  end_offset : Int32
}

///|
fn ParseContext::make(input : String) -> ParseContext {
  { offset: 0, input, end_offset: input.length(), }
}

///|
/// `ParseContext` is the target of `lexscan`: it scans `input` from `offset`
/// and writes the end of the match back to `offset`.
impl Scannable for ParseContext with fn scan_input(self) {
  self.input[:self.end_offset]
}

///|
impl Scannable for ParseContext with fn scan_cursor(self) {
  self.offset
}

///|
impl Scannable for ParseContext with fn set_scan_cursor(self, cursor) {
  self.offset = cursor
}

///|
priv enum Token {
  Null
  True
  False
  Number(Double)
  String(String)
  LBrace
  RBrace
  LBracket
  RBracket
  Comma
  Colon
}
