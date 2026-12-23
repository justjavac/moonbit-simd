///|
/// Predicate for UTF-8 continuation byte range `0x80..=0xBF` (plain byte compare).
#inline
fn is_cont(b : Int32) -> Bool {
  b >= 0x80 && b <= 0xBF
}

///|
/// Returns whether core `utf8.decode` (with `ignore_bom=false`) succeeds.
fn core_u8_ok(view : BytesView) -> Bool {
  try @core_utf8.decode(view, ignore_bom=false) catch {
    _ => false
  } noraise {
    _ => true
  }
}

///|
/// Returns whether core `utf16.decode` (LE, `ignore_bom=false`) succeeds.
fn core_u16_ok(view : BytesView) -> Bool {
  try
    @core_utf16.decode(view, ignore_bom=false, endianness=@core_utf16.Little)
  catch {
    _ => false
  } noraise {
    _ => true
  }
}

///|
/// Checks `utf8_to_utf16le` returns exactly `expected` (returns `false` on raise).
fn u8_to_u16_eq(view : BytesView, simd : Bool, expected : Bytes) -> Bool {
  try @transcode.utf8_to_utf16le(view, simd~) catch {
    _ => false
  } noraise {
    got => got == expected
  }
}

///|
/// Checks `utf16le_to_utf8` returns exactly `expected` (returns `false` on raise).
fn u16_to_u8_eq(view : BytesView, simd : Bool, expected : Bytes) -> Bool {
  try @transcode.utf16le_to_utf8(view, simd~) catch {
    _ => false
  } noraise {
    got => got == expected
  }
}

///|
/// Checks `utf8_length_from_utf16le` returns exactly `expected` (false on raise).
fn u16_len_eq(view : BytesView, simd : Bool, expected : Int32) -> Bool {
  try @transcode.utf8_length_from_utf16le(view, simd~) catch {
    _ => false
  } noraise {
    got => got == expected
  }
}

///|
/// Checks `utf8_to_utf16le` raises `InvalidUtf8(expected_off)` and nothing else.
fn u8_raises_off(view : BytesView, simd : Bool, expected_off : Int32) -> Bool {
  try @transcode.utf8_to_utf16le(view, simd~) catch {
    err => err == @transcode.InvalidUtf8(expected_off)
  } noraise {
    _ => false
  }
}

///|
/// Checks `utf16le_to_utf8` raises `OddByteLength` when `odd` else `InvalidUtf16(expected_off)`.
fn u16_u8_raises(
  view : BytesView,
  simd : Bool,
  odd : Bool,
  expected_off : Int32,
) -> Bool {
  if odd {
    try @transcode.utf16le_to_utf8(view, simd~) catch {
      err => err == @transcode.OddByteLength
    } noraise {
      _ => false
    }
  } else {
    try @transcode.utf16le_to_utf8(view, simd~) catch {
      err => err == @transcode.InvalidUtf16(expected_off)
    } noraise {
      _ => false
    }
  }
}

///|
/// Checks `utf8_length_from_utf16le` raises the same errors as `utf16le_to_utf8`.
fn u16_len_raises(
  view : BytesView,
  simd : Bool,
  odd : Bool,
  expected_off : Int32,
) -> Bool {
  if odd {
    try @transcode.utf8_length_from_utf16le(view, simd~) catch {
      err => err == @transcode.OddByteLength
    } noraise {
      _ => false
    }
  } else {
    try @transcode.utf8_length_from_utf16le(view, simd~) catch {
      err => err == @transcode.InvalidUtf16(expected_off)
    } noraise {
      _ => false
    }
  }
}

///|
/// Independent Unicode Table 3-7 grammar validator: returns `-1` when `view`
/// is well-formed UTF-8 and otherwise returns the view-relative byte offset of
/// the first byte of the first malformed sequence.
fn ref_utf8_error_offset(view : BytesView) -> Int32 {
  let n = view.length()
  let mut i = 0
  while i < n {
    let b0 = view[i].to_int()
    if b0 < 0x80 {
      i += 1
      continue
    }
    if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 1 >= n || !is_cont(view[i + 1].to_int()) {
        return i
      }
      i += 2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      if i + 1 >= n {
        return i
      }
      let b1 = view[i + 1].to_int()
      let b1_ok = if b0 == 0xE0 {
        b1 >= 0xA0 && b1 <= 0xBF
      } else if b0 == 0xED {
        b1 >= 0x80 && b1 <= 0x9F
      } else {
        b1 >= 0x80 && b1 <= 0xBF
      }
      if !b1_ok || i + 2 >= n || !is_cont(view[i + 2].to_int()) {
        return i
      }
      i += 3
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      if i + 1 >= n {
        return i
      }
      let b1 = view[i + 1].to_int()
      let b1_ok = if b0 == 0xF0 {
        b1 >= 0x90 && b1 <= 0xBF
      } else if b0 == 0xF4 {
        b1 >= 0x80 && b1 <= 0x8F
      } else {
        b1 >= 0x80 && b1 <= 0xBF
      }
      if !b1_ok ||
        i + 3 >= n ||
        !is_cont(view[i + 2].to_int()) ||
        !is_cont(view[i + 3].to_int()) {
        return i
      }
      i += 4
    } else {
      return i
    }
  }
  -1
}

