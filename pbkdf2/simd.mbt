///|
/// Builds an `i32x4` vector from four `UInt32` lane values using splat and
/// constant-lane replace (SSE2 baseline on native, no `i8x16_shuffle`).
#inline
fn vec4(a0 : UInt32, a1 : UInt32, a2 : UInt32, a3 : UInt32) -> V128 {
  let v = @simd.i32x4_splat(a0)
  let v = @simd.i32x4_replace_lane(v, a1, 1)
  let v = @simd.i32x4_replace_lane(v, a2, 2)
  @simd.i32x4_replace_lane(v, a3, 3)
}

///|
/// Rotates four `UInt32` lanes right by `n` (`1 <= n <= 31`) via shift/or (pure SSE2).
#inline
fn rotr32_v(v : V128, n : Int32) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(v, n), @simd.i32x4_shl(v, 32 - n))
}

///|
/// Vector SHA-256 small sigma 0 (`rotr 7 ^ rotr 18 ^ shr 3`) on four lanes.
#inline
fn ssig0_v(v : V128) -> V128 {
  @simd.v128_xor(
    @simd.v128_xor(rotr32_v(v, 7), rotr32_v(v, 18)),
    @simd.i32x4_shr_u(v, 3),
  )
}

///|
/// Vector SHA-256 small sigma 1 (`rotr 17 ^ rotr 19 ^ shr 10`) on four lanes.
#inline
fn ssig1_v(v : V128) -> V128 {
  @simd.v128_xor(
    @simd.v128_xor(rotr32_v(v, 17), rotr32_v(v, 19)),
    @simd.i32x4_shr_u(v, 10),
  )
}

///|
/// Vector SHA-256 big sigma 0 (`rotr 2 ^ rotr 13 ^ rotr 22`) on four lanes.
#inline
fn bsig0_v(v : V128) -> V128 {
  @simd.v128_xor(
    @simd.v128_xor(rotr32_v(v, 2), rotr32_v(v, 13)),
    rotr32_v(v, 22),
  )
}

///|
/// Vector SHA-256 big sigma 1 (`rotr 6 ^ rotr 11 ^ rotr 25`) on four lanes.
#inline
fn bsig1_v(v : V128) -> V128 {
  @simd.v128_xor(
    @simd.v128_xor(rotr32_v(v, 6), rotr32_v(v, 11)),
    rotr32_v(v, 25),
  )
}

