// Differential cross-checks: justjavac/argon2 (simd=false and simd=true) vs
// moonbitstack/mooncrypt/kdf/argon2 `key` on all four backends in CI.
// All parameters passed to mooncrypt satisfy its guards (`memory >= 8*lanes`,
// `passes >= 1`, `lanes >= 1`, `len >= 4`) and ours (`salt >= 8`). Covers `lanes`
// 1, 2, 3, 4 (plus 5), multiples and non-multiples of `4 * lanes` (rounding and
// requested `m` in `H0`), `H'` branches `<= 64` and `> 64`, secret/ad empty and
// non-empty, and unaligned `BytesView` offsets.

///|
/// One differential parameter set for cross-checking ours against mooncrypt.
priv struct McCase {
  kind : Int32
  memory : Int32
  passes : Int32
  lanes : Int32
  out_len : Int32
  pwd_len : Int32
  salt_len : Int32
  secret_len : Int32
  ad_len : Int32
}

///|
/// Maps `0`, `1`, `2` to our `Argon2Kind`.
fn cross_own_kind(k : Int32) -> @argon2.Argon2Kind {
  match k {
    0 => @argon2.Argon2d
    1 => @argon2.Argon2i
    _ => @argon2.Argon2id
  }
}

///|
/// Maps `0`, `1`, `2` to mooncrypt's `Kind`.
fn cross_mc_kind(k : Int32) -> @mc_argon.Kind {
  match k {
    0 => @mc_argon.Argon2d
    1 => @mc_argon.Argon2i
    _ => @mc_argon.Argon2id
  }
}

///|
/// Builds sentinel-backed deterministic bytes and returns the unaligned view.
fn cross_view(
  n : Int32,
  seed : Int32,
  offset : Int32,
) -> (BytesView, FixedArray[Byte]) {
  let backing = FixedArray::make(n + offset + 8, b'\xA5')
  for i in 0..<n {
    backing.unsafe_set(
      offset + i,
      ((i * 97 + seed * 31 + i / 5 * 7) & 0xFF).to_byte(),
    )
  }
  let bs : Bytes = backing.unsafe_reinterpret_as_bytes()
  (bs[offset:offset + n], backing)
}

