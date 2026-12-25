///|
/// Runs an `Argon2Error`-raising action and captures its error if raised.
fn capture_hash_err(
  f : () -> Unit raise @argon2.Argon2Error,
) -> @argon2.Argon2Error? {
  try f() catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
/// Decodes a lowercase hex string into `Bytes` for blackbox assertions.
fn api_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let hi = s[i * 2].to_int()
    let lo = s[i * 2 + 1].to_int()
    let hv = if hi >= 97 { hi - 87 } else { hi - 48 }
    let lv = if lo >= 97 { lo - 87 } else { lo - 48 }
    out.unsafe_set(i, ((hv << 4) | lv).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
test "default parameters and rounding non-multiple conventions match Python oracle" {
  let pwd = b"correct horse battery staple"
  let salt = b"0123456789abcdef"
  let want_default = api_unhex(
    "a3996bf29c8b08313dab38c2410db2271c99112bb64af8f092eed2f9d6c98272",
  )
  for flag in [false, true] {
    assert_eq(try! @argon2.hash(pwd, salt, simd=flag), want_default)
  }
  // `m = 100, lanes = 3` rounds arena blocks down to `m' = 96`, while `H0`
  // commits to requested `m = 100`: both tags are pinned by the Python oracle
  // and differ from each other.
  let m100 = api_unhex(
    "8b443eb7df2d72e5e2a9f49d609efce929dbc2db2a153d2f76fea016b97d856d",
  )
  let m96 = api_unhex(
    "9bada92fb655d40be4cae29cbf8c19372a56c4d35c2771de4fad1ea8e543d61b",
  )
  for flag in [false, true] {
    assert_eq(
      try! @argon2.hash(
        b"password",
        b"somesalt",
        memory=100,
        passes=2,
        lanes=3,
        simd=flag,
      ),
      m100,
    )
    assert_eq(
      try! @argon2.hash(
        b"password",
        b"somesalt",
        memory=96,
        passes=2,
        lanes=3,
        simd=flag,
      ),
      m96,
    )
  }
  assert_true(m100 != m96)
  assert_eq(
    try! @argon2.hash(
      b"",
      b"12345678",
      kind=@argon2.Argon2d,
      memory=8,
      passes=1,
      lanes=1,
      out_len=4,
    ),
    api_unhex("7b5fb23b"),
  )
  assert_eq(
    try! @argon2.hash(
      b"key",
      b"0123456789abcdef",
      kind=@argon2.Argon2i,
      memory=64,
      passes=1,
      lanes=2,
      out_len=65,
    ),
    api_unhex(
      "f365c2bde41de3cbb9cf81b6e7f2dc82046253fa1adb003c64e6e65ec58e859025716a532b5f964e0a0451290e43642019ad6bf5accd909e6c565321b263ed7088",
    ),
  )
  assert_eq(
    try! @argon2.hash(
      b"secret-pw",
      b"salt-16-bytes!!",
      kind=@argon2.Argon2id,
      memory=64,
      passes=2,
      lanes=4,
      out_len=128,
    ),
    api_unhex(
      "a397ac3a7a566c887645872ad0aa19bed3f053a73ce96fd267b13c045dabfaafe9b4129a2b9a6b1400b2a0b1374da981dffef349bd5145c612ffd958bcd4c2ecffb21e34ce3a33ad7053b506b2dec639c0e2a6c608f7cba0a3fd7150037973a46984dd77555bfd390d18d152e23825926c3d9728a80e99c3bb27b39738935279",
    ),
  )
}

///|
test "lane counts 1, 2, 3, 4 produce distinct oracle-verified tags" {
  let wants : Array[String] = [
    "053c448169d486abe83e0e67839e4b2afac56e3cb6f47b3574fc3d44fbada3b0", "6eacb8c5836d607e6b39fd10470d9598f05aafcee522f6e2b1cfdfee01338966",
    "81dc4a24cc5b009cf88b577626e0d33f7583feaa860616836468dc953f4a903c", "0c80b71f31124faa67aedd633e5b3e5a95bcf3a57e42754f14658ae01c236b5d",
  ]
  for i in 0..<4 {
    let lanes = i + 1
    let want = api_unhex(wants[i])
    let ts = try! @argon2.hash(
      b"pw-lane-test",
      b"0123456789abcdef",
      memory=64,
      passes=2,
      lanes~,
      simd=false,
    )
    let tv = try! @argon2.hash(
      b"pw-lane-test",
      b"0123456789abcdef",
      memory=64,
      passes=2,
      lanes~,
      simd=true,
    )
    assert_eq(ts, want)
    assert_eq(tv, want)
    assert_eq(ts.length(), 32)
  }
}

///|
test "Argon2Error exact variants, fields, Show, and validation precedence" {
  let s8 = b"12345678"
  // Precedence chain: lanes -> passes -> out_len -> memory -> salt.
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(
        b"pw",
        b"",
        memory=-5,
        passes=0,
        lanes=0,
        out_len=1,
      )
    }),
    Some(@argon2.InvalidLanes(lanes=0)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", s8, lanes=-1)
    }),
    Some(@argon2.InvalidLanes(lanes=-1)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", s8, lanes=16777216)
    }),
    Some(@argon2.InvalidLanes(lanes=16777216)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", b"", memory=0, passes=0, out_len=0)
    }),
    Some(@argon2.InvalidPasses(passes=0)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", s8, passes=16777217)
    }),
    Some(@argon2.InvalidPasses(passes=16777217)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", b"", memory=0, out_len=3)
    }),
    Some(@argon2.InvalidOutputLength(length=3)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", s8, out_len=16777217)
    }),
    Some(@argon2.InvalidOutputLength(length=16777217)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", b"", memory=7)
    }),
    Some(@argon2.InvalidMemory(memory=7)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", s8, memory=23, lanes=3)
    }),
    Some(@argon2.InvalidMemory(memory=23)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", s8, memory=-1)
    }),
    Some(@argon2.InvalidMemory(memory=-1)),
  )
  // Hostile multi-gigabyte request must raise without overflow or allocation.
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", s8, memory=2000000000)
    }),
    Some(@argon2.InvalidMemory(memory=2000000000)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", s8, memory=1048577)
    }),
    Some(@argon2.InvalidMemory(memory=1048577)),
  )
  // Boundary values at the inclusive maximum pass validation and reach salt
  // validation (salt of 7 bytes fails before any arena allocation).
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", b"1234567", memory=1048576, lanes=131072)
    }),
    Some(@argon2.InvalidSaltLength(length=7)),
  )
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(
        b"pw",
        b"1234567",
        passes=16777216,
        out_len=16777216,
      )
    }),
    Some(@argon2.InvalidSaltLength(length=7)),
  )
  // `lanes = 16777215` is a valid lane bound, but 8*lanes exceeds 1 GiB memory cap.
  assert_eq(
    capture_hash_err(() => {
      let _ = try! @argon2.hash(b"pw", s8, lanes=16777215, memory=1048576)
    }),
    Some(@argon2.InvalidMemory(memory=1048576)),
  )
  for n in 0..<8 {
    let salt = Bytes::make(n, b's')
    assert_eq(
      capture_hash_err(() => {
        let _ = try! @argon2.hash(b"pw", salt[:])
      }),
      Some(@argon2.InvalidSaltLength(length=n)),
    )
  }
  let err = capture_hash_err(() => {
    let _ = try! @argon2.hash(b"pw", s8, out_len=2)
  })
  assert_eq(err, Some(@argon2.InvalidOutputLength(length=2)))
  if err is Some(e) {
    assert_true(e.to_string().contains("output length"))
  }
}

