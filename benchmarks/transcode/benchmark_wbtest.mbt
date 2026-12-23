///|
/// Workload case naming contract:
/// `<workload>:<implementation>:<size>:<param>` with four colon-separated fields.
/// - `<workload>`: descriptive workload label (no colons), unique per prepared
///   workload row so all 60 case names per backend are unique.
/// - `<implementation>`: `"own-scalar"`, `"own-simd"`, or `"core"`.
/// - `<size>`: input `BytesView` byte length `view.length()` (computed once per
///   workload outside timing and identical across all 3 implementation labels).
///   It is the number of input bytes read per call (UTF-8 bytes for `u8-to-u16`,
///   UTF-16LE bytes for `u16-to-u8`, `validate-16le`, and `u16-utf8-len`).
/// - `<param>`: view byte offset within its backing `Bytes` allocation (`0` or
///   `1`), equal to `view.start_offset()` for views sliced from index `offset`.
///   Views at `<param>=1` are unaligned by one byte relative to `<param>=0`.

///|
/// Builds exact `target` UTF-8 bytes by repeating whole `pattern` bytes and
/// padding any remainder with ASCII `pad_byte` (keeps UTF-8 well-formed).
/// Runs outside timed callbacks only.
fn repeat_u8_exact(pattern : Bytes, target : Int32, pad_byte : Byte) -> Bytes {
  let buf = FixedArray::make(target, pad_byte)
  let plen = pattern.length()
  let mut pos = 0
  while pos + plen <= target {
    for i in 0..<plen {
      buf[pos + i] = pattern[i]
    }
    pos += plen
  }
  buf.unsafe_reinterpret_as_bytes()
}

///|
/// Builds exact even `target` UTF-16LE bytes by repeating whole `pattern`
/// (which must have even length and end at a code point boundary) and padding
/// any remainder with whole ASCII `'A'` code units (`0x41 0x00`). Outside timing.
fn repeat_u16_exact(pattern : Bytes, target : Int32) -> Bytes {
  let buf = FixedArray::make(target, b'\x00')
  let plen = pattern.length()
  let mut pos = 0
  while pos + plen <= target {
    for i in 0..<plen {
      buf[pos + i] = pattern[i]
    }
    pos += plen
  }
  while pos + 2 <= target {
    buf[pos] = b'\x41'
    buf[pos + 1] = b'\x00'
    pos += 2
  }
  buf.unsafe_reinterpret_as_bytes()
}

///|
/// Wraps `data` in a fresh guarded backing `Bytes` so the returned `BytesView`
/// has `view.length() == data.length()` and view byte offset `offset` inside the
/// backing allocation (`view.start_offset() == offset`, either `0` or `1`).
/// Bytes before and after the view are sentinel `0xEE` guards. Outside timing.
fn guarded_view(data : Bytes, offset : Int32) -> BytesView {
  let size = data.length()
  let backing = FixedArray::make(offset + size + 8, b'\xEE')
  for i in 0..<size {
    backing[offset + i] = data[i]
  }
  let b = backing.unsafe_reinterpret_as_bytes()
  b[offset:offset + size]
}

///|
/// `core` adapter for `u8-to-u16`: no direct core UTF-8-bytes -> UTF-16LE-bytes
/// function exists, so this composes `core/encoding/utf8.decode` (allocating an
/// intermediate `String`, `ignore_bom=false`) with `core/encoding/utf16.encode`
/// (`bom=false`, `endianness=Little`). Both allocations and both conversions
/// execute inside the timed callback. Inputs are valid UTF-8 so `try!` never fails.
fn core_u8_to_u16(view : BytesView) -> Bytes {
  let s = try! @core_utf8.decode(view, ignore_bom=false)
  @core_utf16.encode(s, bom=false, endianness=@core_utf16.Little)
}

///|
/// `core` adapter for `u16-to-u8`: composes `core/encoding/utf16.decode`
/// (`ignore_bom=false`, `endianness=Little`, allocating `String`) with
/// `core/encoding/utf8.encode` (`bom=false`, allocating `Bytes`). Both run
/// inside the timed callback. Inputs are valid UTF-16LE so `try!` never fails.
fn core_u16_to_u8(view : BytesView) -> Bytes {
  let s = try! @core_utf16.decode(
    view,
    ignore_bom=false,
    endianness=@core_utf16.Little,
  )
  @core_utf8.encode(s, bom=false)
}

