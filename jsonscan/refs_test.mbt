///|
/// Outcome of a fallible test call: either a returned value or a caught typed error.
#derive(Eq, Debug)
enum TestOutcome[T, E] {
  /// Function returned `T` normally.
  Returned(T)
  /// Function raised error `E`.
  RaisedErr(E)
}

///|
/// Runs a `ScanError`-raising closure and captures its exact outcome.
fn capture_scan(
  f : () -> Array[Int32] raise @jsonscan.ScanError,
) -> TestOutcome[Array[Int32], @jsonscan.ScanError] {
  try f() catch {
    e => RaisedErr(e)
  } noraise {
    v => Returned(v)
  }
}

///|
/// Runs an `UnescapeError`-raising closure and captures its exact outcome.
fn capture_unescape(
  f : () -> String raise @jsonscan.UnescapeError,
) -> TestOutcome[String, @jsonscan.UnescapeError] {
  try f() catch {
    e => RaisedErr(e)
  } noraise {
    v => Returned(v)
  }
}

///|
/// Deterministic 32-bit linear congruential generator closure (`0..2^32-1` output).
fn make_rng(seed : UInt32) -> () -> UInt32 {
  let mut s = seed
  () => {
    s = s * 1664525U + 1013904223U
    s
  }
}

///|
/// Draws a uniform-ish integer in `[0, bound)` from `rng` (`bound > 0`) using
/// unsigned modulo so no sign or `to_int` deprecation issues arise.
fn rand_int(rng : () -> UInt32, bound : Int32) -> Int32 {
  (rng() % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Spec predicate for JSON structural characters written with decimal ASCII codes.
fn spec_is_structural(b : Byte) -> Bool {
  let c = b.to_int()
  c == 123 || c == 125 || c == 91 || c == 93 || c == 58 || c == 44
}

///|
/// Spec predicate for the four JSON whitespace bytes by numeric value.
fn spec_is_ws(b : Byte) -> Bool {
  let c = b.to_int()
  c == 32 || c == 9 || c == 10 || c == 13
}

///|
/// Independent byte-by-byte state machine for stage-1 structural positions
/// with explicit `in_string` (`ins`) and `escaped` (`esc`) booleans and no
/// bitmasks or shifts. Uses upstream stage-1 global backslash escape parity:
/// an unescaped `\` escapes the next byte even outside strings. Unescaped `"`
/// toggles `ins`; structural bytes (never `"` or `\`) are pushed iff `!ins`.
fn ref_structural(data : BytesView) -> Array[Int32] raise @jsonscan.ScanError {
  let out : Array[Int32] = []
  let mut ins = false
  let mut esc = false
  let mut opener = 0
  let n = data.length()
  for i in 0..<n {
    let b = data[i]
    let ie = esc
    if ie {
      esc = false
    } else if b.to_int() == 92 {
      esc = true
    }
    if b.to_int() == 34 && !ie {
      if ins {
        ins = false
      } else {
        ins = true
        opener = i
      }
    } else if !ins && spec_is_structural(b) {
      out.push(i)
    }
  }
  if ins {
    raise @jsonscan.ScanError::UnclosedString(opener)
  }
  out
}

///|
/// Independent scalar whitespace skip reference (clamps `start` itself).
fn ref_skip_ws(data : BytesView, start : Int32) -> Int32 {
  let n = data.length()
  let s = if start < 0 { 0 } else if start > n { n } else { start }
  let mut i = s
  while i < n {
    if spec_is_ws(data[i]) {
      i = i + 1
    } else {
      break
    }
  }
  i
}

///|
/// Independent hex digit value (`0..15`, or `-1` for non-hex) using integer codes.
fn ref_hex_val(b : Byte) -> Int32 {
  let c = b.to_int()
  if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 65 && c <= 70 {
    c - 65 + 10
  } else if c >= 97 && c <= 102 {
    c - 97 + 10
  } else {
    -1
  }
}

///|
/// Reads up to four hex digits starting at `digit_start` with boundary `end`.
/// Raises `UnclosedString` at the first missing byte (`idx >= end`) and
/// `InvalidEscape(blame)` at the first non-hex byte. Returns value on 4 digits.
fn ref_hex4_partial(
  input : BytesView,
  digit_start : Int32,
  end : Int32,
  blame : Int32,
) -> Int32 raise @jsonscan.UnescapeError {
  let mut h = 0
  for k in 0..<4 {
    let idx = digit_start + k
    if idx >= end {
      raise @jsonscan.UnescapeError::UnclosedString
    }
    let d = ref_hex_val(input[idx])
    if d < 0 {
      raise @jsonscan.UnescapeError::InvalidEscape(blame)
    }
    h = h * 16 + d
  }
  h
}

///|
/// Appends UTF-8 bytes for non-surrogate scalar code point `cp` to `out`, also
/// appending source input offset `src` to `src_map` once per emitted byte.
fn ref_push_utf8(
  out : Array[Byte],
  src_map : Array[Int32],
  cp : Int32,
  src : Int32,
) -> Unit {
  if cp < 0x80 {
    out.push(cp.to_byte())
    src_map.push(src)
  } else if cp < 0x800 {
    out.push((0xC0 | (cp >> 6)).to_byte())
    src_map.push(src)
    out.push((0x80 | (cp & 0x3F)).to_byte())
    src_map.push(src)
  } else if cp < 0x10000 {
    out.push((0xE0 | (cp >> 12)).to_byte())
    src_map.push(src)
    out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
    src_map.push(src)
    out.push((0x80 | (cp & 0x3F)).to_byte())
    src_map.push(src)
  } else {
    out.push((0xF0 | (cp >> 18)).to_byte())
    src_map.push(src)
    out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
    src_map.push(src)
    out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
    src_map.push(src)
    out.push((0x80 | (cp & 0x3F)).to_byte())
    src_map.push(src)
  }
}

///|
/// Independent UTF-8 validator for `bytes` returning `-1` when valid UTF-8 or
/// the index of the first byte of the first malformed sequence (lead and
/// continuation range rules written directly from the Unicode table).
fn ref_utf8_error_at(bytes : Array[Byte]) -> Int32 {
  let n = bytes.length()
  let mut i = 0
  while i < n {
    let b0 = bytes[i].to_int()
    if b0 < 0x80 {
      i += 1
      continue
    }
    let need = if b0 >= 0xC2 && b0 <= 0xDF {
      2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      3
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      4
    } else {
      0
    }
    if need == 0 || i + need > n {
      return i
    }
    for k in 1..<need {
      let bk = bytes[i + k].to_int()
      if bk < 0x80 || bk > 0xBF {
        return i
      }
    }
    let b1 = bytes[i + 1].to_int()
    if b0 == 0xE0 && b1 < 0xA0 {
      return i
    }
    if b0 == 0xED && b1 > 0x9F {
      return i
    }
    if b0 == 0xF0 && b1 < 0x90 {
      return i
    }
    if b0 == 0xF4 && b1 > 0x8F {
      return i
    }
    i += need
  }
  -1
}

///|
/// Independent string-token unescape reference building an `Array[Byte]` with
/// a parallel per-byte source-offset array (`src_map`), explicit `match` escape
/// decoding, integer hex parsing, and manual UTF-8 validation via
/// `ref_utf8_error_at` (decoded by `@utf8.decode` on success).
fn ref_unescape(input : BytesView) -> String raise @jsonscan.UnescapeError {
  let n = input.length()
  let mut start = 0
  while start < n && spec_is_ws(input[start]) {
    start += 1
  }
  if start >= n || input[start].to_int() != 34 {
    raise @jsonscan.UnescapeError::NotStringLiteral
  }
  let out : Array[Byte] = []
  let src_map : Array[Int32] = []
  let mut i = start + 1
  while i < n {
    let b = input[i]
    if b.to_int() == 34 {
      let mut t = i + 1
      while t < n && spec_is_ws(input[t]) {
        t += 1
      }
      if t != n {
        raise @jsonscan.UnescapeError::TrailingCharacters(t)
      }
      let bytes = Bytes::from_array(out)
      return try @utf8.decode(bytes) catch {
        _ => {
          let bad = ref_utf8_error_at(out)
          let src = if bad >= 0 && bad < src_map.length() {
            src_map[bad]
          } else {
            start + 1
          }
          raise @jsonscan.UnescapeError::InvalidUtf8(src)
        }
      } noraise {
        s => s
      }
    }
    if b.to_int() < 32 {
      raise @jsonscan.UnescapeError::InvalidControlChar(i)
    }
    if b.to_int() == 92 {
      if i + 1 >= n {
        raise @jsonscan.UnescapeError::UnclosedString
      }
      let e = input[i + 1].to_int()
      if e == 117 {
        let h = ref_hex4_partial(input, i + 2, n, i)
        if h >= 0xD800 && h <= 0xDBFF {
          if i + 6 >= n {
            raise @jsonscan.UnescapeError::UnclosedString
          }
          if input[i + 6].to_int() != 92 {
            raise @jsonscan.UnescapeError::InvalidSurrogate(i)
          }
          if i + 7 >= n {
            raise @jsonscan.UnescapeError::UnclosedString
          }
          if input[i + 7].to_int() != 117 {
            raise @jsonscan.UnescapeError::InvalidSurrogate(i)
          }
          let h2 = ref_hex4_partial(input, i + 8, n, i + 6)
          if h2 < 0xDC00 || h2 > 0xDFFF {
            raise @jsonscan.UnescapeError::InvalidSurrogate(i)
          }
          let cp = (h - 0xD800) * 1024 + (h2 - 0xDC00) + 0x10000
          ref_push_utf8(out, src_map, cp, i)
          i += 12
        } else if h >= 0xDC00 && h <= 0xDFFF {
          raise @jsonscan.UnescapeError::InvalidSurrogate(i)
        } else {
          ref_push_utf8(out, src_map, h, i)
          i += 6
        }
      } else {
        let code = match e {
          34 => 34
          92 => 92
          47 => 47
          98 => 8
          102 => 12
          110 => 10
          114 => 13
          116 => 9
          _ => -1
        }
        if code < 0 {
          raise @jsonscan.UnescapeError::InvalidEscape(i)
        }
        out.push(code.to_byte())
        src_map.push(i)
        i += 2
      }
    } else {
      out.push(b)
      src_map.push(i)
      i += 1
    }
  }
  raise @jsonscan.UnescapeError::UnclosedString
}

///|
/// Converts a valid scalar code point (`0..=0x10FFFF` non-surrogate) to `Char`.
fn codepoint_char(cp : Int32) -> Char {
  match cp.to_char() {
    Some(c) => c
    None => abort("invalid scalar value in test helper")
  }
}

///|
/// Builds a single-character `String` from a code point `cp`.
fn char_string(cp : Int32) -> String {
  let sb = StringBuilder(capacity=4)
  sb.write_char(codepoint_char(cp))
  sb.to_string()
}

///|
/// Concatenates `Array[Int]` segments into a new `Array[Int]`.
fn concat_ints(parts : Array[Array[Int32]]) -> Array[Int32] {
  let out : Array[Int32] = []
  for p in parts {
    for v in p {
      out.push(v)
    }
  }
  out
}

///|
/// Builds `Bytes` from integer byte values (`0..255`) for position-exact tests.
fn codes_to_bytes(codes : Array[Int32]) -> Bytes {
  Bytes::from_array(codes.map(c => c.to_byte()))
}

///|
/// Builds a `BytesView` over a fresh `Bytes` from integer byte values.
fn codes_to_view(codes : Array[Int32]) -> BytesView {
  let b = codes_to_bytes(codes)
  b[:]
}

///|
/// Encodes a `String` to UTF-8 `Bytes` via core `@utf8.encode`.
fn str_to_bytes(s : String) -> Bytes {
  @utf8.encode(s)
}

///|
/// Parses `text` with core `@json.parse`, returning its decoded string content.
/// Panics if `text` is not a valid JSON string literal (callers only pass valid
/// literals here; use `core_accepts_string` for acceptance checks).
fn core_unescape_str(text : StringView) -> String {
  let parsed = try! @core_json.parse(text)
  match parsed {
    @core_json.Json::String(s) => s
    _ => abort("expected core Json::String")
  }
}

///|
/// Returns `true` iff core `@json.parse` accepts `text` as a JSON string literal.
fn core_accepts_string(text : StringView) -> Bool {
  try @core_json.parse(text) catch {
    _ => false
  } noraise {
    v =>
      match v {
        @core_json.Json::String(_) => true
        _ => false
      }
  }
}
