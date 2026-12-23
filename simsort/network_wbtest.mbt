///|
#cfg(any(target="native", target="wasm"))
struct NetTestRng {
  mut s : UInt64
}

///|
#cfg(any(target="native", target="wasm"))
fn NetTestRng::next_u32(self : NetTestRng) -> UInt32 {
  self.s = self.s * 6364136223846793005UL + 1442695040888963407UL
  (self.s >> 32).to_uint()
}

///|
#cfg(target="native")
fn test_perm_swap2(v : V128) -> V128 {
  @simd.v128_or_(@simd.i64x2_shl(v, 32), @simd.i64x2_shr_u(v, 32))
}

///|
#cfg(target="wasm")
fn test_perm_swap2(v : V128) -> V128 {
  @simd.i8x16_shuffle(
    v, v, 4, 5, 6, 7, 0, 1, 2, 3, 12, 13, 14, 15, 8, 9, 10, 11,
  )
}

///|
#cfg(target="native")
fn test_perm_rev4(v : V128) -> V128 {
  v128_from_u64(
    (v128_high_u64(v) >> 32) | (v128_high_u64(v) << 32),
    (v128_low_u64(v) >> 32) | (v128_low_u64(v) << 32),
  )
}

///|
#cfg(target="wasm")
fn test_perm_rev4(v : V128) -> V128 {
  @simd.i8x16_shuffle(
    v, v, 12, 13, 14, 15, 8, 9, 10, 11, 4, 5, 6, 7, 0, 1, 2, 3,
  )
}

///|
/// Test port of `sort_reg_4lanes` from `xss-reg-networks.hpp` using `cmp_merge`
/// (mask bit 1 -> max, 0 -> min) with masks `0xA`, `0xC`, `0xA`.
#cfg(any(target="native", target="wasm"))
fn test_sort_reg_4(v : V128) -> V128 {
  let m_a = @simd.i32x4_const(0U, 0xFFFFFFFFU, 0U, 0xFFFFFFFFU)
  let m_c = @simd.i32x4_const(0U, 0U, 0xFFFFFFFFU, 0xFFFFFFFFU)
  let r1 = test_perm_swap2(v)
  let mn1 = @simd.i32x4_min_s(v, r1)
  let mx1 = @simd.i32x4_max_s(v, r1)
  let v1 = @simd.v128_bitselect(mx1, mn1, m_a)
  let r2 = test_perm_rev4(v1)
  let mn2 = @simd.i32x4_min_s(v1, r2)
  let mx2 = @simd.i32x4_max_s(v1, r2)
  let v2 = @simd.v128_bitselect(mx2, mn2, m_c)
  let r3 = test_perm_swap2(v2)
  let mn3 = @simd.i32x4_min_s(v2, r3)
  let mx3 = @simd.i32x4_max_s(v2, r3)
  @simd.v128_bitselect(mx3, mn3, m_a)
}

