///|
/// Deterministic bytes with varied bit patterns for white-box kernel tests.
fn wb_bytes(length : Int32, seed : UInt64) -> Bytes {
  let mut s = seed ^ 0xA0761D6478BD642FUL
  Bytes::makei(length, i => {
    s = s ^ (s >> 12)
    s = s ^ (s << 25)
    s = s ^ (s >> 27)
    ((s * 2685821657736338717UL) >> 56).to_byte() ^
    (i.to_uint64() & 0xFFUL).to_byte()
  })
}

///|
/// Little-endian 32-bit word reader over `BytesView` for white-box spec checks.
fn wb_le32(v : BytesView, p : Int32) -> UInt32 {
  v[p].to_uint() |
  (v[p + 1].to_uint() << 8) |
  (v[p + 2].to_uint() << 16) |
  (v[p + 3].to_uint() << 24)
}

///|
/// Little-endian 64-bit word reader over `BytesView` for white-box spec checks.
fn wb_le64(v : BytesView, p : Int32) -> UInt64 {
  v[p].to_uint64() |
  (v[p + 1].to_uint64() << 8) |
  (v[p + 2].to_uint64() << 16) |
  (v[p + 3].to_uint64() << 24) |
  (v[p + 4].to_uint64() << 32) |
  (v[p + 5].to_uint64() << 40) |
  (v[p + 6].to_uint64() << 48) |
  (v[p + 7].to_uint64() << 56)
}

///|
/// Applies only step 2 XXH32 rounds to a starting accumulator array for `stripes` stripes.
fn wb_accum32(
  init : FixedArray[UInt32],
  data : BytesView,
  stripes : Int32,
) -> FixedArray[UInt32] {
  let p1 = 0x9E3779B1U
  let p2 = 0x85EBCA77U
  let out = FixedArray::make(4, 0U)
  for i in 0..<4 {
    out[i] = init[i]
  }
  for s in 0..<stripes {
    for lane in 0..<4 {
      let t = out[lane] + wb_le32(data, s * 16 + lane * 4) * p2
      out[lane] = ((t << 13) | (t >> 19)) * p1
    }
  }
  out
}

///|
/// Applies only step 2 XXH64 rounds to a starting accumulator array for `stripes` stripes.
fn wb_accum64(
  init : FixedArray[UInt64],
  data : BytesView,
  stripes : Int32,
) -> FixedArray[UInt64] {
  let p1 = 0x9E3779B185EBCA87UL
  let p2 = 0xC2B2AE3D27D4EB4FUL
  let out = FixedArray::make(4, 0UL)
  for i in 0..<4 {
    out[i] = init[i]
  }
  for s in 0..<stripes {
    for lane in 0..<4 {
      let t = out[lane] + wb_le64(data, s * 32 + lane * 8) * p2
      out[lane] = ((t << 31) | (t >> 33)) * p1
    }
  }
  out
}

///|
/// Independent byte-indexed XXH32 specification transcription for kernel parity.
fn wb_ref32(data : BytesView, seed : UInt32) -> UInt32 {
  let p1 = 0x9E3779B1U
  let p2 = 0x85EBCA77U
  let p3 = 0xC2B2AE3DU
  let p4 = 0x27D4EB2FU
  let p5 = 0x165667B1U
  let len = data.length()
  let mut pos = 0
  let mut h = if len >= 16 {
    let init = FixedArray::make(4, 0U)
    xxh32_init_accs(init, seed)
    let nstripes = len / 16
    let merged = wb_accum32(init, data, nstripes)
    pos = nstripes * 16
    let r0 = (merged[0] << 1) | (merged[0] >> 31)
    let r1 = (merged[1] << 7) | (merged[1] >> 25)
    let r2 = (merged[2] << 12) | (merged[2] >> 20)
    let r3 = (merged[3] << 18) | (merged[3] >> 14)
    r0 + r1 + r2 + r3
  } else {
    seed + p5
  }
  h = h + len.reinterpret_as_uint()
  while pos + 4 <= len {
    let t = h + wb_le32(data, pos) * p3
    h = ((t << 17) | (t >> 15)) * p4
    pos = pos + 4
  }
  while pos < len {
    let t = h + data[pos].to_uint() * p5
    h = ((t << 11) | (t >> 21)) * p1
    pos = pos + 1
  }
  let a1 = h ^ (h >> 15)
  let a2 = a1 * p2
  let a3 = a2 ^ (a2 >> 13)
  let a4 = a3 * p3
  a4 ^ (a4 >> 16)
}

