// Raw DEFLATE (`inflate`) public API benchmarks: `justjavac/inflate`
// (`own-scalar` `simd=false`, `own-simd` `simd=true`) vs `gaato/deflate@0.4.1`
// (`gdeflate`, root package `@gdef` raw `decompress`).
//
// Contract:
// - Exact 12 `(workload, size, param)` triples and labels
//   `["own-scalar", "own-simd", "gdeflate"]` -> 36 case names
//   `<workload>:<label>:<size>:<param>`.
// - `<size>` is uncompressed payload byte count; `<param>` is the compressed
//   view byte offset (`0` or `1`) inside padded backing `Bytes` with sentinel
//   bytes around the compressed fixture. Fixtures are offline Python C `zlib`
//   raw streams (`wbits=-15`) embedded as hex (`fixtures_wbtest.mbt`).
// - `own` labels call `inflate(view, max_output=size, expected_size=size, simd=...)`
//   (returns fresh exact-length `Bytes`); `gdeflate` calls
//   `@gdef.decompress(view, max_output=size)` (without dictionary, returning
//   `Bytes`). Pre-sliced views and expected uncompressed bytes are prepared
//   outside timing; callbacks keep results via `bench_keep_sink`.
// - `INFLATE_BENCHMARK_REVERSE=1` iterates cases in reverse order (names unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Shared `bench.keep` sink keeping timed results observable without DCE.
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples from the inflate plan / inventory.
let inflate_shapes : Array[(String, Int32, Int32)] = [
  ("d-stored-4k", 4096, 0),
  ("d-fixed-4k", 4096, 0),
  ("d-text-16k", 16384, 0),
  ("d-text-64k", 65536, 0),
  ("d-zeros-64k", 65536, 0),
  ("d-zeros-1m", 1048576, 0),
  ("d-random-64k", 65536, 1),
  ("d-mixed-64k", 65536, 0),
  ("d-text-1m", 1048576, 0),
  ("d-small-64", 64, 0),
  ("d-small-256", 256, 0),
  ("d-text-64k", 65536, 1),
]

///|
/// Implementation labels in exact forward order for every shape.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "gdeflate"]