///|
/// `core` adapter for `validate-16le`: core has no non-allocating public UTF-16
/// validator, so this decodes via `core/encoding/utf16.decode` (allocating
/// `String` on success) inside `try` and returns whether decode succeeded.
fn core_valid_u16(view : BytesView) -> Bool {
  try
    @core_utf16.decode(view, ignore_bom=false, endianness=@core_utf16.Little)
  catch {
    _ => false
  } noraise {
    _ => true
  }
}

///|
/// `core` adapter for `u16-utf8-len`: core has no length-only UTF-16LE -> UTF-8
/// API, so this performs full `core/utf16.decode` + `core/utf8.encode`
/// allocations and returns the resulting UTF-8 `Bytes.length()` inside timing.
fn core_u16_utf8_len(view : BytesView) -> Int32 {
  core_u16_to_u8(view).length()
}

///|
/// `own-scalar` adapter for `u8-to-u16` (`simd=false`).
fn own_u8_to_u16(view : BytesView, simd : Bool) -> Bytes {
  try! @transcode.utf8_to_utf16le(view, simd~)
}

///|
/// `own-scalar` / `own-simd` adapter for `u16-to-u8` (`simd=false` or `true`).
fn own_u16_to_u8(view : BytesView, simd : Bool) -> Bytes {
  try! @transcode.utf16le_to_utf8(view, simd~)
}

///|
/// `own-scalar` / `own-simd` adapter for `u16-utf8-len` (`Int32` result).
fn own_u16_len(view : BytesView, simd : Bool) -> Int32 {
  try! @transcode.utf8_length_from_utf16le(view, simd~)
}

///|
/// Builds the six `u8-to-u16` workloads (label, view, `<param>`, expected UTF-16LE `Bytes`).
/// Prepared UTF-16LE expectations come from `core/encoding/utf16.encode` of the
/// decoded text (computed outside timing).
fn u8_workloads() -> Array[(String, BytesView, Int32, Bytes)] {
  let ascii_pat = b"The quick brown fox jumps over the lazy dog 0123456789 abcdefghijklmnop\n"
  let latin_pat = @core_utf8.encode("éüñ", bom=false)
  let cjk_pat = @core_utf8.encode("漢字中文", bom=false)
  let emoji_pat = @core_utf8.encode("😀🚀🎉🌍ab", bom=false)
  let mix_pat = @core_utf8.encode(
    "Hello, world! Café naïve résumé — 中文测试漢字 — Γειά σου Κόσμε — Привет мир — 😀🌍🚀🎉 end of line.\n",
    bom=false,
  )
  let specs : Array[(String, Bytes, Int32)] = [
    ("u8-to-u16-ascii-4k", repeat_u8_exact(ascii_pat, 4096, b' '), 0),
    ("u8-to-u16-latin-4k", repeat_u8_exact(latin_pat, 4096, b'x'), 1),
    ("u8-to-u16-cjk-4k", repeat_u8_exact(cjk_pat, 4096, b'x'), 0),
    ("u8-to-u16-emoji-4k", repeat_u8_exact(emoji_pat, 4096, b' '), 0),
    ("u8-to-u16-mixed-64k", repeat_u8_exact(mix_pat, 65536, b' '), 1),
    ("u8-to-u16-ascii-1m", repeat_u8_exact(ascii_pat, 1048576, b' '), 0),
  ]
  let out : Array[(String, BytesView, Int32, Bytes)] = []
  for (name, data, param) in specs {
    let view = guarded_view(data, param)
    let expected = @core_utf16.encode(
      try! @core_utf8.decode(view, ignore_bom=false),
      bom=false,
      endianness=@core_utf16.Little,
    )
    out.push((name, view, param, expected))
  }
  out
}

///|
/// Builds six `u16-to-u8` workloads `(label, view, param, expected UTF-8 Bytes)`.
fn u16_workloads() -> Array[(String, BytesView, Int32, Bytes)] {
  let ascii_str = "The quick brown fox jumps over the lazy dog 0123456789\n"
  let latin_str = "éüñàçöèêëîïôùûÉÜÑ"
  let cjk_str = "漢字中文测试简体繁體字體"
  let emoji_str = "😀🚀🎉🌍ab"
  let mix_str = "Hello! Café 中文 😀🚀 Greek Ωβγ Russian мир "
  let to_u16 = fn(s : String, target : Int32) -> Bytes {
    repeat_u16_exact(
      @core_utf16.encode(s, bom=false, endianness=@core_utf16.Little),
      target,
    )
  }
  let specs : Array[(String, Bytes, Int32)] = [
    ("u16-to-u8-ascii-8k", to_u16(ascii_str, 8192), 0),
    ("u16-to-u8-latin-8k", to_u16(latin_str, 8192), 1),
    ("u16-to-u8-cjk-12k", to_u16(cjk_str, 12288), 0),
    ("u16-to-u8-emoji-8k", to_u16(emoji_str, 8192), 0),
    ("u16-to-u8-mixed-128k", to_u16(mix_str, 131072), 1),
    ("u16-to-u8-ascii-1m", to_u16(ascii_str, 1048576), 0),
  ]
  let out : Array[(String, BytesView, Int32, Bytes)] = []
  for (name, data, param) in specs {
    let view = guarded_view(data, param)
    let expected = core_u16_to_u8(view)
    out.push((name, view, param, expected))
  }
  out
}

