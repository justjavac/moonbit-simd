///|
/// White-box PRNG for internal kernel tests.
struct WbRng {
  mut s : UInt64
}

///|
/// Next pseudo-random `UInt32` from LCG state.
fn WbRng::next_u32(self : WbRng) -> UInt32 {
  self.s = self.s * 6364136223846793005UL + 1442695040888963407UL
  (self.s >> 32).to_uint()
}

///|
/// White-box `Int32` clone helper.
fn wb_copy_i32(a : Array[Int32]) -> Array[Int32] {
  Array::makei(a.length(), i => a.unsafe_get(i))
}

///|
/// White-box `UInt32` clone helper.
fn wb_copy_u32(a : Array[UInt32]) -> Array[UInt32] {
  Array::makei(a.length(), i => a.unsafe_get(i))
}

///|
test "wb insertion sort and copy_range keep guards outside subrange" {
  let rng : WbRng = { s: 0x1234ABCDUL, }
  for start in [0, 1, 3, 7] {
    for len in [0, 1, 2, 3, 4, 5, 15, 16, 17, 31, 33] {
      let end = start + len
      let n = end + 5
      let guard_v = 0x13572468
      let buf = Array::make(n, guard_v)
      for i in start..<end {
        buf[i] = rng.next_u32().reinterpret_as_int()
      }
      let sub = Array::makei(len, i => buf[start + i])
      let expected_sub = wb_copy_i32(sub)
      expected_sub.sort()
      insertion_sort_i32(buf, start, end)
      for i in 0..<n {
        if i < start || i >= end {
          assert_eq(buf[i], guard_v)
        } else {
          assert_eq(buf[i], expected_sub[i - start])
        }
      }
      let ubuf = Array::make(n, 0xDEADBEEFU)
      for i in start..<end {
        ubuf[i] = rng.next_u32()
      }
      let usub = Array::makei(len, i => ubuf[start + i])
      let uexp = wb_copy_u32(usub)
      uexp.sort()
      insertion_sort_u32(ubuf, start, end)
      for i in 0..<n {
        if i < start || i >= end {
          assert_eq(ubuf[i], 0xDEADBEEFU)
        } else {
          assert_eq(ubuf[i], uexp[i - start])
        }
      }
      let src = Array::makei(n, i => i * 11)
      let dst = Array::make(n, -1)
      let dst_u = Array::make(n, 0U)
      let src_u = Array::makei(n, i => (i * 17).reinterpret_as_uint())
      copy_range_i32(src, dst, start, end)
      copy_range_u32(src_u, dst_u, start, end)
      for i in 0..<n {
        if i >= start && i < end {
          assert_eq(dst[i], src[i])
          assert_eq(dst_u[i], src_u[i])
        } else {
          assert_eq(dst[i], -1)
          assert_eq(dst_u[i], 0U)
        }
      }
    }
  }
}

///|
test "wb order_check handles asc desc duplicates extremes and unsorted" {
  let asc_cases = [
    Array::make(0, 0),
    [5],
    [1, 2, 3, 4, 5],
    [1, 1, 2, 2, 2, 3, 3],
    [0x80000000U.reinterpret_as_int(), -1, 0, 1, 0x7FFFFFFF],
  ]
  for input in asc_cases {
    let a = wb_copy_i32(input)
    assert_eq(order_check_i32(a), 1)
    assert_eq(a, input)
  }
  let desc_cases = [
    ([9, 7, 5, 3, 1], [1, 3, 5, 7, 9]),
    ([5, 5, 4, 3, 3, 1, 1], [1, 1, 3, 3, 4, 5, 5]),
    (
      [0x7FFFFFFF, 0, -1, 0x80000000U.reinterpret_as_int()],
      [0x80000000U.reinterpret_as_int(), -1, 0, 0x7FFFFFFF],
    ),
  ]
  for (input, rev_expected) in desc_cases {
    let a = wb_copy_i32(input)
    assert_eq(order_check_i32(a), 2)
    assert_eq(a, rev_expected)
  }
  let unsorted_cases = [
    [2, 1, 3],
    [3, 1, 2],
    [5, 4, 3, 10],
    [10, 8, 6, 4, 5],
    [1, 3, 2, 0],
  ]
  for input in unsorted_cases {
    let a = wb_copy_i32(input)
    assert_eq(order_check_i32(a), 0)
    assert_eq(a, input)
  }
  // UInt32 checks including unsigned wrap-looking values.
  let uasc = [
    Array::make(0, 0U),
    [0U],
    [0U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFFU],
    [0U, 0U, 1U, 1U],
  ]
  for input in uasc {
    let a = wb_copy_u32(input)
    assert_eq(order_check_u32(a), 1)
    assert_eq(a, input)
  }
  let udesc = [
    [0xFFFFFFFFU, 0x80000000U, 0x7FFFFFFFU, 1U, 0U],
    [5U, 5U, 4U, 4U, 3U],
  ]
  for input in udesc {
    let a = wb_copy_u32(input)
    assert_eq(order_check_u32(a), 2)
    for i in 1..<a.length() {
      assert_true(a[i - 1] <= a[i])
    }
  }
  for input in [[0U, 0xFFFFFFFFU, 1U], [0x80000000U, 0x7FFFFFFFU, 0xFFFFFFFFU]] {
    let a = wb_copy_u32(input)
    assert_eq(order_check_u32(a), 0)
    assert_eq(a, input)
  }
}

