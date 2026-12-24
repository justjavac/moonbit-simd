///|
/// Error raised by strict raw LZ4 block decompression.
///
/// All `offset` fields are zero-based byte offsets relative to the start of
/// the supplied compressed `input` `BytesView` (never absolute indices into a
/// backing `Bytes`). All `limit` and `expected`/`actual` fields count decoded
/// output bytes. Identical inputs and parameters produce identical `Lz4Error`
/// values for `simd=false` and `simd=true` on every backend.
#derive(Eq, Debug)
pub(all) suberror Lz4Error {
  /// Compressed input ended before the current sequence completed (`offset`
  /// is always `input.length()`, the view-relative byte index at which more
  /// input bytes were required). Raised for an empty compressed view, missing
  /// literal-length or match-length extension bytes, literal runs extending
  /// past `input.length()`, and input ending immediately after a match with
  /// no final literal-only sequence token.
  Truncated(offset~ : Int32)
  /// Structural format violation at view-relative byte `offset`: zero match
  /// offset or match offset greater than the number of output bytes produced
  /// so far (`offset` is the view-relative index of the first byte of the
  /// 2-byte little-endian offset field), or a non-final sequence whose
  /// literals leave between 1 and 7 compressed input bytes (`offset` is then
  /// the view-relative index of that sequence's token byte, which also covers
  /// trailing garbage bytes after an intended last literal-only sequence and
  /// non-final sequences that violate the `LASTLITERALS` input margin).
  Malformed(offset~ : Int32)
  /// Decoded output would exceed the effective output limit `limit` (or a
  /// limit parameter itself was invalid). `limit` equals `max_output` when
  /// `max_output < 0` or when `expected_size > max_output >= 0`; equals
  /// `expected_size` when `expected_size < -1`; otherwise equals the active
  /// output capacity (`expected_size` if `expected_size >= 0`, else
  /// `max_output`) that a literal run or match run would exceed.
  OutputOverflow(limit~ : Int32)
  /// Compressed block decoded cleanly to `actual` output bytes within the
  /// effective capacity `expected_size`, but `actual != expected` (always
  /// `0 <= actual < expected` when raised, since writes never exceed
  /// `expected_size`). Raised only when `expected_size >= 0`.
  LengthMismatch(expected~ : Int32, actual~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `Lz4Error` diagnostic directly.
pub extend Lz4Error with Show::{to_string}

///|
/// Formats an `Lz4Error` as human-readable diagnostic text via `Show`.
pub impl Show for Lz4Error with fn output(self, logger) {
  match self {
    Truncated(offset~) =>
      logger.write_string(
        "lz4: truncated block input at view byte offset \{offset}",
      )
    Malformed(offset~) =>
      logger.write_string(
        "lz4: malformed block sequence at view byte offset \{offset}",
      )
    OutputOverflow(limit~) =>
      logger.write_string("lz4: decoded output exceeds limit \{limit} bytes")
    LengthMismatch(expected~, actual~) =>
      logger.write_string(
        "lz4: decoded size \{actual} bytes does not match expected_size \{expected}",
      )
  }
}
