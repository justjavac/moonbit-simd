///|
/// Streaming SHA3-256 sponge state (FIPS 202, rate 136 bytes, capacity 512 bits).
///
/// `Hasher` is a mutable reference-typed struct: plain assignment (`let b = a`)
/// aliases the same state, so `write` or `reset` through one alias is visible
/// through every alias. Use `copy()` for an independent deep copy. The hasher
/// never retains a reference to any `BytesView` passed to `write`.
struct Hasher {
  h : FixedArray[UInt64]
  buf : FixedArray[Byte]
  mut used : Int32
  simd : Bool
}

///|
/// Creates a fresh SHA3-256 streaming hasher with zeroed 25-word state and no
/// buffered bytes (`used = 0`, rate 136 bytes, capacity 512 bits).
///
/// The `simd` flag (default `true`) is stored in the hasher and preserved by
/// `reset()` and `copy()`. Because a single-stream sponge absorbs serial blocks
/// on one dependency chain, `Hasher` uses the scalar `UInt64` Keccak-f[1600]
/// permutation on every backend for both `simd = true` and `simd = false`:
/// local measurements on `native` and `wasm` showed single-stream `V128` lane
/// permutations are slower than scalar 64-bit rotations. Parallel `times2` SIMD
/// acceleration is used by `hash_many(..., simd=true)` on `native` and `wasm`.
/// All settings produce identical FIPS 202 SHA3-256 digests.
///
/// ```mbt check
/// test {
///   let h = @sha3.Hasher::new(simd=false)
///   h.write(b"abc")
///   assert_eq(h.digest(), @sha3.hash(b"abc"))
/// }
/// ```
pub fn Hasher::new(simd~ : Bool = true) -> Hasher {
  {
    h: FixedArray::make(25, 0UL),
    buf: FixedArray::make(RATE_BYTES, b'\x00'),
    used: 0,
    simd,
  }
}

///|
/// Absorbs all bytes of `data` into this streaming hasher in place.
///
/// `data` may be any byte view (empty, unaligned subview, or flush-against-end
/// view); it is borrowed read-only during the call, never mutated, and never
/// retained. Calling `write` with a zero-length view is a no-op. Bytes are
/// buffered until 136 bytes are present, then XORed little-endian into rate
/// lanes `0..17` and permuted immediately. Previously returned `digest()` values
/// are unaffected, and every alias of this hasher observes the update.
///
/// ```mbt check
/// test {
///   let h = @sha3.Hasher::new()
///   h.write(b"a")
///   h.write(b"")
///   h.write(b"bc")
///   assert_eq(h.digest(), @sha3.hash(b"abc"))
/// }
/// ```
pub fn Hasher::write(self : Hasher, data : BytesView) -> Unit {
  let n = data.length()
  if n == 0 {
    return
  }
  let src = data.data()
  let base = data.start_offset()
  let mut pos = 0
  if self.used > 0 {
    let room = RATE_BYTES - self.used
    let take = if room < n { room } else { n }
    self.buf.blit_from_bytes(self.used, src, base, take)
    self.used += take
    pos += take
    if self.used == RATE_BYTES {
      let bb : Bytes = self.buf.unsafe_reinterpret_as_bytes()
      xor_rate_block(self.h, bb, 0)
      keccak_f_scalar(self.h)
      self.used = 0
    }
  }
  while n - pos >= RATE_BYTES {
    // SAFETY: `pos + RATE_BYTES <= n` and `base + n <= src.length()`, so
    // `base + pos + RATE_BYTES <= src.length()`.
    xor_rate_block(self.h, src, base + pos)
    keccak_f_scalar(self.h)
    pos += RATE_BYTES
  }
  let rem = n - pos
  if rem > 0 {
    self.buf.blit_from_bytes(0, src, base + pos, rem)
    self.used = rem
  }
}

///|
/// Returns the SHA3-256 digest of all bytes written so far as a fresh 32-byte
/// `Bytes`, without consuming or mutating this hasher.
///
/// Finalization runs on a copied 25-word state: it XORs `0x06` at buffered byte
/// position `self.used` and `0x80` at rate byte `135` (both by XOR, so
/// `used == 135` combines to `0x86` in a single byte and needs only one final
/// permutation), permutes once, and serializes lanes `0..4` little-endian.
/// Repeated calls return equal digests, and later `write` calls continue from
/// the exact pre-`digest()` message state.
///
/// ```mbt check
/// test {
///   let h = @sha3.Hasher::new()
///   h.write(b"foo")
///   let first = h.digest()
///   assert_eq(first, h.digest())
///   h.write(b"bar")
///   assert_eq(h.digest(), @sha3.hash(b"foobar"))
///   assert_eq(first, @sha3.hash(b"foo"))
/// }
/// ```
pub fn Hasher::digest(self : Hasher) -> Bytes {
  let s = self.h.copy()
  let bsrc : Bytes = self.buf.unsafe_reinterpret_as_bytes()
  xor_tail_and_pad(s, bsrc, 0, self.used)
  keccak_f_scalar(s)
  squeeze32(s)
}

