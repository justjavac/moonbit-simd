///|
/// Decodes one complete raw Snappy stream from `input` into a working buffer of
/// exactly the preamble-declared uncompressed length, never reading outside
/// `input` and never writing outside the working buffer. Limit, precedence, and
/// error rules are documented on `decompress` and enforced identically for
/// `simd=false` and `simd=true` on every backend.
fn decompress_internal(
  input : BytesView,
  max_output : Int32,
  expected_size : Int32,
  simd : Bool,
) -> Bytes raise SnappyError {
  if max_output < 0 {
    raise OutputOverflow(limit=max_output)
  }
  if expected_size < -1 {
    raise OutputOverflow(limit=expected_size)
  }
  if expected_size >= 0 && expected_size > max_output {
    raise OutputOverflow(limit=max_output)
  }

  // Preamble: little-endian base-128 varint32 of at most 5 bytes with value
  // `<= 2^32 - 1` (matching upstream `ReadUncompressedLength` and `gaato`).
  let n = input.length()
  let mut ip = 0
  let mut acc = 0UL
  let mut terminated = false
  for i in 0..<5 {
    if ip >= n {
      raise Truncated(offset=n)
    }
    let b = input.unsafe_get(ip).to_uint64()
    ip += 1
    acc = acc | ((b & 0x7FUL) << (i * 7))
    if (b & 0x80UL) == 0UL {
      if acc > 0xFFFFFFFFUL {
        raise Corrupt(offset=0)
      }
      terminated = true
      break
    }
  }
  if !terminated {
    raise Corrupt(offset=0)
  }

  if acc > max_output.to_uint64() {
    raise OutputOverflow(limit=max_output)
  }
  if expected_size >= 0 && acc != expected_size.to_uint64() {
    raise LengthMismatch(expected=expected_size, actual=acc.to_int())
  }
  // Conservative 22x expansion sanity bound before allocation (max valid ratio
  // is 64/3 = 21.33x from copy-2 length 64 in 3 bytes). Never rejects a valid stream.
  if acc > MAX_EXPANSION * (n - ip).to_uint64() {
    raise Corrupt(offset=0)
  }

  let out_len = acc.to_int()
  let work : FixedArray[Byte] = FixedArray::make(out_len, b'\x00')
  let end_op = decode_elements(input, work, ip, out_len, simd)
  finish_bytes(work, end_op)
}
