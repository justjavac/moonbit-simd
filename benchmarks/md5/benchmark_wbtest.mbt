// MD5 benchmarks: justjavac/md5 vs moonbitlang/core/crypto/md5.
//
// Case name contract: `<workload>:<label>:<size>:<param>` with exact labels
// `["own-scalar", "own-simd", "core"]` and 36 unique case names in forward order.
// - `hash-*`: `<size>` is view byte length and `<param>` is view byte offset in
//   backing (`backing[param:param + size]`). Timed run calls `@md5.hash` or
//   `@core_md5.sum` once, returning fresh 16-byte `Bytes`.
// - `batch-*`: `<size>` is total byte count across `param` equal-length messages
//   (`size / param` bytes each, pre-sliced outside timing). Timed run calls
//   `@md5.hash_many(views, simd=...)` or `core_hash_many` (fresh `Array[Bytes]`
//   plus `@core_md5.sum` per view).
// - `stream-*`: `<size>` is total byte count and `<param>` is pre-sliced write
//   chunk byte size (`4096` or `16384`, divides size). Timed run constructs a
//   fresh hasher (`@md5.Hasher::new(simd=...)` or `@core_md5.Md5()`), writes all
//   chunks, and calls non-consuming `digest()`/`finish()` once.
// - `verify()` runs outside timing and checks offline Python `hashlib.md5`
//   expected digests (and Python `hashlib.sha256` fingerprints of concatenated
//   batch digests for `batch-*`), cross-label equality, and core parity.
// - Set `MD5_BENCHMARK_REVERSE=1` to iterate cases in reverse order (names unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (keeps results observable without DCE).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples shared with the report spec.
let md5_shapes : Array[(String, Int32, Int32)] = [
  ("hash-empty", 0, 0),
  ("hash-64", 64, 0),
  ("hash-1k", 1024, 0),
  ("hash-1k-off1", 1024, 1),
  ("hash-64k", 65536, 0),
  ("hash-1m", 1048576, 0),
  ("batch-16x64", 1024, 16),
  ("batch-64x64", 4096, 64),
  ("batch-256x64", 16384, 256),
  ("batch-64x1k", 65536, 64),
  ("stream-64k", 65536, 4096),
  ("stream-1m", 1048576, 16384),
]

///|
/// Implementation labels in exact forward order shared by all 12 shapes.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "core"]

///|
/// Offline Python oracle values aligned with `md5_shapes` indices: `hash-*` and
/// `stream-*` entries are `hashlib.md5` hex digests (32 hex chars); `batch-*`
/// entries are `hashlib.sha256` hex fingerprints (64 hex chars) of the
/// concatenation of all per-message 16-byte `hashlib.md5` digests in batch order.
let md5_expected_hex : Array[String] = [
  "d41d8cd98f00b204e9800998ecf8427e", "4e25caacd4a29fe40111fd5af3d0ce0a", "53df28312babd26b98bfbd9e27b04cc9",
  "4cd8f92ba5d6249476a7179515e8d307", "d6001b9ee2baa7d19a5414a152f21638", "cc2c2be336bd6facb4c855da36e77f5f",
  "bf01d7415f1cb731ba7e8082c89af7c691ac1ab34b5acd903e4347db2a96f9e5", "7be114d664d49bb0521472317859dcf0cf50215cb3b815c82c2311a6daa0e1b2",
  "03a6c29e7183ffbdd5a1b61e8e67af69fa15c1e4fd9ace2fadf4e36f31209a9d", "852c09b8d192a2cd62a6b7539f8ce0ca624de8ccf77ddedb2a85a7ca92070b46",
  "18a4a284c66feea1d0f15e0bdedb3284", "37aa7f912f0f86bb53bb56d1183b9151",
]

///|
/// Closed-form deterministic benchmark byte `i` for `seed` (matches Python).
#inline
fn bench_shape_byte(i : Int32, seed : Int32) -> Byte {
  ((i * 131 + (i >> 5) * 17 + seed) & 255).to_byte()
}

