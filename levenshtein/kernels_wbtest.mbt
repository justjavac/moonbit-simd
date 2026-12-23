///|
/// Deterministic xorshift64 PRNG cell for kernel tests.
fn wb_rand(state : FixedArray[UInt64]) -> UInt64 {
  let mut x = state[0]
  x = x ^ (x << 13)
  x = x ^ (x >> 7)
  x = x ^ (x << 17)
  state[0] = x
  x
}

///|
/// Independent textbook Wagner-Fischer full-matrix DP over UTF-16 code units.
fn wb_dp(a : StringView, b : StringView) -> Int32 {
  let m = a.length()
  let n = b.length()
  let prev = FixedArray::makei(n + 1, j => j)
  let cur = FixedArray::make(n + 1, 0)
  for i in 1..<=m {
    cur[0] = i
    let ca = a.unsafe_get(i - 1)
    for j in 1..<=n {
      let sub = prev[j - 1] + (if ca == b.unsafe_get(j - 1) { 0 } else { 1 })
      let del = prev[j] + 1
      let ins = cur[j - 1] + 1
      cur[j] = sub.min(del).min(ins)
    }
    for j in 0..<=n {
      prev[j] = cur[j]
    }
  }
  prev[n]
}

///|
/// Builds a standalone `String` of length `n` from an explicit `Char` pool.
fn wb_string_from_pool(
  rng : FixedArray[UInt64],
  n : Int32,
  pool : Array[Char],
) -> String {
  let chars = Array::make(n, 'a')
  for i in 0..<n {
    chars[i] = pool[(wb_rand(rng) % pool.length().to_uint64()).to_int()]
  }
  String::from_array(chars)
}

///|
test "wb single-word ASCII Myers matches independent DP for all m in 1..=64" {
  let rng : FixedArray[UInt64] = [0xDEADBEEF12345UL]
  let pool : Array[Char] = []
  for c in 0..<128 {
    pool.push(c.unsafe_to_char())
  }
  for m in 1..<=64 {
    for trial in 0..<10 {
      let pat = wb_string_from_pool(rng, m, pool)
      let n = (wb_rand(rng) % 100UL).to_int()
      let text_pool : Array[Char] = if trial < 5 {
        ['a', 'b', 'c']
      } else {
        pool
      }
      let text = wb_string_from_pool(rng, n, text_pool)
      let expected = wb_dp(pat, text)
      assert_eq(myers1_ascii(pat, text), expected)
      if n >= 1 && n <= 64 {
        assert_eq(myers1_ascii(text, pat), expected)
      }
    }
  }
}

///|
test "wb single-word hash Myers handles BMP Unicode and hash collisions" {
  let rng : FixedArray[UInt64] = [0x987654321UL]
  let pool : Array[Char] = [
    'a', 'b', 'c', 'é', '中', '文', 'α', 'β', '\u0000', '\uFFFF', '\u4E00',
    '\uE000',
  ]
  for m in 1..<=64 {
    for _ in 0..<8 {
      let pat = wb_string_from_pool(rng, m, pool)
      let text = wb_string_from_pool(rng, (wb_rand(rng) % 90UL).to_int(), pool)
      assert_eq(myers1_hash(pat, text), wb_dp(pat, text))
    }
  }
  // Force >=40 non-surrogate code units into one hash bucket (m = 16, mask = 63).
  let (_, shift) = table_params(16)
  let target_slot = ((65U * 40503U) >> shift).reinterpret_as_int() & 63
  let colliding : Array[Char] = []
  for code in 0..<65536 {
    if code >= 0xD800 && code <= 0xDFFF {
      continue
    }
    let slot = ((code.reinterpret_as_uint() * 40503U) >> shift).reinterpret_as_int() &
      63
    if slot == target_slot {
      colliding.push(code.unsafe_to_char())
      if colliding.length() >= 40 {
        break
      }
    }
  }
  assert_true(colliding.length() >= 40)
  for _ in 0..<50 {
    let p2 = wb_string_from_pool(rng, 16, colliding)
    let all_chars = colliding.copy()
    all_chars.push('x')
    all_chars.push('y')
    let t2 = wb_string_from_pool(rng, 80, all_chars)
    assert_eq(myers1_hash(p2, t2), wb_dp(p2, t2))
  }
  // Query a pattern of only 40 keys with a larger table (`m = 16` -> `cap = 64`).
  let long_pat = String::from_array(colliding)
  assert_eq(myers1_hash(long_pat, long_pat), 0)
  let t3 = wb_string_from_pool(rng, 60, colliding)
  assert_eq(myers1_hash(long_pat, t3), wb_dp(long_pat, t3))
}

