///|
/// Manual little-endian word reader independent of intrinsics.
fn wb_read_u32_le_manual(buf : FixedArray[Byte], off : Int32) -> UInt32 {
  buf[off].to_uint() |
  (buf[off + 1].to_uint() << 8) |
  (buf[off + 2].to_uint() << 16) |
  (buf[off + 3].to_uint() << 24)
}

///|
/// Serializes 16 words into a 64-byte FixedArray for reference comparison.
#cfg(any(target="native", target="wasm"))
fn wb_words16_to_bytes(words : Array[UInt32]) -> FixedArray[Byte] {
  let out = FixedArray::make(64, b'\x00')
  for i in 0..<16 {
    out[i * 4] = words[i].to_byte()
    out[i * 4 + 1] = (words[i] >> 8).to_byte()
    out[i * 4 + 2] = (words[i] >> 16).to_byte()
    out[i * 4 + 3] = (words[i] >> 24).to_byte()
  }
  out
}

///|
test "word loaders respect bounds, little endian order, and zero padding" {
  let rng = TestRng::new(777UL)
  let raw = random_bytes(rng, 256)
  for off in [0, 1, 3, 7, 15, 16, 31, 100] {
    let m = FixedArray::make(16, 0U)
    words_from_view(raw, off, m)
    for i in 0..<16 {
      let expected = raw[off + i * 4].to_uint() |
        (raw[off + i * 4 + 1].to_uint() << 8) |
        (raw[off + i * 4 + 2].to_uint() << 16) |
        (raw[off + i * 4 + 3].to_uint() << 24)
      assert_eq(m[i], expected)
    }
    let fixed = FixedArray::make(128, b'\x00')
    for i in 0..<128 {
      fixed[i] = raw[off + i]
    }
    let mf = FixedArray::make(16, 0U)
    words_from_fixed_bytes(fixed, 0, mf)
    for i in 0..<16 {
      assert_eq(mf[i], wb_read_u32_le_manual(fixed, i * 4))
    }
  }
  for valid in 0..<=64 {
    let buf = FixedArray::make(64, b'\xFF')
    for i in 0..<valid {
      buf[i] = (i * 3 + 1).to_byte()
    }
    let m = FixedArray::make(16, 0U)
    words_from_partial_buf(buf, valid, m)
    for i in 0..<16 {
      let mut expected = 0U
      for j in 0..<4 {
        let bidx = i * 4 + j
        if bidx < valid {
          expected = expected | (buf[bidx].to_uint() << (j * 8))
        }
      }
      assert_eq(m[i], expected)
    }
  }
}

///|
test "four-way wrappers return false and preserve out when simd is false" {
  let data = Bytes::makei(8192, i => (i % 251).to_byte())
  let out = FixedArray::make(512, b'\x5A')
  assert_false(hash4_chunks_cv(data, 0, 0UL, out, 16, false))
  assert_false(hash4_parents_cv(out, 0, out, 128, false))
  let cv = FixedArray::make(8, 1U)
  let bb = FixedArray::make(64, b'\x00')
  assert_false(hash4_xof_blocks(cv, bb, 64U, 0UL, 8U, out, 64, false))
  for i in 0..<512 {
    assert_eq(out[i], b'\x5A')
  }
}

///|
#cfg(any(target="wasm-gc", target="js"))
test "four-way wrappers fall back on wasm-gc and js even with simd true" {
  let data = Bytes::makei(8192, i => (i % 251).to_byte())
  let out = FixedArray::make(512, b'\x5A')
  assert_false(hash4_chunks_cv(data, 0, 0UL, out, 16, true))
  assert_false(hash4_parents_cv(out, 0, out, 128, true))
  let cv = FixedArray::make(8, 1U)
  let bb = FixedArray::make(64, b'\x00')
  assert_false(hash4_xof_blocks(cv, bb, 64U, 0UL, 8U, out, 64, true))
  for i in 0..<512 {
    assert_eq(out[i], b'\x5A')
  }
  let cs = ChunkState::new(0UL, true)
  let scratch = make_scratch()
  cs.update(data[:1000], scratch)
  let o = cs.output()
  assert_eq(root_digest32(o, true, scratch), hash(data[:1000], simd=false))
}

