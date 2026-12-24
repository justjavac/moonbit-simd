///|
test "normalize_initial reduces each 16-bit half modulo 65521" {
  assert_eq(normalize_initial(1U), 1U)
  assert_eq(normalize_initial(0U), 0U)
  assert_eq(normalize_initial(65521U), 0U)
  assert_eq(normalize_initial(65520U), 65520U)
  assert_eq(normalize_initial(0x0000FFFFU), 14U)
  assert_eq(normalize_initial(0xFFFF0000U), 0x000E0000U)
  assert_eq(normalize_initial(0xFFFFFFFFU), 0x000E000EU)
  assert_eq(normalize_initial(0x12345678U), 0x12345678U)
}

///|
test "scalar path and public API agree on all targets" {
  let data = Bytes::makei(20000, i => (i * 37 + 11).to_byte())
  for n in [0, 1, 15, 16, 5551, 5552, 5553, 11104, 19999, 20000] {
    for initial in [0U, 1U, 0xFFFFFFFFU, 65521U, 0x12345678U] {
      let view = data[3:3 + n]
      assert_eq(
        adler32_scalar(initial, view),
        adler32(view, initial~, simd=false),
      )
    }
  }
}

///|
test "private state invariants hold after new, update, reset, and copy" {
  let data = Bytes::makei(17000, i => (i * 13).to_byte())
  for simd in [false, true] {
    let h = Adler32::new(initial=0xFFFFFFFFU, simd~)
    assert_eq(h.s1, 14U)
    assert_eq(h.s2, 14U)
    assert_eq(h.use_simd, simd)
    assert_true(h.s1 < MOD_ADLER)
    assert_true(h.s2 < MOD_ADLER)
    h.update(data[0:12000])
    assert_true(h.s1 < MOD_ADLER)
    assert_true(h.s2 < MOD_ADLER)
    let c = h.copy()
    assert_eq(c.use_simd, simd)
    assert_eq(c.s1, h.s1)
    assert_eq(c.s2, h.s2)
    assert_true(!physical_equal(c, h))
    c.update(data[12000:17000])
    assert_eq(h.s1 < MOD_ADLER, true)
    assert_eq(h.s2 < MOD_ADLER, true)
    h.reset(initial=0x0000FFFFU)
    assert_eq(h.s1, 14U)
    assert_eq(h.s2, 0U)
    assert_eq(h.use_simd, simd)
    h.reset()
    assert_eq(h.s1, 1U)
    assert_eq(h.s2, 0U)
    assert_eq(h.use_simd, simd)
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "sum_u16x8 zero-extends lanes above signed i16 max" {
  let v = @simd.i16x8_const(65535, 32768, 0, 40000, 1, 65535, 32767, 12345)
  let expected = 65535UL +
    32768UL +
    0UL +
    40000UL +
    1UL +
    65535UL +
    32767UL +
    12345UL
  assert_eq(sum_u16x8(v), expected)
  let zero = @simd.i16x8_const(0, 0, 0, 0, 0, 0, 0, 0)
  assert_eq(sum_u16x8(zero), 0UL)
}

///|
#cfg(any(target="native", target="wasm"))
test "adler32_simd and adler32_scalar are bit-identical including direct short calls" {
  let raw = Bytes::makei(40000, i => (i * 197 + (i >> 3)).to_byte())
  let all_ff = Bytes::make(40000, b'\xFF')
  let initials : Array[UInt32] = [
    1U, 0U, 0xFFFFFFFFU, 0x0000FFFFU, 0xFFFF0000U, 0x12345678U, 65520U, 65521U,
  ]
  let lengths : Array[Int32] = []
  for n in 0..<520 {
    lengths.push(n)
  }
  for
    n in [
      255, 256, 257, 511, 512, 513, 1023, 1024, 1025, 4095, 4096, 4097, 5535, 5536,
      5537, 5551, 5552, 5553, 5554, 11007, 11008, 11009, 11104, 11105, 39999,
    ] {
    lengths.push(n)
  }
  for n in lengths {
    for off in [0, 1, 3, 15, 17] {
      let initial = initials[(n + off) % initials.length()]
      let view = raw[off:off + n]
      let sc = adler32_scalar(initial, view)
      let sm = adler32_simd(initial, view)
      assert_eq(sm, sc)
      let ff_view = all_ff[off:off + n]
      assert_eq(
        adler32_simd(initial, ff_view),
        adler32_scalar(initial, ff_view),
      )
      // Dispatch threshold boundary (15 vs 16 bytes) also verified explicitly.
      assert_eq(update_dispatch(initial, view, true), sc)
      assert_eq(update_dispatch(initial, view, false), sc)
    }
  }
}
