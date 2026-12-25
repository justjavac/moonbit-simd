// Target-gated to `native` and `wasm` via `moon.pkg` `options(targets)`.

///|
/// Decodes raw Snappy elements from `input` starting at compressed byte index
/// `ip` into `work` until `input` is exhausted, returning final produced byte
/// count (or raising `SnappyError`). `out_len` equals `work.length()`.
/// Element loop inlines the hottest short literal (`len <= 16` with 16 bytes of
/// input/capacity slack) and common match copy (`offset >= 16` and `offset == 1`
/// and `8 <= offset < 16`) paths directly so `moonc` native C codegen keeps them
/// in the loop body with inline `READ_UINT64_LE`/`WRITE_UINT64_LE` macros and SSE2
/// `V128` splat stores, while falling back to `copy_*_dispatch` kernels on other
/// paths. Slack bytes written inside `[op, op + 16)` never exceed `out_len` and
/// are always overwritten by subsequent real element writes before success.
fn decode_elements(
  input : BytesView,
  work : FixedArray[Byte],
  ip_start : Int32,
  out_len : Int32,
  simd : Bool,
) -> Int32 raise SnappyError {
  let n = input.length()
  let inb = input.data()
  let ib = input.start_offset()
  let wb = work.unsafe_reinterpret_as_bytes()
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
        let k = code - 59 // 1..=4 little-endian length bytes of (len - 1)
        if n - ip < k {
          raise Truncated(offset=n)
        }
        let mut v = 0UL
        for j in 0..<k {
          v = v | (inb.unsafe_get(ib + ip + j).to_uint64() << (8 * j))
        }
        ip += k
        lit64 = v + 1UL // up to 2^32, fits UInt64 without overflow
      }
      if lit64 > (n - ip).to_uint64() {
        raise Truncated(offset=n)
      }
      if lit64 > (out_len - op).to_uint64() {
        raise Corrupt(offset=tag_pos)
      }
      let len = lit64.to_int()
      if len <= 16 && n - ip >= 16 && out_len - op >= 16 {
        work.unsafe_write_uint64_le(op, inb.unsafe_read_uint64_le(ib + ip))
        work.unsafe_write_uint64_le(
          op + 8,
          inb.unsafe_read_uint64_le(ib + ip + 8),
        )
      } else {
        copy_literals_dispatch(input, ip, work, op, len, simd)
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
      // Unsigned offset comparison: copy-4 offsets >= 2^31 never wrap negative.
      if off_u == 0U || off_u > op.reinterpret_as_uint() {
        raise Corrupt(offset=tag_pos)
      }
      if len.to_uint64() > (out_len - op).to_uint64() {
        raise Corrupt(offset=tag_pos)
      }
      let offset = off_u.reinterpret_as_int() // `0 < offset <= op <= 0x7FFFFFFF`
      if offset >= 16 {
        let src = op - offset
        if len <= 16 && out_len - op >= 16 {
          work.unsafe_write_uint64_le(op, wb.unsafe_read_uint64_le(src))
          work.unsafe_write_uint64_le(op + 8, wb.unsafe_read_uint64_le(src + 8))
        } else {
          let mut i = 0
          while len - i >= 16 {
            let v = @simd.v128_load(work, src + i)
            @simd.v128_store(work, op + i, v)
            i += 16
          }
          if len - i >= 8 {
            work.unsafe_write_uint64_le(
              op + i,
              wb.unsafe_read_uint64_le(src + i),
            )
            i += 8
          }
          while i < len {
            work.unsafe_set(op + i, wb.unsafe_get(src + i))
            i += 1
          }
        }
      } else if offset == 1 {
        let b = work.unsafe_get(op - 1)
        if simd {
          let v = @simd.i8x16_splat(b)
          let mut i = 0
          while len - i >= 16 {
            @simd.v128_store(work, op + i, v)
            i += 16
          }
          while i < len {
            work.unsafe_set(op + i, b)
            i += 1
          }
        } else {
          let w = b.to_uint64() * 0x0101010101010101UL
          let mut i = 0
          while len - i >= 8 {
            work.unsafe_write_uint64_le(op + i, w)
            i += 8
          }
          while i < len {
            work.unsafe_set(op + i, b)
            i += 1
          }
        }
      } else if offset >= 8 {
        let src = op - offset
        let mut i = 0
        while len - i >= 8 {
          work.unsafe_write_uint64_le(op + i, wb.unsafe_read_uint64_le(src + i))
          i += 8
        }
        while i < len {
          work.unsafe_set(op + i, wb.unsafe_get(src + i))
          i += 1
        }
      } else {
        // `2 <= offset < 8`: dispatch to scalar or period-strided SIMD kernel.
        copy_match_dispatch(work, op, offset, len, simd)
      }
      op += len
    }
  }
  if op != out_len {
    raise Truncated(offset=n)
  }
  op
}
