// ChaCha20-Poly1305 AEAD benchmarks: justjavac/chachapoly vs mooncrypt.
//
// Case name contract: `<workload>:<label>:<size>:<param>` with forward labels
// `own-scalar` (`simd=false`), `own-simd` (`simd=true`), `mooncrypt`.
// `<size>` is original plaintext byte length: for `seal-*` the input `plain` view
// has length `<size>` and `seal` returns `<size> + 16` bytes (`ciphertext || tag`);
// for `open-*` the pre-sealed input `cipher` view has length `<size> + 16` and `open`
// returns `<size>` plaintext bytes. `<param>` is the input view byte offset inside
// its backing `Bytes` (`0` or `1`). AAD is 13 bytes for `*-aad13-4k` and empty
// otherwise. Prebuilt `ChaChaPoly` instances for all three labels are constructed
// outside timing and are stateless across calls. `open-*` inputs are pre-sealed
// outside timing and verified outside timing. Set `CHACHAPOLY_BENCHMARK_REVERSE=1`
// to iterate cases in reverse order (names unchanged).

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Dedicated keep sink for timed closures (keeps results observable without DCE).
let bench_keep_sink : @bench.T = @bench.Bench()

///|
/// Exact 12 `(workload, size, param)` triples from `chachapoly_shapes.json`.
let chachapoly_shapes : Array[(String, Int32, Int32)] = [
  ("seal-empty", 0, 0),
  ("seal-64", 64, 0),
  ("seal-1k", 1024, 0),
  ("seal-4k-off1", 4096, 1),
  ("seal-64k", 65536, 0),
  ("seal-1m", 1048576, 0),
  ("seal-aad13-4k", 4096, 0),
  ("open-empty", 0, 0),
  ("open-64", 64, 0),
  ("open-1k", 1024, 0),
  ("open-64k", 65536, 0),
  ("open-aad13-4k", 4096, 1),
]

///|
/// Implementation labels in exact forward order shared by all 12 shapes.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "mooncrypt"]