///|
test "wb multi-word scalar Myers matches independent DP across block boundaries" {
  let rng : FixedArray[UInt64] = [0xABCDEF1234567UL]
  let ascii_pool : Array[Char] = ['a', 'b', 'c', 'd', 'e', 'z', '0', '9']
  let bmp_pool : Array[Char] = [
    'a', '中', '文', 'é', 'α', 'β', '\u0000', '\uFFFF',
  ]
  let lengths = [1, 63, 64, 65, 66, 127, 128, 129, 191, 192, 193, 255, 256, 257]
  for m in lengths {
    for n in [0, 1, 63, 65, m - 1, m, m + 37] {
      for pool in [ascii_pool, bmp_pool] {
        let pat = wb_string_from_pool(rng, m, pool)
        let text = wb_string_from_pool(rng, n, pool)
        let expected = wb_dp(pat, text)
        assert_eq(multi_scalar_entry(pat, text), expected)
        assert_eq(multi_scalar_entry(text, pat), expected)
        // Direct row-table paths (pass non-empty side as pattern word space).
        if m >= 1 {
          let stride = (((m + 63) >> 6) + 1) & 0x7FFF_FFFE
          if is_ascii_pattern(pat) {
            let pm = build_pm_multi_ascii(pat, stride)
            let rb = build_rows_ascii(text, stride)
            assert_eq(myers_multi_scalar(pm, stride, rb, m), expected)
          }
          let mp = build_pm_multi_hash(pat, stride)
          let rb2 = build_rows_multi_hash(mp, text)
          assert_eq(myers_multi_scalar(mp.pm, stride, rb2, m), expected)
        }
      }
    }
  }
}

///|
test "wb small_band matches independent DP over threshold grid" {
  let rng : FixedArray[UInt64] = [0x5555AAAA3333UL]
  let pools : Array[Array[Char]] = [
    ['a', 'b', 'c'],
    ['a', 'b', 'c', 'd', 'e', 'f'],
    ['中', '文', 'é', 'α', 'x', 'y'],
  ]
  let mut checked = 0
  for m in [2, 5, 17, 31, 32, 33, 63, 64, 65, 80, 130, 200] {
    for diff in [0, 1, 3, 10, 25] {
      let n = m - diff
      if n < 1 {
        continue
      }
      for pool in pools {
        for near in [false, true] {
          let base = wb_string_from_pool(rng, m, pool)
          let b_str = if near {
            let start = (wb_rand(rng) % (m - n + 1).to_uint64()).to_int()
            // Construct text with length `n` by repeating pattern prefix.
            let chars = Array::make(n, 'a')
            for i in 0..<n {
              chars[i] = base.unsafe_get((start + i) % m).unsafe_to_char()
            }
            String::from_array(chars)
          } else {
            wb_string_from_pool(rng, n, pool)
          }
          let b : StringView = b_str
          let dp = wb_dp(base, b)
          for k in [1, 2, 3, 5, 10, 15, 20, 30, 31] {
            if k >= m || m - n > k {
              continue
            }
            let expected : Int32? = if dp <= k { Some(dp) } else { None }
            assert_eq(small_band_entry(base, b, k), expected)
            if is_ascii_pattern(base) {
              assert_eq(small_band_ascii(base, b, k), expected)
            } else {
              assert_eq(small_band_hash(base, b, k), expected)
            }
            checked += 1
          }
        }
      }
    }
  }
  assert_true(checked > 1000)
}

