// `V128` group probe loops for `native` and `wasm` (selected via `moon.pkg`
// `targets`). Loads one 16-byte control group per probe step with an unaligned
// `V128` load bounded by `pos + 16 <= ctrl.length()` (see SAFETY NOTE in
// `search_scalar.mbt`) and matches lanes with `i8x16_eq`/`i8x16_bitmask`.

///|
/// Vector `find_inner` (`raw.rs:2015` with `sse2.rs` `Group`): returns the matching
/// full bucket index or `-1` on miss. Uses identical probe positions, candidate
/// order, and termination rule to `find_bucket_scalar`.
#borrow(self)
fn[K : Eq, V] HashMap::find_bucket_simd(
  self : HashMap[K, V],
  key : K,
  tag : Byte,
  home : Int32,
) -> Int32 {
  let ctrl = self.ctrl
  let bucket_mask = self.bucket_mask
  for pos = home, stride = 0 {
    let group = @simd.v128_load(ctrl, pos)
    let mut bits = group_match_byte_simd(group, tag)
    while bits != 0 {
      let index = (pos + bitmask_lowest_set_bit(bits)) & bucket_mask
      if self.bucket_equals(index, key) {
        return index
      }
      bits = bitmask_remove_lowest(bits)
    }
    if group_match_empty_simd(group) != 0 {
      break -1
    }
    let next_stride = stride + GROUP_WIDTH
    continue (pos + next_stride) & bucket_mask, next_stride
  }
}

///|
/// Vector `find_or_find_insert_index_inner` (`raw.rs:1802` with `sse2.rs` `Group`).
/// Return convention matches `find_or_insert_scalar` exactly.
#borrow(self)
fn[K : Eq, V] HashMap::find_or_insert_simd(
  self : HashMap[K, V],
  key : K,
  tag : Byte,
  home : Int32,
) -> Int32 {
  let ctrl = self.ctrl
  let bucket_mask = self.bucket_mask
  let mut insert_index = -1
  for pos = home, stride = 0 {
    let group = @simd.v128_load(ctrl, pos)
    let mut bits = group_match_byte_simd(group, tag)
    while bits != 0 {
      let index = (pos + bitmask_lowest_set_bit(bits)) & bucket_mask
      if self.bucket_equals(index, key) {
        return index
      }
      bits = bitmask_remove_lowest(bits)
    }
    if insert_index < 0 {
      let avail = group_match_empty_or_deleted_simd(group)
      if avail != 0 {
        insert_index = (pos + bitmask_lowest_set_bit(avail)) & bucket_mask
      }
    }
    if insert_index >= 0 && group_match_empty_simd(group) != 0 {
      break -insert_index - 1
    }
    let next_stride = stride + GROUP_WIDTH
    continue (pos + next_stride) & bucket_mask, next_stride
  }
}

///|
/// Vector `find_insert_index` (`raw.rs:1958`) for a known-absent key in a table
/// guaranteed to contain `EMPTY` buckets. Returns first `EMPTY`/`DELETED` slot.
#borrow(self)
fn[K, V] HashMap::find_insert_index_simd(
  self : HashMap[K, V],
  home : Int32,
) -> Int32 {
  let ctrl = self.ctrl
  let bucket_mask = self.bucket_mask
  for pos = home, stride = 0 {
    let group = @simd.v128_load(ctrl, pos)
    let avail = group_match_empty_or_deleted_simd(group)
    if avail != 0 {
      break (pos + bitmask_lowest_set_bit(avail)) & bucket_mask
    }
    let next_stride = stride + GROUP_WIDTH
    continue (pos + next_stride) & bucket_mask, next_stride
  }
}
