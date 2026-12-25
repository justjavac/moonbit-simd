///|
/// Builds an `i64x2` vector from two `UInt64` lane values using hardware
/// splat and constant-lane replace (no heap allocation or byte shuffle).
#cfg(any(target="native", target="wasm"))
#inline
fn pair(a0 : UInt64, a1 : UInt64) -> V128 {
  let v = @simd.i64x2_splat(a0)
  @simd.i64x2_replace_lane(v, a1, 1)
}

///|
/// Reinterprets an immutable `Bytes` as `FixedArray[Byte]` (zero-copy read-only
/// view of the same `Byte` buffer, used only for unaligned `v128_load` reads).
#cfg(any(target="native", target="wasm"))
fn bytes_as_fixedarray(data : Bytes) -> FixedArray[Byte] = "%identity"

///|
/// Byte-swaps each 64-bit lane of `v` on native SSE2 without SSSE3:
/// swaps bytes inside 16-bit lanes (`i16x8` shifts/OR), then 16-bit halves
/// inside 32-bit lanes (`i32x4` shifts/OR), then 32-bit halves inside
/// 64-bit lanes (`i64x2` shifts/OR). Disjoint shifted bit fields make OR
/// exact with no masks, byte shuffles, or memory round-trips.
#cfg(target="native")
#inline
fn bswap64_v(v : V128) -> V128 {
  let bs0_out = @simd.i16x8_shl(v, 8)
  let bs1_out = @simd.i16x8_shr_u(v, 8)
  let out_st1 = @simd.v128_or_(bs0_out, bs1_out)
  let bs2_out = @simd.i32x4_shl(out_st1, 16)
  let bs3_out = @simd.i32x4_shr_u(out_st1, 16)
  let out_st2 = @simd.v128_or_(bs2_out, bs3_out)
  let bs4_out = @simd.i64x2_shl(out_st2, 32)
  let bs5_out = @simd.i64x2_shr_u(out_st2, 32)
  @simd.v128_or_(bs4_out, bs5_out)
}

///|
/// Byte-swaps each 64-bit lane of `v` on Wasm SIMD128 with one `i8x16.shuffle`.
#cfg(target="wasm")
#inline
fn bswap64_v(v : V128) -> V128 {
  @simd.i8x16_shuffle(
    v, v, 7, 6, 5, 4, 3, 2, 1, 0, 15, 14, 13, 12, 11, 10, 9, 8,
  )
}

///|
/// Stores a raw schedule vector into `wbuf` at literal byte offset `off` on
/// native (`wbuf` has length 640 >= `off + 16`); no-op on Wasm where raw vectors
/// stay in SSA `V128` values and never round-trip through memory.
#cfg(target="native")
#inline
fn store_wg(wbuf : FixedArray[Byte], off : Int32, v : V128) -> Unit {
  @simd.v128_store(wbuf, off, v)
}

///|
/// Wasm `store_wg` no-op (`wbuf`, `off`, and `v` are unused on Wasm).
#cfg(target="wasm")
#inline
fn store_wg(wbuf : FixedArray[Byte], off : Int32, v : V128) -> Unit {
  let _ = wbuf
  let _ = off
  let _ = v
}

///|
/// Returns `[a[1], b[0]]` (one `u64` pair right-shift of `[a, b]`, equal to
/// upstream `u64x2_shuffle::<1, 2>(x[0], x[1])`). On native loads 16 bytes from
/// `wbuf` at literal byte offset `off` (caller passes `16*s + 8` and guarantees
/// the raw schedule window is stored contiguously in `wbuf`); on Wasm uses one
/// `i8x16.shuffle` on `a` and `b`.
#cfg(target="native")
#inline
fn sched_t0(a : V128, b : V128, wbuf : FixedArray[Byte], off : Int32) -> V128 {
  let _ = a
  let _ = b
  @simd.v128_load(wbuf, off)
}

///|
/// Wasm `sched_t0`: one `i8x16.shuffle` selecting bytes `8..24` of `[a, b]`.
#cfg(target="wasm")
#inline
fn sched_t0(a : V128, b : V128, wbuf : FixedArray[Byte], off : Int32) -> V128 {
  let _ = wbuf
  let _ = off
  @simd.i8x16_shuffle(
    a, b, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23,
  )
}

///|
/// Returns `[c[1], d[0]]` (equal to upstream `u64x2_shuffle::<1, 2>(x[4], x[5])`).
/// On native loads 16 bytes from `wbuf` at literal byte offset `off` (caller
/// passes `16*s + 72` and guarantees the raw schedule window is stored in
/// `wbuf`); on Wasm uses one `i8x16.shuffle` on `c` and `d`.
#cfg(target="native")
#inline
fn sched_t3(c : V128, d : V128, wbuf : FixedArray[Byte], off : Int32) -> V128 {
  let _ = c
  let _ = d
  @simd.v128_load(wbuf, off)
}

///|
/// Wasm `sched_t3`: one `i8x16.shuffle` selecting bytes `8..24` of `[c, d]`.
#cfg(target="wasm")
#inline
fn sched_t3(c : V128, d : V128, wbuf : FixedArray[Byte], off : Int32) -> V128 {
  let _ = wbuf
  let _ = off
  @simd.i8x16_shuffle(
    c, d, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23,
  )
}

///|
/// The 40 SHA-512 round-constant pairs `K[2g..2g+2]` packed as `i64x2`
/// vectors (`g` in `0..<40`), built once at module initialization and
/// never rebuilt inside block loops (every `unsafe_get` index below is a
/// compile-time literal in `0..<40` and `k_vecs.length() == 40`).
#cfg(any(target="native", target="wasm"))
let k_vecs : FixedArray[V128] = [
  pair(0x428a2f98d728ae22UL, 0x7137449123ef65cdUL),
  pair(0xb5c0fbcfec4d3b2fUL, 0xe9b5dba58189dbbcUL),
  pair(0x3956c25bf348b538UL, 0x59f111f1b605d019UL),
  pair(0x923f82a4af194f9bUL, 0xab1c5ed5da6d8118UL),
  pair(0xd807aa98a3030242UL, 0x12835b0145706fbeUL),
  pair(0x243185be4ee4b28cUL, 0x550c7dc3d5ffb4e2UL),
  pair(0x72be5d74f27b896fUL, 0x80deb1fe3b1696b1UL),
  pair(0x9bdc06a725c71235UL, 0xc19bf174cf692694UL),
  pair(0xe49b69c19ef14ad2UL, 0xefbe4786384f25e3UL),
  pair(0x0fc19dc68b8cd5b5UL, 0x240ca1cc77ac9c65UL),
  pair(0x2de92c6f592b0275UL, 0x4a7484aa6ea6e483UL),
  pair(0x5cb0a9dcbd41fbd4UL, 0x76f988da831153b5UL),
  pair(0x983e5152ee66dfabUL, 0xa831c66d2db43210UL),
  pair(0xb00327c898fb213fUL, 0xbf597fc7beef0ee4UL),
  pair(0xc6e00bf33da88fc2UL, 0xd5a79147930aa725UL),
  pair(0x06ca6351e003826fUL, 0x142929670a0e6e70UL),
  pair(0x27b70a8546d22ffcUL, 0x2e1b21385c26c926UL),
  pair(0x4d2c6dfc5ac42aedUL, 0x53380d139d95b3dfUL),
  pair(0x650a73548baf63deUL, 0x766a0abb3c77b2a8UL),
  pair(0x81c2c92e47edaee6UL, 0x92722c851482353bUL),
  pair(0xa2bfe8a14cf10364UL, 0xa81a664bbc423001UL),
  pair(0xc24b8b70d0f89791UL, 0xc76c51a30654be30UL),
  pair(0xd192e819d6ef5218UL, 0xd69906245565a910UL),
  pair(0xf40e35855771202aUL, 0x106aa07032bbd1b8UL),
  pair(0x19a4c116b8d2d0c8UL, 0x1e376c085141ab53UL),
  pair(0x2748774cdf8eeb99UL, 0x34b0bcb5e19b48a8UL),
  pair(0x391c0cb3c5c95a63UL, 0x4ed8aa4ae3418acbUL),
  pair(0x5b9cca4f7763e373UL, 0x682e6ff3d6b2b8a3UL),
  pair(0x748f82ee5defb2fcUL, 0x78a5636f43172f60UL),
  pair(0x84c87814a1f0ab72UL, 0x8cc702081a6439ecUL),
  pair(0x90befffa23631e28UL, 0xa4506cebde82bde9UL),
  pair(0xbef9a3f7b2c67915UL, 0xc67178f2e372532bUL),
  pair(0xca273eceea26619cUL, 0xd186b8c721c0c207UL),
  pair(0xeada7dd6cde0eb1eUL, 0xf57d4f7fee6ed178UL),
  pair(0x06f067aa72176fbaUL, 0x0a637dc5a2c898a6UL),
  pair(0x113f9804bef90daeUL, 0x1b710b35131c471bUL),
  pair(0x28db77f523047d84UL, 0x32caab7b40c72493UL),
  pair(0x3c9ebe0a15c9bebcUL, 0x431d67c49c100d4cUL),
  pair(0x4cc5d4becb3e42b6UL, 0x597f299cfc657e2aUL),
  pair(0x5fcb6fab3ad6faecUL, 0x6c44198c4a475817UL),
]

