///|
/// Deterministic xorshift64 step stored in a single-element cell.
fn bench_rand(state : FixedArray[UInt64]) -> UInt64 {
  let mut x = state[0]
  x = x ^ (x << 13)
  x = x ^ (x >> 7)
  x = x ^ (x << 17)
  state[0] = x
  x
}

///|
/// Builds a random lowercase ASCII `String` of `n` code units.
fn rand_ascii(rng : FixedArray[UInt64], n : Int32) -> String {
  let chars = Array::make(n, 'a')
  for i in 0..<n {
    let c = 97 + (bench_rand(rng) % 26UL).to_int()
    chars[i] = c.unsafe_to_char()
  }
  String::from_array(chars)
}

///|
/// Mutates `count` distinct spread positions of `s` with substitutions.
fn subst_spread(s : String, count : Int32, seed : Int32) -> String {
  let n = s.length()
  if n == 0 || count == 0 {
    return s
  }
  let units : FixedArray[UInt16] = FixedArray::make(n, 0)
  for i in 0..<n {
    units[i] = s.unsafe_get(i)
  }
  let mut c = seed
  for k in 0..<count {
    let pos = (k * n / count + (k + seed) % (n / count + 1)) % n
    let cur = units[pos].to_int()
    c = c + 7 + k
    units[pos] = (97 + (cur - 97 + 1 + c % 25) % 26).to_uint16()
  }
  let out = FixedArray::make(n * 2, b'\x00')
  for i in 0..<n {
    out.unsafe_write_uint16_le(i * 2, units[i])
  }
  out.unsafe_reinterpret_as_bytes().to_unchecked_string()
}

///|
/// Mutates random positions (substitution, insertion, deletion) to reach a noisy pair.
fn mutate_random(s : String, rate : Int32, seed : Int32) -> String {
  let rng : FixedArray[UInt64] = [
    seed.to_uint64() * 0x9E3779B97F4A7C15UL + 11UL,
  ]
  let alph = Array::make(26, 'a')
  for i in 0..<26 {
    alph[i] = (97 + i).unsafe_to_char()
  }
  let out : Array[Char] = []
  let n = s.length()
  let edits = (n * rate / 100).max(1)
  let step = (n / (edits + 1)).max(1)
  for i in 0..<n {
    out.push(s.unsafe_get(i).unsafe_to_char())
    if i % step == step / 2 {
      let pick = (bench_rand(rng) % 3UL).to_int()
      if pick == 0 {
        out[out.length() - 1] = alph[(bench_rand(rng) % 26UL).to_int()]
      } else if pick == 1 {
        out.push(alph[(bench_rand(rng) % 26UL).to_int()])
      } else if out.length() > 1 {
        ignore(out.pop())
      }
    }
  }
  String::from_array(out)
}