///|
test "unaligned subviews at offsets 0,1,2,3,7,15,16,31 keep canaries untouched" {
  for off in [0, 1, 2, 3, 7, 15, 16, 31] {
    let pbuf = FixedArray::make(off + 40, b'\xEE')
    let sbuf = FixedArray::make(off + 24, b'\xEE')
    let kbuf = FixedArray::make(off + 32, b'\xEE')
    let abuf = FixedArray::make(off + 20, b'\xEE')
    for i in 0..<32 {
      pbuf.unsafe_set(off + i, ((i * 37 + 11) & 255).to_byte())
    }
    for i in 0..<16 {
      sbuf.unsafe_set(off + i, ((i * 53 + 29) & 255).to_byte())
      kbuf.unsafe_set(off + i, ((i * 19 + 3) & 255).to_byte())
    }
    for i in 0..<12 {
      abuf.unsafe_set(off + i, ((i * 7 + 91) & 255).to_byte())
    }
    let pv = pbuf.unsafe_reinterpret_as_bytes()[off:off + 32]
    let sv = sbuf.unsafe_reinterpret_as_bytes()[off:off + 16]
    let kv = kbuf.unsafe_reinterpret_as_bytes()[off:off + 16]
    let av = abuf.unsafe_reinterpret_as_bytes()[off:off + 12]
    let t_scalar = try! @argon2.hash(
      pv,
      sv,
      kind=@argon2.Argon2id,
      memory=32,
      passes=2,
      lanes=2,
      secret=kv,
      ad=av,
      simd=false,
    )
    let t_simd = try! @argon2.hash(
      pv,
      sv,
      kind=@argon2.Argon2id,
      memory=32,
      passes=2,
      lanes=2,
      secret=kv,
      ad=av,
      simd=true,
    )
    let t_owned = try! @argon2.hash(
      pv.to_owned(),
      sv.to_owned(),
      kind=@argon2.Argon2id,
      memory=32,
      passes=2,
      lanes=2,
      secret=kv.to_owned(),
      ad=av.to_owned(),
      simd=true,
    )
    assert_eq(t_scalar, t_simd)
    assert_eq(t_simd, t_owned)
    assert_eq(t_scalar.length(), 32)
    assert_eq(kv.length(), 16)
    // Canary sentinel bytes before and after each view are unchanged.
    for i in 0..<off {
      assert_eq(pbuf.unsafe_get(i), b'\xEE')
      assert_eq(sbuf.unsafe_get(i), b'\xEE')
      assert_eq(kbuf.unsafe_get(i), b'\xEE')
      assert_eq(abuf.unsafe_get(i), b'\xEE')
    }
    for i in 0..<16 {
      assert_eq(pbuf.unsafe_get(off + 32 + i), b'\xEE')
      assert_eq(abuf.unsafe_get(off + 12 + i), b'\xEE')
    }
    for i in 0..<8 {
      assert_eq(sbuf.unsafe_get(off + 16 + i), b'\xEE')
    }
    for i in 0..<16 {
      assert_eq(kbuf.unsafe_get(off + 16 + i), b'\xEE')
    }
  }
}

