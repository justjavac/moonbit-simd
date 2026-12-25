///|
/// Dispatches one BlockMix to the V128 SIMD kernel or scalar kernel on `native`
/// and linear-memory `wasm` according to `use_simd` (`simd` request flag).
#cfg(any(target="native", target="wasm"))
fn block_mix_dispatch(
  input : FixedArray[Byte],
  output : FixedArray[Byte],
  r : Int32,
  use_simd : Bool,
  pack_buf : FixedArray[Byte],
  perm_buf : FixedArray[Byte],
  salsa_scratch : FixedArray[UInt32],
) -> Unit {
  if use_simd {
    block_mix_simd(input, output, r, pack_buf, perm_buf)
  } else {
    block_mix_scalar(input, output, r, salsa_scratch)
  }
}

///|
/// Dispatches one BlockMix to the scalar kernel on `wasm-gc` and `js`, where
/// `simd=true` explicitly falls back to the scalar `UInt32` BlockMix kernel.
#cfg(not(any(target="native", target="wasm")))
fn block_mix_dispatch(
  input : FixedArray[Byte],
  output : FixedArray[Byte],
  r : Int32,
  use_simd : Bool,
  pack_buf : FixedArray[Byte],
  perm_buf : FixedArray[Byte],
  salsa_scratch : FixedArray[UInt32],
) -> Unit {
  let _ = use_simd
  let _ = pack_buf
  let _ = perm_buf
  block_mix_scalar(input, output, r, salsa_scratch)
}

///|
/// Executes RFC 7914 `ROMix` (`SMix`) in place on the `block_bytes`-byte slice
/// `b[chain_off..chain_off + block_bytes]`, where `block_bytes = 128 * r` and `n`
/// is a power of two `>= 2`.
///
/// Canonical RFC 7914 layout is kept throughout `b` and the arena `v`, so scalar
/// and SIMD runs share the exact same `ROMix` loop and `Integerify` indexing:
/// - First pass (`j` in `0..<n`): `V[j] = X; X = BlockMix(X)` using ping-pong
///   references between caller scratch arrays `x_buf` and `t_buf` (reference swaps
///   only, no array copies beyond `V[j] = X`).
/// - Second pass (`n` iterations): `j_int = Integerify(X) mod N` where
///   `Integerify(X)` is the little-endian integer of the last 64-byte sub-block.
///   Because `N` is a power of two and `n` fits positive `Int32`, reduction mod `N`
///   depends only on the low `log2(N)` bits and equals
///   `lo_u32_le(X[last_64]) & (N - 1)` (`mask_u` has no bits above `n - 1`, so the
///   result is always in `0..<n` and `.to_int()` is non-negative and exact on all
///   backends including JS without `BigInt`). Then `T = X xor V[j_int]` into
///   `t_alt` and `X = BlockMix(T)` directly back into `x_cur`.
///
/// Preconditions (all guaranteed by `key` and whitebox callers):
/// `0 <= chain_off` and `chain_off + block_bytes <= b.length()`,
/// `block_bytes = 128 * r` with `r >= 1`, `n >= 2` and `(n & (n - 1)) == 0`,
/// `v.length() >= n * block_bytes`, `x_buf.length() >= block_bytes`,
/// `t_buf.length() >= block_bytes`, `pack_buf.length() >= 64`,
/// `perm_buf.length() >= 32`, `salsa_scratch.length() >= 16`, and all arrays
/// `b`, `v`, `x_buf`, `t_buf`, `pack_buf`, `perm_buf` are pairwise disjoint.
/// Performs zero heap allocations across the entire ROMix call.
fn romix_chain(
  b : FixedArray[Byte],
  chain_off : Int32,
  v : FixedArray[Byte],
  x_buf : FixedArray[Byte],
  t_buf : FixedArray[Byte],
  block_bytes : Int32,
  n : Int32,
  r : Int32,
  use_simd : Bool,
  pack_buf : FixedArray[Byte],
  perm_buf : FixedArray[Byte],
  salsa_scratch : FixedArray[UInt32],
) -> Unit {
  FixedArray::unsafe_blit(x_buf, 0, b, chain_off, block_bytes)
  let mut x_cur = x_buf
  let mut t_alt = t_buf
  for j in 0..<n {
    FixedArray::unsafe_blit(v, j * block_bytes, x_cur, 0, block_bytes)
    block_mix_dispatch(
      x_cur, t_alt, r, use_simd, pack_buf, perm_buf, salsa_scratch,
    )
    let tmp = x_cur
    x_cur = t_alt
    t_alt = tmp
  }
  let words = block_bytes / 4
  let last_off = block_bytes - 64
  let mask_u = (n - 1).reinterpret_as_uint()
  let x_bytes : Bytes = x_cur.unsafe_reinterpret_as_bytes()
  let v_bytes : Bytes = v.unsafe_reinterpret_as_bytes()
  for _ in 0..<n {
    let j = (x_bytes.unsafe_read_uint32_le(last_off) & mask_u).reinterpret_as_int()
    let v_off = j * block_bytes
    for k in 0..<words {
      t_alt.unsafe_write_uint32_le(
        k * 4,
        x_bytes.unsafe_read_uint32_le(k * 4) ^
        v_bytes.unsafe_read_uint32_le(v_off + k * 4),
      )
    }
    block_mix_dispatch(
      t_alt, x_cur, r, use_simd, pack_buf, perm_buf, salsa_scratch,
    )
  }
  FixedArray::unsafe_blit(b, chain_off, x_cur, 0, block_bytes)
}