///|
/// Builds four `validate-16le` workloads `(label, view, param, expected Bool)`.
/// The `validate-16le-bad-tail-64k` workload holds 65,534 valid UTF-16LE bytes
/// (whole code points only) followed by a lone high surrogate `0xD800` in its
/// last two bytes, so all three labels return `false` and measure error detection.
fn val_workloads() -> Array[(String, BytesView, Int32, Bool)] raise {
  let ascii_s = "The quick brown fox jumps over the lazy dog 0123456789\n"
  let emoji_s = "😀🚀🎉🌍abé漢"
  let mix_s = "Hello! Café 中文 😀🚀 Ωβγ мир\n"
  let to_u16 = fn(s : String, target : Int32) -> Bytes {
    repeat_u16_exact(
      @core_utf16.encode(s, bom=false, endianness=@core_utf16.Little),
      target,
    )
  }
  let bad_raw = to_u16(mix_s, 65536)
  let bad_buf = bad_raw.to_fixedarray()
  bad_buf[65534] = b'\x00'
  bad_buf[65535] = b'\xD8'
  let bad_data = bad_buf.unsafe_reinterpret_as_bytes()
  let specs : Array[(String, Bytes, Int32, Bool)] = [
    ("validate-16le-ascii-8k", to_u16(ascii_s, 8192), 0, true),
    ("validate-16le-surrogate-pairs-16k", to_u16(emoji_s, 16384), 0, true),
    ("validate-16le-mixed-64k", to_u16(mix_s, 65536), 1, true),
    ("validate-16le-bad-tail-64k", bad_data, 0, false),
  ]
  let out : Array[(String, BytesView, Int32, Bool)] = []
  for (name, data, param, expected) in specs {
    let view = guarded_view(data, param)
    assert_eq(core_valid_u16(view), expected)
    assert_eq(@transcode.is_valid_utf16le(view, simd=false), expected)
    assert_eq(@transcode.is_valid_utf16le(view, simd=true), expected)
    out.push((name, view, param, expected))
  }
  out
}

///|
/// Builds four `u16-utf8-len` workloads `(label, view, param, expected Int32)`.
fn len_workloads() -> Array[(String, BytesView, Int32, Int32)] raise {
  let cjk_str = "漢字中文测试简体繁體字體"
  let emoji_str = "😀🚀🎉🌍ab"
  let mix_str = "Hello! Café 中文 😀🚀 Greek Ωβγ Russian мир "
  let to_u16 = fn(s : String, target : Int32) -> Bytes {
    repeat_u16_exact(
      @core_utf16.encode(s, bom=false, endianness=@core_utf16.Little),
      target,
    )
  }
  let ascii_raw = to_u16("The quick brown fox jumps over the lazy dog\n", 8192)
  let specs : Array[(String, Bytes, Int32)] = [
    ("u16-utf8-len-ascii-8k", ascii_raw, 0),
    ("u16-utf8-len-cjk-12k", to_u16(cjk_str, 12288), 0),
    ("u16-utf8-len-emoji-8k", to_u16(emoji_str, 8192), 0),
    ("u16-utf8-len-mixed-64k", to_u16(mix_str, 65536), 1),
  ]
  let out : Array[(String, BytesView, Int32, Int32)] = []
  for (name, data, param) in specs {
    let view = guarded_view(data, param)
    let expected = core_u16_to_u8(view).length()
    assert_eq(own_u16_len(view, false), expected)
    assert_eq(own_u16_len(view, true), expected)
    out.push((name, view, param, expected))
  }
  out
}

