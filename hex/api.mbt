///|
/// Maximum binary input length whose `4 * length`-byte UTF-16LE staging buffer
/// fits in a non-negative `Int32` array length (`Int32::MAX / 4` rounded down
/// to a multiple of 16).
const MAX_UTF16_INPUT : Int32 = 0x1FFF_FFF0

///|
/// Maximum binary input length whose `2 * length` ASCII hex byte length fits
/// in a positive `Int32` (`Int32::MAX / 2` rounded down).
const MAX_BYTES_INPUT : Int32 = 0x3FFF_FFF0

///|
/// Encodes binary `data` to an ASCII hexadecimal `String` of `2 * data.length()`
/// characters: lowercase `0-9a-f` by default, uppercase `0-9A-F` when
/// `uppercase=true`. Empty input returns `""`; encoding never fails on content
/// and never reads outside `data`. `data` is borrowed immutably and never
/// retained; the returned `String` owns independent immutable storage.
///
/// Cost and allocation: allocates one `4 * data.length()`-byte staging array
/// holding UTF-16LE code units, fills it with scalar pair-word stores or
/// vector stores, and performs one linear copy into the result `String`
/// (`to_unchecked_string`). It does not run a UTF-8 decode pass. Aborts only if
/// `data.length() > 0x1FFFFFF0` (a `4 * n`-byte staging array too large for `Int32`).
///
/// Backend and `simd` behavior:
/// - `native`: `simd=true` uses shuffle-free SSE2 arithmetic `V128` kernels from
///   32 binary input bytes and a scalar pair-word tail; shorter inputs use scalar.
/// - Linear-memory `wasm`: `simd=true` uses `V128` swizzle-LUT + shuffle kernels
///   from 32 binary input bytes and a scalar tail; shorter inputs use scalar.
/// - `wasm-gc` and `js`: scalar pair-word stores on all lengths, `simd` ignored.
/// - `simd=false`: scalar pair-word stores on every backend and length.
///
/// ```mbt check
/// test {
///   assert_eq(@hex.encode(b"foobar"), "666f6f626172")
///   assert_eq(@hex.encode(b"\xde\xad\xbe\xef", uppercase=true), "DEADBEEF")
///   assert_eq(@hex.encode(b""), "")
/// }
/// ```
pub fn encode(
  data : BytesView,
  uppercase~ : Bool = false,
  simd~ : Bool = true,
) -> String {
  let length = data.length()
  if length == 0 {
    return ""
  }
  guard length <= MAX_UTF16_INPUT else {
    abort("hex.encode: input too large for String output")
  }
  let output : FixedArray[Byte] = FixedArray::make(length * 4, b'\x00')
  encode_utf16_fast(data, output, uppercase, simd)
  output.unsafe_reinterpret_as_bytes().to_unchecked_string()
}

///|
/// Encodes binary `data` to raw ASCII hexadecimal `Bytes` of length
/// `2 * data.length()`, lowercase by default or uppercase when `uppercase=true`.
/// Produces the exact ASCII bytes of `encode` before any `String` conversion,
/// with one allocation and no intermediate `String`. Empty input returns
/// zero-length `Bytes`. `data` is borrowed and never retained; the fresh result
/// is converted from its exclusively owned backing array without copying.
///
/// Backend and `simd` behavior match `encode`: `native` and linear-memory `wasm`
/// use `V128` kernels from 32 binary input bytes with `simd=true`, scalar below
/// that and on `wasm-gc` and `js`; `simd=false` always uses scalar pair-table stores.
/// Aborts only if `data.length() > 0x3FFFFFF0` (output byte length over `Int32`).
///
/// ```mbt check
/// test {
///   assert_eq(@hex.encode_bytes(b"\x00\xff", uppercase=true), b"00FF")
///   assert_eq(@hex.encode_bytes(b"foobar"), b"666f6f626172")
/// }
/// ```
pub fn encode_bytes(
  data : BytesView,
  uppercase~ : Bool = false,
  simd~ : Bool = true,
) -> Bytes {
  let length = data.length()
  if length == 0 {
    return b""
  }
  guard length <= MAX_BYTES_INPUT else {
    abort("hex.encode_bytes: input too large for Bytes output")
  }
  let output : FixedArray[Byte] = FixedArray::make(length * 2, b'\x00')
  encode_bytes_fast(data, output, 0, uppercase, simd)
  output.unsafe_reinterpret_as_bytes()
}