///|
/// The 64 SHA-256 round constants splatted across four `i32x4` lanes.
///
/// Built once at module initialization (never rebuilt inside loops). Lane `l`
/// of every vector is the same constant so all 4 PBKDF2 chains use round `t`'s
/// exact `K[t]` simultaneously. Pure splat (SSE2 `movd`/`pshufd`, no byte shuffle).
let sha256_k_vec : FixedArray[V128] = [
  vec4(0x428a2f98U, 0x428a2f98U, 0x428a2f98U, 0x428a2f98U),
  vec4(0x71374491U, 0x71374491U, 0x71374491U, 0x71374491U),
  vec4(0xb5c0fbcfU, 0xb5c0fbcfU, 0xb5c0fbcfU, 0xb5c0fbcfU),
  vec4(0xe9b5dba5U, 0xe9b5dba5U, 0xe9b5dba5U, 0xe9b5dba5U),
  vec4(0x3956c25bU, 0x3956c25bU, 0x3956c25bU, 0x3956c25bU),
  vec4(0x59f111f1U, 0x59f111f1U, 0x59f111f1U, 0x59f111f1U),
  vec4(0x923f82a4U, 0x923f82a4U, 0x923f82a4U, 0x923f82a4U),
  vec4(0xab1c5ed5U, 0xab1c5ed5U, 0xab1c5ed5U, 0xab1c5ed5U),
  vec4(0xd807aa98U, 0xd807aa98U, 0xd807aa98U, 0xd807aa98U),
  vec4(0x12835b01U, 0x12835b01U, 0x12835b01U, 0x12835b01U),
  vec4(0x243185beU, 0x243185beU, 0x243185beU, 0x243185beU),
  vec4(0x550c7dc3U, 0x550c7dc3U, 0x550c7dc3U, 0x550c7dc3U),
  vec4(0x72be5d74U, 0x72be5d74U, 0x72be5d74U, 0x72be5d74U),
  vec4(0x80deb1feU, 0x80deb1feU, 0x80deb1feU, 0x80deb1feU),
  vec4(0x9bdc06a7U, 0x9bdc06a7U, 0x9bdc06a7U, 0x9bdc06a7U),
  vec4(0xc19bf174U, 0xc19bf174U, 0xc19bf174U, 0xc19bf174U),
  vec4(0xe49b69c1U, 0xe49b69c1U, 0xe49b69c1U, 0xe49b69c1U),
  vec4(0xefbe4786U, 0xefbe4786U, 0xefbe4786U, 0xefbe4786U),
  vec4(0x0fc19dc6U, 0x0fc19dc6U, 0x0fc19dc6U, 0x0fc19dc6U),
  vec4(0x240ca1ccU, 0x240ca1ccU, 0x240ca1ccU, 0x240ca1ccU),
  vec4(0x2de92c6fU, 0x2de92c6fU, 0x2de92c6fU, 0x2de92c6fU),
  vec4(0x4a7484aaU, 0x4a7484aaU, 0x4a7484aaU, 0x4a7484aaU),
  vec4(0x5cb0a9dcU, 0x5cb0a9dcU, 0x5cb0a9dcU, 0x5cb0a9dcU),
  vec4(0x76f988daU, 0x76f988daU, 0x76f988daU, 0x76f988daU),
  vec4(0x983e5152U, 0x983e5152U, 0x983e5152U, 0x983e5152U),
  vec4(0xa831c66dU, 0xa831c66dU, 0xa831c66dU, 0xa831c66dU),
  vec4(0xb00327c8U, 0xb00327c8U, 0xb00327c8U, 0xb00327c8U),
  vec4(0xbf597fc7U, 0xbf597fc7U, 0xbf597fc7U, 0xbf597fc7U),
  vec4(0xc6e00bf3U, 0xc6e00bf3U, 0xc6e00bf3U, 0xc6e00bf3U),
  vec4(0xd5a79147U, 0xd5a79147U, 0xd5a79147U, 0xd5a79147U),
  vec4(0x06ca6351U, 0x06ca6351U, 0x06ca6351U, 0x06ca6351U),
  vec4(0x14292967U, 0x14292967U, 0x14292967U, 0x14292967U),
  vec4(0x27b70a85U, 0x27b70a85U, 0x27b70a85U, 0x27b70a85U),
  vec4(0x2e1b2138U, 0x2e1b2138U, 0x2e1b2138U, 0x2e1b2138U),
  vec4(0x4d2c6dfcU, 0x4d2c6dfcU, 0x4d2c6dfcU, 0x4d2c6dfcU),
  vec4(0x53380d13U, 0x53380d13U, 0x53380d13U, 0x53380d13U),
  vec4(0x650a7354U, 0x650a7354U, 0x650a7354U, 0x650a7354U),
  vec4(0x766a0abbU, 0x766a0abbU, 0x766a0abbU, 0x766a0abbU),
  vec4(0x81c2c92eU, 0x81c2c92eU, 0x81c2c92eU, 0x81c2c92eU),
  vec4(0x92722c85U, 0x92722c85U, 0x92722c85U, 0x92722c85U),
  vec4(0xa2bfe8a1U, 0xa2bfe8a1U, 0xa2bfe8a1U, 0xa2bfe8a1U),
  vec4(0xa81a664bU, 0xa81a664bU, 0xa81a664bU, 0xa81a664bU),
  vec4(0xc24b8b70U, 0xc24b8b70U, 0xc24b8b70U, 0xc24b8b70U),
  vec4(0xc76c51a3U, 0xc76c51a3U, 0xc76c51a3U, 0xc76c51a3U),
  vec4(0xd192e819U, 0xd192e819U, 0xd192e819U, 0xd192e819U),
  vec4(0xd6990624U, 0xd6990624U, 0xd6990624U, 0xd6990624U),
  vec4(0xf40e3585U, 0xf40e3585U, 0xf40e3585U, 0xf40e3585U),
  vec4(0x106aa070U, 0x106aa070U, 0x106aa070U, 0x106aa070U),
  vec4(0x19a4c116U, 0x19a4c116U, 0x19a4c116U, 0x19a4c116U),
  vec4(0x1e376c08U, 0x1e376c08U, 0x1e376c08U, 0x1e376c08U),
  vec4(0x2748774cU, 0x2748774cU, 0x2748774cU, 0x2748774cU),
  vec4(0x34b0bcb5U, 0x34b0bcb5U, 0x34b0bcb5U, 0x34b0bcb5U),
  vec4(0x391c0cb3U, 0x391c0cb3U, 0x391c0cb3U, 0x391c0cb3U),
  vec4(0x4ed8aa4aU, 0x4ed8aa4aU, 0x4ed8aa4aU, 0x4ed8aa4aU),
  vec4(0x5b9cca4fU, 0x5b9cca4fU, 0x5b9cca4fU, 0x5b9cca4fU),
  vec4(0x682e6ff3U, 0x682e6ff3U, 0x682e6ff3U, 0x682e6ff3U),
  vec4(0x748f82eeU, 0x748f82eeU, 0x748f82eeU, 0x748f82eeU),
  vec4(0x78a5636fU, 0x78a5636fU, 0x78a5636fU, 0x78a5636fU),
  vec4(0x84c87814U, 0x84c87814U, 0x84c87814U, 0x84c87814U),
  vec4(0x8cc70208U, 0x8cc70208U, 0x8cc70208U, 0x8cc70208U),
  vec4(0x90befffaU, 0x90befffaU, 0x90befffaU, 0x90befffaU),
  vec4(0xa4506cebU, 0xa4506cebU, 0xa4506cebU, 0xa4506cebU),
  vec4(0xbef9a3f7U, 0xbef9a3f7U, 0xbef9a3f7U, 0xbef9a3f7U),
  vec4(0xc67178f2U, 0xc67178f2U, 0xc67178f2U, 0xc67178f2U),
]

