// Scrypt benchmarks: justjavac/scrypt vs moonbitstack/mooncrypt/kdf/scrypt.
//
// Case name contract: `<workload>:<implementation>:<size>:<param>` where
// `<workload>` is e.g. `scrypt-r4-p1` (`r` encoded in workload name, asserted
// against `shape_r`), `<size>` is scrypt `N` (power of two), `<param>` is `p`,
// and `out_len` is fixed at 32 bytes. Labels in exact forward order:
// `own-scalar` (`simd=false`), `own-simd` (`simd=true`), `mooncrypt`.
// Every timed `run` calls the public one-shot key derivation API, which allocates
// its `128*N*r` ROMix arena, `B` buffer, and result inside timing for all labels.
// Inputs (`password`, `salt` and their `BytesView` slices) are prebuilt outside
// timing. `verify()` runs outside timing and checks all three labels equal the
// offline Python `hashlib.scrypt` (OpenSSL C) expected 32-byte key for each shape.
// Set `SCRYPT_BENCHMARK_REVERSE=1` to iterate cases in reverse order (names unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (keeps results observable without DCE).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples from `scrypt_shapes.json`.
/// `size` is `N` and `param` is `p`.
let scrypt_shapes : Array[(String, Int32, Int32)] = [
  ("scrypt-r1-p1", 256, 1),
  ("scrypt-r1-p1", 1024, 1),
  ("scrypt-r4-p1", 512, 1),
  ("scrypt-r4-p1", 1024, 1),
  ("scrypt-r8-p1", 256, 1),
  ("scrypt-r8-p1", 512, 1),
  ("scrypt-r4-p2", 512, 2),
  ("scrypt-r4-p4", 256, 4),
  ("scrypt-r8-p2", 512, 2),
  ("scrypt-r2-p1", 1024, 1),
  ("scrypt-r4-p1", 2048, 1),
  ("scrypt-r8-p1", 1024, 1),
]

///|
/// Parallel block parameter `r` for each shape index (encoded in workload name).
let shape_r : Array[Int32] = [1, 1, 4, 4, 8, 8, 4, 4, 8, 2, 4, 8]

///|
/// Implementation labels in exact forward order shared by all 12 shapes.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "mooncrypt"]

///|
/// Fixed 28-byte benchmark password hex (`password-for-scrypt-kdf-2026`).
let bench_pw_hex : String = "70617373776f72642d666f722d7363727970742d6b64662d32303236"

///|
/// Fixed 16-byte benchmark salt hex (`00112233445566778899aabbccddeeff`).
let bench_salt_hex : String = "00112233445566778899aabbccddeeff"

