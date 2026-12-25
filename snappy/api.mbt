///|
/// Returns the maximum compressed byte length of raw Snappy output for
/// `input_size` uncompressed bytes using upstream `MaxCompressedLength`
/// (`snappy.cc`: `32 + input_size + input_size / 6`).
///
/// Returns `0` when `input_size < 0` or `input_size > MAX_INPUT_SIZE`
/// (`0x6DB6DB52` = 1,840,700,242 bytes, the largest `Int` whose bound fits in
/// positive `Int32` `2^31 - 1`). Never overflows `Int` on any backend. This
/// matches `@snappycmp.raw_compress_bound` from `gaato/snappy` for all
/// `0 <= input_size <= MAX_INPUT_SIZE` (negative inputs intentionally differ:
/// this function returns `0` whereas `gaato` clamps negative inputs to `32`).
///
/// ```mbt check
/// test {
///   assert_eq(@snappy.compress_bound(0), 32)
///   assert_eq(@snappy.compress_bound(65536), 32 + 65536 + 10922)
///   assert_eq(@snappy.compress_bound(-1), 0)
/// }
/// ```
pub fn compress_bound(input_size : Int32) -> Int32 {
  if input_size < 0 || input_size > MAX_INPUT_SIZE {
    0
  } else {
    32 + input_size + input_size / 6
  }
}

///|
/// Compresses `input` into a raw Snappy block stream (uncompressed length as a
/// base-128 little-endian varint32 preamble followed by Snappy elements, encoded
/// in independent 64 KiB fragments like upstream `snappy::Compress` level 1).
///
/// This is the Snappy raw block format from `format_description.txt` -- there is
/// no framing header, no CRC, and no LZ4 `LASTLITERALS`/`MFLIMIT` end-of-block
/// margin rules. Elements emitted are literals (`00`), copy-1 (`01`, 4..11 bytes,
/// offsets `< 2048`), and copy-2 (`10`, 1..64 bytes, offsets `< 65536`).
///
/// Parameters:
/// - `input`: source uncompressed byte view. Only view-relative bytes in
///   `[0, input.length())` are read (respecting `input.start_offset()`, so
///   unaligned and partial subviews work without reading outside the view).
///   `input` is never mutated and never aliased by the returned `Bytes`.
/// - `simd~`: kernel selector (`true` by default). On `native` and `wasm`,
///   `simd=true` uses 16-byte `V128` match-length comparison (`i8x16_eq` +
///   `i8x16_bitmask`) and `V128` literal copies; `simd=false` uses scalar word
///   comparison/copy. On `wasm-gc` and `js`, scalar kernels run for both
///   settings. Hash table sizing, hash probes, skip steps, and match positions
///   never depend on `simd`, so the compressed `Bytes` are **byte-identical**
///   for `simd=true` and `simd=false` on every backend.
///
/// Returns: freshly allocated exact-length `Bytes` of length `<=
/// compress_bound(input.length())`. Empty input returns `b"\x00"` (one `0x00`
/// length byte and no elements), which decodes back to `b""` in Snappy decoders.
/// Output cross-decodes in upstream C++ Snappy and `gaato/snappy` `decompress_raw`.
///
/// Failure/limits: inputs larger than `MAX_INPUT_SIZE` (1,840,700,242 bytes)
/// abort with a diagnostic message because their compressed bound exceeds
/// `2^31 - 1` bytes (the maximum MoonBit array length).
///
/// ```mbt check
/// test {
///   let src = b"hello snappy, hello snappy, hello snappy!"
///   let c = @snappy.compress(src[:])
///   assert_eq(c, @snappy.compress(src[:], simd=false))
///   assert_eq(try! @snappy.decompress(c[:], max_output=src.length()), src)
///   assert_eq(@snappy.compress(b""[:]), b"\x00")
/// }
/// ```
pub fn compress(input : BytesView, simd~ : Bool = true) -> Bytes {
  if input.length() > MAX_INPUT_SIZE {
    abort("snappy: input exceeds maximum supported size (1840700242 bytes)")
  }
  compress_internal(input, simd)
}