///|
/// Portable `V128` SHA-512 compression over `nblocks` contiguous 128-byte blocks
/// of `data` starting at absolute byte offset `start`, accumulating into the
/// 8-word `UInt64` `state` (`#cfg(any(target="native", target="wasm"))`).
///
/// Caller guarantees `state.length() == 8`, `k_vecs.length() == 40` (every
/// `state.unsafe_get`/`unsafe_set` and `k_vecs.unsafe_get` index is a compile-time
/// literal in `0..<8` / `0..<40`), `nblocks >= 0`, and
/// `start + nblocks * 128 <= data.length()` (so every `v128_load` stays inside
/// `data` and never overflows `Int`).
///
/// Ported from upstream `src/sha512/wasm32_simd128.rs` (`compress`, `load_data`,
/// `rounds_0_63`, `rounds_64_79`, `sha512_update_x`, `sha_round` `wk` convention,
/// `accumulate_state`): 8 `i64x2` raw schedule window vectors hold big-endian
/// `W` word pairs, and 8 `ms` slots hold `W + K` pre-added pairs (`ms[i]` initial
/// `x[i] + K[2i..2i+2]`). The 32 schedule updates of `rounds_0_63` produce pairs
/// `8..<40` while running rounds of the previous `ms[j]` slot contents, and the
/// final 16 rounds read the remaining `ms[0..<8]` pairs (`W[64..80] + K[64..80]`)
/// without further schedule updates or `K` additions (`sha_round` receives `wk`
/// with `K` already added). All 80 scalar rounds are straight-line unrolled with
/// local `UInt64` variables `a..h` and literal lane indices `0` and `1` on
/// `i64x2_extract_lane`. Schedule recurrences use upstream `sha512_update_x`
/// shifts and XORs of disjoint bit fields (equivalent to `sig0`/`sig1` rotations
/// and logical shifts, verified by model).
///
/// Memory hygiene on native (SSE2 baseline, no SSSE3): `wbuf` (640 bytes,
/// `FixedArray[Byte]`) is allocated once per call outside the block loop and
/// never reallocated per block or round. Only `store_wg` (`v128_store`) and
/// `sched_t0`/`sched_t3` (`v128_load`) touch `wbuf` on native, with compile-time
/// literal byte offsets that are multiples of 8 (unaligned-safe). Each block
/// stores raw pairs `W[0..16]` at `0..<128`, and step `s` (`0..<32`) loads `t0`
/// (`[W[2s+1], W[2s+2]]`) at `16*s + 8` and `t3` (`[W[2s+9], W[2s+10]]`) at
/// `16*s + 72`, and stores the new raw pair at `16*s + 128` (`[16*s+128,
/// 16*s+144)`). Maximum byte offset touched is 640 exclusive (at `s = 31`) and
/// every load reads bytes already stored earlier in the same block (asserted by
/// the generator). `bswap64_v` uses pure SSE2 shifts/ORs instead of
/// `i8x16_shuffle`/`i8x16_swizzle`.
///
/// Wasm SIMD128: `store_wg` is a no-op and all cross-lane schedule pair shifts
/// (`sched_t0`/`sched_t3`) and `bswap64_v` are single `i8x16.shuffle`
/// instructions in pure SSA (the unused `wbuf` is allocated once per call
/// outside the loop and never read or written on Wasm).
#cfg(any(target="native", target="wasm"))
fn compress_simd_blocks(
  state : FixedArray[UInt64],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
) -> Unit {
  let fa = bytes_as_fixedarray(data)
  let wbuf = FixedArray::make(640, b'\x00')

  let mut h0 = state.unsafe_get(0)

  let mut h1 = state.unsafe_get(1)

  let mut h2 = state.unsafe_get(2)

  let mut h3 = state.unsafe_get(3)

  let mut h4 = state.unsafe_get(4)

  let mut h5 = state.unsafe_get(5)

  let mut h6 = state.unsafe_get(6)

  let mut h7 = state.unsafe_get(7)

  for blk in 0..<nblocks {
    let off = start + blk * block_len_bytes

    let x0 = bswap64_v(@simd.v128_load(fa, off + 0))

    let x1 = bswap64_v(@simd.v128_load(fa, off + 16))

    let x2 = bswap64_v(@simd.v128_load(fa, off + 32))

    let x3 = bswap64_v(@simd.v128_load(fa, off + 48))

    let x4 = bswap64_v(@simd.v128_load(fa, off + 64))

    let x5 = bswap64_v(@simd.v128_load(fa, off + 80))

    let x6 = bswap64_v(@simd.v128_load(fa, off + 96))

    let x7 = bswap64_v(@simd.v128_load(fa, off + 112))

    store_wg(wbuf, 0, x0)

    store_wg(wbuf, 16, x1)

    store_wg(wbuf, 32, x2)

    store_wg(wbuf, 48, x3)

    store_wg(wbuf, 64, x4)

    store_wg(wbuf, 80, x5)

    store_wg(wbuf, 96, x6)

    store_wg(wbuf, 112, x7)

    let ms0 = @simd.i64x2_add(x0, k_vecs.unsafe_get(0))

    let ms1 = @simd.i64x2_add(x1, k_vecs.unsafe_get(1))

    let ms2 = @simd.i64x2_add(x2, k_vecs.unsafe_get(2))

    let ms3 = @simd.i64x2_add(x3, k_vecs.unsafe_get(3))

    let ms4 = @simd.i64x2_add(x4, k_vecs.unsafe_get(4))

    let ms5 = @simd.i64x2_add(x5, k_vecs.unsafe_get(5))

    let ms6 = @simd.i64x2_add(x6, k_vecs.unsafe_get(6))

    let ms7 = @simd.i64x2_add(x7, k_vecs.unsafe_get(7))

    let u0_t0 = sched_t0(x0, x1, wbuf, 8)

    let u0_t3 = sched_t3(x4, x5, wbuf, 72)

    let u0_t2a = @simd.i64x2_shr_u(u0_t0, 1)

    let u0_x0a = @simd.i64x2_add(x0, u0_t3)

    let u0_t3b = @simd.i64x2_shr_u(u0_t0, 7)

    let u0_t1a = @simd.i64x2_shl(u0_t0, 56)

    let u0_t0b = @simd.v128_xor(u0_t3b, u0_t2a)

    let u0_t2b = @simd.i64x2_shr_u(u0_t2a, 7)

    let u0_t0c = @simd.v128_xor(u0_t0b, u0_t1a)

    let u0_t1b = @simd.i64x2_shl(u0_t1a, 7)

    let u0_t0d = @simd.v128_xor(u0_t0c, u0_t2b)

    let u0_t0e = @simd.v128_xor(u0_t0d, u0_t1b)

    let u0_t3c = @simd.i64x2_shr_u(x7, 6)

    let u0_t2c = @simd.i64x2_shl(x7, 3)

    let u0_x0b = @simd.i64x2_add(u0_x0a, u0_t0e)

    let u0_t1c = @simd.i64x2_shr_u(x7, 19)

    let u0_t3d = @simd.v128_xor(u0_t3c, u0_t2c)

    let u0_t2d = @simd.i64x2_shl(u0_t2c, 42)

    let u0_t3e = @simd.v128_xor(u0_t3d, u0_t1c)

    let u0_t1d = @simd.i64x2_shr_u(u0_t1c, 42)

    let u0_t3f = @simd.v128_xor(u0_t3e, u0_t2d)

    let u0_t3g = @simd.v128_xor(u0_t3f, u0_t1d)

    let u0_raw = @simd.i64x2_add(u0_x0b, u0_t3g)

    store_wg(wbuf, 128, u0_raw)

    let mut a = h0

    let mut b = h1

    let mut c = h2

    let mut d = h3

    let mut e = h4

    let mut f = h5

    let mut g = h6

    let mut h = h7

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms0, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms0, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u0_ms = @simd.i64x2_add(u0_raw, k_vecs.unsafe_get(8))

    let u1_t0 = sched_t0(x1, x2, wbuf, 24)

    let u1_t3 = sched_t3(x5, x6, wbuf, 88)

    let u1_t2a = @simd.i64x2_shr_u(u1_t0, 1)

    let u1_x0a = @simd.i64x2_add(x1, u1_t3)

    let u1_t3b = @simd.i64x2_shr_u(u1_t0, 7)

    let u1_t1a = @simd.i64x2_shl(u1_t0, 56)

    let u1_t0b = @simd.v128_xor(u1_t3b, u1_t2a)

    let u1_t2b = @simd.i64x2_shr_u(u1_t2a, 7)

    let u1_t0c = @simd.v128_xor(u1_t0b, u1_t1a)

    let u1_t1b = @simd.i64x2_shl(u1_t1a, 7)

    let u1_t0d = @simd.v128_xor(u1_t0c, u1_t2b)

    let u1_t0e = @simd.v128_xor(u1_t0d, u1_t1b)

    let u1_t3c = @simd.i64x2_shr_u(u0_raw, 6)

    let u1_t2c = @simd.i64x2_shl(u0_raw, 3)

    let u1_x0b = @simd.i64x2_add(u1_x0a, u1_t0e)

    let u1_t1c = @simd.i64x2_shr_u(u0_raw, 19)

    let u1_t3d = @simd.v128_xor(u1_t3c, u1_t2c)

    let u1_t2d = @simd.i64x2_shl(u1_t2c, 42)

    let u1_t3e = @simd.v128_xor(u1_t3d, u1_t1c)

    let u1_t1d = @simd.i64x2_shr_u(u1_t1c, 42)

    let u1_t3f = @simd.v128_xor(u1_t3e, u1_t2d)

    let u1_t3g = @simd.v128_xor(u1_t3f, u1_t1d)

    let u1_raw = @simd.i64x2_add(u1_x0b, u1_t3g)

    store_wg(wbuf, 144, u1_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms1, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms1, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u1_ms = @simd.i64x2_add(u1_raw, k_vecs.unsafe_get(9))

    let u2_t0 = sched_t0(x2, x3, wbuf, 40)

    let u2_t3 = sched_t3(x6, x7, wbuf, 104)

    let u2_t2a = @simd.i64x2_shr_u(u2_t0, 1)

    let u2_x0a = @simd.i64x2_add(x2, u2_t3)

    let u2_t3b = @simd.i64x2_shr_u(u2_t0, 7)

    let u2_t1a = @simd.i64x2_shl(u2_t0, 56)

    let u2_t0b = @simd.v128_xor(u2_t3b, u2_t2a)

    let u2_t2b = @simd.i64x2_shr_u(u2_t2a, 7)

    let u2_t0c = @simd.v128_xor(u2_t0b, u2_t1a)

    let u2_t1b = @simd.i64x2_shl(u2_t1a, 7)

    let u2_t0d = @simd.v128_xor(u2_t0c, u2_t2b)

    let u2_t0e = @simd.v128_xor(u2_t0d, u2_t1b)

    let u2_t3c = @simd.i64x2_shr_u(u1_raw, 6)

    let u2_t2c = @simd.i64x2_shl(u1_raw, 3)

    let u2_x0b = @simd.i64x2_add(u2_x0a, u2_t0e)

    let u2_t1c = @simd.i64x2_shr_u(u1_raw, 19)

    let u2_t3d = @simd.v128_xor(u2_t3c, u2_t2c)

    let u2_t2d = @simd.i64x2_shl(u2_t2c, 42)

    let u2_t3e = @simd.v128_xor(u2_t3d, u2_t1c)

    let u2_t1d = @simd.i64x2_shr_u(u2_t1c, 42)

    let u2_t3f = @simd.v128_xor(u2_t3e, u2_t2d)

    let u2_t3g = @simd.v128_xor(u2_t3f, u2_t1d)

    let u2_raw = @simd.i64x2_add(u2_x0b, u2_t3g)

    store_wg(wbuf, 160, u2_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms2, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms2, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u2_ms = @simd.i64x2_add(u2_raw, k_vecs.unsafe_get(10))

    let u3_t0 = sched_t0(x3, x4, wbuf, 56)

    let u3_t3 = sched_t3(x7, u0_raw, wbuf, 120)

    let u3_t2a = @simd.i64x2_shr_u(u3_t0, 1)

    let u3_x0a = @simd.i64x2_add(x3, u3_t3)

    let u3_t3b = @simd.i64x2_shr_u(u3_t0, 7)

    let u3_t1a = @simd.i64x2_shl(u3_t0, 56)

    let u3_t0b = @simd.v128_xor(u3_t3b, u3_t2a)

    let u3_t2b = @simd.i64x2_shr_u(u3_t2a, 7)

    let u3_t0c = @simd.v128_xor(u3_t0b, u3_t1a)

    let u3_t1b = @simd.i64x2_shl(u3_t1a, 7)

    let u3_t0d = @simd.v128_xor(u3_t0c, u3_t2b)

    let u3_t0e = @simd.v128_xor(u3_t0d, u3_t1b)

    let u3_t3c = @simd.i64x2_shr_u(u2_raw, 6)

    let u3_t2c = @simd.i64x2_shl(u2_raw, 3)

    let u3_x0b = @simd.i64x2_add(u3_x0a, u3_t0e)

    let u3_t1c = @simd.i64x2_shr_u(u2_raw, 19)

    let u3_t3d = @simd.v128_xor(u3_t3c, u3_t2c)

    let u3_t2d = @simd.i64x2_shl(u3_t2c, 42)

    let u3_t3e = @simd.v128_xor(u3_t3d, u3_t1c)

    let u3_t1d = @simd.i64x2_shr_u(u3_t1c, 42)

    let u3_t3f = @simd.v128_xor(u3_t3e, u3_t2d)

    let u3_t3g = @simd.v128_xor(u3_t3f, u3_t1d)

    let u3_raw = @simd.i64x2_add(u3_x0b, u3_t3g)

    store_wg(wbuf, 176, u3_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms3, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms3, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u3_ms = @simd.i64x2_add(u3_raw, k_vecs.unsafe_get(11))

    let u4_t0 = sched_t0(x4, x5, wbuf, 72)

    let u4_t3 = sched_t3(u0_raw, u1_raw, wbuf, 136)

    let u4_t2a = @simd.i64x2_shr_u(u4_t0, 1)

    let u4_x0a = @simd.i64x2_add(x4, u4_t3)

    let u4_t3b = @simd.i64x2_shr_u(u4_t0, 7)

    let u4_t1a = @simd.i64x2_shl(u4_t0, 56)

    let u4_t0b = @simd.v128_xor(u4_t3b, u4_t2a)

    let u4_t2b = @simd.i64x2_shr_u(u4_t2a, 7)

    let u4_t0c = @simd.v128_xor(u4_t0b, u4_t1a)

    let u4_t1b = @simd.i64x2_shl(u4_t1a, 7)

    let u4_t0d = @simd.v128_xor(u4_t0c, u4_t2b)

    let u4_t0e = @simd.v128_xor(u4_t0d, u4_t1b)

    let u4_t3c = @simd.i64x2_shr_u(u3_raw, 6)

    let u4_t2c = @simd.i64x2_shl(u3_raw, 3)

    let u4_x0b = @simd.i64x2_add(u4_x0a, u4_t0e)

    let u4_t1c = @simd.i64x2_shr_u(u3_raw, 19)

    let u4_t3d = @simd.v128_xor(u4_t3c, u4_t2c)

    let u4_t2d = @simd.i64x2_shl(u4_t2c, 42)

    let u4_t3e = @simd.v128_xor(u4_t3d, u4_t1c)

    let u4_t1d = @simd.i64x2_shr_u(u4_t1c, 42)

    let u4_t3f = @simd.v128_xor(u4_t3e, u4_t2d)

    let u4_t3g = @simd.v128_xor(u4_t3f, u4_t1d)

    let u4_raw = @simd.i64x2_add(u4_x0b, u4_t3g)

    store_wg(wbuf, 192, u4_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms4, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms4, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u4_ms = @simd.i64x2_add(u4_raw, k_vecs.unsafe_get(12))

    let u5_t0 = sched_t0(x5, x6, wbuf, 88)

    let u5_t3 = sched_t3(u1_raw, u2_raw, wbuf, 152)

    let u5_t2a = @simd.i64x2_shr_u(u5_t0, 1)

    let u5_x0a = @simd.i64x2_add(x5, u5_t3)

    let u5_t3b = @simd.i64x2_shr_u(u5_t0, 7)

    let u5_t1a = @simd.i64x2_shl(u5_t0, 56)

    let u5_t0b = @simd.v128_xor(u5_t3b, u5_t2a)

    let u5_t2b = @simd.i64x2_shr_u(u5_t2a, 7)

    let u5_t0c = @simd.v128_xor(u5_t0b, u5_t1a)

    let u5_t1b = @simd.i64x2_shl(u5_t1a, 7)

    let u5_t0d = @simd.v128_xor(u5_t0c, u5_t2b)

    let u5_t0e = @simd.v128_xor(u5_t0d, u5_t1b)

    let u5_t3c = @simd.i64x2_shr_u(u4_raw, 6)

    let u5_t2c = @simd.i64x2_shl(u4_raw, 3)

    let u5_x0b = @simd.i64x2_add(u5_x0a, u5_t0e)

    let u5_t1c = @simd.i64x2_shr_u(u4_raw, 19)

    let u5_t3d = @simd.v128_xor(u5_t3c, u5_t2c)

    let u5_t2d = @simd.i64x2_shl(u5_t2c, 42)

    let u5_t3e = @simd.v128_xor(u5_t3d, u5_t1c)

    let u5_t1d = @simd.i64x2_shr_u(u5_t1c, 42)

    let u5_t3f = @simd.v128_xor(u5_t3e, u5_t2d)

    let u5_t3g = @simd.v128_xor(u5_t3f, u5_t1d)

    let u5_raw = @simd.i64x2_add(u5_x0b, u5_t3g)

    store_wg(wbuf, 208, u5_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms5, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms5, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u5_ms = @simd.i64x2_add(u5_raw, k_vecs.unsafe_get(13))

    let u6_t0 = sched_t0(x6, x7, wbuf, 104)

    let u6_t3 = sched_t3(u2_raw, u3_raw, wbuf, 168)

    let u6_t2a = @simd.i64x2_shr_u(u6_t0, 1)

    let u6_x0a = @simd.i64x2_add(x6, u6_t3)

    let u6_t3b = @simd.i64x2_shr_u(u6_t0, 7)

    let u6_t1a = @simd.i64x2_shl(u6_t0, 56)

    let u6_t0b = @simd.v128_xor(u6_t3b, u6_t2a)

    let u6_t2b = @simd.i64x2_shr_u(u6_t2a, 7)

    let u6_t0c = @simd.v128_xor(u6_t0b, u6_t1a)

    let u6_t1b = @simd.i64x2_shl(u6_t1a, 7)

    let u6_t0d = @simd.v128_xor(u6_t0c, u6_t2b)

    let u6_t0e = @simd.v128_xor(u6_t0d, u6_t1b)

    let u6_t3c = @simd.i64x2_shr_u(u5_raw, 6)

    let u6_t2c = @simd.i64x2_shl(u5_raw, 3)

    let u6_x0b = @simd.i64x2_add(u6_x0a, u6_t0e)

    let u6_t1c = @simd.i64x2_shr_u(u5_raw, 19)

    let u6_t3d = @simd.v128_xor(u6_t3c, u6_t2c)

    let u6_t2d = @simd.i64x2_shl(u6_t2c, 42)

    let u6_t3e = @simd.v128_xor(u6_t3d, u6_t1c)

    let u6_t1d = @simd.i64x2_shr_u(u6_t1c, 42)

    let u6_t3f = @simd.v128_xor(u6_t3e, u6_t2d)

    let u6_t3g = @simd.v128_xor(u6_t3f, u6_t1d)

    let u6_raw = @simd.i64x2_add(u6_x0b, u6_t3g)

    store_wg(wbuf, 224, u6_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms6, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms6, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u6_ms = @simd.i64x2_add(u6_raw, k_vecs.unsafe_get(14))

    let u7_t0 = sched_t0(x7, u0_raw, wbuf, 120)

    let u7_t3 = sched_t3(u3_raw, u4_raw, wbuf, 184)

    let u7_t2a = @simd.i64x2_shr_u(u7_t0, 1)

    let u7_x0a = @simd.i64x2_add(x7, u7_t3)

    let u7_t3b = @simd.i64x2_shr_u(u7_t0, 7)

    let u7_t1a = @simd.i64x2_shl(u7_t0, 56)

    let u7_t0b = @simd.v128_xor(u7_t3b, u7_t2a)

    let u7_t2b = @simd.i64x2_shr_u(u7_t2a, 7)

    let u7_t0c = @simd.v128_xor(u7_t0b, u7_t1a)

    let u7_t1b = @simd.i64x2_shl(u7_t1a, 7)

    let u7_t0d = @simd.v128_xor(u7_t0c, u7_t2b)

    let u7_t0e = @simd.v128_xor(u7_t0d, u7_t1b)

    let u7_t3c = @simd.i64x2_shr_u(u6_raw, 6)

    let u7_t2c = @simd.i64x2_shl(u6_raw, 3)

    let u7_x0b = @simd.i64x2_add(u7_x0a, u7_t0e)

    let u7_t1c = @simd.i64x2_shr_u(u6_raw, 19)

    let u7_t3d = @simd.v128_xor(u7_t3c, u7_t2c)

    let u7_t2d = @simd.i64x2_shl(u7_t2c, 42)

    let u7_t3e = @simd.v128_xor(u7_t3d, u7_t1c)

    let u7_t1d = @simd.i64x2_shr_u(u7_t1c, 42)

    let u7_t3f = @simd.v128_xor(u7_t3e, u7_t2d)

    let u7_t3g = @simd.v128_xor(u7_t3f, u7_t1d)

    let u7_raw = @simd.i64x2_add(u7_x0b, u7_t3g)

    store_wg(wbuf, 240, u7_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms7, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(ms7, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u7_ms = @simd.i64x2_add(u7_raw, k_vecs.unsafe_get(15))

    let u8_t0 = sched_t0(u0_raw, u1_raw, wbuf, 136)

    let u8_t3 = sched_t3(u4_raw, u5_raw, wbuf, 200)

    let u8_t2a = @simd.i64x2_shr_u(u8_t0, 1)

    let u8_x0a = @simd.i64x2_add(u0_raw, u8_t3)

    let u8_t3b = @simd.i64x2_shr_u(u8_t0, 7)

    let u8_t1a = @simd.i64x2_shl(u8_t0, 56)

    let u8_t0b = @simd.v128_xor(u8_t3b, u8_t2a)

    let u8_t2b = @simd.i64x2_shr_u(u8_t2a, 7)

    let u8_t0c = @simd.v128_xor(u8_t0b, u8_t1a)

    let u8_t1b = @simd.i64x2_shl(u8_t1a, 7)

    let u8_t0d = @simd.v128_xor(u8_t0c, u8_t2b)

    let u8_t0e = @simd.v128_xor(u8_t0d, u8_t1b)

    let u8_t3c = @simd.i64x2_shr_u(u7_raw, 6)

    let u8_t2c = @simd.i64x2_shl(u7_raw, 3)

    let u8_x0b = @simd.i64x2_add(u8_x0a, u8_t0e)

    let u8_t1c = @simd.i64x2_shr_u(u7_raw, 19)

    let u8_t3d = @simd.v128_xor(u8_t3c, u8_t2c)

    let u8_t2d = @simd.i64x2_shl(u8_t2c, 42)

    let u8_t3e = @simd.v128_xor(u8_t3d, u8_t1c)

    let u8_t1d = @simd.i64x2_shr_u(u8_t1c, 42)

    let u8_t3f = @simd.v128_xor(u8_t3e, u8_t2d)

    let u8_t3g = @simd.v128_xor(u8_t3f, u8_t1d)

    let u8_raw = @simd.i64x2_add(u8_x0b, u8_t3g)

    store_wg(wbuf, 256, u8_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u0_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u0_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u8_ms = @simd.i64x2_add(u8_raw, k_vecs.unsafe_get(16))

    let u9_t0 = sched_t0(u1_raw, u2_raw, wbuf, 152)

    let u9_t3 = sched_t3(u5_raw, u6_raw, wbuf, 216)

    let u9_t2a = @simd.i64x2_shr_u(u9_t0, 1)

    let u9_x0a = @simd.i64x2_add(u1_raw, u9_t3)

    let u9_t3b = @simd.i64x2_shr_u(u9_t0, 7)

    let u9_t1a = @simd.i64x2_shl(u9_t0, 56)

    let u9_t0b = @simd.v128_xor(u9_t3b, u9_t2a)

    let u9_t2b = @simd.i64x2_shr_u(u9_t2a, 7)

    let u9_t0c = @simd.v128_xor(u9_t0b, u9_t1a)

    let u9_t1b = @simd.i64x2_shl(u9_t1a, 7)

    let u9_t0d = @simd.v128_xor(u9_t0c, u9_t2b)

    let u9_t0e = @simd.v128_xor(u9_t0d, u9_t1b)

    let u9_t3c = @simd.i64x2_shr_u(u8_raw, 6)

    let u9_t2c = @simd.i64x2_shl(u8_raw, 3)

    let u9_x0b = @simd.i64x2_add(u9_x0a, u9_t0e)

    let u9_t1c = @simd.i64x2_shr_u(u8_raw, 19)

    let u9_t3d = @simd.v128_xor(u9_t3c, u9_t2c)

    let u9_t2d = @simd.i64x2_shl(u9_t2c, 42)

    let u9_t3e = @simd.v128_xor(u9_t3d, u9_t1c)

    let u9_t1d = @simd.i64x2_shr_u(u9_t1c, 42)

    let u9_t3f = @simd.v128_xor(u9_t3e, u9_t2d)

    let u9_t3g = @simd.v128_xor(u9_t3f, u9_t1d)

    let u9_raw = @simd.i64x2_add(u9_x0b, u9_t3g)

    store_wg(wbuf, 272, u9_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u1_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u1_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u9_ms = @simd.i64x2_add(u9_raw, k_vecs.unsafe_get(17))

    let u10_t0 = sched_t0(u2_raw, u3_raw, wbuf, 168)

    let u10_t3 = sched_t3(u6_raw, u7_raw, wbuf, 232)

    let u10_t2a = @simd.i64x2_shr_u(u10_t0, 1)

    let u10_x0a = @simd.i64x2_add(u2_raw, u10_t3)

    let u10_t3b = @simd.i64x2_shr_u(u10_t0, 7)

    let u10_t1a = @simd.i64x2_shl(u10_t0, 56)

    let u10_t0b = @simd.v128_xor(u10_t3b, u10_t2a)

    let u10_t2b = @simd.i64x2_shr_u(u10_t2a, 7)

    let u10_t0c = @simd.v128_xor(u10_t0b, u10_t1a)

    let u10_t1b = @simd.i64x2_shl(u10_t1a, 7)

    let u10_t0d = @simd.v128_xor(u10_t0c, u10_t2b)

    let u10_t0e = @simd.v128_xor(u10_t0d, u10_t1b)

    let u10_t3c = @simd.i64x2_shr_u(u9_raw, 6)

    let u10_t2c = @simd.i64x2_shl(u9_raw, 3)

    let u10_x0b = @simd.i64x2_add(u10_x0a, u10_t0e)

    let u10_t1c = @simd.i64x2_shr_u(u9_raw, 19)

    let u10_t3d = @simd.v128_xor(u10_t3c, u10_t2c)

    let u10_t2d = @simd.i64x2_shl(u10_t2c, 42)

    let u10_t3e = @simd.v128_xor(u10_t3d, u10_t1c)

    let u10_t1d = @simd.i64x2_shr_u(u10_t1c, 42)

    let u10_t3f = @simd.v128_xor(u10_t3e, u10_t2d)

    let u10_t3g = @simd.v128_xor(u10_t3f, u10_t1d)

    let u10_raw = @simd.i64x2_add(u10_x0b, u10_t3g)

    store_wg(wbuf, 288, u10_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u2_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u2_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u10_ms = @simd.i64x2_add(u10_raw, k_vecs.unsafe_get(18))

    let u11_t0 = sched_t0(u3_raw, u4_raw, wbuf, 184)

    let u11_t3 = sched_t3(u7_raw, u8_raw, wbuf, 248)

    let u11_t2a = @simd.i64x2_shr_u(u11_t0, 1)

    let u11_x0a = @simd.i64x2_add(u3_raw, u11_t3)

    let u11_t3b = @simd.i64x2_shr_u(u11_t0, 7)

    let u11_t1a = @simd.i64x2_shl(u11_t0, 56)

    let u11_t0b = @simd.v128_xor(u11_t3b, u11_t2a)

    let u11_t2b = @simd.i64x2_shr_u(u11_t2a, 7)

    let u11_t0c = @simd.v128_xor(u11_t0b, u11_t1a)

    let u11_t1b = @simd.i64x2_shl(u11_t1a, 7)

    let u11_t0d = @simd.v128_xor(u11_t0c, u11_t2b)

    let u11_t0e = @simd.v128_xor(u11_t0d, u11_t1b)

    let u11_t3c = @simd.i64x2_shr_u(u10_raw, 6)

    let u11_t2c = @simd.i64x2_shl(u10_raw, 3)

    let u11_x0b = @simd.i64x2_add(u11_x0a, u11_t0e)

    let u11_t1c = @simd.i64x2_shr_u(u10_raw, 19)

    let u11_t3d = @simd.v128_xor(u11_t3c, u11_t2c)

    let u11_t2d = @simd.i64x2_shl(u11_t2c, 42)

    let u11_t3e = @simd.v128_xor(u11_t3d, u11_t1c)

    let u11_t1d = @simd.i64x2_shr_u(u11_t1c, 42)

    let u11_t3f = @simd.v128_xor(u11_t3e, u11_t2d)

    let u11_t3g = @simd.v128_xor(u11_t3f, u11_t1d)

    let u11_raw = @simd.i64x2_add(u11_x0b, u11_t3g)

    store_wg(wbuf, 304, u11_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u3_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u3_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u11_ms = @simd.i64x2_add(u11_raw, k_vecs.unsafe_get(19))

    let u12_t0 = sched_t0(u4_raw, u5_raw, wbuf, 200)

    let u12_t3 = sched_t3(u8_raw, u9_raw, wbuf, 264)

    let u12_t2a = @simd.i64x2_shr_u(u12_t0, 1)

    let u12_x0a = @simd.i64x2_add(u4_raw, u12_t3)

    let u12_t3b = @simd.i64x2_shr_u(u12_t0, 7)

    let u12_t1a = @simd.i64x2_shl(u12_t0, 56)

    let u12_t0b = @simd.v128_xor(u12_t3b, u12_t2a)

    let u12_t2b = @simd.i64x2_shr_u(u12_t2a, 7)

    let u12_t0c = @simd.v128_xor(u12_t0b, u12_t1a)

    let u12_t1b = @simd.i64x2_shl(u12_t1a, 7)

    let u12_t0d = @simd.v128_xor(u12_t0c, u12_t2b)

    let u12_t0e = @simd.v128_xor(u12_t0d, u12_t1b)

    let u12_t3c = @simd.i64x2_shr_u(u11_raw, 6)

    let u12_t2c = @simd.i64x2_shl(u11_raw, 3)

    let u12_x0b = @simd.i64x2_add(u12_x0a, u12_t0e)

    let u12_t1c = @simd.i64x2_shr_u(u11_raw, 19)

    let u12_t3d = @simd.v128_xor(u12_t3c, u12_t2c)

    let u12_t2d = @simd.i64x2_shl(u12_t2c, 42)

    let u12_t3e = @simd.v128_xor(u12_t3d, u12_t1c)

    let u12_t1d = @simd.i64x2_shr_u(u12_t1c, 42)

    let u12_t3f = @simd.v128_xor(u12_t3e, u12_t2d)

    let u12_t3g = @simd.v128_xor(u12_t3f, u12_t1d)

    let u12_raw = @simd.i64x2_add(u12_x0b, u12_t3g)

    store_wg(wbuf, 320, u12_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u4_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u4_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u12_ms = @simd.i64x2_add(u12_raw, k_vecs.unsafe_get(20))

    let u13_t0 = sched_t0(u5_raw, u6_raw, wbuf, 216)

    let u13_t3 = sched_t3(u9_raw, u10_raw, wbuf, 280)

    let u13_t2a = @simd.i64x2_shr_u(u13_t0, 1)

    let u13_x0a = @simd.i64x2_add(u5_raw, u13_t3)

    let u13_t3b = @simd.i64x2_shr_u(u13_t0, 7)

    let u13_t1a = @simd.i64x2_shl(u13_t0, 56)

    let u13_t0b = @simd.v128_xor(u13_t3b, u13_t2a)

    let u13_t2b = @simd.i64x2_shr_u(u13_t2a, 7)

    let u13_t0c = @simd.v128_xor(u13_t0b, u13_t1a)

    let u13_t1b = @simd.i64x2_shl(u13_t1a, 7)

    let u13_t0d = @simd.v128_xor(u13_t0c, u13_t2b)

    let u13_t0e = @simd.v128_xor(u13_t0d, u13_t1b)

    let u13_t3c = @simd.i64x2_shr_u(u12_raw, 6)

    let u13_t2c = @simd.i64x2_shl(u12_raw, 3)

    let u13_x0b = @simd.i64x2_add(u13_x0a, u13_t0e)

    let u13_t1c = @simd.i64x2_shr_u(u12_raw, 19)

    let u13_t3d = @simd.v128_xor(u13_t3c, u13_t2c)

    let u13_t2d = @simd.i64x2_shl(u13_t2c, 42)

    let u13_t3e = @simd.v128_xor(u13_t3d, u13_t1c)

    let u13_t1d = @simd.i64x2_shr_u(u13_t1c, 42)

    let u13_t3f = @simd.v128_xor(u13_t3e, u13_t2d)

    let u13_t3g = @simd.v128_xor(u13_t3f, u13_t1d)

    let u13_raw = @simd.i64x2_add(u13_x0b, u13_t3g)

    store_wg(wbuf, 336, u13_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u5_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u5_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u13_ms = @simd.i64x2_add(u13_raw, k_vecs.unsafe_get(21))

    let u14_t0 = sched_t0(u6_raw, u7_raw, wbuf, 232)

    let u14_t3 = sched_t3(u10_raw, u11_raw, wbuf, 296)

    let u14_t2a = @simd.i64x2_shr_u(u14_t0, 1)

    let u14_x0a = @simd.i64x2_add(u6_raw, u14_t3)

    let u14_t3b = @simd.i64x2_shr_u(u14_t0, 7)

    let u14_t1a = @simd.i64x2_shl(u14_t0, 56)

    let u14_t0b = @simd.v128_xor(u14_t3b, u14_t2a)

    let u14_t2b = @simd.i64x2_shr_u(u14_t2a, 7)

    let u14_t0c = @simd.v128_xor(u14_t0b, u14_t1a)

    let u14_t1b = @simd.i64x2_shl(u14_t1a, 7)

    let u14_t0d = @simd.v128_xor(u14_t0c, u14_t2b)

    let u14_t0e = @simd.v128_xor(u14_t0d, u14_t1b)

    let u14_t3c = @simd.i64x2_shr_u(u13_raw, 6)

    let u14_t2c = @simd.i64x2_shl(u13_raw, 3)

    let u14_x0b = @simd.i64x2_add(u14_x0a, u14_t0e)

    let u14_t1c = @simd.i64x2_shr_u(u13_raw, 19)

    let u14_t3d = @simd.v128_xor(u14_t3c, u14_t2c)

    let u14_t2d = @simd.i64x2_shl(u14_t2c, 42)

    let u14_t3e = @simd.v128_xor(u14_t3d, u14_t1c)

    let u14_t1d = @simd.i64x2_shr_u(u14_t1c, 42)

    let u14_t3f = @simd.v128_xor(u14_t3e, u14_t2d)

    let u14_t3g = @simd.v128_xor(u14_t3f, u14_t1d)

    let u14_raw = @simd.i64x2_add(u14_x0b, u14_t3g)

    store_wg(wbuf, 352, u14_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u6_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u6_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u14_ms = @simd.i64x2_add(u14_raw, k_vecs.unsafe_get(22))

    let u15_t0 = sched_t0(u7_raw, u8_raw, wbuf, 248)

    let u15_t3 = sched_t3(u11_raw, u12_raw, wbuf, 312)

    let u15_t2a = @simd.i64x2_shr_u(u15_t0, 1)

    let u15_x0a = @simd.i64x2_add(u7_raw, u15_t3)

    let u15_t3b = @simd.i64x2_shr_u(u15_t0, 7)

    let u15_t1a = @simd.i64x2_shl(u15_t0, 56)

    let u15_t0b = @simd.v128_xor(u15_t3b, u15_t2a)

    let u15_t2b = @simd.i64x2_shr_u(u15_t2a, 7)

    let u15_t0c = @simd.v128_xor(u15_t0b, u15_t1a)

    let u15_t1b = @simd.i64x2_shl(u15_t1a, 7)

    let u15_t0d = @simd.v128_xor(u15_t0c, u15_t2b)

    let u15_t0e = @simd.v128_xor(u15_t0d, u15_t1b)

    let u15_t3c = @simd.i64x2_shr_u(u14_raw, 6)

    let u15_t2c = @simd.i64x2_shl(u14_raw, 3)

    let u15_x0b = @simd.i64x2_add(u15_x0a, u15_t0e)

    let u15_t1c = @simd.i64x2_shr_u(u14_raw, 19)

    let u15_t3d = @simd.v128_xor(u15_t3c, u15_t2c)

    let u15_t2d = @simd.i64x2_shl(u15_t2c, 42)

    let u15_t3e = @simd.v128_xor(u15_t3d, u15_t1c)

    let u15_t1d = @simd.i64x2_shr_u(u15_t1c, 42)

    let u15_t3f = @simd.v128_xor(u15_t3e, u15_t2d)

    let u15_t3g = @simd.v128_xor(u15_t3f, u15_t1d)

    let u15_raw = @simd.i64x2_add(u15_x0b, u15_t3g)

    store_wg(wbuf, 368, u15_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u7_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u7_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u15_ms = @simd.i64x2_add(u15_raw, k_vecs.unsafe_get(23))

    let u16_t0 = sched_t0(u8_raw, u9_raw, wbuf, 264)

    let u16_t3 = sched_t3(u12_raw, u13_raw, wbuf, 328)

    let u16_t2a = @simd.i64x2_shr_u(u16_t0, 1)

    let u16_x0a = @simd.i64x2_add(u8_raw, u16_t3)

    let u16_t3b = @simd.i64x2_shr_u(u16_t0, 7)

    let u16_t1a = @simd.i64x2_shl(u16_t0, 56)

    let u16_t0b = @simd.v128_xor(u16_t3b, u16_t2a)

    let u16_t2b = @simd.i64x2_shr_u(u16_t2a, 7)

    let u16_t0c = @simd.v128_xor(u16_t0b, u16_t1a)

    let u16_t1b = @simd.i64x2_shl(u16_t1a, 7)

    let u16_t0d = @simd.v128_xor(u16_t0c, u16_t2b)

    let u16_t0e = @simd.v128_xor(u16_t0d, u16_t1b)

    let u16_t3c = @simd.i64x2_shr_u(u15_raw, 6)

    let u16_t2c = @simd.i64x2_shl(u15_raw, 3)

    let u16_x0b = @simd.i64x2_add(u16_x0a, u16_t0e)

    let u16_t1c = @simd.i64x2_shr_u(u15_raw, 19)

    let u16_t3d = @simd.v128_xor(u16_t3c, u16_t2c)

    let u16_t2d = @simd.i64x2_shl(u16_t2c, 42)

    let u16_t3e = @simd.v128_xor(u16_t3d, u16_t1c)

    let u16_t1d = @simd.i64x2_shr_u(u16_t1c, 42)

    let u16_t3f = @simd.v128_xor(u16_t3e, u16_t2d)

    let u16_t3g = @simd.v128_xor(u16_t3f, u16_t1d)

    let u16_raw = @simd.i64x2_add(u16_x0b, u16_t3g)

    store_wg(wbuf, 384, u16_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u8_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u8_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u16_ms = @simd.i64x2_add(u16_raw, k_vecs.unsafe_get(24))

    let u17_t0 = sched_t0(u9_raw, u10_raw, wbuf, 280)

    let u17_t3 = sched_t3(u13_raw, u14_raw, wbuf, 344)

    let u17_t2a = @simd.i64x2_shr_u(u17_t0, 1)

    let u17_x0a = @simd.i64x2_add(u9_raw, u17_t3)

    let u17_t3b = @simd.i64x2_shr_u(u17_t0, 7)

    let u17_t1a = @simd.i64x2_shl(u17_t0, 56)

    let u17_t0b = @simd.v128_xor(u17_t3b, u17_t2a)

    let u17_t2b = @simd.i64x2_shr_u(u17_t2a, 7)

    let u17_t0c = @simd.v128_xor(u17_t0b, u17_t1a)

    let u17_t1b = @simd.i64x2_shl(u17_t1a, 7)

    let u17_t0d = @simd.v128_xor(u17_t0c, u17_t2b)

    let u17_t0e = @simd.v128_xor(u17_t0d, u17_t1b)

    let u17_t3c = @simd.i64x2_shr_u(u16_raw, 6)

    let u17_t2c = @simd.i64x2_shl(u16_raw, 3)

    let u17_x0b = @simd.i64x2_add(u17_x0a, u17_t0e)

    let u17_t1c = @simd.i64x2_shr_u(u16_raw, 19)

    let u17_t3d = @simd.v128_xor(u17_t3c, u17_t2c)

    let u17_t2d = @simd.i64x2_shl(u17_t2c, 42)

    let u17_t3e = @simd.v128_xor(u17_t3d, u17_t1c)

    let u17_t1d = @simd.i64x2_shr_u(u17_t1c, 42)

    let u17_t3f = @simd.v128_xor(u17_t3e, u17_t2d)

    let u17_t3g = @simd.v128_xor(u17_t3f, u17_t1d)

    let u17_raw = @simd.i64x2_add(u17_x0b, u17_t3g)

    store_wg(wbuf, 400, u17_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u9_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u9_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u17_ms = @simd.i64x2_add(u17_raw, k_vecs.unsafe_get(25))

    let u18_t0 = sched_t0(u10_raw, u11_raw, wbuf, 296)

    let u18_t3 = sched_t3(u14_raw, u15_raw, wbuf, 360)

    let u18_t2a = @simd.i64x2_shr_u(u18_t0, 1)

    let u18_x0a = @simd.i64x2_add(u10_raw, u18_t3)

    let u18_t3b = @simd.i64x2_shr_u(u18_t0, 7)

    let u18_t1a = @simd.i64x2_shl(u18_t0, 56)

    let u18_t0b = @simd.v128_xor(u18_t3b, u18_t2a)

    let u18_t2b = @simd.i64x2_shr_u(u18_t2a, 7)

    let u18_t0c = @simd.v128_xor(u18_t0b, u18_t1a)

    let u18_t1b = @simd.i64x2_shl(u18_t1a, 7)

    let u18_t0d = @simd.v128_xor(u18_t0c, u18_t2b)

    let u18_t0e = @simd.v128_xor(u18_t0d, u18_t1b)

    let u18_t3c = @simd.i64x2_shr_u(u17_raw, 6)

    let u18_t2c = @simd.i64x2_shl(u17_raw, 3)

    let u18_x0b = @simd.i64x2_add(u18_x0a, u18_t0e)

    let u18_t1c = @simd.i64x2_shr_u(u17_raw, 19)

    let u18_t3d = @simd.v128_xor(u18_t3c, u18_t2c)

    let u18_t2d = @simd.i64x2_shl(u18_t2c, 42)

    let u18_t3e = @simd.v128_xor(u18_t3d, u18_t1c)

    let u18_t1d = @simd.i64x2_shr_u(u18_t1c, 42)

    let u18_t3f = @simd.v128_xor(u18_t3e, u18_t2d)

    let u18_t3g = @simd.v128_xor(u18_t3f, u18_t1d)

    let u18_raw = @simd.i64x2_add(u18_x0b, u18_t3g)

    store_wg(wbuf, 416, u18_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u10_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u10_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u18_ms = @simd.i64x2_add(u18_raw, k_vecs.unsafe_get(26))

    let u19_t0 = sched_t0(u11_raw, u12_raw, wbuf, 312)

    let u19_t3 = sched_t3(u15_raw, u16_raw, wbuf, 376)

    let u19_t2a = @simd.i64x2_shr_u(u19_t0, 1)

    let u19_x0a = @simd.i64x2_add(u11_raw, u19_t3)

    let u19_t3b = @simd.i64x2_shr_u(u19_t0, 7)

    let u19_t1a = @simd.i64x2_shl(u19_t0, 56)

    let u19_t0b = @simd.v128_xor(u19_t3b, u19_t2a)

    let u19_t2b = @simd.i64x2_shr_u(u19_t2a, 7)

    let u19_t0c = @simd.v128_xor(u19_t0b, u19_t1a)

    let u19_t1b = @simd.i64x2_shl(u19_t1a, 7)

    let u19_t0d = @simd.v128_xor(u19_t0c, u19_t2b)

    let u19_t0e = @simd.v128_xor(u19_t0d, u19_t1b)

    let u19_t3c = @simd.i64x2_shr_u(u18_raw, 6)

    let u19_t2c = @simd.i64x2_shl(u18_raw, 3)

    let u19_x0b = @simd.i64x2_add(u19_x0a, u19_t0e)

    let u19_t1c = @simd.i64x2_shr_u(u18_raw, 19)

    let u19_t3d = @simd.v128_xor(u19_t3c, u19_t2c)

    let u19_t2d = @simd.i64x2_shl(u19_t2c, 42)

    let u19_t3e = @simd.v128_xor(u19_t3d, u19_t1c)

    let u19_t1d = @simd.i64x2_shr_u(u19_t1c, 42)

    let u19_t3f = @simd.v128_xor(u19_t3e, u19_t2d)

    let u19_t3g = @simd.v128_xor(u19_t3f, u19_t1d)

    let u19_raw = @simd.i64x2_add(u19_x0b, u19_t3g)

    store_wg(wbuf, 432, u19_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u11_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u11_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u19_ms = @simd.i64x2_add(u19_raw, k_vecs.unsafe_get(27))

    let u20_t0 = sched_t0(u12_raw, u13_raw, wbuf, 328)

    let u20_t3 = sched_t3(u16_raw, u17_raw, wbuf, 392)

    let u20_t2a = @simd.i64x2_shr_u(u20_t0, 1)

    let u20_x0a = @simd.i64x2_add(u12_raw, u20_t3)

    let u20_t3b = @simd.i64x2_shr_u(u20_t0, 7)

    let u20_t1a = @simd.i64x2_shl(u20_t0, 56)

    let u20_t0b = @simd.v128_xor(u20_t3b, u20_t2a)

    let u20_t2b = @simd.i64x2_shr_u(u20_t2a, 7)

    let u20_t0c = @simd.v128_xor(u20_t0b, u20_t1a)

    let u20_t1b = @simd.i64x2_shl(u20_t1a, 7)

    let u20_t0d = @simd.v128_xor(u20_t0c, u20_t2b)

    let u20_t0e = @simd.v128_xor(u20_t0d, u20_t1b)

    let u20_t3c = @simd.i64x2_shr_u(u19_raw, 6)

    let u20_t2c = @simd.i64x2_shl(u19_raw, 3)

    let u20_x0b = @simd.i64x2_add(u20_x0a, u20_t0e)

    let u20_t1c = @simd.i64x2_shr_u(u19_raw, 19)

    let u20_t3d = @simd.v128_xor(u20_t3c, u20_t2c)

    let u20_t2d = @simd.i64x2_shl(u20_t2c, 42)

    let u20_t3e = @simd.v128_xor(u20_t3d, u20_t1c)

    let u20_t1d = @simd.i64x2_shr_u(u20_t1c, 42)

    let u20_t3f = @simd.v128_xor(u20_t3e, u20_t2d)

    let u20_t3g = @simd.v128_xor(u20_t3f, u20_t1d)

    let u20_raw = @simd.i64x2_add(u20_x0b, u20_t3g)

    store_wg(wbuf, 448, u20_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u12_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u12_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u20_ms = @simd.i64x2_add(u20_raw, k_vecs.unsafe_get(28))

    let u21_t0 = sched_t0(u13_raw, u14_raw, wbuf, 344)

    let u21_t3 = sched_t3(u17_raw, u18_raw, wbuf, 408)

    let u21_t2a = @simd.i64x2_shr_u(u21_t0, 1)

    let u21_x0a = @simd.i64x2_add(u13_raw, u21_t3)

    let u21_t3b = @simd.i64x2_shr_u(u21_t0, 7)

    let u21_t1a = @simd.i64x2_shl(u21_t0, 56)

    let u21_t0b = @simd.v128_xor(u21_t3b, u21_t2a)

    let u21_t2b = @simd.i64x2_shr_u(u21_t2a, 7)

    let u21_t0c = @simd.v128_xor(u21_t0b, u21_t1a)

    let u21_t1b = @simd.i64x2_shl(u21_t1a, 7)

    let u21_t0d = @simd.v128_xor(u21_t0c, u21_t2b)

    let u21_t0e = @simd.v128_xor(u21_t0d, u21_t1b)

    let u21_t3c = @simd.i64x2_shr_u(u20_raw, 6)

    let u21_t2c = @simd.i64x2_shl(u20_raw, 3)

    let u21_x0b = @simd.i64x2_add(u21_x0a, u21_t0e)

    let u21_t1c = @simd.i64x2_shr_u(u20_raw, 19)

    let u21_t3d = @simd.v128_xor(u21_t3c, u21_t2c)

    let u21_t2d = @simd.i64x2_shl(u21_t2c, 42)

    let u21_t3e = @simd.v128_xor(u21_t3d, u21_t1c)

    let u21_t1d = @simd.i64x2_shr_u(u21_t1c, 42)

    let u21_t3f = @simd.v128_xor(u21_t3e, u21_t2d)

    let u21_t3g = @simd.v128_xor(u21_t3f, u21_t1d)

    let u21_raw = @simd.i64x2_add(u21_x0b, u21_t3g)

    store_wg(wbuf, 464, u21_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u13_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u13_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u21_ms = @simd.i64x2_add(u21_raw, k_vecs.unsafe_get(29))

    let u22_t0 = sched_t0(u14_raw, u15_raw, wbuf, 360)

    let u22_t3 = sched_t3(u18_raw, u19_raw, wbuf, 424)

    let u22_t2a = @simd.i64x2_shr_u(u22_t0, 1)

    let u22_x0a = @simd.i64x2_add(u14_raw, u22_t3)

    let u22_t3b = @simd.i64x2_shr_u(u22_t0, 7)

    let u22_t1a = @simd.i64x2_shl(u22_t0, 56)

    let u22_t0b = @simd.v128_xor(u22_t3b, u22_t2a)

    let u22_t2b = @simd.i64x2_shr_u(u22_t2a, 7)

    let u22_t0c = @simd.v128_xor(u22_t0b, u22_t1a)

    let u22_t1b = @simd.i64x2_shl(u22_t1a, 7)

    let u22_t0d = @simd.v128_xor(u22_t0c, u22_t2b)

    let u22_t0e = @simd.v128_xor(u22_t0d, u22_t1b)

    let u22_t3c = @simd.i64x2_shr_u(u21_raw, 6)

    let u22_t2c = @simd.i64x2_shl(u21_raw, 3)

    let u22_x0b = @simd.i64x2_add(u22_x0a, u22_t0e)

    let u22_t1c = @simd.i64x2_shr_u(u21_raw, 19)

    let u22_t3d = @simd.v128_xor(u22_t3c, u22_t2c)

    let u22_t2d = @simd.i64x2_shl(u22_t2c, 42)

    let u22_t3e = @simd.v128_xor(u22_t3d, u22_t1c)

    let u22_t1d = @simd.i64x2_shr_u(u22_t1c, 42)

    let u22_t3f = @simd.v128_xor(u22_t3e, u22_t2d)

    let u22_t3g = @simd.v128_xor(u22_t3f, u22_t1d)

    let u22_raw = @simd.i64x2_add(u22_x0b, u22_t3g)

    store_wg(wbuf, 480, u22_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u14_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u14_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u22_ms = @simd.i64x2_add(u22_raw, k_vecs.unsafe_get(30))

    let u23_t0 = sched_t0(u15_raw, u16_raw, wbuf, 376)

    let u23_t3 = sched_t3(u19_raw, u20_raw, wbuf, 440)

    let u23_t2a = @simd.i64x2_shr_u(u23_t0, 1)

    let u23_x0a = @simd.i64x2_add(u15_raw, u23_t3)

    let u23_t3b = @simd.i64x2_shr_u(u23_t0, 7)

    let u23_t1a = @simd.i64x2_shl(u23_t0, 56)

    let u23_t0b = @simd.v128_xor(u23_t3b, u23_t2a)

    let u23_t2b = @simd.i64x2_shr_u(u23_t2a, 7)

    let u23_t0c = @simd.v128_xor(u23_t0b, u23_t1a)

    let u23_t1b = @simd.i64x2_shl(u23_t1a, 7)

    let u23_t0d = @simd.v128_xor(u23_t0c, u23_t2b)

    let u23_t0e = @simd.v128_xor(u23_t0d, u23_t1b)

    let u23_t3c = @simd.i64x2_shr_u(u22_raw, 6)

    let u23_t2c = @simd.i64x2_shl(u22_raw, 3)

    let u23_x0b = @simd.i64x2_add(u23_x0a, u23_t0e)

    let u23_t1c = @simd.i64x2_shr_u(u22_raw, 19)

    let u23_t3d = @simd.v128_xor(u23_t3c, u23_t2c)

    let u23_t2d = @simd.i64x2_shl(u23_t2c, 42)

    let u23_t3e = @simd.v128_xor(u23_t3d, u23_t1c)

    let u23_t1d = @simd.i64x2_shr_u(u23_t1c, 42)

    let u23_t3f = @simd.v128_xor(u23_t3e, u23_t2d)

    let u23_t3g = @simd.v128_xor(u23_t3f, u23_t1d)

    let u23_raw = @simd.i64x2_add(u23_x0b, u23_t3g)

    store_wg(wbuf, 496, u23_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u15_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u15_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u23_ms = @simd.i64x2_add(u23_raw, k_vecs.unsafe_get(31))

    let u24_t0 = sched_t0(u16_raw, u17_raw, wbuf, 392)

    let u24_t3 = sched_t3(u20_raw, u21_raw, wbuf, 456)

    let u24_t2a = @simd.i64x2_shr_u(u24_t0, 1)

    let u24_x0a = @simd.i64x2_add(u16_raw, u24_t3)

    let u24_t3b = @simd.i64x2_shr_u(u24_t0, 7)

    let u24_t1a = @simd.i64x2_shl(u24_t0, 56)

    let u24_t0b = @simd.v128_xor(u24_t3b, u24_t2a)

    let u24_t2b = @simd.i64x2_shr_u(u24_t2a, 7)

    let u24_t0c = @simd.v128_xor(u24_t0b, u24_t1a)

    let u24_t1b = @simd.i64x2_shl(u24_t1a, 7)

    let u24_t0d = @simd.v128_xor(u24_t0c, u24_t2b)

    let u24_t0e = @simd.v128_xor(u24_t0d, u24_t1b)

    let u24_t3c = @simd.i64x2_shr_u(u23_raw, 6)

    let u24_t2c = @simd.i64x2_shl(u23_raw, 3)

    let u24_x0b = @simd.i64x2_add(u24_x0a, u24_t0e)

    let u24_t1c = @simd.i64x2_shr_u(u23_raw, 19)

    let u24_t3d = @simd.v128_xor(u24_t3c, u24_t2c)

    let u24_t2d = @simd.i64x2_shl(u24_t2c, 42)

    let u24_t3e = @simd.v128_xor(u24_t3d, u24_t1c)

    let u24_t1d = @simd.i64x2_shr_u(u24_t1c, 42)

    let u24_t3f = @simd.v128_xor(u24_t3e, u24_t2d)

    let u24_t3g = @simd.v128_xor(u24_t3f, u24_t1d)

    let u24_raw = @simd.i64x2_add(u24_x0b, u24_t3g)

    store_wg(wbuf, 512, u24_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u16_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u16_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u24_ms = @simd.i64x2_add(u24_raw, k_vecs.unsafe_get(32))

    let u25_t0 = sched_t0(u17_raw, u18_raw, wbuf, 408)

    let u25_t3 = sched_t3(u21_raw, u22_raw, wbuf, 472)

    let u25_t2a = @simd.i64x2_shr_u(u25_t0, 1)

    let u25_x0a = @simd.i64x2_add(u17_raw, u25_t3)

    let u25_t3b = @simd.i64x2_shr_u(u25_t0, 7)

    let u25_t1a = @simd.i64x2_shl(u25_t0, 56)

    let u25_t0b = @simd.v128_xor(u25_t3b, u25_t2a)

    let u25_t2b = @simd.i64x2_shr_u(u25_t2a, 7)

    let u25_t0c = @simd.v128_xor(u25_t0b, u25_t1a)

    let u25_t1b = @simd.i64x2_shl(u25_t1a, 7)

    let u25_t0d = @simd.v128_xor(u25_t0c, u25_t2b)

    let u25_t0e = @simd.v128_xor(u25_t0d, u25_t1b)

    let u25_t3c = @simd.i64x2_shr_u(u24_raw, 6)

    let u25_t2c = @simd.i64x2_shl(u24_raw, 3)

    let u25_x0b = @simd.i64x2_add(u25_x0a, u25_t0e)

    let u25_t1c = @simd.i64x2_shr_u(u24_raw, 19)

    let u25_t3d = @simd.v128_xor(u25_t3c, u25_t2c)

    let u25_t2d = @simd.i64x2_shl(u25_t2c, 42)

    let u25_t3e = @simd.v128_xor(u25_t3d, u25_t1c)

    let u25_t1d = @simd.i64x2_shr_u(u25_t1c, 42)

    let u25_t3f = @simd.v128_xor(u25_t3e, u25_t2d)

    let u25_t3g = @simd.v128_xor(u25_t3f, u25_t1d)

    let u25_raw = @simd.i64x2_add(u25_x0b, u25_t3g)

    store_wg(wbuf, 528, u25_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u17_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u17_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u25_ms = @simd.i64x2_add(u25_raw, k_vecs.unsafe_get(33))

    let u26_t0 = sched_t0(u18_raw, u19_raw, wbuf, 424)

    let u26_t3 = sched_t3(u22_raw, u23_raw, wbuf, 488)

    let u26_t2a = @simd.i64x2_shr_u(u26_t0, 1)

    let u26_x0a = @simd.i64x2_add(u18_raw, u26_t3)

    let u26_t3b = @simd.i64x2_shr_u(u26_t0, 7)

    let u26_t1a = @simd.i64x2_shl(u26_t0, 56)

    let u26_t0b = @simd.v128_xor(u26_t3b, u26_t2a)

    let u26_t2b = @simd.i64x2_shr_u(u26_t2a, 7)

    let u26_t0c = @simd.v128_xor(u26_t0b, u26_t1a)

    let u26_t1b = @simd.i64x2_shl(u26_t1a, 7)

    let u26_t0d = @simd.v128_xor(u26_t0c, u26_t2b)

    let u26_t0e = @simd.v128_xor(u26_t0d, u26_t1b)

    let u26_t3c = @simd.i64x2_shr_u(u25_raw, 6)

    let u26_t2c = @simd.i64x2_shl(u25_raw, 3)

    let u26_x0b = @simd.i64x2_add(u26_x0a, u26_t0e)

    let u26_t1c = @simd.i64x2_shr_u(u25_raw, 19)

    let u26_t3d = @simd.v128_xor(u26_t3c, u26_t2c)

    let u26_t2d = @simd.i64x2_shl(u26_t2c, 42)

    let u26_t3e = @simd.v128_xor(u26_t3d, u26_t1c)

    let u26_t1d = @simd.i64x2_shr_u(u26_t1c, 42)

    let u26_t3f = @simd.v128_xor(u26_t3e, u26_t2d)

    let u26_t3g = @simd.v128_xor(u26_t3f, u26_t1d)

    let u26_raw = @simd.i64x2_add(u26_x0b, u26_t3g)

    store_wg(wbuf, 544, u26_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u18_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u18_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u26_ms = @simd.i64x2_add(u26_raw, k_vecs.unsafe_get(34))

    let u27_t0 = sched_t0(u19_raw, u20_raw, wbuf, 440)

    let u27_t3 = sched_t3(u23_raw, u24_raw, wbuf, 504)

    let u27_t2a = @simd.i64x2_shr_u(u27_t0, 1)

    let u27_x0a = @simd.i64x2_add(u19_raw, u27_t3)

    let u27_t3b = @simd.i64x2_shr_u(u27_t0, 7)

    let u27_t1a = @simd.i64x2_shl(u27_t0, 56)

    let u27_t0b = @simd.v128_xor(u27_t3b, u27_t2a)

    let u27_t2b = @simd.i64x2_shr_u(u27_t2a, 7)

    let u27_t0c = @simd.v128_xor(u27_t0b, u27_t1a)

    let u27_t1b = @simd.i64x2_shl(u27_t1a, 7)

    let u27_t0d = @simd.v128_xor(u27_t0c, u27_t2b)

    let u27_t0e = @simd.v128_xor(u27_t0d, u27_t1b)

    let u27_t3c = @simd.i64x2_shr_u(u26_raw, 6)

    let u27_t2c = @simd.i64x2_shl(u26_raw, 3)

    let u27_x0b = @simd.i64x2_add(u27_x0a, u27_t0e)

    let u27_t1c = @simd.i64x2_shr_u(u26_raw, 19)

    let u27_t3d = @simd.v128_xor(u27_t3c, u27_t2c)

    let u27_t2d = @simd.i64x2_shl(u27_t2c, 42)

    let u27_t3e = @simd.v128_xor(u27_t3d, u27_t1c)

    let u27_t1d = @simd.i64x2_shr_u(u27_t1c, 42)

    let u27_t3f = @simd.v128_xor(u27_t3e, u27_t2d)

    let u27_t3g = @simd.v128_xor(u27_t3f, u27_t1d)

    let u27_raw = @simd.i64x2_add(u27_x0b, u27_t3g)

    store_wg(wbuf, 560, u27_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u19_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u19_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u27_ms = @simd.i64x2_add(u27_raw, k_vecs.unsafe_get(35))

    let u28_t0 = sched_t0(u20_raw, u21_raw, wbuf, 456)

    let u28_t3 = sched_t3(u24_raw, u25_raw, wbuf, 520)

    let u28_t2a = @simd.i64x2_shr_u(u28_t0, 1)

    let u28_x0a = @simd.i64x2_add(u20_raw, u28_t3)

    let u28_t3b = @simd.i64x2_shr_u(u28_t0, 7)

    let u28_t1a = @simd.i64x2_shl(u28_t0, 56)

    let u28_t0b = @simd.v128_xor(u28_t3b, u28_t2a)

    let u28_t2b = @simd.i64x2_shr_u(u28_t2a, 7)

    let u28_t0c = @simd.v128_xor(u28_t0b, u28_t1a)

    let u28_t1b = @simd.i64x2_shl(u28_t1a, 7)

    let u28_t0d = @simd.v128_xor(u28_t0c, u28_t2b)

    let u28_t0e = @simd.v128_xor(u28_t0d, u28_t1b)

    let u28_t3c = @simd.i64x2_shr_u(u27_raw, 6)

    let u28_t2c = @simd.i64x2_shl(u27_raw, 3)

    let u28_x0b = @simd.i64x2_add(u28_x0a, u28_t0e)

    let u28_t1c = @simd.i64x2_shr_u(u27_raw, 19)

    let u28_t3d = @simd.v128_xor(u28_t3c, u28_t2c)

    let u28_t2d = @simd.i64x2_shl(u28_t2c, 42)

    let u28_t3e = @simd.v128_xor(u28_t3d, u28_t1c)

    let u28_t1d = @simd.i64x2_shr_u(u28_t1c, 42)

    let u28_t3f = @simd.v128_xor(u28_t3e, u28_t2d)

    let u28_t3g = @simd.v128_xor(u28_t3f, u28_t1d)

    let u28_raw = @simd.i64x2_add(u28_x0b, u28_t3g)

    store_wg(wbuf, 576, u28_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u20_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u20_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u28_ms = @simd.i64x2_add(u28_raw, k_vecs.unsafe_get(36))

    let u29_t0 = sched_t0(u21_raw, u22_raw, wbuf, 472)

    let u29_t3 = sched_t3(u25_raw, u26_raw, wbuf, 536)

    let u29_t2a = @simd.i64x2_shr_u(u29_t0, 1)

    let u29_x0a = @simd.i64x2_add(u21_raw, u29_t3)

    let u29_t3b = @simd.i64x2_shr_u(u29_t0, 7)

    let u29_t1a = @simd.i64x2_shl(u29_t0, 56)

    let u29_t0b = @simd.v128_xor(u29_t3b, u29_t2a)

    let u29_t2b = @simd.i64x2_shr_u(u29_t2a, 7)

    let u29_t0c = @simd.v128_xor(u29_t0b, u29_t1a)

    let u29_t1b = @simd.i64x2_shl(u29_t1a, 7)

    let u29_t0d = @simd.v128_xor(u29_t0c, u29_t2b)

    let u29_t0e = @simd.v128_xor(u29_t0d, u29_t1b)

    let u29_t3c = @simd.i64x2_shr_u(u28_raw, 6)

    let u29_t2c = @simd.i64x2_shl(u28_raw, 3)

    let u29_x0b = @simd.i64x2_add(u29_x0a, u29_t0e)

    let u29_t1c = @simd.i64x2_shr_u(u28_raw, 19)

    let u29_t3d = @simd.v128_xor(u29_t3c, u29_t2c)

    let u29_t2d = @simd.i64x2_shl(u29_t2c, 42)

    let u29_t3e = @simd.v128_xor(u29_t3d, u29_t1c)

    let u29_t1d = @simd.i64x2_shr_u(u29_t1c, 42)

    let u29_t3f = @simd.v128_xor(u29_t3e, u29_t2d)

    let u29_t3g = @simd.v128_xor(u29_t3f, u29_t1d)

    let u29_raw = @simd.i64x2_add(u29_x0b, u29_t3g)

    store_wg(wbuf, 592, u29_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u21_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u21_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u29_ms = @simd.i64x2_add(u29_raw, k_vecs.unsafe_get(37))

    let u30_t0 = sched_t0(u22_raw, u23_raw, wbuf, 488)

    let u30_t3 = sched_t3(u26_raw, u27_raw, wbuf, 552)

    let u30_t2a = @simd.i64x2_shr_u(u30_t0, 1)

    let u30_x0a = @simd.i64x2_add(u22_raw, u30_t3)

    let u30_t3b = @simd.i64x2_shr_u(u30_t0, 7)

    let u30_t1a = @simd.i64x2_shl(u30_t0, 56)

    let u30_t0b = @simd.v128_xor(u30_t3b, u30_t2a)

    let u30_t2b = @simd.i64x2_shr_u(u30_t2a, 7)

    let u30_t0c = @simd.v128_xor(u30_t0b, u30_t1a)

    let u30_t1b = @simd.i64x2_shl(u30_t1a, 7)

    let u30_t0d = @simd.v128_xor(u30_t0c, u30_t2b)

    let u30_t0e = @simd.v128_xor(u30_t0d, u30_t1b)

    let u30_t3c = @simd.i64x2_shr_u(u29_raw, 6)

    let u30_t2c = @simd.i64x2_shl(u29_raw, 3)

    let u30_x0b = @simd.i64x2_add(u30_x0a, u30_t0e)

    let u30_t1c = @simd.i64x2_shr_u(u29_raw, 19)

    let u30_t3d = @simd.v128_xor(u30_t3c, u30_t2c)

    let u30_t2d = @simd.i64x2_shl(u30_t2c, 42)

    let u30_t3e = @simd.v128_xor(u30_t3d, u30_t1c)

    let u30_t1d = @simd.i64x2_shr_u(u30_t1c, 42)

    let u30_t3f = @simd.v128_xor(u30_t3e, u30_t2d)

    let u30_t3g = @simd.v128_xor(u30_t3f, u30_t1d)

    let u30_raw = @simd.i64x2_add(u30_x0b, u30_t3g)

    store_wg(wbuf, 608, u30_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u22_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u22_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u30_ms = @simd.i64x2_add(u30_raw, k_vecs.unsafe_get(38))

    let u31_t0 = sched_t0(u23_raw, u24_raw, wbuf, 504)

    let u31_t3 = sched_t3(u27_raw, u28_raw, wbuf, 568)

    let u31_t2a = @simd.i64x2_shr_u(u31_t0, 1)

    let u31_x0a = @simd.i64x2_add(u23_raw, u31_t3)

    let u31_t3b = @simd.i64x2_shr_u(u31_t0, 7)

    let u31_t1a = @simd.i64x2_shl(u31_t0, 56)

    let u31_t0b = @simd.v128_xor(u31_t3b, u31_t2a)

    let u31_t2b = @simd.i64x2_shr_u(u31_t2a, 7)

    let u31_t0c = @simd.v128_xor(u31_t0b, u31_t1a)

    let u31_t1b = @simd.i64x2_shl(u31_t1a, 7)

    let u31_t0d = @simd.v128_xor(u31_t0c, u31_t2b)

    let u31_t0e = @simd.v128_xor(u31_t0d, u31_t1b)

    let u31_t3c = @simd.i64x2_shr_u(u30_raw, 6)

    let u31_t2c = @simd.i64x2_shl(u30_raw, 3)

    let u31_x0b = @simd.i64x2_add(u31_x0a, u31_t0e)

    let u31_t1c = @simd.i64x2_shr_u(u30_raw, 19)

    let u31_t3d = @simd.v128_xor(u31_t3c, u31_t2c)

    let u31_t2d = @simd.i64x2_shl(u31_t2c, 42)

    let u31_t3e = @simd.v128_xor(u31_t3d, u31_t1c)

    let u31_t1d = @simd.i64x2_shr_u(u31_t1c, 42)

    let u31_t3f = @simd.v128_xor(u31_t3e, u31_t2d)

    let u31_t3g = @simd.v128_xor(u31_t3f, u31_t1d)

    let u31_raw = @simd.i64x2_add(u31_x0b, u31_t3g)

    store_wg(wbuf, 624, u31_raw)

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u23_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u23_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let u31_ms = @simd.i64x2_add(u31_raw, k_vecs.unsafe_get(39))

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u24_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u24_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u25_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u25_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u26_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u26_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u27_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u27_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u28_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u28_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u29_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u29_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u30_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u30_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u31_ms, 0)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i64x2_extract_lane(u31_ms, 1)

    let t2 = sum0(a) + maj(a, b, c)

    h = g

    g = f

    f = e

    e = d + t1

    d = c

    c = b

    b = a

    a = t1 + t2

    h0 += a

    h1 += b

    h2 += c

    h3 += d

    h4 += e

    h5 += f

    h6 += g

    h7 += h
  }

  state.unsafe_set(0, h0)

  state.unsafe_set(1, h1)

  state.unsafe_set(2, h2)

  state.unsafe_set(3, h3)

  state.unsafe_set(4, h4)

  state.unsafe_set(5, h5)

  state.unsafe_set(6, h6)

  state.unsafe_set(7, h7)
}
