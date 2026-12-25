///|
/// SHA-256 initial chaining state (FIPS 180-4 section 5.3.3, 8 big-endian words).
/// Derived from the fractional parts of the square roots of the first 8 primes;
/// also listed as `H256_256` in RustCrypto `sha2` (`consts.rs`).
let sha256_iv_words : FixedArray[UInt32] = [
  0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU, 0x1f83d9abU,
  0x5be0cd19U,
]

///|
/// SHA-256 64 round constants (FIPS 180-4 section 4.2.2; first 32 bits of the
/// fractional parts of the cube roots of the first 64 primes). Cross-checked with
/// `SHA256_RK` in RustCrypto `sha2` (`consts.rs`).
let sha256_k_words : FixedArray[UInt32] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U,
  0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU,
  0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU,
  0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU, 0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU,
  0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U, 0x19a4c116U,
  0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U,
  0xc67178f2U,
]

///|
/// Diagonal (pivoted) word order `PIVOT_ABCD` from RustCrypto `pivot.rs`:
/// canonical Salsa20 word `PIVOT_ABCD[k]` is placed at pivoted word slot `k`.
/// After 8 Salsa20/8 rounds in the `sse2.rs`/`simd128.rs` lane schedule the four
/// vectors return to these pivoted positions, so output unpack uses the same
/// table. Only referenced by `simd.mbt` on `native` and `wasm`.
#cfg(any(target="native", target="wasm"))
let pivot_abcd : FixedArray[Int32] = [
  0, 5, 10, 15, 4, 9, 14, 3, 8, 13, 2, 7, 12, 1, 6, 11,
]

///|
/// Maximum per-chain `ROMix` arena `128 * n * r` in bytes (64 MiB). Keeps every
/// arena `FixedArray` allocation well inside 32-bit `Int32` lengths on all targets.
let max_arena_bytes : Int64 = 67108864L

///|
/// Maximum initial `B` byte length `128 * r * p` (16 MiB). Implies `r * p <= 131072`
/// and bounds final PBKDF2 salt size, so hostile parameters fail before allocation.
let max_b_bytes : Int64 = 16777216L

///|
/// Standalone maximum block-size multiplier `r` (`2^24`). Combined with the 64 MiB
/// per-chain arena cap, `128 * r` never exceeds 32 MiB after validation.
let max_r_value : Int64 = 16777216L

///|
/// Maximum derived key byte length `out_len` (16 MiB documented cap; RFC 7914's
/// formal upper bound `(2^32 - 1) * 32` is larger but unsuitable for one allocation).
let max_out_len : Int32 = 16777216

///|
/// Maximum integer `r * p` satisfying the RFC/RustCrypto/mooncrypt rule
/// `128 * r * p < 2^30`: `floor((2^30 - 1) / 128) = 8388607 = 2^23 - 1`.
let max_rp_rfc : Int64 = 8388607L

///|
/// 32-bit rotate-left for `UInt32` words (`0 < n < 32` at every call site).
fn rotl32(x : UInt32, n : Int32) -> UInt32 {
  (x << n) | (x >> (32 - n))
}

///|
/// 32-bit rotate-right for `UInt32` words (`0 < n < 32` at every call site).
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}
