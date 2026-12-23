///|
/// One prepared binary input workload for `encode` and `encode_bytes`.
/// `size` is the binary input byte length read per call and `offset` is the
/// view's byte offset into the backing `Bytes`.
priv struct BinaryWorkload {
  view : BytesView
  size : Int32
  offset : Int32
}

///|
/// One prepared hex-text workload for `decode` and `is_valid`. Both `bytes_view`
/// and `string_view` are prepared outside timing from the same ASCII hex
/// characters. `size` is the hex input byte length read per call and `offset` is
/// the byte offset of the view into its backing store.
priv struct TextWorkload {
  bytes_view : BytesView
  string_view : StringView
  size : Int32
  offset : Int32
}

///|
/// Independent spec predicate for hex digit bytes (`0-9`, `a-f`, `A-F`).
fn spec_hex_byte(b : Byte) -> Bool {
  let c = b.to_int()
  (c >= 48 && c <= 57) || (c >= 97 && c <= 102) || (c >= 65 && c <= 70)
}

///|
/// Independent spec nibble value (`0..15`, or `-1` for non-hex).
fn spec_hex_value(b : Byte) -> Int32 {
  let c = b.to_int()
  if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 97 && c <= 102 {
    c - 97 + 10
  } else if c >= 65 && c <= 70 {
    c - 65 + 10
  } else {
    -1
  }
}

///|
/// Independent lowercase hex `String` reference encoder.
fn ref_encode_lower(data : BytesView) -> String {
  let alphabet : Bytes = b"0123456789abcdef"
  let sb = StringBuilder(capacity=data.length() * 2)
  for i in 0..<data.length() {
    let v = data[i].to_int()
    sb.write_char(alphabet[v >> 4].to_char())
    sb.write_char(alphabet[v & 15].to_char())
  }
  sb.to_string()
}

