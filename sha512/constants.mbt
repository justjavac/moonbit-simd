///|
/// Number of bytes in one SHA-512 compression block (128).
let block_len_bytes : Int32 = 128

///|
/// Number of bytes in a SHA-512 digest (64).
let digest_len_bytes : Int32 = 64

///|
/// SHA-512 initial hash values (`H512_512`, FIPS 180-4 section 5.3.5, 8 words).
/// Words are the first 64 bits of the fractional parts of the square roots of
/// the first eight primes, stored in natural word order (not byte-swapped).
let iv512 : FixedArray[UInt64] = [
  0x6a09e667f3bcc908UL, 0xbb67ae8584caa73bUL, 0x3c6ef372fe94f82bUL, 0xa54ff53a5f1d36f1UL,
  0x510e527fade682d1UL, 0x9b05688c2b3e6c1fUL, 0x1f83d9abfb41bd6bUL, 0x5be0cd19137e2179UL,
]
