// Argon2 benchmarks: justjavac/argon2 vs moonbitstack/mooncrypt (kdf/argon2).
//
// Case name contract: `<workload>:<label>:<size>:<param>` with labels in forward
// order `own-scalar` (`simd=false`), `own-simd` (`simd=true`), `mooncrypt`.
// `size` is requested memory `memory` in KiB and `param` is `passes`; variant and
// `lanes` are fixed per shape index, `out_len` is fixed at 32 bytes, and `secret`
// and `ad` are empty. Every timed call performs a fresh derivation including
// fresh arena allocation inside `hash`/`key`. Expected tags come from an offline
// Python `hashlib.blake2b` + `ref.c` oracle cross-checked against mooncrypt's
// independent Python reference. Set `ARGON2_BENCHMARK_REVERSE=1` to iterate
// cases in reverse order (case names themselves unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (keeps results observable without DCE).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples shared with the benchmark collector.
let argon2_shapes : Array[(String, Int32, Int32)] = [
  ("argon2id-l1-m32", 32, 1),
  ("argon2id-l1-m64", 64, 1),
  ("argon2id-l1-m64", 64, 3),
  ("argon2id-l1-m128", 128, 1),
  ("argon2id-l2-m64", 64, 2),
  ("argon2id-l4-m64", 64, 1),
  ("argon2id-l4-m64", 64, 2),
  ("argon2id-l4-m128", 128, 1),
  ("argon2d-l1-m64", 64, 2),
  ("argon2d-l1-m64", 64, 1),
  ("argon2i-l1-m64", 64, 3),
  ("argon2i-l2-m64", 64, 2),
]

///|
/// Implementation labels in exact forward order shared by all 12 shapes.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "mooncrypt"]

///|
/// Python oracle expected 32-byte tag hex strings for the 12 shapes in order.
let bench_expected_hex : Array[String] = [
  "429f7ab45bca221995320661fe734203e16f4b7e1f9eb5657a5ccfe53ac04fb6", "e70a4bb41df78129f0ca74be8bf11cc5fb6a6d61aa47a8287d471938b2d1627d",
  "620e37ac16a7004ac939fe329c545549462a08b2abf9cfe9a3e581c2db0ba291", "d21d5f9a0e68d3852693b31bdab75bb8c56a363c4044b1dd031c6553a570a3a7",
  "ce8cbd16b6912d19e6f03f89db9760fc1e12f305f447f10ed6556739ccded4ed", "0cdff3e4a785f7ae15a976828fab3f211e848a8d95d4d88ffbcd586b68a769e1",
  "ea8a2f2dad9e6f3a84a5b717c790a9dc23edddaafe64cb464b3bf8dd9af84d88", "e767bf72b9115942954e745e2b008178b0c48ca14d41d5c8ef9f2565ba2cf7c9",
  "9bf8b2e2482a283ac9fadfff8deeada35d058361a868bef9629d15af0e0b2631", "87a6ea42294f9de2a6345c37a024bf6e30585305b75d7c62bc1d767a1f58fec6",
  "1d5618ba3e80e0f4c76633ad062848f326c6fd14f7ee99c57578c867ce4576d4", "2137b3b3f0a28a65d8fc737f89e4800f38c911052d49d97312f3a9a575e9f7db",
]

///|
/// Own `Argon2Kind` per shape index (`id` for 0..7, `d` for 8..9, `i` for 10..11).
let shape_own_kinds : Array[@argon2.Argon2Kind] = [
  @argon2.Argon2id,
  @argon2.Argon2id,
  @argon2.Argon2id,
  @argon2.Argon2id,
  @argon2.Argon2id,
  @argon2.Argon2id,
  @argon2.Argon2id,
  @argon2.Argon2id,
  @argon2.Argon2d,
  @argon2.Argon2d,
  @argon2.Argon2i,
  @argon2.Argon2i,
]

///|
/// mooncrypt `Kind` per shape index aligned with `shape_own_kinds`.
let shape_mc_kinds : Array[@mc_argon.Kind] = [
  @mc_argon.Argon2id,
  @mc_argon.Argon2id,
  @mc_argon.Argon2id,
  @mc_argon.Argon2id,
  @mc_argon.Argon2id,
  @mc_argon.Argon2id,
  @mc_argon.Argon2id,
  @mc_argon.Argon2id,
  @mc_argon.Argon2d,
  @mc_argon.Argon2d,
  @mc_argon.Argon2i,
  @mc_argon.Argon2i,
]

///|
/// Lane count per shape index aligned with `-l{n}-` in each workload name.
let shape_lanes : Array[Int32] = [1, 1, 1, 1, 2, 4, 4, 4, 1, 1, 1, 2]

