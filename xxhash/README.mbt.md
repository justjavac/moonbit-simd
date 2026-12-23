# XXH32 and XXH64 hashing

```mbt check
///|
test "one-shot XXH32 and XXH64 digests" {
  assert_eq(@xxhash.xxh32(b""), 0x02CC5D05U)
  assert_eq(@xxhash.xxh32(b"abc"), 0x32D153FFU)
  assert_eq(@xxhash.xxh64(b""), 0xEF46DB3751D8E999UL)
  assert_eq(@xxhash.xxh64(b"abc"), 0x44BC2CF5AD770999UL)
}

///|
test "streaming matches one-shot and value does not mutate" {
  let data = b"0123456789abcdefghijklmnopqrstuvwxyz"
  let h = @xxhash.Xxh64::new(seed=42UL)
  h.update(data[0:10])
  assert_eq(h.value(), @xxhash.xxh64(data[0:10], seed=42UL))
  h.update(data[10:])
  assert_eq(h.value(), @xxhash.xxh64(data, seed=42UL))
  assert_eq(@xxhash.xxh32(data[1:15]), @xxhash.xxh32(data[1:15], simd=false))
}
```
