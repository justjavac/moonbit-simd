///|
/// Runs a `Pbkdf2Error`-raising action and captures its error if raised.
fn capture_pbkdf2_err(
  f : () -> Unit raise @pbkdf2.Pbkdf2Error,
) -> @pbkdf2.Pbkdf2Error? {
  try f() catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
test "invalid iteration counts raise exact InvalidIterationCount fields and Show" {
  let bad_iters = [0, -1, -7, -65536, -2147483647 - 1]
  for it in bad_iters {
    for kl in [1, 32, 16777216] {
      for simd in [false, true] {
        let err = capture_pbkdf2_err(fn() -> Unit raise @pbkdf2.Pbkdf2Error {
          ignore(@pbkdf2.key(b"password", b"salt", iter=it, key_len=kl, simd~))
        })
        assert_eq(err, Some(@pbkdf2.InvalidIterationCount(iter=it)))
        match err {
          Some(e) => {
            match e {
              @pbkdf2.InvalidIterationCount(iter=got) => assert_eq(got, it)
              _ => fail("expected InvalidIterationCount variant")
            }
            assert_eq(
              e.to_string(),
              "pbkdf2: invalid iteration count \{it}; expected iter >= 1",
            )
          }
          None => fail("expected InvalidIterationCount error")
        }
      }
    }
  }
  let sample = @pbkdf2.InvalidIterationCount(iter=0)
  assert_eq(
    sample.to_string(),
    "pbkdf2: invalid iteration count 0; expected iter >= 1",
  )
  assert_true(sample != @pbkdf2.InvalidIterationCount(iter=1))
  assert_true(sample != @pbkdf2.InvalidKeyLength(length=0))
}

///|
test "invalid key lengths raise exact InvalidKeyLength fields and Show without OOM" {
  let bad_lens = [0, -1, -99, 16777217, 16777218, 2000000000, 2147483647]
  for kl in bad_lens {
    for simd in [false, true] {
      let err = capture_pbkdf2_err(fn() -> Unit raise @pbkdf2.Pbkdf2Error {
        ignore(@pbkdf2.key(b"password", b"salt", iter=1, key_len=kl, simd~))
      })
      assert_eq(err, Some(@pbkdf2.InvalidKeyLength(length=kl)))
      match err {
        Some(e) => {
          match e {
            @pbkdf2.InvalidKeyLength(length=l) => assert_eq(l, kl)
            _ => fail("expected InvalidKeyLength variant")
          }
          assert_eq(
            e.to_string(),
            "pbkdf2: invalid key length \{kl}; expected 1..=16777216 (16 MiB cap)",
          )
        }
        None => fail("expected InvalidKeyLength error")
      }
    }
  }
}

///|
test "error precedence checks iter before key_len" {
  for pair in [(0, 0), (-1, -1), (0, 16777217), (-3, 2000000000)] {
    let (it, kl) = pair
    for simd in [false, true] {
      let err = capture_pbkdf2_err(fn() -> Unit raise @pbkdf2.Pbkdf2Error {
        ignore(@pbkdf2.key(b"pw", b"salt", iter=it, key_len=kl, simd~))
      })
      assert_eq(err, Some(@pbkdf2.InvalidIterationCount(iter=it)))
    }
  }
  let min_int32 = -2147483647 - 1
  let min_iter_err = capture_pbkdf2_err(fn() -> Unit raise @pbkdf2.Pbkdf2Error {
    ignore(@pbkdf2.key(b"pw", b"salt", iter=min_int32, key_len=min_int32))
  })
  assert_eq(min_iter_err, Some(@pbkdf2.InvalidIterationCount(iter=min_int32)))
}

///|
test "default parameters match Python iter=1000 key_len=32 and empty inputs" {
  let default_dk = @pbkdf2.key(b"password", b"salt")
  assert_eq(default_dk.length(), 32)
  assert_eq(
    default_dk,
    v_unhex("632c2812e46d4604102ba7618e9d6d7d2f8128f6266b4a03264d2a0460b7dcb3"),
  )
  let empty_cases = [
    (
      0, 0, 1, 32, "f7ce0b653d2d72a4108cf5abe912ffdd777616dbbb27a70e8204f3ae2d0f6fad",
    ),
    (
      0, 7, 3, 33, "b848cbcea0c5d2f85882d26820e77d6842dc6409233e4d1cb458271cf2829603cb",
    ),
    (
      5, 0, 3, 65, "0b3cb60a88671c4b5c4855b1b23d152607093ffb11d55bfd76fecd938d1f1557d63060bee7c2c8a9f628d3f6d3f97ecb4ecde95ac0e4e982c72033414ecb82c133",
    ),
    (
      0, 0, 2, 129, "97398411d6aea43a77acef92226ab8278d4db0668bd1d7a76a725f7680ac45c504d715e13d3c31a6c1539b9713ea6916da72027e1b2f37962f8bf0306ae25840982bedced4fff35e2f9d5c2ba64777683a1076bf9a594eb04e9755d5a0768eef261c181f691e41489973cc4d8729f77a5d6d0b368e2a1c0261980b5d822cdf2bc4",
    ),
  ]
  for row in empty_cases {
    let (plen, slen, it, kl, want_h) = row
    let pw = v_pw(plen)
    let salt = v_salt(slen)
    let want = v_unhex(want_h)
    assert_eq(@pbkdf2.key(pw, salt, iter=it, key_len=kl, simd=false), want)
    assert_eq(@pbkdf2.key(pw, salt, iter=it, key_len=kl, simd=true), want)
  }
}

///|
test "output is fresh non-aliasing Bytes and password/salt are never retained" {
  let pw_buf = FixedArray::make(80, b'\x00')
  let salt_buf = FixedArray::make(40, b'\x00')
  for i in 0..<80 {
    pw_buf[i] = ((i * 17 + 3) & 0xFF).to_byte()
  }
  for i in 0..<40 {
    salt_buf[i] = ((i * 31 + 7) & 0xFF).to_byte()
  }
  let pw_bytes : Bytes = pw_buf.unsafe_reinterpret_as_bytes()
  let salt_bytes : Bytes = salt_buf.unsafe_reinterpret_as_bytes()
  let pw_view = pw_bytes[5:70]
  let salt_view = salt_bytes[3:29]
  let want_d1 = v_unhex(
    "6fed86045905680f2cfae479bbdbf603b405361913c2ffcbf3167d869513516f8fa0e0508290d212a63063fc0c4a831876bd001d92da639af200b198930d29b250410b3baade40dee8123f13bb57b5a6d4eaa7ddd6bbc8b3d1f5a5982629b31fc45dc7f0102dccbf5c623a90863a80af689b9cdd53897282d585d7ff18328b6d1063b7d45568921c2c92a73f16a6c974ac8592a0ef04d92bcd3b77ffacafc08d",
  )
  let d1 = @pbkdf2.key(pw_view, salt_view, iter=16, key_len=160, simd=false)
  let d2 = @pbkdf2.key(pw_view, salt_view, iter=16, key_len=160, simd=true)
  assert_eq(d1, want_d1)
  assert_eq(d1, d2)
  assert_true(!physical_equal(d1, d2))
  let snapshot = d1[:].to_owned()
  for i in 0..<80 {
    pw_buf[i] = 0xFF
  }
  for i in 0..<40 {
    salt_buf[i] = 0x00
  }
  assert_eq(d1, snapshot)
  assert_eq(d2, snapshot)
  let after_pw_mut = @pbkdf2.key(
    pw_view,
    salt_view,
    iter=16,
    key_len=160,
    simd=true,
  )
  assert_eq(
    after_pw_mut,
    @pbkdf2.key(pw_view, salt_view, iter=16, key_len=160, simd=false),
  )
  assert_true(after_pw_mut != snapshot)
  assert_eq(
    after_pw_mut,
    v_unhex(
      "a1c912edec7bac5a481c1694f37835416d94af70f660e52cb2c4f2e07ddaca5a2075ab743b2f957e7fe37ab8d78dfd1fd198745b94fd9e4da8d09667036bd7eeabb7352a8cb62262543cd2dd8d7f14e53378280fcf791f655adadae1d9a7f3383b1f58c321e480570006b09c971afaaf4da0a72e43ce08f3fce8c103e0e1d2668bf74c8c99f800e3ea5a72f456798657bb9b18ea6ab444a266558e9bcdcf20c7",
    ),
  )
  let fresh = @pbkdf2.key(pw_view, salt_view, iter=16, key_len=160, simd=false)
  assert_eq(fresh, after_pw_mut)
}

///|
test "doc and README example expressions match Python-verified byte literals" {
  let dk1 = @pbkdf2.key(b"password", b"salt", iter=1, key_len=16)
  assert_eq(
    dk1, b"\x12\x0f\xb6\xcf\xfc\xf8\xb3\x2c\x43\xe7\x22\x52\x56\xc4\xf8\x37",
  )
  let dk2 = @pbkdf2.key(b"password", b"salt", iter=2, key_len=32)
  assert_eq(
    dk2, b"\xae\x4d\x0c\x95\xaf\x6b\x46\xd3\x2d\x0a\xdf\xf9\x28\xf0\x6d\xd0\x2a\x30\x3f\x8e\xf3\xc2\x51\xdf\xd6\xe2\xd8\x5a\x95\x47\x4c\x43",
  )
  let pw = b"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_0123456789abcdef"
  let salt = b"salt0123456789ab"
  assert_eq(
    @pbkdf2.key(pw, salt, iter=3, key_len=20, simd=true),
    b"\x9b\xf1\x5c\xa3\x3e\x39\x5a\x2c\x74\x10\x02\x30\xae\x90\x95\x90\x46\x29\x2b\xf1",
  )
  let err_iter = try {
    ignore(@pbkdf2.key(b"password", b"salt", iter=0, key_len=0))
    -1
  } catch {
    @pbkdf2.InvalidIterationCount(iter=i) => i
    _ => -2
  }
  assert_eq(err_iter, 0)
  let err_len = try {
    ignore(@pbkdf2.key(b"password", b"salt", iter=1, key_len=0))
    -1
  } catch {
    @pbkdf2.InvalidKeyLength(length=l) => l
    _ => -2
  }
  assert_eq(err_len, 0)
}
