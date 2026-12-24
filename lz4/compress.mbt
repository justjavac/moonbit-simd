///|
/// Computes the `hash4` table bucket for four bytes at view-relative position
/// `pos` using upstream's Knuth multiplicative constant `2654435761U` and right
/// shift `shift` (`32 - hash_log`). Caller guarantees `0 <= pos` and
/// `pos + 4 <= input.length()` and `hash_log = 32 - shift` in `1..=16`, which
/// proves the result is in `0..<(1 << hash_log)` (always a valid table index).
#inline
fn hash4_at(input : BytesView, pos : Int32, shift : Int32) -> Int32 {
  ((input.unsafe_read_uint32_le(pos) * 2654435761U) >> shift).reinterpret_as_int()
}

///|
/// Chooses `hash_log` (`1 << hash_log` hash table entries) for an input of
/// `input_size` bytes. Small inputs below `SMALL_TABLE_LIMIT` scale the table
/// from 256 entries up to 8192 (`hash_log` in `8..=13`); larger inputs use
/// `HASH_LOG_LARGE` (4096 entries, matching upstream `byU32`). Depends only on
/// `input_size`, never on `simd`, so probe sequences are backend- and
/// `simd`-independent.
fn hash_table_log(input_size : Int32) -> Int32 {
  if input_size >= SMALL_TABLE_LIMIT {
    return HASH_LOG_LARGE
  }
  let mut h = 8
  while h < 13 && 1 << h < input_size * 2 {
    h += 1
  }
  h
}

///|
/// Encodes the final literals-only sequence (`anchor..<n` of `input`) at byte
/// position `op` of `out` and returns the new write position. Caller guarantees
/// `0 <= anchor <= n`, `out.length() >= compress_bound(n)`, and `op` is a valid
/// sequence start position within that bound. Emits a single `0x00` token byte
/// when `last_run == 0`.
fn encode_last_literals(
  input : BytesView,
  anchor : Int32,
  n : Int32,
  out : FixedArray[Byte],
  op : Int32,
  simd : Bool,
) -> Int32 {
  let last_run = n - anchor
  let mut p = op
  if last_run >= 15 {
    out[p] = b'\xF0'
    p += 1
    let mut rest = last_run - 15
    while rest >= 255 {
      out[p] = b'\xFF'
      p += 1
      rest -= 255
    }
    out[p] = rest.to_byte()
    p += 1
  } else {
    out[p] = (last_run << 4).to_byte()
    p += 1
  }
  copy_literals_dispatch(input, anchor, out, p, last_run, simd)
  p + last_run
}

