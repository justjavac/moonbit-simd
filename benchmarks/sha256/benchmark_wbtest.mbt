// SHA-256 benchmarks: justjavac/sha256 vs moonbitstack/mooncrypt/hash/sha2.
//
// Case name contract: `<workload>:<implementation>:<size>:<param>`.
// - `<implementation>` is `own-scalar` (`@sha256.hash(..., simd=false)` or
//   `Hasher::new(simd=false)`), `own-simd` (`simd=true`), or `mooncrypt`
//   (`@mc_sha2.hash(view)` default `Sha256` or `@mc_sha2.Hasher::new()`).
// - `hash-*` workloads: `<size>` is view byte length, `<param>` is the input
//   view byte offset (`0` or `1`) in prebuilt backing `Bytes`.
// - `stream-*` workloads: `<size>` is total input byte count and `<param>` is
//   the write chunk byte size (`1024`, `4096`, `16384`, or `128` — each
//   divides `<size>` evenly). Chunks are pre-sliced `BytesView` values; every
//   timed call constructs a fresh hasher inside timing, writes the chunks,
//   and reads non-consuming `digest()` / `finish()` into `bench.keep`.
// - Set `SHA256_BENCHMARK_REVERSE=1` to iterate cases in reverse order without
//   changing case names.

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
/// `verify` raises on assertion failure and runs outside timed regions only;
/// `run` is non-raising and calls `bench.keep` on its result inside timing.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Shared `@bench.T` sink used by `run` closures so `all_bench_cases()` stays
/// parameterless. `Bench::keep` only stores into `_storage` (never read by
/// `Bench::bench`), so keeping values on this sink has identical optimizer
/// visibility and timing semantics for all labels.
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact `(workload, size, param)` shapes for SHA-256 benchmarks.
let sha256_shapes : Array[(String, Int32, Int32)] = [
  ("hash-empty", 0, 0),
  ("hash-short", 64, 0),
  ("hash-block", 1024, 0),
  ("hash-block", 1024, 1),
  ("hash-mid", 4096, 0),
  ("hash-mid", 4096, 1),
  ("hash-mid", 65536, 0),
  ("hash-mid", 65536, 1),
  ("hash-bulk", 1048576, 0),
  ("hash-bulk", 1048576, 1),
  ("stream-64k", 65536, 1024),
  ("stream-64k", 65536, 4096),
  ("stream-1m", 1048576, 4096),
  ("stream-1m", 1048576, 16384),
  ("stream-small-chunks", 65536, 128),
]

///|
/// Builds deterministic benchmark input bytes with a fresh 32-bit LCG state
/// derived from `seed` per call so every label sees identical content.
fn bench_input_bytes(n : Int32, seed : UInt64) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  let mut st = seed & 0xFFFFFFFFUL
  for i in 0..<n {
    st = (st * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
    arr[i] = (st >> 24).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the 3 adapter cases for one `hash-*` shape in forward label order.
fn hash_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  view : BytesView,
) -> Array[BenchCase] {
  let impls = ["own-scalar", "own-simd", "mooncrypt"]
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(@sha256.hash(view, simd=false)),
    () => bench_keep_sink.keep(@sha256.hash(view, simd=true)),
    () => bench_keep_sink.keep(@mc_sha2.hash(view)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    let r_scalar = @sha256.hash(view, simd=false)
    let r_simd = @sha256.hash(view, simd=true)
    let r_mc = @mc_sha2.hash(view)
    assert_eq(r_scalar, r_simd)
    assert_eq(r_simd, r_mc)
    assert_eq(r_mc, @sha256.hash(view))
    assert_eq(r_scalar.length(), 32)
  }
  let out : Array[BenchCase] = []
  for i in 0..<impls.length() {
    let name = "\{workload}:\{impls[i]}:\{size}:\{param}"
    out.push((name, verify, runs[i]))
  }
  out
}

///|
/// Builds the 3 adapter cases for one `stream-*` shape in forward label order.
/// `chunks` is pre-sliced outside timing and divides `size` into equal chunks.
fn stream_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  full_view : BytesView,
  chunks : Array[BytesView],
) -> Array[BenchCase] {
  let impls = ["own-scalar", "own-simd", "mooncrypt"]
  let runs : Array[() -> Unit] = [
    () => {
      let h = @sha256.Hasher::new(simd=false)
      for chunk in chunks {
        h.write(chunk)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @sha256.Hasher::new(simd=true)
      for chunk in chunks {
        h.write(chunk)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @mc_sha2.Hasher::new()
      for chunk in chunks {
        h.write(chunk)
      }
      bench_keep_sink.keep(h.finish())
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(full_view.length(), size)
    assert_eq(chunks.length(), size / param)
    let expected = @sha256.hash(full_view)
    let h_scalar = @sha256.Hasher::new(simd=false)
    for chunk in chunks {
      h_scalar.write(chunk)
    }
    let h_simd = @sha256.Hasher::new(simd=true)
    for chunk in chunks {
      h_simd.write(chunk)
    }
    let h_mc = @mc_sha2.Hasher::new()
    for chunk in chunks {
      h_mc.write(chunk)
    }
    let r_scalar = h_scalar.digest()
    let r_simd = h_simd.digest()
    let r_mc = h_mc.finish()
    assert_eq(r_scalar, expected)
    assert_eq(r_simd, expected)
    assert_eq(r_mc, expected)
    assert_eq(r_scalar, r_simd)
    assert_eq(r_simd, r_mc)
  }
  let out : Array[BenchCase] = []
  for i in 0..<impls.length() {
    let name = "\{workload}:\{impls[i]}:\{size}:\{param}"
    out.push((name, verify, runs[i]))
  }
  out
}

///|
/// Collects all 15 shapes x 3 labels = 45 cases in forward shape and label order.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  for idx in 0..<sha256_shapes.length() {
    let (workload, size, param) = sha256_shapes[idx]
    if workload.has_prefix("stream-") {
      // Deterministic backing bytes built once per shape outside timing.
      let backing = bench_input_bytes(size, 0x51A70000UL + idx.to_uint64())
      let nchunks = size / param
      let chunks : Array[BytesView] = []
      for c in 0..<nchunks {
        chunks.push(backing[c * param:(c + 1) * param])
      }
      let full_view = backing[0:size]
      for c in stream_shape_cases(workload, size, param, full_view, chunks) {
        out.push(c)
      }
    } else {
      let backing = bench_input_bytes(size + 32, 0xBA5E0000UL + idx.to_uint64())
      let view = backing[param:param + size]
      for c in hash_shape_cases(workload, size, param, view) {
        out.push(c)
      }
    }
  }
  out
}

///|
test "sha256 benchmark adapters agree and form the exact 45-case inventory" {
  let cases = all_bench_cases()
  assert_eq(cases.length(), 45)
  let expected_names : Array[String] = []
  let impls = ["own-scalar", "own-simd", "mooncrypt"]
  for (workload, size, param) in sha256_shapes {
    for implementation in impls {
      expected_names.push("\{workload}:\{implementation}:\{size}:\{param}")
    }
  }
  assert_eq(expected_names.length(), 45)
  for i in 0..<cases.length() {
    let (name, verify, _) = cases[i]
    assert_true(name == expected_names[i])
    verify()
    for j in (i + 1)..<cases.length() {
      let (other_name, _, _) = cases[j]
      assert_true(name != other_name)
    }
  }
}

///|
test "bench sha256 public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("SHA256_BENCHMARK_REVERSE") == Some("1")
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
