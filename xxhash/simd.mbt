///|
/// Vectorized `XXH32_round` applying the lane round to four 32-bit accumulators
/// in parallel (`p1` and `p2` hold `PRIME32_1` and `PRIME32_2` in every lane).
#cfg(any(target="native", target="wasm"))
#inline
fn xxh32_round_simd(acc : V128, input : V128, p1 : V128, p2 : V128) -> V128 {
  let mixed = @simd.i32x4_add(acc, @simd.i32x4_mul(input, p2))
  let rotated = @simd.v128_or_(
    @simd.i32x4_shl(mixed, 13),
    @simd.i32x4_shr_u(mixed, 19),
  )
  @simd.i32x4_mul(rotated, p1)
}

///|
/// Consumes full 16-byte stripes with an `i32x4` accumulator vector.
///
/// Contract matches `xxh32_stripes_scalar`: reads `start .. start + len` within
/// `data` (every 16-byte load stays inside that range), leaves `< 16` trailing
/// bytes unconsumed, updates the four lanes of `acc` in place, and returns the
/// number of bytes consumed. Two stripes are unrolled per loop iteration to cut
/// loop overhead while applying stripes sequentially to the same accumulators.
#cfg(any(target="native", target="wasm"))
fn xxh32_stripes_simd(
  data : Bytes,
  start : Int32,
  len : Int32,
  acc : FixedArray[UInt32],
) -> Int32 {
  let limit = start + len - len % XXH32_STRIPE_BYTES
  let p2 = @simd.i32x4_splat(prime32_2)
  let p1 = @simd.i32x4_splat(prime32_1)
  let mut v = @simd.i32x4_const(acc[0], acc[1], acc[2], acc[3])
  let mut pos = start
  while limit - pos >= 32 {
    let block0 = data.unsafe_extract_v128_aligned(pos)
    let block1 = data.unsafe_extract_v128_aligned(pos + 16)
    v = xxh32_round_simd(v, block0, p1, p2)
    v = xxh32_round_simd(v, block1, p1, p2)
    pos = pos + 32
  }
  if pos < limit {
    v = xxh32_round_simd(v, data.unsafe_extract_v128_aligned(pos), p1, p2)
    pos = pos + 16
  }
  acc[0] = @simd.i32x4_extract_lane(v, 0)
  acc[1] = @simd.i32x4_extract_lane(v, 1)
  acc[2] = @simd.i32x4_extract_lane(v, 2)
  acc[3] = @simd.i32x4_extract_lane(v, 3)
  pos - start
}

///|
/// One-shot XXH32 vector stripe kernel over `data` with scalar tail finalization.
///
/// Handles every input length (`< 16` bytes uses the scalar short path) and
/// never reads outside the view's half-open byte range.
#cfg(any(target="native", target="wasm"))
fn xxh32_vector(data : BytesView, seed : UInt32) -> UInt32 {
  let len = data.length()
  if len < XXH32_STRIPE_BYTES {
    return xxh32_scalar(data, seed)
  }
  let buffer = data.data()
  let base = data.start_offset()
  let limit = base + len - len % XXH32_STRIPE_BYTES
  let p2 = @simd.i32x4_splat(prime32_2)
  let p1 = @simd.i32x4_splat(prime32_1)
  let mut acc = @simd.i32x4_const(
    seed + prime32_1 + prime32_2,
    seed + prime32_2,
    seed,
    seed - prime32_1,
  )
  let mut pos = base
  while limit - pos >= 32 {
    let block0 = buffer.unsafe_extract_v128_aligned(pos)
    let block1 = buffer.unsafe_extract_v128_aligned(pos + 16)
    acc = xxh32_round_simd(acc, block0, p1, p2)
    acc = xxh32_round_simd(acc, block1, p1, p2)
    pos = pos + 32
  }
  if pos < limit {
    acc = xxh32_round_simd(acc, buffer.unsafe_extract_v128_aligned(pos), p1, p2)
    pos = pos + 16
  }
  let merged = xxh32_merge_accs(
    @simd.i32x4_extract_lane(acc, 0),
    @simd.i32x4_extract_lane(acc, 1),
    @simd.i32x4_extract_lane(acc, 2),
    @simd.i32x4_extract_lane(acc, 3),
  )
  xxh32_finalize(merged + len.reinterpret_as_uint(), buffer, pos, len & 15)
}

