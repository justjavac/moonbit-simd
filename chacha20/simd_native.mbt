// Lane-parallel four-block ChaCha20 kernel for native.

///|
/// Four-block lane-parallel XOR kernel for native x86.
///
/// Computes four consecutive blocks in `i32x4` lanes with no in-round lane
/// permutes, then extracts lanes and XORs 32-bit words from the input view.
/// Caller guarantees `ctr + 3` does not overflow `UInt32` and that 256 bytes
/// from `data_at` fit inside `data` and `out` from `out_at`.
fn simd_xor_4_extract(
  cipher : Cipher,
  ctr : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  data : BytesView,
  data_at : Int32,
  out : FixedArray[Byte],
  out_at : Int32,
) -> Unit {
  let buf = data.data()
  let dbase = data.start_offset() + data_at
  let ctr_vec = @simd.i32x4_add(
    @simd.i32x4_splat(ctr),
    @simd.i32x4_const(0U, 1U, 2U, 3U),
  )
  let mut s0 = @simd.i32x4_splat(0x61707865U)
  let mut s1 = @simd.i32x4_splat(0x3320646eU)
  let mut s2 = @simd.i32x4_splat(0x79622d32U)
  let mut s3 = @simd.i32x4_splat(0x6b206574U)
  let mut s4 = @simd.i32x4_splat(cipher.k0)
  let mut s5 = @simd.i32x4_splat(cipher.k1)
  let mut s6 = @simd.i32x4_splat(cipher.k2)
  let mut s7 = @simd.i32x4_splat(cipher.k3)
  let mut s8 = @simd.i32x4_splat(cipher.k4)
  let mut s9 = @simd.i32x4_splat(cipher.k5)
  let mut s10 = @simd.i32x4_splat(cipher.k6)
  let mut s11 = @simd.i32x4_splat(cipher.k7)
  let mut s12 = ctr_vec
  let mut s13 = @simd.i32x4_splat(n0)
  let mut s14 = @simd.i32x4_splat(n1)
  let mut s15 = @simd.i32x4_splat(n2)
  for _ in 0..<10 {
    s0 = @simd.i32x4_add(s0, s4)
    s12 = @simd.v128_xor(s12, s0)
    s12 = vrotl16(s12)
    s8 = @simd.i32x4_add(s8, s12)
    s4 = @simd.v128_xor(s4, s8)
    s4 = vrotl12(s4)
    s0 = @simd.i32x4_add(s0, s4)
    s12 = @simd.v128_xor(s12, s0)
    s12 = vrotl8(s12)
    s8 = @simd.i32x4_add(s8, s12)
    s4 = @simd.v128_xor(s4, s8)
    s4 = vrotl7(s4)
    s1 = @simd.i32x4_add(s1, s5)
    s13 = @simd.v128_xor(s13, s1)
    s13 = vrotl16(s13)
    s9 = @simd.i32x4_add(s9, s13)
    s5 = @simd.v128_xor(s5, s9)
    s5 = vrotl12(s5)
    s1 = @simd.i32x4_add(s1, s5)
    s13 = @simd.v128_xor(s13, s1)
    s13 = vrotl8(s13)
    s9 = @simd.i32x4_add(s9, s13)
    s5 = @simd.v128_xor(s5, s9)
    s5 = vrotl7(s5)
    s2 = @simd.i32x4_add(s2, s6)
    s14 = @simd.v128_xor(s14, s2)
    s14 = vrotl16(s14)
    s10 = @simd.i32x4_add(s10, s14)
    s6 = @simd.v128_xor(s6, s10)
    s6 = vrotl12(s6)
    s2 = @simd.i32x4_add(s2, s6)
    s14 = @simd.v128_xor(s14, s2)
    s14 = vrotl8(s14)
    s10 = @simd.i32x4_add(s10, s14)
    s6 = @simd.v128_xor(s6, s10)
    s6 = vrotl7(s6)
    s3 = @simd.i32x4_add(s3, s7)
    s15 = @simd.v128_xor(s15, s3)
    s15 = vrotl16(s15)
    s11 = @simd.i32x4_add(s11, s15)
    s7 = @simd.v128_xor(s7, s11)
    s7 = vrotl12(s7)
    s3 = @simd.i32x4_add(s3, s7)
    s15 = @simd.v128_xor(s15, s3)
    s15 = vrotl8(s15)
    s11 = @simd.i32x4_add(s11, s15)
    s7 = @simd.v128_xor(s7, s11)
    s7 = vrotl7(s7)
    s0 = @simd.i32x4_add(s0, s5)
    s15 = @simd.v128_xor(s15, s0)
    s15 = vrotl16(s15)
    s10 = @simd.i32x4_add(s10, s15)
    s5 = @simd.v128_xor(s5, s10)
    s5 = vrotl12(s5)
    s0 = @simd.i32x4_add(s0, s5)
    s15 = @simd.v128_xor(s15, s0)
    s15 = vrotl8(s15)
    s10 = @simd.i32x4_add(s10, s15)
    s5 = @simd.v128_xor(s5, s10)
    s5 = vrotl7(s5)
    s1 = @simd.i32x4_add(s1, s6)
    s12 = @simd.v128_xor(s12, s1)
    s12 = vrotl16(s12)
    s11 = @simd.i32x4_add(s11, s12)
    s6 = @simd.v128_xor(s6, s11)
    s6 = vrotl12(s6)
    s1 = @simd.i32x4_add(s1, s6)
    s12 = @simd.v128_xor(s12, s1)
    s12 = vrotl8(s12)
    s11 = @simd.i32x4_add(s11, s12)
    s6 = @simd.v128_xor(s6, s11)
    s6 = vrotl7(s6)
    s2 = @simd.i32x4_add(s2, s7)
    s13 = @simd.v128_xor(s13, s2)
    s13 = vrotl16(s13)
    s8 = @simd.i32x4_add(s8, s13)
    s7 = @simd.v128_xor(s7, s8)
    s7 = vrotl12(s7)
    s2 = @simd.i32x4_add(s2, s7)
    s13 = @simd.v128_xor(s13, s2)
    s13 = vrotl8(s13)
    s8 = @simd.i32x4_add(s8, s13)
    s7 = @simd.v128_xor(s7, s8)
    s7 = vrotl7(s7)
    s3 = @simd.i32x4_add(s3, s4)
    s14 = @simd.v128_xor(s14, s3)
    s14 = vrotl16(s14)
    s9 = @simd.i32x4_add(s9, s14)
    s4 = @simd.v128_xor(s4, s9)
    s4 = vrotl12(s4)
    s3 = @simd.i32x4_add(s3, s4)
    s14 = @simd.v128_xor(s14, s3)
    s14 = vrotl8(s14)
    s9 = @simd.i32x4_add(s9, s14)
    s4 = @simd.v128_xor(s4, s9)
    s4 = vrotl7(s4)
  }
  out.unsafe_write_uint32_le(
    out_at + 0,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s0, @simd.i32x4_splat(0x61707865U)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 0),
  )
  out.unsafe_write_uint32_le(
    out_at + 4,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s1, @simd.i32x4_splat(0x3320646eU)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 4),
  )
  out.unsafe_write_uint32_le(
    out_at + 8,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s2, @simd.i32x4_splat(0x79622d32U)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 8),
  )
  out.unsafe_write_uint32_le(
    out_at + 12,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s3, @simd.i32x4_splat(0x6b206574U)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 12),
  )
  out.unsafe_write_uint32_le(
    out_at + 16,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s4, @simd.i32x4_splat(cipher.k0)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 16),
  )
  out.unsafe_write_uint32_le(
    out_at + 20,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s5, @simd.i32x4_splat(cipher.k1)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 20),
  )
  out.unsafe_write_uint32_le(
    out_at + 24,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s6, @simd.i32x4_splat(cipher.k2)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 24),
  )
  out.unsafe_write_uint32_le(
    out_at + 28,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s7, @simd.i32x4_splat(cipher.k3)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 28),
  )
  out.unsafe_write_uint32_le(
    out_at + 32,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s8, @simd.i32x4_splat(cipher.k4)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 32),
  )
  out.unsafe_write_uint32_le(
    out_at + 36,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s9, @simd.i32x4_splat(cipher.k5)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 36),
  )
  out.unsafe_write_uint32_le(
    out_at + 40,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s10, @simd.i32x4_splat(cipher.k6)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 40),
  )
  out.unsafe_write_uint32_le(
    out_at + 44,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s11, @simd.i32x4_splat(cipher.k7)),
      0,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 44),
  )
  out.unsafe_write_uint32_le(
    out_at + 48,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s12, ctr_vec), 0) ^
    buf.unsafe_read_uint32_le(dbase + 48),
  )
  out.unsafe_write_uint32_le(
    out_at + 52,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s13, @simd.i32x4_splat(n0)), 0) ^
    buf.unsafe_read_uint32_le(dbase + 52),
  )
  out.unsafe_write_uint32_le(
    out_at + 56,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s14, @simd.i32x4_splat(n1)), 0) ^
    buf.unsafe_read_uint32_le(dbase + 56),
  )
  out.unsafe_write_uint32_le(
    out_at + 60,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s15, @simd.i32x4_splat(n2)), 0) ^
    buf.unsafe_read_uint32_le(dbase + 60),
  )
  out.unsafe_write_uint32_le(
    out_at + 64,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s0, @simd.i32x4_splat(0x61707865U)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 64),
  )
  out.unsafe_write_uint32_le(
    out_at + 68,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s1, @simd.i32x4_splat(0x3320646eU)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 68),
  )
  out.unsafe_write_uint32_le(
    out_at + 72,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s2, @simd.i32x4_splat(0x79622d32U)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 72),
  )
  out.unsafe_write_uint32_le(
    out_at + 76,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s3, @simd.i32x4_splat(0x6b206574U)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 76),
  )
  out.unsafe_write_uint32_le(
    out_at + 80,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s4, @simd.i32x4_splat(cipher.k0)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 80),
  )
  out.unsafe_write_uint32_le(
    out_at + 84,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s5, @simd.i32x4_splat(cipher.k1)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 84),
  )
  out.unsafe_write_uint32_le(
    out_at + 88,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s6, @simd.i32x4_splat(cipher.k2)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 88),
  )
  out.unsafe_write_uint32_le(
    out_at + 92,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s7, @simd.i32x4_splat(cipher.k3)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 92),
  )
  out.unsafe_write_uint32_le(
    out_at + 96,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s8, @simd.i32x4_splat(cipher.k4)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 96),
  )
  out.unsafe_write_uint32_le(
    out_at + 100,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s9, @simd.i32x4_splat(cipher.k5)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 100),
  )
  out.unsafe_write_uint32_le(
    out_at + 104,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s10, @simd.i32x4_splat(cipher.k6)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 104),
  )
  out.unsafe_write_uint32_le(
    out_at + 108,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s11, @simd.i32x4_splat(cipher.k7)),
      1,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 108),
  )
  out.unsafe_write_uint32_le(
    out_at + 112,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s12, ctr_vec), 1) ^
    buf.unsafe_read_uint32_le(dbase + 112),
  )
  out.unsafe_write_uint32_le(
    out_at + 116,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s13, @simd.i32x4_splat(n0)), 1) ^
    buf.unsafe_read_uint32_le(dbase + 116),
  )
  out.unsafe_write_uint32_le(
    out_at + 120,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s14, @simd.i32x4_splat(n1)), 1) ^
    buf.unsafe_read_uint32_le(dbase + 120),
  )
  out.unsafe_write_uint32_le(
    out_at + 124,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s15, @simd.i32x4_splat(n2)), 1) ^
    buf.unsafe_read_uint32_le(dbase + 124),
  )
  out.unsafe_write_uint32_le(
    out_at + 128,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s0, @simd.i32x4_splat(0x61707865U)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 128),
  )
  out.unsafe_write_uint32_le(
    out_at + 132,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s1, @simd.i32x4_splat(0x3320646eU)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 132),
  )
  out.unsafe_write_uint32_le(
    out_at + 136,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s2, @simd.i32x4_splat(0x79622d32U)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 136),
  )
  out.unsafe_write_uint32_le(
    out_at + 140,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s3, @simd.i32x4_splat(0x6b206574U)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 140),
  )
  out.unsafe_write_uint32_le(
    out_at + 144,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s4, @simd.i32x4_splat(cipher.k0)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 144),
  )
  out.unsafe_write_uint32_le(
    out_at + 148,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s5, @simd.i32x4_splat(cipher.k1)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 148),
  )
  out.unsafe_write_uint32_le(
    out_at + 152,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s6, @simd.i32x4_splat(cipher.k2)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 152),
  )
  out.unsafe_write_uint32_le(
    out_at + 156,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s7, @simd.i32x4_splat(cipher.k3)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 156),
  )
  out.unsafe_write_uint32_le(
    out_at + 160,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s8, @simd.i32x4_splat(cipher.k4)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 160),
  )
  out.unsafe_write_uint32_le(
    out_at + 164,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s9, @simd.i32x4_splat(cipher.k5)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 164),
  )
  out.unsafe_write_uint32_le(
    out_at + 168,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s10, @simd.i32x4_splat(cipher.k6)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 168),
  )
  out.unsafe_write_uint32_le(
    out_at + 172,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s11, @simd.i32x4_splat(cipher.k7)),
      2,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 172),
  )
  out.unsafe_write_uint32_le(
    out_at + 176,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s12, ctr_vec), 2) ^
    buf.unsafe_read_uint32_le(dbase + 176),
  )
  out.unsafe_write_uint32_le(
    out_at + 180,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s13, @simd.i32x4_splat(n0)), 2) ^
    buf.unsafe_read_uint32_le(dbase + 180),
  )
  out.unsafe_write_uint32_le(
    out_at + 184,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s14, @simd.i32x4_splat(n1)), 2) ^
    buf.unsafe_read_uint32_le(dbase + 184),
  )
  out.unsafe_write_uint32_le(
    out_at + 188,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s15, @simd.i32x4_splat(n2)), 2) ^
    buf.unsafe_read_uint32_le(dbase + 188),
  )
  out.unsafe_write_uint32_le(
    out_at + 192,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s0, @simd.i32x4_splat(0x61707865U)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 192),
  )
  out.unsafe_write_uint32_le(
    out_at + 196,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s1, @simd.i32x4_splat(0x3320646eU)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 196),
  )
  out.unsafe_write_uint32_le(
    out_at + 200,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s2, @simd.i32x4_splat(0x79622d32U)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 200),
  )
  out.unsafe_write_uint32_le(
    out_at + 204,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s3, @simd.i32x4_splat(0x6b206574U)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 204),
  )
  out.unsafe_write_uint32_le(
    out_at + 208,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s4, @simd.i32x4_splat(cipher.k0)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 208),
  )
  out.unsafe_write_uint32_le(
    out_at + 212,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s5, @simd.i32x4_splat(cipher.k1)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 212),
  )
  out.unsafe_write_uint32_le(
    out_at + 216,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s6, @simd.i32x4_splat(cipher.k2)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 216),
  )
  out.unsafe_write_uint32_le(
    out_at + 220,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s7, @simd.i32x4_splat(cipher.k3)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 220),
  )
  out.unsafe_write_uint32_le(
    out_at + 224,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s8, @simd.i32x4_splat(cipher.k4)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 224),
  )
  out.unsafe_write_uint32_le(
    out_at + 228,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s9, @simd.i32x4_splat(cipher.k5)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 228),
  )
  out.unsafe_write_uint32_le(
    out_at + 232,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s10, @simd.i32x4_splat(cipher.k6)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 232),
  )
  out.unsafe_write_uint32_le(
    out_at + 236,
    @simd.i32x4_extract_lane(
      @simd.i32x4_add(s11, @simd.i32x4_splat(cipher.k7)),
      3,
    ) ^
    buf.unsafe_read_uint32_le(dbase + 236),
  )
  out.unsafe_write_uint32_le(
    out_at + 240,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s12, ctr_vec), 3) ^
    buf.unsafe_read_uint32_le(dbase + 240),
  )
  out.unsafe_write_uint32_le(
    out_at + 244,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s13, @simd.i32x4_splat(n0)), 3) ^
    buf.unsafe_read_uint32_le(dbase + 244),
  )
  out.unsafe_write_uint32_le(
    out_at + 248,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s14, @simd.i32x4_splat(n1)), 3) ^
    buf.unsafe_read_uint32_le(dbase + 248),
  )
  out.unsafe_write_uint32_le(
    out_at + 252,
    @simd.i32x4_extract_lane(@simd.i32x4_add(s15, @simd.i32x4_splat(n2)), 3) ^
    buf.unsafe_read_uint32_le(dbase + 252),
  )
}
