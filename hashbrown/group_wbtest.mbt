///|
/// Small deterministic xorshift32 generator for white-box test inputs.
struct WbRng {
  mut state : UInt32
}

///|
/// Creates a generator with a fixed non-zero seed.
fn wb_rng(seed : UInt32) -> WbRng {
  { state: if seed == 0U { 0x9E3779B9U } else { seed }, }
}

///|
/// Advances and returns the next pseudo-random `UInt32`.
fn WbRng::next_u32(self : WbRng) -> UInt32 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  x
}

///|
/// Returns a pseudo-random byte `0..255` converted from `UInt32`.
#cfg(any(target="native", target="wasm"))
fn WbRng::next_byte(self : WbRng) -> Byte {
  (self.next_u32() & 0xFFU).to_byte()
}

///|
test "tag constants and tag predicates match bit rules for all 256 byte values" {
  assert_eq(GROUP_WIDTH, 16)
  assert_eq(GROUP_MASK, 0xFFFF)
  assert_eq(TAG_EMPTY, 0xFF)
  assert_eq(TAG_DELETED, 0x80)
  assert_eq(TAG_FULL_MASK, 0x7F)
  for v in 0..<256 {
    let b = v.to_byte()
    let high_bit_clear = v < 128
    assert_eq(tag_is_full(b), high_bit_clear)
    assert_eq(tag_is_special(b), !high_bit_clear)
    assert_eq(tag_is_empty(b), v == 255)
    assert_eq(tag_is_full(b), !tag_is_special(b))
  }
}

///|
test "bitmask helpers match independent lane scans across all 65536 masks" {
  for mask in 0..<65536 {
    let mut first = -1
    let mut count = 0
    for lane in 0..<16 {
      if (mask & (1 << lane)) != 0 {
        count += 1
        if first < 0 {
          first = lane
        }
      }
    }
    if mask != 0 {
      assert_eq(bitmask_lowest_set_bit(mask), first)
      let removed = bitmask_remove_lowest(mask)
      assert_eq(removed, mask ^ (1 << first))
      assert_true(removed != mask)
      let mut removed_count = 0
      for lane in 0..<16 {
        if (removed & (1 << lane)) != 0 {
          removed_count += 1
        }
      }
      assert_eq(removed_count, count - 1)
      assert_eq(bitmask_remove_lowest(0), 0)
    } else {
      assert_eq(first, -1)
      assert_eq(bitmask_remove_lowest(mask), 0)
    }
  }
}

///|
test "hash_key mix, h2 tag extraction, and h1 home match documented formulas" {
  let ints : Array[Int32] = [0, 1, -1, 7, 42, -1000000, 2147483647, -2147483648]
  for k in ints {
    let x = k.hash().reinterpret_as_uint()
    assert_eq(hash_key(k), (x * 0x9E3779B1U) ^ (x >> 16))
  }
  let strings = ["", "a", "hashbrown", "key_123", "héllo 🦀"]
  for s in strings {
    let x = s.hash().reinterpret_as_uint()
    assert_eq(hash_key(s), (x * 0x9E3779B1U) ^ (x >> 16))
  }
  let boundary_u32 : Array[UInt32] = [
    0U, 1U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFFU, 0xFFFFFF80U, 0xFFFFFF00U,
  ]
  for h in boundary_u32 {
    let tag = tag_of_hash(h)
    assert_eq(tag, ((h >> 25) & 0x7FU).to_byte())
    assert_true(tag_is_full(tag))
  }
  let rng = wb_rng(0x12345678U)
  for _ in 0..<10000 {
    let h = rng.next_u32()
    let tag = tag_of_hash(h)
    assert_eq(tag, ((h >> 25) & 0x7FU).to_byte())
    assert_true(tag_is_full(tag))
    for buckets in [16, 32, 64, 128, 1024, 65536] {
      let home = home_of_hash(h, buckets - 1)
      assert_eq(home, h.reinterpret_as_int() & (buckets - 1))
      assert_true(home >= 0 && home < buckets)
    }
  }
}

