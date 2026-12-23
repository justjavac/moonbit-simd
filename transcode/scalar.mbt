///|
/// Maximum UTF-8 input byte length for `utf8_to_utf16le` so that
/// `est_units <= 2 * input_bytes` and `2 * est_units` both fit in `Int32`.
const MAX_U8_TO_U16_INPUT : Int32 = 0x1FFF_FFF0

///|
/// Maximum UTF-16LE input byte length for `utf16le_to_utf8` so that
/// `n_units = length / 2` satisfies `3 * n_units < Int32::MAX`.
const MAX_U16_TO_U8_INPUT : Int32 = 0x2AAA_AA90

///|
/// Largest UTF-8 byte length representable by the `Int32` return type.
const MAX_UTF8_LEN_I64 : Int64 = 2147483647L

///|
/// Packs two non-negative `Int32` cursor values (`pos` in high word, `out_pos`
/// in low word) into one `Int64` so hot loops can return both without a heap
/// tuple allocation.
#inline
fn pack_positions(pos : Int32, out_pos : Int32) -> Int64 {
  (pos.to_int64() << 32) | (out_pos.to_int64() & 0xFFFFFFFFL)
}

///|
/// Extracts the input-position half of a `pack_positions` result.
#inline
fn packed_pos(packed : Int64) -> Int32 {
  (packed >> 32).to_int()
}

///|
/// Extracts the output-position half of a `pack_positions` result.
#inline
fn packed_out(packed : Int64) -> Int32 {
  packed.to_int()
}

///|
/// Reads one little-endian 16-bit code unit at absolute byte index `i` of
/// `source` and zero-extends it to `Int32` (caller guarantees `i + 2 <= source.length()`).
#inline
fn read_u16_le(source : Bytes, i : Int32) -> Int32 {
  source.unsafe_read_uint16_le(i).to_int()
}

///|
/// Estimates UTF-16 code unit count for `source[start..<end]` using the exact
/// valid-UTF-8 identity `units = bytes - continuations + four_byte_leads`
/// (`1` per byte `< 0x80` or in `0xC0..0xEF`, `2` per byte `>= 0xF0`, `0` per
/// continuation byte `0x80..0xBF`). For any valid UTF-8 input this equals the
/// exact number of UTF-16 code units produced; every byte contributes `>= 0`,
/// so on invalid input it still bounds the units written before the first
/// error. Does not validate content.
fn utf8_to_utf16_units_estimate(
  source : Bytes,
  start : Int32,
  end : Int32,
) -> Int32 {
  let mut units = 0
  let mut i = start
  while i < end {
    let b = source.unsafe_get(i).to_int()
    if b < 0x80 {
      if end - i >= 8 {
        let word = source.unsafe_read_uint64_le(i)
        if (word & 0x8080808080808080UL) == 0UL {
          units += 8
          i += 8
          continue
        }
      }
      units += 1
      i += 1
    } else if b >= 0xC0 {
      units += 1
      if b >= 0xF0 {
        units += 1
      }
      i += 1
    } else {
      i += 1
    }
  }
  units
}

///|
/// Estimates UTF-8 byte length for even-length `source[start..<end]` using
/// `simdutf` per-code-unit weights (`1` for `< 0x80`, `2` for `0x80..0x7FF` and
/// for surrogates `0xD800..0xDFFF`, `3` otherwise). For valid UTF-16 a pair is
/// two surrogate code units costing `2 + 2 = 4` bytes, so the estimate equals
/// the exact UTF-8 byte count on valid input; every code unit costs `>= 1`,
/// so on invalid input it bounds bytes written before the first error.
/// Callers guard `end - start <= MAX_U16_TO_U8_INPUT` so the sum fits `Int32`.
fn utf16le_to_utf8_bytes_estimate(
  source : Bytes,
  start : Int32,
  end : Int32,
) -> Int32 {
  let mut total = 0
  let mut i = start
  while i < end {
    let u = read_u16_le(source, i)
    if u < 0x80 {
      total += 1
    } else if u < 0x800 || (u & 0xF800) == 0xD800 {
      total += 2
    } else {
      total += 3
    }
    i += 2
  }
  total
}

