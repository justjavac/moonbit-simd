// Bounded raw RFC 1951 DEFLATE decoder state machine, adapted from zlib 1.3.1
// `inflate.c` block/header handling and `inffast.c` table-driven inner loop.

///|
/// Ensures `work` has room for `add` more output bytes at `out_pos` without
/// exceeding `max_output`, growing `work` geometrically (bounded by `max_output`)
/// and copying initialized bytes when reallocation is required.
///
/// Caller invariants: `out_pos >= 0`, `out_pos <= max_output`,
/// `out_pos <= work.length()`, `add >= 0`, `max_output >= 0`. Because
/// `add <= max_output - out_pos` is checked first, `out_pos + add <= max_output`
/// never overflows `Int32`. Returns `work` unchanged (zero allocation) when
/// capacity already suffices.
#inline
fn ensure_out_capacity(
  work : FixedArray[Byte],
  out_pos : Int32,
  add : Int32,
  max_output : Int32,
) -> FixedArray[Byte] raise InflateError {
  if add > max_output - out_pos {
    raise OutputOverflow(limit=max_output)
  }
  if add <= work.length() - out_pos {
    return work
  }
  let needed = out_pos + add
  let cap = work.length()
  let mut new_cap = if cap > 0x3FFFFFFF { 0x7FFFFFFF } else { cap * 2 }
  if new_cap < 64 {
    new_cap = 64
  }
  if new_cap < needed {
    new_cap = needed
  }
  if new_cap > max_output {
    new_cap = max_output
  }
  if new_cap < needed || new_cap < 0 {
    raise OutputOverflow(limit=max_output)
  }
  let grown = FixedArray::make(new_cap, b'\x00')
  if out_pos > 0 {
    FixedArray::unsafe_blit(grown, 0, work, 0, out_pos)
  }
  grown
}

///|
/// Converts the working buffer to an exact-length `Bytes` of length `out_pos`.
/// Zero-copy reinterprets `work` when `work.length() == out_pos` (fresh buffer
/// owned solely by this call); otherwise copies `out_pos` bytes into fresh `Bytes`.
fn finish_output_bytes(work : FixedArray[Byte], out_pos : Int32) -> Bytes {
  let bytes = work.unsafe_reinterpret_as_bytes()
  if out_pos == bytes.length() {
    bytes
  } else {
    bytes[:out_pos].to_owned()
  }
}

