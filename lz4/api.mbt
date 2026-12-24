///|
/// Returns the maximum byte length of an LZ4 block compressed from
/// `input_size` uncompressed bytes, using upstream `LZ4_COMPRESSBOUND` from
/// `lib/lz4.h`: `input_size + input_size / 255 + 16` when
/// `0 <= input_size <= 0x7E000000` (`LZ4_MAX_INPUT_SIZE` = 2,113,929,216), and
/// `0` when `input_size < 0` or `input_size > 0x7E000000` (matching upstream
/// `LZ4_compressBound` and avoiding `Int` overflow on every backend).
///
/// ```mbt check
/// test {
///   assert_eq(@lz4.compress_bound(0), 16)
///   assert_eq(@lz4.compress_bound(65536), 65536 + 257 + 16)
///   assert_eq(@lz4.compress_bound(-1), 0)
/// }
/// ```
pub fn compress_bound(input_size : Int32) -> Int32 {
  if input_size < 0 || input_size > MAX_INPUT_SIZE {
    0
  } else {
    input_size + input_size / 255 + 16
  }
}

///|
/// Compresses `input` into one raw LZ4 block (LZ4 Block Format only: no frame
/// magic, no size header, no checksum) and returns freshly allocated `Bytes`.
///
/// Parameters:
/// - `input`: source uncompressed byte view. Its bytes are never modified;
///   only the view's own `[start_offset(), start_offset() + length())` range is
///   read, so unaligned subviews are handled exactly.
/// - `acceleration~`: greedy match-search acceleration factor. Values `< 1` are
///   clamped to `1` (`LZ4_ACCELERATION_DEFAULT`); values above `65537` are
///   clamped to `65537` (`LZ4_ACCELERATION_MAX`). Higher values probe fewer
///   positions on incompressible data and generally compress slightly worse.
/// - `simd~`: when `true` on `native` or `wasm`, match-length counting and
///   literal copying use 16-byte `V128` kernels; on `wasm-gc` and `js` (and when
///   `simd~` is `false`) scalar kernels run instead. Match probing, hash table
///   sizing, and match selection never depend on `simd`, so `compress` output
///   is **byte-identical** for `simd=true` and `simd=false` on every backend.
///
/// Format and edge guarantees:
/// - Output always obeys normative LZ4 end-of-block rules (final literals-only
///   sequence, at least `5` last literals whenever `input.length() >= 5`, last
///   match starting at least `12` uncompressed bytes before input end, and at
///   least one leading literal before the first match), so upstream
///   `LZ4_decompress_safe` and compliant decoders decode it back to `input`.
/// - Empty input returns `b"\x00"` (one zero token encoding 0 final literals).
/// - Input shorter than `13` bytes is emitted as one literal-only sequence.
/// - Output length never exceeds `compress_bound(input.length())`.
/// - Inputs larger than `0x7E000000` bytes abort with a clear message (upstream
///   `LZ4_MAX_INPUT_SIZE` limit).
///
/// Ownership: the returned `Bytes` is newly allocated for this call and never
/// aliases `input` or any other call's result.
///
/// ```mbt check
/// test {
///   let src = b"hello lz4, hello lz4, hello lz4, hello lz4!"
///   let block = @lz4.compress(src[:])
///   assert_eq(@lz4.compress(src[:], simd=false), block)
///   assert_eq(try! @lz4.decompress(block[:], max_output=src.length()), src)
/// }
/// ```
pub fn compress(
  input : BytesView,
  acceleration~ : Int32 = 1,
  simd~ : Bool = true,
) -> Bytes {
  if input.length() > MAX_INPUT_SIZE {
    abort("lz4: input exceeds LZ4_MAX_INPUT_SIZE (0x7E000000 bytes)")
  }
  compress_block_internal(input, acceleration, simd)
}

