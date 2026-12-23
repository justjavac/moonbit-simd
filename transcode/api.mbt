///|
/// Converts strict UTF-8 bytes `input` to UTF-16LE bytes without a BOM.
///
/// Accepts only Unicode well-formed UTF-8 (`0xC2..0xDF` 2-byte leads, `0xE0`
/// with `0xA0..0xBF` second byte, `0xED` with `0x80..0x9F` second byte to
/// reject encoded surrogates, `0xEE..0xEF`, `0xF0` with `0x90..0xBF` second
/// byte, `0xF1..0xF3`, and `0xF4` with `0x80..0x8F` second byte so code points
/// stay `<= U+10FFFF`; overlong forms, lone continuations, and truncated
/// sequences are rejected). Code points above `U+FFFF` become UTF-16LE
/// surrogate pairs (4 output bytes). Noncharacters (`U+FFFE`, `U+FFFF`, etc.)
/// are valid. Empty input returns `b""`.
///
/// BOM policy (`ignore_bom=false`, `bom=false`): no BOM is ever prepended to
/// the output and a leading UTF-8 BOM (`EF BB BF`) is **not stripped** — it is
/// decoded as the ordinary code point `U+FEFF` and encoded as `FF FE` in
/// UTF-16LE, matching `@core_utf8.decode(..., ignore_bom=false)` composed with
/// `@core_utf16.encode(..., bom=false, endianness=Little)`.
///
/// Ownership and borrowing: `input` is borrowed immutably only for the
/// duration of the call and never retained; the returned `Bytes` owns fresh
/// storage independent of `input` (an internal `FixedArray[Byte]` converted
/// zero-copy). Unaligned `BytesView` subviews are fully supported.
///
/// Failures and limits: raises `TranscodeError::InvalidUtf8(offset)` with the
/// view-relative byte offset of the first byte of the first malformed UTF-8
/// sequence (Rust `valid_up_to` semantics, matching core `decode` failure
/// positions), identically for `simd=false` and `simd=true` and on all
/// backends. Aborts cleanly if `input.length() > 0x1FFFFFF0` (536,870,896
/// bytes, ~512 MiB) so output byte counts fit in `Int32`.
///
/// Backend and `simd` behavior (`simd=true` default):
/// - `native`: vector `V128` kernels (SSE2-friendly widening, lane shifts and
///   masks, `pmovmskb` ASCII/2-byte checks) plus SWAR CJK and emoji-pair blocks
///   and a vector `popcnt` unit-count pre-sizing pass for inputs `>= 32` bytes;
///   scalar/SWAR span loop and scalar SWAR unit-count estimator for `< 32` bytes.
/// - Linear-memory `wasm`: native Wasm SIMD128 `V128` kernels including
///   lookup4 validation, swizzle/shuffle 1/2-byte compaction, vector `popcnt`
///   unit-count pre-sizing, and SWAR CJK/emoji blocks for inputs `>= 32` bytes;
///   scalar/SWAR span loop and scalar SWAR unit-count estimator below `32` bytes.
/// - `wasm-gc` and `js`: scalar/SWAR span loop on all lengths (`simd` ignored).
/// - `simd=false` on every backend: scalar/SWAR span loop only.
///
/// ```mbt check
/// test {
///   assert_eq(@transcode.utf8_to_utf16le(b"A\xC3\xA9"), b"A\x00\xE9\x00")
///   assert_eq(
///     @transcode.utf8_to_utf16le(b"\xF0\x90\x80\x80"),
///     b"\x00\xD8\x00\xDC",
///   )
///   assert_eq(@transcode.utf8_to_utf16le(b""), b"")
/// }
/// ```
pub fn utf8_to_utf16le(
  input : BytesView,
  simd~ : Bool = true,
) -> Bytes raise TranscodeError {
  utf8_to_utf16_fast(input, simd)
}

