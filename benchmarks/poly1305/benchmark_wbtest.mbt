// Poly1305 benchmarks: justjavac/poly1305 vs moonbitstack/mooncrypt (mac/poly1305).
//
// Case name contract: `<workload>:<implementation>:<size>:<param>` with labels in
// forward order `own-scalar` (`simd=false`), `own-simd` (`simd=true`), `mooncrypt`.
// - `mac-*`: `<size>` is input view byte length and `<param>` is view byte offset
//   (`0` or `1`) inside prebuilt backing `Bytes` (`backing[param:param + size]`).
// - `stream-*`: `<size>` is total message bytes and `<param>` is target chunk byte
//   size (`1024`, `4096`, `16384`, `64`, `65`). Chunks are pre-sliced `BytesView`
//   values outside timing whose lengths sum to `<size>` (last chunk may be short).
//   Each timed callback constructs a fresh authenticator for every label, writes
//   all pre-sliced chunks, and finalizes ONCE (`digest()` for ours, `finish()` for
//   mooncrypt). `mooncrypt` `finish()` consumes its instance in place, so a fresh
//   instance per callback is required; ours uses non-consuming `digest()` on local
//   limb copies (small internal difference documented in README benchmark section).
// - All `run` closures are non-raising (`try!` on pre-verified 32-byte key) and keep
//   results through `bench_keep_sink`. Expected tags come from a Python RFC 8439
//   big-integer oracle verified on RFC vectors.
// - Set `POLY1305_BENCHMARK_REVERSE=1` to iterate cases in reverse order (names unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (keeps results observable without DCE).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples from `_build/plans_batch6/poly1305.md`.
let poly1305_shapes : Array[(String, Int32, Int32)] = [
  ("mac-empty", 0, 0),
  ("mac-64", 64, 0),
  ("mac-1k", 1024, 0),
  ("mac-4k", 4096, 0),
  ("mac-4k-off1", 4096, 1),
  ("mac-64k", 65536, 0),
  ("mac-1m", 1048576, 0),
  ("stream-64k", 65536, 1024),
  ("stream-64k", 65536, 4096),
  ("stream-1m", 1048576, 16384),
  ("stream-small-chunks", 65536, 64),
  ("stream-unaligned-chunks", 65535, 65),
]

///|
/// Implementation labels in exact forward order shared by all 12 shapes.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "mooncrypt"]

///|
/// Python RFC 8439 big-int oracle expected tag hex strings for the 12 shapes in order.
let poly1305_expected : Array[String] = [
  "cc2884e0dd3995f14d4aa6025ebab713", "d853a78856254b8e03883c056a435037", "6ba624c425155d660fbdd9184caed753",
  "370f09b485c65e566655c0dbaa9626be", "8c43e4a466321a0868139c50b7a3808e", "1dd83f63ab0a909896a217d2675cc93d",
  "d9eb02e2301929b06d105fddf242e1be", "75db872d1aead9a26da846a3eb8b50eb", "bdc17a6cd33b1d3f44b14f3b97966bb7",
  "6459c3db338a9951ecb8363bf9ec6451", "f10397d7699e64a236b9e6eed58c4e14", "42fc16a7ddaffd831247a51765455c8c",
]

///|
/// Decodes one lowercase ASCII hex code unit into its integer value `0..15`.
fn bench_hex_digit(c : UInt16) -> Int32 {
  let v = c.to_int()
  if v >= 97 {
    v - 87
  } else {
    v - 48
  }
}