///|
/// Decompresses one complete raw LZ4 block from `input` and returns freshly
/// allocated exact-length `Bytes` of the decoded output.
///
/// Never reads outside the `input` `BytesView` (all indices are view-relative
/// and checked against `input.length()`), never writes past its working output
/// buffer, never panics on malformed bytes, and raises only `Lz4Error` on
/// invalid input. Results and errors are identical for `simd=true` and
/// `simd=false` on every backend.
///
/// Limit and capacity rules (checked in this order before reading `input`):
/// 1. `max_output < 0` raises `OutputOverflow(limit=max_output)`.
/// 2. `expected_size < -1` raises `OutputOverflow(limit=expected_size)`.
/// 3. `expected_size >= 0` and `expected_size > max_output` raises
///    `OutputOverflow(limit=max_output)`.
/// 4. Effective output limit and single working-buffer capacity `limit` is
///    `expected_size` when `expected_size >= 0`, and `max_output` otherwise.
///
/// Error mapping (all `offset` values are view-relative byte indices into
/// `input`, never indices into `input.data()`):
/// - `Truncated(offset=input.length())`: input ran out before completing the
///   current sequence (empty compressed view; truncated literal-length or
///   match-length `0xFF` extension chain; literal run longer than remaining
///   input; input ending right after a match with no final literal token).
/// - `Malformed(offset~)`:
///   - `offset` is the view-relative index of the first byte of the 2-byte
///     little-endian offset field when match offset is `0` or exceeds output
///     bytes produced so far (`offset > produced`).
///   - `offset` is `token_pos` (the sequence token's view-relative index) when
///     a sequence's literals leave `1..=7` input bytes after them but do not
///     reach `input.length()` (non-final sequence violating the `2 + 1 + 5 = 8`
///     byte `LASTLITERALS` input margin, or trailing bytes after a final
///     literal-only sequence).
/// - `OutputOverflow(limit=limit)`: a literal run or match run would produce
///   output past the effective `limit` from rule 4 (so when `expected_size`
///   is smaller than the stream's decoded size, `OutputOverflow(limit=expected_size)`
///   is raised; use `expected_size=-1` with a larger `max_output` to observe
///   `LengthMismatch` for oversized expectations).
/// - `LengthMismatch(expected=expected_size, actual=out_len)`: the block
///   decoded cleanly to the end of `input` with `out_len` bytes inside the
///   working capacity, `expected_size >= 0`, and `out_len != expected_size`
///   (here `0 <= out_len < expected_size`).
///
/// End-of-block strictness: decoding finishes only at a literals-only sequence
/// that consumes `input` to its exact end, and non-final sequences must leave at
/// least `8` input bytes after their literals (upstream `LZ4_decompress_safe`
/// input margin). Like `gaato/lz4` `decompress_block` and upstream
/// `LZ4_decompress_safe` with generous destination capacity, the decoder does
/// not separately reject a final literal run shorter than `5` bytes when the
/// remaining capacity is ample; blocks emitted by `compress` and by upstream
/// `LZ4_compress_fast` always satisfy all format end-of-block rules.
///
/// On success the returned `Bytes` has exact decoded length: zero-copy view of
/// the working buffer when `out_len == limit`, otherwise an exact-length copy.
/// The returned `Bytes` never aliases `input` and is not shared with any other
/// call. On `native` and `wasm` `simd~ = true` uses bounded `V128` literal and
/// overlap-safe match copies; on `wasm-gc` and `js` scalar copies run for both
/// `simd` values.
///
/// ```mbt check
/// test {
///   assert_eq(try! @lz4.decompress(b"\x00", max_output=0), b"")
///   assert_eq(try! @lz4.decompress(b"\x50hello", max_output=100), b"hello")
///   let r : Result[Bytes, @lz4.Lz4Error] = Ok(
///     @lz4.decompress(b"\x00\x00", max_output=10),
///   ) catch {
///     e => Err(e)
///   }
///   assert_true(r is Err(_))
/// }
/// ```
pub fn decompress(
  input : BytesView,
  max_output~ : Int32,
  expected_size~ : Int32 = -1,
  simd~ : Bool = true,
) -> Bytes raise Lz4Error {
  decompress_block_internal(input, max_output, expected_size, simd)
}
