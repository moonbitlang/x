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

// Mode and positioned-I/O conventions follow moonbitlang/async's fs.c and thread_pool.c
// at 6c3c4c886f63318e15450d15a4cd5d3016f09449.

#ifndef _WIN32
#define _FILE_OFFSET_BITS 64
#endif
#include "moonbit.h"
#include <stdint.h>
#include <errno.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#include <wchar.h>
typedef HANDLE native_file_handle;
// Win32 job errors use GetLastError codes.
static const int32_t io_retry_error = 0;
#else
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
typedef int native_file_handle;
static const int32_t io_retry_error = EINTR;
#endif

MOONBIT_FFI_EXPORT int64_t moonbitlang_x_file_open(
#ifdef _WIN32
    moonbit_string_t path,
#else
    moonbit_bytes_t path,
#endif
    int32_t mode, int32_t create_mode, int32_t append, int32_t permission,
    int32_t sync) {
#ifdef _WIN32
  static const DWORD access[] = {
      GENERIC_READ, GENERIC_WRITE, GENERIC_READ | GENERIC_WRITE};
  static const DWORD creation[] = {
      OPEN_EXISTING, TRUNCATE_EXISTING, OPEN_ALWAYS, CREATE_ALWAYS, CREATE_NEW};
  DWORD desired = access[mode];
  // Keep GENERIC_WRITE for TRUNCATE_EXISTING/CREATE_ALWAYS. Appending uses
  // WriteFile's atomic end-of-file offset instead of a seek followed by write.
  HANDLE handle = CreateFileW(
      (LPCWSTR)path, desired,
      FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL,
      creation[create_mode],
      FILE_ATTRIBUTE_NORMAL | (sync ? FILE_FLAG_WRITE_THROUGH : 0), NULL);
  if (handle == INVALID_HANDLE_VALUE) {
    return -(int64_t)GetLastError();
  }
  return (int64_t)(intptr_t)handle;
#else
  static const int access[] = {O_RDONLY, O_WRONLY, O_RDWR};
  static const int creation[] = {
      0, O_TRUNC, O_CREAT, O_CREAT | O_TRUNC, O_CREAT | O_EXCL};
  int flags = access[mode] | creation[create_mode] | O_CLOEXEC;
  if (append) flags |= O_APPEND;
#ifdef __APPLE__
  if (sync) flags |= O_SYNC;
#else
  if (sync == 1) flags |= O_DSYNC;
  if (sync == 2) flags |= O_SYNC;
#endif
  int fd;
  do {
    fd = open((const char *)path, flags, (mode_t)permission);
  } while (fd < 0 && errno == EINTR);
  return fd < 0 ? -(int64_t)errno : fd;
#endif
}

MOONBIT_EXPORT struct read_job *moonbit_rt_make_read_job(
    native_file_handle fd, char *buf, int offset, int len, int64_t position);
MOONBIT_EXPORT struct write_job *moonbit_rt_make_write_job(
    native_file_handle fd, char *buf, int offset, int len, int64_t position);
MOONBIT_EXPORT struct fsync_job *moonbit_rt_make_fsync_job(
    native_file_handle fd, int only_data);
MOONBIT_EXPORT void moonbit_rt_run_job(void *job);
MOONBIT_EXPORT int32_t moonbit_rt_job_get_err(void *job);
MOONBIT_EXPORT int32_t moonbit_rt_job_get_ret(void *job);
MOONBIT_EXPORT void moonbit_rt_free_job(void *job);

static int64_t run_file_job(void *job, int32_t retry_error) {
  int32_t error;
  do {
    moonbit_rt_run_job(job);
    error = moonbit_rt_job_get_err(job);
  } while (error != 0 && error == retry_error);
  int64_t result = error ? -(int64_t)(uint32_t)error : moonbit_rt_job_get_ret(job);
  moonbit_rt_free_job(job);
  return result;
}

// The FFI borrows the caller's buffer. Each job releases its own reference on free.
MOONBIT_FFI_EXPORT int64_t moonbitlang_x_file_read(int64_t handle,
    uint8_t *buffer, int32_t offset, int32_t len, int64_t position) {
  native_file_handle fd = (native_file_handle)(intptr_t)handle;
  moonbit_incref(buffer);
  struct read_job *job = moonbit_rt_make_read_job(fd, (char *)buffer, offset, len, position);
  return run_file_job(job, io_retry_error);
}

