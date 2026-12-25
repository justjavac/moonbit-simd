// CRC-32C benchmarks: justjavac/crc32c vs gaato/crc (`@gcrc.crc32c_update`), with
// mooncrypt `sum/crc32` Castagnoli (`@mc_crc`) as an independent verifier outside timing.
//
// Case name contract: `<workload>:<label>:<size>:<param>` with labels in forward order
// `["own-scalar", "own-simd", "gaato"]` (36 cases total).
// - `check-*`: `<size>` is input view byte length and `<param>` is view byte offset
//   (`0` or `1`) inside prebuilt backing `Bytes` (`backing[param:param + size]`).
//   Timed callbacks compute one-shot `crc32c(view, simd=...)` or `gaato` `crc32c_update(0, view)`.
// - `cont-*`: `<size>` is total bytes across all pre-sliced chunks and `<param>` is
//   pre-sliced update chunk byte size (`1024`, `4096`, `16384`, or `64`; all divide
//   `<size>` evenly). Timed callbacks loop over pre-sliced `BytesView` chunks starting
//   from finalized initial state `0` calling `crc32c_update(acc, chunk, simd=...)` or
//   `gaato` `crc32c_update(acc, chunk)` inside timing, keeping final `UInt32` via keep sink.
// - `verify()` runs outside timing and checks all labels against embedded Python
//   CRC-32C oracle `UInt32` values and against `@mc_crc.crc32(kind=Castagnoli)`.
// - Set `CRC32C_BENCHMARK_REVERSE=1` to iterate cases in reverse order (names unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (keeps results observable without DCE).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples from `_build/plans_batch7/crc32c_shapes.json`.
let crc32c_shapes : Array[(String, Int32, Int32)] = [
  ("check-empty", 0, 0),
  ("check-16", 16, 0),
  ("check-64", 64, 0),
  ("check-256", 256, 0),
  ("check-4k", 4096, 0),
  ("check-4k-off1", 4096, 1),
  ("check-64k", 65536, 0),
  ("check-1m", 1048576, 0),
  ("cont-64k", 65536, 1024),
  ("cont-64k", 65536, 4096),
  ("cont-1m", 1048576, 16384),
  ("cont-small-chunks", 65536, 64),
]

///|
/// Implementation labels in exact forward order shared by all 12 shapes.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "gaato"]

///|
/// Offline Python CRC-32C oracle expected `UInt32` values for the 12 shapes in order.
let crc32c_expected : Array[UInt32] = [
  0x00000000U, 0x5737B3A3U, 0x930CD57FU, 0x57B66700U, 0x2B127717U, 0x2233A4C3U, 0x1789CD60U,
  0x16B569F3U, 0x2AEA6F3BU, 0x2CB44CEAU, 0xB70F8944U, 0x76C77674U,
]

