///|
/// Error raised by `unpack` for invalid arguments or truncated packed input.
///
/// Validation runs in this exact order before allocating the output array or
/// reading any input bytes (mirroring `colenc` `bit_unpack` precedence):
/// 1. `InvalidBitWidth(width=...)` when `bit_width < 0 || bit_width > 32`.
/// 2. `InvalidCount(count=...)` when `count < 0`.
/// 3. `TooManyValues(count=..., max_values=...)` when `count > max_values`
///    (a negative `max_values` also raises this variant because `count >= 0`
///    has already been established by step 2).
/// 4. `Truncated(needed=..., available=...)` when `ceil(count * bit_width / 8)`
///    exceeds `data.length()`. Both fields are byte counts as `Int32`:
///    `available` is `data.length()` and `needed` saturates at `2147483647`
///    only if a caller-supplied huge `max_values` allowed `need64` to exceed
///    `Int32` range before the length check rejected it.
#derive(Eq, Debug)
pub(all) suberror BitUnpackError {
  /// Bit width outside supported `0..=32` range; `width` is the rejected width.
  InvalidBitWidth(width~ : Int32)
  /// Negative value count requested; `count` is the rejected count.
  InvalidCount(count~ : Int32)
  /// Value count exceeds caller ceiling: `count` requested, `max_values` limit.
  TooManyValues(count~ : Int32, max_values~ : Int32)
  /// Packed view shorter than required: `needed` and `available` byte counts.
  Truncated(needed~ : Int32, available~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats a
/// human-readable `BitUnpackError` diagnostic directly.
pub extend BitUnpackError with Show::{to_string}

///|
/// Formats `BitUnpackError` as human-readable diagnostic text via `Show`.
pub impl Show for BitUnpackError with fn output(self, logger) {
  match self {
    InvalidBitWidth(width~) =>
      logger.write_string(
        "bitunpack: invalid bit width \{width}; expected 0..=32",
      )
    InvalidCount(count~) =>
      logger.write_string("bitunpack: negative value count \{count}")
    TooManyValues(count~, max_values~) =>
      logger.write_string(
        "bitunpack: value count \{count} exceeds max_values \{max_values}",
      )
    Truncated(needed~, available~) =>
      logger.write_string(
        "bitunpack: truncated packed input, need \{needed} bytes, available \{available} bytes",
      )
  }
}
