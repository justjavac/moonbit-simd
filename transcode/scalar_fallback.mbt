///|
/// Wasm GC / JavaScript UTF-8 -> UTF-16LE dispatch: scalar span loop with
/// SWAR 8-byte ASCII widening and 4-character CJK SWAR blocks on every length;
/// `simd` is accepted for API parity and ignored (no `V128` kernels on these
/// backends). Allocates one exact-size `FixedArray[Byte]` and reinterprets it
/// zero-copy as `Bytes`.
fn utf8_to_utf16_fast(
  input : BytesView,
  simd : Bool,
) -> Bytes raise TranscodeError {
  let _ = simd
  let length = input.length()
  if length == 0 {
    return b""
  }
  guard length <= MAX_U8_TO_U16_INPUT else {
    abort("transcode.utf8_to_utf16le: input exceeds maximum supported size")
  }
  let source = input.data()
  let base = input.start_offset()
  let end = base + length
  let est_units = utf8_to_utf16_units_estimate(source, base, end)
  let output : FixedArray[Byte] = FixedArray::make(est_units * 2, b'\x00')
  let r = utf8_to_utf16_span(source, base, end, end, base, output, 0)
  if packed_pos(r) != end || packed_out(r) != output.length() {
    abort("transcode: internal UTF-16LE size estimate mismatch")
  }
  output.unsafe_reinterpret_as_bytes()
}

///|
/// Wasm GC / JavaScript UTF-16LE -> UTF-8 dispatch: checks length parity
/// first (`OddByteLength`), then sizes with the scalar per-unit estimator and
/// runs one strictly validating scalar pass raising `InvalidUtf16` at the
/// exact view-relative byte offset. `simd` is ignored.
fn utf16_to_utf8_fast(
  input : BytesView,
  simd : Bool,
) -> Bytes raise TranscodeError {
  let _ = simd
  let length = input.length()
  if length % 2 != 0 {
    raise OddByteLength
  }
  if length == 0 {
    return b""
  }
  guard length <= MAX_U16_TO_U8_INPUT else {
    abort("transcode.utf16le_to_utf8: input exceeds maximum supported size")
  }
  let source = input.data()
  let base = input.start_offset()
  let end = base + length
  let est_len = utf16le_to_utf8_bytes_estimate(source, base, end)
  let output : FixedArray[Byte] = FixedArray::make(est_len, b'\x00')
  let r = utf16le_to_utf8_checked_span(source, base, end, end, base, output, 0)
  if packed_pos(r) != end || packed_out(r) != est_len {
    abort("transcode: internal UTF-8 size estimate mismatch")
  }
  output.unsafe_reinterpret_as_bytes()
}

///|
/// Wasm GC / JavaScript UTF-16LE well-formedness validation: scalar SWAR
/// pairing shift-carry loop with scalar tail, non-allocating, `simd` ignored.
fn is_valid_utf16le_fast(input : BytesView, simd : Bool) -> Bool {
  let _ = simd
  let base = input.start_offset()
  is_valid_utf16le_scalar(input.data(), base, base + input.length())
}

///|
/// Wasm GC / JavaScript UTF-8 length from UTF-16LE: parity checked first
/// (`OddByteLength`), then scalar validation + exact length computation
/// raising `InvalidUtf16` on invalid pairing. `simd` is ignored.
fn utf8_length_from_utf16le_fast(
  input : BytesView,
  simd : Bool,
) -> Int32 raise TranscodeError {
  let _ = simd
  let length = input.length()
  if length % 2 != 0 {
    raise OddByteLength
  }
  if length == 0 {
    return 0
  }
  let base = input.start_offset()
  utf16le_validate_and_length_scalar(input.data(), base, base + length, base)
}
