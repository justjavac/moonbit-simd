///|
/// Reusable scratch arrays for scalar and row-SIMD compression.
priv struct Scratch {
  m : FixedArray[UInt32]
  state : FixedArray[UInt32]
}

///|
/// Allocates a fresh 16-word message buffer and 16-word state buffer.
fn make_scratch() -> Scratch {
  { m: FixedArray::make(16, 0U), state: FixedArray::make(16, 0U), }
}

///|
/// Copies eight 32-bit words from `src` into `dst` (both length >= 8).
fn copy_words8(dst : FixedArray[UInt32], src : FixedArray[UInt32]) -> Unit {
  for i in 0..<8 {
    dst[i] = src[i]
  }
}

///|
/// Streaming compression state for one 1024-byte chunk.
///
/// `buf` holds `buf_len` pending bytes of the not-yet-compressed tail block.
/// Bytes at indices `>= buf_len` are never read as message bytes. Ported from
/// upstream `lib.rs` `ChunkState`.
priv struct ChunkState {
  cv : FixedArray[UInt32]
  buf : FixedArray[Byte]
  mut chunk_counter : UInt64
  mut buf_len : Int32
  mut blocks_compressed : Int32
  flags : UInt32
  simd : Bool
}

///|
/// Creates an empty chunk state at `chunk_counter` starting from `iv`.
fn ChunkState::new(chunk_counter : UInt64, simd : Bool) -> ChunkState {
  let cv = FixedArray::make(8, 0U)
  for i in 0..<8 {
    cv[i] = iv[i]
  }
  {
    cv,
    buf: FixedArray::make(block_len_bytes, b'\x00'),
    chunk_counter,
    buf_len: 0,
    blocks_compressed: 0,
    flags: 0U,
    simd,
  }
}

///|
/// Returns the number of message bytes accumulated in this chunk (`0..1024`).
fn ChunkState::count(self : ChunkState) -> Int32 {
  self.blocks_compressed * block_len_bytes + self.buf_len
}

///|
/// Returns `CHUNK_START` when no block of this chunk has been compressed yet.
fn ChunkState::start_flag(self : ChunkState) -> UInt32 {
  if self.blocks_compressed == 0 {
    flag_chunk_start
  } else {
    0U
  }
}

///|
/// Resets this chunk state to start a new chunk at `chunk_counter` from `iv`.
fn ChunkState::reset(self : ChunkState, chunk_counter : UInt64) -> Unit {
  for i in 0..<8 {
    self.cv[i] = iv[i]
  }
  self.chunk_counter = chunk_counter
  self.buf_len = 0
  self.blocks_compressed = 0
}

///|
/// Returns an independent deep copy of this chunk state (fresh `cv` and `buf`).
fn ChunkState::copy(self : ChunkState) -> ChunkState {
  let cv = FixedArray::make(8, 0U)
  for i in 0..<8 {
    cv[i] = self.cv[i]
  }
  let buf = FixedArray::make(block_len_bytes, b'\x00')
  for i in 0..<block_len_bytes {
    buf[i] = self.buf[i]
  }
  {
    cv,
    buf,
    chunk_counter: self.chunk_counter,
    buf_len: self.buf_len,
    blocks_compressed: self.blocks_compressed,
    flags: self.flags,
    simd: self.simd,
  }
}

///|
/// Compresses a full 64-byte buffered block without `CHUNK_END` and updates `cv`.
fn ChunkState::compress_buffered_block(
  self : ChunkState,
  scratch : Scratch,
) -> Unit {
  words_from_fixed_bytes(self.buf, 0, scratch.m)
  compress_full_into(
    self.cv,
    scratch.m,
    64U,
    self.chunk_counter,
    self.flags | self.start_flag(),
    scratch.state,
    self.simd,
  )
  for i in 0..<8 {
    self.cv[i] = scratch.state[i]
  }
  self.buf_len = 0
  self.blocks_compressed += 1
}

