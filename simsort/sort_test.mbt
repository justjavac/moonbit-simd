///|
/// Deterministic SplitMix-style 64-bit PRNG for reproducible sort inputs.
struct SortTestRng {
  mut s : UInt64
}

///|
/// Advances the PRNG and returns the high 32 bits as a `UInt32`.
fn SortTestRng::next_u32(self : SortTestRng) -> UInt32 {
  self.s = self.s + 0x9E3779B97F4A7C15UL
  let mut z = self.s
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  (z ^ (z >> 31)).to_uint()
}

///|
/// Returns the next PRNG word reinterpreted as a signed `Int32`.
fn SortTestRng::next_i32(self : SortTestRng) -> Int32 {
  self.next_u32().reinterpret_as_int()
}

///|
/// Independent `Int32` array copy without core `.sort()` or `.copy()`.
fn clone_i32(a : Array[Int32]) -> Array[Int32] {
  let n = a.length()
  let out = Array::make(n, 0)
  for i in 0..<n {
    out.unsafe_set(i, a.unsafe_get(i))
  }
  out
}

///|
/// Independent `UInt32` array copy without core `.sort()`.
fn clone_u32(a : Array[UInt32]) -> Array[UInt32] {
  let n = a.length()
  let out = Array::make(n, 0U)
  for i in 0..<n {
    out.unsafe_set(i, a.unsafe_get(i))
  }
  out
}

///|
/// Checks both `simd=false` and `simd=true` against core `Array[Int32].sort()`
/// on a fresh clone of `input`, asserting in-place value and length semantics.
fn check_i32(input : Array[Int32]) -> Unit raise {
  let expected = clone_i32(input)
  expected.sort()
  let n = input.length()
  for simd in [false, true] {
    let work = clone_i32(input)
    let ret : Unit = @simsort.sort(work, simd~)
    assert_eq(ret, ())
    assert_eq(work.length(), n)
    assert_eq(work, expected)
  }
}

///|
/// Checks both `simd=false` and `simd=true` against core `Array[UInt32].sort()`
/// on a fresh clone of `input` in unsigned `UInt32` order.
fn check_u32(input : Array[UInt32]) -> Unit raise {
  let expected = clone_u32(input)
  expected.sort()
  let n = input.length()
  for simd in [false, true] {
    let work = clone_u32(input)
    let ret : Unit = @simsort.sort_u32(work, simd~)
    assert_eq(ret, ())
    assert_eq(work.length(), n)
    assert_eq(work, expected)
  }
}

///|
/// Shuffles `0..n` into a fresh permutation of `n` distinct integers.
fn distinct_perm_i32(
  n : Int32,
  rng : SortTestRng,
  base : Int32,
) -> Array[Int32] {
  let a = Array::makei(n, i => i + base)
  let mut i = n - 1
  while i > 0 {
    let j = (rng.next_u32() % (i + 1).reinterpret_as_uint()).reinterpret_as_int()
    let t = a[i]
    a[i] = a[j]
    a[j] = t
    i = i - 1
  }
  a
}

///|
/// Builds a deterministic `Int32` input of length `n` for distribution `kind`.
fn make_dist_i32(kind : Int32, n : Int32, rng : SortTestRng) -> Array[Int32] {
  let min_v = 0x80000000U.reinterpret_as_int()
  let max_v = 0x7FFFFFFF
  let extremes : FixedArray[Int32] = [
    min_v,
    max_v,
    0,
    -1,
    1,
    max_v - 1,
    min_v + 1,
  ]
  let u_edge : FixedArray[UInt32] = [
    0U, 1U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFFU,
  ]
  match kind {
    0 => distinct_perm_i32(n, rng, 0)
    1 => distinct_perm_i32(n, rng, -n / 2 - 100)
    2 => Array::makei(n, _ => rng.next_i32())
    3 => Array::makei(n, i => i)
    4 => Array::makei(n, i => n - 1 - i)
    5 => Array::makei(n, i => if i <= n / 2 { i } else { n - i })
    6 => Array::make(n, 0x7FFFFFFF)
    7 => Array::make(n, min_v)
    8 => Array::makei(n, _ => (rng.next_u32() % 2U).reinterpret_as_int())
    9 =>
      Array::makei(n, _ => if rng.next_u32() % 2U == 0U { min_v } else { max_v })
    10 => Array::makei(n, _ => if rng.next_u32() % 2U == 0U { -1 } else { 0 })
    11 =>
      Array::makei(n, _ => {
        let k = rng.next_u32() % 3U
        if k == 0U {
          min_v
        } else if k == 1U {
          0
        } else {
          max_v
        }
      })
    12 => Array::makei(n, _ => (rng.next_u32() % 16U).reinterpret_as_int())
    13 => Array::makei(n, _ => (rng.next_u32() % 16U).reinterpret_as_int() - 8)
    14 =>
      Array::makei(n, _ => extremes[(rng.next_u32() % 7U).reinterpret_as_int()])
    15 =>
      Array::makei(n, _ => {
        u_edge[(rng.next_u32() % 5U).reinterpret_as_int()].reinterpret_as_int()
      })
    16 =>
      Array::makei(
        n,
        // Nearly sorted with occasional small perturbations.
        i => if rng.next_u32() % 13U == 0U { n - i } else { i },
      )
    17 =>
      Array::makei(
        n,
        // Organ pipe reversed (valley) with negative and positive values.
        i => if i < n / 2 { n / 2 - i } else { i - n / 2 },
      )
    _ => Array::makei(n, i => (i * 0x5BD1E995) ^ rng.next_i32())
  }
}

