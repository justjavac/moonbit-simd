///|
/// Strict RFC 4180 CSV decoding error raised by `parse`.
///
/// Every `Int32` payload is a view-relative byte offset: `0` is the first byte
/// of the `BytesView` passed to `parse`, regardless of its offset inside a
/// larger backing `Bytes`. Offsets measure bytes, never UTF-16 code units.
#derive(Eq, Debug)
pub(all) suberror CsvError {
  /// A quoted field whose opening `"` is at this view-relative byte offset did
  /// not reach a closing quote (or ended inside a trailing `""` escape pair).
  UnclosedQuote(Int32)
  /// Invalid quote placement at this view-relative byte offset: a `"` inside an
  /// unquoted field (offset of that `"`), or a byte after a closing quote that is
  /// neither `""`, `delimiter`, `\n`, `\r\n`, nor end of input (offset of that
  /// first unexpected byte after the closing quote, including a lone `\r`).
  InvalidQuote(Int32)
  /// Invalid UTF-8 inside a field: this is the view-relative byte offset of the
  /// first byte of the malformed UTF-8 sequence in the original input, even
  /// when the field required `""` unescaping before UTF-8 validation.
  InvalidUtf8(Int32)
}

///|
/// Finds the byte offset (relative to `view`) of the first malformed UTF-8
/// sequence start in `view`, or `None` when `view` is well-formed UTF-8. Matches
/// core `encoding/utf8`'s well-formed sequence rules (including overlong,
/// surrogate, and out-of-range exclusions) on the cold error path only.
fn first_invalid_utf8_offset(view : BytesView) -> Int32? {
  for bytes = view {
    match bytes {
      [] => break None
      [_..<=0x7F, .. rest] => continue rest
      [0xC2..<=0xDF, 0x80..<=0xBF, .. rest] => continue rest
      [0xE0, 0xA0..<=0xBF, 0x80..<=0xBF, .. rest]
      | [0xE1..<=0xEC, 0x80..<=0xBF, 0x80..<=0xBF, .. rest]
      | [0xED, 0x80..<=0x9F, 0x80..<=0xBF, .. rest]
      | [0xEE..<=0xEF, 0x80..<=0xBF, 0x80..<=0xBF, .. rest] => continue rest
      [0xF0, 0x90..<=0xBF, 0x80..<=0xBF, 0x80..<=0xBF, .. rest]
      | [0xF1..<=0xF3, 0x80..<=0xBF, 0x80..<=0xBF, 0x80..<=0xBF, .. rest]
      | [0xF4, 0x80..<=0x8F, 0x80..<=0xBF, 0x80..<=0xBF, .. rest] =>
        continue rest
      _ => break Some(bytes.start_offset() - view.start_offset())
    }
  }
}

///|
/// Decodes UTF-8 bytes `data[start:end]` (view-relative bounds) to an owned
/// `String` without stripping a BOM, mapping core UTF-8 errors to `InvalidUtf8`
/// with a view-relative offset in `data`.
#inline
fn decode_utf8_range(
  data : BytesView,
  start : Int32,
  end : Int32,
) -> String raise CsvError {
  @utf8.decode(data[start:end]) catch {
    _ => {
      let bad = first_invalid_utf8_offset(data[start:end]).unwrap_or(0)
      raise InvalidUtf8(start + bad)
    }
  }
}

///|
/// Validates and decodes one field occupying `data[start:end]` (terminator and
/// any `\r` of a trailing CRLF already excluded, `0 <= start <= end <= n`).
/// Unquoted fields reject any `"`; quoted fields require `data[start] == '"'` and
/// `data[end - 1] == '"'` with interior quotes only in adjacent `""` pairs, and
/// unescape `""` to `"` before UTF-8 decoding.
fn decode_field(
  data : BytesView,
  start : Int32,
  end : Int32,
) -> String raise CsvError {
  if start == end {
    return ""
  }
  if data[start] != b'"' {
    let bad_quote = find_quote_in_range(data, start, end)
    if bad_quote >= 0 {
      raise InvalidQuote(bad_quote)
    }
    return decode_utf8_range(data, start, end)
  }
  let mut i = start + 1
  let mut has_escape = false
  let mut closing = -1
  while i < end {
    if data[i] == b'"' {
      if i + 1 < end && data[i + 1] == b'"' {
        has_escape = true
        i += 2
      } else if i == end - 1 {
        closing = i
        break
      } else {
        raise InvalidQuote(i + 1)
      }
    } else {
      i += 1
    }
  }
  if closing < 0 {
    raise UnclosedQuote(start)
  }
  if !has_escape {
    return decode_utf8_range(data, start + 1, closing)
  }
  let buf = FixedArray::make(closing - start - 1, b'\x00')
  let mut src = start + 1
  let mut dst = 0
  while src < closing {
    let b = data[src]
    if b == b'"' {
      // Validation above proved src + 1 < closing and data[src + 1] == '"'
      // for every interior quote position visited along these transitions.
      buf.unsafe_set(dst, b'"')
      src += 2
    } else {
      buf.unsafe_set(dst, b)
      src += 1
    }
    dst += 1
  }
  let raw = buf.unsafe_reinterpret_as_bytes()
  let view = raw[:dst]
  @utf8.decode(view) catch {
    _ => {
      // Cold error path: map the unescaped byte index back to the original
      // field coordinate so offsets always refer to the caller's input view.
      let bad_out = first_invalid_utf8_offset(view).unwrap_or(0)
      let mut orig = start + 1
      let mut out_pos = 0
      while out_pos < bad_out {
        if data[orig] == b'"' {
          orig += 2
        } else {
          orig += 1
        }
        out_pos += 1
      }
      raise InvalidUtf8(orig)
    }
  }
}

