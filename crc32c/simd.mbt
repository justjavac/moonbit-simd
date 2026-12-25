///|
/// Reinterprets immutable `Bytes` as `FixedArray[Byte]` for read-only vector loads.
///
/// Same-byte-type `%identity` view conversion (never written through), matching
/// sibling `poly1305/simd.mbt` and core SIMD loaders. Only compiled where `@simd`
/// `v128_load` kernels are compiled.
#cfg(any(target="native", target="wasm"))
fn bytes_as_fixedarray(data : Bytes) -> FixedArray[Byte] = "%identity"

///|
/// Advances one braid lane's mixed word `x` through four independent slice lookups.
///
/// For `BRAID_N = 4`, `BRAID_W = 4`, braid table row `k` is slicing slice `15 - k`,
/// so slices `15, 14, 13, 12` fold all four bytes of `x` and advance the raw
/// register by `N * W = 16` zero bytes in a single braid step. All four table
/// lookups for a lane are mutually independent. Every index is a fixed slice base
/// (`0, 256, 512, 768` above `3072`) plus a masked byte `0..255`, strictly below
/// `4096` in `slicing_tables`.
#cfg(any(target="native", target="wasm"))
#inline
fn braid_fold4(x : UInt32) -> UInt32 {
  let tab = slicing_tables
  tab.unsafe_get(15 * 256 + (x & 0xFF).reinterpret_as_int()) ^
  tab.unsafe_get(14 * 256 + ((x >> 8) & 0xFF).reinterpret_as_int()) ^
  tab.unsafe_get(13 * 256 + ((x >> 16) & 0xFF).reinterpret_as_int()) ^
  tab.unsafe_get(12 * 256 + (x >> 24).reinterpret_as_int())
}

///|
/// Applies a precomputed `Z^(-4*j)` lane back-shift operator from `base` in `comb`.
///
/// `base` is `0`, `1024`, or `2048`; each of the four indices is `base + s*256 + byte`
/// with `byte` masked to `0..255`, so every index is inside `[base, base + 1024)`
/// within the `3072`-entry `braid_combine_tables`. No allocation.
#cfg(any(target="native", target="wasm"))
#inline
fn braid_back_shift(
  comb : FixedArray[UInt32],
  base : Int32,
  c : UInt32,
) -> UInt32 {
  comb.unsafe_get(base + (c & 0xFF).reinterpret_as_int()) ^
  comb.unsafe_get(base + 256 + ((c >> 8) & 0xFF).reinterpret_as_int()) ^
  comb.unsafe_get(base + 512 + ((c >> 16) & 0xFF).reinterpret_as_int()) ^
  comb.unsafe_get(base + 768 + (c >> 24).reinterpret_as_int())
}

///|
/// Advances a raw CRC-32C register over `data` with the 4-braid `V128` kernel.
///
/// Adapts the interleaved braid structure of `zlib-ng` `crc32_braid_c.c`
/// (`BRAID_N = 4`, `BRAID_W = 4`, block size `16` bytes) to Castagnoli polynomial
/// `0x82F63B78` and to `V128` lanes:
///
/// - The four 32-bit lanes of `v_crc` hold independent braid registers
///   `(crc_0, crc_1, crc_2, crc_3)` with initial states `(c_raw, 0, 0, 0)`.
/// - Each 16-byte block supplies lane `j`'s next little-endian word `w_j` in
///   `i32x4` lane `j`, so one vector load loads all four braid words and one
///   `v128_xor` computes `word_j = crc_j ^ w_j` for all four lanes at once.
/// - Lane `j` then folds its 32-bit word through braid slices `15..12` (16
///   independent table lookups per block, with no cross-lane data dependency),
///   and `@simd.i32x4_const` repacks the four lane registers into `V128`.
/// - After `m = n / 16` blocks, braid `j`'s partial raw register covers words
///   strided `4` words apart with `(N - 1 - j)` trailing interleaved words. The
///   exact raw CRC of the bulk region is the XOR of lane `0` with lane `j` advanced
///   by `-4*j` zero bytes (`Z^(-4*j)`, precomputed in `braid_combine_tables`), and
///   the `< 16` remaining tail bytes are folded scalarly from that raw register.
///
/// Verified offline against a bitwise CRC-32C oracle across exhaustive lengths,
/// random initial raw states, offsets, and streaming splits. Uses only baseline
/// SSE2 (`movdqu` load, `pxor`, `pshufd`/`movd` extract, register pack) on x86 and
/// `V128` intrinsics on Wasm/NEON: no `i8x16_shuffle`/`swizzle`, no SSE4.2 `crc32`,
/// no PCLMUL, and zero heap allocations in the block loop. Every load reads
/// `[base + pos, base + pos + 16)` with `pos + 16 <= bulk_end <= n`, strictly inside
/// the borrowed view and backing `Bytes`.
#cfg(any(target="native", target="wasm"))
fn update_simd_raw(c_raw : UInt32, data : BytesView) -> UInt32 {
  let n = data.length()
  let bulk_end = n / 16 * 16
  let buffer = data.data()
  let fa = bytes_as_fixedarray(buffer)
  let base = data.start_offset()
  let mut v_crc = @simd.i32x4_const(c_raw, 0U, 0U, 0U)
  let mut pos = 0
  while pos < bulk_end {
    // Invariant: 0 <= pos and pos + 16 <= bulk_end <= n, so all 16 loaded bytes
    // lie inside [base, base + n) and inside buffer.
    let blk = @simd.v128_load(fa, base + pos)
    let mixed = @simd.v128_xor(v_crc, blk)
    let x0 = @simd.i32x4_extract_lane(mixed, 0)
    let x1 = @simd.i32x4_extract_lane(mixed, 1)
    let x2 = @simd.i32x4_extract_lane(mixed, 2)
    let x3 = @simd.i32x4_extract_lane(mixed, 3)
    let n0 = braid_fold4(x0)
    let n1 = braid_fold4(x1)
    let n2 = braid_fold4(x2)
    let n3 = braid_fold4(x3)
    v_crc = @simd.i32x4_const(n0, n1, n2, n3)
    pos += 16
  }
  if bulk_end == 0 {
    return update_scalar_raw(c_raw, data)
  }
  let c0 = @simd.i32x4_extract_lane(v_crc, 0)
  let c1 = @simd.i32x4_extract_lane(v_crc, 1)
  let c2 = @simd.i32x4_extract_lane(v_crc, 2)
  let c3 = @simd.i32x4_extract_lane(v_crc, 3)
  let comb = braid_combine_tables
  let merged = c0 ^
    braid_back_shift(comb, 0, c1) ^
    braid_back_shift(comb, 1024, c2) ^
    braid_back_shift(comb, 2048, c3)
  update_scalar_raw(merged, data[bulk_end:])
}
