///|
/// Case naming contract: `<workload>:<implementation>:<size>:<param>`.
///
/// Implementations: `own-scalar` (`@blake3` with `simd=false`), `own-simd`
/// (`@blake3` with `simd=true`), and `mooncrypt` (`@mooncrypt` APIs on
/// `BytesView`, no input conversions inside timed callbacks).
///
/// `<size>` and `<param>` per workload:
/// - `hash`: `<size>` = input bytes read per call; `<param>` = view byte offset
///   inside a prepared buffer (`0` or `1` for the unaligned case).
/// - `xof`: `<size>` = input bytes read per call; `<param>` = requested XOF
///   output length in bytes (`64` or `256`), NOT a view offset.
/// - `stream`: `<size>` = total input bytes fed per call; `<param>` = fixed
///   `write` chunk size in bytes. A fresh hasher is constructed inside every
///   timed callback, each chunk is passed through `write(BytesView)`, and
///   finalization calls non-consuming `digest()` for ours and `finish()` for
///   `mooncrypt` (whose `finish` reads without disturbing state; fresh state
///   per iteration also makes state reuse irrelevant). `mooncrypt.finish()`
///   is verified equal to our `digest()` on identical input before timing.
priv struct BenchGroup {
  workload : String
  size : Int32
  param : Int32
  cases : Array[(String, () -> Bytes, Bytes)]
}

///|
/// Builds deterministic input patterns for prepared benchmark buffers.
fn pattern_byte(i : Int32) -> Byte {
  ((i * 31 + (i >> 7)) % 251).to_byte()
}

///|
/// Creates a fresh one-shot hash group over a prepared view.
fn hash_group(size : Int32, offset : Int32) -> BenchGroup {
  let storage = Bytes::makei(size + offset + 2, pattern_byte)
  let view = storage[offset:offset + size]
  let expected = @blake3.hash(view, simd=false)
  {
    workload: "hash",
    size,
    param: offset,
    cases: [
      ("own-scalar", () => @blake3.hash(view, simd=false), expected),
      ("own-simd", () => @blake3.hash(view, simd=true), expected),
      ("mooncrypt", () => @mooncrypt.hash(view), expected),
    ],
  }
}

///|
/// Creates a fresh one-shot XOF group over a prepared view.
fn xof_group(size : Int32, out_len : Int32) -> BenchGroup {
  let view = Bytes::makei(size, pattern_byte)[:]
  let expected = @blake3.hash_xof(view, length=out_len, simd=false)
  {
    workload: "xof",
    size,
    param: out_len,
    cases: [
      (
        "own-scalar",
        () => @blake3.hash_xof(view, length=out_len, simd=false),
        expected,
      ),
      (
        "own-simd",
        () => @blake3.hash_xof(view, length=out_len, simd=true),
        expected,
      ),
      ("mooncrypt", () => @mooncrypt.blake3(view, len=out_len), expected),
    ],
  }
}

///|
/// Creates a fresh streaming group with pre-sliced owned views outside timing.
fn stream_group(size : Int32, chunk_size : Int32) -> BenchGroup {
  let backing = Bytes::makei(size, pattern_byte)
  // Pre-slice all chunk views once outside timed callbacks so `write` receives
  // prepared BytesViews without per-iteration slicing overhead differences.
  let views : Array[BytesView] = []
  let mut pos = 0
  while pos < size {
    let mut end = pos + chunk_size
    if end > size {
      end = size
    }
    views.push(backing[pos:end])
    pos = end
  }
  let expected = @blake3.hash(backing, simd=false)
  {
    workload: "stream",
    size,
    param: chunk_size,
    cases: [
      (
        "own-scalar",
        () => {
          let h = @blake3.Hasher::new(simd=false)
          for v in views {
            h.write(v)
          }
          h.digest()
        },
        expected,
      ),
      (
        "own-simd",
        () => {
          let h = @blake3.Hasher::new(simd=true)
          for v in views {
            h.write(v)
          }
          h.digest()
        },
        expected,
      ),
      (
        "mooncrypt",
        () => {
          let h = @mooncrypt.Hasher::new()
          for v in views {
            h.write(v)
          }
          h.finish()
        },
        expected,
      ),
    ],
  }
}

///|
/// Builds the complete fixed inventory of 14 workloads x 3 implementations.
fn benchmark_groups() -> Array[BenchGroup] {
  [
    hash_group(64, 0),
    hash_group(1024, 0),
    hash_group(4096, 0),
    hash_group(65536, 0),
    hash_group(1048576, 0),
    hash_group(1048576, 1),
    xof_group(4096, 64),
    xof_group(4096, 256),
    xof_group(65536, 64),
    xof_group(65536, 256),
    stream_group(65536, 1024),
    stream_group(65536, 4096),
    stream_group(1048576, 1024),
    stream_group(1048576, 4096),
  ]
}

///|
/// Verifies all adapters on all benchmark workloads and case-name invariants.
test "blake3 benchmark adapters agree on all workloads" {
  let groups = benchmark_groups()
  assert_eq(groups.length(), 14)
  let mut total_cases = 0
  let names : Array[String] = []
  for group in groups {
    assert_eq(group.cases.length(), 3)
    assert_eq(group.cases[0].0, "own-scalar")
    assert_eq(group.cases[1].0, "own-simd")
    assert_eq(group.cases[2].0, "mooncrypt")
    for (implementation, run, expected) in group.cases {
      let got = run()
      assert_eq(got, expected)
      total_cases += 1
      let name = "\{group.workload}:\{implementation}:\{group.size}:\{group.param}"
      let mut colons = 0
      for ch in name {
        if ch == ':' {
          colons += 1
        }
      }
      assert_eq(colons, 3)
      for prev in names {
        assert_true(prev != name)
      }
      names.push(name)
    }
  }
  assert_eq(total_cases, 42)
  assert_eq(names.length(), 42)
  // Direct cross-check that mooncrypt's one-shot and streaming results equal ours.
  let sample = Bytes::makei(65537, pattern_byte)
  assert_eq(@mooncrypt.hash(sample), @blake3.hash(sample, simd=false))
  assert_eq(
    @mooncrypt.blake3(sample, len=256),
    @blake3.hash_xof(sample, length=256, simd=false),
  )
  let mh = @mooncrypt.Hasher::new()
  mh.write(sample[:1000])
  mh.write(sample[1000:])
  assert_eq(mh.finish(), @blake3.hash(sample, simd=false))
}

///|
test "bench blake3 public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("BLAKE3_BENCHMARK_REVERSE") == Some("1")
  for group in benchmark_groups() {
    for i = 0; i < group.cases.length(); i = i + 1 {
      let idx = if reversed { group.cases.length() - i - 1 } else { i }
      let (implementation, run, expected) = group.cases[idx]
      assert_eq(run(), expected)
      bench.bench(
        name="\{group.workload}:\{implementation}:\{group.size}:\{group.param}",
        () => bench.keep(run()),
      )
    }
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
