///|
/// Native nibble-to-ASCII pair mapping from `vsimd` SSE2 `encode16`
/// (`vsimd` 0.8.0 `src/hex.rs`): for nibbles masked to `0..15`, `h1 = n + '0'`,
/// correction mask is `h1 > '9'` (signed `lt_s` on swapped operands, since
/// `h1` lies in `0x30..0x3f`), and `ascii = h1 + (mask & adj)`. `adj` is `39`
/// for lowercase and `7` for uppercase. Uses only SSE2 C macros (`paddb`,
/// `pcmpgtb`, `pand`) and never `i8x16_swizzle` or `i8x16_shuffle`.
#inline
fn encode_ascii_nibbles_native(nibbles : V128, adj : V128) -> V128 {
  let h1 = @simd.i8x16_add(nibbles, @simd.i8x16_splat(b'0'))
  let mask = @simd.i8x16_lt_s(@simd.i8x16_splat(0x39), h1)
  @simd.i8x16_add(h1, @simd.v128_and_(mask, adj))
}

///|
/// Native vector `encode_bytes` kernel: 16 input bytes become 32 ASCII hex
/// bytes stored as two 16-byte vectors per iteration, with a scalar pair-table
/// tail for `< 16` input bytes. High nibbles use `i16x8_shr_u` masked with
/// `0x0f` (SSE2 `psrlw` + `pand`); interleaving uses unsigned byte-to-word
/// widening plus `psllw`/`por` (little-endian word bytes `[hi, lo]`) instead of
/// `i8x16_shuffle`, which lacks a native SSE2 macro on this toolchain.
/// Callers guarantee `start + length <= source.length()` and
/// `dst + 2 * length <= output.length()`.
fn encode_bytes_vector_into(
  source : Bytes,
  start : Int32,
  length : Int32,
  output : FixedArray[Byte],
  dst : Int32,
  uppercase : Bool,
) -> Unit {
  let m0f = @simd.i8x16_splat(0x0f)
  let adj = @simd.i8x16_splat(if uppercase { 7 } else { 39 })
  let mut i = 0
  let mut j = dst
  while i <= length - 16 {
    let x = source.unsafe_extract_v128_aligned(start + i)
    let hi_nib = @simd.v128_and_(@simd.i16x8_shr_u(x, 4), m0f)
    let lo_nib = @simd.v128_and_(x, m0f)
    let ha = encode_ascii_nibbles_native(hi_nib, adj)
    let la = encode_ascii_nibbles_native(lo_nib, adj)
    let y1 = @simd.v128_or_(
      @simd.i16x8_extend_low_i8x16_u(ha),
      @simd.i16x8_shl(@simd.i16x8_extend_low_i8x16_u(la), 8),
    )
    let y2 = @simd.v128_or_(
      @simd.i16x8_extend_high_i8x16_u(ha),
      @simd.i16x8_shl(@simd.i16x8_extend_high_i8x16_u(la), 8),
    )
    @simd.v128_store(output, j, y1)
    @simd.v128_store(output, j + 16, y2)
    i += 16
    j += 32
  }
  if i < length {
    let pairs = if uppercase { upper_pairs } else { lower_pairs }
    encode_bytes_range(pairs, source, start + i, length - i, output, j)
  }
}

///|
/// Native vector `encode` kernel writing UTF-16LE code units directly into
/// `output` (byte length `4 * length`), avoiding any UTF-8 decode pass.
/// Reuses the shuffle-free SSE2 nibble expansion and widens each 16-byte ASCII
/// vector into two `i16x8` vectors (SSE2 `punpcklbw`/`punpckhbw` with zero), so
/// 16 input bytes become 32 code units = four 16-byte vector stores. Scalar
/// pair-word tail for `< 16` input bytes. Caller guarantees `4 * length` byte
/// capacity in `output` and `start + length <= source.length()`.
fn encode_utf16_vector_into(
  source : Bytes,
  start : Int32,
  length : Int32,
  output : FixedArray[Byte],
  uppercase : Bool,
) -> Unit {
  let m0f = @simd.i8x16_splat(0x0f)
  let adj = @simd.i8x16_splat(if uppercase { 7 } else { 39 })
  let mut i = 0
  let mut j = 0
  while i <= length - 16 {
    let x = source.unsafe_extract_v128_aligned(start + i)
    let hi_nib = @simd.v128_and_(@simd.i16x8_shr_u(x, 4), m0f)
    let lo_nib = @simd.v128_and_(x, m0f)
    let ha = encode_ascii_nibbles_native(hi_nib, adj)
    let la = encode_ascii_nibbles_native(lo_nib, adj)
    let y1 = @simd.v128_or_(
      @simd.i16x8_extend_low_i8x16_u(ha),
      @simd.i16x8_shl(@simd.i16x8_extend_low_i8x16_u(la), 8),
    )
    let y2 = @simd.v128_or_(
      @simd.i16x8_extend_high_i8x16_u(ha),
      @simd.i16x8_shl(@simd.i16x8_extend_high_i8x16_u(la), 8),
    )
    @simd.v128_store(output, j, @simd.i16x8_extend_low_i8x16_u(y1))
    @simd.v128_store(output, j + 16, @simd.i16x8_extend_high_i8x16_u(y1))
    @simd.v128_store(output, j + 32, @simd.i16x8_extend_low_i8x16_u(y2))
    @simd.v128_store(output, j + 48, @simd.i16x8_extend_high_i8x16_u(y2))
    i += 16
    j += 64
  }
  if i < length {
    let words = if uppercase { upper_utf16_words } else { lower_utf16_words }
    encode_utf16_range(words, source, start + i, length - i, output, j)
  }
}
