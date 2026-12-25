// Four-block lane-parallel ChaCha20 V128 kernel for linear-memory Wasm (Wasm SIMD128).

///|
/// Reinterprets immutable `Bytes` as `FixedArray[Byte]` (zero-copy `%identity`) for
/// read-only `@simd.v128_load` loads on Wasm. Never written through; same byte
/// element type and backing storage, matching core SIMD loader convention.
#cfg(target="wasm")
fn bytes_as_fixedarray(data : Bytes) -> FixedArray[Byte] = "%identity"

///|
/// XORs 256 input bytes (`4` consecutive ChaCha20 blocks) with four-block `V128` keystream.
///
/// Computes four independent blocks with `counter + 0..3` in `i32x4` lanes `0..3`, then
/// transposes groups of four `s0..s15` vectors with Wasm `i8x16.shuffle` (`@simd.i8x16_shuffle`)
/// so each vector holds four consecutive words of one block, XORs 16-byte `v128_load` vectors,
/// and stores with `@simd.v128_store`. Wasm `i8x16.shuffle` is a single hardware instruction;
/// `v128.load`/`v128.store` allow unaligned addresses and every access is bounded inside
/// `[src_off, src_off + 256)` and `[out_at, out_at + 256)` by caller invariant.
/// `ctr + 3` wraps modulo `2^32`.
fn simd_xor_4_wasm(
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
  let src_fa = bytes_as_fixedarray(src)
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
  let u00 = @simd.i8x16_shuffle(
    f0, f1, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
  )
  let u01 = @simd.i8x16_shuffle(
    f0, f1, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
  )
  let u02 = @simd.i8x16_shuffle(
    f2, f3, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
  )
  let u03 = @simd.i8x16_shuffle(
    f2, f3, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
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
  let v00 = @simd.v128_load(src_fa, src_off + 0)
  @simd.v128_store(out, out_at + 0, @simd.v128_xor(t00, v00))
  let v01 = @simd.v128_load(src_fa, src_off + 64)
  @simd.v128_store(out, out_at + 64, @simd.v128_xor(t01, v01))
  let v02 = @simd.v128_load(src_fa, src_off + 128)
  @simd.v128_store(out, out_at + 128, @simd.v128_xor(t02, v02))
  let v03 = @simd.v128_load(src_fa, src_off + 192)
  @simd.v128_store(out, out_at + 192, @simd.v128_xor(t03, v03))
  let u10 = @simd.i8x16_shuffle(
    f4, f5, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
  )
  let u11 = @simd.i8x16_shuffle(
    f4, f5, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
  )
  let u12 = @simd.i8x16_shuffle(
    f6, f7, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
  )
  let u13 = @simd.i8x16_shuffle(
    f6, f7, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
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
  let v10 = @simd.v128_load(src_fa, src_off + 16)
  @simd.v128_store(out, out_at + 16, @simd.v128_xor(t10, v10))
  let v11 = @simd.v128_load(src_fa, src_off + 80)
  @simd.v128_store(out, out_at + 80, @simd.v128_xor(t11, v11))
  let v12 = @simd.v128_load(src_fa, src_off + 144)
  @simd.v128_store(out, out_at + 144, @simd.v128_xor(t12, v12))
  let v13 = @simd.v128_load(src_fa, src_off + 208)
  @simd.v128_store(out, out_at + 208, @simd.v128_xor(t13, v13))
  let u20 = @simd.i8x16_shuffle(
    f8, f9, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
  )
  let u21 = @simd.i8x16_shuffle(
    f8, f9, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
  )
  let u22 = @simd.i8x16_shuffle(
    f10, f11, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
  )
  let u23 = @simd.i8x16_shuffle(
    f10, f11, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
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
  let v20 = @simd.v128_load(src_fa, src_off + 32)
  @simd.v128_store(out, out_at + 32, @simd.v128_xor(t20, v20))
  let v21 = @simd.v128_load(src_fa, src_off + 96)
  @simd.v128_store(out, out_at + 96, @simd.v128_xor(t21, v21))
  let v22 = @simd.v128_load(src_fa, src_off + 160)
  @simd.v128_store(out, out_at + 160, @simd.v128_xor(t22, v22))
  let v23 = @simd.v128_load(src_fa, src_off + 224)
  @simd.v128_store(out, out_at + 224, @simd.v128_xor(t23, v23))
  let u30 = @simd.i8x16_shuffle(
    f12, f13, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
  )
  let u31 = @simd.i8x16_shuffle(
    f12, f13, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
  )
  let u32 = @simd.i8x16_shuffle(
    f14, f15, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
  )
  let u33 = @simd.i8x16_shuffle(
    f14, f15, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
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
  let v30 = @simd.v128_load(src_fa, src_off + 48)
  @simd.v128_store(out, out_at + 48, @simd.v128_xor(t30, v30))
  let v31 = @simd.v128_load(src_fa, src_off + 112)
  @simd.v128_store(out, out_at + 112, @simd.v128_xor(t31, v31))
  let v32 = @simd.v128_load(src_fa, src_off + 176)
  @simd.v128_store(out, out_at + 176, @simd.v128_xor(t32, v32))
  let v33 = @simd.v128_load(src_fa, src_off + 240)
  @simd.v128_store(out, out_at + 240, @simd.v128_xor(t33, v33))
}
