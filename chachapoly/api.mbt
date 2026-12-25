///|
/// A pre-keyed RFC 8439 `AEAD_CHACHA20_POLY1305` cipher with immutable key words.
///
/// Parameters and state: `ChaChaPoly` is an opaque reference type holding eight
/// `UInt32` key words copied from the 32-byte key at construction and the `simd`
/// preference flag. It never stores a caller key reference and never mutates any
/// field after `ChaChaPoly::new`. Assigning `let b = a` shares those immutable
/// words; `seal` and `open` are stateless with respect to `self` (each call derives
/// a fresh per-nonce Poly1305 one-time key from ChaCha20 block 0 in local state and
/// uses block counter 1 for payload bytes), so instances are freely reusable and
/// safe to share concurrently and no `copy()` method is needed.
///
/// Backend and `simd` behavior:
/// - `simd=false` always runs the scalar `UInt32` ChaCha20 kernel and the scalar
///   5x26-bit `UInt64` Poly1305 kernel on every backend.
/// - `simd=true` on `native` and linear-memory `wasm` runs the 4-block lane-parallel
///   `V128` `i32x4` ChaCha20 kernel for each complete 256-byte group of payload
///   bytes and the scalar kernel for the remaining `< 256` bytes (so inputs
///   shorter than 256 bytes, including 64-byte inputs, use scalar ChaCha20).
///   Block 0 (one-time key generation) always uses scalar ChaCha20.
/// - `simd=true` on `wasm-gc` and `js` falls back to the scalar ChaCha20 kernel.
/// - Poly1305 MAC always uses the scalar 5x26-bit `UInt64` limb kernel (serial
///   polynomial evaluation) streamed directly over `aad` and ciphertext views
///   without concatenating a MAC buffer. Poly1305 `UInt64` arithmetic compiles
///   to native `i64` on `native`/`wasm`/`wasm-gc` and to JavaScript `BigInt` on `js`.
/// All settings and backends produce byte-identical ciphertext and tags.
struct ChaChaPoly {
  k0 : UInt32
  k1 : UInt32
  k2 : UInt32
  k3 : UInt32
  k4 : UInt32
  k5 : UInt32
  k6 : UInt32
  k7 : UInt32
  simd : Bool
}

///|
/// Creates an RFC 8439 ChaCha20-Poly1305 cipher from a 32-byte `key` view.
///
/// `key` is borrowed read-only during this call only: its eight little-endian
/// `UInt32` words are copied into private `UInt32` fields immediately and the
/// caller's `key` reference or backing buffer is never retained. Mutating the
/// caller's key buffer afterwards cannot affect this cipher. Unaligned subviews
/// of a larger buffer are supported.
///
/// - `key`: 32-byte key view (RFC 8439 section 2.8 `AEAD_CHACHA20_POLY1305` uses
///   256-bit keys only; 16-byte keys and 24-byte XChaCha nonces are out of scope).
/// - `simd`: default `true`; selects payload ChaCha20 kernel dispatch as
///   documented on `ChaChaPoly` (all settings return identical ciphertext/tags).
///
/// Raises `ChaChaPolyError::InvalidKeyLength(length=key.length())` when
/// `key.length() != 32`, checked before reading any key bytes or allocating
/// cipher state.
///
/// ```mbt check
/// test {
///   let key = b"01234567890123456789012345678901"
///   let cipher = try! @chachapoly.ChaChaPoly::new(key)
///   let other = try! @chachapoly.ChaChaPoly::new(key, simd=false)
///   assert_false(physical_equal(cipher, other))
/// }
/// ```
pub fn ChaChaPoly::new(
  key : BytesView,
  simd~ : Bool = true,
) -> ChaChaPoly raise ChaChaPolyError {
  let klen = key.length()
  if klen != 32 {
    raise InvalidKeyLength(length=klen)
  }
  {
    k0: key.unsafe_read_uint32_le(0),
    k1: key.unsafe_read_uint32_le(4),
    k2: key.unsafe_read_uint32_le(8),
    k3: key.unsafe_read_uint32_le(12),
    k4: key.unsafe_read_uint32_le(16),
    k5: key.unsafe_read_uint32_le(20),
    k6: key.unsafe_read_uint32_le(24),
    k7: key.unsafe_read_uint32_le(28),
    simd,
  }
}

