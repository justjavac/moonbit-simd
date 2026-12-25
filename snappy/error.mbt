///|
/// Error raised by bounded raw Snappy decompression.
///
/// All `offset` fields are zero-based byte indices relative to the start of the
/// supplied compressed `input` `BytesView` (never absolute indices into a backing
/// `Bytes`). All `limit`, `expected`, and `actual` fields count uncompressed output
/// bytes. Identical inputs and parameters produce identical `SnappyError` values
/// for `simd=false` and `simd=true` on every backend.
#derive(Eq, Debug)
pub(all) suberror SnappyError {
  /// Compressed input ended inside the preamble varint or inside an element's
  /// length-extension, offset, or literal-payload bytes, or ended cleanly after
  /// complete elements with fewer than `declared` output bytes produced (after
  /// passing all pre-allocation header checks, so `declared > 22 *` remaining
  /// input bytes such as `b"\x01"` raises `Corrupt(offset=0)` first). `offset`
  /// always equals `input.length()`, the view-relative position at which more
  /// input bytes were required.
  Truncated(offset~ : Int32)
  /// Structural format violation in the stream. `offset` is `0` for a preamble
  /// varint overflow/length-encoding error or an impossible declared length
  /// (exceeding `22 *` remaining input bytes), and otherwise the view-relative
  /// byte index of the offending element's tag byte (zero copy offset, copy
  /// offset greater than output produced so far, literal/copy output exceeding
  /// the declared uncompressed length, or an extra element/trailing byte after
  /// the declared uncompressed length has already been produced).
  Corrupt(offset~ : Int32)
  /// A limit parameter or declared length violates the output limit. `limit`
  /// equals `max_output` when `max_output < 0`, when `expected_size > max_output >= 0`,
  /// or when the preamble's declared length exceeds `max_output`; equals
  /// `expected_size` when `expected_size < -1`. Raised before allocating the
  /// output buffer.
  OutputOverflow(limit~ : Int32)
  /// Raised before allocating the output buffer when `expected_size >= 0` and the
  /// preamble's declared uncompressed length `actual` differs from `expected`
  /// (`expected_size`), after the `declared > max_output` limit check has passed.
  LengthMismatch(expected~ : Int32, actual~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `SnappyError` diagnostic directly.
pub extend SnappyError with Show::{to_string}

///|
/// Formats a `SnappyError` as human-readable diagnostic text via `Show`.
pub impl Show for SnappyError with fn output(self, logger) {
  match self {
    Truncated(offset~) =>
      logger.write_string(
        "snappy: truncated raw stream at view byte offset \{offset}",
      )
    Corrupt(offset~) =>
      logger.write_string(
        "snappy: corrupt raw stream element or header at view byte offset \{offset}",
      )
    OutputOverflow(limit~) =>
      logger.write_string(
        "snappy: decoded length exceeds output limit \{limit}",
      )
    LengthMismatch(expected~, actual~) =>
      logger.write_string(
        "snappy: header declared length \{actual} bytes does not match expected_size \{expected}",
      )
  }
}