///|
/// Independent textbook UTF-8 -> UTF-16LE byte writer into caller-provided
/// `out` (`out.length() >= 2 * view.length()`). Returns written byte count `w`.
/// Does not call package code or `core` encoders.
fn ref_utf8_to_u16le_into(view : BytesView, out : FixedArray[Byte]) -> Int32 {
  let n = view.length()
  let mut i = 0
  let mut w = 0
  while i < n {
    let b0 = view[i].to_int()
    if b0 < 0x80 {
      out.unsafe_set(w, b0.to_byte())
      out.unsafe_set(w + 1, b'\x00')
      i += 1
      w += 2
    } else if b0 < 0xE0 {
      let cp = ((b0 & 0x1F) << 6) | (view[i + 1].to_int() & 0x3F)
      out.unsafe_set(w, (cp & 0xFF).to_byte())
      out.unsafe_set(w + 1, ((cp >> 8) & 0xFF).to_byte())
      i += 2
      w += 2
    } else if b0 < 0xF0 {
      let cp = ((b0 & 0x0F) << 12) |
        ((view[i + 1].to_int() & 0x3F) << 6) |
        (view[i + 2].to_int() & 0x3F)
      out.unsafe_set(w, (cp & 0xFF).to_byte())
      out.unsafe_set(w + 1, ((cp >> 8) & 0xFF).to_byte())
      i += 3
      w += 2
    } else {
      let cp = ((b0 & 0x07) << 18) |
        ((view[i + 1].to_int() & 0x3F) << 12) |
        ((view[i + 2].to_int() & 0x3F) << 6) |
        (view[i + 3].to_int() & 0x3F)
      let u = cp - 0x10000
      let hi = 0xD800 + (u >> 10)
      let lo = 0xDC00 + (u & 0x3FF)
      out.unsafe_set(w, (hi & 0xFF).to_byte())
      out.unsafe_set(w + 1, ((hi >> 8) & 0xFF).to_byte())
      out.unsafe_set(w + 2, (lo & 0xFF).to_byte())
      out.unsafe_set(w + 3, ((lo >> 8) & 0xFF).to_byte())
      i += 4
      w += 4
    }
  }
  w
}

