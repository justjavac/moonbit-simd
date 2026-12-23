///|
/// Minimum length for SIMD `V128` networks on linear-memory Wasm (`Int32`).
/// Wasm native `i8x16.shuffle` and `i32x4.min_s`/`max_s` make 16-element blocks
/// profitable from 16 elements (measured `b16` network beats insertion sort).
const SIMD_MIN_I32_WASM : Int32 = 16

///|
/// Minimum length for SIMD `V128` networks on linear-memory Wasm (`UInt32`).
const SIMD_MIN_U32_WASM : Int32 = 16

///|
/// Upper bound for Wasm 16-element block tier.
const TIER1_MAX_WASM : Int32 = 32

///|
/// Upper bound for Wasm 32-element block tier.
const TIER2_MAX_WASM : Int32 = 64

///|
/// Upper bound for Wasm 64-element block tier.
const TIER3_MAX_WASM : Int32 = 128

///|
/// Linear-memory Wasm `sort` dispatch: `simd=false` uses scalar merge sort;
/// `simd=true` uses Wasm SIMD `V128` networks in block tiers `16` on `[16, 32)`,
/// `32` on `[32, 64)`, `64` on `[64, 128)`, and `128` on `>= 128`, with
/// sample-adaptive bottom-up merge and scalar insertion tail/precheck.
fn sort_i32_dispatch(data : Array[Int32], simd : Bool) -> Unit {
  if simd && data.length() >= SIMD_MIN_I32_WASM {
    simd_sort_i32_vec(
      data,
      SIMD_MIN_I32_WASM,
      TIER1_MAX_WASM,
      TIER2_MAX_WASM,
      TIER3_MAX_WASM,
      16,
      32,
      64,
      128,
    )
  } else {
    scalar_sort_i32(data)
  }
}

///|
/// Linear-memory Wasm `sort_u32` dispatch for `simd` flag (`UInt32` order).
fn sort_u32_dispatch(data : Array[UInt32], simd : Bool) -> Unit {
  if simd && data.length() >= SIMD_MIN_U32_WASM {
    simd_sort_u32_vec(
      data,
      SIMD_MIN_U32_WASM,
      TIER1_MAX_WASM,
      TIER2_MAX_WASM,
      TIER3_MAX_WASM,
      16,
      32,
      64,
      128,
    )
  } else {
    scalar_sort_u32(data)
  }
}