///|
/// Independent lowercase hex `Bytes` reference encoder.
fn ref_encode_lower_bytes(data : BytesView) -> Bytes {
  let alphabet : Bytes = b"0123456789abcdef"
  let out = FixedArray::make(data.length() * 2, b'\x00')
  for i in 0..<data.length() {
    let v = data[i].to_int()
    out[2 * i] = alphabet[v >> 4]
    out[2 * i + 1] = alphabet[v & 15]
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Independent strict hex decoder for known-valid benchmark inputs.
fn ref_decode_hex(text : BytesView) -> Bytes {
  let n = text.length()
  let out = FixedArray::make(n / 2, b'\x00')
  for i in 0..<(n / 2) {
    let hi = spec_hex_value(text[2 * i])
    let lo = spec_hex_value(text[2 * i + 1])
    out[i] = (hi * 16 + lo).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Independent strict `is_valid` reference (`reference` implementation label):
/// even byte length and every byte in ASCII `0-9`, `a-f`, `A-F`.
fn ref_is_valid_spec(text : BytesView) -> Bool {
  let n = text.length()
  if n % 2 != 0 {
    return false
  }
  for i in 0..<n {
    if !spec_hex_byte(text[i]) {
      return false
    }
  }
  true
}

///|
/// Converts an ASCII hex `BytesView` to a `String` via per-character writes,
/// executed once during workload setup (never inside timed callbacks).
fn ascii_bytes_to_string(text : BytesView) -> String {
  let sb = StringBuilder(capacity=text.length())
  for i in 0..<text.length() {
    sb.write_char(text[i].to_char())
  }
  sb.to_string()
}

///|
/// Deterministic byte value at `index` matching `sample_binary` for a given
/// `salt`, used by both setup and sanity checks.
fn sample_binary_byte(index : Int32, salt : Int32) -> Byte {
  ((index * 131 + 17) ^ (salt * 73 + index / 7)).to_byte()
}

///|
/// Builds the eight `(binary size, byte offset)` encode workloads:
/// 16, 64, 4096, 1048576 binary input bytes at offsets 0 and 1.
fn encode_workloads() -> Array[BinaryWorkload] {
  let specs : Array[(Int32, Int32)] = [
    (16, 0),
    (16, 1),
    (64, 0),
    (64, 1),
    (4096, 0),
    (4096, 1),
    (1048576, 0),
    (1048576, 1),
  ]
  let result : Array[BinaryWorkload] = []
  for s in specs {
    let (size, offset) = s
    let backing = Bytes::makei(size + offset + 2, i => {
      if i < offset || i >= offset + size {
        0xa5
      } else {
        sample_binary_byte(i - offset, size)
      }
    })
    result.push({ view: backing[offset:offset + size], size, offset, })
  }
  result
}

///|
/// Builds the eight `(hex input byte size, byte offset)` text workloads:
/// hex lengths 32, 128, 8192, 2097152 (corresponding to 16, 64, 4096, and
/// 1048576 decoded binary bytes) at view offsets 0 and 1. Both the `BytesView`
/// and `StringView` are created outside timing from identical ASCII hex.
fn text_workloads() -> Array[TextWorkload] {
  let specs : Array[(Int32, Int32)] = [
    (32, 0),
    (32, 1),
    (128, 0),
    (128, 1),
    (8192, 0),
    (8192, 1),
    (2097152, 0),
    (2097152, 1),
  ]
  let result : Array[TextWorkload] = []
  for s in specs {
    let (size, offset) = s
    let backing = Bytes::makei(offset + size + 3, i => {
      if i < offset || i >= offset + size {
        b'!'
      } else {
        let rel = i - offset
        let byte_index = rel / 2
        let bin_byte = sample_binary_byte(byte_index, size)
        let nib = (if rel % 2 == 0 { bin_byte >> 4 } else { bin_byte & 15 }).to_int()
        if (rel + size) % 3 == 0 {
          b"0123456789abcdef"[nib]
        } else {
          b"0123456789ABCDEF"[nib]
        }
      }
    })
    let view = backing[offset:offset + size]
    let text_string = ascii_bytes_to_string(view)
    result.push({ bytes_view: view, string_view: text_string[:], size, offset, })
  }
  result
}

///|
/// `encode` adapters in fixed canonical order (`own-scalar`, `own-simd`, `core`,
/// `moonbase`). Every adapter takes the prebuilt `BytesView` directly and
/// performs no input conversion inside the timed closure; moonbase receives
/// explicit `kind=Lower` and ours explicit `uppercase=false` and `simd`.
fn encode_adapters(data : BytesView) -> Array[(String, () -> String)] {
  [
    ("own-scalar", () => @hex.encode(data, uppercase=false, simd=false)),
    ("own-simd", () => @hex.encode(data, uppercase=false, simd=true)),
    ("core", () => @core_hex.encode(data)),
    ("moonbase", () => @moonbase.encode(data, kind=@moonbase.Kind::Lower)),
  ]
}

///|
/// `encode_bytes` adapters (`own-scalar`, `own-simd`, `moonbase`; core's
/// `encoding/hex` exposes no `encode_bytes` API). Native `BytesView` input with
/// no adapter conversions inside timed closures.
fn encode_bytes_adapters(data : BytesView) -> Array[(String, () -> Bytes)] {
  [
    ("own-scalar", () => @hex.encode_bytes(data, uppercase=false, simd=false)),
    ("own-simd", () => @hex.encode_bytes(data, uppercase=false, simd=true)),
    ("moonbase", () => @moonbase.encode_bytes(data, kind=@moonbase.Kind::Lower)),
  ]
}

///|
/// `decode` adapters (`own-scalar`, `own-simd`, `core`, `moonbase`). Each library
/// receives its native prepared input view with zero conversion inside the
/// timed callback: ours and `moonbase.decode_bytes(..., whitespace=false)` take
/// the prepared `BytesView`, while `core` (`@core_hex.decode`) takes its native
/// prepared `StringView` of the exact same ASCII hex characters. All return
/// `Bytes`. All four succeed on these valid mixed-case inputs and return
/// identical decoded bytes (asserted before timing).
fn decode_adapters(
  text : BytesView,
  str_text : StringView,
) -> Array[(String, () -> Bytes)] {
  [
    ("own-scalar", () => try! @hex.decode(text, simd=false)),
    ("own-simd", () => try! @hex.decode(text, simd=true)),
    ("core", () => try! @core_hex.decode(str_text)),
    ("moonbase", () => try! @moonbase.decode_bytes(text, whitespace=false)),
  ]
}

///|
/// `is_valid` adapters (`own-scalar`, `own-simd`, plus independent scalar
/// `reference`). Neither `core` `encoding/hex` nor `moonbase` base16 exposes a
/// non-allocating validator for `BytesView` hex text; comparing them via
/// `decode`+catch would measure error/exception machinery and different
/// allocation paths on invalid input, so validation uses `own-scalar`,
/// `own-simd`, and an independent scalar `reference` validator directly.
fn is_valid_adapters(text : BytesView) -> Array[(String, () -> Bool)] {
  [
    ("own-scalar", () => @hex.is_valid(text, simd=false)),
    ("own-simd", () => @hex.is_valid(text, simd=true)),
    ("reference", () => ref_is_valid_spec(text)),
  ]
}

///|
/// Maps iteration position `i` to canonical adapter index (`len - i - 1` when
/// `reversed` is true, otherwise `i`), preserving case names in either order.
fn ordered_index(i : Int32, len : Int32, reversed : Bool) -> Int32 {
  if reversed {
    len - i - 1
  } else {
    i
  }
}

///|
/// Verifies every adapter on every workload against the independent references
/// and checks the complete 112-case name inventory. Called from both the plain
/// test and before timing in the bench test.
fn verify_all_adapters_and_inventory() -> Int32 raise {
  let names : Array[String] = []
  let mut checks = 0
  for w in encode_workloads() {
    let expected_s = ref_encode_lower(w.view)
    let expected_b = ref_encode_lower_bytes(w.view)
    for (label, run) in encode_adapters(w.view) {
      assert_eq(run(), expected_s)
      names.push("encode:\{label}:\{w.size}:\{w.offset}")
      checks += 1
    }
    for (label, run) in encode_bytes_adapters(w.view) {
      assert_eq(run(), expected_b)
      names.push("encode_bytes:\{label}:\{w.size}:\{w.offset}")
      checks += 1
    }
  }
  for w in text_workloads() {
    let expected = ref_decode_hex(w.bytes_view)
    assert_true(ref_is_valid_spec(w.bytes_view))
    for (label, run) in decode_adapters(w.bytes_view, w.string_view) {
      assert_eq(run(), expected)
      names.push("decode:\{label}:\{w.size}:\{w.offset}")
      checks += 1
    }
    for (label, run) in is_valid_adapters(w.bytes_view) {
      assert_eq(run(), true)
      names.push("is_valid:\{label}:\{w.size}:\{w.offset}")
      checks += 1
    }
  }
  assert_eq(names.length(), 112)
  // Verify unique names and strict 4-field `<workload>:<impl>:<size>:<param>` format.
  for i in 0..<names.length() {
    let name = names[i]
    assert_eq(name.split(":").count(), 4)
    for j in (i + 1)..<names.length() {
      assert_true(name != names[j])
    }
  }
  // Cross-package pass/fail semantics agree with strict hex rules on ASCII edge
  // inputs (odd length, spaces, non-hex letters) with whitespace=false.
  for
    sample in [
      b"", b"00", b"0g", b"g0", b"abc", b"aa bb", b"GG", b"0123456789abcdef",
    ] {
    let own_ok = @hex.is_valid(sample)
    let moonbase_ok = try
      @moonbase.decode_bytes(sample, whitespace=false)
    catch {
      _ => false
    } noraise {
      _ => true
    }
    assert_eq(own_ok, moonbase_ok)
    let str_sample = ascii_bytes_to_string(sample)
    let core_ok = try @core_hex.decode(str_sample[:]) catch {
      _ => false
    } noraise {
      _ => true
    }
    assert_eq(own_ok, core_ok)
  }
  checks
}

///|
test "hex benchmark adapters agree on all workloads and inventory is exact" {
  assert_eq(verify_all_adapters_and_inventory(), 112)
  // Reversed index selection preserves the exact same set of case names.
  let labels : Array[String] = ["own-scalar", "own-simd", "core", "moonbase"]
  for i in 0..<labels.length() {
    assert_eq(ordered_index(i, labels.length(), false), i)
    assert_eq(ordered_index(i, labels.length(), true), labels.length() - i - 1)
  }
}

///|
test "bench hex public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("HEX_BENCHMARK_REVERSE") == Some("1")
  // Verify equivalence across all adapters BEFORE any timed benchmark runs.
  let _ = verify_all_adapters_and_inventory()

  for w in encode_workloads() {
    let expected = ref_encode_lower(w.view)
    let cases = encode_adapters(w.view)
    for i = 0; i < cases.length(); i = i + 1 {
      let (impl_label, run) = cases[ordered_index(i, cases.length(), reversed)]
      assert_eq(run(), expected)
      bench.bench(name="encode:\{impl_label}:\{w.size}:\{w.offset}", () => {
        bench.keep(run())
      })
    }
  }
  for w in encode_workloads() {
    let expected = ref_encode_lower_bytes(w.view)
    let cases = encode_bytes_adapters(w.view)
    for i = 0; i < cases.length(); i = i + 1 {
      let (impl_label, run) = cases[ordered_index(i, cases.length(), reversed)]
      assert_eq(run(), expected)
      bench.bench(name="encode_bytes:\{impl_label}:\{w.size}:\{w.offset}", () => {
        bench.keep(run())
      })
    }
  }
  for w in text_workloads() {
    let expected = ref_decode_hex(w.bytes_view)
    let cases = decode_adapters(w.bytes_view, w.string_view)
    for i = 0; i < cases.length(); i = i + 1 {
      let (impl_label, run) = cases[ordered_index(i, cases.length(), reversed)]
      assert_eq(run(), expected)
      bench.bench(name="decode:\{impl_label}:\{w.size}:\{w.offset}", () => {
        bench.keep(run())
      })
    }
  }
  for w in text_workloads() {
    assert_true(ref_is_valid_spec(w.bytes_view))
    let cases = is_valid_adapters(w.bytes_view)
    for i = 0; i < cases.length(); i = i + 1 {
      let (impl_label, run) = cases[ordered_index(i, cases.length(), reversed)]
      assert_eq(run(), true)
      bench.bench(name="is_valid:\{impl_label}:\{w.size}:\{w.offset}", () => {
        bench.keep(run())
      })
    }
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