///|
/// Independent textbook UTF-16LE -> UTF-8 byte writer into caller-provided
/// `out` (valid UTF-16LE only, `out.length() >= 2 * view.length()`). Returns `w`.
fn ref_u16le_to_u8_into(view : BytesView, out : FixedArray[Byte]) -> Int32 {
  let n = view.length()
  let mut i = 0
  let mut w = 0
  while i < n {
    let u = view[i].to_int() | (view[i + 1].to_int() << 8)
    if u < 0x80 {
      out.unsafe_set(w, u.to_byte())
      i += 2
      w += 1
    } else if u < 0x800 {
      out.unsafe_set(w, (0xC0 | (u >> 6)).to_byte())
      out.unsafe_set(w + 1, (0x80 | (u & 0x3F)).to_byte())
      i += 2
      w += 2
    } else if u >= 0xD800 && u <= 0xDFFF {
      let lo = view[i + 2].to_int() | (view[i + 3].to_int() << 8)
      let cp = ((u - 0xD800) << 10) + (lo - 0xDC00) + 0x10000
      out.unsafe_set(w, (0xF0 | (cp >> 18)).to_byte())
      out.unsafe_set(w + 1, (0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.unsafe_set(w + 2, (0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.unsafe_set(w + 3, (0x80 | (cp & 0x3F)).to_byte())
      i += 4
      w += 4
    } else {
      out.unsafe_set(w, (0xE0 | (u >> 12)).to_byte())
      out.unsafe_set(w + 1, (0x80 | ((u >> 6) & 0x3F)).to_byte())
      out.unsafe_set(w + 2, (0x80 | (u & 0x3F)).to_byte())
      i += 2
      w += 3
    }
  }
  w
}

///|
/// Compares a module `Bytes` result against `ref_buf[0..w]` without allocating.
fn bytes_match_fixed(b : Bytes, ref_buf : FixedArray[Byte], w : Int32) -> Bool {
  if b.length() != w {
    return false
  }
  let mut diff = 0
  for i in 0..<w {
    if b[i] != ref_buf[i] {
      diff += 1
    }
  }
  diff == 0
}

///|
/// Checks `utf8_to_utf16le` against the scratch reference encoder on valid
/// input (`ref_off == -1`) or exact `InvalidUtf8(ref_off)` otherwise.
fn check_u8_against_ref(
  view : BytesView,
  simd : Bool,
  scratch : FixedArray[Byte],
  ref_off : Int32,
) -> Bool {
  if ref_off >= 0 {
    return u8_raises_off(view, simd, ref_off)
  }
  try @transcode.utf8_to_utf16le(view, simd~) catch {
    _ => false
  } noraise {
    got => {
      let w = ref_utf8_to_u16le_into(view, scratch)
      bytes_match_fixed(got, scratch, w)
    }
  }
}

///|
/// Independent UTF-16LE byte-by-byte validator: returns `-2` for odd byte
/// length, `-1` for valid UTF-16LE, and the view-relative byte offset of the
/// first unpaired/misordered code unit otherwise.
fn ref_utf16_error_offset(view : BytesView) -> Int32 {
  let n = view.length()
  if n % 2 != 0 {
    return -2
  }
  let mut i = 0
  while i < n {
    let u = view[i].to_int() | (view[i + 1].to_int() << 8)
    if u >= 0xD800 && u <= 0xDBFF {
      if i + 2 >= n {
        return i
      }
      let lo = view[i + 2].to_int() | (view[i + 3].to_int() << 8)
      if lo < 0xDC00 || lo > 0xDFFF {
        return i
      }
      i += 4
    } else if u >= 0xDC00 && u <= 0xDFFF {
      return i
    } else {
      i += 2
    }
  }
  -1
}

///|
/// Builds a guarded backing `Bytes` of `offset + payload.length() + tail_guard`
/// bytes filled with `guard_byte` outside the view and copies `payload` into
/// `[offset, offset + payload.length())`. Returns `(backing, subview)`.
fn make_guarded(
  payload : BytesView,
  offset : Int32,
  tail_guard : Int32,
  guard_byte : Byte,
) -> (Bytes, BytesView) {
  let total = offset + payload.length() + tail_guard
  let buf = FixedArray::make(total, guard_byte)
  for i in 0..<payload.length() {
    buf.unsafe_set(offset + i, payload[i])
  }
  let backing = buf.unsafe_reinterpret_as_bytes()
  (backing, backing[offset:offset + payload.length()])
}

///|
/// Asserts all bytes outside `[start, start + len)` in `backing` still equal
/// `guard_byte` (proves no out-of-view writes into surrounding guards).
fn assert_guards(
  backing : Bytes,
  start : Int32,
  len : Int32,
  guard_byte : Byte,
) -> Unit raise {
  let mut bad = 0
  for i in 0..<start {
    if backing[i] != guard_byte {
      bad += 1
    }
  }
  for i in (start + len)..<backing.length() {
    if backing[i] != guard_byte {
      bad += 1
    }
  }
  assert_eq(bad, 0)
}

///|
/// Serializes `units` (code units) to fresh little-endian `Bytes`.
fn u16s_to_le_bytes(units : Array[UInt16]) -> Bytes {
  let buf = FixedArray::make(units.length() * 2, b'\x00')
  for i in 0..<units.length() {
    buf.unsafe_write_uint16_le(i * 2, units[i])
  }
  buf.unsafe_reinterpret_as_bytes()
}

///|
/// Constructs a `String` from valid Unicode scalar values (skipping surrogates).
fn string_from_cps(cps : Array[Int32]) -> String raise {
  let sb = StringBuilder()
  for cp in cps {
    match cp.to_char() {
      Some(c) => sb.write_char(c)
      None => fail("invalid scalar value in test generator")
    }
  }
  sb.to_string()
}

///|
/// Next `xorshift64` pseudo-random `UInt64` state update, deterministic.
#inline
fn next_rand(state : Ref[UInt64]) -> UInt64 {
  let mut x = state.val
  x = x ^ (x >> 12)
  x = x ^ (x << 25)
  x = x ^ (x >> 27)
  state.val = x
  x * 0x2545F4914F6CDD1DUL
}

///|
/// Random integer in `[0, n)` (`n > 0`).
#inline
fn rand_below(state : Ref[UInt64], n : Int32) -> Int32 {
  (next_rand(state) & 0x7FFFFFFFUL).to_int() % n
}

///|
/// Uniform-ish random integer in inclusive range `[lo, hi]` (`lo <= hi`).
#inline
fn rand_in(state : Ref[UInt64], lo : Int32, hi : Int32) -> Int32 {
  lo + rand_below(state, hi - lo + 1)
}

///|
/// Checks both directions, validation, length, core decodes, round trips, and
/// guards for one `String` and its core UTF-8 / UTF-16LE encodings at view byte
/// offset `off`.
fn check_pair_on_views(
  s : String,
  expected_u8 : Bytes,
  expected_u16 : Bytes,
  off : Int32,
) -> Unit raise {
  let (u8_backing, u8_view) = make_guarded(expected_u8, off, 7, b'\x80')
  assert_true(u8_to_u16_eq(u8_view, false, expected_u16))
  assert_true(u8_to_u16_eq(u8_view, true, expected_u16))
  assert_true(core_u8_ok(u8_view))
  assert_eq(@core_utf8.decode(u8_view, ignore_bom=false), s)
  assert_guards(u8_backing, off, expected_u8.length(), b'\x80')
  let (u16_backing, u16_view) = make_guarded(expected_u16, off, 5, b'\xD8')
  assert_true(u16_to_u8_eq(u16_view, false, expected_u8))
  assert_true(u16_to_u8_eq(u16_view, true, expected_u8))
  assert_true(
    @transcode.is_valid_utf16le(u16_view, simd=false) &&
    @transcode.is_valid_utf16le(u16_view, simd=true),
  )
  assert_true(u16_len_eq(u16_view, false, expected_u8.length()))
  assert_true(u16_len_eq(u16_view, true, expected_u8.length()))
  assert_true(core_u16_ok(u16_view))
  assert_eq(
    @core_utf16.decode(
      u16_view,
      ignore_bom=false,
      endianness=@core_utf16.Little,
    ),
    s,
  )
  assert_guards(u16_backing, off, expected_u16.length(), b'\xD8')
  let rt_u8 = @transcode.utf16le_to_utf8(
    try! @transcode.utf8_to_utf16le(u8_view),
    simd=true,
  )
  assert_eq(rt_u8, expected_u8)
  let rt_u16 = @transcode.utf8_to_utf16le(
    try! @transcode.utf16le_to_utf8(u16_view),
    simd=true,
  )
  assert_eq(rt_u16, expected_u16)
}

///|
test "utf8 and utf16 byte order and boundary code points match core" {
  let boundary_cps = [
    0x00, 0x7F, 0x80, 0x7FF, 0x800, 0xD7FF, 0xE000, 0xFFFD, 0xFFFE, 0xFFFF, 0x10000,
    0x10FFFF, 0x20AC, 0x4E2D, 0x1F600, 0x1F30D, 0x1F680, 0x10FFFD,
  ]
  let fixed_samples : Array[String] = [
    "",
    "plain ASCII only",
    "éüñçöäåÿĀ",
    "αβγδΩабвг",
    "汉字漢字中文简体繁體",
    "😀🌍🚀🎉",
    "Mixed ASCII éü 漢字 😀 \u{FEFF} tail \u{FFFE}\u{FFFF}",
    "\u{FEFF}",
    "\u{FEFF}\u{FEFF}x",
    "a\u{FEFF}b",
    string_from_cps(boundary_cps),
  ]
  let random_strings : Array[String] = []
  let state = Ref(0xABCDEF0123456789UL)
  for i in 0..<3000 {
    let mode = i % 7
    let len = i % 90
    let cps : Array[Int32] = []
    for _ in 0..<len {
      let cp = match mode {
        0 => rand_in(state, 1, 0x7F)
        1 => rand_in(state, 0x80, 0xFF)
        2 => rand_in(state, 0x370, 0x4FF)
        3 => rand_in(state, 0x4E00, 0x9FFF)
        4 => rand_in(state, 0x10000, 0x10FFFF)
        5 => boundary_cps[i % boundary_cps.length()]
        _ => {
          let r = rand_in(state, 0, 0x10FFFF)
          if r >= 0xD800 && r <= 0xDFFF {
            0x41
          } else {
            r
          }
        }
      }
      cps.push(cp)
    }
    random_strings.push(string_from_cps(cps))
  }
  for s in fixed_samples {
    let expected_u16 = @core_utf16.encode(
      s,
      bom=false,
      endianness=@core_utf16.Little,
    )
    let expected_u8 = @core_utf8.encode(s, bom=false)
    for off in 0..<8 {
      check_pair_on_views(s, expected_u8, expected_u16, off)
    }
  }
  for idx in 0..<random_strings.length() {
    let s = random_strings[idx]
    let expected_u16 = @core_utf16.encode(
      s,
      bom=false,
      endianness=@core_utf16.Little,
    )
    let expected_u8 = @core_utf8.encode(s, bom=false)
    check_pair_on_views(s, expected_u8, expected_u16, idx % 8)
  }
}

///|
test "empty and explicit BOM and noncharacter policies" {
  assert_eq(@transcode.utf8_to_utf16le(b""), b"")
  assert_eq(@transcode.utf16le_to_utf8(b""), b"")
  assert_eq(@transcode.is_valid_utf16le(b""), true)
  assert_eq(@transcode.utf8_length_from_utf16le(b""), 0)
  for simd in [false, true] {
    assert_true(u8_to_u16_eq(b"\xEF\xBB\xBF", simd, b"\xFF\xFE"))
    assert_true(
      u8_to_u16_eq(
        b"\xEF\xBB\xBF\xEF\xBB\xBFx", simd, b"\xFF\xFE\xFF\xFE\x78\x00",
      ),
    )
    assert_true(u16_to_u8_eq(b"\xFF\xFE", simd, b"\xEF\xBB\xBF"))
    assert_true(u16_to_u8_eq(b"\xFF\xFE\x61\x00", simd, b"\xEF\xBB\xBF\x61"))
    assert_eq(@transcode.is_valid_utf16le(b"\xFF\xFE", simd~), true)
    assert_eq(@transcode.utf8_length_from_utf16le(b"\xFF\xFE", simd~), 3)
    assert_true(
      u8_to_u16_eq(b"\xEF\xBF\xBE\xEF\xBF\xBF", simd, b"\xFE\xFF\xFF\xFF"),
    )
    assert_true(
      u16_to_u8_eq(b"\xFE\xFF\xFF\xFF", simd, b"\xEF\xBF\xBE\xEF\xBF\xBF"),
    )
    assert_eq(@transcode.is_valid_utf16le(b"\xFE\xFF\xFF\xFF", simd~), true)
    assert_eq(
      @transcode.utf8_length_from_utf16le(b"\xFE\xFF\xFF\xFF", simd~),
      6,
    )
  }
}

///|
test "hand-picked malformed UTF-8 cases report sequence start offsets" {
  let bad_cases : Array[(Bytes, Int32)] = [
    (b"\x80", 0),
    (b"\xBF", 0),
    (b"\xC0\xAF", 0),
    (b"\xC1\xBF", 0),
    (b"\xF5\x80\x80\x80", 0),
    (b"\xFF", 0),
    (b"\xFE", 0),
    (b"abc\x80def", 3),
    (b"\xE0\x80\x80", 0),
    (b"\xE0\x9F\xBF", 0),
    (b"\xE0\xA0", 0),
    (b"\xC2", 0),
    (b"\xC2A", 0),
    (b"\xE1\x80", 0),
    (b"\xE1\x80A", 0),
    (b"\xE1A\x80", 0),
    (b"\xED\xA0\x80", 0),
    (b"\xED\xBF\xBF", 0),
    (b"\xED\x9F\xBF", -1),
    (b"\xEE\x80\x80", -1),
    (b"\xF0\x80\x80\x80", 0),
    (b"\xF0\x8F\xBF\xBF", 0),
    (b"\xF4\x90\x80\x80", 0),
    (b"\xF0\x90\x80", 0),
    (b"\xF0\x90\x80\x80", -1),
    (b"\xF4\x8F\xBF\xBF", -1),
    (b"\xF0\x9F\x98", 0),
    (b"\xF0\x9F\x98\x41", 0),
    (b"ok\xF0\x90\x41\x80", 2),
    (b"\x41\xC0\x80\x42", 1),
  ]
  let scratch = FixedArray::make(256, b'\x00')
  for (bytes, expected_off) in bad_cases {
    for simd in [false, true] {
      assert_true(check_u8_against_ref(bytes, simd, scratch, expected_off))
      assert_eq(core_u8_ok(bytes), expected_off < 0)
    }
  }
  let valids : Array[Bytes] = [
    b"\xC2\x80", b"\xDF\xBF", b"\xE0\xA0\x80", b"\xED\x9F\xBF", b"\xEE\x80\x80",
    b"\xF0\x90\x80\x80", b"\xF4\x8F\xBF\xBF",
  ]
  for v in valids {
    for cut in 1..<v.length() {
      let prefix = v[:cut]
      assert_true(u8_raises_off(prefix, false, 0))
      assert_true(u8_raises_off(prefix, true, 0))
      assert_eq(core_u8_ok(prefix), false)
    }
  }
}

///|
test "malformed UTF-16 cases, vector-boundary carry, and parity precedence" {
  let cases : Array[(Array[Int32], Int32)] = [
    ([0xD800], 0),
    ([0xDBFF], 0),
    ([0xDC00], 0),
    ([0xDFFF], 0),
    ([0x41, 0xD800], 2),
    ([0xD800, 0x41], 0),
    ([0xD800, 0xD800, 0xDC00], 0),
    ([0xDC00, 0xD800, 0xDC00], 0),
    ([0xD800, 0xDC00], -1),
    ([0xDBFF, 0xDFFF], -1),
    ([0xD7FF], -1),
    ([0xE000], -1),
    ([0xFFFE], -1),
    ([0xFFFF], -1),
    ([0xFEFF], -1),
  ]
  for (units, expected_off) in cases {
    let arr : Array[UInt16] = units.map(u => u.to_uint16())
    let bytes = u16s_to_le_bytes(arr)
    let expected8 = if expected_off == -1 {
      ref_u16le_to_u8_bytes_alloc(bytes)
    } else {
      b""
    }
    for off in 0..<16 {
      let (backing, view) = make_guarded(bytes, off, 6, b'\x00')
      assert_eq(core_u16_ok(view), expected_off == -1)
      for simd in [false, true] {
        assert_eq(@transcode.is_valid_utf16le(view, simd~), expected_off == -1)
        if expected_off == -1 {
          assert_true(u16_to_u8_eq(view, simd, expected8))
          assert_true(u16_len_eq(view, simd, expected8.length()))
        } else {
          assert_true(u16_u8_raises(view, simd, false, expected_off))
          assert_true(u16_len_raises(view, simd, false, expected_off))
        }
      }
      assert_guards(backing, off, bytes.length(), b'\x00')
    }
  }
  for n in [1, 3, 5, 15, 17, 31] {
    let buf = FixedArray::make(n, b'\x00')
    if n >= 3 {
      buf[0] = b'\x00'
      buf[1] = b'\xD8'
    }
    let bytes = buf.unsafe_reinterpret_as_bytes()
    for simd in [false, true] {
      assert_true(u16_u8_raises(bytes, simd, true, 0))
      assert_true(u16_len_raises(bytes, simd, true, 0))
      assert_eq(@transcode.is_valid_utf16le(bytes, simd~), false)
    }
    assert_eq(core_u16_ok(bytes), false)
  }
  for unit_pos in [0, 1, 6, 7, 8, 14, 15, 16, 22, 23, 24, 31] {
    for view_off in 0..<16 {
      let n_units = unit_pos + 4
      let buf = FixedArray::make(n_units * 2, b'\x00')
      for u in 0..<n_units {
        buf.unsafe_write_uint16_le(u * 2, 0x0041)
      }
      let hi = 0xD800 | ((unit_pos * 7) & 0x3FF)
      let lo = 0xDC00 | ((unit_pos * 13) & 0x3FF)
      buf.unsafe_write_uint16_le(unit_pos * 2, hi.to_uint16())
      buf.unsafe_write_uint16_le((unit_pos + 1) * 2, lo.to_uint16())
      let full = buf.unsafe_reinterpret_as_bytes()
      let (backing, view) = make_guarded(full, view_off, 4, b'\xFF')
      assert_eq(@transcode.is_valid_utf16le(view, simd=true), true)
      assert_eq(@transcode.is_valid_utf16le(view, simd=false), true)
      let expected8 = ref_u16le_to_u8_bytes_alloc(full)
      assert_true(u16_to_u8_eq(view, false, expected8))
      assert_true(u16_to_u8_eq(view, true, expected8))
      assert_true(u16_len_eq(view, false, expected8.length()))
      assert_true(u16_len_eq(view, true, expected8.length()))
      assert_guards(backing, view_off, full.length(), b'\xFF')

      let bad_buf = FixedArray::make((n_units - 1) * 2, b'\x00')
      for u in 0..<(n_units - 1) {
        bad_buf.unsafe_write_uint16_le(u * 2, 0x0041)
      }
      bad_buf.unsafe_write_uint16_le(unit_pos * 2, hi.to_uint16())
      bad_buf.unsafe_write_uint16_le((unit_pos + 1) * 2, 0xD800)
      let bad_full = bad_buf.unsafe_reinterpret_as_bytes()
      let (_, bad_view) = make_guarded(bad_full, view_off, 4, b'\x00')
      for simd in [false, true] {
        assert_eq(@transcode.is_valid_utf16le(bad_view, simd~), false)
        assert_true(u16_u8_raises(bad_view, simd, false, unit_pos * 2))
        assert_true(u16_len_raises(bad_view, simd, false, unit_pos * 2))
      }
    }
  }
}

///|
/// Writes valid UTF-16LE reference into scratch and returns a `Bytes` wrapper
/// over a fresh exact-length copy only in small fixed tests. To avoid extra
/// allocations in loops, use `ref_u16le_to_u8_scratch` via direct byte checks.
fn ref_u16le_to_u8_bytes_alloc(view : BytesView) -> Bytes {
  let buf = FixedArray::make(view.length() * 2 + 16, b'\x00')
  let w = ref_u16le_to_u8_into(view, buf)
  let exact = FixedArray::make(w, b'\x00')
  exact.unsafe_blit(0, buf, 0, w)
  exact.unsafe_reinterpret_as_bytes()
}

///|
test "50,000 random and adversarial UTF-8 byte sequences vs independent grammar and core" {
  let state = Ref(0x1234_5678_9ABC_DEF0UL)
  let seed_pool : Array[Bytes] = [
    b"hello world this is ascii text block for testing", b"\xC3\xA9\xC3\xBC\xC3\xB1\xC2\xA2\xC2\xA3",
    b"\xE6\xB1\x89\xE5\xAD\x97\xE4\xB8\xAD\xE6\x96\x87", b"\xF0\x9F\x98\x80\xF0\x9F\x9A\x80\xF0\x9F\x8E\x89",
    b"mixed \xC3\xA9 \xE6\xB1\x89 \xF0\x9F\x98\x80 tail!", b"\xED\x9F\xBF\xEE\x80\x80\xE0\xA0\x80",
  ]
  let interesting = [
    0x00, 0x7F, 0x80, 0x8F, 0x90, 0x9F, 0xA0, 0xBF, 0xC0, 0xC1, 0xC2, 0xDF, 0xE0,
    0xE1, 0xEC, 0xED, 0xEE, 0xEF, 0xF0, 0xF1, 0xF3, 0xF4, 0xF5, 0xFE, 0xFF,
  ]
  let scratch = FixedArray::make(8192, b'\x00')
  let mut core_checks = 0
  let mut valid_count = 0
  let mut error_count = 0
  for iter in 0..<50_000 {
    let kind = iter % 5
    let raw_len = if iter % 100 == 99 {
      120 + rand_below(state, 300)
    } else {
      rand_below(state, 96)
    }
    let bytes = FixedArray::make(raw_len, b'\x00')
    if kind == 0 {
      for i in 0..<raw_len {
        bytes[i] = rand_below(state, 256).to_byte()
      }
    } else if kind == 1 {
      for i in 0..<raw_len {
        bytes[i] = interesting[rand_below(state, interesting.length())].to_byte()
      }
    } else {
      let pool = seed_pool[rand_below(state, seed_pool.length())]
      let base_len = pool.length()
      for i in 0..<raw_len {
        bytes[i] = pool[i % base_len]
      }
      let mutations = 1 + rand_below(state, 5)
      for _ in 0..<mutations {
        if raw_len > 0 {
          let pos = rand_below(state, raw_len)
          bytes[pos] = if kind == 4 {
            interesting[rand_below(state, interesting.length())].to_byte()
          } else {
            rand_below(state, 256).to_byte()
          }
        }
      }
    }
    let full = bytes.unsafe_reinterpret_as_bytes()
    let view_off = iter % 8
    let guard_b : Byte = if iter % 3 == 0 { b'\x80' } else { b'\xED' }
    let (backing, view) = make_guarded(full, view_off, 12, guard_b)
    let expected_off = ref_utf8_error_offset(view)
    assert_true(check_u8_against_ref(view, false, scratch, expected_off))
    assert_true(check_u8_against_ref(view, true, scratch, expected_off))
    if expected_off < 0 {
      valid_count += 1
      let u16once = try! @transcode.utf8_to_utf16le(view, simd=true)
      assert_true(@transcode.is_valid_utf16le(u16once, simd=true))
      assert_true(@transcode.is_valid_utf16le(u16once, simd=false))
      if iter % 20 == 0 {
        let u16bytes = u16once
        assert_eq(@transcode.utf16le_to_utf8(u16bytes, simd=true), full)
        assert_eq(@transcode.utf16le_to_utf8(u16bytes, simd=false), full)
      }
    } else {
      error_count += 1
    }
    if iter % 5 == 0 {
      core_checks += 1
      assert_eq(core_u8_ok(view), expected_off < 0)
      if expected_off < 0 {
        let s = try! @core_utf8.decode(view, ignore_bom=false)
        let core_u16 = @core_utf16.encode(
          s,
          bom=false,
          endianness=@core_utf16.Little,
        )
        assert_true(u8_to_u16_eq(view, true, core_u16))
      }
    }
    if iter % 25 == 0 {
      assert_eq(ref_utf8_error_offset(full), expected_off)
      if expected_off >= 0 {
        assert_true(u8_raises_off(full, true, expected_off))
        assert_true(u8_raises_off(full, false, expected_off))
      } else {
        assert_true(
          u8_to_u16_eq(
            full,
            true,
            try! @transcode.utf8_to_utf16le(view, simd=true),
          ),
        )
      }
    }
    assert_guards(backing, view_off, view.length(), guard_b)
  }
  assert_true(valid_count > 1000)
  assert_true(error_count > 10000)
  assert_true(core_checks == 10_000)
}

///|
test "50,000 random UInt16 and random byte UTF-16 sequences vs core decode oracle" {
  let state = Ref(0xFEDC_BA98_7654_3210UL)
  let scratch8 = FixedArray::make(4096, b'\x00')
  let mut valid_count = 0
  let mut invalid_count = 0
  for iter in 0..<50_000 {
    let structured = iter % 2 == 0
    let n_units = if iter % 200 == 199 {
      300 + rand_below(state, 120)
    } else {
      rand_below(state, 56)
    }
    let units : Array[UInt16] = []
    for _ in 0..<n_units {
      if !structured {
        units.push(next_rand(state).to_uint16())
      } else {
        let r = rand_below(state, 100)
        if r < 40 {
          units.push(rand_below(state, 0x80).to_uint16())
        } else if r < 75 {
          let mut u = rand_below(state, 0x10000)
          if u >= 0xD800 && u < 0xE000 {
            u = 0x20AC
          }
          units.push(u.to_uint16())
        } else if r < 95 {
          let cp = 0x10000 + rand_below(state, 0x100000)
          let v = cp - 0x10000
          units.push((0xD800 | (v >> 10)).to_uint16())
          units.push((0xDC00 | (v & 0x3FF)).to_uint16())
        } else if r < 98 {
          units.push((0xD800 + rand_below(state, 0x400)).to_uint16())
        } else {
          units.push((0xDC00 + rand_below(state, 0x400)).to_uint16())
        }
      }
    }
    let le = u16s_to_le_bytes(units)
    let payload : Bytes = if iter % 3 == 0 {
      let odd_len = le.length() + 1
      let buf = FixedArray::make(odd_len, b'\xD8')
      for i in 0..<le.length() {
        buf[i] = le[i]
      }
      buf.unsafe_reinterpret_as_bytes()
    } else {
      le
    }
    let view_off = iter % 7
    let (backing, view) = make_guarded(payload, view_off, 5, b'\xD8')
    let mut core_valid = false
    let mut decoded_s = ""
    try {
      decoded_s = @core_utf16.decode(
        view,
        ignore_bom=false,
        endianness=@core_utf16.Little,
      )
      core_valid = true
    } catch {
      _ => core_valid = false
    } noraise {
      _ => ()
    }
    let v_false = @transcode.is_valid_utf16le(view, simd=false)
    let v_true = @transcode.is_valid_utf16le(view, simd=true)
    assert_true(v_false == core_valid && v_true == core_valid)
    let ref_off = ref_utf16_error_offset(view)
    assert_eq(v_false, ref_off == -1)
    if core_valid {
      valid_count += 1
      let expected_u8 = @core_utf8.encode(decoded_s, bom=false)
      assert_true(u16_to_u8_eq(view, false, expected_u8))
      assert_true(u16_to_u8_eq(view, true, expected_u8))
      assert_true(u16_len_eq(view, false, expected_u8.length()))
      assert_true(u16_len_eq(view, true, expected_u8.length()))
      if iter % 10 == 0 {
        let w = ref_u16le_to_u8_into(view, scratch8)
        assert_true(bytes_match_fixed(expected_u8, scratch8, w))
      }
    } else {
      invalid_count += 1
      let odd = ref_off == -2
      let off = if odd { 0 } else { ref_off }
      assert_true(u16_u8_raises(view, false, odd, off))
      assert_true(u16_u8_raises(view, true, odd, off))
      assert_true(u16_len_raises(view, false, odd, off))
      assert_true(u16_len_raises(view, true, odd, off))
    }
    assert_guards(backing, view_off, view.length(), b'\xD8')
  }
  assert_true(valid_count > 3000)
  assert_true(invalid_count > 30000)
}

///|
test "large inputs cross accumulator flush boundaries and agree with core" {
  let unit_str = "ASCII block 0123456789 éüñ 漢字中文 😀🚀 emoji \u{FEFF} ΩЖ\n"
  let sb = StringBuilder()
  for _ in 0..<4000 {
    sb.write_string(unit_str)
  }
  let s = sb.to_string()
  let u8 = @core_utf8.encode(s, bom=false)
  let u16 = @core_utf16.encode(s, bom=false, endianness=@core_utf16.Little)
  assert_true(u8_to_u16_eq(u8, false, u16))
  assert_true(u8_to_u16_eq(u8, true, u16))
  assert_true(u16_to_u8_eq(u16, false, u8))
  assert_true(u16_to_u8_eq(u16, true, u8))
  assert_eq(@transcode.utf8_length_from_utf16le(u16, simd=false), u8.length())
  assert_eq(@transcode.utf8_length_from_utf16le(u16, simd=true), u8.length())
  assert_eq(@transcode.is_valid_utf16le(u16, simd=true), true)
  assert_eq(@transcode.is_valid_utf16le(u16, simd=false), true)
}

///|
test "TranscodeError Eq, Debug, and Show implementations" {
  let e1 = @transcode.InvalidUtf8(12)
  let e2 = @transcode.InvalidUtf8(12)
  let e3 = @transcode.InvalidUtf16(12)
  assert_true(e1 == e2)
  assert_true(e1 != e3)
  assert_true(e1.to_string().contains("12"))
  assert_true(
    (@transcode.OddByteLength : @transcode.TranscodeError).to_string().length() >
    0,
  )
  assert_true(
    (@transcode.InvalidUtf16(8) : @transcode.TranscodeError)
    .to_string()
    .contains("8"),
  )
}
