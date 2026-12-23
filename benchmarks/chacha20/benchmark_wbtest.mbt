///|
/// One benchmark case with its prebuilt closure and pre-verified expected bytes.
///
/// Case names have the exact form `<workload>:<implementation>:<size>:<param>`.
struct BenchCase {
  workload : String
  implementation : String
  size : Int32
  param : Int32
  run : () -> Bytes
  expected : Bytes
}

///|
/// Rotates a 32-bit reference word left by a constant nonzero amount.
fn ref_rotl(x : UInt32, n : Int32) -> UInt32 {
  (x << n) | (x >> (32 - n))
}

///|
/// Index-based RFC 8439 quarter round for independent expected values.
fn ref_qr(
  s : FixedArray[UInt32],
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
) -> Unit {
  s[a] = s[a] + s[b]
  s[d] = ref_rotl(s[d] ^ s[a], 16)
  s[c] = s[c] + s[d]
  s[b] = ref_rotl(s[b] ^ s[c], 12)
  s[a] = s[a] + s[b]
  s[d] = ref_rotl(s[d] ^ s[a], 8)
  s[c] = s[c] + s[d]
  s[b] = ref_rotl(s[b] ^ s[c], 7)
}

///|
/// Independent RFC 8439 ChaCha20 block function for expected outputs.
fn ref_block(key : BytesView, counter : UInt32, nonce : BytesView) -> Bytes {
  let st = FixedArray::make(16, 0U)
  st[0] = 0x61707865U
  st[1] = 0x3320646eU
  st[2] = 0x79622d32U
  st[3] = 0x6b206574U
  for i in 0..<8 {
    st[4 + i] = key[i * 4].to_uint() |
      (key[i * 4 + 1].to_uint() << 8) |
      (key[i * 4 + 2].to_uint() << 16) |
      (key[i * 4 + 3].to_uint() << 24)
  }
  st[12] = counter
  for i in 0..<3 {
    st[13 + i] = nonce[i * 4].to_uint() |
      (nonce[i * 4 + 1].to_uint() << 8) |
      (nonce[i * 4 + 2].to_uint() << 16) |
      (nonce[i * 4 + 3].to_uint() << 24)
  }
  let w = FixedArray::make(16, 0U)
  for i in 0..<16 {
    w[i] = st[i]
  }
  for _ in 0..<10 {
    ref_qr(w, 0, 4, 8, 12)
    ref_qr(w, 1, 5, 9, 13)
    ref_qr(w, 2, 6, 10, 14)
    ref_qr(w, 3, 7, 11, 15)
    ref_qr(w, 0, 5, 10, 15)
    ref_qr(w, 1, 6, 11, 12)
    ref_qr(w, 2, 7, 8, 13)
    ref_qr(w, 3, 4, 9, 14)
  }
  let out = FixedArray::make(64, b'\x00')
  for i in 0..<16 {
    let v = w[i] + st[i]
    out[i * 4] = (v & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 3] = ((v >> 24) & 0xFFU).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Independent multi-block reference keystream XOR starting at block `counter`.
fn ref_xor(
  key : BytesView,
  nonce : BytesView,
  counter : UInt32,
  data : BytesView,
) -> Bytes {
  let out = FixedArray::make(data.length(), b'\x00')
  let mut ctr = counter.to_uint64()
  let mut at = 0
  while at < data.length() {
    let ks = ref_block(key, ctr.to_uint(), nonce)
    let end = at + (data.length() - at).min(64)
    for i in at..<end {
      out[i] = data[i] ^ ks[i - at]
    }
    at += 64
    ctr += 1UL
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Infallible wrapper for our pre-keyed `Cipher::xor` on verified inputs.
fn run_own_xor(
  c : @chacha20.Cipher,
  data : BytesView,
  nonce : BytesView,
  counter : UInt32,
  simd : Bool,
) -> Bytes {
  try! c.xor(data, nonce~, counter~, simd~)
}

///|
/// Infallible wrapper for `mooncrypt` pre-keyed `Cipher::xor` on verified inputs.
///
/// Exact upstream call shape: `c.xor(nonce=nonce, data, counter=counter)`.
fn run_mc_xor(
  c : @mooncrypt.Cipher,
  nonce : BytesView,
  data : BytesView,
  counter : UInt32,
) -> Bytes {
  try! c.xor(nonce~, data, counter~)
}

///|
/// Infallible wrapper for `mooncrypt` `Cipher::block(counter, nonce)`.
fn run_mc_block(
  c : @mooncrypt.Cipher,
  counter : UInt32,
  nonce : BytesView,
) -> Bytes {
  try! c.block(counter, nonce)
}

///|
/// Infallible wrapper for `mooncrypt` `Cipher::new(key)` plus `xor` key-setup path.
fn run_mc_setup_xor(
  key : BytesView,
  nonce : BytesView,
  data : BytesView,
  counter : UInt32,
) -> Bytes {
  let c = try! @mooncrypt.Cipher::new(key)
  try! c.xor(nonce~, data, counter~)
}

///|
/// Infallible wrapper for our `Cipher::new(key)` plus `xor` key-setup path.
fn run_own_setup_xor(
  key : BytesView,
  nonce : BytesView,
  data : BytesView,
  counter : UInt32,
  simd : Bool,
) -> Bytes {
  let c = try! @chacha20.Cipher::new(key)
  try! c.xor(data, nonce~, counter~, simd~)
}

///|
/// Benchmark-wide key, nonce, and fixed stream/setup counter (`1U`).
const BENCH_COUNTER : UInt32 = 1U

///|
/// Deterministic 32-byte key shared by all three implementations.
fn bench_key() -> Bytes {
  Bytes::makei(32, i => ((i * 17 + 5) ^ (i << 2)).to_byte())
}

///|
/// Deterministic 12-byte IETF nonce shared by all three implementations.
fn bench_nonce() -> Bytes {
  Bytes::makei(12, i => ((i * 29 + 11) ^ (i >> 1)).to_byte())
}

///|
/// Prepared unaligned-or-aligned input view at `(size, offset)`.
fn input_view(size : Int32, offset : Int32) -> BytesView {
  let storage = Bytes::makei(size + offset + 32, i => {
    ((i * 131 + 7) ^ (i >> 5)).to_byte()
  })
  storage[offset:offset + size]
}

///|
/// Builds all benchmark cases with expected results verified before timing.
///
/// Naming and parameter contract (`<workload>:<implementation>:<size>:<param>`):
/// - `stream` (`Cipher::xor` with prebuilt `Cipher` values outside timing):
///   `<size>` = input view byte length read per call (`64`, `256`, `4096`, `65536`,
///   `1048576`, plus `4096` and `1048576` unaligned cases); `<param>` = input view
///   byte offset (`0` or `1`). `counter` is fixed to `1U` for all adapters. Output
///   `Bytes` of `<size>` bytes is allocated inside every timed call (all three
///   public `xor` APIs allocate fresh output).
/// - `setup-xor` (`Cipher::new(key)` + `xor` inside timed callbacks):
///   `<size>` = input view byte length (`4096` and `1048576`); `<param>` = view
///   offset (`0`). `counter` is fixed to `1U`. All three adapters construct their
///   `Cipher` from `key` inside the timed call so key-parsing setup is symmetric.
/// - `block` (`Cipher::block` with prebuilt `Cipher` values outside timing):
///   `<size>` = 64 (one 64-byte keystream block produced per call); `<param>` = the
///   block counter value used (`0` or `1`). `nonce` is the shared 12-byte view.
///   Latency in `ns` is the natural unit; `GiB/s` derived from `<size>` = 64 bytes
///   is block-generation throughput including per-call output allocation.
///
/// Labels: `own-scalar` (`simd=false`), `own-simd` (`simd=true`), `mooncrypt`.
fn build_cases() -> Array[BenchCase] {
  let key = bench_key()
  let nonce = bench_nonce()
  let own_pre = try! @chacha20.Cipher::new(key)
  let mc_pre = try! @mooncrypt.Cipher::new(key)
  let stream_shapes = [
    (64, 0),
    (256, 0),
    (4096, 0),
    (65536, 0),
    (1048576, 0),
    (4096, 1),
    (1048576, 1),
  ]
  let setup_shapes = [(4096, 0), (1048576, 0)]
  let block_counters : Array[Int32] = [0, 1]
  let cases : Array[BenchCase] = []
  for (size, offset) in stream_shapes {
    let data = input_view(size, offset)
    let expected = ref_xor(key, nonce, BENCH_COUNTER, data)
    cases.push({
      workload: "stream",
      implementation: "own-scalar",
      size,
      param: offset,
      run: () => run_own_xor(own_pre, data, nonce, BENCH_COUNTER, false),
      expected,
    })
    cases.push({
      workload: "stream",
      implementation: "own-simd",
      size,
      param: offset,
      run: () => run_own_xor(own_pre, data, nonce, BENCH_COUNTER, true),
      expected,
    })
    cases.push({
      workload: "stream",
      implementation: "mooncrypt",
      size,
      param: offset,
      run: () => run_mc_xor(mc_pre, nonce, data, BENCH_COUNTER),
      expected,
    })
  }
  for (size, offset) in setup_shapes {
    let data = input_view(size, offset)
    let expected = ref_xor(key, nonce, BENCH_COUNTER, data)
    cases.push({
      workload: "setup-xor",
      implementation: "own-scalar",
      size,
      param: offset,
      run: () => run_own_setup_xor(key, nonce, data, BENCH_COUNTER, false),
      expected,
    })
    cases.push({
      workload: "setup-xor",
      implementation: "own-simd",
      size,
      param: offset,
      run: () => run_own_setup_xor(key, nonce, data, BENCH_COUNTER, true),
      expected,
    })
    cases.push({
      workload: "setup-xor",
      implementation: "mooncrypt",
      size,
      param: offset,
      run: () => run_mc_setup_xor(key, nonce, data, BENCH_COUNTER),
      expected,
    })
  }
  for cparam in block_counters {
    let counter = cparam.reinterpret_as_uint()
    let expected = ref_block(key, counter, nonce)
    cases.push({
      workload: "block",
      implementation: "own-scalar",
      size: 64,
      param: cparam,
      run: () => try! own_pre.block(counter, nonce~, simd=false),
      expected,
    })
    cases.push({
      workload: "block",
      implementation: "own-simd",
      size: 64,
      param: cparam,
      run: () => try! own_pre.block(counter, nonce~, simd=true),
      expected,
    })
    cases.push({
      workload: "block",
      implementation: "mooncrypt",
      size: 64,
      param: cparam,
      run: () => run_mc_block(mc_pre, counter, nonce),
      expected,
    })
  }
  cases
}

///|
/// Verifies unique case names and exact expected results for every adapter.
fn verify_cases(cases : Array[BenchCase]) -> Unit raise {
  assert_eq(cases.length(), 33)
  let names : Array[String] = []
  for c in cases {
    let name = "\{c.workload}:\{c.implementation}:\{c.size}:\{c.param}"
    assert_true(names.search_by(x => x == name) is None)
    names.push(name)
    assert_eq((c.run)(), c.expected)
  }
}

///|
test "chacha20 benchmark adapters agree on benchmark workloads" {
  verify_cases(build_cases())
}

///|
test "bench chacha20 public APIs against mooncrypt" (bench : @bench.T) {
  // Set CHACHA20_BENCHMARK_REVERSE=1 to iterate cases in reversed order so
  // reversed-order runs can detect systematic measurement-order drift.
  let reversed = @env.get_env_var("CHACHA20_BENCHMARK_REVERSE") == Some("1")
  let cases = build_cases()
  try! verify_cases(cases)
  for i in 0..<cases.length() {
    let idx = if reversed { cases.length() - i - 1 } else { i }
    let c = cases[idx]
    let name = "\{c.workload}:\{c.implementation}:\{c.size}:\{c.param}"
    bench.bench(name~, () => bench.keep((c.run)()))
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
