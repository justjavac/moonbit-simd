///|
/// BLAKE2s initialization vector (first eight 32-bit words of the fractional parts
/// of square roots of the first eight primes, shared with SHA-256 initial H).
///
/// Matches `BLAKE2S_IV` in RustCrypto `blake2` 0.10.6 `src/consts.rs` and RFC 7693
/// Section 2.6. Only word 0 is XORed with parameter block word 0 in sequential mode
/// (`fanout = 1`, `max_depth = 1`, zero salt/personalization/leaf/offset fields).
let iv_words : FixedArray[UInt32] = [
  0x6A09E667U, 0xBB67AE85U, 0x3C6EF372U, 0xA54FF53AU, 0x510E527FU, 0x9B05688CU, 0x1F83D9ABU,
  0x5BE0CD19U,
]
