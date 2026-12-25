// Benchmarks: justjavac/bitunpack vs superbigcup325/colenc/primitives bit_unpack.
//
// Case names are `<workload>:<label>:<size>:<param>` with `<size>` = `count` and
// `<param>` = `bit_width`. Forward labels: `own-scalar` (`simd=false`), `own-simd`
// (`simd=true`), `colenc` (`@colp.bit_unpack`). Timed callbacks allocate only the
// fresh output `Array[Int64]` for all three labels (inputs and views are prepared
// outside timing) and keep results via `bench_keep_sink`. Set
// `BITUNPACK_BENCHMARK_REVERSE=1` to iterate cases in reverse order (names unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (keeps results observable without DCE).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples (`size` = count, `param` = bit_width).
let bitunpack_shapes : Array[(String, Int32, Int32)] = [
  ("unpack", 64, 12),
  ("unpack", 64, 31),
  ("unpack", 4096, 1),
  ("unpack", 4096, 8),
  ("unpack", 16384, 12),
  ("unpack", 16384, 17),
  ("unpack", 16384, 24),
  ("unpack", 16384, 32),
  ("unpack", 65536, 10),
  ("unpack", 65536, 21),
  ("unpack", 262144, 13),
  ("unpack", 262144, 32),
]

///|
/// Implementation labels in exact forward order shared by all 12 shapes.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "colenc"]

///|
/// Caller value ceiling `cap` passed identically to ours and `colenc`
/// (equals `colenc` `DEFAULT_MAX_VALUES` = 16,777,216 and our default).
let bench_max_values : Int32 = 16777216

///|
/// Python `hashlib.sha256` digests of canonical 8-byte little-endian expected
/// unpacked `Int64` values for the 12 shapes (verified by offline audit script).
let bitunpack_expected_sha256 : Array[String] = [
  "6b766bedb908b4cc3d67f3edc06255d00eda870b958b490b2a3ce4c0168e1a08", "1a78c90ba881adcd5786704fbaef3408ba79c8686d894e35e1fc9e53ed5297e1",
  "c190b6a1f0e2bc473009877b0210fc04979971c8cad220d600c9a8eebb7ccdd4", "8060f3b7059a279e65156f51b83f781c5459178654cd96c6d751124c86c1e18d",
  "4ab979a7261141cc7f51d278803905445539e388c4bba9968de8de75d3a4dcb4", "a4e267046c4f8292745ba7d0e09dcf7b730096e300806bec8efc5153825cdb94",
  "44c62067c76ac313d1128ddc841992a542581161480d821c792dbebfa77fd348", "d77af694d4d8759d65b94e8a4c4a78a6bc16f19f0148531f93322240cab13992",
  "1eb64b7ee7c4ab6d02bebe1a80f97c4794918f7877018382d3219c8ef9f42aae", "e2c5ceb3e5d54fad4fc5dc1c0024697b8831b239c3980f0ecef31cb1b412452c",
  "e105470d27ce1948107b0e8d1a87d5e52af3033df482e3b91f958a798823524d", "5b3c1c6787a22d04aa54aefee96d4120f5feafafc9e5dfd4be28631c5cfaf799",
]

///|
/// Decodes one lowercase ASCII hex digit code unit into integer value `0..15`.
fn bench_hex_digit(c : UInt16) -> Int32 {
  let v = c.to_int()
  if v >= 97 {
    v - 87
  } else {
    v - 48
  }
}

///|
/// Decodes an even-length lowercase hex string into freshly allocated `Bytes`.
fn bench_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (bench_hex_digit(s[i * 2]) << 4) | bench_hex_digit(s[i * 2 + 1])
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Group seed formula (wrapping `UInt32` arithmetic mirrored by Python generator).
fn bench_group_seed(idx : Int32, count : Int32) -> UInt32 {
  0x243F6A88U ^
  ((idx.reinterpret_as_uint() + 1U) * 0x9E3779B9U) ^
  (count.reinterpret_as_uint() * 0x85EBCA6BU)
}

///|
/// Closed-form deterministic unsigned value at position `i` for `width` bits
/// (`1..=32`, wrapping `UInt32` avalanche mirrored exactly by Python).
fn bench_value_at(i : Int32, width : Int32, seed : UInt32) -> Int64 {
  let mask = (1UL << width) - 1UL
  let mut z = i.reinterpret_as_uint() * 0x9E3779B1U + seed
  z = (z ^ (z >> 16)) * 0x85EBCA77U
  z = (z ^ (z >> 13)) * 0xC2B2AE3DU
  z = z ^ (z >> 16)
  (z.to_uint64() & mask).reinterpret_as_int64()
}

