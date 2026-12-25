// Canonical Huffman decoding table construction ported from zlib 1.3.1
// `inftrees.c` (`inflate_table`). Entries are packed into one `UInt32`:
// `(val << 16) | (op << 4) | bits` where `bits` is `1..15` (number of bits to
// drop from the LSB-first bit buffer for this entry), `op` is zlib's `code.op`
// (`0` literal/CODES leaf, `1..14` sub-table link index bits, `16+extra` length
// or distance base with `extra` extra bits, `96` end-of-block, `64` invalid
// code, `203`/`77` reserved length symbols `286`/`287`), and `val` is the
// literal byte, CODES symbol, base length/distance, or sub-table offset from
// the start of `table`.

///|
/// Scratch arrays reused by `build_huffman_table` plus the dynamic-block table
/// and code-length buffers. One workspace is created lazily per `inflate` call
/// (never shared across calls or threads) and reused across all dynamic blocks.
priv struct HuffWorkspace {
  lbuf : FixedArray[UInt32]
  dbuf : FixedArray[UInt32]
  lens : FixedArray[Int32]
  work_arr : FixedArray[Int32]
  count : FixedArray[Int32]
  offs : FixedArray[Int32]
}

///|
/// Allocates a fresh dynamic-block Huffman workspace (`lbuf` has `ENOUGH_LENS`
/// entries and is reused for the transient code-length table before literal/length
/// codes, `dbuf` has `ENOUGH_DISTS` entries, `lens` holds up to `286 + 30 = 316`
/// lengths plus 19 code-length code lengths).
fn new_huff_workspace() -> HuffWorkspace {
  {
    lbuf: FixedArray::make(ENOUGH_LENS, 0U),
    dbuf: FixedArray::make(ENOUGH_DISTS, 0U),
    lens: FixedArray::make(320, 0),
    work_arr: FixedArray::make(288, 0),
    count: FixedArray::make(MAXBITS_END, 0),
    offs: FixedArray::make(MAXBITS_END, 0),
  }
}

///|
/// A built Huffman decoding table and its root-table index bit count.
priv struct HuffTable {
  data : FixedArray[UInt32]
  root_bits : Int32
}

///|
/// Packs one `inftrees.c` `(op, bits, val)` triple into a `UInt32` word.
/// Caller guarantees `bits` in `0..15`, `op` in `0..255`, `val` in `0..65535`.
#inline
fn pack_huff_entry(op : Int32, bits : Int32, val : Int32) -> UInt32 {
  (val.reinterpret_as_uint() << 16) |
  (op.reinterpret_as_uint() << 4) |
  bits.reinterpret_as_uint()
}

