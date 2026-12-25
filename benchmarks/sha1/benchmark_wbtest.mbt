// SHA-1 benchmarks: justjavac/sha1 vs moonbitlang/core/crypto/sha1.
//
// Case name contract: `<workload>:<implementation>:<size>:<param>` with labels in
// forward order `own-scalar` (`simd=false`), `own-simd` (`simd=true`), `core`
// (`@core_sha1`). Exactly 36 cases = 12 `sha1_shapes` triples x 3 labels.
// - `hash-*`: `<size>` is view byte length and `<param>` is view byte offset (`0`
//   or `1`) inside prebuilt backing `Bytes` (`backing[param:param + size]`).
// - `batch-*`: `<size>` is total byte count across all messages and `<param>` is
//   message count `N` (`size / param` bytes per message; `size % param == 0`).
// - `stream-*`: `<size>` is total byte count and `<param>` is pre-sliced write
//   chunk byte size (`4096` or `16384`, each dividing `size`). Each timed call
//   constructs a fresh hasher inside timing, writes all chunks, and finalizes
//   non-consumingly (`digest()` for ours, `finish()` for core).
// - Set `SHA1_BENCHMARK_REVERSE=1` to iterate cases in reverse order (names
//   unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
/// `verify` runs outside timing; `run` is non-raising and keeps its result.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (keeps results observable without DCE;
/// `Bench::keep` writes only `_storage` and never touches summary buffers).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Decodes one lowercase or uppercase ASCII hex code unit into `0..15`.
fn bench_hex_digit(c : Char) -> Int32 {
  match c {
    '0'..<='9' => c.to_int() - '0'.to_int()
    'a'..<='f' => c.to_int() - 'a'.to_int() + 10
    'A'..<='F' => c.to_int() - 'A'.to_int() + 10
    _ => abort("invalid hex digit in sha1 benchmark expected digest")
  }
}

///|
/// Decodes an even-length ASCII hex string into freshly allocated `Bytes`.
fn bench_unhex(s : String) -> Bytes {
  let out : Array[Byte] = []
  let mut hi = 0
  let mut have_hi = false
  for c in s {
    let d = bench_hex_digit(c)
    if have_hi {
      out.push(((hi << 4) | d).to_byte())
      have_hi = false
    } else {
      hi = d
      have_hi = true
    }
  }
  Bytes::from_array(out)
}