///|
/// Independent textbook Wagner-Fischer full-matrix Levenshtein reference.
fn reference_distance(a : StringView, b : StringView) -> Int32 {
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
/// One `distance` workload with a single prepared `(a, b)` pair.
struct DistBenchCase {
  workload : String
  a : StringView
  b : StringView
  size : Int32
  expected : Int32
}

///|
/// One `distance_within` workload with a single prepared `(a, b)` pair.
struct WithinBenchCase {
  workload : String
  a : StringView
  b : StringView
  max_distance : Int32
  size : Int32
  expected : Int32?
}

///|
/// Builds all full-distance workloads; `<size>` is `max(a.length(), b.length())`
/// in UTF-16 code units of the longer remaining input before trimming, and
/// `<param>` is `0`. All three adapters receive the exact same borrowed views.
fn dist_workloads() -> Array[DistBenchCase] {
  let rng : FixedArray[UInt64] = [0x123456789ABCDEFUL]
  let cases : Array[DistBenchCase] = []
  let add = (name : String, a : String, b : String, unaligned : Bool) => {
    if unaligned {
      let sa = "|" + a + "|"
      let sb = "|" + b + "|"
      let va = sa.unsafe_view(start=1, end=1 + a.length())
      let vb = sb.unsafe_view(start=1, end=1 + b.length())
      cases.push({
        workload: name,
        a: va,
        b: vb,
        size: va.length().max(vb.length()),
        expected: reference_distance(va, vb),
      })
    } else {
      cases.push({
        workload: name,
        a,
        b,
        size: a.length().max(b.length()),
        expected: reference_distance(a, b),
      })
    }
  }
  let a16 = rand_ascii(rng, 16)
  add("dist-ascii-16", a16, subst_spread(a16, 2, 3), false)
  let a64 = rand_ascii(rng, 64)
  add("dist-ascii-64", a64, mutate_random(a64, 10, 101), false)
  let a128 = rand_ascii(rng, 128)
  add("dist-ascii-128", a128, mutate_random(a128, 10, 102), true)
  let a512 = rand_ascii(rng, 512)
  add("dist-ascii-512", a512, mutate_random(a512, 10, 103), false)
  let a2k = rand_ascii(rng, 2048)
  add("dist-ascii-2k", a2k, mutate_random(a2k, 10, 104), false)
  add("dist-random-256", rand_ascii(rng, 256), rand_ascii(rng, 256), false)
  add("dist-similar-2k", a2k, subst_spread(a2k, 5, 17), false)
  let cjk = [
    '汉', '字', '测', '试', '编', '辑', '距', '离', '算', '法', 'a', 'b',
    'é', 'ü',
  ]
  let mix_chars = Array::make(64, 'a')
  for i in 0..<64 {
    mix_chars[i] = if i % 11 == 5 {
      '🍎'
    } else {
      cjk[(bench_rand(rng) % cjk.length().to_uint64()).to_int()]
    }
  }
  let m64 = String::from_array(mix_chars)
  let m64_b = subst_spread(m64, 6, 9)
  add("dist-mixed-64", m64, m64_b, true)
  let cjk_only = [
    '汉', '字', '测', '试', '编', '辑', '距', '离', '算', '法', '中',
    '文',
  ]
  let cc = Array::make(512, '汉')
  for i in 0..<512 {
    cc[i] = cjk_only[(bench_rand(rng) % 12UL).to_int()]
  }
  let c512 = String::from_array(cc)
  add("dist-cjk-512", c512, subst_spread(c512, 15, 21), false)
  cases
}

///|
/// Builds all bounded-distance workloads; `<param>` is `max_distance` and
/// `<size>` is `max(a.length(), b.length())` in UTF-16 code units of the pair.
fn within_workloads() -> Array[WithinBenchCase] {
  let rng : FixedArray[UInt64] = [0xFEDCBA987654321UL]
  let cases : Array[WithinBenchCase] = []
  let add = (name : String, a : String, b : String, k : Int32) => {
    let d = reference_distance(a, b)
    let expected : Int32? = if d <= k { Some(d) } else { None }
    cases.push({
      workload: name,
      a,
      b,
      max_distance: k,
      size: a.length().max(b.length()),
      expected,
    })
  }
  let c128 = rand_ascii(rng, 128)
  let c128_close = subst_spread(c128, 10, 5)
  add("within-close-128", c128, c128_close, 12)
  add("within-far-128", c128, rand_ascii(rng, 128), 10)
  let c2k = rand_ascii(rng, 2048)
  add("within-far-2k", c2k, rand_ascii(rng, 2048), 20)
  let c512 = rand_ascii(rng, 512)
  add("within-exact-512", c512, subst_spread(c512, 20, 33), 20)
  let c64 = rand_ascii(rng, 64)
  add("within-close-64", c64, subst_spread(c64, 3, 7), 4)
  let w512 = rand_ascii(rng, 512)
  add("within-wide-512", w512, subst_spread(w512, 25, 11), 40)
  cases
}

///|
/// Builds `own-scalar`, `own-simd`, and `core` `Int32` closures for one case.
fn dist_adapters(c : DistBenchCase) -> Array[(String, () -> Int32)] {
  let a = c.a
  let b = c.b
  [
    ("own-scalar", () => @levenshtein.distance(a, b, simd=false)),
    ("own-simd", () => @levenshtein.distance(a, b, simd=true)),
    ("core", () => @core_diff.edit_distance_str(a, b)),
  ]
}

///|
/// Builds `own-scalar`, `own-simd`, and `core` `Int32?` closures for one case.
fn within_adapters(c : WithinBenchCase) -> Array[(String, () -> Int32?)] {
  let a = c.a
  let b = c.b
  let k = c.max_distance
  [
    (
      "own-scalar",
      () => @levenshtein.distance_within(a, b, max_distance=k, simd=false),
    ),
    (
      "own-simd",
      () => @levenshtein.distance_within(a, b, max_distance=k, simd=true),
    ),
    ("core", () => @core_diff.edit_distance_str_within(a, b, max_distance=k)),
  ]
}

///|
/// Checks every adapter against the independent DP reference on all backends.
test "levenshtein benchmark adapters agree on benchmark workloads" {
  for c in dist_workloads() {
    assert_eq(@core_diff.edit_distance_str(c.a, c.b), c.expected)
    for (impl_name, run) in dist_adapters(c) {
      assert_eq(
        run(),
        c.expected,
        msg="failed adapter \{impl_name} on \{c.workload}",
      )
    }
  }
  for c in within_workloads() {
    let d = reference_distance(c.a, c.b)
    let exp : Int32? = if d <= c.max_distance { Some(d) } else { None }
    assert_eq(exp, c.expected)
    for (impl_name, run) in within_adapters(c) {
      assert_eq(
        run(),
        c.expected,
        msg="failed adapter \{impl_name} on \{c.workload}",
      )
    }
  }
}

///|
/// Runs native/Wasm benchmark cases named `<workload>:<label>:<size>:<param>`.
/// Set `LEVENSHTEIN_BENCHMARK_REVERSE=1` to reverse implementation order.
test "bench levenshtein public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("LEVENSHTEIN_BENCHMARK_REVERSE") == Some("1")
  for c in dist_workloads() {
    let cases = dist_adapters(c)
    for i in 0..<cases.length() {
      let idx = if reversed { cases.length() - i - 1 } else { i }
      let (implementation, run) = cases[idx]
      assert_eq(run(), c.expected)
      bench.bench(name="\{c.workload}:\{implementation}:\{c.size}:0", () => {
        bench.keep(run())
      })
    }
  }
  for c in within_workloads() {
    let cases = within_adapters(c)
    for i in 0..<cases.length() {
      let idx = if reversed { cases.length() - i - 1 } else { i }
      let (implementation, run) = cases[idx]
      assert_eq(run(), c.expected)
      bench.bench(
        name="\{c.workload}:\{implementation}:\{c.size}:\{c.max_distance}",
        () => bench.keep(run()),
      )
    }
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