///|
/// Independent textbook two-pointer merge of one bottom-up pass (signed `Int32`),
/// merging `src` runs of `width` into sorted runs of `2 * width` in `expected`.
fn ref_merge_pass_i32(
  src : Array[Int32],
  n : Int32,
  width : Int32,
) -> Array[Int32] {
  let dst = Array::make(n, 0)
  let mut i = 0
  while i < n {
    let left_end = if i + width < n { i + width } else { n }
    let right_end = if left_end + width < n { left_end + width } else { n }
    let mut a = i
    let mut b = left_end
    let mut k = i
    while a < left_end || b < right_end {
      if b >= right_end || (a < left_end && src[a] <= src[b]) {
        dst[k] = src[a]
        a = a + 1
      } else {
        dst[k] = src[b]
        b = b + 1
      }
      k = k + 1
    }
    i = i + 2 * width
  }
  dst
}

///|
/// Independent textbook two-pointer merge of one pass for `UInt32` unsigned order.
fn ref_merge_pass_u32(
  src : Array[UInt32],
  n : Int32,
  width : Int32,
) -> Array[UInt32] {
  let dst = Array::make(n, 0U)
  let mut i = 0
  while i < n {
    let left_end = if i + width < n { i + width } else { n }
    let right_end = if left_end + width < n { left_end + width } else { n }
    let mut a = i
    let mut b = left_end
    let mut k = i
    while a < left_end || b < right_end {
      if b >= right_end || (a < left_end && src[a] <= src[b]) {
        dst[k] = src[a]
        a = a + 1
      } else {
        dst[k] = src[b]
        b = b + 1
      }
      k = k + 1
    }
    i = i + 2 * width
  }
  dst
}