///|
/// Independent byte-indexed XXH64 specification transcription for kernel parity.
fn wb_ref64(data : BytesView, seed : UInt64) -> UInt64 {
  let p1 = 0x9E3779B185EBCA87UL
  let p2 = 0xC2B2AE3D27D4EB4FUL
  let p3 = 0x165667B19E3779F9UL
  let p4 = 0x85EBCA77C2B2AE63UL
  let p5 = 0x27D4EB2F165667C5UL
  let len = data.length()
  let mut pos = 0
  let mut h = if len >= 32 {
    let init = FixedArray::make(4, 0UL)
    xxh64_init_accs(init, seed)
    let nstripes = len / 32
    let merged = wb_accum64(init, data, nstripes)
    pos = nstripes * 32
    let a0 = merged[0]
    let a1 = merged[1]
    let a2 = merged[2]
    let a3 = merged[3]
    let r0 = (a0 << 1) | (a0 >> 63)
    let r1 = (a1 << 7) | (a1 >> 57)
    let r2 = (a2 << 12) | (a2 >> 52)
    let r3 = (a3 << 18) | (a3 >> 46)
    let mut acc = r0 + r1 + r2 + r3
    for v in [a0, a1, a2, a3] {
      let t = v * p2
      let rv = ((t << 31) | (t >> 33)) * p1
      acc = (acc ^ rv) * p1 + p4
    }
    acc
  } else {
    seed + p5
  }
  h = h + len.to_uint64()
  while pos + 8 <= len {
    let t = wb_le64(data, pos) * p2
    let k1 = ((t << 31) | (t >> 33)) * p1
    h = h ^ k1
    h = ((h << 27) | (h >> 37)) * p1 + p4
    pos = pos + 8
  }
  if pos + 4 <= len {
    h = h ^ (wb_le32(data, pos).to_uint64() * p1)
    h = ((h << 23) | (h >> 41)) * p2 + p3
    pos = pos + 4
  }
  while pos < len {
    h = h ^ (data[pos].to_uint64() * p5)
    h = ((h << 11) | (h >> 53)) * p1
    pos = pos + 1
  }
  let a1 = h ^ (h >> 33)
  let a2 = a1 * p2
  let a3 = a2 ^ (a2 >> 29)
  let a4 = a3 * p3
  a4 ^ (a4 >> 32)
}

///|
test "scalar primitives match formulas and bit rotations" {
  for x in [0U, 1U, 0x80000000U, 0xFFFFFFFFU, 0x12345678U] {
    assert_eq(rotl32(x, 13), (x << 13) | (x >> 19))
    assert_eq(
      rotl64(x.to_uint64(), 31),
      (x.to_uint64() << 31) | (x.to_uint64() >> 33),
    )
    let y = x.to_uint64() * 0x9E3779B185EBCA87UL
    assert_eq(rotl64(y, 31), (y << 31) | (y >> 33))
    let h32_1 = x ^ (x >> 15)
    let h32_2 = h32_1 * 0x85EBCA77U
    let h32_3 = h32_2 ^ (h32_2 >> 13)
    let h32_4 = h32_3 * 0xC2B2AE3DU
    assert_eq(xxh32_avalanche(x), h32_4 ^ (h32_4 >> 16))
    let h64_1 = y ^ (y >> 33)
    let h64_2 = h64_1 * 0xC2B2AE3D27D4EB4FUL
    let h64_3 = h64_2 ^ (h64_2 >> 29)
    let h64_4 = h64_3 * 0x165667B19E3779F9UL
    assert_eq(xxh64_avalanche(y), h64_4 ^ (h64_4 >> 32))
  }
  assert_eq(
    xxh32_merge_accs(1U, 2U, 3U, 4U),
    (1U << 1) + (2U << 7) + (3U << 12) + (4U << 18),
  )
  let init32 = FixedArray::make(4, 0U)
  xxh32_init_accs(init32, 0xFFFFFFFFU)
  assert_eq(init32[0], 0xFFFFFFFFU + 0x9E3779B1U + 0x85EBCA77U)
  assert_eq(init32[1], 0xFFFFFFFFU + 0x85EBCA77U)
  assert_eq(init32[2], 0xFFFFFFFFU)
  assert_eq(init32[3], 0xFFFFFFFFU - 0x9E3779B1U)
  let init64 = FixedArray::make(4, 0UL)
  xxh64_init_accs(init64, 0xFFFFFFFFFFFFFFFFUL)
  assert_eq(
    init64[0],
    0xFFFFFFFFFFFFFFFFUL + 0x9E3779B185EBCA87UL + 0xC2B2AE3D27D4EB4FUL,
  )
  assert_eq(init64[1], 0xFFFFFFFFFFFFFFFFUL + 0xC2B2AE3D27D4EB4FUL)
  assert_eq(init64[2], 0xFFFFFFFFFFFFFFFFUL)
  assert_eq(init64[3], 0xFFFFFFFFFFFFFFFFUL - 0x9E3779B185EBCA87UL)
  for lane in [0U, 1U, 0xDEADBEEFU, 0xFFFFFFFFU] {
    let acc = 0x13579BDFU
    let t = acc + lane * 0x85EBCA77U
    assert_eq(xxh32_round(acc, lane), ((t << 13) | (t >> 19)) * 0x9E3779B1U)
    let acc64 = 0xFEDCBA9876543210UL
    let t64 = acc64 + lane.to_uint64() * 0xC2B2AE3D27D4EB4FUL
    assert_eq(
      xxh64_round(acc64, lane.to_uint64()),
      ((t64 << 31) | (t64 >> 33)) * 0x9E3779B185EBCA87UL,
    )
    assert_eq(
      xxh64_merge_round(acc64, lane.to_uint64()),
      (acc64 ^ xxh64_round(0UL, lane.to_uint64())) * 0x9E3779B185EBCA87UL +
      0x85EBCA77C2B2AE63UL,
    )
  }
}