///|
/// Absorbs up to `chunk_len - self.count()` bytes from `data` into this chunk.
///
/// Mirrors upstream `ChunkState::update`: fills a partial buffer first and
/// compresses it only when more input remains, compresses full blocks directly
/// from the view while strictly more than 64 bytes remain, and buffers the last
/// 0..64 bytes so `output()` can apply `CHUNK_END`. Caller must ensure total
/// buffered count does not exceed `chunk_len`.
fn ChunkState::update(
  self : ChunkState,
  data : BytesView,
  scratch : Scratch,
) -> Unit {
  let len = data.length()
  let mut pos = 0
  if self.buf_len > 0 {
    let want = block_len_bytes - self.buf_len
    let mut take = len - pos
    if want < take {
      take = want
    }
    copy_bytes_into(self.buf, self.buf_len, data, pos, take)
    self.buf_len += take
    pos += take
    if pos < len {
      self.compress_buffered_block(scratch)
    }
  }
  while len - pos > block_len_bytes {
    words_from_view(data, pos, scratch.m)
    compress_full_into(
      self.cv,
      scratch.m,
      64U,
      self.chunk_counter,
      self.flags | self.start_flag(),
      scratch.state,
      self.simd,
    )
    for i in 0..<8 {
      self.cv[i] = scratch.state[i]
    }
    self.blocks_compressed += 1
    pos += block_len_bytes
  }
  let room = block_len_bytes - self.buf_len
  let mut tail_take = len - pos
  if room < tail_take {
    tail_take = room
  }
  copy_bytes_into(self.buf, self.buf_len, data, pos, tail_take)
  self.buf_len += tail_take
}

///|
/// A node just before final compression: input CV, 16 message words, message
/// byte length, counter (chunk counter for non-root CV, 0 for parent), flags.
/// Adapted from upstream `lib.rs` `Output`.
priv struct Output {
  cv : FixedArray[UInt32]
  block : FixedArray[UInt32]
  block_len : UInt32
  counter : UInt64
  flags : UInt32
}

///|
/// Captures the current chunk's final block and chaining state as an `Output`.
fn ChunkState::output(self : ChunkState) -> Output {
  let cv = FixedArray::make(8, 0U)
  copy_words8(cv, self.cv)
  let block = FixedArray::make(16, 0U)
  words_from_partial_buf(self.buf, self.buf_len, block)
  {
    cv,
    block,
    block_len: self.buf_len.reinterpret_as_uint(),
    counter: self.chunk_counter,
    flags: self.flags | self.start_flag() | flag_chunk_end,
  }
}

///|
/// Computes a non-root chaining value into `out_cv` (8 words) without mutating `self`.
fn Output::chaining_words(
  self : Output,
  out_cv : FixedArray[UInt32],
  scratch : Scratch,
  simd : Bool,
) -> Unit {
  compress_full_into(
    self.cv,
    self.block,
    self.block_len,
    self.counter,
    self.flags,
    scratch.state,
    simd,
  )
  for i in 0..<8 {
    out_cv[i] = scratch.state[i]
  }
}

///|
/// Computes a non-root chaining value as 32 little-endian bytes in `out`.
fn Output::chaining_bytes32(
  self : Output,
  out : FixedArray[Byte],
  out_off : Int32,
  scratch : Scratch,
  simd : Bool,
) -> Unit {
  compress_full_into(
    self.cv,
    self.block,
    self.block_len,
    self.counter,
    self.flags,
    scratch.state,
    simd,
  )
  words8_to_bytes32(scratch.state, out, out_off)
}

///|
/// Computes a chunk state's non-root chaining value directly to 32 bytes.
fn chunk_cv_bytes32(
  cs : ChunkState,
  out : FixedArray[Byte],
  out_off : Int32,
  scratch : Scratch,
  simd : Bool,
) -> Unit {
  words_from_partial_buf(cs.buf, cs.buf_len, scratch.m)
  compress_full_into(
    cs.cv,
    scratch.m,
    cs.buf_len.reinterpret_as_uint(),
    cs.chunk_counter,
    cs.flags | cs.start_flag() | flag_chunk_end,
    scratch.state,
    simd,
  )
  words8_to_bytes32(scratch.state, out, out_off)
}

///|
/// Builds a non-root parent `Output` from two 8-word child chaining values.
fn make_parent_output(
  left_words : FixedArray[UInt32],
  right_words : FixedArray[UInt32],
) -> Output {
  let cv = FixedArray::make(8, 0U)
  for i in 0..<8 {
    cv[i] = iv[i]
  }
  let block = FixedArray::make(16, 0U)
  for i in 0..<8 {
    block[i] = left_words[i]
    block[i + 8] = right_words[i]
  }
  { cv, block, block_len: 64U, counter: 0UL, flags: flag_parent, }
}

///|
/// Builds a non-root parent `Output` from 64 contiguous bytes holding two
/// adjacent 32-byte little-endian child chaining values at `src_off` in `src`.
fn parent_output_from_bytes(src : FixedArray[Byte], src_off : Int32) -> Output {
  let block = FixedArray::make(16, 0U)
  words_from_fixed_bytes(src, src_off, block)
  let cv = FixedArray::make(8, 0U)
  for i in 0..<8 {
    cv[i] = iv[i]
  }
  { cv, block, block_len: 64U, counter: 0UL, flags: flag_parent, }
}

