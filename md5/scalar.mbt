///|
/// Rotates a 32-bit unsigned word left by `s` bits (`1 <= s <= 31` at all call sites).
#inline
fn rotl32(x : UInt32, s : Int32) -> UInt32 {
  (x << s) | (x >> (32 - s))
}

///|
/// Reads one little-endian 32-bit word from `data` starting at byte offset `off`.
///
/// Caller proves `0 <= off` and `off + 4 <= data.length()`. Offsets that are
/// multiples of 4 use the `Bytes::unsafe_read_uint32_le` compiler intrinsic; on
/// native C its `READ_UINT32_LE` macro is a direct `uint32_t*` load, so restricted
/// to 4-byte-aligned offsets it has no C alignment undefined behavior. Unaligned
/// offsets assemble from four `Byte` loads (alignment 1 on all platforms, which
/// optimizing C compilers fold into unaligned loads on x86/ARM). On Wasm,
/// `wasm-gc`, and `js` both branches are well-defined for unaligned offsets.
#inline
fn read_u32_le_bytes(data : Bytes, off : Int32) -> UInt32 {
  if (off & 3) == 0 {
    data.unsafe_read_uint32_le(off)
  } else {
    data.unsafe_get(off).to_uint() |
    (data.unsafe_get(off + 1).to_uint() << 8) |
    (data.unsafe_get(off + 2).to_uint() << 16) |
    (data.unsafe_get(off + 3).to_uint() << 24)
  }
}

///|
/// Scalar MD5 round-1 `FF` step: `v + rotl32(u + F(v, w, z) + m + k, s)`.
///
/// Uses the three-instruction identity `F(v, w, z) = z ^ (v & (w ^ z))`, which
/// equals RFC 1321 `(v & w) | (~v & z)`. `UInt32` arithmetic wraps modulo `2^32`
/// and uses no 64-bit integers (no BigInt on the JS backend).
#inline
fn op_f(
  u : UInt32,
  v : UInt32,
  w : UInt32,
  z : UInt32,
  m : UInt32,
  k : UInt32,
  s : Int32,
) -> UInt32 {
  v + rotl32(u + (z ^ (v & (w ^ z))) + m + k, s)
}

///|
/// Scalar MD5 round-2 `GG` step: `v + rotl32(u + G(v, w, z) + m + k, s)`.
///
/// Uses `G(v, w, z) = w ^ (z & (v ^ w))`, which equals RFC 1321
/// `(v & z) | (w & ~z)`. Wraps modulo `2^32` using `UInt32` only.
#inline
fn op_g(
  u : UInt32,
  v : UInt32,
  w : UInt32,
  z : UInt32,
  m : UInt32,
  k : UInt32,
  s : Int32,
) -> UInt32 {
  v + rotl32(u + (w ^ (z & (v ^ w))) + m + k, s)
}

///|
/// Scalar MD5 round-3 `HH` step: `v + rotl32(u + H(v, w, z) + m + k, s)`.
///
/// `H(v, w, z) = v ^ w ^ z`. Wraps modulo `2^32` using `UInt32` only.
#inline
fn op_h(
  u : UInt32,
  v : UInt32,
  w : UInt32,
  z : UInt32,
  m : UInt32,
  k : UInt32,
  s : Int32,
) -> UInt32 {
  v + rotl32(u + (v ^ w ^ z) + m + k, s)
}

///|
/// Scalar MD5 round-4 `II` step: `v + rotl32(u + I(v, w, z) + m + k, s)`.
///
/// Uses `I(v, w, z) = w ^ (v | ~z)` per RFC 1321. Wraps modulo `2^32` using
/// `UInt32` only.
#inline
fn op_i(
  u : UInt32,
  v : UInt32,
  w : UInt32,
  z : UInt32,
  m : UInt32,
  k : UInt32,
  s : Int32,
) -> UInt32 {
  v + rotl32(u + (w ^ (v | z.lnot())) + m + k, s)
}