///|
/// Compresses `input` into one raw LZ4 block obeying all upstream end-of-block
/// rules (`LASTLITERALS = 5`, `MFLIMIT = 12`, final literals-only sequence,
/// first match preceded by at least one literal). Adapted from
/// `LZ4_compress_generic_validated` in `lib/lz4.c` with a single `hash4`
/// multiplier so probe sequences are identical across `simd` settings and all
/// four backends. Caller guarantees `0 <= input.length() <= MAX_INPUT_SIZE`.
fn compress_block_internal(
  input : BytesView,
  acceleration : Int32,
  simd : Bool,
) -> Bytes {
  let n = input.length()
  let out_cap = compress_bound(n)
  let out : FixedArray[Byte] = FixedArray::make(out_cap, b'\x00')
  if n < MIN_INPUT_FOR_MATCH {
    let end_op = encode_last_literals(input, 0, n, out, 0, simd)
    return finish_bytes(out, end_op)
  }
  let accel = acceleration.max(1).min(ACCELERATION_MAX)
  let small_mode = n < SMALL_TABLE_LIMIT
  let hash_log = hash_table_log(n)
  let hash_shift = 32 - hash_log
  // Table size is exactly `1 << hash_log`, and `hash4_at` shifts a UInt32 right
  // by `32 - hash_log`, so every bucket index is provably in `0..<table.length()`.
  let table : FixedArray[Int32] = FixedArray::make(1 << hash_log, 0)
  let mflimit_plus_one = n - MF_LIMIT + 1
  let match_limit = n - LAST_LITERALS
  let mut anchor = 0
  let mut op = 0
  let mut ip = 1
  table[hash4_at(input, 0, hash_shift)] = 0
  let mut forward_h = hash4_at(input, 1, hash_shift)
  let mut finished = false

  for ;; {
    // Probe for a match with upstream's skip-search step progression. Every
    // position hashed or loaded below is `< mflimit_plus_one` (`<= n - 12`),
    // so 4-byte little-endian reads never cross `n - 8` inside the view.
    let mut match_pos = -1
    let mut forward_ip = ip
    let mut step = 1
    let mut search = accel << SKIP_TRIGGER
    for ;; {
      let h = forward_h
      let current = forward_ip
      let candidate = table[h]
      ip = forward_ip
      forward_ip += step
      step = search >> SKIP_TRIGGER
      search += 1
      if forward_ip > mflimit_plus_one {
        break
      }
      forward_h = hash4_at(input, forward_ip, hash_shift)
      table[h] = current
      // `candidate` is 0 or an earlier stored position, so `candidate < current`
      // (`offset >= 1`) always holds. In `small_mode`, `current <= 65534` and
      // `candidate >= 0` keep `offset <= 65535` without an explicit distance test.
      if (small_mode || current - candidate <= MAX_DISTANCE) &&
        input.unsafe_read_uint32_le(candidate) ==
        input.unsafe_read_uint32_le(ip) {
        match_pos = candidate
        break
      }
    }
    if match_pos < 0 {
      break
    }

    // Backward catch-up into the current literal run (`anchor` lower bound,
    // `0` dictionary lower bound). `ip - match_pos` stays invariant, so `offset`
    // is unchanged and `ip >= 1` still holds for the first match.
    while ip > anchor &&
          match_pos > 0 &&
          input.unsafe_get(ip - 1) == input.unsafe_get(match_pos - 1) {
      ip -= 1
      match_pos -= 1
    }

    // Encode literals for the found sequence; reserve the token byte first and
    // OR its low match-length nibble once the match length is known.
    let lit_len = ip - anchor
    let mut token_pos = op
    op += 1
    if lit_len >= 15 {
      out[token_pos] = b'\xF0'
      let mut rest = lit_len - 15
      while rest >= 255 {
        out[op] = b'\xFF'
        op += 1
        rest -= 255
      }
      out[op] = rest.to_byte()
      op += 1
    } else {
      out[token_pos] = (lit_len << 4).to_byte()
    }
    copy_literals_dispatch(input, anchor, out, op, lit_len, simd)
    op += lit_len

    // Emit this match and any immediately adjacent zero-literal matches.
    let mut next_ip = ip
    let mut next_match = match_pos
    for ;; {
      let offset = next_ip - next_match
      out[op] = (offset & 0xFF).to_byte()
      out[op + 1] = (offset >> 8).to_byte()
      op += 2
      let code = count_match_dispatch(
        input,
        next_ip + MIN_MATCH,
        next_match + MIN_MATCH,
        match_limit,
        simd,
      )
      next_ip += code + MIN_MATCH
      if code >= 15 {
        out[token_pos] = (out[token_pos].to_int() | 15).to_byte()
        let mut rest = code - 15
        while rest >= 255 {
          out[op] = b'\xFF'
          op += 1
          rest -= 255
        }
        out[op] = rest.to_byte()
        op += 1
      } else {
        out[token_pos] = (out[token_pos].to_int() | code).to_byte()
      }
      anchor = next_ip
      if next_ip >= mflimit_plus_one {
        finished = true
        break
      }

      // Register `next_ip - 2` and immediately test `next_ip` for a match.
      let h_prev = hash4_at(input, next_ip - 2, hash_shift)
      table[h_prev] = next_ip - 2
      let h_next = hash4_at(input, next_ip, hash_shift)
      let cand = table[h_next]
      table[h_next] = next_ip
      if (small_mode || next_ip - cand <= MAX_DISTANCE) &&
        input.unsafe_read_uint32_le(cand) ==
        input.unsafe_read_uint32_le(next_ip) {
        token_pos = op
        out[token_pos] = b'\x00'
        op += 1
        next_match = cand
      } else {
        ip = next_ip + 1
        forward_h = hash4_at(input, ip, hash_shift)
        break
      }
    }
    if finished {
      break
    }
  }

  let end_op = encode_last_literals(input, anchor, n, out, op, simd)
  finish_bytes(out, end_op)
}
