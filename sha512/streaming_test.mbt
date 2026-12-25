// Streaming, state, and ownership tests with offline hashlib.sha512 anchors.

///|
/// Streaming anchor lengths and offline `hashlib.sha512` hex digests of `lcg_bytes(n, seed)`.
fn stream_anchor_cases() -> Array[(Int32, UInt64, String)] {
  [
    (
      0, 987654321UL, "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
    ),
    (
      1, 987654352UL, "fa6f6903195948c2478952c354c2f638649d9042f876171d9673680156152c5ed2ad20840029dfb994cd71648708c0d40087f7c4390c7925d0da70e2715550b5",
    ),
    (
      2, 987654383UL, "c930d07c2042c77f14aade2b9356667e0d3e1a53c991d101d46c345762b9ab393058c363272c2c70809b795585ed84fa042899cba6aae84019fd435c7e45f182",
    ),
    (
      111, 987657762UL, "70eea582ceef133a13bb1a99c2446f2da72a57a0c84529fb06cb05eff6e572c8ee067129813f864f02e4a6425a98afb7f80e16ed9a5ab1347b5c6efb80a9de17",
    ),
    (
      112, 987657793UL, "26e7c51bba5b1d4fbe1f3759b1bc0f8324525d5fb8e2d1958e30d86094c50011d30604571941abdc79ca8291d4531cab98051ebe47736373d6d10b5c66e9105a",
    ),
    (
      113, 987657824UL, "40ac9b843d0e8015d936f3c538f101da02714db0b964f3ff1d656f31bd58538194cf174b2605f419af47f2a140f9f6a8c68f31353dd5c585faefc56010608594",
    ),
    (
      127, 987658258UL, "3727d0af1b95a0b5c132277d9be7fd7593ad6d20d9d1aab11fe40c7540526b70263133563fb9a51807e7609c225514684915dc1f5a15eb95acebe072ac395339",
    ),
    (
      128, 987658289UL, "7f3a22054e9be660b1d355d821b3c602e2660fb4e4f24d4c8e0c38acaf566e2bcf1bba7cea93b23a2d91f15be0faede9f3f72430a643522e84d1400810083586",
    ),
    (
      129, 987658320UL, "651131526cd70f3bce5afd80ae7cb86bc3a3ba75aeb5f94b574b921c0a7d2ab61d12c6dba3d5efd1d72927f6e2cdcbd4b495b2e51d8216c7dda2b075d6f1212e",
    ),
    (
      223, 987661234UL, "5de7c064a9f4fc962a0be038221b091ec018e42f081c428d51e24bf5ecf9b561c8395803e6b927fa23cffacd6c2f3e0203e6241c781ef4c20a27bce42e847c40",
    ),
    (
      224, 987661265UL, "72eca67baccd9ab6a634529968ff31e09fd30bb5f845ca2ef2274c927201e3ab7a2afb36e9f264791b0a593175f2d29fd7d78c98c9a5819728c7314e7667efd5",
    ),
    (
      225, 987661296UL, "9af7ae2336a9ff710c065316ea37d45b8434fd23dc5de4a125365c95d143a3d14c8e92ded1c08bf47b3c2aef185b4605362b83e0a3b26602ceb8f2c08b0c663e",
    ),
    (
      255, 987662226UL, "6da132045e7d9d3407e0c12132751ed38ff1363e901e8666fdd95c6cc3a5efabd48cf1b6fc8706760abbf6af5a64b3863c3a287cb91cbf769fabc2c77441fe5e",
    ),
    (
      256, 987662257UL, "2065d67c0ac7b5eeeb728103b1bae3768e9f7a28173feead143ecc9c3ab66a5de08f32cc500b4ace8ce7fedc79864f9942bf6a04e15601f82b7f6473b9f20829",
    ),
    (
      257, 987662288UL, "a376e48b9f45b99d2e77db930e94bc6181b07173738dac847ac87d15344a677ca18f361d8b512e36bbf09cbc5bc44eabda21e1903a48f8c350e47b181af969d6",
    ),
    (
      1000, 987685321UL, "7a43ffc67963c038544e1b0156b4c9e2a471e250ec2ead72435cf064b07d8f7e5d1a96f43020d9a2573d9f0ba27aedbb9a613e76e74f15200c419c9c2d584abf",
    ),
    (
      1024, 987686065UL, "b64e2a80025377ffe7bf82aa9e3a3383850125d056d70ca07c84f4181eee8ba9759b4e6a2455e9fde814926b1cfbbe39abfeb56afa7e89171b9e09b18eaf1129",
    ),
    (
      4096, 987781297UL, "1e54cd28d7b127ac619c49232e5b45c12ea6ab39670ce998028a51326cfad4787b6621c6467808b3c439bbeb49b823b927b5668feff036ab1872d9d89e356929",
    ),
    (
      65536, 989685937UL, "c628c87f2f46f6fc6dad718c90f05fa992d39cc4671f2e1bd6f6411e04b9d694f3d212ef8c4a87b3296f07fb17c78f7723c4ac8f20841c10ea8134f1e7a70024",
    ),
  ]
}