///|
/// Compresses one 64-byte MD5 block given as 16 little-endian 32-bit words
/// `x0..x15` into the 4-word chaining state `state` in place with feed-forward.
///
/// `state` indices `0..4` are `a, b, c, d`. Any initial `state` contents are
/// accepted (not restricted to the MD5 IV). All 64 rounds are fully unrolled with
/// literal `K` constants (`floor(2^32 * abs(sin(i+1)))`), literal rotation
/// amounts, and compile-time message word indices. Uses only local `UInt32`
/// variables and `state` slots: zero heap allocations. Caller guarantees
/// `state.length() >= 4`.
fn compress_scalar_words(
  state : FixedArray[UInt32],
  x0 : UInt32,
  x1 : UInt32,
  x2 : UInt32,
  x3 : UInt32,
  x4 : UInt32,
  x5 : UInt32,
  x6 : UInt32,
  x7 : UInt32,
  x8 : UInt32,
  x9 : UInt32,
  x10 : UInt32,
  x11 : UInt32,
  x12 : UInt32,
  x13 : UInt32,
  x14 : UInt32,
  x15 : UInt32,
) -> Unit {
  let s0 = state.unsafe_get(0)
  let s1 = state.unsafe_get(1)
  let s2 = state.unsafe_get(2)
  let s3 = state.unsafe_get(3)
  let mut a = s0
  let mut b = s1
  let mut c = s2
  let mut d = s3
  a = op_f(a, b, c, d, x0, 0xd76aa478U, 7)
  d = op_f(d, a, b, c, x1, 0xe8c7b756U, 12)
  c = op_f(c, d, a, b, x2, 0x242070dbU, 17)
  b = op_f(b, c, d, a, x3, 0xc1bdceeeU, 22)
  a = op_f(a, b, c, d, x4, 0xf57c0fafU, 7)
  d = op_f(d, a, b, c, x5, 0x4787c62aU, 12)
  c = op_f(c, d, a, b, x6, 0xa8304613U, 17)
  b = op_f(b, c, d, a, x7, 0xfd469501U, 22)
  a = op_f(a, b, c, d, x8, 0x698098d8U, 7)
  d = op_f(d, a, b, c, x9, 0x8b44f7afU, 12)
  c = op_f(c, d, a, b, x10, 0xffff5bb1U, 17)
  b = op_f(b, c, d, a, x11, 0x895cd7beU, 22)
  a = op_f(a, b, c, d, x12, 0x6b901122U, 7)
  d = op_f(d, a, b, c, x13, 0xfd987193U, 12)
  c = op_f(c, d, a, b, x14, 0xa679438eU, 17)
  b = op_f(b, c, d, a, x15, 0x49b40821U, 22)
  a = op_g(a, b, c, d, x1, 0xf61e2562U, 5)
  d = op_g(d, a, b, c, x6, 0xc040b340U, 9)
  c = op_g(c, d, a, b, x11, 0x265e5a51U, 14)
  b = op_g(b, c, d, a, x0, 0xe9b6c7aaU, 20)
  a = op_g(a, b, c, d, x5, 0xd62f105dU, 5)
  d = op_g(d, a, b, c, x10, 0x02441453U, 9)
  c = op_g(c, d, a, b, x15, 0xd8a1e681U, 14)
  b = op_g(b, c, d, a, x4, 0xe7d3fbc8U, 20)
  a = op_g(a, b, c, d, x9, 0x21e1cde6U, 5)
  d = op_g(d, a, b, c, x14, 0xc33707d6U, 9)
  c = op_g(c, d, a, b, x3, 0xf4d50d87U, 14)
  b = op_g(b, c, d, a, x8, 0x455a14edU, 20)
  a = op_g(a, b, c, d, x13, 0xa9e3e905U, 5)
  d = op_g(d, a, b, c, x2, 0xfcefa3f8U, 9)
  c = op_g(c, d, a, b, x7, 0x676f02d9U, 14)
  b = op_g(b, c, d, a, x12, 0x8d2a4c8aU, 20)
  a = op_h(a, b, c, d, x5, 0xfffa3942U, 4)
  d = op_h(d, a, b, c, x8, 0x8771f681U, 11)
  c = op_h(c, d, a, b, x11, 0x6d9d6122U, 16)
  b = op_h(b, c, d, a, x14, 0xfde5380cU, 23)
  a = op_h(a, b, c, d, x1, 0xa4beea44U, 4)
  d = op_h(d, a, b, c, x4, 0x4bdecfa9U, 11)
  c = op_h(c, d, a, b, x7, 0xf6bb4b60U, 16)
  b = op_h(b, c, d, a, x10, 0xbebfbc70U, 23)
  a = op_h(a, b, c, d, x13, 0x289b7ec6U, 4)
  d = op_h(d, a, b, c, x0, 0xeaa127faU, 11)
  c = op_h(c, d, a, b, x3, 0xd4ef3085U, 16)
  b = op_h(b, c, d, a, x6, 0x04881d05U, 23)
  a = op_h(a, b, c, d, x9, 0xd9d4d039U, 4)
  d = op_h(d, a, b, c, x12, 0xe6db99e5U, 11)
  c = op_h(c, d, a, b, x15, 0x1fa27cf8U, 16)
  b = op_h(b, c, d, a, x2, 0xc4ac5665U, 23)
  a = op_i(a, b, c, d, x0, 0xf4292244U, 6)
  d = op_i(d, a, b, c, x7, 0x432aff97U, 10)
  c = op_i(c, d, a, b, x14, 0xab9423a7U, 15)
  b = op_i(b, c, d, a, x5, 0xfc93a039U, 21)
  a = op_i(a, b, c, d, x12, 0x655b59c3U, 6)
  d = op_i(d, a, b, c, x3, 0x8f0ccc92U, 10)
  c = op_i(c, d, a, b, x10, 0xffeff47dU, 15)
  b = op_i(b, c, d, a, x1, 0x85845dd1U, 21)
  a = op_i(a, b, c, d, x8, 0x6fa87e4fU, 6)
  d = op_i(d, a, b, c, x15, 0xfe2ce6e0U, 10)
  c = op_i(c, d, a, b, x6, 0xa3014314U, 15)
  b = op_i(b, c, d, a, x13, 0x4e0811a1U, 21)
  a = op_i(a, b, c, d, x4, 0xf7537e82U, 6)
  d = op_i(d, a, b, c, x11, 0xbd3af235U, 10)
  c = op_i(c, d, a, b, x2, 0x2ad7d2bbU, 15)
  b = op_i(b, c, d, a, x9, 0xeb86d391U, 21)
  state.unsafe_set(0, s0 + a)
  state.unsafe_set(1, s1 + b)
  state.unsafe_set(2, s2 + c)
  state.unsafe_set(3, s3 + d)
}