///|
/// Builds `n` deterministic benchmark bytes for `seed` outside timed regions.
fn bench_shape_bytes(n : Int32, seed : Int32) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    arr[i] = bench_shape_byte(i, seed)
  }
  arr.unsafe_reinterpret_as_bytes()
}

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
fn bench_hex_to_bytes(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (bench_hex_digit(s[i * 2]) << 4) | bench_hex_digit(s[i * 2 + 1])
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Concatenates 16-byte digests into a fresh `Bytes` buffer for fingerprinting.
fn bench_concat_digests(digests : Array[Bytes]) -> Bytes {
  let out = FixedArray::make(digests.length() * 16, b'\x00')
  for i in 0..<digests.length() {
    out.blit_from_bytes(i * 16, digests[i], 0, 16)
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Reference batch adapter over `@core_md5.sum` allocating a fresh `Array[Bytes]`.
fn core_hash_many(views : Array[BytesView]) -> Array[Bytes] {
  let out : Array[Bytes] = Array::make(views.length(), b"")
  for i in 0..<views.length() {
    out[i] = @core_md5.sum(views[i])
  }
  out
}

///|
/// Builds the 3 adapter cases for one `hash-*` shape in forward label order.
fn hash_shape_cases(
  idx : Int32,
  workload : String,
  size : Int32,
  param : Int32,
  view : BytesView,
) -> Array[BenchCase] {
  let expected = bench_hex_to_bytes(md5_expected_hex[idx])
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(@md5.hash(view, simd=false)),
    () => bench_keep_sink.keep(@md5.hash(view, simd=true)),
    () => bench_keep_sink.keep(@core_md5.sum(view)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    assert_eq(expected.length(), 16)
    let rs = @md5.hash(view, simd=false)
    let rv = @md5.hash(view, simd=true)
    let rm = @core_md5.sum(view)
    assert_eq(rs.length(), 16)
    assert_eq(rv.length(), 16)
    assert_eq(rm.length(), 16)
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
/// Builds the 3 adapter cases for one `batch-*` shape in forward label order.
fn batch_shape_cases(
  idx : Int32,
  workload : String,
  size : Int32,
  param : Int32,
  views : Array[BytesView],
) -> Array[BenchCase] {
  let expected_fp = bench_hex_to_bytes(md5_expected_hex[idx])
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(@md5.hash_many(views, simd=false)),
    () => bench_keep_sink.keep(@md5.hash_many(views, simd=true)),
    () => bench_keep_sink.keep(core_hash_many(views)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(param, views.length())
    assert_eq(size % param, 0)
    assert_eq(expected_fp.length(), 32)
    let mut total = 0
    for v in views {
      total += v.length()
      assert_eq(v.length(), size / param)
    }
    assert_eq(total, size)
    let rs = @md5.hash_many(views, simd=false)
    let rv = @md5.hash_many(views, simd=true)
    let rm = core_hash_many(views)
    assert_eq(rs.length(), param)
    assert_eq(rv.length(), param)
    assert_eq(rm.length(), param)
    for j in 0..<param {
      assert_eq(rs[j].length(), 16)
      assert_eq(rv[j], rs[j])
      assert_eq(rm[j], rs[j])
      assert_eq(rs[j], @md5.hash(views[j], simd=false))
      assert_eq(rm[j], @core_md5.sum(views[j]))
    }
    assert_eq(@core_sha256.sum256(bench_concat_digests(rs)), expected_fp)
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
/// Each timed `run` builds a fresh hasher inside timing, writes all pre-sliced
/// `chunks`, and finalizes once via non-consuming `digest()`/`finish()`.
fn stream_shape_cases(
  idx : Int32,
  workload : String,
  size : Int32,
  param : Int32,
  full_view : BytesView,
  chunks : Array[BytesView],
) -> Array[BenchCase] {
  let expected = bench_hex_to_bytes(md5_expected_hex[idx])
  let runs : Array[() -> Unit] = [
    () => {
      let h = @md5.Hasher::new(simd=false)
      for c in chunks {
        h.write(c)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @md5.Hasher::new(simd=true)
      for c in chunks {
        h.write(c)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @core_md5.Md5()
      for c in chunks {
        h.update(c)
      }
      bench_keep_sink.keep(h.finish())
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(full_view.length(), size)
    assert_eq(size % param, 0)
    assert_eq(chunks.length(), size / param)
    assert_eq(expected.length(), 16)
    let mut total = 0
    for i in 0..<chunks.length() {
      total += chunks[i].length()
      if i > 0 {
        assert_eq(
          chunks[i].start_offset(),
          chunks[i - 1].start_offset() + chunks[i - 1].length(),
        )
      }
    }
    assert_eq(total, size)
    assert_eq(@md5.hash(full_view, simd=false), expected)
    assert_eq(@core_md5.sum(full_view), expected)
    let h1 = @md5.Hasher::new(simd=false)
    let h2 = @md5.Hasher::new(simd=true)
    let h3 = @core_md5.Md5()
    for c in chunks {
      h1.write(c)
      h2.write(c)
      h3.update(c)
    }
    assert_eq(h1.digest(), expected)
    assert_eq(h2.digest(), expected)
    assert_eq(h3.finish(), expected)
    assert_eq(h1.digest(), h1.digest())
    assert_eq(h3.finish(), h3.finish())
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
  for idx in 0..<md5_shapes.length() {
    let (workload, size, param) = md5_shapes[idx]
    let seed = idx * 37 + 11
    if workload.has_prefix("stream-") {
      let backing = bench_shape_bytes(size + 32, seed)
      let nchunks = size / param
      let chunks : Array[BytesView] = []
      for c in 0..<nchunks {
        chunks.push(backing[c * param:(c + 1) * param])
      }
      let full_view = backing[0:size]
      for c in stream_shape_cases(idx, workload, size, param, full_view, chunks) {
        out.push(c)
      }
    } else if workload.has_prefix("batch-") {
      let m_len = size / param
      let backing = bench_shape_bytes(size + 64, seed)
      let views : Array[BytesView] = []
      for i in 0..<param {
        views.push(backing[i * m_len:(i + 1) * m_len])
      }
      for c in batch_shape_cases(idx, workload, size, param, views) {
        out.push(c)
      }
    } else {
      let backing = bench_shape_bytes(size + param + 32, seed)
      let view = backing[param:param + size]
      for c in hash_shape_cases(idx, workload, size, param, view) {
        out.push(c)
      }
    }
  }
  out
}

///|
test "md5 benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(md5_shapes.length(), 12)
  assert_eq(md5_expected_hex.length(), 12)
  assert_eq(bench_labels, ["own-scalar", "own-simd", "core"])
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = [
    "hash-empty:own-scalar:0:0", "hash-empty:own-simd:0:0", "hash-empty:core:0:0",
    "hash-64:own-scalar:64:0", "hash-64:own-simd:64:0", "hash-64:core:64:0", "hash-1k:own-scalar:1024:0",
    "hash-1k:own-simd:1024:0", "hash-1k:core:1024:0", "hash-1k-off1:own-scalar:1024:1",
    "hash-1k-off1:own-simd:1024:1", "hash-1k-off1:core:1024:1", "hash-64k:own-scalar:65536:0",
    "hash-64k:own-simd:65536:0", "hash-64k:core:65536:0", "hash-1m:own-scalar:1048576:0",
    "hash-1m:own-simd:1048576:0", "hash-1m:core:1048576:0", "batch-16x64:own-scalar:1024:16",
    "batch-16x64:own-simd:1024:16", "batch-16x64:core:1024:16", "batch-64x64:own-scalar:4096:64",
    "batch-64x64:own-simd:4096:64", "batch-64x64:core:4096:64", "batch-256x64:own-scalar:16384:256",
    "batch-256x64:own-simd:16384:256", "batch-256x64:core:16384:256", "batch-64x1k:own-scalar:65536:64",
    "batch-64x1k:own-simd:65536:64", "batch-64x1k:core:65536:64", "stream-64k:own-scalar:65536:4096",
    "stream-64k:own-simd:65536:4096", "stream-64k:core:65536:4096", "stream-1m:own-scalar:1048576:16384",
    "stream-1m:own-simd:1048576:16384", "stream-1m:core:1048576:16384",
  ]
  let actual_names : Array[String] = []
  for i in 0..<cases.length() {
    let (name, verify, run) = cases[i]
    actual_names.push(name)
    assert_eq(name.split(":").count(), 4)
    assert_true(name == expected_names[i])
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
test "bench md5 public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("MD5_BENCHMARK_REVERSE") == Some("1")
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
