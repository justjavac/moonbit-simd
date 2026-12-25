///|
/// Copies a `FixedArray[UInt32]` for independent expected-state computation.
fn wb_copy_u32(a : FixedArray[UInt32]) -> FixedArray[UInt32] {
  let out = FixedArray::make(a.length(), 0U)
  for i in 0..<a.length() {
    out.unsafe_set(i, a.unsafe_get(i))
  }
  out
}

///|
/// Generates `n` deterministic wrapping `UInt32` words from `seed`.
fn wb_u32_words(n : Int32, seed : UInt32) -> FixedArray[UInt32] {
  let out = FixedArray::make(n, 0U)
  let mut st = seed
  for i in 0..<n {
    st = st * 1664525U + 1013904223U
    out[i] = st ^ (st >> 13)
  }
  out
}

///|
/// Asserts two chaining arrays of length `h.length()` are elementwise equal.
fn wb_assert_h_eq(
  a : FixedArray[UInt32],
  b : FixedArray[UInt32],
  label : String,
) -> Unit raise {
  assert_eq(a.length(), b.length())
  for i in 0..<a.length() {
    assert_eq(a.unsafe_get(i), b.unsafe_get(i), msg="\{label} word \{i}")
  }
}

///|
test "iv_words and parameter block word 0 match RFC 7693 sequential layout" {
  assert_eq(iv_words.length(), 8)
  assert_eq(iv_words[0], 0x6A09E667U)
  assert_eq(iv_words[1], 0xBB67AE85U)
  assert_eq(iv_words[2], 0x3C6EF372U)
  assert_eq(iv_words[3], 0xA54FF53AU)
  assert_eq(iv_words[4], 0x510E527FU)
  assert_eq(iv_words[5], 0x9B05688CU)
  assert_eq(iv_words[6], 0x1F83D9ABU)
  assert_eq(iv_words[7], 0x5BE0CD19U)
  for out_len in [1, 16, 24, 32] {
    for key_len in [0, 1, 8, 16, 31, 32] {
      let h = FixedArray::make(8, 0U)
      init_h_into(h, out_len, key_len)
      let param0 = 0x01010000U ^
        (key_len.reinterpret_as_uint() << 8) ^
        out_len.reinterpret_as_uint()
      assert_eq(h[0], iv_words[0] ^ param0)
      for i in 1..<8 {
        assert_eq(h[i], iv_words[i])
      }
    }
  }
}

///|
test "serialize_digest serializes exact little-endian prefix for all sizes" {
  let h = wb_u32_words(8, 0xDEADBEEFU)
  for n in 0..<=32 {
    let d = serialize_digest(h, n)
    assert_eq(d.length(), n)
    for i in 0..<n {
      let want = ((h[i / 4] >> (i % 4 * 8)) & 0xFFU).to_byte()
      assert_eq(d[i], want)
    }
  }
}

