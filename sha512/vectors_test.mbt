// Offline SHA-512 vectors generated with Python hashlib.sha512 (FIPS 180-4).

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
/// exceeds `2^64`, so wrapping behavior is identical on every backend).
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
/// Classic FIPS 180-4 and boundary byte-string vectors paired with Python `hashlib.sha512` hex digests.
fn classic_vector_cases() -> Array[(Bytes, String)] {
  [
    (
      b"", "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
    ),
    (
      b"abc", "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
    ),
    (
      b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "204a8fc6dda82f0a0ced7beb8e08a41657c16ef468b228a8279be331a703c33596fd15c13b1b07f9aa1d3bea57789ca031ad85c7a71dd70354ec631238ca3445",
    ),
    (
      b"abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
      "8e959b75dae313da8cf4f72814fc143f8f7779c6eb9f7fa17299aeadb6889018501d289e4900f7e4331b99dec4b5433ac7d329eeb6dd26545e96e55b874be909",
    ),
    (
      b"\x00", "b8244d028981d693af7b456af8efa4cad63d282e19ff14942c246e50d9351d22704a802a71c3580b6370de4ceb293c324a8423342557d4e5c38438f0e36910ee",
    ),
    (
      b"\x80", "dfe8ef54110b3324d3b889035c95cfb80c92704614bf76f17546ad4f4b08218a630e16da7df34766a975b3bb85b01df9e99a4ec0a1d0ec3de6bed7b7a40b2f10",
    ),
    (
      b"\x00\xff\x80\x7f\x01\xfe", "c746af14814189a9f21c7797b33ba35a6f8dabf8685497b8114ed2ac9c890bce48c3cac921840e99170b82952f8668f4d6c3a29338fab3001269d79cd6570793",
    ),
    (
      b"\x4d\x6f\x6f\x6e\x42\x69\x74\x20\x53\x48\x41\x2d\x35\x31\x32\x20\xe4\xb8\xad\xe6\x96\x87\xe4\xb8\x8e\xf0\x9f\x9a\x80\x55\x54\x46\x2d\x38\xe6\xb5\x8b\xe8\xaf\x95",
      "e856def8d3924aba7c9ce948c3ff1352e4fd6423a4a9dd73f04d2e2358525f81c144f1af28d2aaf03c046885654c9738413384de8ce6fff9f2ce0884fc785faa",
    ),
  ]
}

