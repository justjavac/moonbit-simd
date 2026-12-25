// SHA-512 benchmarks: justjavac/sha512 vs moonbitstack/mooncrypt/hash/sha2
// (explicit `kind = @mc_sha2.Sha512` on every mooncrypt call).
//
// Case name contract: `<workload>:<implementation>:<size>:<param>`.
// - `<implementation>` is `own-scalar` (`@sha512.hash(..., simd=false)` or
//   `Hasher::new(simd=false)`), `own-simd` (`simd=true`), or `mooncrypt`
//   (`@mc_sha2.hash(view, kind=@mc_sha2.Sha512)` or
//   `@mc_sha2.Hasher::new(kind=@mc_sha2.Sha512)` -> `.finish()`).
// - `hash-*` workloads: `<size>` is view byte length, `<param>` is the input
//   view byte offset (`0` or `1`) in prebuilt backing `Bytes`.
// - `stream-*` workloads: `<size>` is total input byte count and `<param>` is
//   the write chunk byte size (`1024`, `4096`, `16384`, or `128` -- each
//   divides `<size>` evenly). Chunks are pre-sliced `BytesView` values; every
//   timed call constructs a fresh hasher inside timing, writes the chunks,
//   and reads non-consuming `digest()` / `finish()` into `.keep`.
// - Set `SHA512_BENCHMARK_REVERSE=1` to iterate cases in reverse order without
//   changing case names.

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
/// `verify` raises on assertion failure and runs outside timed regions only;
/// `run` is non-raising and calls `.keep` on its result inside timing.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Shared `@bench.T` sink used by `run` closures so `all_bench_cases()` stays
/// parameterless. `Bench::keep` only stores into `_storage` (never read by
/// `Bench::bench`), so keeping values on this sink has identical optimizer
/// visibility and timing semantics for all labels.
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact `(workload, size, param)` shapes for SHA-512 benchmarks.
let sha512_shapes : Array[(String, Int32, Int32)] = [
  ("hash-empty", 0, 0),
  ("hash-128", 128, 0),
  ("hash-1k", 1024, 0),
  ("hash-1k-off1", 1024, 1),
  ("hash-64k", 65536, 0),
  ("hash-64k-off1", 65536, 1),
  ("hash-1m", 1048576, 0),
  ("hash-1m-off1", 1048576, 1),
  ("stream-64k", 65536, 1024),
  ("stream-64k", 65536, 4096),
  ("stream-1m", 1048576, 16384),
  ("stream-small-chunks", 65536, 128),
]

///|
/// Offline Python `hashlib.sha512` hex digests of the 12 benchmark inputs above,
/// in exact `sha512_shapes` order (verified in `verify` closures).
let sha512_expected_hex : Array[String] = [
  "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
  "74088a17c3cdb5af57288542c40f9ad372e2fac143f7e10485f59b64b8940002a2524f5e8ff8003a6d691cd9888e1178827ea7f39f2b140fc1bdefe786cb4334",
  "fb87979861733ecf24c01dc5d8c01f93341f81575488dbc0837a53214a64499a60b85ecc036179faf027a148fe52202c55c09c9dddc5e3e95323120c122fb173",
  "af8ac47e87c9eac9c6177f9cf4505d87517cbbd127ec517b838287404a38d26462b6191d0c02dab488517a9ae6a5be6c69b4da4598ce84ea520739161ced0e75",
  "9057bd0cee937cdbe4b2fe368b7e7ba01ee1dfd23a5c7e9c4b373b8d5300a90cebc8e0966e1c40aea8c4d7be3f3fff40c2806d57ce7d0ddb7edefaddfe49af7c",
  "453869151ad99d388f0ac5ac17734e31c865889ff3f307e51a4db0f9e0e563761f59ef8fc68dd7dee1d2f988397d28e4d7490484b048dc9eaa5c73e5a341598e",
  "e31242ef17232c4d6232ad642ce85bbd8fcb6e4c5d71347335c9ba9752d97c6b8ce8deddff9e2898afbabb22289d379fcd8f42436ad34ea3526d62368d3a5f1c",
  "bc0a22d6583e03e6c73e32b4fd80a21a45dcb15a7d72e12370fa06d3f86d26401ec05194540a573564c8d9d1f4f948aa21b39da2b10a17af30c8833e8c66624a",
  "005ff6081c54805f05883cc6905eaf607cde2e5955d727cc46ceac7e11f9d6a10bb0090f9b13ef8dd294bd5c7d4af13b7184762c5392c9f0e114e2ab0bfdfaee",
  "77b6ab0c4980dbf59f1b667d98e2d644bb63207c8ee9a4847d66296f8a94fcfea25466acf0d1a90c1f1e3dc5afcf810d6e45826524c48b38c68399877590c91e",
  "30c49ccf1f61743553f82c5307d832be3392eee88093b066b92c8d59f4d5e0b730c83535a858de3229e19334af92798aab944ac0da13b4b0d3551aa191c0abee",
  "139b4937d6fccefa540a34730c0f9be3f088409cf761b8e00efa6ebaf6cb6999ae2c3de565d63c6d83ece8f7bcfa244c6c54fc3dba0eaec093f9a886cd7735df",
]

