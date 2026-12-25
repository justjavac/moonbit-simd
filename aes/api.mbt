///|
/// AES-128/192/256 block cipher with precomputed fixsliced round-key schedules.
///
/// `Cipher` is a reference-typed struct, but its schedule fields are never mutated
/// after `Cipher::new`: `encrypt_block`, `decrypt_block`, `encrypt_blocks`,
/// `decrypt_blocks`, and `ctr_xor` never modify `self` (CTR uses a local counter
/// initialized from `iv` on every call). Assignment (`let b = a`) aliases the same
/// immutable schedule; use `copy()` for an independent deep copy with its own arrays.
/// The constructor copies and expands `key` immediately and never retains a
/// reference to the caller's key view or backing `Bytes`.
struct Cipher {
  nr : Int32
  simd : Bool
  rk32 : FixedArray[UInt32]
  rk64 : FixedArray[UInt64]
}

///|
/// Creates an AES cipher from a `16`-, `24`-, or `32`-byte key (AES-128/192/256).
///
/// Parameters:
/// - `key`: key bytes (positional first argument); borrowed read-only during this
///   call and never retained. Subviews at any byte offset (including unaligned
///   offsets) are supported. Mutating or reusing the backing buffer after `new`
///   returns does not affect the cipher.
/// - `simd`: selects the batch block kernel (`true` by default). On `native` and
///   linear-memory `wasm`, `simd=true` uses the `V128` `i64x2` bitsliced kernel for
///   every full 8-block group in `encrypt_blocks`/`decrypt_blocks` (plus the final
///   partial group in `ctr_xor`), and the scalar bitsliced kernel for single blocks
///   and `0..7`-block tails. `simd=false` always uses the scalar bitsliced kernel.
///   On `wasm-gc` and `js`, both settings use the scalar bitsliced kernel. Both
///   settings produce byte-identical ciphertext and plaintext on every backend.
///
/// The full non-compact fixsliced round-key schedule is expanded once into owned
/// `FixedArray` storage; key expansion is never repeated during block encryption.
///
/// Raises `InvalidKeyLength(length=key.length())` if `key.length()` is not `16`,
/// `24`, or `32`, before reading any key bytes. Validation failure mutates nothing.
///
/// ```mbt check
/// test {
///   let c = @aes.Cipher::new(
///     b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f",
///     simd=false,
///   )
///   assert_eq(
///     c.encrypt_block(
///       b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///     ),
///     b"\x69\xc4\xe0\xd8\x6a\x7b\x04\x30\xd8\xcd\xb7\x80\x70\xb4\xc5\x5a",
///   )
///   assert_eq(
///     c.encrypt_block(
///       b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///     ),
///     try! @aes.Cipher::new(
///       b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f",
///     ).encrypt_block(
///       b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///     ),
///   )
/// }
/// ```
pub fn Cipher::new(
  key : BytesView,
  simd~ : Bool = true,
) -> Cipher raise AesError {
  let n = key.length()
  if n != 16 && n != 24 && n != 32 {
    raise InvalidKeyLength(length=n)
  }
  let kb = FixedArray::make(n, b'\x00')
  kb.blit_from_bytes(0, key.data(), key.start_offset(), n)
  let rk16 = key_schedule_u16(kb)
  let rk32 = broadcast_rk32(rk16)
  let rk64 = broadcast_rk64(rk16)
  let nr = n / 4 + 6
  { nr, simd, rk32, rk64, }
}

