// LZ4 raw block benchmarks: `justjavac/lz4` (own-scalar `simd=false`, own-simd
// `simd=true`) against `gaato/lz4@0.1.1` raw block APIs (`@lz4cmp`).
//
// Case name contract: `<workload>:<implementation>:<size>:<param>`.
// - `c-*` compress workloads: `<size>` is uncompressed view length and
//   `<param>` is the view's byte offset inside a prefix-padded backing `Bytes`
//   (`0` or `1`). Timed calls allocate and return compressed `Bytes`.
// - `d-*` decompress workloads: `<size>` is uncompressed payload length
//   (`orig.length()`), `<param>` is the compressed view's byte offset (`0` or
//   `1`) inside backing `Bytes` holding a prebuilt block from
//   `compress(orig, acceleration=1, simd=false)`. `own` labels call
//   `decompress(comp_view, max_output=size, expected_size=size, simd=...)`
//   and `gaato` calls `decompress_block(comp_view, max_output=size)`.
// - All inputs and compressed blocks are prepared once outside timed closures;
//   every case runs cross-verification via `verify` before timing.
// - Set `LZ4_BENCHMARK_REVERSE=1` to iterate the case list in reverse order.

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
let lz4_keep_sink : @bench.Bench = @bench.Bench()

///|
/// Exact `(workload, size, param)` triple inventory from the lz4 plan.
let lz4_shapes : Array[(String, Int32, Int32)] = [
  ("c-ascii-4k", 4096, 0),
  ("c-text-64k", 65536, 0),
  ("c-zero-64k", 65536, 0),
  ("c-random-64k", 65536, 0),
  ("c-repeat-1m", 1048576, 0),
  ("c-offset-1", 32768, 1),
  ("c-short-32", 32, 0),
  ("d-ascii-4k", 4096, 0),
  ("d-text-64k", 65536, 0),
  ("d-zero-64k", 65536, 1),
  ("d-random-64k", 65536, 0),
  ("d-repeat-1m", 1048576, 0),
  ("d-offset-1", 32768, 1),
  ("d-short-32", 32, 0),
]

///|
/// Implementation labels in exact forward order for every shape.
let lz4_labels : Array[String] = ["own-scalar", "own-simd", "gaato"]

///|
/// Deterministic xorshift32 step used by corpus and cross-decode generators.
fn lz4_next_u32(s : UInt32) -> UInt32 {
  let mut x = s
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  x
}

