///|
/// Error raised when a Poly1305 one-time key length is invalid.
///
/// In `InvalidKeyLength(length~)` the `length` field is the rejected key byte
/// length supplied by the caller (valid Poly1305 one-time keys are exactly
/// 32 bytes long: 16 bytes for the clamped polynomial key `r` and 16 bytes for
/// the additive pad `s`).
#derive(Eq, Debug)
pub(all) suberror Poly1305Error {
  /// Supplied key byte length differs from the required 32 bytes.
  InvalidKeyLength(length~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `Poly1305Error` diagnostic directly.
pub extend Poly1305Error with Show::{to_string}

///|
/// Formats `Poly1305Error` as human-readable diagnostic text via `Show`.
pub impl Show for Poly1305Error with fn output(self, logger) {
  match self {
    InvalidKeyLength(length=l) =>
      logger.write_string(
        "poly1305: invalid key length \{l}; expected 32 bytes",
      )
  }
}
