// Control tag values and scalar group/bitmask helpers ported from
// hashbrown 0.17.2 src/control/tag.rs, src/control/bitmask.rs, and
// src/control/group/sse2.rs (scalar 16-lane semantics).

///|
/// Number of control bytes per group (sse2.rs `Group::WIDTH`).
const GROUP_WIDTH : Int32 = 16

///|
/// Mask selecting the 16 lane bits of a group bitmask (sse2.rs `BITMASK_ITER_MASK`).
const GROUP_MASK : Int32 = 0xFFFF

///|
/// Control byte for an empty bucket (`control/tag.rs` `Tag::EMPTY` = `0b1111_1111`).
const TAG_EMPTY : Byte = 0xFF

///|
/// Control byte for a deleted (tombstone) bucket (`control/tag.rs` `Tag::DELETED` = `0b1000_0000`).
const TAG_DELETED : Byte = 0x80

///|
/// Mask of the seven hash-tag bits stored in a full control byte (`control/tag.rs` `Tag::full`).
const TAG_FULL_MASK : Byte = 0x7F

///|
/// Returns whether a control tag is full (top bit clear, `0x00..=0x7F`), from `tag.rs` `Tag::is_full`.
#inline
fn tag_is_full(tag : Byte) -> Bool {
  (tag.to_uint() & 0x80U) == 0U
}

///|
/// Returns whether a control tag is special (`EMPTY` or `DELETED`, top bit set), from `tag.rs` `Tag::is_special`.
#inline
fn tag_is_special(tag : Byte) -> Bool {
  (tag.to_uint() & 0x80U) != 0U
}

///|
/// Returns whether a control tag is exactly `EMPTY` (`0xFF`), from `tag.rs` `Tag::special_is_empty`.
#inline
fn tag_is_empty(tag : Byte) -> Bool {
  tag == TAG_EMPTY
}

///|
/// Scalar reference for `Group::match_tag` on 16 control bytes starting at `pos`.
/// Caller guarantees `0 <= pos` and `pos + 16 <= ctrl.length()`.
#borrow(ctrl)
fn group_match_byte_scalar(
  ctrl : FixedArray[Byte],
  pos : Int32,
  tag : Byte,
) -> Int32 {
  let mut mask = 0
  for lane in 0..<GROUP_WIDTH {
    if ctrl.unsafe_get(pos + lane) == tag {
      mask = mask | (1 << lane)
    }
  }
  mask & GROUP_MASK
}

///|
/// Scalar reference for `Group::match_empty` (sse2.rs `match_empty` = `match_tag(EMPTY)`).
#borrow(ctrl)
fn group_match_empty_scalar(ctrl : FixedArray[Byte], pos : Int32) -> Int32 {
  group_match_byte_scalar(ctrl, pos, TAG_EMPTY)
}

///|
/// Scalar reference for `Group::match_empty_or_deleted` (sse2.rs sign-bit movemask).
#borrow(ctrl)
fn group_match_empty_or_deleted_scalar(
  ctrl : FixedArray[Byte],
  pos : Int32,
) -> Int32 {
  let mut mask = 0
  for lane in 0..<GROUP_WIDTH {
    if tag_is_special(ctrl.unsafe_get(pos + lane)) {
      mask = mask | (1 << lane)
    }
  }
  mask & GROUP_MASK
}

///|
/// Removes the lowest set bit of a bitmask (`bitmask.rs` `BitMask::remove_lowest_bit`).
#inline
fn bitmask_remove_lowest(mask : Int32) -> Int32 {
  mask & (mask - 1)
}

///|
/// Returns the index of the lowest set bit (`bitmask.rs` `lowest_set_bit` trailing zeros).
/// Caller must ensure `mask != 0` so trailing-zero count is the lane index `0..=15`.
#inline
fn bitmask_lowest_set_bit(mask : Int32) -> Int32 {
  mask.ctz()
}

///|
/// Computes the 32-bit table hash from `K`'s `Hash` trait `hash()` value.
///
/// `hash()` is already avalanched by core's `Hasher` (and core's `Int`/`String`
/// overrides), and we apply one fixed invertible-friendly post-mix step
/// `(x * 0x9E3779B1) ^ (x >> 16)` in wrapping `UInt32` arithmetic so `h1` (low
/// bits) and `h2` (top 7 bits) are separated cleanly. Deterministic per key
/// value within a process.
#inline
fn[K : Hash] hash_key(key : K) -> UInt32 {
  let x = key.hash().reinterpret_as_uint()
  (x * 0x9E3779B1U) ^ (x >> 16)
}

///|
/// Extracts the 7-bit `h2` fingerprint tag (`0x00..=0x7F`) from the mixed hash.
/// Equivalent to upstream `Tag::full` taking the top 7 bits of a 32-bit hash.
#inline
fn tag_of_hash(mixed : UInt32) -> Byte {
  ((mixed >> 25) & TAG_FULL_MASK.to_uint()).to_byte()
}

///|
/// Extracts the initial bucket position `h1 & bucket_mask` (upstream `h1` + `probe_seq` start).
#inline
fn home_of_hash(mixed : UInt32, bucket_mask : Int32) -> Int32 {
  mixed.reinterpret_as_int() & bucket_mask
}

///|
/// Maximum number of full entries for `buckets` buckets at the `7/8` load factor,
/// from `raw.rs` `bucket_mask_to_capacity` (`buckets` is always `>= 16`, so `>= 8`).
#inline
fn bucket_mask_to_capacity(buckets : Int32) -> Int32 {
  buckets / 8 * 7
}

///|
/// Smallest power-of-two bucket count `>= 16` that holds `cap` entries at the
/// `7/8` load factor, adapted from `raw.rs` `capacity_to_buckets` with minimum
/// bucket count `Group::WIDTH = 16`. Aborts if the required table would exceed
/// `2^30` buckets.
fn capacity_to_buckets(cap : Int32) -> Int32 {
  if cap <= 14 {
    return GROUP_WIDTH
  }
  let adjusted = cap.to_int64() * 8L / 7L
  if adjusted > 0x40000000L {
    abort("hashbrown capacity overflow")
  }
  adjusted.to_int().next_power_of_two()
}
