///|
/// Computes the 32-bit xxHash (`XXH32`) fingerprint of `data` with `seed`.
///
/// XXH32 is a fast non-cryptographic hash: it produces a 32-bit fingerprint for
/// hash tables, checksums, and deduplication, and is not designed to resist
/// intentional collisions, preimage attacks, or attackers choosing inputs.
/// Identical `(data, seed)` pairs always produce the same digest on every CPU
/// architecture, endianness, and backend; XXH32 digests differ from XXH64 ones.
///
/// `seed` initializes the four lane accumulators (or the short-input accumulator
/// for inputs shorter than 16 bytes) and is mixed into every length. The default
/// `seed` is `0U`. Tail bytes after the last full 16-byte stripe are folded in
/// 4-byte little-endian groups then single bytes before the avalanche mix, so
/// all input bytes affect the result.
///
/// `data` is borrowed as a half-open byte view: unaligned views and subviews are
/// supported, loads never touch bytes outside `data`, and `data` is never
/// mutated. Empty input is valid (`xxh32(b"", seed=0U) == 0x02CC5D05U`).
///
/// When `simd=true`, this build's measured dispatch policy executes the four
/// scalar lane accumulators on every backend (`native`, `wasm`, `wasm-gc`,
/// `js`), identical to `simd=false`. Vector `i32x4` stripe kernels are compiled
/// for `native`/`wasm` and parity-tested, but measured slower on native SSE2
/// (`pmuludq`-emulated multiplies) and linear-memory Wasm SIMD128 because four
/// scalar chains overlap better than one serialized vector chain (matching
/// upstream `XXH32_round`'s anti-autovectorization guard). Short inputs (`< 16`
/// bytes) skip stripes and fold the seed plus `PRIME32_5` directly.
///
/// ```mbt check
/// test {
///   assert_eq(@xxhash.xxh32(b""), 0x02CC5D05U)
///   assert_eq(@xxhash.xxh32(b"abc"), 0x32D153FFU)
///   assert_eq(
///     @xxhash.xxh32(b"abcdef", seed=1U, simd=false),
///     @xxhash.xxh32(b"abcdef", seed=1U),
///   )
/// }
/// ```
pub fn xxh32(
  data : BytesView,
  seed~ : UInt32 = 0U,
  simd~ : Bool = true,
) -> UInt32 {
  xxh32_dispatch(data, seed, simd)
}

///|
/// Computes the 64-bit xxHash (`XXH64`) fingerprint of `data` with `seed`.
///
/// XXH64 is a fast non-cryptographic hash for 64-bit targets: it maps input to
/// a 64-bit fingerprint and does not provide cryptographic collision or
/// preimage resistance. For a given variant and seed, results are identical
/// across CPUs, endianness, and backends.
///
/// `seed` is an unsigned 64-bit seed (`0UL` by default) used to initialize the
/// four 64-bit accumulators. Inputs of at least 32 bytes are consumed in 32-byte
/// stripes (four little-endian 64-bit lanes); the four accumulators are then
/// merged with convergence rotations and merge rounds. Remaining `0..31` tail
/// bytes are processed in 8-byte, 4-byte, then 1-byte groups, and the full
/// length (modulo `2^64`) is added before the avalanche. Unaligned `BytesView`
/// subviews are hashed without reading outside the view or mutating it. Empty
/// input returns `0xEF46DB3751D8E999UL` for `seed=0UL`.
///
/// When `simd=true`, this build's measured dispatch policy runs the four scalar
/// 64-bit lane accumulators on every backend (`native`, `wasm`, `wasm-gc`, `js`),
/// identical to `simd=false`. Two-`i64x2` vector stripe kernels are compiled
/// for `native`/`wasm` and parity-tested, but are not selected by dispatch:
/// `i64x2_mul` has no single SSE2 or Wasm SIMD128 instruction and measured ~2x
/// slower than four scalar `imulq` chains on bulk inputs. Inputs shorter than
/// 32 bytes skip stripes and start from `seed + PRIME64_5`.
///
/// ```mbt check
/// test {
///   assert_eq(@xxhash.xxh64(b""), 0xEF46DB3751D8E999UL)
///   assert_eq(@xxhash.xxh64(b"abc"), 0x44BC2CF5AD770999UL)
/// }
/// ```
pub fn xxh64(
  data : BytesView,
  seed~ : UInt64 = 0UL,
  simd~ : Bool = true,
) -> UInt64 {
  xxh64_dispatch(data, seed, simd)
}
