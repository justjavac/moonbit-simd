///|
/// Argon2 version `0x13` (19) per RFC 9106 and upstream `ARGON2_VERSION_NUMBER`.
const ARGON2_VERSION : Int32 = 19

///|
/// Number of 64-bit words in one 1024-byte Argon2 memory block.
const WORDS_PER_BLOCK : Int32 = 128

///|
/// Number of synchronization slices per Argon2 pass (`ARGON2_SYNC_POINTS`).
const SYNC_POINTS : Int32 = 4

///|
/// Maximum RFC 9106 lane count (`2^24 - 1`, upstream `ARGON2_MAX_LANES`).
const MAX_LANES : Int32 = 16777215

///|
/// Maximum pass count accepted by this implementation (overflow/DoS guard).
const MAX_PASSES : Int32 = 16777216

///|
/// Maximum tag byte length accepted by this implementation (16 MiB guard).
const MAX_OUT_LEN : Int32 = 16777216

///|
/// Maximum requested memory in KiB (1 GiB arena cap, checked before rounding).
const MAX_MEMORY_KIB : Int32 = 1048576

///|
/// Minimum salt byte length per RFC 9106 §3.2 and upstream `validate_inputs`.
const MIN_SALT_LENGTH : Int32 = 8

///|
/// BLAKE2b initialization vector words (SHA-512 IV), upstream `blake2b.c`.
let blake2b_iv : FixedArray[UInt64] = [
  0x6A09E667F3BCC908UL, 0xBB67AE8584CAA73BUL, 0x3C6EF372FE94F82BUL, 0xA54FF53A5F1D36F1UL,
  0x510E527FADE682D1UL, 0x9B05688C2B3E6C1FUL, 0x1F83D9ABFB41BD6BUL, 0x5BE0CD19137E2179UL,
]

///|
/// Flattened 12 x 16 BLAKE2b message schedule (`sigma`), upstream `blake2b.c`.
let blake2b_sigma : FixedArray[Int32] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 14, 10, 4, 8, 9, 15, 13,
  6, 1, 12, 0, 2, 11, 7, 5, 3, 11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9,
  4, 7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8, 9, 0, 5, 7, 2, 4, 10,
  15, 14, 1, 11, 12, 6, 8, 3, 13, 2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14,
  1, 9, 12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11, 13, 11, 7, 14, 12,
  1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10, 6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1,
  4, 10, 5, 10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0, 0, 1, 2, 3, 4,
  5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2,
  11, 7, 5, 3,
]

///|
/// Rotates one `UInt64` right by 32 bits (shift amounts in `1..63`).
#inline
fn rotr64_32(x : UInt64) -> UInt64 {
  (x >> 32) | (x << 32)
}

///|
/// Rotates one `UInt64` right by 24 bits.
#inline
fn rotr64_24(x : UInt64) -> UInt64 {
  (x >> 24) | (x << 40)
}

///|
/// Rotates one `UInt64` right by 16 bits.
#inline
fn rotr64_16(x : UInt64) -> UInt64 {
  (x >> 16) | (x << 48)
}

///|
/// Rotates one `UInt64` right by 63 bits.
#inline
fn rotr64_63(x : UInt64) -> UInt64 {
  (x >> 63) | (x << 1)
}

///|
/// Reads one little-endian 64-bit word at byte offset `off` of `bs` using two
/// 32-bit loads (unaligned-safe on native C backends without alignment UB).
/// Caller guarantees `off >= 0` and `off + 8 <= bs.length()`.
#inline
fn load_u64_le_bytes(bs : Bytes, off : Int32) -> UInt64 {
  let lo = bs.unsafe_read_uint32_le(off).to_uint64()
  let hi = bs.unsafe_read_uint32_le(off + 4).to_uint64()
  lo | (hi << 32)
}

///|
/// Writes one little-endian 64-bit word `v` at byte offset `off` of `out`.
/// Caller guarantees `off >= 0` and `off + 8 <= out.length()`.
#inline
fn store_u64_le_fixed(out : FixedArray[Byte], off : Int32, v : UInt64) -> Unit {
  for b in 0..<8 {
    out.unsafe_set(off + b, ((v >> (b * 8)) & 0xFFUL).to_byte())
  }
}

///|
/// Writes one little-endian 32-bit word `x` at byte offset `off` of `out`.
/// Caller guarantees `off >= 0` and `off + 4 <= out.length()`.
#inline
fn put_le32_fixed(out : FixedArray[Byte], off : Int32, x : Int32) -> Unit {
  out.unsafe_set(off, (x & 0xFF).to_byte())
  out.unsafe_set(off + 1, ((x >> 8) & 0xFF).to_byte())
  out.unsafe_set(off + 2, ((x >> 16) & 0xFF).to_byte())
  out.unsafe_set(off + 3, ((x >> 24) & 0xFF).to_byte())
}

///|
/// Numeric Argon2 variant code hashed in `H0` and the address input block.
#inline
fn kind_code(kind : Argon2Kind) -> Int32 {
  match kind {
    Argon2d => 0
    Argon2i => 1
    Argon2id => 2
  }
}

///|
/// Computes the `index_alpha` reference-block offset within a lane (RFC 9106
/// §3.4.1.2, upstream `core.c` `index_alpha` for version 19).
///
/// All arithmetic runs in `UInt64`/`Int64` so `pseudo_rand` squaring and window
/// products never overflow `Int32`. Caller guarantees `ref_area_size >= 1`,
/// which holds for every position produced by `fill_segment` when
/// `memory >= 8 * lanes`.
fn index_alpha_ref(
  pass : Int32,
  slice : Int32,
  index : Int32,
  pseudo_rand : UInt64,
  same_lane : Bool,
  lane_length : Int32,
  segment_length : Int32,
) -> Int32 {
  let area : Int64 = if pass == 0 {
    if slice == 0 {
      (index - 1).to_int64()
    } else if same_lane {
      (slice * segment_length + index - 1).to_int64()
    } else {
      let back_one = if index == 0 { 1 } else { 0 }
      (slice * segment_length - back_one).to_int64()
    }
  } else if same_lane {
    (lane_length - segment_length + index - 1).to_int64()
  } else {
    let back_one = if index == 0 { 1 } else { 0 }
    (lane_length - segment_length - back_one).to_int64()
  }
  let area_u = area.reinterpret_as_uint64()
  let j1 = pseudo_rand & 0xFFFFFFFFUL
  let rel_high = (j1 * j1) >> 32
  let rel = area_u - 1UL - ((area_u * rel_high) >> 32)
  let start_pos : UInt64 = if pass != 0 && slice != SYNC_POINTS - 1 {
    ((slice + 1) * segment_length).to_uint64()
  } else {
    0UL
  }
  let abs = (start_pos + rel) % lane_length.to_uint64()
  abs.to_int()
}
