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
#external
priv type FileJob

///|
#borrow(fields)
extern "C" fn file_stat_ffi(
  handle : FileHandle,
  request : UInt32,
  fields : FixedArray[Int64],
  len : Int32,
) -> Int32 = "moonbitlang_x_file_stat"

///|
fn FileHandle::stat(
  self : FileHandle,
  request : UInt32,
  fields : FixedArray[Int64],
) -> UInt32 raise {
  let error = file_stat_ffi(self, request, fields, fields.length() * 8)
  guard error == 0 else { raise @os_error.from_errno(error, context="fstat") }
  (fields[0] >> 32).to_uint()
}

///|
#cfg(platform="windows")
#external
priv type StatParent

///|
#cfg(not(platform="windows"))
type StatParent = Int32

///|
#cfg(platform="windows")
extern "C" fn invalid_parent_fd() -> StatParent = "moonbit_rt_get_invalid_handle"

///|
#cfg(not(platform="windows"))
fn invalid_parent_fd() -> StatParent {
  -1
}

///|
#owned(path, fields)
extern "C" fn make_path_stat_job(
  path : OsString,
  request : UInt32,
  fields : FixedArray[Int64],
  buf_len : Int32,
  parent : StatParent,
  follow_symlink : Bool,
) -> FileJob = "moonbit_rt_make_statx_job"

///|
extern "C" fn FileJob::run(self : FileJob) -> Unit = "moonbit_rt_run_job"

///|
extern "C" fn FileJob::err(self : FileJob) -> Int32 = "moonbit_rt_job_get_err"

///|
extern "C" fn FileJob::free(self : FileJob) -> Unit = "moonbit_rt_free_job"

///|
#cfg(platform="windows")
fn is_windows() -> Bool {
  true
}

///|
#cfg(not(platform="windows"))
fn is_windows() -> Bool {
  false
}

///|
fn FileJob::run_and_free(self : FileJob) -> Int32 {
  defer self.free()
  for ;; {
    self.run()
    let error = self.err()
    if !is_windows() && error == UNIX_EINTR {
      continue
    }
    break error
  }
}

///|
#cfg(not(platform="windows"))
#owned(path)
extern "C" fn make_access_job(path : OsString, access : Int32) -> FileJob = "moonbit_rt_make_access_job"

///|
#cfg(not(platform="windows"))
fn path_exists_internal(path : String) -> Bool {
  let job = make_access_job(OsString::from_string(path), 0) // F_OK
  job.run_and_free() == 0
}

///|
fn stat_by_path(
  path : StringView,
  request : UInt32,
  follow_symlink : Bool,
  fields : FixedArray[Int64],
) -> UInt32 raise IOError {
  let job = make_path_stat_job(
    OsString::from_string(path),
    request,
    fields,
    fields.length() * 8,
    invalid_parent_fd(),
    follow_symlink,
  )
  let error = job.run_and_free()
  guard error == 0 else { raise native_file_error(error, "stat \{path}") }
  (fields[0] >> 32).to_uint()
}
