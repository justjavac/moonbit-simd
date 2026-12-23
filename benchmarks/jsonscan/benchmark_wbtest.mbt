///|
/// Prepared `structural_positions` workload. `size` is the view byte length
/// (`view.length()`, computed once) shared by all three labels of this workload.
/// `param` is the view's byte offset into its backing `Bytes` (`0` or `1`).
priv struct StructWorkload {
  /// Workload name prefix used in case names.
  name : String
  /// Prepared view passed to every implementation without conversion.
  view : BytesView
  /// Input bytes read per timed call (`view.length()`).
  size : Int32
  /// View byte offset into its backing `Bytes` (`view.start_offset()`).
  param : Int32
}

///|
/// Prepared `skip_whitespace` workload on pure ASCII data.
/// `bytes_view` and `string_view` hold the exact same ASCII characters (JSON
/// whitespace run optionally followed by a non-whitespace suffix token) starting
/// at byte offset `param` / UTF-16 code-unit offset `param` respectively.
/// `size` is `bytes_view.length()` (= `string_view.length()` on pure ASCII) and
/// `<param>` is `param` (`0` or `1`).
priv struct WsWorkload {
  /// Workload name prefix used in case names.
  name : String
  /// Native `BytesView` input for `own-scalar` and `own-simd`.
  bytes_view : BytesView
  /// Prebuilt `StringView` input for `core` (`StringView::trim_start`).
  string_view : StringView
  /// View length in bytes (= code units on these pure ASCII views).
  size : Int32
  /// View byte / code-unit offset in backing store (`0` or `1`).
  param : Int32
}

///|
/// Prepared `unescape` workload: `bytes_view` and `string_view` contain the exact
/// same JSON string literal token (surrounding quotes included, optional leading
/// JSON whitespace inside token views omitted — views start at the opening `"`),
/// starting at byte offset `param` in `bytes_view` and at UTF-16 code-unit offset
/// `param` in `string_view`. `size` is `bytes_view.length()` (UTF-8 literal byte
/// length, used identically in all three case names). On non-ASCII literals such
/// as `unesc-unicode-16k`, `string_view.length()` (UTF-16 code units) differs from
/// `size`, which is intentional and documented.
priv struct UnescapeWorkload {
  /// Workload name prefix used in case names.
  name : String
  /// Native `BytesView` literal input for `own-scalar` and `own-simd`.
  bytes_view : BytesView
  /// Prebuilt `StringView` literal input for `core` (`@core_json.parse`).
  string_view : StringView
  /// UTF-8 byte length of the literal view (`bytes_view.length()`).
  size : Int32
  /// View byte offset in `bytes_view` (and matching ASCII guard char offset in
  /// backing `String` for `string_view`), either `0` or `1`.
  param : Int32
}

///|
/// Literal fragment pairing raw JSON source bytes with the exact same source
/// text as a `String` (identical for ASCII text and `\` escapes; explicit `text`
/// for multi-byte UTF-8 characters so both buffers are built without conversion
/// inside timed callbacks).
priv struct LitFragment {
  /// Raw literal source bytes for this fragment.
  bytes : Bytes
  /// Identical literal source text (`String`) for `core`'s `StringView`.
  text : String
}

