// `V128` SwissTable group operations ported from hashbrown 0.17.2
// src/control/group/sse2.rs. This file is compiled only on `native` and `wasm`
// via `moon.pkg` `targets`, where portable `V128` maps to SSE2 / Wasm SIMD128.

///|
/// Returns a 16-bit mask of lanes equal to `tag` (`sse2.rs` `match_tag`:
/// `_mm_cmpeq_epi8` + `_mm_movemask_epi8` -> `i8x16_eq` + `i8x16_bitmask`).
#inline
fn group_match_byte_simd(group : V128, tag : Byte) -> Int32 {
  @simd.i8x16_bitmask(@simd.i8x16_eq(group, @simd.i8x16_splat(tag))) &
  GROUP_MASK
}

///|
/// Returns a 16-bit mask of `EMPTY` (`0xFF`) lanes (`sse2.rs` `match_empty`).
#inline
fn group_match_empty_simd(group : V128) -> Int32 {
  group_match_byte_simd(group, TAG_EMPTY)
}

///|
/// Returns a 16-bit mask of special (`EMPTY` or `DELETED`) lanes
/// (`sse2.rs` `match_empty_or_deleted`: `_mm_movemask_epi8(group)` directly,
/// because full tags `0x00..=0x7F` have a clear sign bit and `0x80`/`0xFF` do not).
#inline
fn group_match_empty_or_deleted_simd(group : V128) -> Int32 {
  @simd.i8x16_bitmask(group) & GROUP_MASK
}
