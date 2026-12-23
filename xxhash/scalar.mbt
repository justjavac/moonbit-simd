///|
/// Rotates a 32-bit unsigned word left by `n` bit positions (`1 <= n <= 31`).
#inline
fn rotl32(x : UInt32, n : Int32) -> UInt32 {
  (x << n) | (x >> (32 - n))
}

///|
/// Rotates a 64-bit unsigned word left by `n` bit positions (`1 <= n <= 63`).
#inline
fn rotl64(x : UInt64, n : Int32) -> UInt64 {
  (x << n) | (x >> (64 - n))
}

///|
/// Applies `XXH32_round`: adds `input * PRIME32_2`, rotates left 13, multiplies by `PRIME32_1`.
#inline
fn xxh32_round(acc : UInt32, input : UInt32) -> UInt32 {
  rotl32(acc + input * prime32_2, 13) * prime32_1
}

///|
/// Applies the step 6 XXH32 avalanche bit mixer to `hash`.
#inline
fn xxh32_avalanche(hash : UInt32) -> UInt32 {
  let h = hash ^ (hash >> 15)
  let h = h * prime32_2
  let h = h ^ (h >> 13)
  let h = h * prime32_3
  h ^ (h >> 16)
}

///|
/// Merges four XXH32 lane accumulators using step 3 convergence rotations.
#inline
fn xxh32_merge_accs(
  a1 : UInt32,
  a2 : UInt32,
  a3 : UInt32,
  a4 : UInt32,
) -> UInt32 {
  rotl32(a1, 1) + rotl32(a2, 7) + rotl32(a3, 12) + rotl32(a4, 18)
}

///|
/// Initializes the four XXH32 lane accumulators from `seed` (step 1).
fn xxh32_init_accs(accs : FixedArray[UInt32], seed : UInt32) -> Unit {
  accs[0] = seed + prime32_1 + prime32_2
  accs[1] = seed + prime32_2
  accs[2] = seed
  accs[3] = seed - prime32_1
}

///|
/// Processes `len` tail bytes starting at absolute byte offset `start` in `data`
/// using XXH32 step 5 and returns the avalanched digest (`XXH32_finalize`).
///
/// `len` is masked to its low 4 bits like upstream `XXH32_finalize`. The caller
/// guarantees `start >= 0` and `start + (len & 15) <= data.length()`.
fn xxh32_finalize(
  h_in : UInt32,
  data : Bytes,
  start : Int32,
  len : Int32,
) -> UInt32 {
  let n = len & 15
  let end = start + n
  let mut h = h_in
  let mut pos = start
  while end - pos >= 4 {
    h = rotl32(h + data.unsafe_read_uint32_le(pos) * prime32_3, 17) * prime32_4
    pos = pos + 4
  }
  while pos < end {
    h = rotl32(h + data.unsafe_get(pos).to_uint() * prime32_5, 11) * prime32_1
    pos = pos + 1
  }
  xxh32_avalanche(h)
}

///|
/// Consumes full 16-byte stripes from `data[start]` with scalar lane rounds.
///
/// Reads `start .. start + len` (which must lie inside `data`) and leaves at most
/// 15 trailing bytes unconsumed. Updates `acc` (four elements) in place and
/// returns the number of bytes consumed (a multiple of 16).
fn xxh32_stripes_scalar(
  data : Bytes,
  start : Int32,
  len : Int32,
  acc : FixedArray[UInt32],
) -> Int32 {
  let limit = start + len - len % XXH32_STRIPE_BYTES
  let mut a1 = acc[0]
  let mut a2 = acc[1]
  let mut a3 = acc[2]
  let mut a4 = acc[3]
  let mut pos = start
  while pos < limit {
    a1 = xxh32_round(a1, data.unsafe_read_uint32_le(pos))
    a2 = xxh32_round(a2, data.unsafe_read_uint32_le(pos + 4))
    a3 = xxh32_round(a3, data.unsafe_read_uint32_le(pos + 8))
    a4 = xxh32_round(a4, data.unsafe_read_uint32_le(pos + 12))
    pos = pos + 16
  }
  acc[0] = a1
  acc[1] = a2
  acc[2] = a3
  acc[3] = a4
  pos - start
}

///|
/// One-shot scalar XXH32 (`XXH32_endian_align` with unaligned LE word loads).
fn xxh32_scalar(data : BytesView, seed : UInt32) -> UInt32 {
  let buffer = data.data()
  let base = data.start_offset()
  let len = data.length()
  if len >= XXH32_STRIPE_BYTES {
    let limit = base + len - len % XXH32_STRIPE_BYTES
    let mut pos = base
    let mut a1 = seed + prime32_1 + prime32_2
    let mut a2 = seed + prime32_2
    let mut a3 = seed
    let mut a4 = seed - prime32_1
    while pos < limit {
      a1 = xxh32_round(a1, buffer.unsafe_read_uint32_le(pos))
      a2 = xxh32_round(a2, buffer.unsafe_read_uint32_le(pos + 4))
      a3 = xxh32_round(a3, buffer.unsafe_read_uint32_le(pos + 8))
      a4 = xxh32_round(a4, buffer.unsafe_read_uint32_le(pos + 12))
      pos = pos + 16
    }
    let merged = xxh32_merge_accs(a1, a2, a3, a4)
    xxh32_finalize(merged + len.reinterpret_as_uint(), buffer, pos, len & 15)
  } else {
    xxh32_finalize(
      seed + prime32_5 + len.reinterpret_as_uint(),
      buffer,
      base,
      len & 15,
    )
  }
}

