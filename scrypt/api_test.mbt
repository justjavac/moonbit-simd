// Blackbox API tests: exact error variants, validation precedence, boundary
// caps, unaligned subviews, input non-mutation, and result non-aliasing.

///|
/// Decodes one hex digit code unit into `0..15` (API test helper).
fn api_hex_digit(c : Int32) -> Int32 {
  if c >= 97 {
    c - 87
  } else {
    c - 48
  }
}

///|
/// Decodes lowercase hex into fresh `Bytes` (API test helper).
fn api_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (api_hex_digit(s[i * 2].to_int()) << 4) |
      api_hex_digit(s[i * 2 + 1].to_int())
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Runs a `ScryptError`-raising action and captures the raised error, if any.
fn api_capture_err(
  f : () -> Unit raise @scrypt.ScryptError,
) -> @scrypt.ScryptError? {
  try f() catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
/// Asserts `f` raises exactly `expected` (via `Eq`) and formats a `scrypt:` Show string.
fn api_assert_err(
  expected : @scrypt.ScryptError,
  f : () -> Unit raise @scrypt.ScryptError,
) -> Unit raise {
  let got = api_capture_err(f)
  assert_eq(got, Some(expected))
  match got {
    Some(err) => assert_true(err.to_string().contains("scrypt:"))
    None => fail("expected ScryptError")
  }
}

///|
/// Unaligned view cases `(pw_off, pw_hex, salt_off, salt_hex, n, r, p, out_len, expected_hex)`
/// verified by Python `hashlib.scrypt`.
let api_unaligned_cases : Array[
  (Int32, String, Int32, String, Int32, Int32, Int32, Int32, String),
] = [
  (
    1, "", 3, "", 16, 1, 1, 32, "77d6576238657b203b19ca42c18a0497f16b4844e3074ae8dfdffa3fede21442",
  ),
  (7, "00", 15, "9d", 32, 2, 3, 16, "e151fc20f8f1d57e45ddf13d5cc38abf"),
  (
    15, "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    1, "524643373931342d", 64, 4, 2, 33, "ed26d7f7494c71aeaac08645f80c7c97df9aa614a661a2433a43ade9612393a20a",
  ),
  (
    3, "1920272e353c434a51585f666d747b828990979ea5acb3bac1c8cfd6dde4ebf2f900070e151c232a31383f464d545b626970777e858c939aa1a8afb6bdc4cbd2",
    7, "e5af86e7a081736372797074f09f9491", 128, 1, 4, 64, "2fb0dea642a5274be89a97c511ad14fe35347ed3644c21937aad45f13370790c3fd69ed54ec0436325c5aa96082e276dd1586c700f3d9e388309b7c4c875aced",
  ),
  (
    31, "524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d7363727970742f5246433739",
    16, "99e6f6faa0a60fed8c679d2f2f049c731ebe61593834731d6251557904f362cb", 16, 2,
    1, 100, "635fa18baad890c95392f7694b9b4986bb49c0bb8dcae0dc4bd43527de50831cad9208fe80873924d2f996a7c284b4b7ba696c2f7f83a25ee579c78de9361635accb873855cb7a7a79761764c552e5ecc1bf8698ce0d12cd1f673360b8f40154c721e9f6",
  ),
  (
    16, "e5af86e7a081736372797074f09f949173616c74e5af86e7a081736372797074f09f949173616c74e5af86e7a081736372797074f09f949173616c74e5af86e7a081736372797074f09f949173616c74e5af86e7a081736372797074f09f949173616c74e5af86e7a081736372797074f09f949173616c74e5af86e7a08173637279",
    31, "0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    32, 4, 2, 1, "f9",
  ),
  (
    2, "a290ba02deb18278f93677c7f44cebb93c", 9, "ffffffffff", 128, 2, 3, 31, "32d1c39eff8d588533059f4479f85ad9908c9bf9efe3a0c8f84d3cb661ff75",
  ),
  (
    5, "0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    11, "030a11181f262d343b424950575e656c737a81888f969da4abb2b9c0c7ced5dce3eaf1f8ff060d141b222930373e454c535a61686f767d848b9299a0a7aeb5bcc3cad1d8dfe6edf4fb020910171e252c333a41484f565d646b727980878e959ca3aab1b8bfc6cdd4dbe2e9f0f7fe050c131a21282f363d444b525960676e75",
    64, 8, 1, 65, "6f579f8538b03db0deafab04fd1fb0c814ca01fc2dff7b749b9b6feba840803b64118d144a8d3e1f7dbc9ece81934104601dbe54545ebfb81cd3b93fd91799aec7",
  ),
  (
    13, "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", 29,
    "524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d7363727970742f524643",
    256, 1, 2, 63, "d3820981083d92be5dcd82451df68b0c8a7e4557ac438b958e69006f3c529c51b775b8945613f3270936bb5bf885ba14925c0c6e600941608a7eb76fcc471d",
  ),
  (
    0, "d3dae1e8eff6fd040b121920272e353c434a51585f666d747b828990979ea5acb3bac1c8cfd6dde4ebf2f900070e151c232a31383f464d545b626970777e858c93",
    1, "e5af86e7a081736372797074f09f949173616c74e5af86e7a081736372797074f09f949173616c74e5af86e7a081736372797074f09f949173616c74e5af86e7",
    16, 1, 2, 32, "43633c6431f016a5481c5afc727f8dcc005fb60b434d11bafcb77ee2aa41de80",
  ),
  (
    1, "524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d7363727970742f524643373931342d73",
    0, "8eaab7baf8304d0b90f63e15051de363e29e189b79b4f7ec5f8c1508c2ac2608fd085b48afeb982429ac4f5a73802a09854b07d0da3a34af5424b8b5ad62fe3a010b9175a7d678578483636fca1c33995ec3668afc5e448623c75feb41c77de525f599e3c0ea897b0b2ba191062f1525fc3031406da2608987ca1f4c4f1b2f0e56df",
    32, 2, 2, 48, "09e32afef8db326570bddacc6159925862a51d9413765830342ac233e4d997acc21975d8044b4063d4db3b9b6960cb3a",
  ),
  (
    31, "e5af86e7a0817363", 2, "000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    16, 4, 1, 17, "678ef6688afd91e39684b29e09e2d34df8",
  ),
  (
    7, "0c499ef7cff66ea51a13987f549dee64b8880c3d8da05a1317043efa7b4c35d5b6c6204f95977ffae75014345aef07f0238818c88e0a3c3056ac251917face8b2d009ecf4237d60f1c49a1373ee20690cd7b007ab3fdf33b433a8c2928ea6083",
    13, "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    64, 3, 3, 40, "cad17c8391219bd1dbbd850dab2b10f5dfa1097e905aad8d75779bb6edc7568e30c804212bfa9376",
  ),
  (
    19, "00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    23, "6970777e858c939aa1a8afb6bdc4cbd2d9e0e7eef5fc030a11181f262d343b424950575e656c737a81888f969da4abb2b9c0c7ced5dce3eaf1f8ff060d141b222930373e454c535a61686f767d848b9299a0a7aeb5bcc3cad1d8dfe6edf4fb020910171e252c333a41484f565d646b727980878e959ca3aab1b8bfc6cdd4dbe2",
    16, 1, 4, 80, "c5c96fb43a43d6e8791b0e7f1c5af0d894a8632e88386444a63984a8740e975780304161412901412ac46d2367fc48248e06712f34d2b6588ff69b72eaa5c49f7c5928d5ff6197c5ce1cd5f1f45d79bc",
  ),
  (
    3, "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    17, "52", 32, 1, 1, 96, "e7c2823a23f3341dd5abf177b6f98ee84fe8b304e0daf47cd8cd10fcfd3f69ca425f8d88aa3e681fbc976ddceaa74322ec624f1f33bc2a33221a374930efe577ca07d6240a9fc12d8f7d220f09b94c9fc9fd98f6cbee695f8c379dc08fd25ba9",
  ),
  (
    1, "8d94", 7, "e5af", 4096, 1, 1, 32, "eefcd1ec56eda04bf2ea1f622e79c9abea50dcbc95bf856a0397af7db3b9c105",
  ),
]

///|
test "unaligned password and salt subviews match Python with canaries intact" {
  assert_eq(api_unaligned_cases.length(), 16)
  for
    (po, pw_hex, so, salt_hex, n, r, p, out_len, exp_hex) in api_unaligned_cases {
    let pw = api_unhex(pw_hex)
    let salt = api_unhex(salt_hex)
    let exp = api_unhex(exp_hex)
    assert_eq(exp.length(), out_len)
    let pfa = FixedArray::make(po + pw.length() + 11, b'\xA5')
    pfa.blit_from_bytes(po, pw, 0, pw.length())
    let sfa = FixedArray::make(so + salt.length() + 13, b'\x5A')
    sfa.blit_from_bytes(so, salt, 0, salt.length())
    let pb : Bytes = pfa.unsafe_reinterpret_as_bytes()
    let sb : Bytes = sfa.unsafe_reinterpret_as_bytes()
    let pv = pb[po:po + pw.length()]
    let sv = sb[so:so + salt.length()]
    assert_eq(pv.start_offset(), po)
    assert_eq(sv.start_offset(), so)
    assert_eq(pv.length(), pw.length())
    assert_eq(sv.length(), salt.length())
    let p_before = FixedArray::make(pfa.length(), b'\x00')
    FixedArray::unsafe_blit(p_before, 0, pfa, 0, pfa.length())
    let s_before = FixedArray::make(sfa.length(), b'\x00')
    FixedArray::unsafe_blit(s_before, 0, sfa, 0, sfa.length())
    for simd in [false, true] {
      let dk = try! @scrypt.key(pv, sv, n~, r~, p~, out_len~, simd~)
      assert_eq(dk.length(), out_len)
      assert_eq(dk, exp)
    }
    assert_eq(pb, p_before.unsafe_reinterpret_as_bytes())
    assert_eq(sb, s_before.unsafe_reinterpret_as_bytes())
    for i in 0..<pfa.length() {
      if i < po || i >= po + pw.length() {
        assert_eq(pfa.unsafe_get(i), b'\xA5')
      }
    }
    for i in 0..<sfa.length() {
      if i < so || i >= so + salt.length() {
        assert_eq(sfa.unsafe_get(i), b'\x5A')
      }
    }
  }
}

///|
test "zero-length views at non-zero backing offsets behave like empty views" {
  let fa = FixedArray::make(64, b'\xFF')
  let bb : Bytes = fa.unsafe_reinterpret_as_bytes()
  let empty5 = bb[5:5]
  assert_eq(empty5.length(), 0)
  assert_eq(empty5.start_offset(), 5)
  let exp_pw = api_unhex(
    "eec80a460eeaab62fe1630b19497e7ba6a1ff85f50807b9cfe52a9f192e5b60c",
  )
  let exp_salt = api_unhex(
    "9516bec7007e0da1b86ad288c4a3a7b08e4a9b7623f1e876f2c0e00e5a4896ab",
  )
  let exp_both = api_unhex(
    "77d6576238657b203b19ca42c18a0497f16b4844e3074ae8dfdffa3fede21442",
  )
  for simd in [false, true] {
    assert_eq(
      try! @scrypt.key(empty5, b"salt", n=16, r=1, p=1, out_len=32, simd~),
      exp_pw,
    )
    assert_eq(
      try! @scrypt.key(b"pw", empty5, n=16, r=1, p=1, out_len=32, simd~),
      exp_salt,
    )
    assert_eq(
      try! @scrypt.key(empty5, empty5, n=16, r=1, p=1, out_len=32, simd~),
      exp_both,
    )
    for off in [1, 2, 3, 7, 15, 16, 31] {
      let z = bb[off:off]
      assert_eq(
        try! @scrypt.key(z, z, n=16, r=1, p=1, out_len=32, simd~),
        exp_both,
      )
    }
  }
  for i in 0..<64 {
    assert_eq(fa.unsafe_get(i), b'\xFF')
  }
}

///|
test "caller input buffers never retained or aliased by result" {
  let pwb = api_unhex(
    "9693c9dcff66edf268e76a6a02deba21719648074f90d89d0e54e86370dd02618d4f2c5286e46d465246562f57acfa8381e35f7e87f020060be54cd0439a1b784f2d4a28e427",
  )
  let stb = api_unhex(
    "848b9299a0a7aeb5bcc3cad1d8dfe6edf4fb020910171e252c333a41484f565d646b72",
  )
  let exp = api_unhex(
    "82c061869e16353521f0b645d34dfc13961796d1479d790fd7736f62533ba9df",
  )
  for simd in [false, true] {
    let pfa = FixedArray::make(70, b'\x00')
    pfa.blit_from_bytes(0, pwb, 0, pwb.length())
    let sfa = FixedArray::make(35, b'\x00')
    sfa.blit_from_bytes(0, stb, 0, stb.length())
    let pb : Bytes = pfa.unsafe_reinterpret_as_bytes()
    let sb : Bytes = sfa.unsafe_reinterpret_as_bytes()
    let dk = try! @scrypt.key(pb, sb, n=32, r=2, p=2, out_len=32, simd~)
    assert_eq(dk, exp)
    for i in 0..<pfa.length() {
      pfa.unsafe_set(i, (pfa.unsafe_get(i).to_int() ^ 0xFF).to_byte())
    }
    for i in 0..<sfa.length() {
      sfa.unsafe_set(i, 0)
    }
    // Previously derived key bytes are unaffected by mutating caller buffers.
    assert_eq(dk, exp)
    let dk_after = try! @scrypt.key(pb, sb, n=32, r=2, p=2, out_len=32, simd~)
    assert_true(dk_after != dk)
    assert_true(!physical_equal(dk, dk_after))
  }
  let r1 = try! @scrypt.key(b"pw", b"salt", n=16, r=1, p=1, out_len=32)
  let r2 = try! @scrypt.key(b"pw", b"salt", n=16, r=1, p=1, out_len=32)
  assert_eq(r1, r2)
  assert_true(!physical_equal(r1, r2))
}

///|
test "invalid n r p out_len raise exact error variants on all backends" {
  for simd in [false, true] {
    for n in [0, 1, 3, 100, -2, -2147483647 - 1, 2147483647] {
      api_assert_err(@scrypt.InvalidN(n~), fn() -> Unit raise @scrypt.ScryptError {
        ignore(@scrypt.key(b"p", b"s", n~, r=1, p=1, out_len=32, simd~))
      })
    }
    for r in [0, -1, -2147483647 - 1, 16777217, 2147483647] {
      api_assert_err(@scrypt.InvalidR(r~), fn() -> Unit raise @scrypt.ScryptError {
        ignore(@scrypt.key(b"p", b"s", n=16, r~, p=1, out_len=32, simd~))
      })
    }
    // Arena cap 128*n*r > 64 MiB raises InvalidR without allocating the arena.
    for (n, r) in [(2, 262145), (1048576, 1), (1073741824, 1), (524288, 2)] {
      api_assert_err(@scrypt.InvalidR(r~), fn() -> Unit raise @scrypt.ScryptError {
        ignore(@scrypt.key(b"p", b"s", n~, r~, p=1, out_len=32, simd~))
      })
    }
    for p in [0, -1, -2147483647 - 1] {
      api_assert_err(@scrypt.InvalidP(p~), fn() -> Unit raise @scrypt.ScryptError {
        ignore(@scrypt.key(b"p", b"s", n=16, r=2, p~, out_len=32, simd~))
      })
    }
    for
      (r, p) in [
        (8, 16777216),
        (1024, 130),
        (1, 2147483647),
        (65536, 3),
        (131073, 1),
      ] {
      api_assert_err(@scrypt.InvalidP(p~), fn() -> Unit raise @scrypt.ScryptError {
        ignore(@scrypt.key(b"p", b"s", n=2, r~, p~, out_len=32, simd~))
      })
    }
    for out_len in [0, -1, 16777217, 2147483647] {
      api_assert_err(@scrypt.InvalidKeyLength(length=out_len), fn() -> Unit raise @scrypt.ScryptError {
        ignore(@scrypt.key(b"p", b"s", n=16, r=1, p=1, out_len~, simd~))
      })
    }
  }
}

///|
test "validation precedence is n then r then p then out_len before allocation" {
  // Invalid n wins over every other invalid parameter.
  api_assert_err(@scrypt.InvalidN(n=3), fn() -> Unit raise @scrypt.ScryptError {
    ignore(@scrypt.key(b"p", b"s", n=3, r=0, p=0, out_len=0))
  })
  // Valid power-of-two n, invalid r wins over invalid p and out_len.
  api_assert_err(@scrypt.InvalidR(r=0), fn() -> Unit raise @scrypt.ScryptError {
    ignore(@scrypt.key(b"p", b"s", n=16, r=0, p=0, out_len=0))
  })
  // Huge n (2^30 power of two, valid standalone n) with invalid r=0 hits InvalidR.
  api_assert_err(@scrypt.InvalidR(r=0), fn() -> Unit raise @scrypt.ScryptError {
    ignore(@scrypt.key(b"p", b"s", n=1073741824, r=0, p=0, out_len=0))
  })
  // Huge n with r=1 hits arena InvalidR before InvalidP.
  api_assert_err(@scrypt.InvalidR(r=1), fn() -> Unit raise @scrypt.ScryptError {
    ignore(@scrypt.key(b"p", b"s", n=1073741824, r=1, p=0, out_len=0))
  })
  // Invalid p wins over invalid out_len.
  api_assert_err(@scrypt.InvalidP(p=0), fn() -> Unit raise @scrypt.ScryptError {
    ignore(@scrypt.key(b"p", b"s", n=16, r=1, p=0, out_len=0))
  })
  // r*p cap boundary check precedence with out_len invalid (r=65536 fits arena).
  api_assert_err(@scrypt.InvalidP(p=3), fn() -> Unit raise @scrypt.ScryptError {
    ignore(@scrypt.key(b"p", b"s", n=2, r=65536, p=3, out_len=0))
  })
  // Only out_len invalid raises InvalidKeyLength with exact field.
  api_assert_err(@scrypt.InvalidKeyLength(length=16777217), fn() -> Unit raise @scrypt.ScryptError {
    ignore(@scrypt.key(b"p", b"s", n=16, r=1, p=1, out_len=16777217))
  })
}

///|
test "ScryptError Show and to_string formats exact fields" {
  let e1 = @scrypt.InvalidN(n=3)
  assert_eq(
    e1.to_string(),
    "scrypt: invalid N 3; N must be a power of two >= 2",
  )
  let e2 = @scrypt.InvalidR(r=0)
  assert_eq(
    e2.to_string(),
    "scrypt: invalid r 0; expected r >= 1 with 128 * N * r <= 67108864 bytes and r <= 16777216",
  )
  let e3 = @scrypt.InvalidP(p=0)
  assert_eq(
    e3.to_string(),
    "scrypt: invalid p 0; expected p >= 1 with 128 * r * p < 2^30 and 128 * r * p <= 16777216 bytes",
  )
  let e4 = @scrypt.InvalidKeyLength(length=0)
  assert_eq(
    e4.to_string(),
    "scrypt: invalid out_len 0; expected 1 <= out_len <= 16777216",
  )
  assert_true(e1 != e2)
  assert_true(e1 == @scrypt.InvalidN(n=3))
  assert_true(e1 != @scrypt.InvalidN(n=4))
}