///|
/// Per-code-unit UTF-8 byte cost for valid UTF-16 code units: `1` for ASCII,
/// `2` for `0x80..0x7FF` and each half of a surrogate pair (`2 * 2 = 4`), and
/// `3` for other BMP code units. Adapted from `simdutf`
/// `include/simdutf/scalar/utf16.h` `utf8_length_from_utf16`.
#inline
fn utf16_unit_utf8_cost(u : Int32) -> Int64 {
  if u < 0x80 {
    1L
  } else if u < 0x800 || (u & 0xF800) == 0xD800 {
    2L
  } else {
    3L
  }
}

///|
/// Branchless error flag count for one 2-byte UTF-8 pair packed as
/// `L | (C << 8)` in low 16 bits of `t`: `0` iff `L` in `0xC2..0xDF` and `C` in
/// `0x80..0xBF`. Uses only `.to_int()` sums of comparisons (branchless).
#inline
fn latin_pair_bad24(t : UInt32) -> Int32 {
  let l = (t & 0xFFU).reinterpret_as_int()
  let c = ((t >> 8) & 0xFFU).reinterpret_as_int()
  (l < 0xC2).to_int() +
  (l > 0xDF).to_int() +
  (c < 0x80).to_int() +
  (c > 0xBF).to_int()
}

///|
/// Composes a `UInt16` code unit (as `UInt32` in `0..0x7FF`) from a 2-byte UTF-8
/// pair `L | (C << 8)` in low 16 bits of `t`. Pure constant shifts/masks.
#inline
fn latin_pair_u16_from32(t : UInt32) -> UInt32 {
  ((t & 0x1FU) << 6) | ((t >> 8) & 0x3FU)
}

///|
/// Converts four aligned 2-byte UTF-8 pairs (8 input bytes) into four UTF-16LE
/// code units (8 output bytes, one 64-bit store with no overhang) at byte index
/// `w` when all four pairs are well-formed `0xC2..0xDF` + `0x80..0xBF`. Writes
/// nothing and returns `false` on any invalid pair. Callers guarantee
/// `i + 8 <= source.length()` and `w + 8 <= output.length()`. Scalar/SWAR
/// counterpart of `utf8_two_byte_block_valid` / `_compose`, using the same
/// bit assembly as `include/simdutf/scalar/utf8_to_utf16/utf8_to_utf16.h`.
fn latin4_utf8_to_u16le_swar(
  source : Bytes,
  i : Int32,
  output : FixedArray[Byte],
  w : Int32,
) -> Bool {
  let lo = source.unsafe_read_uint32_le(i)
  let hi = source.unsafe_read_uint32_le(i + 4)
  let t0 = lo & 0xFFFFU
  let t1 = (lo >> 16) & 0xFFFFU
  let t2 = hi & 0xFFFFU
  let t3 = (hi >> 16) & 0xFFFFU
  let bad = latin_pair_bad24(t0) +
    latin_pair_bad24(t1) +
    latin_pair_bad24(t2) +
    latin_pair_bad24(t3)
  if bad != 0 {
    return false
  }
  let u0 = latin_pair_u16_from32(t0).to_uint64()
  let u1 = latin_pair_u16_from32(t1).to_uint64()
  let u2 = latin_pair_u16_from32(t2).to_uint64()
  let u3 = latin_pair_u16_from32(t3).to_uint64()
  output.unsafe_write_uint64_le(w, u0 | (u1 << 16) | (u2 << 32) | (u3 << 48))
  true
}

