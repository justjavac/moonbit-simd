// Adler-32 comparison harness against `moonbitstack/mooncrypt/sum/adler32`.
//
// Case name contract: `<workload>:<implementation>:<size>:<param>`.
// - `<implementation>` is `own-scalar` (`simd=false`, `initial=1U`), `own-simd`
//   (`simd=true`, `initial=1U`), or `mooncrypt` (`moonbitstack/mooncrypt` 0.5.2).
// - All 12 plan shapes use `initial = 1U` (the only initial `mooncrypt` supports
//   natively), so every label computes the identical mathematical checksum with
//   zero adapter compensation. `<param>` is view byte offset for `check-*` and
//   update chunk byte size for `stream-*`.
// - Inputs and chunk views are prebuilt outside timed callbacks. `run` creates
//   fresh streaming counters inside the timer for `stream-*`, updates with each
//   pre-sliced chunk view, reads non-consuming `value()`, and calls `bench.keep`.
// - Set `ADLER32_BENCHMARK_REVERSE=1` to reverse case order during benchmarking.

///|
/// `(case_name, pre_timing_verify, timed_run)`; `verify` raises on mismatch.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Exact `(workload, size, param)` shapes from `_build/plans_batch5/adler32.md`.
let adler32_shapes : Array[(String, Int32, Int32)] = [
  ("check-small", 64, 0),
  ("check-small", 1024, 0),
  ("check-mid", 4096, 0),
  ("check-mid", 4096, 1),
  ("check-mid", 65536, 0),
  ("check-mid", 65536, 1),
  ("check-bulk", 1048576, 0),
  ("check-bulk", 1048576, 1),
  ("stream-64k", 65536, 1024),
  ("stream-64k", 65536, 4096),
  ("stream-1m", 1048576, 4096),
  ("stream-1m", 1048576, 16384),
]

///|
/// Labels in forward order shared by every shape triple.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "mooncrypt"]

///|
/// Holds the active `@bench.T` so parameterless `all_bench_cases()` closures can
/// call `bench.keep` on the exact collector that times them.
let bench_slot : FixedArray[@bench.T] = FixedArray::make(1, @bench.Bench())

///|
/// Deterministic LCG byte buffer with fresh state per call (outside timing).
fn bench_bytes(length : Int32, seed : UInt32) -> Bytes {
  let mut state = seed
  Bytes::makei(length, _ => {
    state = state * 1664525U + 1013904223U
    ((state >> 24) & 0xFFU).to_byte()
  })
}

///|
/// Offline Python `zlib.adler32(view, 1)` checksums for the 12 shapes in `adler32_shapes` order.
/// Computed by `_build/agent_adler32/gen_bench_expected.py`; never hand-computed.
let adler32_expected : Array[UInt32] = [
  0x74C4224FU, 0x8377089BU, 0x4EAFF65BU, 0x43A7F5CBU, 0x5F36B0BBU, 0x014BB017U, 0x6A4A7BE3U,
  0x04E27B99U, 0x14758484U, 0x14758484U, 0x90861D7FU, 0x90861D7FU,
]