///|
/// Pattern vectors `(kind, seed, length, sha512_hex)` computed offline with Python `hashlib.sha512`.
fn pattern_vector_cases() -> Array[(String, UInt64, Int32, String)] {
  [
    (
      "ff", 2654435769UL, 0, "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
    ),
    (
      "ff", 1013904331UL, 1, "6700df6600b118ab0432715a7e8a68b0bf37cdf4adaf0fb9e2b3ebe04ad19c7032cbad55e932792af360bafaa09962e2e690652bc075b2dad0c30688ba2f31a3",
    ),
    (
      "ff", 2619514754UL, 55, "911f7159fca98160ebf6b4205988bf41661e20e000ac97e19a491947d909e4bd385bc0c4b4b0681fb98284406d915e7acca62ac38a9d8142d792a8001f0d706b",
    ),
    (
      "ff", 2380164459UL, 63, "6181db9c7f9f4ca9ecd22d78126d0bdb643e87dcf9ba7fcc966a12fdc485283069ebbbbbf6161eeb9864ca53738e5b2af9eacaee16219b51846527c542cd616d",
    ),
    (
      "ff", 739633021UL, 64, "c835487ff6669f49f62757e572e7d3f9561fb6e111566ea086efa37923745966d6e7ed2220adf68321f89f818fcc8947fa87138896b3ac63b0504b3cdbd4f1e6",
    ),
    (
      "ff", 944062301UL, 111, "ab0843dec43271ce45b21ac736670d67878bf765f08f8285f3c3de8215e45c3075edcb7fc648e5670bf8ae3450af222fdff789212f6b0000d0309ce4db088432",
    ),
    (
      "ff", 3598498159UL, 112, "91078b0922e575edeb26558219603518141f167d6edeb7dfd56225beddd5482b0ab282d4feccffbe52eeb8fa0eff9b9d331c5fc55ad0d1d4b1b71cb29f2a0060",
    ),
    (
      "ff", 1957966721UL, 113, "11b585a2263b4cce18cd6cad631bd59aca1bff42479ac44648922ee4327d3127948bb26e9e5079e1fed958099122ade6e5592714767fab714e33b63e68959880",
    ),
    (
      "ff", 465361808UL, 127, "7dbc293d166b86387b18ff968d3129904059ac4df07da056d77497af61e8e2fe9ae6b8ee09733dd87b879078076d0dade6439cf7054200449d3da677cd02a36a",
    ),
    (
      "ff", 3119797666UL, 128, "5acaf06f5dd1d107b81b9b7516d454e304cf5699d01ffe66a01ad554cfb0db896bbc16e08bd4fbcab36364909edf50ecb6c8042722a4c59456d9048244cd57f0",
    ),
    (
      "ff", 1479266228UL, 129, "773a210e1bfc5d9a524d947c85c40b4288d73bcf199558305ba99fa0e5f8329f60e2d12bad88b1bace8ef576934e91f118c9c2f454edd590f598f13e6954b27b",
    ),
    (
      "ff", 226011707UL, 135, "01a87addbd3289e66824be257e4ee471c41e37902218df32bc73028abce3c7e3e7cde74311a89a9729737a05b4b58e577209e333ee76c71fa6c1d9366bf55188",
    ),
    (
      "ff", 2880447565UL, 136, "fb1f37ac4ab28ca831bfad086b4cc8a170efac06dcb09af71247766a1de557087e7b98aef7c327928375613ac1d56913d13f9fac15eeadb421b64ae5b04ba733",
    ),
    (
      "ff", 1888124885UL, 223, "048a26a7c445c09288edb5708a4365c32bbc788bde0cdeccac72a639f6e932ec865700f54676cf52ca321b4bb4d91aebb0006d2b887f5d3a5fa25be0e61840dc",
    ),
    (
      "ff", 247593447UL, 224, "42a213405bf6c8d0612f88b785082fc6e308189b09a075fb92db3ba9cf93c4cbde3a7441f3941e4faad5fee7dbc7b946b3aa543e352f35564e743fc8f46d23e3",
    ),
    (
      "ff", 2902029305UL, 225, "8e3ee902ba318800e47a6a89d3695beb0d663cdc8b0b3cd149e18908d92af1ce9b74db3e54868a787fbf98ce8b6f489a3614a3a4c47684a84dea4f6d0ee407a2",
    ),
    (
      "ff", 930723608UL, 255, "decd07813b9914182b930bbc37ac0c2bf4631bf8acadc0f361ced017e6701ea6d6d661e08f0708f93efcfe5ef88a9cdf2f965ee0721970b5291f54d6af967216",
    ),
    (
      "ff", 3585159466UL, 256, "d24482566790fcce0337163727f4121c5d4c682f24f92e6677e0df2c2e15047d1dba5b069a70bfb6aad15034797b060307083cccb57c294db3cee5726e0ebe3c",
    ),
    (
      "ff", 1944628028UL, 257, "3f926d60e06770ae2bce7abca6ebca4e573b6fbf5bc0b77d070d20a9afbe98b0af0e91b144e13834ef8fef22d6ab8654fbd9ee3ab76d03875fd3f2d31e8745aa",
    ),
    (
      "ff", 2082358508UL, 1024, "b8dfad1a78fd5786693ec31834a8e2666f86d4532a95ba0fd250971b9a0caf9972bc884988a96b1e4f2027b38743e05bc90d5555661f06f0136ffe3e658ca641",
    ),
    (
      "ff", 2006652828UL, 4095, "8ab15658ea1efade228c2e340cc452fdd8335d5d7d82a66337d76ab97fca5d97f9f00399b92ba575395bbe05899dd34224205277ab39205dbfe980dfb84b1a78",
    ),
    (
      "ff", 366121390UL, 4096, "0d2c259aada10b32baa0de386d49bf6a4137a7c56a9c984db59fabfc18988e18970d83fab4d1284e67d713e85578aca32e83282f36ccdef1bcbeb61250ef2915",
    ),
    (
      "ff", 401113615UL, 65536, "29a4c46cadcca80260ad6b43d93a4c46633ea0cee58c974dced7816a2d35cd2688627a9e9a4b84d0255e8a863b795014ad0c27c6bda0e1c53cb5634cd58a42c5",
    ),
    (
      "ramp", 2654435769UL, 0, "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
    ),
    (
      "ramp", 1013904331UL, 1, "b8244d028981d693af7b456af8efa4cad63d282e19ff14942c246e50d9351d22704a802a71c3580b6370de4ceb293c324a8423342557d4e5c38438f0e36910ee",
    ),
    (
      "ramp", 2619514754UL, 55, "6856647f269c2ee3d8128f0b25427659d880641ef343300dd3cd4679168f58d6527fda70b4ebc854e2065e172b7d58c1536992c0810599259ba84a2b40c65414",
    ),
    (
      "ramp", 2380164459UL, 63, "9dc9c5598e55dc42955695320839788e353f1d7f6ba74df74c80a8a52f463c0697f57f68835d1418f4ce9b6530cd79bd0f4c6f7e13c93feb1218c0b65c2c0561",
    ),
    (
      "ramp", 739633021UL, 64, "ee4320ebaf3fdb4f2c832b137200c08e235e0fa7bbd0eb1740c7063ba8a0d151da77e003398e1714a955d475b05e3e950b639503b452ec185de4229bc4873949",
    ),
    (
      "ramp", 944062301UL, 111, "a1a111449b198d9b1f538bad7f3fc1022b3a5b1a5e90a0bc860de8512746cbc31599e6c834de3a3235327af0b51ff57bf7acf1974a73014d9c3953812edc7c8d",
    ),
    (
      "ramp", 3598498159UL, 112, "c5fbd731d19d2ae1180f001be72c2c1aaba1d7b094b3748880e24593b8e117a750e11c1bd867cc2f96dace8c8b74abd2d5c4f236be444e77d30d1916174070b9",
    ),
    (
      "ramp", 1957966721UL, 113, "61b2e77db697dfe5571fff3ed06bd60c41e1e7b7c08a80de01cb16526d9a9a52d690dfbe792278a60f6e2b4c57a97c729773f26e258d2393890c985d645f6715",
    ),
    (
      "ramp", 465361808UL, 127, "eab89674feaa34e27aebeeff3c0a4d70070bb872d5e9f186cf1dbbdee517b6e35724d629ff025a5b07185e911ada7e3c8acf830aa0e4f71777bd2d44f504f7f0",
    ),
    (
      "ramp", 3119797666UL, 128, "1dffd5e3adb71d45d2245939665521ae001a317a03720a45732ba1900ca3b8351fc5c9b4ca513eba6f80bc7b1d1fdad4abd13491cb824d61b08d8c0e1561b3f7",
    ),
    (
      "ramp", 1479266228UL, 129, "1d9da57fbbdab09afb3506ab2d223d06109d65c1c8ad197f50138f714bc4c3f2fe5787922639c680acad1c651f955990425954ce2cba0c5cc83f2667d878eb0f",
    ),
    (
      "ramp", 226011707UL, 135, "9f0ddab7986da54e65ef6b536bb4f7bff468e0f310803de28d3908492343e4caa855b8cac7409e3a8928e63b9c5d1caea7a408ed061809dbae1ab1a67ba1b926",
    ),
    (
      "ramp", 2880447565UL, 136, "c58867d309ca48af74b4d7e49eced514c89fd433f9dd842f9b50ffaa6c7810bef35348d00d26dcbe28122ba1ce33d4cd00d09ba76f982a598b8f65790368ae59",
    ),
    (
      "ramp", 1888124885UL, 223, "7fafe6abe7cb8c109b18a14bc4fc2e4ffeadd55a43ae7dfc58d89b9ccebb4467fe4cc163ff6eb16c8c71b8eff12e7891d11d3da2c6dfa8152dec52b232267b6b",
    ),
    (
      "ramp", 247593447UL, 224, "aec37b2a1157708142bdacfe77e5204174f539d86a12730bbef6386fca098aff2a5c31ea1ab21d3b4537531ddeb27ca9daea22f5cc8c9956b2f2595f53bb931c",
    ),
    (
      "ramp", 2902029305UL, 225, "6b005cc923d9aff56334cfc7a5e3ecd70e97c4247eb372a3180e7dc5bebe676e72e2fdfacb74277b70e15d871819626f46661285db04b3f825c49eef42391b5e",
    ),
    (
      "ramp", 930723608UL, 255, "15025c9d135861ff5a549df0bfd6c398fd126613496d4e97627651e68b7b1f80407f187d7978464f0f78bfeea787600faaebbe991eddb60671cd0ce874f0a744",
    ),
    (
      "ramp", 3585159466UL, 256, "1e7b80bc8edc552c8feeb2780e111477e5bc70465fac1a77b29b35980c3f0ce4a036a6c9462036824bd56801e62af7e9feba5c22ed8a5af877bf7de117dcac6d",
    ),
    (
      "ramp", 1944628028UL, 257, "b00ad21342988b64ec9a44cd800a8f022a3fbcc018b95b87d35d80134f7e47f6db8e69b2d79301121402b2cdb029e3e592a53128cb54a648e7dd240ac1162cb2",
    ),
    (
      "ramp", 2082358508UL, 1024, "37f652be867f28ed033269cbba201af2112c2b3fd334a89fd2f757938ddee815787cc61d6e24a8a33340d0f7e86ffc058816b88530766ba6e231620a130b566c",
    ),
    (
      "ramp", 2006652828UL, 4095, "746dd4d7b7de5c683f94a2cd1cd1af36c678a9977b9a8fdcb8a25edce5593191d318cab32631aa8e3b5a6face6c31cde0d1a1dacc031ad695318ce436a50f2f5",
    ),
    (
      "ramp", 366121390UL, 4096, "034a1bd3ad5dbddf6c9aed6b1705661487e110dc7e158fe330c94363e8ffb53b1c92f883010fd73ce8a86115b7b4712ba0f3a9279760ed6220a5773eb54425f0",
    ),
    (
      "ramp", 401113615UL, 65536, "76a59ba2dd234dfb4136e2e33a7e3b344d82f4885a17e3b297eab9a5ded81043292217b8126b1cfba29170dce2780259dc68ab4f382efe91aa4bb404912741f4",
    ),
    (
      "lcg", 2654435769UL, 0, "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
    ),
    (
      "lcg", 1013904331UL, 1, "e32af21345e7a932da186a47adb173dd1c6998767b25f8397f3740e87e591c2370be6f2b11c836ea6b4978034fff239309f721e7bf2491b6ba099c347fddc26f",
    ),
    (
      "lcg", 2619514754UL, 55, "0d9620ff9d559c911691b768af9c9b4321ac4585ff6b97c6782f8d514ed532364ce24c3304c4d5bbc26ba40d8ab320f94f0074fbd3086d6eb2245f3d3e7f4e72",
    ),
    (
      "lcg", 2380164459UL, 63, "6ae9c19a7ab0070b7ade46d59b5c50418b6427ca6aab15af4973ff90b70add4c0771f6fa52882a0514df522aac51c04650be3b36ddead0fbbb8e79eeaae81bc4",
    ),
    (
      "lcg", 739633021UL, 64, "c5353df443d7c522fdba55412ddc1294eabe9c8845e25fc147c5c6316423825a2b4fcaa86dae09db6934c818c17d000a83aaea98adbe9d3c528bad68a4fe4b81",
    ),
    (
      "lcg", 944062301UL, 111, "31f82307a09e5750a5024dff2b6dd9c144bec409a1fc949842876054c0882a752b6059ec1c5b4767cecfb83a8c18876acf172c68f7462485c0b7299bba1aaee3",
    ),
    (
      "lcg", 3598498159UL, 112, "90d297db328cc11bc3b4e5174dbd99b5e97bbd3d6c74a48093fe0065b5247ec96a70387da68e7210573d1c5e81b524d6cfd18c889a76b4581f93af9f8e3b33d7",
    ),
    (
      "lcg", 1957966721UL, 113, "6352677721aebae00751be19694ce15679e6b7b0e23bffee11363db056a1f23791794cf5ecedbea718abd287e2a325f8e42e621c59c81050aefeaf6125fd2c8e",
    ),
    (
      "lcg", 465361808UL, 127, "d14c230ae8208a3e90e8e6b21809a96b6e78bcb2ebfec5546f9d455450dd2869d8d8852a0baf0ea2397ca55482220a7a3b90a4a41afd34acaf5766c7b450b223",
    ),
    (
      "lcg", 3119797666UL, 128, "68182f3a0325f5edcabed590a4f2855515b4e9c1f4cd1c5d5ab93c594062deff7e0b1391a6d9e448bbf434018fcda6dae7363ff738d3cb7913192e2a2a192070",
    ),
    (
      "lcg", 1479266228UL, 129, "208e3c507854ae225cd503c06eb3278f79ec60bb02f2e7d739ee5517cb11394d4a907443df338181b0c58485484aa7f3eaa8760da0c52fc571cde56c08d023dd",
    ),
    (
      "lcg", 226011707UL, 135, "43458ef7005e9765718089b9d82643d617d031798091292454112453d27cf83fbd4c2d35c4dc0c2b9a2b309e189594f63ae6b07817d40c74775ebfca8f551882",
    ),
    (
      "lcg", 2880447565UL, 136, "6b9d3e9de4a5a9d27dac61092a333d6d2c939401dfe4f985f0a1cc0d756061ffae6446808e2f0dff543e4e0064d27c1b5e68c72a912589faf2054fb405659b9c",
    ),
    (
      "lcg", 1888124885UL, 223, "84d4d99f688a5d3b82b5f1ba837ad53e62491d4db90eceeed7143b3d5fd4ba9b95cbdd8b54ddffe1de873ec1d183a34076e5346c61521cda51fc048f537a4092",
    ),
    (
      "lcg", 247593447UL, 224, "10d469ce3470914caae71016ece53d4ac6452b359ea5666fdac411755db1ac65ac056631f6d309c810d585723c0fec1f3d9764077f79e6d9bedce399afd22d20",
    ),
    (
      "lcg", 2902029305UL, 225, "7510285d46f45bdac9fde9236a5fb963ff673d04ca215d048cae95ae4248603b2505c9b3d3b52134d82d7ddd403848c93e476c3dde009bda6fa8073ed8a038df",
    ),
    (
      "lcg", 930723608UL, 255, "2b657f042a492bd18eb7080abc1ab516adff658bcd74774848aaa522bb9fd9f87f650bb8420b543f5782f11c6a0002d74b2ea6ac8becc9b09d6443949ed5a3ab",
    ),
    (
      "lcg", 3585159466UL, 256, "7c68e2601d875ad247b9279bf282fda132c0e68b5dd500f2431f2a3d54f0e906034c7dbf12ec8026fa03aa95a4e0e543c9715cd9132bfc0c19ad57d9bde8c6c5",
    ),
    (
      "lcg", 1944628028UL, 257, "e90792d1bd8883a00771f02a34784879ad48333c62686bf5452afbe14a7b3e7ee035bd0dd8809e7f07a3b7b9fa2b3541c41c3e2289d244cda89925f2e48e8862",
    ),
    (
      "lcg", 2082358508UL, 1024, "04035a9a9711b11166d0eef7373be32bcedd91c3fbad802c30d57d4e27a44efe1955e88d905ebabf636c2e9d83dd7a8413de1a7e3c38367d0634aa7c65e85f74",
    ),
    (
      "lcg", 2006652828UL, 4095, "980db6898ae40d27d94e94bf6124b101b3a6b703f93a1bc5babfa7b8e4047b24edf85bead5003eb0dde5e19a271133f7d2eee6ac0d6989868f28b002a38e9f7b",
    ),
    (
      "lcg", 366121390UL, 4096, "9cbe2b02f82797e7ca3ea2e67cf602151ddf67a608a4f398f6c7ca8eb99ea83fa25152cb9b9cb843c2bb151922dfaa1f21959db6821d06c1938059e9c49f49d2",
    ),
    (
      "lcg", 401113615UL, 65536, "2afcdfa86f510409342aa34f7062e4d0a2d7a3a33979d99d2717fc5cbe447c2f41d743f90d757c452ead63283c7642bd178d9e3b61d2df6317cd0d20c58fd17e",
    ),
  ]
}

