///|
/// Returns a newly allocated `FixedArray[UInt32]` with the same elements as `a`.
fn copy_u32_fixed(a : FixedArray[UInt32]) -> FixedArray[UInt32] {
  let n = a.length()
  let out = FixedArray::make(n, 0U)
  for i in 0..<n {
    out.unsafe_set(i, a.unsafe_get(i))
  }
  out
}

///|
/// Returns a newly allocated `FixedArray[Byte]` with the same elements as `a`.
fn copy_byte_fixed(a : FixedArray[Byte]) -> FixedArray[Byte] {
  let n = a.length()
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out.unsafe_set(i, a.unsafe_get(i))
  }
  out
}

///|
/// Initializes the 8 BLAKE2s chaining words into `h` (`h.length() >= 8`).
///
/// Sequential parameter block word 0 is `0x01010000 ^ (key_len << 8) ^ out_len`
/// (`digest_length` in byte 0, `key_length` in byte 1, `fanout = 1` in byte 2,
/// `max_depth = 1` in byte 3). Salt, personalization, leaf length, node offset,
/// node depth, inner length, and `last_node` are all zero, so `h[1..8]` equal
/// `IV[1..8]` and only `h[0]` XORs `param0` into `IV[0]`.
fn init_h_into(
  h : FixedArray[UInt32],
  out_len : Int32,
  key_len : Int32,
) -> Unit {
  for i in 0..<8 {
    h.unsafe_set(i, iv_words.unsafe_get(i))
  }
  let param0 = 0x01010000U ^
    (key_len.reinterpret_as_uint() << 8) ^
    out_len.reinterpret_as_uint()
  h.unsafe_set(0, iv_words.unsafe_get(0) ^ param0)
}

