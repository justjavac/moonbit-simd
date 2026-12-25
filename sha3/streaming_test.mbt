///|
/// Concatenates two `Bytes` values into a fresh `Bytes` for expected values.
fn concat_for_test(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  out.blit_from_bytes(0, a, 0, a.length())
  out.blit_from_bytes(a.length(), b, 0, b.length())
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Fixed-seed LCG stream anchors `(length, sha3_256_hex)` computed by Python `hashlib`.
fn t_stream_anchors() -> Array[(Int32, String)] {
  [
    (0, "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a"),
    (1, "ba86a2a6dac23e336a34b4337eb740d40d900fae703bf55dcde8430208bb82e8"),
    (2, "aa7e06036c032d141d421dc71d07bd571b191e6aedae607511adb3f9ea7b9d9e"),
    (3, "fed4c869345e153258d24672988e0119ceea66dbb96f1cd54cc8a7bdffe10683"),
    (7, "229b099de5e6a4109b9aed7149bebb82683135575145c13285250ebe84a2cbf0"),
    (31, "4c7d205006b8a44c567e7eeea2769efdbb4de860e0e5dae8a3c3c39fd0a40564"),
    (63, "a270b51c7a582d0ebef020009e21cc9b9a32252353d8a994a4fee6103465d6f8"),
    (64, "0339ed0155f7a26f96905d6b3a67e85c1dfb6b880bbf440898cc960089dfb806"),
    (65, "418c024d582ddf97830cb2b4ad39222df861b765f1c4a5789b35972dac4e5f81"),
    (134, "5dc04a15648ff3cd4e6d4745d99846c3d91d57d6f25c7c4de75bbdc810d868b6"),
    (135, "526ed14e493a54e6d9efa31e5a403d03bcb7a60a599ab5b77b94b15395520449"),
    (136, "dd374c0912dab26a7e82a2d270e4d16e896b82f5b9c9f6631b92ee2309ef09d0"),
    (137, "f06a7844ebb3e4191122a0bc3d974ff71e1598d8f3a6eacf7cc86240cf38c8a6"),
    (138, "aa47f8006a04d331c335304fe7c2635ebd54ec79ebe7fa9310ec7ce533510ff3"),
    (271, "ba288355174aa3c9b91b50e56e6722db985cb34f7f05f70fedeaf324c08b8787"),
    (272, "8668f8d19b8e54c48d2874af443538d59180d4430b0bbff3befe0ecdde74fbe1"),
    (273, "2b0e3ae860f8036d88af0fcf636809ca2cda15d1902da131a2a51c828143af6f"),
    (511, "b010110456029fe9a4de54b6248de841b13925f20f86bc7c42fbe68dda634440"),
    (512, "82cd8dd0af80da1accbaa8c92eff6f6872dc4e40cde6abb88dbfb0f38314919a"),
    (1000, "2dc65a4c880f35f45821368da597d596b9673824ea0c49cb00805bf9e0caab31"),
    (2048, "2d93a216c3a2f929b9018bf12008c7607bfb522f2bf6d556df5e98c5ffd68026"),
    (4097, "b0f4c55f787e351e5cfa24e710a38eea939bf11bd05e5fc2dd929b987c5cd85d"),
  ]
}

///|
test "streaming fixed chunk sizes match Python hashlib anchors and core Sha3" {
  let full = t_lcg_bytes(4097, 0x5A3C9D2BUL)
  let chunk_sizes : Array[Int32] = [1, 3, 7, 64, 135, 136, 137, 1024]
  for (n, hex_s) in t_stream_anchors() {
    let expected = t_hex_bytes(hex_s)
    assert_eq(@sha3.hash(full[:n], simd=false), expected)
    assert_eq(@sha3.hash(full[:n], simd=true), expected)
    assert_eq(@core_sha3.sum256(full[:n]), expected)
    for simd in [true, false] {
      for cs in chunk_sizes {
        let h = @sha3.Hasher::new(simd~)
        let core_h = @core_sha3.Sha3::new256()
        let mut pos = 0
        while pos < n {
          let left = n - pos
          let take = if cs < left { cs } else { left }
          // Slice at varying view-relative offsets with backing sentinels
          let padded = FixedArray::make(take + 7, b'\x99')
          padded.blit_from_bytes(3, full, pos, take)
          let pb = padded.unsafe_reinterpret_as_bytes()
          h.write(pb[3:3 + take])
          core_h.update(pb[3:3 + take])
          if take > 0 {
            h.write(pb[3:3])
          }
          pos += take
          assert_eq(h.digest(), h.digest())
        }
        h.write(full[n:n])
        assert_eq(h.digest(), expected)
        assert_eq(core_h.finish(), expected)
        assert_eq(core_h.finish(), core_h.finish())
      }
    }
  }
}

///|
test "streaming mid-stream non-consuming digests match every prefix anchor" {
  let full = t_lcg_bytes(4097, 0x5A3C9D2BUL)
  let anchors = t_stream_anchors()
  for simd in [true, false] {
    let h = @sha3.Hasher::new(simd~)
    let core_ref = @core_sha3.Sha3::new256()
    let mut prev = 0
    for (an, ahex) in anchors {
      let want = t_hex_bytes(ahex)
      let mut pos = prev
      let mut step_no = 0
      while pos < an {
        let want_step = step_no * 17 % 29 + 1
        let left = an - pos
        let take = if want_step < left { want_step } else { left }
        h.write(full[pos:pos + take])
        core_ref.update(full[pos:pos + take])
        pos += take
        step_no += 1
      }
      assert_eq(h.digest(), want)
      assert_eq(h.digest(), h.digest())
      assert_eq(h.digest(), core_ref.finish())
      assert_eq(core_ref.finish(), core_ref.finish())
      prev = an
    }
  }
}

///|
test "streaming random unaligned chunk views match core and one-shot" {
  let mut rng : UInt64 = 0x77778888UL
  for case_i in 0..<60 {
    rng = rng * 6364136223846793005UL + 1442695040888963407UL
    let n = (rng % 5000UL).to_int()
    let backing_seed = rng
    let backing = t_lcg_bytes(n + 64, backing_seed)
    let snap = t_lcg_bytes(n + 64, backing_seed)
    for simd in [true, false] {
      let h = @sha3.Hasher::new(simd~)
      let core_h = @core_sha3.Sha3::new256()
      let mut pos = 0
      while pos < n {
        rng = rng * 6364136223846793005UL + 1442695040888963407UL
        let want = (rng % 400UL).to_int() + 1
        let left = n - pos
        let take = if want < left { want } else { left }
        rng = rng * 6364136223846793005UL + 1442695040888963407UL
        // Unaligned subview of backing starting at pos (backing start offset varies by pos)
        let start = pos
        h.write(backing[start:start + take])
        core_h.update(backing[start:start + take])
        if (case_i & 7) == 0 {
          assert_eq(h.digest(), core_h.finish())
        }
        pos += take
      }
      assert_eq(h.digest(), @core_sha3.sum256(backing[:n]))
      assert_eq(h.digest(), @sha3.hash(backing[:n], simd=false))
      assert_eq(h.digest(), @sha3.hash(backing[:n], simd=true))
      assert_eq(core_h.finish(), h.digest())
      assert_eq(core_h.finish(), core_h.finish())
    }
    assert_eq(backing, snap)
  }
}

///|
test "digest is non-consuming and previously returned digests stay unchanged" {
  let msg = t_lcg_bytes(400, 0x5555UL)
  for simd in [true, false] {
    let h = @sha3.Hasher::new(simd~)
    h.write(msg[:134])
    let d134 = h.digest()
    assert_eq(d134, h.digest())
    h.write(msg[134:136])
    let d136 = h.digest()
    assert_eq(d134, @sha3.hash(msg[:134]))
    assert_eq(d136, @sha3.hash(msg[:136]))
    assert_eq(d134, @sha3.hash(msg[:134]))
    h.write(msg[136:137])
    assert_eq(h.digest(), @sha3.hash(msg[:137]))
    assert_eq(d136, @sha3.hash(msg[:136]))
  }
}

///|
test "reset clears state and buffer and preserves simd flag" {
  for simd in [true, false] {
    let h = @sha3.Hasher::new(simd~)
    for pre_len in [0, 1, 134, 135, 136, 137, 272] {
      h.write(t_lcg_bytes(pre_len, 99UL + pre_len.to_uint64()))
      let _ = h.digest()
      h.reset()
      assert_eq(h.digest(), @sha3.hash(b""), msg="empty digest after reset")
      assert_eq(h.digest(), @sha3.hash(b"", simd~))
      let next_msg = t_lcg_bytes(205, 777UL + pre_len.to_uint64())
      h.write(next_msg[:3])
      h.write(next_msg[3:])
      assert_eq(h.digest(), @sha3.hash(next_msg))
    }
  }
}

///|
test "copy is deep independent while plain assignment aliases" {
  for cut in [0, 1, 134, 135, 136, 137, 272] {
    for simd in [true, false] {
      let a = @sha3.Hasher::new(simd~)
      a.write(t_lcg_bytes(cut, 31UL + cut.to_uint64()))
      let b = a.copy()
      assert_false(physical_equal(a, b))
      let left = t_lcg_bytes(73, 500UL + cut.to_uint64())
      let right = t_lcg_bytes(199, 900UL + cut.to_uint64())
      a.write(left)
      b.write(right)
      assert_eq(
        a.digest(),
        @sha3.hash(
          concat_for_test(t_lcg_bytes(cut, 31UL + cut.to_uint64()), left),
        ),
      )
      assert_eq(
        b.digest(),
        @sha3.hash(
          concat_for_test(t_lcg_bytes(cut, 31UL + cut.to_uint64()), right),
        ),
      )
      b.reset()
      assert_eq(b.digest(), @sha3.hash(b""))
      assert_eq(
        a.digest(),
        @sha3.hash(
          concat_for_test(t_lcg_bytes(cut, 31UL + cut.to_uint64()), left),
        ),
      )

      let alias_h = a
      assert_true(physical_equal(a, alias_h))
      let before = a.digest()
      alias_h.write(b"xyz")
      assert_eq(a.digest(), alias_h.digest())
      assert_true(a.digest() != before)
    }
  }
}