///|
/// Builds a deterministic `UInt32` input of length `n` for distribution `kind`.
fn make_dist_u32(kind : Int32, n : Int32, rng : SortTestRng) -> Array[UInt32] {
  let u_pool : FixedArray[UInt32] = [
    0U, 1U, 0x7FFFFFFEU, 0x7FFFFFFFU, 0x80000000U, 0x80000001U, 0xFFFFFFFEU, 0xFFFFFFFFU,
  ]
  match kind {
    0 => Array::makei(n, _ => rng.next_u32())
    1 => Array::makei(n, i => i.reinterpret_as_uint())
    2 => Array::makei(n, i => (n - 1 - i).reinterpret_as_uint())
    3 => Array::makei(n, i => 0xFFFFFFFFU - i.reinterpret_as_uint())
    4 =>
      Array::makei(n, i => {
        if i <= n / 2 {
          i.reinterpret_as_uint()
        } else {
          (n - i).reinterpret_as_uint()
        }
      })
    5 => Array::make(n, 0U)
    6 => Array::make(n, 0xFFFFFFFFU)
    7 => Array::makei(n, _ => rng.next_u32() % 2U)
    8 =>
      Array::makei(n, _ => {
        if rng.next_u32() % 2U == 0U {
          0x7FFFFFFFU
        } else {
          0x80000000U
        }
      })
    9 =>
      Array::makei(n, _ => {
        if rng.next_u32() % 2U == 0U {
          0U
        } else {
          0xFFFFFFFFU
        }
      })
    10 => Array::makei(n, _ => rng.next_u32() % 16U)
    11 =>
      Array::makei(n, _ => u_pool[(rng.next_u32() % 8U).reinterpret_as_int()])
    12 =>
      Array::makei(n, i => {
        (i.reinterpret_as_uint() * 0x9E3779B9U) ^ rng.next_u32()
      })
    _ =>
      Array::makei(n, _ => {
        0x7FFFFFF8U +
        // Concentrated strictly around the sign-flip boundary 0x7FFFFFFF/0x80000000.
        rng.next_u32() % 17U
      })
  }
}

///|
test "Int32 sort matches core sort on all required lengths and distributions" {
  let lengths : FixedArray[Int32] = [
    0, 1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 255,
    256, 257, 511, 512, 1000, 1023, 1024, 1025, 4095, 4096, 4097, 10000, 65535, 65536,
    65537,
  ]
  let rng : SortTestRng = { s: 0xC0FFEE123456789UL, }
  for n in lengths {
    for kind in 0..<19 {
      check_i32(make_dist_i32(kind, n, rng))
    }
  }
}

///|
test "UInt32 sort_u32 matches core sort on all required lengths and unsigned edges" {
  let lengths : FixedArray[Int32] = [
    0, 1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 255,
    256, 257, 511, 512, 1000, 1023, 1024, 1025, 4095, 4096, 4097, 10000, 65535, 65536,
    65537,
  ]
  let rng : SortTestRng = { s: 0x5EEDBEEFF00D1234UL, }
  for n in lengths {
    for kind in 0..<14 {
      check_u32(make_dist_u32(kind, n, rng))
    }
  }
  // Explicit cross-product permutations of the five canonical boundary values.
  let base : FixedArray[UInt32] = [
    0U, 1U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFFU,
  ]
  for a in base {
    for b in base {
      check_u32([a, b])
      for c in base {
        check_u32([a, b, c])
        for d in base {
          check_u32([a, b, c, d])
          for e in base {
            check_u32([a, b, c, d, e])
          }
        }
      }
    }
  }
}