///|
/// Collects all 12 shapes x 3 labels = 36 cases in forward plan/label order.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  for shape_idx in 0..<adler32_shapes.length() {
    let (workload, size, param) = adler32_shapes[shape_idx]
    let expected = adler32_expected[shape_idx]
    if workload.has_prefix("check") {
      let buffer = bench_bytes(size + param + 64, 0xAD1E3201U)
      let view = buffer[param:param + size]
      for label in bench_labels {
        let name = "\{workload}:\{label}:\{size}:\{param}"
        let verify = fn() -> Unit raise {
          assert_eq(@adler32.adler32(view, initial=1U, simd=false), expected)
          assert_eq(@adler32.adler32(view, initial=1U, simd=true), expected)
          assert_eq(@mc_adler.adler32(view), expected)
        }
        let run : () -> Unit = match label {
          "own-scalar" =>
            () => {
              bench_slot[0].keep(@adler32.adler32(view, initial=1U, simd=false))
            }
          "own-simd" =>
            () => {
              bench_slot[0].keep(@adler32.adler32(view, initial=1U, simd=true))
            }
          _ => () => bench_slot[0].keep(@mc_adler.adler32(view))
        }
        out.push((name, verify, run))
      }
    } else {
      let buffer = bench_bytes(size + 64, 0xAD1E3202U)
      let chunk_count = size / param
      let chunks : Array[BytesView] = Array::makei(chunk_count, i => {
        buffer[i * param:(i + 1) * param]
      })
      for label in bench_labels {
        let name = "\{workload}:\{label}:\{size}:\{param}"
        let verify = fn() -> Unit raise {
          let hs = @adler32.Adler32::new(initial=1U, simd=false)
          let hv = @adler32.Adler32::new(initial=1U, simd=true)
          let hm = @mc_adler.Adler32::new()
          let mut i = 0
          while i < chunk_count {
            let c = chunks[i]
            hs.update(c)
            hv.update(c)
            hm.update(c)
            i += 1
          }
          assert_eq(hs.value(), expected)
          assert_eq(hv.value(), expected)
          assert_eq(hm.value(), expected)
        }
        let run : () -> Unit = match label {
          "own-scalar" =>
            () => {
              let h = @adler32.Adler32::new(initial=1U, simd=false)
              let mut i = 0
              while i < chunk_count {
                h.update(chunks[i])
                i += 1
              }
              bench_slot[0].keep(h.value())
            }
          "own-simd" =>
            () => {
              let h = @adler32.Adler32::new(initial=1U, simd=true)
              let mut i = 0
              while i < chunk_count {
                h.update(chunks[i])
                i += 1
              }
              bench_slot[0].keep(h.value())
            }
          _ =>
            () => {
              let h = @mc_adler.Adler32::new()
              let mut i = 0
              while i < chunk_count {
                h.update(chunks[i])
                i += 1
              }
              bench_slot[0].keep(h.value())
            }
        }
        out.push((name, verify, run))
      }
    }
  }
  out
}

///|
test "adler32 benchmark inventory has exact 36 unique names and verified adapters" {
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  for i in 0..<cases.length() {
    let (name, verify, _) = cases[i]
    verify()
    assert_eq(name.split(":").count(), 4)
    for j in (i + 1)..<cases.length() {
      let (other_name, _, _) = cases[j]
      assert_true(name != other_name)
    }
  }
}

///|
test "cross-check mooncrypt one-shot and streaming across ~400 lengths on all backends" {
  let max_len = 70000
  let raw = bench_bytes(max_len + 64, 0x55AA1234U)
  let special_lengths = [
    1023, 1024, 1025, 5535, 5536, 5537, 5551, 5552, 5553, 11008, 65535, 65536, 69999,
    70000,
  ]
  for k in 0..<400 {
    // Cover 0..359 exhaustively plus special NMAX/vector boundaries up to 400 cases.
    let n = if k < 360 {
      k
    } else {
      special_lengths[(k - 360) % special_lengths.length()]
    }
    let off = k % 16
    let view = raw[off:off + n]
    let expected_mc = @mc_adler.adler32(view)
    assert_eq(@adler32.adler32(view, initial=1U, simd=false), expected_mc)
    assert_eq(@adler32.adler32(view, initial=1U, simd=true), expected_mc)

    let hm = @mc_adler.Adler32::new()
    let hs = @adler32.Adler32::new(initial=1U, simd=false)
    let hv = @adler32.Adler32::new(initial=1U, simd=true)
    let mut at = 0
    let mut state = (
        n.reinterpret_as_uint() * 2654435761U + k.reinterpret_as_uint()
      ) |
      1U
    while at < n {
      state = state * 1664525U + 1013904223U
      let chunk = (state % 9001U).reinterpret_as_int() + 1
      let rem = n - at
      let take = if rem < chunk { rem } else { chunk }
      let part = view[at:at + take]
      hm.update(part)
      hs.update(part)
      hv.update(part)
      assert_eq(hs.value(), hv.value())
      assert_eq(hm.value(), hs.value())
      at += take
    }
    assert_eq(hm.value(), expected_mc)
    assert_eq(hs.value(), expected_mc)
    assert_eq(hv.value(), expected_mc)
  }
}

///|
test "bench adler32 public APIs" (bench : @bench.T) {
  bench_slot[0] = bench
  let reversed = @env.get_env_var("ADLER32_BENCHMARK_REVERSE") == Some("1")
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