///|
/// Compresses the 64-byte block at byte offset `off` of `src` into `state` in place.
///
/// Caller proves `0 <= off` and `off + 64 <= src.length()` and
/// `state.length() >= 4`. Never mutates `src`. Zero heap allocations.
fn compress_scalar_block_bytes(
  state : FixedArray[UInt32],
  src : Bytes,
  off : Int32,
) -> Unit {
  compress_scalar_words(
    state,
    read_u32_le_bytes(src, off + 0),
    read_u32_le_bytes(src, off + 4),
    read_u32_le_bytes(src, off + 8),
    read_u32_le_bytes(src, off + 12),
    read_u32_le_bytes(src, off + 16),
    read_u32_le_bytes(src, off + 20),
    read_u32_le_bytes(src, off + 24),
    read_u32_le_bytes(src, off + 28),
    read_u32_le_bytes(src, off + 32),
    read_u32_le_bytes(src, off + 36),
    read_u32_le_bytes(src, off + 40),
    read_u32_le_bytes(src, off + 44),
    read_u32_le_bytes(src, off + 48),
    read_u32_le_bytes(src, off + 52),
    read_u32_le_bytes(src, off + 56),
    read_u32_le_bytes(src, off + 60),
  )
}

///|
/// Compresses the first 64 bytes of byte buffer `block` into `state` in place.
///
/// Caller guarantees `block.length() == 64` and `state.length() >= 4`. Uses a
/// zero-copy read-only `Bytes` view over `block` and aligned 32-bit loads.
/// Zero heap allocations.
fn compress_scalar_fixed(
  state : FixedArray[UInt32],
  block : FixedArray[Byte],
) -> Unit {
  compress_scalar_block_bytes(state, block.unsafe_reinterpret_as_bytes(), 0)
}