MOONBIT_FFI_EXPORT int64_t moonbitlang_x_file_write(int64_t handle,
    uint8_t *buffer, int32_t offset, int32_t len, int64_t position) {
  native_file_handle fd = (native_file_handle)(intptr_t)handle;
#ifdef _WIN32
  if (position == -1) {
    // The job uses the current position for negative offsets. Append atomically at EOF.
    OVERLAPPED at = {0};
    at.Offset = at.OffsetHigh = MAXDWORD;
    DWORD count;
    if (!WriteFile(fd, buffer + offset, (DWORD)len, &count, &at)) {
      return -(int64_t)GetLastError();
    }
    return count;
  }
#endif
  moonbit_incref(buffer);
  struct write_job *job = moonbit_rt_make_write_job(fd, (char *)buffer, offset, len, position);
  return run_file_job(job, io_retry_error);
}

MOONBIT_FFI_EXPORT int64_t moonbitlang_x_file_size(int64_t handle) {
#ifdef _WIN32
  LARGE_INTEGER size;
  if (!GetFileSizeEx((HANDLE)(intptr_t)handle, &size)) {
    return -(int64_t)GetLastError();
  }
  return size.QuadPart;
#else
  struct stat info;
  if (fstat((int)handle, &info) < 0) {
    return -(int64_t)errno;
  }
  if (!S_ISREG(info.st_mode)) {
    return -(int64_t)EINVAL;
  }
  return (int64_t)info.st_size;
#endif
}

// x/fs stores both POSIX descriptors and Windows handles in an Int64.
#ifdef _WIN32
MOONBIT_EXPORT int32_t moonbit_rt_fstatx_sync(HANDLE, uint32_t, void *, int32_t);
#else
MOONBIT_EXPORT int32_t moonbit_rt_fstatx_sync(int, uint32_t, void *, int32_t);
#endif

MOONBIT_FFI_EXPORT int32_t moonbitlang_x_file_stat(
    int64_t handle, uint32_t request, int64_t *fields, int32_t len) {
#ifdef _WIN32
  if (moonbit_rt_fstatx_sync((HANDLE)(intptr_t)handle, request, fields, len) < 0) {
    return (int32_t)GetLastError();
  }
#else
  while (moonbit_rt_fstatx_sync((int)handle, request, fields, len) < 0) {
    if (errno != EINTR) return errno;
  }
#endif
  return 0;
}

MOONBIT_FFI_EXPORT int64_t moonbitlang_x_file_legacy_length(int64_t handle) {
#ifdef _WIN32
  LARGE_INTEGER zero = {0}, end;
  if (!SetFilePointerEx((HANDLE)(intptr_t)handle, zero, &end, FILE_END)) {
    return -(int64_t)GetLastError();
  }
  return end.QuadPart;
#else
  off_t end = lseek((int)handle, 0, SEEK_END);
  return end < 0 ? -(int64_t)errno : (int64_t)end;
#endif
}

MOONBIT_FFI_EXPORT int64_t moonbitlang_x_file_sync(int64_t handle, int32_t only_data) {
  native_file_handle fd = (native_file_handle)(intptr_t)handle;
  return run_file_job(moonbit_rt_make_fsync_job(fd, only_data), 0);
}

MOONBIT_FFI_EXPORT int64_t moonbitlang_x_file_close(int64_t handle) {
  // Never retry close: the descriptor may already have been released.
#ifdef _WIN32
  return CloseHandle((HANDLE)(intptr_t)handle) ? 0 : -(int64_t)GetLastError();
#else
  return close((int)handle) < 0 ? -(int64_t)errno : 0;
#endif
}

#ifdef _WIN32
MOONBIT_FFI_EXPORT moonbit_string_t moonbitlang_x_file_error_message(int32_t error) {
  LPWSTR text = NULL;
  DWORD len = FormatMessageW(
      FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM |
          FORMAT_MESSAGE_IGNORE_INSERTS,
      NULL, (DWORD)error, 0, (LPWSTR)&text, 0, NULL);
  const wchar_t *message = len ? text : L"Unknown system error";
  if (!len) len = (DWORD)wcslen(message);
  moonbit_string_t result = moonbit_make_string((int32_t)len, 0);
  memcpy(result, message, len * sizeof(wchar_t));
  if (text) LocalFree(text);
  return result;
}
#else
MOONBIT_FFI_EXPORT moonbit_bytes_t moonbitlang_x_file_error_message(int32_t error) {
  const char *message = strerror(error);
  size_t len = strlen(message);
  moonbit_bytes_t result = moonbit_make_bytes((int32_t)len, 0);
  memcpy(result, message, len);
  return result;
}
#endif
