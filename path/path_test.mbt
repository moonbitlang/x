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
test "debug" {
  let path : @path.Path = "a/b"
  debug_inspect(path, content="Path(\"a/b\")")
}

///|
test "Path::to_string" {
  let path : @path.Path = "a/b"
  inspect(path.to_string(), content="a/b")
}

///|
test "node-compatible top-level dispatch smoke" {
  if @path.sep == '/' {
    inspect(@path.Path::join("a", "/b"), content="a/b")
  } else {
    inspect(@path.Path::join("a", "\\b"), content="a\\b")
  }
  inspect(@path.Path::normalize(""), content=".")
  inspect(@path.Path::extname(".hidden"), content="")
}

///|
test "host paths use consistent rules for drive letters and backslashes" {
  let windows = @path.sep == '\\'
  assert_eq(@path.delimiter, if windows { ';' } else { ':' })
  let file : @path.Path = "C:\\src.dir\\README"
  assert_eq(file.is_absolute(), windows)
  if windows {
    assert_eq(file.basename(), "README")
    assert_eq(file.dirname().to_string(), "C:\\src.dir")
    assert_eq(file.extname(), "")
    assert_eq(@path.Path::normalize("a\\..\\b").to_string(), "b")
    assert_eq(
      @path.Path::relative("C:\\src\\sub\\b", base="C:\\src").to_string(),
      "sub\\b",
    )
    assert_eq(@path.Path::resolve("C:\\src\\..\\lib").to_string(), "C:\\lib")
  } else {
    assert_eq(file.basename(), "C:\\src.dir\\README")
    assert_eq(file.dirname().to_string(), ".")
    assert_eq(file.extname(), ".dir\\README")
    assert_eq(@path.Path::normalize("a\\..\\b").to_string(), "a\\..\\b")
    assert_eq(
      @path.Path::relative("/src/sub/b", base="/src").to_string(),
      "sub/b",
    )
    assert_eq(@path.Path::resolve("/src/../lib").to_string(), "/lib")
  }
}
