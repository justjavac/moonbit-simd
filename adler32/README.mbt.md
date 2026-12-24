# justjavac/adler32

Adler-32 checksum and incremental streaming state, ported from `zlib-ng` and
licensed under MIT (upstream-adapted portions under the Zlib License; see
`LICENSE`, `LICENSE-zlib`, and `NOTICE`). See [README.md](README.md) for full
semantics, backend dispatch, and algorithm notes.

```mbt check
///|
test "one-shot and streaming continuation" {
  assert_eq(@adler32.adler32(b"Wikipedia"), 0x11E60398U)
  assert_eq(@adler32.adler32(b""), 1U)
  let h = @adler32.Adler32::new()
  h.update(b"Wiki")
  assert_eq(h.value(), @adler32.adler32(b"Wiki"))
  h.update(b"pedia")
  assert_eq(h.value(), 0x11E60398U)
  assert_eq(h.value(), @adler32.adler32(b"Wikipedia", simd=false))
}
```

```mbt check
///|
test "non-consuming value, independent copy, and reset" {
  let base = @adler32.Adler32::new(initial=1U)
  base.update(b"Wiki")
  assert_eq(base.value(), base.value())
  let branch = base.copy()
  branch.update(b"pedia")
  assert_eq(branch.value(), 0x11E60398U)
  assert_eq(base.value(), @adler32.adler32(b"Wiki"))
  branch.reset()
  assert_eq(branch.value(), 1U)
  assert_eq(@adler32.adler32(b"", initial=0xFFFFFFFFU), 0x000E000EU)
}
```
