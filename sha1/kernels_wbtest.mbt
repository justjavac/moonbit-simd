///|
/// Local 32-bit LCG byte generator for whitebox tests (all backends).
fn wb_lcg_bytes(n : Int32, seed : UInt64) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  let mut st = seed & 0xFFFFFFFFUL
  for i in 0..<n {
    st = (st * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
    arr[i] = (st >> 24).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Wraps `msg` in canary-padded backing at byte offset `off` (`0xA5` sentinels).
#cfg(any(target="native", target="wasm"))
fn wb_canary_backing(msg : Bytes, off : Int32) -> Bytes {
  let arr = FixedArray::make(off + msg.length() + 29, b'\xA5')
  if msg.length() > 0 {
    arr.blit_from_bytes(off, msg, 0, msg.length())
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Returns a freshly allocated deep `Bytes` copy of `b`.
#cfg(any(target="native", target="wasm"))
fn wb_clone_bytes(b : Bytes) -> Bytes {
  let arr = FixedArray::make(b.length(), b'\x00')
  for i in 0..<b.length() {
    arr[i] = b[i]
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Returns `true` iff two `Bytes` buffers have equal length and byte contents.
#cfg(any(target="native", target="wasm"))
fn wb_same_bytes(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
/// Independent big-endian `UInt32` word load via four checked byte reads.
fn wb_read_be32(b : Bytes, off : Int32) -> UInt32 {
  (b[off].to_uint() << 24) |
  (b[off + 1].to_uint() << 16) |
  (b[off + 2].to_uint() << 8) |
  b[off + 3].to_uint()
}

///|
/// Independent reference 80-word schedule for block at `data[off..off+64]`.
fn wb_ref_schedule(data : Bytes, off : Int32) -> FixedArray[UInt32] {
  let w = FixedArray::make(80, 0U)
  for t in 0..<16 {
    w[t] = wb_read_be32(data, off + t * 4)
  }
  for t in 16..<80 {
    let x = w[t - 3] ^ w[t - 8] ^ w[t - 14] ^ w[t - 16]
    w[t] = (x << 1) | (x >> 31)
  }
  w
}

///|
/// Independent reference SHA-1 block compressor using a 5-element rotating word
/// array and separate round function selection, for non-IV state cross-checks.
fn wb_ref_compress(
  state : FixedArray[UInt32],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
) -> Unit {
  for blk in 0..<nblocks {
    let off = start + blk * 64
    let w = wb_ref_schedule(data, off)
    let v : FixedArray[UInt32] = [
      state[0],
      state[1],
      state[2],
      state[3],
      state[4],
    ]
    for t in 0..<80 {
      let f = if t < 20 {
        (v[1] & v[2]) ^ (v[1].lnot() & v[3])
      } else if t < 40 {
        v[1] ^ v[2] ^ v[3]
      } else if t < 60 {
        (v[1] & v[2]) | (v[1] & v[3]) | (v[2] & v[3])
      } else {
        v[1] ^ v[2] ^ v[3]
      }
      let k : UInt32 = if t < 20 {
        0x5A827999U
      } else if t < 40 {
        0x6ED9EBA1U
      } else if t < 60 {
        0x8F1BBCDCU
      } else {
        0xCA62C1D6U
      }
      let a5 = (v[0] << 5) | (v[0] >> 27)
      let b30 = (v[1] << 30) | (v[1] >> 2)
      let temp = a5 + f + v[4] + k + w[t]
      v[4] = v[3]
      v[3] = v[2]
      v[2] = b30
      v[1] = v[0]
      v[0] = temp
    }
    for j in 0..<5 {
      state[j] = state[j] + v[j]
    }
  }
}

///|
test "whitebox constants and boolean/rotation helpers match FIPS definitions" {
  assert_eq(block_len_bytes, 64)
  assert_eq(digest_len_bytes, 20)
  assert_eq(iv.length(), 5)
  assert_eq(iv[0], 0x67452301U)
  assert_eq(iv[1], 0xEFCDAB89U)
  assert_eq(iv[2], 0x98BADCFEU)
  assert_eq(iv[3], 0x10325476U)
  assert_eq(iv[4], 0xC3D2E1F0U)
  assert_eq(K0, 0x5A827999U)
  assert_eq(K1, 0x6ED9EBA1U)
  assert_eq(K2, 0x8F1BBCDCU)
  assert_eq(K3, 0xCA62C1D6U)
  for i in 0..<20 {
    let x = wb_lcg_bytes(4, (i + 1).to_uint64() * 77UL)
    let v = wb_read_be32(x, 0)
    assert_eq(rotl32(v, 1), (v << 1) | (v >> 31))
    assert_eq(rotl32(v, 5), (v << 5) | (v >> 27))
    assert_eq(rotl32(v, 30), (v << 30) | (v >> 2))
    let c = v.lnot()
    let d = v ^ 0xA5A5A5A5U
    assert_eq(ch(v, c, d), (v & c) ^ (v.lnot() & d))
    assert_eq(maj(v, c, d), (v & c) ^ (v & d) ^ (c & d))
    assert_eq(parity(v, c, d), v ^ c ^ d)
  }
  for b in [0U, 1U, 0xFFFFFFFFU] {
    for c in [0U, 1U, 0xFFFFFFFFU] {
      for d in [0U, 1U, 0xFFFFFFFFU] {
        let expected_ch = (b & c) ^ (b.lnot() & d)
        assert_eq(ch(b, c, d), expected_ch)
        assert_eq(maj(b, c, d), (b & c) ^ (b & d) ^ (c & d))
      }
    }
  }
  for c in [0U, 1U, 0x12345678U] {
    for d in [0U, 1U, 0x9ABCDEF0U] {
      assert_eq(ch(0xFFFFFFFFU, c, d), c)
      assert_eq(ch(0U, c, d), d)
    }
  }
}

///|
test "scalar schedule matches independent reference and abc padded words" {
  let pad_abc = FixedArray::make(64, b'\x00')
  pad_abc.blit_from_bytes(0, b"abc", 0, 3)
  pad_abc.unsafe_set(3, b'\x80')
  pad_abc.unsafe_write_uint64_be(56, 24UL)
  let pb : Bytes = pad_abc.unsafe_reinterpret_as_bytes()
  let w = FixedArray::make(80, 0U)
  fill_schedule_scalar(w, pb, 0)
  assert_eq(w[0], 0x61626380U)
  for t in 1..<15 {
    assert_eq(w[t], 0U)
  }
  assert_eq(w[15], 24U)
  let w_ref = wb_ref_schedule(pb, 0)
  for t in 0..<80 {
    assert_eq(w[t], w_ref[t])
  }
  for trial in 0..<50 {
    let off = trial % 32
    let backing = wb_lcg_bytes(64 + off + 16, (trial * 131 + 7).to_uint64())
    fill_schedule_scalar(w, backing, off)
    let r = wb_ref_schedule(backing, off)
    for t in 0..<80 {
      assert_eq(w[t], r[t])
    }
  }
}

///|
test "scalar and dispatch compression match independent reference on non-IV states" {
  let offsets : Array[Int32] = [0, 1, 3, 7, 15, 31]
  let nblocks_list : Array[Int32] = [1, 2, 3, 7, 19]
  let special_states : Array[FixedArray[UInt32]] = [
    [0U, 0U, 0U, 0U, 0U],
    [0xFFFFFFFFU, 0xFFFFFFFFU, 0xFFFFFFFFU, 0xFFFFFFFFU, 0xFFFFFFFFU],
    [0xAAAAAAAAU, 0x55555555U, 0x80000000U, 0x7FFFFFFFU, 0x12345678U],
  ]
  for s in special_states {
    for nb in nblocks_list {
      for off in offsets {
        let raw = wb_lcg_bytes(
          nb * 64 + off + 32,
          nb.to_uint64() * 1009UL + off.to_uint64(),
        )
        let s1 = s.copy()
        let s2 = s.copy()
        let s3 = s.copy()
        wb_ref_compress(s1, raw, off, nb)
        compress_scalar_blocks(s2, raw, off, nb)
        compress_dispatch(s3, raw, off, nb, true)
        assert_eq(s2, s1)
        assert_eq(s3, s1)
        let s4 = s.copy()
        compress_dispatch(s4, raw, off, nb, false)
        assert_eq(s4, s1)
      }
    }
  }
  for trial in 0..<60 {
    let state_bytes = wb_lcg_bytes(20, (trial + 500).to_uint64() * 31UL)
    let init_s = FixedArray::make(5, 0U)
    for j in 0..<5 {
      init_s[j] = wb_read_be32(state_bytes, j * 4)
    }
    let nb = trial % 23 + 1
    let off = offsets[trial % offsets.length()]
    let raw = wb_lcg_bytes(nb * 64 + off + 8, trial.to_uint64() * 65537UL)
    let s1 = init_s.copy()
    let s2 = init_s.copy()
    let s3 = init_s.copy()
    wb_ref_compress(s1, raw, off, nb)
    compress_scalar_blocks(s2, raw, off, nb)
    compress_dispatch(s3, raw, off, nb, true)
    assert_eq(s2, s1)
    assert_eq(s3, s1)
  }
}

///|
test "Hasher internal counters bounds reset keeps simd and deep copy arrays" {
  for simd in [false, true] {
    let h = Hasher::new(simd~)
    let chunk = wb_lcg_bytes(513, 77UL)
    for cs in [1, 63, 64, 65, 127, 128] {
      h.reset()
      assert_true(h.simd == simd)
      assert_eq(h.used, 0)
      assert_eq(h.n_bytes, 0UL)
      for i in 0..<5 {
        assert_eq(h.h[i], iv[i])
      }
      let mut pos = 0
      let mut total = 0UL
      while pos < chunk.length() {
        let left = chunk.length() - pos
        let take = if cs < left { cs } else { left }
        h.write(chunk[pos:pos + take])
        assert_true(h.used >= 0 && h.used < 64)
        total += take.to_uint64()
        assert_eq(h.n_bytes, total)
        pos += take
      }
      assert_eq(h.digest(), hash(chunk, simd~))
      let alias_h = h
      assert_true(physical_equal(h.h, alias_h.h))
      assert_true(physical_equal(h.buf, alias_h.buf))
      let c = h.copy()
      assert_true(!physical_equal(h.h, c.h))
      assert_true(!physical_equal(h.buf, c.buf))
      assert_true(c.simd == simd)
      c.reset()
      assert_true(c.simd == simd)
    }
  }
}

///|
test "hash_many_fill fills preallocated output array without replacing it" {
  let views : Array[BytesView] = [
    b"",
    b"abc",
    wb_lcg_bytes(65, 5UL),
    wb_lcg_bytes(1000, 6UL),
  ]
  let out = Array::make(views.length(), b"sentinel")
  let alias_out = out
  hash_many_fill(views, out, false)
  assert_true(physical_equal(out, alias_out))
  for i in 0..<views.length() {
    assert_eq(out[i], hash(views[i], simd=false))
  }
  hash_many_fill(views, out, true)
  assert_true(physical_equal(out, alias_out))
  for i in 0..<views.length() {
    assert_eq(out[i], hash(views[i], simd=false))
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "fixed-array endian readers and vec4 lane packing are exact" {
  let b = FixedArray::make(16, b'\x00')
  b[0] = b'\x01'
  b[1] = b'\x02'
  b[2] = b'\x03'
  b[3] = b'\x04'
  assert_eq(read_u32_be_fa(b, 0), 0x01020304U)
  assert_eq(read_u32_le_fa(b, 0), 0x04030201U)
  let v = vec4_u32(0x11223344U, 0x55667788U, 0x99AABBCCU, 0xDDEEFF00U)
  assert_eq(@simd.i32x4_extract_lane(v, 0), 0x11223344U)
  assert_eq(@simd.i32x4_extract_lane(v, 1), 0x55667788U)
  assert_eq(@simd.i32x4_extract_lane(v, 2), 0x99AABBCCU)
  assert_eq(@simd.i32x4_extract_lane(v, 3), 0xDDEEFF00U)
  let v2 = vec4_u32(0x01010101U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFFU)
  let r1 = rotl1_v(v2)
  let r5 = rotl5_v(v2)
  let r30 = rotl30_v(v2)
  for l in 0..<4 {
    let x = @simd.i32x4_extract_lane(v2, l)
    assert_eq(@simd.i32x4_extract_lane(r1, l), rotl32(x, 1))
    assert_eq(@simd.i32x4_extract_lane(r5, l), rotl32(x, 5))
    assert_eq(@simd.i32x4_extract_lane(r30, l), rotl32(x, 30))
  }
  let chv = ch_v(v, v2, r1)
  let mjv = maj_v(v, v2, r1)
  for l in 0..<4 {
    let x = @simd.i32x4_extract_lane(v, l)
    let y = @simd.i32x4_extract_lane(v2, l)
    let z = @simd.i32x4_extract_lane(r1, l)
    assert_eq(@simd.i32x4_extract_lane(chv, l), ch(x, y, z))
    assert_eq(@simd.i32x4_extract_lane(mjv, l), maj(x, y, z))
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "fill_schedule_simd matches scalar schedule and preserves scratch canaries" {
  for trial in 0..<120 {
    let off = trial * 7 % 32
    let raw = wb_lcg_bytes(64 + off + 16, (trial + 1).to_uint64() * 12345UL)
    let wbuf = FixedArray::make(352, b'\x5A')
    fill_schedule_simd(wbuf, raw, off)
    for i in 320..<352 {
      assert_eq(wbuf[i], b'\x5A')
    }
    let w_scalar = FixedArray::make(80, 0U)
    fill_schedule_scalar(w_scalar, raw, off)
    let w_ref = wb_ref_schedule(raw, off)
    for t in 0..<80 {
      let got = read_u32_le_fa(wbuf, t * 4)
      assert_eq(got, w_scalar[t])
      assert_eq(got, w_ref[t])
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "V128 schedule block and rounds parity on random non-IV chaining states" {
  let special : FixedArray[UInt32] = [
    0U, 0xFFFFFFFFU, 0x80000000U, 0x7FFFFFFFU, 0xDEADBEEFU,
  ]
  for trial in 0..<200 {
    let raw = wb_lcg_bytes(64 + 32, (trial + 77).to_uint64() * 99991UL)
    let off = trial * 13 % 32
    let st_scalar = FixedArray::make(5, 0U)
    let st_simd = FixedArray::make(5, 0U)
    for j in 0..<5 {
      let word = if trial % 3 == 0 {
        special[j]
      } else {
        wb_read_be32(raw, off + (j * 4 + trial * 7) % 44)
      }
      st_scalar[j] = word
      st_simd[j] = word
    }
    compress_scalar_blocks(st_scalar, raw, off, 1)
    let wbuf = FixedArray::make(336, b'\x00')
    compress_simd_schedule_block(st_simd, raw, off, wbuf)
    assert_eq(st_simd, st_scalar)
    let multi_raw = wb_lcg_bytes(5 * 64 + 32, (trial + 19).to_uint64() * 4243UL)
    let multi_s = st_scalar.copy()
    let multi_v = st_simd.copy()
    compress_scalar_blocks(multi_s, multi_raw, off % 5, 5)
    compress_simd_blocks(multi_v, multi_raw, off % 5, 5)
    assert_eq(multi_v, multi_s)
    compress_scalar_blocks(multi_s, multi_raw, 0, 0)
    compress_simd_blocks(multi_v, multi_raw, 0, 0)
    assert_eq(multi_v, multi_s)
    let w_arr = FixedArray::make(80, 0U)
    fill_schedule_scalar(w_arr, raw, off)
    let h1 = st_scalar.copy()
    let h2 = st_simd.copy()
    for j in 0..<5 {
      h1[j] = special[j]
      h2[j] = special[j]
    }
    rounds80_scalar(h1, w_arr)
    rounds80_from_wbuf(h2, wbuf)
    assert_eq(h2, h1)
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "hash_many_simd4 masked feed-forward parity on extreme length spreads" {
  let patterns : Array[Array[Int32]] = [
    [0, 0, 0, 0],
    [0, 1, 2, 3],
    [0, 10000, 1, 63],
    [10000, 0, 64, 55],
    [56, 55, 120, 119],
    [64, 65, 128, 129],
    [4096, 1, 0, 4097],
    [3, 10000, 7, 9999],
  ]
  for pat in patterns {
    for shift in 0..<4 {
      let n = 13
      let views : Array[BytesView] = []
      let snapshots : Array[Bytes] = []
      let backings : Array[Bytes] = []
      for j in 0..<n {
        let ln = pat[(j + shift) % 4]
        let msg = wb_lcg_bytes(ln, (ln * 37 + j * 101 + shift).to_uint64())
        let off = j * 3 % 16
        let backing = wb_canary_backing(msg, off)
        backings.push(backing)
        snapshots.push(wb_clone_bytes(backing))
        views.push(backing[off:off + ln])
      }
      let out = Array::make(n, b"unset")
      hash_many_simd4(views, out)
      assert_eq(out.length(), n)
      for j in 0..<n {
        assert_eq(out[j].length(), 20)
        assert_eq(out[j], hash(views[j], simd=false))
        assert_eq(out[j], hash(views[j], simd=true))
        assert_true(wb_same_bytes(backings[j], snapshots[j]))
      }
      for i in 0..<n {
        for j in (i + 1)..<n {
          assert_true(!physical_equal(out[i], out[j]))
        }
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "hash_many_simd4 random mixed batches across many groups and tail sizes" {
  for n in [0, 1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 63, 64, 65] {
    let views : Array[BytesView] = []
    let backings : Array[Bytes] = []
    for j in 0..<n {
      let ln = (j * 97 + n * 13) % 1500
      let msg = wb_lcg_bytes(ln, (j * 7919 + n).to_uint64())
      let off = j * 5 % 17
      let backing = wb_canary_backing(msg, off)
      backings.push(backing)
      views.push(backing[off:off + ln])
    }
    let snaps : Array[Bytes] = []
    for b in backings {
      snaps.push(wb_clone_bytes(b))
    }
    let out = Array::make(n, b"")
    hash_many_simd4(views, out)
    assert_eq(out.length(), n)
    for j in 0..<n {
      assert_eq(out[j], hash(views[j], simd=false))
      assert_eq(out[j], hash(views[j], simd=true))
      assert_true(wb_same_bytes(backings[j], snaps[j]))
    }
  }
}
