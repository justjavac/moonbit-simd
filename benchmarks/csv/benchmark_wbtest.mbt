///|
/// Holds one prepared benchmark view and its pre-decoded `StringView` twin.
/// `<size>` in case names is `view.length()` (exact input bytes per timed call)
/// and `<param>` is `offset` (`view.start_offset()`, either `0` or `1`).
priv struct Workload {
  name : String
  view : BytesView
  text_view : StringView
  offset : Int32
}

///|
/// Appends UTF-8 encoding of `s` to byte accumulator `out`.
fn push_text(out : Array[Byte], s : String) -> Unit {
  for b in @core_utf8.encode(s) {
    out.push(b)
  }
}

///|
/// Builds a deterministic mixed quoted/unquoted corpus ending at whole rows.
fn build_mixed_csv(target : Int32, crlf : Bool, with_utf8 : Bool) -> Bytes {
  let out : Array[Byte] = []
  let ending = if crlf { "\r\n" } else { "\n" }
  let mut i = 0
  while out.length() < target {
    let id = (i * 2654435).to_string()
    let mode = i % 4
    if mode == 0 {
      push_text(out, "user\{id},100\{i % 97},plain,text,\{id}\{ending}")
    } else if mode == 1 {
      push_text(
        out,
        "user\{id},\"quoted,\{i}\",\"say \"\"hi\"\"\",bulk,\{ending}",
      )
    } else if mode == 2 && with_utf8 {
      push_text(
        out,
        "café\{id},\"été,\{i}\",\"naïve\"\"q\"\"\",mix,\{id}\{ending}",
      )
    } else {
      push_text(
        out,
        "item_\{i},plain_\{i},\"field,with,commas\",\{i},end\{ending}",
      )
    }
    i += 1
  }
  Bytes::from_array(out)
}

///|
/// Builds an unquoted-only corpus (no quotes or embedded delimiters) to `target` bytes.
fn build_unquoted_csv(target : Int32) -> Bytes {
  let out : Array[Byte] = []
  let mut i = 0
  while out.length() < target {
    push_text(
      out,
      "alpha\{i},beta\{i % 100},gamma-\{i},delta_1,42\{i % 60},zeta\n",
    )
    i += 1
  }
  Bytes::from_array(out)
}

///|
/// Builds a quoted-heavy corpus (all fields quoted, embedded commas and `""`).
fn build_quoted_csv(target : Int32) -> Bytes {
  let out : Array[Byte] = []
  let mut i = 0
  while out.length() < target {
    push_text(
      out,
      "\"row \{i}\",\"alpha,beta,\{i}\",\"say \"\"hello, \{i}\"\"\",\"\"\"\",\"x,\{i},y\"\n",
    )
    i += 1
  }
  Bytes::from_array(out)
}

///|
/// Builds the short small-table corpus (CRLF line endings, quoted commas).
fn build_short_csv() -> Bytes {
  let out : Array[Byte] = []
  push_text(
    out, "id,name,val\r\n1,Ada,\"x,y\"\r\n2,Bob,z\r\n3,Cy,\"a\"\"b\"\r\n",
  )
  Bytes::from_array(out)
}

///|
/// Materializes independent offset-0 and offset-1 views for each corpus.
/// Offset-1 buffers prepend a sentinel byte outside the view so unaligned
/// views are genuinely tested. Both views share identical CSV content, and
/// each `StringView` is decoded once from that exact view outside timing.
fn workloads() -> Array[Workload] {
  let corpora : Array[(String, Bytes)] = [
    ("csv-short", build_short_csv()),
    ("csv-4k", build_mixed_csv(4096, false, true)),
    ("csv-unquoted-4k", build_unquoted_csv(4096)),
    ("csv-quoted-4k", build_quoted_csv(4096)),
    ("csv-64k", build_mixed_csv(65536, true, false)),
    ("csv-1m", build_mixed_csv(1048576, false, true)),
  ]
  let result : Array[Workload] = []
  for (name, raw) in corpora {
    let len = raw.length()
    let aligned = raw
    let text0 = try! @core_utf8.decode(aligned)
    result.push({
      name,
      view: aligned[:],
      text_view: text0[:],
      offset: aligned[:].start_offset(),
    })
    let padded = Bytes::makei(len + 2, i => {
      if i == 0 || i == len + 1 {
        b'Q' // Guard sentinel outside the view.
      } else {
        raw[i - 1]
      }
    })
    let view1 = padded[1:len + 1]
    let text1 = try! @core_utf8.decode(view1)
    result.push({
      name,
      view: view1,
      text_view: text1[:],
      offset: view1.start_offset(),
    })
  }
  result
}

///|
/// Independent byte-by-byte scalar quote/delimiter state machine for
/// `separators:reference` and pre-timing verification. Does not call `@csv`:
/// reads each byte with checked `BytesView[i]`, toggles a local `in_quote`
/// boolean on `"`, appends `i` to a plain growing `Array[Int32]` when `!in_quote`
/// and `b` is `delimiter` (`b','`) or `\n`, and returns that array.
fn reference_separators(data : BytesView) -> Array[Int32] {
  let out : Array[Int32] = []
  let mut in_quote = false
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i]
    if b == b'"' {
      in_quote = !in_quote
    } else if !in_quote && (b == b',' || b == b'\n') {
      out.push(i)
    }
  }
  out
}

