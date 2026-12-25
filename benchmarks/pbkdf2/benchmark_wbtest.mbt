// PBKDF2-HMAC-SHA256 benchmarks: justjavac/pbkdf2 vs moonbitlang/core/crypto/pbkdf2.
//
// Case name contract: `<workload>:<label>:<size>:<param>` with labels in exact
// forward order `own-scalar` (`simd=false`), `own-simd` (`simd=true`), `core`.
// `<size>` is PBKDF2 iteration count `iter` (`c` per RFC 8018) and `<param>` is
// derived key byte length `key_len`. Every label receives identical prebuilt
// 16-byte `password` and 16-byte `salt` views prepared outside timing; each
// timed callback runs the public one-shot derivation returning fresh `Bytes`
// (including HMAC pad setup, all iteration chains, and output allocation).
// Expected hex strings come from Python `hashlib.pbkdf2_hmac('sha256', ...)`.
// Set `PBKDF2_BENCHMARK_REVERSE=1` to iterate cases in reverse (names unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (keeps results observable without DCE).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples (`size` = `iter`, `param` = `key_len`).
let pbkdf2_shapes : Array[(String, Int32, Int32)] = [
  ("pbkdf2-k32", 16, 32),
  ("pbkdf2-k32", 256, 32),
  ("pbkdf2-k32", 1024, 32),
  ("pbkdf2-k64", 64, 64),
  ("pbkdf2-k64", 256, 64),
  ("pbkdf2-k64", 1024, 64),
  ("pbkdf2-k128", 64, 128),
  ("pbkdf2-k128", 256, 128),
  ("pbkdf2-k128", 1024, 128),
  ("pbkdf2-k160", 256, 160),
  ("pbkdf2-c16-k128", 16, 128),
  ("pbkdf2-c4096-k64", 4096, 64),
]

///|
/// Implementation labels in exact forward order shared by all 12 shapes.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "core"]

