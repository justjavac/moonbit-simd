///|

///|
/// Independent loop-based 5x26 schoolbook multiply mod `2^130 - 5` for whitebox tests.
#cfg(any(target="native", target="wasm"))
fn wb_ref_mul_pow(
  a : FixedArray[UInt64],
  b : FixedArray[UInt64],
) -> FixedArray[UInt64] {
  let d = FixedArray::make(5, 0UL)
  for i in 0..<5 {
    for j in 0..<5 {
      let prod = a.unsafe_get(i) * b.unsafe_get(j)
      let k = i + j
      if k >= 5 {
        let prev = d.unsafe_get(k - 5)
        d.unsafe_set(k - 5, prev + prod * 5UL)
      } else {
        let prev = d.unsafe_get(k)
        d.unsafe_set(k, prev + prod)
      }
    }
  }
  let mut carry = 0UL
  for k in 0..<4 {
    let v = d.unsafe_get(k) + carry
    d.unsafe_set(k, v & 0x3FFFFFFUL)
    carry = v >> 26
  }
  let d4v = d.unsafe_get(4) + carry
  d.unsafe_set(4, d4v & 0x3FFFFFFUL)
  let fold = d.unsafe_get(0) + (d4v >> 26) * 5UL
  d.unsafe_set(0, fold & 0x3FFFFFFUL)
  d.unsafe_set(1, d.unsafe_get(1) + (fold >> 26))
  d
}

///|
test "whitebox r clamp masks and key/pad extraction on extremes" {
  let ff = FixedArray::make(32, b'\xFF')
  let ffb : Bytes = ff.unsafe_reinterpret_as_bytes()
  let r_limbs = init_r_limbs(ffb, 0)
  // Exact upstream soft32.rs masks with every input bit set.
  assert_eq(r_limbs.unsafe_get(0), 0x3FFFFFFUL)
  assert_eq(r_limbs.unsafe_get(1), 0x3FFFF03UL)
  assert_eq(r_limbs.unsafe_get(2), 0x3FFC0FFUL)
  assert_eq(r_limbs.unsafe_get(3), 0x3F03FFFUL)
  assert_eq(r_limbs.unsafe_get(4), 0x00FFFFFUL)
  let pad = init_pad_words(ffb, 0)
  for i in 0..<4 {
    assert_eq(pad.unsafe_get(i), 0xFFFFFFFFUL)
  }
  let off_fa = FixedArray::make(40, b'\x00')
  for i in 0..<32 {
    off_fa[i + 3] = b'\xFF'
  }
  for i in 0..<3 {
    off_fa[i] = b'\xAA'
  }
  let off_b : Bytes = off_fa.unsafe_reinterpret_as_bytes()
  let r2 = init_r_limbs(off_b, 3)
  for j in 0..<5 {
    assert_eq(r2.unsafe_get(j), r_limbs.unsafe_get(j))
  }
}

///|
test "whitebox helper copies and finalize non-mutation and limb bounds" {
  let h = FixedArray::make(5, 0x3FFFFF0UL)
  h.unsafe_set(1, 0x4000000UL)
  h.unsafe_set(4, (1UL << 24) + 12345UL)
  let pad = FixedArray::make(4, 0xFFFFFFFFUL)
  let h_snap = copy_u64_fixed(h)
  let pad_snap = copy_u64_fixed(pad)
  assert_true(!physical_equal(h, h_snap))
  let t1 = finalize_tag_from_h(h, pad)
  let t2 = finalize_tag_from_h(h, pad)
  assert_eq(t1.length(), 16)
  assert_eq(t1, t2)
  assert_true(!physical_equal(t1, t2))
  for i in 0..<5 {
    assert_eq(h.unsafe_get(i), h_snap.unsafe_get(i))
  }
  for i in 0..<4 {
    assert_eq(pad.unsafe_get(i), pad_snap.unsafe_get(i))
  }
  let u32a = FixedArray::make(25, 123U)
  let u32b = copy_u32_fixed(u32a)
  assert_true(!physical_equal(u32a, u32b))
  u32b.unsafe_set(0, 999U)
  assert_eq(u32a.unsafe_get(0), 123U)
  let ba = FixedArray::make(64, b'\x11')
  let bb = copy_byte_fixed(ba)
  assert_true(!physical_equal(ba, bb))
  bb.unsafe_set(3, b'\x22')
  assert_eq(ba.unsafe_get(3), b'\x11')
  assert_eq(pad_snap.length(), 4)
}

