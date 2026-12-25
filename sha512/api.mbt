///|
/// Writes the 8-word `UInt64` chaining state `state` as 64 big-endian bytes into
/// a fresh `Bytes` buffer (zero-copy view of a freshly allocated
/// `FixedArray[Byte]`). Never aliases `state`.
fn state_to_digest_bytes(state : FixedArray[UInt64]) -> Bytes {
  let out = FixedArray::make(digest_len_bytes, b'\x00')
  for i in 0..<8 {
    out.unsafe_write_uint64_be(i * 8, state.unsafe_get(i))
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Applies FIPS 180-4 SHA-512 padding to `tail_len` tail bytes (`0 <= tail_len <
/// 128`) already stored in `pad_buf[0..<tail_len]` (`pad_buf` must have length
/// 256 and be freshly zero-initialized by the caller), writes `0x80` at
/// `tail_len`, and writes the 128-bit big-endian bit length `((n_bytes_hi << 64)
/// | n_bytes_lo) * 8 mod 2^128` as `bit_hi` at `total - 16` and `bit_lo` at
/// `total - 8` where `total` is 128 when `tail_len < 112` and 256 otherwise.
/// Compresses the 1 or 2 resulting 128-byte blocks into `state` and returns a
/// fresh 64-byte digest `Bytes`. Mutates `state` and `pad_buf` (both
/// caller-owned local buffers); never touches hasher fields directly.
fn pad_and_digest(
  state : FixedArray[UInt64],
  pad_buf : FixedArray[Byte],
  tail_len : Int32,
  n_bytes_hi : UInt64,
  n_bytes_lo : UInt64,
  simd : Bool,
) -> Bytes {
  pad_buf.unsafe_set(tail_len, b'\x80')
  let total = if tail_len < 112 { 128 } else { 256 }
  let bit_hi = (n_bytes_hi << 3) | (n_bytes_lo >> 61)
  let bit_lo = n_bytes_lo << 3
  pad_buf.unsafe_write_uint64_be(total - 16, bit_hi)
  pad_buf.unsafe_write_uint64_be(total - 8, bit_lo)
  compress_dispatch(
    state,
    pad_buf.unsafe_reinterpret_as_bytes(),
    0,
    total / block_len_bytes,
    simd,
  )
  state_to_digest_bytes(state)
}

///|
/// Computes the FIPS 180-4 SHA-512 digest (64 bytes) of `input` in one shot.
///
/// `input` may be an empty view, any partial `BytesView`, or an unaligned
/// subview at any byte offset (`start_offset()`); only the bytes inside
/// `[0, input.length())` of the view are hashed. Returns a freshly allocated
/// 64-byte `Bytes` containing the 8 big-endian `UInt64` digest words. This
/// function never raises, never modifies `input`, and never returns buffers
/// aliased with `input` or earlier calls.
///
/// Backend behavior for `simd` (default `true`):
/// - `native` (SSE2 baseline, no SHA-NI or SSSE3 required): `simd=true` runs the
///   portable `V128` `i64x2` message-schedule kernel with 80 serial scalar
///   `UInt64` rounds per block; `simd=false` runs the scalar unrolled kernel.
/// - `wasm` (linear-memory WebAssembly with SIMD128): `simd=true` runs the
///   `V128` SIMD128 `i64x2` schedule kernel using `i8x16.shuffle` permutations;
///   `simd=false` runs the scalar unrolled kernel.
/// - `wasm-gc` and `js`: both `simd=true` and `simd=false` run the scalar
///   unrolled kernel (no `V128` path on these backends).
/// - Padding blocks: full 128-byte message blocks and the final 1 or 2 padded
///   blocks all pass through `compress_dispatch`, so `simd=true` on `native` or
///   `wasm` uses vectors for padding blocks too. `simd=true` and `simd=false`
///   always return identical 64-byte digests on every backend.
///
/// ```mbt check
/// test {
///   let d1 = @sha512.hash(b"abc")
///   assert_eq(d1.length(), 64)
///   assert_eq(
///     d1, b"\xdd\xaf\x35\xa1\x93\x61\x7a\xba\xcc\x41\x73\x49\xae\x20\x41\x31\x12\xe6\xfa\x4e\x89\xa9\x7e\xa2\x0a\x9e\xee\xe6\x4b\x55\xd3\x9a\x21\x92\x99\x2a\x27\x4f\xc1\xa8\x36\xba\x3c\x23\xa3\xfe\xeb\xbd\x45\x4d\x44\x23\x64\x3c\xe8\x0e\x2a\x9a\xc9\x4f\xa5\x4c\xa4\x9f",
///   )
///   assert_eq(d1, @sha512.hash(b"abc", simd=false))
///   assert_eq(@sha512.hash(b""), @sha512.hash(b"", simd=false))
/// }
/// ```
pub fn hash(input : BytesView, simd~ : Bool = true) -> Bytes {
  let state = FixedArray::make(8, 0UL)
  for i in 0..<8 {
    state.unsafe_set(i, iv512.unsafe_get(i))
  }
  let n = input.length()
  let nblocks = n / block_len_bytes
  if nblocks > 0 {
    compress_dispatch(state, input.data(), input.start_offset(), nblocks, simd)
  }
  let rem = n - nblocks * block_len_bytes
  let pad_buf = FixedArray::make(256, b'\x00')
  if rem > 0 {
    pad_buf.blit_from_bytes(
      0,
      input.data(),
      input.start_offset() + nblocks * block_len_bytes,
      rem,
    )
  }
  pad_and_digest(state, pad_buf, rem, 0UL, n.to_uint64(), simd)
}

///|
/// Incremental FIPS 180-4 SHA-512 hasher with non-consuming finalization.
///
/// `Hasher` has reference semantics: `let b = a` aliases the same mutable
/// state, so `b.write(...)`, `b.reset()`, or other mutation also affects `a`.
/// Call `copy()` to obtain a deeply independent copy (separate chaining state,
/// 128-byte block buffer, byte counters, and `simd` flag). `digest()` never
/// mutates the receiver, so more bytes may be written after reading a digest.
/// Hashing never fails on valid `BytesView` inputs (SHA-512 defines digests for
/// all in-memory lengths); the 128-bit message byte counter (`n_bytes_hi` high
/// word, `n_bytes_lo` low word) wraps modulo `2^128` bytes and the encoded bit
/// length is `(n_bytes * 8) mod 2^128` per FIPS 180-4 section 5.1.3.
struct Hasher {
  h : FixedArray[UInt64]
  buf : FixedArray[Byte]
  mut used : Int32
  mut n_bytes_lo : UInt64
  mut n_bytes_hi : UInt64
  simd : Bool
}

///|
/// Creates a fresh SHA-512 hasher initialized to the FIPS 180-4 SHA-512 IV with
/// zero buffered bytes and zero 128-bit byte count.
///
/// `simd` (default `true`) selects the compression path used by `write` and
/// `digest` for the lifetime of this hasher and is preserved by `reset()` and
/// `copy()`: on `native` and `wasm` `simd=true` uses the `V128` SIMD schedule
/// kernel and `simd=false` uses scalar; on `wasm-gc` and `js` both use scalar.
/// Returned value is an independent mutable reference (does not alias any
/// other hasher). Never raises.
///
/// ```mbt check
/// test {
///   let h = @sha512.Hasher::new(simd=false)
///   h.write(b"abc")
///   assert_eq(h.digest(), @sha512.hash(b"abc"))
/// }
/// ```
pub fn Hasher::new(simd~ : Bool = true) -> Hasher {
  let h = FixedArray::make(8, 0UL)
  for i in 0..<8 {
    h.unsafe_set(i, iv512.unsafe_get(i))
  }
  {
    h,
    buf: FixedArray::make(block_len_bytes, b'\x00'),
    used: 0,
    n_bytes_lo: 0UL,
    n_bytes_hi: 0UL,
    simd,
  }
}

///|
/// Appends all bytes of `data` to this hasher in place.
///
/// Arbitrary chunk sizes (including 0 bytes and partial blocks) and arbitrary
/// view byte offsets/alignments are accepted; bytes outside `data` are never
/// read and `data` is never mutated. Full 128-byte blocks are compressed
/// directly from the input view (plus any previously buffered tail bytes
/// first); remaining `< 128` bytes are buffered for the next `write` or
/// `digest`. `self.n_bytes_lo` accumulates total message bytes modulo `2^64`
/// and increments `self.n_bytes_hi` by 1 on each `UInt64` wraparound, tracking a
/// full 128-bit byte count (bit count wraps modulo `2^128`). Mutates `self`;
/// returns `Unit`; never raises.
///
/// ```mbt check
/// test {
///   let h = @sha512.Hasher::new()
///   h.write(b"a")
///   h.write(b"bc")
///   assert_eq(h.digest(), @sha512.hash(b"abc"))
/// }
/// ```
pub fn Hasher::write(self : Hasher, data : BytesView) -> Unit {
  let len = data.length()
  let prev_lo = self.n_bytes_lo
  let next_lo = prev_lo + len.to_uint64()
  if next_lo < prev_lo {
    self.n_bytes_hi = self.n_bytes_hi + 1UL
  }
  self.n_bytes_lo = next_lo
  if len == 0 {
    return
  }
  let src = data.data()
  let base = data.start_offset()
  let mut pos = 0
  if self.used > 0 {
    let room = block_len_bytes - self.used
    let left = len - pos
    let take = if room < left { room } else { left }
    self.buf.blit_from_bytes(self.used, src, base + pos, take)
    self.used += take
    pos += take
    if self.used == block_len_bytes {
      compress_dispatch(
        self.h,
        self.buf.unsafe_reinterpret_as_bytes(),
        0,
        1,
        self.simd,
      )
      self.used = 0
    }
  }
  let nblocks = (len - pos) / block_len_bytes
  if nblocks > 0 {
    compress_dispatch(self.h, src, base + pos, nblocks, self.simd)
    pos += nblocks * block_len_bytes
  }
  let tail = len - pos
  if tail > 0 {
    self.buf.blit_from_bytes(0, src, base + pos, tail)
    self.used = tail
  }
}

///|
/// Returns the 64-byte SHA-512 digest of all bytes written so far without
/// consuming or otherwise mutating this hasher.
///
/// Works on a copied 8-word `UInt64` chaining state and a fresh zero-initialized
/// local 256-byte padding buffer (`self.h`, `self.buf`, `self.used`,
/// `self.n_bytes_lo`, and `self.n_bytes_hi` are never modified). After
/// `digest()`, the same hasher can accept further `write()` calls as if
/// `digest()` had not been called, and repeated `digest()` calls return equal
/// freshly allocated 64-byte `Bytes` values (each `digest` result is a distinct
/// allocation that never changes when later `write` calls run). Never raises.
/// Honors `self.simd` subject to the same backend rules as `hash`.
///
/// ```mbt check
/// test {
///   let h = @sha512.Hasher::new()
///   h.write(b"ab")
///   let first = h.digest()
///   h.write(b"c")
///   assert_eq(first, @sha512.hash(b"ab"))
///   assert_eq(h.digest(), @sha512.hash(b"abc"))
/// }
/// ```
pub fn Hasher::digest(self : Hasher) -> Bytes {
  let state = FixedArray::make(8, 0UL)
  for i in 0..<8 {
    state.unsafe_set(i, self.h.unsafe_get(i))
  }
  let pad_buf = FixedArray::make(256, b'\x00')
  if self.used > 0 {
    pad_buf.blit_from_bytes(
      0,
      self.buf.unsafe_reinterpret_as_bytes(),
      0,
      self.used,
    )
  }
  pad_and_digest(
    state,
    pad_buf,
    self.used,
    self.n_bytes_hi,
    self.n_bytes_lo,
    self.simd,
  )
}

///|
/// Resets this hasher to its initial SHA-512 state (IV chaining value, zero
/// buffered bytes, zero high/low byte counters) in place.
///
/// Preserves the `simd` flag chosen at `Hasher::new` (and in `copy()`). Existing
/// aliases of `self` see the reset; previously returned digests and independent
/// copies are unaffected. Never raises; returns `Unit`.
///
/// ```mbt check
/// test {
///   let h = @sha512.Hasher::new()
///   h.write(b"ignored")
///   h.reset()
///   assert_eq(h.digest(), @sha512.hash(b""))
/// }
/// ```
pub fn Hasher::reset(self : Hasher) -> Unit {
  for i in 0..<8 {
    self.h.unsafe_set(i, iv512.unsafe_get(i))
  }
  self.used = 0
  self.n_bytes_lo = 0UL
  self.n_bytes_hi = 0UL
}

///|
/// Returns a deeply independent copy of this hasher.
///
/// The new `Hasher` has its own freshly allocated 8-word `UInt64` chaining array
/// and 128-byte block buffer with identical contents, `used` count,
/// `n_bytes_lo`/`n_bytes_hi` byte counters, and `simd` flag. Subsequent `write`,
/// `digest`, or `reset` on either hasher never affects the other. Never raises.
///
/// ```mbt check
/// test {
///   let h = @sha512.Hasher::new()
///   h.write(b"foo")
///   let c = h.copy()
///   h.write(b"bar")
///   c.write(b"baz")
///   assert_eq(h.digest(), @sha512.hash(b"foobar"))
///   assert_eq(c.digest(), @sha512.hash(b"foobaz"))
/// }
/// ```
pub fn Hasher::copy(self : Hasher) -> Hasher {
  {
    h: self.h.copy(),
    buf: self.buf.copy(),
    used: self.used,
    n_bytes_lo: self.n_bytes_lo,
    n_bytes_hi: self.n_bytes_hi,
    simd: self.simd,
  }
}
