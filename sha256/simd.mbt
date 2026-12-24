///|
/// Builds an `i32x4` vector from four `UInt32` lane values using inline hardware
/// splat and constant-lane replace operations (no heap or byte shuffle).
#cfg(any(target="native", target="wasm"))
#inline
fn vec4(a0 : UInt32, a1 : UInt32, a2 : UInt32, a3 : UInt32) -> V128 {
  let v = @simd.i32x4_splat(a0)
  let v = @simd.i32x4_replace_lane(v, a1, 1)
  let v = @simd.i32x4_replace_lane(v, a2, 2)
  @simd.i32x4_replace_lane(v, a3, 3)
}

///|
/// Reinterprets an immutable `Bytes` as `FixedArray[Byte]` (zero-copy pointer
/// view of the same `Byte` element type, used only for read-only vector loads).
#cfg(any(target="native", target="wasm"))
fn bytes_as_fixedarray(data : Bytes) -> FixedArray[Byte] = "%identity"

///|
/// Rotates four 32-bit lanes right by `n` bits (`1 <= n <= 31`) via logical
/// right shift, left shift, and bitwise OR (pure SSE2 on native, no shuffle).
#cfg(any(target="native", target="wasm"))
#inline
fn rotr32_v(v : V128, n : Int32) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(v, n), @simd.i32x4_shl(v, 32 - n))
}

///|
/// Vector small sigma 0 on four `UInt32` lanes (`rotr 7 ^ rotr 18 ^ shr 3`).
#cfg(any(target="native", target="wasm"))
#inline
fn sig0_v(v : V128) -> V128 {
  @simd.v128_xor(
    @simd.v128_xor(rotr32_v(v, 7), rotr32_v(v, 18)),
    @simd.i32x4_shr_u(v, 3),
  )
}

///|
/// Vector small sigma 1 on four `UInt32` lanes (`rotr 17 ^ rotr 19 ^ shr 10`).
#cfg(any(target="native", target="wasm"))
#inline
fn sig1_v(v : V128) -> V128 {
  @simd.v128_xor(
    @simd.v128_xor(rotr32_v(v, 17), rotr32_v(v, 19)),
    @simd.i32x4_shr_u(v, 10),
  )
}

///|
/// Byte-swaps each of the four 32-bit lanes of `v` (`u32` big-endian conversion).
/// On Wasm uses one `i8x16.shuffle`; on native SSE2 (no SSSE3) uses only
/// `i32x4` shifts, masks, and ORs so it never scalarizes into a byte loop.
#cfg(target="native")
#inline
fn bswap32_v(v : V128) -> V128 {
  let m_lo = @simd.i32x4_splat(0x00FF00FFU)
  let m_hi = @simd.i32x4_splat(0xFF00FF00U)
  let pair = @simd.v128_or_(
    @simd.v128_and_(@simd.i32x4_shr_u(v, 8), m_lo),
    @simd.v128_and_(@simd.i32x4_shl(v, 8), m_hi),
  )
  @simd.v128_or_(@simd.i32x4_shr_u(pair, 16), @simd.i32x4_shl(pair, 16))
}

///|
/// Byte-swaps each of the four 32-bit lanes of `v` on Wasm SIMD (one shuffle).
#cfg(target="wasm")
#inline
fn bswap32_v(v : V128) -> V128 {
  @simd.i8x16_shuffle(
    v, v, 3, 2, 1, 0, 7, 6, 5, 4, 11, 10, 9, 8, 15, 14, 13, 12,
  )
}

///|
/// Stores a raw schedule vector into `wbuf` at byte offset `off` on native
/// (caller keeps `wbuf` `length >= off + 16`); no-op on Wasm where raw vectors
/// stay in SSA `V128` values and never round-trip through memory.
#cfg(target="native")
#inline
fn store_wg(wbuf : FixedArray[Byte], off : Int32, v : V128) -> Unit {
  @simd.v128_store(wbuf, off, v)
}

///|
/// Wasm `store_wg` no-op (`wbuf` and `off` are unused on Wasm).
#cfg(target="wasm")
#inline
fn store_wg(wbuf : FixedArray[Byte], off : Int32, v : V128) -> Unit {
  let _ = wbuf
  let _ = off
  let _ = v
}

