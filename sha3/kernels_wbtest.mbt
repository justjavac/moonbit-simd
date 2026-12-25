///|
/// Independent FIPS 202 LFSR86540 derivation of the 24 round constants for cross-checking.
fn wb_lfsr_rc() -> Array[UInt64] {
  let out = Array::make(24, 0UL)
  let mut lfsr = 1U
  for r in 0..<24 {
    let mut val = 0UL
    for j in 0..<7 {
      let bit = lfsr & 1U
      if (lfsr & 0x80U) != 0U {
        lfsr = ((lfsr << 1) ^ 0x71U) & 0xFFU
      } else {
        lfsr = (lfsr << 1) & 0xFFU
      }
      if bit != 0U {
        val = val ^ (1UL << ((1 << j) - 1))
      }
    }
    out[r] = val
  }
  out
}

///|
/// Independent FIPS 202 rho-walk derivation of the 25 lane rotation offsets.
fn wb_rho_offsets() -> Array[Int32] {
  let rho = Array::make(25, 0)
  let mut x = 1
  let mut y = 0
  for t in 0..<24 {
    rho[x + 5 * y] = (t + 1) * (t + 2) / 2 % 64
    let nx = y % 5
    let ny = (2 * x + 3 * y) % 5
    x = nx
    y = ny
  }
  rho
}

///|
/// Independent 2D `(x, y)` FIPS 202 Keccak-f[1600] reference using rho-walk and LFSR tables.
fn wb_ref_permute(input : FixedArray[UInt64]) -> FixedArray[UInt64] {
  let a = input.copy()
  let rc = wb_lfsr_rc()
  let rho = wb_rho_offsets()
  for r in 0..<24 {
    // theta
    let c = FixedArray::make(5, 0UL)
    for x in 0..<5 {
      let mut v = 0UL
      for y in 0..<5 {
        v = v ^ a[x + 5 * y]
      }
      c[x] = v
    }
    let d = FixedArray::make(5, 0UL)
    for x in 0..<5 {
      let cp = c[(x + 1) % 5]
      d[x] = c[(x + 4) % 5] ^ ((cp << 1) | (cp >> 63))
    }
    for x in 0..<5 {
      for y in 0..<5 {
        a[x + 5 * y] = a[x + 5 * y] ^ d[x]
      }
    }
    // rho + pi on 2D coordinates: B[y][2x+3y] = rot(A[x][y])
    let b = FixedArray::make(25, 0UL)
    for x in 0..<5 {
      for y in 0..<5 {
        let src = a[x + 5 * y]
        let n = rho[x + 5 * y]
        let rot = if n == 0 { src } else { (src << n) | (src >> (64 - n)) }
        b[y + 5 * ((2 * x + 3 * y) % 5)] = rot
      }
    }
    // chi
    for y in 0..<5 {
      for x in 0..<5 {
        let b0 = b[x + 5 * y]
        let b1 = b[(x + 1) % 5 + 5 * y]
        let b2 = b[(x + 2) % 5 + 5 * y]
        a[x + 5 * y] = b0 ^ (b1.lnot() & b2)
      }
    }
    // iota
    a[0] = a[0] ^ rc[r]
  }
  a
}

