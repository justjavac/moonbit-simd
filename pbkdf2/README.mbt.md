# justjavac/pbkdf2 examples

PBKDF2-HMAC-SHA256 key derivation (RFC 8018) in pure MoonBit with scalar and
4-lane multi-buffer `V128` (`i32x4`) SHA-256 block-chain kernels.

```mbt check
///|
test "PBKDF2-HMAC-SHA256 matches known iter=2 digest across simd flags" {
  let dk = @pbkdf2.key(b"password", b"salt", iter=2, key_len=32)
  assert_eq(dk.length(), 32)
  assert_eq(
    dk, b"\xae\x4d\x0c\x95\xaf\x6b\x46\xd3\x2d\x0a\xdf\xf9\x28\xf0\x6d\xd0\x2a\x30\x3f\x8e\xf3\xc2\x51\xdf\xd6\xe2\xd8\x5a\x95\x47\x4c\x43",
  )
  assert_eq(
    @pbkdf2.key(b"password", b"salt", iter=2, key_len=32, simd=false),
    dk,
  )
  assert_eq(
    @pbkdf2.key(b"password", b"salt", iter=2, key_len=32, simd=true),
    dk,
  )
}
```

```mbt check
///|
test "long password HMAC prehash branch and SIMD tail agree" {
  let pw = b"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_0123456789abcdef"
  let salt = b"salt0123456789ab"
  let dk = @pbkdf2.key(pw, salt, iter=3, key_len=20, simd=true)
  assert_eq(
    dk, b"\x9b\xf1\x5c\xa3\x3e\x39\x5a\x2c\x74\x10\x02\x30\xae\x90\x95\x90\x46\x29\x2b\xf1",
  )
  assert_eq(dk, @pbkdf2.key(pw, salt, iter=3, key_len=20, simd=false))
  // key_len = 160 = 5 blocks (4 vector blocks + 1 scalar tail block on native/wasm).
  let dk160 = @pbkdf2.key(pw, salt, iter=3, key_len=160, simd=true)
  assert_eq(dk160.length(), 160)
  assert_eq(dk160, @pbkdf2.key(pw, salt, iter=3, key_len=160, simd=false))
}
```
