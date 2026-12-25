///|
/// Error raised by `key` when a scrypt parameter fails validation.
///
/// Validation runs in the fixed order `n` -> `r` -> `p` -> `out_len` before any
/// buffer allocation and before reading any byte of `password` or `salt`.
/// All size products and bounds are evaluated in `Int64` or by integer division,
/// so extreme `Int32` inputs never wrap `Int32`/`Int64` arithmetic or trigger OOM.
#derive(Eq, Debug)
pub(all) suberror ScryptError {
  /// `n` is not a power of two greater than or equal to 2
  /// (`n < 2 || (n & (n - 1)) != 0`).
  InvalidN(n~ : Int32)
  /// `r` is less than 1, exceeds `16777216`, or would make the per-chain ROMix
  /// arena `128 * n * r` exceed 64 MiB (`67108864` bytes) for the supplied `n`.
  InvalidR(r~ : Int32)
  /// `p` is less than 1, `128 * r * p >= 2^30` (RFC/RustCrypto block-counter bound),
  /// or `128 * r * p > 16777216` (16 MiB initial `B` cap).
  InvalidP(p~ : Int32)
  /// `out_len` is less than 1 or exceeds the 16 MiB cap (`16777216` bytes).
  InvalidKeyLength(length~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `ScryptError` diagnostic directly.
pub extend ScryptError with Show::{to_string}

///|
/// Formats `ScryptError` as human-readable diagnostic text via `Show`.
pub impl Show for ScryptError with fn output(self, logger) {
  match self {
    InvalidN(n=nv) =>
      logger.write_string(
        "scrypt: invalid N \{nv}; N must be a power of two >= 2",
      )
    InvalidR(r=rv) =>
      logger.write_string(
        "scrypt: invalid r \{rv}; expected r >= 1 with 128 * N * r <= 67108864 bytes and r <= 16777216",
      )
    InvalidP(p=pv) =>
      logger.write_string(
        "scrypt: invalid p \{pv}; expected p >= 1 with 128 * r * p < 2^30 and 128 * r * p <= 16777216 bytes",
      )
    InvalidKeyLength(length=lv) =>
      logger.write_string(
        "scrypt: invalid out_len \{lv}; expected 1 <= out_len <= 16777216",
      )
  }
}
