///|
/// Incremental unkeyed BLAKE3 hasher with non-consuming finalization.
///
/// `Hasher` is a reference-typed struct: assignment (`let b = a`) aliases the
/// same mutable state, and `write`/`reset` through one alias are visible through
/// all aliases. Use `copy()` to obtain an independent deep copy of the chunk
/// state, internal block buffer, chaining-value stack, and scratch buffers.
/// Calling `digest()` or `xof(length=...)` never mutates the logical message
/// state, so more bytes can be written afterwards.
struct Hasher {
  simd : Bool
  chunk : ChunkState
  cv_stack : FixedArray[Byte]
  mut stack_len : Int32
  scratch : Scratch
  cv_buf : FixedArray[UInt32]
  pair_buf : FixedArray[Byte]
  batch_cvs : FixedArray[Byte]
}

///|
/// Creates an empty streaming hasher.
///
/// `simd` selects the compression path for this hasher and is preserved by
/// `reset()` and `copy()`. On `native` and linear-memory `wasm`, `simd=true`
/// uses `V128` `i32x4` row SIMD for sequential chunk and parent blocks and
/// 4-way parallel SIMD for aligned groups of four full chunks inside subtree
/// hashing and four parents. On `wasm-gc` and `js`, `simd=true` uses the scalar
/// fallback. `simd=false` always uses scalar compression.
///
/// The hasher is reference-typed: assigning it to another name aliases its
/// state; use `copy()` for an independent copy. Unkeyed mode only; total input
/// is bounded by BLAKE3's tree limit (below `2^64` bytes).
///
/// ```mbt check
/// test {
///   let h = @blake3.Hasher::new()
///   h.write(b"foo")
///   h.write(b"bar")
///   assert_eq(h.digest(), @blake3.hash(b"foobar"))
/// }
/// ```
pub fn Hasher::new(simd~ : Bool = true) -> Hasher {
  {
    simd,
    chunk: ChunkState::new(0UL, simd),
    cv_stack: FixedArray::make(max_stack_cvs * out_len_bytes, b'\x00'),
    stack_len: 0,
    scratch: make_scratch(),
    cv_buf: FixedArray::make(8, 0U),
    pair_buf: FixedArray::make(64, b'\x00'),
    batch_cvs: FixedArray::make(4 * out_len_bytes, b'\x00'),
  }
}

///|
/// Lazily merges completed subtrees on the CV stack so that `stack_len` equals
/// `popcnt(chunk_counter)` entries. Merges always combine two strict subtrees
/// and never finalize a root node. Ported from upstream `merge_cv_stack`.
fn Hasher::merge_cv_stack(self : Hasher, chunk_counter : UInt64) -> Unit {
  let target = chunk_counter.popcnt()
  while self.stack_len > target {
    let n = self.stack_len
    let left_off = (n - 2) * out_len_bytes
    words_from_fixed_bytes(self.cv_stack, left_off, self.scratch.m)
    compress_full_into(
      iv,
      self.scratch.m,
      64U,
      0UL,
      flag_parent,
      self.scratch.state,
      self.simd,
    )
    words8_to_bytes32(self.scratch.state, self.cv_stack, left_off)
    self.stack_len = n - 1
  }
}

///|
/// Lazily merges the stack for `chunk_counter` completed chunks before pushing
/// a new 32-byte chaining value from `src[src_off..src_off+32]`. Ported from
/// upstream `push_cv`; the fixed stack has upstream's `MAX_DEPTH + 1` capacity.
fn Hasher::push_cv_from(
  self : Hasher,
  src : FixedArray[Byte],
  src_off : Int32,
  chunk_counter : UInt64,
) -> Unit {
  self.merge_cv_stack(chunk_counter)
  if self.stack_len >= max_stack_cvs {
    abort("blake3: input exceeds maximum supported tree depth")
  }
  for i in 0..<out_len_bytes {
    self.cv_stack[self.stack_len * out_len_bytes + i] = src[src_off + i]
  }
  self.stack_len += 1
}

///|
/// Absorbs more message bytes into the hasher.
///
/// May be called any number of times with arbitrary view lengths (including
/// zero-length and unaligned views). Borrows `data` read-only during the call
/// and retains no reference to it. Mutates this hasher and all aliases of it;
/// previously returned `digest()` or `xof()` `Bytes` values are unaffected.
pub fn Hasher::write(self : Hasher, data : BytesView) -> Unit {
  let len = data.length()
  if len == 0 {
    return
  }
  let mut pos = 0
  if self.chunk.count() > 0 {
    let want = chunk_len - self.chunk.count()
    let mut take = len - pos
    if want < take {
      take = want
    }
    self.chunk.update(data[pos:pos + take], self.scratch)
    pos += take
    if pos < len {
      let cc = self.chunk.chunk_counter
      chunk_cv_bytes32(self.chunk, self.batch_cvs, 0, self.scratch, self.simd)
      self.push_cv_from(self.batch_cvs, 0, cc)
      self.chunk.reset(cc + 1UL)
    } else {
      return
    }
  }
  while len - pos > chunk_len {
    let mut subtree_len = ((len - pos) / 2 + 1).next_power_of_two()
    let count_so_far = self.chunk.chunk_counter * 1024UL
    while ((subtree_len - 1).to_uint64() & count_so_far) != 0UL {
      subtree_len = subtree_len / 2
    }
    let subtree_chunks = (subtree_len / chunk_len).to_uint64()
    if subtree_len <= chunk_len {
      hash_full_chunk_cv_bytes(
        data,
        pos,
        self.chunk.chunk_counter,
        self.batch_cvs,
        0,
        self.scratch,
        self.simd,
        self.cv_buf,
      )
      self.push_cv_from(self.batch_cvs, 0, self.chunk.chunk_counter)
    } else {
      subtree_pair_bytes(
        data[pos:pos + subtree_len],
        self.chunk.chunk_counter,
        self.pair_buf,
        0,
        self.simd,
      )
      self.push_cv_from(self.pair_buf, 0, self.chunk.chunk_counter)
      self.push_cv_from(
        self.pair_buf,
        out_len_bytes,
        self.chunk.chunk_counter + subtree_chunks / 2UL,
      )
    }
    self.chunk.chunk_counter = self.chunk.chunk_counter + subtree_chunks
    pos += subtree_len
  }
  if len - pos > 0 {
    self.chunk.update(data[pos:len], self.scratch)
    self.merge_cv_stack(self.chunk.chunk_counter)
  }
}

