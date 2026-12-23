///|
/// All 64 bit positions set, used as the outside-string mask seed and XOR mask.
const ALL_BITS : UInt64 = 0xFFFF_FFFF_FFFF_FFFFUL

///|
/// Odd bit positions (`1, 3, 5, ...`, least-significant bit index 0 unset).
/// Exact `ODD_BITS` constant from upstream `json_escape_scanner.h` line 74.
const ODD_BITS : UInt64 = 0xAAAA_AAAA_AAAA_AAAAUL

///|
/// Reinterprets a `UninitializedArray[Int32]` buffer as `FixedArray[Int32]` with
/// no copy (same-element-type identity, as in core `StringBuilder` internals).
/// Callers only read slots they have initialized.
#cfg(any(target="native", target="wasm"))
fn i32_uninit_as_fixed(buffer : UninitializedArray[Int32]) -> FixedArray[Int32] = "%identity"

///|
/// Byte view over a `UninitializedArray[UInt16]` buffer used ONLY as the
/// destination pointer of `@simd.v128_store` (`%v128.v128_store` lowers to a
/// direct 16-byte store intrinsic that never reads `.length()`). Offsets passed
/// to `v128_store` are byte offsets (`dst_u16_index * 2`). On little-endian
/// `native`/`wasm` targets two consecutive `i16x8` vector stores write exact
/// UTF-16LE code units into the `UInt16` array. Callers bound `dst + 16` within
/// the `UInt16` element capacity.
#cfg(any(target="native", target="wasm"))
fn u16_uninit_as_bytes(buffer : UninitializedArray[UInt16]) -> FixedArray[Byte] = "%identity"

///|
/// Cold buffer growth helper for structural index collection (`#inline(never)`
/// so growth loops stay out of the 64-byte block scan loop). Allocates a fresh
/// uninitialized `new_cap`-element buffer, copies `old[0..<count]` scalarly
/// (runs only when a buffer doubles), and returns it as `FixedArray[Int32]`.
#cfg(any(target="native", target="wasm"))
#inline(never)
fn grow_i32_fixed(
  old : FixedArray[Int32],
  count : Int32,
  new_cap : Int32,
) -> FixedArray[Int32] {
  let next : FixedArray[Int32] = i32_uninit_as_fixed(
    UninitializedArray::make(new_cap),
  )
  for i in 0..<count {
    next.unsafe_set(i, old.unsafe_get(i))
  }
  next
}

///|
/// Inclusive cumulative XOR over the low 64 bits of `mask`: bit `i` of the
/// result is the parity (XOR) of bits `0..i` of `mask`, inclusive.
///
/// Port of `prefix_xor` from upstream `include/simdjson/arm64/bitmask.h` (the
/// shift-XOR cascade form of `include/simdjson/westmere/bitmask.h`, which uses
/// carry-less multiply `_mm_clmulepi64_si128` instead). Upstream's reference
/// vector `prefix_xor(0b00100100) == 0b00011100` (`0x24 -> 0x1C`) holds here.
#cfg(any(target="native", target="wasm"))
#inline
fn prefix_xor64(mask : UInt64) -> UInt64 {
  let mut x = mask
  x = x ^ (x << 1)
  x = x ^ (x << 2)
  x = x ^ (x << 4)
  x = x ^ (x << 8)
  x = x ^ (x << 16)
  x = x ^ (x << 32)
  x
}

///|
/// Core bit-parallel odd-backslash-run transform of upstream
/// `json_escape_scanner::next_escape_and_terminal_code` in
/// `src/generic/stage1/json_escape_scanner.h` (lines 96-143).
///
/// Given `pot = backslash & ~next_is_escaped` (backslashes not themselves
/// escaped by a preceding block's trailing backslash), returns a mask that has
/// `1` at every backslash escape character and at every escape terminal code
/// (the byte immediately after an unescaped backslash), and `0` elsewhere.
#cfg(any(target="native", target="wasm"))
#inline
fn escape_terminal_code(pot : UInt64) -> UInt64 {
  let maybe_escaped = pot << 1
  ((maybe_escaped | ODD_BITS) - pot) ^ ODD_BITS
}

///|
/// Computes the 64-bit `escaped` mask (characters escaped by a backslash) for
/// one 64-byte block given its `backslash` bitmask and `next_is_escaped` carry
/// (`0` or `1`) from the previous block. Port of `json_escape_scanner::next`
/// in `src/generic/stage1/json_escape_scanner.h` (lines 50-71).
#cfg(any(target="native", target="wasm"))
#inline
fn escaped_bits_for_block(
  backslash : UInt64,
  next_is_escaped : UInt64,
) -> UInt64 {
  let pot = backslash & (next_is_escaped ^ ALL_BITS)
  escape_terminal_code(pot) ^ (backslash | next_is_escaped)
}

