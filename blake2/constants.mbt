///|
/// Maximum BLAKE2b digest length in bytes (64).
const MAX_DIGEST_LEN : Int32 = 64

///|
/// Maximum BLAKE2b key length in bytes (64).
const MAX_KEY_LEN : Int32 = 64

///|
/// BLAKE2b compression block length in bytes (128).
const BLOCK_LEN : Int32 = 128

///|
/// BLAKE2b initialization vector (SHA-512 IV words), from upstream `blake2b/src/lib.rs`.
let iv_words : FixedArray[UInt64] = [
  0x6A09E667F3BCC908UL, 0xBB67AE8584CAA73BUL, 0x3C6EF372FE94F82BUL, 0xA54FF53A5F1D36F1UL,
  0x510E527FADE682D1UL, 0x9B05688C2B3E6C1FUL, 0x1F83D9ABFB41BD6BUL, 0x5BE0CD19137E2179UL,
]