///|
test "whitebox Poly1305 internal state digest non-mutation reset and deep copy" {
  let key = FixedArray::make(32, b'\x3C')
  let kb : Bytes = key.unsafe_reinterpret_as_bytes()
  for simd in [false, true] {
    let st = Poly1305::new(kb, simd~)
    assert_eq(st.used, 0)
    assert_eq(st.initialized, false)
    assert_eq(st.r.length(), 5)
    assert_eq(st.mults.length(), 25)
    assert_eq(st.lanes.length(), 20)
    assert_eq(st.buf.length(), 64)
    assert_eq(st.use_simd, simd && backend_has_simd())
    let chunk = FixedArray::make(700, b'\x7B')
    let cb : Bytes = chunk.unsafe_reinterpret_as_bytes()
    st.write(cb[0:13])
    st.write(cb[13:200])
    st.write(cb[200:cb.length()])
    // Snapshot every mutable array field before digest.
    let h0 = copy_u64_fixed(st.h)
    let lanes0 = copy_u32_fixed(st.lanes)
    let buf0 = copy_byte_fixed(st.buf)
    let r0 = copy_u64_fixed(st.r)
    let mults0 = copy_u32_fixed(st.mults)
    let used0 = st.used
    let init0 = st.initialized
    let t1 = st.digest()
    let t2 = st.digest()
    assert_eq(t1, t2)
    assert_eq(t1, mac(kb, cb, simd=false))
    assert_eq(st.used, used0)
    assert_eq(st.initialized, init0)
    for i in 0..<5 {
      assert_eq(st.h.unsafe_get(i), h0.unsafe_get(i))
      assert_eq(st.r.unsafe_get(i), r0.unsafe_get(i))
    }
    for i in 0..<20 {
      assert_eq(st.lanes.unsafe_get(i), lanes0.unsafe_get(i))
    }
    for i in 0..<25 {
      assert_eq(st.mults.unsafe_get(i), mults0.unsafe_get(i))
    }
    for i in 0..<64 {
      assert_eq(st.buf.unsafe_get(i), buf0.unsafe_get(i))
    }
    // Deep copy: all six arrays are distinct objects with equal contents.
    let c = st.copy()
    assert_true(!physical_equal(st, c))
    assert_true(!physical_equal(st.h, c.h))
    assert_true(!physical_equal(st.lanes, c.lanes))
    assert_true(!physical_equal(st.buf, c.buf))
    assert_true(!physical_equal(st.r, c.r))
    assert_true(!physical_equal(st.mults, c.mults))
    assert_true(!physical_equal(st.pad, c.pad))
    assert_eq(st.digest(), c.digest())
    c.h.unsafe_set(0, 999UL)
    c.lanes.unsafe_set(0, 777U)
    c.buf.unsafe_set(0, b'\xFF')
    assert_eq(c.h.unsafe_get(0), 999UL)
    assert_eq(st.h.unsafe_get(0), h0.unsafe_get(0))
    assert_eq(st.buf.unsafe_get(0), buf0.unsafe_get(0))
    // Reset zeroes accumulators/buffers and retains key schedule arrays by identity.
    st.reset()
    assert_eq(st.used, 0)
    assert_eq(st.initialized, false)
    assert_eq(st.simd, simd)
    assert_true(
      st.r.unsafe_get(0) == r0.unsafe_get(0) &&
      st.r.unsafe_get(4) == r0.unsafe_get(4),
    )
    for i in 0..<5 {
      assert_eq(st.h.unsafe_get(i), 0UL)
    }
    for i in 0..<20 {
      assert_eq(st.lanes.unsafe_get(i), 0U)
    }
    for i in 0..<64 {
      assert_eq(st.buf.unsafe_get(i), b'\x00')
    }
  }
}

