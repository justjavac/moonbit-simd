///|
/// Derives PBKDF2 blocks for `nblocks = ceil(key_len / 32)` into `out` using the
/// selected backend/`simd` dispatch policy. `iter` and `key_len` are prevalidated.
#cfg(any(target="native", target="wasm"))
fn derive_blocks_dispatch(
  base : HmacBase,
  salt : BytesView,
  iter : Int32,
  key_len : Int32,
  simd : Bool,
  out : FixedArray[Byte],
) -> Unit {
  let nblocks = (key_len + 31) / 32
  if simd && nblocks >= 4 {
    let full_groups = nblocks / 4
    derive_simd_groups(base, salt, iter, full_groups, out, key_len)
    let tail_blocks = nblocks - full_groups * 4
    if tail_blocks > 0 {
      derive_range_scalar(
        base,
        salt,
        iter,
        full_groups * 4,
        tail_blocks,
        out,
        key_len,
      )
    }
  } else {
    derive_range_scalar(base, salt, iter, 0, nblocks, out, key_len)
  }
}

///|
/// Derives PBKDF2 blocks scalarly on `wasm-gc` and `js` (`simd` falls back to scalar).
#cfg(not(any(target="native", target="wasm")))
fn derive_blocks_dispatch(
  base : HmacBase,
  salt : BytesView,
  iter : Int32,
  key_len : Int32,
  simd : Bool,
  out : FixedArray[Byte],
) -> Unit {
  let _ = simd
  let nblocks = (key_len + 31) / 32
  derive_range_scalar(base, salt, iter, 0, nblocks, out, key_len)
}

///|
/// Derives `key_len` bytes with PBKDF2-HMAC-SHA256 (RFC 8018, PRF = HMAC-SHA256).
///
/// Algorithm contract (`hLen = 32`, SHA-256 block size `64` bytes):
///
/// - `DK = (T_1 || T_2 || ...)[:key_len]` where for 1-based block index `i`,
///   `T_i = U_1 ^ U_2 ^ ... ^ U_iter`, `U_1 = HMAC-SHA256(password, salt || BE32(i))`
///   (`BE32(i)` is the 4-byte big-endian block counter starting at 1), and
///   `U_j = HMAC-SHA256(password, U_{j-1})` (exact 32-byte message) for `j >= 2`.
/// - HMAC follows RFC 2104: keys longer than 64 bytes are first hashed with
///   SHA-256 (32-byte digest), shorter keys are zero-padded to 64 bytes, and
///   `ipad` (`0x36`) / `opad` (`0x5c`) chaining states after absorbing their
///   64-byte pad blocks are precomputed once per `key` call. `U_{j>=2}` inner and
///   outer hashes therefore each absorb exactly one fixed-padded 64-byte block
///   (`32` message bytes + `0x80` + zeros + bit length `768 = 0x300`) on top of
///   those precomputed states.
///
/// Parameters and return value:
///
/// - `password`: password view (any byte length including 0; any view offset).
///   Borrowed read-only during the call and never retained or mutated.
/// - `salt`: salt view (any byte length including 0; any view offset). Borrowed
///   read-only during the call and never retained or mutated. Empty salt and
///   empty password are valid inputs (caller's application security policy
///   governs minimum password/salt strength and recommended iteration count).
/// - `iter`: RFC 8018 iteration count `c` (number of PRF evaluations per block;
///   `iter = 1` means `T_i = U_1` only). Default `1000`.
/// - `key_len`: exact derived key byte length returned. Default `32`.
/// - `simd`: kernel selector (default `true`). On `native` and `wasm`, when
///   `simd=true` and `nblocks >= 4` (`key_len >= 97`), complete groups of 4 PBKDF2
///   block chains run simultaneously in `i32x4` lanes of portable `V128` and the
///   final `nblocks % 4` (`0..3`) blocks run on the scalar tail path (partial
///   last block bytes are truncated exactly to `key_len`). When `key_len <= 96`
///   (`nblocks < 4`), even `simd=true` uses the scalar loop directly to avoid
///   multi-lane setup overhead. On `wasm-gc` and `js`, `simd=true` falls back to
///   the scalar loop on every length. `simd=false` always uses scalar. All
///   settings and backends return bit-identical bytes.
///
/// Returns a freshly allocated `Bytes` of exact length `key_len` that never
/// aliases `password`, `salt`, or any other call's output.
///
/// Errors and validation order (checked before reading password/salt bytes or
/// allocating the output or HMAC state buffers):
///
/// 1. `iter < 1` raises `Pbkdf2Error::InvalidIterationCount(iter=iter)` (checked first).
/// 2. `key_len < 1` or `key_len > 16777216` (16 MiB cap) raises
///    `Pbkdf2Error::InvalidKeyLength(length=key_len)`. The 16 MiB cap bounds
///    allocation and keeps PBKDF2 block count `<= 524288`, well below the RFC
///    8018 `(2^32 - 1) * hLen` derived-key limit.
///
/// ```mbt check
/// test {
///   let dk = @pbkdf2.key(b"password", b"salt", iter=1, key_len=16)
///   assert_eq(dk.length(), 16)
///   assert_eq(
///     dk, b"\x12\x0f\xb6\xcf\xfc\xf8\xb3\x2c\x43\xe7\x22\x52\x56\xc4\xf8\x37",
///   )
///   assert_eq(
///     @pbkdf2.key(b"password", b"salt", iter=1, key_len=16, simd=false),
///     dk,
///   )
///   let dk2 = @pbkdf2.key(b"password", b"salt", iter=2, key_len=32)
///   assert_eq(
///     dk2, b"\xae\x4d\x0c\x95\xaf\x6b\x46\xd3\x2d\x0a\xdf\xf9\x28\xf0\x6d\xd0\x2a\x30\x3f\x8e\xf3\xc2\x51\xdf\xd6\xe2\xd8\x5a\x95\x47\x4c\x43",
///   )
/// }
/// ```
///
/// ```mbt check
/// test {
///   let err_iter = try {
///     ignore(@pbkdf2.key(b"password", b"salt", iter=0, key_len=0))
///     -1
///   } catch {
///     @pbkdf2.InvalidIterationCount(iter=i) => i
///     _ => -2
///   }
///   assert_eq(err_iter, 0)
///   let err_len = try {
///     ignore(@pbkdf2.key(b"password", b"salt", iter=1, key_len=0))
///     -1
///   } catch {
///     @pbkdf2.InvalidKeyLength(length=l) => l
///     _ => -2
///   }
///   assert_eq(err_len, 0)
/// }
/// ```
pub fn key(
  password : BytesView,
  salt : BytesView,
  iter~ : Int32 = 1000,
  key_len~ : Int32 = 32,
  simd~ : Bool = true,
) -> Bytes raise Pbkdf2Error {
  if iter < 1 {
    raise InvalidIterationCount(iter~)
  }
  if key_len < 1 || key_len > max_key_len {
    raise InvalidKeyLength(length=key_len)
  }
  let base = make_hmac_base(password, salt.length())
  let out = FixedArray::make(key_len, b'\x00')
  derive_blocks_dispatch(base, salt, iter, key_len, simd, out)
  // SAFETY: `out` is freshly allocated with exact length `key_len` and never mutated or aliased after return.
  out.unsafe_reinterpret_as_bytes()
}
