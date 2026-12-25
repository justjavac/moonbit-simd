///|
/// Computes the RFC 1321 MD5 digest (16 bytes) of `input` in one shot.
///
/// Parameters and results:
/// - `input`: message bytes borrowed read-only during the call. Any length
///   (including `0`) and any `BytesView` byte offset or alignment are supported;
///   only bytes inside the view are read and `input` is never mutated or
///   retained. The returned `Bytes` is a freshly allocated 16-byte value in
///   RFC 1321 little-endian word order and shares no storage with `input` or
///   any other call's result.
/// - `simd`: default `true`. A single MD5 stream chains serially over 64-byte
///   blocks and its schedule is a fixed permutation of the 16 input words, so
///   single-stream `hash` runs the scalar `UInt32` round kernel on every backend
///   (`native`, `wasm`, `wasm-gc`, `js`) for BOTH `simd = true` and
///   `simd = false`. The two settings always return byte-identical digests.
///   For `V128` 4-lane parallel multi-buffer hashing, use `hash_many` with
///   `simd = true` on `native` or `wasm`.
///
/// Never raises and never fails on any in-memory `BytesView`. The encoded bit
/// length is `(length_bytes * 8) mod 2^64` per RFC 1321.
///
/// Security note: MD5 is cryptographically broken (practical collisions and
/// chosen-prefix collisions exist). Use it only for legacy interoperability
/// (checksums, ETags, Content-MD5, non-adversarial fingerprints), never for
/// security-critical authentication or collision resistance.
///
/// ```mbt check
/// test {
///   let expected = b"\x90\x01\x50\x98\x3c\xd2\x4f\xb0\xd6\x96\x3f\x7d\x28\xe1\x7f\x72"
///   assert_eq(@md5.hash(b"abc"), expected)
///   assert_eq(@md5.hash(b"abc", simd=false), expected)
///   assert_eq(
///     @md5.hash(b""),
///     b"\xd4\x1d\x8c\xd9\x8f\x00\xb2\x04\xe9\x80\x09\x98\xec\xf8\x42\x7e",
///   )
///   assert_eq(@md5.hash(b"abc").length(), 16)
/// }
/// ```
pub fn hash(input : BytesView, simd~ : Bool = true) -> Bytes {
  let _ = simd
  hash_scalar_one(input)
}

///|
/// Computes the RFC 1321 MD5 digests of a batch of independent messages.
///
/// Returns a freshly allocated `Array[Bytes]` of `inputs.length()` freshly
/// allocated 16-byte `Bytes` digests in the same order as `inputs`:
/// `result[j]` equals `hash(inputs[j])` for every `j`. An empty `inputs`
/// (`[]`) returns a fresh empty array (`length() == 0`). Messages may have
/// arbitrary unequal lengths (including `0`) and arbitrary `BytesView` byte
/// offsets and alignments. Neither `inputs` nor its views are mutated or
/// retained, and returned digests never alias each other.
///
/// `simd` dispatch behavior:
/// - `simd = false` on all backends: scalar `UInt32` rounds for every message.
/// - `simd = true` on `native` (SSE2 baseline, no SSSE3 or SHA-NI assumed) and
///   `wasm` (linear-memory Wasm SIMD128): consecutive groups of 4 messages
///   `inputs[4*g + l]` are hashed in lane `l` of the 4-lane `V128` `i32x4`
///   multi-buffer kernel ported from `ashbob999/md5-simd` (lane-per-message
///   vertical state layout, padded blocks staged per lane for unequal lengths
///   with masked feed-forward `v128_bitselect` once a lane finishes its blocks).
///   The final `inputs.length() % 4` messages (when not a multiple of 4) are
///   hashed with the scalar kernel.
/// - `simd = true` on `wasm-gc` and `js`: scalar fallback (same scalar loop as
///   `simd = false` on every message; no `V128` kernel is used on these targets).
///
/// Never raises. Output byte lengths and bit lengths follow RFC 1321.
///
/// ```mbt check
/// test {
///   let views : Array[BytesView] = [b"", b"abc", b"md5 batch"]
///   let a = @md5.hash_many(views)
///   let b = @md5.hash_many(views, simd=false)
///   assert_eq(a, b)
///   assert_eq(a.length(), 3)
///   assert_eq(a[1], @md5.hash(b"abc"))
///   assert_eq(a[0], @md5.hash(b""))
///   assert_eq(@md5.hash_many([]).length(), 0)
/// }
/// ```
pub fn hash_many(
  inputs : Array[BytesView],
  simd~ : Bool = true,
) -> Array[Bytes] {
  let out : Array[Bytes] = Array::make(inputs.length(), b"")
  hash_many_fill(inputs, out, simd)
  out
}

