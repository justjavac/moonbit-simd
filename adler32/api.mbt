///|
/// Computes the Adler-32 checksum of `data` with zlib's `initial` convention.
///
/// Adler-32 maintains two sums modulo the prime `65521` (`BASE`): `s1` is the
/// sum of `s1` initial plus every byte, and `s2` is the sum of `s1` after each
/// byte. The checksum is packed as `(s2 << 16) | s1`. `initial` is a prior
/// finalized checksum (`1U` by default, the checksum of empty input). Both
/// 16-bit halves of `initial` are reduced modulo `65521` before accumulation:
/// `s1 = (initial & 0xFFFF) % 65521` and `s2 = (initial >> 16) % 65521`. This
/// matches Python's `zlib.adler32(data, initial)` bit-for-bit for every
/// `UInt32` `initial`, including `0U`, `0xFFFFFFFFU`, and non-canonical halves
/// `>= 65521`, and on empty input returns that reduced initial checksum.
/// The continuation law `adler32(b, initial=adler32(a, initial=i)) ==
/// adler32(a + b, initial=i)` holds exactly for all inputs and splits.
///
/// `data` is borrowed read-only and may be any subview at any byte offset.
/// `simd=false` uses scalar `NMAX`-batched `UInt64` accumulators. `simd=true`
/// requests portable `V128` vector accumulation on `native` and linear-memory
/// `wasm` for views of at least 16 bytes (shorter views use the scalar path);
/// on `wasm-gc` and `js` it uses the scalar path. All modes return bit-identical
/// `UInt32` checksums; `simd` only selects the algorithm and never affects the
/// result or raises.
///
/// ```mbt check
/// test {
///   assert_eq(@adler32.adler32(b"Wikipedia"), 0x11E60398U)
///   assert_eq(@adler32.adler32(b""), 1U)
///   assert_eq(@adler32.adler32(b"", initial=0xFFFFFFFFU), 0x000E000EU)
///   let pre = @adler32.adler32(b"Wiki")
///   assert_eq(@adler32.adler32(b"pedia", initial=pre), 0x11E60398U)
/// }
/// ```
pub fn adler32(
  data : BytesView,
  initial~ : UInt32 = 1U,
  simd~ : Bool = true,
) -> UInt32 {
  update_dispatch(normalize_initial(initial), data, simd)
}

///|
/// Mutable incremental Adler-32 state with non-consuming `value()`.
///
/// Fields are private and always hold `s1` and `s2` reduced below `65521`.
/// `value()` returns the packed checksum `(s2 << 16) | s1` without mutating or
/// consuming the hasher; further `update()` calls continue from the same state.
///
/// MoonBit structs have reference semantics: assigning an `Adler32` or passing
/// it to a function aliases the same mutable state. Use `copy()` to obtain an
/// independent struct reference. The `simd` preference supplied at construction
/// is retained by `update()`, `copy()`, and `reset()`.
///
/// ```mbt check
/// test {
///   let h = @adler32.Adler32::new()
///   h.update(b"Wikipedia")
///   assert_eq(h.value(), 0x11E60398U)
///   h.update(b"")
///   assert_eq(h.value(), 0x11E60398U)
///   h.reset()
///   assert_eq(h.value(), 1U)
/// }
/// ```
struct Adler32 {
  mut s1 : UInt32
  mut s2 : UInt32
  use_simd : Bool
}

///|
/// Creates a fresh incremental Adler-32 state starting at `initial`.
///
/// `initial` follows the same convention and half-word modulo reduction as
/// `adler32()`: default `1U` gives `s1 = 1, s2 = 0`, and non-canonical halves
/// such as `65521` or `0xFFFF` are reduced modulo `65521` immediately. An empty
/// sequence of updates on the new state has `value()` equal to that reduced
/// initial checksum. `simd` selects the implementation policy for `update()`
/// and defaults to `true`; it never changes the checksum value.
pub fn Adler32::new(initial~ : UInt32 = 1U, simd~ : Bool = true) -> Adler32 {
  let norm = normalize_initial(initial)
  { s1: norm & 0xFFFFU, s2: norm >> 16, use_simd: simd, }
}

///|
/// Appends the bytes of `data` to this state in place.
///
/// Reads `data` (which may be an unaligned or partial `BytesView`) without
/// retaining, copying, or modifying it. Empty `data` is a no-op. Arbitrary chunk
/// boundaries produce exactly the same state and `value()` as one update with
/// the concatenated bytes, regardless of `simd` selection. All aliases sharing
/// this reference observe the update. Never raises and never overflows internal
/// accumulators because batches are bounded by `NMAX` with `UInt64` sums.
pub fn Adler32::update(self : Adler32, data : BytesView) -> Unit {
  if data.length() > 0 {
    let next = update_dispatch((self.s2 << 16) | self.s1, data, self.use_simd)
    self.s1 = next & 0xFFFFU
    self.s2 = next >> 16
  }
}

///|
/// Returns the current finalized checksum `(s2 << 16) | s1` without side effects.
///
/// Non-consuming and non-mutating: repeated calls return the same value, and
/// subsequent `update()`, `copy()`, or `reset()` calls behave as if `value()`
/// had not been called. Immediately after `new()` or `reset()` it returns the
/// reduced initial checksum (`1U` by default).
pub fn Adler32::value(self : Adler32) -> UInt32 {
  (self.s2 << 16) | self.s1
}

///|
/// Resets this state to `initial` (default `1U`), retaining the `simd` choice.
///
/// Discards all previously accumulated bytes on this object and on every alias
/// referencing it. `initial` is reduced modulo `65521` per 16-bit half just as
/// in `Adler32::new(initial~)`. Does not allocate or read any input bytes.
pub fn Adler32::reset(self : Adler32, initial~ : UInt32 = 1U) -> Unit {
  let norm = normalize_initial(initial)
  self.s1 = norm & 0xFFFFU
  self.s2 = norm >> 16
}

///|
/// Returns a new `Adler32` reference with an independent copy of this state.
///
/// The returned object has the same `s1`, `s2`, and `simd` preference as `self`,
/// but shares no mutable fields with it: updating or resetting either reference
/// leaves the other unchanged. Assignment (`let b = a`) aliases instead of
/// copying; use this method to fork branches or snapshot state safely.
///
/// ```mbt check
/// test {
///   let base = @adler32.Adler32::new()
///   base.update(b"Wiki")
///   let branch = base.copy()
///   branch.update(b"pedia")
///   assert_eq(base.value(), @adler32.adler32(b"Wiki"))
///   assert_eq(branch.value(), @adler32.adler32(b"Wikipedia"))
/// }
/// ```
pub fn Adler32::copy(self : Adler32) -> Adler32 {
  { s1: self.s1, s2: self.s2, use_simd: self.use_simd, }
}
