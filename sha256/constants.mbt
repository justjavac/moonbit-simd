///|
/// Number of bytes in one SHA-256 compression block (64).
let block_len_bytes : Int32 = 64

///|
/// Number of bytes in a SHA-256 digest (32).
let digest_len_bytes : Int32 = 32

///|
/// SHA-256 initial hash values (`H256_256`, FIPS 180-4 section 5.3.3, 8 words).
/// Words are the first 32 bits of the fractional parts of the square roots of
/// the first eight primes, stored in natural word order (not byte-swapped).
let iv256 : FixedArray[UInt32] = [
  0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU, 0x1f83d9abU,
  0x5be0cd19U,
]
