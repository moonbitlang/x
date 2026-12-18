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
#unsafe_skip_stub_check
#borrow(path)
fn make_access_job(path : String, path_len : Int32, access : Int32) -> FileJob = "moonbitlang/async" "thread_pool/make_access_job"

///|
// The legacy host bindings replace unpaired UTF-16 surrogates. The job ABI
// requires valid UTF-16 on Unix and passes code units through on Windows.
fn wasm_query_path(path : String) -> String {
  if path.any(c => c.to_int().is_surrogate()) {
    String::from_iter(
      path.iter().map(c => c.to_int().to_char().unwrap_or('\uFFFD')),
    )
  } else {
    path
  }
}

///|
fn path_exists_internal(path : String) -> Bool {
  guard !path.contains("\u0000") else { return false }
  let path = wasm_query_path(path)
  for ;; {
    let job = make_access_job(path, path.length(), 0) // F_OK
    defer job.free()
    job.run()
    let error = job.err()
    if file_host_is_unix && error == UNIX_EINTR {
      continue
    }
    break error == 0
  }
}

///|
// On Windows, kind can report SymLink for reparse points that the host's
// metadata predicates classify as files or directories.
fn is_file_internal(path : String) -> Bool raise IOError {
  if is_windows() {
    return wasm_path_predicate(path, is_file_ffi)
  }
  kind(wasm_query_path(path)) is Regular
}

///|
fn is_dir_internal(path : String) -> Bool raise IOError {
  if is_windows() {
    return wasm_path_predicate(path, is_dir_ffi)
  }
  kind(wasm_query_path(path)) is Directory
}

///|
#unsafe_skip_stub_check
fn invalid_parent_fd() -> FileHandle = "moonbitlang/async" "fd_util/invalid_fd"

///|
#unsafe_skip_stub_check
#borrow(path)
fn make_path_stat_job(
  path : String,
  path_len : Int32,
  request : UInt32,
  buf_len : Int32,
  parent : FileHandle,
  follow_symlink : Bool,
) -> FileJob = "moonbitlang/async" "thread_pool/make_statx_job"

///|
// The host copies bytes into linear memory. An Int64 array gives us aligned
// little-endian words; the ABI takes its capacity in bytes.
#unsafe_skip_stub_check
#borrow(fields)
fn FileJob::copy_stat_words(
  self : FileJob,
  fields : FixedArray[Int64],
  len : Int32,
) -> Unit = "moonbitlang/async" "thread_pool/get_stat_result"

///|
fn is_windows() -> Bool {
  !file_host_is_unix
}

///|
fn stat_by_path(
  path : StringView,
  request : UInt32,
  follow_symlink : Bool,
  fields : FixedArray[Int64],
) -> UInt32 raise IOError {
  let path = path.to_owned()
  let len = fields.length() * 8
  for ;; {
    let job = make_path_stat_job(
      path,
      path.length(),
      request,
      len,
      invalid_parent_fd(),
      follow_symlink,
    )
    defer job.free()
    job.run()
    let error = job.err()
    if file_host_is_unix && error == UNIX_EINTR {
      continue
    }
    guard error == 0 else { raise file_error(error, "stat \{path}") }
    break job.stat_result(fields, len)
  }
}

///|
fn FileHandle::stat(
  self : FileHandle,
  request : UInt32,
  fields : FixedArray[Int64],
  context~ : String = "fstat",
) -> UInt32 raise {
  let len = fields.length() * 8
  for ;; {
    let job = make_stat_job(self, request~, len~)
    defer job.free()
    job.run()
    let error = job.err()
    if file_host_is_unix && error == UNIX_EINTR {
      continue
    }
    guard error == 0 else { raise @os_error.from_errno(error, context~) }
    break job.stat_result(fields, len)
  }
}

///|
fn FileJob::stat_result(
  self : FileJob,
  fields : FixedArray[Int64],
  len : Int32,
) -> UInt32 raise IOError {
  self.copy_stat_words(fields, len)
  guard fields[0].to_int() == len else {
    raise IOError("stat: invalid result length")
  }
  (fields[0] >> 32).to_uint()
}
