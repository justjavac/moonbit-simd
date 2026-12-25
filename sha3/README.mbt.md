# justjavac/sha3 examples

SHA3-256 (FIPS 202, 32-byte digest, 136-byte rate) in pure MoonBit with scalar and
dual-lane `times2` `V128` parallel batch hashing.

```mbt check
///|
test "one-shot SHA3-256 matches across simd flags and batches" {
  let empty = @sha3.hash(b"")
  assert_eq(empty.length(), 32)
  assert_eq(@sha3.hash(b"abc", simd=false), @sha3.hash(b"abc", simd=true))
  let views : Array[BytesView] = [b"", b"abc", b"abcdef"]
  let many = @sha3.hash_many(views, simd=true)
  assert_eq(many.length(), 3)
  assert_eq(many[0], empty)
  assert_eq(many[1], @sha3.hash(b"abc"))
  assert_eq(many[2], @sha3.hash(b"abcdef", simd=false))
}
```

```mbt check
///|
test "streaming digest is non-consuming and copy is independent" {
  let h = @sha3.Hasher::new(simd=true)
  h.write(b"hello")
  let first = h.digest()
  assert_eq(first, h.digest())
  assert_eq(first, @sha3.hash(b"hello"))
  let branch = h.copy()
  h.write(b" world")
  branch.reset()
  branch.write(b"other")
  assert_eq(h.digest(), @sha3.hash(b"hello world"))
  assert_eq(branch.digest(), @sha3.hash(b"other"))
  assert_eq(first, @sha3.hash(b"hello"))
}
```
