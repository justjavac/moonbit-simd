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
/// Independent byte-by-byte common-prefix count in `src[a..]` vs `src[b..]` stopping at `limit`.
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
test "count_match_scalar matches byte oracle across offsets lengths and alignments" {
  let data = wb_random_bytes(2048, 0x1234ABCDU)
  // Inject controlled mismatches at exact byte positions inside periodic regions.
  for len in 0..<=200 {
    for delta in [1, 2, 3, 4, 7, 8, 15, 16, 17, 31, 64] {
      for shift in [0, 1, 3, 7, 15] {
        let b = 64 + shift
        let a = b + delta
        let limit = a + len
        assert_eq(
          count_match_scalar(data[:], a, b, limit),
          wb_ref_count(data[:], a, b, limit),
        )
      }
    }
  }
  // Periodic runs that match for exact prefix `k` then differ at `k`.
  for period in [1, 2, 3, 5, 7, 16, 31, 32] {
    let pat = wb_random_bytes(period, period.reinterpret_as_uint() + 99U)
    for mlen in [0, 1, 2, 3, 4, 7, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127] {
      let arr = FixedArray::make(256, b'\x00')
      for i in 0..<256 {
        arr[i] = pat[i % period]
      }
      let a = 48
      let b = a - period
      arr[a + mlen] = (arr[a + mlen].to_int() ^ 0x5A).to_byte()
      let v = arr.unsafe_reinterpret_as_bytes()
      assert_eq(count_match_scalar(v[:], a, b, 200), mlen)
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "count_match_simd matches scalar and byte oracle across alignments" {
  let data = wb_random_bytes(2048, 0xA5A5A5A5U)
  for len in 0..<=130 {
    for shift in 0..<16 {
      let a = 64 + shift
      for delta in [1, 2, 3, 7, 8, 15, 16, 31] {
        let b = a - delta
        let limit = a + len
        assert_eq(
          count_match_simd(data[:], a, b, limit),
          count_match_scalar(data[:], a, b, limit),
        )
        assert_eq(
          count_match_simd(data[:], a, b, limit),
          wb_ref_count(data[:], a, b, limit),
        )
      }
    }
  }
  let same = Bytes::make(1024, b'\x7F')
  for len in 0..<=256 {
    for off in 0..<8 {
      assert_eq(count_match_simd(same[:], 128 + off, 33, 128 + off + len), len)
      assert_eq(
        count_match_scalar(same[:], 128 + off, 33, 128 + off + len),
        len,
      )
    }
  }
}

///|
test "copy_match kernels write exact overlap-safe lengths with sentinels intact" {
  for offset in 1..<=40 {
    for len in 0..<=160 {
      for dst_off in [offset, offset + 1, 41, 53, 64, 79] {
        if dst_off < offset {
          continue
        }
        let total = dst_off + len + 32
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
test "copy_match_simd writes exact overlap-safe lengths with sentinels intact" {
  for offset in 1..<=48 {
    for len in 0..<=180 {
      for dst_off in [offset, offset + 3, 67] {
        let total = dst_off + len + 48
        let seed : FixedArray[Byte] = FixedArray::make(total, b'\xD3')
        for i in 0..<dst_off {
          seed[i] = ((i * 53 + offset * 29 + len * 7) & 0xFF).to_byte()
        }
        let expected = wb_copy_match_ref(seed, dst_off, offset, len)
        let actual = seed.copy()
        copy_match_simd(actual, dst_off, offset, len)
        assert_eq(actual, expected)
        // Explicit sentinel verification past dst_off + len.
        for j in (dst_off + len)..<total {
          assert_eq(actual[j], b'\xD3')
        }
        for j in 0..<dst_off {
          assert_eq(actual[j], seed[j])
        }
      }
    }
  }
  // Long RLE and larger offsets through copy_match_simd.
  for offset in [1, 2, 3, 15, 16, 17, 255, 1024, 4096] {
    for len in [0, 1, 15, 16, 31, 32, 63, 64, 65, 1000, 5000] {
      let dst_off = offset + 16
      let total = dst_off + len + 16
      let seed : FixedArray[Byte] = FixedArray::make(total, b'\xEE')
      for i in 0..<dst_off {
        seed[i] = ((i * 19 + offset) & 0xFF).to_byte()
      }
      let expected = wb_copy_match_ref(seed, dst_off, offset, len)
      let actual = seed.copy()
      copy_match_simd(actual, dst_off, offset, len)
      assert_eq(actual, expected)
    }
  }
}

///|
test "copy_literals kernels copy exact lengths and preserve surrounding sentinels" {
  let src = wb_random_bytes(512, 0x99AA55AAU)
  for len in 0..<=100 {
    for src_off in [0, 1, 2, 3, 7, 15, 16, 17, 63] {
      for dst_off in [0, 1, 5, 16, 17] {
        let total = dst_off + len + 24
        let dst_s : FixedArray[Byte] = FixedArray::make(total, b'\xC7')
        copy_literals_scalar(src[:], src_off, dst_s, dst_off, len)
        for i in 0..<total {
          if i >= dst_off && i < dst_off + len {
            assert_eq(dst_s[i], src[src_off + (i - dst_off)])
          } else {
            assert_eq(dst_s[i], b'\xC7')
          }
        }
        for simd in [false, true] {
          let d = FixedArray::make(total, b'\xC7')
          copy_literals_dispatch(src[:], src_off, d, dst_off, len, simd)
          assert_eq(d, dst_s)
        }
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "copy_literals_simd matches scalar on unaligned views" {
  let backing = wb_random_bytes(600, 0x55AA1234U)
  for len in 0..<=80 {
    for src_off in [0, 1, 3, 15] {
      let view = backing[src_off + 1:src_off + 1 + len + 32]
      let expected = FixedArray::make(len + 16, b'\xC7')
      copy_literals_scalar(view, 3, expected, 7, len)
      let actual = FixedArray::make(len + 16, b'\xC7')
      copy_literals_simd(view, 3, actual, 7, len)
      assert_eq(actual, expected)
    }
  }
}

///|
test "hash_index stays inside table mask and calculate_table_size matches upstream" {
  for ts in [256, 512, 1024, 2048, 4096, 8192, 16384, 32768] {
    let mask = ts - 1
    for b in [0U, 1U, 0xFFFFFFFFU, 0x12345678U, 0x80000000U] {
      for delta in 0..<64 {
        let idx = hash_index(b + delta.reinterpret_as_uint(), mask)
        assert_true(idx >= 0 && idx < ts)
      }
    }
  }
  assert_eq(calculate_table_size(1), 256)
  assert_eq(calculate_table_size(256), 256)
  assert_eq(calculate_table_size(257), 512)
  assert_eq(calculate_table_size(512), 512)
  assert_eq(calculate_table_size(513), 1024)
  assert_eq(calculate_table_size(32767), 32768)
  assert_eq(calculate_table_size(32768), 32768)
  assert_eq(calculate_table_size(32769), 32768)
  assert_eq(calculate_table_size(65536), 32768)
}

///|
test "private fragment and copy emitters stay inside compress_bound" {
  // emit_literal lengths around extended code boundaries (1, 60, 61, 255, 256).
  for len in [1, 2, 59, 60, 61, 62, 255, 256] {
    let src = wb_random_bytes(len, len.reinterpret_as_uint() + 5U)
    let buf = FixedArray::make(compress_bound(len) + 64, b'\x00')
    let end = emit_literal(buf, 0, src[:], 0, len, false)
    assert_eq(
      end,
      len + (if len <= 60 { 1 } else if len <= 256 { 2 } else { 3 }),
    )
    for i in 0..<len {
      assert_eq(buf[end - len + i], src[i])
    }
  }
  // emit_copy produces spec-valid sequences decoded by our public decoder.
  for offset in [1, 2, 3, 100, 2047, 2048, 65535] {
    for len in [4, 5, 11, 12, 64, 65, 66, 67, 68, 69, 130, 500] {
      let out_b = FixedArray::make(compress_bound(offset + len) + 64, b'\x00')
      // Build literal of `offset` bytes into a separate stream and append copy bytes at `op`.
      let prefix = wb_random_bytes(offset, (offset + len).reinterpret_as_uint())
      let mut op = 0
      // varint(offset + len) into small array
      let head = FixedArray::make(16, b'\x00')
      let mut v = (offset + len).reinterpret_as_uint()
      let mut hp = 0
      while v >= 0x80U {
        head[hp] = ((v & 0x7FU) | 0x80U).to_byte()
        hp += 1
        v = v >> 7
      }
      head[hp] = v.to_byte()
      hp += 1
      for i in 0..<hp {
        out_b[i] = head[i]
      }
      op = hp
      op = emit_literal(out_b, op, prefix[:], 0, offset, true)
      op = emit_copy(out_b, op, offset, len)
      let final_bytes = FixedArray::make(op, b'\x00')
      for i in 0..<op {
        final_bytes[i] = out_b[i]
      }
      let fb = final_bytes.unsafe_reinterpret_as_bytes()
      let dec = try
        decompress(
          fb[:],
          max_output=offset + len,
          expected_size=offset + len,
          simd=false,
        )
      catch {
        e =>
          fail(
            "wb emit_copy decode failed: \{e.to_string()} offset=\{offset} len=\{len}",
          )
      } noraise {
        out => out
      }
      assert_eq(dec[:offset], prefix[:])
      for i in offset..<(offset + len) {
        assert_eq(dec[i], dec[i - offset])
      }
      // emit_literal output is byte-identical for simd=true and simd=false.
      let out_s = FixedArray::make(compress_bound(offset) + 64, b'\x00')
      let out_t = FixedArray::make(compress_bound(offset) + 64, b'\x00')
      let op_s = emit_literal(out_s, 0, prefix[:], 0, offset, false)
      let op_t = emit_literal(out_t, 0, prefix[:], 0, offset, true)
      assert_eq(op_s, op_t)
      assert_eq(out_s[:op_s], out_t[:op_t])
    }
  }
}
