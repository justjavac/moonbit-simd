///|
/// Reports strict hexadecimal decoding or destination buffer errors.
///
/// `OddLength` carries the input length in bytes when it is not even; it is
/// raised before examining any digit, matching `hex-simd` parity-first checks.
/// `InvalidByte` reports the zero-based `offset` relative to the start of the
/// input view (never an absolute backing-buffer index) and the offending `byte`
/// value in `0..=255`. When several bytes are invalid, `InvalidByte` names the
/// first one, identically for `simd=false` and `simd=true`. `InvalidBuffer`
/// reports an invalid destination range for `decode_into`, with the requested
/// element `offset`, decoded byte count `required`, and destination element
/// `length`. `decode_into` raises every error before mutating the destination.
#derive(Eq, Debug)
pub(all) suberror HexError {
  /// Input byte length `length` is odd; no digit validation was attempted.
  OddLength(length~ : Int32)
  /// Byte value `byte` at view-relative `offset` is not ASCII `0-9`, `a-f`, `A-F`.
  InvalidByte(offset~ : Int32, byte~ : Byte)
  /// Destination `offset` or capacity cannot hold `required` output bytes.
  InvalidBuffer(offset~ : Int32, required~ : Int32, length~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `HexError` diagnostic directly.
pub extend HexError with Show::{to_string}

///|
/// Formats a `HexError` as human-readable diagnostic text via `Show`.
pub impl Show for HexError with fn output(self, logger) {
  match self {
    OddLength(length~) =>
      logger.write_string(
        "hex: odd input length \{length}; expected an even byte count",
      )
    InvalidByte(offset~, byte~) =>
      logger.write_string(
        "hex: invalid byte value \{byte.to_int()} at view offset \{offset}",
      )
    InvalidBuffer(offset~, required~, length~) =>
      logger.write_string(
        "hex: cannot write \{required} decoded bytes at offset \{offset} into FixedArray of length \{length}",
      )
  }
}
