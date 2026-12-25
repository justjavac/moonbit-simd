///|
/// Returns a newly allocated `FixedArray[UInt64]` with the same elements as `a`.
fn copy_u64_fixed(a : FixedArray[UInt64]) -> FixedArray[UInt64] {
  let n = a.length()
  let out = FixedArray::make(n, 0UL)
  for i in 0..<n {
    out.unsafe_set(i, a.unsafe_get(i))
  }
  out
}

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
/// Incremental Poly1305 one-time authenticator with non-consuming `digest()`.
///
/// SECURITY WARNING: Poly1305 is a ONE-TIME authenticator. A single 32-byte key
/// must never authenticate two different messages: reusing a key across distinct
/// messages leaks algebraic information about `r` and allows forgery. `digest()`
/// is non-consuming and `reset()` restores the accumulator for inspection,
/// deterministic state testing, and same-message recomputation only -- neither
/// makes key reuse cryptographically safe.
///
/// Reference and ownership semantics: `Poly1305` is a reference-typed struct, so
/// `let b = a` aliases the same state and `write`/`reset` through one alias are
/// visible through all aliases. Use `copy()` for an independent deep copy. The
/// clamped polynomial key `r`, precomputed `R^k` powers, pad `s`, and pending
/// buffer are copied into owned arrays immediately; the caller's `key` view and
/// written `data` views are never retained or mutated.
///
/// Backend and `simd` behavior: on `native` and linear-memory `wasm`, `simd=true`
/// uses the 4-lane `V128` polynomial kernel for complete 64-byte groups (fewer
/// than 64 total buffered bytes stay buffered and are absorbed scalarly at
/// `digest`). On `wasm-gc` and `js`, `simd=true` falls back to the scalar 5x26-bit
/// limb kernel. `simd=false` always uses scalar 5x26-bit limbs. All settings and
/// backends produce identical 16-byte tags.
struct Poly1305 {
  simd : Bool
  use_simd : Bool
  r : FixedArray[UInt64]
  pad : FixedArray[UInt64]
  mults : FixedArray[UInt32]
  h : FixedArray[UInt64]
  lanes : FixedArray[UInt32]
  mut initialized : Bool
  buf : FixedArray[Byte]
  mut used : Int32
}

///|
/// Internal constructor with explicit `simd` preference and effective `use_simd`.
///
/// Validates `key.length() == 32` before reading key bytes or allocating state.
fn poly1305_new_mode(
  key : BytesView,
  simd : Bool,
  use_s : Bool,
) -> Poly1305 raise Poly1305Error {
  let klen = key.length()
  if klen != 32 {
    raise InvalidKeyLength(length=klen)
  }
  let kb = key.data()
  let ko = key.start_offset()
  let r = init_r_limbs(kb, ko)
  let pad = init_pad_words(kb, ko)
  let mults = if use_s {
    compute_simd_mults(r)
  } else {
    let m = FixedArray::make(25, 0U)
    for j in 0..<5 {
      m.unsafe_set(j, r.unsafe_get(j).to_uint())
    }
    m
  }
  {
    simd,
    use_simd: use_s,
    r,
    pad,
    mults,
    h: FixedArray::make(5, 0UL),
    lanes: FixedArray::make(20, 0U),
    initialized: false,
    buf: FixedArray::make(64, b'\x00'),
    used: 0,
  }
}

///|
/// Creates an incremental Poly1305 authenticator under a 32-byte one-time `key`.
///
/// Parameters:
/// - `key`: 32-byte one-time key view (`r` in `key[0:16]` clamped with
///   `0x0ffffffc0ffffffc0ffffffc0fffffff`, pad `s` in `key[16:32]`). Borrowed
///   read-only during this call; clamped `r`, precomputed powers, and `s` are
///   copied into private arrays immediately and never aliased afterwards.
/// - `simd`: selects the absorb kernel (default `true`). On `native` and `wasm`,
///   `simd=true` runs the 4-lane `V128` kernel on complete 64-byte groups and
///   scalar 5x26-bit limbs on the final `< 64` buffered bytes; on `wasm-gc` and
///   `js`, both values run scalar 5x26-bit limbs. All settings return identical
///   tags.
///
/// Raises `Poly1305Error::InvalidKeyLength(length=key.length())` if `key.length()`
/// is not 32, before reading any key or input bytes or allocating state.
///
/// SECURITY: never reuse a one-time key across two different messages, even with
/// `reset()` or `copy()`.
///
/// ```mbt check
/// test {
///   let key = b"0123456789abcdef0123456789abcdef"
///   let h = @poly1305.Poly1305::new(key)
///   h.write(b"hello ")
///   h.write(b"world")
///   assert_eq(h.digest(), @poly1305.mac(key, b"hello world"))
/// }
/// ```
pub fn Poly1305::new(
  key : BytesView,
  simd~ : Bool = true,
) -> Poly1305 raise Poly1305Error {
  poly1305_new_mode(key, simd, simd && backend_has_simd())
}

