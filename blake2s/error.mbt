///|
/// Error raised when a BLAKE2s digest length or key length is out of range.
///
/// In both variants `length` is the rejected byte count supplied by the caller:
/// the requested digest byte length for `InvalidOutputLength` (valid range is
/// `1..=32`), or the supplied key byte length for `InvalidKeyLength` (valid range
/// is `0..=32`, where `0` selects unkeyed BLAKE2s).
#derive(Eq, Debug)
pub(all) suberror Blake2sError {
  /// Requested digest length in bytes is outside `1..=32`.
  InvalidOutputLength(length~ : Int32)
  /// Supplied key length in bytes exceeds `32` (empty keys are allowed).
  InvalidKeyLength(length~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `Blake2sError` diagnostic directly.
pub extend Blake2sError with Show::{to_string}

///|
/// Formats `Blake2sError` as human-readable diagnostic text via `Show`.
pub impl Show for Blake2sError with fn output(self, logger) {
  match self {
    InvalidOutputLength(length=l) =>
      logger.write_string(
        "blake2s: invalid output length \{l}; expected 1..=32 bytes",
      )
    InvalidKeyLength(length=l) =>
      logger.write_string(
        "blake2s: invalid key length \{l}; expected 0..=32 bytes",
      )
  }
}
