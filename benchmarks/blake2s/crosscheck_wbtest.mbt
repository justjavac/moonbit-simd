// Cross-package differential checks on all 4 backends:
// justjavac/blake2s vs moonbitstack/mooncrypt hash/blake2 (`Blake2s` kind only).
// Aliases from moon.pkg (`for "wbtest"`): `@blake2s`, `@mc_blake2` (and bench/env in
// benchmark_wbtest.mbt). mooncrypt `hash` and `Hasher::new`/`write`/`finish`/`reset`
// are non-raising on valid BLAKE2s parameters, so they never use `try!` and only
// receive `len` in `1..=32` and `key.length() <= 32`.

///|
/// Decodes one lowercase ASCII hex code unit into `0..15`.
fn cross_hex_digit(c : UInt16) -> Int32 {
  let v = c.to_int()
  if v >= 97 {
    v - 87
  } else {
    v - 48
  }
}

///|
/// Decodes lowercase hex into fresh `Bytes`.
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
/// Closed-form message bytes identical to the Python audit script formula.
fn cross_pattern_msg(n : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out[i] = ((i * 131 + i / 37 * 17 + i % 251 * 13 + seed * 29) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Closed-form key bytes identical to the Python audit script formula.
fn cross_pattern_key(klen : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(klen, b'\x00')
  for i in 0..<klen {
    out[i] = ((i * 73 + klen * 19 + i % 13 * 5 + seed * 7) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic wrapping `UInt32` LCG byte buffer.
fn cross_lcg_bytes(n : Int32, seed : UInt32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  let mut st = seed
  for i in 0..<n {
    st = st * 1664525U + 1013904223U
    out[i] = (st >> 24).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Feeds `data` into ours `Blake2s` in fixed `chunk`-byte slices with empty writes.
fn cross_write_ours(
  h : @blake2s.Blake2s,
  data : BytesView,
  chunk : Int32,
) -> Unit {
  let n = data.length()
  let mut pos = 0
  while pos < n {
    let stop = if pos + chunk < n { pos + chunk } else { n }
    h.write(data[pos:stop])
    h.write(b"")
    pos = stop
  }
  h.write(b"")
}

///|
/// Feeds `data` into mooncrypt `Hasher` in fixed `chunk`-byte slices with empty writes.
fn cross_write_mc(
  h : @mc_blake2.Hasher,
  data : BytesView,
  chunk : Int32,
) -> Unit {
  let n = data.length()
  let mut pos = 0
  while pos < n {
    let stop = if pos + chunk < n { pos + chunk } else { n }
    h.write(data[pos:stop])
    h.write(b"")
    pos = stop
  }
  h.write(b"")
}

///|
/// Offline Python `hashlib.blake2s` vectors `(out_len, key_len, msg_len, seed, hex)`
/// used to anchor three-way cross-checks against an independent oracle.
let cross_kat_vectors : Array[(Int32, Int32, Int32, Int32, String)] = [
  (1, 0, 1, 313, "8b"),
  (1, 1, 63, 314, "cf"),
  (1, 2, 64, 315, "61"),
  (1, 8, 256, 321, "ee"),
  (1, 16, 65, 329, "21"),
  (1, 31, 128, 344, "9a"),
  (1, 32, 129, 345, "ab"),
  (2, 0, 63, 326, "d864"),
  (2, 1, 64, 327, "2920"),
  (2, 2, 65, 328, "1e01"),
  (2, 8, 257, 334, "887c"),
  (2, 16, 127, 342, "f7a0"),
  (2, 31, 129, 357, "e43c"),
  (2, 32, 255, 358, "a4f5"),
  (3, 0, 64, 339, "ecb511"),
  (3, 1, 65, 340, "88a67e"),
  (3, 2, 127, 341, "204822"),
  (3, 8, 1024, 347, "8c64ea"),
  (3, 16, 128, 355, "ab95ad"),
  (3, 31, 255, 370, "2043a9"),
  (3, 32, 256, 371, "005038"),
  (7, 0, 129, 391, "2ef872f7bd8633"),
  (7, 1, 255, 392, "17acbb9832a29e"),
  (7, 2, 256, 393, "6a8590f418e34c"),
  (7, 8, 63, 399, "c5cad2c4e4e0fa"),
  (7, 16, 257, 407, "c16649b4e4ce33"),
  (7, 31, 4099, 422, "8db37e6cf27440"),
  (7, 32, 0, 423, "bf2388d941c915"),
  (8, 0, 255, 404, "75893a9a8acf7148"),
  (8, 1, 256, 405, "f3d78626911296e2"),
  (8, 2, 257, 406, "7c1eb92881d7e11d"),
  (8, 8, 64, 412, "8e6691fe35aba387"),
  (8, 16, 1024, 420, "8605b54381f09c81"),
  (8, 31, 0, 435, "d5183ccea730190f"),
  (8, 32, 1, 436, "7a3897cddd50e5b5"),
  (12, 0, 4099, 456, "86aa3f5b82af7fff5364e0b3"),
  (12, 1, 0, 457, "96d898aa561cbea386e3e22d"),
  (12, 2, 1, 458, "92aeffe681646223a832468c"),
  (12, 8, 129, 464, "d35365e58b669addfb3ff489"),
  (12, 16, 63, 472, "4c6b9c33e453039998ad4862"),
  (12, 31, 65, 487, "600ad39519eff869cef4af7b"),
  (12, 32, 127, 488, "8d51d0a640437e160f7a2fe4"),
  (16, 0, 64, 508, "9c6acdbc4a570bc7241791485fd40da9"),
  (16, 1, 65, 509, "ce394a99dbdfbbd02f3f62c906d988a3"),
  (16, 2, 127, 510, "e9c6f084c0a86ae6946f09f0892dd186"),
  (16, 8, 1024, 516, "5404e8048fb02ec3b0aef14bbcae1680"),
  (16, 16, 128, 524, "beb4db4c752e5f0ca439a190bc85cf21"),
  (16, 31, 255, 539, "7d1776c9a9202e73434eb161706c6780"),
  (16, 32, 256, 540, "11c41a8a1f159a1e747d0f4a2bab6f8f"),
  (20, 0, 129, 560, "186cb9f9659630353fa5493dc6a1bbc7d213f666"),
  (20, 1, 255, 561, "588006d2ebfa4cbed6ac8eb288904c178509ec7c"),
  (20, 2, 256, 562, "e80f06f8a1aa3b5784c2d2fd419d09a926df529c"),
  (20, 8, 63, 568, "108e8011dfa37a28a05277bd2d2b9a20956cb192"),
  (20, 16, 257, 576, "3a24e801599a2d95c1ab4a38520d8439a4fd7825"),
  (20, 31, 4099, 591, "5392d156808c995c5a59acb1ffa3eeb11a1bfa31"),
  (20, 32, 0, 592, "4c176d329a03fdbf5207867fe04d6d162d50ed84"),
  (24, 0, 1024, 612, "a43677595c59186e8bd97b8229e9a4ce0d62650878aff418"),
  (24, 1, 4099, 613, "6d31cf3a12984df6a8827d56ff5f8ace41f067c1dc5481e9"),
  (24, 2, 0, 614, "9e88840fce3fb4ad8d386aece4659e70638449dbea095179"),
  (24, 8, 128, 620, "e871ea2c703f9f801b8bc22dbce2aa1810abc180ce3b64fb"),
  (24, 16, 1, 628, "0fe1f7496bb4281ac3fd2f28bb906bf2ec5a9d3c9d155bfa"),
  (24, 31, 64, 643, "7280dd99385cea85b889b084abfcb9f9a751c528c0dc6e04"),
  (24, 32, 65, 644, "5c57dbd4c17a989b59d15f055a82711bec73aa3b387dae96"),
  (
    31, 0, 127, 703, "e6c48e43c727b0cfe519ae6a8c0730e39166695d38d0c60e85edc0067affa3",
  ),
  (
    31, 1, 128, 704, "7b4db4df280cf951acca9f940bade3095f325f40324b9ee69120833b1225c6",
  ),
  (
    31, 2, 129, 705, "cf0aeb7ef5f3fc47a5520f2a66c5b12942275437cc56011e313bb08f89341e",
  ),
  (
    31, 8, 0, 711, "e40626c44f4561adc6c915607c9f25997ba73cad90c3d9e68d6116a6590c97",
  ),
  (
    31, 16, 255, 719, "6f34943c266b30f56d4b442b3ca3bbb03db751bd1d034cce2334fa6479dc8a",
  ),
  (
    31, 31, 257, 734, "e5b54c3dfa424d4f3b0b3cba55d7d6b0e0e9a6684e99b5e6effa027ba5ee39",
  ),
  (
    31, 32, 1024, 735, "cbb15a220b09ca55ac512bfa3bda81cfc3b8a37ac6dd7308fd4772d11e6a40",
  ),
  (
    32, 0, 128, 716, "67c19014d851229dd1d2f5322275d1f20cd3984cf67c8e3a916719dc12ed095f",
  ),
  (
    32, 1, 129, 717, "c6f2e35f7af01d0aa617d62022a55aa8fc4371984a934a60f9e91cfc7fe81481",
  ),
  (
    32, 2, 255, 718, "b7f78eb8029706bd835929ef420dbc1d5e00dc1059961a9d30e63ecb1a243909",
  ),
  (
    32, 8, 1, 724, "1a35ec145b3b38a5cfcc948019aa8c3b06f4fe9d271bc4a9a6a4edadeb0e4614",
  ),
  (
    32, 16, 256, 732, "212b26e0b8906bfc1d2980473919f47462a6e1e9e1708972167876cd4e8c355b",
  ),
  (
    32, 31, 1024, 747, "4f0643015c558093d60ad9b8d809340d5c4460cc6e258fa52b0dac8356706e97",
  ),
  (
    32, 32, 4099, 748, "b698b1ae66a4b5dadd2cba3118ad7f3998c2a2eebe538b3e448ec667e31d0dee",
  ),
  (12, 1, 1984, 43499, "092fd11bb16e7a0593a639b0"),
  (
    28, 12, 4868, 30827, "17ef55751081e5193c4489422319a83d94ef8b064ed13fc8b237e9d1",
  ),
  (
    27, 27, 10394, 48134, "57d114c58a1b6393841a067ef978549fa29d77a1c8749286fbcea8",
  ),
  (22, 10, 6932, 41643, "842b97f7de3f78021a1e6eaf4296dc49d0e66e1acfb9"),
  (
    28, 19, 11118, 6480, "7cc77bfa0b32fb0c6e5b6988558c343e4aba8b5bb58f09f5d190952b",
  ),
  (23, 7, 5623, 10036, "abc5e0c3288ce87dd6ce62a2572677573bc64d0273d52c"),
  (16, 27, 1143, 8707, "efdd7f472ad2c8c0c5f2236012920f6c"),
  (13, 24, 9034, 31280, "49ce9614e279523d82b63f0576"),
  (
    28, 11, 2936, 47498, "542536c4676bf31b977531fc06dad2a42e2ebcb204cd514ff92e3e99",
  ),
  (19, 1, 1126, 33263, "c451c03cc3b7100c058e36676cd49242dab990"),
  (17, 14, 6584, 43692, "dd3f9417a507b4e768a9d63d0282b7ef26"),
  (13, 6, 4568, 22087, "d3517d817b7c5351a78c446ed8"),
  (1, 32, 734, 41619, "88"),
  (5, 6, 3904, 21811, "f9b144dd74"),
  (14, 6, 9080, 8583, "9094e7f54871144d1e6ee1120e5c"),
  (21, 7, 4289, 7546, "4287322e959eb1d646262ec0eef9a0f9c37382b946"),
  (17, 13, 1674, 25782, "e1f2bd6e93eb1184d7a9a3be971e3ac3e6"),
  (
    30, 0, 5285, 42822, "389c3a2c61d89de03b9f7244064d9b8b40b887c6ea17386baae5c84df3e9",
  ),
  (
    29, 24, 7555, 32808, "50b4fc808eb32db34ad9c2629ca2babfce00a25f9ac9035621d4ed7939",
  ),
  (20, 10, 4371, 21007, "695bd82a7096c972ee7202207b989d7d29ab335a"),
  (
    31, 30, 1820, 2884, "89dcf1b0df2cf29252d59ee4b7e8d32ea66139a030bb2a2db308913c330161",
  ),
  (13, 27, 6921, 36422, "58c709fe627b3e343cdd87bffa"),
  (
    30, 7, 5469, 39217, "5d1a25d7505ad7b2b640cd16eed72db00f6d89ab21b9f8f1c6e247a08f00",
  ),
  (16, 3, 10552, 36814, "def8e6b338320e50e8d47ea4766d9a7b"),
  (9, 26, 2734, 27283, "a2fcc88ed95ac086f2"),
  (3, 15, 6155, 25072, "0d20b3"),
  (
    30, 18, 3932, 2202, "a34f54780a9e96ad8a595ad4a5e53dd6b255d376e7e2d1a0b52ad12b7d8f",
  ),
  (8, 15, 1164, 46243, "15b0ed151caedf2c"),
  (23, 15, 6496, 10103, "d3023609fa6c9cb265faff3d714e3321ffae75b43d6321"),
  (25, 24, 11753, 43120, "9f9dea68da2f5e42b432d2635bb9a7d59a8854a96ccffa38ae"),
  (
    31, 7, 10450, 13513, "a498bc450493658c411653ca5b30031c119ade0dde10a920bc5b7e996af6bd",
  ),
  (23, 26, 496, 28254, "99d226d4522903ab5ea6c5659b573712179490e67c3bf8"),
  (22, 14, 641, 33781, "a06f67d99ba48f48d6170fc92be38b9053928db1c239"),
  (5, 20, 10293, 16039, "595c269fcd"),
  (5, 14, 1784, 25786, "cb4a1cd6df"),
  (24, 22, 2758, 41985, "b41ae5f9867af9379cdfea5d260c3d068ba2d31174f62f65"),
  (11, 30, 5533, 41844, "94c49986126e11a675009c"),
  (15, 0, 8774, 6725, "938c8fa407e8b452cba03c2deb5709"),
  (26, 8, 565, 5939, "d9197e16a301fe3ec3107ead158d55f5d672ed32c41758ab0442"),
  (10, 24, 4962, 627, "b303cd1525bde999097b"),
  (5, 27, 9778, 27399, "368d686619"),
  (8, 28, 5227, 20754, "a0ab02a34185ba2e"),
  (8, 2, 9677, 11748, "cd7f9a01f820097f"),
  (22, 32, 6624, 11440, "4795a27fe93facccb88b14a63b46b5fb2e630df12155"),
  (10, 10, 1670, 47027, "d706e24f311005195b5d"),
  (
    29, 19, 7492, 15890, "a8543259afd2010c2ea1c531feece0fdf9f67062ed17dadcd481a8db2a",
  ),
  (
    27, 19, 3684, 49177, "9b47e18aff6f7cb3487f3c072bb4f6ebf27944e9f334c96571658f",
  ),
  (22, 7, 2711, 7466, "1b2d0cada7c2ba6ffa91a684ea5fc8d2c0ed5208c518"),
  (16, 5, 5033, 46213, "7555bee2e3940165ff4f378f8ae44bf4"),
  (
    31, 6, 1503, 22118, "6df41397f0f49e2cfe5d0992bb117ece71148b60734e31fd8fc4a4c4c1a6cc",
  ),
  (7, 13, 32, 8821, "8b1aec69091d89"),
  (26, 28, 6305, 10237, "e17bd8d2b40101a64e4e5270e7aa5167a9b66d11252e11e41778"),
  (21, 30, 9568, 8249, "641d65cf10e2e1667588c223f01e54fa995b1bdbe1"),
  (5, 8, 7789, 3328, "094365567e"),
  (
    32, 20, 1100, 27308, "7efb7971ecdda628143744c9ff0b8adb8c224349e259fdbf37f3b4946918da02",
  ),
  (22, 9, 3327, 49706, "bc2fe9e6653dc1acf4223448f9a8a3da48b085d4c2d6"),
  (14, 15, 9111, 8887, "b44e73a639ab677222cd4bc21b3d"),
  (22, 15, 4104, 13069, "d11353428474e9e03f949bb8eb5ffd259c35e8da88fe"),
  (12, 19, 10401, 41205, "ae7825a977229e3bb4344497"),
  (13, 10, 6279, 13373, "ef9e703e0d9d53caf0c4ee56ab"),
  (
    31, 27, 9744, 12720, "12da5d0241b1f329b88436fa448c5f1c4a4d6eecc633edc232cae830da9849",
  ),
  (10, 21, 3273, 47419, "70402e52ef737982b38b"),
  (9, 18, 4088, 15536, "050f393b64a6dabadb"),
  (20, 0, 707, 25458, "ae523ff5e733aed2aec36a9bfe28469d9e48ad38"),
  (3, 8, 9129, 45176, "afd961"),
  (6, 15, 10379, 471, "d42d5806e3da"),
  (15, 25, 355, 32814, "d3d3706fbe236af1a9448653e8f3f6"),
  (6, 9, 796, 941, "e1d1c7906d59"),
  (13, 25, 4079, 5492, "abf5b533ec2752dac9d6a7f699"),
  (19, 25, 10756, 31563, "3949fa589aa470af5493b4ee257bcad34f420b"),
  (1, 25, 7778, 35085, "21"),
  (19, 4, 9160, 3385, "611127574f4c0188d5a6a72282556cb542f1e8"),
  (20, 15, 5842, 47201, "39b2e24ec7ce9bf0ad8d78e7c6ab9f6111c9cdd4"),
  (11, 15, 10790, 19548, "6289e5dda288e3b778d69d"),
  (10, 4, 1006, 40395, "45e68950e12aaa917383"),
  (5, 3, 6599, 11896, "681bda1d63"),
  (25, 23, 10928, 38053, "195dd5f3256f9fb5fdd8719e3f7a4f42fa85d4d9b23e474a90"),
  (10, 2, 1599, 39439, "6c8bc0e0967b28dc7116"),
  (23, 18, 10181, 15482, "90d831442e9d39b73f971bb03ec85d487ecd6dc83bc59d"),
  (16, 13, 3280, 37276, "546df1f332ecba034bbeac50024b14fa"),
]

///|
test "mooncrypt and ours both match Python oracle cross vectors" {
  assert_eq(cross_kat_vectors.length(), 157)
  let offsets = [0, 1, 3, 7, 15]
  let chunks = [1, 3, 7, 16, 63, 64, 65, 127, 128]
  for idx in 0..<cross_kat_vectors.length() {
    let (out_len, key_len, msg_len, seed, hex) = cross_kat_vectors[idx]
    let msg = cross_pattern_msg(msg_len, seed)
    let key = cross_pattern_key(key_len, seed)
    let exp = cross_unhex(hex)
    assert_eq(exp.length(), out_len)
    assert_eq(try! @blake2s.hash(msg, out_len~, key~, simd=false), exp)
    assert_eq(try! @blake2s.hash(msg, out_len~, key~, simd=true), exp)
    assert_eq(
      @mc_blake2.hash(msg, kind=@mc_blake2.Blake2s, len=out_len, key~),
      exp,
    )
    let off = offsets[idx % offsets.length()]
    let mraw = FixedArray::make(msg_len + 32, b'\xA5')
    mraw.blit_from_bytes(off, msg, 0, msg_len)
    let mview = mraw.unsafe_reinterpret_as_bytes()[off:off + msg_len]
    let kraw = FixedArray::make(key_len + 32, b'\x5A')
    let koff = idx % 7
    kraw.blit_from_bytes(koff, key, 0, key_len)
    let kview = kraw.unsafe_reinterpret_as_bytes()[koff:koff + key_len]
    assert_eq(try! @blake2s.hash(mview, out_len~, key=kview, simd=false), exp)
    assert_eq(try! @blake2s.hash(mview, out_len~, key=kview, simd=true), exp)
    assert_eq(
      @mc_blake2.hash(mview, kind=@mc_blake2.Blake2s, len=out_len, key=kview),
      exp,
    )
    let c = chunks[idx % chunks.length()]
    for simd in [false, true] {
      let h = try! @blake2s.Blake2s::new(out_len~, key=kview, simd~)
      cross_write_ours(h, mview, c)
      assert_eq(h.digest(), exp)
    }
    let hm = @mc_blake2.Hasher::new(
      kind=@mc_blake2.Blake2s,
      len=out_len,
      key=kview,
    )
    cross_write_mc(hm, mview, c)
    assert_eq(hm.finish(), exp)
  }
}

///|
test "mooncrypt three-way grid across digest key and message boundaries" {
  let out_lens = [1, 2, 3, 5, 8, 12, 16, 20, 24, 28, 31, 32]
  let key_lens = [0, 1, 2, 4, 8, 16, 31, 32]
  let mlens = [0, 1, 2, 63, 64, 65, 127, 128, 129, 255, 256, 257, 1024, 4099]
  let chunk_grid = [1, 2, 7, 64, 65, 127, 256]
  for oi in 0..<out_lens.length() {
    let out_len = out_lens[oi]
    for ki in 0..<key_lens.length() {
      let key_len = key_lens[ki]
      let ml = mlens[(oi * 3 + ki) % mlens.length()]
      let msg = cross_lcg_bytes(
        ml,
        (oi * 131 + ki * 17 + 5).reinterpret_as_uint(),
      )
      let key = cross_lcg_bytes(
        key_len,
        (oi * 37 + ki * 91 + 3).reinterpret_as_uint(),
      )
      let rs = try! @blake2s.hash(msg, out_len~, key~, simd=false)
      let rv = try! @blake2s.hash(msg, out_len~, key~, simd=true)
      let rm = @mc_blake2.hash(msg, kind=@mc_blake2.Blake2s, len=out_len, key~)
      assert_eq(rs.length(), out_len)
      assert_eq(rv, rs)
      assert_eq(rm, rs)
      let chunk = chunk_grid[(oi + ki) % chunk_grid.length()]
      let hs = try! @blake2s.Blake2s::new(out_len~, key~, simd=false)
      let hv = try! @blake2s.Blake2s::new(out_len~, key~, simd=true)
      let hm = @mc_blake2.Hasher::new(
        kind=@mc_blake2.Blake2s,
        len=out_len,
        key~,
      )
      cross_write_ours(hs, msg, chunk)
      cross_write_ours(hv, msg, chunk + 1)
      cross_write_mc(hm, msg, chunk)
      assert_eq(hs.digest(), rs)
      assert_eq(hv.digest(), rs)
      assert_eq(hm.finish(), rm)
    }
  }
}

///|
test "mooncrypt and ours non-consuming finalization and reset agree mid-stream" {
  for
    key in [
      b"",
      cross_lcg_bytes(1, 11),
      cross_lcg_bytes(16, 12),
      cross_lcg_bytes(32, 13),
    ] {
    for out_len in [16, 32] {
      for split in [0, 1, 63, 64, 65, 128, 129, 200] {
        let part1 = cross_lcg_bytes(
          split,
          (split + out_len).reinterpret_as_uint(),
        )
        let part2 = cross_lcg_bytes(
          split + 17,
          (split * 3 + 99).reinterpret_as_uint(),
        )
        let h = try! @blake2s.Blake2s::new(out_len~, key~, simd=true)
        let hs = try! @blake2s.Blake2s::new(out_len~, key~, simd=false)
        let hm = @mc_blake2.Hasher::new(
          kind=@mc_blake2.Blake2s,
          len=out_len,
          key~,
        )
        h.write(part1)
        hs.write(part1)
        hm.write(part1)
        let d1 = h.digest()
        let dm1 = hm.finish()
        assert_eq(d1, dm1)
        assert_eq(hs.digest(), d1)
        assert_eq(h.digest(), d1)
        assert_eq(hm.finish(), dm1)
        h.write(part2)
        hs.write(part2)
        hm.write(part2)
        assert_eq(h.digest(), hm.finish())
        assert_eq(hs.digest(), h.digest())
        assert_eq(
          h.digest(),
          try! @blake2s.hash(concat2(part1, part2), out_len~, key~),
        )

        // Reset after finalized/read state and verify fresh equivalence.
        h.reset()
        hs.reset()
        hm.reset()
        assert_eq(h.digest(), hm.finish())
        assert_eq(h.digest(), try! @blake2s.hash(b"", out_len~, key~))
        h.write(part2)
        hs.write(part2)
        hm.write(part2)
        assert_eq(h.digest(), hm.finish())
        assert_eq(hs.digest(), h.digest())
      }
    }
  }
}

///|
/// Concatenates two `Bytes` values into fresh `Bytes`.
fn concat2(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  out.blit_from_bytes(0, a, 0, a.length())
  out.blit_from_bytes(a.length(), b, 0, b.length())
  out.unsafe_reinterpret_as_bytes()
}
