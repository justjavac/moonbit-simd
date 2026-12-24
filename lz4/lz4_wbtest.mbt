///|
/// Deterministic xorshift32 step for whitebox kernel tests.
fn wb_next_u32(s : UInt32) -> UInt32 {
  let mut x = s
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  x
}

///|
/// Builds a `Bytes` value of length `n` from a deterministic xorshift32 stream.
fn wb_random_bytes(n : Int32, seed : UInt32) -> Bytes {
  let mut s = seed
  Bytes::makei(n, _ => {
    s = wb_next_u32(s)
    (s & 0xFFU).to_byte()
  })
}

///|
/// Independent byte-by-byte common-prefix count in `src[a..]` vs `src[b..]`
/// stopping at `limit`.
fn wb_ref_count(src : BytesView, a : Int32, b : Int32, limit : Int32) -> Int32 {
  let mut n = 0
  while a + n < limit && src[a + n] == src[b + n] {
    n += 1
  }
  n
}

///|
/// Returns a full copy of `seed` after applying an overlap-correct byte-by-byte
/// match copy of `len` bytes at `dst_off` from `dst_off - offset`.
fn wb_copy_match_ref(
  seed : FixedArray[Byte],
  dst_off : Int32,
  offset : Int32,
  len : Int32,
) -> FixedArray[Byte] {
  let out = seed.copy()
  for i in 0..<len {
    out[dst_off + i] = out[dst_off - offset + i]
  }
  out
}

///|
test "hash4_at stays within table buckets and matches multiplier formula" {
  let data = wb_random_bytes(300, 0x12345678U)
  for hash_log in 8..<=13 {
    let shift = 32 - hash_log
    let bound = 1 << hash_log
    for pos in 0..<=280 {
      let h = hash4_at(data[:], pos, shift)
      assert_true(h >= 0 && h < bound)
      let manual = ((data.unsafe_read_uint32_le(pos) * 2654435761U) >> shift).reinterpret_as_int()
      assert_eq(h, manual)
    }
  }
  assert_eq(hash_table_log(0), 8)
  assert_eq(hash_table_log(13), 8)
  assert_eq(hash_table_log(128), 8)
  assert_eq(hash_table_log(129), 9)
  assert_eq(hash_table_log(65546), 13)
  assert_eq(hash_table_log(65547), HASH_LOG_LARGE)
  assert_eq(hash_table_log(1000000), 12)
}

///|
test "count_match_scalar matches byte reference at boundaries" {
  let data = wb_random_bytes(512, 0x9E3779B9U)
  let mut s = 0xDEADBEEFU
  for len in 0..<=96 {
    for a in 0..<32 {
      let b = (a + 1) % 33
      let limit = a + len
      assert_eq(
        count_match_scalar(data[:], a, b, limit),
        wb_ref_count(data[:], a, b, limit),
      )
    }
    for _ in 0..<64 {
      s = wb_next_u32(s)
      let n = (s % 64U).reinterpret_as_int()
      let a = ((s >> 8) & 0x3FU).reinterpret_as_int() + 65
      let back = ((s >> 16) & 0x3FU).reinterpret_as_int() % a + 1
      let b = a - back
      let limit = a + n
      assert_eq(
        count_match_scalar(data[:], a, b, limit),
        wb_ref_count(data[:], a, b, limit),
      )
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "count_match_simd equals scalar and byte reference across alignments" {
  let data = wb_random_bytes(1024, 0xA5A5A5A5U)
  for len in 0..<=80 {
    for shift in 0..<16 {
      let a = 32 + shift
      for delta in 1..<=20 {
        let b = a - delta
        let limit = a + len
        let simd_got = count_match_simd(data[:], a, b, limit)
        assert_eq(simd_got, count_match_scalar(data[:], a, b, limit))
        assert_eq(simd_got, wb_ref_count(data[:], a, b, limit))
      }
    }
  }
  let same = Bytes::make(600, b'\x7F')
  for len in 0..<=128 {
    assert_eq(count_match_simd(same[:], 33, 17, 33 + len), len)
    assert_eq(count_match_scalar(same[:], 33, 17, 33 + len), len)
  }
}

///|
test "copy_match kernels write exact overlap-safe lengths" {
  for offset in 1..<=40 {
    for len in 0..<=100 {
      for dst_off in [40, 41, 47, 63] {
        let total = dst_off + len + 24
        let seed : FixedArray[Byte] = FixedArray::make(total, b'\xEE')
        for i in 0..<dst_off {
          seed[i] = ((i * 37 + offset * 11 + len) & 0xFF).to_byte()
        }
        let expected = wb_copy_match_ref(seed, dst_off, offset, len)
        let scalar_out = seed.copy()
        copy_match_scalar(scalar_out, dst_off, offset, len)
        assert_eq(scalar_out, expected)
        for simd in [false, true] {
          let via_dispatch = seed.copy()
          copy_match_dispatch(via_dispatch, dst_off, offset, len, simd)
          assert_eq(via_dispatch, expected)
        }
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "copy_match_simd and copy_literals_simd write exact bounded lengths" {
  for offset in 1..<=40 {
    for len in 0..<=120 {
      let dst_off = 53
      let total = dst_off + len + 48
      let seed : FixedArray[Byte] = FixedArray::make(total, b'\xEE')
      for i in 0..<dst_off {
        seed[i] = ((i * 53 + offset * 29 + len * 7) & 0xFF).to_byte()
      }
      let expected = wb_copy_match_ref(seed, dst_off, offset, len)
      let actual = seed.copy()
      copy_match_simd(actual, dst_off, offset, len)
      assert_eq(actual, expected)
    }
  }
  let src = wb_random_bytes(400, 0x5555AAAAU)
  for len in 0..<=80 {
    for src_off in [0, 1, 7, 15] {
      for dst_off in [0, 3, 19] {
        let a : FixedArray[Byte] = FixedArray::make(dst_off + len + 16, b'\xAA')
        let b = a.copy()
        copy_literals_simd(src[:], src_off, a, dst_off, len)
        copy_literals_scalar(src[:], src_off, b, dst_off, len)
        assert_eq(a, b)
      }
    }
  }
}

///|
test "internal block entry points produce identical simd and scalar results" {
  let mut s = 0x31415926U
  for round in 0..<200 {
    s = wb_next_u32(s)
    let n = if round % 10 == 0 {
      65536 + (s % 128U).reinterpret_as_int()
    } else {
      (s % 512U).reinterpret_as_int()
    }
    let period = (s % 53U).reinterpret_as_int() + 1
    let mode = round % 4
    let src = Bytes::makei(n, i => {
      match mode {
        0 => b'\x00'
        1 => (i % period * 7).to_byte()
        2 => ((i / 11 + i % 13) & 0x7F).to_byte()
        _ => {
          s = wb_next_u32(s)
          (s & 0xFFU).to_byte()
        }
      }
    })
    let acc = if round % 3 == 0 { 1 } else if round % 3 == 1 { 3 } else { 17 }
    let c_scalar = compress_block_internal(src[:], acc, false)
    let c_simd = compress_block_internal(src[:], acc, true)
    assert_eq(c_scalar, c_simd)
    assert_true(c_scalar.length() <= compress_bound(n))
    for simd in [false, true] {
      let decoded = try! decompress_block_internal(c_scalar[:], n, n, simd)
      assert_eq(decoded, src)
      let decoded_bound = try! decompress_block_internal(
        c_scalar[:],
        n + 64,
        -1,
        simd,
      )
      assert_eq(decoded_bound, src)
    }
  }
}