///|
/// Serializes four MD5 state words `(a, b, c, d)` little-endian into a fresh
/// 16-byte `Bytes` digest.
///
/// Allocates a fresh `FixedArray[Byte]` of length 16 on every call and converts
/// it to `Bytes` via zero-copy `unsafe_reinterpret_as_bytes()`. The returned
/// `Bytes` never aliases any other live buffer or previously returned digest
/// and is never mutated after creation.
fn lane_digest_bytes(a : UInt32, b : UInt32, c : UInt32, d : UInt32) -> Bytes {
  let out = FixedArray::make(DIGEST_BYTES, b'\x00')
  out.unsafe_write_uint32_le(0, a)
  out.unsafe_write_uint32_le(4, b)
  out.unsafe_write_uint32_le(8, c)
  out.unsafe_write_uint32_le(12, d)
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Computes the RFC 1321 MD5 digest of `input` in one shot with scalar `UInt32`
/// rounds, returning a fresh 16-byte `Bytes`.
///
/// Accepts any view length (including `0`) and any view byte offset or alignment;
/// only bytes inside the view are read, `input` is never mutated or retained,
/// and the result never aliases `input`. Full 64-byte blocks are compressed
/// directly from `input.data()` at backing offset `start_offset() + pos`.
/// Padding appends `0x80`, zeros to offset 56 modulo 64, and the 64-bit
/// little-endian bit length computed from `UInt32` halves (`n << 3`, `n >> 29`)
/// so no `UInt64` arithmetic is used. Never raises.
fn hash_scalar_one(input : BytesView) -> Bytes {
  let state = FixedArray::make(4, 0U)
  state.unsafe_set(0, IV_A)
  state.unsafe_set(1, IV_B)
  state.unsafe_set(2, IV_C)
  state.unsafe_set(3, IV_D)
  let n = input.length()
  let src = input.data()
  let base = input.start_offset()
  let nfull = n / BLOCK_BYTES
  let mut off = base
  for _b in 0..<nfull {
    compress_scalar_block_bytes(state, src, off)
    off += BLOCK_BYTES
  }
  // SAFETY: `off == base + nfull * 64` and `rem = n - nfull * 64` is in `0..<64`,
  // so `off + rem == base + n <= src.length()`.
  let rem = n - nfull * BLOCK_BYTES
  let block = FixedArray::make(BLOCK_BYTES, b'\x00')
  if rem > 0 {
    block.blit_from_bytes(0, src, off, rem)
  }
  block.unsafe_set(rem, b'\x80')
  let u = n.reinterpret_as_uint()
  if rem >= 56 {
    compress_scalar_fixed(state, block)
    block.fill(b'\x00')
  }
  block.unsafe_write_uint32_le(56, u << 3)
  block.unsafe_write_uint32_le(60, u >> 29)
  compress_scalar_fixed(state, block)
  lane_digest_bytes(
    state.unsafe_get(0),
    state.unsafe_get(1),
    state.unsafe_get(2),
    state.unsafe_get(3),
  )
}

///|
/// Fills every slot of `out` with fresh scalar 16-byte MD5 digests of `inputs`.
///
/// Caller guarantees `out.length() == inputs.length()`. Every `out[i]` is
/// allocated independently by `hash_scalar_one`, so outputs never alias each
/// other or the input array. Handles `inputs.length() == 0` (writes nothing).
fn hash_many_scalar_fill(inputs : Array[BytesView], out : Array[Bytes]) -> Unit {
  for i in 0..<inputs.length() {
    out[i] = hash_scalar_one(inputs[i])
  }
}