///|
/// Encrypts and authenticates `plain` under `nonce` and optional `aad`.
///
/// Implements RFC 8439 section 2.8 `AEAD_CHACHA20_POLY1305`: ChaCha20 block 0
/// supplies the one-time Poly1305 key (`block0[0:32]`), payload encryption uses
/// ChaCha20 block counters starting at 1 (`UInt32`, wrapping naturally), and the
/// tag authenticates `aad || pad16(aad) || ct || pad16(ct) || le64(aad.len) ||
/// le64(ct.len)` where `pad16(n)` emits `(16 - n % 16) % 16` zero bytes (empty
/// `aad` or `ct` gets 0 pad bytes).
///
/// Returns a freshly allocated exact-length `Bytes` of `plain.length() + 16`
/// bytes equal to `ciphertext || tag` (16-byte Poly1305 tag appended at the end,
/// matching RFC 8439 and `mooncrypt`). The returned `Bytes` never aliases `self`,
/// `nonce`, `plain`, or `aad`, and none of those inputs or `self` are mutated.
/// Unaligned views (for example offsets 1, 3, 7, 15) and empty `plain` (returns
/// just the 16-byte tag) and empty `aad` are fully supported.
///
/// Validation and errors: checks `nonce.length() == 12` first and raises
/// `InvalidNonceLength(length=nonce.length())` before reading `plain` or `aad`
/// or allocating any buffer. Once constructed, `ChaChaPoly` key words are valid
/// and `Int32` view lengths `< 2^31` cannot overflow the 32-bit block counter
/// starting at 1 (at most `2^25` blocks fit in `2^31` bytes). Never reuse a
/// `(key, nonce)` pair for two distinct messages.
///
/// Backend and `simd` dispatch: identical to `ChaChaPoly` type documentation —
/// payload 256-byte groups use 4-lane `V128` ChaCha20 on `native`/`wasm` when
/// `simd=true`, with scalar `< 256` tail and scalar block 0, and scalar ChaCha20
/// for `simd=false` or on `wasm-gc`/`js`.
///
/// ```mbt check
/// test {
///   let key = b"01234567890123456789012345678901"
///   let nonce = b"0123456789ab"
///   let c = try! @chachapoly.ChaChaPoly::new(key)
///   let wire = try! c.seal(nonce, b"pure MoonBit ChaCha20-Poly1305", aad=b"hdr")
///   assert_eq(
///     wire, b"\x78\xda\xe5\xfb\xc5\x9d\xca\xb8\x5e\xdc\xbc\xa8\xca\xc9\x47\x83\x2a\x1f\x18\x7d\x35\xa0\xa7\x39\x40\x55\x2c\xd8\x52\xbf\x96\xa5\x26\x02\xcd\x19\x60\x69\x7a\x94\xf6\xb3\x76\x14\xea\xa8",
///   )
/// }
/// ```
pub fn ChaChaPoly::seal(
  self : ChaChaPoly,
  nonce : BytesView,
  plain : BytesView,
  aad~ : BytesView = b"",
) -> Bytes raise ChaChaPolyError {
  let nlen = nonce.length()
  if nlen != 12 {
    raise InvalidNonceLength(length=nlen)
  }
  let n0 = nonce.unsafe_read_uint32_le(0)
  let n1 = nonce.unsafe_read_uint32_le(4)
  let n2 = nonce.unsafe_read_uint32_le(8)
  let plen = plain.length()
  let out = FixedArray::make(plen + 16, b'\x00')
  xor_dispatch(
    self,
    plain.data(),
    plain.start_offset(),
    plen,
    n0,
    n1,
    n2,
    1U,
    out,
    0,
    self.simd,
  )
  let out_bytes : Bytes = out.unsafe_reinterpret_as_bytes()
  compute_tag_into(self, n0, n1, n2, aad, out_bytes, 0, plen, out, plen)
  out_bytes
}

