///|
#derive(Eq, Debug)
priv enum ParseOutcome {
  OkRows(Array[Array[String]])
  ErrCsv(@csv.CsvError)
}

///|
/// Runs `@csv.parse` capturing errors into a comparable value.
fn run_parse(data : BytesView, delimiter : Byte, simd : Bool) -> ParseOutcome {
  try @csv.parse(data, delimiter~, simd~) catch {
    err => ErrCsv(err)
  } noraise {
    rows => OkRows(rows)
  }
}

///|
/// Runs core `encoding/csv` decode in `Variable` width mode returning `None` on `Malformed`.
fn run_core_variable(text : String, delimiter : Char) -> Array[Array[String]]? {
  try
    @core_csv.decode(text, delimiter~, fields_per_record=@core_csv.Variable)
  catch {
    _ => None
  } noraise {
    rows => Some(rows)
  }
}

///|
/// Asserts both `simd` modes raise exactly `expected` from `data`.
fn expect_parse_error(
  data : BytesView,
  delimiter : Byte,
  expected : @csv.CsvError,
) -> Unit raise {
  for simd in [false, true] {
    try @csv.parse(data, delimiter~, simd~) catch {
      err => assert_eq(err, expected)
    } noraise {
      _ => fail("expected CsvError")
    }
  }
}