///|
/// Vectorized `XXH64_round` over an `i64x2` pair of 64-bit accumulators
/// (`p1` and `p2` hold `PRIME64_1` and `PRIME64_2` in both lanes).
#cfg(any(target="native", target="wasm"))
#inline
fn xxh64_round_simd(acc : V128, input : V128, p1 : V128, p2 : V128) -> V128 {
  let mixed = @simd.i64x2_add(acc, @simd.i64x2_mul(input, p2))
  let rotated = @simd.v128_or_(
    @simd.i64x2_shl(mixed, 31),
    @simd.i64x2_shr_u(mixed, 33),
  )
  @simd.i64x2_mul(rotated, p1)
}

///|
/// Consumes full 32-byte stripes with two `i64x2` accumulator vectors
/// (`acc_lo` holds lanes 0 and 1, `acc_hi` holds lanes 2 and 3).
///
/// Contract matches `xxh64_stripes_scalar`: reads `start .. start + len` within
/// `data` (both 16-byte loads per stripe stay inside that range), leaves `< 32`
/// trailing bytes unconsumed, updates the four lanes of `acc` in place, and
/// returns the number of bytes consumed.
#cfg(any(target="native", target="wasm"))
fn xxh64_stripes_simd(
  data : Bytes,
  start : Int32,
  len : Int32,
  acc : FixedArray[UInt64],
) -> Int32 {
  let limit = start + len - len % XXH64_STRIPE_BYTES
  let p2 = @simd.i64x2_splat(prime64_2)
  let p1 = @simd.i64x2_splat(prime64_1)
  let mut lo = @simd.i64x2_const(acc[0], acc[1])
  let mut hi = @simd.i64x2_const(acc[2], acc[3])
  let mut pos = start
  while pos < limit {
    let in0 = data.unsafe_extract_v128_aligned(pos)
    let in1 = data.unsafe_extract_v128_aligned(pos + 16)
    lo = xxh64_round_simd(lo, in0, p1, p2)
    hi = xxh64_round_simd(hi, in1, p1, p2)
    pos = pos + 32
  }
  acc[0] = @simd.i64x2_extract_lane(lo, 0)
  acc[1] = @simd.i64x2_extract_lane(lo, 1)
  acc[2] = @simd.i64x2_extract_lane(hi, 0)
  acc[3] = @simd.i64x2_extract_lane(hi, 1)
  pos - start
}

///|
/// One-shot XXH64 vector stripe kernel over `data` with scalar tail finalization.
///
/// Handles every input length (`< 32` bytes uses the scalar short path) and
/// never reads outside the view's half-open byte range.
#cfg(any(target="native", target="wasm"))
fn xxh64_vector(data : BytesView, seed : UInt64) -> UInt64 {
  let len = data.length()
  if len < XXH64_STRIPE_BYTES {
    return xxh64_scalar(data, seed)
  }
  let buffer = data.data()
  let base = data.start_offset()
  let limit = base + len - len % XXH64_STRIPE_BYTES
  let p2 = @simd.i64x2_splat(prime64_2)
  let p1 = @simd.i64x2_splat(prime64_1)
  let mut lo = @simd.i64x2_const(seed + prime64_1 + prime64_2, seed + prime64_2)
  let mut hi = @simd.i64x2_const(seed, seed - prime64_1)
  let mut pos = base
  while pos < limit {
    let in0 = buffer.unsafe_extract_v128_aligned(pos)
    let in1 = buffer.unsafe_extract_v128_aligned(pos + 16)
    lo = xxh64_round_simd(lo, in0, p1, p2)
    hi = xxh64_round_simd(hi, in1, p1, p2)
    pos = pos + 32
  }
  let merged = xxh64_merge_accs(
    @simd.i64x2_extract_lane(lo, 0),
    @simd.i64x2_extract_lane(lo, 1),
    @simd.i64x2_extract_lane(hi, 0),
    @simd.i64x2_extract_lane(hi, 1),
  )
  xxh64_finalize(merged + len.to_uint64(), buffer, pos, len & 31)
}