///|
/// Finds the positions of unquoted separator bytes in `data`, matching upstream
/// `simdcsv` stage-1 `ParsedCsv.indexes` semantics.
///
/// # Result and separator contract
///
/// Returns a newly allocated ascending `Array[Int32]` of view-relative byte
/// positions (relative to `data`, never to the backing `Bytes`). Included
/// positions are exactly the unquoted `delimiter` bytes (default `,`) and
/// unquoted `\n` bytes themselves:
/// - A `\r` of an unquoted `\r\n` pair is not itself a separator unless
///   `delimiter` is `\r`; the `\n` that follows it is reported either way.
///   A lone `\r` is ordinary data unless `delimiter` is `\r`.
/// - `\r` and `\n` inside quoted regions are not separators.
/// - `"` toggles quote parity. An escaped pair `""` inside a quoted field toggles
///   parity twice and therefore leaves every following delimiter and newline
///   masked identically to a non-escaping state machine.
/// - Unquoted positions outside quotes are reported as byte offsets, never
///   materialized slices or field strings.
///
/// This is an unvalidated structural bitmask pass, just like upstream's stage 1:
/// a stray quote in the middle of an unquoted field (such as `ab"cd,ef`) still
/// toggles parity. Use `parse` when strict RFC 4180 quote placement must be
/// enforced. `delimiter` must not be `'"'` (aborts otherwise); `b'\n'`, `b'\r'`,
/// `b'\t'`, `b';'`, and all other byte values are accepted.
///
/// # Backends and SIMD dispatch
///
/// - `simd=false`: pure scalar byte-by-byte state machine on every backend.
/// - `simd=true` on `native` and `wasm`: for views of at least 128 bytes, four
///   16-byte `V128` loads per 64-byte block form `UInt64` masks, shift-fold
///   prefix XOR computes quote parity without carry-less multiply, and a
///   64-byte block loop followed by a parity-carrying scalar tail flattens
///   bits with `ctz`. Views shorter than 128 bytes use the scalar pass.
/// - `simd=true` on `wasm-gc` and `js`: scalar pass on all lengths.
///
/// Reads only bytes inside `data` (no padded buffer or trailing over-read is
/// required) and supports unaligned views. Mutates no input and retains no alias
/// to `data` in the returned array.
///
/// ```mbt check
/// test {
///   let data = b",\"foo\"\"bar,\","
///   assert_eq(@csv.find_separators(data), [0, 12])
///   assert_eq(@csv.find_separators(data, simd=false), [0, 12])
/// }
/// ```
pub fn find_separators(
  data : BytesView,
  delimiter~ : Byte = b',',
  simd~ : Bool = true,
) -> Array[Int32] {
  if delimiter == b'"' {
    abort("csv: delimiter must not be a double quote")
  }
  separators_select(data, delimiter, simd)
}

