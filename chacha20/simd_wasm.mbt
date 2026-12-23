// Linear-memory Wasm ChaCha20 vector kernels.

///|
/// Four-block lane-parallel XOR kernel for linear-memory Wasm.
///
/// Computes four consecutive blocks in `i32x4` lanes, transposes each group of
/// four words with Wasm `i8x16.shuffle`, and XORs with 16-byte input vectors.
/// Caller guarantees `ctr + 3` does not overflow `UInt32` and that 256 bytes
/// from `data_at` fit inside `data` and `out` from `out_at`.
fn simd_xor_4_vecstore(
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
  let u00 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s0, @simd.i32x4_splat(0x61707865U)),
    @simd.i32x4_add(s1, @simd.i32x4_splat(0x3320646eU)),
    0,
    1,
    2,
    3,
    16,
    17,
    18,
    19,
    4,
    5,
    6,
    7,
    20,
    21,
    22,
    23,
  )
  let u01 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s0, @simd.i32x4_splat(0x61707865U)),
    @simd.i32x4_add(s1, @simd.i32x4_splat(0x3320646eU)),
    8,
    9,
    10,
    11,
    24,
    25,
    26,
    27,
    12,
    13,
    14,
    15,
    28,
    29,
    30,
    31,
  )
  let u02 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s2, @simd.i32x4_splat(0x79622d32U)),
    @simd.i32x4_add(s3, @simd.i32x4_splat(0x6b206574U)),
    0,
    1,
    2,
    3,
    16,
    17,
    18,
    19,
    4,
    5,
    6,
    7,
    20,
    21,
    22,
    23,
  )
  let u03 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s2, @simd.i32x4_splat(0x79622d32U)),
    @simd.i32x4_add(s3, @simd.i32x4_splat(0x6b206574U)),
    8,
    9,
    10,
    11,
    24,
    25,
    26,
    27,
    12,
    13,
    14,
    15,
    28,
    29,
    30,
    31,
  )
  let t00 = @simd.i8x16_shuffle(
    u00, u02, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
  )
  let t01 = @simd.i8x16_shuffle(
    u00, u02, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
  )
  let t02 = @simd.i8x16_shuffle(
    u01, u03, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
  )
  let t03 = @simd.i8x16_shuffle(
    u01, u03, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
  )
  @simd.v128_store(
    out,
    out_at + 0,
    @simd.v128_xor(t00, buf.unsafe_extract_v128_aligned(dbase + 0)),
  )
  @simd.v128_store(
    out,
    out_at + 64,
    @simd.v128_xor(t01, buf.unsafe_extract_v128_aligned(dbase + 64)),
  )
  @simd.v128_store(
    out,
    out_at + 128,
    @simd.v128_xor(t02, buf.unsafe_extract_v128_aligned(dbase + 128)),
  )
  @simd.v128_store(
    out,
    out_at + 192,
    @simd.v128_xor(t03, buf.unsafe_extract_v128_aligned(dbase + 192)),
  )
  let u10 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s4, @simd.i32x4_splat(cipher.k0)),
    @simd.i32x4_add(s5, @simd.i32x4_splat(cipher.k1)),
    0,
    1,
    2,
    3,
    16,
    17,
    18,
    19,
    4,
    5,
    6,
    7,
    20,
    21,
    22,
    23,
  )
  let u11 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s4, @simd.i32x4_splat(cipher.k0)),
    @simd.i32x4_add(s5, @simd.i32x4_splat(cipher.k1)),
    8,
    9,
    10,
    11,
    24,
    25,
    26,
    27,
    12,
    13,
    14,
    15,
    28,
    29,
    30,
    31,
  )
  let u12 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s6, @simd.i32x4_splat(cipher.k2)),
    @simd.i32x4_add(s7, @simd.i32x4_splat(cipher.k3)),
    0,
    1,
    2,
    3,
    16,
    17,
    18,
    19,
    4,
    5,
    6,
    7,
    20,
    21,
    22,
    23,
  )
  let u13 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s6, @simd.i32x4_splat(cipher.k2)),
    @simd.i32x4_add(s7, @simd.i32x4_splat(cipher.k3)),
    8,
    9,
    10,
    11,
    24,
    25,
    26,
    27,
    12,
    13,
    14,
    15,
    28,
    29,
    30,
    31,
  )
  let t10 = @simd.i8x16_shuffle(
    u10, u12, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
  )
  let t11 = @simd.i8x16_shuffle(
    u10, u12, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
  )
  let t12 = @simd.i8x16_shuffle(
    u11, u13, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
  )
  let t13 = @simd.i8x16_shuffle(
    u11, u13, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
  )
  @simd.v128_store(
    out,
    out_at + 16,
    @simd.v128_xor(t10, buf.unsafe_extract_v128_aligned(dbase + 16)),
  )
  @simd.v128_store(
    out,
    out_at + 80,
    @simd.v128_xor(t11, buf.unsafe_extract_v128_aligned(dbase + 80)),
  )
  @simd.v128_store(
    out,
    out_at + 144,
    @simd.v128_xor(t12, buf.unsafe_extract_v128_aligned(dbase + 144)),
  )
  @simd.v128_store(
    out,
    out_at + 208,
    @simd.v128_xor(t13, buf.unsafe_extract_v128_aligned(dbase + 208)),
  )
  let u20 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s8, @simd.i32x4_splat(cipher.k4)),
    @simd.i32x4_add(s9, @simd.i32x4_splat(cipher.k5)),
    0,
    1,
    2,
    3,
    16,
    17,
    18,
    19,
    4,
    5,
    6,
    7,
    20,
    21,
    22,
    23,
  )
  let u21 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s8, @simd.i32x4_splat(cipher.k4)),
    @simd.i32x4_add(s9, @simd.i32x4_splat(cipher.k5)),
    8,
    9,
    10,
    11,
    24,
    25,
    26,
    27,
    12,
    13,
    14,
    15,
    28,
    29,
    30,
    31,
  )
  let u22 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s10, @simd.i32x4_splat(cipher.k6)),
    @simd.i32x4_add(s11, @simd.i32x4_splat(cipher.k7)),
    0,
    1,
    2,
    3,
    16,
    17,
    18,
    19,
    4,
    5,
    6,
    7,
    20,
    21,
    22,
    23,
  )
  let u23 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s10, @simd.i32x4_splat(cipher.k6)),
    @simd.i32x4_add(s11, @simd.i32x4_splat(cipher.k7)),
    8,
    9,
    10,
    11,
    24,
    25,
    26,
    27,
    12,
    13,
    14,
    15,
    28,
    29,
    30,
    31,
  )
  let t20 = @simd.i8x16_shuffle(
    u20, u22, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
  )
  let t21 = @simd.i8x16_shuffle(
    u20, u22, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
  )
  let t22 = @simd.i8x16_shuffle(
    u21, u23, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
  )
  let t23 = @simd.i8x16_shuffle(
    u21, u23, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
  )
  @simd.v128_store(
    out,
    out_at + 32,
    @simd.v128_xor(t20, buf.unsafe_extract_v128_aligned(dbase + 32)),
  )
  @simd.v128_store(
    out,
    out_at + 96,
    @simd.v128_xor(t21, buf.unsafe_extract_v128_aligned(dbase + 96)),
  )
  @simd.v128_store(
    out,
    out_at + 160,
    @simd.v128_xor(t22, buf.unsafe_extract_v128_aligned(dbase + 160)),
  )
  @simd.v128_store(
    out,
    out_at + 224,
    @simd.v128_xor(t23, buf.unsafe_extract_v128_aligned(dbase + 224)),
  )
  let u30 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s12, ctr_vec),
    @simd.i32x4_add(s13, @simd.i32x4_splat(n0)),
    0,
    1,
    2,
    3,
    16,
    17,
    18,
    19,
    4,
    5,
    6,
    7,
    20,
    21,
    22,
    23,
  )
  let u31 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s12, ctr_vec),
    @simd.i32x4_add(s13, @simd.i32x4_splat(n0)),
    8,
    9,
    10,
    11,
    24,
    25,
    26,
    27,
    12,
    13,
    14,
    15,
    28,
    29,
    30,
    31,
  )
  let u32 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s14, @simd.i32x4_splat(n1)),
    @simd.i32x4_add(s15, @simd.i32x4_splat(n2)),
    0,
    1,
    2,
    3,
    16,
    17,
    18,
    19,
    4,
    5,
    6,
    7,
    20,
    21,
    22,
    23,
  )
  let u33 = @simd.i8x16_shuffle(
    @simd.i32x4_add(s14, @simd.i32x4_splat(n1)),
    @simd.i32x4_add(s15, @simd.i32x4_splat(n2)),
    8,
    9,
    10,
    11,
    24,
    25,
    26,
    27,
    12,
    13,
    14,
    15,
    28,
    29,
    30,
    31,
  )
  let t30 = @simd.i8x16_shuffle(
    u30, u32, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
  )
  let t31 = @simd.i8x16_shuffle(
    u30, u32, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
  )
  let t32 = @simd.i8x16_shuffle(
    u31, u33, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
  )
  let t33 = @simd.i8x16_shuffle(
    u31, u33, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
  )
  @simd.v128_store(
    out,
    out_at + 48,
    @simd.v128_xor(t30, buf.unsafe_extract_v128_aligned(dbase + 48)),
  )
  @simd.v128_store(
    out,
    out_at + 112,
    @simd.v128_xor(t31, buf.unsafe_extract_v128_aligned(dbase + 112)),
  )
  @simd.v128_store(
    out,
    out_at + 176,
    @simd.v128_xor(t32, buf.unsafe_extract_v128_aligned(dbase + 176)),
  )
  @simd.v128_store(
    out,
    out_at + 240,
    @simd.v128_xor(t33, buf.unsafe_extract_v128_aligned(dbase + 240)),
  )
}

