// Cross-package differential checks: justjavac/scrypt vs mooncrypt kdf/scrypt.
// Runs on all 4 backends (`native`, `wasm`, `wasm-gc`, `js`) via CI `moon test`.
// Aliases from moon.pkg (`for "wbtest"`): `@scrypt`, `@mc_scrypt`, `@bench`, `@env`
// (`@bench` and `@env` are used in `benchmark_wbtest.mbt` of this same package).

///|
/// Decodes one lowercase hex digit code unit into `0..15` (crosscheck helper).
fn cross_hex_digit(c : UInt16) -> Int32 {
  let v = c.to_int()
  if v >= 97 {
    v - 87
  } else {
    v - 48
  }
}

///|
/// Decodes lowercase hex into fresh `Bytes` for crosscheck vectors.
fn cross_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (cross_hex_digit(s[i * 2]) << 4) | cross_hex_digit(s[i * 2 + 1])
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// 32 Python `hashlib.scrypt` vectors `(pw_hex, salt_hex, n, r, p, out_len, expected_hex)`
/// all valid under both `justjavac/scrypt` and `mooncrypt` parameter rules.
let cross_kats : Array[(String, String, Int32, Int32, Int32, Int32, String)] = [
  (
    "", "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f", 2, 1,
    1, 1, "96",
  ),
  (
    "4e61436c2d7363727970742d70617373776f7264", "73", 4, 3, 2, 16, "21be1c7cf75ee39ce4472a8fb55b3ff0",
  ),
  (
    "706c656173656c65746d65696e", "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
    8, 8, 3, 31, "44bdf2aea538ec197864fc7c7cc90c12a9764c9fb6cce7ae534e084a53dc81",
  ),
  (
    "4e61436c2d7363727970742d70617373776f7264", "4e61436c", 16, 2, 4, 32, "0657d9240ca6fffa6da365a5f004136e70d75f4dbcdb35d2e255cbaf7f7f1e5e",
  ),
  (
    "70617373776f7264", "", 32, 4, 1, 33, "91dafe513a42e75406e0e4bb6c31ec04e909c7b52a66706e91f34b5672027f691f",
  ),
  (
    "", "73", 64, 1, 2, 64, "f030f1b6a66436b3259ff977d54c1a883d9ed668f9ade2565a6ba07893741b3edd52e0923ed928ac8cbe83f6747ff7d9d8a5d2ce17bb28a747885dd7b16e21f1",
  ),
  (
    "00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f8e",
    "7303f34813d52f", 128, 3, 3, 100, "5f2a285c2a624c22118e1bbe422159fef9d8763d70a1a53cf17a38733e296ab38ac2db79167c9715d02c4c71d2b20e0ddd51d5a37cfe11dd5373791138c2acdb5fba35c76bfab0db060c01c09097482757471cc1d2ad01e3fce9083bdbaf124738b1d18c",
  ),
  ("e06d", "", 256, 8, 4, 1, "97"),
  (
    "706c656173656c65746d65696ea4b5ad", "4e61436c76", 512, 2, 1, 16, "ec58be7089af7793a1f99f032016a7dd",
  ),
  (
    "707924aa14", "736b7f", 2, 4, 2, 31, "b4984a62f2b2663fb279a89141fdb00def4cf4ee958bdc1bec47836d2fa9f8",
  ),
  (
    "", "536f6469756d43686c6f7269646528ee63", 4, 1, 3, 32, "7ecc6730be338edc901c5ec13ec215301a90bac3f0a4f613b8a5b5704220128a",
  ),
  (
    "4e61436c2d7363727970742d70617373776f7264e1", "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1fe7d048d8",
    8, 3, 4, 33, "89008abac511166912298271f628b6ab80e36061567282b199dc1f3e8294aad56d",
  ),
  (
    "706c656173656c65746d65696ef545", "3132333435363738393031323334353637383930313233343536373839303132335c5be7076f",
    16, 8, 1, 64, "c9a20972a47502db28eabcd26999bfc0766116ad01a5000aa987b985bc9c20cde4353bd92b87fbfdaa9f3fcc1b2c7b20872f9c5013ffa77d989ea9c4ccd0dc9a",
  ),
  (
    "706c656173656c65746d65696ec917e4", "536f6469756d43686c6f726964658bdc946c4124",
    32, 2, 2, 100, "606fb7e55398c00957c4458c9d25a30c29f9e3959bfe6a94ef59449b9890649b1e77cc27770a4463a566b8bd15430ad136ae15ede96e0eef9b15e2f4fbb9e2ba18784bac9da5636b87b9c6199a02e5173ecb0ad65037e7681e4540ae53281f3d65cb2e28",
  ),
  ("70617373776f72647df60eae", "73", 64, 4, 3, 1, "58"),
  (
    "706c656173656c65746d65696e", "536f6469756d43686c6f72696465fd", 128, 1, 4, 16,
    "cc753d04d6135e39c4b712044d2aa04b",
  ),
  (
    "1c", "73e26e", 256, 3, 1, 31, "69bdb7d1a7558082979e1d83d2e2c0702c491123170970181bbb9bfc307315",
  ),
  (
    "0aa5", "73ac10a8", 512, 8, 2, 32, "1a868084a7141372298d82b761bf00175b498aeb36183155a28430e8818b3b91",
  ),
  (
    "8840bd", "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f39b4a934",
    2, 2, 3, 33, "4bad2ca89e01fdcc905dc651bd9e0c1309edcef363c18ee82b476456f0ab3c00b0",
  ),
  (
    "706c656173656c65746d65696efa2fce02", "4e61436cd2629c07a7", 4, 4, 4, 64, "ef49e76b436c83ae47f00304febea0ad97c9f755d23ed5fb22f4b79c24d53ff07fb8acf8c566864cda89d868f08fe168ec3509d43321de97f00da4dcbdd0b817",
  ),
  (
    "70", "737e24a301ab20", 8, 1, 1, 100, "5f15e50174639947b24301cb649c878723e44d42461c87596bfb616d3be594fe85d100605ed67c1c4b438b5c17d43efe152419b222a8291f9c3bad50f11dba1dd182f364307d812d19f422718c066745b449ad0ea731d8841f2b570bc50bd69e7b2402ab",
  ),
  ("9d", "4e61436c", 16, 3, 2, 1, "31"),
  (
    "51fe", "536f6469756d43686c6f7269646586", 32, 8, 3, 16, "9703b20051928db4ce854f17e7e32509",
  ),
  (
    "702cf81e", "943d", 64, 2, 4, 31, "ec18ad01b5d7c86ef883da248d86e72b45f7bda02d92a5ea10e524a2651c9c",
  ),
  (
    "706c656173656c65746d65696eff742f11", "313233343536373839303132333435363738393031323334353637383930313233c774a1",
    128, 4, 1, 32, "5da4a41cc2a03fcf62d6f395bf8e80db134754185b420778387146f15ece4934",
  ),
  (
    "00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f00ff807f",
    "4e61436cd687ba3d", 256, 1, 2, 33, "37dae5bb34aa1aa20544744e6c7cddcd24db483a3d3455567fe26dfa30632a627b",
  ),
  (
    "70617373776f7264f5", "536f6469756d43686c6f72696465620f57eb2e", 512, 3, 3, 64,
    "bd2fd8fac5702cd4c6f3423d8639cebaa13e650deef05faa2c39b4cca31bb0a9855d70e256767c9a3f6cccc913c780fef3e9c309746625777adae016cab1010b",
  ),
  (
    "703072", "536f6469756d43686c6f726964655aa2fff1aea9", 2, 8, 4, 100, "8526c78e1042baf099dff130a2a4a9559299ad0696ae7a2c98a44659ad4f166423601c911026798eb7a7bc165fb59235d7169f36859bb21a88e7295d178561800040ff5f9725a4dca49b47be4748036ad4e6ed99c709add4c749c0f8df724c0a4ac5473d",
  ),
  ("7029891a", "", 4, 2, 1, 1, "fb"),
  ("7a60bc55", "4e61436cc3", 8, 4, 2, 16, "1f99b0d29ff99a0ef7dd05bb951cd7df"),
  (
    "706c656173656c65746d65696e", "313233343536373839303132333435363738393031323334353637383930313233fd7d",
    16, 1, 3, 31, "9310b4c6765a89e458169a0b4954f5456e6beb29345dea2891fbb7ed3a5131",
  ),
  (
    "1c", "b157d5", 32, 3, 4, 32, "f1a4ffdf9e5ae2b24402c53ad36cd98174f826fec567638f5818597926b3ad64",
  ),
]