///|
/// Diverse parameter sets: all three kinds, lane counts 1..5, non-multiple
/// memory sizes, tag lengths around the 64-byte H' boundary, secret/ad toggles.
let cross_cases : Array[McCase] = [
  {
    kind: 2,
    memory: 8,
    passes: 1,
    lanes: 1,
    out_len: 32,
    pwd_len: 0,
    salt_len: 8,
    secret_len: 0,
    ad_len: 0,
  },
  {
    kind: 2,
    memory: 16,
    passes: 1,
    lanes: 2,
    out_len: 4,
    pwd_len: 1,
    salt_len: 9,
    secret_len: 0,
    ad_len: 1,
  },
  {
    kind: 0,
    memory: 24,
    passes: 1,
    lanes: 3,
    out_len: 16,
    pwd_len: 16,
    salt_len: 16,
    secret_len: 8,
    ad_len: 12,
  },
  {
    kind: 1,
    memory: 32,
    passes: 2,
    lanes: 4,
    out_len: 64,
    pwd_len: 32,
    salt_len: 16,
    secret_len: 0,
    ad_len: 16,
  },
  {
    kind: 2,
    memory: 64,
    passes: 2,
    lanes: 1,
    out_len: 65,
    pwd_len: 65,
    salt_len: 32,
    secret_len: 16,
    ad_len: 0,
  },
  {
    kind: 1,
    memory: 64,
    passes: 3,
    lanes: 1,
    out_len: 128,
    pwd_len: 7,
    salt_len: 16,
    secret_len: 8,
    ad_len: 24,
  },
  {
    kind: 0,
    memory: 64,
    passes: 2,
    lanes: 4,
    out_len: 96,
    pwd_len: 48,
    salt_len: 20,
    secret_len: 4,
    ad_len: 5,
  },
  {
    kind: 1,
    memory: 64,
    passes: 2,
    lanes: 4,
    out_len: 97,
    pwd_len: 64,
    salt_len: 24,
    secret_len: 32,
    ad_len: 32,
  },
  // Non-multiples of `4 * lanes` (and odd KiB values): m' rounds down to a
  // multiple of 4*lanes while H0 hashes requested `memory`.
  {
    kind: 2,
    memory: 100,
    passes: 2,
    lanes: 3,
    out_len: 32,
    pwd_len: 20,
    salt_len: 16,
    secret_len: 0,
    ad_len: 0,
  },
  {
    kind: 0,
    memory: 100,
    passes: 1,
    lanes: 3,
    out_len: 32,
    pwd_len: 20,
    salt_len: 16,
    secret_len: 12,
    ad_len: 7,
  },
  {
    kind: 1,
    memory: 100,
    passes: 2,
    lanes: 3,
    out_len: 32,
    pwd_len: 3,
    salt_len: 10,
    secret_len: 0,
    ad_len: 3,
  },
  {
    kind: 2,
    memory: 25,
    passes: 2,
    lanes: 3,
    out_len: 32,
    pwd_len: 8,
    salt_len: 8,
    secret_len: 1,
    ad_len: 2,
  },
  {
    kind: 0,
    memory: 37,
    passes: 2,
    lanes: 2,
    out_len: 65,
    pwd_len: 9,
    salt_len: 8,
    secret_len: 0,
    ad_len: 0,
  },
  {
    kind: 1,
    memory: 37,
    passes: 1,
    lanes: 2,
    out_len: 16,
    pwd_len: 11,
    salt_len: 12,
    secret_len: 5,
    ad_len: 0,
  },
  {
    kind: 2,
    memory: 37,
    passes: 3,
    lanes: 1,
    out_len: 4,
    pwd_len: 12,
    salt_len: 11,
    secret_len: 0,
    ad_len: 9,
  },
  {
    kind: 0,
    memory: 10,
    passes: 2,
    lanes: 1,
    out_len: 28,
    pwd_len: 0,
    salt_len: 8,
    secret_len: 0,
    ad_len: 0,
  },
  {
    kind: 1,
    memory: 33,
    passes: 2,
    lanes: 4,
    out_len: 33,
    pwd_len: 17,
    salt_len: 8,
    secret_len: 3,
    ad_len: 3,
  },
  {
    kind: 2,
    memory: 35,
    passes: 1,
    lanes: 4,
    out_len: 63,
    pwd_len: 21,
    salt_len: 9,
    secret_len: 0,
    ad_len: 0,
  },
  {
    kind: 1,
    memory: 44,
    passes: 2,
    lanes: 3,
    out_len: 66,
    pwd_len: 19,
    salt_len: 15,
    secret_len: 9,
    ad_len: 11,
  },
  {
    kind: 0,
    memory: 47,
    passes: 1,
    lanes: 3,
    out_len: 95,
    pwd_len: 25,
    salt_len: 17,
    secret_len: 0,
    ad_len: 4,
  },
  // Additional lane count 5 and 3-pass cross-lane sync boundaries.
  {
    kind: 2,
    memory: 41,
    passes: 2,
    lanes: 5,
    out_len: 32,
    pwd_len: 30,
    salt_len: 16,
    secret_len: 2,
    ad_len: 6,
  },
  {
    kind: 0,
    memory: 48,
    passes: 3,
    lanes: 3,
    out_len: 32,
    pwd_len: 33,
    salt_len: 16,
    secret_len: 0,
    ad_len: 12,
  },
  {
    kind: 1,
    memory: 96,
    passes: 2,
    lanes: 3,
    out_len: 48,
    pwd_len: 40,
    salt_len: 40,
    secret_len: 16,
    ad_len: 16,
  },
  {
    kind: 2,
    memory: 128,
    passes: 1,
    lanes: 4,
    out_len: 256,
    pwd_len: 128,
    salt_len: 64,
    secret_len: 64,
    ad_len: 64,
  },
]

