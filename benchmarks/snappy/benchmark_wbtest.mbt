// Snappy raw block benchmarks: `justjavac/snappy` (own-scalar `simd=false`,
// own-simd `simd=true`) against `gaato/snappy@0.1.1` raw APIs (`@snappycmp`).
//
// Case name contract: `<workload>:<implementation>:<size>:<param>`.
// - `c-*` compress workloads: `<size>` is uncompressed view length and `<param>`
//   is view byte offset (`0` or `1`) inside padded backing `Bytes`. Timed calls
//   compress and keep the returned compressed `Bytes`.
// - `d-*` decompress workloads: `<size>` is uncompressed payload length and
//   `<param>` is the compressed view's byte offset (`0` or `1`) inside padded
//   backing `Bytes` holding `compress(orig, simd=false)`. `own` labels call
//   `decompress(comp_view, max_output=size, expected_size=size, simd=...)` and
//   `gaato` calls `decompress_raw(comp_view, max_output=size)`.
// - Set `SNAPPY_BENCHMARK_REVERSE=1` to iterate cases in reverse order without
//   changing case names.

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
/// `verify` raises on assertion failure and runs outside timed regions only;
/// `run` is non-raising and keeps its `Bytes` result via `bench.keep`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Shared `bench.keep` sink for timed closures. `Bench::keep` only stores the
/// last value on its receiver to prevent dead-code elimination, so a dedicated
/// sink keeps returned `Bytes` observable without touching the test driver's
/// summary buffer or `dump_summaries()` output.
let snappy_keep_sink : @bench.Bench = @bench.Bench()

///|
/// Exact `(workload, size, param)` triple inventory from the snappy plan (12 triples).
let snappy_shapes : Array[(String, Int32, Int32)] = [
  ("c-ascii-4k", 4096, 0),
  ("c-text-64k", 65536, 0),
  ("c-zero-64k", 65536, 0),
  ("c-random-64k", 65536, 0),
  ("c-repeat-1m", 1048576, 0),
  ("c-offset-1", 32768, 1),
  ("d-ascii-4k", 4096, 0),
  ("d-text-64k", 65536, 0),
  ("d-zero-64k", 65536, 1),
  ("d-random-64k", 65536, 0),
  ("d-repeat-1m", 1048576, 0),
  ("d-short-32", 32, 0),
]

///|
/// Implementation labels in exact forward order for every shape.
let snappy_labels : Array[String] = ["own-scalar", "own-simd", "gaato"]

///|
/// Deterministic xorshift32 step used by corpus generators.
fn sn_bench_next_u32(s : UInt32) -> UInt32 {
  let mut x = s
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  x
}

