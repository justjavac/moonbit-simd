///|
/// Compresses one 128-byte block into `h` using `V128` SIMD when `simd` is true
/// on native or linear-memory Wasm, and scalar `UInt64` otherwise.
///
/// `b` is borrowed read-only and `b[off..off + 128]` must lie inside `b`.
/// `(t0, t1)` is the current 128-bit byte counter for this block and `last`
/// selects the final-block flag (`f0`). Both paths compute identical BLAKE2b.
#cfg(any(target="native", target="wasm"))
fn compress_block_dispatch(
  h : FixedArray[UInt64],
  b : Bytes,
  off : Int32,
  t0 : UInt64,
  t1 : UInt64,
  last : Bool,
  simd : Bool,
) -> Unit {
  if simd {
    compress_block_simd(h, bytes_as_fixedarray(b), off, t0, t1, last)
  } else {
    compress_block_scalar(h, b, off, t0, t1, last)
  }
}

///|
/// Compresses one block with the scalar kernel on Wasm GC (`simd` unused).
#cfg(target="wasm-gc")
fn compress_block_dispatch(
  h : FixedArray[UInt64],
  b : Bytes,
  off : Int32,
  t0 : UInt64,
  t1 : UInt64,
  last : Bool,
  simd : Bool,
) -> Unit {
  let _ = simd
  compress_block_scalar(h, b, off, t0, t1, last)
}

///|
/// Compresses one block with the scalar kernel on JavaScript (`simd` unused).
#cfg(target="js")
fn compress_block_dispatch(
  h : FixedArray[UInt64],
  b : Bytes,
  off : Int32,
  t0 : UInt64,
  t1 : UInt64,
  last : Bool,
  simd : Bool,
) -> Unit {
  let _ = simd
  compress_block_scalar(h, b, off, t0, t1, last)
}