///|
/// Decodes one lowercase ASCII hex digit into `0..15`.
fn hex_digit(c : Char) -> Int32 {
  match c {
    '0'..<='9' => c.to_int() - '0'.to_int()
    'a'..<='f' => c.to_int() - 'a'.to_int() + 10
    _ => abort("bad hex digit in expected digest")
  }
}

///|
/// Decodes a 128-character SHA-512 hex string into 64-byte `Bytes`.
fn decode_hex(s : String) -> Bytes {
  let arr = FixedArray::make(64, b'\x00')
  let chars = s.to_array()
  for i in 0..<64 {
    arr[i] = ((hex_digit(chars[2 * i]) << 4) | hex_digit(chars[2 * i + 1])).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Builds deterministic benchmark backing bytes with closed-form byte formula
/// `arr[i] = (i * 73 + seed) & 0xFF` (mirrored identically in the Python offline
/// expected-digest generator, zero drift across labels and backends).
fn bench_input_bytes(n : Int32, seed : Int32) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    arr[i] = ((i * 73 + seed) & 0xFF).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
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
  let expected_digest = decode_hex(sha512_expected_hex[idx])
  let impls = ["own-scalar", "own-simd", "mooncrypt"]
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(@sha512.hash(view, simd=false)),
    () => bench_keep_sink.keep(@sha512.hash(view, simd=true)),
    () => bench_keep_sink.keep(@mc_sha2.hash(view, kind=@mc_sha2.Sha512)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    let r_scalar = @sha512.hash(view, simd=false)
    let r_simd = @sha512.hash(view, simd=true)
    let r_mc = @mc_sha2.hash(view, kind=@mc_sha2.Sha512)
    assert_eq(r_scalar, expected_digest)
    assert_eq(r_simd, expected_digest)
    assert_eq(r_mc, expected_digest)
    assert_eq(r_scalar, r_simd)
    assert_eq(r_simd, r_mc)
    assert_eq(r_scalar.length(), 64)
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
  idx : Int32,
  workload : String,
  size : Int32,
  param : Int32,
  full_view : BytesView,
  chunks : Array[BytesView],
) -> Array[BenchCase] {
  let expected_digest = decode_hex(sha512_expected_hex[idx])
  let impls = ["own-scalar", "own-simd", "mooncrypt"]
  let runs : Array[() -> Unit] = [
    () => {
      let h = @sha512.Hasher::new(simd=false)
      for chunk in chunks {
        h.write(chunk)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @sha512.Hasher::new(simd=true)
      for chunk in chunks {
        h.write(chunk)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @mc_sha2.Hasher::new(kind=@mc_sha2.Sha512)
      for chunk in chunks {
        h.write(chunk)
      }
      bench_keep_sink.keep(h.finish())
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(size % param, 0)
    assert_eq(full_view.length(), size)
    assert_eq(chunks.length(), size / param)
    let expected_one = @sha512.hash(full_view, simd=false)
    assert_eq(expected_one, expected_digest)
    let h_scalar = @sha512.Hasher::new(simd=false)
    for chunk in chunks {
      h_scalar.write(chunk)
    }
    let h_simd = @sha512.Hasher::new(simd=true)
    for chunk in chunks {
      h_simd.write(chunk)
    }
    let h_mc = @mc_sha2.Hasher::new(kind=@mc_sha2.Sha512)
    for chunk in chunks {
      h_mc.write(chunk)
    }
    let r_scalar = h_scalar.digest()
    let r_simd = h_simd.digest()
    let r_mc = h_mc.finish()
    assert_eq(r_scalar, expected_digest)
    assert_eq(r_simd, expected_digest)
    assert_eq(r_mc, expected_digest)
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
/// Collects all 12 shapes x 3 labels = 36 cases in forward shape and label order.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  for idx in 0..<sha512_shapes.length() {
    let (workload, size, param) = sha512_shapes[idx]
    let seed = (idx * 37 + 11) & 0xFF
    if workload.has_prefix("stream-") {
      let backing = bench_input_bytes(size + 32, seed)
      let nchunks = size / param
      let chunks : Array[BytesView] = []
      for c in 0..<nchunks {
        chunks.push(backing[c * param:(c + 1) * param])
      }
      let full_view = backing[0:size]
      for c in stream_shape_cases(idx, workload, size, param, full_view, chunks) {
        out.push(c)
      }
    } else {
      let backing = bench_input_bytes(size + param + 32, seed)
      let view = backing[param:param + size]
      for c in hash_shape_cases(idx, workload, size, param, view) {
        out.push(c)
      }
    }
  }
  out
}

///|
test "sha512 benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(sha512_expected_hex.length(), 12)
  assert_eq(sha512_shapes.length(), 12)
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = []
  let impls = ["own-scalar", "own-simd", "mooncrypt"]
  for (workload, size, param) in sha512_shapes {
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
test "bench sha512 public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("SHA512_BENCHMARK_REVERSE") == Some("1")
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
