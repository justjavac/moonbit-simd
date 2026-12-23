///|
/// Native UTF-8 -> UTF-16LE dispatch: shuffle-free `V128` kernels (SSE2 lane
/// ops, widening, `pmovmskb` masks, and SWAR CJK blocks) from
/// `SIMD_U8_TO_U16_MIN` input bytes when `simd=true`; scalar span loop below
/// that and when `simd=false`. Allocates one exact-size `FixedArray[Byte]`
/// (sized by the valid-UTF-8 unit identity) and reinterprets it zero-copy as
/// `Bytes` after the conversion/validation pass succeeds.
fn utf8_to_utf16_fast(
  input : BytesView,
  simd : Bool,
) -> Bytes raise TranscodeError {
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
  let est_units = if simd && length >= SIMD_U8_TO_U16_MIN {
    utf8_to_utf16_units_estimate_vector(source, base, end)
  } else {
    utf8_to_utf16_units_estimate(source, base, end)
  }
  let output : FixedArray[Byte] = FixedArray::make(est_units * 2, b'\x00')
  if simd && length >= SIMD_U8_TO_U16_MIN {
    let written = utf8_to_utf16_vector_into(source, base, end, base, output, 0)
    if written != output.length() {
      abort("transcode: internal UTF-16LE size estimate mismatch")
    }
  } else {
    let r = utf8_to_utf16_span(source, base, end, end, base, output, 0)
    if packed_pos(r) != end || packed_out(r) != output.length() {
      abort("transcode: internal UTF-16LE size estimate mismatch")
    }
  }
  output.unsafe_reinterpret_as_bytes()
}

///|
/// Native UTF-16LE -> UTF-8 dispatch: raises `OddByteLength` on odd byte
/// length first. With `simd=true` and `length >= SIMD_U16_TO_U8_MIN`, pass 1
/// runs vector surrogate pairing validation plus exact UTF-8 length sizing
/// (`utf16le_length_and_validate_vector`) and pass 2 runs vector ASCII
/// narrowing, pure 2-byte/3-byte packing, and scalar pair spans into one exact
/// `FixedArray[Byte]`. Otherwise (including `simd=false`) sizes with the
/// scalar per-unit estimator and runs one validated scalar conversion pass.
fn utf16_to_utf8_fast(
  input : BytesView,
  simd : Bool,
) -> Bytes raise TranscodeError {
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
  if simd && length >= SIMD_U16_TO_U8_MIN {
    let exact_len = utf16le_length_and_validate_vector(source, base, end, base)
    let output : FixedArray[Byte] = FixedArray::make(exact_len, b'\x00')
    let written = utf16le_to_utf8_vector_into(source, base, end, output)
    if written != exact_len {
      abort("transcode: internal UTF-8 vector length mismatch")
    }
    output.unsafe_reinterpret_as_bytes()
  } else {
    let est_len = utf16le_to_utf8_bytes_estimate(source, base, end)
    let output : FixedArray[Byte] = FixedArray::make(est_len, b'\x00')
    let r = utf16le_to_utf8_checked_span(
      source, base, end, end, base, output, 0,
    )
    if packed_out(r) != est_len {
      abort("transcode: internal UTF-8 size estimate mismatch")
    }
    output.unsafe_reinterpret_as_bytes()
  }
}

///|
/// Native UTF-16LE well-formedness validation: non-allocating `V128`
/// surrogate bitmask pairing scan from `SIMD_VALIDATE_MIN` bytes when
/// `simd=true` (scalar SWAR/byte loop below threshold and for `simd=false`).
/// Odd byte length returns `false` immediately.
fn is_valid_utf16le_fast(input : BytesView, simd : Bool) -> Bool {
  let length = input.length()
  if length % 2 != 0 {
    return false
  }
  if length == 0 {
    return true
  }
  let base = input.start_offset()
  let end = base + length
  let source = input.data()
  if simd && length >= SIMD_VALIDATE_MIN {
    is_valid_utf16le_vector(source, base, end)
  } else {
    is_valid_utf16le_scalar(source, base, end)
  }
}

