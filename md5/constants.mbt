///|
/// MD5 compression block size in bytes (RFC 1321 section 3.2).
const BLOCK_BYTES : Int32 = 64

///|
/// MD5 digest size in bytes (four little-endian 32-bit state words).
const DIGEST_BYTES : Int32 = 16

///|
/// Initial MD5 chaining state word `a` (RFC 1321 section 3.3).
const IV_A : UInt32 = 0x67452301U

///|
/// Initial MD5 chaining state word `b` (RFC 1321 section 3.3).
const IV_B : UInt32 = 0xefcdab89U

///|
/// Initial MD5 chaining state word `c` (RFC 1321 section 3.3).
const IV_C : UInt32 = 0x98badcfeU

///|
/// Initial MD5 chaining state word `d` (RFC 1321 section 3.3).
const IV_D : UInt32 = 0x10325476U
