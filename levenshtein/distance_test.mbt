///|
/// Deterministic xorshift64 PRNG cell for black-box differential tests.
fn test_rand(state : FixedArray[UInt64]) -> UInt64 {
  let mut x = state[0]
  x = x ^ (x << 13)
  x = x ^ (x >> 7)
  x = x ^ (x << 17)
  state[0] = x
  x
}

///|
/// Builds a random string by sampling UTF-16 code units (may split emoji pairs).
fn rand_unicode_string(
  rng : FixedArray[UInt64],
  n : Int32,
  mode : Int32,
) -> String {
  let pools = [
    "abcdefghijklmnopqrstuvwxyz", "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .,-_",
    "aéàüñößçéèêë中文字测试编辑距离算法", "中文测试你好世界汉字编程距离",
    "\u{300}\u{301}\u{302}aéö中ab", "🍎🍏🙂🚀a中é", "a🍎b🍏c🙂中\u{301}d",
    "a\u{0}b\u{0}c\u{7f}中",
  ]
  let pool = if mode >= 0 && mode < pools.length() {
    pools[mode]
  } else {
    pools[(test_rand(rng) % pools.length().to_uint64()).to_int()]
  }
  let plen = pool.length()
  let out = StringBuilder(capacity=n)
  for _ in 0..<n {
    let off = (test_rand(rng) % plen.to_uint64()).to_int()
    out.write_stringview(pool.unsafe_view(start=off, end=off + 1))
  }
  out.to_string()
}