///|
test "scalar stripe kernels leave exact tails and respect absolute start offsets" {
  let raw = wb_bytes(4096 + 64, 99UL)
  let lengths = Array::makei(100, i => i) + [255, 256, 257, 1024, 1025]
  for start in [0, 1, 3, 7, 15, 31] {
    for len in lengths {
      let acc32 = FixedArray::make(4, 0U)
      xxh32_init_accs(acc32, 0x9E3779B1U)
      let expected32 = wb_accum32(acc32, raw[start:].to_owned()[:], len / 16)
      let consumed32 = xxh32_stripes_scalar(raw, start, len, acc32)
      assert_eq(consumed32, len / 16 * 16)
      for i in 0..<4 {
        assert_eq(acc32[i], expected32[i])
      }

      let acc64 = FixedArray::make(4, 0UL)
      xxh64_init_accs(acc64, 0x9E3779B185EBCA87UL)
      let expected64 = wb_accum64(acc64, raw[start:].to_owned()[:], len / 32)
      let consumed64 = xxh64_stripes_scalar(raw, start, len, acc64)
      assert_eq(consumed64, len / 32 * 32)
      for i in 0..<4 {
        assert_eq(acc64[i], expected64[i])
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "vector stripe kernels match scalar and spec accumulation directly" {
  let raw = wb_bytes(8192 + 64, 0xFEEDUL)
  let lengths = Array::makei(130, i => i) +
    [255, 256, 257, 511, 512, 513, 1023, 1024, 1025, 4095, 4096]
  let custom_init32 : Array[FixedArray[UInt32]] = [
    [0U, 0U, 0U, 0U],
    [0xFFFFFFFFU, 0x80000000U, 0x7FFFFFFFU, 0x85EBCA77U],
    [1U, 2U, 3U, 4U],
  ]
  let custom_init64 : Array[FixedArray[UInt64]] = [
    [0UL, 0UL, 0UL, 0UL],
    [
      0xFFFFFFFFFFFFFFFFUL, 0x8000000000000000UL, 0x7FFFFFFFFFFFFFFFUL, 0xC2B2AE3D27D4EB4FUL,
    ],
    [1UL, 2UL, 3UL, 4UL],
  ]
  for start in [0, 1, 2, 3, 7, 13, 15] {
    for len in lengths {
      let view = raw[start:start + len]
      for base in custom_init32 {
        let a_scalar = FixedArray::make(4, 0U)
        let a_simd = FixedArray::make(4, 0U)
        for i in 0..<4 {
          a_scalar[i] = base[i]
          a_simd[i] = base[i]
        }
        let expected = wb_accum32(base, view, len / 16)
        let c_scalar = xxh32_stripes_scalar(raw, start, len, a_scalar)
        let c_simd = xxh32_stripes_simd(raw, start, len, a_simd)
        assert_eq(c_simd, c_scalar)
        assert_eq(c_simd, len / 16 * 16)
        for i in 0..<4 {
          assert_eq(a_simd[i], a_scalar[i])
          assert_eq(a_simd[i], expected[i])
        }
      }
      for base in custom_init64 {
        let a_scalar = FixedArray::make(4, 0UL)
        let a_simd = FixedArray::make(4, 0UL)
        for i in 0..<4 {
          a_scalar[i] = base[i]
          a_simd[i] = base[i]
        }
        let expected = wb_accum64(base, view, len / 32)
        let c_scalar = xxh64_stripes_scalar(raw, start, len, a_scalar)
        let c_simd = xxh64_stripes_simd(raw, start, len, a_simd)
        assert_eq(c_simd, c_scalar)
        assert_eq(c_simd, len / 32 * 32)
        for i in 0..<4 {
          assert_eq(a_simd[i], a_scalar[i])
          assert_eq(a_simd[i], expected[i])
        }
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "one-shot vector kernels match spec reference at all lengths and alignments" {
  let raw = wb_bytes(5000, 0x55AAUL)
  let lengths = Array::makei(105, i => i) +
    [127, 128, 129, 255, 256, 257, 1023, 1024, 1025]
  for offset in [0, 1, 3, 7, 15] {
    for len in lengths {
      let view = raw[offset:offset + len]
      for seed in [0U, 1U, 0x9E3779B1U, 0xFFFFFFFFU] {
        let expected = wb_ref32(view, seed)
        assert_eq(xxh32_vector(view, seed), expected)
        assert_eq(xxh32_scalar(view, seed), expected)
      }
      for seed in [0UL, 1UL, 0x9E3779B185EBCA87UL, 0xFFFFFFFFFFFFFFFFUL] {
        let expected = wb_ref64(view, seed)
        assert_eq(xxh64_vector(view, seed), expected)
        assert_eq(xxh64_scalar(view, seed), expected)
      }
    }
  }
}

///|
test "finalize kernels cover every tail residue and length mask behavior" {
  let raw = wb_bytes(256, 0x31415UL)
  for start in [0, 1, 5, 17] {
    for tail_len in 0..<64 {
      // XXH32 finalize uses len & 15; compute reference via spec tail on exact slice.
      let n32 = tail_len & 15
      let n64 = tail_len & 31
      // Build expected by calling scalar one-shot with matching accumulator length state:
      // use official-independent formula for finalize directly.
      let p1 = 0x9E3779B1U
      let p3 = 0xC2B2AE3DU
      let p4 = 0x27D4EB2FU
      let p5 = 0x165667B1U
      let view = raw[start:start + (tail_len & 31) + 16]
      let mut h32 = 0x10203040U
      let mut p = 0
      while p + 4 <= n32 {
        let t = h32 + wb_le32(view, p) * p3
        h32 = ((t << 17) | (t >> 15)) * p4
        p = p + 4
      }
      while p < n32 {
        let t = h32 + view[p].to_uint() * p5
        h32 = ((t << 11) | (t >> 21)) * p1
        p = p + 1
      }
      let e1 = h32 ^ (h32 >> 15)
      let e2 = e1 * 0x85EBCA77U
      let e3 = e2 ^ (e2 >> 13)
      let e4 = e3 * 0xC2B2AE3DU
      let expected32 = e4 ^ (e4 >> 16)
      assert_eq(xxh32_finalize(0x10203040U, raw, start, tail_len), expected32)

      let q1 = 0x9E3779B185EBCA87UL
      let q2 = 0xC2B2AE3D27D4EB4FUL
      let q3 = 0x165667B19E3779F9UL
      let q4 = 0x85EBCA77C2B2AE63UL
      let q5 = 0x27D4EB2F165667C5UL
      let view64 = raw[start:start + (tail_len & 31) + 16]
      let mut h64 = 0x0102030405060708UL
      let mut q = 0
      while q + 8 <= n64 {
        let t = wb_le64(view64, q) * q2
        let k1 = ((t << 31) | (t >> 33)) * q1
        h64 = h64 ^ k1
        h64 = ((h64 << 27) | (h64 >> 37)) * q1 + q4
        q = q + 8
      }
      if q + 4 <= n64 {
        h64 = h64 ^ (wb_le32(view64, q).to_uint64() * q1)
        h64 = ((h64 << 23) | (h64 >> 41)) * q2 + q3
        q = q + 4
      }
      while q < n64 {
        h64 = h64 ^ (view64[q].to_uint64() * q5)
        h64 = ((h64 << 11) | (h64 >> 53)) * q1
        q = q + 1
      }
      let b1 = h64 ^ (h64 >> 33)
      let b2 = b1 * q2
      let b3 = b2 ^ (b2 >> 29)
      let b4 = b3 * q3
      let expected64 = b4 ^ (b4 >> 32)
      assert_eq(
        xxh64_finalize(0x0102030405060708UL, raw, start, tail_len),
        expected64,
      )
    }
  }
}

///|
test "internal dispatch helpers honor simd flag and length thresholds" {
  let raw = wb_bytes(4096 + 32, 0x77UL)
  for len in [0, 1, 15, 16, 17, 31, 32, 33, 64, 65, 127, 128, 1024] {
    let view = raw[3:3 + len]
    for seed in [0U, 0x9E3779B1U, 0xFFFFFFFFU] {
      let expected = wb_ref32(view, seed)
      assert_eq(xxh32_dispatch(view, seed, false), expected)
      assert_eq(xxh32_dispatch(view, seed, true), expected)
    }
    for seed in [0UL, 0x9E3779B185EBCA87UL, 0xFFFFFFFFFFFFFFFFUL] {
      let expected = wb_ref64(view, seed)
      assert_eq(xxh64_dispatch(view, seed, false), expected)
      assert_eq(xxh64_dispatch(view, seed, true), expected)
    }
    for simd in [false, true] {
      let a32 = FixedArray::make(4, 0U)
      xxh32_init_accs(a32, 123U)
      let init32_copy = a32.copy()
      let c32 = xxh32_consume_dispatch(raw, 5, len, simd, a32)
      assert_eq(c32, len / 16 * 16)
      let exp32 = wb_accum32(init32_copy, raw[5:5 + len], c32 / 16)
      for i in 0..<4 {
        assert_eq(a32[i], exp32[i])
      }

      let a64 = FixedArray::make(4, 0UL)
      xxh64_init_accs(a64, 456UL)
      let init64_copy = a64.copy()
      let c64 = xxh64_consume_dispatch(raw, 3, len, simd, a64)
      assert_eq(c64, len / 32 * 32)
      let exp64 = wb_accum64(init64_copy, raw[3:3 + len], c64 / 32)
      for i in 0..<4 {
        assert_eq(a64[i], exp64[i])
      }
    }
  }
}

///|
test "streaming internal buffer invariants hold across chunk patterns" {
  let data = wb_bytes(1000, 0xBEEFUL)
  for simd in [false, true] {
    let h32 = Xxh32::new(seed=0x1234U, simd~)
    let h64 = Xxh64::new(seed=0x12345678UL, simd~)
    assert_eq(h32.total_len, 0UL)
    assert_eq(h32.memsize, 0)
    assert_eq(h64.total_len, 0UL)
    assert_eq(h64.memsize, 0)
    for
      pos_step in [
        (0, 7),
        (7, 9),
        (16, 1),
        (17, 31),
        (48, 32),
        (80, 64),
        (144, 129),
      ] {
      let (start, count) = pos_step
      h32.update(data[start:start + count])
      h64.update(data[start:start + count])
      assert_true(h32.memsize >= 0 && h32.memsize < 16)
      assert_eq(h32.total_len % 16UL, h32.memsize.to_uint64())
      assert_eq(h32.total_len, (start + count).to_uint64())
      assert_true(h64.memsize >= 0 && h64.memsize < 32)
      assert_eq(h64.total_len % 32UL, h64.memsize.to_uint64())
      assert_eq(h64.total_len, (start + count).to_uint64())
      // Buffered bytes match the most recent memsize bytes of the stream prefix.
      let total = (start + count).to_uint64().to_int()
      for i in 0..<h32.memsize {
        assert_eq(h32.mem[i], data[total - h32.memsize + i])
      }
      for i in 0..<h64.memsize {
        assert_eq(h64.mem[i], data[total - h64.memsize + i])
      }
      let c32 = h32.copy()
      assert_eq(c32.memsize, h32.memsize)
      assert_eq(c32.total_len, h32.total_len)
      for i in 0..<16 {
        assert_eq(c32.mem[i], h32.mem[i])
      }
      let c64 = h64.copy()
      assert_eq(c64.memsize, h64.memsize)
      assert_eq(c64.total_len, h64.total_len)
      for i in 0..<32 {
        assert_eq(c64.mem[i], h64.mem[i])
      }
      // Resetting the copy must not touch original fields or buffer contents.
      c32.reset()
      c64.reset()
      assert_eq(c32.memsize, 0)
      assert_eq(c64.memsize, 0)
      assert_eq(h32.total_len, (start + count).to_uint64())
      assert_eq(h64.total_len, (start + count).to_uint64())
    }
  }
}
