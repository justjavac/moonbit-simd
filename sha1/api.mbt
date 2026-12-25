///|
/// Serializes 5-word chaining state `state` (`state.length() == 5` invariant)
/// into a freshly allocated 20-byte big-endian `Bytes` buffer (zero-copy view of
/// a fresh `FixedArray[Byte]` never mutated or shared afterwards).
fn state_to_digest_bytes(state : FixedArray[UInt32]) -> Bytes {
  let out = FixedArray::make(digest_len_bytes, b'\x00')
  for i in 0..<5 {
    out.unsafe_write_uint32_be(i * 4, state.unsafe_get(i))
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Applies FIPS 180-4 padding to `tail_len` tail bytes already placed in
/// `pad_buf[0..<tail_len]` (`pad_buf` has length 128 and is freshly zeroed, so
/// zero bytes are already present beyond `tail_len`), writes the 64-bit
/// big-endian bit length `bit_len` at offset `total - 8` where `total` is 64 when
/// `tail_len < 56` and 128 otherwise, compresses the 1 or 2 resulting blocks via
/// `compress_dispatch` into local `state`, and returns a fresh 20-byte digest.
/// Mutates only caller-owned local `state` and `pad_buf`.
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
/// Computes the FIPS 180-4 SHA-1 digest (20 bytes, 160 bits) of `input` in one shot.
///
/// SHA-1 is cryptographically broken for collision resistance and is intended
/// for legacy interoperability (Git object IDs, UUIDv5, WebSocket handshakes,
/// HMAC-SHA1) only, not new collision-resistant signatures.
///
/// Parameters and behavior:
/// - `input`: borrowed read-only byte view. May be empty (`input.length() == 0`),
///   unaligned, or a partial subview at any `start_offset()`; only bytes in
///   `[0, input.length())` of the view are hashed and bytes before or after the
///   view are never read or included. Never mutates or retains `input`.
/// - `simd`: kernel selector (default `true`). On `native` and `wasm`, `true`
///   compresses every full 64-byte block (message blocks and padded final blocks)
///   with the `V128` `i32x4` 4-word message-schedule kernel plus scalar `UInt32`
///   rounds (no minimum length threshold); `false` always uses the scalar
///   schedule and rounds. On `wasm-gc` and `js`, both values use the scalar
///   kernel. All settings and backends return identical digests.
///
/// Returns a freshly allocated 20-byte `Bytes` that never aliases `input` or any
/// earlier result. Never raises; FIPS 180-4's 64-bit big-endian length field
/// encodes `(input.length() * 8) mod 2^64` bits.
///
/// ```mbt check
/// test {
///   let abc = b"\xa9\x99\x3e\x36\x47\x06\x81\x6a\xba\x3e\x25\x71\x78\x50\xc2\x6c\x9c\xd0\xd8\x9d"
///   assert_eq(@sha1.hash(b"abc"), abc)
///   assert_eq(@sha1.hash(b"abc", simd=false), abc)
///   assert_eq(
///     @sha1.hash(b""),
///     b"\xda\x39\xa3\xee\x5e\x6b\x4b\x0d\x32\x55\xbf\xef\x95\x60\x18\x90\xaf\xd8\x07\x09",
///   )
///   assert_eq(@sha1.hash(b"abc").length(), 20)
/// }
/// ```
pub fn hash(input : BytesView, simd~ : Bool = true) -> Bytes {
  let state = FixedArray::make(5, 0U)
  for i in 0..<5 {
    state.unsafe_set(i, iv.unsafe_get(i))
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
/// Computes SHA-1 digests for a batch of independent messages in one call.
///
/// Parameters and semantics:
/// - `inputs`: array of borrowed `BytesView` messages. Messages may have
///   arbitrary, mutually unequal lengths (including empty views and unaligned
///   offsets) and views may alias one another's backing `Bytes`; no view is
///   mutated or retained after return. An empty array `[]` returns an empty
///   array `[]`.
/// - `simd`: selects batch kernel (default `true`). On `native` and `wasm`,
///   `simd=true` processes consecutive groups of 4 messages
///   `(inputs[4*g .. 4*g+3])` through the 4-lane `V128` multi-buffer kernel (5
///   `i32x4` chaining vectors, vector schedule expansion, lane-local rounds,
///   masked feed-forward for unequal block counts inside each 4-message group),
///   and hashes the last `inputs.length() % 4` messages (`0..3` messages) with
///   scalar `hash(..., simd=false)`. With `simd=false` every message runs scalar.
///   On `wasm-gc` and `js` every message runs scalar for both `simd` values.
///
/// Returns a freshly allocated `Array[Bytes]` of length `inputs.length()` with
/// freshly allocated non-aliasing 20-byte digests (`result[j]` is the digest of
/// `inputs[j]`). Never raises and never aliases `inputs` buffers in its results.
///
/// ```mbt check
/// test {
///   let views : Array[BytesView] = [b"", b"abc", b"hello world"]
///   let got = @sha1.hash_many(views)
///   assert_eq(got, @sha1.hash_many(views, simd=false))
///   assert_eq(got.length(), 3)
///   assert_eq(got[0], @sha1.hash(b""))
///   assert_eq(got[1], @sha1.hash(b"abc"))
///   assert_eq(got[2], @sha1.hash(b"hello world"))
///   assert_eq(@sha1.hash_many([]).length(), 0)
/// }
/// ```
pub fn hash_many(
  inputs : Array[BytesView],
  simd~ : Bool = true,
) -> Array[Bytes] {
  let out = Array::make(inputs.length(), b"")
  hash_many_fill(inputs, out, simd)
  out
}

///|
/// Incremental FIPS 180-4 SHA-1 hasher with non-consuming `digest()`.
///
/// Reference and ownership semantics: `Hasher` is a MoonBit reference-typed
/// struct, so `let b = a` aliases the same state and `b.write(...)` or
/// `b.reset()` is visible through `a`. Call `copy()` for a deeply independent
/// instance (fresh chaining array and fresh block buffer). `Hasher` never
/// retains caller `BytesView` buffers: written bytes are either compressed into
/// the internal 5-word chaining state immediately or copied into the private
/// 64-byte block buffer.
///
/// Backend and `simd` behavior: `simd` chosen at `Hasher::new` (default `true`)
/// is retained for the lifetime of the hasher and preserved by `reset()` and
/// `copy()`. On `native` and `wasm`, `simd=true` runs the `V128` 4-word schedule
/// with scalar `UInt32` rounds on all full 64-byte blocks and `simd=false` runs
/// the scalar kernel; on `wasm-gc` and `js` both values run scalar.
///
/// SHA-1 is cryptographically broken against chosen-prefix collisions; use only
/// for legacy interoperability.
struct Hasher {
  h : FixedArray[UInt32]
  buf : FixedArray[Byte]
  mut used : Int32
  mut n_bytes : UInt64
  simd : Bool
}

///|
/// Creates a fresh incremental SHA-1 hasher initialized to the FIPS 180-4 IV,
/// zero buffered bytes, and zero total byte count.
///
/// `simd` (default `true`) selects the compression path for `write` and
/// `digest`: on `native` and `wasm`, `true` uses the `V128` schedule kernel on
/// full blocks and `false` uses scalar; on `wasm-gc` and `js` both use scalar.
/// The returned `Hasher` is an independent mutable reference sharing no mutable
/// arrays with any other hasher. Never raises.
///
/// ```mbt check
/// test {
///   let h = @sha1.Hasher::new(simd=false)
///   h.write(b"abc")
///   assert_eq(h.digest(), @sha1.hash(b"abc"))
/// }
/// ```
pub fn Hasher::new(simd~ : Bool = true) -> Hasher {
  let h = FixedArray::make(5, 0U)
  for i in 0..<5 {
    h.unsafe_set(i, iv.unsafe_get(i))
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
/// Accepts any chunk length including `0` (no-op write at any view offset) and
/// arbitrary unaligned `BytesView` subviews; only bytes inside the view are
/// read and `data` is never mutated or retained. Complete 64-byte blocks are
/// compressed immediately (after filling any previously buffered partial block
/// to 64 bytes) and remaining `< 64` bytes are copied into `self.buf` for the
/// next `write` or `digest`. `self.n_bytes` accumulates total bytes modulo
/// `2^64`. Mutates `self` in place (visible through all aliases of `self`),
/// returns `Unit`, and never raises. Honors `self.simd` per `Hasher::new`.
///
/// ```mbt check
/// test {
///   let h = @sha1.Hasher::new()
///   h.write(b"a")
///   h.write(b"")
///   h.write(b"bc")
///   assert_eq(h.digest(), @sha1.hash(b"abc"))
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
/// Returns the 20-byte SHA-1 digest of all bytes written so far without
/// consuming or mutating this hasher.
///
/// Computes on a fresh 5-word copy of `self.h` and a fresh zeroed 128-byte
/// padding buffer holding a copy of `self.buf[0..<self.used]` (appends `0x80`,
/// zeros to byte 56 modulo 64, and big-endian `(self.n_bytes * 8) mod 2^64` bit
/// length). `self.h`, `self.buf`, `self.used`, and `self.n_bytes` are unchanged,
/// so subsequent `write` calls continue the exact pre-`digest()` message and
/// repeated `digest()` calls on unchanged state return equal results. Each call
/// returns a freshly allocated 20-byte `Bytes` that does not alias prior digests
/// or `self`. Never raises. Honors `self.simd` per `hash` backend rules.
///
/// ```mbt check
/// test {
///   let h = @sha1.Hasher::new()
///   h.write(b"ab")
///   let first = h.digest()
///   h.write(b"c")
///   assert_eq(first, @sha1.hash(b"ab"))
///   assert_eq(h.digest(), @sha1.hash(b"abc"))
/// }
/// ```
pub fn Hasher::digest(self : Hasher) -> Bytes {
  let state = FixedArray::make(5, 0U)
  for i in 0..<5 {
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
/// Resets this hasher in place to its initial state: FIPS 180-4 IV chaining
/// words, `used = 0`, and `n_bytes = 0`, while preserving `self.simd`.
///
/// Because `Hasher` has reference semantics, all existing aliases of `self`
/// observe the reset. Previously returned digest `Bytes` values and independent
/// `copy()` instances are unaffected. Any stale bytes in `self.buf` past index
/// `0` are never read until overwritten because only `0..<self.used` bytes are
/// copied at `digest()` or compressed at `write()`. Never raises.
///
/// ```mbt check
/// test {
///   let h = @sha1.Hasher::new(simd=false)
///   h.write(b"ignored")
///   h.reset()
///   assert_eq(h.digest(), @sha1.hash(b""))
/// }
/// ```
pub fn Hasher::reset(self : Hasher) -> Unit {
  for i in 0..<5 {
    self.h.unsafe_set(i, iv.unsafe_get(i))
  }
  self.used = 0
  self.n_bytes = 0UL
}

///|
/// Returns a deeply independent copy of this hasher at its current state.
///
/// Allocates fresh 5-word chaining array `h` and 64-byte buffer `buf` via
/// `FixedArray.copy()`, and copies `used`, `n_bytes`, and `simd`. Subsequent
/// `write`, `reset`, or `digest` calls on the copy or on the original never
/// affect the other (`physical_equal` on their backing arrays is false).
/// Previously returned digests are unaffected. Never raises.
///
/// ```mbt check
/// test {
///   let h = @sha1.Hasher::new()
///   h.write(b"foo")
///   let c = h.copy()
///   h.write(b"bar")
///   c.write(b"baz")
///   assert_eq(h.digest(), @sha1.hash(b"foobar"))
///   assert_eq(c.digest(), @sha1.hash(b"foobaz"))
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