///|
/// Converts strict little-endian UTF-16 bytes `input` (UTF-16LE, code unit
/// `0xHHLL` stored as bytes `[LL, HH]`) to UTF-8 bytes without a BOM.
///
/// Byte length must be even and surrogate code units must be well paired:
/// each high (leading) surrogate `0xD800..0xDBFF` immediately followed by a
/// low (trailing) surrogate `0xDC00..0xDFFF`. Surrogate pairs encode as 4-byte
/// UTF-8, `0x0800..0xD7FF`/`0xE000..0xFFFF` as 3-byte UTF-8, `0x0080..0x07FF`
/// as 2-byte UTF-8, and `0x0000..0x007F` as 1 byte. Noncharacters (`U+FFFE`,
/// `U+FFFF`, etc.) are valid. Empty input returns `b""`.
///
/// BOM policy: no BOM is prepended, and a leading `FF FE` (code unit `U+FEFF`)
/// is encoded as ordinary UTF-8 `EF BB BF` (not stripped), matching
/// `@core_utf16.decode(..., ignore_bom=false, endianness=Little)` followed by
/// `@core_utf8.encode(..., bom=false)`.
///
/// Ownership: `input` is borrowed immutably only during the call and never
/// retained. On success the returned `Bytes` is an exact-size fresh buffer
/// (sized by the same validation/sizing pass, converted zero-copy from its
/// owned `FixedArray[Byte]`). On error no `Bytes` is returned and any partial
/// internal buffer is discarded.
///
/// Failures (checked identically for `simd=false` and `simd=true`):
/// - `TranscodeError::OddByteLength` when `input.length()` is odd — checked
///   **first**, before content or size-limit checks.
/// - `TranscodeError::InvalidUtf16(byte_offset)` for the first unpaired or
///   misordered code unit, where `byte_offset` is a **view-relative byte
///   offset** `2 * code_unit_index` (not a code-unit index): an unpaired high
///   surrogate (at end of input or followed by a non-low-surrogate) reports
///   that high surrogate's byte offset; a low surrogate without an
///   immediately preceding high surrogate reports that low surrogate's byte
///   offset. These are the exact positions where `@core_utf16.decode` with
///   `ignore_bom=false, endianness=Little` raises `Malformed`.
/// - Aborts cleanly if `input.length() > 0x2AAAAA90` (715,827,856 bytes,
///   ~682.5 MiB) so preallocated output byte counts fit in `Int32`.
///
/// Backend and `simd` behavior (`simd=true` default):
/// - `native` and linear-memory `wasm`: inputs `>= 32` bytes run a vector
///   surrogate-pairing and exact-length pass followed by a vector/scalar
///   narrowing and packing pass; shorter inputs run the scalar sizing pass
///   plus one validated scalar pass.
/// - `wasm-gc` and `js` and `simd=false` on all backends: scalar estimator
///   plus one validated scalar conversion pass.
///
/// ```mbt check
/// test {
///   assert_eq(@transcode.utf16le_to_utf8(b"A\x00\xE9\x00"), b"A\xC3\xA9")
///   assert_eq(
///     @transcode.utf16le_to_utf8(b"\x3D\xD8\x00\xDE"),
///     b"\xF0\x9F\x98\x80",
///   )
/// }
/// ```
pub fn utf16le_to_utf8(
  input : BytesView,
  simd~ : Bool = true,
) -> Bytes raise TranscodeError {
  utf16_to_utf8_fast(input, simd)
}

