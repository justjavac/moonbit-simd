///|
/// Reinterprets a `UninitializedArray[UInt16]` buffer as a `FixedArray[UInt16]`
/// without copying. Exact same-element-type compiler identity used by
/// `core/builtin/stringbuilder_buffer.mbt` (`unsafe_uint16_buffer_as_fixedarray`).
/// Callers must only read indices that have already been written.
#cfg(not(target="js"))
fn u16_uninit_as_fixed(
  buffer : UninitializedArray[UInt16],
) -> FixedArray[UInt16] = "%identity"

///|
/// Transfers ownership of a freshly allocated exact-length `FixedArray[UInt16]`
/// to a new `String` of UTF-16 code units. Compiler intrinsic used by
/// `core/encoding/utf8` (`decode_nonjs.mbt`) and `core/builtin/to_string.mbt`.
/// `buffer` must be freshly owned, never retained or mutated afterwards, and
/// fully initialized over its entire length.
#cfg(not(target="js"))
fn u16_fixed_to_string(buffer : FixedArray[UInt16]) -> String = "%string.unsafe_from_uint16_fixedarray"

///|
#inline(never)
fn raise_u64_unescape(e : UnescapeError) -> UInt64 raise UnescapeError {
  raise e
}

///|
#inline(never)
fn raise_str_unescape(e : UnescapeError) -> String raise UnescapeError {
  raise e
}

///|
/// Decodes one escape at view-relative backslash `bs` into UTF-16 code units in
/// `out` starting at element `dst` (non-JS direct-UTF-16 pipeline).
///
/// Escape rules match upstream `stringparsing.h` `escape_map` and
/// `handle_unicode_codepoint` (`allow_replacement=false`) and core `@json.parse`
/// strict surrogate rejection: simple escapes write 1 code unit (`escape_map`),
/// non-surrogate `\uXXXX` writes 1 `UInt16` code unit directly, and a surrogate
/// pair `\uHHHH\uLLLL` writes its two `UInt16` code units (`hi` and `lo` are
/// already the exact UTF-16 lead and trail surrogates!) and consumes 12 bytes.
///
/// Returns packed `UInt64` `(next_pos << 32) | emitted_u16_units` (`next_pos`
/// view-relative, `emitted` in `1..2`) — never a heap tuple. Error offsets are
/// view-relative and identical to the JS byte pipeline and `ref_unescape`.
/// Error raising is isolated in `#inline(never)` helpers to keep the hot loop's
/// stack frame small. Callers guarantee `out` capacity via the `dst <= pos - content_start`
/// invariant (each step emits `<=` consumed input bytes: `1 <= 2`, `1 <= 6`,
/// `2 <= 12`).
fn decode_escape_u16(
  input : BytesView,
  bs : Int32,
  out : FixedArray[UInt16],
  dst : Int32,
) -> UInt64 raise UnescapeError {
  let n = input.length()
  if n - bs <= 1 {
    return raise_u64_unescape(UnescapeError::UnclosedString)
  }
  let esc = input.unsafe_get(bs + 1)
  if esc != b'u' {
    let mapped = escape_map.unsafe_get(esc.to_int())
    if mapped == 0 {
      return raise_u64_unescape(UnescapeError::InvalidEscape(bs))
    }
    out.unsafe_set(dst, mapped.to_uint16())
    return ((bs + 2).to_uint64() << 32) | 1UL
  }
  let h = if n - bs >= 6 {
    hex4_bits(input, bs + 2)
  } else {
    hex4_truncated(input, bs + 2, n, bs)
  }
  if h > 0xFFFFU {
    return raise_u64_unescape(UnescapeError::InvalidEscape(bs))
  }
  if h >= 0xD800U && h <= 0xDBFFU {
    if n - bs <= 6 {
      return raise_u64_unescape(UnescapeError::UnclosedString)
    }
    if input.unsafe_get(bs + 6) != b'\\' {
      return raise_u64_unescape(UnescapeError::InvalidSurrogate(bs))
    }
    if n - bs <= 7 {
      return raise_u64_unescape(UnescapeError::UnclosedString)
    }
    if input.unsafe_get(bs + 7) != b'u' {
      return raise_u64_unescape(UnescapeError::InvalidSurrogate(bs))
    }
    let h2 = if n - bs >= 12 {
      hex4_bits(input, bs + 8)
    } else {
      hex4_truncated(input, bs + 8, n, bs + 6)
    }
    if h2 > 0xFFFFU {
      return raise_u64_unescape(UnescapeError::InvalidEscape(bs + 6))
    }
    if h2 < 0xDC00U || h2 > 0xDFFFU {
      return raise_u64_unescape(UnescapeError::InvalidSurrogate(bs))
    }
    out.unsafe_set(dst, h.to_uint16())
    out.unsafe_set(dst + 1, h2.to_uint16())
    return ((bs + 12).to_uint64() << 32) | 2UL
  }
  if h >= 0xDC00U && h <= 0xDFFFU {
    return raise_u64_unescape(UnescapeError::InvalidSurrogate(bs))
  }
  out.unsafe_set(dst, h.to_uint16())
  ((bs + 6).to_uint64() << 32) | 1UL
}

