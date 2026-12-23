///|
/// Linear-memory Wasm vector `encode_bytes` kernel. On Wasm, `i8x16_swizzle`
/// and literal `i8x16_shuffle` are native single SIMD instructions, so this
/// ports `vsimd` `encode_bytes16` LUT mapping with constant shuffles to
/// interleave high/low nibbles into two 16-byte output vectors. Scalar
/// pair-table tail for `< 16` input bytes. Bounds guaranteed by callers.
fn encode_bytes_vector_into(
  source : Bytes,
  start : Int32,
  length : Int32,
  output : FixedArray[Byte],
  dst : Int32,
  uppercase : Bool,
) -> Unit {
  let m0f = @simd.i8x16_splat(0x0f)
  let lut : V128 = if uppercase {
    @simd.i8x16_const(
      b'0', b'1', b'2', b'3', b'4', b'5', b'6', b'7', b'8', b'9', b'A', b'B', b'C',
      b'D', b'E', b'F',
    )
  } else {
    @simd.i8x16_const(
      b'0', b'1', b'2', b'3', b'4', b'5', b'6', b'7', b'8', b'9', b'a', b'b', b'c',
      b'd', b'e', b'f',
    )
  }
  let mut i = 0
  let mut j = dst
  while i <= length - 16 {
    let x = source.unsafe_extract_v128_aligned(start + i)
    let hi_nib = @simd.v128_and_(@simd.i16x8_shr_u(x, 4), m0f)
    let lo_nib = @simd.v128_and_(x, m0f)
    let ha = @simd.i8x16_swizzle(lut, hi_nib)
    let la = @simd.i8x16_swizzle(lut, lo_nib)
    let y1 = @simd.i8x16_shuffle(
      ha, la, 0, 16, 1, 17, 2, 18, 3, 19, 4, 20, 5, 21, 6, 22, 7, 23,
    )
    let y2 = @simd.i8x16_shuffle(
      ha, la, 8, 24, 9, 25, 10, 26, 11, 27, 12, 28, 13, 29, 14, 30, 15, 31,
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
/// Linear-memory Wasm vector `encode` kernel writing UTF-16LE code units
/// directly into `output` via native Wasm swizzle LUT + shuffle expansion and
/// `i16x8` widening stores (64 output bytes per 16 input bytes). Scalar tail
/// covers `< 16` input bytes. Caller guarantees capacity and input bounds.
fn encode_utf16_vector_into(
  source : Bytes,
  start : Int32,
  length : Int32,
  output : FixedArray[Byte],
  uppercase : Bool,
) -> Unit {
  let m0f = @simd.i8x16_splat(0x0f)
  let lut : V128 = if uppercase {
    @simd.i8x16_const(
      b'0', b'1', b'2', b'3', b'4', b'5', b'6', b'7', b'8', b'9', b'A', b'B', b'C',
      b'D', b'E', b'F',
    )
  } else {
    @simd.i8x16_const(
      b'0', b'1', b'2', b'3', b'4', b'5', b'6', b'7', b'8', b'9', b'a', b'b', b'c',
      b'd', b'e', b'f',
    )
  }
  let mut i = 0
  let mut j = 0
  while i <= length - 16 {
    let x = source.unsafe_extract_v128_aligned(start + i)
    let hi_nib = @simd.v128_and_(@simd.i16x8_shr_u(x, 4), m0f)
    let lo_nib = @simd.v128_and_(x, m0f)
    let ha = @simd.i8x16_swizzle(lut, hi_nib)
    let la = @simd.i8x16_swizzle(lut, lo_nib)
    let y1 = @simd.i8x16_shuffle(
      ha, la, 0, 16, 1, 17, 2, 18, 3, 19, 4, 20, 5, 21, 6, 22, 7, 23,
    )
    let y2 = @simd.i8x16_shuffle(
      ha, la, 8, 24, 9, 25, 10, 26, 11, 27, 12, 28, 13, 29, 14, 30, 15, 31,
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
