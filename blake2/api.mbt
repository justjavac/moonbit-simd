///|
/// 128-bit BLAKE2b byte counter split into low (`lo`) and high (`hi`) 64-bit words.
///
/// `lo` wraps modulo `2^64` and increments `hi` on unsigned wraparound; mutable
/// reference struct shared only by its owning hasher (deep-copied by `copy()`).
priv struct ByteCounter {
  mut lo : UInt64
  mut hi : UInt64
}

///|
/// Creates a zeroed 128-bit byte counter.
fn ByteCounter::new() -> ByteCounter {
  { lo: 0UL, hi: 0UL, }
}

///|
/// Adds `delta` bytes to this counter in place with carry from `lo` to `hi`.
fn ByteCounter::add(self : ByteCounter, delta : UInt64) -> Unit {
  let nlo = self.lo + delta
  if nlo < self.lo {
    self.hi += 1UL
  }
  self.lo = nlo
}

///|
/// Returns `(lo, hi)` after adding `delta` without mutating this counter.
fn ByteCounter::after(self : ByteCounter, delta : UInt64) -> (UInt64, UInt64) {
  let nlo = self.lo + delta
  let nhi = if nlo < self.lo { self.hi + 1UL } else { self.hi }
  (nlo, nhi)
}

///|
/// Returns an independent copy of this counter's `lo` and `hi` values.
fn ByteCounter::copy(self : ByteCounter) -> ByteCounter {
  { lo: self.lo, hi: self.hi, }
}

///|
/// Initializes the 8 BLAKE2b chaining words for sequential mode into `h`.
///
/// Parameter block word 0 XORs `digest_length` (byte 0), `key_length` (byte 1),
/// `fanout = 1` (byte 2), and `max_depth = 1` (byte 3): `0x01010000` plus key and
/// digest lengths. Salt, personalization, leaf length, node offset, node depth,
/// and inner hash length are all zero, so `h[1..8]` stay equal to `iv_words`.
fn init_h_into(h : FixedArray[UInt64], length : Int32, key_len : Int32) -> Unit {
  for i in 0..<8 {
    h.unsafe_set(i, iv_words[i])
  }
  let param0 = 0x01010000UL ^ (key_len.to_uint64() << 8) ^ length.to_uint64()
  h.unsafe_set(0, iv_words[0] ^ param0)
}