///|
/// Decodes one raw non-ASCII UTF-8 sequence at view-relative `pos`
/// (`input[pos] >= 0x80`) into 1 or 2 UTF-16 code units in `out` at `dst`.
///
/// Validates lead and continuation ranges exactly per Unicode / `core/utf8`
/// (`C2..DF` + `80..BF`; `E0` + `A0..BF` / `ED` + `80..9F` / other `E1..EC,EE..EF` +
/// `80..BF` + `80..BF`; `F0` + `90..BF` / `F4` + `80..8F` / other `F1..F3` + three
/// `80..BF`). Continuation bytes (`0x80..0xBF`) can never be `"` (`0x22`), `\`
/// (`0x5C`), or `< 0x20` control bytes, so a valid sequence never crosses the
/// closing quote or an escape; bounds `idx + need <= input.length()` keep every
/// `unsafe_get` inside the view. Writes 1 `UInt16` for 2- and 3-byte sequences
/// and 2 `UInt16` code units for 4-byte astral sequences.
///
/// Returns packed `UInt64`: high 32 bits = view-relative next input position,
/// bit `31` of low word = malformed flag (`0` valid), bits `0..2` = UTF-16 code
/// units written (`1` or `2`). On malformed input writes a `0xFFFD` placeholder
/// (never used in the returned `String` because `bad_pos` aborts at close) and
/// advances input by `1` byte so scanning still finds the real closing quote and
/// all left-to-right content errors with exact positions.
fn decode_raw_utf8_u16(
  input : BytesView,
  pos : Int32,
  out : FixedArray[UInt16],
  dst : Int32,
) -> UInt64 {
  let n = input.length()
  let source = input.data()
  let base = input.start_offset()
  let p = base + pos
  let b0 = source.unsafe_get(p).to_int()
  if b0 >= 0xC2 && b0 <= 0xDF {
    if pos + 2 <= n {
      let b1 = source.unsafe_get(p + 1).to_int()
      if b1 >= 0x80 && b1 <= 0xBF {
        out.unsafe_set(dst, (((b0 & 0x1F) << 6) | (b1 & 0x3F)).to_uint16())
        return ((pos + 2).to_uint64() << 32) | 1UL
      }
    }
  } else if b0 >= 0xE0 && b0 <= 0xEF {
    if pos + 3 <= n {
      let b1 = source.unsafe_get(p + 1).to_int()
      let b2 = source.unsafe_get(p + 2).to_int()
      let ok1 = if b0 == 0xE0 {
        b1 >= 0xA0 && b1 <= 0xBF
      } else if b0 == 0xED {
        b1 >= 0x80 && b1 <= 0x9F
      } else {
        b1 >= 0x80 && b1 <= 0xBF
      }
      if ok1 && b2 >= 0x80 && b2 <= 0xBF {
        let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
        out.unsafe_set(dst, cp.to_uint16())
        return ((pos + 3).to_uint64() << 32) | 1UL
      }
    }
  } else if b0 >= 0xF0 && b0 <= 0xF4 {
    if pos + 4 <= n {
      let b1 = source.unsafe_get(p + 1).to_int()
      let b2 = source.unsafe_get(p + 2).to_int()
      let b3 = source.unsafe_get(p + 3).to_int()
      let ok1 = if b0 == 0xF0 {
        b1 >= 0x90 && b1 <= 0xBF
      } else if b0 == 0xF4 {
        b1 >= 0x80 && b1 <= 0x8F
      } else {
        b1 >= 0x80 && b1 <= 0xBF
      }
      if ok1 && b2 >= 0x80 && b2 <= 0xBF && b3 >= 0x80 && b3 <= 0xBF {
        let cp = ((b0 & 0x07) << 18) |
          ((b1 & 0x3F) << 12) |
          ((b2 & 0x3F) << 6) |
          (b3 & 0x3F)
        let c = cp - 0x10000
        out.unsafe_set(dst, (0xD800 + (c >> 10)).to_uint16())
        out.unsafe_set(dst + 1, (0xDC00 + (c & 0x3FF)).to_uint16())
        return ((pos + 4).to_uint64() << 32) | 2UL
      }
    }
  }
  out.unsafe_set(dst, 0xFFFD)
  ((pos + 1).to_uint64() << 32) | 0x80000001UL
}