///|
/// Builds deterministic English-like text bytes from a fixed word list.
/// `varied=false` cycles words sequentially (ASCII words); `varied=true`
/// selects words with a deterministic PRNG (English-like text) with spaces
/// and occasional punctuation.
fn lz4_text_bytes(n : Int32, varied : Bool, seed : UInt32) -> Bytes {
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
      s = lz4_next_u32(s)
      (s % 24U).reinterpret_as_int()
    } else {
      let v = step % 24
      v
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
fn lz4_workload_corpus(workload : String, size : Int32) -> Bytes {
  match workload {
    "c-ascii-4k" | "d-ascii-4k" => lz4_text_bytes(size, false, 1U)
    "c-text-64k" | "d-text-64k" => lz4_text_bytes(size, true, 0x243F6A88U)
    "c-zero-64k" | "d-zero-64k" => Bytes::make(size, b'\x00')
    "c-random-64k" | "d-random-64k" => {
      let mut s = 0xB7E15162U
      Bytes::makei(size, _ => {
        s = lz4_next_u32(s)
        (s & 0xFFU).to_byte()
      })
    }
    "c-repeat-1m" | "d-repeat-1m" => {
      let base = lz4_text_bytes(37, true, 0x9E3779B9U)
      Bytes::makei(size, i => base[i % 37])
    }
    "c-offset-1" | "d-offset-1" => lz4_text_bytes(size, true, 0x13579BDFU)
    "c-short-32" | "d-short-32" =>
      Bytes::makei(size, i => (48 + i * 7 % 43).to_byte())
    _ => lz4_text_bytes(size, true, 42U)
  }
}

///|
/// Places `data` into a fresh `Bytes` backing buffer at byte offset `offset`,
/// padding any prefix and `tail_pad` trailing bytes with `0x5A`.
fn lz4_pad_bytes(data : Bytes, offset : Int32, tail_pad : Int32) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(
    offset + data.length() + tail_pad,
    b'\x5A',
  )
  arr.blit_from_bytes(offset, data, 0, data.length())
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Builds all 14 workloads x 3 implementation labels = 42 benchmark cases in
/// shape order and label order `["own-scalar", "own-simd", "gaato"]`.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  for shape in lz4_shapes {
    let (workload, size, param) = shape
    let orig = lz4_workload_corpus(workload, size)
    if workload.has_prefix("c-") {
      let backing = lz4_pad_bytes(orig, param, 16)
      let view = backing[param:param + size]
      let verify = fn() -> Unit raise {
        assert_eq(orig.length(), size)
        assert_eq(view.length(), size)
        assert_eq(view.start_offset(), param)
        let cs = @lz4.compress(view, acceleration=1, simd=false)
        let cv = @lz4.compress(view, acceleration=1, simd=true)
        assert_eq(cs, cv)
        assert_eq(
          @lz4.decompress(cs, max_output=size, expected_size=size),
          orig,
        )
        assert_eq(
          @lz4.decompress(cs, max_output=size, expected_size=size, simd=false),
          orig,
        )
        assert_eq(
          @lz4.decompress(cv, max_output=size, expected_size=size, simd=true),
          orig,
        )
        assert_eq(try! @lz4cmp.decompress_block(cs, max_output=size), orig)
        assert_eq(try! @lz4cmp.decompress_block(cv, max_output=size), orig)
        let cg = @lz4cmp.compress_block(view, acceleration=1)
        assert_eq(
          @lz4.decompress(cg, max_output=size, expected_size=size),
          orig,
        )
        assert_eq(
          @lz4.decompress(cg, max_output=size, expected_size=size, simd=false),
          orig,
        )
        assert_eq(try! @lz4cmp.decompress_block(cg, max_output=size), orig)
      }
      for label in lz4_labels {
        let run : () -> Unit = match label {
          "own-scalar" =>
            () => {
              let res = @lz4.compress(view, acceleration=1, simd=false)
              lz4_keep_sink.keep(res)
            }
          "own-simd" =>
            () => {
              let res = @lz4.compress(view, acceleration=1, simd=true)
              lz4_keep_sink.keep(res)
            }
          _ =>
            () => {
              let res = @lz4cmp.compress_block(view, acceleration=1)
              lz4_keep_sink.keep(res)
            }
        }
        out.push(("\{workload}:\{label}:\{size}:\{param}", verify, run))
      }
    } else {
      let comp : Bytes = @lz4.compress(orig[:], acceleration=1, simd=false)
      let backing = lz4_pad_bytes(comp, param, 16)
      let comp_view = backing[param:param + comp.length()]
      let verify = fn() -> Unit raise {
        assert_eq(comp_view.length(), comp.length())
        assert_eq(comp_view.start_offset(), param)
        let a = @lz4.decompress(
          comp_view,
          max_output=size,
          expected_size=size,
          simd=false,
        )
        let b = @lz4.decompress(
          comp_view,
          max_output=size,
          expected_size=size,
          simd=true,
        )
        let g = try! @lz4cmp.decompress_block(comp_view, max_output=size)
        assert_eq(a, orig)
        assert_eq(b, orig)
        assert_eq(g, orig)
      }
      for label in lz4_labels {
        let run : () -> Unit = match label {
          "own-scalar" =>
            () => {
              let res = try! @lz4.decompress(
                comp_view,
                max_output=size,
                expected_size=size,
                simd=false,
              )
              lz4_keep_sink.keep(res)
            }
          "own-simd" =>
            () => {
              let res = try! @lz4.decompress(
                comp_view,
                max_output=size,
                expected_size=size,
                simd=true,
              )
              lz4_keep_sink.keep(res)
            }
          _ =>
            () => {
              let res = try! @lz4cmp.decompress_block(
                comp_view,
                max_output=size,
              )
              lz4_keep_sink.keep(res)
            }
        }
        out.push(("\{workload}:\{label}:\{size}:\{param}", verify, run))
      }
    }
  }
  out
}

