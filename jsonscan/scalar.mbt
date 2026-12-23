///|
/// Scalar whitespace skip over `data` starting at already-clamped view index
/// `s` (`0 <= s <= data.length()`). Returns the smallest `i` in `[s, n)` whose
/// byte is not JSON whitespace, or `n` when all remaining bytes are whitespace.
/// Reads via backing `Bytes` at `start_offset() + i` so loads stay inside view.
fn skip_whitespace_scalar(data : BytesView, s : Int32) -> Int32 {
  let n = data.length()
  let source = data.data()
  let base = data.start_offset()
  let mut i = s
  while i < n {
    if !is_json_ws_byte(source.unsafe_get(base + i)) {
      break
    }
    i += 1
  }
  i
}

///|
/// Byte-by-byte scalar stage-1 structural indexer.
///
/// Tracks explicit `in_string` and `escaped` booleans (two-boolean automaton).
/// Like upstream `json_escape_scanner` + `json_string_scanner` stage 1, escape
/// parity is tracked across the whole byte stream: an unescaped `\` escapes the
/// following byte even when it appears outside a string (upstream defers stray
/// backslashes outside strings to stage 2). Structural characters themselves
/// are never `\` or `"`, so they are reported whenever `!in_string`. Raises
/// `UnclosedString(open_offset)` with the view-relative offset of the unmatched
/// opening quote. Returns a freshly owned `Array[Int32]`.
fn structural_positions_scalar(
  data : BytesView,
) -> Array[Int32] raise ScanError {
  let n = data.length()
  let source = data.data()
  let base = data.start_offset()
  let out : Array[Int32] = Array(capacity=n / 2)
  let mut in_string = false
  let mut escaped = false
  let mut open_offset = 0
  for i in 0..<n {
    let b = source.unsafe_get(base + i)
    let is_escaped = escaped
    if is_escaped {
      escaped = false
    } else if b == b'\\' {
      escaped = true
    }
    if b == b'"' && !is_escaped {
      if in_string {
        in_string = false
      } else {
        in_string = true
        open_offset = i
      }
    } else if !in_string && is_structural_byte(b) {
      out.push(i)
    }
  }
  if in_string {
    raise ScanError::UnclosedString(open_offset)
  }
  out
}

///|
/// Combines the four hex digits at view-relative `digit_start..digit_start + 4`
/// into one `UInt32` using `hex_val32` and the shift-OR layout of upstream
/// `hex_to_u32_nocheck` (`include/simdjson/generic/jsoncharutils.h`).
/// Callers guarantee `digit_start >= 0` and `digit_start + 4 <= input.length()`.
/// Returns a value `<= 0xFFFF` iff all four bytes are ASCII hex digits; any
/// non-hex byte sets bits above bit 15 so the result is `> 0xFFFF` (in fact
/// `>= 0xFFFF0000`).
#inline
fn hex4_bits(input : BytesView, digit_start : Int32) -> UInt32 {
  let source = input.data()
  let base = input.start_offset() + digit_start
  let v0 = hex_val32.unsafe_get(source.unsafe_get(base).to_int())
  let v1 = hex_val32.unsafe_get(source.unsafe_get(base + 1).to_int())
  let v2 = hex_val32.unsafe_get(source.unsafe_get(base + 2).to_int())
  let v3 = hex_val32.unsafe_get(source.unsafe_get(base + 3).to_int())
  (v0 << 12) | (v1 << 8) | (v2 << 4) | v3
}

///|
/// Parses four hex digits at view-relative `digit_start` within `input`, raising
/// `UnclosedString` when an index reaches `end` (exclusive view-relative bound)
/// before four digits are read and `InvalidEscape(blame)` on a non-hex byte
/// before `end`. Checks digits left to right so a non-hex byte before the bound
/// raises `InvalidEscape` while reaching `end` after only hex digits raises
/// `UnclosedString`. Returns the packed `0..0xFFFF` value if all 4 are hex.
fn hex4_truncated(
  input : BytesView,
  digit_start : Int32,
  end : Int32,
  blame : Int32,
) -> UInt32 raise UnescapeError {
  let source = input.data()
  let base = input.start_offset()
  let mut h = 0U
  for k in 0..<4 {
    let idx = digit_start + k
    if idx >= end {
      raise UnescapeError::UnclosedString
    }
    let v = hex_val32.unsafe_get(source.unsafe_get(base + idx).to_int())
    if v == 0xFFFFFFFFU {
      raise UnescapeError::InvalidEscape(blame)
    }
    h = (h << 4) | v
  }
  h
}
