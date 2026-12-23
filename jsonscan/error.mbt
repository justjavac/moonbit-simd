///|
/// Error raised by `structural_positions` when stage-1 string scanning finishes
/// inside an unclosed string literal.
///
/// `UnclosedString(offset)` carries `offset` relative to the start of the
/// `BytesView` passed to `structural_positions` (never an absolute backing-buffer
/// offset). It is the exact byte index of the unmatched opening double quote of
/// the string literal that is still open at the end of the view.
#derive(Eq, Debug)
pub(all) suberror ScanError {
  /// The string literal opened by the unescaped quote at view-relative byte
  /// `offset` never closed before the end of the view.
  UnclosedString(Int32)
}

///|
/// Promotes `Show::to_string` to a method on `ScanError`.
pub extend ScanError with Show::{to_string}

///|
/// Formats a `ScanError` as a human-readable diagnostic message.
pub impl Show for ScanError with fn output(self, logger) {
  match self {
    UnclosedString(offset) =>
      logger.write_string(
        "jsonscan: unclosed string starting at view byte offset \{offset}",
      )
  }
}

///|
/// Error raised by `unescape` while decoding one complete JSON string token.
///
/// Every `Int32` payload is a zero-based byte offset relative to the start of
/// the `input` `BytesView` passed to `unescape` (not relative to the backing
/// `Bytes` buffer and not after leading whitespace). All errors are reported
/// for the first offending construct in left-to-right content order, except
/// `TrailingCharacters` and `InvalidUtf8` which are checked after the closing
/// quote (`TrailingCharacters` before `InvalidUtf8`).
#derive(Eq, Debug)
pub(all) suberror UnescapeError {
  /// After skipping leading JSON whitespace, the view is empty or its first
  /// non-whitespace byte is not `"`.
  NotStringLiteral
  /// No unescaped closing `"` was reached before the end of the view (including
  /// EOF inside a `\` escape, before all 4 hex digits of `\uXXXX`, or immediately
  /// after a high surrogate's hex digits with no following byte).
  UnclosedString
  /// Byte at view-relative `offset` is the first non-JSON-whitespace byte after
  /// the closing `"`.
  TrailingCharacters(Int32)
  /// Escape beginning at the backslash at view-relative `offset` is invalid:
  /// an unrecognized simple escape character, or non-hex digit(s) among the
  /// four hex digits of a `\uXXXX` escape. For a malformed second `\u` escape
  /// following a high surrogate, `offset` is the second escape's backslash.
  InvalidEscape(Int32)
  /// Unescaped byte `< 0x20` at view-relative `offset` inside the string.
  InvalidControlChar(Int32)
  /// Unpaired UTF-16 surrogate `\uXXXX` whose `\` is at view-relative `offset`:
  /// a lone low surrogate (`\uDC00`..`\uDFFF`), or a high surrogate
  /// (`\uD800`..`\uDBFF`) not immediately followed by `\u` and a valid low
  /// surrogate in `\uDC00`..`\uDFFF`. Matches core `@json.parse` rejection.
  InvalidSurrogate(Int32)
  /// Decoded UTF-8 bytes are malformed. `offset` is the view-relative input byte
  /// position of the raw input byte that produced the start of the first
  /// malformed UTF-8 sequence in the unescaped output.
  InvalidUtf8(Int32)
}

///|
/// Promotes `Show::to_string` to a method on `UnescapeError`.
pub extend UnescapeError with Show::{to_string}

///|
/// Formats an `UnescapeError` as a human-readable diagnostic message.
pub impl Show for UnescapeError with fn output(self, logger) {
  match self {
    NotStringLiteral =>
      logger.write_string("jsonscan: input is not a JSON string literal")
    UnclosedString =>
      logger.write_string("jsonscan: unclosed JSON string literal")
    TrailingCharacters(offset) =>
      logger.write_string(
        "jsonscan: trailing non-whitespace byte after closing quote at view offset \{offset}",
      )
    InvalidEscape(offset) =>
      logger.write_string(
        "jsonscan: invalid escape sequence at view byte offset \{offset}",
      )
    InvalidControlChar(offset) =>
      logger.write_string(
        "jsonscan: unescaped control character at view byte offset \{offset}",
      )
    InvalidSurrogate(offset) =>
      logger.write_string(
        "jsonscan: unpaired surrogate escape at view byte offset \{offset}",
      )
    InvalidUtf8(offset) =>
      logger.write_string(
        "jsonscan: invalid UTF-8 byte in string content at view byte offset \{offset}",
      )
  }
}
