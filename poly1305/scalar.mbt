///|
/// Two-to-the-26th power minus one mask for 26-bit limbs (`0x3ffffff`).
const LIMB26_MASK : UInt64 = 0x3FFFFFFUL

///|
/// Clamps and splits key bytes `kb[ko..ko + 16]` into five 26-bit `UInt64` limbs.
///
/// Mask values come from upstream `backend/soft/soft32.rs` `State::new`
/// (`0x0ffffffc_0ffffffc_0ffffffc_0fffffff` 128-bit clamp).
fn init_r_limbs(kb : Bytes, ko : Int32) -> FixedArray[UInt64] {
  [
    (kb.unsafe_read_uint32_le(ko) & 0x3FFFFFFU).to_uint64(),
    ((kb.unsafe_read_uint32_le(ko + 3) >> 2) & 0x3FFFF03U).to_uint64(),
    ((kb.unsafe_read_uint32_le(ko + 6) >> 4) & 0x3FFC0FFU).to_uint64(),
    ((kb.unsafe_read_uint32_le(ko + 9) >> 6) & 0x3F03FFFU).to_uint64(),
    ((kb.unsafe_read_uint32_le(ko + 12) >> 8) & 0x00FFFFFU).to_uint64(),
  ]
}

///|
/// Reads the four little-endian 32-bit pad words `s` from key bytes `kb[ko + 16..ko + 32]`.
fn init_pad_words(kb : Bytes, ko : Int32) -> FixedArray[UInt64] {
  [
    kb.unsafe_read_uint32_le(ko + 16).to_uint64(),
    kb.unsafe_read_uint32_le(ko + 20).to_uint64(),
    kb.unsafe_read_uint32_le(ko + 24).to_uint64(),
    kb.unsafe_read_uint32_le(ko + 28).to_uint64(),
  ]
}

