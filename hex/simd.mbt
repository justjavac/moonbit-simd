///|
/// Minimum binary byte length for vector `encode_bytes` when `simd=true`.
/// Measured crossover on native release: vector and scalar tie near 16-32 bytes
/// and vector wins from 32 onward (about 2x faster at 256 bytes).
const ENCODE_BYTES_SIMD_MIN : Int32 = 32

///|
/// Minimum binary byte length for vector `encode` when `simd=true`.
/// Measured crossover on native release: vector ties scalar at 32 input bytes
/// and pulls ahead above 32.
const ENCODE_UTF16_SIMD_MIN : Int32 = 32

///|
/// Minimum hex input byte length for vector `decode` when `simd=true`.
/// Measured crossover on native release (hex bytes): ties scalar below 32 and
/// wins from 32 hex bytes upward.
const DECODE_SIMD_MIN : Int32 = 32

///|
/// Minimum hex input byte length for vector `is_valid` when `simd=true`.
/// Measured crossover on native release: scalar and vector tie around 32 hex
/// bytes and vector wins substantially above 32.
const IS_VALID_SIMD_MIN : Int32 = 32

///|
/// Merges adjacent high/low nibble lanes into eight byte values placed in the
/// low byte of each 16-bit lane (high bytes zeroed with `0x00ff`). Port of
/// `vsimd::hex::sse2::merge_bits` before packing. Uses SSE2 `psllw`/`psrlw`/`por`/
/// `pand` only (no tuple return, so callers compile to straight-line SSE2).
#inline
fn merge_nibbles16(n : V128) -> V128 {
  @simd.v128_and_(
    @simd.v128_or_(@simd.i16x8_shl(n, 4), @simd.i16x8_shr_u(n, 8)),
    @simd.i16x8_splat(0x00ff),
  )
}

///|
/// Packs two 16-nibble vectors (32 hex characters) into one 16-byte vector in
/// original byte order via unsigned saturation (`packuswb` on SSE2, `narrow`
/// on Wasm; exact since merged 16-bit lanes are in `0..255`).
#inline
fn pack_two_nibbles(n0 : V128, n1 : V128) -> V128 {
  @simd.i8x16_narrow_i16x8_u(merge_nibbles16(n0), merge_nibbles16(n1))
}