///|
/// Parses RFC 4180 CSV bytes from `data` into rows of owned `String` fields.
///
/// # Grammar and line endings
///
/// Fields are separated by `delimiter` (default `,`) and records by `\n` or
/// `\r\n` outside quoted fields. The single `\r` immediately preceding an
/// unquoted `\n` terminator belongs to the line ending and is excluded from the
/// field; a lone `\r` not followed by `\n` (including `\r` before `delimiter`)
/// is ordinary unquoted field data. Inside quoted fields, `\r`, `\n`, and `\r\n`
/// are preserved verbatim and `""` unescapes to one `"`. Spaces and tabs are
/// ordinary field data and are never trimmed. Only `\n` and `\r\n` outside
/// quotes end a record.
///
/// Matching core `moonbitlang/core/encoding/csv` `decode` with
/// `fields_per_record=Variable` (and default `lazy_quotes=false`,
/// `trim_leading_space=false`, no `comment`):
/// - `b""` returns `[]`.
/// - A final record without a trailing newline is included (`b"a,b"` ->
///   `[[ "a", "b" ]]`); a trailing newline does not add an extra row
///   (`b"a,b\n"` and `b"a,b\r\n"` -> `[["a", "b"]]`).
/// - Blank lines at the start of a record (`\n` or `\r\n` with nothing before
///   them) are skipped (`b"\n"` -> `[]`, `b"a,b\n\n"` -> `[["a", "b"]]`), whereas
///   `b",\n"` or `b"\"\"\n"` is a one- or two-field record of empty strings.
/// - A trailing delimiter before EOF or newline produces a trailing empty
///   field (`b"a,"` -> `[["a", ""]]`, `b"a,\n"` -> `[["a", ""]]`).
/// - On all inputs accepted by both functions, cells are identical to core
///   `decode(..., fields_per_record=Variable)` (including BOM kept as U+FEFF).
///
/// Unlike core `decode`, `parse` does not enforce equal column counts across
/// rows; callers needing fixed widths can check `row.length()` on the result.
///
/// # Validation and errors (`raise CsvError`)
///
/// `parse` runs the stage-1 separator index pass and then strictly validates
/// each field slice, so malformed quote parity can never hide an error:
/// - `UnclosedQuote(pos)`: opening `"` at view-relative byte `pos` has no closing
///   quote (`b"a,\"bc"` -> `UnclosedQuote(2)`).
/// - `InvalidQuote(pos)`: `"` inside an unquoted field (`pos` of that `"`), or
///   unexpected byte after a closing quote (`pos` of that byte), e.g.
///   `b"\"a\"x"` -> `InvalidQuote(3)`, `b"ab\"c"` -> `InvalidQuote(2)`.
/// - `InvalidUtf8(pos)`: malformed UTF-8 in a field; `pos` is the view-relative
///   byte offset of the malformed sequence's first byte in the original input.
///
/// Aborts if `delimiter` is `'"'`, `'\n'`, or `'\r'`. `delimiter` may be any
/// other byte, including `b';'` and `b'\t'`.
///
/// # Backends, SIMD, and ownership
///
/// `simd` has the same meaning and threshold as `find_separators`: `simd=true`
/// uses 64-byte `V128` bitmask scanning for views of at least 128 bytes on
/// `native` and `wasm`, and pure scalar scanning below 128 bytes and on
/// `wasm-gc` and `js`; `simd=false` always uses pure scalar scanning. Input is a
/// borrowed zero-copy `BytesView` and is never mutated. Returned outer and inner
/// arrays are freshly allocated and every `String` is independently owned.
///
/// ```mbt check
/// test {
///   let rows = @csv.parse(b"\"a,b\",\"c\"\"d\"\r\nx,y\n")
///   assert_eq(rows, [["a,b", "c\"d"], ["x", "y"]])
///   assert_eq(@csv.parse(b""), [])
/// }
/// ```
pub fn parse(
  data : BytesView,
  delimiter~ : Byte = b',',
  simd~ : Bool = true,
) -> Array[Array[String]] raise CsvError {
  if delimiter == b'"' || delimiter == b'\n' || delimiter == b'\r' {
    abort("csv: delimiter must not be '\"', '\\n', or '\\r'")
  }
  let seps = separators_select(data, delimiter, simd)
  let sep_count = seps.length()
  let n = data.length()
  let rows : Array[Array[String]] = Array(capacity=(sep_count / 8).max(4))
  let mut pos = 0
  let mut k = 0
  // Invariant at each outer iteration: every preceding field slice validated,
  // so it contained an even number of quotes and parity at `pos` is outside
  // quotes. Any unquoted `\n` at `pos` (or `pos + 1`) is therefore seps[k].
  while pos < n {
    let first = data[pos]
    if first == b'\n' {
      k += 1
      pos += 1
      continue
    }
    if first == b'\r' && pos + 1 < n && data[pos + 1] == b'\n' {
      k += 1
      pos += 2
      continue
    }
    let record : Array[String] = []
    let mut field_start = pos
    let mut row_done = false
    while !row_done {
      if k >= sep_count {
        record.push(decode_field(data, field_start, n))
        rows.push(record)
        pos = n
        row_done = true
      } else {
        let sep = seps[k]
        k += 1
        if data[sep] == b'\n' {
          let mut field_end = sep
          if field_end > field_start && data[field_end - 1] == b'\r' {
            field_end -= 1
          }
          record.push(decode_field(data, field_start, field_end))
          rows.push(record)
          pos = sep + 1
          row_done = true
        } else {
          record.push(decode_field(data, field_start, sep))
          field_start = sep + 1
        }
      }
    }
  }
  rows
}
