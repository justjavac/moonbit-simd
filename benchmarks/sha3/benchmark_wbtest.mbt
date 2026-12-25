// SHA3-256 benchmarks: justjavac/sha3 vs moonbitlang/core/crypto/sha3.
//
// Case name contract: `<workload>:<implementation>:<size>:<param>`.
// - Labels: `own-scalar` (`simd=false`), `own-simd` (`simd=true`), `core` (`@core_sha3`).
// - `hash-*`: `<size>` is view byte length and `<param>` is view byte offset (`0` or `1`).
// - `stream-*`: `<size>` is total bytes and `<param>` is write chunk size (divides size).
// - `batch-*`: `<size>` is total bytes across all messages and `<param>` is message count.
// - Set `SHA3_BENCHMARK_REVERSE=1` to iterate cases in reverse order (names unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
/// `verify` runs outside timing; `run` is non-raising and keeps its result.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Shared keep sink used inside timed closures so values stay observable.
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples for SHA3-256 benchmarks.
let sha3_shapes : Array[(String, Int32, Int32)] = [
  ("hash-empty", 0, 0),
  ("hash-64", 64, 0),
  ("hash-1k", 1024, 0),
  ("hash-1k-off1", 1024, 1),
  ("hash-64k", 65536, 0),
  ("hash-1m", 1048576, 0),
  ("batch-small", 512, 16),
  ("batch-64x64", 4096, 64),
  ("batch-256x64", 16384, 256),
  ("batch-64x1k", 65536, 64),
  ("stream-64k", 65536, 4096),
  ("stream-1m", 1048576, 16384),
]

///|
/// Offline Python `hashlib.sha3_256` hex digests aligned with `sha3_shapes` indices
/// (`""` in batch slots, where each element is verified against `hash` and `sum256`).
let sha3_expected_hex : Array[String] = [
  "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a", // hash-empty
   "66cef004a2dfeb375bdbbf26e3119a99445f1e122e15b143e232b72f14cc3883", // hash-64
   "7d56cb7459f2a743214b811485d7ea4dbe6b85507538a155daef4ad600f53bab", // hash-1k
   "af63310119060d9d3cd1cf9c4fb64a971279bd577c8cf7d963ac424ffab4bd8c", // hash-1k-off1
   "1e0e2ba34e8349a6140951e60f42f4f095be8714739c15a910bd90d46a1058b0", // hash-64k
   "183ae7e619a26a35df9721cedce8421b7e8273cdf5e5f1d68f111131f1e4fbb9", // hash-1m
   "", // batch-small
   "", // batch-64x64
   "", // batch-256x64
   "", // batch-64x1k
   "e8a312266998d8b5cc57d6100c6fb277dd2531ae7bdab157e03cec9a29c32c7e", // stream-64k
   "27014b2f9fb33212912e48f76f8ede92723e66ef7583e1fc3cc08e7e977e2909", // stream-1m
]

///|
/// Closed-form deterministic benchmark byte `i` for a given `seed`.
#inline
fn bench_shape_byte(i : Int32, seed : Int32) -> Byte {
  ((i * 131 + (i >> 5) * 17 + seed) & 255).to_byte()
}

///|
/// Builds `n` deterministic benchmark bytes for `seed` outside timed regions.
fn bench_shape_bytes(n : Int32, seed : Int32) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    arr[i] = bench_shape_byte(i, seed)
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Decodes one ASCII hex digit for expected digest comparison.
fn bench_hex_val(c : Char) -> Int32 {
  match c {
    '0'..<='9' => c.to_int() - '0'.to_int()
    'a'..<='f' => c.to_int() - 'a'.to_int() + 10
    _ => abort("invalid hex digit")
  }
}

///|
/// Decodes an even-length hex string into `Bytes`.
fn bench_hex_to_bytes(s : String) -> Bytes {
  let out : Array[Byte] = []
  let mut hi = 0
  let mut have_hi = false
  for c in s {
    let d = bench_hex_val(c)
    if have_hi {
      out.push(((hi << 4) | d).to_byte())
      have_hi = false
    } else {
      hi = d
      have_hi = true
    }
  }
  Bytes::from_array(out)
}

///|
/// Reference batch adapter over `@core_sha3.sum256` with symmetric fresh output allocation.
fn core_hash_many(views : Array[BytesView]) -> Array[Bytes] {
  let out = Array::make(views.length(), b"")
  for i in 0..<views.length() {
    out[i] = @core_sha3.sum256(views[i])
  }
  out
}

///|
/// Builds the 3 adapter cases for one `hash-*` shape in forward label order.
fn hash_shape_cases(
  idx : Int32,
  workload : String,
  size : Int32,
  param : Int32,
  view : BytesView,
) -> Array[BenchCase] {
  let impls = ["own-scalar", "own-simd", "core"]
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(@sha3.hash(view, simd=false)),
    () => bench_keep_sink.keep(@sha3.hash(view, simd=true)),
    () => bench_keep_sink.keep(@core_sha3.sum256(view)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    let expected = bench_hex_to_bytes(sha3_expected_hex[idx])
    assert_eq(expected.length(), 32)
    let r1 = @sha3.hash(view, simd=false)
    let r2 = @sha3.hash(view, simd=true)
    let r3 = @core_sha3.sum256(view)
    assert_eq(r1, expected)
    assert_eq(r2, expected)
    assert_eq(r3, expected)
  }
  let out : Array[BenchCase] = []
  for i in 0..<impls.length() {
    let name = "\{workload}:\{impls[i]}:\{size}:\{param}"
    out.push((name, verify, runs[i]))
  }
  out
}

