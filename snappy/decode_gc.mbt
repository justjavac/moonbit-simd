// Target-gated to `wasm-gc` via `moon.pkg` `options(targets)`.

///|
/// Scalar element decode loop for `wasm-gc` using 32-bit word copies (works on
/// both `wasm-gc` and shares structure with the JS scalar loop). Same error and
/// bounds semantics as the `native`/`wasm` loop. `out_len` equals `work.length()`.
fn decode_elements(
  input : BytesView,
  work : FixedArray[Byte],
  ip_start : Int32,
  out_len : Int32,
  simd : Bool,
) -> Int32 raise SnappyError {
  let _ = simd
  let n = input.length()
  let inb = input.data()
  let ib = input.start_offset()
  let mut ip = ip_start
  let mut op = 0
  while ip < n {
    let tag_pos = ip
    let tag = inb.unsafe_get(ib + ip).to_int()
    ip += 1
    if (tag & 3) == 0 {
      let code = tag >> 2
      let mut lit64 = (code + 1).to_uint64()
      if code >= 60 {
        let k = code - 59
        if n - ip < k {
          raise Truncated(offset=n)
        }
        let mut v = 0UL
        for j in 0..<k {
          v = v | (inb.unsafe_get(ib + ip + j).to_uint64() << (8 * j))
        }
        ip += k
        lit64 = v + 1UL
      }
      if lit64 > (n - ip).to_uint64() {
        raise Truncated(offset=n)
      }
      if lit64 > (out_len - op).to_uint64() {
        raise Corrupt(offset=tag_pos)
      }
      let len = lit64.to_int()
      if len <= 16 && n - ip >= 16 && out_len - op >= 16 {
        for w in 0..<4 {
          work.unsafe_write_uint32_le(
            op + w * 4,
            inb.unsafe_read_uint32_le(ib + ip + w * 4),
          )
        }
      } else {
        copy_literals_dispatch(input, ip, work, op, len, false)
      }
      ip += len
      op += len
    } else {
      let kind = tag & 3
      let len = if kind == 1 { 4 + ((tag >> 2) & 7) } else { 1 + (tag >> 2) }
      let off_u : UInt32 = if kind == 1 {
        if n - ip < 1 {
          raise Truncated(offset=n)
        }
        let o = ((tag >> 5 << 8) | inb.unsafe_get(ib + ip).to_int()).reinterpret_as_uint()
        ip += 1
        o
      } else if kind == 2 {
        if n - ip < 2 {
          raise Truncated(offset=n)
        }
        let o = inb.unsafe_get(ib + ip).to_uint() |
          (inb.unsafe_get(ib + ip + 1).to_uint() << 8)
        ip += 2
        o
      } else {
        if n - ip < 4 {
          raise Truncated(offset=n)
        }
        let o = inb.unsafe_read_uint32_le(ib + ip)
        ip += 4
        o
      }
      if off_u == 0U || off_u > op.reinterpret_as_uint() {
        raise Corrupt(offset=tag_pos)
      }
      if len.to_uint64() > (out_len - op).to_uint64() {
        raise Corrupt(offset=tag_pos)
      }
      let offset = off_u.reinterpret_as_int()
      copy_match_dispatch(work, op, offset, len, false)
      op += len
    }
  }
  if op != out_len {
    raise Truncated(offset=n)
  }
  op
}