///|
/// Computes the next block's `next_is_escaped` carry (`0` or `1`, i.e. bit `0`
/// says whether byte 64 immediately following this block is escaped) for one
/// 64-byte block. Port of `escape >> 63` in `json_escape_scanner::next`.
#cfg(any(target="native", target="wasm"))
#inline
fn next_escape_carry(backslash : UInt64, next_is_escaped : UInt64) -> UInt64 {
  let pot = backslash & (next_is_escaped ^ ALL_BITS)
  (escape_terminal_code(pot) & backslash) >> 63
}

///|
/// Packs four 16-bit `i8x16_bitmask` results (each in `0..65535`, lane `k` in
/// bit `k`) into one 64-bit mask whose bit `16*b + k` describes byte `16*b + k`
/// of a 64-byte block. `ctz` on the combined mask yields block-relative byte
/// offsets directly.
#cfg(any(target="native", target="wasm"))
#inline
fn pack_masks4(m0 : Int32, m1 : Int32, m2 : Int32, m3 : Int32) -> UInt64 {
  m0.to_uint64() |
  (m1.to_uint64() << 16) |
  (m2.to_uint64() << 32) |
  (m3.to_uint64() << 48)
}

///|
/// Vector stage-1 structural scanner for linear-memory `native` and `wasm`
/// backends. Processes 64-byte blocks (four unaligned-safe 16-byte vector
/// loads) with upstream's `json_escape_scanner` odd-run carry, `json_string_scanner`
/// `prefix_xor` string parity, and `bit_indexer` `ctz` / clear-lowest-bit index
/// extraction, masked by exact backend `structural_mask16` operator masks.
///
/// Positions are written into an uninitialized `FixedArray[Int32]` staging
/// buffer via direct `unsafe_set` stores with a manual `count` (avoiding
/// per-element `Array::push` capacity/length method overhead), grown coldly by
/// `grow_i32_fixed` when `count + 64` would exceed capacity, and converted once
/// at the end via `FixedArray::make_and_blit` + `Array::from_fixed_array` into a
/// fresh `Array[Int32]` of exact length `count`. Tail bytes (`< 64`) are finished
/// with the explicit boolean automaton using the block escape carry and string
/// parity. Raises `UnclosedString(open_offset)` at the exact view-relative
/// offset of the unmatched opening quote.
#cfg(any(target="native", target="wasm"))
fn structural_positions_simd(data : BytesView) -> Array[Int32] raise ScanError {
  let n = data.length()
  let source = data.data()
  let base = data.start_offset()
  let quote_byte = @simd.i8x16_splat(b'"')
  let bs_byte = @simd.i8x16_splat(b'\\')
  let mut next_is_escaped = 0UL
  let mut prev_outside = ALL_BITS
  let mut open_offset = 0
  let mut cap = n / 4 + 64
  let mut fa = i32_uninit_as_fixed(UninitializedArray::make(cap))
  let mut count = 0
  let mut pos = 0
  while n - pos >= 64 {
    if count + 64 > cap {
      let new_cap = cap * 2 + 64
      fa = grow_i32_fixed(fa, count, new_cap)
      cap = new_cap
    }
    let p = base + pos
    let v0 = source.unsafe_extract_v128_aligned(p)
    let v1 = source.unsafe_extract_v128_aligned(p + 16)
    let v2 = source.unsafe_extract_v128_aligned(p + 32)
    let v3 = source.unsafe_extract_v128_aligned(p + 48)
    let bs = pack_masks4(
      @simd.i8x16_bitmask(@simd.i8x16_eq(v0, bs_byte)),
      @simd.i8x16_bitmask(@simd.i8x16_eq(v1, bs_byte)),
      @simd.i8x16_bitmask(@simd.i8x16_eq(v2, bs_byte)),
      @simd.i8x16_bitmask(@simd.i8x16_eq(v3, bs_byte)),
    )
    let qraw = pack_masks4(
      @simd.i8x16_bitmask(@simd.i8x16_eq(v0, quote_byte)),
      @simd.i8x16_bitmask(@simd.i8x16_eq(v1, quote_byte)),
      @simd.i8x16_bitmask(@simd.i8x16_eq(v2, quote_byte)),
      @simd.i8x16_bitmask(@simd.i8x16_eq(v3, quote_byte)),
    )
    let op_mask = pack_masks4(
      structural_mask16(v0),
      structural_mask16(v1),
      structural_mask16(v2),
      structural_mask16(v3),
    )
    let escaped = escaped_bits_for_block(bs, next_is_escaped)
    next_is_escaped = next_escape_carry(bs, next_is_escaped)
    let quote = qraw & (escaped ^ ALL_BITS)
    let outside = prefix_xor64(quote) ^ prev_outside
    prev_outside = (outside.reinterpret_as_int64() >> 63).reinterpret_as_uint64()
    if prev_outside == 0UL {
      let open_quotes = quote & (outside ^ ALL_BITS)
      if open_quotes != 0UL {
        open_offset = pos + (63 - open_quotes.clz())
      }
    }
    let mut bits = op_mask & outside
    while bits != 0UL {
      fa.unsafe_set(count, pos + bits.ctz())
      count += 1
      bits = bits & (bits - 1UL)
    }
    pos += 64
  }
  let mut in_string = prev_outside == 0UL
  let mut esc_next = next_is_escaped != 0UL
  while pos < n {
    let b = source.unsafe_get(base + pos)
    let is_escaped = esc_next
    if is_escaped {
      esc_next = false
    } else if b == b'\\' {
      esc_next = true
    }
    if b == b'"' && !is_escaped {
      if in_string {
        in_string = false
      } else {
        in_string = true
        open_offset = pos
      }
    } else if !in_string && is_structural_byte(b) {
      if count + 1 > cap {
        let new_cap = cap + 64
        fa = grow_i32_fixed(fa, count, new_cap)
        cap = new_cap
      }
      fa.unsafe_set(count, pos)
      count += 1
    }
    pos += 1
  }
  if in_string {
    raise ScanError::UnclosedString(open_offset)
  }
  let exact = FixedArray::make_and_blit(
    fa,
    allocate_len=count,
    init=0,
    len=count,
  )
  Array::from_fixed_array(exact)
}