///|
test "compress_block_dispatch equals scalar across counters and final flags" {
  let counters = [
    (0U, 0U),
    (64U, 0U),
    (0xFFFFFF80U, 0U),
    (0xFFFFFFC0U, 3U),
    (0xFFFFFFFFU, 0xFFFFFFFFU),
    (0x12345678U, 0x9ABCDEF0U),
  ]
  for trial in 0..<32 {
    let src_h = wb_u32_words(8, 0x1000U + trial.reinterpret_as_uint())
    for off in [0, 1, 3, 7, 15, 31] {
      let raw = FixedArray::make(off + 96, b'\x00')
      for i in 0..<raw.length() {
        raw[i] = ((i * 53 + trial * 17 + off) & 0xFF).to_byte()
      }
      let b : Bytes = raw.unsafe_reinterpret_as_bytes()
      let snapshot = FixedArray::make(b.length(), b'\x00')
      snapshot.blit_from_bytes(0, b, 0, b.length())
      let snap_bytes : Bytes = snapshot.unsafe_reinterpret_as_bytes()
      for c in counters {
        for last in [false, true] {
          let expected = wb_copy_u32(src_h)
          compress_block_scalar(expected, b, off, c.0, c.1, last)
          for simd in [false, true] {
            let got = wb_copy_u32(src_h)
            compress_block_dispatch(got, b, off, c.0, c.1, last, simd)
            wb_assert_h_eq(got, expected, "dispatch parity")
          }
        }
      }
      assert_eq(b, snap_bytes)
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "compress_block_simd direct kernel matches scalar on non-initial states" {
  let special_t0 = [
    0U, 1U, 63U, 64U, 0xFFFFFF7FU, 0xFFFFFF80U, 0xFFFFFFBFU, 0xFFFFFFC0U, 0xFFFFFFFFU,
  ]
  let mut case_no = 0
  for trial in 0..<48 {
    let src_h = wb_u32_words(
      8,
      0xABCDEF01U + trial.reinterpret_as_uint() * 7919U,
    )
    for off in [0, 1, 3, 7, 13, 15, 29] {
      let raw = FixedArray::make(off + 80, b'\x00')
      for i in 0..<raw.length() {
        raw[i] = ((i * 197 + trial * 31 + off * 7) & 0xFF).to_byte()
      }
      let b : Bytes = raw.unsafe_reinterpret_as_bytes()
      for t0 in special_t0 {
        for last in [false, true] {
          let t1 = if trial % 2 == 0 { 0U } else { 0xFFFFFFFFU - t0 }
          let hs = wb_copy_u32(src_h)
          let hv = wb_copy_u32(src_h)
          compress_block_scalar(hs, b, off, t0, t1, last)
          compress_block_simd(hv, b, off, t0, t1, last)
          wb_assert_h_eq(hv, hs, "simd direct parity")
          case_no += 1
        }
      }
    }
  }
  assert_eq(case_no, 48 * 7 * 9 * 2)
}

///|
#cfg(any(target="native", target="wasm"))
test "vector rotate and row permute helpers match lane formulas" {
  let v = @simd.i32x4_const(1U, 2U, 3U, 4U)
  let l1 = simd_row_left1(v)
  let l2 = simd_row_left2(v)
  let l3 = simd_row_left3(v)
  assert_eq(@simd.i32x4_extract_lane(l1, 0), 2U)
  assert_eq(@simd.i32x4_extract_lane(l1, 1), 3U)
  assert_eq(@simd.i32x4_extract_lane(l1, 2), 4U)
  assert_eq(@simd.i32x4_extract_lane(l1, 3), 1U)
  assert_eq(@simd.i32x4_extract_lane(l2, 0), 3U)
  assert_eq(@simd.i32x4_extract_lane(l2, 1), 4U)
  assert_eq(@simd.i32x4_extract_lane(l2, 2), 1U)
  assert_eq(@simd.i32x4_extract_lane(l2, 3), 2U)
  assert_eq(@simd.i32x4_extract_lane(l3, 0), 4U)
  assert_eq(@simd.i32x4_extract_lane(l3, 1), 1U)
  assert_eq(@simd.i32x4_extract_lane(l3, 2), 2U)
  assert_eq(@simd.i32x4_extract_lane(l3, 3), 3U)
  let r1 = simd_row_left1(l3)
  let r3 = simd_row_left3(l1)
  let r2 = simd_row_left2(l2)
  for lane in 0..<4 {
    assert_eq(
      @simd.i32x4_extract_lane(r1, lane),
      @simd.i32x4_extract_lane(v, lane),
    )
    assert_eq(
      @simd.i32x4_extract_lane(r3, lane),
      @simd.i32x4_extract_lane(v, lane),
    )
    assert_eq(
      @simd.i32x4_extract_lane(r2, lane),
      @simd.i32x4_extract_lane(v, lane),
    )
  }
  let r = @simd.i32x4_const(0x01234567U, 0x89ABCDEFU, 0xFEDCBA98U, 0x76543210U)
  let rr16 = simd_rotr16(r)
  let e16 = @simd.i32x4_const(
    0x45670123U, 0xCDEF89ABU, 0xBA98FEDCU, 0x32107654U,
  )
  let rr8 = simd_rotr8(r)
  let e8 = @simd.i32x4_const(0x67012345U, 0xEF89ABCDU, 0x98FEDCBAU, 0x10765432U)
  for lane in 0..<4 {
    assert_eq(
      @simd.i32x4_extract_lane(rr16, lane),
      @simd.i32x4_extract_lane(e16, lane),
    )
    assert_eq(
      @simd.i32x4_extract_lane(rr8, lane),
      @simd.i32x4_extract_lane(e8, lane),
    )
  }
}

///|
test "streaming whitebox invariants for used buffer t0 t1 and init snapshots" {
  for kl in [0, 16, 32] {
    let key = FixedArray::make(kl, b'\x2A').unsafe_reinterpret_as_bytes()
    let st = try! Blake2s::new(out_len=32, key~, simd=true)
    let init_h0 = wb_copy_u32(st.h0)
    let init_b0 = FixedArray::make(64, b'\x00')
    init_b0.blit_from_bytes(0, st.init_buf.unsafe_reinterpret_as_bytes(), 0, 64)
    let want_used = if kl > 0 { 64 } else { 0 }
    assert_eq(st.used, want_used)
    assert_eq(st.init_used, st.used)
    assert_eq(st.t0, 0U)
    assert_eq(st.t1, 0U)

    // Keyed initial key block compresses non-final on first non-empty write.
    let first = FixedArray::make(1, b'\x77').unsafe_reinterpret_as_bytes()
    st.write(first)
    if kl > 0 {
      assert_eq(st.t0, 64U)
      assert_eq(st.t1, 0U)
      assert_eq(st.used, 1)
    } else {
      assert_eq(st.t0, 0U)
      assert_eq(st.used, 1)
    }
    assert_true(st.used >= 0 && st.used <= 64)
    assert_true(st.t0 % 64U == 0U)

    // Write exact multiples and non-multiples; invariant holds at every step.
    for n in [0, 1, 62, 63, 64, 65, 127, 128, 129, 1000] {
      let chunk = FixedArray::make(n, (n & 0xFF).to_byte()).unsafe_reinterpret_as_bytes()
      st.write(chunk)
      assert_true(st.used >= 0 && st.used <= 64)
      assert_true(st.t0 % 64U == 0U)
      wb_assert_h_eq(st.h0, init_h0, "h0 immutable during write")
      for i in 0..<64 {
        assert_eq(st.init_buf[i], init_b0[i])
      }
      let _ = st.digest()
      assert_true(st.used >= 0 && st.used <= 64)
      wb_assert_h_eq(st.h0, init_h0, "h0 immutable during digest")
    }
  }
}

///|
test "advance_t64 carry and 64-bit wrap without large allocations" {
  let st = try! Blake2s::new()
  st.t0 = 0xFFFFFF80U
  st.t1 = 11U
  advance_t64(st)
  assert_eq(st.t0, 0xFFFFFFC0U)
  assert_eq(st.t1, 11U)
  advance_t64(st)
  assert_eq(st.t0, 0U)
  assert_eq(st.t1, 12U)
  st.t0 = 0xFFFFFFC0U
  st.t1 = 0xFFFFFFFFU
  advance_t64(st)
  assert_eq(st.t0, 0U)
  assert_eq(st.t1, 0U)

  // Full 64-bit wrap inside write: pre-compress state manually at near wrap.
  let w = try! Blake2s::new(out_len=32, simd=false)
  w.t0 = 0xFFFFFFC0U
  w.t1 = 0xFFFFFFFFU
  w.write(FixedArray::make(65, b'\x3C').unsafe_reinterpret_as_bytes())
  assert_eq(w.t0, 0U)
  assert_eq(w.t1, 0U)
  assert_eq(w.used, 1)
  assert_true(w.t0 % 64U == 0U)

  // Digest counter carry from t0 wrap into hi without mutating st.t0/st.t1.
  let d = try! Blake2s::new(out_len=32, simd=true)
  for i in 0..<64 {
    d.buf[i] = (i * 3 + 1).to_byte()
  }
  d.used = 64
  d.t0 = 0xFFFFFFC0U
  d.t1 = 7U
  let got = d.digest()
  let hc = wb_copy_u32(d.h)
  let block = FixedArray::make(64, b'\x00')
  block.blit_from_bytes(0, d.buf.unsafe_reinterpret_as_bytes(), 0, 64)
  compress_block_scalar(
    hc,
    block.unsafe_reinterpret_as_bytes(),
    0,
    0U,
    8U,
    true,
  )
  let expected = serialize_digest(hc, 32)
  assert_eq(got, expected)
  assert_eq(d.t0, 0xFFFFFFC0U)
  assert_eq(d.t1, 7U)
  assert_eq(d.used, 64)
  assert_eq(d.digest(), expected)
}

///|
test "copy allocates distinct arrays and never aliases internal buffers" {
  let key = b"0123456789abcdef"
  let a = try! Blake2s::new(out_len=20, key~, simd=false)
  a.write(b"partial buffer state of 37 bytes....")
  let b = a.copy()
  assert_false(physical_equal(a, b))
  assert_false(physical_equal(a.h, b.h))
  assert_false(physical_equal(a.h0, b.h0))
  assert_false(physical_equal(a.buf, b.buf))
  assert_false(physical_equal(a.init_buf, b.init_buf))
  let a_h_snap = wb_copy_u32(a.h)
  let a_h0_snap = wb_copy_u32(a.h0)
  let a_buf_snap = FixedArray::make(64, b'\x00')
  a_buf_snap.blit_from_bytes(0, a.buf.unsafe_reinterpret_as_bytes(), 0, 64)
  let a_ibuf_snap = FixedArray::make(64, b'\x00')
  a_ibuf_snap.blit_from_bytes(
    0,
    a.init_buf.unsafe_reinterpret_as_bytes(),
    0,
    64,
  )
  b.h[0] = b.h[0] ^ 0xFFFFFFFFU
  b.buf[0] = b.buf[0] ^ b'\xFF'
  b.h0[1] = b.h0[1] ^ 1U
  b.init_buf[0] = b.init_buf[0] ^ b'\xFF'
  wb_assert_h_eq(a.h, a_h_snap, "a.h isolated from b.h")
  wb_assert_h_eq(a.h0, a_h0_snap, "a.h0 isolated from b.h0")
  for i in 0..<64 {
    assert_eq(a.buf[i], a_buf_snap[i])
    assert_eq(a.init_buf[i], a_ibuf_snap[i])
  }
  assert_true(b.h[0] != a.h[0])
}
