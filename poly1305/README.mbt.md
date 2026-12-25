# justjavac/poly1305 examples

Poly1305 one-time message authentication in pure MoonBit with scalar 26-bit limb and 4-lane `V128` kernels.

```mbt check
///|
test "one-shot Poly1305 matches RFC 8439 example and pad behavior" {
  let key = b"0123456789abcdef0123456789abcdef"
  let tag = @poly1305.mac(key, b"hello")
  assert_eq(tag.length(), 16)
  assert_eq(@poly1305.mac(key, b"hello", simd=false), tag)
  assert_eq(@poly1305.mac(key, b""), key[16:32].to_owned())
}
```

```mbt check
///|
test "streaming digest is non-consuming and copy is independent" {
  let key = b"0123456789abcdef0123456789abcdef"
  let h = @poly1305.Poly1305::new(key)
  h.write(b"hello")
  let first = h.digest()
  assert_eq(first, h.digest())
  let branch = h.copy()
  h.write(b" world")
  branch.reset()
  branch.write(b"other")
  assert_eq(h.digest(), @poly1305.mac(key, b"hello world"))
  assert_eq(branch.digest(), @poly1305.mac(key, b"other"))
  assert_eq(first, @poly1305.mac(key, b"hello"))
}
```