///|
/// Prefix lengths of `lcg_bytes(900, 0x5A512UL)` with their Python `hashlib.sha512` hex digests.
fn prefix_expected_cases() -> Array[(Int32, String)] {
  [
    (
      0, "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
    ),
    (
      1, "fe73178eab67e259020a4f95c24f658547b44a868cfae593cfe11192c3a8ecb3ce957bfc0335a4cb7b32b7373a2e4053c912ec2721067341ceb00d8f48b144f0",
    ),
    (
      111, "839834c626b884b6ea05f70faf01ac1ac9970ac7b8d15d6522eb40c9c6e299835145d4dec749bbef548661d5c101dd6ab43b903f527f1d35211fe7b0e99e9831",
    ),
    (
      112, "5145ae902f15894881c9d4efe4fc85e17546a6d7652fb2e5e09fba11983f98669d5e76801b725dff45357f0daa4f077caea15764539a30a6e3bd30dd568a3534",
    ),
    (
      127, "33960b65bd9b529b87577ad5e3d998283f3477e084335eb7b8cd367dbbc4ed2ca5730dc4de46d300653be3129bc296de76a641209e1e80d71db91fddb4853b1e",
    ),
    (
      128, "fd5a0d87a42564f57fe26e94d50e3e332a3d941eb85718a87e3d8dc9c1f61be41912dd60bd81b24dbf61d72314268bdd7d14eca6da6fbf66839034c0101eb772",
    ),
    (
      223, "01fb26d6bed73a5a2969b12d4bfca01419341355d73fcb6c511f8201c3ccd093a9164dd784c8ff6da9ffa90cdfc60d2635111934db5fc285649ab73e638a3e68",
    ),
    (
      224, "6f294725bd600cf86e71d1fb869badfbb91d342c879b9fc82f3d6dec48f159b889b8c68a508629d5578bc6cf382420f39fb9b6c394b57697fc4af59385954992",
    ),
    (
      300, "8405f40d57781114f73e2db5d547fb8af1303364a5305d108330d6af93e96840de2a521b58fee3cc7074fbcbb4cc71c4fe6a43c56c5711b987607dc3017e6d78",
    ),
    (
      500, "3a850e28c481306997245f0e61a87682af8db658eb8ae218a5fa8d5968f4dd59bab4d1911fec5c478e80723dbab1e9a69cca2f8d670f8bfc50a5532e20e0dc35",
    ),
  ]
}

