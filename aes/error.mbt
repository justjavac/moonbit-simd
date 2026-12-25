///|
/// Error raised when an AES key, block input, or CTR IV has an invalid byte length.
///
/// `length` always carries the rejected byte length (an `Int32` byte count):
/// - `InvalidKeyLength`: `key.length()` for `Cipher::new` (valid values `16`, `24`,
///   `32` for AES-128, AES-192, and AES-256).
/// - `InvalidBlockLength`: `input.length()` for `encrypt_block`/`decrypt_block`
///   (valid value `16`) and for `encrypt_blocks`/`decrypt_blocks` (valid values
///   are multiples of `16`, including `0`).
/// - `InvalidIvLength`: `iv.length()` for `ctr_xor` (valid value `16`).
#derive(Eq, Debug)
pub(all) suberror AesError {
  /// Key byte length is not 16, 24, or 32.
  InvalidKeyLength(length~ : Int32)
  /// Block input byte length is not 16 or a non-negative multiple of 16.
  InvalidBlockLength(length~ : Int32)
  /// CTR initialization vector byte length is not 16.
  InvalidIvLength(length~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `AesError` diagnostic directly.
pub extend AesError with Show::{to_string}

///|
/// Formats `AesError` as human-readable diagnostic text via `Show`.
pub impl Show for AesError with fn output(self, logger) {
  match self {
    InvalidKeyLength(length=l) =>
      logger.write_string(
        "aes: invalid key length \{l}; expected 16, 24, or 32 bytes",
      )
    InvalidBlockLength(length=l) =>
      logger.write_string(
        "aes: invalid block input length \{l}; expected 16 or a multiple of 16 bytes",
      )
    InvalidIvLength(length=l) =>
      logger.write_string("aes: invalid CTR IV length \{l}; expected 16 bytes")
  }
}
