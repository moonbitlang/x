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

// The expectation comes from the compile-time platform of the test binary and,
// on js, from the runtime's own `process.platform`. It deliberately does not
// come from the CI-only `OS_PLATFORM` environment variable: that variable is
// absent on a developer machine, so the previous form of this file asserted
// `true == false` on any local Windows checkout and failed for a reason that had
// nothing to do with the code under test.
//
// The wasm targets are intentionally left uncovered: inside the guest there is no
// observable OS fact to compare against (`@env` is empty, and asking the host
// through the same unstable import the implementation uses would only assert
// `f() == f()`). That branch still reaches the public surface through
// `path.delimiter` / `path.sep`, which `path/path_test.mbt` asserts.

///|
#cfg(all(target="native", platform="windows"))
test "is_windows is true on a native windows build" {
  assert_true(@ffi.is_windows())
}

///|
#cfg(all(target="native", not(platform="windows")))
test "is_windows is false on a native non-windows build" {
  assert_false(@ffi.is_windows())
}

///|
#cfg(target="js")
extern "js" fn js_process_platform_is_windows() -> Bool =
  #|function () {
  #|  return typeof process !== "undefined" && process.platform === "win32";
  #|};

///|
#cfg(target="js")
test "is_windows agrees with process.platform on js" {
  assert_eq(@ffi.is_windows(), js_process_platform_is_windows())
}