///|
/// Vector strict hex decoder for even-length `text` writing `length / 2`
/// output bytes into `output` at element `offset`. Ports `vsimd` `sse2`
/// `decode_nibbles` (0x80.pl Algorithm 3: `t7` = nibbles in `0..15` for valid
/// digits, `t8` = `add_sat_u(t7, 112)` whose high bit is set iff invalid) and
/// `merge_bits` + `packus` packing. Loop steps 32 hex bytes per 16-byte store
/// like upstream `decode_simd_v128`, then one 16-hex-byte vector block with an
/// 8-byte store, then scalar tail `< 16` hex bytes. On a failed vector block,
/// rescans that block scalarly so the raised `InvalidByte` offset and byte are
/// identical to `simd=false`. All loop bodies are inlined arithmetic with
/// single-`V128` helpers (no tuple allocation, no swizzle).
/// Caller guarantees `text.length() % 2 == 0` and `output` capacity for
/// `offset + text.length() / 2` elements.
fn decode_vector_into(
  text : BytesView,
  output : FixedArray[Byte],
  offset : Int32,
) -> Unit raise HexError {
  let length = text.length()
  let source = text.data()
  let base = text.start_offset()
  let c_c6 = @simd.i8x16_splat(0xc6)
  let c_06 = @simd.i8x16_splat(6)
  let c_f0 = @simd.i8x16_splat(0xf0)
  let c_df = @simd.i8x16_splat(0xdf)
  let c_41 = @simd.i8x16_splat(b'A')
  let c_0a = @simd.i8x16_splat(10)
  let c_70 = @simd.i8x16_splat(0x70)
  let mut i = 0
  while length - i >= 32 {
    let x0 = source.unsafe_extract_v128_aligned(base + i)
    let x1 = source.unsafe_extract_v128_aligned(base + i + 16)
    let a2 = @simd.i8x16_sub(
      @simd.i8x16_sub_sat_u(@simd.i8x16_add(x0, c_c6), c_06),
      c_f0,
    )
    let a6 = @simd.i8x16_add_sat_u(
      @simd.i8x16_sub(@simd.v128_and_(x0, c_df), c_41),
      c_0a,
    )
    let an = @simd.i8x16_min_u(a2, a6)
    let af = @simd.i8x16_add_sat_u(an, c_70)
    let b2 = @simd.i8x16_sub(
      @simd.i8x16_sub_sat_u(@simd.i8x16_add(x1, c_c6), c_06),
      c_f0,
    )
    let b6 = @simd.i8x16_add_sat_u(
      @simd.i8x16_sub(@simd.v128_and_(x1, c_df), c_41),
      c_0a,
    )
    let bn = @simd.i8x16_min_u(b2, b6)
    let bf = @simd.i8x16_add_sat_u(bn, c_70)
    if @simd.i8x16_bitmask(@simd.v128_or_(af, bf)) != 0 {
      let bad = find_first_invalid_or(text, i, i + 32)
      raise InvalidByte(offset=bad, byte=text[bad])
    }
    @simd.v128_store(output, offset + i / 2, pack_two_nibbles(an, bn))
    i += 32
  }
  if length - i >= 16 {
    let x0 = source.unsafe_extract_v128_aligned(base + i)
    let a2 = @simd.i8x16_sub(
      @simd.i8x16_sub_sat_u(@simd.i8x16_add(x0, c_c6), c_06),
      c_f0,
    )
    let a6 = @simd.i8x16_add_sat_u(
      @simd.i8x16_sub(@simd.v128_and_(x0, c_df), c_41),
      c_0a,
    )
    let n0 = @simd.i8x16_min_u(a2, a6)
    if @simd.i8x16_bitmask(@simd.i8x16_add_sat_u(n0, c_70)) != 0 {
      let bad = find_first_invalid_or(text, i, i + 16)
      raise InvalidByte(offset=bad, byte=text[bad])
    }
    let packed = pack_two_nibbles(n0, n0)
    output.unsafe_write_uint64_le(
      offset + i / 2,
      @simd.i64x2_extract_lane(packed, 0),
    )
    i += 16
  }
  if i < length {
    decode_scalar_range(text, i, length, output, offset + i / 2)
  }
}

