# justjavac/blake2s examples

BLAKE2s hashing and keyed MAC in pure MoonBit with scalar `UInt32` and `V128` `u32x4` row kernels.

```mbt check
///|
test "one-shot BLAKE2s supports digest length, keys, and scalar parity" {
  let full = @blake2s.hash(b"abc")
  assert_eq(full.length(), 32)
  assert_eq(@blake2s.hash(b"abc", simd=false), full)
  let short = @blake2s.hash(b"abc", out_len=16)
  assert_eq(short.length(), 16)
  assert_true(short != full[:16].to_owned())
  let keyed = @blake2s.hash(b"abc", key=b"key")
  assert_eq(keyed.length(), 32)
  assert_true(keyed != full)
  assert_eq(@blake2s.hash(b"abc", key=b""), full)
}
```

```mbt check
///|
test "streaming digest is non-consuming and reset/copy are independent" {
  let h = @blake2s.Blake2s::new(out_len=32, key=b"key", simd=true)
  h.write(b"hello")
  let first = h.digest()
  assert_eq(first, h.digest())
  let branch = h.copy()
  h.write(b" world")
  branch.reset()
  branch.write(b"other")
  assert_eq(h.digest(), @blake2s.hash(b"hello world", key=b"key"))
  assert_eq(branch.digest(), @blake2s.hash(b"other", key=b"key"))
  assert_eq(first, @blake2s.hash(b"hello", key=b"key"))
}
```
