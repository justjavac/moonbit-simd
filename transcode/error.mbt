///|
/// Error raised by strict UTF-8 <-> UTF-16LE transcoding and UTF-8 length sizing.
///
/// All offsets are zero-based **byte offsets relative to the start of the
/// supplied `BytesView`** (never absolute indices into a backing `Bytes`), and
/// are identical for `simd=false` and `simd=true` on every backend.
#derive(Eq, Debug)
pub(all) suberror TranscodeError {
  /// Malformed UTF-8 sequence starting at view-relative byte offset `offset`:
  /// overlong forms, UTF-8-encoded surrogates, code points above `U+10FFFF`,
  /// stray lead bytes `0xC0..0xC1`/`0xF5..0xFF`, lone continuation bytes, bad
  /// continuation bytes, and truncated sequences all report the offset of the
  /// first byte of the malformed sequence (`valid_up_to` semantics).
  InvalidUtf8(Int32)
  /// UTF-16LE input byte length is odd. Raised before inspecting content.
  OddByteLength
  /// Unpaired or misordered UTF-16 code unit at view-relative **byte** offset
  /// `offset` (`2 * code_unit_index`): a high surrogate at end of input or
  /// followed by a non-low-surrogate reports that high surrogate's byte
  /// offset; a low surrogate without an immediately preceding high surrogate
  /// reports that low surrogate's byte offset.
  InvalidUtf16(Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `TranscodeError` diagnostic directly.
pub extend TranscodeError with Show::{to_string}

///|
/// Formats `TranscodeError` as human-readable diagnostic text via `Show`.
pub impl Show for TranscodeError with fn output(self, logger) {
  match self {
    InvalidUtf8(offset) =>
      logger.write_string(
        "transcode: invalid UTF-8 sequence starting at byte offset \{offset}",
      )
    OddByteLength =>
      logger.write_string("transcode: odd UTF-16LE input byte length")
    InvalidUtf16(offset) =>
      logger.write_string(
        "transcode: invalid UTF-16LE surrogate sequence at byte offset \{offset}",
      )
  }
}