///|
/// Returns `[a[1], a[2], a[3], b[0]]` (`t0` of `sha256_update_x`). On native
/// loads 16 bytes from `wbuf` at `off + 4` where caller guarantees `wbuf`
/// holds the contiguous raw schedule window with `[a, b]` at `wbuf[off..off+32]`
/// (stored at least 4 groups earlier); on Wasm uses one `i8x16.shuffle` on `a,b`.
#cfg(target="native")
#inline
fn sched_t0(a : V128, b : V128, wbuf : FixedArray[Byte], off : Int32) -> V128 {
  let _ = a
  let _ = b
  @simd.v128_load(wbuf, off + 4)
}

///|
/// Wasm `sched_t0`: one `i8x16.shuffle` on `a` and `b`.
#cfg(target="wasm")
#inline
fn sched_t0(a : V128, b : V128, wbuf : FixedArray[Byte], off : Int32) -> V128 {
  let _ = wbuf
  let _ = off
  @simd.i8x16_shuffle(
    a, b, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19,
  )
}

///|
/// Returns `[c[1], c[2], c[3], d[0]]` (`t3` of `sha256_update_x`). On native
/// loads 16 bytes from `wbuf` at `off + 36` (caller guarantees `wbuf` holds the
/// contiguous raw schedule window with `[c, d]` at `wbuf[off+32..off+64]`);
/// on Wasm uses one `i8x16.shuffle` on `c,d`.
#cfg(target="native")
#inline
fn sched_t3(c : V128, d : V128, wbuf : FixedArray[Byte], off : Int32) -> V128 {
  let _ = c
  let _ = d
  @simd.v128_load(wbuf, off + 36)
}

///|
/// Wasm `sched_t3`: one `i8x16.shuffle` on `c` and `d`.
#cfg(target="wasm")
#inline
fn sched_t3(c : V128, d : V128, wbuf : FixedArray[Byte], off : Int32) -> V128 {
  let _ = wbuf
  let _ = off
  @simd.i8x16_shuffle(
    c, d, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19,
  )
}

///|
/// Returns `[v[2], v[3], 0, 0]` on native SSE2 with one store and one load.
/// Caller guarantees `scratch` has length >= 128 and `scratch[32..48]` holds
/// 16 zero bytes (pre-stored once per compression call and never overwritten;
/// this helper only writes `scratch[16..32]`). On Wasm uses one byte shuffle.
#cfg(target="native")
#inline
fn shift23_to_01(v : V128, zero : V128, scratch : FixedArray[Byte]) -> V128 {
  let _ = zero
  @simd.v128_store(scratch, 16, v)
  @simd.v128_load(scratch, 24)
}

///|
/// Wasm `[v[2], v[3], 0, 0]` with one `i8x16.shuffle` using `zero`.
#cfg(target="wasm")
#inline
fn shift23_to_01(v : V128, zero : V128, scratch : FixedArray[Byte]) -> V128 {
  let _ = scratch
  @simd.i8x16_shuffle(
    v, zero, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23,
  )
}

///|
/// Returns `[0, 0, v[0], v[1]]` on native SSE2 with one store and one load.
/// Caller guarantees `scratch` has length >= 128 and `scratch[48..64]` holds
/// 16 zero bytes (pre-stored once per compression call and never overwritten;
/// this helper only writes `scratch[64..80]`). On Wasm uses one byte shuffle.
#cfg(target="native")
#inline
fn shift01_to_23(v : V128, zero : V128, scratch : FixedArray[Byte]) -> V128 {
  let _ = zero
  @simd.v128_store(scratch, 64, v)
  @simd.v128_load(scratch, 56)
}

///|
/// Wasm `[0, 0, v[0], v[1]]` with one `i8x16.shuffle` using `zero`.
#cfg(target="wasm")
#inline
fn shift01_to_23(v : V128, zero : V128, scratch : FixedArray[Byte]) -> V128 {
  let _ = scratch
  @simd.i8x16_shuffle(
    zero, v, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
  )
}