///|
/// Builds a canonical two-level Huffman decoding table from `lens[lens_off .. lens_off + codes)`
/// into `table[0 .. used)` (port of `inflate_table` in zlib 1.3.1 `inftrees.c`).
///
/// `kind` is `KIND_CODES`, `KIND_LENS`, or `KIND_DISTS`. Returns the actual root
/// table index bits (clamped between shortest and longest code lengths, at most
/// `root_req`). Over-subscribed codes always raise `InvalidHuffman`; incomplete
/// codes raise unless `kind != KIND_CODES` and `max_len == 1` (single symbol of
/// length 1), while an all-zero code (`max_len == 0`) builds a 2-entry table of
/// invalid markers (`op = 64, bits = 1`) and returns root bits `1`, matching zlib
/// (`lens[256]` missing-EOB check in `decode.mbt` rejects all-zero literal trees).
///
/// Every array read and write index is bounds-checked or guarded before
/// `unsafe_get`/`unsafe_set`, raising `InvalidHuffman(offset=err_offset)` rather
/// than panicking on any input.
fn build_huffman_table(
  kind : Int32,
  lens : FixedArray[Int32],
  lens_off : Int32,
  codes : Int32,
  root_req : Int32,
  table : FixedArray[UInt32],
  ws : HuffWorkspace,
  err_offset : Int32,
) -> Int32 raise InflateError {
  let count = ws.count
  let offs = ws.offs
  let work_arr = ws.work_arr
  if codes <= 0 ||
    codes > work_arr.length() ||
    lens_off < 0 ||
    lens_off > lens.length() - codes ||
    table.length() < 2 {
    raise InvalidHuffman(offset=err_offset)
  }
  for i in 0..<MAXBITS_END {
    count.unsafe_set(i, 0)
  }
  for sym in 0..<codes {
    let l = lens.unsafe_get(lens_off + sym)
    if l < 0 || l > MAXBITS {
      raise InvalidHuffman(offset=err_offset)
    }
    count.unsafe_set(l, count.unsafe_get(l) + 1)
  }
  let mut max_len = MAXBITS
  while max_len >= 1 && count.unsafe_get(max_len) == 0 {
    max_len = max_len - 1
  }
  let mut root = root_req
  if root > max_len {
    root = max_len
  }
  if max_len == 0 {
    let dummy = pack_huff_entry(64, 1, 0)
    table.unsafe_set(0, dummy)
    table.unsafe_set(1, dummy)
    return 1
  }
  let mut min_len = 1
  while min_len < max_len && count.unsafe_get(min_len) == 0 {
    min_len = min_len + 1
  }
  if root < min_len {
    root = min_len
  }
  let mut left = 1
  for length in 1..<MAXBITS_END {
    left = (left << 1) - count.unsafe_get(length)
    if left < 0 {
      raise InvalidHuffman(offset=err_offset)
    }
  }
  if left > 0 && (kind == KIND_CODES || max_len != 1) {
    raise InvalidHuffman(offset=err_offset)
  }
  offs.unsafe_set(1, 0)
  for length in 1..<MAXBITS {
    offs.unsafe_set(
      length + 1,
      offs.unsafe_get(length) + count.unsafe_get(length),
    )
  }
  for sym in 0..<codes {
    let l = lens.unsafe_get(lens_off + sym)
    if l != 0 {
      let pos = offs.unsafe_get(l)
      if pos < 0 || pos >= codes {
        raise InvalidHuffman(offset=err_offset)
      }
      work_arr.unsafe_set(pos, sym)
      offs.unsafe_set(l, pos + 1)
    }
  }

  let base : FixedArray[Int32] = if kind == KIND_LENS {
    lbase
  } else if kind == KIND_DISTS {
    dbase
  } else {
    lbase
  }
  let extra_op : FixedArray[Int32] = if kind == KIND_LENS {
    lext_op
  } else if kind == KIND_DISTS {
    dext_op
  } else {
    lext_op
  }
  let match_sym : Int32 = if kind == KIND_LENS {
    257
  } else if kind == KIND_DISTS {
    0
  } else {
    20
  }

  let mut huff = 0
  let mut sym = 0
  let mut length = min_len
  let mut next_off = 0
  let mut curr = root
  let mut drop = 0
  let mut low = -1
  let mut used = 1 << root
  let mask = used - 1
  let enough = if kind == KIND_DISTS { ENOUGH_DISTS } else { ENOUGH_LENS }
  if (kind == KIND_LENS || kind == KIND_DISTS) && used > enough {
    raise InvalidHuffman(offset=err_offset)
  }

  for ;; {
    if sym < 0 || sym >= codes {
      raise InvalidHuffman(offset=err_offset)
    }
    let ebits = length - drop
    if ebits < 1 || ebits > 15 {
      raise InvalidHuffman(offset=err_offset)
    }
    let w = work_arr.unsafe_get(sym)
    let here = if w + 1 < match_sym {
      pack_huff_entry(0, ebits, w)
    } else if w >= match_sym {
      let idx = w - match_sym
      if idx < 0 || idx >= base.length() || idx >= extra_op.length() {
        raise InvalidHuffman(offset=err_offset)
      }
      pack_huff_entry(extra_op.unsafe_get(idx), ebits, base.unsafe_get(idx))
    } else {
      pack_huff_entry(96, ebits, 0)
    }

    let incr_fill = 1 << (length - drop)
    let mut fill = 1 << curr
    let min_fill = fill
    if length - drop > curr || incr_fill <= 0 || curr > 14 || root > 15 {
      raise InvalidHuffman(offset=err_offset)
    }
    while true {
      fill = fill - incr_fill
      let idx = next_off + (huff >> drop) + fill
      if idx < 0 || idx >= table.length() {
        raise InvalidHuffman(offset=err_offset)
      }
      table.unsafe_set(idx, here)
      if fill == 0 {
        break
      }
    }

    let mut incr = 1 << (length - 1)
    while (huff & incr) != 0 {
      incr = incr >> 1
    }
    if incr != 0 {
      huff = (huff & (incr - 1)) + incr
    } else {
      huff = 0
    }

    sym = sym + 1
    let clen = count.unsafe_get(length) - 1
    count.unsafe_set(length, clen)
    if clen == 0 {
      if length == max_len {
        break
      }
      if sym < 0 || sym >= codes {
        raise InvalidHuffman(offset=err_offset)
      }
      let next_sym = work_arr.unsafe_get(sym)
      if next_sym < 0 || next_sym >= codes {
        raise InvalidHuffman(offset=err_offset)
      }
      length = lens.unsafe_get(lens_off + next_sym)
      if length < 1 || length > max_len {
        raise InvalidHuffman(offset=err_offset)
      }
    }

    if length > root && (huff & mask) != low {
      if drop == 0 {
        drop = root
      }
      next_off = next_off + min_fill
      curr = length - drop
      if curr < 1 || curr > 14 {
        raise InvalidHuffman(offset=err_offset)
      }
      let mut sub_left = 1 << curr
      while curr + drop < max_len {
        sub_left = sub_left - count.unsafe_get(curr + drop)
        if sub_left <= 0 {
          break
        }
        curr = curr + 1
        sub_left = sub_left << 1
      }
      if curr > 14 || next_off < 0 || next_off >= 65536 {
        raise InvalidHuffman(offset=err_offset)
      }
      used = used + (1 << curr)
      if (kind == KIND_LENS && used > ENOUGH_LENS) ||
        (kind == KIND_DISTS && used > ENOUGH_DISTS) {
        raise InvalidHuffman(offset=err_offset)
      }
      low = huff & mask
      if low < 0 || low >= table.length() {
        raise InvalidHuffman(offset=err_offset)
      }
      table.unsafe_set(low, pack_huff_entry(curr, root, next_off))
    }
  }

  if huff != 0 {
    let idx = next_off + huff
    let inv_bits = length - drop
    if idx < 0 || idx >= table.length() || inv_bits < 1 || inv_bits > 15 {
      raise InvalidHuffman(offset=err_offset)
    }
    table.unsafe_set(idx, pack_huff_entry(64, inv_bits, 0))
  }
  root
}

