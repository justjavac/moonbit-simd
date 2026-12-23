///|
/// Errors raised when constructing a ChaCha20 cipher or applying its keystream.
///
/// Every error is raised before any output buffer is allocated or modified,
/// so callers never observe partial keystream or partial ciphertext.
#derive(Eq, Debug)
pub suberror ChaChaError {
  /// The supplied key length differs from 32 bytes.
  InvalidKeyLength
  /// The supplied nonce length differs from 12 bytes.
  InvalidNonceLength
  /// The requested byte range would use a block counter above `0xFFFFFFFF`.
  CounterOverflow
}