///|
test "secret and associated data are domain-separated and change tags" {
  let base = try! @argon2.hash(b"pw", b"12345678", memory=32, passes=2, lanes=1)
  let with_secret = try! @argon2.hash(
    b"pw",
    b"12345678",
    memory=32,
    passes=2,
    lanes=1,
    secret=b"pepper",
  )
  let with_ad = try! @argon2.hash(
    b"pw",
    b"12345678",
    memory=32,
    passes=2,
    lanes=1,
    ad=b"context",
  )
  assert_true(base != with_secret)
  assert_true(base != with_ad)
  assert_true(with_secret != with_ad)
  // Non-empty password vs prefix boundary encoding cannot collide.
  let a = try! @argon2.hash(
    b"abc",
    b"12345678",
    memory=32,
    passes=1,
    lanes=1,
    secret=b"de",
  )
  let b = try! @argon2.hash(b"abcde", b"12345678", memory=32, passes=1, lanes=1)
  assert_true(a != b)
}

///|
test "hash output never aliases mutable input backing or retains views" {
  let pbuf = FixedArray::make(32, b'\x01')
  for i in 0..<32 {
    pbuf.unsafe_set(i, i.to_byte())
  }
  let pbytes : Bytes = pbuf.unsafe_reinterpret_as_bytes()
  let t1 = try! @argon2.hash(
    pbytes[1:31],
    b"0123456789abcdef",
    memory=32,
    passes=2,
    lanes=2,
  )
  let t1_repeat = try! @argon2.hash(
    pbytes[1:31],
    b"0123456789abcdef",
    memory=32,
    passes=2,
    lanes=2,
  )
  assert_eq(t1, t1_repeat)
  assert_false(physical_equal(t1, t1_repeat))
  // Mutate caller password backing: prior returned tag stays unchanged and a
  // fresh call reflects the new password (no retained view reference).
  for i in 0..<32 {
    pbuf.unsafe_set(i, 0xFF)
  }
  assert_eq(t1, t1_repeat)
  let t2 = try! @argon2.hash(
    pbytes[1:31],
    b"0123456789abcdef",
    memory=32,
    passes=2,
    lanes=2,
  )
  assert_true(t1 != t2)
  assert_eq(
    t2,
    try! @argon2.hash(
      Bytes::make(30, b'\xFF')[0:30],
      b"0123456789abcdef",
      memory=32,
      passes=2,
      lanes=2,
    ),
  )
}