///|
/// Cross-checks one uncompressed view in both directions between `justjavac/lz4`
/// and `gaato/lz4` across `simd` settings and output bounds, asserting exact
/// byte equality with `orig`.
fn assert_gaato_cross_decode(
  view : BytesView,
  orig : Bytes,
  acc : Int32,
) -> Unit raise {
  let size = orig.length()
  for simd in [false, true] {
    let co = @lz4.compress(view, acceleration=acc, simd~)
    assert_eq(co, @lz4.compress(view, acceleration=acc, simd=false))
    assert_eq(try! @lz4cmp.decompress_block(co, max_output=size), orig)
    assert_eq(try! @lz4cmp.decompress_block(co, max_output=size + 64), orig)
    assert_eq(
      @lz4.decompress(co, max_output=size, expected_size=size, simd~),
      orig,
    )
    assert_eq(@lz4.decompress(co, max_output=size + 64, simd~), orig)
    assert_eq(
      @lz4.decompress(co, max_output=size, expected_size=size, simd=!simd),
      orig,
    )
  }
  let cg = @lz4cmp.compress_block(view, acceleration=acc)
  assert_eq(try! @lz4cmp.decompress_block(cg, max_output=size), orig)
  assert_eq(@lz4.decompress(cg, max_output=size, expected_size=size), orig)
  assert_eq(
    @lz4.decompress(cg, max_output=size, expected_size=size, simd=false),
    orig,
  )
  assert_eq(@lz4.decompress(cg, max_output=size + 32), orig)
  assert_eq(@lz4.decompress(cg, max_output=size + 32, simd=false), orig)
}

///|
test "lz4 benchmark adapters verify and match exact 42 case names" {
  let cases = all_bench_cases()
  assert_eq(cases.length(), 42)
  let expected_names : Array[String] = []
  for shape in lz4_shapes {
    let (workload, size, param) = shape
    for label in lz4_labels {
      expected_names.push("\{workload}:\{label}:\{size}:\{param}")
    }
  }
  for i in 0..<cases.length() {
    let (name, verify, _) = cases[i]
    assert_eq(name, expected_names[i])
    verify()
    for j in (i + 1)..<cases.length() {
      let (other_name, _, _) = cases[j]
      assert_true(name != other_name)
    }
  }
}

///|
test "lz4 cross-decodes with gaato across 320 random cases and window boundaries" {
  let mut s = 0x1A2B3C4DU
  let accs = [1, 1, 1, 2, 4, 16, 0, -5, 64]
  for i in 0..<320 {
    s = lz4_next_u32(s)
    let n = if i < 60 { i } else { (s % 5001U).reinterpret_as_int() }
    let voff = ((s >> 8) & 0xFU).reinterpret_as_int()
    let kind = i % 5
    let period = ((s >> 16) & 0x3FU).reinterpret_as_int() + 1
    let orig = Bytes::makei(n, idx => {
      match kind {
        0 => {
          s = lz4_next_u32(s)
          (s & 0xFFU).to_byte()
        }
        1 => b'\x00'
        2 => (idx % period * 17 + 3).to_byte()
        3 => (97 + (idx / 6 + idx % 11) % 26).to_byte()
        _ =>
          if idx % 97 < 80 {
            ((idx * 5) & 0x7F).to_byte()
          } else {
            s = lz4_next_u32(s)
            (s & 0xFFU).to_byte()
          }
      }
    })
    let backing = lz4_pad_bytes(orig, voff, 11)
    let view = backing[voff:voff + n]
    let acc = accs[i % accs.length()]
    assert_gaato_cross_decode(view, orig, acc)
  }
  // 64 KiB window boundary sizes and large inputs cross-decoded with gaato.
  for n in [13, 65534, 65535, 65536, 65546, 65547, 131072] {
    for kind in 0..<3 {
      let orig = Bytes::makei(n, idx => {
        if kind == 0 {
          (idx % 251).to_byte()
        } else if kind == 1 {
          (97 + idx / 13 % 26).to_byte()
        } else {
          ((idx * idx + idx / 7) & 0xFF).to_byte()
        }
      })
      let voff = kind + 1
      let backing = lz4_pad_bytes(orig, voff, 8)
      let view = backing[voff:voff + n]
      assert_gaato_cross_decode(view, orig, 1)
    }
  }
}

///|
test "lz4 compress_bound agrees with gaato block_compress_bound" {
  for n in [0, 1, 15, 255, 256, 4096, 65536, 1048576] {
    assert_eq(
      @lz4.compress_bound(n).to_int64(),
      @lz4cmp.block_compress_bound(n.to_int64()),
    )
  }
  assert_eq(@lz4.compress_bound(-1), 0)
}

///|
test "bench lz4 public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("LZ4_BENCHMARK_REVERSE") == Some("1")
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