///|
#cfg(any(target="native", target="wasm"))
test "vec4 and lane rotation helpers produce exact lanes" {
  let v = vec4(10U, 20U, 30U, 40U)
  assert_eq(@simd.i32x4_extract_lane(v, 0), 10U)
  assert_eq(@simd.i32x4_extract_lane(v, 1), 20U)
  assert_eq(@simd.i32x4_extract_lane(v, 2), 30U)
  assert_eq(@simd.i32x4_extract_lane(v, 3), 40U)
  let scratch = FixedArray::make(32, b'\x00')
  let l1 = lane_rotl1_v(v, scratch)
  assert_eq(@simd.i32x4_extract_lane(l1, 0), 20U)
  assert_eq(@simd.i32x4_extract_lane(l1, 1), 30U)
  assert_eq(@simd.i32x4_extract_lane(l1, 2), 40U)
  assert_eq(@simd.i32x4_extract_lane(l1, 3), 10U)
  let l2 = lane_rotl2_v(v, scratch)
  assert_eq(@simd.i32x4_extract_lane(l2, 0), 30U)
  assert_eq(@simd.i32x4_extract_lane(l2, 1), 40U)
  assert_eq(@simd.i32x4_extract_lane(l2, 2), 10U)
  assert_eq(@simd.i32x4_extract_lane(l2, 3), 20U)
  let l3 = lane_rotl3_v(v, scratch)
  assert_eq(@simd.i32x4_extract_lane(l3, 0), 40U)
  assert_eq(@simd.i32x4_extract_lane(l3, 1), 10U)
  assert_eq(@simd.i32x4_extract_lane(l3, 2), 20U)
  assert_eq(@simd.i32x4_extract_lane(l3, 3), 30U)
}