///|
/// Absorbs more message bytes into this authenticator in place.
///
/// May be called any number of times with arbitrary chunk sizes (including
/// zero-length views, which are no-ops) and arbitrary unaligned view offsets.
/// Borrows `data` read-only during the call and retains no reference to it.
/// Mutates this authenticator and every alias of it; previously returned
/// `digest()` `Bytes` values are unaffected. Full 16-byte blocks are absorbed
/// with the Poly1305 `2^128` block bit; partial trailing bytes remain buffered
/// until more input arrives or `digest()` is called.
pub fn Poly1305::write(self : Poly1305, data : BytesView) -> Unit {
  poly_write_dispatch(self, data)
}

///|
/// Returns the 16-byte Poly1305 tag of everything written so far, non-consuming.
///
/// This method never mutates `self`: merging SIMD lanes and absorbing the
/// pending partial block (`0x01` appended at `used % 16`, `hibit = 0`, plus
/// `hibit = 2^128` on any buffered full 16-byte blocks) run on a local copy of
/// the accumulator and a local 16-byte tail buffer. Calling `digest()` twice
/// returns two freshly allocated equal `Bytes` values, and subsequent `write`
/// continues from the exact same message state.
///
/// For an empty message (or after `reset()` before any `write`), `h = 0` and the
/// tag is exactly the 16-byte pad `s` half of the key. Returns a fresh exact
/// 16-byte `Bytes` value that never aliases `key` or input buffers.
///
/// SECURITY: non-consuming `digest()` is an API convenience for inspection and
/// same-message snapshots; it does not make reusing one key for different
/// messages safe.
///
/// ```mbt check
/// test {
///   let key = b"0123456789abcdef0123456789abcdef"
///   let h = @poly1305.Poly1305::new(key, simd=false)
///   h.write(b"foo")
///   let t1 = h.digest()
///   assert_eq(t1, h.digest())
///   h.write(b"bar")
///   assert_eq(h.digest(), @poly1305.mac(key, b"foobar"))
///   assert_eq(@poly1305.mac(key, b""), key[16:32].to_owned())
/// }
/// ```
pub fn Poly1305::digest(self : Poly1305) -> Bytes {
  let h_copy = FixedArray::make(5, 0UL)
  for i in 0..<5 {
    h_copy.unsafe_set(i, self.h.unsafe_get(i))
  }
  poly_digest_merge_dispatch(self, h_copy)
  let nfull = self.used / 16
  let rem = self.used - nfull * 16
  let bb : Bytes = self.buf.unsafe_reinterpret_as_bytes()
  if nfull > 0 {
    scalar_absorb_full_blocks(h_copy, bb, 0, nfull, self.r)
  }
  if rem > 0 {
    let tail = FixedArray::make(16, b'\x00')
    tail.blit_from_bytes(0, bb, nfull * 16, rem)
    tail.unsafe_set(rem, b'\x01')
    scalar_absorb_partial_block(h_copy, tail, self.r)
  }
  finalize_tag_from_h(h_copy, self.pad)
}

///|
/// Resets accumulator, SIMD lanes, and pending buffer to the post-`new` state.
///
/// Restores `h` to five zero limbs, clears SIMD lanes and `initialized`, zeroes
/// the 64-byte pending buffer with `used = 0`, and retains the clamped key `r`,
/// precomputed multipliers, pad `s`, and the `simd` flag. Mutates this authenticator
/// and every alias of it; independent `copy()` instances and previously returned
/// tags are unaffected.
///
/// SECURITY: `reset()` restores state for deterministic recomputation/testing
/// only -- resetting does NOT make it safe to reuse a one-time key for a
/// different message.
///
/// ```mbt check
/// test {
///   let key = b"0123456789abcdef0123456789abcdef"
///   let h = @poly1305.Poly1305::new(key)
///   h.write(b"discard this")
///   h.reset()
///   h.write(b"kept")
///   assert_eq(h.digest(), @poly1305.mac(key, b"kept"))
/// }
/// ```
pub fn Poly1305::reset(self : Poly1305) -> Unit {
  for i in 0..<5 {
    self.h.unsafe_set(i, 0UL)
  }
  for i in 0..<20 {
    self.lanes.unsafe_set(i, 0U)
  }
  for i in 0..<64 {
    self.buf.unsafe_set(i, b'\x00')
  }
  self.initialized = false
  self.used = 0
}

