///|
/// Decompresses one complete raw RFC 1951 DEFLATE stream from `data` into freshly
/// allocated exact-length `Bytes` under an explicit uncompressed output bound.
///
/// Format: raw DEFLATE only (`wbits = -15` semantics) -- no RFC 1950 zlib header
/// or Adler-32 trailer and no RFC 1952 gzip header or CRC32 trailer. Supports
/// stored (`BTYPE=0`), fixed Huffman (`BTYPE=1`), and dynamic Huffman (`BTYPE=2`)
/// blocks, multi-block streams with 32 KiB window back-references across block
/// boundaries, length codes `257..285` (`3..258` bytes, code `285` = 258 with zero
/// extra bits), and distance codes `0..29` (`1..32768` bytes). Preset dictionaries
/// are not supported: every back-reference must satisfy `distance <=` bytes
/// already produced in this stream (matching `gaato/deflate` `decompress` without
/// `dictionary`).
///
/// Parameters:
/// - `data`: borrowed compressed input view. Only bytes in
///   `[0, data.length())` relative to the view are read (respecting
///   `data.start_offset()`, so unaligned subviews at offsets `0, 1, 7, 15`, etc.
///   are fully supported and never read sentinel or out-of-view bytes). `data`
///   is never mutated and never aliased by the returned `Bytes`.
/// - `max_output~` (required label): non-negative uncompressed output cap in
///   bytes. Every write checks `out_pos + n <= max_output` before writing, and
///   output buffer growth is bounded by `max_output`. `max_output = 0` succeeds
///   on streams that decode to zero bytes and raises `OutputOverflow(limit=0)`
///   on streams that emit at least one byte.
/// - `expected_size~` (optional label, default `-1`): when `>= 0`, preallocates
///   the exact output buffer capacity `expected_size` once (zero reallocation
///   when the decoded size matches) and at clean stream completion checks
///   `out_pos == expected_size`, raising `LengthMismatch` otherwise. Default `-1`
///   disables the exact-length check and starts from a small geometrically
///   growing buffer. Passing `expected_size = size` equal to the decoded size
///   returns `work` with zero copy via `unsafe_reinterpret_as_bytes()`.
/// - `simd~` (optional label, default `true`): match-copy kernel selector. On
///   `native` and `wasm`, `simd = true` uses `V128` `i8x16_splat` 16-byte stores
///   for `distance == 1` run fills and `v128_load`/`v128_store` 16-byte
///   non-overlapping copies for `distance >= 16` (only for full 16-byte chunks
///   within `len`, byte-exact tails otherwise). `simd = false` always uses scalar
///   match copy on every backend. On `wasm-gc` and `js`, `simd = true` falls back
///   to the scalar match-copy kernel. Stored blocks use core block blit
///   (`FixedArray.blit_from_bytes`) for both `simd` settings and on all backends.
///
/// Returns: exact-length `Bytes` of length `out_pos` (the uncompressed byte
/// count produced by the stream's `BFINAL=1` block). Each call allocates its own
/// output buffer and never returns bytes aliasing `data` or another call's result.
///
/// Trailing bits and bytes policy: bits after the last decoded code of the
/// `BFINAL=1` block in the final byte are padding and ignored, and any whole
/// trailing bytes after the final block are also ignored (decoding stops at the
/// final block's end). Note `gaato/deflate` `decompress` rejects trailing whole
/// bytes with `TrailingData`; benchmark and round-trip inputs are clean exact
/// streams without trailing bytes so both decoders succeed identically.
///
/// Error semantics (`InflateError`, `Eq, Debug, Show`; `offset` values are
/// view-relative byte indices relative to `data` start, independent of
/// `data.start_offset()`):
/// - `OutputOverflow(limit=max_output)` when `max_output < 0` (checked first),
///   when `expected_size > max_output` (`max_output >= 0`), or when decoded output
///   would exceed `max_output`; `OutputOverflow(limit=expected_size)` when
///   `expected_size < -1` and `max_output >= 0`. Parameter checks run before
///   reading `data` or allocating the output buffer.
/// - `LengthMismatch(expected=expected_size, actual=out_pos)` at clean stream
///   completion when `expected_size >= 0` and `out_pos != expected_size` (and no
///   `max_output` overflow occurred).
/// - `Truncated(offset=data.length())` when input bits/bytes run out before the
///   `BFINAL=1` block completes. Every proper prefix of a valid raw DEFLATE stream
///   (with `max_output` at least the full uncompressed length and default
///   `expected_size`) raises `Truncated`.
/// - `InvalidBlockType(offset=block_off)` for reserved `BTYPE=3` (`block_off` is
///   the byte containing the block header's first bit; `0` for a first-block
///   `0x07` byte), or `InvalidBlockType(offset=LEN_byte_index)` for stored
///   `LEN`/`NLEN` complement mismatch (`LEN` byte index after byte alignment).
/// - `InvalidHuffman` for `HLIT > 286` or `HDIST > 30` (matching C zlib
///   `inflate.c`), invalid over-subscribed/incomplete Huffman trees (incomplete
///   literal/length allowed only for a single length-1 code per `inftrees.c`;
///   all-zero distance code lengths allowed and rejected only if a match uses
///   the distance table; code-length trees must be complete), missing EOB code
///   256, bad repeat code `16`/`17`/`18` usage or overflow, or an unused
///   literal/length code slot (`op == 64`). Header/table errors use
///   `offset = block_off`; in-block invalid code slots use the symbol start byte.
/// - `InvalidDistance` for reserved literal/length symbols `286`/`287` (`op`
///   `203`/`77`), reserved distance symbols `30`/`31` or invalid distance table
///   entries, and `distance > out_pos` (distance reaching before output start).
///
/// ```mbt check
/// test {
///   let raw = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
///   assert_eq(
///     try! @inflate.inflate(raw[:], max_output=32, expected_size=11),
///     b"hello world",
///   )
///   assert_eq(
///     try! @inflate.inflate(raw[:], max_output=32, expected_size=11, simd=false),
///     b"hello world",
///   )
///   assert_eq(try! @inflate.inflate(b"\x03\x00"[:], max_output=0), b"")
/// }
/// ```
///
/// ```mbt check
/// test {
///   let raw = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
///   let err = try @inflate.inflate(raw[:], max_output=5) catch {
///     e => Some(e)
///   } noraise {
///     _ => None
///   }
///   assert_eq(err, Some(@inflate.OutputOverflow(limit=5)))
///   assert_eq(
///     try! @inflate.inflate(
///       b"\x01\x0b\x00\xf4\xff\x68\x65\x6c\x6c\x6f\x20\x77\x6f\x72\x6c\x64"[:],
///       max_output=11,
///       simd=false,
///     ),
///     b"hello world",
///   )
/// }
/// ```
pub fn inflate(
  data : BytesView,
  max_output~ : Int32,
  expected_size~ : Int32 = -1,
  simd~ : Bool = true,
) -> Bytes raise InflateError {
  decode_stream(data, max_output, expected_size, simd)
}