///|
/// Python `hashlib.pbkdf2_hmac('sha256', ...)` expected key hex for the 12 shapes in order.
let pbkdf2_expected : Array[String] = [
  "82c728d019ac66012e8a9dc8cc656251fbcc19860fdc77572ebfcc90e9e7e516", "a5fcfb868b492b68f342ff1c1faf9afbf858abd768024019ef009407187f1aac",
  "cda761574e8beb09500a31ccae971157046500496507a82738073f8958149161", "379479e189e1a3ccd5626b2e07e896343c9935c5c85ba4e8c234e809cb3eacf4d2a0384989b6f7c39b8cb94723258f7c55cf36741bb1f9826e0df72b9ceb60e8",
  "a5fcfb868b492b68f342ff1c1faf9afbf858abd768024019ef009407187f1aaccc6427568fd245ddd75c48b22140dae427a92149ecdfa424d8cbe3e8a84b3eb4",
  "cda761574e8beb09500a31ccae971157046500496507a82738073f8958149161396fa658bd7e2c80068d5b5896514299062693b63ada20100789e8cdbe254c6b",
  "379479e189e1a3ccd5626b2e07e896343c9935c5c85ba4e8c234e809cb3eacf4d2a0384989b6f7c39b8cb94723258f7c55cf36741bb1f9826e0df72b9ceb60e8f4d3cc64adc3d4c790e80282c93b11604d3290422d763c61b4f9fbfe5cc5a36ccf04123c26a370589445d102fba0979e048b41d45a4f9f8ac02417715367f6fc",
  "a5fcfb868b492b68f342ff1c1faf9afbf858abd768024019ef009407187f1aaccc6427568fd245ddd75c48b22140dae427a92149ecdfa424d8cbe3e8a84b3eb4710caaf8fde60f7b1571acd1197bffb07b582c6c395d7d60ce60521893fde8a8e6499d809c3b01f6cf7dc0ba4ebbd9a7a651713f0d9e1858dabbc97382ae3a0e",
  "cda761574e8beb09500a31ccae971157046500496507a82738073f8958149161396fa658bd7e2c80068d5b5896514299062693b63ada20100789e8cdbe254c6b1e74b40f8a3814e180249d6ce512b1d2dea472ba0a1ea0466ee87b84b8ebc0100befc12229b479b66be1c5aabe6f51784d7769227f12f83f8ef3425546ca1b9a",
  "a5fcfb868b492b68f342ff1c1faf9afbf858abd768024019ef009407187f1aaccc6427568fd245ddd75c48b22140dae427a92149ecdfa424d8cbe3e8a84b3eb4710caaf8fde60f7b1571acd1197bffb07b582c6c395d7d60ce60521893fde8a8e6499d809c3b01f6cf7dc0ba4ebbd9a7a651713f0d9e1858dabbc97382ae3a0e55959307be45f3568d7f8737ab6802eacb7f4aca2979e85aa9d2075c13077df4",
  "82c728d019ac66012e8a9dc8cc656251fbcc19860fdc77572ebfcc90e9e7e516fcb982a86907fe23b4312400b49369a1aa4902a2f262ebd79948913857f597c0f55dd70b9440837d0b244631ac534a4e42786d056960919f21116dd87ca7db517de0f79ba131d8807fb5465a51a333227a8c8664d83a4646e01e3f3cceb3c25e",
  "26b72fddd2ed148375530b3d5208670b4f0a87b5e038fd89f16d5f5a731ff3954f09813f97b1619db892bf1e055b480baccaf29ccbd776bf178779754466807a",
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
/// Builds the fixed 16-byte deterministic benchmark password (`(i * 73 + 41) & 0xFF`).
fn make_bench_pw() -> Bytes {
  let out = FixedArray::make(16, b'\x00')
  for i in 0..<16 {
    out[i] = ((i * 73 + 41) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the fixed 16-byte deterministic benchmark salt (`(i * 151 + 199) & 0xFF`).
fn make_bench_salt() -> Bytes {
  let out = FixedArray::make(16, b'\x00')
  for i in 0..<16 {
    out[i] = ((i * 151 + 199) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the 3 adapter cases for one PBKDF2 shape in forward label order.
fn shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  pw_view : BytesView,
  salt_view : BytesView,
  expected : Bytes,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => {
      bench_keep_sink.keep(
        try! @pbkdf2.key(
          pw_view,
          salt_view,
          iter=size,
          key_len=param,
          simd=false,
        ),
      )
    },
    () => {
      bench_keep_sink.keep(
        try! @pbkdf2.key(
          pw_view,
          salt_view,
          iter=size,
          key_len=param,
          simd=true,
        ),
      )
    },
    () => {
      bench_keep_sink.keep(
        try! @core_pbkdf.key(
          @core_crypto.Sha256,
          password=pw_view,
          salt=salt_view,
          iter=size,
          key_len=param,
        ),
      )
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    let rs = @pbkdf2.key(
      pw_view,
      salt_view,
      iter=size,
      key_len=param,
      simd=false,
    )
    let rv = @pbkdf2.key(
      pw_view,
      salt_view,
      iter=size,
      key_len=param,
      simd=true,
    )
    let rm = @core_pbkdf.key(
      @core_crypto.Sha256,
      password=pw_view,
      salt=salt_view,
      iter=size,
      key_len=param,
    )
    assert_eq(rs.length(), param)
    assert_eq(rv.length(), param)
    assert_eq(rm.length(), param)
    assert_eq(rs, expected)
    assert_eq(rv, expected)
    assert_eq(rm, expected)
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
/// Collects all 12 shapes x 3 labels = 36 cases in forward shape and label order.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  let pw = make_bench_pw()
  let salt = make_bench_salt()
  let pw_view : BytesView = pw[:]
  let salt_view : BytesView = salt[:]
  for idx in 0..<pbkdf2_shapes.length() {
    let (workload, size, param) = pbkdf2_shapes[idx]
    let expected = bench_unhex(pbkdf2_expected[idx])
    for c in shape_cases(workload, size, param, pw_view, salt_view, expected) {
      out.push(c)
    }
  }
  out
}

///|
test "pbkdf2 benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(pbkdf2_shapes.length(), 12)
  assert_eq(pbkdf2_expected.length(), 12)
  assert_eq(bench_labels.length(), 3)
  assert_eq(bench_labels, ["own-scalar", "own-simd", "core"])
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = [
    "pbkdf2-k32:own-scalar:16:32", "pbkdf2-k32:own-simd:16:32", "pbkdf2-k32:core:16:32",
    "pbkdf2-k32:own-scalar:256:32", "pbkdf2-k32:own-simd:256:32", "pbkdf2-k32:core:256:32",
    "pbkdf2-k32:own-scalar:1024:32", "pbkdf2-k32:own-simd:1024:32", "pbkdf2-k32:core:1024:32",
    "pbkdf2-k64:own-scalar:64:64", "pbkdf2-k64:own-simd:64:64", "pbkdf2-k64:core:64:64",
    "pbkdf2-k64:own-scalar:256:64", "pbkdf2-k64:own-simd:256:64", "pbkdf2-k64:core:256:64",
    "pbkdf2-k64:own-scalar:1024:64", "pbkdf2-k64:own-simd:1024:64", "pbkdf2-k64:core:1024:64",
    "pbkdf2-k128:own-scalar:64:128", "pbkdf2-k128:own-simd:64:128", "pbkdf2-k128:core:64:128",
    "pbkdf2-k128:own-scalar:256:128", "pbkdf2-k128:own-simd:256:128", "pbkdf2-k128:core:256:128",
    "pbkdf2-k128:own-scalar:1024:128", "pbkdf2-k128:own-simd:1024:128", "pbkdf2-k128:core:1024:128",
    "pbkdf2-k160:own-scalar:256:160", "pbkdf2-k160:own-simd:256:160", "pbkdf2-k160:core:256:160",
    "pbkdf2-c16-k128:own-scalar:16:128", "pbkdf2-c16-k128:own-simd:16:128", "pbkdf2-c16-k128:core:16:128",
    "pbkdf2-c4096-k64:own-scalar:4096:64", "pbkdf2-c4096-k64:own-simd:4096:64", "pbkdf2-c4096-k64:core:4096:64",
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
test "bench pbkdf2 public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("PBKDF2_BENCHMARK_REVERSE") == Some("1")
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
