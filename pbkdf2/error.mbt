///|
/// Error raised when PBKDF2-HMAC-SHA256 parameters are outside the supported range.
///
/// Match variants with `@pbkdf2.InvalidIterationCount(iter=...)` and
/// `@pbkdf2.InvalidKeyLength(length=...)`; both derive `Eq` and `Debug` and
/// implement `Show` (and `to_string`).
#derive(Eq, Debug)
pub(all) suberror Pbkdf2Error {
  /// Iteration count `iter` was less than 1 (`c` must be positive per RFC 8018).
  InvalidIterationCount(iter~ : Int32)
  /// Derived key byte length `key_len` was less than 1 or greater than 16777216 (16 MiB cap).
  InvalidKeyLength(length~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `Pbkdf2Error` diagnostic directly.
pub extend Pbkdf2Error with Show::{to_string}

///|
/// Formats `Pbkdf2Error` as human-readable diagnostic text via `Show`.
pub impl Show for Pbkdf2Error with fn output(self, logger) {
  match self {
    InvalidIterationCount(iter=i) =>
      logger.write_string(
        "pbkdf2: invalid iteration count \{i}; expected iter >= 1",
      )
    InvalidKeyLength(length=l) =>
      logger.write_string(
        "pbkdf2: invalid key length \{l}; expected 1..=16777216 (16 MiB cap)",
      )
  }
}