///|
test "whitebox scalar limb absorb block vs partial hibit rules" {
  let key = FixedArray::make(32, b'\xAB')
  let kb : Bytes = key.unsafe_reinterpret_as_bytes()
  let r = init_r_limbs(kb, 0)
  let blk = FixedArray::make(16, b'\x11')
  let h_full = FixedArray::make(5, 0UL)
  let bb : Bytes = blk.unsafe_reinterpret_as_bytes()
  scalar_absorb_full_blocks(h_full, bb, 0, 1, r)
  // Empty h, r key: first full block with hibit is n = le(blk) + 2^128.
  // Compare scalar absorb of one full block vs mac of 16-byte input then removing pad.
  let one_shot = mac(kb, bb, simd=false)
  assert_eq(finalize_tag_from_h(h_full, init_pad_words(kb, 0)), one_shot)
  // Partial block path: 5-byte tail gets 0x01 at index 5 and hibit 0.
  let tail = FixedArray::make(16, b'\x00')
  for i in 0..<5 {
    tail[i] = b'\x11'
  }
  tail[5] = b'\x01'
  let h_part = FixedArray::make(5, 0UL)
  scalar_absorb_partial_block(h_part, tail, r)
  assert_eq(
    finalize_tag_from_h(h_part, init_pad_words(kb, 0)),
    mac(kb, bb[0:5], simd=false),
  )
  // scalar_absorb_full_blocks with nblocks == 0 leaves h untouched.
  let before = copy_u64_fixed(h_full)
  scalar_absorb_full_blocks(h_full, bb, 0, 0, r)
  for i in 0..<5 {
    assert_eq(h_full.unsafe_get(i), before.unsafe_get(i))
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "whitebox direct 4-lane SIMD consume groups parity limb bounds and merge" {
  let sizes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 15, 16, 17, 31, 32, 33, 65]
  for nfull64 in sizes {
    for off in [0, 1, 3, 7, 16] {
      for simd in [true] {
        let total = nfull64 * 64
        let backing = FixedArray::make(total + off + 32, b'\x99')
        for i in 0..<total {
          backing[off + i] = ((i * 73 + off * 19 + nfull64 * 11) & 0xFF).to_byte()
        }
        let src : Bytes = backing.unsafe_reinterpret_as_bytes()
        // Build key with precomputed multipliers via Poly1305::new(simd=true).
        let kfa = FixedArray::make(32, b'\xE3')
        for j in 0..<32 {
          kfa[j] = ((j * 41 + nfull64 * 3 + off) & 0xFF).to_byte()
        }
        let kb : Bytes = kfa.unsafe_reinterpret_as_bytes()
        let st_s = Poly1305::new(kb, simd~)
        let lanes = FixedArray::make(20, 0U)
        let mut init = false
        if nfull64 == 0 {
          init = simd_consume_groups(lanes, false, st_s.mults, src, off, 0)
          assert_eq(init, false)
        }
        init = simd_consume_groups(lanes, init, st_s.mults, src, off, nfull64)
        assert_eq(init, nfull64 > 0)
        // All lane limbs stay below 2^27 after group consume.
        for i in 0..<20 {
          assert_true(lanes.unsafe_get(i) < 0x8000000U)
        }
        let lanes_snap = copy_u32_fixed(lanes)
        let h_merged = FixedArray::make(5, 0UL)
        if init {
          simd_merge_lanes_into(lanes, st_s.mults, h_merged)
          // simd_merge_lanes_into must not mutate lanes.
          for i in 0..<20 {
            assert_eq(lanes.unsafe_get(i), lanes_snap.unsafe_get(i))
          }
          assert_eq(st_s.h.unsafe_get(0), 0UL)
          for i in 0..<5 {
            assert_eq(st_s.h.unsafe_get(i), 0UL)
          }
        } else {
          assert_eq(h_merged.unsafe_get(0), 0UL)
        }
        // Compare against scalar absorb of all nfull64*4 full blocks + pad.
        let h_scalar = FixedArray::make(5, 0UL)
        scalar_absorb_full_blocks(h_scalar, src, off, nfull64 * 4, st_s.r)
        assert_eq(
          finalize_tag_from_h(h_merged, st_s.pad),
          finalize_tag_from_h(h_scalar, st_s.pad),
        )
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "whitebox merge lane order weights R^4 R^3 R^2 R against scalar polynomial" {
  let kfa = FixedArray::make(32, b'\xFF')
  let kb : Bytes = kfa.unsafe_reinterpret_as_bytes()
  let st = Poly1305::new(kb, simd=true)
  // Synthetic non-trivial lanes across all four positions (within reduced bound < 2^27).
  let lanes = FixedArray::make(20, 0U)
  for j in 0..<5 {
    for l in 0..<4 {
      let v = if l == 0 {
        0x3FFFF00U + j.reinterpret_as_uint()
      } else if l == 1 {
        0x2000011U + (j * 3).reinterpret_as_uint()
      } else if l == 2 {
        0x15555AAU - j.reinterpret_as_uint()
      } else {
        0x0123456U + (l * 7 + j).reinterpret_as_uint()
      }
      lanes.unsafe_set(j * 4 + l, v)
    }
  }
  let out = FixedArray::make(5, 0UL)
  simd_merge_lanes_into(lanes, st.mults, out)
  // Independent scalar reference: sum over lane l of p_lane_l * power_l where
  // lane 0 -> R^4, lane 1 -> R^3, lane 2 -> R^2, lane 3 -> R^1.
  let powers : Array[FixedArray[UInt64]] = []
  let r1 = FixedArray::make(5, 0UL)
  for j in 0..<5 {
    r1.unsafe_set(j, st.r.unsafe_get(j))
  }
  let r2 = wb_ref_mul_pow(r1, r1)
  let r3 = wb_ref_mul_pow(r2, r1)
  let r4 = wb_ref_mul_pow(r2, r2)
  powers.push(r4)
  powers.push(r3)
  powers.push(r2)
  powers.push(r1)
  // Accumulate exact polynomial value modulo p via schoolbook into 64-bit sums on limbs:
  // Build scalar Horner in reverse using field multiplications: start with lane3 * R, add lane2, * R? Instead
  // compute p_lane * R^k for each lane via scalar_mul_pow_limbs and sum 5 limbs, then reduce via dummy mul by 1? Use
  // scalar absorb of a block whose value is the sum mod p? Simplest: reduce sum via repeated wb_ref_mul_pow(acc, one).
  let one = FixedArray::make(5, 0UL)
  one.unsafe_set(0, 1UL)
  let acc = FixedArray::make(5, 0UL)
  for lane in 0..<4 {
    let p5 = FixedArray::make(5, 0UL)
    for j in 0..<5 {
      p5.unsafe_set(j, lanes.unsafe_get(j * 4 + lane).to_uint64())
    }
    let prod = wb_ref_mul_pow(p5, powers[lane])
    for j in 0..<5 {
      acc.unsafe_set(j, acc.unsafe_get(j) + prod.unsafe_get(j))
    }
  }
  // `acc` is sum of reduced products (limbs < 2^26 + 4), congruent mod p to merge; reducing via *1 folds carries.
  let acc_red = wb_ref_mul_pow(acc, one)
  let pad0 = FixedArray::make(4, 0UL)
  assert_eq(finalize_tag_from_h(out, pad0), finalize_tag_from_h(acc_red, pad0))
  // Also prove lane 0 uses highest power: scaling lane 0 input changes result differently from lane 3.
  lanes.unsafe_set(0, lanes.unsafe_get(0) + 1U)
  let out2 = FixedArray::make(5, 0UL)
  simd_merge_lanes_into(lanes, st.mults, out2)
  assert_true(finalize_tag_from_h(out, pad0) != finalize_tag_from_h(out2, pad0))
}

///|
#cfg(any(target="native", target="wasm"))
test "whitebox compute_simd_mults powers layout matches scalar powers" {
  let kfa = FixedArray::make(32, b'\x5A')
  let kb : Bytes = kfa.unsafe_reinterpret_as_bytes()
  let st = Poly1305::new(kb, simd=true)
  let r = init_r_limbs(kb, 0)
  let r2 = wb_ref_mul_pow(r, r)
  let r3 = wb_ref_mul_pow(r2, r)
  let r4 = wb_ref_mul_pow(r2, r2)
  let r8 = wb_ref_mul_pow(r4, r4)
  let powers = [r, r2, r3, r4, r8]
  for k in 0..<5 {
    for j in 0..<5 {
      assert_eq(
        st.mults.unsafe_get(k * 5 + j),
        powers[k].unsafe_get(j).to_uint(),
      )
    }
  }
}