///|
/// FIPS empty-string digest computed by Python `hashlib.sha512(b"")`.
fn empty_sha512_digest() -> Bytes {
  hex_to_bytes(
    "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
  )
}

///|
test "classic SHA-512 strings match hashlib.sha512 on both simd modes" {
  let empty_d = empty_sha512_digest()
  assert_eq(empty_d.length(), 64)
  assert_eq(@sha512.hash(b""[:]), empty_d)
  for (msg, hex) in classic_vector_cases() {
    let expected = hex_to_bytes(hex)
    assert_eq(expected.length(), 64)
    for simd in [true, false] {
      let got = @sha512.hash(msg[:], simd~)
      assert_eq(got.length(), 64)
      assert_eq(got, expected)
    }
  }
}

///|
test "boundary pattern vectors match offline hashlib.sha512 digests" {
  for (kind, seed, n, hex) in pattern_vector_cases() {
    let msg = make_pattern(kind, seed, n)
    assert_eq(msg.length(), n)
    let expected = hex_to_bytes(hex)
    for simd in [true, false] {
      assert_eq(@sha512.hash(msg[:], simd~), expected)
      assert_eq(@sha512.hash(msg[:], simd~).length(), 64)
    }
  }
}

///|
test "unaligned views at 111/112/127/128 and 223/224 boundaries preserve sentinels" {
  let boundary_rows : Array[(Int32, String)] = [
    (
      111, "cebf6fc8165f64a6b829afcd991077de315e1cb777e3c1b613986fab910305ba094564fd70f789664575cd87b2b35e8cce5d9edf417d14423f26ad704c06a9cb",
    ),
    (
      112, "79a5dd0bd58e48a5c4b4ea0e52326c92e7e9d1746829beaebf61469e5072dca08afd962e6217dbd41a5ac6ca9226fb02a9a6537634f3bc48b92a2075fe36018f",
    ),
    (
      113, "82360113a9a27069f2572fbae4a194a09062fbeef8675a3dded5fc3e40b533fc26791ad798b735156a25494b99e55ac4f54de01399684c9eafe2502f24bcc80c",
    ),
    (
      127, "7469a9783032286e7ccac92e4c2cff78130f89bff046397982975db89282eb19316fa860fb5e55f0d165dd34096c075df642c49520d10a3016432d536f96d84d",
    ),
    (
      128, "e351dc44b1473daa6cdb8ff147bb2305427560e7fe71dc55fe402ba3543018fea898db5a369a000f4eac20f682ba823aa013af332c936f29e18854d2f3e90e8f",
    ),
    (
      223, "84670cb652013054e78fa0878aabd4de6d8c7c95827ea0d516545985123ce08efa948282ead4799e35eaf2562580744162e117d95f9706ba5b41f78c9c913832",
    ),
    (
      224, "adee4e886f452b16da14d5bf019a921cd25b633a640436a4ac04210b954c0cf4b054b13bc8aa5f2fdc78c3ecf116a23426b174f1faebfe4a13b4f15209671c23",
    ),
    (
      225, "577266026a9657ad247e0c8939956bb0e3cf1ac1af030a36df80fb30394c60ee4b46beda804ef894ab978286c0658f722f4bcd48cac31fa8a1670309c8cc4d5b",
    ),
  ]
  for (n, hex) in boundary_rows {
    let expected = hex_to_bytes(hex)
    let msg = lcg_bytes(n, (777000 + n).to_uint64())
    for off in 0..<32 {
      let prefix = (off % 7).to_byte() + 1
      let suffix : Byte = 0xEE
      let total_cap = off + n + 17
      let arr = FixedArray::make(total_cap, prefix)
      arr.blit_from_bytes(off, msg, 0, n)
      for j in (off + n)..<total_cap {
        arr[j] = suffix
      }
      let backing = arr.unsafe_reinterpret_as_bytes()
      let view = backing[off:off + n]
      assert_eq(view.length(), n)
      assert_eq(view.start_offset(), off)
      assert_eq(@sha512.hash(view, simd=true), expected)
      assert_eq(@sha512.hash(view, simd=false), expected)
      if off > 0 {
        let outer = backing[1:total_cap - 2]
        let inner = outer[off - 1:off - 1 + n]
        assert_eq(inner.start_offset(), off)
        assert_eq(@sha512.hash(inner, simd=true), expected)
        assert_eq(@sha512.hash(inner, simd=false), expected)
      } else {
        let outer = backing[0:total_cap - 2]
        let inner = outer[0:n]
        assert_eq(inner.start_offset(), 0)
        assert_eq(@sha512.hash(inner, simd=true), expected)
        assert_eq(@sha512.hash(inner, simd=false), expected)
      }
      for i in 0..<off {
        assert_eq(backing[i], prefix)
      }
      for j in (off + n)..<total_cap {
        assert_eq(backing[j], suffix)
      }
      let empty_v = backing[off:off]
      assert_eq(empty_v.length(), 0)
      assert_eq(@sha512.hash(empty_v, simd=true), empty_sha512_digest())
      assert_eq(@sha512.hash(empty_v, simd=false), empty_sha512_digest())
    }
  }
}

