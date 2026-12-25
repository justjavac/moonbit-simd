///|
/// Executes the Salsa20/8 core (RFC 7914 section 3) in place on 16 little-endian
/// `UInt32` state words `x` (`x.length() >= 16`).
///
/// Eight rounds = four double rounds (column quarter rounds then row quarter
/// rounds) on 32-bit words held in local scalar variables (zero array indexing
/// and zero allocations inside the rounds), followed by feedforward addition of
/// the original input words `x`. On `js`, `UInt32` arithmetic compiles to 32-bit
/// bitwise/int operations without `BigInt`.
fn salsa8_inplace(x : FixedArray[UInt32]) -> Unit {
  let mut v0 = x.unsafe_get(0)
  let mut v1 = x.unsafe_get(1)
  let mut v2 = x.unsafe_get(2)
  let mut v3 = x.unsafe_get(3)
  let mut v4 = x.unsafe_get(4)
  let mut v5 = x.unsafe_get(5)
  let mut v6 = x.unsafe_get(6)
  let mut v7 = x.unsafe_get(7)
  let mut v8 = x.unsafe_get(8)
  let mut v9 = x.unsafe_get(9)
  let mut v10 = x.unsafe_get(10)
  let mut v11 = x.unsafe_get(11)
  let mut v12 = x.unsafe_get(12)
  let mut v13 = x.unsafe_get(13)
  let mut v14 = x.unsafe_get(14)
  let mut v15 = x.unsafe_get(15)
  for _ in 0..<4 {
    // Column round: (0,4,8,12), (5,9,13,1), (10,14,2,6), (15,3,7,11).
    v4 = v4 ^ rotl32(v0 + v12, 7)
    v8 = v8 ^ rotl32(v4 + v0, 9)
    v12 = v12 ^ rotl32(v8 + v4, 13)
    v0 = v0 ^ rotl32(v12 + v8, 18)
    v9 = v9 ^ rotl32(v5 + v1, 7)
    v13 = v13 ^ rotl32(v9 + v5, 9)
    v1 = v1 ^ rotl32(v13 + v9, 13)
    v5 = v5 ^ rotl32(v1 + v13, 18)
    v14 = v14 ^ rotl32(v10 + v6, 7)
    v2 = v2 ^ rotl32(v14 + v10, 9)
    v6 = v6 ^ rotl32(v2 + v14, 13)
    v10 = v10 ^ rotl32(v6 + v2, 18)
    v3 = v3 ^ rotl32(v15 + v11, 7)
    v7 = v7 ^ rotl32(v3 + v15, 9)
    v11 = v11 ^ rotl32(v7 + v3, 13)
    v15 = v15 ^ rotl32(v11 + v7, 18)
    // Row round: (0,1,2,3), (5,6,7,4), (10,11,8,9), (15,12,13,14).
    v1 = v1 ^ rotl32(v0 + v3, 7)
    v2 = v2 ^ rotl32(v1 + v0, 9)
    v3 = v3 ^ rotl32(v2 + v1, 13)
    v0 = v0 ^ rotl32(v3 + v2, 18)
    v6 = v6 ^ rotl32(v5 + v4, 7)
    v7 = v7 ^ rotl32(v6 + v5, 9)
    v4 = v4 ^ rotl32(v7 + v6, 13)
    v5 = v5 ^ rotl32(v4 + v7, 18)
    v11 = v11 ^ rotl32(v10 + v9, 7)
    v8 = v8 ^ rotl32(v11 + v10, 9)
    v9 = v9 ^ rotl32(v8 + v11, 13)
    v10 = v10 ^ rotl32(v9 + v8, 18)
    v12 = v12 ^ rotl32(v15 + v14, 7)
    v13 = v13 ^ rotl32(v12 + v15, 9)
    v14 = v14 ^ rotl32(v13 + v12, 13)
    v15 = v15 ^ rotl32(v14 + v13, 18)
  }
  x.unsafe_set(0, x.unsafe_get(0) + v0)
  x.unsafe_set(1, x.unsafe_get(1) + v1)
  x.unsafe_set(2, x.unsafe_get(2) + v2)
  x.unsafe_set(3, x.unsafe_get(3) + v3)
  x.unsafe_set(4, x.unsafe_get(4) + v4)
  x.unsafe_set(5, x.unsafe_get(5) + v5)
  x.unsafe_set(6, x.unsafe_get(6) + v6)
  x.unsafe_set(7, x.unsafe_get(7) + v7)
  x.unsafe_set(8, x.unsafe_get(8) + v8)
  x.unsafe_set(9, x.unsafe_get(9) + v9)
  x.unsafe_set(10, x.unsafe_get(10) + v10)
  x.unsafe_set(11, x.unsafe_get(11) + v11)
  x.unsafe_set(12, x.unsafe_get(12) + v12)
  x.unsafe_set(13, x.unsafe_get(13) + v13)
  x.unsafe_set(14, x.unsafe_get(14) + v14)
  x.unsafe_set(15, x.unsafe_get(15) + v15)
}

///|
/// Scalar RFC 7914 `BlockMix` (`soft.rs` equivalent) in canonical byte layout.
///
/// Reads `2 * r` 64-byte sub-blocks of `input`, chains `X = Salsa20/8(X xor B_i)`,
/// and writes even-indexed `X` results to the first half of `output` and
/// odd-indexed `X` results to the second half:
/// `Y_0, Y_2, ..., Y_{2r-2}, Y_1, Y_3, ..., Y_{2r-1}`.
///
/// Preconditions: `input.length() >= 128 * r`, `output.length() >= 128 * r`,
/// `r >= 1`, `x.length() >= 16` (caller-owned scratch, reused with zero heap
/// allocation per call), and `input` and `output` refer to disjoint arrays.
fn block_mix_scalar(
  input : FixedArray[Byte],
  output : FixedArray[Byte],
  r : Int32,
  x : FixedArray[UInt32],
) -> Unit {
  let block_bytes = 128 * r
  let in_bytes : Bytes = input.unsafe_reinterpret_as_bytes()
  let last_off = block_bytes - 64
  for k in 0..<16 {
    x.unsafe_set(k, in_bytes.unsafe_read_uint32_le(last_off + k * 4))
  }
  let half_bytes = r * 64
  for i in 0..<(2 * r) {
    let in_off = i * 64
    for k in 0..<16 {
      x.unsafe_set(
        k,
        x.unsafe_get(k) ^ in_bytes.unsafe_read_uint32_le(in_off + k * 4),
      )
    }
    salsa8_inplace(x)
    let pos = if i % 2 == 0 { i / 2 * 64 } else { i / 2 * 64 + half_bytes }
    for k in 0..<16 {
      output.unsafe_write_uint32_le(pos + k * 4, x.unsafe_get(k))
    }
  }
}
