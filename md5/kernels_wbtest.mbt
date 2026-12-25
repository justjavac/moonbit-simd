///|

///|
/// Independent RFC 1321 sine-table `K` constants for loop-based reference MD5.
fn wb_k_table() -> FixedArray[UInt32] {
  [
    0xd76aa478U, 0xe8c7b756U, 0x242070dbU, 0xc1bdceeeU, 0xf57c0fafU, 0x4787c62aU,
    0xa8304613U, 0xfd469501U, 0x698098d8U, 0x8b44f7afU, 0xffff5bb1U, 0x895cd7beU,
    0x6b901122U, 0xfd987193U, 0xa679438eU, 0x49b40821U, 0xf61e2562U, 0xc040b340U,
    0x265e5a51U, 0xe9b6c7aaU, 0xd62f105dU, 0x02441453U, 0xd8a1e681U, 0xe7d3fbc8U,
    0x21e1cde6U, 0xc33707d6U, 0xf4d50d87U, 0x455a14edU, 0xa9e3e905U, 0xfcefa3f8U,
    0x676f02d9U, 0x8d2a4c8aU, 0xfffa3942U, 0x8771f681U, 0x6d9d6122U, 0xfde5380cU,
    0xa4beea44U, 0x4bdecfa9U, 0xf6bb4b60U, 0xbebfbc70U, 0x289b7ec6U, 0xeaa127faU,
    0xd4ef3085U, 0x04881d05U, 0xd9d4d039U, 0xe6db99e5U, 0x1fa27cf8U, 0xc4ac5665U,
    0xf4292244U, 0x432aff97U, 0xab9423a7U, 0xfc93a039U, 0x655b59c3U, 0x8f0ccc92U,
    0xffeff47dU, 0x85845dd1U, 0x6fa87e4fU, 0xfe2ce6e0U, 0xa3014314U, 0x4e0811a1U,
    0xf7537e82U, 0xbd3af235U, 0x2ad7d2bbU, 0xeb86d391U,
  ]
}

///|

///|
/// Independent RFC 1321 left-rotation amounts for loop-based reference MD5.
fn wb_shift_table() -> FixedArray[Int32] {
  [
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 5, 9, 14, 20, 5,
    9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16,
    23, 4, 11, 16, 23, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
  ]
}

///|

/// Builds `n` deterministic pattern bytes matching `t_pattern_byte` in tests.

