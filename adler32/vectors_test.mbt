///|
/// Lengths straddling 16-byte vector and 5552-byte NMAX boundaries (Python-generated).
let vector_lengths : Array[Int32] = [
  0, 1, 2, 15, 16, 17, 31, 32, 33, 63, 64, 65, 1023, 1024, 1025, 5551, 5552, 5553,
  5536, 11008, 65536, 200000,
]

///|
/// Initial checksums covering default, zero, non-canonical halves, and 32-bit extremes.
let vector_initials : Array[UInt32] = [
  0x00000001U, 0x00000000U, 0xFFFFFFFFU, 0x0000FFFFU, 0x12345678U, 0x00010000U, 0x0000FFF0U,
  0x0000FFF1U,
]

///|
/// Generates deterministic vector bytes matching `_build/agent_adler32/gen_vectors.py`.
/// Patterns: `0` all `0xFF`, `1` all zero, `2` ramp `0..255`, `3` LCG PRNG.
fn make_vector_input(length : Int32, pattern : Int32) -> Bytes {
  match pattern {
    0 => Bytes::makei(length, _ => b'\xFF')
    1 => Bytes::makei(length, _ => b'\x00')
    2 => Bytes::makei(length, i => (i & 0xFF).to_byte())
    _ => {
      let mut state = 0x12345678U
      Bytes::makei(length, _ => {
        state = state * 1664525U + 1013904223U
        ((state >> 24) & 0xFFU).to_byte()
      })
    }
  }
}