///|
/// Encrypts exactly one unpadded 16-byte block and returns a fresh 16-byte `Bytes`.
///
/// `input` is borrowed read-only (unaligned subviews supported, never retained or
/// mutated) and `self` is not modified. The result equals the corresponding 16-byte
/// slice of `encrypt_blocks` for every key, `simd` setting, and backend.
///
/// Raises `InvalidBlockLength(length=input.length())` when `input.length() != 16`
/// (including `0` and lengths greater than `16`), before reading any input bytes.
///
/// ```mbt check
/// test {
///   let c = @aes.Cipher::new(
///     b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f",
///   )
///   assert_eq(
///     c.decrypt_block(
///       c.encrypt_block(
///         b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///       ),
///     ),
///     b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///   )
/// }
/// ```
pub fn Cipher::encrypt_block(
  self : Cipher,
  input : BytesView,
) -> Bytes raise AesError {
  let n = input.length()
  if n != 16 {
    raise InvalidBlockLength(length=n)
  }
  let out = FixedArray::make(16, b'\x00')
  encrypt_u32_blocks(
    self.rk32,
    self.nr,
    input.data(),
    input.start_offset(),
    out,
    0,
    1,
  )
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Decrypts exactly one 16-byte ciphertext block and returns a fresh 16-byte `Bytes`.
///
/// `input` is borrowed read-only (unaligned subviews supported, never retained or
/// mutated) and `self` is not modified.
///
/// Raises `InvalidBlockLength(length=input.length())` when `input.length() != 16`,
/// before reading any input bytes.
///
/// ```mbt check
/// test {
///   let c = @aes.Cipher::new(
///     b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f",
///   )
///   assert_eq(
///     c.decrypt_block(
///       b"\x69\xc4\xe0\xd8\x6a\x7b\x04\x30\xd8\xcd\xb7\x80\x70\xb4\xc5\x5a",
///     ),
///     b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///   )
/// }
/// ```
pub fn Cipher::decrypt_block(
  self : Cipher,
  input : BytesView,
) -> Bytes raise AesError {
  let n = input.length()
  if n != 16 {
    raise InvalidBlockLength(length=n)
  }
  let out = FixedArray::make(16, b'\x00')
  decrypt_u32_blocks(
    self.rk32,
    self.nr,
    input.data(),
    input.start_offset(),
    out,
    0,
    1,
  )
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Encrypts `input.length() / 16` independent 16-byte blocks (raw ECB-style blocks).
///
/// `input` must have a byte length divisible by `16` (`0` is allowed and returns
/// `b""`); any non-multiple raises `InvalidBlockLength(length=input.length())`.
/// Returns a freshly allocated `Bytes` of exact `input.length()` bytes.
///
/// Each 16-byte block is encrypted independently with **no chaining and no
/// padding**: identical plaintext blocks under the same key always yield identical
/// ciphertext blocks (ECB determinism). This raw block API is intended for building
/// higher-level constructions or interoperating with ECB vectors, not for
/// encrypting structured messages directly. `input` is borrowed read-only (any
/// byte offset, never mutated or retained) and `self` is never modified.
///
/// Backend selection matches `Cipher::new`: `simd=true` uses `V128` batches of 8
/// blocks plus scalar tail on `native`/`wasm`, and scalar on `wasm-gc`/`js`; output
/// bytes are identical for every `simd` setting and backend.
///
/// ```mbt check
/// test {
///   let c = @aes.Cipher::new(
///     b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f",
///   )
///   assert_eq(c.encrypt_blocks(b""), b"")
///   assert_eq(
///     c.decrypt_blocks(
///       c.encrypt_blocks(
///         b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff" +
///         b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///       ),
///     ),
///     b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff" +
///     b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///   )
/// }
/// ```
pub fn Cipher::encrypt_blocks(
  self : Cipher,
  input : BytesView,
) -> Bytes raise AesError {
  let n = input.length()
  if n % 16 != 0 {
    raise InvalidBlockLength(length=n)
  }
  if n == 0 {
    return b""
  }
  let out = FixedArray::make(n, b'\x00')
  encrypt_blocks_dispatch(
    self.rk32,
    self.rk64,
    self.nr,
    self.simd,
    input.data(),
    input.start_offset(),
    out,
    n / 16,
  )
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Decrypts `input.length() / 16` independent 16-byte blocks (raw ECB-style blocks).
///
/// `input` must have a byte length divisible by `16` (`0` is allowed and returns
/// `b""`); any non-multiple raises `InvalidBlockLength(length=input.length())`.
/// Returns a freshly allocated `Bytes` of exact `input.length()` bytes.
/// Each block is decrypted independently with no chaining and no padding, so
/// `c.decrypt_blocks(c.encrypt_blocks(p)) == p` for every valid `p`. `input` is
/// borrowed read-only and never retained or mutated; `self` is never modified.
///
/// ```mbt check
/// test {
///   let c = @aes.Cipher::new(
///     b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f",
///   )
///   assert_eq(
///     c.decrypt_blocks(
///       b"\x69\xc4\xe0\xd8\x6a\x7b\x04\x30\xd8\xcd\xb7\x80\x70\xb4\xc5\x5a",
///     ),
///     b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///   )
///   assert_eq(c.decrypt_blocks(b""), b"")
/// }
/// ```
pub fn Cipher::decrypt_blocks(
  self : Cipher,
  input : BytesView,
) -> Bytes raise AesError {
  let n = input.length()
  if n % 16 != 0 {
    raise InvalidBlockLength(length=n)
  }
  if n == 0 {
    return b""
  }
  let out = FixedArray::make(n, b'\x00')
  decrypt_blocks_dispatch(
    self.rk32,
    self.rk64,
    self.nr,
    self.simd,
    input.data(),
    input.start_offset(),
    out,
    n / 16,
  )
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Applies one-shot stateless AES-CTR keystream XOR starting at 16-byte `iv`.
///
/// `iv` must be exactly `16` bytes, otherwise raises `InvalidIvLength(length=iv.length())`
/// (checked before `input`, so an invalid IV fails even when `input` is empty).
/// `input` may have any non-negative byte length, including `0` (returns empty
/// `Bytes`) and non-multiples of `16`.
///
/// Counter semantics (matching NIST SP 800-38A full-width convention and
/// `mooncrypt` `Ctr`): the first keystream block is `AES_encrypt(iv)`. Before each
/// subsequent block the entire 16-byte counter block is incremented as a single
/// big-endian integer modulo `2^128` (carry propagates from byte `15` through byte
/// `0`; an all-`0xFF` block wraps to all `0x00`). Each byte `input[i]` is XORed with
/// keystream byte `i`, so a final partial block uses only the prefix of its
/// keystream block. Encryption and decryption are the same operation:
/// `c.ctr_xor(iv, c.ctr_xor(iv, p)) == p`.
///
/// This method is **stateless**: every call starts a fresh local counter at `iv`
/// and never mutates `self` or any `Cipher` alias. To continue a stream in a later
/// call, advance `iv` yourself by the number of counter blocks consumed (advancing
/// past a partial block discards its unused keystream prefix unless handled by the
/// caller). Reusing the same `(key, iv)` pair for different plaintexts reuses
/// keystream; CTR provides confidentiality only, not authentication.
///
/// `iv` and `input` are borrowed read-only (unaligned subviews supported, never
/// retained or mutated) and the result is a fresh `Bytes` of `input.length()` bytes.
/// `self.simd` selects the keystream block kernel on `native`/`wasm` (scalar
/// `u32` kernel vs `V128` 8-block kernel); both produce identical bytes and include
/// local counter initialization inside the call.
///
/// ```mbt check
/// test {
///   let c = @aes.Cipher::new(
///     b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f",
///   )
///   let iv = b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f"
///   let msg = b"hello ctr"
///   assert_eq(c.ctr_xor(iv, c.ctr_xor(iv, msg)), msg)
///   assert_eq(c.ctr_xor(iv, b""), b"")
/// }
/// ```
pub fn Cipher::ctr_xor(
  self : Cipher,
  iv : BytesView,
  input : BytesView,
) -> Bytes raise AesError {
  let iv_len = iv.length()
  if iv_len != 16 {
    raise InvalidIvLength(length=iv_len)
  }
  let n = input.length()
  let out = FixedArray::make(n, b'\x00')
  if n > 0 {
    ctr_xor_dispatch(self.rk32, self.rk64, self.nr, self.simd, iv, input, out)
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Returns an independent deep copy of this cipher.
///
/// Allocates fresh `FixedArray` arrays for the scalar (`rk32`) and vector (`rk64`)
/// round-key schedules and copies `nr` and `simd` by value. The returned `Cipher`
/// is a distinct reference (`physical_equal(self, self.copy())` is `false`) that
/// shares no mutable storage with `self`. Because round-key schedules are never
/// mutated after construction, `self` and its copy also always compute identical
/// results, and using one never affects the other.
///
/// ```mbt check
/// test {
///   let a = @aes.Cipher::new(
///     b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f",
///     simd=false,
///   )
///   let b = a.copy()
///   assert_true(!physical_equal(a, b))
///   assert_eq(
///     a.encrypt_block(
///       b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///     ),
///     b.encrypt_block(
///       b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff",
///     ),
///   )
/// }
/// ```
pub fn Cipher::copy(self : Cipher) -> Cipher {
  let rk32 = FixedArray::make(self.rk32.length(), 0U)
  for i in 0..<self.rk32.length() {
    rk32.unsafe_set(i, self.rk32.unsafe_get(i))
  }
  let rk64 = FixedArray::make(self.rk64.length(), 0UL)
  for i in 0..<self.rk64.length() {
    rk64.unsafe_set(i, self.rk64.unsafe_get(i))
  }
  { nr: self.nr, simd: self.simd, rk32, rk64, }
}