///|
/// Builds deterministic backing bytes with closed-form formula matching Python oracle.
fn make_bench_backing(n : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out[i] = ((i * 131 + i / 11 + seed * 17 + i % 64 * 3) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the 3 adapter cases for one `check-*` shape in forward label order.
fn check_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  view : BytesView,
  expected_u32 : UInt32,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(@crc32c.crc32c(view, simd=false)),
    () => bench_keep_sink.keep(@crc32c.crc32c(view, simd=true)),
    () => bench_keep_sink.keep(@gcrc.crc32c_update(0U, view)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    let rs = @crc32c.crc32c(view, simd=false)
    let rv = @crc32c.crc32c(view, simd=true)
    let rg = @gcrc.crc32c_update(0U, view)
    let mc = @mc_crc.crc32(view, kind=@mc_crc.Kind::Castagnoli)
    assert_eq(rs, expected_u32)
    assert_eq(rv, expected_u32)
    assert_eq(rg, expected_u32)
    assert_eq(mc, expected_u32)
    assert_eq(rv, rs)
    assert_eq(rg, rs)
    assert_eq(mc, rs)
    assert_eq(@crc32c.crc32c(view.to_owned(), simd=true), expected_u32)
  }
  let out : Array[BenchCase] = []
  for i in 0..<bench_labels.length() {
    let name = "\{workload}:\{bench_labels[i]}:\{size}:\{param}"
    out.push((name, verify, runs[i]))
  }
  out
}

///|
/// Builds the 3 adapter cases for one `cont-*` shape in forward label order.
///
/// Each timed `run` loops over pre-sliced `chunks` starting from `acc = 0U` inside
/// timing and keeps the final `UInt32` accumulator via `bench_keep_sink`.
fn cont_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  full_view : BytesView,
  chunks : Array[BytesView],
  expected_u32 : UInt32,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => {
      let mut acc = 0U
      for chunk in chunks {
        acc = @crc32c.crc32c_update(acc, chunk, simd=false)
      }
      bench_keep_sink.keep(acc)
    },
    () => {
      let mut acc = 0U
      for chunk in chunks {
        acc = @crc32c.crc32c_update(acc, chunk, simd=true)
      }
      bench_keep_sink.keep(acc)
    },
    () => {
      let mut acc = 0U
      for chunk in chunks {
        acc = @gcrc.crc32c_update(acc, chunk)
      }
      bench_keep_sink.keep(acc)
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(full_view.length(), size)
    assert_eq(full_view.start_offset(), 0)
    assert_eq(param > 0, true)
    assert_eq(size % param, 0)
    assert_eq(chunks.length(), size / param)
    let mut total = 0
    for i in 0..<chunks.length() {
      assert_eq(chunks[i].length(), param)
      total += chunks[i].length()
      if i == 0 {
        assert_eq(chunks[i].start_offset(), full_view.start_offset())
      } else {
        assert_eq(
          chunks[i].start_offset(),
          chunks[i - 1].start_offset() + chunks[i - 1].length(),
        )
      }
    }
    assert_eq(total, size)
    let mut acc_s = 0U
    let mut acc_v = 0U
    let mut acc_g = 0U
    for chunk in chunks {
      acc_s = @crc32c.crc32c_update(acc_s, chunk, simd=false)
      acc_v = @crc32c.crc32c_update(acc_v, chunk, simd=true)
      acc_g = @gcrc.crc32c_update(acc_g, chunk)
    }
    assert_eq(acc_s, expected_u32)
    assert_eq(acc_v, expected_u32)
    assert_eq(acc_g, expected_u32)
    assert_eq(acc_v, acc_s)
    assert_eq(acc_g, acc_s)
    assert_eq(@crc32c.crc32c(full_view, simd=false), expected_u32)
    assert_eq(@crc32c.crc32c(full_view, simd=true), expected_u32)
    assert_eq(@gcrc.crc32c_update(0U, full_view), expected_u32)
    assert_eq(
      @mc_crc.crc32(full_view, kind=@mc_crc.Kind::Castagnoli),
      expected_u32,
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
  for idx in 0..<crc32c_shapes.length() {
    let (workload, size, param) = crc32c_shapes[idx]
    let backing = make_bench_backing(size + param + 64, 101 + idx)
    let expected_u32 = crc32c_expected[idx]
    if workload.has_prefix("check-") {
      let view = backing[param:param + size]
      for c in check_shape_cases(workload, size, param, view, expected_u32) {
        out.push(c)
      }
    } else {
      let full_view = backing[0:size]
      let chunks : Array[BytesView] = []
      let mut start = 0
      while start < size {
        let stop = if start + param < size { start + param } else { size }
        chunks.push(full_view[start:stop])
        start = stop
      }
      for
        c in cont_shape_cases(
          workload, size, param, full_view, chunks, expected_u32,
        ) {
        out.push(c)
      }
    }
  }
  out
}

///|
test "crc32c benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(crc32c_shapes.length(), 12)
  assert_eq(crc32c_expected.length(), 12)
  assert_eq(bench_labels, ["own-scalar", "own-simd", "gaato"])
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = [
    "check-empty:own-scalar:0:0", "check-empty:own-simd:0:0", "check-empty:gaato:0:0",
    "check-16:own-scalar:16:0", "check-16:own-simd:16:0", "check-16:gaato:16:0",
    "check-64:own-scalar:64:0", "check-64:own-simd:64:0", "check-64:gaato:64:0",
    "check-256:own-scalar:256:0", "check-256:own-simd:256:0", "check-256:gaato:256:0",
    "check-4k:own-scalar:4096:0", "check-4k:own-simd:4096:0", "check-4k:gaato:4096:0",
    "check-4k-off1:own-scalar:4096:1", "check-4k-off1:own-simd:4096:1", "check-4k-off1:gaato:4096:1",
    "check-64k:own-scalar:65536:0", "check-64k:own-simd:65536:0", "check-64k:gaato:65536:0",
    "check-1m:own-scalar:1048576:0", "check-1m:own-simd:1048576:0", "check-1m:gaato:1048576:0",
    "cont-64k:own-scalar:65536:1024", "cont-64k:own-simd:65536:1024", "cont-64k:gaato:65536:1024",
    "cont-64k:own-scalar:65536:4096", "cont-64k:own-simd:65536:4096", "cont-64k:gaato:65536:4096",
    "cont-1m:own-scalar:1048576:16384", "cont-1m:own-simd:1048576:16384", "cont-1m:gaato:1048576:16384",
    "cont-small-chunks:own-scalar:65536:64", "cont-small-chunks:own-simd:65536:64",
    "cont-small-chunks:gaato:65536:64",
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
test "bench crc32c public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("CRC32C_BENCHMARK_REVERSE") == Some("1")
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
