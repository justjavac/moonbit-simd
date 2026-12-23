///|
/// A pre-keyed RFC 8439 ChaCha20 cipher holding eight immutable key words.
///
/// `Cipher` is a reference type whose fields are private and never mutated after
/// `Cipher::new`. Assigning or passing a `Cipher` shares those immutable key words
/// (`Cipher` is not a stream position cursor): `xor` and `block` never modify
/// `self`, callers always supply an explicit `counter` and `nonce` per call, and
/// no `copy()` is needed because there is no mutable state to isolate. The same
/// `Cipher` value is safe to reuse across many calls and to share concurrently.
struct Cipher {
  k0 : UInt32
  k1 : UInt32
  k2 : UInt32
  k3 : UInt32
  k4 : UInt32
  k5 : UInt32
  k6 : UInt32
  k7 : UInt32
}

///|
/// Parses a 32-byte key view into an immutable pre-keyed `Cipher`.
///
/// Bytes are read as eight little-endian `UInt32` words, as specified by RFC 8439
/// section 2.3 and upstream `ChaChaCore::new_internal`. `key` may be an unaligned
/// subview of a larger buffer; only its 32 view bytes are read, and `Cipher` does
/// not retain `key` or its backing storage.
///
/// Raises `ChaChaError::InvalidKeyLength` when `key.length() != 32` (including
/// 16-byte legacy keys, which are out of scope). No key bytes are read on failure.
///
/// Security note: never reuse the same `(key, nonce)` pair to encrypt two
/// different plaintexts. Repeating a keystream across plaintexts leaks their XOR.
///
/// ```mbt check
/// test {
///   let key = b"01234567890123456789012345678901"
///   let cipher = try! @chacha20.Cipher::new(key)
///   let block = try! cipher.block(0U, nonce=b"000000000000")
///   assert_eq(block.length(), 64)
/// }
/// ```
pub fn Cipher::new(key : BytesView) -> Cipher raise ChaChaError {
  guard key.length() == 32 else { raise InvalidKeyLength }
  {
    k0: key.unsafe_read_uint32_le(0),
    k1: key.unsafe_read_uint32_le(4),
    k2: key.unsafe_read_uint32_le(8),
    k3: key.unsafe_read_uint32_le(12),
    k4: key.unsafe_read_uint32_le(16),
    k5: key.unsafe_read_uint32_le(20),
    k6: key.unsafe_read_uint32_le(24),
    k7: key.unsafe_read_uint32_le(28),
  }
}

///|
/// Validates a 12-byte nonce view and returns its three little-endian words.
///
/// Raises `InvalidNonceLength` when `nonce.length() != 12`. Otherwise all three
/// `unsafe` 32-bit reads stay inside the 12-byte view.
#inline
fn nonce_words(nonce : BytesView) -> (UInt32, UInt32, UInt32) raise ChaChaError {
  guard nonce.length() == 12 else { raise InvalidNonceLength }
  (
    nonce.unsafe_read_uint32_le(0),
    nonce.unsafe_read_uint32_le(4),
    nonce.unsafe_read_uint32_le(8),
  )
}

///|
/// Rejects byte ranges whose last 64-byte block counter exceeds `0xFFFFFFFF`.
///
/// With `length` bytes starting at block `counter`, the number of touched
/// 64-byte blocks is `ceil(length / 64)`. A non-empty range is valid exactly when
/// `counter + ceil(length / 64) - 1 <= 0xFFFFFFFF`. Arithmetic is performed in
/// `UInt64` so `Int32` byte lengths cannot overflow intermediate sums.
#inline
fn check_counter_range(
  length : Int32,
  counter : UInt32,
) -> Unit raise ChaChaError {
  if length > 0 {
    let blocks = (length.to_uint64() + 63UL) >> 6
    if counter.to_uint64() + blocks - 1UL > 0xFFFFFFFFUL {
      raise CounterOverflow
    }
  }
}

///|
/// Produces the 64-byte ChaCha20 keystream block for `counter` and `nonce`.
///
/// Returns a freshly allocated 64-byte `Bytes` value. `nonce` must be a 12-byte
/// view (an unaligned subview is fine); `counter` is the 32-bit block number (for
/// RFC 8439 section 2.4.2 payload keystream starting after block 0, pass `1U`).
/// Unlike `xor`, a single block at `counter == 0xFFFFFFFFU` is always valid.
///
/// Raises `InvalidNonceLength` when `nonce.length() != 12`, before allocating or
/// modifying any output. `self` is never mutated and can be reused immediately.
///
/// Backend behavior for `simd=true`:
/// - Linear-memory `wasm`: runs the row-layout `V128` kernel with Wasm
///   `i8x16.shuffle` lane permutations and `v128.store` output.
/// - `native`: uses the scalar word kernel. Single-block lane-parallel `V128`
///   measured slower on native MSVC SSE2 (variable-count `pslld`/`psrld` and no
///   hardware byte shuffle without SSSE3), so single blocks use the scalar path.
/// - `wasm-gc` and `js`: use the scalar word kernel.
///
/// `simd=false` always uses the scalar word kernel on every backend.
///
/// ```mbt check
/// test {
///   let k = Bytes::makei(32, i => i.to_byte())
///   let nonce = b"\x00\x00\x00\x09\x00\x00\x00\x4a\x00\x00\x00\x00"
///   let cipher = try! @chacha20.Cipher::new(k)
///   let block = try! cipher.block(1U, nonce~)
///   assert_eq(block.length(), 64)
///   assert_eq(block[:4], b"\x10\xf1\xe7\xe4")
/// }
/// ```
pub fn Cipher::block(
  self : Cipher,
  counter : UInt32,
  nonce~ : BytesView,
  simd~ : Bool = true,
) -> Bytes raise ChaChaError {
  let (n0, n1, n2) = nonce_words(nonce)
  let out = FixedArray::make(64, b'\x00')
  block_into_dispatch(self, counter, n0, n1, n2, out, 0, simd~)
  out.unsafe_reinterpret_as_bytes()
}

