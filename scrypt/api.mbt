///|
/// Derives a fresh scrypt key (RFC 7914 section 6, PBKDF2-HMAC-SHA256 with `c = 1`
/// before and after `ROMix`, and Salsa20/8 `BlockMix`).
///
/// Parameters:
/// - `password`: password bytes (any length, including 0; borrowed read-only and
///   never mutated or retained). Keys longer than 64 bytes are hashed with SHA-256
///   inside HMAC per RFC 2104.
/// - `salt`: salt bytes (any length, including 0 per RFC 7914; borrowed read-only
///   and never mutated or retained). For password storage, supply a random salt
///   of at least 16 bytes and keep it alongside the derived key.
/// - `n`: CPU/memory cost parameter `N` (default `1024`); must be a power of two
///   `>= 2` (`n & (n - 1) == 0`). Per-chain `ROMix` arena size is `128 * n * r` bytes.
/// - `r`: block-size multiplier (default `8`); must be `>= 1`.
/// - `p`: parallelization parameter (default `1`); must be `>= 1`. The `p`
///   independent ROMix chains are executed sequentially in this one-shot call
///   (matching upstream default non-`parallel` RustCrypto and mooncrypt).
/// - `out_len`: derived key length in bytes (default `32`).
/// - `simd`: vectorization preference (default `true`). On `native` and
///   linear-memory `wasm`, `simd=true` runs the four-vector `V128` (`i32x4`)
///   Salsa20/8 BlockMix kernel for every BlockMix of every chain (`r >= 1`), and
///   `simd=false` always runs the scalar `UInt32` Salsa20/8 BlockMix kernel. On
///   `wasm-gc` and `js`, `simd=true` falls back to the scalar kernel. All modes
///   and backends produce byte-identical keys.
///
/// Returns a freshly allocated `Bytes` of exact length `out_len` that never
/// aliases `password` or `salt` (two calls never satisfy `physical_equal`).
///
/// Errors (`ScryptError`, checked in the exact order below before allocating
/// any memory or reading any byte of `password` or `salt`, with `Int64` or
/// integer-division bounds so extreme inputs never overflow):
/// 1. `InvalidN(n~)` if `n < 2` or `(n & (n - 1)) != 0`.
/// 2. `InvalidR(r~)` if `r < 1`, `r > 16777216`, or `128 * n * r > 67108864`
///    (per-chain 64 MiB arena cap; also guarantees `128 * r <= 33554432` so all
///    block and arena `Int32` byte lengths fit without wrap).
/// 3. `InvalidP(p~)` if `p < 1`, `128 * r * p >= 2^30` (`r * p >= 8388608`, the
///    RFC/RustCrypto/mooncrypt counter bound), or `128 * r * p > 16777216`
///    (16 MiB initial `B` cap, which implies `r * p <= 131072`).
/// 4. `InvalidKeyLength(length~)` if `out_len < 1` or `out_len > 16777216`
///    (16 MiB output cap).
///
/// Note: scrypt is memory-hard by design and side-channel timing depends on `N`
/// and memory access patterns; compare derived keys in constant time when used
/// for password verification, and never reuse a derived key as a one-time pad.
///
/// ```mbt check
/// test {
///   let expected = b"\xae\xc6\xb7\x48\x3e\xd2\x6e\x08\x80\x2b\x41\xf4\x03\x20\x86\xa0\xe8\x86\xbe\x7a\xc4\x8f\xcf\xd9\x2f\xf0\xce\xf8\x10\x97\x52\xf4"
///   let dk = try! @scrypt.key(b"password", b"NaCl", n=16, r=1, p=1, out_len=32)
///   assert_eq(dk, expected)
///   assert_eq(
///     try! @scrypt.key(
///       b"password",
///       b"NaCl",
///       n=16,
///       r=1,
///       p=1,
///       out_len=32,
///       simd=false,
///     ),
///     expected,
///   )
/// }
/// ```
///
/// ```mbt check
/// test {
///   let a = try! @scrypt.key(b"password", b"NaCl", n=16, r=1, p=1, out_len=32)
///   let b = try! @scrypt.key(b"password", b"NaCl", n=16, r=1, p=1, out_len=32)
///   assert_eq(a, b)
///   assert_true(!physical_equal(a, b))
///   let caught : @scrypt.ScryptError? = try
///     ignore(@scrypt.key(b"password", b"NaCl", n=100))
///   catch {
///     err => Some(err)
///   } noraise {
///     _ => None
///   }
///   assert_eq(caught, Some(@scrypt.InvalidN(n=100)))
/// }
/// ```
pub fn key(
  password : BytesView,
  salt : BytesView,
  n~ : Int32 = 1024,
  r~ : Int32 = 8,
  p~ : Int32 = 1,
  out_len~ : Int32 = 32,
  simd~ : Bool = true,
) -> Bytes raise ScryptError {
  if n < 2 || (n & (n - 1)) != 0 {
    raise InvalidN(n~)
  }
  let n64 = n.to_int64()
  let r64 = r.to_int64()
  if r < 1 || r64 > max_r_value {
    raise InvalidR(r~)
  }
  // Division form avoids computing 128 * n * r before checking bounds. n >= 2
  // ensures 128L * n64 is in 256..2^37 (no Int64 overflow).
  let max_r_for_arena = max_arena_bytes / (128L * n64)
  if r64 > max_r_for_arena {
    raise InvalidR(r~)
  }
  if p < 1 {
    raise InvalidP(p~)
  }
  let max_rp_bytes = max_b_bytes / (128L * r64)
  let max_rp = if max_rp_bytes < max_rp_rfc { max_rp_bytes } else { max_rp_rfc }
  if p.to_int64() > max_rp {
    raise InvalidP(p~)
  }
  if out_len < 1 || out_len > max_out_len {
    raise InvalidKeyLength(length=out_len)
  }

  // Bounds proven from validation above (computed in Int64 then narrowed to Int):
  // block_bytes = 128*r <= max_arena_bytes / 2 = 33554432.
  // b_len = 128*r*p <= max_b_bytes = 16777216.
  // v_len = 128*n*r <= max_arena_bytes = 67108864.
  let block_bytes = (128L * r64).to_int()
  let b_len = (128L * r64 * p.to_int64()).to_int()
  let v_len = (block_bytes.to_int64() * n64).to_int()

  // PBKDF2-HMAC-SHA256(P, S, 1, 128*r*p) -> B (c = 1 per RFC 7914).
  let pads = hmac_pads_new(password)
  let st = sha256_stream_new()
  let b_fa = FixedArray::make(b_len, b'\x00')
  pbkdf2_sha256_into(pads, st, salt, 1, b_fa)

  // Sequential p ROMix chains sharing one arena and fixed scratch buffers.
  let v_arena = FixedArray::make(v_len, b'\x00')
  let x_buf = FixedArray::make(block_bytes, b'\x00')
  let t_buf = FixedArray::make(block_bytes, b'\x00')
  let salsa_scratch = FixedArray::make(16, 0U)
  let pack_buf = FixedArray::make(64, b'\x00')
  let perm_buf = FixedArray::make(32, b'\x00')
  for chain in 0..<p {
    romix_chain(
      b_fa,
      chain * block_bytes,
      v_arena,
      x_buf,
      t_buf,
      block_bytes,
      n,
      r,
      simd,
      pack_buf,
      perm_buf,
      salsa_scratch,
    )
  }

  // DK = PBKDF2-HMAC-SHA256(P, B, 1, out_len).
  let b_bytes : Bytes = b_fa.unsafe_reinterpret_as_bytes()
  let b_view : BytesView = b_bytes[:]
  let out_fa = FixedArray::make(out_len, b'\x00')
  pbkdf2_sha256_into(pads, st, b_view, 1, out_fa)
  out_fa.unsafe_reinterpret_as_bytes()
}
