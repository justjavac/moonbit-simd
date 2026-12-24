///|
/// Error raised when a BLAKE2b digest length or key length is out of range.
///
/// In both variants `length` is the rejected size in bytes: the requested
/// digest byte length for `InvalidLength` (valid range `1..=64`), or the
/// supplied key byte length for `InvalidKeyLength` (valid range `0..=64`).
#derive(Eq, Debug)
pub(all) suberror Blake2Error {
  /// Requested digest length in bytes is outside `1..=64`.
  InvalidLength(length~ : Int32)
  /// Supplied key length in bytes exceeds `64`.
  InvalidKeyLength(length~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `Blake2Error` diagnostic directly.
pub extend Blake2Error with Show::{to_string}

///|
/// Formats `Blake2Error` as human-readable diagnostic text via `Show`.
pub impl Show for Blake2Error with fn output(self, logger) {
  match self {
    InvalidLength(length=l) =>
      logger.write_string(
        "blake2: invalid digest length \{l}; expected 1..=64 bytes",
      )
    InvalidKeyLength(length=l) =>
      logger.write_string(
        "blake2: invalid key length \{l}; expected 0..=64 bytes",
      )
  }
}
