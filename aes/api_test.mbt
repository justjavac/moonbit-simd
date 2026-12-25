///|
/// Runs a raising `AesError` action and captures its error, if any.
fn capture_aes_error(f : () -> Unit raise @aes.AesError) -> @aes.AesError? {
  try f() catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
/// Formats an optional `AesError` via `to_string` (or `"none"`).
fn aes_err_string(e : @aes.AesError?) -> String {
  match e {
    Some(err) => err.to_string()
    None => "none"
  }
}

///|
test "AesError variants, Eq equality, and Show strings are exact" {
  assert_eq(aes_err_string(None), "none")
  for n in [0, 1, 15, 17, 23, 25, 31, 33, 64] {
    let key = Bytes::make(n, b'\x00')
    let e1 = capture_aes_error(fn() -> Unit raise @aes.AesError {
      ignore(@aes.Cipher::new(key, simd=false))
    })
    let e2 = capture_aes_error(fn() -> Unit raise @aes.AesError {
      ignore(@aes.Cipher::new(key[:], simd=true))
    })
    let want : @aes.AesError? = Some(@aes.InvalidKeyLength(length=n))
    assert_eq(e1, want)
    assert_eq(e2, want)
    assert_true(e1 == Some(@aes.InvalidKeyLength(length=n)))
    assert_false(e1 == Some(@aes.InvalidKeyLength(length=n + 1)))
    assert_true(e1 != Some(@aes.InvalidIvLength(length=n)))
    assert_eq(
      aes_err_string(e1),
      "aes: invalid key length \{n}; expected 16, 24, or 32 bytes",
    )
    match e1 {
      Some(err) => assert_eq("\{err}", aes_err_string(e1))
      None => fail("expected key length error")
    }
  }
  let c = try! @aes.Cipher::new(Bytes::make(16, b'\x11')[:])
  for n in [0, 1, 15, 17, 32, 48] {
    let input = Bytes::make(n, b'\x00')
    assert_eq(
      capture_aes_error(fn() -> Unit raise @aes.AesError {
        ignore(c.encrypt_block(input))
      }),
      Some(@aes.InvalidBlockLength(length=n)),
    )
    assert_eq(
      capture_aes_error(fn() -> Unit raise @aes.AesError {
        ignore(c.decrypt_block(input))
      }),
      Some(@aes.InvalidBlockLength(length=n)),
    )
    assert_eq(
      aes_err_string(
        capture_aes_error(fn() -> Unit raise @aes.AesError {
          ignore(c.encrypt_block(input))
        }),
      ),
      "aes: invalid block input length \{n}; expected 16 or a multiple of 16 bytes",
    )
  }
  for n in [1, 2, 15, 17, 31, 33, 47, 129] {
    let input = Bytes::make(n, b'\x00')
    assert_eq(
      capture_aes_error(fn() -> Unit raise @aes.AesError {
        ignore(c.encrypt_blocks(input))
      }),
      Some(@aes.InvalidBlockLength(length=n)),
    )
    assert_eq(
      capture_aes_error(fn() -> Unit raise @aes.AesError {
        ignore(c.decrypt_blocks(input))
      }),
      Some(@aes.InvalidBlockLength(length=n)),
    )
  }
  for n in [0, 1, 12, 15, 17, 32] {
    let iv = Bytes::make(n, b'\x00')
    for input in [b"", b"abc"[:].to_owned(), kat_prng_bytes(33, 99U)] {
      assert_eq(
        capture_aes_error(fn() -> Unit raise @aes.AesError {
          ignore(c.ctr_xor(iv, input))
        }),
        Some(@aes.InvalidIvLength(length=n)),
      )
      assert_eq(
        aes_err_string(
          capture_aes_error(fn() -> Unit raise @aes.AesError {
            ignore(c.ctr_xor(iv, input))
          }),
        ),
        "aes: invalid CTR IV length \{n}; expected 16 bytes",
      )
    }
  }
}

///|
test "empty inputs and raw ECB determinism behave as documented" {
  for klen in [16, 24, 32] {
    let key = kat_prng_bytes(klen, 1000U + klen.reinterpret_as_uint())
    for simd in [false, true] {
      let c = try! @aes.Cipher::new(key, simd~)
      assert_eq(try! c.encrypt_blocks(b""), b"")
      assert_eq(try! c.decrypt_blocks(b""), b"")
      let iv = kat_prng_bytes(16, 2000U)
      assert_eq(try! c.ctr_xor(iv, b""), b"")
      let blk = kat_prng_bytes(16, 3000U)
      let two = blk + blk
      let enc = try! c.encrypt_blocks(two)
      assert_eq(enc[:16].to_owned(), enc[16:].to_owned())
      assert_eq(enc[:16].to_owned(), try! c.encrypt_block(blk))
    }
  }
}

///|
test "block counts 0..100 plus batch boundaries match scalar, blockwise, and roundtrip" {
  let extra = [111, 127, 128, 129, 200]
  for klen in [16, 24, 32] {
    let key = kat_prng_bytes(klen, 0x9911U + klen.reinterpret_as_uint())
    let cs = try! @aes.Cipher::new(key, simd=false)
    let cv = try! @aes.Cipher::new(key, simd=true)
    for nblocks in 0..<=100 {
      let nbytes = nblocks * 16
      let off = nblocks * 5 % 16
      let backing = FixedArray::make(nbytes + off + 11, b'\xC3')
      let payload = kat_prng_bytes(
        nbytes,
        0x5555U + nblocks.reinterpret_as_uint(),
      )
      backing.blit_from_bytes(off, payload, 0, nbytes)
      let bb = backing.unsafe_reinterpret_as_bytes()
      let view = bb[off:off + nbytes]
      let es = try! cs.encrypt_blocks(view)
      let ev = try! cv.encrypt_blocks(view)
      assert_eq(es, ev)
      assert_eq(es.length(), nbytes)
      let refbuf = FixedArray::make(nbytes, b'\x00')
      for b in 0..<nblocks {
        let blk = try! cs.encrypt_block(view[b * 16:(b + 1) * 16])
        refbuf.blit_from_bytes(b * 16, blk, 0, 16)
      }
      assert_eq(es, refbuf.unsafe_reinterpret_as_bytes())
      let ds = try! cs.decrypt_blocks(view)
      let dv = try! cv.decrypt_blocks(view)
      assert_eq(ds, dv)
      assert_eq(try! cs.decrypt_blocks(es), view.to_owned())
      assert_eq(try! cv.decrypt_blocks(ev), view.to_owned())
      if nbytes >= 16 {
        assert_eq(
          try! cs.decrypt_block(es[:16]),
          try! cv.decrypt_block(ev[:16]),
        )
      }
      for j in 0..<off {
        assert_eq(backing[j], b'\xC3')
      }
      for j in (off + nbytes)..<backing.length() {
        assert_eq(backing[j], b'\xC3')
      }
    }
    for nblocks in extra {
      let p = kat_prng_bytes(nblocks * 16, nblocks.reinterpret_as_uint() * 77U)
      assert_eq(try! cs.encrypt_blocks(p), try! cv.encrypt_blocks(p))
      assert_eq(try! cs.decrypt_blocks(p), try! cv.decrypt_blocks(p))
    }
    let p = kat_prng_bytes(40 * 16, 0xBEEFU)
    let full = try! cv.encrypt_blocks(p)
    for cut in [0, 1, 3, 7, 8, 9, 15, 16, 17, 31, 32, 39, 40] {
      let a = try! cv.encrypt_blocks(p[0:cut * 16])
      let b = try! cv.encrypt_blocks(p[cut * 16:40 * 16])
      assert_eq(a + b, full)
    }
  }
}

///|
/// Returns an unaligned IV start offset derived from `koff` (`0..15`).
fn iv_off_start(koff : Int32) -> Int32 {
  (koff * 3 + 1) % 16
}

///|
test "unaligned views ending at exact backing end never over-read" {
  let key_full = kat_prng_bytes(64, 0x1234ABCDU)
  for klen in [16, 24, 32] {
    for koff in [0, 1, 2, 7, 15] {
      let key_buf = FixedArray::make(koff + klen, b'\xEE')
      key_buf.blit_from_bytes(koff, key_full, 10, klen)
      let kb = key_buf.unsafe_reinterpret_as_bytes()
      let key_view = kb[koff:koff + klen]
      for simd in [false, true] {
        let c = try! @aes.Cipher::new(key_view, simd~)
        let c_s = try! @aes.Cipher::new(key_view, simd=false)
        for nblocks in [0, 1, 2, 3, 7, 8, 9, 15, 16, 17, 31, 32] {
          let nbytes = nblocks * 16
          let data = kat_prng_bytes(
            koff + nbytes + 8,
            (nblocks * 131 + koff).reinterpret_as_uint(),
          )
          let iv = kat_prng_bytes(32, (koff * 977 + 5).reinterpret_as_uint())
          let iv_end = iv[iv_off_start(koff):iv_off_start(koff) + 16]
          let iv_exact = iv[iv.length() - 16:iv.length()]
          let plain_view = data[koff:koff + nbytes]
          assert_eq(
            try! c.encrypt_blocks(plain_view),
            try! c_s.encrypt_blocks(plain_view),
          )
          assert_eq(
            try! c.decrypt_blocks(plain_view),
            try! c_s.decrypt_blocks(plain_view),
          )
          assert_eq(
            try! c.ctr_xor(iv_end, plain_view),
            try! c_s.ctr_xor(iv_end, plain_view),
          )
          assert_eq(
            try! c.ctr_xor(iv_exact, plain_view),
            try! c_s.ctr_xor(iv_exact, plain_view),
          )
          assert_eq(
            try! c.ctr_xor(iv_exact, data[koff:]),
            try! c_s.ctr_xor(iv_exact, data[koff:]),
          )
        }
      }
    }
  }
}

///|
test "key non-retention survives caller key buffer overwrite" {
  for klen in [16, 24, 32] {
    let orig_key = kat_prng_bytes(klen, 0x2468U + klen.reinterpret_as_uint())
    let ref_key = orig_key
    let pt = kat_prng_bytes(64, 0x1357U)
    let iv = kat_prng_bytes(16, 0x2468U)
    for simd in [false, true] {
      let kf = FixedArray::make(klen + 24, b'\x00')
      for i in 0..<klen {
        kf[5 + i] = orig_key[i]
      }
      let kbytes = kf.unsafe_reinterpret_as_bytes()
      let key_view = kbytes[5:5 + klen]
      let cref = try! @aes.Cipher::new(ref_key, simd=false)
      let c = try! @aes.Cipher::new(key_view, simd~)
      let expected_enc = try! cref.encrypt_blocks(pt)
      let expected_dec = try! cref.decrypt_blocks(expected_enc)
      let expected_ctr = try! cref.ctr_xor(iv, pt)
      assert_eq(try! c.encrypt_blocks(pt), expected_enc)
      for fill in [b'\xFF', b'\x00', b'\xA5'] {
        for j in 0..<kf.length() {
          kf[j] = fill
        }
        assert_eq(try! c.encrypt_blocks(pt), expected_enc)
        assert_eq(try! c.decrypt_blocks(expected_enc), expected_dec)
        assert_eq(try! c.ctr_xor(iv, pt), expected_ctr)
        assert_eq(try! c.copy().encrypt_blocks(pt), expected_enc)
      }
    }
  }
}

///|
test "copy is deep and independent while assignment aliases" {
  for klen in [16, 24, 32] {
    let key = kat_prng_bytes(klen, 0xABCDU + klen.reinterpret_as_uint())
    let pt = kat_prng_bytes(160, 0x9988U)
    let iv = kat_prng_bytes(16, 0x7766U)
    for simd in [false, true] {
      let a = try! @aes.Cipher::new(key, simd~)
      let alias_a = a
      let b = a.copy()
      let c = a.copy()
      assert_true(physical_equal(a, alias_a))
      assert_true(!physical_equal(a, b))
      assert_true(!physical_equal(b, c))
      assert_eq(a.encrypt_blocks(pt), b.encrypt_blocks(pt))
      assert_eq(a.decrypt_blocks(pt), b.decrypt_blocks(pt))
      assert_eq(a.ctr_xor(iv, pt), b.ctr_xor(iv, pt))
      assert_eq(a.encrypt_block(pt[:16]), b.encrypt_block(pt[:16]))
      assert_eq(a.decrypt_block(pt[:16]), b.decrypt_block(pt[:16]))
      assert_eq(a.copy().encrypt_blocks(pt), b.encrypt_blocks(pt))
    }
  }
}

///|
test "every key offset 0..15 pairs with every input offset 0..15 identically" {
  for klen in [16, 24, 32] {
    let kraw = kat_prng_bytes(klen + 16, 0x4321U + klen.reinterpret_as_uint())
    let praw = kat_prng_bytes(9 * 16 + 16, 0x8765U + klen.reinterpret_as_uint())
    for koff in 0..<16 {
      let kview = kraw[koff:koff + klen]
      let cref_k = try! @aes.Cipher::new(kview, simd=false)
      for ioff in 0..<16 {
        let view = praw[ioff:ioff + 9 * 16]
        let want_enc = try! cref_k.encrypt_blocks(view)
        assert_eq(try! cref_k.decrypt_blocks(want_enc), view.to_owned())
        for simd in [false, true] {
          let c = try! @aes.Cipher::new(kview, simd~)
          assert_eq(try! c.encrypt_blocks(view), want_enc)
          assert_eq(try! c.decrypt_blocks(want_enc), view.to_owned())
        }
      }
    }
  }
}

///|
test "CTR low-word carry at every lane offset matches byte-bumped counter" {
  for klen in [16, 24, 32] {
    let key = kat_prng_bytes(klen, 0xFEEDU + klen.reinterpret_as_uint())
    let c_s = try! @aes.Cipher::new(key, simd=false)
    let c_v = try! @aes.Cipher::new(key, simd=true)
    for back in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 14, 15, 16, 17, 31, 33] {
      // Construct IV whose low 64-bit word ends in back 0xFF bytes before 0x00-free positions
      let iv_arr = FixedArray::make(16, b'\x11')
      for i in 8..<16 {
        iv_arr[i] = b'\xFF'
      }
      iv_arr[15] = (0x100 - back).to_byte()
      if back == 0 {
        iv_arr[15] = b'\xFF'
      }
      let iv_b : Bytes = iv_arr.unsafe_reinterpret_as_bytes()
      for n in [1, 15, 16, 31, 32, 33, 64, 127, 128, 129, 200] {
        let msg = kat_prng_bytes(
          n,
          n.reinterpret_as_uint() * 31U + back.reinterpret_as_uint(),
        )
        // Independent byte-wise big-endian bump oracle
        let cb = FixedArray::make(16, b'\x00')
        for i in 0..<16 {
          cb[i] = iv_b[i]
        }
        let expected = FixedArray::make(n, b'\x00')
        let mut pos = 0
        while pos < n {
          let ks = try! c_s.encrypt_block(cb.unsafe_reinterpret_as_bytes()[:])
          let take = if n - pos < 16 { n - pos } else { 16 }
          for j in 0..<take {
            expected[pos + j] = msg[pos + j] ^ ks[j]
          }
          let mut k = 15
          while k >= 0 {
            if cb[k] == b'\xFF' {
              cb[k] = b'\x00'
              k -= 1
            } else {
              cb[k] = (cb[k].to_int() + 1).to_byte()
              break
            }
          }
          pos += take
        }
        assert_eq(
          try! c_s.ctr_xor(iv_b, msg),
          expected.unsafe_reinterpret_as_bytes(),
        )
        assert_eq(
          try! c_v.ctr_xor(iv_b, msg),
          expected.unsafe_reinterpret_as_bytes(),
        )
      }
    }
  }
}