///|
test "crosscheck Python vectors agree across scrypt and mooncrypt on all backends" {
  assert_eq(cross_kats.length(), 32)
  let offsets = [0, 1, 3, 7, 15, 31]
  for idx in 0..<cross_kats.length() {
    let (pw_hex, salt_hex, n, r, p, out_len, exp_hex) = cross_kats[idx]
    let pw = cross_unhex(pw_hex)
    let salt = cross_unhex(salt_hex)
    let exp = cross_unhex(exp_hex)
    let po = offsets[idx % offsets.length()]
    let so = offsets[(idx + 3) % offsets.length()]
    let pfa = FixedArray::make(po + pw.length() + 5, b'\xC3')
    pfa.blit_from_bytes(po, pw, 0, pw.length())
    let sfa = FixedArray::make(so + salt.length() + 5, b'\x3C')
    sfa.blit_from_bytes(so, salt, 0, salt.length())
    let pb : Bytes = pfa.unsafe_reinterpret_as_bytes()
    let sb : Bytes = sfa.unsafe_reinterpret_as_bytes()
    let pv = pb[po:po + pw.length()]
    let sv = sb[so:so + salt.length()]
    let rs = try! @scrypt.key(pv, sv, n~, r~, p~, out_len~, simd=false)
    let rv = try! @scrypt.key(pv, sv, n~, r~, p~, out_len~, simd=true)
    let rm = @mc_scrypt.key(
      pv,
      sv,
      params=@mc_scrypt.Params::new(n~, r~, p~),
      len=out_len,
    )
    assert_eq(rs.length(), out_len)
    assert_eq(rm.length(), out_len)
    assert_eq(rs, exp)
    assert_eq(rv, exp)
    assert_eq(rm, exp)
    assert_eq(rv, rs)
    assert_eq(rm, rs)
    assert_eq(try! @scrypt.key(pw, salt, n~, r~, p~, out_len~), rs)
  }
}

///|
test "crosscheck default scrypt N=1024 r=8 p=1 matches mooncrypt explicit params" {
  let pw = b"default-pw"
  let salt = b"default-salt-16b"
  let exp = cross_unhex(
    "ecbfbfa0dde75cc36729addc6fe8040d15e3f83daca623cd14785413f7820b13ef7b092e072694acc8dad88c556a3575fd6867367ca8da2b8c78009152931727",
  )
  let ours_default = try! @scrypt.key(pw, salt, out_len=64, simd=true)
  let ours_scalar = try! @scrypt.key(
    pw,
    salt,
    n=1024,
    r=8,
    p=1,
    out_len=64,
    simd=false,
  )
  let mc = @mc_scrypt.key(
    pw,
    salt,
    params=@mc_scrypt.Params::new(n=1024, r=8, p=1),
    len=64,
  )
  assert_eq(ours_default, exp)
  assert_eq(ours_scalar, exp)
  assert_eq(mc, exp)
}