///|
/// Precomputes `R^1, R^2, R^3, R^4, R^8` 26-bit limbs packed into a 25-word `UInt32` array.
///
/// Layout: limbs `j` (`0..4`) of power `k` (`0..4` for exponents `1, 2, 3, 4, 8`) live at
/// `out[k * 5 + j]`. Every value is below `2^26 + 2^11` and fits in `UInt32`. Computed once
/// per SIMD-capable constructor so block loops never compute powers or allocate.
fn compute_simd_mults(r : FixedArray[UInt64]) -> FixedArray[UInt32] {
  let r1_0 = r.unsafe_get(0)
  let r1_1 = r.unsafe_get(1)
  let r1_2 = r.unsafe_get(2)
  let r1_3 = r.unsafe_get(3)
  let r1_4 = r.unsafe_get(4)
  let p2_s1 = r1_1 * 5UL
  let p2_s2 = r1_2 * 5UL
  let p2_s3 = r1_3 * 5UL
  let p2_s4 = r1_4 * 5UL
  let p2_d0 = r1_0 * r1_0 +
    r1_1 * p2_s4 +
    r1_2 * p2_s3 +
    r1_3 * p2_s2 +
    r1_4 * p2_s1
  let p2_d1 = r1_0 * r1_1 +
    r1_1 * r1_0 +
    r1_2 * p2_s4 +
    r1_3 * p2_s3 +
    r1_4 * p2_s2
  let p2_d2 = r1_0 * r1_2 +
    r1_1 * r1_1 +
    r1_2 * r1_0 +
    r1_3 * p2_s4 +
    r1_4 * p2_s3
  let p2_d3 = r1_0 * r1_3 +
    r1_1 * r1_2 +
    r1_2 * r1_1 +
    r1_3 * r1_0 +
    r1_4 * p2_s4
  let p2_d4 = r1_0 * r1_4 +
    r1_1 * r1_3 +
    r1_2 * r1_2 +
    r1_3 * r1_1 +
    r1_4 * r1_0
  let p2_d1 = p2_d1 + (p2_d0 >> 26)
  let p2_h0 = p2_d0 & LIMB26_MASK
  let p2_d2 = p2_d2 + (p2_d1 >> 26)
  let p2_h1 = p2_d1 & LIMB26_MASK
  let p2_d3 = p2_d3 + (p2_d2 >> 26)
  let p2_h2 = p2_d2 & LIMB26_MASK
  let p2_d4 = p2_d4 + (p2_d3 >> 26)
  let p2_h3 = p2_d3 & LIMB26_MASK
  let p2_h4 = p2_d4 & LIMB26_MASK
  let p2_c4 = p2_d4 >> 26
  let p2_h0 = p2_h0 + p2_c4 * 5UL
  let p2_h1 = p2_h1 + (p2_h0 >> 26)
  let p20 = p2_h0 & LIMB26_MASK
  let p21 = p2_h1
  let p22 = p2_h2
  let p23 = p2_h3
  let p24 = p2_h4
  let p3_s1 = r1_1 * 5UL
  let p3_s2 = r1_2 * 5UL
  let p3_s3 = r1_3 * 5UL
  let p3_s4 = r1_4 * 5UL
  let p3_d0 = p20 * r1_0 + p21 * p3_s4 + p22 * p3_s3 + p23 * p3_s2 + p24 * p3_s1
  let p3_d1 = p20 * r1_1 + p21 * r1_0 + p22 * p3_s4 + p23 * p3_s3 + p24 * p3_s2
  let p3_d2 = p20 * r1_2 + p21 * r1_1 + p22 * r1_0 + p23 * p3_s4 + p24 * p3_s3
  let p3_d3 = p20 * r1_3 + p21 * r1_2 + p22 * r1_1 + p23 * r1_0 + p24 * p3_s4
  let p3_d4 = p20 * r1_4 + p21 * r1_3 + p22 * r1_2 + p23 * r1_1 + p24 * r1_0
  let p3_d1 = p3_d1 + (p3_d0 >> 26)
  let p3_h0 = p3_d0 & LIMB26_MASK
  let p3_d2 = p3_d2 + (p3_d1 >> 26)
  let p3_h1 = p3_d1 & LIMB26_MASK
  let p3_d3 = p3_d3 + (p3_d2 >> 26)
  let p3_h2 = p3_d2 & LIMB26_MASK
  let p3_d4 = p3_d4 + (p3_d3 >> 26)
  let p3_h3 = p3_d3 & LIMB26_MASK
  let p3_h4 = p3_d4 & LIMB26_MASK
  let p3_c4 = p3_d4 >> 26
  let p3_h0 = p3_h0 + p3_c4 * 5UL
  let p3_h1 = p3_h1 + (p3_h0 >> 26)
  let p30 = p3_h0 & LIMB26_MASK
  let p31 = p3_h1
  let p32 = p3_h2
  let p33 = p3_h3
  let p34 = p3_h4
  let p4_s1 = p21 * 5UL
  let p4_s2 = p22 * 5UL
  let p4_s3 = p23 * 5UL
  let p4_s4 = p24 * 5UL
  let p4_d0 = p20 * p20 + p21 * p4_s4 + p22 * p4_s3 + p23 * p4_s2 + p24 * p4_s1
  let p4_d1 = p20 * p21 + p21 * p20 + p22 * p4_s4 + p23 * p4_s3 + p24 * p4_s2
  let p4_d2 = p20 * p22 + p21 * p21 + p22 * p20 + p23 * p4_s4 + p24 * p4_s3
  let p4_d3 = p20 * p23 + p21 * p22 + p22 * p21 + p23 * p20 + p24 * p4_s4
  let p4_d4 = p20 * p24 + p21 * p23 + p22 * p22 + p23 * p21 + p24 * p20
  let p4_d1 = p4_d1 + (p4_d0 >> 26)
  let p4_h0 = p4_d0 & LIMB26_MASK
  let p4_d2 = p4_d2 + (p4_d1 >> 26)
  let p4_h1 = p4_d1 & LIMB26_MASK
  let p4_d3 = p4_d3 + (p4_d2 >> 26)
  let p4_h2 = p4_d2 & LIMB26_MASK
  let p4_d4 = p4_d4 + (p4_d3 >> 26)
  let p4_h3 = p4_d3 & LIMB26_MASK
  let p4_h4 = p4_d4 & LIMB26_MASK
  let p4_c4 = p4_d4 >> 26
  let p4_h0 = p4_h0 + p4_c4 * 5UL
  let p4_h1 = p4_h1 + (p4_h0 >> 26)
  let p40 = p4_h0 & LIMB26_MASK
  let p41 = p4_h1
  let p42 = p4_h2
  let p43 = p4_h3
  let p44 = p4_h4
  let p8_s1 = p41 * 5UL
  let p8_s2 = p42 * 5UL
  let p8_s3 = p43 * 5UL
  let p8_s4 = p44 * 5UL
  let p8_d0 = p40 * p40 + p41 * p8_s4 + p42 * p8_s3 + p43 * p8_s2 + p44 * p8_s1
  let p8_d1 = p40 * p41 + p41 * p40 + p42 * p8_s4 + p43 * p8_s3 + p44 * p8_s2
  let p8_d2 = p40 * p42 + p41 * p41 + p42 * p40 + p43 * p8_s4 + p44 * p8_s3
  let p8_d3 = p40 * p43 + p41 * p42 + p42 * p41 + p43 * p40 + p44 * p8_s4
  let p8_d4 = p40 * p44 + p41 * p43 + p42 * p42 + p43 * p41 + p44 * p40
  let p8_d1 = p8_d1 + (p8_d0 >> 26)
  let p8_h0 = p8_d0 & LIMB26_MASK
  let p8_d2 = p8_d2 + (p8_d1 >> 26)
  let p8_h1 = p8_d1 & LIMB26_MASK
  let p8_d3 = p8_d3 + (p8_d2 >> 26)
  let p8_h2 = p8_d2 & LIMB26_MASK
  let p8_d4 = p8_d4 + (p8_d3 >> 26)
  let p8_h3 = p8_d3 & LIMB26_MASK
  let p8_h4 = p8_d4 & LIMB26_MASK
  let p8_c4 = p8_d4 >> 26
  let p8_h0 = p8_h0 + p8_c4 * 5UL
  let p8_h1 = p8_h1 + (p8_h0 >> 26)
  let p80 = p8_h0 & LIMB26_MASK
  let p81 = p8_h1
  let p82 = p8_h2
  let p83 = p8_h3
  let p84 = p8_h4
  let out = FixedArray::make(25, 0U)
  out.unsafe_set(0, r1_0.to_uint())
  out.unsafe_set(5, p20.to_uint())
  out.unsafe_set(10, p30.to_uint())
  out.unsafe_set(15, p40.to_uint())
  out.unsafe_set(20, p80.to_uint())
  out.unsafe_set(1, r1_1.to_uint())
  out.unsafe_set(6, p21.to_uint())
  out.unsafe_set(11, p31.to_uint())
  out.unsafe_set(16, p41.to_uint())
  out.unsafe_set(21, p81.to_uint())
  out.unsafe_set(2, r1_2.to_uint())
  out.unsafe_set(7, p22.to_uint())
  out.unsafe_set(12, p32.to_uint())
  out.unsafe_set(17, p42.to_uint())
  out.unsafe_set(22, p82.to_uint())
  out.unsafe_set(3, r1_3.to_uint())
  out.unsafe_set(8, p23.to_uint())
  out.unsafe_set(13, p33.to_uint())
  out.unsafe_set(18, p43.to_uint())
  out.unsafe_set(23, p83.to_uint())
  out.unsafe_set(4, r1_4.to_uint())
  out.unsafe_set(9, p24.to_uint())
  out.unsafe_set(14, p34.to_uint())
  out.unsafe_set(19, p44.to_uint())
  out.unsafe_set(24, p84.to_uint())
  out
}