///|
/// Vector content validator (caller checks even length parity first). Port of
/// `vsimd::hex::check_xn` (`vsimd` 0.8.0 `src/hex.rs`): wrapping subtraction by
/// `0xb0` (`0x30 + 0x80`) and `0xc1` (`0x41 + 0x80` after `x & 0xdf` case fold)
/// converts unsigned range checks into signed `i8` compares against `-118`
/// (`0x8a`) and `-122` (`0x86`), using only SSE2 `psubb`/`pand`/`pcmpgtb`/`por`.
/// Scans 64 bytes per branch by AND-accumulating four lane masks (`0xff`
/// survives in a lane iff all four vectors matched that lane), then 16-byte
/// blocks, then a scalar tail of `< 16` bytes.
fn is_valid_vector(text : BytesView) -> Bool {
  let length = text.length()
  let source = text.data()
  let base = text.start_offset()
  let c_b0 = @simd.i8x16_splat(0xb0)
  let c_df = @simd.i8x16_splat(0xdf)
  let c_c1 = @simd.i8x16_splat(0xc1)
  let c_n118 = @simd.i8x16_splat(0x8a)
  let c_n122 = @simd.i8x16_splat(0x86)
  let mut i = 0
  while length - i >= 64 {
    let x0 = source.unsafe_extract_v128_aligned(base + i)
    let x1 = source.unsafe_extract_v128_aligned(base + i + 16)
    let x2 = source.unsafe_extract_v128_aligned(base + i + 32)
    let x3 = source.unsafe_extract_v128_aligned(base + i + 48)
    let m0 = @simd.v128_or_(
      @simd.i8x16_lt_s(@simd.i8x16_sub(x0, c_b0), c_n118),
      @simd.i8x16_lt_s(@simd.i8x16_sub(@simd.v128_and_(x0, c_df), c_c1), c_n122),
    )
    let m1 = @simd.v128_or_(
      @simd.i8x16_lt_s(@simd.i8x16_sub(x1, c_b0), c_n118),
      @simd.i8x16_lt_s(@simd.i8x16_sub(@simd.v128_and_(x1, c_df), c_c1), c_n122),
    )
    let m2 = @simd.v128_or_(
      @simd.i8x16_lt_s(@simd.i8x16_sub(x2, c_b0), c_n118),
      @simd.i8x16_lt_s(@simd.i8x16_sub(@simd.v128_and_(x2, c_df), c_c1), c_n122),
    )
    let m3 = @simd.v128_or_(
      @simd.i8x16_lt_s(@simd.i8x16_sub(x3, c_b0), c_n118),
      @simd.i8x16_lt_s(@simd.i8x16_sub(@simd.v128_and_(x3, c_df), c_c1), c_n122),
    )
    let ok = @simd.v128_and_(@simd.v128_and_(m0, m1), @simd.v128_and_(m2, m3))
    if @simd.i8x16_bitmask(ok) != 65535 {
      return false
    }
    i += 64
  }
  while length - i >= 16 {
    let x = source.unsafe_extract_v128_aligned(base + i)
    let ok = @simd.v128_or_(
      @simd.i8x16_lt_s(@simd.i8x16_sub(x, c_b0), c_n118),
      @simd.i8x16_lt_s(@simd.i8x16_sub(@simd.v128_and_(x, c_df), c_c1), c_n122),
    )
    if @simd.i8x16_bitmask(ok) != 65535 {
      return false
    }
    i += 16
  }
  all_hex_range(source, base + i, length - i)
}

///|
/// Native/Wasm encoder dispatch for ASCII `Bytes` output (`encode_bytes`).
fn encode_bytes_fast(
  data : BytesView,
  output : FixedArray[Byte],
  offset : Int32,
  uppercase : Bool,
  simd : Bool,
) -> Unit {
  if simd && data.length() >= ENCODE_BYTES_SIMD_MIN {
    encode_bytes_vector_into(
      data.data(),
      data.start_offset(),
      data.length(),
      output,
      offset,
      uppercase,
    )
  } else {
    encode_bytes_scalar(data, output, offset, uppercase)
  }
}

///|
/// Native/Wasm encoder dispatch for UTF-16LE `String` storage (`encode`).
fn encode_utf16_fast(
  data : BytesView,
  output : FixedArray[Byte],
  uppercase : Bool,
  simd : Bool,
) -> Unit {
  if simd && data.length() >= ENCODE_UTF16_SIMD_MIN {
    encode_utf16_vector_into(
      data.data(),
      data.start_offset(),
      data.length(),
      output,
      uppercase,
    )
  } else {
    encode_utf16_scalar(data, output, uppercase)
  }
}

///|
/// Native/Wasm strict decoder dispatch (`decode` and prevalidated `decode_into`).
/// `text.length()` must already be even and destination capacity checked.
fn decode_fast(
  text : BytesView,
  output : FixedArray[Byte],
  offset : Int32,
  simd : Bool,
) -> Unit raise HexError {
  if simd && text.length() >= DECODE_SIMD_MIN {
    decode_vector_into(text, output, offset)
  } else {
    decode_scalar_into(text, output, offset)
  }
}

///|
/// Native/Wasm strict validator dispatch (`is_valid`). Checks parity first.
fn is_valid_fast(text : BytesView, simd : Bool) -> Bool {
  if text.length() % 2 != 0 {
    return false
  }
  if simd && text.length() >= IS_VALID_SIMD_MIN {
    is_valid_vector(text)
  } else {
    is_valid_scalar(text)
  }
}
