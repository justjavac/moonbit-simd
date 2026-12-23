// Scalar 16-byte group probe loops.
//
// SAFETY NOTE for unchecked accesses in this file and search_simd.mbt:
// `ctrl.length() == buckets + 16`, `buckets` is a power of two `>= 16`, and
// `bucket_mask == buckets - 1`. Every group position `pos` starts at
// `home & bucket_mask` or is updated with `& bucket_mask`, so `0 <= pos <= buckets - 1`
// and `pos + 15 <= buckets + 14 < ctrl.length()`. Every candidate bucket index is
// `(pos + bit) & bucket_mask` with `bit` in `0..=15` (lowest set bit of a 16-bit
// mask), hence in `0..=bucket_mask`. `slots.length() == buckets`.

///|
/// Returns whether the full bucket at masked `index` holds a key equal to `key`.
/// Invariant: `slots[index]` is `Some` iff `ctrl[index]` is a full tag.
#inline
#borrow(self)
fn[K : Eq, V] HashMap::bucket_equals(
  self : HashMap[K, V],
  index : Int32,
  key : K,
) -> Bool {
  guard self.slots.unsafe_get(index) is Some((stored_key, _)) else {
    return false
  }
  stored_key == key
}

///|
/// Scalar `find_inner` (`raw.rs:2015`): probe groups along triangular `probe_seq`
/// for `key` with fingerprint `tag` and initial position `home`. Returns the
/// matching full bucket index or `-1` on miss (stops at a group with `EMPTY`).
#borrow(self)
fn[K : Eq, V] HashMap::find_bucket_scalar(
  self : HashMap[K, V],
  key : K,
  tag : Byte,
  home : Int32,
) -> Int32 {
  let ctrl = self.ctrl
  let bucket_mask = self.bucket_mask
  for pos = home, stride = 0 {
    let mut bits = group_match_byte_scalar(ctrl, pos, tag)
    while bits != 0 {
      let index = (pos + bitmask_lowest_set_bit(bits)) & bucket_mask
      if self.bucket_equals(index, key) {
        return index
      }
      bits = bitmask_remove_lowest(bits)
    }
    if group_match_empty_scalar(ctrl, pos) != 0 {
      break -1
    }
    // `ProbeSeq::move_next` (raw.rs:83): stride += 16 then pos = (pos + stride) & mask.
    let next_stride = stride + GROUP_WIDTH
    continue (pos + next_stride) & bucket_mask, next_stride
  }
}

///|
/// Scalar `find_or_find_insert_index_inner` (`raw.rs:1802`): single probe pass
/// checking `match_tag` candidates for an existing key and remembering the first
/// `EMPTY`/`DELETED` slot, stopping once that slot is found and a group with
/// `match_empty` is reached. Returns `index >= 0` for an existing key or
/// `-insert_index - 1` (`<= -1`) for a free insertion bucket.
#borrow(self)
fn[K : Eq, V] HashMap::find_or_insert_scalar(
  self : HashMap[K, V],
  key : K,
  tag : Byte,
  home : Int32,
) -> Int32 {
  let ctrl = self.ctrl
  let bucket_mask = self.bucket_mask
  let mut insert_index = -1
  for pos = home, stride = 0 {
    let mut bits = group_match_byte_scalar(ctrl, pos, tag)
    while bits != 0 {
      let index = (pos + bitmask_lowest_set_bit(bits)) & bucket_mask
      if self.bucket_equals(index, key) {
        return index
      }
      bits = bitmask_remove_lowest(bits)
    }
    if insert_index < 0 {
      let avail = group_match_empty_or_deleted_scalar(ctrl, pos)
      if avail != 0 {
        insert_index = (pos + bitmask_lowest_set_bit(avail)) & bucket_mask
      }
    }
    if insert_index >= 0 && group_match_empty_scalar(ctrl, pos) != 0 {
      break -insert_index - 1
    }
    let next_stride = stride + GROUP_WIDTH
    continue (pos + next_stride) & bucket_mask, next_stride
  }
}

///|
/// Scalar `find_insert_index` (`raw.rs:1958`) for a known-absent key in a table
/// guaranteed to contain `EMPTY` buckets: first `EMPTY`/`DELETED` slot along
/// `probe_seq`. For `buckets >= 16` upstream `fix_insert_index` is a no-op
/// (`fix_insert_index` only affects `buckets < Group::WIDTH`).
#borrow(self)
fn[K, V] HashMap::find_insert_index_scalar(
  self : HashMap[K, V],
  home : Int32,
) -> Int32 {
  let ctrl = self.ctrl
  let bucket_mask = self.bucket_mask
  for pos = home, stride = 0 {
    let avail = group_match_empty_or_deleted_scalar(ctrl, pos)
    if avail != 0 {
      break (pos + bitmask_lowest_set_bit(avail)) & bucket_mask
    }
    let next_stride = stride + GROUP_WIDTH
    continue (pos + next_stride) & bucket_mask, next_stride
  }
}
