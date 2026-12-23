///|
/// UTF-8 byte length (`1`, `2`, or `3` for non-surrogate BMP code points, `4`
/// for supplementary code points) of scalar value `cp`. Used on the JS byte
/// pipeline where unescaped bytes are validated with `@utf8.decode`.
fn codepoint_utf8_len(cp : UInt32) -> Int32 {
  if cp <= 0x7FU {
    1
  } else if cp <= 0x7FFU {
    2
  } else if cp <= 0xFFFFU {
    3
  } else {
    4
  }
}

///|
/// Writes the UTF-8 encoding of scalar code point `cp` (already validated to be
/// in `0..0x10FFFF` and not a surrogate) into `out` at `dst` and returns the
/// number of bytes written (`1..4`). Port of `jsoncharutils::codepoint_to_utf8`
/// in `include/simdjson/generic/jsoncharutils.h` (lines 52-79) for the JS byte
/// pipeline. Callers guarantee `out` capacity at `dst +` returned length.
fn write_codepoint_utf8(
  out : FixedArray[Byte],
  dst : Int32,
  cp : UInt32,
) -> Int32 {
  if cp <= 0x7FU {
    out.unsafe_set(dst, cp.to_byte())
    1
  } else if cp <= 0x7FFU {
    out.unsafe_set(dst, ((cp >> 6) + 192U).to_byte())
    out.unsafe_set(dst + 1, ((cp & 63U) + 128U).to_byte())
    2
  } else if cp <= 0xFFFFU {
    out.unsafe_set(dst, ((cp >> 12) + 224U).to_byte())
    out.unsafe_set(dst + 1, (((cp >> 6) & 63U) + 128U).to_byte())
    out.unsafe_set(dst + 2, ((cp & 63U) + 128U).to_byte())
    3
  } else {
    out.unsafe_set(dst, ((cp >> 18) + 240U).to_byte())
    out.unsafe_set(dst + 1, (((cp >> 12) & 63U) + 128U).to_byte())
    out.unsafe_set(dst + 2, (((cp >> 6) & 63U) + 128U).to_byte())
    out.unsafe_set(dst + 3, ((cp & 63U) + 128U).to_byte())
    4
  }
}

///|
/// Decodes one escape sequence whose backslash is at view-relative `bs` on the
/// JS byte pipeline and writes UTF-8 bytes into `out` starting at `dst`. Uses
/// upstream `escape_map` and `handle_unicode_codepoint` (`allow_replacement =
/// false`) semantics from `src/generic/stage2/stringparsing.h`. Returns packed
/// `UInt64` `(next_pos << 32) | emitted` with view-relative `next_pos` and
/// `emitted` UTF-8 byte count (`1..4`) so no tuple is allocated per escape.
fn decode_escape_into(
  input : BytesView,
  bs : Int32,
  out : FixedArray[Byte],
  dst : Int32,
) -> UInt64 raise UnescapeError {
  let n = input.length()
  if n - bs <= 1 {
    raise UnescapeError::UnclosedString
  }
  let esc = input.unsafe_get(bs + 1)
  if esc == b'u' {
    let h = if n - bs >= 6 {
      hex4_bits(input, bs + 2)
    } else {
      hex4_truncated(input, bs + 2, n, bs)
    }
    if h > 0xFFFFU {
      raise UnescapeError::InvalidEscape(bs)
    }
    if h >= 0xD800U && h <= 0xDBFFU {
      if n - bs <= 6 {
        raise UnescapeError::UnclosedString
      }
      if input.unsafe_get(bs + 6) != b'\\' {
        raise UnescapeError::InvalidSurrogate(bs)
      }
      if n - bs <= 7 {
        raise UnescapeError::UnclosedString
      }
      if input.unsafe_get(bs + 7) != b'u' {
        raise UnescapeError::InvalidSurrogate(bs)
      }
      let h2 = if n - bs >= 12 {
        hex4_bits(input, bs + 8)
      } else {
        hex4_truncated(input, bs + 8, n, bs + 6)
      }
      if h2 > 0xFFFFU {
        raise UnescapeError::InvalidEscape(bs + 6)
      }
      if h2 < 0xDC00U || h2 > 0xDFFFU {
        raise UnescapeError::InvalidSurrogate(bs)
      }
      let cp = (((h - 0xD800U) << 10) | (h2 - 0xDC00U)) + 0x10000U
      let written = write_codepoint_utf8(out, dst, cp)
      return ((bs + 12).to_uint64() << 32) | written.to_uint64()
    }
    if h >= 0xDC00U && h <= 0xDFFFU {
      raise UnescapeError::InvalidSurrogate(bs)
    }
    let written = write_codepoint_utf8(out, dst, h)
    return ((bs + 6).to_uint64() << 32) | written.to_uint64()
  }
  let mapped = escape_map.unsafe_get(esc.to_int())
  if mapped == 0 {
    raise UnescapeError::InvalidEscape(bs)
  }
  out.unsafe_set(dst, mapped)
  ((bs + 2).to_uint64() << 32) | 1UL
}