///|
/// Incremental RFC 1321 MD5 hasher with non-consuming `digest()`.
///
/// `Hasher` is a mutable reference-typed struct (MoonBit structs have reference
/// semantics): `let b = a` aliases the same state, so `b.write(...)` or
/// `b.reset()` also affects `a`. Call `copy()` to obtain a deeply independent
/// hasher with its own chaining array and block buffer. `digest()` never mutates
/// the receiver, so more bytes may be written after reading a digest.
///
/// Because single-stream MD5 compression chains serially over blocks, `Hasher`
/// uses the scalar `UInt32` round kernel on all four backends for both
/// `simd = true` and `simd = false`; the `simd` flag is retained for API
/// consistency, reported behavior documentation, and preserved by `reset()`
/// and `copy()`. Total message byte count is tracked in two `UInt32` halves
/// (`lo`/`hi`, no `UInt64` BigInt on `js`) and encoded modulo `2^64` bits.
struct Hasher {
  h : FixedArray[UInt32]
  buf : FixedArray[Byte]
  mut used : Int32
  mut lo : UInt32
  mut hi : UInt32
  simd : Bool
}

///|
/// Creates a fresh MD5 streaming hasher initialized to the RFC 1321 IV
/// (`0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476`), zero buffered bytes, and
/// zero byte count.
///
/// `simd` (default `true`) is stored for the lifetime of the hasher and
/// preserved by `reset()` and `copy()`. On every backend (`native`, `wasm`,
/// `wasm-gc`, `js`), both `simd = true` and `simd = false` run the scalar
/// `UInt32` block compression kernel because single-stream MD5 is serial;
/// `hash_many` provides 4-lane `V128` acceleration on `native` and `wasm`.
/// The returned hasher is a fresh independent reference that aliases no other
/// hasher. Never raises.
///
/// ```mbt check
/// test {
///   let h = @md5.Hasher::new(simd=false)
///   h.write(b"abc")
///   assert_eq(h.digest(), @md5.hash(b"abc"))
/// }
/// ```
pub fn Hasher::new(simd~ : Bool = true) -> Hasher {
  let h = FixedArray::make(4, 0U)
  h.unsafe_set(0, IV_A)
  h.unsafe_set(1, IV_B)
  h.unsafe_set(2, IV_C)
  h.unsafe_set(3, IV_D)
  {
    h,
    buf: FixedArray::make(BLOCK_BYTES, b'\x00'),
    used: 0,
    lo: 0U,
    hi: 0U,
    simd,
  }
}

///|
/// Appends all bytes of `data` to this streaming hasher in place.
///
/// `data` may be any byte view: empty (`length() == 0` is a no-op for content and
/// length), partial blocks, or unaligned subviews at arbitrary byte offsets.
/// Bytes outside the view are never read. `data` is borrowed read-only during
/// the call, never mutated, and never retained by the hasher (bytes needed later
/// are copied into the internal 64-byte buffer and full blocks are compressed
/// immediately). Full 64-byte blocks are compressed with scalar `UInt32` rounds
/// directly from `data` after filling any previously buffered partial block.
///
/// Mutates `self` and every alias of `self`; previously returned `digest()`
/// values and independent `copy()` instances are unaffected. Total byte count
/// wraps modulo `2^64` and bit length wraps modulo `2^64` per RFC 1321. Never
/// raises and returns `Unit`.
///
/// ```mbt check
/// test {
///   let h = @md5.Hasher::new()
///   h.write(b"a")
///   h.write(b"")
///   h.write(b"bc")
///   assert_eq(h.digest(), @md5.hash(b"abc"))
/// }
/// ```
pub fn Hasher::write(self : Hasher, data : BytesView) -> Unit {
  let len = data.length()
  if len == 0 {
    return
  }
  // Track byte count modulo 2^64 in two UInt32 words (pure UInt32 on JS).
  // `0 <= len < 2^31` so `add < 2^31`: carry out of low word is 0 or 1 and
  // high word increment is just `carry` modulo `2^32`.
  let add = len.reinterpret_as_uint()
  let nlo = self.lo + add
  let carry = if nlo < self.lo { 1U } else { 0U }
  self.lo = nlo
  self.hi = self.hi + carry
  let src = data.data()
  let base = data.start_offset()
  let mut pos = 0
  if self.used > 0 {
    let room = BLOCK_BYTES - self.used
    let left = len - pos
    let take = if room < left { room } else { left }
    // SAFETY: `0 < self.used < 64`, `take <= room = 64 - self.used`, and
    // `take <= left = len` so both destination and source ranges are in bounds.
    self.buf.blit_from_bytes(self.used, src, base + pos, take)
    self.used += take
    pos += take
    if self.used == BLOCK_BYTES {
      compress_scalar_fixed(self.h, self.buf)
      self.used = 0
    }
  }
  let nblocks = (len - pos) / BLOCK_BYTES
  for _i in 0..<nblocks {
    // SAFETY: loop runs `nblocks = (len - pos_initial) / 64` times advancing
    // `pos` by 64 each time, so `base + pos + 64 <= base + len <= src.length()`.
    compress_scalar_block_bytes(self.h, src, base + pos)
    pos += BLOCK_BYTES
  }
  let tail = len - pos
  if tail > 0 {
    self.buf.blit_from_bytes(0, src, base + pos, tail)
    self.used = tail
  }
}