///|
/// Decodes an even-length hex string into freshly allocated `Bytes`.
fn bench_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (bench_hex_digit(s[i * 2]) << 4) | bench_hex_digit(s[i * 2 + 1])
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the fixed deterministic 32-byte benchmark one-time key (closed-form bytes).
fn make_bench_key() -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  for i in 0..<32 {
    out[i] = ((i * 73 + 41 + i % 5 * 19) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds deterministic backing bytes with closed-form byte formula matching Python.
fn make_bench_backing(n : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out[i] = ((i * 131 + i / 11 + seed * 17 + i % 64 * 3) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the 3 adapter cases for one `mac-*` shape in forward label order.
fn mac_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  key : Bytes,
  view : BytesView,
  expected_tag : Bytes,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(try! @poly1305.mac(key, view, simd=false)),
    () => bench_keep_sink.keep(try! @poly1305.mac(key, view, simd=true)),
    () => bench_keep_sink.keep(try! @mc_poly.mac(key, view)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    let expected_len = 16
    let rs = try! @poly1305.mac(key, view, simd=false)
    let rv = try! @poly1305.mac(key, view, simd=true)
    let rm = try! @mc_poly.mac(key, view)
    assert_eq(rs.length(), expected_len)
    assert_eq(rs, expected_tag)
    assert_eq(rv, expected_tag)
    assert_eq(rm, expected_tag)
    assert_eq(rv, rs)
    assert_eq(rm, rs)
  }
  let out : Array[BenchCase] = []
  for i in 0..<bench_labels.length() {
    let name = "\{workload}:\{bench_labels[i]}:\{size}:\{param}"
    out.push((name, verify, runs[i]))
  }
  out
}

///|
/// Builds the 3 adapter cases for one `stream-*` shape in forward label order.
/// Each timed `run` builds a fresh authenticator inside timing, writes all
/// pre-sliced `chunks`, and finalizes once.
fn stream_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  key : Bytes,
  full_view : BytesView,
  chunks : Array[BytesView],
  expected_tag : Bytes,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => {
      let h = try! @poly1305.Poly1305::new(key, simd=false)
      for c in chunks {
        h.write(c)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = try! @poly1305.Poly1305::new(key, simd=true)
      for c in chunks {
        h.write(c)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = try! @mc_poly.Poly1305::new(key)
      for c in chunks {
        h.write(c)
      }
      bench_keep_sink.keep(h.finish())
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(full_view.length(), size)
    assert_eq(chunks.length(), (size + param - 1) / param)
    let mut total = 0
    for i in 0..<chunks.length() {
      total += chunks[i].length()
      if i > 0 {
        assert_eq(
          chunks[i].start_offset(),
          chunks[i - 1].start_offset() + chunks[i - 1].length(),
        )
      }
    }
    assert_eq(total, size)
    if chunks.length() > 0 {
      assert_eq(chunks[0].start_offset(), full_view.start_offset())
    }
    let hs = try! @poly1305.Poly1305::new(key, simd=false)
    let hv = try! @poly1305.Poly1305::new(key, simd=true)
    let hm = try! @mc_poly.Poly1305::new(key)
    for c in chunks {
      hs.write(c)
      hv.write(c)
      hm.write(c)
    }
    let rs = hs.digest()
    let rv = hv.digest()
    let rm = hm.finish()
    assert_eq(rs.length(), 16)
    assert_eq(rs, expected_tag)
    assert_eq(rv, expected_tag)
    assert_eq(rm, expected_tag)
    assert_eq(rs, try! @poly1305.mac(key, full_view, simd=false))
    assert_eq(rm, try! @mc_poly.mac(key, full_view))
  }
  let out : Array[BenchCase] = []
  for i in 0..<bench_labels.length() {
    let name = "\{workload}:\{bench_labels[i]}:\{size}:\{param}"
    out.push((name, verify, runs[i]))
  }
  out
}

///|
/// Collects all 12 shapes x 3 labels = 36 cases in forward shape and label order.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  let key = make_bench_key()
  for idx in 0..<poly1305_shapes.length() {
    let (workload, size, param) = poly1305_shapes[idx]
    let backing = make_bench_backing(size + param + 64, 101 + idx)
    let expected_tag = bench_unhex(poly1305_expected[idx])
    if workload.has_prefix("stream-") {
      let view = backing[0:size]
      let chunks : Array[BytesView] = []
      let mut start = 0
      while start < size {
        let stop = if start + param < size { start + param } else { size }
        chunks.push(view[start:stop])
        start = stop
      }
      for
        c in stream_shape_cases(
          workload, size, param, key, view, chunks, expected_tag,
        ) {
        out.push(c)
      }
    } else {
      let view = backing[param:param + size]
      for c in mac_shape_cases(workload, size, param, key, view, expected_tag) {
        out.push(c)
      }
    }
  }
  out
}

///|
test "poly1305 benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(poly1305_shapes.length(), 12)
  assert_eq(poly1305_expected.length(), 12)
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = [
    "mac-empty:own-scalar:0:0", "mac-empty:own-simd:0:0", "mac-empty:mooncrypt:0:0",
    "mac-64:own-scalar:64:0", "mac-64:own-simd:64:0", "mac-64:mooncrypt:64:0", "mac-1k:own-scalar:1024:0",
    "mac-1k:own-simd:1024:0", "mac-1k:mooncrypt:1024:0", "mac-4k:own-scalar:4096:0",
    "mac-4k:own-simd:4096:0", "mac-4k:mooncrypt:4096:0", "mac-4k-off1:own-scalar:4096:1",
    "mac-4k-off1:own-simd:4096:1", "mac-4k-off1:mooncrypt:4096:1", "mac-64k:own-scalar:65536:0",
    "mac-64k:own-simd:65536:0", "mac-64k:mooncrypt:65536:0", "mac-1m:own-scalar:1048576:0",
    "mac-1m:own-simd:1048576:0", "mac-1m:mooncrypt:1048576:0", "stream-64k:own-scalar:65536:1024",
    "stream-64k:own-simd:65536:1024", "stream-64k:mooncrypt:65536:1024", "stream-64k:own-scalar:65536:4096",
    "stream-64k:own-simd:65536:4096", "stream-64k:mooncrypt:65536:4096", "stream-1m:own-scalar:1048576:16384",
    "stream-1m:own-simd:1048576:16384", "stream-1m:mooncrypt:1048576:16384", "stream-small-chunks:own-scalar:65536:64",
    "stream-small-chunks:own-simd:65536:64", "stream-small-chunks:mooncrypt:65536:64",
    "stream-unaligned-chunks:own-scalar:65535:65", "stream-unaligned-chunks:own-simd:65535:65",
    "stream-unaligned-chunks:mooncrypt:65535:65",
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
test "bench poly1305 public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("POLY1305_BENCHMARK_REVERSE") == Some("1")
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