///|
/// Decodes an even-length lowercase hex string into fresh `Bytes`.
fn bench_hex_bytes(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let hi = s[i * 2].to_int()
    let lo = s[i * 2 + 1].to_int()
    let h = if hi >= 97 { hi - 87 } else { hi - 48 }
    let l = if lo >= 97 { lo - 87 } else { lo - 48 }
    out.unsafe_set(i, ((h << 4) | l).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Text-formula byte matching Python `text_byte(i, seed)` bit-for-bit
/// (`Int32` arithmetic with all intermediate products `< 1,000,000`).
#inline
fn bench_text_byte(i : Int32, seed : Int32) -> Byte {
  let m251 = i % 251
  let v = m251 * m251 * 3 + i % 97 * 5 + i / 11 * 7 + seed * 13
  let r = v % 29
  if r < 26 {
    (97 + r).to_byte()
  } else if r < 28 {
    (32).to_byte()
  } else {
    (10).to_byte()
  }
}

///|
/// Pseudorandom byte matching Python 32-bit masked `rand_byte(i, seed)` exactly
/// using wrapping `UInt32` arithmetic (`xorshift` + odd 32-bit multiplies).
#inline
fn bench_rand_byte(i : Int32, seed : UInt32) -> Byte {
  let mut x = (i.reinterpret_as_uint() ^ seed) * 0x9E3779B9U
  x = x ^ (x >> 16)
  x = x * 0x85EBCA6BU
  x = x ^ (x >> 13)
  (x & 0xFFU).to_byte()
}

///|
/// Deterministic uncompressed original payload for `kind` (`0` text, `1` zeros,
/// `2` random, `3` mixed 4 KiB stripes) of length `n`, identical to the Python
/// `make_original` oracle verified against `zlib.decompress` of embedded fixtures.
fn bench_original_bytes(kind : Int32, n : Int32) -> Bytes {
  let out = FixedArray::make(n.max(0), b'\x00')
  for i in 0..<n {
    let b = if kind == 0 {
      bench_text_byte(i, 0)
    } else if kind == 1 {
      (0).to_byte()
    } else if kind == 2 {
      bench_rand_byte(i, 0x13579BDFU)
    } else {
      let blk = i / 4096 % 3
      if blk == 0 {
        bench_text_byte(i, 3)
      } else if blk == 1 {
        (0).to_byte()
      } else {
        bench_rand_byte(i, 0x13579BDFU)
      }
    }
    out.unsafe_set(i, b)
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Collects all 12 shapes x 3 labels = 36 benchmark cases in forward order.
/// Prebuilt `view`, `backing`, and `expected_raw` are captured by closures so no
/// input or expected-value preparation happens inside timed `run` callbacks.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  for idx in 0..<inflate_shapes.length() {
    let (workload, size, param) = inflate_shapes[idx]
    let comp = bench_hex_bytes(inflate_fixtures_hex[idx])
    let expected_raw = bench_original_bytes(inflate_group_kinds[idx], size)
    // Build padded backing once outside timing with 0xA5 canaries and non-zero prefix.
    let backing_arr = FixedArray::make(param + comp.length() + 16, b'\xA5')
    for i in 0..<param {
      backing_arr.unsafe_set(i, (0x5A + i * 17).to_byte())
    }
    if comp.length() > 0 {
      backing_arr.blit_from_bytes(param, comp, 0, comp.length())
    }
    let backing = backing_arr.unsafe_reinterpret_as_bytes()
    let view = backing[param:param + comp.length()]
    let verify = fn() -> Unit raise {
      assert_eq(expected_raw.length(), size)
      assert_eq(view.length(), comp.length())
      assert_eq(view.start_offset(), param)
      // Canary bytes surrounding the compressed view must remain untouched.
      assert_eq(backing.length(), param + comp.length() + 16)
      for i in 0..<param {
        assert_eq(backing[i], (0x5A + i * 17).to_byte())
      }
      for i in (param + comp.length())..<backing.length() {
        assert_eq(backing[i], b'\xA5')
      }
      let rs = @inflate.inflate(
        view,
        max_output=size,
        expected_size=size,
        simd=false,
      )
      let rv = @inflate.inflate(
        view,
        max_output=size,
        expected_size=size,
        simd=true,
      )
      let rg = @gdef.decompress(view, max_output=size)
      assert_eq(rs.length(), size)
      assert_eq(rv.length(), size)
      assert_eq(rg.length(), size)
      assert_eq(rs, expected_raw)
      assert_eq(rv, expected_raw)
      assert_eq(rg, expected_raw)
      assert_eq(rs, rv)
      assert_eq(rs, rg)
    }
    for label in bench_labels {
      let run : () -> Unit = match label {
        "own-scalar" =>
          () => {
            let res = try! @inflate.inflate(
              view,
              max_output=size,
              expected_size=size,
              simd=false,
            )
            bench_keep_sink.keep(res)
          }
        "own-simd" =>
          () => {
            let res = try! @inflate.inflate(
              view,
              max_output=size,
              expected_size=size,
              simd=true,
            )
            bench_keep_sink.keep(res)
          }
        _ =>
          () => {
            let res = try! @gdef.decompress(view, max_output=size)
            bench_keep_sink.keep(res)
          }
      }
      out.push(("\{workload}:\{label}:\{size}:\{param}", verify, run))
    }
  }
  out
}

///|
test "inflate benchmark adapters verify and form the exact 36-case inventory" {
  assert_eq(inflate_shapes.length(), 12)
  assert_eq(inflate_fixtures_hex.length(), 12)
  assert_eq(inflate_group_kinds.length(), 12)
  assert_eq(bench_labels.length(), 3)
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = [
    "d-stored-4k:own-scalar:4096:0", "d-stored-4k:own-simd:4096:0", "d-stored-4k:gdeflate:4096:0",
    "d-fixed-4k:own-scalar:4096:0", "d-fixed-4k:own-simd:4096:0", "d-fixed-4k:gdeflate:4096:0",
    "d-text-16k:own-scalar:16384:0", "d-text-16k:own-simd:16384:0", "d-text-16k:gdeflate:16384:0",
    "d-text-64k:own-scalar:65536:0", "d-text-64k:own-simd:65536:0", "d-text-64k:gdeflate:65536:0",
    "d-zeros-64k:own-scalar:65536:0", "d-zeros-64k:own-simd:65536:0", "d-zeros-64k:gdeflate:65536:0",
    "d-zeros-1m:own-scalar:1048576:0", "d-zeros-1m:own-simd:1048576:0", "d-zeros-1m:gdeflate:1048576:0",
    "d-random-64k:own-scalar:65536:1", "d-random-64k:own-simd:65536:1", "d-random-64k:gdeflate:65536:1",
    "d-mixed-64k:own-scalar:65536:0", "d-mixed-64k:own-simd:65536:0", "d-mixed-64k:gdeflate:65536:0",
    "d-text-1m:own-scalar:1048576:0", "d-text-1m:own-simd:1048576:0", "d-text-1m:gdeflate:1048576:0",
    "d-small-64:own-scalar:64:0", "d-small-64:own-simd:64:0", "d-small-64:gdeflate:64:0",
    "d-small-256:own-scalar:256:0", "d-small-256:own-simd:256:0", "d-small-256:gdeflate:256:0",
    "d-text-64k:own-scalar:65536:1", "d-text-64k:own-simd:65536:1", "d-text-64k:gdeflate:65536:1",
  ]
  let actual_names : Array[String] = []
  for i in 0..<cases.length() {
    let (name, verify, run) = cases[i]
    actual_names.push(name)
    assert_eq(name.split(":").count(), 4)
    verify()
    run()
    for j in (i + 1)..<cases.length() {
      let (other_name, _, _) = cases[j]
      assert_true(name != other_name)
    }
  }
  assert_eq(actual_names, expected_names)
}

///|
test "bench inflate public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("INFLATE_BENCHMARK_REVERSE") == Some("1")
  let cases = all_bench_cases()
  for i in 0..<cases.length() {
    let (name, verify, run) = cases[if reversed {
        cases.length() - i - 1
      } else {
        i
      }]
    verify()
    bench.bench(name~, run)
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