///|
#cfg(any(target="native", target="wasm"))
fn lane_i32(v : V128, lane : Int32) -> Int32 {
  match lane {
    0 => @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
    1 => @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
    2 => @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
    _ => @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "vector register 4-lane sort network matches reference" {
  let rng : NetTestRng = { s: 0x123456789abcdef0UL, }
  for trial in 0..<2000 {
    let mut v = v128_from_u64(
      rng.next_u32().to_uint64() | (rng.next_u32().to_uint64() << 32),
      rng.next_u32().to_uint64() | (rng.next_u32().to_uint64() << 32),
    )
    if trial % 7 == 0 {
      let special : FixedArray[UInt32] = [
        0x80000000U, 0x7FFFFFFFU, 0U, 0xFFFFFFFFU, 1U, 0x80000001U,
      ]
      v = v128_from_u64(
        special[trial % 6].to_uint64() |
        (special[(trial + 1) % 6].to_uint64() << 32),
        special[(trial + 2) % 6].to_uint64() |
        (special[(trial + 3) % 6].to_uint64() << 32),
      )
    }
    let out = test_sort_reg_4(v)
    let arr = [
      lane_i32(out, 0),
      lane_i32(out, 1),
      lane_i32(out, 2),
      lane_i32(out, 3),
    ]
    let expected = [
      lane_i32(v, 0),
      lane_i32(v, 1),
      lane_i32(v, 2),
      lane_i32(v, 3),
    ]
    expected.sort()
    assert_eq(arr, expected)
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "straight-line block networks match core sort for i32 and u32" {
  let rng : NetTestRng = { s: 0xdeadbeefcafebabeUL, }
  for n in [16, 32, 64, 128] {
    let run_i32 : (Array[Int32], Int32) -> Unit = match n {
      16 => (a, o) => net_i32_b16(a, o)
      32 => (a, o) => net_i32_b32(a, o)
      64 => (a, o) => net_i32_b64(a, o)
      _ => (a, o) => net_i32_b128(a, o)
    }
    let run_u32 : (Array[UInt32], Int32) -> Unit = match n {
      16 => (a, o) => net_u32_b16(a, o)
      32 => (a, o) => net_u32_b32(a, o)
      64 => (a, o) => net_u32_b64(a, o)
      _ => (a, o) => net_u32_b128(a, o)
    }
    for trial in 0..<300 {
      let guard0 = -777777 + trial
      let buf_len = n + 9
      let a = Array::makei(n, i => {
        match trial % 8 {
          0 => rng.next_u32().reinterpret_as_int()
          1 => (rng.next_u32() % 5U).reinterpret_as_int()
          2 => 0x7FFFFFFF
          3 => -0x80000000
          4 => (rng.next_u32() % 2U).reinterpret_as_int() * 0x7FFFFFFF
          5 => (i * 37 - trial) * 13
          6 => -rng.next_u32().reinterpret_as_int().abs()
          _ => if i % 3 == 0 { 0x7FFFFFFF } else { -0x80000000 }
        }
      })
      let expected = Array::makei(n, i => a[i])
      expected.sort()
      let guarded = Array::make(buf_len, guard0)
      for i in 0..<n {
        guarded[i + 1] = a[i]
      }
      run_i32(guarded, 1)
      assert_eq(guarded[0], guard0)
      assert_eq(guarded[n + 1], guard0)
      assert_eq(guarded[n + 8], guard0)
      for i in 0..<n {
        assert_eq(guarded[i + 1], expected[i])
      }
      let ua = Array::makei(n, i => a[i].reinterpret_as_uint())
      let uexpected = Array::makei(n, i => ua[i])
      uexpected.sort()
      let uguard = Array::make(buf_len, 0xDEADBEEFU)
      for i in 0..<n {
        uguard[i + 1] = ua[i]
      }
      run_u32(uguard, 1)
      assert_eq(uguard[0], 0xDEADBEEFU)
      assert_eq(uguard[n + 1], 0xDEADBEEFU)
      assert_eq(uguard[n + 8], 0xDEADBEEFU)
      for i in 0..<n {
        assert_eq(uguard[i + 1], uexpected[i])
      }
    }
  }
  let edge : FixedArray[UInt32] = [
    0U, 1U, 2U, 0x7FFFFFFEU, 0x7FFFFFFFU, 0x80000000U, 0x80000001U, 0xFFFFFFFEU,
    0xFFFFFFFFU,
  ]
  for trial in 0..<200 {
    let n = 32
    let uguard = Array::make(n, 0U)
    for i in 0..<n {
      uguard[i] = edge[(trial * 7 + i * 3 + i * i) % edge.length()]
    }
    if trial % 2 == 0 {
      net_u32_b32(uguard, 0)
      for i in 1..<n {
        assert_true(uguard[i - 1] <= uguard[i])
      }
    } else {
      net_u32_b16(uguard, 0)
      net_u32_b16(uguard, 16)
      for i in 1..<16 {
        assert_true(uguard[i - 1] <= uguard[i])
        assert_true(uguard[15 + i] <= uguard[16 + i])
      }
    }
  }
}
