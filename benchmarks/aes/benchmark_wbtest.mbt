// AES benchmarks: justjavac/aes vs moonbitstack/mooncrypt (cipher/aes + cipher/mode).
//
// Case name contract: `<workload>:<implementation>:<size>:<param>`.
// Labels in forward order: `own-scalar` (`simd=false`), `own-simd` (`simd=true`),
// `mooncrypt` (`@mc_aes.Cipher` CT64 bitsliced core and `@mc_mode.Ctr` mode).
// `<size>` is input view byte length and `<param>` is input view byte offset
// (`0` or `1`) inside prebuilt backing `Bytes` for every shape in `aes_shapes`.
//
// Timing symmetry notes:
// - All `Cipher` key schedules (ours and `mooncrypt`) are prebuilt outside timing.
// - For `ctr-*`, `mooncrypt` `Ctr` is stateful (`apply` mutates its counter and
//   leftover keystream buffer), so each timed `run` constructs a fresh
//   `Ctr::new(mc_c, iv_view)` inside the callback and calls `apply(view)` so every
//   call starts at the same `iv`. This includes `Ctr::new` counter/stream array
//   allocation and copy inside the timer for `mooncrypt`.
// - Our `ctr_xor` is stateless: local counter words are initialized from `iv`
//   inside the method call on every invocation (inside the timer), and the output
//   `Bytes` is freshly allocated inside the timer. `simd` setting of each prebuilt
//   `Cipher` selects its scalar vs `V128` keystream kernel on `native`/`wasm`.
// - All `run` closures are non-raising and keep their result via `bench_keep_sink`.
// - Set `AES_BENCHMARK_REVERSE=1` to iterate cases in reverse order (names unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (stores values so DCE cannot remove work).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples from `_build/plans_batch6/aes.md`.
let aes_shapes : Array[(String, Int32, Int32)] = [
  ("ecb128-enc-64", 64, 0),
  ("ecb128-enc-64k", 65536, 0),
  ("ecb128-enc-1m", 1048576, 0),
  ("ecb128-enc-4k-off1", 4096, 1),
  ("ecb128-dec-64k", 65536, 0),
  ("ecb128-dec-1m", 1048576, 0),
  ("ecb256-enc-64k", 65536, 0),
  ("ecb256-enc-1m", 1048576, 0),
  ("ctr128-4k", 4096, 0),
  ("ctr128-64k-off1", 65536, 1),
  ("ctr256-1m", 1048576, 0),
  ("ctr128-partial", 65537, 0),
]

///|
/// Implementation labels in exact forward order shared by all 12 shapes.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "mooncrypt"]

///|
/// Builds deterministic benchmark bytes with a fresh 32-bit LCG state per call.
fn bench_input_bytes(n : Int32, seed : UInt32) -> Bytes {
  let mut st = seed
  Bytes::makei(n, _ => {
    st = st * 1664525U + 1013904223U
    ((st >> 24) & 0xFFU).to_byte()
  })
}

///|
/// Builds the 3 ECB encryption cases for one shape in forward label order.
fn ecb_enc_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  view : BytesView,
  c_own_s : @aes.Cipher,
  c_own_v : @aes.Cipher,
  mc_c : @mc_aes.Cipher,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(try! c_own_s.encrypt_blocks(view)),
    () => bench_keep_sink.keep(try! c_own_v.encrypt_blocks(view)),
    () => bench_keep_sink.keep(mc_c.encrypt_blocks(view)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    let ms = mc_c.encrypt_blocks(view)
    let ds = try! c_own_s.encrypt_blocks(view)
    let dv = try! c_own_v.encrypt_blocks(view)
    assert_eq(ds.length(), size)
    assert_eq(ds, ms)
    assert_eq(dv, ms)
    assert_eq(try! c_own_s.decrypt_blocks(ds), view.to_owned())
    assert_eq(try! c_own_v.decrypt_blocks(dv), view.to_owned())
    assert_eq(mc_c.decrypt_blocks(ms), view.to_owned())
  }
  let out : Array[BenchCase] = []
  for i in 0..<bench_labels.length() {
    let name = "\{workload}:\{bench_labels[i]}:\{size}:\{param}"
    out.push((name, verify, runs[i]))
  }
  out
}

///|
/// Builds the 3 ECB decryption cases for one shape in forward label order.
/// `orig_plain` is the prebuilt original plaintext and `view` holds ciphertext.
fn ecb_dec_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  view : BytesView,
  orig_plain : Bytes,
  c_own_s : @aes.Cipher,
  c_own_v : @aes.Cipher,
  mc_c : @mc_aes.Cipher,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(try! c_own_s.decrypt_blocks(view)),
    () => bench_keep_sink.keep(try! c_own_v.decrypt_blocks(view)),
    () => bench_keep_sink.keep(mc_c.decrypt_blocks(view)),
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    assert_eq(orig_plain.length(), size)
    let ms = mc_c.decrypt_blocks(view)
    let ds = try! c_own_s.decrypt_blocks(view)
    let dv = try! c_own_v.decrypt_blocks(view)
    assert_eq(ds, orig_plain)
    assert_eq(dv, orig_plain)
    assert_eq(ms, orig_plain)
    assert_eq(ds.length(), size)
  }
  let out : Array[BenchCase] = []
  for i in 0..<bench_labels.length() {
    let name = "\{workload}:\{bench_labels[i]}:\{size}:\{param}"
    out.push((name, verify, runs[i]))
  }
  out
}