///|
#cfg(any(target="native", target="wasm"))
test "wb V128 multi-word Myers matches scalar and DP including odd padding words" {
  let rng : FixedArray[UInt64] = [0x112233445566UL]
  let ascii_pool : Array[Char] = ['a', 'b', 'c', 'd']
  let bmp_pool : Array[Char] = ['a', '中', '文', 'é']
  for m in [65, 66, 127, 128, 129, 130, 191, 192, 193, 255, 256, 257] {
    for n in [1, 64, 65, m, m + 23] {
      for pool in [ascii_pool, bmp_pool] {
        let pat = wb_string_from_pool(rng, m, pool)
        let text = wb_string_from_pool(rng, n, pool)
        let expected = wb_dp(pat, text)
        assert_eq(myers_multi_dispatch(pat, text, true), expected)
        assert_eq(myers_multi_dispatch(pat, text, false), expected)
        assert_eq(myers_multi_dispatch(text, pat, true), wb_dp(text, pat))
        let words = (m + 63) >> 6
        let stride = (words + 1) & 0x7FFF_FFFE
        if is_ascii_pattern(pat) {
          let pm = build_pm_multi_ascii(pat, stride)
          let rb = build_rows_ascii(text, stride)
          assert_eq(myers_multi_simd(pm, stride, rb, m), expected)
          assert_eq(
            myers_multi_simd(pm, stride, rb, m),
            myers_multi_scalar(pm, stride, rb, m),
          )
        } else {
          let mp = build_pm_multi_hash(pat, stride)
          let rb = build_rows_multi_hash(mp, text)
          assert_eq(myers_multi_simd(mp.pm, stride, rb, m), expected)
          assert_eq(
            myers_multi_simd(mp.pm, stride, rb, m),
            myers_multi_scalar(mp.pm, stride, rb, m),
          )
        }
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "wb V128 lane movement helpers move exact lanes" {
  for
    pair in [
      (0UL, 0UL),
      (0x123456789ABCDEF0UL, 0xFEDCBA9876543210UL),
      (1UL, 2UL),
      (0x8000000000000000UL, 0xFFFFFFFFFFFFFFFFUL),
    ] {
    let t = @simd.i64x2_const(pair.0, pair.1)
    let lo1 = lane0_to_lane1(t)
    assert_eq(@simd.i64x2_extract_lane(lo1, 0), 0UL)
    assert_eq(@simd.i64x2_extract_lane(lo1, 1), pair.0)
    let hi0 = lane1_to_lane0(t)
    assert_eq(@simd.i64x2_extract_lane(hi0, 0), pair.1)
    assert_eq(@simd.i64x2_extract_lane(hi0, 1), 0UL)
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "wb SIMD affix trim matches scalar across mismatch positions and offsets" {
  for
    len in [
      0, 1, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 257,
    ] {
    for offset in [0, 1, 3, 7] {
      for mis_p in [0, 1, 7, 8, 9, 15, 16, 17, len - 1, len / 2] {
        if len == 0 && mis_p > 0 {
          continue
        }
        // Build backing strings with sentinel code units outside view bounds.
        let sb1 = Array::make(len + 2 * offset + 8, 'a')
        let sb2 = Array::make(len + 2 * offset + 8, 'a')
        for i in 0..<(offset + 4) {
          sb1[i] = 'Q'
          sb2[i] = 'R'
        }
        if mis_p >= 0 && mis_p < len {
          sb2[offset + mis_p] = 'Z'
        }
        if len >= 2 && mis_p % 2 == 0 {
          sb2[offset + len - 1 - mis_p % (len - 1)] = 'W'
        }
        let s1 = String::from_array(sb1)
        let s2 = String::from_array(sb2)
        let a = s1.unsafe_view(start=offset, end=offset + len)
        let b = s2.unsafe_view(start=offset, end=offset + len)
        let limit = a.length().min(b.length())
        let p_simd = common_prefix_dispatch(a, b, limit, true)
        let p_sca = common_prefix_dispatch(a, b, limit, false)
        assert_eq(p_simd, common_prefix_scalar(a, b, limit))
        assert_eq(p_sca, p_simd)
        let s_simd = common_suffix_dispatch(a, b, p_simd, true)
        let s_sca = common_suffix_dispatch(a, b, p_sca, false)
        assert_eq(s_simd, common_suffix_scalar(a, b, p_simd))
        assert_eq(s_sca, s_simd)
        // Subview results equal freshly owned standalone slice results.
        let ta = a.unsafe_view(start=p_simd, end=len - s_simd)
        let tb = b.unsafe_view(start=p_simd, end=len - s_simd)
        let standalone_a = String::from_array(
          Array::makei(ta.length(), i => ta.unsafe_get(i).unsafe_to_char()),
        )
        let standalone_b = String::from_array(
          Array::makei(tb.length(), i => tb.unsafe_get(i).unsafe_to_char()),
        )
        assert_eq(
          myers_multi_dispatch(ta, tb, true),
          multi_scalar_entry(standalone_a, standalone_b),
        )
      }
    }
  }
}