///|
/// Closed-form deterministic benchmark byte `i` for `seed` (no overflow for
/// benchmark sizes: `i <= 1048640` so `i * 131 < 2^31`; mirrors Python generator).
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
/// Reference batch adapter over core `@core_sha1.sum`: allocates a fresh
/// `Array[Bytes]` and calls `sum` per message view inside timing.
fn core_sha1_batch(views : Array[BytesView]) -> Array[Bytes] {
  Array::makei(views.length(), i => @core_sha1.sum(views[i]))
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
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(@sha1.hash(view, simd=false)),
    () => bench_keep_sink.keep(@sha1.hash(view, simd=true)),
    () => bench_keep_sink.keep(@core_sha1.sum(view)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    let expected = bench_unhex(sha1_expected_hex[idx])
    assert_eq(expected.length(), 20)
    let r1 = @sha1.hash(view, simd=false)
    let r2 = @sha1.hash(view, simd=true)
    let r3 = @core_sha1.sum(view)
    assert_eq(r1.length(), 20)
    assert_eq(r2.length(), 20)
    assert_eq(r3.length(), 20)
    assert_eq(r1, expected)
    assert_eq(r2, expected)
    assert_eq(r3, expected)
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
/// `batch_slot` indexes `sha1_batch_expected_hex` (`0..<4`).
fn batch_shape_cases(
  batch_slot : Int32,
  workload : String,
  size : Int32,
  param : Int32,
  views : Array[BytesView],
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(@sha1.hash_many(views, simd=false)),
    () => bench_keep_sink.keep(@sha1.hash_many(views, simd=true)),
    () => bench_keep_sink.keep(core_sha1_batch(views)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(size % param, 0)
    assert_eq(views.length(), param)
    assert_true(
      batch_slot >= 0 && batch_slot < sha1_batch_expected_hex.length(),
    )
    let exp_list = sha1_batch_expected_hex[batch_slot]
    assert_eq(exp_list.length(), param)
    let m_len = size / param
    let mut total = 0
    for v in views {
      assert_eq(v.length(), m_len)
      total += v.length()
    }
    assert_eq(total, size)
    let r1 = @sha1.hash_many(views, simd=false)
    let r2 = @sha1.hash_many(views, simd=true)
    let r3 = core_sha1_batch(views)
    assert_eq(r1.length(), param)
    assert_eq(r2.length(), param)
    assert_eq(r3.length(), param)
    for j in 0..<param {
      let want = bench_unhex(exp_list[j])
      assert_eq(want.length(), 20)
      assert_eq(r1[j], want)
      assert_eq(r2[j], want)
      assert_eq(r3[j], want)
      assert_eq(r1[j], @sha1.hash(views[j], simd=false))
      assert_eq(r3[j], @core_sha1.sum(views[j]))
    }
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
/// Each timed `run` constructs a fresh hasher inside timing, writes all
/// pre-sliced `chunks`, and calls non-consuming `digest()` / `finish()`.
fn stream_shape_cases(
  idx : Int32,
  workload : String,
  size : Int32,
  param : Int32,
  full_view : BytesView,
  chunks : Array[BytesView],
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => {
      let h = @sha1.Hasher::new(simd=false)
      for chunk in chunks {
        h.write(chunk)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @sha1.Hasher::new(simd=true)
      for chunk in chunks {
        h.write(chunk)
      }
      bench_keep_sink.keep(h.digest())
    },
    () => {
      let h = @core_sha1.Sha1()
      for chunk in chunks {
        h.update(chunk)
      }
      bench_keep_sink.keep(h.finish())
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(full_view.length(), size)
    assert_eq(size % param, 0)
    assert_eq(chunks.length(), size / param)
    let mut total = 0
    for chunk in chunks {
      assert_eq(chunk.length(), param)
      total += chunk.length()
    }
    assert_eq(total, size)
    let expected = bench_unhex(sha1_expected_hex[idx])
    assert_eq(expected.length(), 20)
    assert_eq(@sha1.hash(full_view, simd=false), expected)
    assert_eq(@sha1.hash(full_view, simd=true), expected)
    assert_eq(@core_sha1.sum(full_view), expected)
    let h1 = @sha1.Hasher::new(simd=false)
    let h2 = @sha1.Hasher::new(simd=true)
    let h3 = @core_sha1.Sha1()
    for chunk in chunks {
      h1.write(chunk)
      h2.write(chunk)
      h3.update(chunk)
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
/// Deterministic inputs and pre-sliced `BytesView` chunks/views are prepared
/// outside timing and captured by closures.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  let mut batch_slot = 0
  for idx in 0..<sha1_shapes.length() {
    let (workload, size, param) = sha1_shapes[idx]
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
      if size % param != 0 {
        abort("batch size must be a multiple of message count")
      }
      let m_len = size / param
      let backing = bench_shape_bytes(size + 64, seed)
      let views : Array[BytesView] = []
      for i in 0..<param {
        views.push(backing[i * m_len:(i + 1) * m_len])
      }
      for c in batch_shape_cases(batch_slot, workload, size, param, views) {
        out.push(c)
      }
      batch_slot += 1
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
test "sha1 benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(sha1_shapes.length(), 12)
  assert_eq(bench_labels, ["own-scalar", "own-simd", "core"])
  assert_eq(sha1_expected_hex.length(), 12)
  assert_eq(sha1_batch_expected_hex.length(), 4)
  assert_eq(sha1_expected_names.length(), 36)
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  for i in 0..<cases.length() {
    let (name, verify, run) = cases[i]
    assert_eq(name, sha1_expected_names[i])
    assert_eq(name.split(":").count(), 4)
    verify()
    run()
    for j in (i + 1)..<cases.length() {
      let (other_name, _, _) = cases[j]
      assert_true(name != other_name)
    }
  }
}

///|
test "bench sha1 public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("SHA1_BENCHMARK_REVERSE") == Some("1")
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