///|
/// Vector whitespace skipper for `native` and `wasm` starting at clamped view
/// index `s` (`0 <= s <= data.length()`). Uses 16-byte vector loads and
/// `ws_mask16` bitmasks whenever `16` bytes remain (`n - i >= 16`), returning
/// `i + non_ws.ctz()` at the first block containing a non-whitespace byte.
/// Finishes `< 16` remaining bytes with the scalar loop. `ws_mask16` bit `k`
/// corresponds to byte lane `k`, so `.ctz()` is the exact byte offset.
#cfg(any(target="native", target="wasm"))
fn skip_whitespace_simd(data : BytesView, s : Int32) -> Int32 {
  let n = data.length()
  let source = data.data()
  let base = data.start_offset()
  let mut i = s
  while n - i >= 16 {
    let v = source.unsafe_extract_v128_aligned(base + i)
    let non_ws = ws_mask16(v) ^ 0xFFFF
    if non_ws != 0 {
      return i + non_ws.ctz()
    }
    i += 16
  }
  skip_whitespace_scalar(data, i)
}

///|
/// Vector `unescape` kernel for `native` and `wasm` writing directly into UTF-16
/// code units on `native`/`wasm` (non-JS `String` storage layout).
///
/// Allocates one `UninitializedArray[UInt16]` buffer of capacity `n -
/// content_start` code units (never exceeded: unescaped UTF-16 output always has
/// `<=` code units than consumed input bytes). Scans 16-byte chunks with
/// `special_mask16` (`"` , `\`, `< 0x20`) combined with `i8x16_bitmask(v)` (high
/// bit of each byte = `>= 0x80`): lanes clear in both masks are pure printable
/// ASCII non-special bytes. All-16 plain runs widen via `i16x8_extend_low/high_i8x16_u`
/// (`punpcklbw`/`punpckhbw` on SSE2, `extend` on Wasm) and store 16 `UInt16` code
/// units with two `@simd.v128_store` 16-byte stores at byte offsets `dst * 2` and
/// `dst * 2 + 16`. Partial plain prefixes (`k = bad.ctz()`, with `bad != 0` so
/// `k` is always in `0..15`) store the same 16 scratch units and advance `dst`
/// and `pos` by `k` only (bytes past `dst + k` are inside capacity and overwritten
/// or excluded from `out_len`). Backslash runs at `pos` decode in a tight scalar
/// inner loop of adjacent escapes (upstream `parse_string` escape clustering).
/// Escapes (`decode_escape_u16`), raw UTF-8 validation (`decode_raw_utf8_u16`),
/// and closing-quote handling (`finish_unescape_u16`) are shared with
/// `unescape_u16_scalar`, giving identical outputs and errors for `simd=true`
/// and `simd=false`. Store capacity proof: `dst <= pos - content_start` and
/// `n - pos >= 16` imply `dst + 16 <= n - content_start` (buffer capacity in
/// `UInt16` units), so every 16-unit store stays inside the allocation.
#cfg(any(target="native", target="wasm"))
fn unescape_simd(input : BytesView) -> String raise UnescapeError {
  let n = input.length()
  let source = input.data()
  let base = input.start_offset()
  let open_pos = skip_whitespace_simd(input, 0)
  if open_pos >= n || source.unsafe_get(base + open_pos) != b'"' {
    return raise_str_unescape(UnescapeError::NotStringLiteral)
  }
  let content_start = open_pos + 1
  let src_uninit : UninitializedArray[UInt16] = UninitializedArray::make(
    n - content_start,
  )
  let out = u16_uninit_as_fixed(src_uninit)
  let out_bytes = u16_uninit_as_bytes(src_uninit)
  let mut pos = content_start
  let mut dst = 0
  let mut bad_pos = -1
  while n - pos >= 16 {
    let v = source.unsafe_extract_v128_aligned(base + pos)
    let special = special_mask16(v)
    let non_ascii = @simd.i8x16_bitmask(v)
    let bad = special | non_ascii
    if bad == 0 {
      @simd.v128_store(out_bytes, dst * 2, @simd.i16x8_extend_low_i8x16_u(v))
      @simd.v128_store(
        out_bytes,
        dst * 2 + 16,
        @simd.i16x8_extend_high_i8x16_u(v),
      )
      pos += 16
      dst += 16
      continue
    }
    let k = bad.ctz()
    if k > 0 {
      @simd.v128_store(out_bytes, dst * 2, @simd.i16x8_extend_low_i8x16_u(v))
      @simd.v128_store(
        out_bytes,
        dst * 2 + 16,
        @simd.i16x8_extend_high_i8x16_u(v),
      )
      pos += k
      dst += k
    }
    let b = source.unsafe_get(base + pos)
    if b == b'"' {
      return finish_unescape_u16(input, src_uninit, dst, bad_pos, pos, true)
    } else if b == b'\\' {
      let r0 = decode_escape_u16(input, pos, out, dst)
      pos = (r0 >> 32).to_int()
      dst += (r0 & 7UL).to_int()
      while pos + 1 < n && source.unsafe_get(base + pos) == b'\\' {
        let r = decode_escape_u16(input, pos, out, dst)
        pos = (r >> 32).to_int()
        dst += (r & 7UL).to_int()
      }
    } else if b < b'\x20' {
      return raise_str_unescape(UnescapeError::InvalidControlChar(pos))
    } else {
      let r = decode_raw_utf8_u16(input, pos, out, dst)
      if (r & 0x80000000UL) != 0UL && bad_pos < 0 {
        bad_pos = pos
      }
      pos = (r >> 32).to_int()
      dst += (r & 7UL).to_int()
    }
  }
  while pos < n {
    let b = source.unsafe_get(base + pos)
    if b == b'"' {
      return finish_unescape_u16(input, src_uninit, dst, bad_pos, pos, true)
    } else if b == b'\\' {
      let r = decode_escape_u16(input, pos, out, dst)
      pos = (r >> 32).to_int()
      dst += (r & 7UL).to_int()
    } else if b < b'\x20' {
      return raise_str_unescape(UnescapeError::InvalidControlChar(pos))
    } else if b < b'\x80' {
      out.unsafe_set(dst, b.to_uint16())
      pos += 1
      dst += 1
    } else {
      let r = decode_raw_utf8_u16(input, pos, out, dst)
      if (r & 0x80000000UL) != 0UL && bad_pos < 0 {
        bad_pos = pos
      }
      pos = (r >> 32).to_int()
      dst += (r & 7UL).to_int()
    }
  }
  return raise_str_unescape(UnescapeError::UnclosedString)
}

