///|
/// Writes `2 * length` ASCII hex bytes for `source[start, start + length)` into
/// `output` starting at element index `dst` using `pairs`.
/// Callers guarantee `length >= 0` and enough destination capacity.
fn encode_bytes_range(
  pairs : FixedArray[UInt16],
  source : Bytes,
  start : Int32,
  length : Int32,
  output : FixedArray[Byte],
  dst : Int32,
) -> Unit {
  for i = 0; i < length; i = i + 1 {
    let byte = source.unsafe_get(start + i).to_int()
    output.unsafe_write_uint16_le(dst + i * 2, pairs.unsafe_get(byte))
  }
}

///|
/// Writes `4 * length` UTF-16LE bytes for `source[start, start + length)` into
/// `output` starting at byte index `dst_byte` using precomputed pair words.
/// Callers guarantee `length >= 0` and enough destination byte capacity.
fn encode_utf16_range(
  words : FixedArray[UInt32],
  source : Bytes,
  start : Int32,
  length : Int32,
  output : FixedArray[Byte],
  dst_byte : Int32,
) -> Unit {
  for i = 0; i < length; i = i + 1 {
    let byte = source.unsafe_get(start + i).to_int()
    output.unsafe_write_uint32_le(dst_byte + i * 4, words.unsafe_get(byte))
  }
}

///|
/// Encodes a whole `BytesView` as lowercase or uppercase ASCII hex bytes into
/// `output` at element `offset` without SIMD. Capacity is pre-checked by callers.
fn encode_bytes_scalar(
  data : BytesView,
  output : FixedArray[Byte],
  offset : Int32,
  uppercase : Bool,
) -> Unit {
  let pairs = if uppercase { upper_pairs } else { lower_pairs }
  encode_bytes_range(
    pairs,
    data.data(),
    data.start_offset(),
    data.length(),
    output,
    offset,
  )
}

///|
/// Encodes a whole `BytesView` as UTF-16LE code units of hex text into `output`
/// (length `4 * data.length()`) without SIMD. Capacity is pre-checked by callers.
fn encode_utf16_scalar(
  data : BytesView,
  output : FixedArray[Byte],
  uppercase : Bool,
) -> Unit {
  let words = if uppercase { upper_utf16_words } else { lower_utf16_words }
  encode_utf16_range(
    words,
    data.data(),
    data.start_offset(),
    data.length(),
    output,
    0,
  )
}

///|
/// Returns the view-relative index in `[start, end)` of the first non-hex byte,
/// or `start` itself when none exists (`start < end` guaranteed by callers).
/// Used only on error paths after a scalar flag or vector mask rejected a block.
fn find_first_invalid_or(text : BytesView, start : Int32, end : Int32) -> Int32 {
  let source = text.data()
  let base = text.start_offset()
  for k = start; k < end; k = k + 1 {
    if unhex_table.unsafe_get(source.unsafe_get(base + k).to_int()) == 255 {
      return k
    }
  }
  start
}

///|
/// Strictly decodes even-length hex bytes `text[start, end)` into `output`
/// starting at element `dst`, raising `InvalidByte` at the first invalid byte's
/// view-relative offset. Callers guarantee `start <= end`, an even count
/// `end - start`, and destination capacity for `(end - start) / 2` bytes.
///
/// Accumulates `unhex` flags across 16 characters (8 output bytes) like upstream
/// `decode_long` (`flag == 0xff` iff any byte is invalid because `0xff` absorbs
/// bitwise OR and valid nibbles are `< 16`). Decoded bytes pack into two `UInt32`
/// words written with one 32-bit store per 4 bytes (measured ~25-30% faster than
/// per-byte stores on native). On failure, rescans the failing 16-char block
/// before writing any of its bytes to report the exact first offending byte.
fn decode_scalar_range(
  text : BytesView,
  start : Int32,
  end : Int32,
  output : FixedArray[Byte],
  dst : Int32,
) -> Unit raise HexError {
  let source = text.data()
  let base = text.start_offset()
  let table = unhex_table
  let mut i = start
  let mut w = dst
  while end - i >= 16 {
    let mut flag = 0U
    let mut w0 = 0U
    let mut w1 = 0U
    for p in 0..<4 {
      let hi = table
        .unsafe_get(source.unsafe_get(base + i + 2 * p).to_int())
        .to_uint()
      let lo = table
        .unsafe_get(source.unsafe_get(base + i + 2 * p + 1).to_int())
        .to_uint()
      flag = flag | hi | lo
      w0 = w0 | (((hi << 4) | lo) << (8 * p))
    }
    for p in 0..<4 {
      let hi = table
        .unsafe_get(source.unsafe_get(base + i + 8 + 2 * p).to_int())
        .to_uint()
      let lo = table
        .unsafe_get(source.unsafe_get(base + i + 8 + 2 * p + 1).to_int())
        .to_uint()
      flag = flag | hi | lo
      w1 = w1 | (((hi << 4) | lo) << (8 * p))
    }
    if flag == 0xffU {
      let bad = find_first_invalid_or(text, i, i + 16)
      raise InvalidByte(offset=bad, byte=text[bad])
    }
    output.unsafe_write_uint32_le(w, w0)
    output.unsafe_write_uint32_le(w + 4, w1)
    i += 16
    w += 8
  }
  while i < end {
    let hi = table.unsafe_get(source.unsafe_get(base + i).to_int()).to_int()
    if hi == 255 {
      raise InvalidByte(offset=i, byte=text[i])
    }
    let lo = table.unsafe_get(source.unsafe_get(base + i + 1).to_int()).to_int()
    if lo == 255 {
      raise InvalidByte(offset=i + 1, byte=text[i + 1])
    }
    output[w] = ((hi << 4) | lo).to_byte()
    i += 2
    w += 1
  }
}

///|
/// Strictly decodes an entire even-length `BytesView` scalarly into `output`
/// starting at `offset`. Caller guarantees parity and destination capacity.
fn decode_scalar_into(
  text : BytesView,
  output : FixedArray[Byte],
  offset : Int32,
) -> Unit raise HexError {
  decode_scalar_range(text, 0, text.length(), output, offset)
}

///|
/// Returns `true` iff all `length` bytes in `source[start, start + length)` are
/// ASCII hex digits (ignores length parity, matching upstream `check` content
/// rules). This is the byte-content primitive behind `is_valid`.
fn all_hex_range(source : Bytes, start : Int32, length : Int32) -> Bool {
  for i = 0; i < length; i = i + 1 {
    if unhex_table.unsafe_get(source.unsafe_get(start + i).to_int()) == 255 {
      return false
    }
  }
  true
}

///|
/// Scalar strict validator: requires even byte length and hex digit content.
fn is_valid_scalar(text : BytesView) -> Bool {
  if text.length() % 2 != 0 {
    return false
  }
  all_hex_range(text.data(), text.start_offset(), text.length())
}