///|
/// Maps an output byte index `target_out` back to the view-relative input byte
/// offset on the JS byte pipeline's `InvalidUtf8` error path. Escape sequences
/// always emit complete standalone UTF-8, so a malformed sequence starts on a
/// raw byte; defensive branches return the escape backslash if ever needed.
fn input_offset_of_output_byte(
  input : BytesView,
  content_start : Int32,
  close_quote : Int32,
  target_out : Int32,
) -> Int32 {
  let mut i = content_start
  let mut o = 0
  while i < close_quote {
    let b = input.unsafe_get(i)
    if b == b'\\' {
      let esc = input.unsafe_get(i + 1)
      if esc == b'u' {
        let h = hex4_bits(input, i + 2)
        if h >= 0xD800U && h <= 0xDBFFU {
          if target_out < o + 4 {
            return i
          }
          o += 4
          i += 12
        } else {
          let emitted = codepoint_utf8_len(h)
          if target_out < o + emitted {
            return i
          }
          o += emitted
          i += 6
        }
      } else {
        if target_out < o + 1 {
          return i
        }
        o += 1
        i += 2
      }
    } else {
      if o == target_out {
        return i
      }
      o += 1
      i += 1
    }
  }
  close_quote
}

///|
/// Finds the start byte index of the first malformed UTF-8 sequence in `view`
/// using the exact lead/continuation byte range rules of `core/encoding/utf8`
/// (`utf8_decode_into_utf16`). Used on the JS cold `InvalidUtf8` path after
/// `@utf8.decode` failed; returns sequence lead index (`0` fallback if called
/// on already-valid input).
fn find_malformed_utf8(view : BytesView) -> Int32 {
  let n = view.length()
  let mut i = 0
  while i < n {
    let b0 = view.unsafe_get(i).to_int()
    if b0 <= 0x7F {
      i += 1
      continue
    }
    if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 2 <= n {
        let b1 = view.unsafe_get(i + 1).to_int()
        if b1 >= 0x80 && b1 <= 0xBF {
          i += 2
          continue
        }
      }
      return i
    }
    if b0 >= 0xE0 && b0 <= 0xEF {
      if i + 3 <= n {
        let b1 = view.unsafe_get(i + 1).to_int()
        let b2 = view.unsafe_get(i + 2).to_int()
        let ok1 = if b0 == 0xE0 {
          b1 >= 0xA0 && b1 <= 0xBF
        } else if b0 == 0xED {
          b1 >= 0x80 && b1 <= 0x9F
        } else {
          b1 >= 0x80 && b1 <= 0xBF
        }
        if ok1 && b2 >= 0x80 && b2 <= 0xBF {
          i += 3
          continue
        }
      }
      return i
    }
    if b0 >= 0xF0 && b0 <= 0xF4 {
      if i + 4 <= n {
        let b1 = view.unsafe_get(i + 1).to_int()
        let b2 = view.unsafe_get(i + 2).to_int()
        let b3 = view.unsafe_get(i + 3).to_int()
        let ok1 = if b0 == 0xF0 {
          b1 >= 0x90 && b1 <= 0xBF
        } else if b0 == 0xF4 {
          b1 >= 0x80 && b1 <= 0x8F
        } else {
          b1 >= 0x80 && b1 <= 0xBF
        }
        if ok1 && b2 >= 0x80 && b2 <= 0xBF && b3 >= 0x80 && b3 <= 0xBF {
          i += 4
          continue
        }
      }
      return i
    }
    return i
  }
  0
}

///|
/// Finishes JS byte-pipeline `unescape` after unescaped closing quote at
/// view-relative `close_quote` with decoded UTF-8 bytes in `out[0..<out_len]`.
/// Checks trailing JSON whitespace first, then decodes once with `@utf8.decode`
/// (`ignore_bom=false` preserves U+FEFF like core `@json.parse`), mapping any
/// malformed UTF-8 sequence start back to view-relative input byte offset.
fn finish_unescape(
  input : BytesView,
  out : FixedArray[Byte],
  content_start : Int32,
  close_quote : Int32,
  out_len : Int32,
  simd : Bool,
) -> String raise UnescapeError {
  let t = skip_ws_dispatch(input, close_quote + 1, simd)
  if t != input.length() {
    raise UnescapeError::TrailingCharacters(t)
  }
  let bytes = out.unsafe_reinterpret_as_bytes()
  let view = bytes[:out_len]
  try @utf8.decode(view) catch {
    _ => {
      let bad_out = find_malformed_utf8(view)
      let input_off = input_offset_of_output_byte(
        input, content_start, close_quote, bad_out,
      )
      raise UnescapeError::InvalidUtf8(input_off)
    }
  } noraise {
    s => s
  }
}

///|
/// Scalar byte-pipeline `unescape` kernel for `js` (`simd` ignored on JS in
/// dispatch, so `simd` parameter here is the trailing-whitespace skip mode).
/// Decodes escapes into a pre-sized byte buffer and converts once via
/// `@utf8.decode` (native JS `TextDecoder`). Never reads outside `input`.
fn unescape_scalar(input : BytesView) -> String raise UnescapeError {
  let n = input.length()
  let open_pos = skip_whitespace_scalar(input, 0)
  if open_pos >= n || input.unsafe_get(open_pos) != b'"' {
    raise UnescapeError::NotStringLiteral
  }
  let content_start = open_pos + 1
  let out : FixedArray[Byte] = FixedArray::make(n - content_start, b'\x00')
  let mut pos = content_start
  let mut dst = 0
  while pos < n {
    let b = input.unsafe_get(pos)
    if b == b'"' {
      return finish_unescape(input, out, content_start, pos, dst, false)
    } else if b == b'\\' {
      let r = decode_escape_into(input, pos, out, dst)
      pos = (r >> 32).to_int()
      dst += (r & 0xFFFFFFFFUL).to_int()
    } else if b < b'\x20' {
      raise UnescapeError::InvalidControlChar(pos)
    } else {
      out.unsafe_set(dst, b)
      pos += 1
      dst += 1
    }
  }
  raise UnescapeError::UnclosedString
}