///|
#cfg(any(target="native", target="wasm"))
test "compress_pre_simd matches compress_pre_scalar on thousands of cases" {
  let rng = TestRng::new(0xC0FFEEUL)
  let counters : Array[UInt64] = [
    0UL, 1UL, 0x7FFFFFFFUL, 0x80000000UL, 0xFFFFFFFEUL, 0xFFFFFFFFUL, 0x100000000UL,
    0x100000001UL, 0xFFFFFFFFFFFFFFFFUL, 0xFEDCBA9876543210UL,
  ]
  for iter in 0..<2000 {
    let storage = random_bytes(rng, 64 + 37)
    let view_off = iter % 32
    let view = storage[view_off:view_off + 64]
    let m = FixedArray::make(16, 0U)
    words_from_view(view, 0, m)
    let cv = FixedArray::make(8, 0U)
    let cv_orig = FixedArray::make(8, 0U)
    for i in 0..<8 {
      let w = if iter % 5 == 0 { iv[i] } else { rng.next_u32() }
      cv[i] = w
      cv_orig[i] = w
    }
    let block_len = if iter < 65 { iter } else { rng.below(65) }
    let counter = counters[iter % counters.length()]
    let flags = (rng.next_u32() & 0xFFU) | flags_case(iter)
    let s_scalar = FixedArray::make(16, 0U)
    let s_simd = FixedArray::make(16, 0U)
    compress_pre_scalar(
      cv,
      m,
      block_len.reinterpret_as_uint(),
      counter,
      flags,
      s_scalar,
    )
    compress_pre_simd(
      cv,
      m,
      block_len.reinterpret_as_uint(),
      counter,
      flags,
      s_simd,
    )
    for i in 0..<16 {
      assert_eq(s_simd[i], s_scalar[i])
    }
    let full_s = FixedArray::make(16, 0U)
    let full_v = FixedArray::make(16, 0U)
    compress_full_into(
      cv,
      m,
      block_len.reinterpret_as_uint(),
      counter,
      flags,
      full_s,
      false,
    )
    compress_full_into(
      cv,
      m,
      block_len.reinterpret_as_uint(),
      counter,
      flags,
      full_v,
      true,
    )
    for i in 0..<16 {
      assert_eq(full_v[i], full_s[i])
    }
    // Inputs were not mutated.
    for i in 0..<8 {
      assert_eq(cv[i], cv_orig[i])
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn flags_case(iter : Int32) -> UInt32 {
  let choices : Array[UInt32] = [0U, 1U, 2U, 3U, 4U, 8U, 11U, 15U]
  choices[iter % choices.length()]
}

///|
/// Builds expected chaining values or XOF blocks for four instances using the
/// independent spec `ref_compress_block` reference.
#cfg(any(target="native", target="wasm"))
fn wb_expected_hash4(
  data : BytesView,
  base : Int32,
  stride : Int32,
  blocks : Int32,
  block_len : UInt32,
  cv_init : FixedArray[UInt32],
  counter : UInt64,
  increment_counter : Bool,
  flags : UInt32,
  flags_start : UInt32,
  flags_end : UInt32,
  xof : Bool,
) -> FixedArray[Byte] {
  let per_lane = if xof { 64 } else { 32 }
  let out = FixedArray::make(4 * per_lane, b'\x00')
  for k in 0..<4 {
    let mut cv_arr : Array[UInt32] = Array::make(8, 0U)
    for i in 0..<8 {
      cv_arr[i] = cv_init[i]
    }
    let lane_counter = if increment_counter {
      counter + k.to_uint64()
    } else {
      counter
    }
    for b in 0..<blocks {
      let block = FixedArray::make(64, b'\x00')
      let block_byte_off = base + k * stride + b * 64
      for j in 0..<64 {
        block[j] = data[block_byte_off + j]
      }
      let mut bf = flags
      if b == 0 {
        bf = bf | flags_start
      }
      if b + 1 == blocks {
        bf = bf | flags_end
      }
      let full = ref_compress_block(cv_arr, block, block_len, lane_counter, bf)
      if xof || b + 1 == blocks {
        let nwords = if xof { 16 } else { 8 }
        for w in 0..<nwords {
          let val = full[w]
          let pos = k * per_lane + w * 4
          out[pos] = val.to_byte()
          out[pos + 1] = (val >> 8).to_byte()
          out[pos + 2] = (val >> 16).to_byte()
          out[pos + 3] = (val >> 24).to_byte()
        }
      }
      let next_cv : Array[UInt32] = Array::make(8, 0U)
      for w in 0..<8 {
        next_cv[w] = full[w]
      }
      cv_arr = next_cv
    }
  }
  out
}

///|
#cfg(any(target="native", target="wasm"))
test "hash4_simd CV mode matches scalar reference across strides counters and flags" {
  let rng = TestRng::new(0x1234ABCDUL)
  let counters : Array[UInt64] = [
    0UL, 1UL, 0xFFFFFFFCUL, 0xFFFFFFFDUL, 0xFFFFFFFEUL, 0xFFFFFFFFUL, 0x100000000UL,
    0x123456789ABCDEF0UL,
  ]
  for iter in 0..<160 {
    let stride = [64, 1024, 128, 0][iter % 4]
    let blocks = [1, 2, 3, 15, 16][iter % 5]
    let view_off = [0, 1, 3, 7, 15][iter % 5]
    let span = (if stride == 0 { 0 } else { 3 * stride }) +
      (blocks - 1) * 64 +
      64
    let base = 17 + iter % 16
    // Exact-fit backing slice: last vector load ends exactly at view end.
    let data_len = base + span
    let storage = random_bytes(rng, view_off + data_len + 5)
    let data = storage[view_off:view_off + data_len]
    let cv_init = FixedArray::make(8, 0U)
    for i in 0..<8 {
      cv_init[i] = rng.next_u32()
    }
    let block_len_u = if stride == 0 {
      (iter % 65).reinterpret_as_uint()
    } else {
      64U
    }
    let counter = counters[iter % counters.length()]
    let inc = iter % 2 == 0
    let flags = flags_case(iter) & 12U
    let fs = flag_chunk_start
    let fe = flag_chunk_end
    let expected = wb_expected_hash4(
      data, base, stride, blocks, block_len_u, cv_init, counter, inc, flags, fs,
      fe, false,
    )
    let out_off = 11
    let out = FixedArray::make(128 + out_off + 13, b'\xC3')
    hash4_simd(
      data, base, stride, blocks, block_len_u, cv_init, counter, inc, flags, fs,
      fe, false, out, out_off,
    )
    for i in 0..<128 {
      assert_eq(out[out_off + i], expected[i])
    }
    for i in 0..<out_off {
      assert_eq(out[i], b'\xC3')
    }
    for i in (out_off + 128)..<out.length() {
      assert_eq(out[i], b'\xC3')
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "hash4_simd XOF mode matches scalar reference for shared and distinct blocks" {
  let rng = TestRng::new(0x55AA55AAUL)
  let counters : Array[UInt64] = [
    0UL, 1UL, 63UL, 64UL, 0xFFFFFFFFUL, 0x100000000UL, 0xFFFFFFFFFFFFFFFCUL,
  ]
  for iter in 0..<120 {
    let stride = if iter % 2 == 0 { 0 } else { 64 }
    let view_off = [0, 1, 5, 15][iter % 4]
    let base = if stride == 0 { 0 } else { 8 + iter % 7 }
    let data_len = if stride == 0 { base + 64 } else { base + 3 * stride + 64 }
    let storage = random_bytes(rng, view_off + data_len + 3)
    let data = storage[view_off:view_off + data_len]
    let cv_init = FixedArray::make(8, 0U)
    for i in 0..<8 {
      cv_init[i] = if iter % 3 == 0 { iv[i] } else { rng.next_u32() }
    }
    let block_len = (iter % 65).reinterpret_as_uint()
    let counter = counters[iter % counters.length()]
    let flags = (iter % 16).reinterpret_as_uint() | 8U
    let expected = wb_expected_hash4(
      data, base, stride, 1, block_len, cv_init, counter, true, flags, 0U, 0U, true,
    )
    let out_off = 7
    let out = FixedArray::make(256 + out_off + 9, b'\x3C')
    hash4_simd(
      data, base, stride, 1, block_len, cv_init, counter, true, flags, 0U, 0U, true,
      out, out_off,
    )
    for i in 0..<256 {
      assert_eq(out[out_off + i], expected[i])
    }
    for i in 0..<out_off {
      assert_eq(out[i], b'\x3C')
    }
    for i in (out_off + 256)..<out.length() {
      assert_eq(out[i], b'\x3C')
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "hash4 vector batch wrappers produce exact chunk parent and XOF bytes" {
  let rng = TestRng::new(0x2468UL)
  let data = random_bytes(rng, 4096 * 3 + 31)
  // Nonzero base offset and nonzero chunk counter.
  let out = FixedArray::make(128 + 16, b'\x11')
  assert_true(hash4_chunks_cv(data, 13, 9UL, out, 5, true))
  for k in 0..<4 {
    let cs = ChunkState::new(9UL + k.to_uint64(), false)
    let scratch = make_scratch()
    cs.update(data[13 + k * 1024:13 + (k + 1) * 1024], scratch)
    let cv_bytes = FixedArray::make(32, b'\x00')
    cs.output().chaining_bytes32(cv_bytes, 0, scratch, false)
    for j in 0..<32 {
      assert_eq(out[5 + k * 32 + j], cv_bytes[j])
    }
  }
  for i in 0..<5 {
    assert_eq(out[i], b'\x11')
  }
  for i in (5 + 128)..<out.length() {
    assert_eq(out[i], b'\x11')
  }

  let cvs = FixedArray::make(64 * 5, b'\x00')
  for i in 0..<cvs.length() {
    cvs[i] = (i * 29 % 256).to_byte()
  }
  let pout = FixedArray::make(128, b'\x00')
  assert_true(hash4_parents_cv(cvs, 64, pout, 0, true))
  for p in 0..<4 {
    let left = FixedArray::make(32, b'\x00')
    let right = FixedArray::make(32, b'\x00')
    for i in 0..<32 {
      left[i] = cvs[64 + p * 64 + i]
      right[i] = cvs[64 + p * 64 + 32 + i]
    }
    let expected = ref_cv_bytes(ref_parent_out(left, right))
    for i in 0..<32 {
      assert_eq(pout[p * 32 + i], expected[i])
    }
  }

  let cv_init = FixedArray::make(8, 0U)
  for i in 0..<8 {
    cv_init[i] = rng.next_u32()
  }
  let bb = FixedArray::make(64, b'\x00')
  for i in 0..<64 {
    bb[i] = (i * 7 + 3).to_byte()
  }
  let xout = FixedArray::make(256, b'\x00')
  assert_true(
    hash4_xof_blocks(cv_init, bb, 37U, 0xFFFFFFFEUL, 11U, xout, 0, true),
  )
  for lane in 0..<4 {
    let cv_arr : Array[UInt32] = Array::make(8, 0U)
    for i in 0..<8 {
      cv_arr[i] = cv_init[i]
    }
    let words = ref_compress_block(
      cv_arr,
      bb,
      37U,
      0xFFFFFFFEUL + lane.to_uint64(),
      11U,
    )
    let exp64 = wb_words16_to_bytes(words)
    for j in 0..<64 {
      assert_eq(xout[lane * 64 + j], exp64[j])
    }
  }
}

///|
test "ChunkState ignores stale buffer bytes and copies independently" {
  let data = Bytes::makei(5000, i => (i * 31 % 251).to_byte())
  for simd in [false, true] {
    for first in [1, 63, 64, 65, 127, 128, 1023] {
      let cs = ChunkState::new(4UL, simd)
      let scratch = make_scratch()
      cs.update(data[0:first], scratch)
      // Dirty all buffered-tail bytes past buf_len with 0xFF.
      for i in cs.buf_len..<64 {
        cs.buf[i] = b'\xFF'
      }
      let expected_first = ref_cv_bytes(ref_chunk_out(data[0:first], 4UL))
      let got_first = FixedArray::make(32, b'\x00')
      chunk_cv_bytes32(cs, got_first, 0, scratch, simd)
      for i in 0..<32 {
        assert_eq(got_first[i], expected_first[i])
      }
      let snapshot = cs.copy()
      let snap_cv = snapshot.output().cv[0]
      cs.update(data[first:first + 2000], scratch)
      // Dirty bytes again after partial buffering.
      for i in cs.buf_len..<64 {
        cs.buf[i] = b'\xFF'
      }
      let expected_more = ref_cv_bytes(ref_chunk_out(data[0:first + 2000], 4UL))
      let got_more = FixedArray::make(32, b'\x00')
      chunk_cv_bytes32(cs, got_more, 0, scratch, simd)
      for i in 0..<32 {
        assert_eq(got_more[i], expected_more[i])
      }
      assert_eq(snapshot.output().cv[0], snap_cv)
      assert_eq(snapshot.count(), first)
      cs.reset(99UL)
      assert_eq(cs.count(), 0)
      assert_eq(cs.chunk_counter, 99UL)
      assert_eq(snapshot.count(), first)
    }
  }
}

///|
test "ChunkState partial buffer lifecycle matches exact internal counters" {
  let data = Bytes::makei(1024, i => (i % 251).to_byte())
  let cs = ChunkState::new(0UL, true)
  let scratch = make_scratch()
  cs.update(data[0:10], scratch)
  assert_eq(cs.buf_len, 10)
  assert_eq(cs.blocks_compressed, 0)
  // Filling to exactly 64 with no input left keeps block buffered.
  cs.update(data[10:64], scratch)
  assert_eq(cs.buf_len, 64)
  assert_eq(cs.blocks_compressed, 0)
  assert_eq(cs.count(), 64)
  // Empty update on a full buffered block is a no-op.
  cs.update(data[0:0], scratch)
  assert_eq(cs.buf_len, 64)
  assert_eq(cs.blocks_compressed, 0)
  // One more byte forces buffered block compression (not CHUNK_END).
  cs.update(data[64:65], scratch)
  assert_eq(cs.buf_len, 1)
  assert_eq(cs.blocks_compressed, 1)
  // Compress 64 bytes at a time across arbitrary splits up to chunk full.
  cs.update(data[65:1024], scratch)
  assert_eq(cs.count(), 1024)
  assert_eq(cs.blocks_compressed, 15)
  assert_eq(cs.buf_len, 64)
  let expected = ref_cv_bytes(ref_chunk_out(data[0:1024], 0UL))
  let got = FixedArray::make(32, b'\x00')
  cs.output().chaining_bytes32(got, 0, scratch, true)
  for i in 0..<32 {
    assert_eq(got[i], expected[i])
  }
}

///|
test "Hasher exact-chunk writes leave empty current chunk and merge stack lazily" {
  for len in [2048, 4096, 8192, 16384, 32768] {
    for simd in [false, true] {
      let data = Bytes::makei(len, i => (i * 17 % 251).to_byte())
      let h = Hasher::new(simd~)
      h.write(data)
      assert_eq(h.chunk.count(), 0)
      assert_true(h.stack_len >= 2)
      assert_eq(h.digest(), ref_hash_xof(data, 32))
      assert_eq(h.xof(length=333), ref_hash_xof(data, 333))
      let tail = Bytes::makei(2500, i => (255 - i % 251).to_byte())
      h.write(tail)
      // merge_cv_stack is idempotent after end-of-write merged the partial chunk stack.
      let stack_before = h.stack_len
      h.merge_cv_stack(h.chunk.chunk_counter)
      h.merge_cv_stack(h.chunk.chunk_counter)
      assert_eq(h.stack_len, stack_before)
      let combined = Bytes::makei(len + 2500, i => {
        if i < len {
          data[i]
        } else {
          tail[i - len]
        }
      })
      assert_eq(h.digest(), ref_hash_xof(combined[:], 32))
      assert_eq(h.xof(length=200), ref_hash_xof(combined[:], 200))
      // Reset covers both partial and stack states.
      h.reset()
      assert_eq(h.stack_len, 0)
      assert_eq(h.chunk.count(), 0)
      assert_eq(h.digest(), ref_hash_xof(b""[:], 32))
    }
  }
}
