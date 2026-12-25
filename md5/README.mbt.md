# justjavac/md5 examples

RFC 1321 MD5 hashing (64-byte blocks, 16-byte digest) in pure MoonBit with scalar
single-stream rounds and 4-lane `V128` multi-buffer batch hashing on `native` and `wasm`.

```mbt check
///|
test "one-shot MD5 matches known abc digest and SIMD batch agrees" {
  let expected = b"\x90\x01\x50\x98\x3c\xd2\x4f\xb0\xd6\x96\x3f\x7d\x28\xe1\x7f\x72"
  assert_eq(@md5.hash(b"abc"), expected)
  assert_eq(@md5.hash(b"abc", simd=false), expected)
  assert_eq(@md5.hash(b"abc"[:], simd=true), expected)
  assert_eq(@md5.hash(b"abc").length(), 16)
  let views : Array[BytesView] = [b"", b"abc", b"abcdef"]
  let many = @md5.hash_many(views, simd=true)
  assert_eq(many, @md5.hash_many(views, simd=false))
  assert_eq(many[1], expected)
  assert_eq(many[0], @md5.hash(b""))
}
```

```mbt check
///|
test "streaming digest is non-consuming and copy is independent" {
  let h = @md5.Hasher::new(simd=true)
  h.write(b"a")
  let partial = h.digest()
  assert_eq(partial, @md5.hash(b"a"))
  let branch = h.copy()
  h.write(b"bc")
  branch.write(b"d")
  assert_eq(h.digest(), @md5.hash(b"abc"))
  assert_eq(branch.digest(), @md5.hash(b"ad"))
  assert_eq(partial, @md5.hash(b"a"))
  h.reset()
  assert_eq(h.digest(), @md5.hash(b""))
}
```
