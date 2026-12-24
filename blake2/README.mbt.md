# justjavac/blake2 examples

BLAKE2b hashing and keyed MAC in pure MoonBit with scalar and `V128` SIMD paths.

```mbt check
///|
test "one-shot BLAKE2b supports digest length and keys" {
  let full = @blake2.hash(b"abc")
  assert_eq(full.length(), 64)
  assert_eq(@blake2.hash(b"abc", simd=false), full)
  let short = @blake2.hash(b"abc", length=32)
  assert_eq(short.length(), 32)
  assert_true(short != full[:32].to_owned())
  let keyed = @blake2.hash(b"abc", length=32, key=b"key")
  assert_eq(keyed.length(), 32)
  assert_true(keyed != short)
}
```

```mbt check
///|
test "streaming digest and copy are independent and non-consuming" {
  let h = @blake2.Hasher::new(length=32, key=b"key")
  h.write(b"hello")
  let first = h.digest()
  assert_eq(first, h.digest())
  let branch = h.copy()
  h.write(b" world")
  branch.reset()
  branch.write(b"other")
  assert_eq(h.digest(), @blake2.hash(b"hello world", length=32, key=b"key"))
  assert_eq(branch.digest(), @blake2.hash(b"other", length=32, key=b"key"))
  assert_eq(first, @blake2.hash(b"hello", length=32, key=b"key"))
}
```
