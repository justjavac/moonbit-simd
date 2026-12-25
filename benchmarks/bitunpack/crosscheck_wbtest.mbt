// Differential checks between justjavac/bitunpack and superbigcup325/colenc/primitives
// (`bit_pack` and `bit_unpack`) on all 4 backends. Pure MoonBit comparators.

///|
/// Deterministic xorshift64 PRNG for cross-package differential inputs.
fn cross_rng(seed : UInt64) -> () -> UInt64 {
  let mut s = if seed == 0UL { 0x9E3779B97F4A7C15UL } else { seed }
  () => {
    s = s ^ (s << 13)
    s = s ^ (s >> 7)
    s = s ^ (s << 17)
    s
  }
}

///|
/// Wraps `packed` in fresh backing `Bytes` with prefix and suffix filler bytes.
fn cross_wrap(packed : Bytes, prefix_len : Int32, suffix_len : Int32) -> Bytes {
  let plen = packed.length()
  let out = FixedArray::make(prefix_len + plen + suffix_len, b'\x00')
  for i in 0..<prefix_len {
    out.unsafe_set(i, ((i * 41 + 0x6D) & 0xFF).to_byte())
  }
  for i in 0..<plen {
    out.unsafe_set(prefix_len + i, packed.unsafe_get(i))
  }
  for i in 0..<suffix_len {
    out.unsafe_set(prefix_len + plen + i, ((i * 97 + 0xB3) & 0xFF).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Formats ours raised `BitUnpackError` (or output length on success) into a
/// canonical signature string comparable with `colenc` `PrimitivesError`.
fn our_unpack_sig(
  data : BytesView,
  bit_width : Int32,
  count : Int32,
  max_values : Int32,
) -> String {
  try {
    let r = @bitunpack.unpack(data, bit_width, count, max_values~)
    "ok:\{r.length()}"
  } catch {
    @bitunpack.BitUnpackError::InvalidBitWidth(width=w) => "bw:\{w}"
    @bitunpack.BitUnpackError::InvalidCount(count=c) => "cnt:\{c}"
    @bitunpack.BitUnpackError::TooManyValues(count=c, max_values=m) =>
      "tmv:\{c}:\{m}"
    @bitunpack.BitUnpackError::Truncated(needed=n, available=a) =>
      "tr:\{n}:\{a}"
  }
}

///|
/// Formats `colenc` `bit_unpack` outcome into the same canonical signature.
fn colp_unpack_sig(
  data : BytesView,
  bit_width : Int32,
  count : Int32,
  max_values : Int32,
) -> String {
  try {
    let r = @colp.bit_unpack(data, bit_width, count, max_values~)
    "ok:\{r.length()}"
  } catch {
    @colp.PrimitivesError::InvalidBitWidth(w) => "bw:\{w}"
    @colp.PrimitivesError::InvalidCount(c) => "cnt:\{c}"
    @colp.PrimitivesError::TooManyValues(c, m) => "tmv:\{c}:\{m}"
    @colp.PrimitivesError::Truncated(_, need, avail) => "tr:\{need}:\{avail}"
    @colp.PrimitivesError::InvalidVarint(v) => "iv:\{v}"
  }
}

///|
test "colenc bit_pack output unpacks identically by ours and colenc" {
  let counts : Array[Int32] = [
    0, 1, 2, 3, 7, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 255, 1000,
    4096,
  ]
  let offsets : Array[Int32] = [0, 1, 2, 3, 5, 7, 8, 15, 16, 31]
  for w in 0..<=32 {
    let mask = (1UL << w) - 1UL
    for count in counts {
      let rng = cross_rng(w.to_uint64() * 0x100000001B3UL + count.to_uint64())
      let raw_values = Array::make(count, 0L)
      let expected = Array::make(count, 0L)
      for i in 0..<count {
        // Include garbage bits above width to verify bit_pack masks values too.
        let raw = (rng() ^ (i.to_uint64() * 0x9E3779B97F4A7C15UL)).reinterpret_as_int64()
        raw_values[i] = raw
        expected[i] = (raw.reinterpret_as_uint64() & mask).reinterpret_as_int64()
      }
      let buf = @buffer.Buffer()
      try! @colp.bit_pack(raw_values[:], w, buf)
      let packed = buf.to_bytes()
      let need = ((count.to_int64() * w.to_int64() + 7L) / 8L).to_int()
      assert_eq(packed.length(), need)
      for off in offsets {
        let exact_backing = cross_wrap(packed, off, 0)
        let exact_view : BytesView = exact_backing[off:off + need]
        let c_exact = try! @colp.bit_unpack(exact_view, w, count)
        assert_eq(c_exact, expected)
        assert_eq(
          try! @bitunpack.unpack(exact_view, w, count, simd=false),
          c_exact,
        )
        assert_eq(
          try! @bitunpack.unpack(exact_view, w, count, simd=true),
          c_exact,
        )
        let wide_backing = cross_wrap(packed, off, 19)
        let wide_view : BytesView = wide_backing[off:off + need + 11]
        let c_wide = try! @colp.bit_unpack(wide_view, w, count)
        assert_eq(c_wide, expected)
        assert_eq(
          try! @bitunpack.unpack(wide_view, w, count, simd=false),
          c_wide,
        )
        assert_eq(
          try! @bitunpack.unpack(wide_view, w, count, simd=true),
          c_wide,
        )
      }
    }
  }
}

///|
test "colenc bit_unpack agrees on random packed bytes and dirty tail bits" {
  let counts : Array[Int32] = [
    0, 1, 2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129,
    500, 1023, 1024, 1025,
  ]
  for w in 0..<=32 {
    for count in counts {
      let need = ((count.to_int64() * w.to_int64() + 7L) / 8L).to_int()
      let rng = cross_rng(w.to_uint64() * 65599UL + count.to_uint64() + 17UL)
      let raw = FixedArray::make(need + 64, b'\x00')
      for i in 0..<raw.length() {
        raw.unsafe_set(i, (rng() & 0xFFUL).to_byte())
      }
      if need > 0 {
        // Set unused high bits of final logical byte to 1 to test masking.
        raw.unsafe_set(13 + need - 1, 0xFF)
      }
      let backing = raw.unsafe_reinterpret_as_bytes()
      let exact_view : BytesView = backing[13:13 + need]
      let extra_view : BytesView = backing[13:13 + need + 7]
      let c1 = try! @colp.bit_unpack(exact_view, w, count)
      assert_eq(try! @bitunpack.unpack(exact_view, w, count, simd=false), c1)
      assert_eq(try! @bitunpack.unpack(exact_view, w, count, simd=true), c1)
      let c2 = try! @colp.bit_unpack(extra_view, w, count)
      assert_eq(try! @bitunpack.unpack(extra_view, w, count, simd=false), c2)
      assert_eq(try! @bitunpack.unpack(extra_view, w, count, simd=true), c2)
    }
  }
}

///|
test "large counts match colenc bit_unpack on benchmark widths" {
  for
    pair in [
      (262144, 13),
      (262144, 32),
      (262143, 17),
      (262145, 31),
      (65537, 12),
    ] {
    let (count, w) = pair
    let need = ((count.to_int64() * w.to_int64() + 7L) / 8L).to_int()
    let packed = FixedArray::make(need + 8, b'\x00')
    let mut s = 0xDEADBEEFCAFEBABEUL
    for i in 0..<packed.length() {
      s = s ^ (s << 13)
      s = s ^ (s >> 7)
      s = s ^ (s << 17)
      packed.unsafe_set(i, (s & 0xFFUL).to_byte())
    }
    let backing = packed.unsafe_reinterpret_as_bytes()
    for off in [0, 1, 3, 7] {
      let view : BytesView = backing[off:off + need]
      let want = try! @colp.bit_unpack(view, w, count)
      assert_eq(try! @bitunpack.unpack(view, w, count, simd=false), want)
      assert_eq(try! @bitunpack.unpack(view, w, count, simd=true), want)
    }
  }
}

///|
test "ours and colenc share error variants fields and precedence on 0..32" {
  let backing = cross_wrap(
    FixedArray::make(32, b'\xFF').unsafe_reinterpret_as_bytes(),
    4,
    4,
  )
  let widths : Array[Int32] = [-2, -1, 0, 1, 7, 12, 32]
  let counts : Array[Int32] = [-3, -1, 0, 1, 5, 20]
  let caps : Array[Int32] = [-2, -1, 0, 3, 10]
  let lens : Array[Int32] = [0, 1, 2, 5, 20]
  for w in widths {
    for count in counts {
      for cap in caps {
        for len in lens {
          for off in [0, 4] {
            let view : BytesView = backing[off:off + len]
            assert_eq(
              our_unpack_sig(view, w, count, cap),
              colp_unpack_sig(view, w, count, cap),
            )
          }
        }
      }
    }
  }
}

///|
test "widths above 32 are intentionally rejected while colenc accepts up to 64" {
  let data : BytesView = b"\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF"
  for w in [33, 40, 56, 63, 64] {
    assert_eq(capture_error_variant(data, w), "InvalidBitWidth(\{w})")
    // colenc decodes them without error (demonstrates supported range boundary).
    let colp_res = try! @colp.bit_unpack(data, w, 1)
    assert_eq(colp_res.length(), 1)
  }
}

///|
/// Returns short variant tag for invalid bit width check.
fn capture_error_variant(data : BytesView, w : Int32) -> String {
  try {
    let _ = @bitunpack.unpack(data, w, 1)
    "ok"
  } catch {
    @bitunpack.BitUnpackError::InvalidBitWidth(width~) =>
      "InvalidBitWidth(\{width})"
    _ => "other"
  }
}