///|
/// Native UTF-8 byte length sizing from UTF-16LE without allocating UTF-8
/// output: vector length/pairing kernel from `SIMD_LENGTH_MIN` bytes when
/// `simd=true`, scalar SWAR/pairing loop otherwise. Raises `OddByteLength` or
/// `InvalidUtf16` identically to `utf16_to_utf8_fast`.
fn utf8_length_from_utf16le_fast(
  input : BytesView,
  simd : Bool,
) -> Int32 raise TranscodeError {
  let length = input.length()
  if length % 2 != 0 {
    raise OddByteLength
  }
  if length == 0 {
    return 0
  }
  let base = input.start_offset()
  let end = base + length
  let source = input.data()
  if simd && length >= SIMD_LENGTH_MIN {
    utf16le_length_and_validate_vector(source, base, end, base)
  } else {
    utf16le_validate_and_length_scalar(source, base, end, base)
  }
}

///|
/// UTF-8 -> UTF-16LE conversion pass using `V128` blocks for ASCII (16 and
/// 32 bytes at a time), pure 2-byte Latin pairs (16 input bytes -> 8 code
/// units), SWAR 4-character CJK 3-byte groups (12 bytes -> 8 output bytes),
/// and bounded scalar spans for mixed/non-uniform runs and tails. Validates
/// strictly and raises `InvalidUtf8` at the exact view-relative byte offset
/// of the first malformed sequence (`view_start` is absolute source index of
/// view byte 0). Caller guarantees `output` has capacity `2 * est_units`
/// computed by the unit-count estimator over the whole view (which is
/// exact for valid UTF-8 and bounds writes before any error). Combines block
/// selection from `src/generic/utf8_to_utf16/utf8_to_utf16.h` and
/// `valid_utf8_to_utf16.h` with shuffle-free vector composition.
fn utf8_to_utf16_vector_into(
  source : Bytes,
  start : Int32,
  end : Int32,
  view_start : Int32,
  output : FixedArray[Byte],
  dst : Int32,
) -> Int32 raise TranscodeError {
  let m80 = @simd.i8x16_splat(b'\x80')
  let m_c0 = @simd.i8x16_splat(b'\xC0')
  let m_80 = @simd.i8x16_splat(b'\x80')
  let mut i = start
  let mut w = dst
  while i < end {
    if end - i >= 32 {
      let a = source.unsafe_extract_v128_aligned(i)
      let b = source.unsafe_extract_v128_aligned(i + 16)
      if !@simd.v128_any_true(@simd.v128_and_(@simd.v128_or_(a, b), m80)) {
        store_ascii16_as_u16le(a, output, w)
        store_ascii16_as_u16le(b, output, w + 32)
        i += 32
        w += 64
        continue
      }
    }
    if end - i >= 16 {
      let v = source.unsafe_extract_v128_aligned(i)
      if !@simd.v128_any_true(@simd.v128_and_(v, m80)) {
        store_ascii16_as_u16le(v, output, w)
        i += 16
        w += 32
        continue
      }
      // Cheap gate: continuations must occupy exactly odd byte positions.
      let cont_mask = @simd.i8x16_bitmask(
        @simd.i8x16_eq(@simd.v128_and_(v, m_c0), m_80),
      )
      if cont_mask == 0xAAAA && utf8_two_byte_block_valid(v) {
        @simd.v128_store(output, w, utf8_two_byte_block_compose(v))
        i += 16
        w += 16
        continue
      }
      let b0 = source.unsafe_get(i).to_int()
      // Cheap gate: CJK SWAR block requires a 3-byte lead at byte 0.
      if (b0 & 0xF0) == 0xE0 && cjk4_utf8_to_u16le_swar(source, i, output, w) {
        i += 12
        w += 8
        continue
      }
      let r = utf8_to_utf16_span(source, i, i + 12, end, view_start, output, w)
      i = packed_pos(r)
      w = packed_out(r)
    } else {
      let r = utf8_to_utf16_span(source, i, end, end, view_start, output, w)
      i = packed_pos(r)
      w = packed_out(r)
    }
  }
  w
}