///|
test "wb merge_pass branchy and cmov exact without sentinels and flags" {
  let rng : WbRng = { s: 0xABCDEF0123456789UL, }
  for width in [1, 2, 4, 16, 32, 64] {
    for
      n in [
        0,
        1,
        width - 1,
        width,
        width + 1,
        2 * width - 1,
        2 * width,
        2 * width + 3,
        3 * width,
        5 * width + 1,
      ] {
      if n < 0 {
        continue
      }
      let src = Array::make(n, 0)
      let mut i = 0
      while i < n {
        let run_end = if i + width < n { i + width } else { n }
        for k in i..<run_end {
          let mode = n % 4
          src[k] = match mode {
            0 => rng.next_u32().reinterpret_as_int()
            1 => (rng.next_u32() % 3U).reinterpret_as_int() - 1
            2 =>
              if k % 5 == 0 {
                0x7FFFFFFF
              } else {
                0x80000000U.reinterpret_as_int()
              }
            _ => k % 7 - 3
          }
        }
        insertion_sort_i32(src, i, run_end)
        i = i + width
      }
      let expected = ref_merge_pass_i32(src, n, width)
      // Independent expected all_ordered flag over pairs with left_end < n.
      let mut expected_flag = true
      let mut p = width
      while p < n {
        if src[p - 1] > src[p] {
          expected_flag = false
          break
        }
        p = p + width
      }
      for cmov in [false, true] {
        let dst = Array::make(n, -77777777)
        let got_flag = merge_pass_i32(src, dst, n, width, cmov)
        assert_eq(got_flag, expected_flag)
        assert_eq(dst, expected)
      }
      let usrc = Array::make(n, 0U)
      let mut ui = 0
      while ui < n {
        let run_end = if ui + width < n { ui + width } else { n }
        for k in ui..<run_end {
          usrc[k] = match n % 3 {
            0 => rng.next_u32()
            1 => rng.next_u32() % 3U
            _ => if k % 2 == 0 { 0x7FFFFFFFU } else { 0x80000000U }
          }
        }
        insertion_sort_u32(usrc, ui, run_end)
        ui = ui + width
      }
      let uexp = ref_merge_pass_u32(usrc, n, width)
      for cmov in [false, true] {
        let udst = Array::make(n, 123456789U)
        let _ = merge_pass_u32(usrc, udst, n, width, cmov)
        assert_eq(udst, uexp)
      }
    }
  }
}

///|
test "wb merge_runs_bottom exact over pre-sorted runs of varied widths" {
  let rng : WbRng = { s: 0xFEDCBA9876543210UL, }
  for
    n in [0, 1, 2, 15, 16, 17, 31, 33, 63, 64, 65, 127, 128, 129, 255, 257, 500] {
    for width in [1, 2, 3, 7, 16, 32, 64, 128, n, n + 1] {
      let w = if width < 1 { 1 } else { width }
      let data = Array::make(n, 0)
      for i in 0..<n {
        data[i] = if i % 3 == 0 {
          (rng.next_u32() % 4U).reinterpret_as_int()
        } else if i % 5 == 0 {
          0x80000000U.reinterpret_as_int()
        } else {
          rng.next_u32().reinterpret_as_int()
        }
      }
      let mut s = 0
      while s < n {
        insertion_sort_i32(data, s, if s + w < n { s + w } else { n })
        s = s + w
      }
      let expected = wb_copy_i32(data)
      expected.sort()
      for cmov in [false, true] {
        let d = wb_copy_i32(data)
        merge_runs_bottom_i32(d, n, w, cmov)
        assert_eq(d, expected)
      }
      let ud = Array::makei(n, i => data[i].reinterpret_as_uint())
      let mut us = 0
      while us < n {
        let uend = if us + w < n { us + w } else { n }
        insertion_sort_u32(ud, us, uend)
        us = us + w
      }
      let ue = wb_copy_u32(ud)
      ue.sort()
      for cmov in [false, true] {
        let d = wb_copy_u32(ud)
        merge_runs_bottom_u32(d, n, w, cmov)
        assert_eq(d, ue)
      }
    }
  }
  // Already globally ordered pre-sorted runs exercise ordered early break.
  let ordered = Array::makei(333, i => i - 100)
  merge_runs_bottom_i32(ordered, 333, 16, true)
  assert_eq(ordered, Array::makei(333, i => i - 100))
  merge_runs_bottom_i32(ordered, 333, 16, false)
  assert_eq(ordered, Array::makei(333, i => i - 100))
}

