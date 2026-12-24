///|
/// Decodes one ASCII hex digit `c` to its 0..15 integer value.
fn hex_val(c : Char) -> Int32 {
  match c {
    '0'..<='9' => c.to_int() - '0'.to_int()
    'a'..<='f' => c.to_int() - 'a'.to_int() + 10
    'A'..<='F' => c.to_int() - 'A'.to_int() + 10
    _ => abort("invalid hex digit in test vector")
  }
}

///|
/// Decodes an even-length hex string into `Bytes` for test comparisons.
fn hex_to_bytes(s : String) -> Bytes {
  let out : Array[Byte] = []
  let mut hi = 0
  let mut have_hi = false
  for c in s {
    let v = hex_val(c)
    if have_hi {
      out.push(((hi << 4) | v).to_byte())
      have_hi = false
    } else {
      hi = v
      have_hi = true
    }
  }
  if have_hi {
    abort("odd hex string length")
  }
  Bytes::from_array(out)
}

///|
/// Builds the deterministic 32-bit LCG byte sequence (`seed` in `0..2^32`,
/// multiplier 1664525, increment 1013904223, top byte per step; product never
/// exceeds `2^64`, so wrapping behavior cannot differ across backends).
fn lcg_bytes(n : Int32, seed : UInt64) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  let mut st = seed & 0xFFFFFFFFUL
  for i in 0..<n {
    st = (st * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
    arr[i] = (st >> 24).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Builds test bytes for pattern `"ff"` (all `0xFF`), `"ramp"` (`i % 256`), or
/// `"lcg"` (32-bit LCG seeded with `seed`) of exact length `n`.
fn make_pattern(kind : String, seed : UInt64, n : Int32) -> Bytes {
  if kind == "ff" {
    return FixedArray::make(n, b'\xff').unsafe_reinterpret_as_bytes()
  }
  let arr = FixedArray::make(n, b'\x00')
  if kind == "ramp" {
    for i in 0..<n {
      arr[i] = (i & 255).to_byte()
    }
  } else {
    let mut st = seed & 0xFFFFFFFFUL
    for i in 0..<n {
      st = (st * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
      arr[i] = (st >> 24).to_byte()
    }
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Classic FIPS 180-4 and boundary byte-string vectors paired with their
/// Python `hashlib.sha256` hex digests.
fn classic_vector_cases() -> Array[(Bytes, String)] {
  [
    (b"", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
    (b"abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
    (
      b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
    ),
    (
      b"abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
      "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1",
    ),
    (
      b"\x00", "6e340b9cffb37a989ca544e6bb780a2c78901d3fb33738768511a30617afa01d",
    ),
    (
      b"\x80", "76be8b528d0075f7aae98d6fa57a6d3c83ae480a8469e668d7b0af968995ac71",
    ),
    (
      b"\x00\xff\x80\x7f\x01\xfe", "d4801127b4e63865f491dc2706dc1f3f8458aae1b5c387fa70b201a85e866ff1",
    ),
  ]
}

///|
/// Pattern vectors `(kind, seed, length, sha256_hex)` generated offline with
/// Python `hashlib.sha256` for 23 lengths and three byte patterns.
fn pattern_vector_cases() -> Array[(String, UInt64, Int32, String)] {
  [
    (
      "ff", 2654435769UL, 0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    ),
    (
      "ff", 1013904331UL, 1, "a8100ae6aa1940d0b663bb31cd466142ebbdbd5187131b92d93818987832eb89",
    ),
    (
      "ff", 3668340189UL, 2, "ca2fd00fa001190744c15c317643ab092e7048ce086a243e2be9437c898de1bb",
    ),
    (
      "ff", 2027808751UL, 3, "5ae7e6a42304dc6e4176210b83c43024f99a0bce9a870c3b6d2c95fc8ebfb74c",
    ),
    (
      "ff", 3337566124UL, 31, "76942cd290464dbb5e869731ffc41017d75f3f144f001405ca24087447b1d60d",
    ),
    (
      "ff", 1697034686UL, 32, "af9613760f72635fbdb44a5a0a63c39f12af30f950a6ee5c971be188e89c4051",
    ),
    (
      "ff", 2619515142UL, 55, "aadaed00a3c5fbb8072ae7f1984ba8199fbe5272de427d11eaf31583af37db51",
    ),
    (
      "ff", 978983704UL, 56, "528ff50ab05e77bbbd224a9ec86165dbb6824a9a9efb544be0a1d57d5b416457",
    ),
    (
      "ff", 3633419562UL, 57, "6eaa0abf8d7eda3e157692f5191a59bc08196ac193f6ac3bdde2af54214f2240",
    ),
    (
      "ff", 2380165041UL, 63, "d12449c8124182545ae91924286cc6af13528bcf62a5ddbd5e00b891fffc1b48",
    ),
    (
      "ff", 739633603UL, 64, "8667e718294e9e0df1d30600ba3eeb201f764aad2dad72748643e4a285e1d1f7",
    ),
    (
      "ff", 3394069461UL, 65, "855c9a28fff2bbbd71327165554a00c6fdd44d5d58c1f12b8fdff29b5d67f001",
    ),
    (
      "ff", 704712588UL, 119, "b863f94597d433ef2280e3b4656f13ea265a79bb8047287321c218905b03c99b",
    ),
    (
      "ff", 3359148446UL, 120, "9088fee917e5a748c2f0b4f5458c1cbdabbd696291c69be6e605bae0ef779e8f",
    ),
    (
      "ff", 465362390UL, 127, "67341bf96ebc543506d0ef5c98288263306e5454b082aba87e881d54c007fba7",
    ),
    (
      "ff", 3119798248UL, 128, "e9175db65a9789096ca9cb5524d3abc2107df03e3c9ba3af1aca628f9c5d3bd2",
    ),
    (
      "ff", 1479266810UL, 129, "c458df9bcd770f7a870b3bf6fa4c6f7c19d03c5015e40b0d8dbede68a0764e54",
    ),
    (
      "ff", 930723705UL, 255, "299e8a432bfff7d46b9af5796a3114bbd7562c266b8dc14691ed763fe1bb8d23",
    ),
    (
      "ff", 3585159563UL, 256, "3d6876a0146de8576eb2395a858de1213d1b92c65b779df3a331cfd5a4584546",
    ),
    (
      "ff", 2800409684UL, 1000, "b4f73dff046400b76728ab32619e3d89e00132653725f660c62ab9fca975b372",
    ),
    (
      "ff", 2006652828UL, 4095, "a0631471e083ff5b0d37b9971a126cf4285a3e2a4b4f417c360a168bfea8b70e",
    ),
    (
      "ff", 366121390UL, 4096, "f47a8ec3e9aff2318d896942282ad4fe37d6391c82914f54a5da8a37de1300c6",
    ),
    (
      "ff", 3055549376UL, 65537, "ef9993e97e36b66b65b16a741da437aecddffa22185e176a49f8cfe9ecc7a07c",
    ),
    (
      "ramp", 2654435769UL, 0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    ),
    (
      "ramp", 1013904331UL, 1, "6e340b9cffb37a989ca544e6bb780a2c78901d3fb33738768511a30617afa01d",
    ),
    (
      "ramp", 3668340189UL, 2, "b413f47d13ee2fe6c845b2ee141af81de858df4ec549a58b7970bb96645bc8d2",
    ),
    (
      "ramp", 2027808751UL, 3, "ae4b3280e56e2faf83f414a6e3dabe9d5fbe18976544c05fed121accb85b53fc",
    ),
    (
      "ramp", 3337566124UL, 31, "4f23c2ca8c5c962e50cd31e221bfb6d0adca19111dca8e0c62598ff146dd19c4",
    ),
    (
      "ramp", 1697034686UL, 32, "630dcd2966c4336691125448bbb25b4ff412a49c732db2c8abc1b8581bd710dd",
    ),
    (
      "ramp", 2619515142UL, 55, "463eb28e72f82e0a96c0a4cc53690c571281131f672aa229e0d45ae59b598b59",
    ),
    (
      "ramp", 978983704UL, 56, "da2ae4d6b36748f2a318f23e7ab1dfdf45acdc9d049bd80e59de82a60895f562",
    ),
    (
      "ramp", 3633419562UL, 57, "2fe741af801cc238602ac0ec6a7b0c3a8a87c7fc7d7f02a3fe03d1c12eac4d8f",
    ),
    (
      "ramp", 2380165041UL, 63, "29af2686fd53374a36b0846694cc342177e428d1647515f078784d69cdb9e488",
    ),
    (
      "ramp", 739633603UL, 64, "fdeab9acf3710362bd2658cdc9a29e8f9c757fcf9811603a8c447cd1d9151108",
    ),
    (
      "ramp", 3394069461UL, 65, "4bfd2c8b6f1eec7a2afeb48b934ee4b2694182027e6d0fc075074f2fabb31781",
    ),
    (
      "ramp", 704712588UL, 119, "da18797ed7c3a777f0847f429724a2d8cd5138e6ed2895c3fa1a6d39d18f7ec6",
    ),
    (
      "ramp", 3359148446UL, 120, "f52b23db1fbb6ded89ef42a23ce0c8922c45f25c50b568a93bf1c075420bbb7c",
    ),
    (
      "ramp", 465362390UL, 127, "92ca0fa6651ee2f97b884b7246a562fa71250fedefe5ebf270d31c546bfea976",
    ),
    (
      "ramp", 3119798248UL, 128, "471fb943aa23c511f6f72f8d1652d9c880cfa392ad80503120547703e56a2be5",
    ),
    (
      "ramp", 1479266810UL, 129, "5099c6a56203f9687f7d33f4bfdf576d31dc91f6b695ecea38b2770c87631135",
    ),
    (
      "ramp", 930723705UL, 255, "3f8591112c6bbe5c963965954e293108b7208ed2af893e500d859368c654eabe",
    ),
    (
      "ramp", 3585159563UL, 256, "40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880",
    ),
    (
      "ramp", 2800409684UL, 1000, "a8af099bf2e878609558dbf69d8f88f4a31040a8cf84b549a0cfa912f12ffc3f",
    ),
    (
      "ramp", 2006652828UL, 4095, "02eb925ab7d50a3333adc330ce64d365f863e21a4c9605b5455211c65f600cb1",
    ),
    (
      "ramp", 366121390UL, 4096, "c8f5d0341d54d951a71b136e6e2afcb14d11ed8489a7ae126a8fee0df6ecf193",
    ),
    (
      "ramp", 3055549376UL, 65537, "2deb0bd2129a9d3aed91e3cff58b3993752be549642890a3e853ec1065f9b617",
    ),
    (
      "lcg", 2654435769UL, 0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    ),
    (
      "lcg", 1013904331UL, 1, "8c2574892063f995fdf756bce07f46c1a5193e54cd52837ed91e32008ccf41ac",
    ),
    (
      "lcg", 3668340189UL, 2, "368237a611493393d7f7717901365468d05d963df14ae289df25a76cb1bc8974",
    ),
    (
      "lcg", 2027808751UL, 3, "48a4ead8bbc5b49711b9601b83a4812edf7bb2ef4de9463f43cf24228cc22bf6",
    ),
    (
      "lcg", 3337566124UL, 31, "9ba68aeb7d065af1e11b1f76642239f54459ef9bc577d4ee321f99b85395914f",
    ),
    (
      "lcg", 1697034686UL, 32, "15f21254d6d5ac336d72984f342a14a3bbb06b2b69c05eda9bb5330d24115b26",
    ),
    (
      "lcg", 2619515142UL, 55, "8f2830f77b3298804588aaebc936e3a7370ddd4bcabbb9dfcedc86e654c47771",
    ),
    (
      "lcg", 978983704UL, 56, "0d42f4aa1301dc99fc982590cd82ebcfa1e6cbbeecc0be401989380499fc8114",
    ),
    (
      "lcg", 3633419562UL, 57, "782d89f41112d0e026b60e2316ca8a486b53b277c3e833920e7dc24b2fa96373",
    ),
    (
      "lcg", 2380165041UL, 63, "c40eb8c92395a779d40435a83b85c08476891c75947efd35dd568fc4cc3cfe0b",
    ),
    (
      "lcg", 739633603UL, 64, "b74fd7e8f6663d297661e64e463ec9631c45bfc00ef0cd2df66755610398ff7e",
    ),
    (
      "lcg", 3394069461UL, 65, "7d82f78dc9f7c5c3f55d1d840f628f0794a3bf6418876a4ce6e56b625b1a873d",
    ),
    (
      "lcg", 704712588UL, 119, "6d6c9ed45497a76d3f4348a311308ff1fb9f71c00f066b34fb42154cf31a5043",
    ),
    (
      "lcg", 3359148446UL, 120, "636c8956d0966faeb8b0339aa38b0ace534fff7e511f14be6e01ea6788310d5a",
    ),
    (
      "lcg", 465362390UL, 127, "1194c8cea6779f86af5c6861949e9854a5581a66df27774d5a4efc0d4fb03bd0",
    ),
    (
      "lcg", 3119798248UL, 128, "fe591d2cf61f8e9347c2681e411440732a9fd638252224c0ed7a2baab4a9838d",
    ),
    (
      "lcg", 1479266810UL, 129, "2c29209e403824a33e76a9c3d2b9cce2b84114f028595659fd06579f47382004",
    ),
    (
      "lcg", 930723705UL, 255, "fe3fdad575d035dcfcec38bdfc1754bc2674f42eee7aff084b4666199b89f753",
    ),
    (
      "lcg", 3585159563UL, 256, "21d60763251f71ab4b5fd5d5cf1d4704e16e70677b680e9c9186a3925eaa6bd7",
    ),
    (
      "lcg", 2800409684UL, 1000, "2bb7e0535426eac480a93d2b05eb4cb913a5c406feaa530dc5c3e7c5447b79aa",
    ),
    (
      "lcg", 2006652828UL, 4095, "ac456fe688b6367320827a38a1610736304ab0ad60492f214ac5b3aa75062f6a",
    ),
    (
      "lcg", 366121390UL, 4096, "1a59a0608d0f2e6a78c999c66d607699392a5318f82f904e82e5299424042532",
    ),
    (
      "lcg", 3055549376UL, 65537, "60ca8d53ecf242ec96b3b4c842f5f6572d626337291cb07ba23efaa47a92b67a",
    ),
  ]
}

///|
/// Padding-boundary vectors `(length, lcg_seed, sha256_hex)` used for offset and
/// streaming chunk stress tests against Python `hashlib.sha256`.
fn pad_boundary_cases() -> Array[(Int32, UInt64, String)] {
  [
    (
      55, 1284672UL, "391e2edb0099b62bb99bc2beae81c53ad159442ceed3e1248f505e406e81dc5d",
    ),
    (
      56, 1285583UL, "d77086cb3bc605039bc85a44f0a2e08507b435b6f35c952d78724a9a9e155fbf",
    ),
    (
      57, 1286494UL, "1b3aff8ac712cd84cd3d6eb70d509a63512cae164baef26886f7727d5dc94f7b",
    ),
    (
      63, 1291960UL, "5f4a95daa5bd417ae5cee103d839b86e8ddfcd9834a6e5009d1a6f2efb64c0a6",
    ),
    (
      64, 1292871UL, "f1147697317027f3a5905d4118017972205433d94a70c7606888b1a859c8ae32",
    ),
    (
      119, 1342976UL, "27c43f98e99a8fe2e8dd65e4d2865ddc7382e5521dedbfeb10151ba08804e592",
    ),
    (
      120, 1343887UL, "15ed538d9e1ba36affcf8f7ff40ca28b91d7cbe5421d27c66bc1693ab7a93d1f",
    ),
    (
      127, 1350264UL, "25b0c184c6410e58c95ae2b9fef17ce1bd60e7497439dfe130174a0aeb397eff",
    ),
    (
      128, 1351175UL, "203ad2f72b39ca076888932e45f26cc58975e99a109ba7d1c745bc028ba24ec5",
    ),
  ]
}

///|
/// Anchor vectors `(length, lcg_seed, sha256_hex)` from Python `hashlib.sha256`.
fn stream_anchor_cases() -> Array[(Int32, UInt64, String)] {
  [
    (
      0, 987654321UL, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    ),
    (
      1, 987654352UL, "ab897fbdedfa502b2d839b6a56100887dccdc507555c282e59589e06300a62e2",
    ),
    (
      2, 987654383UL, "3a27d45b93fc4302ccb609ee63c1d684e03589d031d5b0bf1c55890ba0714f99",
    ),
    (
      3, 987654414UL, "97614faca3bc8e30dcaadca7ad8d3b2c3514bf88f83c21e65fa02ecbb953b27e",
    ),
    (
      7, 987654538UL, "20f1cb6138eb530483028187fb4df45b761cd794bf515389cb0c8a52ba03fa24",
    ),
    (
      31, 987655282UL, "d0bac286949e0b33a65b5396199b1f7b7e76a23387912485bf69dbb87fa8dff1",
    ),
    (
      32, 987655313UL, "9a6289cbf3f86d72c5e5f539c15285588cd9ea4b05d29ac4289ac3dddc10ff08",
    ),
    (
      54, 987655995UL, "6585e8fee30091da56fa3667dac35a1e7c07c4ba6a5c291173e245e57c10d8e7",
    ),
    (
      55, 987656026UL, "188da25874da76656db0a2d5cffa89d71b7d74f674c5cad9b23a76d138523712",
    ),
    (
      56, 987656057UL, "ad45ee909f17c07aa289ee71ef2487b5961b5b74584aeaf90fad2133ba6d1730",
    ),
    (
      57, 987656088UL, "7ca812fa9510b4d577e9bb93f1419b3fe977d95051e84722bcf1d51296175f3a",
    ),
    (
      63, 987656274UL, "b6b6e15b0998c91720e51068e65309456effb171af6df5f37397462364903aa8",
    ),
    (
      64, 987656305UL, "b8dca6c4bf86ea4703972bfaf162365bbded10f636fa185c6eb2687cf4cd99c6",
    ),
    (
      65, 987656336UL, "ed13f16cf769e462fd86f731992ff7911519be05dc3189f1a956c3360a177c27",
    ),
    (
      118, 987657979UL, "4f2629d812abee0b58d23e5ffc664779d886b80a02b7e4e4056f0436df0bdf29",
    ),
    (
      119, 987658010UL, "0b81d4841129857a391d95b23cac21203e4e0383d531080ba71678ea02d2cfea",
    ),
    (
      120, 987658041UL, "386ef5ca8971beea818f528cacfa22a78b1c3bf89c8e29c092834d2fb030358d",
    ),
    (
      127, 987658258UL, "6087ec69a8c32e3d7457aeb57e09e044104dc9412415863d7327c80a13a9e403",
    ),
    (
      128, 987658289UL, "57187ab865d256dc8d41971d2be0f8863c285f6b87054f7bd2d0724bbd233b6b",
    ),
    (
      129, 987658320UL, "2a717369f286cbfdbf9a9e8b7ce7a6e1aa912b424612e3166a7c73ef60da02d2",
    ),
    (
      255, 987662226UL, "f590de31a32f5242589c29898975bb232eb7db09b0fcf2a3510f1a9d1e973053",
    ),
    (
      256, 987662257UL, "1a240df02ad603c85e0fea964923bb0ca9214232b598d65884cb571efbbe0134",
    ),
    (
      511, 987670162UL, "4f412458cd87f5bb3a2fd58b6ab6966f42af8ad7755b79e16a71d454a754cc79",
    ),
    (
      512, 987670193UL, "5525d021056d2cd8711ccb6452ab501b36972022f5638a4535263a2128aaa118",
    ),
    (
      700, 987676021UL, "a2990293d03a45e1ee60b1ada75c7a5c0fa58d8181a89d650507a88a315d4ea8",
    ),
    (
      4096, 987781297UL, "ed5c2aad05aef50841255b213320d87d74f43d246775b6d6288499de7d6de864",
    ),
    (
      65536, 989685937UL, "9270bbd80b3b679965c3186a50a2ecb2d7445756fc934d639bf26af86c5d1ac8",
    ),
  ]
}

///|
test "hex_to_bytes decodes a known 32-byte sequence exactly" {
  let hex = "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f"
  let got = hex_to_bytes(hex)
  let expected = Bytes::makei(32, i => i.to_byte())
  assert_eq(got, expected)
  assert_eq(hex_to_bytes(""), b"")
}

///|
test "classic FIPS and hashlib string vectors match expected digests" {
  for (input, hex) in classic_vector_cases() {
    let expected = hex_to_bytes(hex)
    assert_eq(expected.length(), 32)
    assert_eq(@sha256.hash(input, simd=true), expected)
    assert_eq(@sha256.hash(input, simd=false), expected)
    assert_eq(@sha256.hash(input), expected)
    for simd in [true, false] {
      let h = @sha256.Hasher::new(simd~)
      h.write(input)
      assert_eq(h.digest(), expected)
    }
  }
}

///|
test "million a FIPS long vector matches hashlib in one-shot and streaming" {
  let expected = hex_to_bytes(
    "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0",
  )
  let n = 1000000
  let data = FixedArray::make(n, b'a').unsafe_reinterpret_as_bytes()
  assert_eq(@sha256.hash(data[:], simd=true), expected)
  assert_eq(@sha256.hash(data[:], simd=false), expected)
  for simd in [true, false] {
    for chunk_size in [7, 1000, 65536] {
      let h = @sha256.Hasher::new(simd~)
      let mut pos = 0
      while n - pos > 0 {
        let left = n - pos
        let take = if chunk_size < left { chunk_size } else { left }
        h.write(data[pos:pos + take])
        pos += take
      }
      assert_eq(h.digest(), expected)
    }
  }
}

///|
test "hashlib pattern vectors match one-shot hash on unaligned view offsets" {
  for (kind, seed, n, hex) in pattern_vector_cases() {
    let msg = make_pattern(kind, seed, n)
    let expected = hex_to_bytes(hex)
    for off in [0, 1, 3, 7, 15, 16, 31, 32] {
      let backing = FixedArray::make(n + 96, b'\xa5')
      backing.blit_from_bytes(off, msg, 0, n)
      // Fill bytes before and after the view with distinct sentinels.
      for i in 0..<off {
        backing[i] = b'\x5a'
      }
      for i in (off + n)..<(n + 96) {
        backing[i] = b'\x3c'
      }
      let raw = backing.unsafe_reinterpret_as_bytes()
      let view = raw[off:off + n]
      assert_eq(view.length(), n)
      assert_eq(@sha256.hash(view, simd=true), expected)
      assert_eq(@sha256.hash(view, simd=false), expected)
      assert_eq(@sha256.hash(view), expected)
    }
  }
}

///|
test "FIPS padding boundary lengths match hashlib at all offsets 0..31" {
  for (n, seed, hex) in pad_boundary_cases() {
    let expected = hex_to_bytes(hex)
    let msg = lcg_bytes(n, seed)
    let backing_arr = FixedArray::make(n + 64, b'\x11')
    let raw = backing_arr.unsafe_reinterpret_as_bytes()
    for off in 0..<32 {
      backing_arr.blit_from_bytes(off, msg, 0, n)
      let view = raw[off:off + n]
      assert_eq(@sha256.hash(view, simd=true), expected)
      assert_eq(@sha256.hash(view, simd=false), expected)
    }
  }
}