///|
/// Strictly decodes ASCII hexadecimal `text` to binary `Bytes` (length
/// `text.length() / 2`). Accepts lowercase `a-f`, uppercase `A-F`, and `0-9`
/// mixed freely in any byte position. `text` is borrowed and never retained.
///
/// Validation and errors:
/// - Length parity is checked first: odd `text.length()` raises
///   `HexError::OddLength(length~)` before any digit is inspected (even when an
///   early byte is invalid). Empty input (length 0) is valid and returns `b""`.
/// - With even length, the first byte outside `0-9`, `a-f`, `A-F` raises
///   `HexError::InvalidByte(offset~, byte~)` with zero-based `offset` relative
///   to the start of the `text` view (not the backing `Bytes`) and `byte` equal
///   to the offending byte value. `simd=false` and `simd=true` raise identical
///   errors. Unlike upstream `hex-simd::check` (which ignores parity), `decode`
///   always requires even length, matching upstream `decode`.
///
/// Backend and `simd` behavior:
/// - `native` and linear-memory `wasm`: `simd=true` uses `V128` nibble decode
///   (`vsimd` saturating-arithmetic algorithm) from 32 hex input bytes (16 binary
///   bytes) in 32-hex-byte blocks, one optional 16-hex-byte vector block, and a
///   scalar tail for `< 16` hex bytes (so inputs of every length decode).
/// - `wasm-gc` and `js`: scalar table decode on all lengths, `simd` ignored.
/// - `simd=false`: scalar table decode on every backend and length.
///
/// ```mbt check
/// test {
///   assert_eq(@hex.decode(b"666F6f626172"), b"foobar")
///   assert_eq(@hex.decode(b""), b"")
///   try @hex.decode(b"6g") catch {
///     @hex.InvalidByte(offset~, byte~) => {
///       assert_eq(offset, 1)
///       assert_eq(byte, b'g')
///     }
///     _ => fail("unexpected HexError variant")
///   } noraise {
///     _ => fail("expected HexError")
///   }
/// }
/// ```
pub fn decode(text : BytesView, simd~ : Bool = true) -> Bytes raise HexError {
  let length = text.length()
  if length % 2 != 0 {
    raise OddLength(length~)
  }
  if length == 0 {
    return b""
  }
  let output : FixedArray[Byte] = FixedArray::make(length / 2, b'\x00')
  decode_fast(text, output, 0, simd)
  output.unsafe_reinterpret_as_bytes()
}

///|
/// Returns `true` if and only if `text` is valid even-length ASCII hex that
/// `decode` accepts: `is_valid(text, simd~)` is `true` exactly when
/// `decode(text, simd~)` returns without raising.
///
/// Odd-length inputs always return `false` immediately (length parity is part
/// of strict hex validity here; upstream `hex-simd::check` checks only digit
/// content and would accept odd digit counts, whereas our `is_valid` matches
/// upstream `decode(...).is_ok()`). Empty input `b""` has length 0 (even) and
/// no invalid bytes, so it returns `true`. Allocation-free on all paths.
///
/// Backend and `simd` behavior:
/// - `native` and linear-memory `wasm`: `simd=true` uses `V128` lane checks
///   (`vsimd` `check_xn`) from 32 hex bytes (64-byte vector batches, 16-byte
///   vector blocks, scalar tail); shorter inputs use scalar.
/// - `wasm-gc` and `js` and `simd=false`: parity check plus scalar table scan.
///
/// ```mbt check
/// test {
///   assert_eq(@hex.is_valid(b""), true)
///   assert_eq(@hex.is_valid(b"DeAdBeEf"), true)
///   assert_eq(@hex.is_valid(b"abc"), false)
///   assert_eq(@hex.is_valid(b"0g"), false)
/// }
/// ```
pub fn is_valid(text : BytesView, simd~ : Bool = true) -> Bool {
  is_valid_fast(text, simd)
}

///|
/// Strictly decodes even-length ASCII hex `text` into caller-supplied mutable
/// `output` starting at element `offset` (default `0`), writing exactly
/// `text.length() / 2` bytes and returning that byte count.
///
/// Bounds and mutation semantics (all errors leave `output` 100% unchanged):
/// 1. Odd `text.length()` raises `HexError::OddLength(length~)` first.
/// 2. A negative `offset` or insufficient capacity raises
///    `HexError::InvalidBuffer(offset~, required~, length=output.length())`
///    using overflow-safe bounds arithmetic before any read of digit content.
/// 3. Input content is prevalidated with `is_valid` rules before any write; an
///    invalid byte raises `HexError::InvalidByte(offset~, byte~)` with its
///    view-relative offset in `text` and performs zero writes to `output`.
/// Only after all checks pass are bytes written to `[offset, offset + required)`.
/// Elements outside that half-open range (including guard bytes before and
/// after) are never modified. `output` is mutated in place (reference
/// semantics) and not retained; `text` is borrowed and never retained.
///
/// SIMD behavior follows `decode` (`simd=true` uses `V128` kernels on `native`
/// and linear-memory `wasm` from the same 32-hex-byte threshold after
/// validation, scalar elsewhere; prevalidation adds one non-allocating scan).
///
/// ```mbt check
/// test {
///   let out = FixedArray::make(10, b'\xff')
///   let n = @hex.decode_into(b"cafe", out, offset=2)
///   assert_eq(n, 2)
///   assert_eq(out[2], b'\xca')
///   assert_eq(out[3], b'\xfe')
///   assert_eq(out[1], b'\xff')
///   assert_eq(out[4], b'\xff')
/// }
/// ```
pub fn decode_into(
  text : BytesView,
  output : FixedArray[Byte],
  offset~ : Int32 = 0,
  simd~ : Bool = true,
) -> Int32 raise HexError {
  let length = text.length()
  if length % 2 != 0 {
    raise OddLength(length~)
  }
  let required = length / 2
  guard offset >= 0 && offset <= output.length() - required else {
    raise InvalidBuffer(offset~, required~, length=output.length())
  }
  if !is_valid_fast(text, simd) {
    let bad = find_first_invalid_or(text, 0, length)
    raise InvalidByte(offset=bad, byte=text[bad])
  }
  decode_fast(text, output, offset, simd)
  required
}