///|
/// Builds the RFC 1951 §3.2.6 fixed literal/length table via `inflate_table`
/// (`root_req = 9`, 288 symbols with lengths `0..143:8, 144..255:9, 256..279:7,
/// 280..287:8`). Produces 512 entries (`max_len = 9 = root`, no sub-tables).
fn build_fixed_lens_table() -> HuffTable {
  let lens = FixedArray::make(288, 0)
  for i in 0..<144 {
    lens.unsafe_set(i, 8)
  }
  for i in 144..<256 {
    lens.unsafe_set(i, 9)
  }
  for i in 256..<280 {
    lens.unsafe_set(i, 7)
  }
  for i in 280..<288 {
    lens.unsafe_set(i, 8)
  }
  let t = FixedArray::make(512, 0U)
  let ws = new_huff_workspace()
  let root = try! build_huffman_table(KIND_LENS, lens, 0, 288, 9, t, ws, 0)
  { data: t, root_bits: root, }
}

///|
/// Builds the RFC 1951 §3.2.6 fixed distance table via `inflate_table`
/// (`root_req = 5`, 32 symbols of length 5, matching zlib `fixedtables`
/// `distbits = 5`). Produces 32 entries (`max_len = 5 = root`, no sub-tables).
fn build_fixed_dists_table() -> HuffTable {
  let lens = FixedArray::make(32, 5)
  let t = FixedArray::make(32, 0U)
  let ws = new_huff_workspace()
  let root = try! build_huffman_table(KIND_DISTS, lens, 0, 32, 5, t, ws, 0)
  { data: t, root_bits: root, }
}

///|
/// Prebuilt fixed literal/length decoding table shared read-only by all calls
/// (built once at module initialization, never mutated afterwards).
let fixed_ltable : HuffTable = build_fixed_lens_table()

///|
/// Prebuilt fixed distance decoding table shared read-only by all calls
/// (built once at module initialization, never mutated afterwards).
let fixed_dtable : HuffTable = build_fixed_dists_table()
