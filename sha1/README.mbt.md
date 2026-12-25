# justjavac/sha1 examples

SHA-1 hashing (FIPS 180-4, 20-byte digest) in pure MoonBit with a portable `V128`
4-word message-schedule kernel for single-stream hashing and a 4-lane `V128`
multi-buffer kernel for `hash_many` on `native` and `wasm`.

```mbt check
///|
test "one-shot SHA-1 matches Python hashlib abc and empty digests" {
  let abc = b"\xa9\x99\x3e\x36\x47\x06\x81\x6a\xba\x3e\x25\x71\x78\x50\xc2\x6c\x9c\xd0\xd8\x9d"
  let empty = b"\xda\x39\xa3\xee\x5e\x6b\x4b\x0d\x32\x55\xbf\xef\x95\x60\x18\x90\xaf\xd8\x07\x09"
  assert_eq(@sha1.hash(b"abc"), abc)
  assert_eq(@sha1.hash(b"abc", simd=false), abc)
  assert_eq(@sha1.hash(b"abc"[:], simd=true), abc)
  assert_eq(@sha1.hash(b""), empty)
  let views : Array[BytesView] = [b"", b"abc"]
  let batch = @sha1.hash_many(views)
  assert_eq(batch, @sha1.hash_many(views, simd=false))
  assert_eq(batch[0], empty)
  assert_eq(batch[1], abc)
  assert_eq(@sha1.hash_many([]).length(), 0)
}
```

```mbt check
///|
test "streaming digest is non-consuming and copy is independent" {
  let h = @sha1.Hasher::new()
  h.write(b"hello")
  let partial = h.digest()
  assert_eq(partial, @sha1.hash(b"hello"))
  let branch = h.copy()
  h.write(b" world")
  branch.reset()
  branch.write(b"abc")
  assert_eq(h.digest(), @sha1.hash(b"hello world"))
  assert_eq(branch.digest(), @sha1.hash(b"abc"))
  assert_eq(partial, @sha1.hash(b"hello"))
  assert_eq(
    h.digest(),
    b"\x2a\xae\x6c\x35\xc9\x4f\xcf\xb4\x15\xdb\xe9\x5f\x40\x8b\x9c\xe9\x1e\xe8\x46\xed",
  )
}
```