///|
/// Builds the final root `Output` without mutating this hasher. Ported from
/// upstream `final_output` using a non-consuming right fold of the stack.
fn Hasher::final_output(self : Hasher) -> Output {
  if self.stack_len == 0 {
    return self.chunk.output()
  }
  let mut num_remaining = self.stack_len
  let mut output = if self.chunk.count() > 0 {
    self.chunk.output()
  } else {
    let o = parent_output_from_bytes(
      self.cv_stack,
      (num_remaining - 2) * out_len_bytes,
    )
    num_remaining = num_remaining - 2
    o
  }
  let left_cv = FixedArray::make(8, 0U)
  let right_cv = FixedArray::make(8, 0U)
  while num_remaining > 0 {
    num_remaining = num_remaining - 1
    output.chaining_words(right_cv, self.scratch, self.simd)
    bytes32_to_words8(self.cv_stack, num_remaining * out_len_bytes, left_cv)
    output = make_parent_output(left_cv, right_cv)
  }
  output
}

///|
/// Returns the 32-byte BLAKE3 digest of everything written so far.
///
/// This method is non-consuming and idempotent: calling it repeatedly returns
/// equal digests, and calling `write` afterwards continues hashing from the
/// same message state. It does not modify `self` (only private scratch memory
/// is used transiently) or any alias's observable state. The returned `Bytes`
/// is freshly allocated. For the same written bytes it equals `hash(prefix)`
/// and `self.xof(length=32)`. Backend SIMD behavior follows the `simd` flag
/// supplied to `Hasher::new`.
///
/// ```mbt check
/// test {
///   let h = @blake3.Hasher::new()
///   h.write(b"hello")
///   let first = h.digest()
///   h.write(b" world")
///   assert_eq(h.digest(), @blake3.hash(b"hello world"))
///   assert_eq(first, @blake3.hash(b"hello"))
/// }
/// ```
pub fn Hasher::digest(self : Hasher) -> Bytes {
  root_digest32(self.final_output(), self.simd, self.scratch)
}

///|
/// Returns the first `length` bytes of the root XOF stream of everything
/// written so far, starting at byte offset 0 on every call.
///
/// `xof` is non-consuming and stateless with respect to read position: it does
/// NOT maintain or advance a reader cursor, and repeated calls return the same
/// prefix. `xof(length=32)` always equals `digest()`, and `xof(length=n)` is a
/// prefix of `xof(length=m)` whenever `0 <= n <= m`. When `length <= 0`
/// (including negative lengths), returns an empty `Bytes` without compressing
/// and without panicking. The returned `Bytes` is freshly allocated.
pub fn Hasher::xof(self : Hasher, length~ : Int32) -> Bytes {
  if length <= 0 {
    return b""
  }
  root_xof_bytes(self.final_output(), length, self.simd, self.scratch)
}

///|
/// Resets this hasher to its initial empty state while keeping its `simd` flag.
///
/// Equivalent in result to replacing the state with `Hasher::new(simd=self.simd)`.
/// Mutates this hasher and every alias that refers to it. Independent copies
/// made earlier with `copy()` are unaffected.
pub fn Hasher::reset(self : Hasher) -> Unit {
  self.chunk.reset(0UL)
  self.stack_len = 0
}

///|
/// Returns an independent deep copy of this hasher at its current state.
///
/// All mutable buffers — the chunk chaining value and block buffer, the CV
/// stack, counters, and scratch arrays — are newly allocated and never shared
/// with the original. Writing, resetting, or finalizing either hasher has no
/// effect on the other. `copy()` itself does not modify `self` and the copy
/// inherits `simd`.
///
/// ```mbt check
/// test {
///   let a = @blake3.Hasher::new()
///   a.write(b"shared")
///   let b = a.copy()
///   a.write(b"-left")
///   b.write(b"-right")
///   assert_eq(a.digest(), @blake3.hash(b"shared-left"))
///   assert_eq(b.digest(), @blake3.hash(b"shared-right"))
/// }
/// ```
pub fn Hasher::copy(self : Hasher) -> Hasher {
  let cv_stack = FixedArray::make(max_stack_cvs * out_len_bytes, b'\x00')
  for i in 0..<(self.stack_len * out_len_bytes) {
    cv_stack[i] = self.cv_stack[i]
  }
  {
    simd: self.simd,
    chunk: self.chunk.copy(),
    cv_stack,
    stack_len: self.stack_len,
    scratch: make_scratch(),
    cv_buf: FixedArray::make(8, 0U),
    pair_buf: FixedArray::make(64, b'\x00'),
    batch_cvs: FixedArray::make(4 * out_len_bytes, b'\x00'),
  }
}
