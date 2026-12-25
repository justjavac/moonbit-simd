///|
/// Deterministic input bytes for cross-checking `pbkdf2` against core `crypto/pbkdf2`.
fn cc_input_bytes(n : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out[i] = ((i * 97 + seed * 53 + i % 17 * 7) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
test "pbkdf2 cross-check own-scalar own-simd and core across parameter matrix" {
  let pw_lens = [0, 1, 15, 63, 64, 65, 100, 130]
  let salt_lens = [0, 1, 7, 16, 51, 52, 64, 130]
  let iters = [1, 2, 3, 4, 7, 16, 32, 100]
  let key_lens = [
    1, 15, 16, 31, 32, 33, 63, 64, 65, 96, 97, 127, 128, 129, 160, 255,
  ]
  let mut count = 0
  for i in 0..<96 {
    let plen = pw_lens[i % pw_lens.length()]
    let slen = salt_lens[(i / 3 + i % 5) % salt_lens.length()]
    let it = iters[(i * 3 + i / 8) % iters.length()]
    let kl = key_lens[(i * 5 + i / 16) % key_lens.length()]
    let pw_full = cc_input_bytes(plen + 23, i + 1)
    let salt_full = cc_input_bytes(slen + 31, i + 101)
    let po = i * 7 % 16
    let so = i * 11 % 13
    let pw_view = pw_full[po:po + plen]
    let salt_view = salt_full[so:so + slen]
    assert_eq(pw_view.length(), plen)
    assert_eq(salt_view.length(), slen)
    let rs = @pbkdf2.key(pw_view, salt_view, iter=it, key_len=kl, simd=false)
    let rv = @pbkdf2.key(pw_view, salt_view, iter=it, key_len=kl, simd=true)
    let rc = @core_pbkdf.key(
      @core_crypto.Sha256,
      password=pw_view,
      salt=salt_view,
      iter=it,
      key_len=kl,
    )
    assert_eq(rs.length(), kl)
    assert_eq(rv, rs)
    assert_eq(rc, rs)
    count += 1
  }
  assert_eq(count, 96)
}

///|
test "pbkdf2 cross-check exact 12 benchmark shapes against core" {
  let pw = make_bench_pw()
  let salt = make_bench_salt()
  let pw_view : BytesView = pw[:]
  let salt_view : BytesView = salt[:]
  for row in pbkdf2_shapes {
    let (workload, size, param) = row
    assert_true(workload.has_prefix("pbkdf2"))
    let rs = @pbkdf2.key(
      pw_view,
      salt_view,
      iter=size,
      key_len=param,
      simd=false,
    )
    let rv = @pbkdf2.key(
      pw_view,
      salt_view,
      iter=size,
      key_len=param,
      simd=true,
    )
    let rc = @core_pbkdf.key(
      @core_crypto.Sha256,
      password=pw_view,
      salt=salt_view,
      iter=size,
      key_len=param,
    )
    assert_eq(rs.length(), param)
    assert_eq(rv, rs)
    assert_eq(rc, rs)
  }
}