///|
/// Single-block row-layout `V128` kernel for linear-memory Wasm.
///
/// Ports the row-vector layout and `rows_to_cols`/`cols_to_rows` permutations
/// of `src/backends/sse2.rs` from RustCrypto chacha20 0.10.2. Wasm compiles
/// `i8x16.shuffle` to single instructions. Writes 64 bytes to `out` at `at`; the
/// caller guarantees `at + 64 <= out.length()`.
fn simd_block_row_wasm(
  cipher : Cipher,
  counter : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  out : FixedArray[Byte],
  at : Int32,
) -> Unit {
  let i0 : V128 = @simd.i32x4_const(
    0x61707865U, 0x3320646eU, 0x79622d32U, 0x6b206574U,
  )
  let i1 : V128 = @simd.i32x4_const(cipher.k0, cipher.k1, cipher.k2, cipher.k3)
  let i2 : V128 = @simd.i32x4_const(cipher.k4, cipher.k5, cipher.k6, cipher.k7)
  let i3 : V128 = @simd.i32x4_const(counter, n0, n1, n2)
  let mut a = i0
  let mut b = i1
  let mut c = i2
  let mut d = i3
  for _ in 0..<10 {
    a = @simd.i32x4_add(a, b)
    d = vrotl16(@simd.v128_xor(d, a))
    c = @simd.i32x4_add(c, d)
    b = vrotl12(@simd.v128_xor(b, c))
    a = @simd.i32x4_add(a, b)
    d = vrotl8(@simd.v128_xor(d, a))
    c = @simd.i32x4_add(c, d)
    b = vrotl7(@simd.v128_xor(b, c))
    a = @simd.i8x16_shuffle(
      a, a, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11,
    )
    c = @simd.i8x16_shuffle(
      c, c, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3,
    )
    d = @simd.i8x16_shuffle(
      d, d, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7,
    )
    a = @simd.i32x4_add(a, b)
    d = vrotl16(@simd.v128_xor(d, a))
    c = @simd.i32x4_add(c, d)
    b = vrotl12(@simd.v128_xor(b, c))
    a = @simd.i32x4_add(a, b)
    d = vrotl8(@simd.v128_xor(d, a))
    c = @simd.i32x4_add(c, d)
    b = vrotl7(@simd.v128_xor(b, c))
    a = @simd.i8x16_shuffle(
      a, a, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3,
    )
    c = @simd.i8x16_shuffle(
      c, c, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11,
    )
    d = @simd.i8x16_shuffle(
      d, d, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7,
    )
  }
  @simd.v128_store(out, at, @simd.i32x4_add(a, i0))
  @simd.v128_store(out, at + 16, @simd.i32x4_add(b, i1))
  @simd.v128_store(out, at + 32, @simd.i32x4_add(c, i2))
  @simd.v128_store(out, at + 48, @simd.i32x4_add(d, i3))
}