///|
test "exhaustive lengths 0..600 across structured and random distributions" {
  let rng : SortTestRng = { s: 0x1122334455667788UL, }
  for n in 0..<601 {
    check_i32(make_dist_i32(2, n, rng))
    check_i32(make_dist_i32(12, n, rng))
    check_i32(make_dist_i32(14, n, rng))
    check_i32(make_dist_i32(3, n, rng))
    check_i32(make_dist_i32(4, n, rng))
    check_i32(make_dist_i32(5, n, rng))
    check_u32(make_dist_u32(0, n, rng))
    check_u32(make_dist_u32(11, n, rng))
    check_u32(make_dist_u32(13, n, rng))
    check_u32(make_dist_u32(1, n, rng))
    check_u32(make_dist_u32(3, n, rng))
  }
}

///|
test "thousands of random seeds differential against core sort" {
  let rng : SortTestRng = { s: 0x9876543210ABCDEFUL, }
  for seed in 0..<3000 {
    let mode = seed % 14
    let n = match seed % 5 {
      0 => (rng.next_u32() % 64U).reinterpret_as_int()
      1 => (rng.next_u32() % 300U).reinterpret_as_int()
      2 => 30 + (rng.next_u32() % 100U).reinterpret_as_int()
      3 => 60 + (rng.next_u32() % 220U).reinterpret_as_int()
      _ => (rng.next_u32() % 3000U).reinterpret_as_int()
    }
    check_i32(make_dist_i32(mode, n, rng))
    check_u32(make_dist_u32(seed % 14, n, rng))
  }
}

///|
test "in-place mutation, reference identity, and aliasing views" {
  let a = [42, -7, 0, 0x7FFFFFFF, -0x80000000, 19, -7]
  let expected = clone_i32(a)
  expected.sort()
  let alias_arr = a
  let len_before = a.length()
  let ret : Unit = @simsort.sort(a, simd=true)
  assert_eq(ret, ())
  assert_eq(a.length(), len_before)
  assert_eq(alias_arr, expected)
  alias_arr[0] = 123456
  assert_eq(a[0], 123456)

  let u = [0xFFFFFFFFU, 0U, 0x80000000U, 0x7FFFFFFFU, 1U]
  let u_expected = clone_u32(u)
  u_expected.sort()
  let u_alias = u
  let uret : Unit = @simsort.sort_u32(u, simd=false)
  assert_eq(uret, ())
  assert_eq(u_alias, u_expected)
  u_alias[0] = 77U
  assert_eq(u[0], 77U)

  let empty : Array[Int32] = []
  let eret : Unit = @simsort.sort(empty, simd=true)
  assert_eq(eret, ())
  assert_eq(empty.length(), 0)
  let uempty : Array[UInt32] = []
  let ueret : Unit = @simsort.sort_u32(uempty, simd=false)
  assert_eq(ueret, ())
  assert_eq(uempty.length(), 0)

  // Small arrays below SIMD threshold and exact boundary lengths.
  check_i32([2, 1])
  check_u32([0x80000000U, 0x7FFFFFFFU])
  let one = [-12345]
  @simsort.sort(one)
  assert_eq(one, [-12345])
}

///|
test "core oracle stability difference documented: primitive value equality exact" {
  // Networks and core Array.sort are both non-stable contracts; for primitive
  // integers without satellite keys the observable output sequence equals
  // core .sort() exactly even with many equal elements.
  let dup = [
    1, 2, 1, 2, 2, 1, 3, 3, 3, 1, 0, 0, -1, -1, 0x7FFFFFFF, -0x80000000,
  ]
  for simd in [false, true] {
    let a = clone_i32(dup)
    @simsort.sort(a, simd~)
    let e = clone_i32(dup)
    e.sort()
    assert_eq(a, e)
  }
  let ud = [
    0x80000000U, 0U, 0x80000000U, 0x7FFFFFFFU, 0xFFFFFFFFU, 0U, 0x7FFFFFFFU, 0xFFFFFFFFU,
    1U, 1U, 0x80000000U,
  ]
  for simd in [false, true] {
    let u = clone_u32(ud)
    @simsort.sort_u32(u, simd~)
    let ue = clone_u32(ud)
    ue.sort()
    assert_eq(u, ue)
  }
}

///|
test "regression public sort handles cross-pair overlapping runs" {
  let src = [1, 2, 3, 10, 0, 4, 5, 6]
  for simd in [false, true] {
    let a = clone_i32(src)
    @simsort.sort(a, simd~)
    assert_eq(a, [0, 1, 2, 3, 4, 5, 6, 10])
  }
  let usrc = [10U, 20U, 30U, 100U, 1U, 40U, 50U, 60U, 2U, 3U, 4U, 5U]
  let ue = clone_u32(usrc)
  ue.sort()
  for simd in [false, true] {
    let u = clone_u32(usrc)
    @simsort.sort_u32(u, simd~)
    assert_eq(u, ue)
  }
}