///|
/// Concatenates two byte strings into a fresh owned `Bytes`.
fn concat_bytes(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  for i in 0..<a.length() {
    out[i] = a[i]
  }
  for i in 0..<b.length() {
    out[a.length() + i] = b[i]
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
test "parse RFC 4180 section 4 examples match expected cells and core" {
  let examples : Array[(Bytes, Array[Array[String]])] = [
    (b"aaa,bbb,ccc", [["aaa", "bbb", "ccc"]]),
    (
      b"aaa,bbb,ccc\r\nzzz,yyy,xxx\r\n",
      [["aaa", "bbb", "ccc"], ["zzz", "yyy", "xxx"]],
    ),
    (
      b"aaa,bbb,ccc\r\nzzz,yyy,xxx",
      [["aaa", "bbb", "ccc"], ["zzz", "yyy", "xxx"]],
    ),
    (b"aaa, bbb ,ccc", [["aaa", " bbb ", "ccc"]]),
    (b"\"aaa\",\"bbb\"", [["aaa", "bbb"]]),
    (b"\"aaa\",\"b,c\",ddd", [["aaa", "b,c", "ddd"]]),
    (b"\"aaa\",\"b\"\"b\",ccc", [["aaa", "b\"b", "ccc"]]),
    (b"\"aaa\",\"bb\r\nb\",\"ccc\"\r\n", [["aaa", "bb\r\nb", "ccc"]]),
    (b"\"aaa\",\"bb\nb\",\"ccc\"\n", [["aaa", "bb\nb", "ccc"]]),
    (b"\"\"\"\"", [["\""]]),
    (b"\"\"\"\"\"\",\"x\"", [["\"\"", "x"]]),
    (b"\"a\"\"b\"\"c\",d", [["a\"b\"c", "d"]]),
    (b"\"\r\n\",\"\n\"", [["\r\n", "\n"]]),
    (b"a,,c,\n", [["a", "", "c", ""]]),
    (b"\"\",\"\",\"\"", [["", "", ""]]),
    (
      b"\"field1,part\",\"field2\r\nline2\",\"field3\"\"q\"\nnext,\"last\",row",
      [["field1,part", "field2\r\nline2", "field3\"q"], ["next", "last", "row"]],
    ),
  ]
  for (bytes, expected) in examples {
    assert_eq(@csv.parse(bytes, simd=false), expected)
    assert_eq(@csv.parse(bytes, simd=true), expected)
    let text = @utf8.decode(bytes)
    let core_rows = @core_csv.decode(text, fields_per_record=@core_csv.Variable)
    assert_eq(core_rows, expected)
  }
}

///|
test "parse line endings, blank lines, empty input, and BOM match core" {
  let cases : Array[(Bytes, Array[Array[String]])] = [
    (b"", []),
    (b"\n", []),
    (b"\r\n", []),
    (b"\r\n\r\n\r\n\r\n", []),
    (b"\r", [["\r"]]),
    (b"a,b,c\n", [["a", "b", "c"]]),
    (b"a,b,c", [["a", "b", "c"]]),
    (b"a,b\r\nc,d\r\n", [["a", "b"], ["c", "d"]]),
    (b"a,b\rc,d\r\n", [["a", "b\rc", "d"]]),
    (b"a\r,b\n", [["a\r", "b"]]),
    (b"a,b,c\n\nd,e,f\n\n", [["a", "b", "c"], ["d", "e", "f"]]),
    (b"a,b\n\n", [["a", "b"]]),
    (b"\n\na\n", [["a"]]),
    (b"   \n", [["   "]]),
    (b"\"\"\n", [[""]]),
    (b",\n", [["", ""]]),
    (b",\r\n", [["", ""]]),
    (b",,", [["", "", ""]]),
    (b"a,", [["a", ""]]),
    (b"a,\n", [["a", ""]]),
    (b"\n,\n\n,\n\n", [["", ""], ["", ""]]),
    (b"\"a\"\"\"\r\n", [["a\""]]),
    (b"\"foo\"\"bar\"\r\n", [["foo\"bar"]]),
  ]
  for (bytes, expected) in cases {
    assert_eq(@csv.parse(bytes, simd=false), expected)
    assert_eq(@csv.parse(bytes, simd=true), expected)
    let text = @utf8.decode(bytes)
    assert_eq(
      @core_csv.decode(text, fields_per_record=@core_csv.Variable),
      expected,
    )
  }
  let bom = b"\xEF\xBB\xBFa,b\n"
  let bom_expected = [["\u{FEFF}a", "b"]]
  assert_eq(@csv.parse(bom), bom_expected)
  assert_eq(
    @core_csv.decode(@utf8.decode(bom), fields_per_record=@core_csv.Variable),
    bom_expected,
  )
  let upstream = b",\"foo\"\"bar,\","
  assert_eq(@csv.parse(upstream), [["", "foo\"bar,", ""]])
}

///|
test "parse Consistent vs Variable fields_per_record semantics vs core" {
  let uniform = b"a,b,c\n1,2,3\n4,5,6\n"
  let text_u = @utf8.decode(uniform)
  let expected_u = [["a", "b", "c"], ["1", "2", "3"], ["4", "5", "6"]]
  assert_eq(@csv.parse(uniform), expected_u)
  assert_eq(@core_csv.decode(text_u), expected_u) // default Consistent
  assert_eq(
    @core_csv.decode(text_u, fields_per_record=@core_csv.Consistent),
    expected_u,
  )
  let varying = b"a,b\n1,2,3\n"
  let text_v = @utf8.decode(varying)
  let core_var = @core_csv.decode(text_v, fields_per_record=@core_csv.Variable)
  assert_eq(@csv.parse(varying), [["a", "b"], ["1", "2", "3"]])
  assert_eq(core_var, [["a", "b"], ["1", "2", "3"]])
  assert_eq(@csv.parse(varying, simd=true), core_var)
  let consistent_accepted = try
    @core_csv.decode(text_v, fields_per_record=@core_csv.Consistent)
  catch {
    _ => false
  } noraise {
    _ => true
  }
  assert_true(!consistent_accepted)
}

///|
test "parse custom delimiters semicolon and tab match core" {
  let semi = b"a;b;c\r\n\"d;e\";\"f\"\"g\"\r\n"
  assert_eq(@csv.parse(semi, delimiter=b';'), [["a", "b", "c"], ["d;e", "f\"g"]])
  assert_eq(
    @csv.parse(semi, delimiter=b';', simd=false),
    @csv.parse(semi, delimiter=b';'),
  )
  assert_eq(
    @core_csv.decode(
      @utf8.decode(semi),
      delimiter=';',
      fields_per_record=@core_csv.Variable,
    ),
    @csv.parse(semi, delimiter=b';'),
  )
  let tab = b"a\t\"b\tc\"\n1\t2\n"
  assert_eq(@csv.parse(tab, delimiter=b'\t'), [["a", "b\tc"], ["1", "2"]])
  assert_eq(
    @core_csv.decode(
      @utf8.decode(tab),
      delimiter='\t',
      fields_per_record=@core_csv.Variable,
    ),
    @csv.parse(tab, delimiter=b'\t'),
  )
}

///|
test "parse Unicode and UTF-8 multibyte sequences across all 64-byte alignments" {
  for pad in 0..<130 {
    let prefix = String::make(pad, 'a')
    let text = "\{prefix},\"café,漢字,😀\"\"x\",z\r\n\"\u{00e9}\u{4e2d}\u{1F600}\",ok"
    let bytes = @utf8.encode(text)
    let expected = [[prefix, "café,漢字,😀\"x", "z"], ["é中😀", "ok"]]
    // Unaligned backing view with guard bytes before the view.
    let padded = concat_bytes(b"\xFF\xFE", bytes)
    let view = padded[2:padded.length()]
    assert_eq(@csv.parse(view, simd=false), expected)
    assert_eq(@csv.parse(view, simd=true), expected)
    assert_eq(
      @core_csv.decode(text, fields_per_record=@core_csv.Variable),
      expected,
    )
  }
}

///|
test "parse strict CsvError variants and exact view-relative offsets on short and SIMD inputs" {
  let small : Array[(Bytes, @csv.CsvError)] = [
    (b"\"", @csv.UnclosedQuote(0)),
    (b"\"abc", @csv.UnclosedQuote(0)),
    (b"a,\"bc", @csv.UnclosedQuote(2)),
    (b"\"a\"\n\"xyz", @csv.UnclosedQuote(4)),
    (b"\"\"\"", @csv.UnclosedQuote(0)),
    (b"\"a\"\"", @csv.UnclosedQuote(0)),
    (b"ab\"cd", @csv.InvalidQuote(2)),
    (b"a,\"b,c\",d\"e", @csv.InvalidQuote(9)),
    (b"\"a\"b,c", @csv.InvalidQuote(3)),
    (b"\"a\" ,b", @csv.InvalidQuote(3)),
    (b"\"a\"\r", @csv.InvalidQuote(3)),
    (b"\"a\"\rX", @csv.InvalidQuote(3)),
    (b"x,\"a\"z\n", @csv.InvalidQuote(5)),
    (b"\xff,a", @csv.InvalidUtf8(0)),
    (b"a,\xff", @csv.InvalidUtf8(2)),
    (b"\"a\xff\"", @csv.InvalidUtf8(2)),
    (b"\"\xe4\xb8\x80\xff\"", @csv.InvalidUtf8(4)),
    (b"\"\"\"a\xff\"", @csv.InvalidUtf8(4)),
    (b"\"\"\"\xe4\xb8\"", @csv.InvalidUtf8(3)),
  ]
  for (bytes, err) in small {
    expect_parse_error(bytes, b',', err)
  }
  // Prefix longer than 128 bytes forces the vector separator path on native/wasm.
  let mut prefix = b""
  for _ in 0..<30 {
    prefix = concat_bytes(prefix, b"x,y,z\n")
  }
  assert_eq(prefix.length(), 180)
  for (tail, base_err) in small {
    let combined = concat_bytes(prefix, tail)
    let expected = match base_err {
      UnclosedQuote(o) => @csv.UnclosedQuote(o + 180)
      InvalidQuote(o) => @csv.InvalidQuote(o + 180)
      InvalidUtf8(o) => @csv.InvalidUtf8(o + 180)
    }
    expect_parse_error(combined, b',', expected)
    // Unaligned view starting at byte 3 of a guarded buffer: offsets stay
    // view-relative, not backing-buffer offsets.
    let padded = concat_bytes(b"Q,\"\n", combined)
    let view = padded[4:padded.length()]
    expect_parse_error(view, b',', expected)
  }
}

///|
test "parse agrees with core Variable decode on 20000 arbitrary ASCII CSV inputs" {
  let alphabet = [b'"', b',', b'\n', b'\r', b'a', b'b', b' ', b'\t', b';']
  let mut state = 0xCAFEF00DD15EA5E5UL
  for trial in 0..<20000 {
    let (s1, w1) = sep_next_rand(state)
    let (s2, w2) = sep_next_rand(s1)
    state = s2
    let len = (w1 % 220UL).to_int()
    let delim_byte = if trial % 4 == 0 { b';' } else { b',' }
    let delim_char : Char = if delim_byte == b';' { ';' } else { ',' }
    let raw = Bytes::makei(len, i => {
      let pick = ((w2 >> (i % 32)) ^ (i.to_uint64() * 0x9E3779B1UL)) % 100UL
      if pick < 22 {
        b'"'
      } else if pick < 40 {
        delim_byte
      } else if pick < 50 {
        b'\n'
      } else if pick < 58 {
        b'\r'
      } else {
        alphabet[(i + (w1 % 7UL).to_int()) % alphabet.length()]
      }
    })
    let guard_prefix = (w1 % 13UL).to_int()
    let padded = concat_bytes(Bytes::make(guard_prefix, b'"'), raw)
    let view = padded[guard_prefix:padded.length()]
    let ours_scalar = run_parse(view, delim_byte, false)
    let ours_simd = run_parse(view, delim_byte, true)
    assert_eq(ours_scalar, ours_simd)
    assert_eq(run_parse(raw, delim_byte, true), ours_scalar)
    let text = @utf8.decode(raw)
    let core_res = run_core_variable(text, delim_char)
    match (ours_scalar, core_res) {
      (OkRows(rows), Some(core_rows)) => assert_eq(rows, core_rows)
      (ErrCsv(_), None) => ()
      _ =>
        fail(
          "accept/reject disagreement between parse and core Variable decode",
        )
    }
  }
}

///|
/// Appends UTF-8 bytes of `s` to `out` without deprecated `String::to_bytes`.
fn push_utf8(out : Array[Byte], s : String) -> Unit {
  for b in @utf8.encode(s) {
    out.push(b)
  }
}

///|
test "parse random generated valid CSV with UTF-8, escapes, blank lines, and line endings matches expected and core" {
  let pieces = [
    "a", "Z", "9", "é", "漢", "😀", " ", ",", ";", "\t", "\n", "\r", "\r\n",
    "\"", "\u{0}",
  ]
  let mut state = 0x8F1BBCDCB3E19B4DUL
  for trial in 0..<5000 {
    let (s1, w1) = sep_next_rand(state)
    state = s1
    let delim_byte : Byte = match trial % 3 {
      0 => b','
      1 => b';'
      _ => b'\t'
    }
    let delim_char : Char = match trial % 3 {
      0 => ','
      1 => ';'
      _ => '\t'
    }
    let delim_str = if delim_byte == b',' {
      ","
    } else if delim_byte == b';' {
      ";"
    } else {
      "\t"
    }
    let num_rows = (w1 % 6UL).to_int()
    let expected : Array[Array[String]] = []
    let buf : Array[Byte] = []
    for r in 0..<num_rows {
      let num_fields = ((w1 >> (r * 4)) % 5UL).to_int() + 1
      let record : Array[String] = []
      for f in 0..<num_fields {
        let mut value = ""
        let piece_count = ((w1 >> ((r * 3 + f) % 40)) % 5UL).to_int()
        for k in 0..<piece_count {
          let idx = ((w1 >> ((k * 5 + f * 2 + r) % 48)) %
          pieces.length().to_uint64()).to_int()
          value = value + pieces[idx]
        }
        record.push(value)
        if f > 0 {
          push_utf8(buf, delim_str)
        }
        // Quote empty fields so a one-field empty record never serializes as
        // a bare blank line (which CSV/core blank-line skipping omits).
        let needs_quote = value.is_empty() ||
          value.find(delim_str) is Some(_) ||
          value.find("\"") is Some(_) ||
          value.find("\n") is Some(_) ||
          value.find("\r") is Some(_) ||
          (
            value.length() > 0 &&
            (w1 + piece_count.to_uint64() + f.to_uint64() + r.to_uint64()) % 3UL ==
            0UL
          )
        if needs_quote {
          push_utf8(buf, "\"")
          // Escape every `"` by doubling it.
          for ch in value {
            if ch == '"' {
              push_utf8(buf, "\"\"")
            } else {
              push_utf8(buf, ch.to_string())
            }
          }
          push_utf8(buf, "\"")
        } else {
          push_utf8(buf, value)
        }
      }
      expected.push(record)
      // Random line ending per row and optional blank lines between records.
      push_utf8(buf, if (w1 >> (r % 30)) % 2UL == 0UL { "\n" } else { "\r\n" })
      let blanks = ((w1 >> (r * 2 + 1)) % 3UL).to_int()
      for _ in 0..<blanks {
        push_utf8(
          buf,
          if (w1 >> (r % 20)) % 2UL == 0UL {
            "\n"
          } else {
            "\r\n"
          },
        )
      }
    }
    // Randomly omit trailing record ending (and trailing blank lines).
    // Unquoted fields never end with CR or LF here, and quoted fields end with
    // `"`, so stripping trailing CR/LF removes only terminators and blank lines.
    let raw = if num_rows > 0 && trial % 2 == 0 {
      let mut cut = buf.length()
      while cut > 0 && (buf[cut - 1] == b'\n' || buf[cut - 1] == b'\r') {
        cut -= 1
      }
      Bytes::from_array(buf[:cut])
    } else {
      Bytes::from_array(buf)
    }
    let guard_off = (w1 % 15UL).to_int()
    let padded = concat_bytes(Bytes::make(guard_off + 2, b'"'), raw)
    let view = padded[guard_off + 2:padded.length()]
    assert_eq(@csv.parse(raw, delimiter=delim_byte, simd=false), expected)
    assert_eq(@csv.parse(raw, delimiter=delim_byte, simd=true), expected)
    assert_eq(@csv.parse(view, delimiter=delim_byte, simd=true), expected)
    assert_eq(@csv.parse(view, delimiter=delim_byte, simd=false), expected)
    let text = @utf8.decode(raw)
    let core_rows = @core_csv.decode(
      text,
      delimiter=delim_char,
      fields_per_record=@core_csv.Variable,
    )
    assert_eq(core_rows, expected)
  }
}
