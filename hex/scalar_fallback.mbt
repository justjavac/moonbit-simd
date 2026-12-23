///|
/// Wasm GC / JS encoder dispatch for ASCII `Bytes` output: scalar pair table.
fn encode_bytes_fast(
  data : BytesView,
  output : FixedArray[Byte],
  offset : Int32,
  uppercase : Bool,
  simd : Bool,
) -> Unit {
  let _ = simd
  encode_bytes_scalar(data, output, offset, uppercase)
}

///|
/// Wasm GC / JS encoder dispatch for UTF-16LE `String` storage: scalar table.
fn encode_utf16_fast(
  data : BytesView,
  output : FixedArray[Byte],
  uppercase : Bool,
  simd : Bool,
) -> Unit {
  let _ = simd
  encode_utf16_scalar(data, output, uppercase)
}

///|
/// Wasm GC / JS strict decoder dispatch: scalar table loop (`simd` ignored).
fn decode_fast(
  text : BytesView,
  output : FixedArray[Byte],
  offset : Int32,
  simd : Bool,
) -> Unit raise HexError {
  let _ = simd
  decode_scalar_into(text, output, offset)
}

///|
/// Wasm GC / JS strict validator dispatch: parity plus scalar hex scan.
fn is_valid_fast(text : BytesView, simd : Bool) -> Bool {
  let _ = simd
  is_valid_scalar(text)
}