///|
/// Builds the 3 AES-CTR cases for one shape in forward label order.
/// `iv_view` is the fixed 16-byte IV; `mooncrypt` creates a fresh `Ctr` inside `run`.
fn ctr_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  view : BytesView,
  iv_view : BytesView,
  c_own_s : @aes.Cipher,
  c_own_v : @aes.Cipher,
  mc_c : @mc_aes.Cipher,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => bench_keep_sink.keep(try! c_own_s.ctr_xor(iv_view, view)),
    () => bench_keep_sink.keep(try! c_own_v.ctr_xor(iv_view, view)),
    () => {
      let ctr = try! @mc_mode.Ctr::new(mc_c, iv_view)
      bench_keep_sink.keep(ctr.apply(view))
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    assert_eq(iv_view.length(), 16)
    let mc_ctr = try! @mc_mode.Ctr::new(mc_c, iv_view)
    let ms = mc_ctr.apply(view)
    let ds = try! c_own_s.ctr_xor(iv_view, view)
    let dv = try! c_own_v.ctr_xor(iv_view, view)
    assert_eq(ds.length(), size)
    assert_eq(dv.length(), size)
    assert_eq(ms.length(), size)
    assert_eq(ds, ms)
    assert_eq(dv, ms)
    assert_eq(try! c_own_s.ctr_xor(iv_view, ds), view.to_owned())
  }
  let out : Array[BenchCase] = []
  for i in 0..<bench_labels.length() {
    let name = "\{workload}:\{bench_labels[i]}:\{size}:\{param}"
    out.push((name, verify, runs[i]))
  }
  out
}

///|
/// Collects all 12 shapes x 3 labels = 36 cases in forward shape/label order.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  for idx in 0..<aes_shapes.length() {
    let (workload, size, param) = aes_shapes[idx]
    let klen = if workload.contains("256") { 32 } else { 16 }
    let key_bytes = bench_input_bytes(
      klen,
      0xAE5000U + idx.reinterpret_as_uint() * 7919U,
    )
    let c_own_s = try! @aes.Cipher::new(key_bytes[:], simd=false)
    let c_own_v = try! @aes.Cipher::new(key_bytes[:], simd=true)
    let mc_c = try! @mc_aes.Cipher::new(key_bytes[:])
    let seed = 0xB16B00B5U + idx.reinterpret_as_uint() * 104729U
    if workload.has_prefix("ctr") {
      let backing = bench_input_bytes(size + param + 64, seed)
      let view = backing[param:param + size]
      let iv_bytes = bench_input_bytes(16, seed ^ 0xF0F0F0F0U)
      let cases = ctr_shape_cases(
        workload,
        size,
        param,
        view,
        iv_bytes[:],
        c_own_s,
        c_own_v,
        mc_c,
      )
      for c in cases {
        out.push(c)
      }
    } else if workload.contains("-dec-") {
      let plain = bench_input_bytes(size, seed ^ 0x13572468U)
      let ct_full = try! c_own_s.encrypt_blocks(plain)
      let backing = FixedArray::make(size + param + 64, b'\xA5')
      backing.blit_from_bytes(param, ct_full, 0, size)
      let bbytes : Bytes = backing.unsafe_reinterpret_as_bytes()
      let view = bbytes[param:param + size]
      let cases = ecb_dec_shape_cases(
        workload, size, param, view, plain, c_own_s, c_own_v, mc_c,
      )
      for c in cases {
        out.push(c)
      }
    } else {
      let backing = bench_input_bytes(size + param + 64, seed)
      let view = backing[param:param + size]
      let cases = ecb_enc_shape_cases(
        workload, size, param, view, c_own_s, c_own_v, mc_c,
      )
      for c in cases {
        out.push(c)
      }
    }
  }
  out
}

///|
test "aes benchmark inventory has exact 36 unique verified cases in plan order" {
  assert_eq(aes_shapes.length(), 12)
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = []
  for (workload, size, param) in aes_shapes {
    for label in bench_labels {
      expected_names.push("\{workload}:\{label}:\{size}:\{param}")
    }
  }
  assert_eq(expected_names.length(), 36)
  for i in 0..<cases.length() {
    let (name, verify, run) = cases[i]
    assert_eq(name, expected_names[i])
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
test "bench aes public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("AES_BENCHMARK_REVERSE") == Some("1")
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
