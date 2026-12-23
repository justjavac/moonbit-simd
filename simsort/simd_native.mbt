///|
/// Minimum length for SIMD `V128` networks on native (`Int32`): below 32
/// elements plain scalar insertion sort avoids network/merge crossover cost.
const SIMD_MIN_I32_NATIVE : Int32 = 32

///|
/// Minimum length for SIMD `V128` networks on native (`UInt32`).
const SIMD_MIN_U32_NATIVE : Int32 = 32

///|
/// Tier upper bound below which native small blocks of 32 elements are used.
const TIER1_MAX_NATIVE : Int32 = 64

///|
/// Tier upper bound below which native medium blocks of 64 elements are used.
const TIER2_MAX_NATIVE : Int32 = 128

///|
/// Tier upper bound for medium-large blocks before bulk 128-element blocks.
const TIER3_MAX_NATIVE : Int32 = 256

///|
/// Native `sort` dispatch for `simd` flag. `simd=false` always uses the pure
/// scalar merge sort. `simd=true` uses 128-bit `i32x4` block sorting networks
/// with sample-adaptive bottom-up merge from `SIMD_MIN_I32_NATIVE` elements and
/// scalar insertion sort below that. Measured tiers: `32` blocks on
/// `[32, 64)`, `64` blocks on `[64, 128)`, `128` blocks on `>= 128` (`b4` = `128`
/// on both upper tiers). Without SSSE3 enabled, native permutes avoid
/// `i8x16_shuffle`/`i8x16_swizzle` and use `i64x2` shifts plus register packing.
fn sort_i32_dispatch(data : Array[Int32], simd : Bool) -> Unit {
  if simd && data.length() >= SIMD_MIN_I32_NATIVE {
    simd_sort_i32_vec(
      data,
      SIMD_MIN_I32_NATIVE,
      TIER1_MAX_NATIVE,
      TIER2_MAX_NATIVE,
      TIER3_MAX_NATIVE,
      32,
      64,
      128,
      128,
    )
  } else {
    scalar_sort_i32(data)
  }
}

///|
/// Native `sort_u32` dispatch for `simd` flag (`UInt32` unsigned order).
fn sort_u32_dispatch(data : Array[UInt32], simd : Bool) -> Unit {
  if simd && data.length() >= SIMD_MIN_U32_NATIVE {
    simd_sort_u32_vec(
      data,
      SIMD_MIN_U32_NATIVE,
      TIER1_MAX_NATIVE,
      TIER2_MAX_NATIVE,
      TIER3_MAX_NATIVE,
      32,
      64,
      128,
      128,
    )
  } else {
    scalar_sort_u32(data)
  }
}
