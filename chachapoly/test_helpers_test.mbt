///|
/// Decodes one lowercase ASCII hex code unit (`0-9`, `a-f`) into `0..15`.
fn cp_hex_digit(c : UInt16) -> Int32 {
  let v = c.to_int()
  if v >= 97 {
    v - 87
  } else {
    v - 48
  }
}

///|
/// Decodes an even-length lowercase hex string into freshly allocated `Bytes`.
fn cp_hex_to_bytes(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (cp_hex_digit(s[i * 2]) << 4) | cp_hex_digit(s[i * 2 + 1])
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Runs a `ChaChaPolyError`-raising action and captures its error if raised.
fn cp_capture_err(
  f : () -> Unit raise @chachapoly.ChaChaPolyError,
) -> @chachapoly.ChaChaPolyError? {
  try f() catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
/// Runs `open` inside an error capture so tests can compare exact error variants.
fn cp_open_err(
  c : @chachapoly.ChaChaPoly,
  nonce : BytesView,
  wire : BytesView,
  aad : BytesView,
) -> @chachapoly.ChaChaPolyError? {
  cp_capture_err(fn() -> Unit raise @chachapoly.ChaChaPolyError {
    ignore(c.open(nonce, wire, aad~))
  })
}

///|
/// Places `b` into fresh backing at byte offset `off` surrounded by `canary` bytes.
///
/// Returns `(backing_bytes, view)` where `view.start_offset() == off` and
/// `view.length() == b.length()` and `view.to_owned() == b`.
fn cp_wrap_view(b : Bytes, off : Int32, canary : Byte) -> (Bytes, BytesView) {
  let total = off + b.length() + 16
  let fa = FixedArray::make(total, canary)
  fa.blit_from_bytes(off, b, 0, b.length())
  let bb : Bytes = fa.unsafe_reinterpret_as_bytes()
  (bb, bb[off:off + b.length()])
}

///|
/// Asserts every byte of `backing` outside `[off, off + len)` equals `canary`.
fn cp_assert_canaries(
  backing : Bytes,
  off : Int32,
  len : Int32,
  canary : Byte,
) -> Unit raise {
  for i in 0..<off {
    assert_eq(backing[i], canary)
  }
  for i in (off + len)..<backing.length() {
    assert_eq(backing[i], canary)
  }
}