///|
/// Expected kind name prefix per shape index (`argon2id`, `argon2d`, `argon2i`).
let shape_prefixes : Array[String] = [
  "argon2id", "argon2id", "argon2id", "argon2id", "argon2id", "argon2id", "argon2id",
  "argon2id", "argon2d", "argon2d", "argon2i", "argon2i",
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
/// Builds the fixed 32-byte benchmark password (matches Python `(i*37+11)&0xFF`).
fn make_bench_password() -> Bytes {
  Bytes::makei(32, i => ((i * 37 + 11) & 0xFF).to_byte())
}

///|
/// Builds the fixed 16-byte benchmark salt (matches Python `(i*53+29)&0xFF`).
fn make_bench_salt() -> Bytes {
  Bytes::makei(16, i => ((i * 53 + 29) & 0xFF).to_byte())
}

///|
/// Builds the 3 adapter cases for one shape in forward label order.
fn argon2_shape_cases(
  idx : Int32,
  workload : String,
  size : Int32,
  param : Int32,
  pw : Bytes,
  salt : Bytes,
  expected_tag : Bytes,
) -> Array[BenchCase] {
  let own_kind = shape_own_kinds[idx]
  let mc_kind = shape_mc_kinds[idx]
  let lanes = shape_lanes[idx]
  let mc_params = @mc_argon.Params::new(memory=size, passes=param, lanes~)
  let runs : Array[() -> Unit] = [
    () => {
      bench_keep_sink.keep(
        try! @argon2.hash(
          pw,
          salt,
          kind=own_kind,
          memory=size,
          passes=param,
          lanes~,
          out_len=32,
          simd=false,
        ),
      )
    },
    () => {
      bench_keep_sink.keep(
        try! @argon2.hash(
          pw,
          salt,
          kind=own_kind,
          memory=size,
          passes=param,
          lanes~,
          out_len=32,
          simd=true,
        ),
      )
    },
    () => {
      bench_keep_sink.keep(
        @mc_argon.key(pw, salt, kind=mc_kind, params=mc_params, len=32),
      )
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_true(size % (4 * lanes) == 0)
    assert_true(workload.contains("-l\{lanes}-"))
    assert_true(workload.has_prefix(shape_prefixes[idx]))
    assert_eq(pw.length(), 32)
    assert_eq(salt.length(), 16)
    let rs = try! @argon2.hash(
      pw,
      salt,
      kind=own_kind,
      memory=size,
      passes=param,
      lanes~,
      out_len=32,
      simd=false,
    )
    let rv = try! @argon2.hash(
      pw,
      salt,
      kind=own_kind,
      memory=size,
      passes=param,
      lanes~,
      out_len=32,
      simd=true,
    )
    let rm = @mc_argon.key(pw, salt, kind=mc_kind, params=mc_params, len=32)
    assert_eq(rs.length(), 32)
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
/// Collects all 12 shapes x 3 labels = 36 cases in forward shape and label order.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  let pw = make_bench_password()
  let salt = make_bench_salt()
  for idx in 0..<argon2_shapes.length() {
    let (workload, size, param) = argon2_shapes[idx]
    let expected_tag = bench_unhex(bench_expected_hex[idx])
    for
      c in argon2_shape_cases(
        idx, workload, size, param, pw, salt, expected_tag,
      ) {
      out.push(c)
    }
  }
  out
}

///|
test "argon2 benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(argon2_shapes.length(), 12)
  assert_eq(bench_expected_hex.length(), 12)
  assert_eq(bench_labels, ["own-scalar", "own-simd", "mooncrypt"])
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = [
    "argon2id-l1-m32:own-scalar:32:1", "argon2id-l1-m32:own-simd:32:1", "argon2id-l1-m32:mooncrypt:32:1",
    "argon2id-l1-m64:own-scalar:64:1", "argon2id-l1-m64:own-simd:64:1", "argon2id-l1-m64:mooncrypt:64:1",
    "argon2id-l1-m64:own-scalar:64:3", "argon2id-l1-m64:own-simd:64:3", "argon2id-l1-m64:mooncrypt:64:3",
    "argon2id-l1-m128:own-scalar:128:1", "argon2id-l1-m128:own-simd:128:1", "argon2id-l1-m128:mooncrypt:128:1",
    "argon2id-l2-m64:own-scalar:64:2", "argon2id-l2-m64:own-simd:64:2", "argon2id-l2-m64:mooncrypt:64:2",
    "argon2id-l4-m64:own-scalar:64:1", "argon2id-l4-m64:own-simd:64:1", "argon2id-l4-m64:mooncrypt:64:1",
    "argon2id-l4-m64:own-scalar:64:2", "argon2id-l4-m64:own-simd:64:2", "argon2id-l4-m64:mooncrypt:64:2",
    "argon2id-l4-m128:own-scalar:128:1", "argon2id-l4-m128:own-simd:128:1", "argon2id-l4-m128:mooncrypt:128:1",
    "argon2d-l1-m64:own-scalar:64:2", "argon2d-l1-m64:own-simd:64:2", "argon2d-l1-m64:mooncrypt:64:2",
    "argon2d-l1-m64:own-scalar:64:1", "argon2d-l1-m64:own-simd:64:1", "argon2d-l1-m64:mooncrypt:64:1",
    "argon2i-l1-m64:own-scalar:64:3", "argon2i-l1-m64:own-simd:64:3", "argon2i-l1-m64:mooncrypt:64:3",
    "argon2i-l2-m64:own-scalar:64:2", "argon2i-l2-m64:own-simd:64:2", "argon2i-l2-m64:mooncrypt:64:2",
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
test "bench argon2 public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("ARGON2_BENCHMARK_REVERSE") == Some("1")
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