///|
/// Serializes the first `length` bytes of chaining words `h` in little-endian
/// order into a freshly allocated exact-length `Bytes` value.
fn serialize_digest(h : FixedArray[UInt64], length : Int32) -> Bytes {
  let out = FixedArray::make(length, b'\x00')
  let full_words = length / 8
  for w in 0..<full_words {
    out.unsafe_write_uint64_le(w * 8, h.unsafe_get(w))
  }
  let tail_start = full_words * 8
  if tail_start < length {
    let word = h.unsafe_get(full_words)
    for i in tail_start..<length {
      out.unsafe_set(i, (word >> ((i - tail_start) * 8)).to_byte())
    }
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Incremental BLAKE2b hasher with non-consuming finalization and keyed support.
///
/// `Hasher` is a reference-typed struct: assignment (`let b = a`) aliases the
/// same mutable state, and `write`/`reset` through one alias are visible through
/// all aliases. Use `copy()` to obtain an independent deep copy of the chaining
/// state, byte counter, key-block snapshot, and pending block buffer. Calling
/// `digest()` never mutates the logical message state, so more bytes can be
/// written afterwards. The hasher never retains a reference to a caller's key
/// or message `BytesView`.
struct Hasher {
  length : Int32
  simd : Bool
  init_h : FixedArray[UInt64]
  init_buf : FixedArray[Byte]
  init_used : Int32
  h : FixedArray[UInt64]
  buf : FixedArray[Byte]
  mut used : Int32
  counter : ByteCounter
}

///|
/// Creates a BLAKE2b hasher with digest length `length` and optional `key`.
///
/// Parameters:
/// - `length`: digest size in bytes (`1..=64`, default `64`); it is part of the
///   BLAKE2b parameter block, so different lengths produce unrelated digests
///   rather than prefixes of a 64-byte digest.
/// - `key`: optional MAC key of `0..=64` bytes (default `b""`). An empty key is
///   identical to unkeyed BLAKE2b. When non-empty, a key block padded with zeros
///   to 128 bytes is preloaded as the first block (its byte counter contribution
///   is 128); the key bytes are copied immediately and never aliased afterwards.
/// - `simd`: selects compression path (`true` by default). On `native` and
///   linear-memory `wasm`, `simd=true` runs the `V128` `i64x2` SIMD kernel and
///   `simd=false` runs scalar `UInt64` rounds. On `wasm-gc` and `js`, both
///   settings run the scalar kernel. Both settings always return identical
///   BLAKE2b digests.
///
/// Raises `InvalidLength(length)` if `length` is outside `1..=64` and
/// `InvalidKeyLength(length)` if `key.length()` exceeds `64` (digest length is
/// validated first when both are invalid). Validation failure mutates nothing.
///
/// ```mbt check
/// test {
///   let h = @blake2.Hasher::new(length=32, key=b"secret")
///   h.write(b"hello")
///   assert_eq(h.digest(), @blake2.hash(b"hello", length=32, key=b"secret"))
/// }
/// ```
pub fn Hasher::new(
  length~ : Int32 = 64,
  key~ : BytesView = b"",
  simd~ : Bool = true,
) -> Hasher raise Blake2Error {
  if length < 1 || length > MAX_DIGEST_LEN {
    raise InvalidLength(length~)
  }
  let key_len = key.length()
  if key_len > MAX_KEY_LEN {
    raise InvalidKeyLength(length=key_len)
  }
  let init_h = FixedArray::make(8, 0UL)
  init_h_into(init_h, length, key_len)
  let init_buf = FixedArray::make(BLOCK_LEN, b'\x00')
  if key_len > 0 {
    init_buf.blit_from_bytes(0, key.data(), key.start_offset(), key_len)
  }
  let init_used = if key_len > 0 { BLOCK_LEN } else { 0 }
  let h = FixedArray::make(8, 0UL)
  for i in 0..<8 {
    h.unsafe_set(i, init_h.unsafe_get(i))
  }
  let buf = FixedArray::make(BLOCK_LEN, b'\x00')
  if init_used > 0 {
    buf.blit_from_bytes(0, init_buf.unsafe_reinterpret_as_bytes(), 0, BLOCK_LEN)
  }
  {
    length,
    simd,
    init_h,
    init_buf,
    init_used,
    h,
    buf,
    used: init_used,
    counter: ByteCounter::new(),
  }
}

///|
/// Compresses the current full 128-byte `buf` as a non-final block.
///
/// Caller guarantees `self.used == 128` and that more message input remains, so
/// this block is never the last block and `f0` stays zero. Advances the byte
/// counter by 128 (with carry) before compression and resets `self.used` to 0.
fn Hasher::compress_pending_full(self : Hasher) -> Unit {
  self.counter.add(BLOCK_LEN.to_uint64())
  let bb : Bytes = self.buf.unsafe_reinterpret_as_bytes()
  compress_block_dispatch(
    self.h,
    bb,
    0,
    self.counter.lo,
    self.counter.hi,
    false,
    self.simd,
  )
  self.used = 0
}

///|
/// Absorbs more message bytes into this hasher.
///
/// May be called any number of times with arbitrary view lengths (including
/// zero-length views) and unaligned offsets. Borrows `data` read-only during the
/// call and retains no reference to it. Mutates this hasher and every alias of
/// it; previously returned `digest()` `Bytes` values are unaffected. Implements
/// full-block deferral: a 128-byte block already in the buffer is only compressed
/// once further input arrives, never merely because the buffer became full, so
/// finalizing immediately afterwards still uses that block with `f0` set.
pub fn Hasher::write(self : Hasher, data : BytesView) -> Unit {
  let n = data.length()
  if n == 0 {
    return
  }
  let src = data.data()
  let base = data.start_offset()
  let mut pos = 0
  if self.used > 0 {
    let room = BLOCK_LEN - self.used
    let left = n - pos
    let take = if room < left { room } else { left }
    if take > 0 {
      self.buf.blit_from_bytes(self.used, src, base + pos, take)
      self.used += take
      pos += take
    }
    if pos < n {
      self.compress_pending_full()
    }
  }
  while n - pos > BLOCK_LEN {
    self.counter.add(BLOCK_LEN.to_uint64())
    compress_block_dispatch(
      self.h,
      src,
      base + pos,
      self.counter.lo,
      self.counter.hi,
      false,
      self.simd,
    )
    pos += BLOCK_LEN
  }
  let rem = n - pos
  if rem > 0 {
    self.buf.blit_from_bytes(0, src, base + pos, rem)
    self.used = rem
  }
}

///|
/// Returns the BLAKE2b digest of everything written so far.
///
/// This method is non-consuming and idempotent: calling it repeatedly returns
/// equal freshly allocated `Bytes`, and calling `write` afterwards continues
/// hashing from the exact same message state. It never mutates `self` or any
/// alias's observable state (chaining words, buffer, position, or counter):
/// final compression runs on local copies of `h` and a zero-padded 128-byte
/// block with counter `t + used` and final flag `f0 = all-ones` (`f1 = 0`).
/// The result always has exactly `self`'s configured `length` bytes and equals
/// `@blake2.hash` of the concatenated written bytes with the same `length` and
/// `key` on every backend and for both `simd` settings.
///
/// ```mbt check
/// test {
///   let h = @blake2.Hasher::new()
///   h.write(b"foo")
///   let first = h.digest()
///   assert_eq(first, h.digest())
///   h.write(b"bar")
///   assert_eq(h.digest(), @blake2.hash(b"foobar"))
///   assert_eq(first, @blake2.hash(b"foo"))
/// }
/// ```
pub fn Hasher::digest(self : Hasher) -> Bytes {
  let h_copy = FixedArray::make(8, 0UL)
  for i in 0..<8 {
    h_copy.unsafe_set(i, self.h.unsafe_get(i))
  }
  let block = FixedArray::make(BLOCK_LEN, b'\x00')
  if self.used > 0 {
    block.blit_from_bytes(
      0,
      self.buf.unsafe_reinterpret_as_bytes(),
      0,
      self.used,
    )
  }
  let (ft0, ft1) = self.counter.after(self.used.to_uint64())
  compress_block_dispatch(
    h_copy,
    block.unsafe_reinterpret_as_bytes(),
    0,
    ft0,
    ft1,
    true,
    self.simd,
  )
  serialize_digest(h_copy, self.length)
}

///|
/// Resets this hasher to its initial post-constructor state.
///
/// Restores the initial chaining snapshot (`init_h`), the initial pending
/// buffer (`init_buf`: the zero-padded 128-byte key block with `used = 128` when
/// keyed, or an empty buffer with `used = 0` when unkeyed), and resets the
/// 128-bit byte counter to zero. Preserves `length` and `simd`. Mutates this
/// hasher and every alias of it; independent `copy()` instances and previously
/// returned digests are unaffected.
///
/// ```mbt check
/// test {
///   let h = @blake2.Hasher::new(length=32, key=b"k")
///   h.write(b"discard me")
///   h.reset()
///   h.write(b"kept")
///   assert_eq(h.digest(), @blake2.hash(b"kept", length=32, key=b"k"))
/// }
/// ```
pub fn Hasher::reset(self : Hasher) -> Unit {
  for i in 0..<8 {
    self.h.unsafe_set(i, self.init_h.unsafe_get(i))
  }
  self.buf.blit_from_bytes(
    0,
    self.init_buf.unsafe_reinterpret_as_bytes(),
    0,
    BLOCK_LEN,
  )
  self.used = self.init_used
  self.counter.lo = 0UL
  self.counter.hi = 0UL
}

///|
/// Returns an independent deep copy of this hasher at its current state.
///
/// All mutable buffers and references — `h`, `buf`, `init_h`, `init_buf`, and
/// the `ByteCounter` object — are newly allocated and never shared with the
/// original, while scalars (`length`, `simd`, `used`) are copied by value.
/// Writing, resetting, or finalizing either hasher has no effect on the other.
/// `copy()` itself never mutates `self`.
///
/// ```mbt check
/// test {
///   let a = @blake2.Hasher::new(length=48)
///   a.write(b"shared")
///   let b = a.copy()
///   a.write(b"-left")
///   b.write(b"-right")
///   assert_eq(a.digest(), @blake2.hash(b"shared-left", length=48))
///   assert_eq(b.digest(), @blake2.hash(b"shared-right", length=48))
/// }
/// ```
pub fn Hasher::copy(self : Hasher) -> Hasher {
  let h = FixedArray::make(8, 0UL)
  for i in 0..<8 {
    h.unsafe_set(i, self.h.unsafe_get(i))
  }
  let init_h = FixedArray::make(8, 0UL)
  for i in 0..<8 {
    init_h.unsafe_set(i, self.init_h.unsafe_get(i))
  }
  let buf = FixedArray::make(BLOCK_LEN, b'\x00')
  buf.blit_from_bytes(0, self.buf.unsafe_reinterpret_as_bytes(), 0, BLOCK_LEN)
  let init_buf = FixedArray::make(BLOCK_LEN, b'\x00')
  init_buf.blit_from_bytes(
    0,
    self.init_buf.unsafe_reinterpret_as_bytes(),
    0,
    BLOCK_LEN,
  )
  {
    length: self.length,
    simd: self.simd,
    init_h,
    init_buf,
    init_used: self.init_used,
    h,
    buf,
    used: self.used,
    counter: self.counter.copy(),
  }
}

///|
/// Computes the BLAKE2b digest of `input` in one shot.
///
/// This implements single-stream sequential BLAKE2b (RFC 7693 / BLAKE2b spec
/// with `fanout = 1`, `max_depth = 1`, zero salt and personalization).
///
/// Parameters:
/// - `input`: message bytes; borrowed read-only with no alignment requirement
///   (subviews at any byte offset are supported) and never retained or mutated.
/// - `length`: output digest byte length in `1..=64` (default `64`); changing
///   `length` changes parameter-block word 0 rather than truncating a 64-byte
///   digest. The returned `Bytes` is freshly allocated with exact `length` bytes
///   and shares no storage with `input`.
/// - `key`: optional key of `0..=64` bytes (default `b""`); `key.length() == 0`
///   is unkeyed hashing and `key.length() > 0` is keyed hashing (MAC). For an
///   empty message with a non-empty key, the zero-padded 128-byte key block is
///   the final block and is compressed with counter `t = 128` and `f0` set.
/// - `simd`: when `true` on `native` or linear-memory `wasm`, full and final
///   blocks use the `V128` `i64x2` compression kernel; `simd=false` uses scalar
///   `UInt64` compression. On `wasm-gc` and `js`, `simd=true` falls back to
///   scalar compression. Both paths are exact BLAKE2b and produce identical
///   digests for identical inputs, `length`, and `key`.
///
/// Raises `InvalidLength(length)` when `length` is outside `1..=64` and
/// `InvalidKeyLength(length)` when `key.length()` is greater than `64`, before
/// reading any message bytes. Non-consuming streaming, `reset()`, and `copy()`
/// are available on `Hasher`.
///
/// ```mbt check
/// test {
///   let d = @blake2.hash(b"abc")
///   assert_eq(d.length(), 64)
///   assert_eq(@blake2.hash(b"abc", simd=false), d)
///   assert_eq(@blake2.hash(b"abc", length=32).length(), 32)
/// }
/// ```
pub fn hash(
  input : BytesView,
  length~ : Int32 = 64,
  key~ : BytesView = b"",
  simd~ : Bool = true,
) -> Bytes raise Blake2Error {
  if length < 1 || length > MAX_DIGEST_LEN {
    raise InvalidLength(length~)
  }
  let key_len = key.length()
  if key_len > MAX_KEY_LEN {
    raise InvalidKeyLength(length=key_len)
  }
  let h = FixedArray::make(8, 0UL)
  init_h_into(h, length, key_len)
  let counter = ByteCounter::new()
  if key_len > 0 {
    let kbuf = FixedArray::make(BLOCK_LEN, b'\x00')
    kbuf.blit_from_bytes(0, key.data(), key.start_offset(), key_len)
    let kb : Bytes = kbuf.unsafe_reinterpret_as_bytes()
    if input.length() == 0 {
      compress_block_dispatch(h, kb, 0, 128UL, 0UL, true, simd)
      return serialize_digest(h, length)
    }
    compress_block_dispatch(h, kb, 0, 128UL, 0UL, false, simd)
    counter.lo = 128UL
  }
  let b = input.data()
  let base = input.start_offset()
  let n = input.length()
  let mut pos = 0
  while n - pos > BLOCK_LEN {
    counter.add(BLOCK_LEN.to_uint64())
    compress_block_dispatch(
      h,
      b,
      base + pos,
      counter.lo,
      counter.hi,
      false,
      simd,
    )
    pos += BLOCK_LEN
  }
  let tail = n - pos
  let tbuf = FixedArray::make(BLOCK_LEN, b'\x00')
  if tail > 0 {
    tbuf.blit_from_bytes(0, b, base + pos, tail)
  }
  counter.add(tail.to_uint64())
  compress_block_dispatch(
    h,
    tbuf.unsafe_reinterpret_as_bytes(),
    0,
    counter.lo,
    counter.hi,
    true,
    simd,
  )
  serialize_digest(h, length)
}