///|
/// Returns the 16-byte MD5 digest of all bytes written so far without consuming
/// or mutating this hasher.
///
/// Finalization runs on a fresh copy of the 4-word chaining state and a fresh
/// zero-initialized 64-byte local block buffer (`self.h`, `self.buf`,
/// `self.used`, `self.lo`, and `self.hi` are never modified). Padding appends
/// `0x80` at byte `self.used`, zero bytes up to offset 56 modulo 64 (compressing
/// an intermediate block first when `self.used >= 56`), and the 64-bit
/// little-endian bit length `((hi * 2^32 + lo) * 8) mod 2^64`.
///
/// Repeated calls return equal, freshly allocated `Bytes` values that do not
/// alias each other or any previous digest. After `digest()`, subsequent
/// `write()` calls continue the exact message stream as if `digest()` had not
/// been called. Never raises.
///
/// ```mbt check
/// test {
///   let h = @md5.Hasher::new()
///   h.write(b"ab")
///   let first = h.digest()
///   assert_eq(first, h.digest())
///   h.write(b"c")
///   assert_eq(first, @md5.hash(b"ab"))
///   assert_eq(h.digest(), @md5.hash(b"abc"))
/// }
/// ```
pub fn Hasher::digest(self : Hasher) -> Bytes {
  let st = self.h.copy()
  let block = FixedArray::make(BLOCK_BYTES, b'\x00')
  // Invariant maintained by `write`: `self.used` is always in `0..<64`.
  if self.used > 0 {
    block.blit_from_bytes(
      0,
      self.buf.unsafe_reinterpret_as_bytes(),
      0,
      self.used,
    )
  }
  block.unsafe_set(self.used, b'\x80')
  if self.used >= 56 {
    compress_scalar_fixed(st, block)
    block.fill(b'\x00')
  }
  block.unsafe_write_uint32_le(56, self.lo << 3)
  block.unsafe_write_uint32_le(60, (self.hi << 3) + (self.lo >> 29))
  compress_scalar_fixed(st, block)
  lane_digest_bytes(
    st.unsafe_get(0),
    st.unsafe_get(1),
    st.unsafe_get(2),
    st.unsafe_get(3),
  )
}

///|
/// Resets this hasher to its initial post-constructor state in place.
///
/// Restores the RFC 1321 IV in `self.h` and sets `used = 0`, `lo = 0`, `hi = 0`.
/// Stale bytes in `self.buf` are never read because both `write` and `digest`
/// only read `0..<self.used`. Preserves the `simd` flag chosen at `Hasher::new`
/// (or in `copy()`). Existing aliases of `self` observe the reset; independent
/// copies and previously returned digests are unaffected. Never raises.
///
/// ```mbt check
/// test {
///   let h = @md5.Hasher::new()
///   h.write(b"ignored")
///   h.reset()
///   assert_eq(h.digest(), @md5.hash(b""))
/// }
/// ```
pub fn Hasher::reset(self : Hasher) -> Unit {
  self.h.unsafe_set(0, IV_A)
  self.h.unsafe_set(1, IV_B)
  self.h.unsafe_set(2, IV_C)
  self.h.unsafe_set(3, IV_D)
  self.used = 0
  self.lo = 0U
  self.hi = 0U
}

///|
/// Returns a deeply independent copy of this hasher at its current state.
///
/// Allocates fresh `h` (4-word chaining array) and `buf` (64-byte block buffer)
/// copies with identical contents and copies `used`, `lo`, `hi`, and `simd` by
/// value. Subsequent `write`, `digest`, or `reset` calls on either hasher never
/// affect the other. Never raises.
///
/// ```mbt check
/// test {
///   let h = @md5.Hasher::new()
///   h.write(b"foo")
///   let c = h.copy()
///   h.write(b"bar")
///   c.write(b"baz")
///   assert_eq(h.digest(), @md5.hash(b"foobar"))
///   assert_eq(c.digest(), @md5.hash(b"foobaz"))
/// }
/// ```
pub fn Hasher::copy(self : Hasher) -> Hasher {
  {
    h: self.h.copy(),
    buf: self.buf.copy(),
    used: self.used,
    lo: self.lo,
    hi: self.hi,
    simd: self.simd,
  }
}
