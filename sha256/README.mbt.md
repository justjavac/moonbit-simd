# justjavac/sha256 examples

SHA-256 hashing (FIPS 180-4, 32-byte digest) in pure MoonBit with portable `V128`
schedule acceleration on `native` and `wasm`.

```mbt check
///|
test "one-shot SHA-256 matches the known abc digest and scalar mode" {
  let expected = b"\xba\x78\x16\xbf\x8f\x01\xcf\xea\x41\x41\x40\xde\x5d\xae\x22\x23\xb0\x03\x61\xa3\x96\x17\x7a\x9c\xb4\x10\xff\x61\xf2\x00\x15\xad"
  assert_eq(@sha256.hash(b"abc"), expected)
  assert_eq(@sha256.hash(b"abc", simd=false), expected)
  assert_eq(@sha256.hash(b"abc"[:], simd=true), expected)
  assert_eq(@sha256.hash(b"abc").length(), 32)
}
```

```mbt check
///|
test "streaming digest is non-consuming and copy is independent" {
  let h = @sha256.Hasher::new()
  h.write(b"a")
  let partial = h.digest()
  assert_eq(partial, @sha256.hash(b"a"))
  let branch = h.copy()
  h.write(b"bc")
  branch.write(b"d")
  assert_eq(h.digest(), @sha256.hash(b"abc"))
  assert_eq(branch.digest(), @sha256.hash(b"ad"))
  assert_eq(partial, @sha256.hash(b"a"))
  h.reset()
  assert_eq(h.digest(), @sha256.hash(b""))
}
```