///|
/// Resets this hasher to its fresh post-constructor state (all 25 state words
/// zeroed and `used = 0`) while keeping the `simd` flag chosen at construction.
///
/// Stale bytes in `buf` beyond `used = 0` are never read because finalization
/// only reads `0..<self.used`. Mutates this hasher and every alias of it;
/// independent `copy()` instances and previously returned digests are unaffected.
///
/// ```mbt check
/// test {
///   let h = @sha3.Hasher::new(simd=false)
///   h.write(b"discard")
///   h.reset()
///   assert_eq(h.digest(), @sha3.hash(b""))
///   h.write(b"kept")
///   assert_eq(h.digest(), @sha3.hash(b"kept"))
/// }
/// ```
pub fn Hasher::reset(self : Hasher) -> Unit {
  for i in 0..<25 {
    self.h.unsafe_set(i, 0UL)
  }
  self.used = 0
}

///|
/// Returns an independent deep copy of this hasher at its current message state.
///
/// Fresh `h` (25 words) and `buf` (136 bytes) arrays are allocated and never
/// shared with the original, while `used` and `simd` are copied by value. Later
/// `write`, `reset`, or `digest` calls on either hasher do not affect the other.
///
/// ```mbt check
/// test {
///   let a = @sha3.Hasher::new()
///   a.write(b"shared")
///   let b = a.copy()
///   a.write(b"-left")
///   b.write(b"-right")
///   assert_eq(a.digest(), @sha3.hash(b"shared-left"))
///   assert_eq(b.digest(), @sha3.hash(b"shared-right"))
/// }
/// ```
pub fn Hasher::copy(self : Hasher) -> Hasher {
  { h: self.h.copy(), buf: self.buf.copy(), used: self.used, simd: self.simd, }
}

///|
/// Computes the FIPS 202 SHA3-256 digest of `input` in one shot and returns a
/// freshly allocated 32-byte `Bytes`.
///
/// Parameters:
/// - `input`: message bytes borrowed read-only during the call. Any length
///   (including `0`) and any view offset or alignment are supported; bytes
///   outside the view are never read or hashed, and `input` is never retained
///   or mutated. The returned `Bytes` shares no storage with `input`.
/// - `simd`: default `true`. Single-stream SHA3-256 absorb is serial across
///   136-byte rate blocks, so `hash` uses the scalar `UInt64` Keccak-f[1600]
///   permutation on all four backends for both `simd = true` and `simd = false`
///   (measured faster than a single-stream `V128` permutation on `native` and
///   `wasm`). For parallel `times2` dual-lane SIMD, see `hash_many` with
///   `simd = true` on `native` and `wasm`. Both settings always return
///   byte-identical FIPS 202 SHA3-256 digests on every backend.
///
/// Uses rate 136 bytes, capacity 512 bits, domain suffix `0x06`, final pad bit
/// `0x80` at byte `135`, and the first 32 bytes of the post-permutation rate in
/// little-endian lane order. Non-raising; never fails.
///
/// ```mbt check
/// test {
///   let d = @sha3.hash(b"abc")
///   assert_eq(d.length(), 32)
///   assert_eq(@sha3.hash(b"abc", simd=false), d)
///   assert_true(d != @sha3.hash(b"abd"))
/// }
/// ```
pub fn hash(input : BytesView, simd~ : Bool = true) -> Bytes {
  let _ = simd
  hash_with_scratch(FixedArray::make(25, 0UL), input)
}

///|
/// Computes SHA3-256 digests for a batch of independent messages and returns a
/// fresh `Array[Bytes]` of `inputs.length()` freshly allocated 32-byte digests in
/// the same order (`inputs.length() == 0` returns a fresh empty array `[]`).
///
/// Every element `result[j]` equals `hash(inputs[j], simd=false)` for arbitrary
/// heterogeneous lengths (including `0`) and arbitrary per-element view offsets
/// and alignments. Neither `inputs` nor any of its views are mutated or retained.
///
/// `simd` behavior:
/// - `simd = false` on all backends: scalar `UInt64` permutation loop reusing one
///   25-word scratch state allocated once outside the message loop.
/// - `simd = true` on `native` and `wasm`: consecutive pairs `(2k, 2k+1)` absorb
///   `min(full_blocks(a), full_blocks(b))` full 136-byte blocks in lockstep into
///   25 `V128` registers (lane 0 = instance A, lane 1 = instance B), running one
///   shared dual `times2` Keccak-f[1600] permutation per step. The pair's lane-0
///   and lane-1 states are then extracted into per-instance 25-word scalar states
///   (allocated once per `hash_many` call outside the pair loop) and each instance
///   finishes its remaining full blocks and padded final block with the scalar
///   permutation. An odd final message is hashed by the scalar path. Only common
///   full-block permutations are shared: messages `< 136` bytes share no block
///   permutations, and heterogeneous lengths share only their common prefix of
///   full blocks, so SIMD benefit is largest for equal-length multi-block batches.
/// - `simd = true` on `wasm-gc` and `js`: scalar loop (same as `simd = false`).
///
/// ```mbt check
/// test {
///   let views : Array[BytesView] = [b"", b"abc", b"sha3-256"]
///   let a = @sha3.hash_many(views)
///   let b = @sha3.hash_many(views, simd=false)
///   assert_eq(a, b)
///   assert_eq(a.length(), 3)
///   assert_eq(a[1], @sha3.hash(b"abc"))
///   assert_eq(@sha3.hash_many([]).length(), 0)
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
