# justjavac/argon2 examples

Argon2d, Argon2i, and Argon2id (version 19) password hashing in pure MoonBit with scalar and `V128` BlaMka block kernels.

```mbt check
///|
test "Argon2id one-shot tag matches oracle and both simd settings agree" {
  let tag = try! @argon2.hash(
    b"password",
    b"somesalt",
    memory=32,
    passes=2,
    lanes=1,
    out_len=32,
  )
  assert_eq(
    tag, b"\x31\x11\x1c\xc0\x53\xba\x0a\x79\x9c\x08\x84\x14\x8f\xd7\xec\x9d\xc3\x63\x1f\x3e\x8c\xf4\x76\xcc\xa9\x52\x1d\x4c\xcc\x51\x36\xe8",
  )
  assert_eq(
    try! @argon2.hash(
      b"password",
      b"somesalt",
      memory=32,
      passes=2,
      lanes=1,
      out_len=32,
      simd=false,
    ),
    tag,
  )
}
```

```mbt check
///|
test "Argon2i with two lanes returns fresh 32-byte tag" {
  let tag = try! @argon2.hash(
    b"hunter42",
    b"0123456789abcdef",
    kind=@argon2.Argon2i,
    memory=64,
    passes=1,
    lanes=2,
  )
  let tag2 = try! @argon2.hash(
    b"hunter42",
    b"0123456789abcdef",
    kind=@argon2.Argon2i,
    memory=64,
    passes=1,
    lanes=2,
  )
  assert_eq(tag.length(), 32)
  assert_eq(
    tag, b"\x16\x81\xa3\xff\xfb\xcb\x5c\x7a\x4f\x39\x90\x51\x0c\x68\x42\xf3\x6a\x88\x0e\x85\xde\x13\xd9\x2e\x9c\xed\x8f\x1e\x2b\x7c\xfd\x0e",
  )
  assert_eq(tag, tag2)
  assert_false(physical_equal(tag, tag2))
}
```