///|
/// Python `hashlib.scrypt` expected 32-byte derived key hex for the 12 shapes
/// in exact `scrypt_shapes` order (`maxmem=16 MiB`, `dklen=32`).
let bench_expected : Array[String] = [
  "1b5db7e04cb1cea707d744fe1a63c4b5c0cbdb03d3a27aa3ade46612ff8b9fd3", "ff427088242b18ba2d9e02bb470f47564ee88dbdd3590b31ac2c609094d4c080",
  "256a00769c4804e4389b50fba40173ca31dcb82c75a26e76197a54021784446b", "9b5085e15d5c353eb3ffd25d498f8a7887c97b06f3bb698ed39b96034c6ec5f4",
  "037974e045136adc3824fbff348dafb159e6ad262a8366b2e67b82fb1a330bdf", "143d9830f9b6b5ffd8bb22c34da27f5aad075550b9b89f6b05ce459f08c53be5",
  "56f49c4f984e61a010c974c68f16410605fd39bc5a4df3c6431500b27b0a947d", "f4a4a6946b98f310dac255191623a9ed6ba33465f9690bc9e3c93b8abe430692",
  "289e4a2ade4466ff74a036d0e81d497ce20bd66cd58ed481caefa4733a968fe9", "25ade942508d11a243e73f96102ce1d9a3f3ad6259f30465646bb0ddb5746daa",
  "5a66360a89b5af506a1cb44318244be8895e1fcbaff9acf9b2d111637da53c96", "fad6995d4b889e2d4fe5a46b3523ae8c2fad9dfc753716efe7b283daae2faaed",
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
/// Builds the 3 adapter cases for one shape in forward label order.
fn scrypt_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  r_val : Int32,
  pw_view : BytesView,
  salt_view : BytesView,
  expected_key : Bytes,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => {
      bench_keep_sink.keep(
        try! @scrypt.key(
          pw_view,
          salt_view,
          n=size,
          r=r_val,
          p=param,
          out_len=32,
          simd=false,
        ),
      )
    },
    () => {
      bench_keep_sink.keep(
        try! @scrypt.key(
          pw_view,
          salt_view,
          n=size,
          r=r_val,
          p=param,
          out_len=32,
          simd=true,
        ),
      )
    },
    () => {
      bench_keep_sink.keep(
        @mc_scrypt.key(
          pw_view,
          salt_view,
          params=@mc_scrypt.Params::new(n=size, r=r_val, p=param),
          len=32,
        ),
      )
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_true(workload.contains("-r\{r_val}-"))
    assert_true(workload.has_suffix("-p\{param}"))
    assert_true(size >= 2 && (size & (size - 1)) == 0)
    assert_true(param >= 1 && r_val >= 1)
    assert_eq(expected_key.length(), 32)
    let rs = try! @scrypt.key(
      pw_view,
      salt_view,
      n=size,
      r=r_val,
      p=param,
      out_len=32,
      simd=false,
    )
    let rv = try! @scrypt.key(
      pw_view,
      salt_view,
      n=size,
      r=r_val,
      p=param,
      out_len=32,
      simd=true,
    )
    // mooncrypt `key` and `Params::new` are non-raising on valid parameters.
    let rm = @mc_scrypt.key(
      pw_view,
      salt_view,
      params=@mc_scrypt.Params::new(n=size, r=r_val, p=param),
      len=32,
    )
    assert_eq(rs.length(), 32)
    assert_eq(rv.length(), 32)
    assert_eq(rm.length(), 32)
    assert_eq(rs, expected_key)
    assert_eq(rv, expected_key)
    assert_eq(rm, expected_key)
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
/// Input fixtures and `BytesView` slices are prepared outside timed callbacks.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  let pw : Bytes = bench_unhex(bench_pw_hex)
  let salt : Bytes = bench_unhex(bench_salt_hex)
  let pw_view : BytesView = pw[:]
  let salt_view : BytesView = salt[:]
  for idx in 0..<scrypt_shapes.length() {
    let (workload, size, param) = scrypt_shapes[idx]
    let r_val = shape_r[idx]
    let expected_key = bench_unhex(bench_expected[idx])
    for
      c in scrypt_shape_cases(
        workload, size, param, r_val, pw_view, salt_view, expected_key,
      ) {
      out.push(c)
    }
  }
  out
}

///|
test "scrypt benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(scrypt_shapes.length(), 12)
  assert_eq(shape_r.length(), 12)
  assert_eq(bench_expected.length(), 12)
  assert_eq(bench_labels, ["own-scalar", "own-simd", "mooncrypt"])
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = [
    "scrypt-r1-p1:own-scalar:256:1", "scrypt-r1-p1:own-simd:256:1", "scrypt-r1-p1:mooncrypt:256:1",
    "scrypt-r1-p1:own-scalar:1024:1", "scrypt-r1-p1:own-simd:1024:1", "scrypt-r1-p1:mooncrypt:1024:1",
    "scrypt-r4-p1:own-scalar:512:1", "scrypt-r4-p1:own-simd:512:1", "scrypt-r4-p1:mooncrypt:512:1",
    "scrypt-r4-p1:own-scalar:1024:1", "scrypt-r4-p1:own-simd:1024:1", "scrypt-r4-p1:mooncrypt:1024:1",
    "scrypt-r8-p1:own-scalar:256:1", "scrypt-r8-p1:own-simd:256:1", "scrypt-r8-p1:mooncrypt:256:1",
    "scrypt-r8-p1:own-scalar:512:1", "scrypt-r8-p1:own-simd:512:1", "scrypt-r8-p1:mooncrypt:512:1",
    "scrypt-r4-p2:own-scalar:512:2", "scrypt-r4-p2:own-simd:512:2", "scrypt-r4-p2:mooncrypt:512:2",
    "scrypt-r4-p4:own-scalar:256:4", "scrypt-r4-p4:own-simd:256:4", "scrypt-r4-p4:mooncrypt:256:4",
    "scrypt-r8-p2:own-scalar:512:2", "scrypt-r8-p2:own-simd:512:2", "scrypt-r8-p2:mooncrypt:512:2",
    "scrypt-r2-p1:own-scalar:1024:1", "scrypt-r2-p1:own-simd:1024:1", "scrypt-r2-p1:mooncrypt:1024:1",
    "scrypt-r4-p1:own-scalar:2048:1", "scrypt-r4-p1:own-simd:2048:1", "scrypt-r4-p1:mooncrypt:2048:1",
    "scrypt-r8-p1:own-scalar:1024:1", "scrypt-r8-p1:own-simd:1024:1", "scrypt-r8-p1:mooncrypt:1024:1",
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
test "bench scrypt public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("SCRYPT_BENCHMARK_REVERSE") == Some("1")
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
