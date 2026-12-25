///|
/// Computes the hash bucket index in `0..< (table_mask + 1)` for the 4-byte
/// little-endian word `bytes`. Matches upstream `TableEntry` for a `uint16_t`
/// table: byte offset `(hash16 & (2 * (table_size - 1)))` divided by 2 simplifies
/// to `((bytes * 0x1e35a7bd) >> 17) & (table_size - 1)`. Caller guarantees
/// `table_mask = table_size - 1` with `table_size` a power of two in `256..=32768`,
/// which proves the result lies in `0..table_size`.
#inline
fn hash_index(bytes : UInt32, table_mask : Int32) -> Int32 {
  (((bytes * HASH_MAGIC) >> 17) & table_mask.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Returns upstream `CalculateTableSize(fragment_size)` for `fragment_size >= 1`:
/// smallest power-of-two entry count `>= fragment_size` clamped to
/// `256..=32768` (`2 << Log2Floor(fragment_size - 1)` in the open interval).
fn calculate_table_size(fragment_size : Int32) -> Int32 {
  if fragment_size >= MAX_HASH_TABLE_SIZE {
    return MAX_HASH_TABLE_SIZE
  }
  if fragment_size <= MIN_HASH_TABLE_SIZE {
    return MIN_HASH_TABLE_SIZE
  }
  let mut size = MIN_HASH_TABLE_SIZE
  while size < fragment_size {
    size = size << 1
  }
  size
}

///|
/// Emits a non-empty Snappy literal (`len = to - from >= 1`) at byte position `op`
/// of `out` and returns the new write position. Writes only exact tag, length
/// extension, and literal bytes (no speculative overwrites past the literal).
/// Caller guarantees `0 <= from < to <= input.length()` and sufficient `out` space.
fn emit_literal(
  out : FixedArray[Byte],
  op : Int32,
  src : BytesView,
  from : Int32,
  to : Int32,
  simd : Bool,
) -> Int32 {
  let len = to - from
  let n = len - 1
  let mut p = op
  if n < 60 {
    out.unsafe_set(p, (n << 2).to_byte())
    p += 1
  } else {
    let mut v = n.reinterpret_as_uint()
    let mut count = 0
    while v > 0U {
      count += 1
      v = v >> 8
    }
    out.unsafe_set(p, ((59 + count) << 2).to_byte())
    p += 1
    let nu = n.reinterpret_as_uint()
    for i in 0..<count {
      out.unsafe_set(p, ((nu >> (8 * i)) & 0xFFU).to_byte())
      p += 1
    }
  }
  copy_literals_dispatch(src, from, out, p, len, simd)
  p + len
}

///|
/// Emits one Snappy copy element of `len` in `4..=64` and `offset` in `1..=65535`
/// at byte position `p` of `out`, returning the new write position. Uses copy-1
/// (`01`, 2 bytes) when `len < 12` and `offset < 2048`, otherwise copy-2 (`10`,
/// 3 bytes), matching upstream `EmitCopyAtMost64` tag choices.
#inline
fn emit_copy_at_most_64(
  out : FixedArray[Byte],
  p : Int32,
  offset : Int32,
  len : Int32,
) -> Int32 {
  if len < 12 && offset < 2048 {
    out.unsafe_set(p, (1 | ((len - 4) << 2) | (offset >> 8 << 5)).to_byte())
    out.unsafe_set(p + 1, (offset & 0xFF).to_byte())
    p + 2
  } else {
    out.unsafe_set(p, (2 | ((len - 1) << 2)).to_byte())
    out.unsafe_set(p + 1, (offset & 0xFF).to_byte())
    out.unsafe_set(p + 2, ((offset >> 8) & 0xFF).to_byte())
    p + 3
  }
}

///|
/// Emits a copy of `len >= 4` and `offset` in `1..=65535` as upstream `EmitCopy`:
/// 64-byte chunks while `len >= 68` (keeping at least 4 bytes reserved for the
/// final copy), then 60 bytes when `len > 64`, then the `4..=64` remainder.
fn emit_copy(
  out : FixedArray[Byte],
  p : Int32,
  offset : Int32,
  len : Int32,
) -> Int32 {
  let mut pos = p
  let mut left = len
  while left >= 68 {
    pos = emit_copy_at_most_64(out, pos, offset, 64)
    left -= 64
  }
  if left > 64 {
    pos = emit_copy_at_most_64(out, pos, offset, 60)
    left -= 60
  }
  emit_copy_at_most_64(out, pos, offset, left)
}

///|
/// Compresses one fragment `input[start:end]` of at most `BLOCK_SIZE` (65536)
/// bytes into `out` starting at `op` and returns the new write position.
/// Adapted from upstream `CompressFragment` (`snappy.cc`): per-fragment hash table
/// cleared to 0 (`table_size` entries sized by `calculate_table_size`), 4-byte
/// Knuth hash probes with `skip >> 5` skip progression starting from `skip = 32`,
/// `INPUT_MARGIN = 15` end margin, immediate match chaining at `ip - 1` and `ip`
/// after each match, and literal remainder emission. Matches never cross the
/// fragment start and have offsets in `1..=65535`. Only `count_match_dispatch`
/// and `copy_literals_dispatch` depend on `simd`, so `simd=true` and `simd=false`
/// produce byte-identical output. Caller guarantees `table.length() >=
/// calculate_table_size(end - start)` and `out` has `compress_bound` capacity.
fn compress_fragment(
  input : BytesView,
  start : Int32,
  end : Int32,
  out : FixedArray[Byte],
  op : Int32,
  table : FixedArray[Int32],
  simd : Bool,
) -> Int32 {
  let size = end - start
  let mut p = op
  let mut next_emit = start
  if size >= INPUT_MARGIN {
    let table_size = calculate_table_size(size)
    let table_mask = table_size - 1
    for i in 0..<table_size {
      table.unsafe_set(i, 0)
    }
    let ip_limit = end - INPUT_MARGIN
    let mut ip = start + 1
    let mut next_hash = hash_index(input.unsafe_read_uint32_le(ip), table_mask)
    let mut done = false
    while !done {
      // Step 1: probe for a 4-byte match; skip steps grow by skip >> 5 after
      // 32 unmatched positions. `h` is in `0..<table_size <= table.length()`
      // by `hash_index` and `table_mask`; `ip` and `next_ip` stay `<= ip_limit`
      // before any 4-byte load, and every stored position is `< ip - start`.
      let mut skip = 32
      let mut next_ip = ip
      let mut candidate = start
      for ;; {
        ip = next_ip
        let h = next_hash
        let step = skip >> 5
        skip += step
        next_ip = ip + step
        if next_ip > ip_limit {
          done = true
          break
        }
        next_hash = hash_index(input.unsafe_read_uint32_le(next_ip), table_mask)
        // Invariant: `0 <= h <= table_mask < table_size <= table.length()`.
        candidate = start + table.unsafe_get(h)
        table.unsafe_set(h, ip - start)
        if input.unsafe_read_uint32_le(ip) ==
          input.unsafe_read_uint32_le(candidate) {
          break
        }
      }
      if done {
        break
      }

      // Step 2: emit unmatched bytes `[next_emit, ip)` (always `next_emit < ip`).
      p = emit_literal(out, p, input, next_emit, ip, simd)

      // Step 3: emit chained matches starting at `ip`, testing `ip - 1` and `ip`
      // hashes after each match until no immediate 4-byte match is found.
      for ;; {
        let base = ip
        // `count_match_dispatch(src, a, b, limit)` expects forward cursor `a`
        // and backreference cursor `b` with `0 <= b < a` and `limit - a` bound.
        // Here `candidate < ip` so `candidate + 4 < ip + 4`, and `ip + 4 <= end`.
        let matched = 4 +
          count_match_dispatch(input, ip + 4, candidate + 4, end, simd)
        ip += matched
        p = emit_copy(out, p, base - candidate, matched)
        next_emit = ip
        if ip >= ip_limit {
          done = true
          break
        }
        let h_prev = hash_index(input.unsafe_read_uint32_le(ip - 1), table_mask)
        table.unsafe_set(h_prev, ip - start - 1)
        let h_cur = hash_index(input.unsafe_read_uint32_le(ip), table_mask)
        // Both `h_prev` and `h_cur` satisfy `0 <= h < table_size <= table.length()`.
        candidate = start + table.unsafe_get(h_cur)
        table.unsafe_set(h_cur, ip - start)
        if input.unsafe_read_uint32_le(ip) !=
          input.unsafe_read_uint32_le(candidate) {
          break
        }
      }
      if done {
        break
      }
      ip += 1
      next_hash = hash_index(input.unsafe_read_uint32_le(ip), table_mask)
    }
  }
  if next_emit < end {
    p = emit_literal(out, p, input, next_emit, end, simd)
  }
  p
}

///|
/// Compresses `input` into a complete raw Snappy stream (`varint32` length
/// preamble followed by 64 KiB fragment elements) using upstream `kBlockSize`
/// fragmentation and `CompressFragment` probing. Caller guarantees
/// `input.length() <= MAX_INPUT_SIZE`. Returns exact-length freshly allocated
/// `Bytes` that never aliases `input`; output is byte-identical for `simd=true`
/// and `simd=false` on every backend.
fn compress_internal(input : BytesView, simd : Bool) -> Bytes {
  let n = input.length()
  let out : FixedArray[Byte] = FixedArray::make(compress_bound(n), b'\x00')
  // Encode uncompressed length as base-128 little-endian varint32 (1..5 bytes).
  let mut v = n.reinterpret_as_uint()
  let mut p = 0
  while v >= 0x80U {
    out.unsafe_set(p, ((v & 0x7FU) | 0x80U).to_byte())
    p += 1
    v = v >> 7
  }
  out.unsafe_set(p, v.to_byte())
  p += 1

  // One hash table allocation shared across fragments. `calculate_table_size`
  // is monotone in fragment size, so every fragment's `table_size` is `<=`
  // `max_table_size` and all masked bucket indices fit `table`.
  let first_fragment = if n < BLOCK_SIZE { n } else { BLOCK_SIZE }
  let max_table_size = calculate_table_size(first_fragment.max(1))
  let table : FixedArray[Int32] = FixedArray::make(max_table_size, 0)
  let mut start = 0
  while start < n {
    let end = if n - start > BLOCK_SIZE { start + BLOCK_SIZE } else { n }
    p = compress_fragment(input, start, end, out, p, table, simd)
    start = end
  }
  finish_bytes(out, p)
}