///|
test "doc and README.mbt.md checked examples are mirrored and typechecked" {
  // Exact statements from api.mbt doc example 1:
  let tag = try! @argon2.hash(
    b"password",
    b"somesalt",
    memory=32,
    passes=2,
    lanes=1,
    out_len=32,
  )
  assert_eq(
    tag, b"\x31\x11\x1c\xc0\x53\xba\x0a\x79\x9c\x08\x84\x14\x8f\xd7\xec\x9d\xc3\x63\x1f\x3e\x8c\xf4\x76\xcc\xa9\x52\x1d\x4c\xcc\x51\x36\xe8",
  )
  assert_eq(
    try! @argon2.hash(
      b"password",
      b"somesalt",
      memory=32,
      passes=2,
      lanes=1,
      out_len=32,
      simd=false,
    ),
    tag,
  )
  // Exact statements from api.mbt doc example 2:
  let tag_b = try! @argon2.hash(
    b"password",
    b"somesalt",
    out_len=16,
    memory=32,
    passes=1,
    lanes=1,
  )
  assert_eq(tag_b.length(), 16)
  assert_eq(
    tag_b, b"\xbc\x49\x45\x04\xe3\x52\x68\xde\x0b\xd4\x4c\x7b\xc4\x23\x31\xa9",
  )
  // Exact statements from README.mbt.md example 1:
  let r1_tag = try! @argon2.hash(
    b"password",
    b"somesalt",
    memory=32,
    passes=2,
    lanes=1,
    out_len=32,
  )
  assert_eq(
    r1_tag, b"\x31\x11\x1c\xc0\x53\xba\x0a\x79\x9c\x08\x84\x14\x8f\xd7\xec\x9d\xc3\x63\x1f\x3e\x8c\xf4\x76\xcc\xa9\x52\x1d\x4c\xcc\x51\x36\xe8",
  )
  assert_eq(
    try! @argon2.hash(
      b"password",
      b"somesalt",
      memory=32,
      passes=2,
      lanes=1,
      out_len=32,
      simd=false,
    ),
    r1_tag,
  )
  // Exact statements from README.mbt.md example 2:
  let r2_tag = try! @argon2.hash(
    b"hunter42",
    b"0123456789abcdef",
    kind=@argon2.Argon2i,
    memory=64,
    passes=1,
    lanes=2,
  )
  let r2_tag2 = try! @argon2.hash(
    b"hunter42",
    b"0123456789abcdef",
    kind=@argon2.Argon2i,
    memory=64,
    passes=1,
    lanes=2,
  )
  assert_eq(r2_tag.length(), 32)
  assert_eq(
    r2_tag, b"\x16\x81\xa3\xff\xfb\xcb\x5c\x7a\x4f\x39\x90\x51\x0c\x68\x42\xf3\x6a\x88\x0e\x85\xde\x13\xd9\x2e\x9c\xed\x8f\x1e\x2b\x7c\xfd\x0e",
  )
  assert_eq(r2_tag, r2_tag2)
  assert_false(physical_equal(r2_tag, r2_tag2))
}

///|
test "Argon2Error Show and to_string cover every variant exactly" {
  assert_eq(
    @argon2.InvalidMemory(memory=7).to_string(),
    "argon2: invalid memory 7 KiB; expected 8 * lanes .. 1048576 KiB (inclusive)",
  )
  assert_eq(
    @argon2.InvalidPasses(passes=0).to_string(),
    "argon2: invalid passes 0; expected 1 .. 16777216 (inclusive)",
  )
  assert_eq(
    @argon2.InvalidLanes(lanes=0).to_string(),
    "argon2: invalid lanes 0; expected 1 .. 16777215 (inclusive)",
  )
  assert_eq(
    @argon2.InvalidSaltLength(length=7).to_string(),
    "argon2: invalid salt length 7; expected at least 8 bytes",
  )
  assert_eq(
    @argon2.InvalidOutputLength(length=3).to_string(),
    "argon2: invalid output length 3; expected 4 .. 16777216 bytes (inclusive)",
  )
}
