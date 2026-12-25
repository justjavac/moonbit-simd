# justjavac/sha512 examples

SHA-512 hashing (FIPS 180-4, 64-byte digest, 128-byte block) in pure MoonBit with
portable `V128` `i64x2` schedule acceleration on `native` and `wasm`.

```mbt check
///|
test "one-shot SHA-512 matches the known abc digest and scalar mode" {
  let expected = b"\xdd\xaf\x35\xa1\x93\x61\x7a\xba\xcc\x41\x73\x49\xae\x20\x41\x31\x12\xe6\xfa\x4e\x89\xa9\x7e\xa2\x0a\x9e\xee\xe6\x4b\x55\xd3\x9a\x21\x92\x99\x2a\x27\x4f\xc1\xa8\x36\xba\x3c\x23\xa3\xfe\xeb\xbd\x45\x4d\x44\x23\x64\x3c\xe8\x0e\x2a\x9a\xc9\x4f\xa5\x4c\xa4\x9f"
  assert_eq(@sha512.hash(b"abc"), expected)
  assert_eq(@sha512.hash(b"abc", simd=false), expected)
  assert_eq(@sha512.hash(b"abc"[:], simd=true), expected)
  assert_eq(@sha512.hash(b"abc").length(), 64)
}
```

```mbt check
///|
test "streaming digest is non-consuming and copy is independent" {
  let h = @sha512.Hasher::new()
  h.write(b"a")
  let partial = h.digest()
  assert_eq(partial, @sha512.hash(b"a"))
  let branch = h.copy()
  h.write(b"bc")
  branch.write(b"d")
  assert_eq(h.digest(), @sha512.hash(b"abc"))
  assert_eq(branch.digest(), @sha512.hash(b"ad"))
  assert_eq(partial, @sha512.hash(b"a"))
  h.reset()
  assert_eq(h.digest(), @sha512.hash(b""))
}
```
