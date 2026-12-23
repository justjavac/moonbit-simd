// Linear-memory Wasm dispatch implementations.

///|
/// Single-block path on linear-memory Wasm uses the row-layout `V128` kernel.
fn block_simd(
  cipher : Cipher,
  counter : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  out : FixedArray[Byte],
  at : Int32,
) -> Unit {
  simd_block_row_wasm(cipher, counter, n0, n1, n2, out, at)
}

///|
/// Wasm `simd=true` uses four-block lane-parallel `V128` batches from 256 bytes.
fn xor_simd(
  cipher : Cipher,
  data : BytesView,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  counter : UInt32,
) -> Bytes {
  let length = data.length()
  if length < 256 {
    return scalar_xor(cipher, data, n0, n1, n2, counter)
  }
  let out = FixedArray::make(length, b'\x00')
  let mut at = 0
  let mut ctr = counter.to_uint64()
  while length - at >= 256 {
    simd_xor_4_vecstore(cipher, ctr.to_uint(), n0, n1, n2, data, at, out, at)
    at += 256
    ctr += 4UL
  }
  if at < length {
    xor_tail_into(cipher, data, n0, n1, n2, ctr.to_uint(), at, out)
  }
  out.unsafe_reinterpret_as_bytes()
}