///|
test "CTR prefix consistency, statelessness, and input non-mutation" {
  for klen in [16, 24, 32] {
    let key = kat_prng_bytes(klen, 0x3141U + klen.reinterpret_as_uint())
    let cs = try! @aes.Cipher::new(key, simd=false)
    let cv = try! @aes.Cipher::new(key, simd=true)
    let iv_back = FixedArray::make(32, b'\x5A')
    let iv_src = kat_prng_bytes(16, 0x2718U)
    iv_back.blit_from_bytes(9, iv_src, 0, 16)
    let iv_back_bytes = iv_back.unsafe_reinterpret_as_bytes()
    let iv = iv_back_bytes[9:25]
    let msg_back = FixedArray::make(320, b'\x5A')
    let msg_src = kat_prng_bytes(300, 0x1618U)
    msg_back.blit_from_bytes(7, msg_src, 0, 300)
    let msg_back_bytes = msg_back.unsafe_reinterpret_as_bytes()
    let msg = msg_back_bytes[7:307]
    let full = try! cs.ctr_xor(iv, msg)
    assert_eq(try! cv.ctr_xor(iv, msg), full)
    for k in 0..<=200 {
      assert_eq(try! cs.ctr_xor(iv, msg[:k]), full[:k].to_owned())
      assert_eq(try! cv.ctr_xor(iv, msg[:k]), full[:k].to_owned())
    }
    for k in [201, 233, 255, 256, 257, 299, 300] {
      assert_eq(try! cv.ctr_xor(iv, msg[:k]), full[:k].to_owned())
    }
    let _ = try! cs.encrypt_blocks(msg[:160])
    assert_eq(try! cs.ctr_xor(iv, msg), full)
    assert_eq(try! cv.ctr_xor(iv, msg), full)
    for j in 0..<7 {
      assert_eq(msg_back[j], b'\x5A')
    }
    for j in 307..<320 {
      assert_eq(msg_back[j], b'\x5A')
    }
    for j in 0..<9 {
      assert_eq(iv_back[j], b'\x5A')
    }
    for j in 25..<32 {
      assert_eq(iv_back[j], b'\x5A')
    }
  }
}
