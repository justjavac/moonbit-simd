///|
/// Error raised by unsigned 64-bit LEB128 (`UInt64`) decoding in `decode_u64` and
/// `decode_u64s`.
///
/// All offsets are zero-based **byte offsets relative to the start of the
/// supplied `BytesView`** (never absolute indices into a backing `Bytes`) and
/// are identical for `simd=false` and `simd=true` on every backend:
///
/// - `decode_u64(input, at=at)` raises `Truncated(offset=at)` on entry when
///   `at < 0` or `at >= input.length()` (including `input` empty and `at = 0`,
///   where `offset` is `0`), and raises `Truncated(offset=input.length())` when
///   a multi-octet value's continuation bits run to the end of the view. It
///   raises `Overflow(offset=at + 9)` when a 10th octet exists inside the view
///   at `at + 9` and is any byte other than `0x00` or `0x01` (both `0x02..0x7F`
///   value overflow and `0x80..0xFF` continuation on the 10th octet). Missing
///   10th octet (view ends after nine `0x80..0xFF` continuation octets) reports
///   `Truncated`, because view bounds are checked before reading the 10th octet.
/// - `decode_u64s(input, count)` raises `InvalidCount(count=count)` for
///   `count < 0` before inspecting `input`. During decoding from stream byte
///   offset `0`, `Truncated.offset` is the stream byte position where the next
///   octet was needed (which equals `input.length()` because decoding advances
///   contiguously), and `Overflow.offset` is the view-relative byte index of
///   the overflowing 10th octet (`value_start + 9`).
#derive(Eq, Debug)
pub(all) suberror VarIntError {
  /// Input ended before a terminating octet (continuation bit `0x80` clear) or
  /// before the 10th octet was present. `offset` is the view-relative byte index
  /// where an octet was needed: `input.length()` when the view ran out mid-value,
  /// or the supplied starting `at` when `at < 0` or `at >= input.length()` on
  /// `decode_u64` entry.
  Truncated(offset~ : Int32)
  /// `UInt64` value overflow at the 10th octet: a 10th octet is present inside
  /// the view at byte index `offset` and is not `0x00` or `0x01` (its value bits
  /// exceed bit 63, or its continuation bit `0x80` is set, requiring an 11th
  /// octet). `offset` equals `at + 9` for `decode_u64` and `value_start + 9` for
  /// `decode_u64s`.
  Overflow(offset~ : Int32)
  /// Negative element `count` passed to `decode_u64s`; `count` carries the
  /// rejected count value. Checked before reading any input bytes.
  InvalidCount(count~ : Int32)
}

///|
/// Promotes `Show::to_string` to a method so `err.to_string()` formats the
/// human-readable `VarIntError` diagnostic directly.
pub extend VarIntError with Show::{to_string}

///|
/// Formats `VarIntError` as human-readable diagnostic text via `Show`.
pub impl Show for VarIntError with fn output(self, logger) {
  match self {
    Truncated(offset~) =>
      logger.write_string(
        "varint: truncated input, needed next octet at byte offset \{offset}",
      )
    Overflow(offset~) =>
      logger.write_string(
        "varint: UInt64 overflow at 10th octet byte offset \{offset}",
      )
    InvalidCount(count~) =>
      logger.write_string("varint: negative decode count \{count}")
  }
}