///|
/// Independent direct cursor state machine used only to compute `expected_rows`
/// for pre-timing and non-bench adapter verification (never timed). Assumes
/// verified well-formed input with no blank lines and LF or CRLF record endings.
fn reference_parse(data : BytesView) -> Array[Array[String]] {
  let rows : Array[Array[String]] = []
  let mut row : Array[String] = []
  let mut field : Array[Byte] = []
  let mut i = 0
  let n = data.length()
  let mut done = false
  while !done {
    if i >= n {
      done = true
      break
    }
    // Skip nothing: benchmark corpora contain no blank lines. Parse one field.
    field = []
    if data[i] == b'"' {
      i += 1
      while i < n {
        let b = data[i]
        if b == b'"' {
          if i + 1 < n && data[i + 1] == b'"' {
            field.push(b'"')
            i += 2
          } else {
            i += 1
            break
          }
        } else {
          field.push(b)
          i += 1
        }
      }
    } else {
      while i < n && data[i] != b',' && data[i] != b'\n' && data[i] != b'\r' {
        field.push(data[i])
        i += 1
      }
    }
    row.push(try! @core_utf8.decode(Bytes::from_array(field)))
    if i >= n {
      rows.push(row)
      done = true
    } else if data[i] == b',' {
      i += 1
      if i >= n {
        row.push("")
        rows.push(row)
        done = true
      }
    } else if data[i] == b'\r' {
      // CRLF record terminator.
      i += 2
      rows.push(row)
      row = []
      if i >= n {
        done = true
      }
    } else {
      i += 1
      rows.push(row)
      row = []
      if i >= n {
        done = true
      }
    }
  }
  rows
}

///|
/// Builds `(implementation, run)` closures for `parse` workloads:
/// - `own-scalar`: `@csv.parse(view, simd=false)` on borrowed `BytesView`
/// - `own-simd`: `@csv.parse(view, simd=true)` on borrowed `BytesView`
/// - `core`: `@core_csv.decode(text_view, fields_per_record=@core_csv.Variable)`
///   wrapped in `try!` on pre-decoded `StringView` (no text conversion timed).
fn parse_adapters(
  item : Workload,
) -> Array[(String, () -> Array[Array[String]] raise)] {
  let view = item.view
  let text_view = item.text_view
  [
    ("own-scalar", () => @csv.parse(view, simd=false)),
    ("own-simd", () => @csv.parse(view, simd=true)),
    (
      "core",
      () => {
        try! @core_csv.decode(text_view, fields_per_record=@core_csv.Variable)
      },
    ),
  ]
}

///|
/// Builds `(implementation, run)` closures for `separators` workloads using
/// default comma delimiter: `own-scalar`, `own-simd`, and independent `reference`.
fn sep_adapters(item : Workload) -> Array[(String, () -> Array[Int32])] {
  let view = item.view
  [
    ("own-scalar", () => @csv.find_separators(view, simd=false)),
    ("own-simd", () => @csv.find_separators(view, simd=true)),
    ("reference", () => reference_separators(view)),
  ]
}

///|
test "csv benchmark adapters agree on benchmark workloads" {
  let items = workloads()
  assert_eq(items.length(), 12)
  for item in items {
    let expected_rows = reference_parse(item.view)
    assert_true(expected_rows.length() > 0)
    for (_, run) in parse_adapters(item) {
      assert_eq(run(), expected_rows)
    }
    // Also confirm core's default Consistent width mode agrees on these uniform corpora.
    let core_consistent = @core_csv.decode(item.text_view)
    assert_eq(core_consistent, expected_rows)
    let expected_seps = reference_separators(item.view)
    for (_, run) in sep_adapters(item) {
      assert_eq(run(), expected_seps)
    }
    // Views at offset 0 and offset 1 carry identical bytes and offsets 0 vs 1.
    assert_eq(item.offset, item.view.start_offset())
  }
}

///|
test "bench csv parse and separators against core and scalar reference" (
  bench : @bench.T,
) {
  let reversed = @env.get_env_var("CSV_BENCHMARK_REVERSE") == Some("1")
  for item in workloads() {
    // parse workloads: labels own-scalar, own-simd, core.
    let expected_rows = reference_parse(item.view)
    let parse_cases = parse_adapters(item)
    for i = 0; i < parse_cases.length(); i = i + 1 {
      let (implementation, run) = parse_cases[if reversed {
          parse_cases.length() - i - 1
        } else {
          i
        }]
      assert_eq(run(), expected_rows)
      let name = "parse-\{item.name}:\{implementation}:\{item.view.length()}:\{item.offset}"
      bench.bench(name~, () => bench.keep(try! run()))
    }
    // separators workloads: labels own-scalar, own-simd, reference.
    let expected_seps = reference_separators(item.view)
    let sep_cases = sep_adapters(item)
    for i = 0; i < sep_cases.length(); i = i + 1 {
      let (implementation, run) = sep_cases[if reversed {
          sep_cases.length() - i - 1
        } else {
          i
        }]
      assert_eq(run(), expected_seps)
      let name = "separators-\{item.name}:\{implementation}:\{item.view.length()}:\{item.offset}"
      bench.bench(name~, () => bench.keep(run()))
    }
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
