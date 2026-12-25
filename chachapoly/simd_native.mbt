// Four-block lane-parallel ChaCha20 V128 kernel for native (SSE2 baseline, no shuffles).

///|
/// XORs 256 input bytes (`4` consecutive ChaCha20 blocks) with four-block `V128` keystream.
///
/// Computes four independent blocks with `counter + 0..3` in `i32x4` lanes `0..3` using
/// lane-local `i32x4_add`, `v128_xor`, and `i32x4_shl`/`i32x4_shr_u` rotations only (no
/// `i8x16_shuffle`/`i8x16_swizzle`, so native builds need only SSE2 and never hit a scalar
/// byte-shuffle fallback). Output words are extracted per lane and XORed through safe
/// byte-assembly `unsafe_read_uint32_le`/`unsafe_write_uint32_le` at backing offsets.
/// Caller guarantees `src_off >= 0`, `src_off + 256 <= src.length()`, and
/// `out_at >= 0`, `out_at + 256 <= out.length()`. `ctr + 3` wraps modulo `2^32`.
fn simd_xor_4_native(
  c : ChaChaPoly,
  ctr : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  src : Bytes,
  src_off : Int32,
  out : FixedArray[Byte],
  out_at : Int32,
) -> Unit {
  let ctr_vec = @simd.i32x4_add(
    @simd.i32x4_splat(ctr),
    @simd.i32x4_const(0U, 1U, 2U, 3U),
  )
  let mut s0 = @simd.i32x4_splat(0x61707865U)
  let mut s1 = @simd.i32x4_splat(0x3320646eU)
  let mut s2 = @simd.i32x4_splat(0x79622d32U)
  let mut s3 = @simd.i32x4_splat(0x6b206574U)
  let mut s4 = @simd.i32x4_splat(c.k0)
  let mut s5 = @simd.i32x4_splat(c.k1)
  let mut s6 = @simd.i32x4_splat(c.k2)
  let mut s7 = @simd.i32x4_splat(c.k3)
  let mut s8 = @simd.i32x4_splat(c.k4)
  let mut s9 = @simd.i32x4_splat(c.k5)
  let mut s10 = @simd.i32x4_splat(c.k6)
  let mut s11 = @simd.i32x4_splat(c.k7)
  let mut s12 = ctr_vec
  let mut s13 = @simd.i32x4_splat(n0)
  let mut s14 = @simd.i32x4_splat(n1)
  let mut s15 = @simd.i32x4_splat(n2)
  for _ in 0..<10 {
    s0 = @simd.i32x4_add(s0, s4)
    s12 = vrotl16(@simd.v128_xor(s12, s0))
    s8 = @simd.i32x4_add(s8, s12)
    s4 = vrotl12(@simd.v128_xor(s4, s8))
    s0 = @simd.i32x4_add(s0, s4)
    s12 = vrotl8(@simd.v128_xor(s12, s0))
    s8 = @simd.i32x4_add(s8, s12)
    s4 = vrotl7(@simd.v128_xor(s4, s8))
    s1 = @simd.i32x4_add(s1, s5)
    s13 = vrotl16(@simd.v128_xor(s13, s1))
    s9 = @simd.i32x4_add(s9, s13)
    s5 = vrotl12(@simd.v128_xor(s5, s9))
    s1 = @simd.i32x4_add(s1, s5)
    s13 = vrotl8(@simd.v128_xor(s13, s1))
    s9 = @simd.i32x4_add(s9, s13)
    s5 = vrotl7(@simd.v128_xor(s5, s9))
    s2 = @simd.i32x4_add(s2, s6)
    s14 = vrotl16(@simd.v128_xor(s14, s2))
    s10 = @simd.i32x4_add(s10, s14)
    s6 = vrotl12(@simd.v128_xor(s6, s10))
    s2 = @simd.i32x4_add(s2, s6)
    s14 = vrotl8(@simd.v128_xor(s14, s2))
    s10 = @simd.i32x4_add(s10, s14)
    s6 = vrotl7(@simd.v128_xor(s6, s10))
    s3 = @simd.i32x4_add(s3, s7)
    s15 = vrotl16(@simd.v128_xor(s15, s3))
    s11 = @simd.i32x4_add(s11, s15)
    s7 = vrotl12(@simd.v128_xor(s7, s11))
    s3 = @simd.i32x4_add(s3, s7)
    s15 = vrotl8(@simd.v128_xor(s15, s3))
    s11 = @simd.i32x4_add(s11, s15)
    s7 = vrotl7(@simd.v128_xor(s7, s11))
    s0 = @simd.i32x4_add(s0, s5)
    s15 = vrotl16(@simd.v128_xor(s15, s0))
    s10 = @simd.i32x4_add(s10, s15)
    s5 = vrotl12(@simd.v128_xor(s5, s10))
    s0 = @simd.i32x4_add(s0, s5)
    s15 = vrotl8(@simd.v128_xor(s15, s0))
    s10 = @simd.i32x4_add(s10, s15)
    s5 = vrotl7(@simd.v128_xor(s5, s10))
    s1 = @simd.i32x4_add(s1, s6)
    s12 = vrotl16(@simd.v128_xor(s12, s1))
    s11 = @simd.i32x4_add(s11, s12)
    s6 = vrotl12(@simd.v128_xor(s6, s11))
    s1 = @simd.i32x4_add(s1, s6)
    s12 = vrotl8(@simd.v128_xor(s12, s1))
    s11 = @simd.i32x4_add(s11, s12)
    s6 = vrotl7(@simd.v128_xor(s6, s11))
    s2 = @simd.i32x4_add(s2, s7)
    s13 = vrotl16(@simd.v128_xor(s13, s2))
    s8 = @simd.i32x4_add(s8, s13)
    s7 = vrotl12(@simd.v128_xor(s7, s8))
    s2 = @simd.i32x4_add(s2, s7)
    s13 = vrotl8(@simd.v128_xor(s13, s2))
    s8 = @simd.i32x4_add(s8, s13)
    s7 = vrotl7(@simd.v128_xor(s7, s8))
    s3 = @simd.i32x4_add(s3, s4)
    s14 = vrotl16(@simd.v128_xor(s14, s3))
    s9 = @simd.i32x4_add(s9, s14)
    s4 = vrotl12(@simd.v128_xor(s4, s9))
    s3 = @simd.i32x4_add(s3, s4)
    s14 = vrotl8(@simd.v128_xor(s14, s3))
    s9 = @simd.i32x4_add(s9, s14)
    s4 = vrotl7(@simd.v128_xor(s4, s9))
  }
  let f0 = @simd.i32x4_add(s0, @simd.i32x4_splat(0x61707865U))
  let f1 = @simd.i32x4_add(s1, @simd.i32x4_splat(0x3320646eU))
  let f2 = @simd.i32x4_add(s2, @simd.i32x4_splat(0x79622d32U))
  let f3 = @simd.i32x4_add(s3, @simd.i32x4_splat(0x6b206574U))
  let f4 = @simd.i32x4_add(s4, @simd.i32x4_splat(c.k0))
  let f5 = @simd.i32x4_add(s5, @simd.i32x4_splat(c.k1))
  let f6 = @simd.i32x4_add(s6, @simd.i32x4_splat(c.k2))
  let f7 = @simd.i32x4_add(s7, @simd.i32x4_splat(c.k3))
  let f8 = @simd.i32x4_add(s8, @simd.i32x4_splat(c.k4))
  let f9 = @simd.i32x4_add(s9, @simd.i32x4_splat(c.k5))
  let f10 = @simd.i32x4_add(s10, @simd.i32x4_splat(c.k6))
  let f11 = @simd.i32x4_add(s11, @simd.i32x4_splat(c.k7))
  let f12 = @simd.i32x4_add(s12, ctr_vec)
  let f13 = @simd.i32x4_add(s13, @simd.i32x4_splat(n0))
  let f14 = @simd.i32x4_add(s14, @simd.i32x4_splat(n1))
  let f15 = @simd.i32x4_add(s15, @simd.i32x4_splat(n2))
  out.unsafe_write_uint32_le(
    out_at + 0,
    @simd.i32x4_extract_lane(f0, 0) ^ src.unsafe_read_uint32_le(src_off + 0),
  )
  out.unsafe_write_uint32_le(
    out_at + 4,
    @simd.i32x4_extract_lane(f1, 0) ^ src.unsafe_read_uint32_le(src_off + 4),
  )
  out.unsafe_write_uint32_le(
    out_at + 8,
    @simd.i32x4_extract_lane(f2, 0) ^ src.unsafe_read_uint32_le(src_off + 8),
  )
  out.unsafe_write_uint32_le(
    out_at + 12,
    @simd.i32x4_extract_lane(f3, 0) ^ src.unsafe_read_uint32_le(src_off + 12),
  )
  out.unsafe_write_uint32_le(
    out_at + 16,
    @simd.i32x4_extract_lane(f4, 0) ^ src.unsafe_read_uint32_le(src_off + 16),
  )
  out.unsafe_write_uint32_le(
    out_at + 20,
    @simd.i32x4_extract_lane(f5, 0) ^ src.unsafe_read_uint32_le(src_off + 20),
  )
  out.unsafe_write_uint32_le(
    out_at + 24,
    @simd.i32x4_extract_lane(f6, 0) ^ src.unsafe_read_uint32_le(src_off + 24),
  )
  out.unsafe_write_uint32_le(
    out_at + 28,
    @simd.i32x4_extract_lane(f7, 0) ^ src.unsafe_read_uint32_le(src_off + 28),
  )
  out.unsafe_write_uint32_le(
    out_at + 32,
    @simd.i32x4_extract_lane(f8, 0) ^ src.unsafe_read_uint32_le(src_off + 32),
  )
  out.unsafe_write_uint32_le(
    out_at + 36,
    @simd.i32x4_extract_lane(f9, 0) ^ src.unsafe_read_uint32_le(src_off + 36),
  )
  out.unsafe_write_uint32_le(
    out_at + 40,
    @simd.i32x4_extract_lane(f10, 0) ^ src.unsafe_read_uint32_le(src_off + 40),
  )
  out.unsafe_write_uint32_le(
    out_at + 44,
    @simd.i32x4_extract_lane(f11, 0) ^ src.unsafe_read_uint32_le(src_off + 44),
  )
  out.unsafe_write_uint32_le(
    out_at + 48,
    @simd.i32x4_extract_lane(f12, 0) ^ src.unsafe_read_uint32_le(src_off + 48),
  )
  out.unsafe_write_uint32_le(
    out_at + 52,
    @simd.i32x4_extract_lane(f13, 0) ^ src.unsafe_read_uint32_le(src_off + 52),
  )
  out.unsafe_write_uint32_le(
    out_at + 56,
    @simd.i32x4_extract_lane(f14, 0) ^ src.unsafe_read_uint32_le(src_off + 56),
  )
  out.unsafe_write_uint32_le(
    out_at + 60,
    @simd.i32x4_extract_lane(f15, 0) ^ src.unsafe_read_uint32_le(src_off + 60),
  )
  out.unsafe_write_uint32_le(
    out_at + 64,
    @simd.i32x4_extract_lane(f0, 1) ^ src.unsafe_read_uint32_le(src_off + 64),
  )
  out.unsafe_write_uint32_le(
    out_at + 68,
    @simd.i32x4_extract_lane(f1, 1) ^ src.unsafe_read_uint32_le(src_off + 68),
  )
  out.unsafe_write_uint32_le(
    out_at + 72,
    @simd.i32x4_extract_lane(f2, 1) ^ src.unsafe_read_uint32_le(src_off + 72),
  )
  out.unsafe_write_uint32_le(
    out_at + 76,
    @simd.i32x4_extract_lane(f3, 1) ^ src.unsafe_read_uint32_le(src_off + 76),
  )
  out.unsafe_write_uint32_le(
    out_at + 80,
    @simd.i32x4_extract_lane(f4, 1) ^ src.unsafe_read_uint32_le(src_off + 80),
  )
  out.unsafe_write_uint32_le(
    out_at + 84,
    @simd.i32x4_extract_lane(f5, 1) ^ src.unsafe_read_uint32_le(src_off + 84),
  )
  out.unsafe_write_uint32_le(
    out_at + 88,
    @simd.i32x4_extract_lane(f6, 1) ^ src.unsafe_read_uint32_le(src_off + 88),
  )
  out.unsafe_write_uint32_le(
    out_at + 92,
    @simd.i32x4_extract_lane(f7, 1) ^ src.unsafe_read_uint32_le(src_off + 92),
  )
  out.unsafe_write_uint32_le(
    out_at + 96,
    @simd.i32x4_extract_lane(f8, 1) ^ src.unsafe_read_uint32_le(src_off + 96),
  )
  out.unsafe_write_uint32_le(
    out_at + 100,
    @simd.i32x4_extract_lane(f9, 1) ^ src.unsafe_read_uint32_le(src_off + 100),
  )
  out.unsafe_write_uint32_le(
    out_at + 104,
    @simd.i32x4_extract_lane(f10, 1) ^ src.unsafe_read_uint32_le(src_off + 104),
  )
  out.unsafe_write_uint32_le(
    out_at + 108,
    @simd.i32x4_extract_lane(f11, 1) ^ src.unsafe_read_uint32_le(src_off + 108),
  )
  out.unsafe_write_uint32_le(
    out_at + 112,
    @simd.i32x4_extract_lane(f12, 1) ^ src.unsafe_read_uint32_le(src_off + 112),
  )
  out.unsafe_write_uint32_le(
    out_at + 116,
    @simd.i32x4_extract_lane(f13, 1) ^ src.unsafe_read_uint32_le(src_off + 116),
  )
  out.unsafe_write_uint32_le(
    out_at + 120,
    @simd.i32x4_extract_lane(f14, 1) ^ src.unsafe_read_uint32_le(src_off + 120),
  )
  out.unsafe_write_uint32_le(
    out_at + 124,
    @simd.i32x4_extract_lane(f15, 1) ^ src.unsafe_read_uint32_le(src_off + 124),
  )
  out.unsafe_write_uint32_le(
    out_at + 128,
    @simd.i32x4_extract_lane(f0, 2) ^ src.unsafe_read_uint32_le(src_off + 128),
  )
  out.unsafe_write_uint32_le(
    out_at + 132,
    @simd.i32x4_extract_lane(f1, 2) ^ src.unsafe_read_uint32_le(src_off + 132),
  )
  out.unsafe_write_uint32_le(
    out_at + 136,
    @simd.i32x4_extract_lane(f2, 2) ^ src.unsafe_read_uint32_le(src_off + 136),
  )
  out.unsafe_write_uint32_le(
    out_at + 140,
    @simd.i32x4_extract_lane(f3, 2) ^ src.unsafe_read_uint32_le(src_off + 140),
  )
  out.unsafe_write_uint32_le(
    out_at + 144,
    @simd.i32x4_extract_lane(f4, 2) ^ src.unsafe_read_uint32_le(src_off + 144),
  )
  out.unsafe_write_uint32_le(
    out_at + 148,
    @simd.i32x4_extract_lane(f5, 2) ^ src.unsafe_read_uint32_le(src_off + 148),
  )
  out.unsafe_write_uint32_le(
    out_at + 152,
    @simd.i32x4_extract_lane(f6, 2) ^ src.unsafe_read_uint32_le(src_off + 152),
  )
  out.unsafe_write_uint32_le(
    out_at + 156,
    @simd.i32x4_extract_lane(f7, 2) ^ src.unsafe_read_uint32_le(src_off + 156),
  )
  out.unsafe_write_uint32_le(
    out_at + 160,
    @simd.i32x4_extract_lane(f8, 2) ^ src.unsafe_read_uint32_le(src_off + 160),
  )
  out.unsafe_write_uint32_le(
    out_at + 164,
    @simd.i32x4_extract_lane(f9, 2) ^ src.unsafe_read_uint32_le(src_off + 164),
  )
  out.unsafe_write_uint32_le(
    out_at + 168,
    @simd.i32x4_extract_lane(f10, 2) ^ src.unsafe_read_uint32_le(src_off + 168),
  )
  out.unsafe_write_uint32_le(
    out_at + 172,
    @simd.i32x4_extract_lane(f11, 2) ^ src.unsafe_read_uint32_le(src_off + 172),
  )
  out.unsafe_write_uint32_le(
    out_at + 176,
    @simd.i32x4_extract_lane(f12, 2) ^ src.unsafe_read_uint32_le(src_off + 176),
  )
  out.unsafe_write_uint32_le(
    out_at + 180,
    @simd.i32x4_extract_lane(f13, 2) ^ src.unsafe_read_uint32_le(src_off + 180),
  )
  out.unsafe_write_uint32_le(
    out_at + 184,
    @simd.i32x4_extract_lane(f14, 2) ^ src.unsafe_read_uint32_le(src_off + 184),
  )
  out.unsafe_write_uint32_le(
    out_at + 188,
    @simd.i32x4_extract_lane(f15, 2) ^ src.unsafe_read_uint32_le(src_off + 188),
  )
  out.unsafe_write_uint32_le(
    out_at + 192,
    @simd.i32x4_extract_lane(f0, 3) ^ src.unsafe_read_uint32_le(src_off + 192),
  )
  out.unsafe_write_uint32_le(
    out_at + 196,
    @simd.i32x4_extract_lane(f1, 3) ^ src.unsafe_read_uint32_le(src_off + 196),
  )
  out.unsafe_write_uint32_le(
    out_at + 200,
    @simd.i32x4_extract_lane(f2, 3) ^ src.unsafe_read_uint32_le(src_off + 200),
  )
  out.unsafe_write_uint32_le(
    out_at + 204,
    @simd.i32x4_extract_lane(f3, 3) ^ src.unsafe_read_uint32_le(src_off + 204),
  )
  out.unsafe_write_uint32_le(
    out_at + 208,
    @simd.i32x4_extract_lane(f4, 3) ^ src.unsafe_read_uint32_le(src_off + 208),
  )
  out.unsafe_write_uint32_le(
    out_at + 212,
    @simd.i32x4_extract_lane(f5, 3) ^ src.unsafe_read_uint32_le(src_off + 212),
  )
  out.unsafe_write_uint32_le(
    out_at + 216,
    @simd.i32x4_extract_lane(f6, 3) ^ src.unsafe_read_uint32_le(src_off + 216),
  )
  out.unsafe_write_uint32_le(
    out_at + 220,
    @simd.i32x4_extract_lane(f7, 3) ^ src.unsafe_read_uint32_le(src_off + 220),
  )
  out.unsafe_write_uint32_le(
    out_at + 224,
    @simd.i32x4_extract_lane(f8, 3) ^ src.unsafe_read_uint32_le(src_off + 224),
  )
  out.unsafe_write_uint32_le(
    out_at + 228,
    @simd.i32x4_extract_lane(f9, 3) ^ src.unsafe_read_uint32_le(src_off + 228),
  )
  out.unsafe_write_uint32_le(
    out_at + 232,
    @simd.i32x4_extract_lane(f10, 3) ^ src.unsafe_read_uint32_le(src_off + 232),
  )
  out.unsafe_write_uint32_le(
    out_at + 236,
    @simd.i32x4_extract_lane(f11, 3) ^ src.unsafe_read_uint32_le(src_off + 236),
  )
  out.unsafe_write_uint32_le(
    out_at + 240,
    @simd.i32x4_extract_lane(f12, 3) ^ src.unsafe_read_uint32_le(src_off + 240),
  )
  out.unsafe_write_uint32_le(
    out_at + 244,
    @simd.i32x4_extract_lane(f13, 3) ^ src.unsafe_read_uint32_le(src_off + 244),
  )
  out.unsafe_write_uint32_le(
    out_at + 248,
    @simd.i32x4_extract_lane(f14, 3) ^ src.unsafe_read_uint32_le(src_off + 248),
  )
  out.unsafe_write_uint32_le(
    out_at + 252,
    @simd.i32x4_extract_lane(f15, 3) ^ src.unsafe_read_uint32_le(src_off + 252),
  )
}
