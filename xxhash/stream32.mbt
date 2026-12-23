///|
/// Streaming XXH32 hasher retaining four lane accumulators and a partial stripe.
///
/// MoonBit structs have reference semantics: assigning an `Xxh32` value or
/// passing it to another function aliases the same mutable state, so `update`
/// and `reset` are observed through every alias. Call `copy()` to obtain an
/// independent deep copy (including buffered partial-stripe bytes) before
/// diverging two streams. `value()` never mutates the hasher and can be called
/// repeatedly between `update()` calls. The buffered partial stripe holds
/// `0..15` bytes in `mem[0..memsize]`; `total_len` tracks all bytes ever fed in
/// `UInt64` and is reduced modulo `2^32` when added to the digest.
struct Xxh32 {
  seed : UInt32
  simd : Bool
  mut total_len : UInt64
  accs : FixedArray[UInt32]
  mem : FixedArray[Byte]
  mut memsize : Int32
}

///|
/// Creates a streaming `Xxh32` hasher initialized for `seed` and SIMD preference.
///
/// The hasher starts with zero bytes fed, ready for `update`. `seed` (default
/// `0U`) is stored for the lifetime of the hasher and restored by `reset()`.
/// `simd` (default `true`) selects the requested stripe policy during `update`
/// for bulk slices; the current measured dispatch policy runs the scalar lane
/// loop on all backends for both `simd=true` and `simd=false` (see `xxh32` and
/// `README.md` for measured rationale and vector kernel status). The returned
/// value is a fresh mutable object not aliased by any other hasher.
pub fn Xxh32::new(seed~ : UInt32 = 0U, simd~ : Bool = true) -> Xxh32 {
  let state : Xxh32 = {
    seed,
    simd,
    total_len: 0UL,
    accs: FixedArray::make(4, 0U),
    mem: FixedArray::make(XXH32_STRIPE_BYTES, b'\x00'),
    memsize: 0,
  }
  xxh32_init_accs(state.accs, seed)
  state
}

///|
/// Feeds `len` bytes from `data` into the streaming hasher.
///
/// Arbitrary chunk sizes and unaligned `BytesView` subviews are accepted,
/// including empty views (which leave state unchanged). Bytes are buffered
/// until a full 16-byte stripe is available; bulk full stripes in `data` are
/// processed directly from the input view without copying into an intermediate
/// buffer. Only the trailing `0..15` bytes that do not fill a stripe are retained
/// in `self.mem`. Input bytes are borrowed for the duration of the call and
/// never modified. Mutates shared state seen by all aliases of `self`.
pub fn Xxh32::update(self : Xxh32, data : BytesView) -> Unit {
  let len = data.length()
  self.total_len = self.total_len + len.to_uint64()
  if len == 0 {
    return
  }
  let mut pos = 0
  if len < XXH32_STRIPE_BYTES - self.memsize {
    for i in 0..<len {
      self.mem[self.memsize + i] = data[i]
    }
    self.memsize = self.memsize + len
    return
  }
  if self.memsize > 0 {
    let need = XXH32_STRIPE_BYTES - self.memsize
    for i in 0..<need {
      self.mem[self.memsize + i] = data[i]
    }
    let _ = xxh32_stripes_scalar(
      self.mem.unsafe_reinterpret_as_bytes(),
      0,
      XXH32_STRIPE_BYTES,
      self.accs,
    )
    pos = need
    self.memsize = 0
  }
  let remaining = len - pos
  if remaining >= XXH32_STRIPE_BYTES {
    let consumed = xxh32_consume_dispatch(
      data.data(),
      data.start_offset() + pos,
      remaining,
      self.simd,
      self.accs,
    )
    pos = pos + consumed
  }
  let rem = len - pos
  for i in 0..<rem {
    self.mem[i] = data[pos + i]
  }
  self.memsize = rem
}

///|
/// Returns the XXH32 digest of all bytes fed so far without mutating `self`.
///
/// Computes the merge (or short-input seed state), length addition, partial
/// stripe tail, and avalanche into local variables, leaving `total_len`, `accs`,
/// `mem`, and `memsize` untouched. Calling `value()` between `update()` calls or
/// calling it multiple times produces the same digest for unchanged state and
/// does not disturb subsequent `update()` results. Safe on all aliases.
pub fn Xxh32::value(self : Xxh32) -> UInt32 {
  let base = if self.total_len >= XXH32_STRIPE_BYTES.to_uint64() {
    xxh32_merge_accs(self.accs[0], self.accs[1], self.accs[2], self.accs[3])
  } else {
    self.seed + prime32_5
  }
  let h = base + self.total_len.to_uint()
  xxh32_finalize(h, self.mem.unsafe_reinterpret_as_bytes(), 0, self.memsize)
}

///|
/// Resets the hasher to its initial state for the original `seed`.
///
/// Restores the four lane accumulators derived from `seed`, sets `total_len`
/// and `memsize` to zero, and keeps `seed` and `simd` unchanged. Buffered bytes
/// from before the reset are logically discarded (they are never read unless
/// overwritten by new `update` data). Subsequent `update`/`value` calls compute
/// a fresh message's hash. Mutates shared state seen by all aliases.
pub fn Xxh32::reset(self : Xxh32) -> Unit {
  xxh32_init_accs(self.accs, self.seed)
  self.total_len = 0UL
  self.memsize = 0
}

///|
/// Returns an independent deep copy of this hasher's current state.
///
/// Copies the seed, SIMD flag, total byte count, all four accumulators, and
/// every byte of the internal partial-stripe buffer into a new `Xxh32`.
/// Subsequent `update`, `reset`, or `value` calls on the copy do not affect
/// `self`, and vice versa. The copy preserves `value()` at the moment of copying.
pub fn Xxh32::copy(self : Xxh32) -> Xxh32 {
  let accs = FixedArray::make(4, 0U)
  for i in 0..<4 {
    accs[i] = self.accs[i]
  }
  let mem = FixedArray::make(XXH32_STRIPE_BYTES, b'\x00')
  for i in 0..<XXH32_STRIPE_BYTES {
    mem[i] = self.mem[i]
  }
  {
    seed: self.seed,
    simd: self.simd,
    total_len: self.total_len,
    accs,
    mem,
    memsize: self.memsize,
  }
}