///|
test "transcode benchmark adapters agree on all workloads across all labels" {
  for (_, view, param, expected) in u8_workloads() {
    assert_true(view.length() > 0)
    assert_eq(view.start_offset(), param)
    assert_eq(own_u8_to_u16(view, false), expected)
    assert_eq(own_u8_to_u16(view, true), expected)
    assert_eq(core_u8_to_u16(view), expected)
  }
  for (_, view, param, expected) in u16_workloads() {
    assert_eq(view.start_offset(), param)
    assert_eq(own_u16_to_u8(view, false), expected)
    assert_eq(own_u16_to_u8(view, true), expected)
    assert_eq(core_u16_to_u8(view), expected)
  }
  for (_, view, param, expected) in val_workloads() {
    assert_eq(view.start_offset(), param)
    assert_eq(@transcode.is_valid_utf16le(view, simd=false), expected)
    assert_eq(@transcode.is_valid_utf16le(view, simd=true), expected)
    assert_eq(core_valid_u16(view), expected)
  }
  for (_, view, param, expected) in len_workloads() {
    assert_eq(view.start_offset(), param)
    assert_eq(own_u16_len(view, false), expected)
    assert_eq(own_u16_len(view, true), expected)
    assert_eq(core_u16_utf8_len(view), expected)
  }
}

///|
test "bench transcode public APIs and core adapters" (bench : @bench.T) {
  let reversed = @env.get_env_var("TRANSCODE_BENCHMARK_REVERSE") == Some("1")
  let u8s = u8_workloads()
  for (workload, view, param, expected) in u8s {
    let size = view.length()
    let cases : Array[(String, () -> Bytes)] = [
      ("own-scalar", () => own_u8_to_u16(view, false)),
      ("own-simd", () => own_u8_to_u16(view, true)),
      ("core", () => core_u8_to_u16(view)),
    ]
    assert_eq((cases[0].1)(), expected)
    assert_eq((cases[1].1)(), expected)
    assert_eq((cases[2].1)(), expected)
    for i in 0..<cases.length() {
      let (implementation, run) = cases[if reversed {
          cases.length() - i - 1
        } else {
          i
        }]
      assert_eq(run(), expected)
      bench.bench(name="\{workload}:\{implementation}:\{size}:\{param}", () => {
        bench.keep(run())
      })
    }
  }
  let u16s = u16_workloads()
  for (workload, view, param, expected) in u16s {
    let size = view.length()
    let cases : Array[(String, () -> Bytes)] = [
      ("own-scalar", () => own_u16_to_u8(view, false)),
      ("own-simd", () => own_u16_to_u8(view, true)),
      ("core", () => core_u16_to_u8(view)),
    ]
    assert_eq((cases[0].1)(), expected)
    assert_eq((cases[1].1)(), expected)
    assert_eq((cases[2].1)(), expected)
    for i in 0..<cases.length() {
      let (implementation, run) = cases[if reversed {
          cases.length() - i - 1
        } else {
          i
        }]
      assert_eq(run(), expected)
      bench.bench(name="\{workload}:\{implementation}:\{size}:\{param}", () => {
        bench.keep(run())
      })
    }
  }
  let vals = val_workloads()
  for (workload, view, param, expected) in vals {
    let size = view.length()
    let cases : Array[(String, () -> Bool)] = [
      ("own-scalar", () => @transcode.is_valid_utf16le(view, simd=false)),
      ("own-simd", () => @transcode.is_valid_utf16le(view, simd=true)),
      ("core", () => core_valid_u16(view)),
    ]
    assert_eq((cases[0].1)(), expected)
    assert_eq((cases[1].1)(), expected)
    assert_eq((cases[2].1)(), expected)
    for i in 0..<cases.length() {
      let (implementation, run) = cases[if reversed {
          cases.length() - i - 1
        } else {
          i
        }]
      assert_eq(run(), expected)
      bench.bench(name="\{workload}:\{implementation}:\{size}:\{param}", () => {
        bench.keep(run())
      })
    }
  }
  let lens = len_workloads()
  for (workload, view, param, expected) in lens {
    let size = view.length()
    let cases : Array[(String, () -> Int32)] = [
      ("own-scalar", () => own_u16_len(view, false)),
      ("own-simd", () => own_u16_len(view, true)),
      ("core", () => core_u16_utf8_len(view)),
    ]
    assert_eq((cases[0].1)(), expected)
    assert_eq((cases[1].1)(), expected)
    assert_eq((cases[2].1)(), expected)
    for i in 0..<cases.length() {
      let (implementation, run) = cases[if reversed {
          cases.length() - i - 1
        } else {
          i
        }]
      assert_eq(run(), expected)
      bench.bench(name="\{workload}:\{implementation}:\{size}:\{param}", () => {
        bench.keep(run())
      })
    }
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
