// Target-gated to `native` and `wasm` via `moon.pkg` `options(targets)`.

///|
test "whitebox slot SIMD kernel fills every slot exactly for widths 1..32" {
  let counts : Array[Int32] = []
  for c in 0..<=135 {
    counts.push(c)
  }
  for
    c in [
      191, 192, 193, 255, 256, 257, 511, 512, 513, 1000, 1023, 1024, 1025, 4096,
    ] {
    counts.push(c)
  }
  let offsets : Array[Int32] = [0, 1, 2, 3, 7, 15, 16, 31]
  for w in 1..<=32 {
    assert_eq(slot_cycle(w), 8 / gcd_i32(w, 8))
    for count in counts {
      let values = wb_make_values(
        w,
        count,
        (w * 100003 + count * 97 + 11).to_uint64(),
      )
      let packed = wb_ref_pack(values, w)
      let need = packed.length()
      for off in offsets {
        // Exact-end view with zero trailing slack bytes after view end.
        let backing = wb_wrap(packed, off, 0)
        let view : BytesView = backing[off:off + need]
        let out = Array::make(count, -1L)
        unpack_slot_simd(view, w, count, need, out)
        assert_eq(out, values)
        assert_eq(unpack_impl(view, w, count, need, true), values)
        assert_eq(unpack_impl(view, w, count, need, false), values)
        // Canary-suffix view plus trailing bytes inside view (must be ignored).
        let wide_backing = wb_wrap(packed, off, 19)
        let wide_view : BytesView = wide_backing[off:off + need + 11]
        let out2 = Array::make(count, -7L)
        unpack_slot_simd(wide_view, w, count, need, out2)
        assert_eq(out2, values)
      }
    }
  }
}

///|
test "whitebox SIMD dispatch honors simd flag and short-input threshold" {
  assert_eq(MIN_SIMD_COUNT, 64)
  for w in [1, 3, 5, 12, 13, 21, 24, 31] {
    let count = MIN_SIMD_COUNT + 37
    let values = wb_make_values(w, count, w.to_uint64() + 999UL)
    let packed = wb_ref_pack(values, w)
    let need = packed.length()
    let backing = wb_wrap(packed, 3, 0)
    let view : BytesView = backing[3:3 + need]
    assert_eq(unpack_impl(view, w, count, need, true), values)
    assert_eq(unpack_impl(view, w, count, need, false), values)
  }
}

///|
/// Greatest common divisor helper for checking `slot_cycle` period property.
fn gcd_i32(a : Int32, b : Int32) -> Int32 {
  let mut x = a
  let mut y = b
  while y != 0 {
    let t = x % y
    x = y
    y = t
  }
  x
}