///|
/// Expected checksums `(length, pattern, [expected per initial in vector_initials])`
/// computed offline by Python stdlib `zlib.adler32(data, initial)`.
let zlib_expected_matrix : Array[(Int32, Int32, Array[UInt32])] = [
  (
    0,
    0,
    [
      0x00000001U, 0x00000000U, 0x000E000EU, 0x0000000EU, 0x12345678U, 0x00010000U,
      0x0000FFF0U, 0x00000000U,
    ],
  ),
  (
    0,
    1,
    [
      0x00000001U, 0x00000000U, 0x000E000EU, 0x0000000EU, 0x12345678U, 0x00010000U,
      0x0000FFF0U, 0x00000000U,
    ],
  ),
  (
    0,
    2,
    [
      0x00000001U, 0x00000000U, 0x000E000EU, 0x0000000EU, 0x12345678U, 0x00010000U,
      0x0000FFF0U, 0x00000000U,
    ],
  ),
  (
    0,
    3,
    [
      0x00000001U, 0x00000000U, 0x000E000EU, 0x0000000EU, 0x12345678U, 0x00010000U,
      0x0000FFF0U, 0x00000000U,
    ],
  ),
  (
    1,
    0,
    [
      0x01000100U, 0x00FF00FFU, 0x011B010DU, 0x010D010DU, 0x69AB5777U, 0x010000FFU,
      0x00FE00FEU, 0x00FF00FFU,
    ],
  ),
  (
    1,
    1,
    [
      0x00010001U, 0x00000000U, 0x001C000EU, 0x000E000EU, 0x68AC5678U, 0x00010000U,
      0xFFF0FFF0U, 0x00000000U,
    ],
  ),
  (
    1,
    2,
    [
      0x00010001U, 0x00000000U, 0x001C000EU, 0x000E000EU, 0x68AC5678U, 0x00010000U,
      0xFFF0FFF0U, 0x00000000U,
    ],
  ),
  (
    1,
    3,
    [
      0x00760076U, 0x00750075U, 0x00910083U, 0x00830083U, 0x692156EDU, 0x00760075U,
      0x00740074U, 0x00750075U,
    ],
  ),
  (
    2,
    0,
    [
      0x02FF01FFU, 0x02FD01FEU, 0x0327020CU, 0x0319020CU, 0xC2215876U, 0x02FE01FEU,
      0x02FB01FDU, 0x02FD01FEU,
    ],
  ),
  (
    2,
    1,
    [
      0x00020001U, 0x00000000U, 0x002A000EU, 0x001C000EU, 0xBF245678U, 0x00010000U,
      0xFFEFFFF0U, 0x00000000U,
    ],
  ),
  (
    2,
    2,
    [
      0x00030002U, 0x00010001U, 0x002B000FU, 0x001D000FU, 0xBF255679U, 0x00020001U,
      0xFFF00000U, 0x00010001U,
    ],
  ),
  (
    2,
    3,
    [
      0x01B90143U, 0x01B70142U, 0x01E10150U, 0x01D30150U, 0xC0DB57BAU, 0x01B80142U,
      0x01B50141U, 0x01B70142U,
    ],
  ),
  (
    15,
    0,
    [
      0x77970EF2U, 0x77880EF1U, 0x78680EFFU, 0x785A0EFFU, 0x9B0F6569U, 0x77890EF1U,
      0x77790EF0U, 0x77880EF1U,
    ],
  ),
  (
    15,
    1,
    [
      0x000F0001U, 0x00000000U, 0x00E0000EU, 0x00D2000EU, 0x23875678U, 0x00010000U,
      0xFFE2FFF0U, 0x00000000U,
    ],
  ),
  (
    15,
    2,
    [
      0x023F006AU, 0x02300069U, 0x03100077U, 0x03020077U, 0x25B756E1U, 0x02310069U,
      0x02210068U, 0x02300069U,
    ],
  ),
  (
    15,
    3,
    [
      0x417E07CCU, 0x416F07CBU, 0x424F07D9U, 0x424107D9U, 0x64F65E43U, 0x417007CBU,
      0x416007CAU, 0x416F07CBU,
    ],
  ),
  (
    16,
    0,
    [
      0x87880FF1U, 0x87780FF0U, 0x88660FFEU, 0x88580FFEU, 0x01866668U, 0x87790FF0U,
      0x87680FEFU, 0x87780FF0U,
    ],
  ),
  (
    16,
    1,
    [
      0x00100001U, 0x00000000U, 0x00EE000EU, 0x00E0000EU, 0x79FF5678U, 0x00010000U,
      0xFFE1FFF0U, 0x00000000U,
    ],
  ),
  (
    16,
    2,
    [
      0x02B80079U, 0x02A80078U, 0x03960086U, 0x03880086U, 0x7CA756F0U, 0x02A90078U,
      0x02980077U, 0x02A80078U,
    ],
  ),
  (
    16,
    3,
    [
      0x49B8083AU, 0x49A80839U, 0x4A960847U, 0x4A880847U, 0xC3A75EB1U, 0x49A90839U,
      0x49980838U, 0x49A80839U,
    ],
  ),
  (
    17,
    0,
    [
      0x987810F0U, 0x986710EFU, 0x996310FDU, 0x995510FDU, 0x68ED6767U, 0x986810EFU,
      0x985610EEU, 0x986710EFU,
    ],
  ),
  (
    17,
    1,
    [
      0x00110001U, 0x00000000U, 0x00FC000EU, 0x00EE000EU, 0xD0775678U, 0x00010000U,
      0xFFE0FFF0U, 0x00000000U,
    ],
  ),
  (
    17,
    2,
    [
      0x03410089U, 0x03300088U, 0x042C0096U, 0x041E0096U, 0xD3A75700U, 0x03310088U,
      0x031F0087U, 0x03300088U,
    ],
  ),
  (
    17,
    3,
    [
      0x523D0885U, 0x522C0884U, 0x53280892U, 0x531A0892U, 0x22B25EFCU, 0x522D0884U,
      0x521B0883U, 0x522C0884U,
    ],
  ),
  (
    31,
    0,
    [
      0xEE3E1EE2U, 0xEE1F1EE1U, 0xEFDF1EEFU, 0xEFD11EEFU, 0x79807559U, 0xEE201EE1U,
      0xEE001EE0U, 0xEE1F1EE1U,
    ],
  ),
  (
    31,
    1,
    [
      0x001F0001U, 0x00000000U, 0x01C0000EU, 0x01B2000EU, 0x8B525678U, 0x00010000U,
      0xFFD2FFF0U, 0x00000000U,
    ],
  ),
  (
    31,
    2,
    [
      0x137F01D2U, 0x136001D1U, 0x152001DFU, 0x151201DFU, 0x9EB25849U, 0x136101D1U,
      0x134101D0U, 0x136001D1U,
    ],
  ),
  (
    31,
    3,
    [
      0x073010ABU, 0x071110AAU, 0x08D110B8U, 0x08C310B8U, 0x92636722U, 0x071210AAU,
      0x06F210A9U, 0x071110AAU,
    ],
  ),
  (
    32,
    0,
    [
      0x0E2E1FE1U, 0x0E0E1FE0U, 0x0FDC1FEEU, 0x0FCE1FEEU, 0xEFD87658U, 0x0E0F1FE0U,
      0x0DEE1FDFU, 0x0E0E1FE0U,
    ],
  ),
  (
    32,
    1,
    [
      0x00200001U, 0x00000000U, 0x01CE000EU, 0x01C0000EU, 0xE1CA5678U, 0x00010000U,
      0xFFD1FFF0U, 0x00000000U,
    ],
  ),
  (
    32,
    2,
    [
      0x157001F1U, 0x155001F0U, 0x171E01FEU, 0x171001FEU, 0xF71A5868U, 0x155101F0U,
      0x153001EFU, 0x155001F0U,
    ],
  ),
  (
    32,
    3,
    [
      0x18B61186U, 0x18961185U, 0x1A641193U, 0x1A561193U, 0xFA6067FDU, 0x18971185U,
      0x18761184U, 0x18961185U,
    ],
  ),
  (
    33,
    0,
    [
      0x2F0E20E0U, 0x2EED20DFU, 0x30C920EDU, 0x30BB20EDU, 0x673E7757U, 0x2EEE20DFU,
      0x2ECC20DEU, 0x2EED20DFU,
    ],
  ),
  (
    33,
    1,
    [
      0x00210001U, 0x00000000U, 0x01DC000EU, 0x01CE000EU, 0x38515678U, 0x00010000U,
      0xFFD0FFF0U, 0x00000000U,
    ],
  ),
  (
    33,
    2,
    [
      0x17810211U, 0x17600210U, 0x193C021EU, 0x192E021EU, 0x4FB15888U, 0x17610210U,
      0x173F020FU, 0x17600210U,
    ],
  ),
  (
    33,
    3,
    [
      0x2AD3121DU, 0x2AB2121CU, 0x2C8E122AU, 0x2C80122AU, 0x63036894U, 0x2AB3121CU,
      0x2A91121BU, 0x2AB2121CU,
    ],
  ),
  (
    63,
    0,
    [
      0xD8C83EC2U, 0xD8893EC1U, 0xDC093ECFU, 0xDBFB3ECFU, 0x338F9539U, 0xD88A3EC1U,
      0xD84A3EC0U, 0xD8893EC1U,
    ],
  ),
  (
    63,
    1,
    [
      0x003F0001U, 0x00000000U, 0x0380000EU, 0x0372000EU, 0x5AF75678U, 0x00010000U,
      0xFFB2FFF0U, 0x00000000U,
    ],
  ),
  (
    63,
    2,
    [
      0xA2FF07A2U, 0xA2C007A1U, 0xA64007AFU, 0xA63207AFU, 0xFDB75E19U, 0xA2C107A1U,
      0xA28107A0U, 0xA2C007A1U,
    ],
  ),
  (
    63,
    3,
    [
      0x19BB1F55U, 0x197C1F54U, 0x1CFC1F62U, 0x1CEE1F62U, 0x747375CCU, 0x197D1F54U,
      0x193D1F53U, 0x197C1F54U,
    ],
  ),
  (
    64,
    0,
    [
      0x18983FC1U, 0x18583FC0U, 0x1BE63FCEU, 0x1BD83FCEU, 0xC9C79638U, 0x18593FC0U,
      0x18183FBFU, 0x18583FC0U,
    ],
  ),
  (
    64,
    1,
    [
      0x00400001U, 0x00000000U, 0x038E000EU, 0x0380000EU, 0xB16F5678U, 0x00010000U,
      0xFFB1FFF0U, 0x00000000U,
    ],
  ),
  (
    64,
    2,
    [
      0xAAE007E1U, 0xAAA007E0U, 0xAE2E07EEU, 0xAE2007EEU, 0x5C1E5E58U, 0xAAA107E0U,
      0xAA6007DFU, 0xAAA007E0U,
    ],
  ),
  (
    64,
    3,
    [
      0x392C1F71U, 0x38EC1F70U, 0x3C7A1F7EU, 0x3C6C1F7EU, 0xEA5B75E8U, 0x38ED1F70U,
      0x38AC1F6FU, 0x38EC1F70U,
    ],
  ),
  (
    65,
    0,
    [
      0x595840C0U, 0x591740BFU, 0x5CB340CDU, 0x5CA540CDU, 0x610D9737U, 0x591840BFU,
      0x58D640BEU, 0x591740BFU,
    ],
  ),
  (
    65,
    1,
    [
      0x00410001U, 0x00000000U, 0x039C000EU, 0x038E000EU, 0x07F65678U, 0x00010000U,
      0xFFB0FFF0U, 0x00000000U,
    ],
  ),
  (
    65,
    2,
    [
      0xB3010821U, 0xB2C00820U, 0xB65C082EU, 0xB64E082EU, 0xBAB65E98U, 0xB2C10820U,
      0xB27F081FU, 0xB2C00820U,
    ],
  ),
  (
    65,
    3,
    [
      0x59832057U, 0x59422056U, 0x5CDE2064U, 0x5CD02064U, 0x613876CEU, 0x59432056U,
      0x59012055U, 0x59422056U,
    ],
  ),
  (
    1023,
    0,
    [
      0x7D69FB2FU, 0x796AFB2EU, 0xB16AFB3CU, 0xB15CFB3CU, 0x296C51B5U, 0x796BFB2EU,
      0x756BFB2DU, 0x796AFB2EU,
    ],
  ),
  (
    1023,
    1,
    [
      0x03FF0001U, 0x00000000U, 0x3800000EU, 0x37F2000EU, 0xAFF35678U, 0x00010000U,
      0xFBF2FFF0U, 0x00000000U,
    ],
  ),
  (
    1023,
    2,
    [
      0xE6AAFD11U, 0xE2ABFD10U, 0x1ABAFD1EU, 0x1AACFD1EU, 0x92AD5397U, 0xE2ACFD10U,
      0xDEACFD0FU, 0xE2ABFD10U,
    ],
  ),
  (
    1023,
    3,
    [
      0x1B23FE30U, 0x1724FE2FU, 0x4F24FE3DU, 0x4F16FE3DU, 0xC71754B6U, 0x1725FE2FU,
      0x1325FE2EU, 0x1724FE2FU,
    ],
  ),
  (
    1024,
    0,
    [
      0x79A6FC2EU, 0x75A6FC2DU, 0xADB4FC3BU, 0xADA6FC3BU, 0x7C2052B4U, 0x75A7FC2DU,
      0x71A6FC2CU, 0x75A6FC2DU,
    ],
  ),
  (
    1024,
    1,
    [
      0x04000001U, 0x00000000U, 0x380E000EU, 0x3800000EU, 0x067A5678U, 0x00010000U,
      0xFBF1FFF0U, 0x00000000U,
    ],
  ),
  (
    1024,
    2,
    [
      0xE4C9FE10U, 0xE0C9FE0FU, 0x18E6FE1DU, 0x18D8FE1DU, 0xE7435496U, 0xE0CAFE0FU,
      0xDCC9FE0EU, 0xE0C9FE0FU,
    ],
  ),
  (
    1024,
    3,
    [
      0x19B7FE85U, 0x15B7FE84U, 0x4DC5FE92U, 0x4DB7FE92U, 0x1C31550BU, 0x15B8FE84U,
      0x11B7FE83U, 0x15B7FE84U,
    ],
  ),
  (
    1025,
    0,
    [
      0x76E2FD2DU, 0x72E1FD2CU, 0xAAFDFD3AU, 0xAAEFFD3AU, 0xCFD353B3U, 0x72E2FD2CU,
      0x6EE0FD2BU, 0x72E1FD2CU,
    ],
  ),
  (
    1025,
    1,
    [
      0x04010001U, 0x00000000U, 0x381C000EU, 0x380E000EU, 0x5CF25678U, 0x00010000U,
      0xFBF0FFF0U, 0x00000000U,
    ],
  ),
  (
    1025,
    2,
    [
      0xE2E8FE10U, 0xDEE7FE0FU, 0x1712FE1DU, 0x1704FE1DU, 0x3BE85496U, 0xDEE8FE0FU,
      0xDAE6FE0EU, 0xDEE7FE0FU,
    ],
  ),
  (
    1025,
    3,
    [
      0x1911FF4BU, 0x1510FF4AU, 0x4D2CFF58U, 0x4D1EFF58U, 0x720255D1U, 0x1511FF4AU,
      0x110FFF49U, 0x1510FF4AU,
    ],
  ),
  (
    5551,
    0,
    [
      0x56039A8DU, 0x40549A8CU, 0x70039A9AU, 0x6FF59A9AU, 0xB46DF104U, 0x40559A8CU,
      0x2AA59A8BU, 0x40549A8CU,
    ],
  ),
  (
    5551,
    1,
    [
      0x15AF0001U, 0x00000000U, 0x2FAF000EU, 0x2FA1000EU, 0x74195678U, 0x00010000U,
      0xEA42FFF0U, 0x00000000U,
    ],
  ),
  (
    5551,
    2,
    [
      0xC77EB190U, 0xB1CFB18FU, 0xE17EB19DU, 0xE170B19DU, 0x25F70816U, 0xB1D0B18FU,
      0x9C20B18EU, 0xB1CFB18FU,
    ],
  ),
  (
    5551,
    3,
    [
      0x34D1D927U, 0x1F22D926U, 0x4ED1D934U, 0x4EC3D934U, 0x933B2FADU, 0x1F23D926U,
      0x0973D925U, 0x1F22D926U,
    ],
  ),
  (
    5552,
    0,
    [
      0xF18F9B8CU, 0xDBDF9B8BU, 0x0BAB9B99U, 0x0B9D9B99U, 0xA67FF203U, 0xDBE09B8BU,
      0xC62F9B8AU, 0xDBDF9B8BU,
    ],
  ),
  (
    5552,
    1,
    [
      0x15B00001U, 0x00000000U, 0x2FBD000EU, 0x2FAF000EU, 0xCA915678U, 0x00010000U,
      0xEA41FFF0U, 0x00000000U,
    ],
  ),
  (
    5552,
    2,
    [
      0x79CCB23FU, 0x641CB23EU, 0x93D9B24CU, 0x93CBB24CU, 0x2EBC08C5U, 0x641DB23EU,
      0x4E6CB23DU, 0x641CB23EU,
    ],
  ),
  (
    5552,
    3,
    [
      0x0EE3DA03U, 0xF924DA02U, 0x28F0DA10U, 0x28E2DA10U, 0xC3C43089U, 0xF925DA02U,
      0xE374DA01U, 0xF924DA02U,
    ],
  ),
  (
    5553,
    0,
    [
      0x8E299C8BU, 0x78789C8AU, 0xA8439C98U, 0xA8359C98U, 0x9990F302U, 0x78799C8AU,
      0x62C79C89U, 0x78789C8AU,
    ],
  ),
  (
    5553,
    1,
    [
      0x15B10001U, 0x00000000U, 0x2FCB000EU, 0x2FBD000EU, 0x21185678U, 0x00010000U,
      0xEA40FFF0U, 0x00000000U,
    ],
  ),
  (
    5553,
    2,
    [
      0x2CCAB2EFU, 0x1719B2EEU, 0x46E4B2FCU, 0x46D6B2FCU, 0x38310975U, 0x171AB2EEU,
      0x0168B2EDU, 0x1719B2EEU,
    ],
  ),
  (
    5553,
    3,
    [
      0xE934DA51U, 0xD383DA50U, 0x035DDA5EU, 0x034FDA5EU, 0xF49B30D7U, 0xD384DA50U,
      0xBDD2DA4FU, 0xD383DA50U,
    ],
  ),
  (
    5536,
    0,
    [
      0xAFD08B9CU, 0x9A308B9BU, 0xC90D8BA9U, 0xC8FF8BA9U, 0xFCF6E213U, 0x9A318B9BU,
      0x84908B9AU, 0x9A308B9BU,
    ],
  ),
  (
    5536,
    1,
    [
      0x15A00001U, 0x00000000U, 0x2EDD000EU, 0x2ECF000EU, 0x62C65678U, 0x00010000U,
      0xEA51FFF0U, 0x00000000U,
    ],
  ),
  (
    5536,
    2,
    [
      0xA50FA7C7U, 0x8F6FA7C6U, 0xBE4CA7D4U, 0xBE3EA7D4U, 0xF235FE3EU, 0x8F70A7C6U,
      0x79CFA7C5U, 0x8F6FA7C6U,
    ],
  ),
  (
    5536,
    3,
    [
      0xB479D078U, 0x9ED9D077U, 0xCDB6D085U, 0xCDA8D085U, 0x01AE26FEU, 0x9EDAD077U,
      0x8939D076U, 0x9ED9D077U,
    ],
  ),
  (
    11008,
    0,
    [
      0x0F41D777U, 0xE432D776U, 0x3E6DD784U, 0x3E5FD784U, 0xF84F2DFDU, 0xE433D776U,
      0xB932D775U, 0xE432D776U,
    ],
  ),
  (
    11008,
    1,
    [
      0x2B000001U, 0x00000000U, 0x5A2C000EU, 0x5A1E000EU, 0x141D5678U, 0x00010000U,
      0xD4F1FFF0U, 0x00000000U,
    ],
  ),
  (
    11008,
    2,
    [
      0x159E6BBCU, 0xEA8F6BBBU, 0x44CA6BC9U, 0x44BC6BC9U, 0xFEACC233U, 0xEA906BBBU,
      0xBF8F6BBAU, 0xEA8F6BBBU,
    ],
  ),
  (
    11008,
    3,
    [
      0xA5098406U, 0x7A098405U, 0xD4358413U, 0xD4278413U, 0x8E26DA7DU, 0x7A0A8405U,
      0x4F098404U, 0x7A098405U,
    ],
  ),
  (
    65536,
    0,
    [
      0x77970EF2U, 0x77880EF1U, 0x78680EFFU, 0x785A0EFFU, 0x9B0F6569U, 0x77890EF1U,
      0x77790EF0U, 0x77880EF1U,
    ],
  ),
  (
    65536,
    1,
    [
      0x000F0001U, 0x00000000U, 0x00E0000EU, 0x00D2000EU, 0x23875678U, 0x00010000U,
      0xFFE2FFF0U, 0x00000000U,
    ],
  ),
  (
    65536,
    2,
    [
      0xBBBA8772U, 0xBBAB8771U, 0xBC8B877FU, 0xBC7D877FU, 0xDF32DDE9U, 0xBBAC8771U,
      0xBB9C8770U, 0xBBAB8771U,
    ],
  ),
  (
    65536,
    3,
    [
      0xD890A7FEU, 0xD881A7FDU, 0xD961A80BU, 0xD953A80BU, 0xFC08FE75U, 0xD882A7FDU,
      0xD872A7FCU, 0xD881A7FDU,
    ],
  ),
  (
    200000,
    0,
    [
      0x14D06057U, 0x07636056U, 0xC3676064U, 0xC3596064U, 0x46B6B6CEU, 0x07646056U,
      0xF9E76055U, 0x07636056U,
    ],
  ),
  (
    200000,
    1,
    [
      0x0D6D0001U, 0x00000000U, 0xBC04000EU, 0xBBF6000EU, 0x3F535678U, 0x00010000U,
      0xF284FFF0U, 0x00000000U,
    ],
  ),
  (
    200000,
    2,
    [
      0x4AE3182CU, 0x3D76182BU, 0xF97A1839U, 0xF96C1839U, 0x7CC96EA3U, 0x3D77182BU,
      0x3009182AU, 0x3D76182BU,
    ],
  ),
  (
    200000,
    3,
    [
      0x5715A5ABU, 0x49A8A5AAU, 0x05BBA5B8U, 0x05ADA5B8U, 0x88FBFC22U, 0x49A9A5AAU,
      0x3C3BA5A9U, 0x49A8A5AAU,
    ],
  ),
]