///|
/// Independent textbook full-matrix Levenshtein DP on UTF-16 code units.
fn test_reference_dp(a : StringView, b : StringView) -> Int32 {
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
/// Asserts `distance` and `distance_within` agree with core `diff` and optional DP.
fn assert_matches_core(
  a : StringView,
  b : StringView,
  max_distances : Array[Int32],
  check_dp : Bool,
) -> Unit raise {
  let core_d = @core_diff.edit_distance_str(a, b)
  for simd in [false, true] {
    let d = @levenshtein.distance(a, b, simd~)
    assert_eq(d, core_d)
    assert_eq(@levenshtein.distance(b, a, simd~), d)
    for k in max_distances {
      let core_w = @core_diff.edit_distance_str_within(a, b, max_distance=k)
      let own_w = @levenshtein.distance_within(a, b, max_distance=k, simd~)
      assert_eq(own_w, core_w)
      assert_eq(
        @levenshtein.distance_within(b, a, max_distance=k, simd~),
        core_w,
      )
      match own_w {
        Some(v) => assert_true(v <= k)
        None => assert_true(k < core_d)
      }
    }
  }
  if check_dp {
    assert_eq(test_reference_dp(a, b), core_d)
  }
}

///|
test "distance public contract: empty, identical, known, symmetry, units" {
  assert_eq(@levenshtein.distance("", ""), 0)
  assert_eq(@levenshtein.distance("", "abc"), 3)
  assert_eq(@levenshtein.distance("abc", ""), 3)
  assert_eq(@levenshtein.distance("kitten", "sitting"), 3)
  assert_eq(@levenshtein.distance("lewenstein", "levenshtein"), 2)
  assert_eq(@levenshtein.distance("flaw", "lawn"), 2)
  assert_eq(@levenshtein.distance("ab", "ba"), 2)
  assert_eq(@levenshtein.distance("🍎", "🍏"), 1)
  assert_eq(@levenshtein.distance("🍏", "🍎"), 1)
  assert_eq(@levenshtein.distance("🙂", "🍎"), 2)
  assert_eq(@levenshtein.distance("🍎", "🍏", simd=false), 1)
  assert_eq(@levenshtein.distance("🍎", "🍎"), 0)
  assert_eq(@levenshtein.distance("a".repeat(2000), "a".repeat(2000)), 0)
  assert_eq(@levenshtein.distance("", "🍎🍏"), 4)
  assert_eq(
    @levenshtein.distance_within("kitten", "sitting", max_distance=3),
    Some(3),
  )
  assert_eq(
    @levenshtein.distance_within("kitten", "sitting", max_distance=2),
    None,
  )
  assert_eq(@levenshtein.distance_within("abc", "abc", max_distance=0), Some(0))
  assert_eq(@levenshtein.distance_within("abc", "abd", max_distance=0), None)
  assert_eq(@levenshtein.distance_within("abc", "abc", max_distance=-1), None)
}

///|
test "distance_within max_distance extremes match core diff exactly" {
  let pairs = [
    ("", ""),
    ("", "a"),
    ("abc", "abc"),
    ("abc", "abd"),
    ("kitten", "sitting"),
    ("🍎🍏", "🍎🙂"),
    ("中文测试字符串", "中文测试字串"),
  ]
  let ks = [
    -2147483648, -1000, -2, -1, 0, 1, 2, 3, 4, 10, 31, 32, 33, 64, 65, 100, 2147483647,
  ]
  for (a, b) in pairs {
    for k in ks {
      assert_eq(
        @levenshtein.distance_within(a, b, max_distance=k, simd=true),
        @core_diff.edit_distance_str_within(a, b, max_distance=k),
      )
      assert_eq(
        @levenshtein.distance_within(a, b, max_distance=k, simd=false),
        @core_diff.edit_distance_str_within(a, b, max_distance=k),
      )
    }
  }
}

///|
test "differential against core diff and full-matrix DP on 3000 random pairs" {
  let rng : FixedArray[UInt64] = [0x9E3779B97F4A7C15UL]
  let fixed_ks = [
    -5, -1, 0, 1, 2, 3, 4, 10, 20, 31, 32, 33, 64, 65, 1000, 2147483647,
  ]
  for i in 0..<3000 {
    let mode_a = (test_rand(rng) % 10UL).to_int() - 2
    let mode_b = if i % 3 == 0 {
      mode_a
    } else {
      (test_rand(rng) % 10UL).to_int() - 2
    }
    let la = (test_rand(rng) % 150UL).to_int()
    let lb = if i % 4 == 0 { la } else { (test_rand(rng) % 150UL).to_int() }
    let a = rand_unicode_string(rng, la, mode_a)
    let b = rand_unicode_string(rng, lb, mode_b)
    let max_d = a.length().max(b.length())
    let extra_k = [
      max_d - 1,
      max_d,
      max_d + 1,
      (max_d / 2).max(0),
      fixed_ks[(test_rand(rng) % fixed_ks.length().to_uint64()).to_int()],
    ]
    assert_matches_core(a, b, fixed_ks, false)
    assert_matches_core(a, b, extra_k, i < 600)
  }
}

///|
test "bitvector boundary lengths 0..70 and 127..2000 against core and DP" {
  let rng : FixedArray[UInt64] = [0x314159265358979UL]
  let lengths : Array[Int32] = []
  for l in 0..<=70 {
    lengths.push(l)
  }
  for
    l in [
      95, 96, 127, 128, 129, 191, 192, 193, 255, 256, 257, 511, 512, 513, 1000, 2000,
    ] {
    lengths.push(l)
  }
  for l in lengths {
    let base = rand_unicode_string(rng, l, 0)
    let mutated = rand_unicode_string(rng, l, if l % 3 == 0 { 0 } else { 3 })
    assert_matches_core(base, base, [-1, 0, 1, 31, 32], l <= 140)
    assert_matches_core(base, mutated, [-1, 0, 1, 2, 31, 32, l], l <= 140)
    assert_matches_core(base, l.to_string(), [-1, 0, 1, 31, 32], false)
    let rep_a = "ab".repeat(l / 2 + 1)
    let rep_b = "aba" + rep_a
    assert_matches_core(rep_a, rep_b, [-1, 0, 1, 2, 31, 32], l <= 70)
    let a_units = Array::make(l + 2, 'a')
    let b_units = a_units.copy()
    if l > 10 {
      b_units[l / 3] = 'b'
      b_units[2 * l / 3] = 'c'
    }
    let near_a = String::from_array(a_units)
    let near_b = String::from_array(b_units)
    assert_matches_core(near_a, near_b, [0, 1, 2, 3, 31, 32], l <= 257)
    // Completely disjoint alphabets: distance equals max length.
    let dis_a = "x".repeat(l)
    let dis_b = "中".repeat(l)
    assert_matches_core(dis_a, dis_b, [0, l / 2, l], l <= 140)
    if l > 0 {
      assert_eq(@levenshtein.distance(dis_a, dis_b), l)
      assert_eq(@levenshtein.distance(dis_a, dis_b, simd=false), l)
    }
  }
}

///|
test "unaligned StringView subviews and surrogate-splitting code-unit views" {
  let rng : FixedArray[UInt64] = [0x777788889999UL]
  for _ in 0..<600 {
    let core_a = rand_unicode_string(rng, (test_rand(rng) % 140UL).to_int(), -1)
    let core_b = rand_unicode_string(rng, (test_rand(rng) % 140UL).to_int(), -1)
    let a_back = "Q🍎X" + core_a + "🙂Z"
    let b_back = "中R🍏" + core_b + "Y🚀"
    let a_len = a_back.length()
    let b_len = b_back.length()
    // Raw code-unit offsets may fall inside surrogate pairs.
    let sa = (test_rand(rng) % a_len.to_uint64()).to_int()
    let ea = sa + (test_rand(rng) % (a_len - sa + 1).to_uint64()).to_int()
    let sb = (test_rand(rng) % b_len.to_uint64()).to_int()
    let eb = sb + (test_rand(rng) % (b_len - sb + 1).to_uint64()).to_int()
    let va = a_back.unsafe_view(start=sa, end=ea)
    let vb = b_back.unsafe_view(start=sb, end=eb)
    assert_eq(va.length(), ea - sa)
    assert_eq(vb.length(), eb - sb)
    assert_matches_core(
      va,
      vb,
      [-1, 0, 1, 2, 3, 12, 31, 32, 33, va.length() + 5],
      va.length() < 80 && vb.length() < 80,
    )
    // Fresh owned copies of exact code units must give identical results.
    let own_a = va.to_owned()
    let own_b = vb.to_owned()
    assert_eq(
      @levenshtein.distance(va, vb),
      @levenshtein.distance(own_a, own_b),
    )
    assert_eq(
      @levenshtein.distance(own_a, own_b, simd=false),
      @core_diff.edit_distance_str(va, vb),
    )
  }
  // Every raw slice of an emoji string (lone surrogate halves included).
  let emoji = "🍎🍏🙂🚀"
  let other = "🍎x🙂"
  for s in 0..<=emoji.length() {
    for e in s..<=emoji.length() {
      let v = emoji.unsafe_view(start=s, end=e)
      assert_eq(
        @levenshtein.distance(v, other),
        @core_diff.edit_distance_str(v, other),
      )
      assert_eq(
        @levenshtein.distance(other, v),
        @core_diff.edit_distance_str(v, other),
      )
      for k in [-1, 0, 1, 2, 3, 4, 10] {
        assert_eq(
          @levenshtein.distance_within(v, other, max_distance=k),
          @core_diff.edit_distance_str_within(v, other, max_distance=k),
        )
      }
    }
  }
}