///|
/// Native/Wasm dispatch for `structural_positions`: `simd=true` runs the
/// 64-byte block SIMD kernel, `simd=false` runs the scalar byte state machine.
#cfg(any(target="native", target="wasm"))
fn structural_dispatch(
  data : BytesView,
  simd : Bool,
) -> Array[Int32] raise ScanError {
  if simd {
    structural_positions_simd(data)
  } else {
    structural_positions_scalar(data)
  }
}

///|
/// Native/Wasm dispatch for whitespace skipping from clamped index `s`:
/// `simd=true` runs the 16-byte vector kernel, `simd=false` runs scalar.
#cfg(any(target="native", target="wasm"))
fn skip_ws_dispatch(data : BytesView, s : Int32, simd : Bool) -> Int32 {
  if simd {
    skip_whitespace_simd(data, s)
  } else {
    skip_whitespace_scalar(data, s)
  }
}

///|
/// Native/Wasm dispatch for `unescape`: `simd=true` runs the 16-byte direct-UTF-16
/// special-byte + vector widening store kernel, `simd=false` runs the scalar
/// direct-UTF-16 kernel (`unescape_u16_scalar`).
#cfg(any(target="native", target="wasm"))
fn unescape_dispatch(
  input : BytesView,
  simd : Bool,
) -> String raise UnescapeError {
  if simd {
    unescape_simd(input)
  } else {
    unescape_u16_scalar(input)
  }
}