///|
/// Applies `XXH64_round`: adds `input * PRIME64_2`, rotates left 31, multiplies by `PRIME64_1`.
#inline
fn xxh64_round(acc : UInt64, input : UInt64) -> UInt64 {
  rotl64(acc + input * prime64_2, 31) * prime64_1
}

///|
/// Applies `XXH64_mergeRound` to fold lane `val` into `acc`.
#inline
fn xxh64_merge_round(acc : UInt64, val : UInt64) -> UInt64 {
  (acc ^ xxh64_round(0UL, val)) * prime64_1 + prime64_4
}

///|
/// Applies the step 6 XXH64 avalanche bit mixer to `hash`.
#inline
fn xxh64_avalanche(hash : UInt64) -> UInt64 {
  let h = hash ^ (hash >> 33)
  let h = h * prime64_2
  let h = h ^ (h >> 29)
  let h = h * prime64_3
  h ^ (h >> 32)
}

///|
/// Merges four XXH64 lane accumulators using step 3 convergence and merge rounds.
#inline
fn xxh64_merge_accs(
  a1 : UInt64,
  a2 : UInt64,
  a3 : UInt64,
  a4 : UInt64,
) -> UInt64 {
  let h = rotl64(a1, 1) + rotl64(a2, 7) + rotl64(a3, 12) + rotl64(a4, 18)
  let h = xxh64_merge_round(h, a1)
  let h = xxh64_merge_round(h, a2)
  let h = xxh64_merge_round(h, a3)
  xxh64_merge_round(h, a4)
}

///|
/// Initializes the four XXH64 lane accumulators from `seed` (step 1).
fn xxh64_init_accs(accs : FixedArray[UInt64], seed : UInt64) -> Unit {
  accs[0] = seed + prime64_1 + prime64_2
  accs[1] = seed + prime64_2
  accs[2] = seed
  accs[3] = seed - prime64_1
}

///|
/// Processes `len` tail bytes starting at absolute byte offset `start` in `data`
/// using XXH64 step 5 and returns the avalanched digest (`XXH64_finalize`).
///
/// `len` is masked to its low 5 bits like upstream `XXH64_finalize`. The caller
/// guarantees `start >= 0` and `start + (len & 31) <= data.length()`.
fn xxh64_finalize(
  h_in : UInt64,
  data : Bytes,
  start : Int32,
  len : Int32,
) -> UInt64 {
  let n = len & 31
  let end = start + n
  let mut h = h_in
  let mut pos = start
  while end - pos >= 8 {
    h = h ^ xxh64_round(0UL, data.unsafe_read_uint64_le(pos))
    h = rotl64(h, 27) * prime64_1 + prime64_4
    pos = pos + 8
  }
  if end - pos >= 4 {
    h = h ^ (data.unsafe_read_uint32_le(pos).to_uint64() * prime64_1)
    h = rotl64(h, 23) * prime64_2 + prime64_3
    pos = pos + 4
  }
  while pos < end {
    h = h ^ (data.unsafe_get(pos).to_uint64() * prime64_5)
    h = rotl64(h, 11) * prime64_1
    pos = pos + 1
  }
  xxh64_avalanche(h)
}

///|
/// Consumes full 32-byte stripes from `data[start]` with scalar lane rounds.
///
/// Reads `start .. start + len` (which must lie inside `data`) and leaves at most
/// 31 trailing bytes unconsumed. Updates `acc` (four elements) in place and
/// returns the number of bytes consumed (a multiple of 32).
fn xxh64_stripes_scalar(
  data : Bytes,
  start : Int32,
  len : Int32,
  acc : FixedArray[UInt64],
) -> Int32 {
  let limit = start + len - len % XXH64_STRIPE_BYTES
  let mut a1 = acc[0]
  let mut a2 = acc[1]
  let mut a3 = acc[2]
  let mut a4 = acc[3]
  let mut pos = start
  while pos < limit {
    a1 = xxh64_round(a1, data.unsafe_read_uint64_le(pos))
    a2 = xxh64_round(a2, data.unsafe_read_uint64_le(pos + 8))
    a3 = xxh64_round(a3, data.unsafe_read_uint64_le(pos + 16))
    a4 = xxh64_round(a4, data.unsafe_read_uint64_le(pos + 24))
    pos = pos + 32
  }
  acc[0] = a1
  acc[1] = a2
  acc[2] = a3
  acc[3] = a4
  pos - start
}

///|
/// One-shot scalar XXH64 (`XXH64_endian_align` with unaligned LE word loads).
fn xxh64_scalar(data : BytesView, seed : UInt64) -> UInt64 {
  let buffer = data.data()
  let base = data.start_offset()
  let len = data.length()
  if len >= XXH64_STRIPE_BYTES {
    let limit = base + len - len % XXH64_STRIPE_BYTES
    let mut pos = base
    let mut a1 = seed + prime64_1 + prime64_2
    let mut a2 = seed + prime64_2
    let mut a3 = seed
    let mut a4 = seed - prime64_1
    while pos < limit {
      a1 = xxh64_round(a1, buffer.unsafe_read_uint64_le(pos))
      a2 = xxh64_round(a2, buffer.unsafe_read_uint64_le(pos + 8))
      a3 = xxh64_round(a3, buffer.unsafe_read_uint64_le(pos + 16))
      a4 = xxh64_round(a4, buffer.unsafe_read_uint64_le(pos + 24))
      pos = pos + 32
    }
    let merged = xxh64_merge_accs(a1, a2, a3, a4)
    xxh64_finalize(merged + len.to_uint64(), buffer, pos, len & 31)
  } else {
    xxh64_finalize(seed + prime64_5 + len.to_uint64(), buffer, base, len & 31)
  }
}
