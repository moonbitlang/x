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
typedef LPWSTR native_path;
static const native_file_handle invalid_handle = INVALID_HANDLE_VALUE;
// Win32 job errors use GetLastError codes.
static const int32_t io_retry_error = 0;
#else
#include <sys/stat.h>
#include <unistd.h>
typedef int native_file_handle;
typedef char *native_path;
static const native_file_handle invalid_handle = -1;
static const int32_t io_retry_error = EINTR;
#endif

// Mode, CreateMode and SyncMode in file.mbt match the runtime's openat job.
MOONBIT_EXPORT struct openat_job *moonbit_rt_make_openat_job(
    native_file_handle parent, native_path path, int mode, int create_mode,
    int append, int sync, int permission, uint32_t stat_request,
    void *stat_buf, int32_t stat_buf_len);
MOONBIT_EXPORT native_file_handle moonbit_rt_openat_job_get_fd(struct openat_job *job);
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

// Jobs release their own references to the borrowed path and I/O buffers.
MOONBIT_FFI_EXPORT int64_t moonbitlang_x_file_open(
#ifdef _WIN32
    moonbit_string_t path,
#else
    moonbit_bytes_t path,
#endif
    int32_t mode, int32_t create_mode, int32_t append, int32_t permission,
    int32_t sync) {
#ifdef __APPLE__
  // Preserve O_SYNC for both Data and Full on macOS.
  if (sync == 1) sync = 2;
#endif
  // Even an empty stat request needs the length and returned mask.
  const int32_t header_size = 8;
  moonbit_incref(path);
  struct openat_job *job = moonbit_rt_make_openat_job(
      invalid_handle, (native_path)path, mode, create_mode, append, sync,
      permission, 0, moonbit_make_bytes(header_size, 0), header_size);
  native_file_handle fd;
  int32_t error;
  do {
    moonbit_rt_run_job(job);
    error = moonbit_rt_job_get_err(job);
    fd = moonbit_rt_openat_job_get_fd(job);
    // A failed post-open stat leaves the closed fd in the job. Retrying
    // after a successful open could truncate the file a second time.
  } while (error != 0 && error == io_retry_error && fd == invalid_handle);
  moonbit_rt_free_job(job);
  return error ? -(int64_t)(uint32_t)error : (int64_t)(intptr_t)fd;
}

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
