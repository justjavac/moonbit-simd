///|
/// Argon2 algorithm variant (RFC 9106): `Argon2d` (data-dependent addressing),
/// `Argon2i` (data-independent addressing), or `Argon2id` (hybrid: first half of
/// pass 0 is data-independent like `Argon2i`, everything else data-dependent
/// like `Argon2d`; RFC 9106 §4 recommended default).
///
/// Numeric codes hashed into `H0` and address input blocks are `0`, `1`, and `2`
/// respectively (version is always `19` / `0x13`).
#derive(Eq, Debug)
pub(all) enum Argon2Kind {
  /// Data-dependent variant (`type = 0`), fast but vulnerable to cache-timing side channels.
  Argon2d
  /// Data-independent variant (`type = 1`), resistant to timing side channels.
  Argon2i
  /// Hybrid variant (`type = 2`), RFC 9106 §4 recommended default for password hashing.
  Argon2id
}

///|
/// Derives a raw Argon2 tag (`argon2d`, `argon2i`, or `argon2id`, version 19)
/// from `password` and `salt` with optional `secret` (pepper) and `ad`
/// (associated data). Returns freshly allocated `Bytes` of exact length
/// `out_len`; the result never aliases any input view.
///
/// Parameters and units:
/// - `password` (`BytesView`): password bytes; may be empty (`0` bytes allowed
///   per RFC 9106 / upstream `ARGON2_MIN_PWD_LENGTH = 0`).
/// - `salt` (`BytesView`): salt bytes; must be at least `8` bytes
///   (`ARGON2_MIN_SALT_LENGTH`; RFC 9106 §3.2 recommends `16` or more for new
///   password storage). Salt is hashed into `H0` but never mutated or retained.
/// - `kind` (default `Argon2id`): algorithm variant.
/// - `memory` (default `64`, in KiB = 1024-byte blocks): requested memory cost.
///   Must satisfy `8 * lanes <= memory <= 1048576` (1 GiB cap). Memory blocks
///   are rounded down per RFC 9106 to `m' = 4 * lanes * floor(memory / (4 * lanes))`
///   blocks of 1024 bytes; `H0` commits to the requested `memory` before
///   rounding (matching upstream `argon2.c` `initial_hash` and mooncrypt), while
///   data-independent address input blocks record the rounded `m'`.
/// - `passes` (default `3`): iteration count `t` in `1..=16777216`.
/// - `lanes` (default `1`): parallelism degree `p` in `1..=16777215` (`2^24 - 1`).
/// - `out_len` (default `32`): tag byte length in `4..=16777216` (16 MiB cap).
///   Both `H'` branches are implemented: BLAKE2b with `digest_length = out_len`
///   for `out_len <= 64`, and the 32-byte chaining schedule for `out_len > 64`.
/// - `secret` (default `b""`): optional secret key / pepper bytes.
/// - `ad` (default `b""`): optional associated data bytes.
/// - `simd` (default `true`): backend/SIMD request. On `native` and `wasm`,
///   `simd=true` runs the `V128` (`i64x2`) BlaMka `fill_block` kernel and
///   `simd=false` always runs scalar `UInt64` BlaMka. On `wasm-gc` and `js`,
///   `simd=true` falls back to scalar `UInt64` BlaMka. All settings return
///   identical tags.
///
/// Lanes execute sequentially within each slice (`pass -> slice -> lane`) with
/// slice-barrier semantics identical to parallel Argon2 threads (deterministic
/// and thread-free). Inside each 1024-byte block on `native`/`wasm` SIMD path,
/// the BlaMka permutation runs two `u64` words per `V128` lane. Only `V128`
/// shift/or rotations, `i64x2` adds/multiplies, and SSE2 baseline lane moves run
/// on native — no SSSE3 `i8x16_shuffle`/`swizzle`, no CPU feature assumptions,
/// and zero heap allocation inside block permutation/compression loops. Arena
/// and internal seed/tag buffers are wiped before return. Inputs are never
/// mutated and their `BytesView` `start_offset` (including unaligned offsets)
/// is honored.
///
/// Validation and errors: validation runs before allocating the arena or
/// reading any input byte, in exact order `lanes` -> `passes` -> `out_len` ->
/// `memory` -> `salt`, raising `Argon2Error` variants `InvalidLanes`,
/// `InvalidPasses`, `InvalidOutputLength`, `InvalidMemory`, or
/// `InvalidSaltLength` (see `Argon2Error` for exact fields and bounds). All
/// `8 * lanes` and block-size arithmetic is checked in `Int64` first so huge
/// hostile `memory` values (for example `2_000_000_000`) raise `InvalidMemory`
/// without `Int32` overflow or multi-gigabyte allocation.
///
/// ```mbt check
/// test {
///   let tag = try! @argon2.hash(
///     b"password",
///     b"somesalt",
///     memory=32,
///     passes=2,
///     lanes=1,
///     out_len=32,
///   )
///   assert_eq(
///     tag, b"\x31\x11\x1c\xc0\x53\xba\x0a\x79\x9c\x08\x84\x14\x8f\xd7\xec\x9d\xc3\x63\x1f\x3e\x8c\xf4\x76\xcc\xa9\x52\x1d\x4c\xcc\x51\x36\xe8",
///   )
///   assert_eq(
///     try! @argon2.hash(
///       b"password",
///       b"somesalt",
///       memory=32,
///       passes=2,
///       lanes=1,
///       out_len=32,
///       simd=false,
///     ),
///     tag,
///   )
/// }
/// ```
///
/// ```mbt check
/// test {
///   let tag = try! @argon2.hash(
///     b"password",
///     b"somesalt",
///     out_len=16,
///     memory=32,
///     passes=1,
///     lanes=1,
///   )
///   assert_eq(tag.length(), 16)
///   assert_eq(
///     tag, b"\xbc\x49\x45\x04\xe3\x52\x68\xde\x0b\xd4\x4c\x7b\xc4\x23\x31\xa9",
///   )
/// }
/// ```
pub fn hash(
  password : BytesView,
  salt : BytesView,
  kind~ : Argon2Kind = Argon2id,
  memory~ : Int32 = 64,
  passes~ : Int32 = 3,
  lanes~ : Int32 = 1,
  out_len~ : Int32 = 32,
  secret~ : BytesView = b"",
  ad~ : BytesView = b"",
  simd~ : Bool = true,
) -> Bytes raise Argon2Error {
  validate_params(memory, passes, lanes, out_len, salt.length())
  let geom = geometry_of(memory, lanes)
  hash_dispatch(
    password, salt, kind, geom, memory, passes, lanes, out_len, secret, ad, simd,
  )
}
