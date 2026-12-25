///|
/// Converts one ASCII hex character to its numeric value.
fn t_hex_val(c : Char) -> Int32 {
  match c {
    '0'..<='9' => c.to_int() - '0'.to_int()
    'a'..<='f' => c.to_int() - 'a'.to_int() + 10
    'A'..<='F' => c.to_int() - 'A'.to_int() + 10
    _ => abort("bad hex digit in test")
  }
}

///|
/// Decodes an even-length ASCII hex string into `Bytes`.
fn t_hex_bytes(s : String) -> Bytes {
  let out : Array[Byte] = []
  let mut hi = 0
  let mut have_hi = false
  for c in s {
    let d = t_hex_val(c)
    if have_hi {
      out.push(((hi << 4) | d).to_byte())
      have_hi = false
    } else {
      hi = d
      have_hi = true
    }
  }
  if have_hi {
    abort("odd hex length")
  }
  Bytes::from_array(out)
}

///|
/// Generates the 32-bit LCG stream of length `n` (seed modulo 2^32, top byte per step).
fn t_lcg_bytes(n : Int32, seed : UInt64) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  let mut st = seed & 0xFFFFFFFFUL
  for i in 0..<n {
    st = (st * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
    arr[i] = (st >> 24).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Generates pattern `kind` (`0` zero, `1` 0xFF, `2` ramp, `3` LCG) of length `n`.
fn t_pattern_bytes(kind : Int32, seed : UInt64, n : Int32) -> Bytes {
  if kind == 1 {
    return FixedArray::make(n, b'\xff').unsafe_reinterpret_as_bytes()
  }
  if kind == 3 {
    return t_lcg_bytes(n, seed)
  }
  let arr = FixedArray::make(n, b'\x00')
  if kind == 2 {
    for i in 0..<n {
      arr[i] = (i & 255).to_byte()
    }
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Classic FIPS 202 byte strings with offline Python `hashlib.sha3_256` hex digests.
fn t_classic_cases() -> Array[(Bytes, String)] {
  [
    (b"", "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a"),
    (
      b"\x61\x62\x63", "3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532",
    ),
    (
      b"\x61\x62\x63\x64\x62\x63\x64\x65\x63\x64\x65\x66\x64\x65\x66\x67\x65\x66\x67\x68\x66\x67\x68\x69\x67\x68\x69\x6a\x68\x69\x6a\x6b\x69\x6a\x6b\x6c\x6a\x6b\x6c\x6d\x6b\x6c\x6d\x6e\x6c\x6d\x6e\x6f\x6d\x6e\x6f\x70\x6e\x6f\x70\x71",
      "41c0dba2a9d6240849100376a8235e2c82e1b9998a999e21db32dd97496d3376",
    ),
    (
      b"\x61\x62\x63\x64\x65\x66\x67\x68\x62\x63\x64\x65\x66\x67\x68\x69\x63\x64\x65\x66\x67\x68\x69\x6a\x64\x65\x66\x67\x68\x69\x6a\x6b\x65\x66\x67\x68\x69\x6a\x6b\x6c\x66\x67\x68\x69\x6a\x6b\x6c\x6d\x67\x68\x69\x6a\x6b\x6c\x6d\x6e\x68\x69\x6a\x6b\x6c\x6d\x6e\x6f\x69\x6a\x6b\x6c\x6d\x6e\x6f\x70\x6a\x6b\x6c\x6d\x6e\x6f\x70\x71\x6b\x6c\x6d\x6e\x6f\x70\x71\x72\x6c\x6d\x6e\x6f\x70\x71\x72\x73\x6d\x6e\x6f\x70\x71\x72\x73\x74\x6e\x6f\x70\x71\x72\x73\x74\x75",
      "916f6061fe879741ca6469b43971dfdb28b1a32dc36cb3254e812be27aad1d18",
    ),
    (
      b"\x00", "5d53469f20fef4f8eab52b88044ede69c77a6a68a60728609fc4a65ff531e7d0",
    ),
    (
      b"\x80", "bc2071a4de846f285702447f2589dd163678e0972a8a1b0d28b04ed5c094547f",
    ),
    (
      b"\x00\xff\x80\x7f\x01\xfe", "044b707772eed58439183706470c696180fb233dbf21f2b9a16b140d0f74aa92",
    ),
    (
      b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20\x21\x22\x23\x24\x25\x26\x27\x28\x29\x2a\x2b\x2c\x2d\x2e\x2f\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x3a\x3b\x3c\x3d\x3e\x3f\x40\x41\x42\x43\x44\x45\x46\x47\x48\x49\x4a\x4b\x4c\x4d\x4e\x4f\x50\x51\x52\x53\x54\x55\x56\x57\x58\x59\x5a\x5b\x5c\x5d\x5e\x5f\x60\x61\x62\x63\x64\x65\x66\x67\x68\x69\x6a\x6b\x6c\x6d\x6e\x6f\x70\x71\x72\x73\x74\x75\x76\x77\x78\x79\x7a\x7b\x7c\x7d\x7e\x7f\x80\x81\x82\x83\x84\x85\x86\x87\x88\x89\x8a\x8b\x8c\x8d\x8e\x8f\x90\x91\x92\x93\x94\x95\x96\x97\x98\x99\x9a\x9b\x9c\x9d\x9e\x9f\xa0\xa1\xa2\xa3\xa4\xa5\xa6\xa7\xa8\xa9\xaa\xab\xac\xad\xae\xaf\xb0\xb1\xb2\xb3\xb4\xb5\xb6\xb7\xb8\xb9\xba\xbb\xbc\xbd\xbe\xbf\xc0\xc1\xc2\xc3\xc4\xc5\xc6\xc7\xc8\xc9\xca\xcb\xcc\xcd\xce\xcf\xd0\xd1\xd2\xd3\xd4\xd5\xd6\xd7\xd8\xd9\xda\xdb\xdc\xdd\xde\xdf\xe0\xe1\xe2\xe3\xe4\xe5\xe6\xe7\xe8\xe9\xea\xeb\xec\xed\xee\xef\xf0\xf1\xf2\xf3\xf4\xf5\xf6\xf7\xf8\xf9\xfa\xfb\xfc\xfd\xfe\xff",
      "9b04c091da96b997afb8f2585d608aebe9c4a904f7d52c8f28c7e4d2dd9fba5f",
    ),
  ]
}

///|
/// Closed-form pattern vectors `(kind, seed, length, sha3_256_hex)` from Python `hashlib`.
fn t_pattern_cases() -> Array[(Int32, UInt64, Int32, String)] {
  [
    (
      0, 305397760UL, 0, "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a",
    ),
    (
      0, 305397773UL, 1, "5d53469f20fef4f8eab52b88044ede69c77a6a68a60728609fc4a65ff531e7d0",
    ),
    (
      0, 305397786UL, 2, "762ba6a3d9312bf3e6dc71e74f34208e889fc44e6ff400724deecfeda7d5b3ce",
    ),
    (
      0, 305397799UL, 3, "4f808a691382f10c81d6bbad4a2016bf155f36623197b97e3bb47afec194cead",
    ),
    (
      0, 305397851UL, 7, "39e746dc19f9ee593d9f5b776c8f08bac2181c6375a21522cd99149f4260bbd9",
    ),
    (
      0, 305397864UL, 8, "48dda5bbe9171a6656206ec56c595c5834b6cf38c5fe71bcb44fe43833aee9df",
    ),
    (
      0, 305397955UL, 15, "e66d1e5fa37fdd234580eddf9f48bcde4ec4a0b17ea752fbab9dca35af244b44",
    ),
    (
      0, 305397968UL, 16, "61664696888a110278ff672620c85217e69aa662a83304052f1014d395f545bf",
    ),
    (
      0, 305398163UL, 31, "577e6f36c6b80893aea7ac1892b189a1b988672ba746225b26172cb6e6692919",
    ),
    (
      0, 305398176UL, 32, "9e6291970cb44dd94008c79bcaf9d86f18b4b49ba5b2a04781db7199ed3b9e4e",
    ),
    (
      0, 305398579UL, 63, "4a1da33a313229e6925a30300eb358815b384237c701ddfd817f535053361468",
    ),
    (
      0, 305398592UL, 64, "070fa1ab6fcc557ed14d42941f1967693048551eb9042a8d0a057afbd75e81e0",
    ),
    (
      0, 305398605UL, 65, "416aa7b5c0e0653066a7c64dbdd0009dbe84386151fe039fd942faa2db6172eb",
    ),
    (
      0, 305399411UL, 127, "7c373503f6c376b652678ff26fcda6caad04187ca96d97301653ae306229c893",
    ),
    (
      0, 305399424UL, 128, "040689c9dbffcf94620acdeec5686d8c35d1c85f8f3c1a70b988d58ed33ea148",
    ),
    (
      0, 305399489UL, 133, "ed80973595f3dd72ae79b2d41eed1b504ea7431b70135191611c8e2029ef2282",
    ),
    (
      0, 305399502UL, 134, "bb551c88fba60f9c030762fe75c16dbd589d690f00834374fec4556ec01064d1",
    ),
    (
      0, 305399515UL, 135, "7d080d7ba978a75c8a7d1f9be566c859084509c9c2b4928435c225d5777d98e3",
    ),
    (
      0, 305399528UL, 136, "e772c9cf9eb9c991cdfcf125001b454fdbc0a95f188d1b4c844aa032ad6e075e",
    ),
    (
      0, 305399541UL, 137, "9ed57188470a83b758cd71c00c6cc3beb984b36a6c35864b4e53017b24cf5699",
    ),
    (
      0, 305399554UL, 138, "d1fd51f096c13a42125dcd9aa9e6cdbcd634393f6e308ec8d52a885383ee812d",
    ),
    (
      0, 305401283UL, 271, "d320e3e392e000b3ce18050d143f8fd8dd655d5c80a724a1e1be28f083a35ebc",
    ),
    (
      0, 305401296UL, 272, "5d86a8cc4aa8f0d98146a747281865a625a19f9580eef32e38905920bc532c5c",
    ),
    (
      0, 305401309UL, 273, "5544927e15075465bee9d4050eede9c3ec54928083ef2041d0fd44a55912ab65",
    ),
    (
      0, 305401322UL, 274, "f2dbbc520f31267c6511a51f30967fdb0d6c24a767af461077ef9b24092e9ab1",
    ),
    (
      0, 305404403UL, 511, "6b7577c4b930e1e3b648d9df584f9ddf5b754aced0ab7de41a430f2451d6c4c4",
    ),
    (
      0, 305404416UL, 512, "622de1e1568ddef36c4b89b706b05201c13481c3575d0fc804ff8224787fcb59",
    ),
    (
      0, 305404819UL, 543, "e2abc45a769c65ac5ee23a661e44f44aed14e97bad36fe469c4162b1e9d866bc",
    ),
    (
      0, 305404832UL, 544, "aa62fb17d1625e171e3ea6dcc8b9bff197ee6cd69553911053e167f53bafef91",
    ),
    (
      0, 305404845UL, 545, "dc0427f77cc1a61405d74e90171b57c64cc5bd2d2f27f7cfb231ed8c6f711b38",
    ),
    (
      0, 305411072UL, 1024, "6841b2c10aa6e5f7a384143e4de58fbc9aa28a4b742e9ad4ed14ba148a723a43",
    ),
    (
      0, 305411904UL, 1088, "4c6f1ce5173cc305afcd5421b2064314dc34d4979be15158e977922232e79ca0",
    ),
    (
      0, 305424384UL, 2048, "463c61ad03873aa9e82581205205acc3d3c8346c7037c43e4e241ee529f2dc27",
    ),
    (
      0, 305451008UL, 4096, "a99f9ed58079237f7f0275887f0c03a0c9d7d8de4443842297fceea67e423563",
    ),
    (
      1, 305405679UL, 0, "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a",
    ),
    (
      1, 305405692UL, 1, "444b89ecce395aec5dc98f19defd3a23bca0822fc72226f58ca46a17eeeca442",
    ),
    (
      1, 305405705UL, 2, "e0869a70a0e42f271a9e5a8029c5b451ceb8f56dccbc801e4228634d8574a344",
    ),
    (
      1, 305405718UL, 3, "d370b5f4f76fa8d5ad3195a05e37302bd4509de2e3d00cb51fa9028221e3f137",
    ),
    (
      1, 305405770UL, 7, "dcebd5f44d5d21e33e18c30a5c5755b006ebff4614e868bc9ba2d1dc39a15584",
    ),
    (
      1, 305405783UL, 8, "dab9bad679ac69aab7717528842fb867663afa6d4822d159cfcedbe5b6819eb9",
    ),
    (
      1, 305405874UL, 15, "c092648ea8f466dc1929bfbaa691d8fd192c06c4a74a77e21e903485e1a77624",
    ),
    (
      1, 305405887UL, 16, "7319752fd75659e9144df3008e27d08d3bfa354316f5edb7124d7c41b30de064",
    ),
    (
      1, 305406082UL, 31, "a35be07ad5ef3b05d67929ae1ccd2e189d88a999fe92c47c175550767224ee49",
    ),
    (
      1, 305406095UL, 32, "01ed9271b2e7bfdfffb130d403daf002de33317d3806b47aab95fa686efa1689",
    ),
    (
      1, 305406498UL, 63, "43ec69278b301f37b40e089e4e914ed60b95dab80985a38436d2617a971e2d3b",
    ),
    (
      1, 305406511UL, 64, "7fd8db918bee5379b22f583ce6479f784d232816beaa5642243a734a8165a15a",
    ),
    (
      1, 305406524UL, 65, "76bae742f9b0c19705055eddd6a2888b8d2b3690818ad7882f2e9e649e990e94",
    ),
    (
      1, 305407330UL, 127, "60e05c1a551d43c1a72d00a1d2a751de111dcb1a2ce057c6a5acc7a7b4640863",
    ),
    (
      1, 305407343UL, 128, "f96919fecec6f1b796b57b067e4fa180ebb7e463ce6ec47110af27677a7c5a11",
    ),
    (
      1, 305407408UL, 133, "2e6e8bf24019b1bb699de216e3975aeb10f6cdc46ff4797a33cb9acc641bf9c5",
    ),
    (
      1, 305407421UL, 134, "5d7eb5c3116234ef98660bc77ffb5085416f4a7c1205384e38643957bcdec50f",
    ),
    (
      1, 305407434UL, 135, "efee551716f808257a5ae23251471a4c5df47d6c170e8a875ae87d0bd26d8544",
    ),
    (
      1, 305407447UL, 136, "1cb46a10dd3ee351917ec48d45d84a245587ebce91f33eb07372d95809a278b8",
    ),
    (
      1, 305407460UL, 137, "93ba3e925999835e5b402ed8eb2617eb1a6242f22ffad4a7b644a6fece4e979e",
    ),
    (
      1, 305407473UL, 138, "36a731122c9f24be1bcd54ae3bb60c2551f0fab7a18f982610c2224e4ac2f636",
    ),
    (
      1, 305409202UL, 271, "b89bc1c3d80fccf7bc5615f5b399fccbef72303340291bc583735091a6cb4d40",
    ),
    (
      1, 305409215UL, 272, "be83ef6ed070994a10e225117e2bd5bf44c004073af6a78767b5d273ca2468f3",
    ),
    (
      1, 305409228UL, 273, "27d2eddc20fadb600be01f5963a42234950515c673954a3d1d4b9c4dc12e543b",
    ),
    (
      1, 305409241UL, 274, "64f0af6317bbd603abf394ee71f847be34e969c35db24a970fee1728004cd273",
    ),
    (
      1, 305412322UL, 511, "9b29e3b68e3c90457c3905119c2cb15151e55e275398c7566590869069606778",
    ),
    (
      1, 305412335UL, 512, "d559dd6acac6cc84dc7ac26a1e7d0af5954569e8703a1184a0619549be69c228",
    ),
    (
      1, 305412738UL, 543, "2c416e69c24d14067fd9b9d0df40725feda23286a01775e16069042704be8039",
    ),
    (
      1, 305412751UL, 544, "77e891087e9b1e181b8ccc04dc2802e994c4f9e6cc9bce6aaa6e802cfa7343e4",
    ),
    (
      1, 305412764UL, 545, "7581a23b43d2584ba2f96e83583d5908ae476dc30c2ffb87fc1be8f8542646fc",
    ),
    (
      1, 305418991UL, 1024, "92b2e377b18ea3433dcaf92b9d3e656c6e5bf5468967d446ac8f2e7467b00b58",
    ),
    (
      1, 305419823UL, 1088, "f8d3e92af3fb587d571f107edcf93937b17db9494c070c0f846caef66d561c4d",
    ),
    (
      1, 305432303UL, 2048, "9bd2dc706dd5251ae8fad858931585c71a1b4587aa7ecb30e15880e1b9dcda16",
    ),
    (
      1, 305458927UL, 4096, "4ebb003d9b3b41c355005eafbcd04591db56cc2290e5804aa8d7417a65abd081",
    ),
    (
      2, 305413598UL, 0, "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a",
    ),
    (
      2, 305413611UL, 1, "5d53469f20fef4f8eab52b88044ede69c77a6a68a60728609fc4a65ff531e7d0",
    ),
    (
      2, 305413624UL, 2, "76ab70dc46775b641a8e71507b07145aed11ae5efc0baa94ac06876af2b3bf5c",
    ),
    (
      2, 305413637UL, 3, "1186d49a4ad620618f760f29da2c593b2ec2cc2ced69dc16817390d861e62253",
    ),
    (
      2, 305413689UL, 7, "59b1add388b7d625d2797894a4d88c7554a796a5a3d8ae232bf5f86bd72d5756",
    ),
    (
      2, 305413702UL, 8, "eb4d0f2add0f6d0b26f0c65dbe71fe617cc6b43fb403649e82cc8bab41195f4e",
    ),
    (
      2, 305413793UL, 15, "89c25ecfdaea85b2f360c15a2ecf31f0bd59a0ce821a1aac31e2f73093dc4cd8",
    ),
    (
      2, 305413806UL, 16, "39462d2a2320f8da572a97b0b39473d4312e0228b23e2c2fe0ae9b6c67f2343c",
    ),
    (
      2, 305414001UL, 31, "be29b022732a2e397fe039ec17766da33a16d25555502775b0577bacbca40625",
    ),
    (
      2, 305414014UL, 32, "050a48733bd5c2756ba95c5828cc83ee16fabcd3c086885b7744f84a0f9e0d94",
    ),
    (
      2, 305414417UL, 63, "ba7af58d214bb604bcaad40ad55cca7d9815e7535f1c9837be8fb8fee2519560",
    ),
    (
      2, 305414430UL, 64, "c8ad478f4e1dd9d47dfc3b985708d92db1f8db48fe9cddd459e63c321f490402",
    ),
    (
      2, 305414443UL, 65, "9a11f135d2231be8ee824d1e9d3204018870defc2f469f34ef5969b4815cec3c",
    ),
    (
      2, 305415249UL, 127, "c66018e60c774d770cc6539d42c023fa974c29e3fe2db5925f226b9cc5cf8b05",
    ),
    (
      2, 305415262UL, 128, "bec3ebfba06834f224543cca2a427cb9329147be93e19aeb0e33a7119c7f63ef",
    ),
    (
      2, 305415327UL, 133, "721f0e936b3b93c0384f970c07680a8a6293e5012295e83615ea4657ed5d7e17",
    ),
    (
      2, 305415340UL, 134, "644e15224f5597351aef5c4bdd22b27ca0c19db2244431534c2a4a0bebfdf39c",
    ),
    (
      2, 305415353UL, 135, "fded8fd9d6551c601eeb3b7c6bc5e5cfd8aad1d015b7e9aaa9c9b9475231d5e2",
    ),
    (
      2, 305415366UL, 136, "cf3ccff92480a29160c2d38317c430e14749bfee1788106957dfe73f8c4930e5",
    ),
    (
      2, 305415379UL, 137, "ce9d7dc90913ee5d92745019479a5352c6d6279bef18ed07dc0a83ee8084daca",
    ),
    (
      2, 305415392UL, 138, "14914e322770698e090b44531062424057b3dcb0fbdfa93229d21788caa29a6c",
    ),
    (
      2, 305417121UL, 271, "d409bcbb54825556454a757a1f629135ba49c0467dcf6b4e0aa69e9718dd31e6",
    ),
    (
      2, 305417134UL, 272, "0b21ec4a8eff6d179e09ba9fe0ab08515b24e0923fbf419f5c30a38e64577db5",
    ),
    (
      2, 305417147UL, 273, "6e7f5de2677213044468ef21d3c8c57bb10cc5957e4f99d038db65ac3151e9c1",
    ),
    (
      2, 305417160UL, 274, "94495b67d2ceefd89138dd445418bbe623c604871cfcdb618c0d24d9ba1ffc14",
    ),
    (
      2, 305420241UL, 511, "1c104a1829e7692c0dfa9bd445b79a5919cc11577f8ae90eabed3aa0816871a3",
    ),
    (
      2, 305420254UL, 512, "d4728ea5e9f3819f2b4760151a8f802dbe9f941fd6fb59b3715892436555772a",
    ),
    (
      2, 305420657UL, 543, "bed41abfc19c9a10f180412145427eaf483612f2d220ec7c5c7529617062ff64",
    ),
    (
      2, 305420670UL, 544, "f0033eac7a84bf302a01e7bf5534b0711eb3228f89e7107dbc3646293ad0054e",
    ),
    (
      2, 305420683UL, 545, "732100f654934235a66afdefd108d65e8a8510af564fd937dbb3d5fbb2906a00",
    ),
    (
      2, 305426910UL, 1024, "b6c70631c6ff932b9f380d9cde8750eb9bea393817a9aea410c2119eb7b9b870",
    ),
    (
      2, 305427742UL, 1088, "e7c2ed8e01adf37c75d8acb4a833e112a838b42d45a1fe0439a740e3a7af997a",
    ),
    (
      2, 305440222UL, 2048, "498cd3cc87a77b907debb761a2e6f59ed9edeaefc74f2c9c5c5f3b62f64c4aa1",
    ),
    (
      2, 305466846UL, 4096, "eeb3b4cee65cffa2a31365e3e7c38701109cbbf44ec146e098431e87ca70ec83",
    ),
    (
      3, 305421517UL, 0, "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a",
    ),
    (
      3, 305421530UL, 1, "c6b91a3f82559066a81f3308f01a5a10f2f12b4dabc22b219977bd02886a7449",
    ),
    (
      3, 305421543UL, 2, "556ec63fcade017637385e2172e6f67839d56ef23d88a99ba5df0484d58ae5b6",
    ),
    (
      3, 305421556UL, 3, "1cbf6e6b29905f12fcbcf0823fcf9d84023492bbdf405452f3be945d100cbbd0",
    ),
    (
      3, 305421608UL, 7, "127bd67b4f2646ccc6c787c49bec3012f7efc37f48f81baca476cb2d2de7b7ed",
    ),
    (
      3, 305421621UL, 8, "613d8c49de71acaf92490dc9087f63a0e3adf1df8d15fcc1e872c45df97a32a4",
    ),
    (
      3, 305421712UL, 15, "175510fb94934af728ab426d64596acbee7a4487e7627615189d5a3a0b2b6202",
    ),
    (
      3, 305421725UL, 16, "e1a8a12b3c2e51cdf17e71f87fc9084e58471ab31090620ac827ed08ceedbbdc",
    ),
    (
      3, 305421920UL, 31, "1cff54b721b1067f67fefa96fb00b3b3535a6c925b249a104b8f34b1b48b5a3b",
    ),
    (
      3, 305421933UL, 32, "abb1a6f20c657d7377e284f495349149f21a9c11494bbb66613324ba1977a994",
    ),
    (
      3, 305422336UL, 63, "c9f0706d993d37884884b92ce111ef54c3e68e28150baf2cb9184502527a5f64",
    ),
    (
      3, 305422349UL, 64, "44bbfb03d0e01c26729e9d5c8889b535deb9d3a6790926218ac288a9c893a917",
    ),
    (
      3, 305422362UL, 65, "517be1a6db518204d8d8f143dd28c5e863de7b11dd9c6f56969eec1c771356d3",
    ),
    (
      3, 305423168UL, 127, "7bf739dc5fce22717db322e6a84a151669a643990225b9c41b6fb72e25624ec2",
    ),
    (
      3, 305423181UL, 128, "43340bbf1fc8f6aa7453bd524100fe0602f82ed2a59f4a1538ab635c8e431e97",
    ),
    (
      3, 305423246UL, 133, "699801723c0e053b4533e92975a41f14e6aecfa1e80a626a3b7ed298eb9074f2",
    ),
    (
      3, 305423259UL, 134, "64f38a488a4d99574a4b1f6dbe579914d770be271a18d476d14573b87391876c",
    ),
    (
      3, 305423272UL, 135, "f23aeb5438cea8c9b3ec424f80afcd363d9aa9f2c3d852b11aefcf05a437f260",
    ),
    (
      3, 305423285UL, 136, "d74245c3b29345846cadacf7ea81e9055d4293455cd60ddf08aa05967846edff",
    ),
    (
      3, 305423298UL, 137, "7d0bb0218375e96dc838047744ef6d5b501bbde1bc4bb2430ee09e9bd5fed53d",
    ),
    (
      3, 305423311UL, 138, "0f9ede8f8c3b776cd1d57771849be1a2e7df31541226310b66f7296b4613784c",
    ),
    (
      3, 305425040UL, 271, "52524b6e3e2b0efd4b3df4601069ec99f7b36ec0a1ab51b4fa079d4539764c64",
    ),
    (
      3, 305425053UL, 272, "4731cc98ff4e14d56091ea8e7d48437dddd9fa546d5db5f3463ca1de273207cd",
    ),
    (
      3, 305425066UL, 273, "6bc37f72b7b3d1fd414b227c18c16e0ce0142841d0051c2434e3b24079201ce7",
    ),
    (
      3, 305425079UL, 274, "ebf21a0f0813fed4e7358af62e243f21ee7adba7c598ad4a4988bfac0461ce7c",
    ),
    (
      3, 305428160UL, 511, "daae24c7ac455ab01cc7bcd65514e422ea33feccaf64e758b975e7ad9392a915",
    ),
    (
      3, 305428173UL, 512, "3725770f8782efd8be5acde67415903bb2946919e1b7922957556d742d59ff41",
    ),
    (
      3, 305428576UL, 543, "36a3940c932a00edfd7c0910dccc71c8c92c5d3e18261e30a6e819b5a11dea39",
    ),
    (
      3, 305428589UL, 544, "150c50d8dae843a4472f69e5cc4a8eb8c2e4ee8d1a196e5db77447485ad12739",
    ),
    (
      3, 305428602UL, 545, "e2fa11d0294ba61d0b12b558fff70d517f60bf694137fc030f3d8380ab5ec142",
    ),
    (
      3, 305434829UL, 1024, "c3621672e3799889a269dd08ec04379b4319909f4b3856feb0a65a2a4df0db00",
    ),
    (
      3, 305435661UL, 1088, "116bbcbf14c2949035ad0895db469b0010c933ab20518253e42257a0b49d8f81",
    ),
    (
      3, 305448141UL, 2048, "b090d6832f8bae238edd10b80fa2a34addfd1c0162ca87b0d61f31dad8cce2e3",
    ),
    (
      3, 305474765UL, 4096, "03cdcab98df4de52df0e4a270361d4e244fcefca504e2ac254fdc884c3c7f93e",
    ),
  ]
}

///|
/// Official XKCP/NIST ShortMsgKAT_SHA3-256 byte-aligned vectors `(msg_hex, md_hex)`.
fn t_official_kat_cases() -> Array[(String, String)] {
  [
    ("", "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a"),
    ("cc", "677035391cd3701293d385f037ba32796252bb7ce180b00b582dd9b20aaad7f0"),
    ("41fb", "39f31b6e653dfcd9caed2602fd87f61b6254f581312fb6eeec4d7148fa2e72aa"),
    (
      "1f877c", "bc22345e4bd3f792a341cf18ac0789f1c9c966712a501b19d1b6632ccd408ec5",
    ),
    (
      "c1ecfdfc", "c5859be82560cc8789133f7c834a6ee628e351e504e601e8059a0667ff62c124",
    ),
    (
      "21f134ac57", "55bd9224af4eed0d121149e37ff4d7dd5be24bd9fbe56e0171e87db7a6f4e06d",
    ),
    (
      "c6f50bb74e29", "ae0cbc757d4ab088e172abfd8746289950f92d38a25295658dbf744b5635af04",
    ),
    (
      "119713cc83eeef", "e340c9a44373efcc212f3cb66a047ac34c87ff1c58c4a14b16a2bfc34698bb1d",
    ),
    (
      "4a4f202484512526", "ba4fb009d57a5ceb85fc64d54e5c55a55854b41cc47ad15294bc41f32165dfba",
    ),
    (
      "1f66ab4185ed9b6375", "b9886ef905c8bdd272eda8298865e0769869f1c964460d1aa9d7a0c687707ccd",
    ),
    (
      "eed7422227613b6f53c9", "fab8f88d3191e21a725b21c63a02cad3fa7c450ef8584b94cfa382f393422455",
    ),
    (
      "eaeed5cdffd89dece455f1", "9363acd3f48bb91a8998aa0e8df75c971770a16a71e7d2334409734cd7d0a9ee",
    ),
    (
      "5be43c90f22902e4fe8ed2d3", "16932f6f65deaad5780e25ab410c66b0e4198eba9f4ed1a25ee24f7879faefe2",
    ),
    (
      "a746273228122f381c3b46e4f1", "1c28100e0ef50671c7ea3e024fa3ba9da2ebddb4de264c3a2426c36ad3f91c61",
    ),
    (
      "3c5871cd619c69a63b540eb5a625", "8183be4875fab7ec5f99ed94f5f900cf1d6b953d8f71e1e7cc008687980e613a",
    ),
    (
      "fa22874bcc068879e8ef11a69f0722", "3b1a6d21fe44691dac4eb7c593a6d8523cb606e63cf00e94d711a574248daca5",
    ),
    (
      "52a608ab21ccdd8a4457a57ede782176", "2c7e7cb356fdc68ec8927e499d2a6bae2b781817919c829ebbe8225baed46967",
    ),
    (
      "82e192e4043ddcd12ecf52969d0f807eed", "c7b12eff692d842110cc39ac60616707acb3f9b0f1cb361b94577efc529ca26c",
    ),
    (
      "75683dcb556140c522543bb6e9098b21a21e", "493ebaebc04776f4e067555afa09b58c850fdf1b0e22d4bf006ce41c091dc762",
    ),
    (
      "06e4efe45035e61faaf4287b4d8d1f12ca97e5", "1d01f3120ecfbdd28dce44317666cf864f52391b9eca3843db45667c2e0a98ad",
    ),
    (
      "e26193989d06568fe688e75540aea06747d9f851", "2c1e61e5d45203f27b86f1293a80bab34192daf42b8623b12005b2fb1c18acb1",
    ),
    (
      "d8dc8fdefbdce9d44e4cbafe78447bae3b5436102a", "ad0e3f29767067e929d1cecd95582df8f2a9beb92eaa27eeb315f620365a9244",
    ),
    (
      "57085fd7e14216ab102d8317b0cb338a786d5fc32d8f", "2b4eb5de20e86074cabb55bfa63a5c8c6ae15679302061845b9cf233e17c906b",
    ),
    (
      "a05404df5dbb57697e2c16fa29defac8ab3560d6126fa0", "6ae04c6c6f3651f1f64c0ad69733990b41747c93f87acb813bb25bb1fc0eff07",
    ),
    (
      "aecbb02759f7433d6fcb06963c74061cd83b5b3ffa6f13c6", "40f9f55bc55da466bc3dc1f89835a64094572de73d64ed6646a1d3b667be70a9",
    ),
    (
      "aafdc9243d3d4a096558a360cc27c8d862f0be73db5e88aa55", "c64becf7b75fc885d5853924f2b7d37abcefd3da126bb817697e1a09152b1ebe",
    ),
    (
      "7bc84867f6f9e9fdc3e1046cae3a52c77ed485860ee260e30b15", "57d46a6bc8fab33601538dad27f98c66443032cc3912434c28eb88d0af44c52c",
    ),
    (
      "fac523575a99ec48279a7a459e98ff901918a475034327efb55843", "7c956503d5b4dbb764ff8e66fa74ce0f9132da90ea3543f669c9dd08e413e33c",
    ),
    (
      "0f8b2d8fcfd9d68cffc17ccfb117709b53d26462a3f346fb7c79b85e", "6de164a9626d5a4f54d854ac158994f35a8e362ecc753f55182790934a2e0d06",
    ),
    (
      "a963c3e895ff5a0be4824400518d81412f875fa50521e26e85eac90c04", "b760312bd1b279fc672479d21c5ed349e5fe96f08940237b4515452721c49a16",
    ),
    (
      "03a18688b10cc0edf83adf0a84808a9718383c4070c6c4f295098699ac2c", "94fc255de4ef19c0da4b09b2e2fac21f20048b46f17c30685abe40d5c743f375",
    ),
    (
      "84fb51b517df6c5accb5d022f8f28da09b10232d42320ffc32dbecc3835b29", "39a4a0ffc4603698ae0a4f3d24b1bc42ac7a2d7d923e7a5d602453e82d5323c5",
    ),
    (
      "9f2fcc7c90de090d6b87cd7e9718c1ea6cb21118fc2d5de9f97e5db6ac1e9c10", "2f1a5f7159e34ea19cddc70ebf9b81f1a66db40615d7ead3cc1f1b954d82a3af",
    ),
    (
      "de8f1b3faa4b7040ed4563c3b8e598253178e87e4d0df75e4ff2f2dedd5a0be046", "1c57fe0e38cd3a124eaa6cd87f70a079bccc073a341e8c0eb1976fb3a3f7b774",
    ),
    (
      "62f154ec394d0bc757d045c798c8b87a00e0655d0481a7d2d9fb58d93aedc676b5a0", "a905603b186ef4f2d5b2d1bcfda504c68ed5eb9b0c7b7ea2a001575f5aa69e68",
    ),
    (
      "b2dcfe9ff19e2b23ce7da2a4207d3e5ec7c6112a8a22aec9675a886378e14e5bfbad4e", "fffd39f7c451788eb0316f429ea0a7c0ac8091657aca28f1560ed5775e8c4c12",
    ),
    (
      "47f5697ac8c31409c0868827347a613a3562041c633cf1f1f86865a576e02835ed2c2492",
      "6f55becd168e0939ba2fa090257b1727fc66491a44493279a5beacb9e3435324",
    ),
    (
      "512a6d292e67ecb2fe486bfe92660953a75484ff4c4f2eca2b0af0edcdd4339c6b2ee4e542",
      "84649bffcd48527b9288e8da5f52fbab2604dc5a91c4b0b87d477dbd7b40b6ae",
    ),
    (
      "973cf2b4dcf0bfa872b41194cb05bb4e16760a1840d8343301802576197ec19e2a1493d8f4fb",
      "d4055b4e3e2aea1c67cc99fd409d574e53e1e296cf9eef73c472ab92a6cb6609",
    ),
    (
      "80beebcd2e3f8a9451d4499961c9731ae667cdc24ea020ce3b9aa4bbc0a7f79e30a934467da4b0",
      "5694ca2f3b9962226a87163ab38325bcdc898a732dfeb2c36db4eb88616b8741",
    ),
    (
      "7abaa12ec2a7347674e444140ae0fb659d08e1c66decd8d6eae925fa451d65f3c0308e29446b8ed3",
      "8cf287ad03ab4a74086620cfa4cce74f48fa5cdb15ec02b1f721736a4f849e60",
    ),
    (
      "c88dee9927679b8af422abcbacf283b904ff31e1cac58c7819809f65d5807d46723b20f67ba610c2b7",
      "c5d5af22a4df9acd0c056fa30d8e240b679a20d4d2630260f779ff815ca82d7d",
    ),
    (
      "01e43fe350fcec450ec9b102053e6b5d56e09896e0ddd9074fe138e6038210270c834ce6eadc2bb86bf6",
      "0ac75279adff65660464550a283fecd4e0610d88f35574c3d7ac5d22262a2fe8",
    ),
    (
      "337023370a48b62ee43546f17c4ef2bf8d7ecd1d49f90bab604b839c2e6e5bd21540d29ba27ab8e309a4b7",
      "81917ae290dbba17289a8a67e5c2e8b12d3dde0efe9f990198a1763ff4f3dda7",
    ),
    (
      "6892540f964c8c74bd2db02c0ad884510cb38afd4438af31fc912756f3efec6b32b58ebc38fc2a6b913596a8",
      "138e75e72fddd927e591315af8d3aba280efa36230a3309a97bcde5a78c31589",
    ),
    (
      "f5961dfd2b1ffffda4ffbf30560c165bfedab8ce0be525845deb8dc61004b7db38467205f5dcfb34a2acfe96c0",
      "21bcdad3fef3e5b859cb0912a2991efa661bad812747292ef0f79a8fcc6b4e98",
    ),
    (
      "ca061a2eb6ceed8881ce2057172d869d73a1951e63d57261384b80ceb5451e77b06cf0f5a0ea15ca907ee1c27eba",
      "8d6fd9c559b0b4948f91337916084c0082a16a0755b0a00811096e973e48b3c8",
    ),
    (
      "1743a77251d69242750c4f1140532cd3c33f9b5ccdf7514e8584d4a5f9fbd730bcf84d0d4726364b9bf95ab251d9bb",
      "1dd23ae7aadd61e712bdd82bd60a70dd9d66c9fd79dbfd8669e3eaabf7901cdc",
    ),
    (
      "77ee804b9f3295ab2362798b72b0a1b2d3291dceb8139896355830f34b3b328561531f8079b79a6e9980705150866402fdc176c05897e359a6cb1a7ab067383eb497182a7e5aef7038e4c96d133b2782917417e391535b5e1b51f47d8ed7e4d4025fe98dc87b9c1622614bff3d1029e68e372de719803857ca52067cddaad958951cb2068cc6",
      "dd3ebe0cca0cad3af72af73fb49d40dbdcc4b1f1ff465ccaefe672f77992aca0",
    ),
    (
      "b771d5cef5d1a41a93d15643d7181d2a2ef0a8e84d91812f20ed21f147bef732bf3a60ef4067c3734b85bc8cd471780f10dc9e8291b58339a677b960218f71e793f2797aea349406512829065d37bb55ea796fa4f56fd8896b49b2cd19b43215ad967c712b24e5032d065232e02c127409d2ed4146b9d75d763d52db98d949d3b0fed6a8052fbb",
      "a19eee92bb2097b64e823d597798aa18be9b7c736b8059abfd6779ac35ac81b5",
    ),
    (
      "b32d95b0b9aad2a8816de6d06d1f86008505bd8c14124f6e9a163b5a2ade55f835d0ec3880ef50700d3b25e42cc0af050ccd1be5e555b23087e04d7bf9813622780c7313a1954f8740b6ee2d3f71f768dd417f520482bd3a08d4f222b4ee9dbd015447b33507dd50f3ab4247c5de9a8abd62a8decea01e3b87c8b927f5b08beb37674c6f8e380c04",
      "df673f4105379ff6b755eeab20ceb0dc77b5286364fe16c59cc8a907aff07732",
    ),
    (
      "04410e31082a47584b406f051398a6abe74e4da59bb6f85e6b49e8a1f7f2ca00dfba5462c2cd2bfde8b64fb21d70c083f11318b56a52d03b81cac5eec29eb31bd0078b6156786da3d6d8c33098c5c47bb67ac64db14165af65b44544d806dde5f487d5373c7f9792c299e9686b7e5821e7c8e2458315b996b5677d926dac57b3f22da873c601016a0d",
      "d52432cf3b6b4b949aa848e058dcd62d735e0177279222e7ac0af8504762faa0",
    ),
  ]
}

///|
test "classic FIPS 202 strings match Python hashlib and core sum256" {
  for (msg, hex_s) in t_classic_cases() {
    let want = t_hex_bytes(hex_s)
    assert_eq(want.length(), 32)
    assert_eq(@sha3.hash(msg, simd=false), want)
    assert_eq(@sha3.hash(msg, simd=true), want)
    assert_eq(@core_sha3.sum256(msg), want)
    let before = msg
    assert_eq(msg, before)
  }
}

///|
test "million a stress vector matches Python hashlib" {
  let n = 1000000
  let arr = FixedArray::make(n, b'a')
  let msg = arr.unsafe_reinterpret_as_bytes()
  let want = t_hex_bytes(
    "5c8875ae474a3634ba4fd55ec85bffd661f32aca75c6d699d0cdcb6c115891c1",
  )
  assert_eq(@sha3.hash(msg, simd=false), want)
  assert_eq(@sha3.hash(msg, simd=true), want)
  assert_eq(@core_sha3.sum256(msg), want)
  let h = @sha3.Hasher::new()
  h.write(msg[:500000])
  h.write(msg[500000:])
  assert_eq(h.digest(), want)
}

///|
test "pattern vectors match Python hashlib on both simd flags" {
  for (kind, seed, n, hex_s) in t_pattern_cases() {
    let msg = t_pattern_bytes(kind, seed, n)
    assert_eq(msg.length(), n)
    let want = t_hex_bytes(hex_s)
    assert_eq(@sha3.hash(msg, simd=false), want)
    assert_eq(@sha3.hash(msg, simd=true), want)
    assert_eq(@core_sha3.sum256(msg), want)
  }
}

///|
test "official XKCP ShortMsgKAT vectors match" {
  assert_true(t_official_kat_cases().length() >= 40)
  for (mh, eh) in t_official_kat_cases() {
    let msg = t_hex_bytes(mh)
    let want = t_hex_bytes(eh)
    assert_eq(msg.length() * 2, mh.length())
    assert_eq(@sha3.hash(msg, simd=false), want)
    assert_eq(@sha3.hash(msg, simd=true), want)
    assert_eq(@core_sha3.sum256(msg), want)
  }
}

///|
test "unaligned subviews at sponge boundaries never read sentinels or past end" {
  let offsets = [0, 1, 2, 3, 7, 15, 16, 17, 31]
  for (_, _, n, _) in t_pattern_cases() {
    if n != 134 && n != 135 && n != 136 && n != 137 {
      continue
    }
    let msg = t_pattern_bytes(3, 0xABCDEFUL + n.to_uint64(), n)
    let want = @sha3.hash(msg, simd=false)
    for off in offsets {
      let arr = FixedArray::make(n + off + 24, b'\xA5')
      arr.blit_from_bytes(off, msg, 0, n)
      let snap = arr.copy()
      let backing = arr.unsafe_reinterpret_as_bytes()
      let view = backing[off:off + n]
      assert_eq(view.length(), n)
      assert_eq(@sha3.hash(view, simd=false), want)
      assert_eq(@sha3.hash(view, simd=true), want)
      assert_eq(@core_sha3.sum256(view), want)
      // Flush-against-backing-end view at exact backing end
      let arr2 = FixedArray::make(n + off, b'\x5A')
      arr2.blit_from_bytes(off, msg, 0, n)
      let b2 = arr2.unsafe_reinterpret_as_bytes()
      let view_end = b2[off:off + n]
      assert_eq(view_end.length() + off, b2.length())
      assert_eq(@sha3.hash(view_end, simd=true), want)
      // Sentinel bytes outside the view remain untouched
      assert_eq(arr, snap)
    }
  }
}

///|
test "empty subviews at nonzero offsets hash to empty SHA3-256" {
  let backing = t_lcg_bytes(500, 77UL)
  let want = @sha3.hash(b"")
  for off in [0, 1, 7, 135, 136, 499] {
    let e = backing[off:off]
    assert_eq(e.length(), 0)
    assert_eq(@sha3.hash(e, simd=false), want)
    assert_eq(@sha3.hash(e, simd=true), want)
    let h = @sha3.Hasher::new()
    h.write(backing[0:50])
    h.write(e)
    assert_eq(h.digest(), @sha3.hash(backing[0:50]))
  }
}

///|
test "hash returns fresh non-aliased 32-byte digests and never mutates input" {
  let msg = t_lcg_bytes(1000, 4242UL)
  let snap = t_lcg_bytes(1000, 4242UL)
  let d1 = @sha3.hash(msg, simd=false)
  let d2 = @sha3.hash(msg, simd=true)
  assert_eq(d1, d2)
  assert_false(physical_equal(d1, d2))
  assert_false(physical_equal(d1, msg))
  assert_eq(d1.length(), 32)
  assert_eq(msg, snap)
}

///|
test "one-shot hash cross-checks core sum256 on random views" {
  let backing = t_lcg_bytes(70000, 0xCAFEBABEUL)
  let mut rng : UInt64 = 0x11223344UL
  for _t in 0..<250 {
    rng = rng * 6364136223846793005UL + 1442695040888963407UL
    let n = (rng % 2500UL).to_int()
    rng = rng * 6364136223846793005UL + 1442695040888963407UL
    let off = (rng % 32UL).to_int()
    let view = backing[off:off + n]
    let h1 = @sha3.hash(view, simd=false)
    let h2 = @sha3.hash(view, simd=true)
    let hc = @core_sha3.sum256(view)
    assert_eq(h1, h2)
    assert_eq(h1, hc)
  }
}