///|
test "fresh 64-byte digest buffers never alias input or each other" {
  let backing = lcg_bytes(300, 4242UL)
  let d1 = @sha512.hash(backing[5:205], simd=true)
  let d2 = @sha512.hash(backing[5:205], simd=false)
  assert_eq(d1, d2)
  assert_eq(d1.length(), 64)
  assert_eq(backing, lcg_bytes(300, 4242UL))
}

///|
test "million a vector matches FIPS and hashlib one-shot and streaming" {
  let million_hex = "e718483d0ce769644e2e42c7bc15b4638e1f98b13b2044285632a803afa973ebde0ff244877ea60a4cb0432ce577c31beb009c5c2c49aa2e4eadb217ad8cc09b"
  let expected = hex_to_bytes(million_hex)
  let million = FixedArray::make(1000000, b'a').unsafe_reinterpret_as_bytes()
  assert_eq(million.length(), 1000000)
  assert_eq(@sha512.hash(million[:], simd=true), expected)
  assert_eq(@sha512.hash(million[:], simd=false), expected)
  for (simd, cs) in [(true, 65536), (false, 997)] {
    let h = @sha512.Hasher::new(simd~)
    let mut pos = 0
    while pos < 1000000 {
      let left = 1000000 - pos
      let take = if cs < left { cs } else { left }
      h.write(million[pos:pos + take])
      pos += take
    }
    assert_eq(h.digest(), expected)
  }
}