///|
test "argon2 matches mooncrypt across kinds, rounding, lanes, and H-prime widths" {
  for idx in 0..<cross_cases.length() {
    let c = cross_cases[idx]
    assert_true(c.memory >= 8 * c.lanes)
    assert_true(c.salt_len >= 8)
    assert_true(c.out_len >= 4)
    let off = idx % 7
    let (pv, pbuf) = cross_view(c.pwd_len, idx + 1, off)
    let (sv, sbuf) = cross_view(c.salt_len, idx + 2, (off + 3) % 7)
    let (kv, kbuf) = cross_view(c.secret_len, idx + 3, (off + 5) % 7)
    let (av, abuf) = cross_view(c.ad_len, idx + 4, (off + 1) % 7)
    let params = @mc_argon.Params::new(
      memory=c.memory,
      passes=c.passes,
      lanes=c.lanes,
    )
    let own_kind = cross_own_kind(c.kind)
    let mc_kind = cross_mc_kind(c.kind)
    let ts = try! @argon2.hash(
      pv,
      sv,
      kind=own_kind,
      memory=c.memory,
      passes=c.passes,
      lanes=c.lanes,
      out_len=c.out_len,
      secret=kv,
      ad=av,
      simd=false,
    )
    let tv = try! @argon2.hash(
      pv,
      sv,
      kind=own_kind,
      memory=c.memory,
      passes=c.passes,
      lanes=c.lanes,
      out_len=c.out_len,
      secret=kv,
      ad=av,
      simd=true,
    )
    let tm = @mc_argon.key(
      pv,
      sv,
      secret=kv,
      ad=av,
      kind=mc_kind,
      params~,
      len=c.out_len,
    )
    assert_eq(ts.length(), c.out_len)
    assert_eq(tv.length(), c.out_len)
    assert_eq(tm.length(), c.out_len)
    assert_eq(ts, tv)
    assert_eq(ts, tm)
    // Verify canary bytes outside the borrowed views were not written.
    for i in 0..<(c.pwd_len + off + 8) {
      if i < off || i >= off + c.pwd_len {
        assert_eq(pbuf.unsafe_get(i), b'\xA5')
      }
    }
    for i in 0..<(c.salt_len + (off + 3) % 7 + 8) {
      let so = (off + 3) % 7
      if i < so || i >= so + c.salt_len {
        assert_eq(sbuf.unsafe_get(i), b'\xA5')
      }
    }
    assert_true(kbuf.length() >= kv.length())
    assert_true(abuf.length() >= av.length())
  }
}

///|
test "argon2 matches mooncrypt on RFC 9106 official vectors and hex anchors" {
  let pwd = Bytes::makei(32, _ => b'\x01')
  let salt = Bytes::makei(16, _ => b'\x02')
  let secret = Bytes::makei(8, _ => b'\x03')
  let ad = Bytes::makei(12, _ => b'\x04')
  let expected : Array[String] = [
    "512b391b6f1162975371d30919734294f868e3be3984f3c1a13a4db9fabe4acb", "c814d9d1dc7f37aa13f0d77f2494bda1c8de6b016dd388d29952a4c4672b6ce8",
    "0d640df58d78766c08c037a34a8b53c9d01ef0452d75b65eb52520e96b01e659",
  ]
  let kinds_own : Array[@argon2.Argon2Kind] = [
    @argon2.Argon2d,
    @argon2.Argon2i,
    @argon2.Argon2id,
  ]
  let kinds_mc : Array[@mc_argon.Kind] = [
    @mc_argon.Argon2d,
    @mc_argon.Argon2i,
    @mc_argon.Argon2id,
  ]
  let params = @mc_argon.Params::new(memory=32, passes=3, lanes=4)
  for i in 0..<3 {
    let ts = try! @argon2.hash(
      pwd,
      salt,
      kind=kinds_own[i],
      memory=32,
      passes=3,
      lanes=4,
      out_len=32,
      secret~,
      ad~,
      simd=false,
    )
    let tv = try! @argon2.hash(
      pwd,
      salt,
      kind=kinds_own[i],
      memory=32,
      passes=3,
      lanes=4,
      out_len=32,
      secret~,
      ad~,
      simd=true,
    )
    let tm = @mc_argon.key(
      pwd,
      salt,
      secret~,
      ad~,
      kind=kinds_mc[i],
      params~,
      len=32,
    )
    let want = bench_unhex(expected[i])
    assert_eq(ts, want)
    assert_eq(tv, want)
    assert_eq(tm, want)
  }
}