///|
test "wb scalar_sort_i32 and scalar_sort_u32 match core sort directly" {
  let rng : WbRng = { s: 0x2468ACE013579BDFUL, }
  for
    n in [0, 1, 2, 15, 16, 17, 23, 24, 25, 31, 32, 48, 64, 129, 257, 1024, 4097] {
    for mode in 0..<7 {
      let a = Array::makei(n, i => {
        match mode {
          0 => rng.next_u32().reinterpret_as_int()
          1 => i
          2 => n - i
          3 => (rng.next_u32() % 2U).reinterpret_as_int()
          4 => (rng.next_u32() % 16U).reinterpret_as_int() - 8
          5 =>
            if i % 2 == 0 {
              0x7FFFFFFF
            } else {
              0x80000000U.reinterpret_as_int()
            }
          _ => i / 2
        }
      })
      let e = wb_copy_i32(a)
      e.sort()
      scalar_sort_i32(a)
      assert_eq(a, e)
      let u = Array::makei(n, _ => {
        rng.next_u32() % (if mode % 2 == 0 { 0xFFFFFFFFU } else { 7U })
      })
      let ue = wb_copy_u32(u)
      ue.sort()
      scalar_sort_u32(u)
      assert_eq(u, ue)
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "wb net_blocks and pick_block_size internal block dispatch" {
  let rng : WbRng = { s: 0x13579BDF2468ACE0UL, }
  for b in [16, 32, 64, 128] {
    for mult in [0, 1, 2, 4] {
      let full = b * mult
      let n = 4 * b + 7
      let data = Array::makei(n, _ => rng.next_u32().reinterpret_as_int())
      let tail_guard = Array::makei(n - full, i => data[full + i])
      net_blocks_i32(data, full, b)
      for i in full..<n {
        assert_eq(data[i], tail_guard[i - full])
      }
      for k in 0..<mult {
        for j in 1..<b {
          assert_true(data[k * b + j - 1] <= data[k * b + j])
        }
      }
      let ud = Array::makei(n, _ => rng.next_u32())
      let ug = Array::makei(n - full, i => ud[full + i])
      net_blocks_u32(ud, full, b)
      for i in full..<n {
        assert_eq(ud[i], ug[i - full])
      }
      for k in 0..<mult {
        for j in 1..<b {
          assert_true(ud[k * b + j - 1] <= ud[k * b + j])
        }
      }
    }
  }
  for n in [0, 31, 32, 63, 64, 127, 128, 255, 256, 999] {
    let b = pick_block_size(n, 64, 128, 256, 32, 64, 128, 128)
    let want = if n < 64 { 32 } else if n < 128 { 64 } else { 128 }
    assert_eq(b, want)
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn brute_distinct_i32(data : Array[Int32]) -> Int32 {
  let n = data.length()
  let delta = n / 16
  let mut count = 0
  for i in 0..<16 {
    let v = data[i * delta]
    let mut seen = false
    for j in 0..<i {
      if data[j * delta] == v {
        seen = true
      }
    }
    if !seen {
      count = count + 1
    }
  }
  count
}

///|
#cfg(any(target="native", target="wasm"))
fn brute_distinct_u32(data : Array[UInt32]) -> Int32 {
  let n = data.length()
  let delta = n / 16
  let mut count = 0
  for i in 0..<16 {
    let v = data[i * delta]
    let mut seen = false
    for j in 0..<i {
      if data[j * delta] == v {
        seen = true
      }
    }
    if !seen {
      count = count + 1
    }
  }
  count
}

///|
#cfg(any(target="native", target="wasm"))
test "wb sample_dup matches independent brute distinct count" {
  let rng : WbRng = { s: 0x55AA55AA33CC33CCUL, }
  let inputs_i : Array[Array[Int32]] = [
    Array::make(16, 42),
    Array::make(64, 7),
    Array::makei(16, i => i),
    Array::makei(100, i => i % 2),
    Array::makei(100, i => i % 5),
    Array::makei(100, i => i % 11),
    Array::makei(100, i => i % 16),
    Array::makei(1000, i => if i % 7 == 0 { i } else { 3 }),
    Array::makei(1024, _ => rng.next_u32().reinterpret_as_int()),
    Array::makei(16, _ => rng.next_u32().reinterpret_as_int()),
  ]
  for data in inputs_i {
    let bd = brute_distinct_i32(data)
    for md in [-1, 0, 1, 3, 10, 16] {
      assert_eq(sample_dup_i32(data, md), bd <= md)
    }
  }
  let inputs_u : Array[Array[UInt32]] = [
    Array::make(16, 0U),
    Array::make(64, 0x80000000U),
    Array::makei(16, i => i.reinterpret_as_uint()),
    Array::makei(100, i => (i % 2).reinterpret_as_uint()),
    Array::makei(100, i => (i % 9).reinterpret_as_uint()),
    Array::makei(100, i => (i % 16).reinterpret_as_uint()),
    Array::makei(1024, _ => rng.next_u32()),
  ]
  for data in inputs_u {
    let bd = brute_distinct_u32(data)
    for md in [-1, 0, 1, 3, 10, 16] {
      assert_eq(sample_dup_u32(data, md), bd <= md)
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "wb simd_sort_i32_vec and simd_sort_u32_vec internal tier paths" {
  let rng : WbRng = { s: 0x3141592653589793UL, }
  let lengths = [
    0, 1, 2, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 255, 256, 257, 511,
    1000, 4097,
  ]
  for n in lengths {
    for mode in [0, 1, 2, 3, 4] {
      let a = Array::makei(n, i => {
        match mode {
          0 => rng.next_u32().reinterpret_as_int()
          1 => i
          2 => n - i
          3 => (rng.next_u32() % 4U).reinterpret_as_int()
          _ => (rng.next_u32() % 16U).reinterpret_as_int()
        }
      })
      let expected = wb_copy_i32(a)
      expected.sort()
      // Native tier config and Wasm tier config (includes b1=16 block path).
      let configs : FixedArray[
        (Int32, Int32, Int32, Int32, Int32, Int32, Int32, Int32),
      ] = [
        (32, 64, 128, 256, 32, 64, 128, 128),
        (16, 32, 64, 128, 16, 32, 64, 128),
      ]
      for cfg in configs {
        let d = wb_copy_i32(a)
        simd_sort_i32_vec(
          d,
          cfg.0,
          cfg.1,
          cfg.2,
          cfg.3,
          cfg.4,
          cfg.5,
          cfg.6,
          cfg.7,
        )
        assert_eq(d, expected)
      }
      let u = Array::makei(n, i => {
        match mode {
          0 => rng.next_u32()
          1 => i.reinterpret_as_uint()
          2 => 0xFFFFFFFFU - i.reinterpret_as_uint()
          3 => rng.next_u32() % 4U
          _ => 0x7FFFFFF0U + rng.next_u32() % 16U
        }
      })
      let uexp = wb_copy_u32(u)
      uexp.sort()
      for cfg in configs {
        let d = wb_copy_u32(u)
        simd_sort_u32_vec(
          d,
          cfg.0,
          cfg.1,
          cfg.2,
          cfg.3,
          cfg.4,
          cfg.5,
          cfg.6,
          cfg.7,
        )
        assert_eq(d, uexp)
      }
    }
  }
}

///|
test "wb regression cross-pair overlap does not falsely report all_ordered" {
  // Width-2 runs: pair (run0,run1) -> [1,2,3,10], pair (run2,run3) -> [0,4,5,6].
  // Each pair is internally ordered, but output block 0 ends at 10 > 0 = start
  // of output block 1: one merge pass is NOT enough and pass is not "all ordered".
  let src = [1, 2, 3, 10, 0, 4, 5, 6]
  let expected = [0, 1, 2, 3, 4, 5, 6, 10]
  for cmov in [false, true] {
    let dst = Array::make(8, -1)
    let flag = merge_pass_i32(src, dst, 8, 2, cmov)
    assert_eq(flag, false)
    assert_eq(dst, [1, 2, 3, 10, 0, 4, 5, 6])
    let full = wb_copy_i32(src)
    merge_runs_bottom_i32(full, 8, 2, cmov)
    assert_eq(full, expected)

    let usrc : Array[UInt32] = Array::makei(8, i => src[i].reinterpret_as_uint())
    let udst = Array::make(8, 0U)
    let uflag = merge_pass_u32(usrc, udst, 8, 2, cmov)
    assert_eq(uflag, false)
    let ufull = wb_copy_u32(usrc)
    merge_runs_bottom_u32(ufull, 8, 2, cmov)
    let uexp = Array::makei(8, i => expected[i].reinterpret_as_uint())
    assert_eq(ufull, uexp)
  }
  let d = wb_copy_i32(src)
  scalar_sort_i32(d)
  assert_eq(d, expected)
  let ud = Array::makei(8, i => src[i].reinterpret_as_uint())
  scalar_sort_u32(ud)
  let uexp2 = Array::makei(8, i => expected[i].reinterpret_as_uint())
  assert_eq(ud, uexp2)
}
