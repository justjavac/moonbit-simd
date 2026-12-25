// BLAKE2s benchmarks: justjavac/blake2s vs moonbitstack/mooncrypt (hash/blake2).
//
// Case name contract: `<workload>:<label>:<size>:<param>` with labels in exact
// forward order `own-scalar` (`simd=false`), `own-simd` (`simd=true`), `mooncrypt`.
// - `hash-*`/`keyed-*`: `<size>` is input view byte length and `<param>` is view
//   byte offset (`0` or `1`) inside deterministic backing `Bytes`
//   (`backing[param:param + size]`), `backing` length `size + param + 64` and
//   `backing[i] = ((i*131 + i/11 + idx*17 + (i%64)*3) & 0xFF)` for shape index `idx`.
// - `stream-*`: `<size>` is total message bytes and `<param>` is write chunk byte
//   size (pre-sliced `BytesView` chunks prepared outside timing). Every timed
//   callback constructs a fresh hasher for all three labels, writes all chunks,
//   and finalizes once (`digest()` for ours on local copies, `finish()` for
//   mooncrypt also on local copies). Digest length is 32 except `hash-out16-64k`
//   (`out_len = 16`); `keyed-64k` uses fixed deterministic 32-byte key bytes
//   `key[i] = (i*73 + 41 + (i%5)*19) & 0xFF`, other shapes pass empty `b""`.
// - All `run` closures are non-raising (`try!` only on our pre-verified inputs;
//   mooncrypt `hash`/`Hasher::new`/`write`/`finish` are non-raising and never use
//   `try!`) and pass results to `bench_keep_sink.keep`. `verify()` runs outside
//   timing and checks offline Python `hashlib.blake2s` expected digests.
// - Setting BLAKE2S_BENCHMARK_REVERSE to `1` iterates cases in reverse order
//   (case names themselves unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (keeps results observable without DCE).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples from the batch-7 BLAKE2s inventory.
let blake2s_shapes : Array[(String, Int32, Int32)] = [
  ("hash-empty", 0, 0),
  ("hash-64", 64, 0),
  ("hash-1k", 1024, 0),
  ("hash-4k-off1", 4096, 1),
  ("hash-64k", 65536, 0),
  ("hash-1m", 1048576, 0),
  ("keyed-64k", 65536, 0),
  ("hash-out16-64k", 65536, 0),
  ("stream-64k", 65536, 1024),
  ("stream-64k", 65536, 4096),
  ("stream-small-chunks", 65536, 64),
  ("stream-1m", 1048576, 16384),
]

///|
/// Implementation labels in exact forward order shared by all 12 shapes.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "mooncrypt"]