///|
/// Branchless error flag count for one 4-byte UTF-8 sequence packed little-endian
/// in `t` (`b0 | b1<<8 | b2<<16 | b3<<24`): `0` iff `b0` in `0xF0..0xF4`, `b1` in
/// `0x90..0xBF` for `0xF0` (rejects overlong), `0x80..0x8F` for `0xF4` (caps at
/// `U+10FFFF`), `0x80..0xBF` otherwise, and `b2`, `b3` in `0x80..0xBF`. Ported
/// from the 4-byte range rules in `simdutf`
/// `include/simdutf/scalar/utf8_to_utf16/utf8_to_utf16.h`.
#inline
fn emoji4_bad(t : UInt32) -> Int32 {
  let b0 = (t & 0xFFU).reinterpret_as_int()
  let b1 = ((t >> 8) & 0xFFU).reinterpret_as_int()
  let b2 = ((t >> 16) & 0xFFU).reinterpret_as_int()
  let b3 = ((t >> 24) & 0xFFU).reinterpret_as_int()
  let lo1 = 0x80 + 0x10 * (b0 == 0xF0).to_int()
  let hi1 = 0xBF - 0x30 * (b0 == 0xF4).to_int()
  (b0 < 0xF0).to_int() +
  (b0 > 0xF4).to_int() +
  (b1 < lo1).to_int() +
  (b1 > hi1).to_int() +
  (b2 < 0x80).to_int() +
  (b2 > 0xBF).to_int() +
  (b3 < 0x80).to_int() +
  (b3 > 0xBF).to_int()
}

///|
/// Composes one surrogate pair packed as a `UInt32` (`hi | (lo << 16)`, which
/// is two UTF-16LE code units in little-endian byte order) from a well-formed
/// 4-byte UTF-8 sequence in `t`. Caller checks `emoji4_bad(t) == 0` first.
#inline
fn emoji4_pair_u32(t : UInt32) -> UInt32 {
  let cp = ((t & 0x07U) << 18) |
    (((t >> 8) & 0x3FU) << 12) |
    (((t >> 16) & 0x3FU) << 6) |
    ((t >> 24) & 0x3FU)
  let v = cp - 0x10000U
  let hi = 0xD800U | (v >> 10)
  let lo = 0xDC00U | (v & 0x3FFU)
  hi | (lo << 16)
}

///|
/// Converts two consecutive 4-byte UTF-8 emoji sequences (8 input bytes) into
/// two surrogate pairs (8 UTF-16LE output bytes via two 32-bit stores, zero
/// overhang) at byte index `w` when both sequences are well-formed 4-byte UTF-8.
/// Otherwise writes nothing and returns `false`. Callers guarantee
/// `i + 8 <= source.length()` and `w + 8 <= output.length()`. Ported from the
/// surrogate-pair branch of `simdutf`
/// `include/simdutf/scalar/utf8_to_utf16/utf8_to_utf16.h`.
fn emoji2_utf8_to_u16le_swar(
  source : Bytes,
  i : Int32,
  output : FixedArray[Byte],
  w : Int32,
) -> Bool {
  let t0 = source.unsafe_read_uint32_le(i)
  let t1 = source.unsafe_read_uint32_le(i + 4)
  if emoji4_bad(t0) + emoji4_bad(t1) != 0 {
    return false
  }
  output.unsafe_write_uint32_le(w, emoji4_pair_u32(t0))
  output.unsafe_write_uint32_le(w + 4, emoji4_pair_u32(t1))
  true
}

