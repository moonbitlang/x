# Changelog

## [Unreleased]

### Changed

- `@json5.parse` now uses direct UTF-16 code-unit scanning, lazy `StringBuilder`
  allocation on unescaped strings and unquoted keys, direct ASCII token dispatch,
  and Clinger's exact IEEE-754 decimal fast path, improving parsing throughput
  without changing syntax or error semantics. (#438)

- `@fs.is_file` and `@fs.is_dir` now include the path in more lookup errors.
  `@fs.path_exists` still returns `false` when a lookup fails.

- `@fs.read_file_to_string` and `@fs.write_string_to_file` share UTF-8 handling
  across all backends. Unsupported encodings raise `IOError` before opening the file.

- Native `@fs` uses runtime jobs for synchronous file opens, reads, writes, and
  flushes. On Windows, reads from a broken pipe now report EOF. (#424)

### Fixed

- Decimal, Rational, UUID, and time packages build without comparison
  deprecation warnings on current MoonBit toolchains. (#426)

- JSON5 strings now discard escaped line terminators, including CRLF, as line
  continuations. (#379)

- `@uuid.UUID::as_version` now keeps only the low four bits of an `Unknown`
  version, so out-of-range values no longer overwrite neighbouring bits of the
  UUID. (#369)

- `@time.PlainTime::add_hours` wraps negative hours across midnight instead of
  raising `Invalid time`. (#371)

## [0.5.9] - 2026-11-23

### Added

- Query file kind, size, timestamps, and identity by path on Native, Wasm,
  and Node.js. (#373)

- Open files expose their kind, timestamps, and identity through the file handle. (#375)

- Node.js support for the synchronous `@fs.File` APIs, including positional I/O,
  append mode, file synchronization, and core `OsError` classification and
  diagnostics. These APIs require Node.js 20.16+ on the 20.x release line,
  or Node.js 22.3+. (#366)

### Fixed

- JWT encoding and decoding enforce the 1024-level JSON nesting limit for
  headers and claims across MoonBit toolchain versions. (#376)

- Unused Node.js file APIs no longer initialize a module loader when removed by
  JavaScript bundlers. (#366)

## [0.5.8] - 2026-11-20

### Added

- Synchronous `@fs.File` APIs for native and Wasm, including
  configurable file creation, independent read/write positions, positional I/O,
  append mode, and file synchronization. `read_into` and `read_into_at` accept
  mutable views to select the destination buffer range. Appending preserves
  existing contents unless truncation is explicitly requested. Existing filesystem
  APIs remain available. (#360)

### Fixed

- `@fs.File::read_exactly` is compatible with the current MoonBit core library
  and reports `@io.UnexpectedEof` on premature EOF, retaining partial read progress. (#368)

- `@uuid.UUID` now implements `Hash`, so it works as a `Map` key as documented.
  `UUID::hash` delegates to it, so hash values differ from the previous
  `hi ^ lo`. (#364)

- Windows local timezones honor recurring January weekday transitions. (#363)

- Native whole-file reads and writes retry opening a file when interrupted
  by a signal. (#362)

- Native whole-file reads and writes release file handles when an
  I/O operation fails. (#361)

- Source and test builds pass strict warning checks across all supported
  backends, including checks for unnecessary annotations. (#358)

## [0.5.7] - 2026-10-30

### Added

- `@time.local_zone()` supports JavaScript using Temporal when available and
  Date/Intl otherwise, including historical offsets and local-time disambiguation. (#344)

### Changed

- Faster Base64 encoding and decoding on native and Wasm backends, for both
  standard and URL-safe Base64. Accepted inputs, streaming behavior, and error
  reporting remain unchanged. (#350)

- `@unicode` case-folding tables are now immutable read-only arrays, reducing
  the compiled size of programs that call `@unicode.to_lowercase`. (#334)

### Deprecated

- `@time.Zone` equality is deprecated because it does not establish equivalent
  timezone rules across data sources. Existing comparison results are preserved. (#344)

- `@time.Zone::is_fixed()` is deprecated because host timezone providers cannot
  always determine whether an offset is constant. Existing results are preserved;
  resolve offsets at the required instant instead. (#344)

### Fixed

- Include the timezone fixture inputs required to build extracted package archives. (#355)

- Decimal parsing and formatting remain compatible with the current MoonBit string view APIs. (#354)

- `@time.Duration::from_str` and `@time.Period::from_string` now reject
  incomplete strings such as `PT`, `PT1`, `P`, and `P1` instead of parsing
  them as zero. (#352)

## [0.5.6] - 2026-10-20

### Added

- Added `@time.local_zone()` to load a reusable snapshot of the system local
  timezone on native Linux, macOS, and Windows, including stored historical
  and recurring offset changes. (#332)

- `@time.ZonedDateTime` field edits accept `offset` and `disambiguation`
  options to control offset retention and repeated or skipped local times.
  Defaults preserve the existing behavior. (#331)

- Added `@time.ZonedDateTime::from_plain` and optional `disambiguation` arguments
  on local constructors. Choose `Compatible` (the default), `Earlier`, `Later`,
  or `Reject` to control repeated or skipped local times. (#330)

- Added `@time.Zone::from_tzif(id, BytesView)` to load TZif versions 1–4. (#328)

### Changed

- `@unicode.to_utf8_bytes` and `@unicode.to_utf8_string` now delegate to
  `moonbitlang/core/encoding/utf8` (`encode` and `decode_lossy`). The decoder
  replaces ill-formed input with U+FFFD instead of silently truncating it. (#325)

- `@fs.read_file_to_string` now decodes malformed UTF-8 to U+FFFD instead of
  dropping the trailing bytes, since it uses the core decoder. (#325)

### Deprecated

- Deprecated `@time.ZonedDateTime::from_plain_datetime` in favor of `from_plain`.
  The existing constructor keeps its non-raising signature and default
  resolution behavior. (#330)

- Deprecated `@time.Zone::from_tzif2`; use `Zone::from_tzif` instead. (#328)

- Deprecated `@unicode.to_utf8_bytes` and `@unicode.to_utf8_string`; use
  `encode` and `decode_lossy` from `moonbitlang/core/encoding/utf8` instead. (#325)

### Fixed

- Packaged module sources now pass validation without repository-only timezone
  test fixtures. (#348)

- Random rational generation no longer overflows or produces invalid
  denominators at fixed-width integer limits. (#345)

- Fixed `@time.Duration` to keep one canonical representation (floor
  seconds, nonnegative nanos) so equal durations compare equal, and to
  fold the nanosecond carry into `add_duration`'s overflow handling (#320)

- `@time.local_zone()` on Windows accepts independently dated or recurring
  seasonal transitions, including mixed pairs and intervals across New Year. (#340)

- `@time.ZonedDateTime` hour, minute, second, and nanosecond additions now
  advance by the requested elapsed time across time-zone offset changes.
  Calendar-day additions continue to follow local dates. (#331)

- Local `@time.ZonedDateTime` construction now checks offsets against the
  requested clock reading, fixing incorrect instants near zone transitions.
  By default, repeated readings choose the earlier instant and skipped readings
  shift forward within the supported date range. Calendar edits preserve an
  existing offset when it remains valid in an overlap. (#330)

- TZif zones now apply recurring footer rules after the final recorded
  transition, preserving future seasonal offset changes across all backends.
  Files whose footer disagrees with the final transition are rejected. (#329)

- TZif zone loading now reads authoritative 64-bit transitions, converts
  leap-bearing transition times to Unix seconds, and reports malformed input
  as errors. Zero-offset types retain their abbreviation and DST flag;
  unsupported designation characters use numeric offset abbreviations. (#328)

## [0.5.5]

### Added

- Added `moonbitlang/x/encoding/percent` for percent encoding and
  decoding with customizable ASCII escape characters. (#319)

## [0.5.4]

### Added

- Added `moonbitlang/x/jwt` for signing and verifying HS256 JWTs with explicit
  algorithm selection, typed claims, expiration checks, and issuer/audience
  validation. (#318)

## [0.5.3]

### Added

- Added `@bcrypt` password hashing and verification with support for `$2b$`
  and `$2y$` hashes.

## [0.5.2]

### Added

- Added `Rational::numerator` and `Rational::denominator` to access rational components. (#314)
- Added `ToJson` and `FromJson` implementations for `@time.PlainDate`,
  `@time.PlainTime`, `@time.PlainDateTime` and `@uuid.UUID`.

### Changed

- Changed `@fs.read_dir` to return `ArrayView[String]`; use `to_owned()` when a mutable array is needed.
- `@decimal.Decimal` JSON decoding errors now include the offending JSON value.
- Migrated internal `StringBuilder` usages to the constructor syntax `StringBuilder()` (#307).

## [0.5.1]

### Added

- Added non-deprecated `Path::to_string` method access to `@path` (#306).

## [0.5.0]

### Added

- Added MD4, RIPEMD-160, SHA-384 and SHA-512 hashing (with streaming
  contexts) and an AES-128/192/256 block cipher with ECB/CBC modes to
  `@crypto`, ported from `mbtexcel` (#298)
- Added `SHA224` with a streaming context implementing `CryptoHasher`, so
  SHA-224 no longer requires the deprecated `reg` parameter of `SHA256::new`
  (#298)
- Added `@unicode.to_utf8_bytes` and `@unicode.to_utf8_string` for UTF-8
  conversion, and `@unicode.char_to_utf16_pair` to split a supplementary char
  into a UTF-16 surrogate pair (#304)
- Added `@unicode.CharClass`, a compact character range set with constant-time
  BMP lookup backed by a bitset, and the JSON5 character classification tables
  (`non_ascii_whitespace`, `non_ascii_id_start`, `non_ascii_id_continue`)
  (#304)

### Changed

- Moved the UTF-8 conversion helpers out of the internal FFI layer into
  `@unicode`; `@fs` now uses them directly (#304)

### Fixed

- Fixed deprecation warnings from trait method extension calls in
  `@rational`, `@time`, `@path`, `@uuid`, and `@decimal` (#302)
- Hardened `@crypto` AES, ChaCha, and SHA-512 handling for side-channel,
  counter-exhaustion, and message-length edge cases. (#298)

### Deprecated

- Deprecated the `reg` parameter of `SHA256::new`; to compute SHA-224, use
  `SHA224::new()` instead (#298)
- Deprecated `@encoding.encode_to` and `@encoding.to_utf16_bytes` in favor of
  `Buffer::write_string_utf8/utf16le/utf16be` and `@encoding.to_utf16le_bytes`,
  and deprecated `@encoding.write_utf8_char`, `write_utf16_char`,
  `write_utf16le_char`, and `write_utf16be_char` in favor of the corresponding
  `Buffer::write_char_utf8/utf16le/utf16be` methods (#304)

## [0.4.50]

### Added

- Added `@unicode` package with per-character Unicode simple case folding to
  lowercase, following Node.js `toLowerCase` (#296)
- Added `@unicode.utf16_pair_to_char` to combine a UTF-16 surrogate pair
  into a char (#297)

### Fixed

- Fixed `@path` win32 relative path comparisons to use full Unicode case
  folding (#296)
- Fixed compiler warnings in `@json5`, `@path`, and `@time` with MoonBit
  0.1.20260807 (#295)

### Changed

- Improved `@rational` comparison to avoid `BigInt` allocation, keeping
  cross-multiplication in fixed-width arithmetic when safe

## [0.4.49]

### Fixed

- Fixed `@rational` comparison overflowing silently for fixed-width integer
  values, and made `@rational.new` return `None` when the reduced form does not
  fit the target integer type (#291)

## [0.4.48]

### Changed

- Updated MoonBit toolchain support to 20260803

### Deprecated

- Deprecated `@sys.get_cli_args`, `@sys.get_env_vars`, `@sys.get_env_var`,
  `@sys.set_env_var`, and `@sys.unset_env_var` in favor of the `@env` package

## [0.4.47]

### Added

- Added `AGENTS.md` with repository guidance for agent contributions (#283)

### Changed

- Improved `@crypto` performance with SIMD-accelerated MD5, SHA-1, SHA-256,
  SM3, ChaCha, and HMAC

### Fixed

- Fixed `@path` win32 handling of verbatim prefixes, rooted paths, and UNC cwd
- Fixed `@fs` and `@sys` native FFI to use wide (Unicode) Windows APIs

## [0.4.46]

### Changed

- Aligned `@path` posix and win32 behavior with the Node.js `path` module

## [0.4.45]

### Added

- Added `Debug` implementations for common value types in `@decimal`,
  `@encoding`, `@json5`, `@path`, `@stack`, `@time`, and `@uuid` (#250)

## [0.4.44]

### Added

- Added `Debug` implementation for `@rational` (#237)

### Fixed

- Fixed `@fs` JS backend imports to use MoonBit import annotations and Node's
  `node:fs`, preserving ESM/CJS output format (#248)
- Fixed `@json5` support for debug assertions (#237)

### Changed

- Removed deprecated `@benchmark` package (#237)
- Removed deprecated `Show` implementations (#237)
- Improved performance for `@json5` (#240), `@path` (#244), `@time` (#246),
  and `@uuid` (#243)
- Updated MoonBit toolchain support and refreshed interface files (#239, #240)

## [0.4.43]

### Fixed

- Fixed `Path::join` to ignore empty components
- Kept `Show` implementation for `@time.Weekday` (#232)

## [0.4.42]

### Fixed

- Fixed `Path::resolve` to normalize joined relative paths (#232)
- Cleaned up deprecated `@strconv` usages (#232)

### Changed

- Switched to derived `Debug` implementations and deprecated `Show`
  implementations (#232)

## [0.4.41]

### Changed

- Updated MoonBit toolchain support to 20260310 and migrated package manifests
  to `moon.pkg` (#230)

## [0.4.40]

### Changed

- Updated MoonBit toolchain support to v0.7.2 (#224)

## [0.4.39]

### Fixed

- Fixed the type of `@sys.exit` for native ffi (#221)

### Changed

- Updated MoonBit toolchain support to v0.7.1 (#223)

## [0.4.38]

### Fixed

- Fix path library `basename` and `dirname` for some edge cases (#211)

## [0.4.37]

### Added

- Added `@path` package for path handling (#208)
- Added `@sys.get_env_var` for accessing single environment varialbe (#201)
- Added `@codec/base64` (#174)

### Fixed

- The `read_dir` for native backend will not skip hidden files/diretories (#210)

### Changed

- Updated MoonBit toolchain support to v0.6.32 (#209)

## [0.4.36]

### Changed

- Prepare for next MoonBit toolchain support (#197)

## [0.4.35]

### Added

- Added `@decimal` package for arbitrary precision decimal (#183)

### Changed

- Updated MoonBit toolchain support to v0.6.29 (#183, #195)
- `@time` package is rewritten to use `lexmatch` (#194)

## [0.4.34]

### Fixed

- Updated MoonBit toolchain support to 0.6.26, updated C FFI annotations (#181)
- Improved performance on `@crypto.uint_to_hex_string` (#179)

## [0.4.33]

### Fixed

- Updated MoonBit toolchain support to 0.6.26, updated info file (#180)

### Changed

- Deprecated `bench` package. It is suggested to use the
  [builtin benchmark](https://docs.moonbitlang.com/en/latest/language/benchmarks.html)
  functionality (#177)

## [0.4.32]

### Added

- Added `ByteSource` trait for `@crypto` such that it accepts `FixedArray[Byte]`
  `Bytes` `@bytes.View` at the same time. (#165)
- Added `CryptoHasher` trait for `@crypto` (#142)
- Added `hmac` support based on `CryptoHasher` (#142)

### Fixed

- Updated the READMEs by switching to `.mbt.md` format (#164)
- Fixed the overflow for rational's equality check (#167)
- Refactored ChaCha series to make them faster (#170)
- Updated MoonBit toolchain support to 0.6.22, updated info file (#169)
- Updated MoonBit toolchain support to 0.6.24, updated info file (#175)

### Changed

- Deprecated `Num` trait since it has never been open and no one can implement
  it (#164)
- Deprecated `Stack::peek_exn` and replace it with `Stack::unsafe_peek` (#164)
- Renamed `MD5Context` to `MD5`, `SM3Context` to `SM3`, `Sha256Context` to
  `Sha256` in `@crypto` (#142)
- `SHA256` and `SM3` can now `update` after `finalize` (#169)
- Deprecated `@crypto.chachax` series and replace them with `@crypto.ChaCha`
  (#173)

## [0.4.31]

### Added

- Added `@rational` package, which was in the core library (#161)
- Added `Stack::from_iter` `Stack::iter` for conversion between different data
  (#162)

### Fixed

- Updated MoonBit toolchain support to 0.6.21, including syntax and the String
  APIs used internally (#162)

### Changed

- Deprecated `Stack::from_list` `Stack::push_list` `Stack::to_list` since the
  `@immut/list` is deprecated (#162)
- Updated the license headers to year 2025 (#162)

[0.5.6]: https://github.com/moonbitlang/x/pull/347

[0.5.7]: https://github.com/moonbitlang/x/pull/356

[0.5.8]: https://github.com/moonbitlang/x/pull/372

[0.5.9]: https://github.com/moonbitlang/x/pull/377
