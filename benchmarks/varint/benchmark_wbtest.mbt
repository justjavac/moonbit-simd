// Unsigned LEB128 `varint` benchmarks against `moonbitstack/moonvar/leb128` (`@mv`).
//
// Case name contract: `<workload>:<implementation>:<size>:<param>`.
// - `<implementation>` is `own-scalar` (`simd=false`), `own-simd` (`simd=true`),
//   or `moonvar` (`moonbitstack/moonvar/leb128` 0.4.0, alias `@mv`).
// - `enc-one` (`<size>` = canonical octet length L in {1,2,3,5,8,10}, `<param>` =
//   variant selector 0 or 1): prebuilt `value` with exact canonical length `L`
//   (`lo..=hi` quarter/three-quarter point). Times one call producing a fresh
//   `Bytes` per iteration (`encode_u64(value, simd=...)` vs `@mv.encode(value)`),
//   all outputs kept with `bench.keep`. Allocation of the returned `Bytes` is
//   inside every timed callback (symmetric).
// - `dec-one` (`<size>` = backing view byte length V in {10,16,32}, `<param>` =
//   `at` byte offset in {0,1}): fixed canonical 7-octet value placed at view byte
//   offset `at`, prefix and trailing bytes filled with `0x55`. Times one
//   `decode_u64(input[:], at=param, simd=...)` or `@mv.decode(input[:], at=param)`
//   returning `(UInt64, Int)` (`(UInt64, Int32)`), kept with `bench.keep`.
// - `enc-seq` (`<size>` = value count N in {128,4096,65536}, `<param>` =
//   distribution code 0/1/2): prebuilt `values` outside timing. `own-scalar` /
//   `own-simd` call `encode_u64s(values, simd=...)` returning fresh exact `Bytes`.
//   `moonvar` allocates a fresh `@core_buf.Buffer()` inside each timed iteration,
//   appends every value via `@mv.write(buf, v)`, and finishes with `buf.to_bytes()`
//   (output buffer allocation inside the timer for all three labels). Results
//   kept with `bench.keep`.
// - `dec-seq` (`<size>` = value count N, `<param>` = distribution code): prebuilt
//   `stream` (canonical concatenated LEB128 of `values`) outside timing. All three
//   labels allocate a fresh `Array[UInt64]` of length N inside each timed iteration
//   (`decode_u64s(stream[:], N, simd=...)` vs `moonvar_decode_seq` looping
//   `@mv.decode(view, at=offset)` with running byte `offset`). Results kept with
//   `bench.keep`.
// - Distribution codes: `0` -> `r & 0xFF` (`0..=255`); `1` -> by `i % 4`:
//   `0` -> `r & 0x7F`, `1` -> `r & 0x3FFF`, `2` -> `r & 0xFFFFFFFF`, `3` -> full
//   `UInt64` `r`; `2` -> `r & 0xFFFFFFFF` (`0..=4294967295`). Seeded xorshift64
//   PRNG seed is derived from `(N, param)` so `enc-seq` and `dec-seq` see identical
//   values for matching `(size, param)`.
// - Set `VARINT_BENCHMARK_REVERSE=1` to iterate the 72-case list in reverse order
//   without changing case names.

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`. `verify` raises
/// on assertion failure and runs outside timed regions only; `run` is
/// non-raising and calls `bench.keep` on its result.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Exact 24 `(workload, size, param)` triples (24 * 3 labels = 72 cases/backend).
let varint_shapes : Array[(String, Int32, Int32)] = [
  ("enc-one", 1, 0),
  ("enc-one", 2, 0),
  ("enc-one", 2, 1),
  ("enc-one", 3, 0),
  ("enc-one", 5, 0),
  ("enc-one", 8, 0),
  ("enc-one", 10, 0),
  ("dec-one", 10, 0),
  ("dec-one", 10, 1),
  ("dec-one", 16, 0),
  ("dec-one", 16, 1),
  ("dec-one", 32, 0),
  ("enc-seq", 128, 0),
  ("enc-seq", 128, 1),
  ("enc-seq", 4096, 0),
  ("enc-seq", 4096, 1),
  ("enc-seq", 4096, 2),
  ("enc-seq", 65536, 1),
  ("dec-seq", 128, 0),
  ("dec-seq", 128, 1),
  ("dec-seq", 4096, 0),
  ("dec-seq", 4096, 1),
  ("dec-seq", 4096, 2),
  ("dec-seq", 65536, 1),
]

///|
/// Exact implementation labels in forward iteration order.
let impls : Array[String] = ["own-scalar", "own-simd", "moonvar"]

///|
/// Deterministic `enc-one` value with canonical octet length exactly `l`
/// (`1 <= l <= 10`): quarter point of `[lo, hi]` for `param == 0`, three-quarter
/// point for `param != 0` (guaranteed distinct for `param` 0 vs 1 and exact `l`).
fn enc_one_value(l : Int32, param : Int32) -> UInt64 {
  let lo = if l == 1 { 0UL } else { 1UL << (7 * (l - 1)) }
  let hi = if l == 1 {
    127UL
  } else if l <= 9 {
    (1UL << (7 * l)) - 1UL
  } else {
    0xFFFFFFFFFFFFFFFFUL
  }
  if param == 0 {
    lo + (hi - lo) / 4UL
  } else {
    lo + (hi - lo) / 4UL * 3UL
  }
}

///|
/// Deterministic 7-octet `dec-one` value varied slightly by view length `v_len`
/// and `param` while staying strictly inside canonical length-7 bounds
/// `[2^42, 2^49 - 1]`.
fn dec_one_value(v_len : Int32, param : Int32) -> UInt64 {
  let lo = 1UL << 42
  let hi = (1UL << 49) - 1UL
  let base = if param == 0 {
    lo + (hi - lo) / 4UL
  } else {
    lo + 3UL * (hi - lo) / 4UL
  }
  base + v_len.to_uint64() * 0x100UL
}

///|
/// Builds a fresh `Bytes` of length `v_len` filled with `0x55` with the canonical
/// encoding of `value` placed at byte offset `at` (caller guarantees `at + 7 <=
/// v_len`). Local `FixedArray` is never mutated after conversion to `Bytes`.
fn make_dec_one_input(v_len : Int32, at : Int32, value : UInt64) -> Bytes {
  let raw = FixedArray::make(v_len, b'\x55')
  let enc = @mv.encode(value)
  for j in 0..<enc.length() {
    raw.unsafe_set(at + j, enc[j])
  }
  raw.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic xorshift64 PRNG closure seeded with `seed` (zero seed mapped to
/// golden-ratio nonzero state so the generator never locks at zero).
fn make_xorshift64(seed : UInt64) -> () -> UInt64 {
  let mut s = if seed == 0UL { 0x9E3779B97F4A7C15UL } else { seed }
  () => {
    s = s ^ (s << 13)
    s = s ^ (s >> 7)
    s = s ^ (s << 17)
    s
  }
}

///|
/// Derives a fixed nonzero PRNG seed from `(n, param)` using splitmix64-style
/// mixing so labels and `enc-seq`/`dec-seq` share identical prepared values.
fn seq_seed(n : Int32, param : Int32) -> UInt64 {
  let mut z = 0x9E3779B97F4A7C15UL ^
    (n.to_uint64() * 0xBF58476D1CE4E5B9UL) ^
    (param.to_uint64() * 0x94D049BB133111EBUL)
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
/// Prebuilds the deterministic value sequence of length `n` for distribution
/// `param` (`0`, `1`, or `2`) outside timed regions.
fn seq_values(n : Int32, param : Int32) -> Array[UInt64] {
  let next = make_xorshift64(seq_seed(n, param))
  let values = Array::make(n, 0UL)
  for i in 0..<n {
    let r = next()
    values[i] = if param == 0 {
      r & 0xFFUL
    } else if param == 1 {
      match i % 4 {
        0 => r & 0x7FUL
        1 => r & 0x3FFFUL
        2 => r & 0xFFFFFFFFUL
        _ => r
      }
    } else {
      r & 0xFFFFFFFFUL
    }
  }
  values
}

///|
/// `moonvar` bulk encode adapter: fresh `@core_buf.Buffer()` per call, `@mv.write`
/// for each value, `buf.to_bytes()` result.
fn moonvar_encode_seq(values : Array[UInt64]) -> Bytes {
  let buf = @core_buf.Buffer()
  for i in 0..<values.length() {
    @mv.write(buf, values[i])
  }
  buf.to_bytes()
}

///|
/// `moonvar` bulk decode adapter: fresh `Array[UInt64]` of length `n` per call,
/// looping `@mv.decode(view, at=offset)` with running stream byte `offset`.
/// Inputs are valid canonical streams so `try!` never aborts in benchmarks.
fn moonvar_decode_seq(view : BytesView, n : Int32) -> Array[UInt64] {
  let arr = Array::make(n, 0UL)
  let mut offset = 0
  for i in 0..<n {
    let (v, used) = try! @mv.decode(view, at=offset)
    arr[i] = v
    offset = offset + used
  }
  arr
}

///|
/// Independent expected concatenation of per-value `@mv.encode` outputs, built
/// outside timed callbacks for `verify` cross-checks only.
fn concat_mv_encode(values : Array[UInt64]) -> Bytes {
  let buf = @core_buf.Buffer()
  for i in 0..<values.length() {
    buf.write_bytesview(@mv.encode(values[i])[:])
  }
  buf.to_bytes()
}

///|
/// Builds a specialized timed `enc-one` run closure for `label` (label match
/// happens once outside timing; body is only the API call and `bench.keep`).
fn enc_one_run(label : String, value : UInt64, bench : @bench.T) -> () -> Unit {
  match label {
    "own-scalar" => () => bench.keep(@varint.encode_u64(value, simd=false))
    "own-simd" => () => bench.keep(@varint.encode_u64(value, simd=true))
    _ => () => bench.keep(@mv.encode(value))
  }
}

///|
/// Builds a specialized timed `dec-one` run closure for `label` (`try!` unwraps
/// the raising decode into `() -> Unit` uniformly for all three labels; inputs
/// are pre-verified valid canonical encodings so `try!` never aborts).
fn dec_one_run(
  label : String,
  view : BytesView,
  at : Int32,
  bench : @bench.T,
) -> () -> Unit {
  match label {
    "own-scalar" =>
      () => bench.keep(try! @varint.decode_u64(view, at~, simd=false))
    "own-simd" =>
      () => bench.keep(try! @varint.decode_u64(view, at~, simd=true))
    _ => () => bench.keep(try! @mv.decode(view, at~))
  }
}

///|
/// Builds a specialized timed `enc-seq` run closure for `label`.
fn enc_seq_run(
  label : String,
  values : Array[UInt64],
  bench : @bench.T,
) -> () -> Unit {
  match label {
    "own-scalar" => () => bench.keep(@varint.encode_u64s(values, simd=false))
    "own-simd" => () => bench.keep(@varint.encode_u64s(values, simd=true))
    _ => () => bench.keep(moonvar_encode_seq(values))
  }
}

///|
/// Builds a specialized timed `dec-seq` run closure for `label` (`try!` uniform
/// across all labels on valid canonical streams).
fn dec_seq_run(
  label : String,
  view : BytesView,
  count : Int32,
  bench : @bench.T,
) -> () -> Unit {
  match label {
    "own-scalar" =>
      () => bench.keep(try! @varint.decode_u64s(view, count, simd=false))
    "own-simd" =>
      () => bench.keep(try! @varint.decode_u64s(view, count, simd=true))
    _ => () => bench.keep(moonvar_decode_seq(view, count))
  }
}

///|
/// Non-raising single `enc-one` value for `verify` cross-checks only.
#inline
fn enc_one_label(label : String, value : UInt64) -> Bytes {
  match label {
    "own-scalar" => @varint.encode_u64(value, simd=false)
    "own-simd" => @varint.encode_u64(value, simd=true)
    _ => @mv.encode(value)
  }
}

///|
/// Non-raising single `dec-one` call for `verify` cross-checks only.
#inline
fn dec_one_label(
  label : String,
  view : BytesView,
  at : Int32,
) -> (UInt64, Int32) {
  match label {
    "own-scalar" => try! @varint.decode_u64(view, at~, simd=false)
    "own-simd" => try! @varint.decode_u64(view, at~, simd=true)
    _ => try! @mv.decode(view, at~)
  }
}

///|
/// Non-raising `enc-seq` label call for `verify` cross-checks only.
#inline
fn enc_seq_label(label : String, values : Array[UInt64]) -> Bytes {
  match label {
    "own-scalar" => @varint.encode_u64s(values, simd=false)
    "own-simd" => @varint.encode_u64s(values, simd=true)
    _ => moonvar_encode_seq(values)
  }
}

///|
/// Non-raising `dec-seq` label call for `verify` cross-checks only.
#inline
fn dec_seq_label(
  label : String,
  view : BytesView,
  count : Int32,
) -> Array[UInt64] {
  match label {
    "own-scalar" => try! @varint.decode_u64s(view, count, simd=false)
    "own-simd" => try! @varint.decode_u64s(view, count, simd=true)
    _ => moonvar_decode_seq(view, count)
  }
}

///|
/// Builds the three cases (`own-scalar`, `own-simd`, `moonvar` in `impls` order)
/// for one `(workload, size, param)` shape, with inputs prebuilt outside timing.
fn cases_for_shape(
  workload : String,
  size : Int32,
  param : Int32,
  bench : @bench.T,
) -> Array[BenchCase] {
  let group : Array[BenchCase] = []
  if workload == "enc-one" {
    let value = enc_one_value(size, param)
    let expected = @mv.encode(value)
    for label in impls {
      group.push(
        (
          "\{workload}:\{label}:\{size}:\{param}",
          fn() -> Unit raise {
            assert_eq(@mv.size(value), size)
            assert_eq(expected.length(), size)
            assert_eq(enc_one_label(label, value), expected)
          },
          enc_one_run(label, value, bench),
        ),
      )
    }
  } else if workload == "dec-one" {
    let value = dec_one_value(size, param)
    let at = param
    let backing = make_dec_one_input(size, at, value)
    let view = backing[:]
    for label in impls {
      group.push(
        (
          "\{workload}:\{label}:\{size}:\{param}",
          fn() -> Unit raise {
            assert_eq(@mv.size(value), 7)
            assert_eq(
              enc_one_label("moonvar", value),
              @varint.encode_u64(value),
            )
            assert_eq(dec_one_label(label, view, at), (value, 7))
          },
          dec_one_run(label, view, at, bench),
        ),
      )
    }
  } else if workload == "enc-seq" {
    let values = seq_values(size, param)
    let expected = concat_mv_encode(values)
    for label in impls {
      group.push(
        (
          "\{workload}:\{label}:\{size}:\{param}",
          fn() -> Unit raise {
            assert_eq(values.length(), size)
            assert_eq(enc_seq_label(label, values), expected)
            assert_eq(enc_seq_label("moonvar", values), expected)
          },
          enc_seq_run(label, values, bench),
        ),
      )
    }
  } else {
    let values = seq_values(size, param)
    let stream = @varint.encode_u64s(values, simd=false)
    for label in impls {
      group.push(
        (
          "\{workload}:\{label}:\{size}:\{param}",
          fn() -> Unit raise {
            assert_eq(values.length(), size)
            assert_eq(stream, concat_mv_encode(values))
            assert_eq(dec_seq_label(label, stream[:], size), values)
            assert_eq(dec_seq_label("moonvar", stream[:], size), values)
          },
          dec_seq_run(label, stream[:], size, bench),
        ),
      )
    }
  }
  group
}

///|
/// Collects all 24 shapes x 3 labels = 72 cases per backend in `varint_shapes`
/// order and `impls` label order.
fn all_bench_cases(bench : @bench.T) -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  for shape in varint_shapes {
    let (workload, size, param) = shape
    for c in cases_for_shape(workload, size, param, bench) {
      out.push(c)
    }
  }
  out
}

///|
test "varint benchmark adapters agree and inventory matches exact 72 cases" {
  let cases = all_bench_cases(@bench.Bench())
  assert_eq(varint_shapes.length(), 24)
  assert_eq(impls, ["own-scalar", "own-simd", "moonvar"])
  assert_eq(cases.length(), 72)
  let mut idx = 0
  for shape in varint_shapes {
    let (workload, size, param) = shape
    for label in impls {
      let expected_name = "\{workload}:\{label}:\{size}:\{param}"
      let (name, verify, _) = cases[idx]
      assert_eq(name, expected_name)
      verify()
      for j in (idx + 1)..<cases.length() {
        let (other_name, _, _) = cases[j]
        assert_true(name != other_name)
      }
      idx += 1
    }
  }
  // Distinct `param` variants for `enc-one` size 2 must use distinct values.
  assert_true(enc_one_value(2, 0) != enc_one_value(2, 1))
  // Matching `(size, param)` produce identical sequences for enc/dec pairs.
  for shape in [(128, 0), (128, 1), (4096, 0), (4096, 1), (4096, 2), (65536, 1)] {
    let (n, p) = shape
    let v1 = seq_values(n, p)
    let v2 = seq_values(n, p)
    assert_eq(v1, v2)
    let stream = @varint.encode_u64s(v1, simd=false)
    assert_eq(dec_seq_label("own-simd", stream[:], n), v1)
    assert_eq(dec_seq_label("own-scalar", stream[:], n), v1)
    assert_eq(dec_seq_label("moonvar", stream[:], n), v1)
  }
}

///|
test "bench varint public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("VARINT_BENCHMARK_REVERSE") == Some("1")
  let cases = all_bench_cases(bench)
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