///|
/// Returns a deep, independent copy of this authenticator at its current state.
///
/// All mutable arrays (`r`, `pad`, `mults`, `h`, `lanes`, `buf`) are newly
/// allocated and copied element-by-element; scalar fields (`simd`, `use_simd`,
/// `initialized`, `used`) are copied by value. Mutating, writing, resetting, or
/// finalizing either instance never affects the other. `copy()` never mutates
/// `self` and the two results never satisfy `physical_equal`.
///
/// SECURITY: a copy carries the same one-time key schedule; do not use a copy
/// with the same key to authenticate two different messages.
///
/// ```mbt check
/// test {
///   let key = b"0123456789abcdef0123456789abcdef"
///   let a = @poly1305.Poly1305::new(key)
///   a.write(b"shared")
///   let b = a.copy()
///   a.write(b"-left")
///   b.write(b"-right")
///   assert_eq(a.digest(), @poly1305.mac(key, b"shared-left"))
///   assert_eq(b.digest(), @poly1305.mac(key, b"shared-right"))
/// }
/// ```
pub fn Poly1305::copy(self : Poly1305) -> Poly1305 {
  {
    simd: self.simd,
    use_simd: self.use_simd,
    r: copy_u64_fixed(self.r),
    pad: copy_u64_fixed(self.pad),
    mults: copy_u32_fixed(self.mults),
    h: copy_u64_fixed(self.h),
    lanes: copy_u32_fixed(self.lanes),
    initialized: self.initialized,
    buf: copy_byte_fixed(self.buf),
    used: self.used,
  }
}

///|
/// Copies a `FixedArray[Byte]` into a newly allocated independent array.
fn copy_byte_fixed(a : FixedArray[Byte]) -> FixedArray[Byte] {
  let n = a.length()
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out.unsafe_set(i, a.unsafe_get(i))
  }
  out
}

///|
/// Computes the 16-byte Poly1305 tag of `input` under a 32-byte one-time `key`.
///
/// Poly1305 (RFC 8439 Section 2.5) evaluates the polynomial
/// `h = sum(n_i * r^(m - i)) mod (2^130 - 5)` over 16-byte blocks where each full
/// block integer has `2^128` added and a non-empty final partial block of `k`
/// bytes encodes `int_le(chunk || 0x01)` (no `2^128` bit). For an empty input the
/// accumulator stays zero and the tag is the pad half `s = key[16:32]`; otherwise
/// the tag is `(h + s) mod 2^128` serialized little-endian into a freshly
/// allocated exact 16-byte `Bytes` value (never aliasing `key` or `input`).
///
/// Parameters:
/// - `key`: 32-byte one-time key; borrowed read-only and never retained.
/// - `input`: message bytes; borrowed read-only, any view offset/alignment.
/// - `simd`: default `true`. On `native`, inputs `< 1024` bytes take the short-input
///   scalar path and inputs `>= 1024` bytes take the 4-lane `V128` bulk path on
///   `native` (on `wasm`, `< 128` bytes scalar and `>= 128` bytes SIMD); `simd=true`
///   on `wasm-gc`/`js` always uses scalar fallback. `simd=false` always uses scalar.
///   Both settings produce identical tags on every backend.
///
/// Raises `Poly1305Error::InvalidKeyLength(length=key.length())` when
/// `key.length() != 32`, checked before reading `input` or allocating the tag.
///
/// SECURITY: Poly1305 keys are strictly one-time. Never use the same key for
/// two different messages.
///
/// ```mbt check
/// test {
///   let key = b"0123456789abcdef0123456789abcdef"
///   let tag = @poly1305.mac(key, b"message")
///   assert_eq(tag.length(), 16)
///   assert_eq(@poly1305.mac(key, b"message", simd=false), tag)
///   assert_eq(@poly1305.mac(key, b""), key[16:32].to_owned())
/// }
/// ```
pub fn mac(
  key : BytesView,
  input : BytesView,
  simd~ : Bool = true,
) -> Bytes raise Poly1305Error {
  if key.length() != 32 {
    raise InvalidKeyLength(length=key.length())
  }
  let use_s = mac_use_simd_for(input.length(), simd)
  let st = poly1305_new_mode(key, simd, use_s)
  poly_write_dispatch(st, input)
  st.digest()
}