///|
/// Builds the 3 adapter cases for one `batch-*` shape in forward label order.
fn batch_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  views : Array[BytesView],
) -> Array[BenchCase] {
  let impls = ["own-scalar", "own-simd", "core"]
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(@sha3.hash_many(views, simd=false)),
    () => bench_keep_sink.keep(@sha3.hash_many(views, simd=true)),
    () => bench_keep_sink.keep(core_hash_many(views)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(size % param, 0)
    assert_eq(views.length(), param)
    let mut total = 0
    for v in views {
      total += v.length()
    }
    assert_eq(total, size)
    let r1 = @sha3.hash_many(views, simd=false)
    let r2 = @sha3.hash_many(views, simd=true)
    let r3 = core_hash_many(views)
    assert_eq(r1.length(), param)
    assert_eq(r2.length(), param)
    assert_eq(r3.length(), param)
    for j in 0..<param {
      let scalar_one = @sha3.hash(views[j], simd=false)
      assert_eq(r1[j], scalar_one)
      assert_eq(r2[j], scalar_one)
      assert_eq(r3[j], scalar_one)
      assert_eq(r3[j], @core_sha3.sum256(views[j]))
    }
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
fn stream_shape_cases(
  idx : Int32,
  workload : String,
  size : Int32,
  param : Int32,
  full_view : BytesView,
  chunks : Array[BytesView],
) -> Array[BenchCase] {
  let impls = ["own-scalar", "own-simd", "core"]
  let runs : Array[() -> Unit] = [
    () => {
      let h = @sha3.Hasher::new(simd=false)
      for chunk in chunks {
        h.write(chunk)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @sha3.Hasher::new(simd=true)
      for chunk in chunks {
        h.write(chunk)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @core_sha3.Sha3::new256()
      for chunk in chunks {
        h.update(chunk)
      }
      bench_keep_sink.keep(h.finish())
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(full_view.length(), size)
    assert_eq(chunks.length(), size / param)
    assert_eq(size % param, 0)
    let expected = bench_hex_to_bytes(sha3_expected_hex[idx])
    assert_eq(expected, @sha3.hash(full_view, simd=false))
    assert_eq(expected, @core_sha3.sum256(full_view))
    let h1 = @sha3.Hasher::new(simd=false)
    let h2 = @sha3.Hasher::new(simd=true)
    let h3 = @core_sha3.Sha3::new256()
    for chunk in chunks {
      h1.write(chunk)
      h2.write(chunk)
      h3.update(chunk)
    }
    assert_eq(h1.digest(), expected)
    assert_eq(h2.digest(), expected)
    assert_eq(h3.finish(), expected)
    assert_eq(h3.finish(), h3.finish())
  }
  let out : Array[BenchCase] = []
  for i in 0..<impls.length() {
    let name = "\{workload}:\{impls[i]}:\{size}:\{param}"
    out.push((name, verify, runs[i]))
  }
  out
}

///|
/// Collects all 12 shapes x 3 labels = 36 cases in forward shape and label order.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  for idx in 0..<sha3_shapes.length() {
    let (workload, size, param) = sha3_shapes[idx]
    let seed = idx * 37 + 11
    if workload.has_prefix("stream-") {
      let backing = bench_shape_bytes(size + 32, seed)
      let nchunks = size / param
      let chunks : Array[BytesView] = []
      for c in 0..<nchunks {
        chunks.push(backing[c * param:(c + 1) * param])
      }
      let full_view = backing[0:size]
      for c in stream_shape_cases(idx, workload, size, param, full_view, chunks) {
        out.push(c)
      }
    } else if workload.has_prefix("batch-") {
      let m_len = size / param
      let backing = bench_shape_bytes(size + 64, seed)
      let views : Array[BytesView] = []
      for i in 0..<param {
        views.push(backing[i * m_len:(i + 1) * m_len])
      }
      for c in batch_shape_cases(workload, size, param, views) {
        out.push(c)
      }
    } else {
      let backing = bench_shape_bytes(size + param + 32, seed)
      let view = backing[param:param + size]
      for c in hash_shape_cases(idx, workload, size, param, view) {
        out.push(c)
      }
    }
  }
  out
}

///|
test "sha3 benchmark adapters agree and form the exact 36-case inventory" {
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  assert_eq(sha3_expected_hex.length(), 12)
  let expected_names : Array[String] = []
  let impls = ["own-scalar", "own-simd", "core"]
  for (workload, size, param) in sha3_shapes {
    for implementation in impls {
      expected_names.push("\{workload}:\{implementation}:\{size}:\{param}")
    }
  }
  assert_eq(expected_names.length(), 36)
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
test "bench sha3 public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("SHA3_BENCHMARK_REVERSE") == Some("1")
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
