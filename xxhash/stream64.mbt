///|
/// Streaming XXH64 hasher retaining four 64-bit accumulators and a partial stripe.
///
/// MoonBit structs have reference semantics: assignment or passing by value
/// shares the same underlying mutable hasher, so `update` and `reset` through
/// one alias affect all others. Use `copy()` for an independent deep copy that
/// duplicates buffered partial-stripe bytes as well as accumulators. `value()`
/// is non-mutating: it snapshots state into local values to compute the digest,
/// so subsequent `update()` calls continue the stream correctly. `mem` holds
/// `0..31` pending tail bytes (`memsize` valid), and `total_len` counts total
/// bytes fed modulo `2^64`.
struct Xxh64 {
  seed : UInt64
  simd : Bool
  mut total_len : UInt64
  accs : FixedArray[UInt64]
  mem : FixedArray[Byte]
  mut memsize : Int32
}

///|
/// Creates a streaming `Xxh64` hasher initialized for `seed` and SIMD preference.
///
/// Starts with an empty stream (zero bytes fed) for `seed` (default `0UL`).
/// `seed` is remembered by `reset()`; `simd` (default `true`) selects the
/// requested stripe policy for bulk input slices according to the measured
/// backend dispatch policy (currently scalar 64-bit lanes on all backends for
/// both `simd=true` and `simd=false`; see `xxh64` and `README.md`).
/// Returns a fresh mutable hasher that aliases no other state.
pub fn Xxh64::new(seed~ : UInt64 = 0UL, simd~ : Bool = true) -> Xxh64 {
  let state : Xxh64 = {
    seed,
    simd,
    total_len: 0UL,
    accs: FixedArray::make(4, 0UL),
    mem: FixedArray::make(XXH64_STRIPE_BYTES, b'\x00'),
    memsize: 0,
  }
  xxh64_init_accs(state.accs, seed)
  state
}

///|
/// Feeds `data` into the streaming XXH64 hasher, preserving stripe boundaries.
///
/// Accepts chunks of any size, including empty views and unaligned subviews.
/// Pending bytes in the internal buffer are combined with the start of `data`
/// to complete a 32-byte stripe when possible. Whole 32-byte stripes in the
/// remaining bulk input are processed directly from `data` (scalar or vector
/// stripes per `simd` and backend), and only the trailing `0..31` bytes are
/// copied into the internal buffer. `data` is never mutated. Mutates state
/// shared by every alias of `self`.
pub fn Xxh64::update(self : Xxh64, data : BytesView) -> Unit {
  let len = data.length()
  self.total_len = self.total_len + len.to_uint64()
  if len == 0 {
    return
  }
  let mut pos = 0
  if len < XXH64_STRIPE_BYTES - self.memsize {
    for i in 0..<len {
      self.mem[self.memsize + i] = data[i]
    }
    self.memsize = self.memsize + len
    return
  }
  if self.memsize > 0 {
    let need = XXH64_STRIPE_BYTES - self.memsize
    for i in 0..<need {
      self.mem[self.memsize + i] = data[i]
    }
    let _ = xxh64_stripes_scalar(
      self.mem.unsafe_reinterpret_as_bytes(),
      0,
      XXH64_STRIPE_BYTES,
      self.accs,
    )
    pos = need
    self.memsize = 0
  }
  let remaining = len - pos
  if remaining >= XXH64_STRIPE_BYTES {
    let consumed = xxh64_consume_dispatch(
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
/// Returns the XXH64 digest of all bytes fed so far without mutating `self`.
///
/// Merges local copies of the accumulators when at least 32 bytes have been fed
/// (otherwise starts from `seed + PRIME64_5`), adds `total_len` modulo `2^64`,
/// folds buffered tail bytes, and avalanches. `self` and all of its buffers are
/// left unchanged, so calling `value()` any number of times does not affect
/// future `update()` results. Matches one-shot `xxh64` of the concatenated
/// input fed since construction or the last `reset()`.
pub fn Xxh64::value(self : Xxh64) -> UInt64 {
  let base = if self.total_len >= XXH64_STRIPE_BYTES.to_uint64() {
    xxh64_merge_accs(self.accs[0], self.accs[1], self.accs[2], self.accs[3])
  } else {
    self.seed + prime64_5
  }
  let h = base + self.total_len
  xxh64_finalize(h, self.mem.unsafe_reinterpret_as_bytes(), 0, self.memsize)
}

///|
/// Resets the hasher to its initial state for the original `seed`.
///
/// Re-initializes the four 64-bit accumulators from the `seed` given to `new`
/// and clears `total_len` and `memsize`. `seed` and `simd` are unchanged; old
/// buffer contents beyond `memsize` are never read by `value()`. Affects all
/// aliases of `self`. After `reset()`, hashing a buffer reproduces a fresh
/// `Xxh64::new(seed=...)` fed the same bytes.
pub fn Xxh64::reset(self : Xxh64) -> Unit {
  xxh64_init_accs(self.accs, self.seed)
  self.total_len = 0UL
  self.memsize = 0
}

///|
/// Returns an independent deep copy of this streaming hasher.
///
/// Allocates fresh accumulator and partial-stripe arrays and copies all state
/// fields (`seed`, `simd`, `total_len`, `memsize`, `accs`, `mem`). The returned
/// hasher shares no mutable storage with `self`; feeding more data or resetting
/// either one leaves the other untouched.
pub fn Xxh64::copy(self : Xxh64) -> Xxh64 {
  let accs = FixedArray::make(4, 0UL)
  for i in 0..<4 {
    accs[i] = self.accs[i]
  }
  let mem = FixedArray::make(XXH64_STRIPE_BYTES, b'\x00')
  for i in 0..<XXH64_STRIPE_BYTES {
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