///|
/// Finishes non-JS direct-UTF-16 `unescape` after unescaped closing quote at
/// view-relative `close_quote` with `out[0..<out_len]` UTF-16 code units written
/// into `src_uninit` (viewed as `out` by caller).
///
/// Error order matches the documented contract: trailing non-whitespace bytes
/// raise `TrailingCharacters(t)` first; then recorded first malformed UTF-8
/// input offset (`bad_pos >= 0`) raises `InvalidUtf8(bad_pos)`; otherwise copies
/// the `out_len` initialized `UInt16` code units once into a fresh exact-size
/// `UninitializedArray[UInt16]` via `UninitializedArray::make_and_blit`
/// (`%fixedarray.make_with_blit` native block copy) and wraps it with
/// `u16_fixed_to_string` (the same `StringBuilder::to_string` mechanism core
/// uses). Returned `String` has independent storage; nothing is retained.
fn finish_unescape_u16(
  input : BytesView,
  src_uninit : UninitializedArray[UInt16],
  out_len : Int32,
  bad_pos : Int32,
  close_quote : Int32,
  simd : Bool,
) -> String raise UnescapeError {
  let t = skip_ws_dispatch(input, close_quote + 1, simd)
  if t != input.length() {
    return raise_str_unescape(UnescapeError::TrailingCharacters(t))
  }
  if bad_pos >= 0 {
    return raise_str_unescape(UnescapeError::InvalidUtf8(bad_pos))
  }
  let dst_uninit = UninitializedArray::make_and_blit(
    src_uninit,
    allocate_len=out_len,
    len=out_len,
  )
  u16_fixed_to_string(u16_uninit_as_fixed(dst_uninit))
}

///|
/// Scalar direct-UTF-16 `unescape` kernel for `native`, `wasm`, and `wasm-gc`
/// (`simd=false` path on `native`/`wasm`, and all `simd` values on `wasm-gc`).
///
/// Uses one `UninitializedArray[UInt16]` buffer of capacity `input.length() -
/// content_start` UTF-16 code units (always an upper bound: plain ASCII byte
/// 1->1, 2- and 3-byte UTF-8 2/3->1, 4-byte UTF-8 4->2, `\uXXXX` 6->1, surrogate
/// pair 12->2, simple escape 2->1 code units). No intermediate byte buffer and
/// no UTF-8 re-decode pass — output `String` is assembled directly in UTF-16.
/// Calls `decode_escape_u16`, `decode_raw_utf8_u16`, and `finish_unescape_u16`
/// shared with `unescape_simd` so `simd=true` and `simd=false` produce identical
/// results and identical errors at identical offsets.
fn unescape_u16_scalar(input : BytesView) -> String raise UnescapeError {
  let n = input.length()
  let source = input.data()
  let base = input.start_offset()
  let open_pos = skip_whitespace_scalar(input, 0)
  if open_pos >= n || source.unsafe_get(base + open_pos) != b'"' {
    return raise_str_unescape(UnescapeError::NotStringLiteral)
  }
  let content_start = open_pos + 1
  let src_uninit : UninitializedArray[UInt16] = UninitializedArray::make(
    n - content_start,
  )
  let out = u16_uninit_as_fixed(src_uninit)
  let mut pos = content_start
  let mut dst = 0
  let mut bad_pos = -1
  while pos < n {
    let b = source.unsafe_get(base + pos)
    if b == b'"' {
      return finish_unescape_u16(input, src_uninit, dst, bad_pos, pos, false)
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