///|
/// Offline Python `hashlib.blake2s` expected digest hex aligned with shape order.
let blake2s_expected_hex : Array[String] = [
  "69217a3079908094e11121d042354a7c1f55b6482ca1a51e1b250dfd1ed0eef9", "2574dce1378e86f5d5068aaef0b49674f143089091514261388c2908bfc37f49",
  "d5010b9fb7cc0a2ff6b6e5831d4de351920f0d41f07343b932490a7cc9756480", "f767bbc0f3a51ea2c9f24adfffc16da6f9770ec9868c8d2db2003be192649558",
  "e6bd01cb4e5847bc9f41b78c77d3ac03bc24bea82b18a8fd1b74a4c08544cb05", "21cb00ec61824296c55e469af57dda7b54da051cc7a85541d26f5e9ea28690de",
  "e22239258af6bfada7ed5110b2bdf32bcf4d96143403b9af64cb68a825a9f2b3", "d01e35e40e136fe170bccb4a65d0467d",
  "b295c5621708c23df13380cad323b57115a8b1104d5ff96883781b356d8188e2", "3b0c7ef3d876b1c6db05802b5b1e44996c3887107a284246885e193bf1e2e0c5",
  "8ce371a576cb04ea3ac73c3df827ddd39f55d95f83107f3189c93ecf006aebcd", "8b5e7c19773e5816ed5bc745af48af1adb56dbb0b54780ecf22daf44b58c4bc6",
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
/// Decodes an even-length lowercase hex string into freshly allocated `Bytes`.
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
/// Builds deterministic backing bytes with the exact closed-form shape formula.
fn make_bench_backing(n : Int32, idx : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out[i] = ((i * 131 + i / 11 + idx * 17 + i % 64 * 3) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the fixed deterministic 32-byte benchmark key (closed-form bytes).
fn make_bench_key() -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  for i in 0..<32 {
    out[i] = ((i * 73 + 41 + i % 5 * 19) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the 3 adapter cases for one `hash-*`/`keyed-*` shape in label order.
fn hash_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  out_len : Int32,
  key : Bytes,
  view : BytesView,
  expected : Bytes,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => {
      bench_keep_sink.keep(try! @blake2s.hash(view, out_len~, key~, simd=false))
    },
    () => {
      bench_keep_sink.keep(try! @blake2s.hash(view, out_len~, key~, simd=true))
    },
    () => {
      bench_keep_sink.keep(
        @mc_blake2.hash(view, kind=@mc_blake2.Blake2s, len=out_len, key~),
      )
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    assert_eq(expected.length(), out_len)
    let rs = try! @blake2s.hash(view, out_len~, key~, simd=false)
    let rv = try! @blake2s.hash(view, out_len~, key~, simd=true)
    let rm = @mc_blake2.hash(view, kind=@mc_blake2.Blake2s, len=out_len, key~)
    assert_eq(rs.length(), out_len)
    assert_eq(rv.length(), out_len)
    assert_eq(rm.length(), out_len)
    assert_eq(rs, expected)
    assert_eq(rv, expected)
    assert_eq(rm, expected)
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
fn stream_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  full_view : BytesView,
  chunks : Array[BytesView],
  expected : Bytes,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => {
      let h = try! @blake2s.Blake2s::new(out_len=32, simd=false)
      for c in chunks {
        h.write(c)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = try! @blake2s.Blake2s::new(out_len=32, simd=true)
      for c in chunks {
        h.write(c)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @mc_blake2.Hasher::new(kind=@mc_blake2.Blake2s, len=32)
      for c in chunks {
        h.write(c)
      }
      bench_keep_sink.keep(h.finish())
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(full_view.length(), size)
    assert_eq(size % param, 0)
    assert_eq(chunks.length(), (size + param - 1) / param)
    let mut total = 0
    for i in 0..<chunks.length() {
      total += chunks[i].length()
      assert_eq(chunks[i].length(), param)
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
    let hs = try! @blake2s.Blake2s::new(out_len=32, simd=false)
    let hv = try! @blake2s.Blake2s::new(out_len=32, simd=true)
    let hm = @mc_blake2.Hasher::new(kind=@mc_blake2.Blake2s, len=32)
    for c in chunks {
      hs.write(c)
      hv.write(c)
      hm.write(c)
    }
    let rs = hs.digest()
    let rv = hv.digest()
    let rm = hm.finish()
    assert_eq(rs.length(), 32)
    assert_eq(rs, expected)
    assert_eq(rv, expected)
    assert_eq(rm, expected)
    assert_eq(hs.digest(), rs)
    assert_eq(hm.finish(), rm)
    assert_eq(try! @blake2s.hash(full_view, out_len=32, simd=false), expected)
    assert_eq(
      @mc_blake2.hash(full_view, kind=@mc_blake2.Blake2s, len=32),
      expected,
    )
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
  let bench_key = make_bench_key()
  for idx in 0..<blake2s_shapes.length() {
    let (workload, size, param) = blake2s_shapes[idx]
    let backing = make_bench_backing(size + param + 64, idx)
    let expected = bench_unhex(blake2s_expected_hex[idx])
    let out_len : Int32 = if workload == "hash-out16-64k" { 16 } else { 32 }
    let key : Bytes = if workload.has_prefix("keyed-") {
      bench_key
    } else {
      b""
    }
    if workload.has_prefix("stream-") {
      let view = backing[0:size]
      let chunks : Array[BytesView] = []
      let mut start = 0
      while start < size {
        let stop = if start + param < size { start + param } else { size }
        chunks.push(view[start:stop])
        start = stop
      }
      for c in stream_shape_cases(workload, size, param, view, chunks, expected) {
        out.push(c)
      }
    } else {
      let view = backing[param:param + size]
      for
        c in hash_shape_cases(
          workload, size, param, out_len, key, view, expected,
        ) {
        out.push(c)
      }
    }
  }
  out
}

///|
test "blake2s benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(blake2s_shapes.length(), 12)
  assert_eq(bench_labels, ["own-scalar", "own-simd", "mooncrypt"])
  assert_eq(blake2s_expected_hex.length(), 12)
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = [
    "hash-empty:own-scalar:0:0", "hash-empty:own-simd:0:0", "hash-empty:mooncrypt:0:0",
    "hash-64:own-scalar:64:0", "hash-64:own-simd:64:0", "hash-64:mooncrypt:64:0",
    "hash-1k:own-scalar:1024:0", "hash-1k:own-simd:1024:0", "hash-1k:mooncrypt:1024:0",
    "hash-4k-off1:own-scalar:4096:1", "hash-4k-off1:own-simd:4096:1", "hash-4k-off1:mooncrypt:4096:1",
    "hash-64k:own-scalar:65536:0", "hash-64k:own-simd:65536:0", "hash-64k:mooncrypt:65536:0",
    "hash-1m:own-scalar:1048576:0", "hash-1m:own-simd:1048576:0", "hash-1m:mooncrypt:1048576:0",
    "keyed-64k:own-scalar:65536:0", "keyed-64k:own-simd:65536:0", "keyed-64k:mooncrypt:65536:0",
    "hash-out16-64k:own-scalar:65536:0", "hash-out16-64k:own-simd:65536:0", "hash-out16-64k:mooncrypt:65536:0",
    "stream-64k:own-scalar:65536:1024", "stream-64k:own-simd:65536:1024", "stream-64k:mooncrypt:65536:1024",
    "stream-64k:own-scalar:65536:4096", "stream-64k:own-simd:65536:4096", "stream-64k:mooncrypt:65536:4096",
    "stream-small-chunks:own-scalar:65536:64", "stream-small-chunks:own-simd:65536:64",
    "stream-small-chunks:mooncrypt:65536:64", "stream-1m:own-scalar:1048576:16384",
    "stream-1m:own-simd:1048576:16384", "stream-1m:mooncrypt:1048576:16384",
  ]
  assert_eq(expected_names.length(), 36)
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
test "bench blake2s public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("BLAKE2S_BENCHMARK_REVERSE") == Some("1")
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