///|
/// The 16 SHA-256 round-constant groups `K[4g..4g+4]` packed as `i32x4` vectors,
/// built once at module initialization (never rebuilt inside block loops).
#cfg(any(target="native", target="wasm"))
let k_vecs : FixedArray[V128] = [
  vec4(0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U),
  vec4(0x3956c25bU, 0x59f111f1U, 0x923f82a4U, 0xab1c5ed5U),
  vec4(0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U),
  vec4(0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U),
  vec4(0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU),
  vec4(0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU),
  vec4(0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U),
  vec4(0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U),
  vec4(0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U),
  vec4(0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U),
  vec4(0xa2bfe8a1U, 0xa81a664bU, 0xc24b8b70U, 0xc76c51a3U),
  vec4(0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U),
  vec4(0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U),
  vec4(0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U),
  vec4(0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U),
  vec4(0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U),
]

///|
/// Portable `V128` SHA-256 compression over `nblocks` contiguous 64-byte blocks
/// of `data` starting at absolute byte offset `start`, accumulating into
/// 8-word `state`.
///
/// Caller guarantees `state.length() == 8` and `k_vecs.length() == 16` (every
/// `state.unsafe_get`/`unsafe_set` and `k_vecs.unsafe_get` index below is a
/// compile-time literal in `0..<8` / `0..<16` respectively),
/// `nblocks >= 0`, and `start + nblocks * 64 <= data.length()`. Ported from
/// upstream `src/sha256/wasm32_simd128.rs` `compress`/`load_data`/`rounds_0_47`/
/// `rounds_48_63`: raw schedule vectors `w0..w15` hold un-`K`-added `W` words
/// while `wk0..wk15` (`w` + `k_vecs[g]`) hold `W + K` pre-added in all four
/// lanes for every group `g` in `0..<16`, so rounds 48..63 simply run the last
/// four `wk` vectors with no schedule update. Lane extraction uses literal
/// constant indices `0,1,2,3` so native compiles to `movd`/`pshufd` and Wasm to
/// `i32x4.extract_lane`.
///
/// Memory hygiene on native: `wbuf` (256 bytes) and `scratch` (128 bytes) are
/// allocated once before the block loop and never reallocated per block or
/// round. Before the loop `zero` is stored once into `scratch[32..48]` and
/// `scratch[48..64]` (permanent zero slots read by `shift23_to_01` and
/// `shift01_to_23` respectively; their own stores write disjoint regions
/// `scratch[16..32]` and `scratch[64..80]`). For `w` vector `g >= 4` (raw
/// schedule window `W[s..s+16]` starting at `s = 4*(g-4)` in `wbuf` at byte
/// `off = (g-4)*16`): `t0 = wbuf` load at `off + 4` = `[w1, w2, w3, w4]`,
/// `t3 = wbuf` load at `off + 36` = `[w9, w10, w11, w12]` (both stored 4 groups
/// earlier), `base = a + t3 + sig0_v(t0)` gives `w[l] + w[l+9] + sig0(w[l+1])`,
/// adding `[v2, v3, 0, 0]` of `sig1_v(d)` yields `[Y0, Y1, base2, base3]`, and
/// adding `shift01_to_23(sig1_v(p))` = `[0, 0, sig1(Y0), sig1(Y1)]` yields exact
/// raw next schedule words `[Y0, Y1, Y2, Y3]`. This matches upstream
/// `sha256_update_x` before its `+ k32` and `x` rotation (replaced by free SSA
/// renaming here). `w` is stored into `wbuf` at `g*16` for future groups. On
/// Wasm `store_wg` is a no-op and all permutes are single `i8x16.shuffle`.
#cfg(any(target="native", target="wasm"))
fn compress_simd_blocks(
  state : FixedArray[UInt32],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
) -> Unit {
  let fa = bytes_as_fixedarray(data)
  let wbuf = FixedArray::make(256, b'\x00')
  let scratch = FixedArray::make(128, b'\x00')
  let zero = @simd.i32x4_splat(0U)
  @simd.v128_store(scratch, 32, zero)
  @simd.v128_store(scratch, 48, zero)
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
    let w0 = bswap32_v(@simd.v128_load(fa, off))
    let w1 = bswap32_v(@simd.v128_load(fa, off + 16))
    let w2 = bswap32_v(@simd.v128_load(fa, off + 32))
    let w3 = bswap32_v(@simd.v128_load(fa, off + 48))
    store_wg(wbuf, 0, w0)
    store_wg(wbuf, 16, w1)
    store_wg(wbuf, 32, w2)
    store_wg(wbuf, 48, w3)
    let wk0 = @simd.i32x4_add(w0, k_vecs.unsafe_get(0))
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk0, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk0, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk0, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk0, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let wk1 = @simd.i32x4_add(w1, k_vecs.unsafe_get(1))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk1, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk1, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk1, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk1, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let wk2 = @simd.i32x4_add(w2, k_vecs.unsafe_get(2))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk2, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk2, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk2, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk2, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let wk3 = @simd.i32x4_add(w3, k_vecs.unsafe_get(3))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk3, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk3, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk3, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk3, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_4 = sched_t0(w0, w1, wbuf, 0)
    let t3_4 = sched_t3(w2, w3, wbuf, 0)
    let base_4 = @simd.i32x4_add(@simd.i32x4_add(w0, t3_4), sig0_v(t0_4))
    let p_4 = @simd.i32x4_add(base_4, shift23_to_01(sig1_v(w3), zero, scratch))
    let w4 = @simd.i32x4_add(p_4, shift01_to_23(sig1_v(p_4), zero, scratch))
    store_wg(wbuf, 64, w4)
    let wk4 = @simd.i32x4_add(w4, k_vecs.unsafe_get(4))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk4, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk4, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk4, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk4, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_5 = sched_t0(w1, w2, wbuf, 16)
    let t3_5 = sched_t3(w3, w4, wbuf, 16)
    let base_5 = @simd.i32x4_add(@simd.i32x4_add(w1, t3_5), sig0_v(t0_5))
    let p_5 = @simd.i32x4_add(base_5, shift23_to_01(sig1_v(w4), zero, scratch))
    let w5 = @simd.i32x4_add(p_5, shift01_to_23(sig1_v(p_5), zero, scratch))
    store_wg(wbuf, 80, w5)
    let wk5 = @simd.i32x4_add(w5, k_vecs.unsafe_get(5))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk5, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk5, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk5, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk5, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_6 = sched_t0(w2, w3, wbuf, 32)
    let t3_6 = sched_t3(w4, w5, wbuf, 32)
    let base_6 = @simd.i32x4_add(@simd.i32x4_add(w2, t3_6), sig0_v(t0_6))
    let p_6 = @simd.i32x4_add(base_6, shift23_to_01(sig1_v(w5), zero, scratch))
    let w6 = @simd.i32x4_add(p_6, shift01_to_23(sig1_v(p_6), zero, scratch))
    store_wg(wbuf, 96, w6)
    let wk6 = @simd.i32x4_add(w6, k_vecs.unsafe_get(6))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk6, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk6, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk6, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk6, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_7 = sched_t0(w3, w4, wbuf, 48)
    let t3_7 = sched_t3(w5, w6, wbuf, 48)
    let base_7 = @simd.i32x4_add(@simd.i32x4_add(w3, t3_7), sig0_v(t0_7))
    let p_7 = @simd.i32x4_add(base_7, shift23_to_01(sig1_v(w6), zero, scratch))
    let w7 = @simd.i32x4_add(p_7, shift01_to_23(sig1_v(p_7), zero, scratch))
    store_wg(wbuf, 112, w7)
    let wk7 = @simd.i32x4_add(w7, k_vecs.unsafe_get(7))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk7, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk7, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk7, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk7, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_8 = sched_t0(w4, w5, wbuf, 64)
    let t3_8 = sched_t3(w6, w7, wbuf, 64)
    let base_8 = @simd.i32x4_add(@simd.i32x4_add(w4, t3_8), sig0_v(t0_8))
    let p_8 = @simd.i32x4_add(base_8, shift23_to_01(sig1_v(w7), zero, scratch))
    let w8 = @simd.i32x4_add(p_8, shift01_to_23(sig1_v(p_8), zero, scratch))
    store_wg(wbuf, 128, w8)
    let wk8 = @simd.i32x4_add(w8, k_vecs.unsafe_get(8))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk8, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk8, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk8, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk8, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_9 = sched_t0(w5, w6, wbuf, 80)
    let t3_9 = sched_t3(w7, w8, wbuf, 80)
    let base_9 = @simd.i32x4_add(@simd.i32x4_add(w5, t3_9), sig0_v(t0_9))
    let p_9 = @simd.i32x4_add(base_9, shift23_to_01(sig1_v(w8), zero, scratch))
    let w9 = @simd.i32x4_add(p_9, shift01_to_23(sig1_v(p_9), zero, scratch))
    store_wg(wbuf, 144, w9)
    let wk9 = @simd.i32x4_add(w9, k_vecs.unsafe_get(9))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk9, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk9, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk9, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk9, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_10 = sched_t0(w6, w7, wbuf, 96)
    let t3_10 = sched_t3(w8, w9, wbuf, 96)
    let base_10 = @simd.i32x4_add(@simd.i32x4_add(w6, t3_10), sig0_v(t0_10))
    let p_10 = @simd.i32x4_add(
      base_10,
      shift23_to_01(sig1_v(w9), zero, scratch),
    )
    let w10 = @simd.i32x4_add(p_10, shift01_to_23(sig1_v(p_10), zero, scratch))
    store_wg(wbuf, 160, w10)
    let wk10 = @simd.i32x4_add(w10, k_vecs.unsafe_get(10))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk10, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk10, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk10, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk10, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_11 = sched_t0(w7, w8, wbuf, 112)
    let t3_11 = sched_t3(w9, w10, wbuf, 112)
    let base_11 = @simd.i32x4_add(@simd.i32x4_add(w7, t3_11), sig0_v(t0_11))
    let p_11 = @simd.i32x4_add(
      base_11,
      shift23_to_01(sig1_v(w10), zero, scratch),
    )
    let w11 = @simd.i32x4_add(p_11, shift01_to_23(sig1_v(p_11), zero, scratch))
    store_wg(wbuf, 176, w11)
    let wk11 = @simd.i32x4_add(w11, k_vecs.unsafe_get(11))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk11, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk11, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk11, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk11, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_12 = sched_t0(w8, w9, wbuf, 128)
    let t3_12 = sched_t3(w10, w11, wbuf, 128)
    let base_12 = @simd.i32x4_add(@simd.i32x4_add(w8, t3_12), sig0_v(t0_12))
    let p_12 = @simd.i32x4_add(
      base_12,
      shift23_to_01(sig1_v(w11), zero, scratch),
    )
    let w12 = @simd.i32x4_add(p_12, shift01_to_23(sig1_v(p_12), zero, scratch))
    store_wg(wbuf, 192, w12)
    let wk12 = @simd.i32x4_add(w12, k_vecs.unsafe_get(12))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk12, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk12, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk12, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk12, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_13 = sched_t0(w9, w10, wbuf, 144)
    let t3_13 = sched_t3(w11, w12, wbuf, 144)
    let base_13 = @simd.i32x4_add(@simd.i32x4_add(w9, t3_13), sig0_v(t0_13))
    let p_13 = @simd.i32x4_add(
      base_13,
      shift23_to_01(sig1_v(w12), zero, scratch),
    )
    let w13 = @simd.i32x4_add(p_13, shift01_to_23(sig1_v(p_13), zero, scratch))
    store_wg(wbuf, 208, w13)
    let wk13 = @simd.i32x4_add(w13, k_vecs.unsafe_get(13))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk13, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk13, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk13, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk13, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_14 = sched_t0(w10, w11, wbuf, 160)
    let t3_14 = sched_t3(w12, w13, wbuf, 160)
    let base_14 = @simd.i32x4_add(@simd.i32x4_add(w10, t3_14), sig0_v(t0_14))
    let p_14 = @simd.i32x4_add(
      base_14,
      shift23_to_01(sig1_v(w13), zero, scratch),
    )
    let w14 = @simd.i32x4_add(p_14, shift01_to_23(sig1_v(p_14), zero, scratch))
    store_wg(wbuf, 224, w14)
    let wk14 = @simd.i32x4_add(w14, k_vecs.unsafe_get(14))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk14, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk14, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk14, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk14, 3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t0_15 = sched_t0(w11, w12, wbuf, 176)
    let t3_15 = sched_t3(w13, w14, wbuf, 176)
    let base_15 = @simd.i32x4_add(@simd.i32x4_add(w11, t3_15), sig0_v(t0_15))
    let p_15 = @simd.i32x4_add(
      base_15,
      shift23_to_01(sig1_v(w14), zero, scratch),
    )
    let w15 = @simd.i32x4_add(p_15, shift01_to_23(sig1_v(p_15), zero, scratch))
    store_wg(wbuf, 240, w15)
    let wk15 = @simd.i32x4_add(w15, k_vecs.unsafe_get(15))
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk15, 0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk15, 1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk15, 2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + @simd.i32x4_extract_lane(wk15, 3)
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