///|
/// Absorbs `nblocks` full 16-byte blocks from backing bytes `src` starting at backing
/// byte offset `off0` into scalar 5x26 accumulator `h`, with `hibit = 2^128` per block.
///
/// Caller guarantees `off0 >= 0` and `off0 + nblocks * 16 <= src.length()`. All five
/// accumulator limbs, five `r` limbs, and four `5*r` limbs are held in local `UInt64`
/// variables inside the loop and written back once afterwards; loads use
/// `Bytes::unsafe_read_uint32_le` (compiler intrinsic, inline little-endian load)
/// and `FixedArray` `unsafe_get`/`unsafe_set` with indices proven inside fixed length 5.
/// No allocations, bounds branches, or helper calls occur inside the block loop.
/// Limb bounds: `h` limbs stay below `2^26 + 2^11` and `r` limbs below `2^26`, so every
/// product is below `2^55.5` and each `d` sum below `2^58`, well inside `UInt64`.
fn scalar_absorb_full_blocks(
  h : FixedArray[UInt64],
  src : Bytes,
  off0 : Int32,
  nblocks : Int32,
  r : FixedArray[UInt64],
) -> Unit {
  if nblocks <= 0 {
    return
  }
  let r0 = r.unsafe_get(0)
  let r1 = r.unsafe_get(1)
  let r2 = r.unsafe_get(2)
  let r3 = r.unsafe_get(3)
  let r4 = r.unsafe_get(4)
  let s1 = r1 * 5UL
  let s2 = r2 * 5UL
  let s3 = r3 * 5UL
  let s4 = r4 * 5UL
  let mut h0 = h.unsafe_get(0)
  let mut h1 = h.unsafe_get(1)
  let mut h2 = h.unsafe_get(2)
  let mut h3 = h.unsafe_get(3)
  let mut h4 = h.unsafe_get(4)
  let mut off = off0
  for _ in 0..<nblocks {
    let t0 = h0 + (src.unsafe_read_uint32_le(off) & 0x3FFFFFFU).to_uint64()
    let t1 = h1 +
      ((src.unsafe_read_uint32_le(off + 3) >> 2) & 0x3FFFFFFU).to_uint64()
    let t2 = h2 +
      ((src.unsafe_read_uint32_le(off + 6) >> 4) & 0x3FFFFFFU).to_uint64()
    let t3 = h3 +
      ((src.unsafe_read_uint32_le(off + 9) >> 6) & 0x3FFFFFFU).to_uint64()
    let t4 = h4 +
      (((src.unsafe_read_uint32_le(off + 12) >> 8) & 0x00FFFFFFU) | 0x1000000U).to_uint64()
    let sb_d0 = t0 * r0 + t1 * s4 + t2 * s3 + t3 * s2 + t4 * s1
    let sb_d1 = t0 * r1 + t1 * r0 + t2 * s4 + t3 * s3 + t4 * s2 + (sb_d0 >> 26)
    let sb_h0 = sb_d0 & LIMB26_MASK
    let sb_d2 = t0 * r2 + t1 * r1 + t2 * r0 + t3 * s4 + t4 * s3 + (sb_d1 >> 26)
    let sb_h1 = sb_d1 & LIMB26_MASK
    let sb_d3 = t0 * r3 + t1 * r2 + t2 * r1 + t3 * r0 + t4 * s4 + (sb_d2 >> 26)
    let sb_h2 = sb_d2 & LIMB26_MASK
    let sb_d4 = t0 * r4 + t1 * r3 + t2 * r2 + t3 * r1 + t4 * r0 + (sb_d3 >> 26)
    let sb_h3 = sb_d3 & LIMB26_MASK
    let sb_h4 = sb_d4 & LIMB26_MASK
    let sb_c4 = sb_d4 >> 26
    let sb_h0 = sb_h0 + sb_c4 * 5UL
    let sb_h1 = sb_h1 + (sb_h0 >> 26)
    h0 = sb_h0 & LIMB26_MASK
    h1 = sb_h1
    h2 = sb_h2
    h3 = sb_h3
    h4 = sb_h4
    off += 16
  }
  h.unsafe_set(0, h0)
  h.unsafe_set(1, h1)
  h.unsafe_set(2, h2)
  h.unsafe_set(3, h3)
  h.unsafe_set(4, h4)
}

