///|
/// Computes the root `Output` for an unkeyed one-shot message of any length.
fn hash_output(data : BytesView, simd : Bool, scratch : Scratch) -> Output {
  if data.length() <= chunk_len {
    let cs = ChunkState::new(0UL, simd)
    cs.update(data, scratch)
    cs.output()
  } else {
    let pair = FixedArray::make(64, b'\x00')
    subtree_pair_bytes(data, 0UL, pair, 0, simd)
    parent_output_from_bytes(pair, 0)
  }
}

///|
/// Compresses the root node at counter 0 with `ROOT` and returns its 32-byte digest.
fn root_digest32(output : Output, simd : Bool, scratch : Scratch) -> Bytes {
  compress_full_into(
    output.cv,
    output.block,
    output.block_len,
    0UL,
    output.flags | flag_root,
    scratch.state,
    simd,
  )
  let out = FixedArray::make(out_len_bytes, b'\x00')
  words8_to_bytes32(scratch.state, out, 0)
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Reads `length` bytes from byte 0 of the root XOF stream of `output`.
///
/// Each 64-byte XOF block compresses `output` with `ROOT` set and with the
/// output block counter (`0, 1, 2, ...`) in place of the chunk counter, using
/// all 16 feed-forward words. Four-block batches (256 output bytes) use
/// 4-way parallel SIMD when `simd` is true on native or linear-memory Wasm;
/// remaining full blocks and the partial tail block use single-compression
/// row SIMD (`simd=true` on native/Wasm) or scalar compression.
fn root_xof_bytes(
  output : Output,
  length : Int32,
  simd : Bool,
  scratch : Scratch,
) -> Bytes {
  if length <= 0 {
    return b""
  }
  let out = FixedArray::make(length, b'\x00')
  let block_bytes = FixedArray::make(block_len_bytes, b'\x00')
  for i in 0..<16 {
    block_bytes.unsafe_write_uint32_le(i * 4, output.block[i])
  }
  let root_flags = output.flags | flag_root
  let mut produced = 0
  let mut block_counter = 0UL
  while length - produced >= 4 * block_len_bytes {
    if hash4_xof_blocks(
        output.cv,
        block_bytes,
        output.block_len,
        block_counter,
        root_flags,
        out,
        produced,
        simd,
      ) {
      produced += 4 * block_len_bytes
      block_counter += 4UL
    } else {
      break
    }
  }
  while length - produced >= block_len_bytes {
    compress_full_into(
      output.cv,
      output.block,
      output.block_len,
      block_counter,
      root_flags,
      scratch.state,
      simd,
    )
    for w in 0..<16 {
      out.unsafe_write_uint32_le(produced + w * 4, scratch.state[w])
    }
    produced += block_len_bytes
    block_counter += 1UL
  }
  let tail = length - produced
  if tail > 0 {
    compress_full_into(
      output.cv,
      output.block,
      output.block_len,
      block_counter,
      root_flags,
      scratch.state,
      simd,
    )
    for w in 0..<16 {
      block_bytes.unsafe_write_uint32_le(w * 4, scratch.state[w])
    }
    for j in 0..<tail {
      out[produced + j] = block_bytes[j]
    }
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Computes the 32-byte BLAKE3 digest of `data`.
///
/// `data` is any `BytesView` (including an unaligned subview); the input is
/// borrowed read-only and never copied or mutated. The returned `Bytes` is
/// freshly allocated with 32 bytes and is independent of subsequent mutations
/// to the input buffer.
///
/// When `simd` is true on `native` or linear-memory `wasm`, compression uses
/// `V128` `i32x4` vectors: single-state row SIMD for individual blocks and
/// 4-way parallel compression for batches of four full chunks (inputs longer
/// than one 1024-byte chunk) and four parent nodes. Inputs of at most one chunk
/// (`<= 1024` bytes) and leftover blocks/parents use single-state row SIMD when
/// `simd` is true. On `wasm-gc` and `js`, `simd=true` falls back to scalar
/// compression. `simd=false` always uses the portable scalar path.
///
/// This API provides unkeyed hashing only. BLAKE3 outputs shorter or longer than
/// 32 bytes are prefixes of the XOF stream; see `hash_xof` for extended output.
///
/// ```mbt check
/// test {
///   let digest = @blake3.hash(b"abc")
///   assert_eq(digest.length(), 32)
///   assert_eq(digest, @blake3.hash(b"abc", simd=false))
/// }
/// ```
pub fn hash(data : BytesView, simd~ : Bool = true) -> Bytes {
  let scratch = make_scratch()
  root_digest32(hash_output(data, simd, scratch), simd, scratch)
}

///|
/// Computes the first `length` bytes of the BLAKE3 XOF output for `data`.
///
/// BLAKE3 extended-output-function (XOF) bytes are a single infinite stream:
/// the first 32 bytes equal `hash(data)` and every shorter or longer result is
/// a prefix of that stream. When `length <= 0` (including negative lengths),
/// this function returns an empty `Bytes` value without compressing anything
/// and does not raise or panic. For `length > 0`, exactly `length` fresh bytes
/// are returned.
///
/// `data` is borrowed read-only without copying or alignment requirements.
/// Backend SIMD behavior matches `hash` (`native`/`wasm` use row SIMD and
/// 4-way parallel SIMD for groups of four 64-byte XOF blocks when `simd` is
/// true; `wasm-gc`/`js` use scalar fallback; `simd=false` is always scalar).
/// Maximum practical `length` is `Int32` range; output beyond `2^64` bytes is
/// outside BLAKE3's specification and unreachable with `Int32` lengths.
///
/// ```mbt check
/// test {
///   let xof = @blake3.hash_xof(b"abc", length=64)
///   assert_eq(xof.length(), 64)
///   assert_eq(xof[:32], @blake3.hash(b"abc")[:])
///   assert_eq(@blake3.hash_xof(b"abc", length=0).length(), 0)
/// }
/// ```
pub fn hash_xof(
  data : BytesView,
  length~ : Int32,
  simd~ : Bool = true,
) -> Bytes {
  if length <= 0 {
    return b""
  }
  let scratch = make_scratch()
  root_xof_bytes(hash_output(data, simd, scratch), length, simd, scratch)
}