///|
/// Packs `count` closed-form values LSB-first into an exact-length `Bytes`
/// (`ceil(count * width / 8)` bytes) outside timing. Uses a `UInt64` accumulator
/// flushing whole bytes (`filled` stays `< 40` bits so no word overflow).
fn make_packed_fixture(count : Int32, width : Int32, seed : UInt32) -> Bytes {
  let need = ((count.to_int64() * width.to_int64() + 7L) / 8L).to_int()
  let out = FixedArray::make(need, b'\x00')
  if width == 0 || count == 0 {
    return out.unsafe_reinterpret_as_bytes()
  }
  let mask = (1UL << width) - 1UL
  let mut pending = 0UL
  let mut filled = 0
  let mut wpos = 0
  for i in 0..<count {
    let v = bench_value_at(i, width, seed).reinterpret_as_uint64() & mask
    pending = pending | (v << filled)
    filled += width
    while filled >= 8 {
      out.unsafe_set(wpos, (pending & 0xFFUL).to_byte())
      wpos += 1
      pending = pending >> 8
      filled -= 8
    }
  }
  if filled > 0 {
    out.unsafe_set(wpos, (pending & 0xFFUL).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the 3 adapter cases for one shape in forward label order.
/// Every timed callback allocates a fresh `Array[Int64]` via the public API.
fn unpack_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  view : BytesView,
  packed_len : Int32,
  seed : UInt32,
  expected_digest : Bytes,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => {
      bench_keep_sink.keep(
        try! @bitunpack.unpack(
          view,
          param,
          size,
          max_values=bench_max_values,
          simd=false,
        ),
      )
    },
    () => {
      bench_keep_sink.keep(
        try! @bitunpack.unpack(
          view,
          param,
          size,
          max_values=bench_max_values,
          simd=true,
        ),
      )
    },
    () => {
      bench_keep_sink.keep(
        try! @colp.bit_unpack(view, param, size, max_values=bench_max_values),
      )
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    assert_eq(view.start_offset(), 0)
    assert_eq(view.length(), packed_len)
    assert_eq(
      packed_len,
      ((size.to_int64() * param.to_int64() + 7L) / 8L).to_int(),
    )
    assert_eq(expected_digest.length(), 32)
    let rs = try! @bitunpack.unpack(
      view,
      param,
      size,
      max_values=bench_max_values,
      simd=false,
    )
    let rv = try! @bitunpack.unpack(
      view,
      param,
      size,
      max_values=bench_max_values,
      simd=true,
    )
    let rm = try! @colp.bit_unpack(
      view,
      param,
      size,
      max_values=bench_max_values,
    )
    assert_eq(rs.length(), size)
    assert_eq(rv.length(), size)
    assert_eq(rm.length(), size)
    assert_eq(rs, rv)
    assert_eq(rs, rm)
    let digest_input = FixedArray::make(size * 8, b'\x00')
    for j in 0..<size {
      let want_v = bench_value_at(j, param, seed)
      assert_eq(rs[j], want_v)
      let u = want_v.reinterpret_as_uint64()
      digest_input.unsafe_write_uint32_le(j * 8, (u & 0xFFFFFFFFUL).to_uint())
      digest_input.unsafe_write_uint32_le(j * 8 + 4, (u >> 32).to_uint())
    }
    let digest_bytes = digest_input.unsafe_reinterpret_as_bytes()
    let digest_view : BytesView = digest_bytes[0:size * 8]
    assert_eq(@core_sha256.sum256(digest_view), expected_digest)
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
/// Packed input bytes and `BytesView` slices (view offset 0) are prebuilt once
/// per group outside timing and shared across the 3 labels.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  for idx in 0..<bitunpack_shapes.length() {
    let (workload, size, param) = bitunpack_shapes[idx]
    let seed = bench_group_seed(idx, size)
    let backing = make_packed_fixture(size, param, seed)
    let need = ((size.to_int64() * param.to_int64() + 7L) / 8L).to_int()
    let view : BytesView = backing[0:need]
    let expected_digest = bench_unhex(bitunpack_expected_sha256[idx])
    for
      c in unpack_shape_cases(
        workload, size, param, view, need, seed, expected_digest,
      ) {
      out.push(c)
    }
  }
  out
}

///|
test "bitunpack benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(bitunpack_shapes.length(), 12)
  assert_eq(bench_labels, ["own-scalar", "own-simd", "colenc"])
  assert_eq(bitunpack_expected_sha256.length(), 12)
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = [
    "unpack:own-scalar:64:12", "unpack:own-simd:64:12", "unpack:colenc:64:12", "unpack:own-scalar:64:31",
    "unpack:own-simd:64:31", "unpack:colenc:64:31", "unpack:own-scalar:4096:1", "unpack:own-simd:4096:1",
    "unpack:colenc:4096:1", "unpack:own-scalar:4096:8", "unpack:own-simd:4096:8",
    "unpack:colenc:4096:8", "unpack:own-scalar:16384:12", "unpack:own-simd:16384:12",
    "unpack:colenc:16384:12", "unpack:own-scalar:16384:17", "unpack:own-simd:16384:17",
    "unpack:colenc:16384:17", "unpack:own-scalar:16384:24", "unpack:own-simd:16384:24",
    "unpack:colenc:16384:24", "unpack:own-scalar:16384:32", "unpack:own-simd:16384:32",
    "unpack:colenc:16384:32", "unpack:own-scalar:65536:10", "unpack:own-simd:65536:10",
    "unpack:colenc:65536:10", "unpack:own-scalar:65536:21", "unpack:own-simd:65536:21",
    "unpack:colenc:65536:21", "unpack:own-scalar:262144:13", "unpack:own-simd:262144:13",
    "unpack:colenc:262144:13", "unpack:own-scalar:262144:32", "unpack:own-simd:262144:32",
    "unpack:colenc:262144:32",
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
test "bench bitunpack public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("BITUNPACK_BENCHMARK_REVERSE") == Some("1")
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
