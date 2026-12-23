// Adapted from RustCrypto chacha20 0.10.2 SIMD quarter-round rotations.
// See LICENSE for provenance and license terms.

///|
/// Rotates four 32-bit lanes left by 16 bits.
#cfg(any(target="native", target="wasm"))
#inline
fn vrotl16(x : V128) -> V128 {
  @simd.v128_xor(@simd.i32x4_shl(x, 16), @simd.i32x4_shr_u(x, 16))
}

///|
/// Rotates four 32-bit lanes left by 12 bits.
#cfg(any(target="native", target="wasm"))
#inline
fn vrotl12(x : V128) -> V128 {
  @simd.v128_xor(@simd.i32x4_shl(x, 12), @simd.i32x4_shr_u(x, 20))
}

///|
/// Rotates four 32-bit lanes left by 8 bits.
#cfg(any(target="native", target="wasm"))
#inline
fn vrotl8(x : V128) -> V128 {
  @simd.v128_xor(@simd.i32x4_shl(x, 8), @simd.i32x4_shr_u(x, 24))
}

///|
/// Rotates four 32-bit lanes left by 7 bits.
#cfg(any(target="native", target="wasm"))
#inline
fn vrotl7(x : V128) -> V128 {
  @simd.v128_xor(@simd.i32x4_shl(x, 7), @simd.i32x4_shr_u(x, 25))
}
