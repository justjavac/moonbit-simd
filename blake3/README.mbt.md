# justjavac/blake3 examples

Unkeyed BLAKE3 hashing and XOF output in pure MoonBit.

```mbt check
///|
test "hash and XOF prefixes agree" {
  let digest = @blake3.hash(b"hello world")
  assert_eq(digest.length(), 32)
  assert_eq(@blake3.hash_xof(b"hello world", length=32), digest)
  assert_eq(
    @blake3.hash_xof(b"hello world", length=100)[:32].to_owned(),
    digest,
  )
}
```

```mbt check
///|
test "streaming digest and XOF are non-consuming" {
  let h = @blake3.Hasher::new()
  h.write(b"hello")
  let partial = h.digest()
  assert_eq(partial, @blake3.hash(b"hello"))
  h.write(b" world")
  assert_eq(h.digest(), @blake3.hash(b"hello world"))
  assert_eq(h.xof(length=32), h.digest())
}
```