///|
/// Builds deterministic English-like text bytes from a fixed word list.
/// `varied=false` cycles words sequentially; `varied=true` selects words with a
/// deterministic PRNG with spaces and occasional punctuation.
fn sn_bench_text_bytes(n : Int32, varied : Bool, seed : UInt32) -> Bytes {
  let words : Array[Bytes] = [
    b"the", b"quick", b"brown", b"fox", b"jumps", b"over", b"lazy", b"dog", b"and",
    b"then", b"with", b"from", b"into", b"under", b"light", b"green", b"river", b"mountain",
    b"valley", b"forest", b"stream", b"shadow", b"bright", b"field",
  ]
  let out = FixedArray::make(n.max(0), b' ')
  let mut s = seed
  let mut step = 0
  let mut pos = 0
  while pos < n {
    let wi = if varied {
      s = sn_bench_next_u32(s)
      (s % 24U).reinterpret_as_int()
    } else {
      step % 24
    }
    let word = words[wi]
    for k in 0..<word.length() {
      if pos < n {
        out[pos] = word[k]
        pos += 1
      }
    }
    if pos < n {
      out[pos] = if varied && step % 13 == 12 { b'.' } else { b' ' }
      pos += 1
    }
    step += 1
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic uncompressed corpus for a benchmark workload name. Matching
/// `c-*` and `d-*` suffixes produce identical byte content of length `size`.
fn sn_bench_workload_corpus(workload : String, size : Int32) -> Bytes {
  match workload {
    "c-ascii-4k" | "d-ascii-4k" => sn_bench_text_bytes(size, false, 1U)
    "c-text-64k" | "d-text-64k" => sn_bench_text_bytes(size, true, 0x243F6A88U)
    "c-zero-64k" | "d-zero-64k" => Bytes::make(size, b'\x00')
    "c-random-64k" | "d-random-64k" => {
      let mut s = 0xB7E15162U
      Bytes::makei(size, _ => {
        s = sn_bench_next_u32(s)
        (s & 0xFFU).to_byte()
      })
    }
    "c-repeat-1m" | "d-repeat-1m" => {
      let base = sn_bench_text_bytes(37, true, 0x9E3779B9U)
      Bytes::makei(size, i => base[i % 37])
    }
    "c-offset-1" | "d-offset-1" => sn_bench_text_bytes(size, true, 0x13579BDFU)
    "c-short-32" | "d-short-32" =>
      Bytes::makei(size, i => (48 + i * 7 % 43).to_byte())
    _ => sn_bench_text_bytes(size, true, 42U)
  }
}

///|
/// Places `data` into a fresh `Bytes` backing buffer at byte offset `offset`,
/// padding prefix and `tail_pad` trailing bytes with `0x5A`.
fn sn_bench_pad_bytes(data : Bytes, offset : Int32, tail_pad : Int32) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(
    offset + data.length() + tail_pad,
    b'\x5A',
  )
  arr.blit_from_bytes(offset, data, 0, data.length())
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Builds all 12 workloads x 3 implementation labels = 36 benchmark cases in
/// shape order and label order `["own-scalar", "own-simd", "gaato"]`.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  for shape in snappy_shapes {
    let (workload, size, param) = shape
    let orig = sn_bench_workload_corpus(workload, size)
    if workload.has_prefix("c-") {
      let backing = sn_bench_pad_bytes(orig, param, 16)
      let view = backing[param:param + size]
      let verify = fn() -> Unit raise {
        assert_eq(orig.length(), size)
        assert_eq(view.length(), size)
        assert_eq(view.start_offset(), param)
        let cs = @snappy.compress(view, simd=false)
        let cv = @snappy.compress(view, simd=true)
        assert_eq(cs, cv)
        for simd in [false, true] {
          assert_eq(
            @snappy.decompress(
              cs[:],
              max_output=size,
              expected_size=size,
              simd~,
            ),
            orig,
          )
          assert_eq(
            @snappy.decompress(
              cv[:],
              max_output=size,
              expected_size=size,
              simd~,
            ),
            orig,
          )
        }
        assert_eq(@snappycmp.decompress_raw(cs[:], max_output=size), orig)
        assert_eq(@snappycmp.decompress_raw(cv[:], max_output=size), orig)
        let cg = @snappycmp.compress_raw(view)
        assert_eq(
          @snappy.decompress(
            cg[:],
            max_output=size,
            expected_size=size,
            simd=false,
          ),
          orig,
        )
        assert_eq(
          @snappy.decompress(
            cg[:],
            max_output=size,
            expected_size=size,
            simd=true,
          ),
          orig,
        )
      }
      for label in snappy_labels {
        let run : () -> Unit = match label {
          "own-scalar" =>
            () => {
              let res = @snappy.compress(view, simd=false)
              snappy_keep_sink.keep(res)
            }
          "own-simd" =>
            () => {
              let res = @snappy.compress(view, simd=true)
              snappy_keep_sink.keep(res)
            }
          _ =>
            () => {
              let res = @snappycmp.compress_raw(view)
              snappy_keep_sink.keep(res)
            }
        }
        out.push(("\{workload}:\{label}:\{size}:\{param}", verify, run))
      }
    } else {
      let comp : Bytes = @snappy.compress(orig[:], simd=false)
      let backing = sn_bench_pad_bytes(comp, param, 16)
      let comp_view = backing[param:param + comp.length()]
      let verify = fn() -> Unit raise {
        assert_eq(comp_view.length(), comp.length())
        assert_eq(comp_view.start_offset(), param)
        let a = @snappy.decompress(
          comp_view,
          max_output=size,
          expected_size=size,
          simd=false,
        )
        let b = @snappy.decompress(
          comp_view,
          max_output=size,
          expected_size=size,
          simd=true,
        )
        let g = @snappycmp.decompress_raw(comp_view, max_output=size)
        assert_eq(a, orig)
        assert_eq(b, orig)
        assert_eq(g, orig)
      }
      for label in snappy_labels {
        let run : () -> Unit = match label {
          "own-scalar" =>
            () => {
              let res = try! @snappy.decompress(
                comp_view,
                max_output=size,
                expected_size=size,
                simd=false,
              )
              snappy_keep_sink.keep(res)
            }
          "own-simd" =>
            () => {
              let res = try! @snappy.decompress(
                comp_view,
                max_output=size,
                expected_size=size,
                simd=true,
              )
              snappy_keep_sink.keep(res)
            }
          _ =>
            () => {
              let res = try! @snappycmp.decompress_raw(
                comp_view,
                max_output=size,
              )
              snappy_keep_sink.keep(res)
            }
        }
        out.push(("\{workload}:\{label}:\{size}:\{param}", verify, run))
      }
    }
  }
  out
}

///|
test "snappy benchmark adapters verify and match exact 36 case names" {
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = []
  for shape in snappy_shapes {
    let (workload, size, param) = shape
    for label in snappy_labels {
      expected_names.push("\{workload}:\{label}:\{size}:\{param}")
    }
  }
  assert_eq(expected_names.length(), 36)
  for i in 0..<cases.length() {
    let (name, verify, _) = cases[i]
    assert_eq(name, expected_names[i])
    verify()
    for j in (i + 1)..<cases.length() {
      let (other_name, _, _) = cases[j]
      assert_true(name != other_name)
    }
  }
  // Matching c- and d- suffixes must produce identical uncompressed bytes of length size.
  assert_eq(
    sn_bench_workload_corpus("c-ascii-4k", 4096),
    sn_bench_workload_corpus("d-ascii-4k", 4096),
  )
  assert_eq(
    sn_bench_workload_corpus("c-zero-64k", 65536),
    sn_bench_workload_corpus("d-zero-64k", 65536),
  )
}

///|
test "bench snappy public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("SNAPPY_BENCHMARK_REVERSE") == Some("1")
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