///|
/// Decompresses one complete raw Snappy stream from `input` into freshly
/// allocated exact-length `Bytes` and enforces output limits before allocation.
///
/// Never reads outside `input` (all offsets are view-relative and bounds-checked
/// against `input.length()`), never writes past its allocated output buffer,
/// never panics or aborts on untrusted bytes, and raises only `SnappyError`.
/// Results and raised `SnappyError` values are identical for `simd=true` and
/// `simd=false` on every backend. The returned `Bytes` never aliases `input`.
///
/// Limit and parameter checks run in this exact order before reading `input`:
/// 1. `max_output < 0` raises `OutputOverflow(limit=max_output)`.
/// 2. `expected_size < -1` raises `OutputOverflow(limit=expected_size)`.
/// 3. `expected_size >= 0 && expected_size > max_output` raises
///    `OutputOverflow(limit=max_output)`.
///
/// After reading the 1..5 byte varint32 length `declared` (`0..=2^32 - 1`), more
/// checks run in this exact order before allocating the output buffer:
/// 4. Malformed preamble varint (input ends before a terminating byte raises
///    `Truncated(offset=input.length())`; 5 continuation bytes or value `>
///    2^32 - 1` raises `Corrupt(offset=0)`). Overlong encodings of a value
///    `<= 2^32 - 1` in `<= 5` bytes are accepted like upstream and `gaato`.
/// 5. `declared > max_output` raises `OutputOverflow(limit=max_output)`.
/// 6. `expected_size >= 0 && declared != expected_size` raises
///    `LengthMismatch(expected=expected_size, actual=declared)`. Thus when both
///    `declared > max_output` and `declared != expected_size` hold, `OutputOverflow`
///    wins; `LengthMismatch` compares the header `declared` value against
///    `expected_size` (so `actual` can exceed `expected`).
/// 7. `declared > 22 * (input.length() - varint_bytes)` raises `Corrupt(offset=0)`
///    (impossible expansion ratio for any valid Snappy element stream; prevents
///    oversized allocations from tiny hostile inputs).
///
/// Element decoding rules (`out_len = declared` working capacity):
/// - Literals (`00`): short length `tag >> 2` `< 60` gives `len = code + 1`;
///   `code` in `60..=63` reads `code - 59` little-endian bytes of `len - 1`
///   (non-minimal extended literal encodings are accepted like upstream).
///   Once header checks 4--7 pass, missing length-extension or literal payload
///   bytes (and input ending after complete elements before `out_len` bytes
///   are produced) raise `Truncated(offset=input.length())`; input ending with
///   zero or too few element bytes for `declared > 22 * remaining` already
///   raised `Corrupt(offset=0)` in header check 7. Literal availability in
///   `input` is checked before output space; a literal exceeding
///   `out_len - produced` raises `Corrupt(offset=tag_pos)`.
/// - Copies: `01` gives `len = 4 + ((tag >> 2) & 7)` and 11-bit offset; `10` gives
///   `len = 1 + (tag >> 2)` and 16-bit LE offset; `11` gives `len = 1 + (tag >> 2)`
///   and 32-bit LE offset (computed in unsigned arithmetic so offsets `>= 2^31`
///   never wrap negative). Missing offset bytes raise
///   `Truncated(offset=input.length())`. Offset `0` or `offset > produced`
///   raises `Corrupt(offset=tag_pos)`, and `len > out_len - produced` raises
///   `Corrupt(offset=tag_pos)`. `tag_pos` is the element tag's view-relative index.
/// - No maximum offset window is enforced on decode: per `format_description.txt`,
///   any `1 <= offset <= produced` backreference is legal, including offsets
///   `>= 65536` and offsets crossing 64 KiB fragment boundaries.
/// - Strict exhaustion (matching upstream `InternalUncompressAllTags`
///   `eof() && CheckLength()` and `gaato` `decompress_raw`): decoding succeeds
///   only when `input` is consumed to its exact end AND exactly `out_len` bytes
///   were produced. Any extra bytes/tags after `out_len` bytes are produced fail
///   (`Corrupt` or `Truncated` according to the rules above); there is no LZ4
///   `LASTLITERALS` minimum trailing literal rule.
///
/// Copy paths: `decompress.mbt` enforces header limits and allocates one exact
/// `out_len` buffer; `decode_simd.mbt` (`native`/`wasm`), `decode_gc.mbt`
/// (`wasm-gc`), and `decode_js.mbt` (`js`) run the element loop (selected via
/// `moon.pkg` `targets`). On `native`/`wasm` the loop inlines short-literal
/// (`len <= 16`) and common match (`offset >= 16`, `offset == 1`, `8 <= offset <
/// 16`) copies directly using backing-`Bytes` 64-bit intrinsic word loads/stores
/// (`simd=true` additionally uses `V128` `i8x16_splat` stores for `offset == 1`),
/// with bounded 16-byte slack writes strictly inside `[0, out_len)` (matching
/// upstream `TryFastAppend` `space_left >= 16`: never past the allocated buffer,
/// and every byte `< out_len` is overwritten by real element output before
/// return); other paths call `copy_*_dispatch` kernels (exact `len` writes).
/// On `wasm-gc`/`js` scalar word loops run for both `simd` values (`32`-bit words
/// on `js` to avoid `BigInt` copy loops).
///
/// ```mbt check
/// test {
///   assert_eq(try! @snappy.decompress(b"\x00", max_output=0), b"")
///   let src = b"snappy raw block"
///   let c = @snappy.compress(src[:])
///   assert_eq(
///     try! @snappy.decompress(
///       c[:],
///       max_output=src.length(),
///       expected_size=src.length(),
///     ),
///     src,
///   )
///   let err = try @snappy.decompress(b"\x05\x00a", max_output=4) catch {
///     e => Some(e)
///   } noraise {
///     _ => None
///   }
///   assert_eq(err, Some(@snappy.OutputOverflow(limit=4)))
/// }
/// ```
pub fn decompress(
  input : BytesView,
  max_output~ : Int32,
  expected_size~ : Int32 = -1,
  simd~ : Bool = true,
) -> Bytes raise SnappyError {
  decompress_internal(input, max_output, expected_size, simd)
}