///|
/// XORs `data` with ChaCha20 keystream starting at block `counter`.
///
/// Encryption and decryption are the same operation (`xor(xor(p)) == p` for the
/// same key, nonce, and initial `counter`). Returns a newly allocated `Bytes` of
/// exactly `data.length()` bytes; `data` and its backing buffer are only read and
/// are never modified, and `data` may be an unaligned subview. `nonce` must have
/// 12 bytes and may likewise be an unaligned subview. Empty `data` returns an
/// empty `Bytes` after validating `nonce` (and never touches the counter limit).
///
/// Raises `InvalidNonceLength` if `nonce.length() != 12` (checked first), or
/// `CounterOverflow` if the byte range would require a block counter above
/// `0xFFFFFFFF` (for example `counter = 0xFFFFFFFFU` allows at most 64 bytes,
/// and `counter = 0xFFFFFFFEU` allows at most 128 bytes). Both errors are raised
/// before allocating the result buffer, so no partial output ever escapes.
///
/// Backend behavior for `simd=true`:
/// - `native` and linear-memory `wasm`: inputs of at least 256 bytes (four full
///   blocks) use four-block lane-parallel `V128` `i32x4` quarter-round batches
///   with 32-bit counter lanes `counter + 0..3` (counter overflow pre-checked);
///   native XORs via lane extracts and 32-bit stores, linear-memory Wasm uses
///   `i8x16.shuffle` transposes and vector XOR/stores. Inputs below 256 bytes and
///   the final remainder below 256 bytes use the scalar word kernel.
/// - `wasm-gc` and `js`: always use the scalar word kernel.
///
/// `simd=false` always uses the scalar word kernel on every backend. All block
/// and quarter-round arithmetic wraps modulo `2^32`.
///
/// Security note: never reuse the same `(key, nonce)` pair for different messages.
///
/// ```mbt check
/// test {
///   let key = Bytes::make(32, b'\x01')
///   let nonce = Bytes::make(12, b'\x02')
///   let msg = b"attack at dawn"
///   let cipher = try! @chacha20.Cipher::new(key)
///   let enc = try! cipher.xor(msg, nonce~, counter=0U)
///   let dec = try! cipher.xor(enc, nonce~, counter=0U)
///   assert_eq(dec, msg)
/// }
/// ```
pub fn Cipher::xor(
  self : Cipher,
  data : BytesView,
  nonce~ : BytesView,
  counter~ : UInt32 = 0U,
  simd~ : Bool = true,
) -> Bytes raise ChaChaError {
  let (n0, n1, n2) = nonce_words(nonce)
  check_counter_range(data.length(), counter)
  xor_dispatch(self, data, n0, n1, n2, counter, simd~)
}

///|
/// One-shot convenience that builds a `Cipher` from `key` and XORs `data`.
///
/// Equivalent to `Cipher::new(key).xor(data, nonce=nonce, counter=counter, simd=simd)`.
/// When processing multiple messages under the same key, prefer creating a
/// `Cipher` once with `Cipher::new` and reusing it to amortize key parsing.
///
/// Validation, `ChaChaError` failures, counter-overflow limits, `simd` behavior,
/// and immutability semantics are identical to `Cipher::xor`. If both `key` and
/// `nonce` have invalid lengths, `InvalidKeyLength` is raised first (key is
/// parsed before nonce).
///
/// ```mbt check
/// test {
///   let key = b"01234567890123456789012345678901"
///   let nonce = b"123456789012"
///   let out = try! @chacha20.xor(b"hello", key~, nonce~)
///   assert_eq(try! @chacha20.xor(out, key~, nonce~), b"hello")
/// }
/// ```
pub fn xor(
  data : BytesView,
  key~ : BytesView,
  nonce~ : BytesView,
  counter~ : UInt32 = 0U,
  simd~ : Bool = true,
) -> Bytes raise ChaChaError {
  let cipher = Cipher::new(key)
  cipher.xor(data, nonce~, counter~, simd~)
}
