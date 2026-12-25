///|
/// Error raised when constructing or using an RFC 8439 ChaCha20-Poly1305 cipher.
///
/// Every error is raised before any plaintext is decrypted or returned and
/// before any partial output is exposed to the caller:
/// - `InvalidKeyLength(length~)` reports the rejected key byte length (valid
///   keys are exactly 32 bytes). Raised by `ChaChaPoly::new` before reading key
///   bytes or allocating state.
/// - `InvalidNonceLength(length~)` reports the rejected nonce byte length
///   (valid IETF nonces are exactly 12 bytes). Raised by `seal` and `open`
///   before reading `plain`/`cipher`/`aad` or allocating output.
/// - `InvalidCiphertextLength(length~)` reports the rejected `ciphertext || tag`
///   byte length in `open` when it is below 16. Checked after nonce length and
///   before computing the MAC or allocating plaintext.
/// - `AuthenticationFailed` reports that the 16-byte Poly1305 tag did not match
///   after a full 16-byte constant-time fold. `open` never decrypts and never
///   allocates a plaintext buffer on this path.
#derive(Eq, Debug)
pub(all) suberror ChaChaPolyError {
  /// Supplied key byte length differs from the required 32 bytes.
  InvalidKeyLength(length~ : Int32)
  /// Supplied nonce byte length differs from the required 12 bytes.
  InvalidNonceLength(length~ : Int32)
  /// Supplied ciphertext-plus-tag byte length is less than the 16-byte tag size.
  InvalidCiphertextLength(length~ : Int32)
  /// Computed authentication tag differs from the supplied tag.
  AuthenticationFailed
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `ChaChaPolyError` diagnostic directly.
pub extend ChaChaPolyError with Show::{to_string}

///|
/// Formats `ChaChaPolyError` as human-readable diagnostic text via `Show`.
pub impl Show for ChaChaPolyError with fn output(self, logger) {
  match self {
    InvalidKeyLength(length=l) =>
      logger.write_string(
        "chachapoly: invalid key length \{l}; expected 32 bytes",
      )
    InvalidNonceLength(length=l) =>
      logger.write_string(
        "chachapoly: invalid nonce length \{l}; expected 12 bytes",
      )
    InvalidCiphertextLength(length=l) =>
      logger.write_string(
        "chachapoly: invalid ciphertext length \{l}; expected at least 16 bytes",
      )
    AuthenticationFailed =>
      logger.write_string("chachapoly: authentication failed")
  }
}
