# justjavac/aes examples

Bitsliced AES-128/192/256 in pure MoonBit with a scalar `u32` kernel and a
`V128` `i64x2` 8-block SIMD kernel on `native` and `wasm`.

```mbt check
///|
test "AES-128 single-block KAT and raw block roundtrip" {
  let key = b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f"
  let pt = b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff"
  let ct = b"\x69\xc4\xe0\xd8\x6a\x7b\x04\x30\xd8\xcd\xb7\x80\x70\xb4\xc5\x5a"
  let c = @aes.Cipher::new(key, simd=true)
  let cs = @aes.Cipher::new(key, simd=false)
  assert_eq(c.encrypt_block(pt), ct)
  assert_eq(c.decrypt_block(ct), pt)
  assert_eq(c.encrypt_blocks(pt + pt), ct + ct)
  assert_eq(c.encrypt_blocks(pt + pt), cs.encrypt_blocks(pt + pt))
  assert_eq(c.decrypt_blocks(c.encrypt_blocks(pt + pt)), pt + pt)
}
```

```mbt check
///|
test "AES-CTR is one-shot stateless and copy is independent" {
  let key = b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f"
  let iv = b"\xf0\xf1\xf2\xf3\xf4\xf5\xf6\xf7\xf8\xf9\xfa\xfb\xfc\xfd\xfe\xff"
  let c = @aes.Cipher::new(key)
  let branch = c.copy()
  let msg = b"ctr message of arbitrary length"
  let enc = c.ctr_xor(iv, msg)
  assert_eq(branch.ctr_xor(iv, msg), enc)
  assert_eq(c.ctr_xor(iv, enc), msg)
  assert_eq(c.ctr_xor(iv, b""), b"")
}