///|
/// Authenticates and decrypts `cipher` (`ciphertext || tag`) with `nonce` and `aad`.
///
/// Validation and authentication order (strictly enforced before any plaintext
/// work or plaintext buffer allocation):
/// 1. `nonce.length() != 12` raises `InvalidNonceLength(length=nonce.length())`.
/// 2. `cipher.length() < 16` raises `InvalidCiphertextLength(length=cipher.length())`
///    (checked after nonce length, so a short nonce plus short ciphertext raises
///    `InvalidNonceLength`).
/// 3. Derives the one-time Poly1305 key from block 0 and streams the tag input
///    `aad || pad16(aad) || ct || pad16(ct) || le64(aad.len) || le64(ct.len)` where
///    `ct` is `cipher[0:cipher.length()-16]`. Compares all 16 tag bytes in a single
///    constant-time fold `diff |= got ^ want` with no early exit; if `diff != 0`
///    raises `AuthenticationFailed` before allocating plaintext or decrypting.
/// 4. Only after tag verification succeeds, allocates a fresh exact-length
///    `Bytes` of `cipher.length() - 16` plaintext bytes and decrypts with ChaCha20
///    counters starting at 1.
///
/// Neither `self` nor any input view is mutated, and returned plaintext never
/// aliases caller storage. Unaligned `cipher`, `nonce`, and `aad` views (offsets
/// 0, 1, 3, 7, 15, ...) and empty plaintext (`cipher.length() == 16`) are fully
/// supported. Failed `open` calls leave `self` unchanged so later `seal`/`open`
/// calls succeed normally.
///
/// Backend and `simd` dispatch: MAC always uses scalar 5x26 `UInt64` Poly1305
/// limbs; post-verification decryption uses the same ChaCha20 dispatch as `seal`.
///
/// ```mbt check
/// test {
///   let key = b"01234567890123456789012345678901"
///   let nonce = b"0123456789ab"
///   let c = try! @chachapoly.ChaChaPoly::new(key)
///   let wire = try! c.seal(nonce, b"hello aead", aad=b"meta")
///   assert_eq(try! c.open(nonce, wire, aad=b"meta"), b"hello aead")
///   assert_eq(
///     try! @chachapoly.ChaChaPoly::new(key, simd=false).open(
///       nonce,
///       wire,
///       aad=b"meta",
///     ),
///     b"hello aead",
///   )
/// }
/// ```
pub fn ChaChaPoly::open(
  self : ChaChaPoly,
  nonce : BytesView,
  cipher : BytesView,
  aad~ : BytesView = b"",
) -> Bytes raise ChaChaPolyError {
  let nlen = nonce.length()
  if nlen != 12 {
    raise InvalidNonceLength(length=nlen)
  }
  let clen = cipher.length()
  if clen < 16 {
    raise InvalidCiphertextLength(length=clen)
  }
  let n0 = nonce.unsafe_read_uint32_le(0)
  let n1 = nonce.unsafe_read_uint32_le(4)
  let n2 = nonce.unsafe_read_uint32_le(8)
  let ct_len = clen - 16
  let ct_src = cipher.data()
  let ct_off = cipher.start_offset()
  let tag_buf = FixedArray::make(16, b'\x00')
  compute_tag_into(self, n0, n1, n2, aad, ct_src, ct_off, ct_len, tag_buf, 0)
  // Constant-time fold across all 16 tag bytes: no branch or early exit on mismatch.
  // Bounds: ct_off >= 0 and ct_off + clen <= ct_src.length(), so
  // ct_off + ct_len + i < ct_off + clen <= ct_src.length() for every i in 0..<16,
  // and i is strictly inside the last 16 bytes of the `cipher` view.
  let mut diff = 0U
  for i in 0..<16 {
    diff = diff |
      (
        tag_buf.unsafe_get(i).to_uint() ^
        ct_src.unsafe_get(ct_off + ct_len + i).to_uint()
      )
  }
  if diff != 0U {
    raise AuthenticationFailed
  }
  let out = FixedArray::make(ct_len, b'\x00')
  xor_dispatch(self, ct_src, ct_off, ct_len, n0, n1, n2, 1U, out, 0, self.simd)
  out.unsafe_reinterpret_as_bytes()
}