///|
/// Compresses one 64-byte block per lane across 4 independent streams.
///
/// `base[0..8]` holds the 8 chaining words as `V128` vectors (lane `l` = stream
/// `l`), `w[0..16]` holds the 16 big-endian message words across lanes (lane `l`
/// = word of stream `l`), `w` length `64`, `base`/`out` length `8`, and `w` is
/// distinct from `base`/`out`. Runs 64 rounds in pure `i32x4` arithmetic/bitwise
/// ops (no shuffle, no per-round allocation) and writes `base[i] + h_i_final`
/// to `out[i]` after all rounds finish (so `out` may equal `base`). Only
/// `w[16..64]` and `out[0..8]` are written.
fn sha256_compress_block4(
  base : FixedArray[V128],
  w : FixedArray[V128],
  out : FixedArray[V128],
) -> Unit {
  let s0 = base.unsafe_get(0)
  let s1 = base.unsafe_get(1)
  let s2 = base.unsafe_get(2)
  let s3 = base.unsafe_get(3)
  let s4 = base.unsafe_get(4)
  let s5 = base.unsafe_get(5)
  let s6 = base.unsafe_get(6)
  let s7 = base.unsafe_get(7)
  for t in 16..<64 {
    // SAFETY: `t` in `16..<64` so all schedule indices are in `0..<64`; `w.length() == 64`.
    w.unsafe_set(
      t,
      @simd.i32x4_add(
        @simd.i32x4_add(ssig1_v(w.unsafe_get(t - 2)), w.unsafe_get(t - 7)),
        @simd.i32x4_add(ssig0_v(w.unsafe_get(t - 15)), w.unsafe_get(t - 16)),
      ),
    )
  }
  let mut a = s0
  let mut b = s1
  let mut c = s2
  let mut d = s3
  let mut e = s4
  let mut f = s5
  let mut g = s6
  let mut h = s7
  for t in 0..<64 {
    // SAFETY: `t` in `0..<64`, `w.length() == 64`, `sha256_k_vec.length() == 64`.
    let wt = w.unsafe_get(t)
    let kt = sha256_k_vec.unsafe_get(t)
    let ch = @simd.v128_xor(
      @simd.v128_and_(e, f),
      @simd.v128_and_(@simd.v128_not(e), g),
    )
    let t1 = @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_add(h, bsig1_v(e)), ch),
      @simd.i32x4_add(kt, wt),
    )
    let maj = @simd.v128_xor(
      @simd.v128_xor(@simd.v128_and_(a, b), @simd.v128_and_(a, c)),
      @simd.v128_and_(b, c),
    )
    let t2 = @simd.i32x4_add(bsig0_v(a), maj)
    h = g
    g = f
    f = e
    e = @simd.i32x4_add(d, t1)
    d = c
    c = b
    b = a
    a = @simd.i32x4_add(t1, t2)
  }
  out.unsafe_set(0, @simd.i32x4_add(s0, a))
  out.unsafe_set(1, @simd.i32x4_add(s1, b))
  out.unsafe_set(2, @simd.i32x4_add(s2, c))
  out.unsafe_set(3, @simd.i32x4_add(s3, d))
  out.unsafe_set(4, @simd.i32x4_add(s4, e))
  out.unsafe_set(5, @simd.i32x4_add(s5, f))
  out.unsafe_set(6, @simd.i32x4_add(s6, g))
  out.unsafe_set(7, @simd.i32x4_add(s7, h))
}

