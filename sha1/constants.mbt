///|
/// Number of bytes in one SHA-1 compression block (FIPS 180-4 section 4.2.1).
let block_len_bytes : Int32 = 64

///|
/// Number of bytes in a SHA-1 digest (160-bit chaining value, 5 x 32-bit words).
let digest_len_bytes : Int32 = 20

///|
/// SHA-1 initial hash values (FIPS 180-4 section 5.3.1, RFC 3174 section 6.1,
/// RustCrypto `sha1` `src/lib.rs` `Sha1Core::default`), in natural word order.
let iv : FixedArray[UInt32] = [
  0x67452301U, 0xEFCDAB89U, 0x98BADCFEU, 0x10325476U, 0xC3D2E1F0U,
]

///|
/// Round constant for rounds `0..<20` (`K_t` in FIPS 180-4 section 4.2.1).
const K0 : UInt32 = 0x5A827999U

///|
/// Round constant for rounds `20..<40` (`K_t` in FIPS 180-4 section 4.2.1).
const K1 : UInt32 = 0x6ED9EBA1U

///|
/// Round constant for rounds `40..<60` (`K_t` in FIPS 180-4 section 4.2.1).
const K2 : UInt32 = 0x8F1BBCDCU

///|
/// Round constant for rounds `60..<80` (`K_t` in FIPS 180-4 section 4.2.1).
const K3 : UInt32 = 0xCA62C1D6U