///|
/// Hashes one complete 1024-byte chunk at `chunk_off` inside `data` and writes
/// its 32-byte non-root chaining value to `out` at `out_off`.
/// Caller guarantees `chunk_off + 1024 <= data.length()` and `out_off + 32 <=
/// out.length()`. `cv_buf` (8 words) is caller scratch overwritten in place.
fn hash_full_chunk_cv_bytes(
  data : BytesView,
  chunk_off : Int32,
  counter : UInt64,
  out : FixedArray[Byte],
  out_off : Int32,
  scratch : Scratch,
  simd : Bool,
  cv_buf : FixedArray[UInt32],
) -> Unit {
  for i in 0..<8 {
    cv_buf[i] = iv[i]
  }
  for b in 0..<16 {
    let mut bf = 0U
    if b == 0 {
      bf = flag_chunk_start
    }
    if b == 15 {
      bf = flag_chunk_end
    }
    words_from_view(data, chunk_off + b * block_len_bytes, scratch.m)
    compress_full_into(cv_buf, scratch.m, 64U, counter, bf, scratch.state, simd)
    for i in 0..<8 {
      cv_buf[i] = scratch.state[i]
    }
  }
  words8_to_bytes32(cv_buf, out, out_off)
}

///|
/// Reduces a complete input longer than one chunk to the top two child chaining
/// values of its canonical root, written as 64 bytes at `out_pair[out_off]`.
///
/// Full 1024-byte chunks are hashed four at a time with 4-way SIMD when enabled
/// and otherwise with per-chunk compression; a trailing partial chunk (if any)
/// is hashed through `ChunkState`. Parent levels pair adjacent 32-byte chaining
/// values and carry an odd trailing value unchanged to the next level. Pairwise
/// level reduction with odd carry produces exactly BLAKE3's canonical
/// `left_subtree_len` binary tree; stopping at two values preserves both
/// children of the root so the root can later be compressed with `ROOT` and an
/// XOF block counter. Adapted from upstream `hash_all_at_once` /
/// `compress_subtree_to_parent_node`.
fn subtree_pair_bytes(
  data : BytesView,
  chunk_counter : UInt64,
  out_pair : FixedArray[Byte],
  out_off : Int32,
  simd : Bool,
) -> Unit {
  let len = data.length()
  let num_full = len / chunk_len
  let rem = len % chunk_len
  let num_chunks = num_full + (if rem > 0 { 1 } else { 0 })
  let mut cur = FixedArray::make(num_chunks * out_len_bytes, b'\x00')
  let mut next = FixedArray::make(num_chunks * out_len_bytes, b'\x00')
  let scratch = make_scratch()
  let cv_buf = FixedArray::make(8, 0U)
  let mut chunk_idx = 0
  let mut pos = 0
  while num_full - chunk_idx >= 4 {
    if hash4_chunks_cv(
        data,
        pos,
        chunk_counter + chunk_idx.to_uint64(),
        cur,
        chunk_idx * out_len_bytes,
        simd,
      ) {
      chunk_idx += 4
      pos += 4 * chunk_len
    } else {
      break
    }
  }
  while chunk_idx < num_full {
    hash_full_chunk_cv_bytes(
      data,
      pos,
      chunk_counter + chunk_idx.to_uint64(),
      cur,
      chunk_idx * out_len_bytes,
      scratch,
      simd,
      cv_buf,
    )
    chunk_idx += 1
    pos += chunk_len
  }
  if rem > 0 {
    let cs = ChunkState::new(chunk_counter + num_full.to_uint64(), simd)
    cs.update(data[pos:len], scratch)
    cs.output().chaining_bytes32(cur, num_full * out_len_bytes, scratch, simd)
  }
  let mut count = num_chunks
  while count > 2 {
    let num_pairs = count / 2
    let mut pair_idx = 0
    while pair_idx + 4 <= num_pairs {
      if hash4_parents_cv(cur, pair_idx * 64, next, pair_idx * 32, simd) {
        pair_idx += 4
      } else {
        break
      }
    }
    while pair_idx < num_pairs {
      words_from_fixed_bytes(cur, pair_idx * 64, scratch.m)
      compress_full_into(
        iv,
        scratch.m,
        64U,
        0UL,
        flag_parent,
        scratch.state,
        simd,
      )
      for w in 0..<8 {
        next.unsafe_write_uint32_le(pair_idx * 32 + w * 4, scratch.state[w])
      }
      pair_idx += 1
    }
    if count % 2 == 1 {
      let src_off = (count - 1) * out_len_bytes
      let dst_off = num_pairs * out_len_bytes
      for b in 0..<out_len_bytes {
        next[dst_off + b] = cur[src_off + b]
      }
    }
    count = num_pairs + count % 2
    let tmp = cur
    cur = next
    next = tmp
  }
  for b in 0..<64 {
    out_pair[out_off + b] = cur[b]
  }
}
