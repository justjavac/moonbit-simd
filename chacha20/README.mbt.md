# justjavac/chacha20 examples

```mbt check
///|
test "encrypt and decrypt with a reusable cipher" {
  let key = b"01234567890123456789012345678901"
  let nonce = b"0123456789ab"
  let cipher = try! @chacha20.Cipher::new(key)
  let msg = b"pure MoonBit ChaCha20"
  let encrypted = try! cipher.xor(msg, nonce~, counter=1U)
  assert_eq(try! cipher.xor(encrypted, nonce~, counter=1U), msg)
}

///|
test "RFC 8439 block vector and one-shot xor" {
  let key = Bytes::makei(32, i => i.to_byte())
  let nonce = b"\x00\x00\x00\x09\x00\x00\x00\x4a\x00\x00\x00\x00"
  let cipher = try! @chacha20.Cipher::new(key)
  let block = try! cipher.block(1U, nonce~)
  assert_eq(block[:4], b"\x10\xf1\xe7\xe4")
  let zeros = Bytes::make(64, b'\x00')
  assert_eq(try! @chacha20.xor(zeros, key~, nonce~, counter=1U), block)
}
```
