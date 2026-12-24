///|
/// Writes the 8-word chaining state `state` as 32 big-endian bytes into a fresh
/// `Bytes` buffer (zero-copy view of a freshly allocated `FixedArray[Byte]`).
fn state_to_digest_bytes(state : FixedArray[UInt32]) -> Bytes {
  let out = FixedArray::make(digest_len_bytes, b'\x00')
  for i in 0..<8 {
    out.unsafe_write_uint32_be(i * 4, state.unsafe_get(i))
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Applies FIPS 180-4 padding to `tail_len` tail bytes already stored in
/// `pad_buf[0..<tail_len]` (`pad_buf` has length 128 and is zero-initialized, so
/// zero padding bytes are already present), writes the 64-bit big-endian bit
/// length `bit_len` at offset `total - 8` where `total` is 64 when
/// `tail_len < 56` and 128 otherwise, compresses the 1 or 2 resulting blocks
/// into `state`, and returns a fresh 32-byte digest `Bytes`. Mutates `state`
/// and `pad_buf` (both caller-owned local buffers); never touches hasher state.
fn pad_and_digest(
  state : FixedArray[UInt32],
  pad_buf : FixedArray[Byte],
  tail_len : Int32,
  bit_len : UInt64,
  simd : Bool,
) -> Bytes {
  pad_buf.unsafe_set(tail_len, b'\x80')
  let total = if tail_len < 56 { 64 } else { 128 }
  pad_buf.unsafe_write_uint64_be(total - 8, bit_len)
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
/// Computes the SHA-256 digest (32 bytes) of `input` in one shot.
///
/// `input` may be an empty view, any partial `BytesView`, or an unaligned
/// subview at any byte offset; only the bytes inside `[0, input.length())` of
/// the view are hashed. Returns a freshly allocated 32-byte `Bytes` containing
/// the big-endian FIPS 180-4 digest. This function never raises and never
/// modifies `input`.
///
/// Backend behavior for `simd` (default `true`):
/// - `native` (SSE2 baseline, no SHA-NI or SSSE3 required): `simd=true` runs the
///   portable `V128` `i32x4` schedule kernel; `simd=false` runs the scalar
///   unrolled kernel.
/// - `wasm` (linear-memory WebAssembly): `simd=true` runs the `V128` SIMD128
///   schedule kernel using Wasm `i8x16.shuffle` and `i32x4` instructions;
///   `simd=false` runs the scalar unrolled kernel.
/// - `wasm-gc` and `js`: both `simd=true` and `simd=false` run the scalar
///   unrolled kernel (no `V128` path on these backends).
///
/// ```mbt check
/// test {
///   let d1 = @sha256.hash(b"abc")
///   assert_eq(d1.length(), 32)
///   assert_eq(d1, @sha256.hash(b"abc", simd=false))
///   assert_eq(@sha256.hash(b""), @sha256.hash(b"", simd=false))
/// }
/// ```
pub fn hash(input : BytesView, simd~ : Bool = true) -> Bytes {
  let state = FixedArray::make(8, 0U)
  for i in 0..<8 {
    state.unsafe_set(i, iv256.unsafe_get(i))
  }
  let n = input.length()
  let nblocks = n / block_len_bytes
  if nblocks > 0 {
    compress_dispatch(state, input.data(), input.start_offset(), nblocks, simd)
  }
  let rem = n - nblocks * block_len_bytes
  let pad_buf = FixedArray::make(128, b'\x00')
  if rem > 0 {
    pad_buf.blit_from_bytes(
      0,
      input.data(),
      input.start_offset() + nblocks * block_len_bytes,
      rem,
    )
  }
  pad_and_digest(state, pad_buf, rem, n.to_uint64() * 8UL, simd)
}

///|
/// Incremental SHA-256 hasher with non-consuming finalization.
///
/// `Hasher` has reference semantics: `let b = a` aliases the same mutable
/// state, so `b.write(...)` or `b.reset()` also affects `a`. Call `copy()` to
/// obtain a deeply independent copy (separate chaining state, block buffer,
/// counters, and `simd` flag). `digest()` never mutates the receiver, so more
/// bytes may be written after reading a digest. Hashing never fails on valid
/// `BytesView` inputs (SHA-256 has no invalid in-memory input length); the
/// byte count wraps modulo `2^64` and the encoded bit length is
/// `(n_bytes * 8) mod 2^64` per FIPS 180-4.
struct Hasher {
  h : FixedArray[UInt32]
  buf : FixedArray[Byte]
  mut used : Int32
  mut n_bytes : UInt64
  simd : Bool
}

///|
/// Creates a fresh SHA-256 hasher initialized to the FIPS 180-4 IV with zero
/// buffered bytes and zero byte count.
///
/// `simd` (default `true`) selects the compression path used by `write` and
/// `digest` for the lifetime of this hasher and is preserved by `reset()` and
/// `copy()`: on `native` and `wasm` `simd=true` uses the `V128` SIMD kernel and
/// `simd=false` uses scalar; on `wasm-gc` and `js` both use scalar. Returned
/// value is an independent mutable reference (does not alias any other
/// hasher). Never raises.
///
/// ```mbt check
/// test {
///   let h = @sha256.Hasher::new(simd=false)
///   h.write(b"abc")
///   assert_eq(h.digest(), @sha256.hash(b"abc"))
/// }
/// ```
pub fn Hasher::new(simd~ : Bool = true) -> Hasher {
  let h = FixedArray::make(8, 0U)
  for i in 0..<8 {
    h.unsafe_set(i, iv256.unsafe_get(i))
  }
  {
    h,
    buf: FixedArray::make(block_len_bytes, b'\x00'),
    used: 0,
    n_bytes: 0UL,
    simd,
  }
}

///|
/// Appends all bytes of `data` to this hasher in place.
///
/// Arbitrary chunk sizes (including 0 bytes and partial blocks) and arbitrary
/// view byte offsets/alignments are accepted; bytes outside the view are never
/// read. Full 64-byte blocks are compressed directly from the input view (plus
/// any previously buffered tail bytes first); remaining `< 64` bytes are
/// buffered for the next `write` or `digest`. `self.n_bytes` accumulates the
/// total message byte count modulo `2^64`. Mutates `self`; returns `Unit`;
/// never raises and never mutates `data`.
///
/// ```mbt check
/// test {
///   let h = @sha256.Hasher::new()
///   h.write(b"a")
///   h.write(b"bc")
///   assert_eq(h.digest(), @sha256.hash(b"abc"))
/// }
/// ```
pub fn Hasher::write(self : Hasher, data : BytesView) -> Unit {
  let len = data.length()
  self.n_bytes = self.n_bytes + len.to_uint64()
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
/// Returns the 32-byte SHA-256 digest of all bytes written so far without
/// consuming or otherwise mutating this hasher.
///
/// Works on a copied 8-word chaining state and a fresh zero-initialized local
/// 128-byte padding buffer (`self.buf` and `self.h` are not modified). After
/// `digest()`, the same hasher can accept further `write()` calls as if
/// `digest()` had not been called, and repeated `digest()` calls return equal
/// fresh `Bytes` values (`digest` does not alias prior outputs). Never raises.
/// Honors `self.simd` subject to the same backend rules as `hash`.
///
/// ```mbt check
/// test {
///   let h = @sha256.Hasher::new()
///   h.write(b"ab")
///   let first = h.digest()
///   h.write(b"c")
///   assert_eq(first, @sha256.hash(b"ab"))
///   assert_eq(h.digest(), @sha256.hash(b"abc"))
/// }
/// ```
pub fn Hasher::digest(self : Hasher) -> Bytes {
  let state = FixedArray::make(8, 0U)
  for i in 0..<8 {
    state.unsafe_set(i, self.h.unsafe_get(i))
  }
  let pad_buf = FixedArray::make(128, b'\x00')
  if self.used > 0 {
    pad_buf.blit_from_bytes(
      0,
      self.buf.unsafe_reinterpret_as_bytes(),
      0,
      self.used,
    )
  }
  pad_and_digest(state, pad_buf, self.used, self.n_bytes * 8UL, self.simd)
}

///|
/// Resets this hasher to its initial SHA-256 state (IV chaining value, zero
/// buffered bytes, zero byte count) in place.
///
/// Preserves the `simd` flag chosen at `Hasher::new` (and in `copy()`). Existing
/// aliases of `self` see the reset; previously returned digests and independent
/// copies are unaffected. Never raises; returns `Unit`.
///
/// ```mbt check
/// test {
///   let h = @sha256.Hasher::new()
///   h.write(b"ignored")
///   h.reset()
///   assert_eq(h.digest(), @sha256.hash(b""))
/// }
/// ```
pub fn Hasher::reset(self : Hasher) -> Unit {
  for i in 0..<8 {
    self.h.unsafe_set(i, iv256.unsafe_get(i))
  }
  self.used = 0
  self.n_bytes = 0UL
}

///|
/// Returns a deeply independent copy of this hasher.
///
/// The new `Hasher` has its own freshly allocated 8-word chaining array and
/// 64-byte block buffer with identical contents, `used` count, `n_bytes` byte
/// count, and `simd` flag. Subsequent `write`, `digest`, or `reset` on either
/// hasher never affects the other. Never raises.
///
/// ```mbt check
/// test {
///   let h = @sha256.Hasher::new()
///   h.write(b"foo")
///   let c = h.copy()
///   h.write(b"bar")
///   c.write(b"baz")
///   assert_eq(h.digest(), @sha256.hash(b"foobar"))
///   assert_eq(c.digest(), @sha256.hash(b"foobaz"))
/// }
/// ```
pub fn Hasher::copy(self : Hasher) -> Hasher {
  {
    h: self.h.copy(),
    buf: self.buf.copy(),
    used: self.used,
    n_bytes: self.n_bytes,
    simd: self.simd,
  }
}