///|
/// Returns `true` if and only if `input` is well-formed UTF-16LE that
/// `utf16le_to_utf8(input, simd~)` would convert without raising `TranscodeError`:
/// even byte length and every high surrogate (`0xD800..0xDBFF`) immediately
/// followed by a low surrogate (`0xDC00..0xDFFF`), with no lone low surrogate.
///
/// Empty input returns `true`; odd byte length returns `false` immediately.
/// Noncharacters (`U+FFFE`, `U+FFFF`, `U+FDD0`, etc.) and a leading BOM code
/// unit (`FF FE` = `U+FEFF`) are accepted — this checks standard UTF-16
/// well-formedness only and is not BOM-aware.
///
/// Allocation and ownership: never allocates on any path (no `Bytes` or
/// collection is created, success or failure), borrows `input` only during
/// the call, and never reads outside the view (vector loads stay inside the
/// view and the remaining tail is checked scalarly). Agrees with whether
/// `@core_utf16.decode(input, ignore_bom=false, endianness=Little)` raises
/// `Malformed` on all inputs.
///
/// Backend and `simd` behavior (`simd=true` default):
/// - `native` and linear-memory `wasm`: inputs `>= 32` bytes use an `i16x8`
///   surrogate/high-surrogate bitmask pairing scan with 8-bit mask math and a
///   1-bit carry across 16-byte vector blocks plus a scalar tail; shorter
///   inputs use a SWAR four-code-unit pairing shift-carry loop and scalar tail.
/// - `wasm-gc` and `js` and `simd=false` on all backends: the SWAR and scalar
///   loop on all lengths.
///
/// ```mbt check
/// test {
///   assert_eq(@transcode.is_valid_utf16le(b"\x3D\xD8\x00\xDE"), true)
///   assert_eq(@transcode.is_valid_utf16le(b"\x00\xDC"), false)
///   assert_eq(@transcode.is_valid_utf16le(b"\x00"), false)
///   assert_eq(@transcode.is_valid_utf16le(b""), true)
/// }
/// ```
pub fn is_valid_utf16le(input : BytesView, simd~ : Bool = true) -> Bool {
  is_valid_utf16le_fast(input, simd)
}

///|
/// Computes the exact number of UTF-8 bytes required to encode the valid
/// UTF-16LE content of `input` without allocating or building UTF-8 output.
///
/// For valid input `utf8_length_from_utf16le(input)` always equals
/// `utf16le_to_utf8(input).length()`. Costs are `1` byte per code unit `< 0x80`,
/// `2` per code unit `0x80..0x7FF`, `3` per non-surrogate code unit `>= 0x800`,
/// and `2` per surrogate code unit (so a surrogate pair costs `2 + 2 = 4`
/// bytes). Empty input returns `0`. A leading `FF FE` code unit (`U+FEFF`)
/// counts as its normal 3 UTF-8 bytes (`EF BB BF`); no BOM is added.
///
/// Errors and overflow: validates length parity first and raises
/// `TranscodeError::OddByteLength` for odd byte length; then validates
/// surrogate pairing and raises `TranscodeError::InvalidUtf16(byte_offset)`
/// with the exact same view-relative byte offset as `utf16le_to_utf8(input)`
/// on every invalid input (on both `simd=false` and `simd=true`). Length sums
/// accumulate in `Int64` and abort cleanly with a descriptive message if the
/// exact UTF-8 byte count exceeds `Int32::MAX` (2,147,483,647 bytes), which
/// requires a multi-gigabyte UTF-16LE input.
///
/// Allocation and ownership: allocates no output buffer on any path (constant
/// stack/register space only; error paths only raise the error value).
///
/// Backend and `simd` behavior (`simd=true` default):
/// - `native` and linear-memory `wasm`: inputs `>= 32` bytes run one vector
///   pass combining bitmask surrogate pairing checks with SIMD code-unit
///   class sums (`pand`/`pcmpeqw`/`paddw`/`psubw` delta accumulation and
///   ASCII-block skipping) and a scalar tail; shorter inputs use the scalar
///   SWAR/pairing loop.
/// - `wasm-gc` and `js` and `simd=false` on all backends: scalar SWAR skip and
///   pairing loop on all lengths.
///
/// ```mbt check
/// test {
///   assert_eq(@transcode.utf8_length_from_utf16le(b"A\x00\xE9\x00"), 3)
///   assert_eq(@transcode.utf8_length_from_utf16le(b"\x3D\xD8\x00\xDE"), 4)
///   assert_eq(@transcode.utf8_length_from_utf16le(b""), 0)
/// }
/// ```
pub fn utf8_length_from_utf16le(
  input : BytesView,
  simd~ : Bool = true,
) -> Int32 raise TranscodeError {
  utf8_length_from_utf16le_fast(input, simd)
}
