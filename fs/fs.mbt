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
#derive(Debug)
pub(all) suberror IOError {
  IOError(String)
}

///|
/// MoonBit byte buffers have signed 32-bit lengths.
#cfg(any(target="native", target="wasm", target="js"))
const MAX_FILE_BYTES : Int32 = 0x7fffffff

///|
/// Reads the content of a file specified by the given path and returns its
/// content as `Bytes`
///
/// # Parameters
///
/// - `path` : The path to the file to be read.
///
/// # Returns
///
/// - A `Bytes` representing the content of the file.
pub fn read_file_to_bytes(path : String) -> Bytes raise IOError {
  read_file_to_bytes_internal(path)
}

///|
fn check_encoding(encoding : String) -> Unit raise IOError {
  guard encoding == "utf8" else {
    raise IOError(
      "Unsupported encoding: \{encoding}, only utf8 is supported for now",
    )
  }
}

///|
/// Reads a file as UTF-8, replacing malformed sequences with U+FFFD.
/// Any encoding other than `"utf8"` raises `IOError` before the file is opened.
pub fn read_file_to_string(
  path : String,
  encoding~ : String = "utf8",
) -> String raise IOError {
  check_encoding(encoding)
  @utf8.decode_lossy(read_file_to_bytes(path))
}

///|
/// Writes a `Bytes` to a file at the specified path.
///
/// # Parameters
///
/// - `path` : The path to the file where the bytes will be written.
/// - `content` : A `Bytes` to be written to the file.
pub fn write_bytes_to_file(
  path : String,
  content : Bytes,
) -> Unit raise IOError {
  write_bytes_to_file_internal(path, content)
}

///|
/// Writes a string to a file as UTF-8.
/// Any encoding other than `"utf8"` raises `IOError` before the file is opened.
pub fn write_string_to_file(
  path : String,
  content : String,
  encoding~ : String = "utf8",
) -> Unit raise IOError {
  check_encoding(encoding)
  write_bytes_to_file(path, @utf8.encode(content))
}

///|
/// Returns `true` if the path exists. A failed lookup, including a permission
/// error, returns `false`. On Windows, Native checks the link itself.
pub fn path_exists(path : String) -> Bool {
  path_exists_internal(path)
}

///|
/// Reads the contents of a directory and returns a read-only view of filenames.
///
/// # Parameters
///
/// - `path` : The path to the directory to be read.
///
/// # Returns
///
/// - A view of strings representing the file names and directory names in the directory.
///   Use `to_owned()` to copy the view into a mutable array.
pub fn read_dir(path : String) -> ArrayView[String] raise IOError {
  read_dir_internal(path)
}

///|
/// Creates a directory at the specified path.
/// Note: nested directories are not supported for native backend
///
/// # Parameters
///
/// - `path` : The path where the directory should be created.
/// - `mode~` : The mode of the directory. Default is `777`.
pub fn create_dir(path : String) -> Unit raise IOError {
  create_dir_internal(path)
}

///|
/// Returns whether the path points to a directory. Raises `IOError` if the
/// lookup fails. On Windows, Native checks the directory attribute of the
/// entry itself, including reparse points.
pub fn is_dir(path : String) -> Bool raise IOError {
  is_dir_internal(path)
}

///|
/// Returns whether the path points to a regular file. Raises `IOError` if the
/// lookup fails. On Windows, Native treats any entry without the directory
/// attribute as a file, including reparse points.
pub fn is_file(path : String) -> Bool raise IOError {
  is_file_internal(path)
}

///|
/// Removes a directory at the specified path.
///
/// # Parameters
///
/// - `path` : The string path to the directory that needs to be removed.
pub fn remove_dir(path : String) -> Unit raise IOError {
  remove_dir_internal(path)
}

///|
/// Removes a file at the specified path.
///
/// # Parameters
///
/// - `path` : The path to the file that needs to be removed.
pub fn remove_file(path : String) -> Unit raise IOError {
  remove_file_internal(path)
}

///|
#deprecated
pub extend IOError with Debug::{to_repr}
