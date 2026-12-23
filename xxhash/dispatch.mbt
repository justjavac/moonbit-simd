///|
/// Measured master switch for 128-bit vector stripe kernels on `native` and `wasm`.
///
/// `false` on this toolchain (`moon 0.1.20261221`, `moonc v1.0.0-rc3`):
/// - On native x64 (MSVC, SSE2 baseline), `i32x4_mul` is emulated with two
///   `pmuludq` plus shuffles and `i64x2_mul` with three `pmuludq` plus cross-term
///   shifts/adds, and vector rotates use variable-count shifts. Both vector
///   kernels serialize four lanes onto one/two vector dependency chains, which
///   measured slower than four parallel scalar `imul`/`ror` chains on 4 KiB and
///   1 MiB inputs (XXH32 ~1.3x slower, XXH64 ~1.8–2x slower). This matches
///   upstream `xxhash.h`'s own compiler guards disabling vectorization of
///   `XXH32_round` and `XXH64_round`.
/// - On linear-memory Wasm (SIMD128 in Node.js), `i64x2` lacks hardware multiply
///   and vector XXH32's single dependency chain also measured slower than four
///   scalar chains on medium/bulk inputs.
///
/// Setting this to `true` re-enables vector stripes for `simd=true` requests on
/// `native`/`wasm` (above one stripe of input); `simd=false` always uses scalar
/// lanes. The vector kernels are compiled and parity-tested on `native`/`wasm`
/// regardless of this setting (see `xxhash_wbtest.mbt`).
#cfg(any(target="native", target="wasm"))
let vector_stripes_enabled : Bool = false

///|
/// Dispatches one-shot XXH32 on `native` and `wasm` under measured policy.
#cfg(any(target="native", target="wasm"))
fn xxh32_dispatch(data : BytesView, seed : UInt32, simd : Bool) -> UInt32 {
  if simd && vector_stripes_enabled && data.length() >= XXH32_STRIPE_BYTES {
    xxh32_vector(data, seed)
  } else {
    xxh32_scalar(data, seed)
  }
}

///|
/// Dispatches one-shot XXH32 on `wasm-gc` and `js` using scalar lanes.
#cfg(not(any(target="native", target="wasm")))
fn xxh32_dispatch(data : BytesView, seed : UInt32, _simd : Bool) -> UInt32 {
  xxh32_scalar(data, seed)
}

///|
/// Dispatches streaming XXH32 stripe consumption on `native` and `wasm`.
#cfg(any(target="native", target="wasm"))
fn xxh32_consume_dispatch(
  data : Bytes,
  start : Int32,
  len : Int32,
  simd : Bool,
  acc : FixedArray[UInt32],
) -> Int32 {
  if simd && vector_stripes_enabled && len >= XXH32_STRIPE_BYTES {
    xxh32_stripes_simd(data, start, len, acc)
  } else {
    xxh32_stripes_scalar(data, start, len, acc)
  }
}

///|
/// Dispatches streaming XXH32 stripe consumption on `wasm-gc` and `js`.
#cfg(not(any(target="native", target="wasm")))
fn xxh32_consume_dispatch(
  data : Bytes,
  start : Int32,
  len : Int32,
  _simd : Bool,
  acc : FixedArray[UInt32],
) -> Int32 {
  xxh32_stripes_scalar(data, start, len, acc)
}

///|
/// Dispatches one-shot XXH64 on `native` and `wasm` under measured policy.
#cfg(any(target="native", target="wasm"))
fn xxh64_dispatch(data : BytesView, seed : UInt64, simd : Bool) -> UInt64 {
  if simd && vector_stripes_enabled && data.length() >= XXH64_STRIPE_BYTES {
    xxh64_vector(data, seed)
  } else {
    xxh64_scalar(data, seed)
  }
}

///|
/// Dispatches one-shot XXH64 on `wasm-gc` and `js` using scalar lanes.
#cfg(not(any(target="native", target="wasm")))
fn xxh64_dispatch(data : BytesView, seed : UInt64, _simd : Bool) -> UInt64 {
  xxh64_scalar(data, seed)
}

///|
/// Dispatches streaming XXH64 stripe consumption on `native` and `wasm`.
#cfg(any(target="native", target="wasm"))
fn xxh64_consume_dispatch(
  data : Bytes,
  start : Int32,
  len : Int32,
  simd : Bool,
  acc : FixedArray[UInt64],
) -> Int32 {
  if simd && vector_stripes_enabled && len >= XXH64_STRIPE_BYTES {
    xxh64_stripes_simd(data, start, len, acc)
  } else {
    xxh64_stripes_scalar(data, start, len, acc)
  }
}

///|
/// Dispatches streaming XXH64 stripe consumption on `wasm-gc` and `js`.
#cfg(not(any(target="native", target="wasm")))
fn xxh64_consume_dispatch(
  data : Bytes,
  start : Int32,
  len : Int32,
  _simd : Bool,
  acc : FixedArray[UInt64],
) -> Int32 {
  xxh64_stripes_scalar(data, start, len, acc)
}