///|
/// Absorbs one padded 16-byte partial block (`0x01` byte already stored by caller and
/// `hibit = 0`, since limb 4 receives only `(word >> 8)` without bit 24) into `h`.
fn scalar_absorb_partial_block(
  h : FixedArray[UInt64],
  tail16 : FixedArray[Byte],
  r : FixedArray[UInt64],
) -> Unit {
  let r0 = r.unsafe_get(0)
  let r1 = r.unsafe_get(1)
  let r2 = r.unsafe_get(2)
  let r3 = r.unsafe_get(3)
  let r4 = r.unsafe_get(4)
  let s1 = r1 * 5UL
  let s2 = r2 * 5UL
  let s3 = r3 * 5UL
  let s4 = r4 * 5UL
  let tb : Bytes = tail16.unsafe_reinterpret_as_bytes()
  let t0 = h.unsafe_get(0) +
    (tb.unsafe_read_uint32_le(0) & 0x3FFFFFFU).to_uint64()
  let t1 = h.unsafe_get(1) +
    ((tb.unsafe_read_uint32_le(3) >> 2) & 0x3FFFFFFU).to_uint64()
  let t2 = h.unsafe_get(2) +
    ((tb.unsafe_read_uint32_le(6) >> 4) & 0x3FFFFFFU).to_uint64()
  let t3 = h.unsafe_get(3) +
    ((tb.unsafe_read_uint32_le(9) >> 6) & 0x3FFFFFFU).to_uint64()
  let t4 = h.unsafe_get(4) +
    ((tb.unsafe_read_uint32_le(12) >> 8) & 0x00FFFFFFU).to_uint64()
  let mut h0 = t0
  let mut h1 = t1
  let mut h2 = t2
  let mut h3 = t3
  let mut h4 = t4
  let pb_d0 = h0 * r0 + h1 * s4 + h2 * s3 + h3 * s2 + h4 * s1
  let pb_d1 = h0 * r1 + h1 * r0 + h2 * s4 + h3 * s3 + h4 * s2 + (pb_d0 >> 26)
  let pb_h0 = pb_d0 & LIMB26_MASK
  let pb_d2 = h0 * r2 + h1 * r1 + h2 * r0 + h3 * s4 + h4 * s3 + (pb_d1 >> 26)
  let pb_h1 = pb_d1 & LIMB26_MASK
  let pb_d3 = h0 * r3 + h1 * r2 + h2 * r1 + h3 * r0 + h4 * s4 + (pb_d2 >> 26)
  let pb_h2 = pb_d2 & LIMB26_MASK
  let pb_d4 = h0 * r4 + h1 * r3 + h2 * r2 + h3 * r1 + h4 * r0 + (pb_d3 >> 26)
  let pb_h3 = pb_d3 & LIMB26_MASK
  let pb_h4 = pb_d4 & LIMB26_MASK
  let pb_c4 = pb_d4 >> 26
  let pb_h0 = pb_h0 + pb_c4 * 5UL
  let pb_h1 = pb_h1 + (pb_h0 >> 26)
  h0 = pb_h0 & LIMB26_MASK
  h1 = pb_h1
  h2 = pb_h2
  h3 = pb_h3
  h4 = pb_h4
  h.unsafe_set(0, h0)
  h.unsafe_set(1, h1)
  h.unsafe_set(2, h2)
  h.unsafe_set(3, h3)
  h.unsafe_set(4, h4)
}

