// Target-gated to `native` and `wasm` via `moon.pkg` `options(targets)`.

///|
/// Overlap-safe `V128` LZ77 match copy writing EXACTLY `len` bytes into
/// `work[dst_off .. dst_off + len)` from `work[dst_off - distance ..]`.
///
/// Caller guarantees `dst_off + len <= work.length()`, `1 <= distance <= dst_off`,
/// and `len >= 0`. Vector execution occurs only in exact non-overlapping 16-byte
/// chunks: `distance == 1` fills full 16-byte chunks with `@simd.i8x16_splat`
/// stores (only when `len >= 16`); `distance >= 16` copies full 16-byte chunks
/// with `@simd.v128_load` + `@simd.v128_store` (only when `len >= 16`, where
/// `src + i + 16 <= dst_off + i` keeps loads inside initialized bytes and clear
/// of the chunk being written). Every tail byte is written scalarly, so nothing
/// at or beyond `dst_off + len` is ever written. Distances `2..15` delegate to
/// `copy_match_scalar`. Uses only SSE2-baseline intrinsics (no shuffle/swizzle).
fn copy_match_simd(
  work : FixedArray[Byte],
  dst_off : Int32,
  distance : Int32,
  len : Int32,
) -> Unit {
  if distance == 1 {
    let b = work.unsafe_get(dst_off - 1)
    let v = @simd.i8x16_splat(b)
    let mut i = 0
    while i + 16 <= len {
      @simd.v128_store(work, dst_off + i, v)
      i = i + 16
    }
    while i < len {
      work.unsafe_set(dst_off + i, b)
      i = i + 1
    }
    return
  }
  if distance >= 16 {
    let src = dst_off - distance
    let mut i = 0
    while i + 16 <= len {
      let v = @simd.v128_load(work, src + i)
      @simd.v128_store(work, dst_off + i, v)
      i = i + 16
    }
    while i < len {
      work.unsafe_set(dst_off + i, work.unsafe_get(src + i))
      i = i + 1
    }
    return
  }
  copy_match_scalar(work, dst_off, distance, len)
}