///|
/// Python RFC 8439 oracle expected `SHA-256(seal_output)` hex for the 12 shapes.
let chachapoly_expected_seal_sha256 : Array[String] = [
  "973aecb5d6c0e0ab55d4665e758d72dff118afd257237b07463c209b34d16540", "a70568018982dbe1a0c0956b4d966782f757e5146e5c3a0b8778a2725a851bb0",
  "dd0f0877f90368a74b4abacb3ce07aa4652124af78f414be9cfa0694e9d8feab", "0e6460c4e300934edbf9440564f38de259b5e4574d9f7174520720c7b75799c9",
  "a070a05fac1ab264b0801edd5c91547b1138d3ece5dcbe20c3c1c32dc0ae47cd", "77591c0ae2450d3f0ab8bda0b4bca6825dcd92333db09e99f03039b599563f72",
  "c7eee3b7e1b15ed7ad1c6a1ae07d96cdbf3f1d512988c48136c70540d8d41994", "973aecb5d6c0e0ab55d4665e758d72dff118afd257237b07463c209b34d16540",
  "3f4bb57a35a74a16ab302475d2fc9925901fec745168576a1a0e1ccc9f975516", "28056fa711aa29d8db4d0034e956ec5c3f3a6040d4492b8b95c2f82b866eabe4",
  "05e7319195d0bf61e158bd8dd9eb68a5268b121d6a38b99e0279591c43834e72", "95cfe482179afd38d3eb367af585e701e631684578e3a766ec1630f3b963ed66",
]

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
/// Builds the fixed deterministic 32-byte benchmark key (matches Python `key_byte`).
fn make_bench_key() -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  for i in 0..<32 {
    out[i] = ((i * 73 + 41 + i % 5 * 19) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the fixed deterministic 12-byte benchmark nonce (matches Python).
fn make_bench_nonce() -> Bytes {
  let out = FixedArray::make(12, b'\x00')
  for i in 0..<12 {
    out[i] = ((i * 41 + 7) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds the fixed deterministic 13-byte benchmark AAD (matches Python).
fn make_bench_aad13() -> Bytes {
  let out = FixedArray::make(13, b'\x00')
  for i in 0..<13 {
    out[i] = ((i * 29 + 11) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds deterministic backing bytes matching Python `backing_byte(i, seed)`.
fn make_bench_backing(n : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out[i] = ((i * 131 + i / 11 + seed * 17 + i % 64 * 3) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Non-raising predicate returning `true` iff the action raises an error.
fn bench_call_raises(f : () -> Unit raise) -> Bool {
  try {
    f()
    false
  } catch {
    _ => true
  }
}

///|
/// Verifies official RFC 8439 section 2.8.2 vector equality outside timing.
fn verify_rfc_8439_vector() -> Unit raise {
  let key = bench_unhex(
    "808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f",
  )
  let nonce = bench_unhex("070000004041424344454647")
  let aad = bench_unhex("50515253c0c1c2c3c4c5c6c7")
  let plain = bench_unhex(
    "4c616469657320616e642047656e746c656d656e206f662074686520636c617373206f66202739393a204966204920636f756c64206f6666657220796f75206f6e6c79206f6e652074697020666f7220746865206675747572652c2073756e73637265656e20776f756c642062652069742e",
  )
  let expected = bench_unhex(
    "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b61161ae10b594f09e26a7e902ecbd0600691",
  )
  let cs = try! @chachapoly.ChaChaPoly::new(key, simd=false)
  let cv = try! @chachapoly.ChaChaPoly::new(key, simd=true)
  let cm = try! @mc_cp.ChaChaPoly::new(key)
  assert_eq(try! cs.seal(nonce, plain, aad~), expected)
  assert_eq(try! cv.seal(nonce, plain, aad~), expected)
  assert_eq(cm.seal(nonce~, plain~, aad~), expected)
  assert_eq(try! cs.open(nonce, expected, aad~), plain)
  assert_eq(try! cm.open(nonce~, cipher=expected, aad~), plain)
}

///|
/// Builds the 3 adapter cases for one `seal-*` shape in forward label order.
fn seal_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  nonce_view : BytesView,
  view : BytesView,
  aad_view : BytesView,
  c_own_s : @chachapoly.ChaChaPoly,
  c_own_v : @chachapoly.ChaChaPoly,
  c_mc : @mc_cp.ChaChaPoly,
  expected_sha : Bytes,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => {
      bench_keep_sink.keep(try! c_own_s.seal(nonce_view, view, aad=aad_view))
    },
    () => {
      bench_keep_sink.keep(try! c_own_v.seal(nonce_view, view, aad=aad_view))
    },
    () => {
      bench_keep_sink.keep(
        c_mc.seal(nonce=nonce_view, plain=view, aad=aad_view),
      )
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    verify_rfc_8439_vector()
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    assert_eq(
      aad_view.length(),
      if workload.has_suffix("aad13-4k") {
        13
      } else {
        0
      },
    )
    let rs = try! c_own_s.seal(nonce_view, view, aad=aad_view)
    let rv = try! c_own_v.seal(nonce_view, view, aad=aad_view)
    let rm = c_mc.seal(nonce=nonce_view, plain=view, aad=aad_view)
    assert_eq(rs.length(), size + 16)
    assert_eq(rv, rs)
    assert_eq(rm, rs)
    assert_eq(@core_sha256.sum256(rs[:]), expected_sha)
    assert_eq(
      try! c_own_s.open(nonce_view, rs[:], aad=aad_view),
      view.to_owned(),
    )
    assert_eq(
      try! c_mc.open(nonce=nonce_view, cipher=rm[:], aad=aad_view),
      view.to_owned(),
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
/// Builds the 3 adapter cases for one `open-*` shape in forward label order.
fn open_shape_cases(
  workload : String,
  size : Int32,
  param : Int32,
  nonce_view : BytesView,
  view : BytesView,
  ct_view : BytesView,
  ct_full : Bytes,
  aad_view : BytesView,
  c_own_s : @chachapoly.ChaChaPoly,
  c_own_v : @chachapoly.ChaChaPoly,
  c_mc : @mc_cp.ChaChaPoly,
  expected_sha : Bytes,
) -> Array[BenchCase] {
  let runs : Array[() -> Unit] = [
    () => {
      bench_keep_sink.keep(try! c_own_s.open(nonce_view, ct_view, aad=aad_view))
    },
    () => {
      bench_keep_sink.keep(try! c_own_v.open(nonce_view, ct_view, aad=aad_view))
    },
    () => {
      bench_keep_sink.keep(
        try! c_mc.open(nonce=nonce_view, cipher=ct_view, aad=aad_view),
      )
    },
  ]
  let verify : () -> Unit raise = fn() -> Unit raise {
    verify_rfc_8439_vector()
    assert_eq(view.length(), size)
    assert_eq(view.start_offset(), param)
    assert_eq(ct_view.length(), size + 16)
    assert_eq(ct_view.start_offset(), param)
    assert_eq(ct_view.to_owned(), ct_full)
    assert_eq(
      aad_view.length(),
      if workload.has_suffix("aad13-4k") {
        13
      } else {
        0
      },
    )
    let rs = try! c_own_s.open(nonce_view, ct_view, aad=aad_view)
    let rv = try! c_own_v.open(nonce_view, ct_view, aad=aad_view)
    let rm = try! c_mc.open(nonce=nonce_view, cipher=ct_view, aad=aad_view)
    assert_eq(rs.length(), size)
    assert_eq(rs, view.to_owned())
    assert_eq(rv, rs)
    assert_eq(rm, rs)
    assert_eq(@core_sha256.sum256(ct_view), expected_sha)
    assert_eq(
      c_mc.seal(nonce=nonce_view, plain=rs[:], aad=aad_view),
      ct_view.to_owned(),
    )
    assert_eq(
      try! c_own_v.seal(nonce_view, rs[:], aad=aad_view),
      ct_view.to_owned(),
    )
    // Tampered tag is rejected outside timing by all three labels.
    let tam_fa = FixedArray::make(ct_full.length(), b'\x00')
    for i in 0..<ct_full.length() {
      tam_fa[i] = ct_full[i]
    }
    tam_fa[ct_full.length() - 1] = ct_full[ct_full.length() - 1] ^ b'\x01'
    let tam_b : Bytes = tam_fa.unsafe_reinterpret_as_bytes()
    let tam_view = tam_b[:]
    assert_true(
      bench_call_raises(fn() -> Unit raise {
        ignore(c_own_s.open(nonce_view, tam_view, aad=aad_view))
      }),
    )
    assert_true(
      bench_call_raises(fn() -> Unit raise {
        ignore(c_own_v.open(nonce_view, tam_view, aad=aad_view))
      }),
    )
    assert_true(
      bench_call_raises(fn() -> Unit raise {
        ignore(c_mc.open(nonce=nonce_view, cipher=tam_view, aad=aad_view))
      }),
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
fn all_bench_cases() -> Array[BenchCase] raise {
  let out : Array[BenchCase] = []
  let key = make_bench_key()
  let nonce = make_bench_nonce()
  let nonce_view = nonce[:]
  let aad13 = make_bench_aad13()
  let aad13_view = aad13[:]
  let empty_bytes : Bytes = b""
  let empty_aad_view = empty_bytes[:]
  // Prebuilt cipher objects constructed once outside timing for every label.
  let c_own_s = try! @chachapoly.ChaChaPoly::new(key, simd=false)
  let c_own_v = try! @chachapoly.ChaChaPoly::new(key, simd=true)
  let c_mc = try! @mc_cp.ChaChaPoly::new(key)
  for idx in 0..<chachapoly_shapes.length() {
    let (workload, size, param) = chachapoly_shapes[idx]
    let backing = make_bench_backing(size + param + 64, 101 + idx)
    let view = backing[param:param + size]
    let aad_view = if workload == "seal-aad13-4k" || workload == "open-aad13-4k" {
      aad13_view
    } else {
      empty_aad_view
    }
    let expected_sha = bench_unhex(chachapoly_expected_seal_sha256[idx])
    let group_cases = if workload.has_prefix("seal-") {
      seal_shape_cases(
        workload, size, param, nonce_view, view, aad_view, c_own_s, c_own_v, c_mc,
        expected_sha,
      )
    } else {
      // Pre-sealed ciphertext||tag placed into larger backing at byte offset `param`.
      let ct_full = try! c_own_s.seal(nonce_view, view, aad=aad_view)
      assert_eq(ct_full, c_mc.seal(nonce=nonce_view, plain=view, aad=aad_view))
      let ct_fa = FixedArray::make(size + 16 + param + 64, b'\x00')
      for i in 0..<ct_fa.length() {
        ct_fa[i] = ((i * 19 + 5) & 0xFF).to_byte()
      }
      ct_fa.blit_from_bytes(param, ct_full, 0, ct_full.length())
      let ct_back : Bytes = ct_fa.unsafe_reinterpret_as_bytes()
      let ct_view = ct_back[param:param + size + 16]
      open_shape_cases(
        workload, size, param, nonce_view, view, ct_view, ct_full, aad_view, c_own_s,
        c_own_v, c_mc, expected_sha,
      )
    }
    for c in group_cases {
      out.push(c)
    }
  }
  out
}

///|
test "chachapoly benchmark adapters agree and form the exact 36-case inventory" {
  assert_eq(chachapoly_shapes.length(), 12)
  assert_eq(chachapoly_expected_seal_sha256.length(), 12)
  assert_eq(bench_labels.length(), 3)
  let cases = all_bench_cases()
  assert_eq(cases.length(), 36)
  let expected_names : Array[String] = [
    "seal-empty:own-scalar:0:0", "seal-empty:own-simd:0:0", "seal-empty:mooncrypt:0:0",
    "seal-64:own-scalar:64:0", "seal-64:own-simd:64:0", "seal-64:mooncrypt:64:0",
    "seal-1k:own-scalar:1024:0", "seal-1k:own-simd:1024:0", "seal-1k:mooncrypt:1024:0",
    "seal-4k-off1:own-scalar:4096:1", "seal-4k-off1:own-simd:4096:1", "seal-4k-off1:mooncrypt:4096:1",
    "seal-64k:own-scalar:65536:0", "seal-64k:own-simd:65536:0", "seal-64k:mooncrypt:65536:0",
    "seal-1m:own-scalar:1048576:0", "seal-1m:own-simd:1048576:0", "seal-1m:mooncrypt:1048576:0",
    "seal-aad13-4k:own-scalar:4096:0", "seal-aad13-4k:own-simd:4096:0", "seal-aad13-4k:mooncrypt:4096:0",
    "open-empty:own-scalar:0:0", "open-empty:own-simd:0:0", "open-empty:mooncrypt:0:0",
    "open-64:own-scalar:64:0", "open-64:own-simd:64:0", "open-64:mooncrypt:64:0",
    "open-1k:own-scalar:1024:0", "open-1k:own-simd:1024:0", "open-1k:mooncrypt:1024:0",
    "open-64k:own-scalar:65536:0", "open-64k:own-simd:65536:0", "open-64k:mooncrypt:65536:0",
    "open-aad13-4k:own-scalar:4096:1", "open-aad13-4k:own-simd:4096:1", "open-aad13-4k:mooncrypt:4096:1",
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
test "bench chachapoly public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("CHACHAPOLY_BENCHMARK_REVERSE") == Some("1")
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