///|
/// Concatenates `Bytes` slices at setup time into one freshly owned `Bytes`.
fn cat_bytes(parts : Array[Bytes]) -> Bytes {
  let mut total = 0
  for p in parts {
    total += p.length()
  }
  let out : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  let mut pos = 0
  for p in parts {
    for i in 0..<p.length() {
      out[pos + i] = p[i]
    }
    pos += p.length()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Copies `src` into `dst` starting at `pos` and returns `pos + src.length()`.
/// Callers guarantee destination capacity at setup time.
fn write_at(dst : FixedArray[Byte], pos : Int32, src : Bytes) -> Int32 {
  for i in 0..<src.length() {
    dst[pos + i] = src[i]
  }
  pos + src.length()
}

///|
/// Converts pure ASCII `Bytes` to a `String` one character at a time (setup only).
fn ascii_bytes_to_string(b : Bytes) -> String {
  let sb = StringBuilder(capacity=b.length())
  for i in 0..<b.length() {
    sb.write_char(b[i].to_char())
  }
  sb.to_string()
}

///|
/// Builds an ASCII literal fragment from `b` (both fields hold the same ASCII text).
fn ascii_frag(b : Bytes) -> LitFragment {
  { bytes: b, text: ascii_bytes_to_string(b), }
}

///|
/// Wraps `inner` with quotes `outer_open..outer_close` and pads the remainder
/// with JSON spaces outside strings to exactly `target` bytes.
fn build_struct_bytes(
  target : Int32,
  outer_open : Bytes,
  outer_close : Bytes,
  records : Array[Bytes],
  sep : Bytes,
) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(target, b' ')
  let mut pos = write_at(arr, 0, outer_open)
  let mut i = 0
  while i < 1000000 {
    let rec = records[i % records.length()]
    let sep_len = if i > 0 { sep.length() } else { 0 }
    if pos + sep_len + rec.length() + outer_close.length() > target {
      break
    }
    if i > 0 {
      pos = write_at(arr, pos, sep)
    }
    pos = write_at(arr, pos, rec)
    i += 1
  }
  let _ = write_at(arr, pos, outer_close)
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Places `content` into a fresh backing `Bytes` at byte offset `param` (with
/// `0xAA` guard bytes outside the view on both sides) and slices the view so
/// `view.length() == content.length()` and `view.start_offset() == param`.
fn view_with_guard(content : Bytes, param : Int32) -> BytesView {
  let n = content.length()
  let total = param + n + 8
  let buf = Bytes::makei(total, i => {
    if i < param || i >= param + n {
      0xAA
    } else {
      content[i - param]
    }
  })
  buf[param:param + n]
}

///|
/// Builds the five deterministic `structural` workloads (`<size>` = `view.length()`
/// in bytes, `<param>` = view byte offset `0` or `1`). All strings are closed and
/// all corpora are ASCII so `reference` and `structural_positions` agree exactly.
fn structural_workloads() -> Array[StructWorkload] {
  let q : Bytes = b"\""
  let bs : Bytes = b"\\"
  let esc_q = cat_bytes([bs, q])
  let esc_bs = cat_bytes([bs, bs])
  let compact_rec = b"{\"id\":123,\"k\":\"a,b:{c}[d]\",\"arr\":[1,2,3],\"ok\":true}"
  let pretty_rec = cat_bytes([
    b"{\n    ", q, b"key", q, b": ", q, b"text {a}, [b]: c", q, b",\n    ", q, b"arr",
    q, b": [\n      1,\n      2\n    ]\n  }",
  ])
  let str_esc_rec = cat_bytes([
    q, b"k", q, b":", q, b"prefix", esc_q, b"mid", esc_bs, b"{}[]:,", esc_q, esc_q,
    b"end", q,
  ])
  let mix_rec1 = b"{\"a\":[1,2,3,4,5],\"b\":{\"c\":\"hello, world\",\"d\":null}}"
  let mix_rec2_clean = cat_bytes([
    q, b"key", q, b":", q, b"str with ", esc_q, b" quote and ", esc_bs, b" slash",
    q,
  ])
  let mix_rec3 = b"{\"n\":-12.5e3,\"arr\":[true,false,null,{\"x\":1}]}"
  let mix_rec4 = b"[10,20,30,{\"deep\":[{\"leaf\":\"v\"}]}]"
  let out1 = build_struct_bytes(4096, b"[", b"]", [compact_rec], b",")
  let out2 = build_struct_bytes(65536, b"[\n  ", b"\n]", [pretty_rec], b",\n  ")
  let out3 = build_struct_bytes(
    65536,
    b"[",
    b"]",
    [str_esc_rec, mix_rec1],
    b",",
  )
  let out4 = build_struct_bytes(
    1048576,
    b"[\n  ",
    b"\n]",
    [mix_rec1, mix_rec2_clean, mix_rec3, mix_rec4],
    b",\n  ",
  )
  let out5 = build_struct_bytes(
    65536,
    b"[",
    b"]",
    [mix_rec4, compact_rec],
    b",",
  )
  [
    {
      name: "struct-compact-4k",
      view: view_with_guard(out1, 0),
      size: out1.length(),
      param: 0,
    },
    {
      name: "struct-pretty-64k",
      view: view_with_guard(out2, 0),
      size: out2.length(),
      param: 0,
    },
    {
      name: "struct-strings-64k",
      view: view_with_guard(out3, 0),
      size: out3.length(),
      param: 0,
    },
    {
      name: "struct-1m",
      view: view_with_guard(out4, 0),
      size: out4.length(),
      param: 0,
    },
    {
      name: "struct-offset1-64k",
      view: view_with_guard(out5, 1),
      size: out5.length(),
      param: 1,
    },
  ]
}

///|
/// Builds an ASCII buffer of `ws_len` JSON whitespace bytes (cycling
/// `ws` pattern) followed by `suffix` (or nothing when `suffix` is empty) and
/// returns matching `BytesView` at byte offset `param` and `StringView` at
/// code-unit offset `param`. Pure ASCII guarantees byte length == code-unit length.
fn make_ws_workload(
  name : String,
  ws_len : Int32,
  pattern : Bytes,
  suffix : Bytes,
  param : Int32,
) -> WsWorkload {
  let raw_len = ws_len + suffix.length()
  let content = Bytes::makei(raw_len, i => {
    if i < ws_len {
      pattern[i % pattern.length()]
    } else {
      suffix[i - ws_len]
    }
  })
  let bv = view_with_guard(content, param)
  // Backing String has `param` ASCII 'q' guard characters before the view text.
  let sb = StringBuilder(capacity=param + raw_len)
  for _ in 0..<param {
    sb.write_char('q')
  }
  for i in 0..<raw_len {
    sb.write_char(content[i].to_char())
  }
  let full_str = sb.to_string()
  let sv = full_str[param:full_str.length()]
  { name, bytes_view: bv, string_view: sv, size: bv.length(), param, }
}

///|
/// Four `skip-ws` workloads: two pure-whitespace views scanned to the end and
/// two long/short whitespace runs followed by `{"a":1}` testing early-stop `ctz`.
/// All are pure ASCII, so `<size>` equals both byte length and UTF-16 length.
fn ws_workloads() -> Array[WsWorkload] {
  let mixed_ws = b" \t\n\r"
  [
    make_ws_workload("ws-pure-spaces-512", 512, b" ", b"", 0),
    make_ws_workload("ws-pure-mixed-64k", 65536, mixed_ws, b"", 1),
    make_ws_workload("ws-early-12", 12, mixed_ws, b"{\"a\":1}", 1),
    make_ws_workload("ws-early-4k", 4096, mixed_ws, b"{\"a\":1}", 1),
  ]
}

///|
/// Builds one exact-size JSON string literal token (`"..."`) whose inner content
/// cycles `frags` and tops up with plain `'a'` to `inner_target` bytes, returning
/// matching `BytesView` (at byte offset `param`) and `StringView` (at code-unit
/// offset `param`) of the identical literal text.
fn make_unescape_workload(
  name : String,
  inner_target : Int32,
  frags : Array[LitFragment],
  param : Int32,
) -> UnescapeWorkload {
  let lit_len = inner_target + 2
  let buf : FixedArray[Byte] = FixedArray::make(lit_len, b'a')
  buf[0] = b'"'
  buf[inner_target + 1] = b'"'
  let sb = StringBuilder(capacity=lit_len * 2)
  sb.write_char('"')
  let inner_end = inner_target + 1
  let mut pos = 1
  let mut idx = 0
  while idx < 1000000 {
    let f = frags[idx % frags.length()]
    if pos + f.bytes.length() > inner_end {
      break
    }
    pos = write_at(buf, pos, f.bytes)
    sb.write_string(f.text)
    idx += 1
  }
  while pos < inner_end {
    buf[pos] = b'a'
    sb.write_char('a')
    pos += 1
  }
  sb.write_char('"')
  let content = buf.unsafe_reinterpret_as_bytes()
  let bv = view_with_guard(content, param)
  // `string_view` starts at `param` UTF-16 code units inside backing String.
  let guard_str = "q".repeat(param)
  let full_str = guard_str + sb.to_string()
  let sv = full_str[param:full_str.length()]
  { name, bytes_view: bv, string_view: sv, size: bv.length(), param, }
}

///|
/// Six `unescape` workloads: short plain (~32B), mixed escapes (~4 KiB), pure
/// ASCII bulk (64 KiB), frequent escapes (~every 16 chars, 64 KiB), Unicode-heavy
/// raw UTF-8 + `\uXXXX` (16 KiB UTF-8 bytes), and surrogate-pair heavy (16 KiB).
fn unescape_workloads() -> Array[UnescapeWorkload] {
  let f_word = ascii_frag(b"alpha beta ")
  let f_q = ascii_frag(b"\\\"") // `\"`
  let f_bs = ascii_frag(b"\\\\") // `\\`
  let f_n = ascii_frag(b"\\n") // `\n`
  let f_u41 = ascii_frag(b"\\u0041") // `\u0041`
  let f_uE9 = ascii_frag(b"\\u00E9") // `\u00E9`
  let mixed_esc_frags = [
    f_word, f_q, f_word, f_bs, f_word, f_n, f_word, f_u41, f_uE9,
  ]
  let f_ascii_word = ascii_frag(
    b"the quick brown fox jumps over lazy dog 0123456789 ",
  )
  let freq_frags = [
    f_ascii_word,
    f_n,
    ascii_frag(b"abcdefghijklmno"),
    f_q,
    ascii_frag(b"abcdefghijklmno"),
    f_u41,
  ]
  let u_word = ascii_frag(b"Unicode words ")
  let u_e9_raw : LitFragment = { bytes: b"\xC3\xA9", text: "é", }
  let u_shi_raw : LitFragment = { bytes: b"\xE4\xB8\x96", text: "世", }
  let u_smile_raw : LitFragment = { bytes: b"\xF0\x9F\x98\x80", text: "😀", }
  let uni_frags = [
    u_word,
    u_e9_raw,
    u_shi_raw,
    f_uE9,
    ascii_frag(b"\\u4E16"),
    u_smile_raw,
    ascii_frag(b"\\u03B1\\u03B2"),
    f_word,
  ]
  let sur_frags = [
    ascii_frag(b"\\uD83D\\uDE00"),
    ascii_frag(b"\\uD83D\\uDE01"),
    ascii_frag(b"\\ud83d\\ude00"),
    ascii_frag(b"\\u4E16\\u754C"),
    ascii_frag(b"ab"),
    ascii_frag(b"\\uD834\\uDD1E"),
  ]
  [
    make_unescape_workload(
      "unesc-short-plain-32",
      30,
      [ascii_frag(b"hello world 0123456789 ")],
      0,
    ),
    make_unescape_workload("unesc-mixed-4k", 4094, mixed_esc_frags, 1),
    make_unescape_workload(
      "unesc-ascii-64k",
      65534,
      [
        ascii_frag(
          b"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ",
        ),
      ],
      0,
    ),
    make_unescape_workload("unesc-freq-esc-64k", 65534, freq_frags, 1),
    make_unescape_workload("unesc-unicode-16k", 16382, uni_frags, 1),
    make_unescape_workload("unesc-surrogate-16k", 16382, sur_frags, 0),
  ]
}

///|
/// Independent scalar byte-by-byte `in_string`/`escaped` state machine for the
/// `reference` structural label. Does not call `@jsonscan`. Returns the array
/// of view-relative structural byte offsets (`reference` contract for
/// `structural_positions`).
fn ref_structural_positions(data : BytesView) -> Array[Int32] {
  let out : Array[Int32] = []
  let n = data.length()
  let mut in_string = false
  let mut escaped = false
  for i in 0..<n {
    let b = data[i]
    if in_string {
      if escaped {
        escaped = false
      } else if b == b'\\' {
        escaped = true
      } else if b == b'"' {
        in_string = false
      }
    } else if b == b'"' {
      in_string = true
    } else {
      match b {
        b'{' | b'}' | b'[' | b']' | b':' | b',' => out.push(i)
        _ => ()
      }
    }
  }
  out
}

///|
/// Non-raising adapter for `@jsonscan.structural_positions` on pre-verified
/// closed-string benchmark views. Calls public API with given `simd` value.
fn own_structural(view : BytesView, simd : Bool) -> Array[Int32] {
  try! @jsonscan.structural_positions(view, simd~)
}

///|
/// `core` whitespace skip adapter on prepared `StringView`:
/// `let trimmed = view.trim_start(chars=" \t\n\r")` then returns
/// `view.length() - trimmed.length()` (skipped UTF-16 code units = skipped bytes
/// on our pure ASCII `skip-ws` inputs). `trim_start` returns a subview with no
/// `String` allocation.
fn core_trim_ws_skip(view : StringView) -> Int32 {
  let trimmed = view.trim_start(chars=" \t\n\r")
  view.length() - trimmed.length()
}

///|
/// `core` unescape adapter: calls `@core_json.parse(view_str)` inside `try!` and
/// pattern matches `Json::String(s)` returning `s`. Parses the full JSON string
/// token into a `Json` value via core's parser and extracts the decoded `String`.
fn core_unescape(text : StringView) -> String {
  let parsed = try! @core_json.parse(text)
  match parsed {
    @core_json.Json::String(s) => s
    _ => abort("expected JSON string literal")
  }
}

///|
/// Non-raising adapter for `@jsonscan.unescape` on pre-verified literal views.
fn own_unescape(view : BytesView, simd : Bool) -> String {
  try! @jsonscan.unescape(view, simd~)
}

///|
/// Independent scalar `skip_whitespace` reference used only to compute expected
/// results before timing (not a timed label).
fn ref_ws_count(view : BytesView) -> Int32 {
  let n = view.length()
  let mut i = 0
  while i < n {
    let b = view[i]
    if b == b' ' || b == b'\t' || b == b'\n' || b == b'\r' {
      i += 1
    } else {
      break
    }
  }
  i
}

///|
/// Ordered index lookup supporting `JSONSCAN_BENCHMARK_REVERSE=1` without ever
/// changing case names.
fn ordered_index(i : Int32, n : Int32, reversed : Bool) -> Int32 {
  if reversed {
    n - i - 1
  } else {
    i
  }
}

///|
/// Returns `true` iff `s` is a non-empty string view of ASCII decimal digits.
fn is_decimal_ascii(s : StringView) -> Bool {
  let n = s.length()
  if n == 0 {
    return false
  }
  for i in 0..<n {
    let u = s.unsafe_get(i).to_int()
    if u < 48 || u > 57 {
      return false
    }
  }
  true
}

///|
/// Adapter tuples per group (`(label, run)` closures). All closures return a
/// concrete non-tuple value (`Array[Int32]`, `Int32`, or `String`).
fn structural_cases(w : StructWorkload) -> Array[(String, () -> Array[Int32])] {
  [
    ("own-scalar", () => own_structural(w.view, false)),
    ("own-simd", () => own_structural(w.view, true)),
    ("reference", () => ref_structural_positions(w.view)),
  ]
}

///|
/// Adapter closures for `skip-ws` workloads (`own-scalar`, `own-simd`, `core`).
fn ws_cases(w : WsWorkload) -> Array[(String, () -> Int32)] {
  [
    ("own-scalar", () => @jsonscan.skip_whitespace(w.bytes_view, simd=false)),
    ("own-simd", () => @jsonscan.skip_whitespace(w.bytes_view, simd=true)),
    ("core", () => core_trim_ws_skip(w.string_view)),
  ]
}

///|
/// Adapter closures for `unescape` workloads (`own-scalar`, `own-simd`, `core`).
fn unescape_cases(w : UnescapeWorkload) -> Array[(String, () -> String)] {
  [
    ("own-scalar", () => own_unescape(w.bytes_view, false)),
    ("own-simd", () => own_unescape(w.bytes_view, true)),
    ("core", () => core_unescape(w.string_view)),
  ]
}

///|
/// Verifies adapter equivalence on every workload and exact case-name inventory
/// (`45` unique `<workload>:<label>:<size>:<param>` names, 4 colon parts,
/// decimal `<size>` = view length and `<param>` = view offset identical across
/// all three labels of a workload). Runs outside timing and in a normal `test`.
fn verify_all_adapters_and_inventory() -> Int32 raise {
  let names : Array[String] = []
  let mut checks = 0
  for w in structural_workloads() {
    assert_true(w.view.start_offset() == w.param)
    assert_eq(w.view.length(), w.size)
    let expected = ref_structural_positions(w.view)
    let cases = structural_cases(w)
    assert_eq(cases.length(), 3)
    assert_eq(cases[0].0, "own-scalar")
    assert_eq(cases[1].0, "own-simd")
    assert_eq(cases[2].0, "reference")
    for (label, run) in cases {
      assert_eq(run(), expected)
      names.push("\{w.name}:\{label}:\{w.size}:\{w.param}")
      checks += 1
    }
  }
  for w in ws_workloads() {
    assert_true(w.bytes_view.start_offset() == w.param)
    assert_true(w.string_view.start_offset() == w.param)
    assert_eq(w.bytes_view.length(), w.size)
    assert_eq(w.string_view.length(), w.size)
    let expected = ref_ws_count(w.bytes_view)
    let cases = ws_cases(w)
    assert_eq(cases.length(), 3)
    assert_eq(cases[0].0, "own-scalar")
    assert_eq(cases[1].0, "own-simd")
    assert_eq(cases[2].0, "core")
    for (label, run) in cases {
      assert_eq(run(), expected)
      names.push("\{w.name}:\{label}:\{w.size}:\{w.param}")
      checks += 1
    }
  }
  for w in unescape_workloads() {
    assert_true(w.bytes_view.start_offset() == w.param)
    assert_true(w.string_view.start_offset() == w.param)
    assert_eq(w.bytes_view.length(), w.size)
    let expected = core_unescape(w.string_view)
    let cases = unescape_cases(w)
    assert_eq(cases.length(), 3)
    assert_eq(cases[0].0, "own-scalar")
    assert_eq(cases[1].0, "own-simd")
    assert_eq(cases[2].0, "core")
    for (label, run) in cases {
      assert_eq(run(), expected)
      names.push("\{w.name}:\{label}:\{w.size}:\{w.param}")
      checks += 1
    }
  }
  assert_eq(names.length(), 45)
  assert_eq(checks, 45)
  for i in 0..<names.length() {
    let name = names[i]
    assert_eq(name.split(":").count(), 4)
    let parts : Array[StringView] = []
    for p in name.split(":") {
      parts.push(p)
    }
    assert_eq(parts.length(), 4)
    assert_true(is_decimal_ascii(parts[2]))
    assert_true(is_decimal_ascii(parts[3]))
    for j in (i + 1)..<names.length() {
      assert_true(name != names[j])
    }
  }
  checks
}

///|
test "jsonscan benchmark adapters agree on all workloads and inventory is exact" {
  assert_eq(verify_all_adapters_and_inventory(), 45)
  let labels : Array[String] = ["own-scalar", "own-simd", "reference"]
  for i in 0..<labels.length() {
    assert_eq(ordered_index(i, labels.length(), false), i)
    assert_eq(ordered_index(i, labels.length(), true), labels.length() - i - 1)
  }
}

///|
test "bench jsonscan public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("JSONSCAN_BENCHMARK_REVERSE") == Some("1")
  let _ = verify_all_adapters_and_inventory()
  for w in structural_workloads() {
    let expected = ref_structural_positions(w.view)
    let cases = structural_cases(w)
    for i in 0..<cases.length() {
      let (label, run) = cases[ordered_index(i, cases.length(), reversed)]
      assert_eq(run(), expected)
      bench.bench(name="\{w.name}:\{label}:\{w.size}:\{w.param}", () => {
        bench.keep(run())
      })
    }
  }
  for w in ws_workloads() {
    let expected = ref_ws_count(w.bytes_view)
    let cases = ws_cases(w)
    for i in 0..<cases.length() {
      let (label, run) = cases[ordered_index(i, cases.length(), reversed)]
      assert_eq(run(), expected)
      bench.bench(name="\{w.name}:\{label}:\{w.size}:\{w.param}", () => {
        bench.keep(run())
      })
    }
  }
  for w in unescape_workloads() {
    let expected = core_unescape(w.string_view)
    let cases = unescape_cases(w)
    for i in 0..<cases.length() {
      let (label, run) = cases[ordered_index(i, cases.length(), reversed)]
      assert_eq(run(), expected)
      bench.bench(name="\{w.name}:\{label}:\{w.size}:\{w.param}", () => {
        bench.keep(run())
      })
    }
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