///|
test "Python zlib.adler32 matrix matches scalar and SIMD" {
  assert_eq(vector_lengths.length(), 22)
  assert_eq(vector_initials.length(), 8)
  assert_eq(zlib_expected_matrix.length(), 22 * 4)
  for (length, pattern, expected_row) in zlib_expected_matrix {
    let data = make_vector_input(length, pattern)
    for initial_idx in 0..<vector_initials.length() {
      let initial = vector_initials[initial_idx]
      let expected = expected_row[initial_idx]
      assert_eq(@adler32.adler32(data, initial~, simd=false), expected)
      assert_eq(@adler32.adler32(data, initial~, simd=true), expected)
      // Unaligned subviews at offsets 1, 3, 7, 15 inside a padded buffer.
      for off in [1, 3, 7, 15] {
        let padded = Bytes::makei(length + 32, i => {
          if i >= off && i < off + length {
            data[i - off]
          } else {
            b'\xA5'
          }
        })
        let view = padded[off:off + length]
        assert_eq(view.length(), length)
        assert_eq(@adler32.adler32(view, initial~, simd=false), expected)
        assert_eq(@adler32.adler32(view, initial~, simd=true), expected)
      }
    }
  }
}

///|
test "classic Python zlib.adler32 reference vectors and initials" {
  assert_eq(@adler32.adler32(b"", initial=0x00000001U, simd=false), 0x00000001U)
  assert_eq(@adler32.adler32(b"", initial=0x00000001U, simd=true), 0x00000001U)
  assert_eq(@adler32.adler32(b"", initial=0x00000000U, simd=false), 0x00000000U)
  assert_eq(@adler32.adler32(b"", initial=0x00000000U, simd=true), 0x00000000U)
  assert_eq(@adler32.adler32(b"", initial=0xFFFFFFFFU, simd=false), 0x000E000EU)
  assert_eq(@adler32.adler32(b"", initial=0xFFFFFFFFU, simd=true), 0x000E000EU)
  assert_eq(@adler32.adler32(b"", initial=0x12345678U, simd=false), 0x12345678U)
  assert_eq(@adler32.adler32(b"", initial=0x12345678U, simd=true), 0x12345678U)
  assert_eq(@adler32.adler32(b"", initial=0x00010000U, simd=false), 0x00010000U)
  assert_eq(@adler32.adler32(b"", initial=0x00010000U, simd=true), 0x00010000U)
  assert_eq(@adler32.adler32(b"", initial=0x0000FFF1U, simd=false), 0x00000000U)
  assert_eq(@adler32.adler32(b"", initial=0x0000FFF1U, simd=true), 0x00000000U)
  assert_eq(
    @adler32.adler32(b"\x61", initial=0x00000001U, simd=false),
    0x00620062U,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0x00000001U, simd=true),
    0x00620062U,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0x00000000U, simd=false),
    0x00610061U,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0x00000000U, simd=true),
    0x00610061U,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0xFFFFFFFFU, simd=false),
    0x007D006FU,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0xFFFFFFFFU, simd=true),
    0x007D006FU,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0x12345678U, simd=false),
    0x690D56D9U,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0x12345678U, simd=true),
    0x690D56D9U,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0x00010000U, simd=false),
    0x00620061U,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0x00010000U, simd=true),
    0x00620061U,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0x0000FFF1U, simd=false),
    0x00610061U,
  )
  assert_eq(
    @adler32.adler32(b"\x61", initial=0x0000FFF1U, simd=true),
    0x00610061U,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0x00000001U, simd=false),
    0x024D0127U,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0x00000001U, simd=true),
    0x024D0127U,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0x00000000U, simd=false),
    0x024A0126U,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0x00000000U, simd=true),
    0x024A0126U,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0xFFFFFFFFU, simd=false),
    0x02820134U,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0xFFFFFFFFU, simd=true),
    0x02820134U,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0x12345678U, simd=false),
    0x17F5579EU,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0x12345678U, simd=true),
    0x17F5579EU,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0x00010000U, simd=false),
    0x024B0126U,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0x00010000U, simd=true),
    0x024B0126U,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0x0000FFF1U, simd=false),
    0x024A0126U,
  )
  assert_eq(
    @adler32.adler32(b"\x61\x62\x63", initial=0x0000FFF1U, simd=true),
    0x024A0126U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0x00000001U,
      simd=false,
    ),
    0x11E60398U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0x00000001U,
      simd=true,
    ),
    0x11E60398U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0x00000000U,
      simd=false,
    ),
    0x11DD0397U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0x00000000U,
      simd=true,
    ),
    0x11DD0397U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0xFFFFFFFFU,
      simd=false,
    ),
    0x126903A5U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0xFFFFFFFFU,
      simd=true,
    ),
    0x126903A5U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0x12345678U,
      simd=false,
    ),
    0x2E765A0FU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0x12345678U,
      simd=true,
    ),
    0x2E765A0FU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0x00010000U,
      simd=false,
    ),
    0x11DE0397U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0x00010000U,
      simd=true,
    ),
    0x11DE0397U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0x0000FFF1U,
      simd=false,
    ),
    0x11DD0397U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x57\x69\x6B\x69\x70\x65\x64\x69\x61",
      initial=0x0000FFF1U,
      simd=true,
    ),
    0x11DD0397U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0x00000001U,
      simd=false,
    ),
    0x1A0B045DU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0x00000001U,
      simd=true,
    ),
    0x1A0B045DU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0x00000000U,
      simd=false,
    ),
    0x1A00045CU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0x00000000U,
      simd=true,
    ),
    0x1A00045CU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0xFFFFFFFFU,
      simd=false,
    ),
    0x1AA8046AU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0xFFFFFFFFU,
      simd=true,
    ),
    0x1AA8046AU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0x12345678U,
      simd=false,
    ),
    0xE3895AD4U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0x12345678U,
      simd=true,
    ),
    0xE3895AD4U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0x00010000U,
      simd=false,
    ),
    0x1A01045CU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0x00010000U,
      simd=true,
    ),
    0x1A01045CU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0x0000FFF1U,
      simd=false,
    ),
    0x1A00045CU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x68\x65\x6C\x6C\x6F\x20\x77\x6F\x72\x6C\x64",
      initial=0x0000FFF1U,
      simd=true,
    ),
    0x1A00045CU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0x00000001U,
      simd=false,
    ),
    0x091E01DEU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0x00000001U,
      simd=true,
    ),
    0x091E01DEU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0x00000000U,
      simd=false,
    ),
    0x091501DDU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0x00000000U,
      simd=true,
    ),
    0x091501DDU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0xFFFFFFFFU,
      simd=false,
    ),
    0x09A101EBU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0xFFFFFFFFU,
      simd=true,
    ),
    0x09A101EBU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0x12345678U,
      simd=false,
    ),
    0x25AE5855U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0x12345678U,
      simd=true,
    ),
    0x25AE5855U,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0x00010000U,
      simd=false,
    ),
    0x091601DDU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0x00010000U,
      simd=true,
    ),
    0x091601DDU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0x0000FFF1U,
      simd=false,
    ),
    0x091501DDU,
  )
  assert_eq(
    @adler32.adler32(
      b"\x31\x32\x33\x34\x35\x36\x37\x38\x39",
      initial=0x0000FFF1U,
      simd=true,
    ),
    0x091501DDU,
  )
  let ramp_tail = Bytes::makei(772, i => {
    if i < 768 {
      (i & 0xFF).to_byte()
    } else {
      [b'\x74', b'\x61', b'\x69', b'\x6C'][i - 768]
    }
  })
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0x00000001U, simd=false),
    0x9EF1803AU,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0x00000001U, simd=true),
    0x9EF1803AU,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0x00000000U, simd=false),
    0x9BED8039U,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0x00000000U, simd=true),
    0x9BED8039U,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0xFFFFFFFFU, simd=false),
    0xC6338047U,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0xFFFFFFFFU, simd=true),
    0xC6338047U,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0x12345678U, simd=false),
    0x7F4CD6B1U,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0x12345678U, simd=true),
    0x7F4CD6B1U,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0x00010000U, simd=false),
    0x9BEE8039U,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0x00010000U, simd=true),
    0x9BEE8039U,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0x0000FFF1U, simd=false),
    0x9BED8039U,
  )
  assert_eq(
    @adler32.adler32(ramp_tail, initial=0x0000FFF1U, simd=true),
    0x9BED8039U,
  )
}
