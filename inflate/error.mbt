///|
/// Error raised by bounded raw RFC 1951 DEFLATE decompression (`inflate`).
///
/// All `offset` fields are zero-based byte indices relative to the start of the
/// supplied compressed `data` `BytesView` (never absolute indices into a backing
/// `Bytes`, so unaligned subviews report view-relative offsets). All `limit`,
/// `expected`, and `actual` fields count uncompressed output bytes. Identical
/// inputs and parameters produce identical `InflateError` values for
/// `simd=false` and `simd=true` on every backend.
#derive(Eq, Debug)
pub(all) suberror InflateError {
  /// Output limit violation. `limit` equals `max_output` when `max_output < 0`,
  /// when `expected_size > max_output` (and `max_output >= 0`), or when decoded
  /// output would exceed `max_output`; equals `expected_size` when
  /// `expected_size < -1` and `max_output >= 0`. Parameter violations are raised
  /// before reading `data` or allocating the output buffer.
  OutputOverflow(limit~ : Int32)
  /// Clean stream completion produced `actual` uncompressed bytes while
  /// `expected_size >= 0` requested `expected` (`expected_size`) bytes.
  LengthMismatch(expected~ : Int32, actual~ : Int32)
  /// Input bitstream ended before a complete `BFINAL=1` block finished (block
  /// header, stored `LEN`/`NLEN` or payload, code-length code, dynamic header,
  /// literal/length or distance code, or extra bits cut short). `offset` always
  /// equals `data.length()`, the view-relative position where more input was
  /// required.
  Truncated(offset~ : Int32)
  /// Invalid block header: reserved `BTYPE=3` (`offset` is the view-relative byte
  /// index containing the block header's first bit) or stored block `LEN`/`NLEN`
  /// one's-complement mismatch (`offset` is the view-relative byte index of the
  /// `LEN` low byte after byte alignment).
  InvalidBlockType(offset~ : Int32)
  /// Invalid Huffman structure or literal/length code: `HLIT > 286` or
  /// `HDIST > 30` (matching C zlib `inflate.c`), over-subscribed or incomplete
  /// code-length code, over-subscribed literal/length or distance code,
  /// incomplete literal/length or distance code (except single-code length-1 or
  /// all-zero distance trees allowed by zlib `inftrees.c`), missing end-of-block
  /// code 256, invalid code-length repeat (`16` without a previous length or
  /// repeat running past `HLIT + HDIST`), invalid code-length table entry, or an
  /// unused/invalid literal/length code slot (`op == 64`). `offset` is
  /// `block_off` (view-relative byte index of the offending block's header
  /// start) for header/table errors, and the offending symbol's start byte
  /// for an invalid in-block literal/length code slot.
  InvalidHuffman(offset~ : Int32)
  /// Invalid length/distance code or back-reference: reserved literal/length
  /// symbols `286`/`287` in the fixed table, reserved distance symbols `30`/`31`
  /// or an invalid distance code slot (`op` without base-bits flag) in a
  /// distance table, or a match distance exceeding uncompressed bytes produced
  /// so far (`distance > out_pos`, including `distance <= 0` defensively).
  /// `offset` is the view-relative byte index where the offending distance code
  /// begins (`sym_off` for reserved length symbols 286/287, i.e. start of that
  /// literal/length symbol's code).
  InvalidDistance(offset~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `InflateError` diagnostic directly.
pub extend InflateError with Show::{to_string}

///|
/// Formats an `InflateError` as human-readable diagnostic text via `Show`.
pub impl Show for InflateError with fn output(self, logger) {
  match self {
    OutputOverflow(limit~) =>
      logger.write_string(
        "inflate: decoded output exceeds or misstates output limit \{limit}",
      )
    LengthMismatch(expected~, actual~) =>
      logger.write_string(
        "inflate: decoded length \{actual} does not match expected_size \{expected}",
      )
    Truncated(offset~) =>
      logger.write_string(
        "inflate: truncated raw DEFLATE stream needing input at view byte offset \{offset}",
      )
    InvalidBlockType(offset~) =>
      logger.write_string(
        "inflate: invalid block type or stored LEN/NLEN at view byte offset \{offset}",
      )
    InvalidHuffman(offset~) =>
      logger.write_string(
        "inflate: invalid Huffman code or table at view byte offset \{offset}",
      )
    InvalidDistance(offset~) =>
      logger.write_string(
        "inflate: invalid length/distance code or back-reference at view byte offset \{offset}",
      )
  }
}