///|
/// Concatenates two `Bytes` values into a fresh `Bytes` for expected values.
fn concat_two(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  out.blit_from_bytes(0, a, 0, a.length())
  out.blit_from_bytes(a.length(), b, 0, b.length())
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Feeds `msg` into `h` at unaligned offset `off` in sentinel-padded backing
/// bytes in fixed `cs` steps, interleaving zero-length writes at nonzero
/// offsets, and checks final digest equals Python-derived `expected`.
fn feed_fixed_and_check(
  h : @sha512.Hasher,
  msg : Bytes,
  off : Int32,
  cs : Int32,
  expected : Bytes,
) -> Unit raise {
  let n = msg.length()
  let backing_arr = FixedArray::make(n + off + 32, b'\xEE')
  backing_arr.blit_from_bytes(off, msg, 0, n)
  let raw = backing_arr.unsafe_reinterpret_as_bytes()
  let mut pos = 0
  while pos < n {
    h.write(raw[off + pos:off + pos])
    let left = n - pos
    let take = if cs < left { cs } else { left }
    h.write(raw[off + pos:off + pos + take])
    pos += take
  }
  h.write(raw[off + n:off + n])
  assert_eq(h.digest(), expected)
  if off > 0 {
    assert_eq(raw[off - 1], b'\xEE')
  }
}

///|
test "streaming fixed chunk sizes match embedded hashlib anchors on all backends" {
  let chunk_sizes = [1, 2, 7, 63, 64, 127, 128, 129, 255, 1000]
  for (n, seed, hex) in stream_anchor_cases() {
    let msg = lcg_bytes(n, seed)
    let expected = hex_to_bytes(hex)
    assert_eq(msg.length(), n)
    for simd in [true, false] {
      assert_eq(@sha512.hash(msg[:], simd~), expected)
      for cs in chunk_sizes {
        if n > 4096 && cs < 32 {
          continue
        }
        let h = @sha512.Hasher::new(simd~)
        feed_fixed_and_check(h, msg, cs % 16, cs, expected)
      }
    }
  }
}

///|
test "streaming random chunk sizes including zero writes match hashlib anchors" {
  let mut rng : UInt64 = 0x123456789ABCDEFUL
  for (n, seed, hex) in stream_anchor_cases() {
    let msg = lcg_bytes(n, seed)
    let expected = hex_to_bytes(hex)
    for simd in [true, false] {
      let h = @sha512.Hasher::new(simd~)
      let backing_arr = FixedArray::make(n + 37, b'\x5A')
      backing_arr.blit_from_bytes(11, msg, 0, n)
      let view_all = backing_arr.unsafe_reinterpret_as_bytes()[11:11 + n]
      assert_eq(view_all.start_offset(), 11)
      let mut pos = 0
      while pos < n {
        rng = rng * 6364136223846793005UL + 1442695040888963407UL
        // Every 5th step forces a zero-length write before the real chunk.
        if pos % 5 == 0 {
          h.write(view_all[pos:pos])
        }
        let take_max = ((rng >> 32) % 400UL).to_int() % 191
        let left = n - pos
        let take = if take_max < left { take_max } else { left }
        h.write(view_all[pos:pos + take])
        pos += take
      }
      h.write(view_all[n:n])
      assert_eq(h.digest(), expected)
    }
  }
}

///|
test "digest is non-consuming, repeatable, and matches hashlib of prefixes" {
  let full = lcg_bytes(900, 0x5A512UL)
  let cases = prefix_expected_cases()
  for simd in [true, false] {
    let h = @sha512.Hasher::new(simd~)
    let mut cur = 0
    for (target, hex) in cases {
      let steps = [13, 47, 64, 3, 129]
      let mut si = 0
      while cur < target {
        let left = target - cur
        let want = steps[si % steps.length()]
        let take = if want < left { want } else { left }
        h.write(full[cur:cur + take])
        cur += take
        si += 1
      }
      let expected = hex_to_bytes(hex)
      let d1 = h.digest()
      let d2 = h.digest()
      assert_eq(d1, expected)
      assert_eq(d2, expected)
      assert_eq(@sha512.hash(full[0:target], simd~), expected)
    }
    let h2 = @sha512.Hasher::new(simd~)
    h2.write(full[0:112])
    let snap = h2.digest()
    h2.write(full[112:300])
    assert_eq(snap, hex_to_bytes(cases[3].1))
    assert_eq(h2.digest(), hex_to_bytes(cases[8].1))
  }
}

///|
test "reset restores initial state, is idempotent, and keeps simd flag" {
  for simd in [true, false] {
    let h = @sha512.Hasher::new(simd~)
    let empty_expected = @sha512.hash(b""[:], simd~)
    assert_eq(h.digest(), empty_expected)
    h.write(lcg_bytes(273, 99UL)[:])
    assert_eq(h.digest(), @sha512.hash(lcg_bytes(273, 99UL)[:], simd~))
    h.reset()
    assert_eq(h.digest(), empty_expected)
    h.reset()
    assert_eq(h.digest(), empty_expected)
    let next = lcg_bytes(295, 12345UL)
    h.write(next[0:127])
    h.write(next[127:])
    assert_eq(h.digest(), @sha512.hash(next[:], simd~))
    assert_eq(h.digest(), @sha512.hash(next[:], simd=!simd))
  }
}

///|
test "copy creates deeply independent hashers at varied buffer positions" {
  for simd in [true, false] {
    for prefix_len in [0, 1, 111, 112, 127, 128, 129, 223, 224, 257] {
      let prefix = lcg_bytes(prefix_len, (prefix_len * 31 + 7).to_uint64())
      let h = @sha512.Hasher::new(simd~)
      let mut pos = 0
      for step in [13, 1, 64, 7, 128] {
        if pos < prefix_len {
          let left = prefix_len - pos
          let take = if step < left { step } else { left }
          h.write(prefix[pos:pos + take])
          pos += take
        }
      }
      if pos < prefix_len {
        h.write(prefix[pos:prefix_len])
      }
      let c = h.copy()
      assert_eq(h.digest(), @sha512.hash(prefix[:], simd~))
      assert_eq(c.digest(), h.digest())
      let sa = lcg_bytes(137, (prefix_len + 1000).to_uint64())
      let sb = lcg_bytes(73, (prefix_len + 2000).to_uint64())
      h.write(sa[:])
      c.write(sb[0:55])
      ignore(c.digest())
      c.write(sb[55:])
      let expected_h = concat_two(prefix, sa)
      let expected_c = concat_two(prefix, sb)
      assert_eq(h.digest(), @sha512.hash(expected_h[:], simd~))
      assert_eq(c.digest(), @sha512.hash(expected_c[:], simd~))
      let snapshot = c.digest()
      h.reset()
      assert_eq(h.digest(), @sha512.hash(b""[:], simd~))
      assert_eq(c.digest(), snapshot)
      c.reset()
      assert_eq(c.digest(), @sha512.hash(b""[:], simd~))
      assert_eq(snapshot, @sha512.hash(expected_c[:], simd~))
    }
  }
}

///|
test "assignment aliases hasher state while copy does not" {
  let h = @sha512.Hasher::new()
  h.write(b"foo")
  let alias_h = h
  alias_h.write(b"bar")
  assert_eq(h.digest(), @sha512.hash(b"foobar"))
  let independent = h.copy()
  alias_h.write(b"baz")
  assert_eq(h.digest(), @sha512.hash(b"foobarbaz"))
  assert_eq(independent.digest(), @sha512.hash(b"foobar"))
  independent.write(b"qux")
  assert_eq(h.digest(), @sha512.hash(b"foobarbaz"))
  assert_eq(independent.digest(), @sha512.hash(b"foobarqux"))
}

///|
test "default simd parameters agree with explicit scalar and vector requests" {
  for n in [0, 111, 112, 128, 1000, 10000] {
    let msg = make_pattern("ramp", 0UL, n)
    let expected = @sha512.hash(msg[:], simd=false)
    assert_eq(@sha512.hash(msg[:]), expected)
    assert_eq(@sha512.hash(msg[:], simd=true), expected)
    let h_def = @sha512.Hasher::new()
    h_def.write(msg[:])
    assert_eq(h_def.digest(), expected)
    let h_simd = @sha512.Hasher::new(simd=true)
    h_simd.write(msg[:])
    assert_eq(h_simd.digest(), expected)
    let h_scal = @sha512.Hasher::new(simd=false)
    h_scal.write(msg[:])
    assert_eq(h_scal.digest(), expected)
  }
}