///|
/// Finalizes 5x26 accumulator `h` into a fresh exact 16-byte little-endian Poly1305 tag.
///
/// Computes the exact integer `V` represented by limbs `h[0..4]` (`V = sum h_i * 2^(26i)`,
/// limb values below `2^27` here, algorithm exact for any limb values below `2^40`) into
/// three 64-bit limbs `(c2, c1, c0)` using 32-bit word splits, folds `V >> 130` back as
/// `5 * q` four times (`2^130 == 5 mod p`) until the value is below `2^130` and congruent
/// modulo `p = 2^130 - 5`, conditionally subtracts `p` branchlessly when `value >= p`,
/// and adds pad `s` modulo `2^128`. Never mutates `h` or `pad`.
fn finalize_tag_from_h(
  h : FixedArray[UInt64],
  pad : FixedArray[UInt64],
) -> Bytes {
  let mut w0 = 0UL
  let mut w1 = 0UL
  let mut w2 = 0UL
  let mut w3 = 0UL
  let mut w4 = 0UL
  let mut w5 = 0UL
  w0 += ((h.unsafe_get(0) & 0xFFFFFFFFUL) << 0) & 0xFFFFFFFFUL
  let cw0_0_0 = w0 >> 32
  w0 = w0 & 0xFFFFFFFFUL
  w1 += cw0_0_0
  let cw1_0_0 = w1 >> 32
  w1 = w1 & 0xFFFFFFFFUL
  w2 += cw1_0_0
  let cw2_0_0 = w2 >> 32
  w2 = w2 & 0xFFFFFFFFUL
  w3 += cw2_0_0
  w1 += (h.unsafe_get(0) >> 32 << 0) & 0xFFFFFFFFUL
  let cw1_0_1 = w1 >> 32
  w1 = w1 & 0xFFFFFFFFUL
  w2 += cw1_0_1
  let cw2_0_1 = w2 >> 32
  w2 = w2 & 0xFFFFFFFFUL
  w3 += cw2_0_1
  let cw3_0_1 = w3 >> 32
  w3 = w3 & 0xFFFFFFFFUL
  w4 += cw3_0_1
  w0 += ((h.unsafe_get(1) & 0xFFFFFFFFUL) << 26) & 0xFFFFFFFFUL
  w1 += (h.unsafe_get(1) & 0xFFFFFFFFUL) >> 6
  let cw0_1_0 = w0 >> 32
  w0 = w0 & 0xFFFFFFFFUL
  w1 += cw0_1_0
  let cw1_1_0 = w1 >> 32
  w1 = w1 & 0xFFFFFFFFUL
  w2 += cw1_1_0
  let cw2_1_0 = w2 >> 32
  w2 = w2 & 0xFFFFFFFFUL
  w3 += cw2_1_0
  w1 += (h.unsafe_get(1) >> 32 << 26) & 0xFFFFFFFFUL
  w2 += h.unsafe_get(1) >> 32 >> 6
  let cw1_1_1 = w1 >> 32
  w1 = w1 & 0xFFFFFFFFUL
  w2 += cw1_1_1
  let cw2_1_1 = w2 >> 32
  w2 = w2 & 0xFFFFFFFFUL
  w3 += cw2_1_1
  let cw3_1_1 = w3 >> 32
  w3 = w3 & 0xFFFFFFFFUL
  w4 += cw3_1_1
  w1 += ((h.unsafe_get(2) & 0xFFFFFFFFUL) << 20) & 0xFFFFFFFFUL
  w2 += (h.unsafe_get(2) & 0xFFFFFFFFUL) >> 12
  let cw1_2_0 = w1 >> 32
  w1 = w1 & 0xFFFFFFFFUL
  w2 += cw1_2_0
  let cw2_2_0 = w2 >> 32
  w2 = w2 & 0xFFFFFFFFUL
  w3 += cw2_2_0
  let cw3_2_0 = w3 >> 32
  w3 = w3 & 0xFFFFFFFFUL
  w4 += cw3_2_0
  w2 += (h.unsafe_get(2) >> 32 << 20) & 0xFFFFFFFFUL
  w3 += h.unsafe_get(2) >> 32 >> 12
  let cw2_2_1 = w2 >> 32
  w2 = w2 & 0xFFFFFFFFUL
  w3 += cw2_2_1
  let cw3_2_1 = w3 >> 32
  w3 = w3 & 0xFFFFFFFFUL
  w4 += cw3_2_1
  let cw4_2_1 = w4 >> 32
  w4 = w4 & 0xFFFFFFFFUL
  w5 += cw4_2_1
  w2 += ((h.unsafe_get(3) & 0xFFFFFFFFUL) << 14) & 0xFFFFFFFFUL
  w3 += (h.unsafe_get(3) & 0xFFFFFFFFUL) >> 18
  let cw2_3_0 = w2 >> 32
  w2 = w2 & 0xFFFFFFFFUL
  w3 += cw2_3_0
  let cw3_3_0 = w3 >> 32
  w3 = w3 & 0xFFFFFFFFUL
  w4 += cw3_3_0
  let cw4_3_0 = w4 >> 32
  w4 = w4 & 0xFFFFFFFFUL
  w5 += cw4_3_0
  w3 += (h.unsafe_get(3) >> 32 << 14) & 0xFFFFFFFFUL
  w4 += h.unsafe_get(3) >> 32 >> 18
  let cw3_3_1 = w3 >> 32
  w3 = w3 & 0xFFFFFFFFUL
  w4 += cw3_3_1
  let cw4_3_1 = w4 >> 32
  w4 = w4 & 0xFFFFFFFFUL
  w5 += cw4_3_1
  w3 += ((h.unsafe_get(4) & 0xFFFFFFFFUL) << 8) & 0xFFFFFFFFUL
  w4 += (h.unsafe_get(4) & 0xFFFFFFFFUL) >> 24
  let cw3_4_0 = w3 >> 32
  w3 = w3 & 0xFFFFFFFFUL
  w4 += cw3_4_0
  let cw4_4_0 = w4 >> 32
  w4 = w4 & 0xFFFFFFFFUL
  w5 += cw4_4_0
  w4 += (h.unsafe_get(4) >> 32 << 8) & 0xFFFFFFFFUL
  w5 += h.unsafe_get(4) >> 32 >> 24
  let cw4_4_1 = w4 >> 32
  w4 = w4 & 0xFFFFFFFFUL
  w5 += cw4_4_1
  let mut c0 = w0 | (w1 << 32)
  let mut c1 = w2 | (w3 << 32)
  let mut c2 = w4 | (w5 << 32)
  let f0_q = c2 >> 2
  c2 = c2 & 3UL
  let f0_add = f0_q * 5UL
  let f0_s0 = c0 + f0_add
  let f0_k0 = if f0_s0 < c0 { 1UL } else { 0UL }
  let f0_s1 = c1 + f0_k0
  let f0_k1 = if f0_s1 < c1 { 1UL } else { 0UL }
  c0 = f0_s0
  c1 = f0_s1
  c2 = c2 + f0_k1
  let f1_q = c2 >> 2
  c2 = c2 & 3UL
  let f1_add = f1_q * 5UL
  let f1_s0 = c0 + f1_add
  let f1_k0 = if f1_s0 < c0 { 1UL } else { 0UL }
  let f1_s1 = c1 + f1_k0
  let f1_k1 = if f1_s1 < c1 { 1UL } else { 0UL }
  c0 = f1_s0
  c1 = f1_s1
  c2 = c2 + f1_k1
  let f2_q = c2 >> 2
  c2 = c2 & 3UL
  let f2_add = f2_q * 5UL
  let f2_s0 = c0 + f2_add
  let f2_k0 = if f2_s0 < c0 { 1UL } else { 0UL }
  let f2_s1 = c1 + f2_k0
  let f2_k1 = if f2_s1 < c1 { 1UL } else { 0UL }
  c0 = f2_s0
  c1 = f2_s1
  c2 = c2 + f2_k1
  let f3_q = c2 >> 2
  c2 = c2 & 3UL
  let f3_add = f3_q * 5UL
  let f3_s0 = c0 + f3_add
  let f3_k0 = if f3_s0 < c0 { 1UL } else { 0UL }
  let f3_s1 = c1 + f3_k0
  let f3_k1 = if f3_s1 < c1 { 1UL } else { 0UL }
  c0 = f3_s0
  c1 = f3_s1
  c2 = c2 + f3_k1
  let fg0 = c0 + 5UL
  let fk0 = if fg0 < c0 { 1UL } else { 0UL }
  let fg1 = c1 + fk0
  let fk1 = if fg1 < c1 { 1UL } else { 0UL }
  let fg2 = c2 + fk1
  let fhb = fg2 >> 2
  let fmask = 0UL - fhb
  let fnmask = fmask.lnot()
  let tlo = (fg0 & fmask) | (c0 & fnmask)
  let thi = (fg1 & fmask) | (c1 & fnmask)
  let s_lo = pad.unsafe_get(0) | (pad.unsafe_get(1) << 32)
  let s_hi = pad.unsafe_get(2) | (pad.unsafe_get(3) << 32)
  let olo = tlo + s_lo
  let oc = if olo < tlo { 1UL } else { 0UL }
  let th1 = thi + s_hi
  let ohi = th1 + oc
  let out = FixedArray::make(16, b'\x00')
  out.unsafe_write_uint64_le(0, olo)
  out.unsafe_write_uint64_le(8, ohi)
  out.unsafe_reinterpret_as_bytes()
}
