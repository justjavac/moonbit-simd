# justjavac/scrypt examples

scrypt password-based key derivation (RFC 7914) in pure MoonBit with a scalar `UInt32` Salsa20/8 BlockMix kernel and a portable four-vector `V128` BlockMix kernel on `native` and `wasm`.

```mbt check
///|
test "small RFC 7914 derivation matches OpenSSL hex and scalar mode" {
  let expected = b"\xae\xc6\xb7\x48\x3e\xd2\x6e\x08\x80\x2b\x41\xf4\x03\x20\x86\xa0\xe8\x86\xbe\x7a\xc4\x8f\xcf\xd9\x2f\xf0\xce\xf8\x10\x97\x52\xf4"
  let fast = try! @scrypt.key(b"password", b"NaCl", n=16, r=1, p=1, out_len=32)
  assert_eq(fast, expected)
  assert_eq(fast.length(), 32)
  assert_eq(
    try! @scrypt.key(
      b"password",
      b"NaCl",
      n=16,
      r=1,
      p=1,
      out_len=32,
      simd=false,
    ),
    expected,
  )
}
```

```mbt check
///|
test "non-default r and p and invalid N error variant" {
  let expected = b"\x39\x93\x39\xb7\x6e\xa9\x75\x60\xa2\xef\x30\x76\xf4\xd9\xd9\x56"
  let dk = try! @scrypt.key(
    b"pleaseletmein",
    b"SodiumChloride",
    n=64,
    r=2,
    p=2,
    out_len=16,
  )
  assert_eq(dk, expected)
  assert_eq(
    try! @scrypt.key(
      b"pleaseletmein",
      b"SodiumChloride",
      n=64,
      r=2,
      p=2,
      out_len=16,
      simd=false,
    ),
    expected,
  )
  let err : @scrypt.ScryptError? = try
    ignore(@scrypt.key(b"password", b"salt", n=3))
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(err, Some(@scrypt.InvalidN(n=3)))
}
```
