# justjavac/chachapoly examples

RFC 8439 `AEAD_CHACHA20_POLY1305` authenticated encryption (`seal` returns `ciphertext || tag`) in pure MoonBit with scalar and 4-block `V128` ChaCha20 kernels and scalar Poly1305 authentication.

```mbt check
///|
test "seal and open match expected wire bytes across simd settings" {
  let key = b"01234567890123456789012345678901"
  let nonce = b"0123456789ab"
  let plain = b"pure MoonBit ChaCha20-Poly1305"
  let c = try! @chachapoly.ChaChaPoly::new(key)
  let cs = try! @chachapoly.ChaChaPoly::new(key, simd=false)
  let wire = try! c.seal(nonce, plain, aad=b"hdr")
  assert_eq(
    wire, b"\x78\xda\xe5\xfb\xc5\x9d\xca\xb8\x5e\xdc\xbc\xa8\xca\xc9\x47\x83\x2a\x1f\x18\x7d\x35\xa0\xa7\x39\x40\x55\x2c\xd8\x52\xbf\x96\xa5\x26\x02\xcd\x19\x60\x69\x7a\x94\xf6\xb3\x76\x14\xea\xa8",
  )
  assert_eq(try! cs.seal(nonce, plain, aad=b"hdr"), wire)
  assert_eq(try! cs.open(nonce, wire, aad=b"hdr"), plain)
  let empty_wire = try! c.seal(nonce, b"")
  assert_eq(empty_wire.length(), 16)
  assert_eq(try! c.open(nonce, empty_wire), b"")
}
```

```mbt check
///|
test "unaligned views roundtrip and tampered tag raises AuthenticationFailed" {
  let key = b"0123456789abcdef0123456789abcdef"
  let nonce = b"nonce-12byte"
  let pback = b"xxhelloyy"
  let pv = pback[2:7]
  assert_eq(pv.start_offset(), 2)
  let c = try! @chachapoly.ChaChaPoly::new(key, simd=true)
  let wire = try! c.seal(nonce, pv)
  assert_eq(
    wire, b"\x0f\x57\xb0\x9f\x4b\x34\x39\xc6\x27\x8c\xe2\x16\x79\x98\x44\x31\xed\x12\x0c\x0b\x54",
  )
  assert_eq(try! c.open(nonce, wire), b"hello")
  let bad = FixedArray::make(wire.length(), b'\x00')
  for i in 0..<wire.length() {
    bad[i] = wire[i]
  }
  bad[bad.length() - 1] = bad[bad.length() - 1] ^ b'\x01'
  let bad_b : Bytes = bad.unsafe_reinterpret_as_bytes()
  let is_auth_err = try {
    ignore(c.open(nonce, bad_b))
    false
  } catch {
    e => e == @chachapoly.AuthenticationFailed
  }
  assert_true(is_auth_err)
  assert_eq(try! c.open(nonce, wire), b"hello")
}
```