///|
/// Serializes the first `out_len` bytes of chaining words `h` little-endian.
///
/// Allocates and returns a fresh `FixedArray[Byte]` of exact length `out_len`
/// reinterpreted as `Bytes`. Byte extraction uses explicit shifts on `UInt32`
/// words, so byte order is independent of host endianness.
fn serialize_digest(h : FixedArray[UInt32], out_len : Int32) -> Bytes {
  let out = FixedArray::make(out_len, b'\x00')
  for i in 0..<out_len {
    let word = h.unsafe_get(i / 4)
    let shift = i % 4 * 8
    out.unsafe_set(i, ((word >> shift) & 0xFFU).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Incremental BLAKE2s hash and keyed MAC with non-consuming `digest()`.
///
/// `Blake2s` is a reference-typed struct: assignment (`let b = a`) aliases the
/// same mutable state, and `write`/`reset` through one alias are visible through
/// all aliases. Use `copy()` for an independent deep copy. The digest length,
/// initial parameterized chaining words, and an owned zero-padded 64-byte initial
/// key-block snapshot are retained privately so `reset()` can restore the exact
/// post-`new` state; the caller's `key` view and all `write`/`hash` input views
/// are borrowed read-only during the call, copied as needed, and never retained
/// or mutated. Mutating caller key storage after `new` never affects this state.
///
/// Backend and `simd` behavior: on `native` and linear-memory `wasm`, `simd=true`
/// runs the four-vector `u32x4` `V128` row kernel for every compressed block
/// (non-final bulk blocks and the final zero-padded block alike); `simd=false`
/// runs the scalar `UInt32` 10-round kernel on every backend. On `wasm-gc` and
/// `js`, `simd=true` falls back to the scalar `UInt32` kernel. All settings and
/// backends produce identical BLAKE2s digests.
struct Blake2s {
  out_len : Int32
  simd : Bool
  h0 : FixedArray[UInt32]
  init_buf : FixedArray[Byte]
  init_used : Int32
  h : FixedArray[UInt32]
  buf : FixedArray[Byte]
  mut used : Int32
  mut t0 : UInt32
  mut t1 : UInt32
}

///|
/// Creates an incremental BLAKE2s hasher (or keyed MAC) with parameters copied.
///
/// Parameters:
/// - `out_len`: digest byte length in `1..=32` (default `32`). It is part of the
///   BLAKE2s parameter block XORed into `h[0]`, so a 16-byte digest is NOT a
///   prefix of the 32-byte digest of the same message.
/// - `key`: optional MAC key of `0..=32` bytes (default `b""`). An empty key
///   (`length() == 0`, even a zero-length subview with non-zero start offset)
///   selects unkeyed BLAKE2s. When non-empty, the key is zero-padded to a 64-byte
///   first block and preloaded into the pending buffer (`used = 64`, counter `0`):
///   an empty message compresses that key block as the final block with byte
///   counter `64`, and a non-empty message compresses it non-final with byte
///   counter `64` before message blocks. Key bytes are copied immediately into
///   owned arrays and never aliased or retained from the caller.
/// - `simd`: kernel preference (`true` by default). On `native` and `wasm`,
///   `simd=true` uses the `V128` `u32x4` row kernel for every compressed block;
///   on `wasm-gc` and `js` it falls back to scalar `UInt32` rounds. `simd=false`
///   always uses scalar `UInt32` rounds. Retained across `reset()` and `copy()`.
///
/// Raises `Blake2sError::InvalidOutputLength(length=out_len)` when `out_len` is
/// outside `1..=32`, checked first; otherwise raises
/// `Blake2sError::InvalidKeyLength(length=key.length())` when `key.length() > 32`.
/// Both checks run before reading key or message bytes or allocating state.
///
/// ```mbt check
/// test {
///   let h = @blake2s.Blake2s::new(out_len=32, key=b"key")
///   h.write(b"hello ")
///   h.write(b"world")
///   assert_eq(h.digest(), @blake2s.hash(b"hello world", key=b"key"))
/// }
/// ```
pub fn Blake2s::new(
  out_len~ : Int32 = 32,
  key~ : BytesView = b"",
  simd~ : Bool = true,
) -> Blake2s raise Blake2sError {
  if out_len < 1 || out_len > 32 {
    raise InvalidOutputLength(length=out_len)
  }
  let klen = key.length()
  if klen > 32 {
    raise InvalidKeyLength(length=klen)
  }
  let h0 = FixedArray::make(8, 0U)
  init_h_into(h0, out_len, klen)
  let init_buf = FixedArray::make(64, b'\x00')
  if klen > 0 {
    init_buf.blit_from_bytesview(0, key)
  }
  let init_used = if klen > 0 { 64 } else { 0 }
  {
    out_len,
    simd,
    h0,
    init_buf,
    init_used,
    h: copy_u32_fixed(h0),
    buf: copy_byte_fixed(init_buf),
    used: init_used,
    t0: 0U,
    t1: 0U,
  }
}

///|
/// Absorbs more message bytes into this hasher in place.
///
/// May be called any number of times with arbitrary chunk sizes (including
/// zero-length views, which are no-ops) and arbitrary unaligned view offsets.
/// Borrows `data` read-only during the call and retains no reference to it.
/// Mutates this hasher and every alias of it; previously returned `digest()`
/// `Bytes` values are unaffected. At most 64 trailing bytes (or the initial
/// padded key block before message bytes arrive) stay pending so the final
/// block always receives the BLAKE2s final-block flag (`f0 = 0xFFFFFFFF`).
pub fn Blake2s::write(self : Blake2s, data : BytesView) -> Unit {
  write_dispatch(self, data)
}

///|
/// Returns the `out_len`-byte BLAKE2s digest of all bytes written so far.
///
/// Non-consuming: never mutates `self` or any field's array contents. Runs on a
/// freshly allocated copy of the chaining state and a freshly allocated 64-byte
/// zero-padded block buffer, advancing a local copy of the byte counter by
/// `used` bytes with low-word carry into the high word and compressing with the
/// final flag set. Calling `digest()` repeatedly returns freshly allocated equal
/// `Bytes` values that do not alias `self` buffers, `input`, or `key`, and later
/// `write` calls continue from the exact un-finalized message state.
///
/// For unkeyed empty input (or after `reset()` before any write) the result is
/// BLAKE2s-`out_len` of the empty message; for keyed empty input it is keyed
/// BLAKE2s of the empty message (padded key block compressed as final, counter 64).
///
/// ```mbt check
/// test {
///   let h = @blake2s.Blake2s::new(out_len=16, simd=false)
///   h.write(b"foo")
///   let t1 = h.digest()
///   assert_eq(t1.length(), 16)
///   assert_eq(t1, h.digest())
///   h.write(b"bar")
///   assert_eq(h.digest(), @blake2s.hash(b"foobar", out_len=16, simd=false))
/// }
/// ```
pub fn Blake2s::digest(self : Blake2s) -> Bytes {
  let hc = copy_u32_fixed(self.h)
  let block = FixedArray::make(64, b'\x00')
  for i in 0..<self.used {
    block.unsafe_set(i, self.buf.unsafe_get(i))
  }
  let lo = self.t0 + self.used.reinterpret_as_uint()
  let hi = if lo < self.t0 { self.t1 + 1U } else { self.t1 }
  compress_block_dispatch(
    hc,
    block.unsafe_reinterpret_as_bytes(),
    0,
    lo,
    hi,
    true,
    self.simd,
  )
  serialize_digest(hc, self.out_len)
}

///|
/// Restores chaining state, counter, and pending buffer to the exact post-`new` state.
///
/// Restores `h` to `h0` (parameterized `IV`), copies the owned 64-byte initial
/// buffer `init_buf` back into `buf` (all zeros for unkeyed mode, zero-padded key
/// block for keyed mode), sets `used` to `init_used` (`0` unkeyed, `64` keyed),
/// and zeroes the block byte counter `t0` and `t1`. Retains `out_len` and the
/// `simd` preference. Mutates this hasher and every alias of it; independent
/// `copy()` instances and previously returned digests are unaffected.
///
/// ```mbt check
/// test {
///   let h = @blake2s.Blake2s::new(out_len=24, key=b"secret", simd=false)
///   h.write(b"discard this")
///   h.reset()
///   h.write(b"kept")
///   assert_eq(h.digest(), @blake2s.hash(b"kept", out_len=24, key=b"secret"))
/// }
/// ```
pub fn Blake2s::reset(self : Blake2s) -> Unit {
  for i in 0..<8 {
    self.h.unsafe_set(i, self.h0.unsafe_get(i))
  }
  for i in 0..<64 {
    self.buf.unsafe_set(i, self.init_buf.unsafe_get(i))
  }
  self.used = self.init_used
  self.t0 = 0U
  self.t1 = 0U
}

///|
/// Returns a deep, independent copy of this hasher at its current state.
///
/// All mutable arrays (`h0`, `init_buf`, `h`, `buf`) are newly allocated and
/// copied element-by-element; scalar fields (`out_len`, `simd`, `init_used`,
/// `used`, `t0`, `t1`) are copied by value. Writing, resetting, or finalizing
/// either instance never affects the other, and neither result satisfies
/// `physical_equal` with `self`. Previously returned digests are unaffected.
///
/// ```mbt check
/// test {
///   let a = @blake2s.Blake2s::new(key=b"k")
///   a.write(b"shared")
///   let b = a.copy()
///   a.write(b"-left")
///   b.write(b"-right")
///   assert_eq(a.digest(), @blake2s.hash(b"shared-left", key=b"k"))
///   assert_eq(b.digest(), @blake2s.hash(b"shared-right", key=b"k"))
/// }
/// ```
pub fn Blake2s::copy(self : Blake2s) -> Blake2s {
  {
    out_len: self.out_len,
    simd: self.simd,
    h0: copy_u32_fixed(self.h0),
    init_buf: copy_byte_fixed(self.init_buf),
    init_used: self.init_used,
    h: copy_u32_fixed(self.h),
    buf: copy_byte_fixed(self.buf),
    used: self.used,
    t0: self.t0,
    t1: self.t1,
  }
}

///|
/// Computes the BLAKE2s hash or keyed MAC of `input` in one call.
///
/// BLAKE2s (RFC 7693) with 64-byte blocks, 32-byte chaining state, 10 rounds of
/// `G` mixing with rotate-right constants `16, 12, 8, 7`, and sequential-mode
/// parameter block word `0x01010000 ^ (key_len << 8) ^ out_len`. The 64-bit byte
/// counter `(t1 << 32) | t0` counts key-block bytes (`64` when `key` is non-empty)
/// plus message bytes up to and including the current block. Output is the
/// leftmost `out_len` bytes of the 32-byte little-endian chaining state.
///
/// Parameters:
/// - `input`: message bytes; borrowed read-only, any view offset/alignment,
///   never retained or mutated. Never aliased by the returned `Bytes`.
/// - `out_len`: digest size in bytes (`1..=32`, default `32`). Different sizes
///   produce unrelated digests rather than truncations of a 32-byte digest.
/// - `key`: optional MAC key (`0..=32` bytes, default `b""`). Empty key (or a
///   zero-length key view) means unkeyed BLAKE2s. Non-empty key is zero-padded to
///   a 64-byte block and absorbed first with RFC 7693 counter/final rules; key
///   bytes are never retained and the returned digest never aliases `key`.
/// - `simd`: `true` (default) runs the `u32x4` `V128` row kernel on `native` and
///   linear-memory `wasm` for every compressed block (including the final
///   zero-padded block, with no short-input scalar cutoff); `simd=false` runs
///   scalar `UInt32` rounds on all backends. On `wasm-gc` and `js`, `simd=true`
///   falls back to scalar `UInt32` rounds. All settings return identical bytes.
///
/// Raises `Blake2sError::InvalidOutputLength(length=out_len)` if `out_len` is
/// outside `1..=32` (checked first, even when `key` is also too long), then
/// `Blake2sError::InvalidKeyLength(length=key.length())` if `key.length() > 32`.
/// Validation completes before reading `input` or `key` bytes and before
/// allocating the digest tag.
///
/// ```mbt check
/// test {
///   let d = @blake2s.hash(b"abc")
///   assert_eq(d.length(), 32)
///   assert_eq(@blake2s.hash(b"abc", simd=false), d)
///   assert_eq(@blake2s.hash(b"abc", key=b""), d)
///   assert_true(@blake2s.hash(b"abc", out_len=16) != d[:16].to_owned())
///   assert_true(@blake2s.hash(b"abc", key=b"key") != d)
/// }
/// ```
pub fn hash(
  input : BytesView,
  out_len~ : Int32 = 32,
  key~ : BytesView = b"",
  simd~ : Bool = true,
) -> Bytes raise Blake2sError {
  let st = Blake2s::new(out_len~, key~, simd~)
  write_dispatch(st, input)
  st.digest()
}
