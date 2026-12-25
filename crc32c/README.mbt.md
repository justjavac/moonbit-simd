# justjavac/crc32c

CRC-32C (Castagnoli) checksum with finalized-state continuation and an optional 4-lane `V128` braid kernel, licensed under MIT (braid structure adapted from `zlib-ng` under the Zlib License; see [LICENSE](LICENSE), [LICENSE-ZLIB](LICENSE-ZLIB), and [NOTICE](NOTICE)). See [README.md](README.md) for full semantics and backend dispatch.

```mbt check
///|
test "CRC-32C standard check values and modes" {
  assert_eq(@crc32c.crc32c(b""), 0U)
  assert_eq(@crc32c.crc32c(b"123456789"), 0xE3069283U)
  assert_eq(@crc32c.crc32c(b"123456789", simd=false), 0xE3069283U)
  assert_eq(@crc32c.crc32c(b"hello world"), 0xC99465AAU)
}
```

```mbt check
///|
test "finalized continuation and concatenation law" {
  let a = @crc32c.crc32c(b"hello", simd=false)
  let ab = @crc32c.crc32c_update(a, b" world", simd=true)
  assert_eq(ab, 0xC99465AAU)
  assert_eq(@crc32c.crc32c_update(0xDEADBEEFU, b""), 0xDEADBEEFU)
  assert_eq(@crc32c.crc32c_update(0U, b"123456789"), 0xE3069283U)
}
```