///|
/// Self-contained for the whitebox test package.
fn wb_pattern_bytes(n : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out[i] = ((i * 131 + (i >> 5) * 17 + seed) & 255).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|

/// Advances a wrapping 32-bit LCG state stored in `s[0]` and returns the new state.

///|
/// Caller guarantees `s.length() >= 1`.
fn wb_next_u32(s : Array[UInt32]) -> UInt32 {
  s[0] = s[0] * 1664525U + 1013904223U
  s[0]
}

///|

/// Independent loop-based MD5 compression on 16-word block `m` (length 16).

///

/// Uses canonical RFC boolean expressions `(b & c) | (~b & d)` etc. and a

/// loop over 64 rounds, unlike production's unrolled XOR-form helpers. Mutates

/// `state` in place with feed-forward. Caller guarantees `state.length() == 4`

///|
/// and `m.length() == 16`.
fn wb_ref_compress(state : FixedArray[UInt32], m : FixedArray[UInt32]) -> Unit {
  let kt = wb_k_table()
  let st_shifts = wb_shift_table()
  let mut a = state[0]
  let mut b = state[1]
  let mut c = state[2]
  let mut d = state[3]
  for i in 0..<64 {
    let mut f = 0U
    let mut g = 0
    if i < 16 {
      f = (b & c) | (b.lnot() & d)
      g = i
    } else if i < 32 {
      f = (b & d) | (c & d.lnot())
      g = (5 * i + 1) % 16
    } else if i < 48 {
      f = b ^ c ^ d
      g = (3 * i + 5) % 16
    } else {
      f = c ^ (b | d.lnot())
      g = 7 * i % 16
    }
    let x = a + f + m[g] + kt[i]
    let s = st_shifts[i]
    let rot = (x << s) | (x >> (32 - s))
    let tmp = d
    d = c
    c = b
    b = b + rot
    a = tmp
  }
  state[0] = state[0] + a
  state[1] = state[1] + b
  state[2] = state[2] + c
  state[3] = state[3] + d
}

///|

///|
/// Serializes four `UInt32` state words little-endian into a fresh 16-byte `Bytes`.
fn wb_state_to_bytes(st : FixedArray[UInt32]) -> Bytes {
  let out = FixedArray::make(16, b'\x00')
  for i in 0..<4 {
    for j in 0..<4 {
      out[i * 4 + j] = (st[i] >> (8 * j)).to_byte()
    }
  }
  out.unsafe_reinterpret_as_bytes()
}

///|

/// Independent one-shot MD5 over `msg` using byte assembly and `UInt64` bit length.

///

/// Uses `wb_ref_compress`, byte-at-a-time input decode, explicit byte writes for

/// padding and bit length, and `UInt64` length multiplication. Never uses

///|
/// production compression or padding helpers.
fn wb_ref_one_shot(msg : BytesView) -> Bytes {
  let st = FixedArray::make(4, 0U)
  st[0] = 0x67452301U
  st[1] = 0xEFCDAB89U
  st[2] = 0x98BADCFEU
  st[3] = 0x10325476U
  let n = msg.length()
  let full_blocks = n / 64
  let words = FixedArray::make(16, 0U)
  for b in 0..<full_blocks {
    let base = b * 64
    for k in 0..<16 {
      let o = base + k * 4
      words[k] = msg[o].to_uint() |
        (msg[o + 1].to_uint() << 8) |
        (msg[o + 2].to_uint() << 16) |
        (msg[o + 3].to_uint() << 24)
    }
    wb_ref_compress(st, words)
  }
  let used = n - full_blocks * 64
  let pad = FixedArray::make(128, b'\x00')
  for i in 0..<used {
    pad[i] = msg[full_blocks * 64 + i]
  }
  pad[used] = b'\x80'
  let total = if used < 56 { 64 } else { 128 }
  let bit_len = msg.length().to_uint64() * 8UL
  for j in 0..<8 {
    pad[total - 8 + j] = (bit_len >> (8 * j)).to_byte()
  }
  for b in 0..<(total / 64) {
    for k in 0..<16 {
      let o = b * 64 + k * 4
      words[k] = pad[o].to_uint() |
        (pad[o + 1].to_uint() << 8) |
        (pad[o + 2].to_uint() << 16) |
        (pad[o + 3].to_uint() << 24)
    }
    wb_ref_compress(st, words)
  }
  wb_state_to_bytes(st)
}

///|

/// Independent MD5 finalization from chaining state `st_init` and buffered tail.

///

/// `tail` holds exactly the buffered `used` bytes (`0 <= tail.length() < 64`)

/// and `total_bytes` is the total message byte count (`UInt64`). Computes bit

/// length as `total_bytes * 8UL` modulo `2^64`, pads into 1 or 2 blocks, and

///|
/// compresses via `wb_ref_compress` without touching `st_init` or `tail`.
fn wb_ref_final_digest(
  st_init : FixedArray[UInt32],
  tail : BytesView,
  total_bytes : UInt64,
) -> Bytes {
  let st = st_init.copy()
  let used = tail.length()
  let pad = FixedArray::make(128, b'\x00')
  for i in 0..<used {
    pad[i] = tail[i]
  }
  pad[used] = b'\x80'
  let total = if used < 56 { 64 } else { 128 }
  let bit_len = total_bytes * 8UL
  for j in 0..<8 {
    pad[total - 8 + j] = (bit_len >> (8 * j)).to_byte()
  }
  let words = FixedArray::make(16, 0U)
  for b in 0..<(total / 64) {
    for k in 0..<16 {
      let o = b * 64 + k * 4
      words[k] = pad[o].to_uint() |
        (pad[o + 1].to_uint() << 8) |
        (pad[o + 2].to_uint() << 16) |
        (pad[o + 3].to_uint() << 24)
    }
    wb_ref_compress(st, words)
  }
  wb_state_to_bytes(st)
}

///|

/// Calls `compress_scalar_words` with the first 16 words of `m`.

///|
/// Caller guarantees `state.length() >= 4` and `m.length() >= 16`.
#cfg(any(target="native", target="wasm"))
fn wb_scalar_from_arr(
  state : FixedArray[UInt32],
  m : FixedArray[UInt32],
) -> Unit {
  compress_scalar_words(
    state,
    m[0],
    m[1],
    m[2],
    m[3],
    m[4],
    m[5],
    m[6],
    m[7],
    m[8],
    m[9],
    m[10],
    m[11],
    m[12],
    m[13],
    m[14],
    m[15],
  )
}

///|
test "wb scalar block compression matches independent loop reference" {
  let edge = [
    0U, 1U, 0xFFFFFFFFU, 0x80000000U, 0x7FFFFFFFU, 0xAAAAAAAAU, 0x55555555U,
  ]
  let s_rng = [0x12345678U]
  let st_a = FixedArray::make(4, 0U)
  let st_b = FixedArray::make(4, 0U)
  let m = FixedArray::make(16, 0U)
  for t in 0..<450 {
    if t < edge.length() {
      for i in 0..<4 {
        st_a[i] = edge[(t + i) % edge.length()]
        st_b[i] = st_a[i]
      }
      for k in 0..<16 {
        m[k] = edge[(t + k * 3) % edge.length()]
      }
    } else {
      for i in 0..<4 {
        let v = wb_next_u32(s_rng)
        st_a[i] = v
        st_b[i] = v
      }
      for k in 0..<16 {
        m[k] = wb_next_u32(s_rng)
      }
    }
    compress_scalar_words(
      st_a,
      m[0],
      m[1],
      m[2],
      m[3],
      m[4],
      m[5],
      m[6],
      m[7],
      m[8],
      m[9],
      m[10],
      m[11],
      m[12],
      m[13],
      m[14],
      m[15],
    )
    wb_ref_compress(st_b, m)
    for i in 0..<4 {
      assert_eq(st_a[i], st_b[i])
    }
  }
}

///|
test "wb independent reference one-shot matches public hash" {
  assert_eq(
    wb_ref_one_shot(b""),
    b"\xd4\x1d\x8c\xd9\x8f\x00\xb2\x04\xe9\x80\x09\x98\xec\xf8\x42\x7e",
  )
  assert_eq(
    wb_ref_one_shot(b"abc"),
    b"\x90\x01\x50\x98\x3c\xd2\x4f\xb0\xd6\x96\x3f\x7d\x28\xe1\x7f\x72",
  )
  let backing = FixedArray::make(100000, b'\x00')
  let r = [0xCAFEBABEU]
  for i in 0..<backing.length() {
    backing[i] = (wb_next_u32(r) >> 16).to_byte()
  }
  let bs = backing.unsafe_reinterpret_as_bytes()
  for _t in 0..<400 {
    let n = (wb_next_u32(r) % 3001U).reinterpret_as_int()
    let off = (wb_next_u32(r) % 32U).reinterpret_as_int()
    let view = bs[off:off + n]
    let want = wb_ref_one_shot(view)
    assert_eq(hash(view, simd=false), want)
    assert_eq(hash(view, simd=true), want)
  }
}

///|
test "wb Hasher internal state untouched by digest and deep copy isolation" {
  let backing = FixedArray::make(5000, b'\x00')
  let r = [0x11223344U]
  for i in 0..<backing.length() {
    backing[i] = (wb_next_u32(r) >> 24).to_byte()
  }
  let bs = backing.unsafe_reinterpret_as_bytes()
  for simd in [false, true] {
    let h = Hasher::new(simd~)
    for step in 0..<80 {
      let n = (wb_next_u32(r) % 200U).reinterpret_as_int()
      let off = (wb_next_u32(r) % 32U).reinterpret_as_int()
      h.write(bs[off:off + n])
      assert_true(h.used >= 0 && h.used < 64)
      let h_before = h.h.copy()
      let buf_before = h.buf.copy()
      let used_before = h.used
      let lo_before = h.lo
      let hi_before = h.hi
      let total_bytes = (h.hi.to_uint64() << 32) | h.lo.to_uint64()
      let tail_view = h.buf.unsafe_reinterpret_as_bytes()[0:h.used]
      let want = wb_ref_final_digest(h_before, tail_view, total_bytes)
      assert_eq(h.digest(), want)
      assert_eq(h.digest(), h.digest())
      for i in 0..<4 {
        assert_eq(h.h[i], h_before[i])
      }
      for i in 0..<64 {
        assert_eq(h.buf[i], buf_before[i])
      }
      assert_eq(h.used, used_before)
      assert_eq(h.lo, lo_before)
      assert_eq(h.hi, hi_before)
      let c = h.copy()
      assert_false(physical_equal(h.h, c.h))
      assert_false(physical_equal(h.buf, c.buf))
      assert_eq(c.simd, simd)
      assert_eq(c.used, h.used)
      assert_eq(c.lo, h.lo)
      assert_eq(c.hi, h.hi)
      assert_eq(c.digest(), h.digest())
      c.h[0] = c.h[0] ^ 0xFFFFFFFFU
      c.buf[0] = (c.buf[0].to_uint() ^ 0x55U).to_byte()
      for i in 0..<4 {
        assert_eq(h.h[i], h_before[i])
      }
      for i in 0..<64 {
        assert_eq(h.buf[i], buf_before[i])
      }
      assert_eq(c.simd, simd)
      assert_eq(h.simd, simd)
      if step % 11 == 0 {
        h.reset()
        assert_eq(h.used, 0)
        assert_eq(h.lo, 0U)
        assert_eq(h.hi, 0U)
        assert_eq(h.h[0], 0x67452301U)
        assert_eq(h.h[1], 0xefcdab89U)
        assert_eq(h.h[2], 0x98badcfeU)
        assert_eq(h.h[3], 0x10325476U)
        assert_eq(h.simd, simd)
      }
    }
  }
}

///|
test "wb Hasher UInt32 byte counter carry and modulo 2^64 bit length wrap" {
  let h = Hasher::new(simd=false)
  h.write(wb_pattern_bytes(65, 9))
  h.lo = 0xFFFFFFF0U
  h.hi = 0x12345678U
  h.write(wb_pattern_bytes(32, 77))
  assert_eq(h.lo, 16U)
  assert_eq(h.hi, 0x12345679U)
  assert_eq(h.used, 33)
  let total1 = (h.hi.to_uint64() << 32) | h.lo.to_uint64()
  let want1 = wb_ref_final_digest(
    h.h,
    h.buf.unsafe_reinterpret_as_bytes()[0:h.used],
    total1,
  )
  assert_eq(h.digest(), want1)
  assert_eq(h.digest(), want1)
  let h3 = Hasher::new(simd=true)
  h3.write(b"z")
  h3.lo = 0xFFFFFFFFU
  h3.hi = 7U
  h3.write(b"q")
  assert_eq(h3.lo, 0U)
  assert_eq(h3.hi, 8U)
  let h2 = Hasher::new(simd=true)
  h2.write(wb_pattern_bytes(60, 12))
  assert_eq(h2.used, 60)
  h2.lo = 0xFFFFFFFFU
  h2.hi = 0xFFFFFFFFU
  let total2 = (h2.hi.to_uint64() << 32) | h2.lo.to_uint64()
  assert_eq(total2 * 8UL, 0xFFFFFFFFFFFFFFF8UL)
  let want2 = wb_ref_final_digest(
    h2.h,
    h2.buf.unsafe_reinterpret_as_bytes()[0:h2.used],
    total2,
  )
  assert_eq(h2.digest(), want2)
  assert_eq(h2.hi, 0xFFFFFFFFU)
  assert_eq(h2.lo, 0xFFFFFFFFU)
  assert_eq(h2.used, 60)
}

///|

///|
/// Extracts all four `i32x4` lanes of `v` as a tuple `(lane0, lane1, lane2, lane3)`.
#cfg(any(target="native", target="wasm"))
fn wb_lanes(v : V128) -> (UInt32, UInt32, UInt32, UInt32) {
  (
    @simd.i32x4_extract_lane(v, 0),
    @simd.i32x4_extract_lane(v, 1),
    @simd.i32x4_extract_lane(v, 2),
    @simd.i32x4_extract_lane(v, 3),
  )
}

///|
#cfg(any(target="native", target="wasm"))
test "wb SIMD 4-lane block compression matches scalar per lane over multiple blocks" {
  let zero_v = @simd.i32x4_splat(0U)
  let st_simd = FixedArray::make(4, zero_v)
  let xs = FixedArray::make(16, zero_v)
  let s0 = FixedArray::make(4, 0U)
  let s1 = FixedArray::make(4, 0U)
  let s2 = FixedArray::make(4, 0U)
  let s3 = FixedArray::make(4, 0U)
  let w0 = FixedArray::make(16, 0U)
  let w1 = FixedArray::make(16, 0U)
  let w2 = FixedArray::make(16, 0U)
  let w3 = FixedArray::make(16, 0U)
  let r = [0x7F4A7C15U]
  let special = [0U, 0xFFFFFFFFU, 0x80000000U, 0x7FFFFFFFU]
  for t in 0..<120 {
    for i in 0..<4 {
      if t < 4 {
        s0[i] = special[t]
        s1[i] = special[3 - t]
        s2[i] = 0xFFFFFFFFU
        s3[i] = 0x80000000U
      } else {
        s0[i] = wb_next_u32(r)
        s1[i] = wb_next_u32(r)
        s2[i] = wb_next_u32(r)
        s3[i] = wb_next_u32(r)
      }
    }
    for _b in 0..<5 {
      for k in 0..<16 {
        w0[k] = wb_next_u32(r)
        w1[k] = wb_next_u32(r)
        w2[k] = wb_next_u32(r)
        w3[k] = wb_next_u32(r)
      }
      st_simd[0] = vec4(s0[0], s1[0], s2[0], s3[0])
      st_simd[1] = vec4(s0[1], s1[1], s2[1], s3[1])
      st_simd[2] = vec4(s0[2], s1[2], s2[2], s3[2])
      st_simd[3] = vec4(s0[3], s1[3], s2[3], s3[3])
      for k in 0..<16 {
        xs[k] = vec4(w0[k], w1[k], w2[k], w3[k])
      }
      compress4_simd_into(st_simd, xs)
      wb_scalar_from_arr(s0, w0)
      wb_scalar_from_arr(s1, w1)
      wb_scalar_from_arr(s2, w2)
      wb_scalar_from_arr(s3, w3)
      let (a0, a1, a2, a3) = wb_lanes(st_simd[0])
      let (b0, b1, b2, b3) = wb_lanes(st_simd[1])
      let (c0, c1, c2, c3) = wb_lanes(st_simd[2])
      let (d0, d1, d2, d3) = wb_lanes(st_simd[3])
      assert_eq(a0, s0[0])
      assert_eq(a1, s1[0])
      assert_eq(a2, s2[0])
      assert_eq(a3, s3[0])
      assert_eq(b0, s0[1])
      assert_eq(b1, s1[1])
      assert_eq(b2, s2[1])
      assert_eq(b3, s3[1])
      assert_eq(c0, s0[2])
      assert_eq(c1, s1[2])
      assert_eq(c2, s2[2])
      assert_eq(c3, s3[2])
      assert_eq(d0, s0[3])
      assert_eq(d1, s1[3])
      assert_eq(d2, s2[3])
      assert_eq(d3, s3[3])
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "wb hash_many_simd_fill matches scalar fill and replaces all slot sentinels" {
  let backing = FixedArray::make(100000, b'\x00')
  let r = [0x2468ACE0U]
  for i in 0..<backing.length() {
    backing[i] = (wb_next_u32(r) >> 16).to_byte()
  }
  let bs = backing.unsafe_reinterpret_as_bytes()
  let sentinel = b"sentinel-placeholder-not-a-digest"
  let pool = [
    0, 1, 2, 55, 56, 63, 64, 65, 119, 120, 121, 127, 128, 500, 1024, 1025, 3000,
  ]
  let counts = [0, 1, 2, 3, 4, 5, 6, 7, 8, 13, 64, 65]
  for n in counts {
    let inputs : Array[BytesView] = []
    for j in 0..<n {
      let ln = pool[(j * 7 + n) % pool.length()]
      let off = (j * 13 + n) % 32
      inputs.push(bs[off:off + ln])
    }
    let out_simd : Array[Bytes] = Array::make(n, sentinel)
    let out_scal : Array[Bytes] = Array::make(n, sentinel)
    hash_many_simd_fill(inputs, out_simd)
    hash_many_scalar_fill(inputs, out_scal)
    assert_eq(out_simd.length(), n)
    for j in 0..<n {
      assert_eq(out_simd[j].length(), 16)
      assert_false(physical_equal(out_simd[j], sentinel))
      assert_eq(out_simd[j], out_scal[j])
      assert_eq(out_simd[j], hash(inputs[j], simd=false))
      assert_eq(out_simd[j], hash(inputs[j], simd=true))
    }
  }
}
