///|
/// Error raised when Argon2 password hashing parameters fail validation.
///
/// Every variant is raised before any memory arena is allocated and before any
/// password, salt, secret, or associated-data byte is read:
/// - `InvalidLanes(lanes~)` when `lanes < 1` or `lanes > 16777215` (`2^24 - 1`).
/// - `InvalidPasses(passes~)` when `passes < 1` or `passes > 16777216` (`2^24`).
/// - `InvalidOutputLength(length~)` when `out_len < 4` or `out_len > 16777216`.
/// - `InvalidMemory(memory~)` when `memory` (in KiB) is below `8 * lanes` or
///   above `1048576` KiB (1 GiB). The `8 * lanes` comparison uses `Int64` math
///   so hostile inputs never overflow `Int32`.
/// - `InvalidSaltLength(length~)` when `salt.length() < 8` bytes (RFC 9106 §3.2
///   minimum and upstream `ARGON2_MIN_SALT_LENGTH = 8`; 16 bytes or more is
///   recommended for new password storage).
#derive(Eq, Debug)
pub(all) suberror Argon2Error {
  /// Rejected memory cost in KiB (below `8 * lanes` or above 1 GiB cap).
  InvalidMemory(memory~ : Int32)
  /// Rejected pass count (`passes < 1` or `passes > 16777216`).
  InvalidPasses(passes~ : Int32)
  /// Rejected lane count (`lanes < 1` or `lanes > 16777215`).
  InvalidLanes(lanes~ : Int32)
  /// Rejected salt byte length (`salt.length() < 8`).
  InvalidSaltLength(length~ : Int32)
  /// Rejected tag byte length (`out_len < 4` or `out_len > 16777216`).
  InvalidOutputLength(length~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method on `Argon2Error`.
pub extend Argon2Error with Show::{to_string}

///|
/// Formats `Argon2Error` as human-readable diagnostic text via `Show`.
pub impl Show for Argon2Error with fn output(self, logger) {
  match self {
    InvalidMemory(memory=m) =>
      logger.write_string(
        "argon2: invalid memory \{m} KiB; expected 8 * lanes .. 1048576 KiB (inclusive)",
      )
    InvalidPasses(passes=t) =>
      logger.write_string(
        "argon2: invalid passes \{t}; expected 1 .. 16777216 (inclusive)",
      )
    InvalidLanes(lanes=p) =>
      logger.write_string(
        "argon2: invalid lanes \{p}; expected 1 .. 16777215 (inclusive)",
      )
    InvalidSaltLength(length=n) =>
      logger.write_string(
        "argon2: invalid salt length \{n}; expected at least 8 bytes",
      )
    InvalidOutputLength(length=n) =>
      logger.write_string(
        "argon2: invalid output length \{n}; expected 4 .. 16777216 bytes (inclusive)",
      )
  }
}