///|
/// Strictly converts `source[start..]` into UTF-16LE bytes in `output` starting
/// at byte index `dst`, consuming whole code points while `i < stop_before`
/// (never splitting a sequence across `stop_before`; all byte reads and length
/// checks are bounded by `hard_end`). `view_start` is the absolute index in
/// `source` of view-relative byte 0. Returns packed final `(i, w)` positions
/// via `pack_positions`. On malformed input raises `InvalidUtf8(rel_offset)`
/// where `rel_offset` is the view-relative byte offset of the start of the
/// first malformed sequence, before writing any bytes of that sequence.
/// Callers guarantee destination capacity for every sequence that can be
/// written before `stop_before` (or before an error).
fn utf8_to_utf16_span(
  source : Bytes,
  start : Int32,
  stop_before : Int32,
  hard_end : Int32,
  view_start : Int32,
  output : FixedArray[Byte],
  dst : Int32,
) -> Int64 raise TranscodeError {
  let mut i = start
  let mut w = dst
  while i < stop_before {
    let b0 = source.unsafe_get(i).to_int()
    if b0 < 0x80 {
      if stop_before - i >= 8 {
        let word = source.unsafe_read_uint64_le(i)
        if (word & 0x8080808080808080UL) == 0UL {
          let lo = word.to_uint()
          let hi = (word >> 32).to_uint()
          output.unsafe_write_uint32_le(
            w,
            (lo & 0xFFU) | ((lo << 8) & 0xFF0000U),
          )
          output.unsafe_write_uint32_le(
            w + 4,
            ((lo >> 16) & 0xFFU) | ((lo >> 8) & 0xFF0000U),
          )
          output.unsafe_write_uint32_le(
            w + 8,
            (hi & 0xFFU) | ((hi << 8) & 0xFF0000U),
          )
          output.unsafe_write_uint32_le(
            w + 12,
            ((hi >> 16) & 0xFFU) | ((hi >> 8) & 0xFF0000U),
          )
          i += 8
          w += 16
          continue
        }
      }
      output.unsafe_write_uint16_le(w, b0.to_uint16())
      i += 1
      w += 2
    } else if b0 >= 0xC2 && b0 <= 0xDF {
      if stop_before - i >= 8 && latin4_utf8_to_u16le_swar(source, i, output, w) {
        i += 8
        w += 8
        continue
      }
      if i + 2 > hard_end {
        raise InvalidUtf8(i - view_start)
      }
      let b1 = source.unsafe_get(i + 1).to_int()
      if (b1 & 0xC0) != 0x80 {
        raise InvalidUtf8(i - view_start)
      }
      output.unsafe_write_uint16_le(
        w,
        (((b0 & 0x1F) << 6) | (b1 & 0x3F)).to_uint16(),
      )
      i += 2
      w += 2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      if stop_before - i >= 12 {
        let b3lead = source.unsafe_get(i + 3).to_int()
        if b3lead >= 0xE0 &&
          b3lead <= 0xEF &&
          cjk4_utf8_to_u16le_swar(source, i, output, w) {
          i += 12
          w += 8
          continue
        }
      }
      if i + 3 > hard_end {
        raise InvalidUtf8(i - view_start)
      }
      let b1 = source.unsafe_get(i + 1).to_int()
      let b2 = source.unsafe_get(i + 2).to_int()
      let b1_lo = if b0 == 0xE0 { 0xA0 } else { 0x80 }
      let b1_hi = if b0 == 0xED { 0x9F } else { 0xBF }
      if b1 < b1_lo || b1 > b1_hi || (b2 & 0xC0) != 0x80 {
        raise InvalidUtf8(i - view_start)
      }
      output.unsafe_write_uint16_le(
        w,
        (((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)).to_uint16(),
      )
      i += 3
      w += 2
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      if stop_before - i >= 8 && emoji2_utf8_to_u16le_swar(source, i, output, w) {
        i += 8
        w += 8
        continue
      }
      if i + 4 > hard_end {
        raise InvalidUtf8(i - view_start)
      }
      let b1 = source.unsafe_get(i + 1).to_int()
      let b2 = source.unsafe_get(i + 2).to_int()
      let b3 = source.unsafe_get(i + 3).to_int()
      let b1_lo = if b0 == 0xF0 { 0x90 } else { 0x80 }
      let b1_hi = if b0 == 0xF4 { 0x8F } else { 0xBF }
      if b1 < b1_lo || b1 > b1_hi || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        raise InvalidUtf8(i - view_start)
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      let v = cp - 0x10000
      let hi = 0xD800 | (v >> 10)
      let lo = 0xDC00 | (v & 0x3FF)
      output.unsafe_write_uint32_le(
        w,
        hi.reinterpret_as_uint() | (lo.reinterpret_as_uint() << 16),
      )
      i += 4
      w += 4
    } else {
      raise InvalidUtf8(i - view_start)
    }
  }
  pack_positions(i, w)
}

///|
/// SWAR surrogate detector from `simdutf` `include/simdutf/scalar/utf16.h`
/// (`surrogate_mask_4` specialized to little-endian 16-bit lanes): returns a
/// `UInt64` whose bit `16*k + 15` is set iff 16-bit lane `k` of `word` is in
/// `0xD800..0xDFFF`, and all other bits are zero.
#inline
fn surrogate_mask_4le(word : UInt64) -> UInt64 {
  let d = (word & 0xF800F800F800F800UL) ^ 0xD800D800D800D800UL
  (0x8000800080008000UL - (d >> 1)) & 0x8000800080008000UL
}

///|
/// Returns the pairing carry out of a 4-code-unit SWAR word: `0x8000UL` when
/// lane 3 (the fourth code unit) is a high surrogate (`0xD800..0xDBFF`) and
/// `0UL` otherwise. Bit 10 of each code unit is shifted by 5 into bit 15; bit
/// 10 is `0` for `0xD800..0xDBFF` and `1` for `0xDC00..0xDFFF`. Ported from
/// `simdutf` `valid_prefix` in `include/simdutf/scalar/utf16.h`.
#inline
fn swar_pairing_carry(word : UInt64) -> UInt64 {
  let sur = surrogate_mask_4le(word)
  let low = sur & (word << 5)
  let high = sur ^ low
  high >> 48
}

///|
/// Checks exact surrogate pairing across 4 code units packed in LE order in
/// `word` given `carry` (`0UL` or `0x8000UL`) indicating an unpaired high
/// surrogate at the immediately preceding code unit (the last lane of the
/// previous word). Equivalent to upstream `((high << 16) | carry) == low` in
/// `valid_prefix`, inlined as pure `Bool` math for scalar and SIMD tails.
#inline
fn swar_pairing_matches(word : UInt64, carry : UInt64) -> Bool {
  let sur = surrogate_mask_4le(word)
  let low = sur & (word << 5)
  let high = sur ^ low
  ((high << 16) | carry) == low
}

///|
/// Validates surrogate pairing of the remaining scalar tail of an even-length
/// UTF-16LE range `[pos, end)` given an optional incoming unmatched high
/// surrogate (`prev_high`, located at absolute byte `pos - 2`), accumulating
/// exact UTF-8 byte length into `acc`. The high half of a carry pair already
/// contributed `2` to `acc` (or `unit_cost` in callers that add per-unit costs),
/// so a completing tail low surrogate adds `2L`. On invalid pairing raises
/// `InvalidUtf16(byte_off)` with view-relative byte offset `byte_off`
/// (`pos - view_start` for the offending code unit). Ported from `simdutf`
/// `include/simdutf/scalar/utf16_to_utf8/utf16_to_utf8.h` surrogate branch.
fn utf16le_validate_length_tail(
  source : Bytes,
  pos : Int32,
  end : Int32,
  prev_high : Bool,
  view_start : Int32,
  acc : Int64,
) -> Int64 raise TranscodeError {
  let mut total = acc
  let mut i = pos
  if prev_high {
    if i >= end {
      raise InvalidUtf16(i - view_start - 2)
    }
    let first = read_u16_le(source, i)
    if first < 0xDC00 || first > 0xDFFF {
      raise InvalidUtf16(i - view_start - 2)
    }
    total += 2L
    i += 2
  }
  while i < end {
    let u = read_u16_le(source, i)
    if (u & 0xF800) != 0xD800 {
      total += utf16_unit_utf8_cost(u)
      i += 2
    } else if u <= 0xDBFF {
      if i + 2 >= end {
        raise InvalidUtf16(i - view_start)
      }
      let next = read_u16_le(source, i + 2)
      if next < 0xDC00 || next > 0xDFFF {
        raise InvalidUtf16(i - view_start)
      }
      total += 4L
      i += 4
    } else {
      raise InvalidUtf16(i - view_start)
    }
  }
  total
}

///|
/// Non-allocating, non-raising scalar tail check matching
/// `utf16le_validate_length_tail` accept/reject behavior. `prev_high` means an
/// unmatched high surrogate sits immediately before byte position `pos`.
fn utf16le_valid_tail(
  source : Bytes,
  pos : Int32,
  end : Int32,
  prev_high : Bool,
) -> Bool {
  let mut i = pos
  if prev_high {
    if i >= end {
      return false
    }
    let first = read_u16_le(source, i)
    if first < 0xDC00 || first > 0xDFFF {
      return false
    }
    i += 2
  }
  while i < end {
    let u = read_u16_le(source, i)
    if (u & 0xF800) != 0xD800 {
      i += 2
    } else if u <= 0xDBFF {
      if i + 4 > end {
        return false
      }
      let next = read_u16_le(source, i + 2)
      if next < 0xDC00 || next > 0xDFFF {
        return false
      }
      i += 4
    } else {
      return false
    }
  }
  i == end
}

///|
/// Validates an even-length UTF-16LE byte range `source[start..<end]` and
/// computes the exact number of UTF-8 bytes needed to encode it without
/// allocating UTF-8 output. Raises `InvalidUtf16(rel_byte_offset)` for the
/// first unpaired/misordered surrogate (`view_start` is the absolute source
/// index of view byte 0); caller checks odd length first to raise
/// `OddByteLength`. Sums in `Int64` and aborts cleanly if the exact UTF-8 byte
/// count exceeds `Int32::MAX`. Combines SWAR surrogate-free block skipping with
/// `utf16le_validate_length_tail` semantics. Adapted from `simdutf`
/// `src/generic/utf16/utf8_length_from_utf16.h` and
/// `include/simdutf/scalar/utf16.h`.
fn utf16le_validate_and_length_scalar(
  source : Bytes,
  start : Int32,
  end : Int32,
  view_start : Int32,
) -> Int32 raise TranscodeError {
  let mut total = 0L
  let mut i = start
  // Skip runs of four non-surrogate code units cheaply, summing their exact
  // per-unit costs with the same SWAR word.
  while end - i >= 8 {
    let word = source.unsafe_read_uint64_le(i)
    if surrogate_mask_4le(word) != 0UL {
      break
    }
    let lo = word.to_uint()
    let hi = (word >> 32).to_uint()
    total += utf16_unit_utf8_cost((lo & 0xFFFFU).reinterpret_as_int())
    total += utf16_unit_utf8_cost(((lo >> 16) & 0xFFFFU).reinterpret_as_int())
    total += utf16_unit_utf8_cost((hi & 0xFFFFU).reinterpret_as_int())
    total += utf16_unit_utf8_cost(((hi >> 16) & 0xFFFFU).reinterpret_as_int())
    i += 8
  }
  total = utf16le_validate_length_tail(source, i, end, false, view_start, total)
  if total > MAX_UTF8_LEN_I64 {
    abort("transcode: UTF-8 length exceeds Int32::MAX")
  }
  total.to_int()
}

///|
/// Non-allocating scalar UTF-16LE well-formedness validator on the byte range
/// `[start, end)` (absolute byte indices in `source`). Returns `false` for odd
/// byte length or unpaired surrogates and `true` otherwise. Uses the SWAR
/// pairing shift-carry relation from `simdutf` `valid_prefix`
/// (`include/simdutf/scalar/utf16.h`) over four code units per step and a
/// scalar code-unit tail. Accepts noncharacters (`U+FFFE`, `U+FFFF`) and BOM
/// code units (`U+FEFF`). Allocates nothing on any path.
fn is_valid_utf16le_scalar(source : Bytes, start : Int32, end : Int32) -> Bool {
  if (end - start) % 2 != 0 {
    return false
  }
  let mut pos = start
  let mut carry = 0UL
  while end - pos >= 8 {
    let word = source.unsafe_read_uint64_le(pos)
    if swar_pairing_matches(word, carry) {
      carry = swar_pairing_carry(word)
      pos += 8
    } else {
      return false
    }
  }
  utf16le_valid_tail(source, pos, end, carry != 0UL)
}

///|
/// Extracts one 3-byte UTF-8 sequence packed as `b0 | (b1 << 8) | (b2 << 16)`
/// in the low 24 bits of `t` into a `UInt32` code unit (valid or unchecked
/// bit assembly; caller checks `cjk_bad24` first). Pure constant shifts/masks.
#inline
fn cjk_u16_from24(t : UInt32) -> UInt32 {
  ((t & 0x0FU) << 12) | (((t >> 8) & 0x3FU) << 6) | ((t >> 16) & 0x3FU)
}

///|
/// Branchless error-count flag sum for one packed 3-byte UTF-8 sequence `t`
/// (`b0 | (b1 << 8) | (b2 << 16)` in low 24 bits): returns `0` iff the sequence
/// is well-formed 3-byte UTF-8 (lead `0xE0..0xEF`, `b1` in `0xA0..0xBF` for `E0`,
/// `0x80..0x9F` for `ED`, `0x80..0xBF` otherwise, `b2` in `0x80..0xBF`), else a
/// positive integer. Uses only comparisons converted via `.to_int()` and
/// arithmetic so it compiles to branchless `setcc`/add chains without early
/// returns. Ported from the 3-byte range rules of `simdutf`
/// `include/simdutf/scalar/utf8_to_utf16/utf8_to_utf16.h`.
#inline
fn cjk_bad24(t : UInt32) -> Int32 {
  let b0 = (t & 0xFFU).reinterpret_as_int()
  let b1 = ((t >> 8) & 0xFFU).reinterpret_as_int()
  let b2 = ((t >> 16) & 0xFFU).reinterpret_as_int()
  let lo1 = 0x80 + 0x20 * (b0 == 0xE0).to_int()
  let hi1 = 0xBF - 0x20 * (b0 == 0xED).to_int()
  (b0 < 0xE0).to_int() +
  (b0 > 0xEF).to_int() +
  (b1 < lo1).to_int() +
  (b1 > hi1).to_int() +
  (b2 < 0x80).to_int() +
  (b2 > 0xBF).to_int()
}

///|
/// SWAR 4-code-point CJK fast path using three unaligned 32-bit
/// loads and constant shifts only: if `source[i..i+12)` is exactly four
/// well-formed 3-byte UTF-8 sequences, packs their four UTF-16LE code units
/// into one 64-bit store at byte index `w` in `output` and returns `true`.
/// Otherwise writes nothing and returns `false` (single branch on total error
/// count). Callers guarantee `i + 12 <= source.length()`. Ported from the
/// 3-byte branch of `simdutf` `include/simdutf/scalar/utf8_to_utf16/utf8_to_utf16.h`
/// and uniform 3-byte block handling in `src/westmere/sse_convert_utf8_to_utf16.cpp`.
fn cjk4_utf8_to_u16le_swar(
  source : Bytes,
  i : Int32,
  output : FixedArray[Byte],
  w : Int32,
) -> Bool {
  let w0 = source.unsafe_read_uint32_le(i)
  let w1 = source.unsafe_read_uint32_le(i + 4)
  let w2 = source.unsafe_read_uint32_le(i + 8)
  let t0 = w0 & 0xFFFFFFU
  let t1 = (w0 >> 24) | ((w1 & 0xFFFFU) << 8)
  let t2 = (w1 >> 16) | ((w2 & 0xFFU) << 16)
  let t3 = (w2 >> 8) & 0xFFFFFFU
  let bad = cjk_bad24(t0) + cjk_bad24(t1) + cjk_bad24(t2) + cjk_bad24(t3)
  if bad != 0 {
    return false
  }
  let u0 = cjk_u16_from24(t0).to_uint64()
  let u1 = cjk_u16_from24(t1).to_uint64()
  let u2 = cjk_u16_from24(t2).to_uint64()
  let u3 = cjk_u16_from24(t3).to_uint64()
  output.unsafe_write_uint64_le(w, u0 | (u1 << 16) | (u2 << 32) | (u3 << 48))
  true
}

///|
/// Strictly validates and converts UTF-16LE `source[start..]` into UTF-8 bytes
/// in `output` at byte index `dst`, consuming whole code units or surrogate
/// pairs while `i < stop_before` with all sequence bounds checked against
/// `hard_end` and `view_start` giving view-relative byte 0. Returns packed
/// `(i, w)` positions via `pack_positions`. On unpaired/misordered surrogate
/// raises `InvalidUtf16(byte_off)` with the view-relative byte offset
/// (`i - view_start`, or the pending high surrogate's byte offset when a high
/// surrogate is followed by a non-low surrogate) before writing that sequence's
/// bytes. Ported from `simdutf`
/// `include/simdutf/scalar/utf16_to_utf8/utf16_to_utf8.h` `convert_with_errors`
/// with parity handled by callers. Callers size `output` via
/// `utf16le_to_utf8_bytes_estimate` (bounded writes before any error).
fn utf16le_to_utf8_checked_span(
  source : Bytes,
  start : Int32,
  stop_before : Int32,
  hard_end : Int32,
  view_start : Int32,
  output : FixedArray[Byte],
  dst : Int32,
) -> Int64 raise TranscodeError {
  let mut i = start
  let mut w = dst
  while i < stop_before {
    let u = read_u16_le(source, i)
    if u < 0x80 {
      output.unsafe_set(w, u.to_byte())
      i += 2
      w += 1
    } else if u < 0x800 {
      let b0 = 0xC0 | (u >> 6)
      let b1 = 0x80 | (u & 0x3F)
      output.unsafe_write_uint16_le(w, (b0 | (b1 << 8)).to_uint16())
      i += 2
      w += 2
    } else if (u & 0xF800) == 0xD800 {
      if u > 0xDBFF {
        raise InvalidUtf16(i - view_start)
      }
      if i + 2 >= hard_end {
        raise InvalidUtf16(i - view_start)
      }
      let next = read_u16_le(source, i + 2)
      if next < 0xDC00 || next > 0xDFFF {
        raise InvalidUtf16(i - view_start)
      }
      let v = ((u - 0xD800) << 10) + (next - 0xDC00) + 0x10000
      let b0 = (0xF0 | (v >> 18)).reinterpret_as_uint()
      let b1 = (0x80 | ((v >> 12) & 0x3F)).reinterpret_as_uint()
      let b2 = (0x80 | ((v >> 6) & 0x3F)).reinterpret_as_uint()
      let b3 = (0x80 | (v & 0x3F)).reinterpret_as_uint()
      output.unsafe_write_uint32_le(w, b0 | (b1 << 8) | (b2 << 16) | (b3 << 24))
      i += 4
      w += 4
    } else {
      let b0 = 0xE0 | (u >> 12)
      let b1 = 0x80 | ((u >> 6) & 0x3F)
      let b2 = 0x80 | (u & 0x3F)
      output.unsafe_write_uint16_le(w, (b0 | (b1 << 8)).to_uint16())
      output.unsafe_set(w + 2, b2.to_byte())
      i += 2
      w += 3
    }
  }
  pack_positions(i, w)
}