///|
/// Copies 8 `V128` words from `src` to `dst` (both length `>= 8`).
#inline
fn copy8_v(src : FixedArray[V128], dst : FixedArray[V128]) -> Unit {
  dst.unsafe_set(0, src.unsafe_get(0))
  dst.unsafe_set(1, src.unsafe_get(1))
  dst.unsafe_set(2, src.unsafe_get(2))
  dst.unsafe_set(3, src.unsafe_get(3))
  dst.unsafe_set(4, src.unsafe_get(4))
  dst.unsafe_set(5, src.unsafe_get(5))
  dst.unsafe_set(6, src.unsafe_get(6))
  dst.unsafe_set(7, src.unsafe_get(7))
}

///|
/// Packs 16 big-endian words from four 64-byte lane blocks in `lane_blk` into `w[0..16]`.
///
/// `lane_blk` must have `length >= 256` (4 lanes x 64 bytes) and `w` `length >= 64`;
/// lane `l` reads from `lane_blk[l * 64 .. l * 64 + 64]` so `w[t]` lane `l` is word
/// `t` of lane `l`'s block.
#inline
fn load_w16_simd(w : FixedArray[V128], lane_blk : FixedArray[Byte]) -> Unit {
  for t in 0..<16 {
    let off = t * 4
    w.unsafe_set(
      t,
      vec4(
        read_be_u32(lane_blk, off),
        read_be_u32(lane_blk, 64 + off),
        read_be_u32(lane_blk, 128 + off),
        read_be_u32(lane_blk, 192 + off),
      ),
    )
  }
}