///|
/// Builds a 25-word state from a 32-bit LCG seed.
fn wb_rand_state(seed : UInt64) -> FixedArray[UInt64] {
  let s = FixedArray::make(25, 0UL)
  let mut st = seed & 0xFFFFFFFFUL
  for i in 0..<25 {
    st = (st * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
    let hi = st
    st = (st * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
    s[i] = (hi << 32) | st
  }
  s
}

///|
/// Official XKCP KeccakF-1600-IntermediateValues all-zero KAT `(input, output)` lanes.
fn wb_kat0() -> (FixedArray[UInt64], FixedArray[UInt64]) {
  let i : Array[UInt64] = [
    0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL,
    0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL,
    0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL,
    0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL,
    0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL,
    0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL,
    0x0000000000000000UL,
  ]
  let o : Array[UInt64] = [
    0xf1258f7940e1dde7UL, 0x84d5ccf933c0478aUL, 0xd598261ea65aa9eeUL, 0xbd1547306f80494dUL,
    0x8b284e056253d057UL, 0xff97a42d7f8e6fd4UL, 0x90fee5a0a44647c4UL, 0x8c5bda0cd6192e76UL,
    0xad30a6f71b19059cUL, 0x30935ab7d08ffc64UL, 0xeb5aa93f2317d635UL, 0xa9a6e6260d712103UL,
    0x81a57c16dbcf555fUL, 0x43b831cd0347c826UL, 0x01f22f1a11a5569fUL, 0x05e5635a21d9ae61UL,
    0x64befef28cc970f2UL, 0x613670957bc46611UL, 0xb87c5a554fd00ecbUL, 0x8c3ee88a1ccf32c8UL,
    0x940c7922ae3a2614UL, 0x1841f924a2c509e4UL, 0x16f53526e70465c2UL, 0x75f644e97f30a13bUL,
    0xeaf1ff7b5ceca249UL,
  ]
  (FixedArray::from_array(i), FixedArray::from_array(o))
}

///|
/// Official XKCP KeccakF-1600-IntermediateValues chained KAT `(input, output)` lanes.
fn wb_kat1() -> (FixedArray[UInt64], FixedArray[UInt64]) {
  let i : Array[UInt64] = [
    0xf1258f7940e1dde7UL, 0x84d5ccf933c0478aUL, 0xd598261ea65aa9eeUL, 0xbd1547306f80494dUL,
    0x8b284e056253d057UL, 0xff97a42d7f8e6fd4UL, 0x90fee5a0a44647c4UL, 0x8c5bda0cd6192e76UL,
    0xad30a6f71b19059cUL, 0x30935ab7d08ffc64UL, 0xeb5aa93f2317d635UL, 0xa9a6e6260d712103UL,
    0x81a57c16dbcf555fUL, 0x43b831cd0347c826UL, 0x01f22f1a11a5569fUL, 0x05e5635a21d9ae61UL,
    0x64befef28cc970f2UL, 0x613670957bc46611UL, 0xb87c5a554fd00ecbUL, 0x8c3ee88a1ccf32c8UL,
    0x940c7922ae3a2614UL, 0x1841f924a2c509e4UL, 0x16f53526e70465c2UL, 0x75f644e97f30a13bUL,
    0xeaf1ff7b5ceca249UL,
  ]
  let o : Array[UInt64] = [
    0x2d5c954df96ecb3cUL, 0x6a332cd07057b56dUL, 0x093d8d1270d76b6cUL, 0x8a20d9b25569d094UL,
    0x4f9c4f99e5e7f156UL, 0xf957b9a2da65fb38UL, 0x85773dae1275af0dUL, 0xfaf4f247c3d810f7UL,
    0x1f1b9ee6f79a8759UL, 0xe4fecc0fee98b425UL, 0x68ce61b6b9ce68a1UL, 0xdeea66c4ba8f974fUL,
    0x33c43d836eafb1f5UL, 0xe00654042719dbd9UL, 0x7cf8a9f009831265UL, 0xfd5449a6bf174743UL,
    0x97ddad33d8994b40UL, 0x48ead5fc5d0be774UL, 0xe3b8c8ee55b7b03cUL, 0x91a0226e649e42e9UL,
    0x900e3129e7badd7bUL, 0x202a9ec5faa3cce8UL, 0x5b3402464e1c3db6UL, 0x609f4e62a44c1059UL,
    0x20d06cd26a8fbf5cUL,
  ]
  (FixedArray::from_array(i), FixedArray::from_array(o))
}

///|
test "constants and rho offsets match independent derivations" {
  let rc = wb_lfsr_rc()
  assert_eq(rc.length(), 24)
  assert_eq(keccak_rc.length(), 24)
  for i in 0..<24 {
    assert_eq(keccak_rc[i], rc[i])
  }
  assert_eq(keccak_rc[0], 0x0000000000000001UL)
  assert_eq(keccak_rc[21], 0x8000000000008080UL)
  assert_eq(RATE_BYTES, 136)
  let rho = wb_rho_offsets()
  assert_eq(rho[0], 0)
  assert_eq(rho[1], 1)
  assert_eq(rho[2], 62)
}

///|
test "official XKCP Keccak-f[1600] permutation KATs pass scalar and reference" {
  let (i0, o0) = wb_kat0()
  let (i1, o1) = wb_kat1()
  assert_eq(wb_ref_permute(i0), o0)
  assert_eq(wb_ref_permute(i1), o1)
  let s0 = i0.copy()
  keccak_f_scalar(s0)
  assert_eq(s0, o0)
  let s1 = i1.copy()
  keccak_f_scalar(s1)
  assert_eq(s1, o1)
  assert_eq(o0, i1)
  let chained = i0.copy()
  keccak_f_scalar(chained)
  keccak_f_scalar(chained)
  assert_eq(chained, o1)
}

///|
test "scalar keccak_f_scalar matches independent 2D reference on random and edge states" {
  let patterns = [
    FixedArray::make(25, 0UL),
    FixedArray::make(25, 0xFFFFFFFFFFFFFFFFUL),
    FixedArray::make(25, 0xAAAAAAAAAAAAAAAAUL),
    FixedArray::make(25, 0x5555555555555555UL),
  ]
  for p in patterns {
    let a = p.copy()
    keccak_f_scalar(a)
    assert_eq(a, wb_ref_permute(p))
  }
  for lane in 0..<25 {
    for shift in [0, 1, 31, 32, 63] {
      let p = FixedArray::make(25, 0UL)
      p[lane] = 1UL << shift
      let a = p.copy()
      keccak_f_scalar(a)
      assert_eq(a, wb_ref_permute(p))
    }
  }
  for seed in 1..<401 {
    let p = wb_rand_state(seed.to_uint64() * 0x9E3779B1UL)
    let a = p.copy()
    keccak_f_scalar(a)
    assert_eq(a, wb_ref_permute(p))
  }
}

///|
test "rotl64 matches explicit shifts for n in 1..64 and xor_tail_and_pad boundary 135" {
  for n in 1..<64 {
    for
      x in [
        1UL, 0x8000000000000000UL, 0x0123456789ABCDEFUL, 0xFFFFFFFFFFFFFFFFUL,
      ] {
      assert_eq(rotl64(x, n), (x << n) | (x >> (64 - n)))
    }
  }
  // tail == 135 puts both 0x06 and 0x80 into byte 135 (lane 16 high byte) -> 0x86
  let st = FixedArray::make(25, 0UL)
  let src = FixedArray::make(200, b'\x11').unsafe_reinterpret_as_bytes()
  xor_tail_and_pad(st, src, 0, 135)
  assert_eq(st[16], 0x8611111111111111UL)
  assert_eq(st[0] & 0xFFUL, 0x11UL)
  let st2 = FixedArray::make(25, 0UL)
  xor_tail_and_pad(st2, src, 0, 134)
  assert_eq(st2[16], 0x8006111111111111UL)
  let st3 = FixedArray::make(25, 0UL)
  xor_tail_and_pad(st3, src, 0, 0)
  assert_eq(st3[0], 0x06UL)
  assert_eq(st3[16], 0x8000000000000000UL)
}

///|
#cfg(any(target="native", target="wasm"))
test "pair_u64 packs lanes (0, 1) and v128_andnot computes a & ~b" {
  let p = pair_u64(0x0123456789ABCDEFUL, 0xFEDCBA9876543210UL)
  assert_eq(@simd.i64x2_extract_lane(p, 0), 0x0123456789ABCDEFUL)
  assert_eq(@simd.i64x2_extract_lane(p, 1), 0xFEDCBA9876543210UL)
  let a = pair_u64(0xAAAAAAAAAAAAAAAAUL, 0x0F0F0F0F0F0F0F0FUL)
  let b = pair_u64(0x3333333333333333UL, 0xF0F0F0F0F0F0F0F0UL)
  let c = @simd.v128_andnot(a, b)
  assert_eq(
    @simd.i64x2_extract_lane(c, 0),
    0xAAAAAAAAAAAAAAAAUL & 0xCCCCCCCCCCCCCCCCUL,
  )
  assert_eq(
    @simd.i64x2_extract_lane(c, 1),
    0x0F0F0F0F0F0F0F0FUL & 0x0F0F0F0F0F0F0F0FUL,
  )
}

///|
#cfg(any(target="native", target="wasm"))
test "keccak_times2 lane 0 and lane 1 match independent scalar permutations" {
  let (k0i, k0o) = wb_kat0()
  let (k1i, k1o) = wb_kat1()
  let patterns_a : Array[FixedArray[UInt64]] = [
    FixedArray::make(25, 0UL),
    FixedArray::make(25, 0xFFFFFFFFFFFFFFFFUL),
    FixedArray::make(25, 0xAAAAAAAAAAAAAAAAUL),
    k0i,
  ]
  let patterns_b : Array[FixedArray[UInt64]] = [
    FixedArray::make(25, 0x5555555555555555UL),
    FixedArray::make(25, 0UL),
    FixedArray::make(25, 0xFFFFFFFFFFFFFFFFUL),
    k1i,
  ]
  for pa in patterns_a {
    for pb in patterns_b {
      let s = FixedArray::make(25, @simd.i64x2_splat(0UL))
      for i in 0..<25 {
        s.unsafe_set(i, pair_u64(pa.unsafe_get(i), pb.unsafe_get(i)))
      }
      keccak_times2(s)
      let sa = pa.copy()
      let sb = pb.copy()
      keccak_f_scalar(sa)
      keccak_f_scalar(sb)
      for i in 0..<25 {
        assert_eq(
          @simd.i64x2_extract_lane(s.unsafe_get(i), 0),
          sa.unsafe_get(i),
        )
        assert_eq(
          @simd.i64x2_extract_lane(s.unsafe_get(i), 1),
          sb.unsafe_get(i),
        )
      }
      // Cross-check against independent 2D reference too
      let ra = wb_ref_permute(pa)
      let rb = wb_ref_permute(pb)
      for i in 0..<25 {
        assert_eq(
          @simd.i64x2_extract_lane(s.unsafe_get(i), 0),
          ra.unsafe_get(i),
        )
        assert_eq(
          @simd.i64x2_extract_lane(s.unsafe_get(i), 1),
          rb.unsafe_get(i),
        )
      }
    }
  }
  // Also test the two XKCP KATs placed asymmetrically together
  for (a_in, b_in, a_out, b_out) in [(k0i, k1i, k0o, k1o), (k1i, k0i, k1o, k0o)] {
    let s = FixedArray::make(25, @simd.i64x2_splat(0UL))
    for i in 0..<25 {
      s.unsafe_set(i, pair_u64(a_in[i], b_in[i]))
    }
    keccak_times2(s)
    for i in 0..<25 {
      assert_eq(@simd.i64x2_extract_lane(s.unsafe_get(i), 0), a_out[i])
      assert_eq(@simd.i64x2_extract_lane(s.unsafe_get(i), 1), b_out[i])
    }
  }
  // 500 random independent pairs of states (never identical lanes)
  for trial in 1..<501 {
    let a = wb_rand_state((trial * 2).to_uint64() * 0x9E3779B1UL + 1UL)
    let b = wb_rand_state((trial * 2 + 1).to_uint64() * 0x85EBCA77UL + 3UL)
    let s = FixedArray::make(25, @simd.i64x2_splat(0UL))
    for i in 0..<25 {
      s.unsafe_set(i, pair_u64(a[i], b[i]))
    }
    keccak_times2(s)
    keccak_f_scalar(a)
    keccak_f_scalar(b)
    for i in 0..<25 {
      assert_eq(@simd.i64x2_extract_lane(s.unsafe_get(i), 0), a[i])
      assert_eq(@simd.i64x2_extract_lane(s.unsafe_get(i), 1), b[i])
    }
  }
}