///|
test "capacity_to_buckets and bucket_mask_to_capacity follow upstream 7/8 load" {
  assert_eq(capacity_to_buckets(0), 16)
  assert_eq(capacity_to_buckets(1), 16)
  assert_eq(capacity_to_buckets(14), 16)
  assert_eq(capacity_to_buckets(15), 32)
  assert_eq(capacity_to_buckets(28), 32)
  assert_eq(capacity_to_buckets(29), 64)
  assert_eq(capacity_to_buckets(56), 64)
  assert_eq(capacity_to_buckets(57), 128)
  for cap in -20..<5000 {
    let b = capacity_to_buckets(cap)
    assert_true(b >= 16)
    assert_eq(b & (b - 1), 0)
    let limit = bucket_mask_to_capacity(b)
    assert_eq(limit, b / 8 * 7)
    if cap <= 14 {
      assert_eq(b, 16)
      assert_eq(limit, 14)
    } else {
      assert_true(limit >= cap)
      assert_true(bucket_mask_to_capacity(b / 2) < cap)
    }
  }
  for cap in [10000, 100000, 1000000, 100000000, 500000000, 939524096] {
    let b = capacity_to_buckets(cap)
    assert_true(b > 0 && (b & (b - 1)) == 0)
    assert_true(bucket_mask_to_capacity(b) >= cap)
    assert_true(bucket_mask_to_capacity(b / 2) < cap)
  }
  for cap in [-50, 0, 1, 14, 15, 28, 29, 100, 500] {
    for simd in [false, true] {
      let m : HashMap[Int32, Int32] = HashMap::new(capacity=cap, simd~)
      let expected_b = capacity_to_buckets(if cap < 0 { 0 } else { cap })
      assert_eq(m.buckets, expected_b)
      assert_eq(m.bucket_mask, expected_b - 1)
      assert_eq(m.growth_limit, expected_b / 8 * 7)
      assert_eq(m.size, 0)
      assert_eq(m.tombstones, 0)
      assert_eq(m.growth_left(), m.growth_limit)
      assert_eq(m.ctrl.length(), expected_b + 16)
      assert_eq(m.slots.length(), expected_b)
      assert_eq(m.simd, simd)
      for i in 0..<(expected_b + 16) {
        assert_eq(m.ctrl[i], TAG_EMPTY)
      }
      for i in 0..<expected_b {
        assert_true(m.slots[i] is None)
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "SIMD group matchers equal scalar helpers and independent bit scans" {
  let boundary : Array[Byte] = [0x00, 0x7F, 0x80, 0xFF]
  for off in 0..<16 {
    let buf = FixedArray::make(48, b'\x00')
    // Uniform boundary-tag groups.
    for b in boundary {
      for j in 0..<48 {
        buf[j] = b
      }
      let group = @simd.v128_load(buf, off)
      let empty_simd = group_match_empty_simd(group)
      let avail_simd = group_match_empty_or_deleted_simd(group)
      assert_eq(group_match_byte_simd(group, b), 0xFFFF)
      assert_eq(empty_simd, group_match_empty_scalar(buf, off))
      assert_eq(avail_simd, group_match_empty_or_deleted_scalar(buf, off))
      if b == 0xFF {
        assert_eq(empty_simd, 0xFFFF)
        assert_eq(avail_simd, 0xFFFF)
      } else if b == 0x80 {
        assert_eq(empty_simd, 0)
        assert_eq(avail_simd, 0xFFFF)
      } else {
        assert_eq(empty_simd, 0)
        assert_eq(avail_simd, 0)
        assert_eq(avail_simd ^ GROUP_MASK, 0xFFFF)
      }
    }
    // Single boundary lane set among alternating full tags `0x7F` and `0x00`.
    for lane in 0..<16 {
      for j in 0..<16 {
        buf[off + j] = 0x33
      }
      for b in boundary {
        buf[off + lane] = b
        let group = @simd.v128_load(buf, off)
        let expected_bit = 1 << lane
        assert_eq(group_match_byte_simd(group, b), expected_bit)
        assert_eq(group_match_byte_scalar(buf, off, b), expected_bit)
        let expected_empty = if b == 0xFF { expected_bit } else { 0 }
        assert_eq(group_match_empty_simd(group), expected_empty)
        assert_eq(group_match_empty_scalar(buf, off), expected_empty)
        let expected_avail = if b.to_uint() >= 0x80U { expected_bit } else { 0 }
        assert_eq(group_match_empty_or_deleted_simd(group), expected_avail)
        assert_eq(group_match_empty_or_deleted_scalar(buf, off), expected_avail)
      }
    }
  }
  // Exhaustive searched-tag byte space and random byte backgrounds at unaligned offsets.
  let rng = wb_rng(0xCAFEBABEU)
  for round in 0..<600 {
    let buf = FixedArray::make(48, b'\x00')
    for j in 0..<48 {
      buf[j] = rng.next_byte()
    }
    for off in 0..<16 {
      let group = @simd.v128_load(buf, off)
      let mut expected_empty = 0
      let mut expected_avail = 0
      for lane in 0..<16 {
        let v = buf[off + lane].to_uint()
        if v == 255U {
          expected_empty = expected_empty | (1 << lane)
        }
        if (v & 0x80U) != 0U {
          expected_avail = expected_avail | (1 << lane)
        }
      }
      assert_eq(group_match_empty_simd(group), expected_empty)
      assert_eq(group_match_empty_or_deleted_simd(group), expected_avail)
      if round < 16 {
        for tag_int in 0..<256 {
          let tag = tag_int.to_byte()
          let mut expected_byte = 0
          for lane in 0..<16 {
            if buf[off + lane] == tag {
              expected_byte = expected_byte | (1 << lane)
            }
          }
          assert_eq(group_match_byte_simd(group, tag), expected_byte)
          assert_eq(group_match_byte_scalar(buf, off, tag), expected_byte)
        }
      } else {
        for tag in boundary {
          let mut expected_byte = 0
          for lane in 0..<16 {
            if buf[off + lane] == tag {
              expected_byte = expected_byte | (1 << lane)
            }
          }
          assert_eq(group_match_byte_simd(group, tag), expected_byte)
          assert_eq(group_match_byte_scalar(buf, off, tag), expected_byte)
        }
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "mirrored tail makes SIMD group loads see exact wrapped logical buckets" {
  for buckets in [16, 32, 64, 256] {
    let mut cap = 0
    while capacity_to_buckets(cap) != buckets {
      cap += 1
    }
    for simd in [false, true] {
      let m = HashMap::new(capacity=cap, simd~)
      assert_eq(m.buckets, buckets)
      let rng = wb_rng(buckets.reinterpret_as_uint() * 77U + 3U)
      let fill_count = buckets / 8 * 7 - 2
      for k in 0..<fill_count {
        m.set(k * 13 + 5, k)
      }
      for _ in 0..<30 {
        m.remove(rng.next_u32().reinterpret_as_int() % 1000)
      }
      assert_eq(m.ctrl.length(), buckets + 16)
      for i in 0..<16 {
        assert_eq(m.ctrl[buckets + i], m.ctrl[i])
      }
      for pos in 0..<buckets {
        let group = @simd.v128_load(m.ctrl, pos)
        let mut expected_byte = 0
        let mut expected_empty = 0
        let mut expected_avail = 0
        for lane in 0..<16 {
          let logical_index = (pos + lane) & m.bucket_mask
          let v = m.ctrl[logical_index].to_uint()
          assert_eq(m.ctrl[pos + lane], m.ctrl[logical_index])
          if v == 0x5AU {
            expected_byte = expected_byte | (1 << lane)
          }
          if v == 0xFFU {
            expected_empty = expected_empty | (1 << lane)
          }
          if (v & 0x80U) != 0U {
            expected_avail = expected_avail | (1 << lane)
          }
        }
        assert_eq(group_match_byte_simd(group, 0x5A), expected_byte)
        assert_eq(group_match_empty_simd(group), expected_empty)
        assert_eq(group_match_empty_or_deleted_simd(group), expected_avail)
        assert_eq(
          group_match_empty_or_deleted_simd(group),
          group_match_empty_or_deleted_scalar(m.ctrl, pos),
        )
      }
    }
  }
}