///|
/// Advances `full_groups` groups of 4 PBKDF2 blocks in `i32x4` lanes (from block 1).
///
/// Group `g` (`0 <= g < full_groups`) derives 1-based PBKDF2 blocks `4*g + 1`
/// through `4*g + 4` in lanes `0..3` respectively, accumulates XOR over
/// `U_1 .. U_iter` per lane, packs each lane's 8 digest words big-endian into a
/// contiguous 128-byte `lane_out` buffer (`lane l` at byte `l * 32`, already in
/// PBKDF2 output order), and copies the non-negative prefix
/// `max(0, min(128, key_len - g * 128))` bytes to `out[g * 128 ..]` (contiguously
/// covering `min(full_groups * 128, key_len)` bytes in total). Remaining
/// `nblocks % 4` blocks are handled by the caller's
/// scalar tail. All scratch arrays/buffers are allocated once before the group
/// and `iter` loops: zero heap allocations inside either loop.
fn derive_simd_groups(
  base : HmacBase,
  salt : BytesView,
  iter : Int32,
  full_groups : Int32,
  out : FixedArray[Byte],
  key_len : Int32,
) -> Unit {
  let zero_v = @simd.i32x4_splat(0U)
  let pad80_v = @simd.i32x4_splat(0x80000000U)
  let len300_v = @simd.i32x4_splat(0x300U)
  let w = FixedArray::make(64, zero_v)
  let d = FixedArray::make(8, zero_v)
  let u = FixedArray::make(8, zero_v)
  let biv = FixedArray::make(8, zero_v)
  let bov = FixedArray::make(8, zero_v)
  for j in 0..<8 {
    biv.unsafe_set(j, @simd.i32x4_splat(base.inner_base.unsafe_get(j)))
    bov.unsafe_set(j, @simd.i32x4_splat(base.outer_base.unsafe_get(j)))
  }
  let lane_blk = FixedArray::make(256, b'\x00')
  let lane_out = FixedArray::make(128, b'\x00')
  let salt_len = salt.length()
  for g in 0..<full_groups {
    let block_base = g * 4
    fill_u1_block(
      lane_blk,
      0,
      0,
      salt,
      salt_len,
      (block_base + 1).reinterpret_as_uint(),
      base.total_inner_bits,
      base.u1_nblocks == 1,
    )
    fill_u1_block(
      lane_blk,
      64,
      0,
      salt,
      salt_len,
      (block_base + 2).reinterpret_as_uint(),
      base.total_inner_bits,
      base.u1_nblocks == 1,
    )
    fill_u1_block(
      lane_blk,
      128,
      0,
      salt,
      salt_len,
      (block_base + 3).reinterpret_as_uint(),
      base.total_inner_bits,
      base.u1_nblocks == 1,
    )
    fill_u1_block(
      lane_blk,
      192,
      0,
      salt,
      salt_len,
      (block_base + 4).reinterpret_as_uint(),
      base.total_inner_bits,
      base.u1_nblocks == 1,
    )
    load_w16_simd(w, lane_blk)
    sha256_compress_block4(biv, w, d)
    for b in 1..<base.u1_nblocks {
      let stream_off = b * 64
      let last_b = b == base.u1_nblocks - 1
      fill_u1_block(
        lane_blk,
        0,
        stream_off,
        salt,
        salt_len,
        (block_base + 1).reinterpret_as_uint(),
        base.total_inner_bits,
        last_b,
      )
      fill_u1_block(
        lane_blk,
        64,
        stream_off,
        salt,
        salt_len,
        (block_base + 2).reinterpret_as_uint(),
        base.total_inner_bits,
        last_b,
      )
      fill_u1_block(
        lane_blk,
        128,
        stream_off,
        salt,
        salt_len,
        (block_base + 3).reinterpret_as_uint(),
        base.total_inner_bits,
        last_b,
      )
      fill_u1_block(
        lane_blk,
        192,
        stream_off,
        salt,
        salt_len,
        (block_base + 4).reinterpret_as_uint(),
        base.total_inner_bits,
        last_b,
      )
      load_w16_simd(w, lane_blk)
      sha256_compress_block4(d, w, d)
    }
    copy8_v(d, w)
    w.unsafe_set(8, pad80_v)
    w.unsafe_set(9, zero_v)
    w.unsafe_set(10, zero_v)
    w.unsafe_set(11, zero_v)
    w.unsafe_set(12, zero_v)
    w.unsafe_set(13, zero_v)
    w.unsafe_set(14, zero_v)
    w.unsafe_set(15, len300_v)
    sha256_compress_block4(bov, w, u)
    let mut t0 = u.unsafe_get(0)
    let mut t1 = u.unsafe_get(1)
    let mut t2 = u.unsafe_get(2)
    let mut t3 = u.unsafe_get(3)
    let mut t4 = u.unsafe_get(4)
    let mut t5 = u.unsafe_get(5)
    let mut t6 = u.unsafe_get(6)
    let mut t7 = u.unsafe_get(7)
    for _ in 1..<iter {
      copy8_v(u, w)
      sha256_compress_block4(biv, w, d)
      copy8_v(d, w)
      sha256_compress_block4(bov, w, u)
      t0 = @simd.v128_xor(t0, u.unsafe_get(0))
      t1 = @simd.v128_xor(t1, u.unsafe_get(1))
      t2 = @simd.v128_xor(t2, u.unsafe_get(2))
      t3 = @simd.v128_xor(t3, u.unsafe_get(3))
      t4 = @simd.v128_xor(t4, u.unsafe_get(4))
      t5 = @simd.v128_xor(t5, u.unsafe_get(5))
      t6 = @simd.v128_xor(t6, u.unsafe_get(6))
      t7 = @simd.v128_xor(t7, u.unsafe_get(7))
    }
    d.unsafe_set(0, t0)
    d.unsafe_set(1, t1)
    d.unsafe_set(2, t2)
    d.unsafe_set(3, t3)
    d.unsafe_set(4, t4)
    d.unsafe_set(5, t5)
    d.unsafe_set(6, t6)
    d.unsafe_set(7, t7)
    for l in 0..<4 {
      for j in 0..<8 {
        // SAFETY: `l` in `0..<4`, `j` in `0..<8`, `d.length() == 8`, `l*32 + j*4 + 4 <= 128 == lane_out.length()`.
        lane_out.unsafe_write_uint32_be(
          l * 32 + j * 4,
          @simd.i32x4_extract_lane(d.unsafe_get(j), l),
        )
      }
    }
    let out_off = block_base * 32
    let rem_total = key_len - out_off
    let take_total = if rem_total <= 0 {
      0
    } else if rem_total < 128 {
      rem_total
    } else {
      128
    }
    for i in 0..<take_total {
      out.unsafe_set(out_off + i, lane_out.unsafe_get(i))
    }
  }
}
