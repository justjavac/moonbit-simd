///|
/// Decodes one raw LZ4 block from `input` into a single working buffer of
/// `limit` bytes, never reading outside `input` and never writing outside the
/// working buffer (all copy kernels write exact lengths bounded by `limit`).
/// Limit parameter rules and error mappings are documented on `decompress`.
fn decompress_block_internal(
  input : BytesView,
  max_output : Int32,
  expected_size : Int32,
  simd : Bool,
) -> Bytes raise Lz4Error {
  if max_output < 0 {
    raise OutputOverflow(limit=max_output)
  }
  if expected_size < -1 {
    raise OutputOverflow(limit=expected_size)
  }
  if expected_size >= 0 && expected_size > max_output {
    raise OutputOverflow(limit=max_output)
  }
  let limit = if expected_size >= 0 { expected_size } else { max_output }
  let work : FixedArray[Byte] = FixedArray::make(limit, b'\x00')
  let n = input.length()
  let mut ip = 0
  let mut op = 0

  for ;; {
    if ip >= n {
      raise Truncated(offset=n)
    }
    let token_pos = ip
    let token = input.unsafe_get(ip).to_int()
    ip += 1
    let lit_nib = token >> 4
    let mut lit64 = lit_nib.to_int64()
    if lit_nib == 15 {
      for ;; {
        if ip >= n {
          raise Truncated(offset=n)
        }
        let b = input.unsafe_get(ip).to_int()
        ip += 1
        lit64 += b.to_int64()
        if b != 255 {
          break
        }
      }
    }

    // Check input availability before capacity, and capacity before slicing or
    // advancing indices, so `ip + lit_len` and `op + lit_len` never overflow.
    if lit64 > (n - ip).to_int64() {
      raise Truncated(offset=n)
    }
    if lit64 > (limit - op).to_int64() {
      raise OutputOverflow(limit~)
    }
    let lit_len = lit64.to_int()
    let lit_end_in = ip + lit_len
    let lit_end_out = op + lit_len

    // A sequence whose literals leave fewer than 8 input bytes (2-byte offset
    // + next token + 5 last literals) must be the final literals-only sequence
    // and must reach the exact end of the input view, matching upstream
    // `LZ4_decompress_safe` input margin checks.
    if n - lit_end_in < 8 {
      if lit_end_in != n {
        raise Malformed(offset=token_pos)
      }
      copy_literals_dispatch(input, ip, work, op, lit_len, simd)
      op = lit_end_out
      break
    }

    copy_literals_dispatch(input, ip, work, op, lit_len, simd)
    ip = lit_end_in
    op = lit_end_out

    // `n - ip >= 8` guarantees both offset bytes and following bytes exist.
    let off_pos = ip
    let off = input.unsafe_get(ip).to_int() |
      (input.unsafe_get(ip + 1).to_int() << 8)
    ip += 2
    if off == 0 || off > op {
      raise Malformed(offset=off_pos)
    }

    let ml_nib = token & 15
    let mut ml64 = ml_nib.to_int64()
    if ml_nib == 15 {
      for ;; {
        if ip >= n {
          raise Truncated(offset=n)
        }
        let b = input.unsafe_get(ip).to_int()
        ip += 1
        ml64 += b.to_int64()
        if b != 255 {
          break
        }
      }
    }
    ml64 += 4L
    if ml64 > (limit - op).to_int64() {
      raise OutputOverflow(limit~)
    }
    let ml_len = ml64.to_int()
    copy_match_dispatch(work, op, off, ml_len, simd)
    op += ml_len
  }

  if expected_size >= 0 && op != expected_size {
    raise LengthMismatch(expected=expected_size, actual=op)
  }
  finish_bytes(work, op)
}