///|
/// Decodes a raw RFC 1951 DEFLATE bitstream from `data` under already-validated
/// limits (`max_output >= 0`, `-1 <= expected_size <= max_output`).
///
/// Bit buffer representation: `hold : UInt32` holds `bits` valid unconsumed bits
/// in its low `bits` positions with zeros above bit `bits` (`bits` is always in
/// `0..31`, refills run only while `bits < 24` or smaller so `bits + 8 <= 31` and
/// `UInt32` shifts never reach 32); `ip` is the view-relative index of the next
/// byte to load from `inb` (`ib` is `data.start_offset()` backing byte offset).
/// Whole unread bytes can be pushed back by `ip -= bits >> 3` after dropping
/// `bits & 7` alignment bits because `hold` is an LSB-first FIFO of pulled bytes.
/// All byte pulls check `ip < n` before reading `inb.unsafe_get(ib + ip)`, so no
/// byte at or outside `data` is ever read. After `BFINAL=1` completes, decoding
/// stops immediately and trailing bits/bytes are ignored (RFC 1951 padding).
fn decode_stream(
  data : BytesView,
  max_output : Int32,
  expected_size : Int32,
  simd : Bool,
) -> Bytes raise InflateError {
  if max_output < 0 {
    raise OutputOverflow(limit=max_output)
  }
  if expected_size < -1 {
    raise OutputOverflow(limit=expected_size)
  }
  if expected_size > max_output {
    raise OutputOverflow(limit=max_output)
  }

  let n = data.length()
  let inb = data.data()
  let ib = data.start_offset()
  let init_cap = if expected_size >= 0 {
    expected_size
  } else {
    let est = if n > 32768 { 65536 } else { n * 2 }
    est.max(64).min(max_output)
  }
  let mut work = FixedArray::make(init_cap, b'\x00')
  let mut out_pos = 0
  let mut ip = 0
  let mut hold = 0U
  let mut bits = 0
  let mut ws : HuffWorkspace? = None
  let mut ltab = fixed_ltable.data
  let mut lroot = fixed_ltable.root_bits
  let mut dtab = fixed_dtable.data
  let mut droot = fixed_dtable.root_bits

  for ;; {
    let block_off = ip - ((bits + 7) >> 3)
    while bits < 3 && ip < n {
      hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
      ip = ip + 1
      bits = bits + 8
    }
    if bits < 3 {
      raise Truncated(offset=n)
    }
    let bfinal = (hold & 1U).reinterpret_as_int()
    let btype = ((hold >> 1) & 3U).reinterpret_as_int()
    hold = hold >> 3
    bits = bits - 3

    if btype == 0 {
      // Stored block (inflate.c STORED/COPY): align to byte boundary and push
      // back whole bytes already pulled into `hold`.
      let frac = bits & 7
      if frac != 0 {
        hold = hold >> frac
        bits = bits - frac
      }
      let whole = bits >> 3
      ip = ip - whole
      hold = 0U
      bits = 0
      if n - ip < 4 {
        raise Truncated(offset=n)
      }
      let s_len = inb.unsafe_get(ib + ip).to_int() |
        (inb.unsafe_get(ib + ip + 1).to_int() << 8)
      let s_nlen = inb.unsafe_get(ib + ip + 2).to_int() |
        (inb.unsafe_get(ib + ip + 3).to_int() << 8)
      if (s_len ^ s_nlen) != 0xFFFF {
        raise InvalidBlockType(offset=ip)
      }
      work = ensure_out_capacity(work, out_pos, s_len, max_output)
      if n - ip - 4 < s_len {
        raise Truncated(offset=n)
      }
      if s_len > 0 {
        // Bounds proven: out_pos + s_len <= work.length() and ip + 4 + s_len <= n.
        work.blit_from_bytes(out_pos, inb, ib + ip + 4, s_len)
      }
      out_pos = out_pos + s_len
      ip = ip + 4 + s_len
    } else {
      if btype == 3 {
        raise InvalidBlockType(offset=block_off)
      }
      if btype == 1 {
        ltab = fixed_ltable.data
        lroot = fixed_ltable.root_bits
        dtab = fixed_dtable.data
        droot = fixed_dtable.root_bits
      } else {
        // Dynamic Huffman header (inflate.c TABLE/LENLENS/CODELENS).
        while bits < 14 && ip < n {
          hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
          ip = ip + 1
          bits = bits + 8
        }
        if bits < 14 {
          raise Truncated(offset=n)
        }
        let nlen = (hold & 31U).reinterpret_as_int() + 257
        let ndist = ((hold >> 5) & 31U).reinterpret_as_int() + 1
        let ncode = ((hold >> 10) & 15U).reinterpret_as_int() + 4
        hold = hold >> 14
        bits = bits - 14
        // Matches C zlib `nlen > 286 || ndist > 30` check (`inflate.c` line 907).
        if nlen > 286 || ndist > 30 {
          raise InvalidHuffman(offset=block_off)
        }
        let w = match ws {
          Some(existing) => existing
          None => {
            let created = new_huff_workspace()
            ws = Some(created)
            created
          }
        }
        for i in 0..<19 {
          w.lens.unsafe_set(i, 0)
        }
        for i in 0..<ncode {
          while bits < 3 && ip < n {
            hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
            ip = ip + 1
            bits = bits + 8
          }
          if bits < 3 {
            raise Truncated(offset=n)
          }
          // ncode <= 19 so i < 19 = cl_order.length(); cl_order values in 0..18.
          w.lens.unsafe_set(
            cl_order.unsafe_get(i),
            (hold & 7U).reinterpret_as_int(),
          )
          hold = hold >> 3
          bits = bits - 3
        }
        let clroot = build_huffman_table(
          KIND_CODES,
          w.lens,
          0,
          19,
          7,
          w.lbuf,
          w,
          block_off,
        )
        // CODES lengths are 3-bit values 0..7 so max_len <= 7, root == max_len in
        // 1..7 (or 1 for all-zero dummy table); lmask <= 127 < w.lbuf.length() (852).
        let clmask = (1U << clroot) - 1U
        let total_lens = nlen + ndist // <= 316 < w.lens.length() (320)
        let mut have = 0
        while have < total_lens {
          while bits < clroot && ip < n {
            hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
            ip = ip + 1
            bits = bits + 8
          }
          let mut centry = w.lbuf.unsafe_get(
            (hold & clmask).reinterpret_as_int(),
          )
          let mut cebits = (centry & 15U).reinterpret_as_int()
          while cebits > bits && ip < n {
            hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
            ip = ip + 1
            bits = bits + 8
            centry = w.lbuf.unsafe_get((hold & clmask).reinterpret_as_int())
            cebits = (centry & 15U).reinterpret_as_int()
          }
          if cebits > bits {
            raise Truncated(offset=n)
          }
          hold = hold >> cebits
          bits = bits - cebits
          let cop = ((centry >> 4) & 255U).reinterpret_as_int()
          if cop != 0 {
            raise InvalidHuffman(offset=block_off)
          }
          let csym = (centry >> 16).reinterpret_as_int() // builder guarantees 0..18
          if csym < 16 {
            // have < total_lens <= 316 < 320
            w.lens.unsafe_set(have, csym)
            have = have + 1
          } else {
            let ebits_c = if csym == 16 {
              2
            } else if csym == 17 {
              3
            } else {
              7
            }
            while bits < ebits_c && ip < n {
              hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
              ip = ip + 1
              bits = bits + 8
            }
            if bits < ebits_c {
              raise Truncated(offset=n)
            }
            let rep_val = if csym == 16 {
              if have == 0 {
                raise InvalidHuffman(offset=block_off)
              }
              w.lens.unsafe_get(have - 1)
            } else {
              0
            }
            let rep_len = if csym == 16 {
              3 + (hold & 3U).reinterpret_as_int()
            } else if csym == 17 {
              3 + (hold & 7U).reinterpret_as_int()
            } else {
              11 + (hold & 127U).reinterpret_as_int()
            }
            hold = hold >> ebits_c
            bits = bits - ebits_c
            if rep_len > total_lens - have {
              raise InvalidHuffman(offset=block_off)
            }
            for k in 0..<rep_len {
              // have + k < total_lens <= 316 < 320
              w.lens.unsafe_set(have + k, rep_val)
            }
            have = have + rep_len
          }
        }
        // RFC 1951 / zlib requires end-of-block symbol 256 to have a code.
        // 256 < nlen <= total_lens so index 256 was filled and < 320.
        if w.lens.unsafe_get(256) == 0 {
          raise InvalidHuffman(offset=block_off)
        }
        lroot = build_huffman_table(
          KIND_LENS,
          w.lens,
          0,
          nlen,
          9,
          w.lbuf,
          w,
          block_off,
        )
        droot = build_huffman_table(
          KIND_DISTS,
          w.lens,
          nlen,
          ndist,
          6,
          w.dbuf,
          w,
          block_off,
        )
        ltab = w.lbuf
        dtab = w.dbuf
      }

      // Compressed literal/length and distance decode loop (inffast.c structure
      // with explicit bit-count guards valid even near end of input).
      // Root table lookup bounds: `lmask = (1 << lroot) - 1`. For fixed LENS
      // lroot = 9 (lmask = 511 < ltab.length() = 512); for dynamic LENS
      // lroot <= 9 (lmask <= 511 < ltab.length() = 852). For fixed DISTS
      // droot = 5 (dmask = 31 < dtab.length() = 32); for dynamic DISTS
      // droot <= 6 (dmask <= 63 < dtab.length() = 592). Hence every root index
      // `hold & lmask` / `hold & dmask` is strictly inside `ltab`/`dtab`, and
      // sub-table indices are explicitly bounds-checked before `unsafe_get`.
      // `hold` always contains `bits` valid low bits with zeros above bit `bits`,
      // so zero-padded root/sub-table lookups at `bits < root` still select the
      // correct replicated leaf whenever that leaf's `ebits <= bits`.
      let lmask = (1U << lroot) - 1U
      let dmask = (1U << droot) - 1U
      for ;; {
        while bits < 24 && ip < n {
          hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
          ip = ip + 1
          bits = bits + 8
        }
        let sym_off = ip - ((bits + 7) >> 3)
        let mut entry = ltab.unsafe_get((hold & lmask).reinterpret_as_int())
        let mut ebits = (entry & 15U).reinterpret_as_int()
        while ebits > bits && ip < n {
          hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
          ip = ip + 1
          bits = bits + 8
          entry = ltab.unsafe_get((hold & lmask).reinterpret_as_int())
          ebits = (entry & 15U).reinterpret_as_int()
        }
        if ebits > bits {
          raise Truncated(offset=n)
        }
        hold = hold >> ebits
        bits = bits - ebits
        let mut lop = ((entry >> 4) & 255U).reinterpret_as_int()
        // Link `op` is sub-table index bits in `1..14` (inftrees.h `0000tttt`),
        // disjoint from literal `0` and length base `16..21` (`op & 16` is set).
        while lop > 0 && lop < 16 {
          let sub_bits = lop
          let sub_mask = (1U << sub_bits) - 1U
          while bits < sub_bits && ip < n {
            hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
            ip = ip + 1
            bits = bits + 8
          }
          let sub_off = (entry >> 16).reinterpret_as_int()
          let sub_idx = sub_off + (hold & sub_mask).reinterpret_as_int()
          if sub_idx < 0 || sub_idx >= ltab.length() {
            raise InvalidHuffman(offset=sym_off)
          }
          entry = ltab.unsafe_get(sub_idx)
          ebits = (entry & 15U).reinterpret_as_int()
          while ebits > bits && ip < n {
            hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
            ip = ip + 1
            bits = bits + 8
            entry = ltab.unsafe_get(sub_idx)
            ebits = (entry & 15U).reinterpret_as_int()
          }
          if ebits > bits {
            raise Truncated(offset=n)
          }
          hold = hold >> ebits
          bits = bits - ebits
          lop = ((entry >> 4) & 255U).reinterpret_as_int()
        }

        if lop == 0 {
          // Literal byte (op == 0, val in 0..255).
          work = ensure_out_capacity(work, out_pos, 1, max_output)
          work.unsafe_set(out_pos, (entry >> 16).to_byte())
          out_pos = out_pos + 1
        } else if (lop & 16) != 0 {
          // Length base code (valid `lop` is 16..21 so extra is 0..5 and val is 3..258).
          let extra = lop & 15
          if extra != 0 {
            while bits < extra && ip < n {
              hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
              ip = ip + 1
              bits = bits + 8
            }
            if bits < extra {
              raise Truncated(offset=n)
            }
          }
          let length = (entry >> 16).reinterpret_as_int() +
            (hold & ((1U << extra) - 1U)).reinterpret_as_int()
          hold = hold >> extra
          bits = bits - extra

          // Distance code (inffast.c dodist).
          while bits < 24 && ip < n {
            hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
            ip = ip + 1
            bits = bits + 8
          }
          let dist_off = ip - ((bits + 7) >> 3)
          let mut dentry = dtab.unsafe_get((hold & dmask).reinterpret_as_int())
          let mut debits = (dentry & 15U).reinterpret_as_int()
          while debits > bits && ip < n {
            hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
            ip = ip + 1
            bits = bits + 8
            dentry = dtab.unsafe_get((hold & dmask).reinterpret_as_int())
            debits = (dentry & 15U).reinterpret_as_int()
          }
          if debits > bits {
            raise Truncated(offset=n)
          }
          hold = hold >> debits
          bits = bits - debits
          let mut dop = ((dentry >> 4) & 255U).reinterpret_as_int()
          // Link `op` is `1..14`, disjoint from distance base `16..29` and `64`.
          while dop > 0 && dop < 16 {
            let sub_bits = dop
            let sub_mask = (1U << sub_bits) - 1U
            while bits < sub_bits && ip < n {
              hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
              ip = ip + 1
              bits = bits + 8
            }
            let sub_off = (dentry >> 16).reinterpret_as_int()
            let sub_idx = sub_off + (hold & sub_mask).reinterpret_as_int()
            if sub_idx < 0 || sub_idx >= dtab.length() {
              raise InvalidDistance(offset=dist_off)
            }
            dentry = dtab.unsafe_get(sub_idx)
            debits = (dentry & 15U).reinterpret_as_int()
            while debits > bits && ip < n {
              hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
              ip = ip + 1
              bits = bits + 8
              dentry = dtab.unsafe_get(sub_idx)
              debits = (dentry & 15U).reinterpret_as_int()
            }
            if debits > bits {
              raise Truncated(offset=n)
            }
            hold = hold >> debits
            bits = bits - debits
            dop = ((dentry >> 4) & 255U).reinterpret_as_int()
          }
          if (dop & 16) == 0 {
            // Reserved distance symbols 30/31 or invalid tree slot (`op == 64`).
            raise InvalidDistance(offset=dist_off)
          }
          let dextra = dop & 15 // valid distance base `dop` in 16..29 -> 0..13
          if dextra != 0 {
            while bits < dextra && ip < n {
              hold = hold | (inb.unsafe_get(ib + ip).to_uint() << bits)
              ip = ip + 1
              bits = bits + 8
            }
            if bits < dextra {
              raise Truncated(offset=n)
            }
          }
          let distance = (dentry >> 16).reinterpret_as_int() +
            (hold & ((1U << dextra) - 1U)).reinterpret_as_int()
          hold = hold >> dextra
          bits = bits - dextra
          if distance <= 0 || distance > out_pos {
            raise InvalidDistance(offset=dist_off)
          }
          // `length` is 3..258 and `1 <= distance <= out_pos` here.
          work = ensure_out_capacity(work, out_pos, length, max_output)
          copy_match_dispatch(work, out_pos, distance, length, simd)
          out_pos = out_pos + length
        } else if (lop & 32) != 0 {
          // End-of-block symbol 256 (`op == 96`).
          break
        } else {
          // `lop` is 64 (invalid tree slot), 203 (symbol 286), or 77 (symbol 287).
          if lop == 203 || lop == 77 {
            raise InvalidDistance(offset=sym_off)
          }
          raise InvalidHuffman(offset=sym_off)
        }
      }
    }

    if bfinal == 1 {
      break
    }
  }

  if expected_size >= 0 && out_pos != expected_size {
    raise LengthMismatch(expected=expected_size, actual=out_pos)
  }
  finish_output_bytes(work, out_pos)
}
