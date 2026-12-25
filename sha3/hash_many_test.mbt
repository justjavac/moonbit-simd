///|
test "hash_many empty and fresh array identity" {
  let empty : Array[BytesView] = []
  let a = @sha3.hash_many(empty, simd=false)
  let b = @sha3.hash_many(empty, simd=true)
  assert_eq(a.length(), 0)
  assert_eq(b.length(), 0)
  assert_false(physical_equal(a, b))
}

///|
test "hash_many heterogeneous anchor batch matches embedded Python hashlib hex" {
  let lens = [0, 1, 135, 136, 137, 1000, 2, 271, 272, 273, 7, 544, 0, 136, 135]
  let offs = [0, 7, 14, 5, 12, 3, 10, 1, 8, 15, 6, 13, 4, 11, 2]
  let exp_hex = [
    "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a", "a75e7c3151b59d086e1aa92ea7423fc90470614b997f4d1a5e465591992a0871",
    "562ec9f14f2d063f9fad070fe68fcd627d8e657eae350531c6599d38ed1905aa", "8581cffa4322069d398bfd58307cae9a0b6d80f4c17be5a8b406ff915c587bd9",
    "94733064310ea80ec0f4be8e41daf2c75c0ff70ceb374bad3467b484b43dce1e", "37f1dae169b2eba3208be1f70b098af1fa1c58a9e968e4559eda183ad908e340",
    "01b5fa699b4e74d59afef0bc3a7bb557935bca36151143bb77a30944b4f310e7", "8e52266dcb02722e6a62b82fd4e243e928c31cbab0971e6fe68f396e65ecb9fd",
    "d105ca32dd1e9b8cdb892deb4cfd14d5339de559eb9abc7958a3e34897c7d5b2", "421dd42e18a064aaee3cb6aa4f4a7a5a965093e5a5b83719a27a3136131da3cf",
    "cc82a560137721a84c01f87d2fa4a60e29b72faa9ef989ae4eb2ac9c3bb789eb", "008ba8c8e4dd3cfcf2156ef653a394a73f4be03025db4a95ba90f268a5532796",
    "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a", "f118e7b857565d9c428ee9b59300f966c4bba1e3904b628cc93b23b7f15e029c",
    "7117bd9c5ed83ec3f43e76451f9101e6f6ddf8616d93c7203cb22012e333a612",
  ]
  let views : Array[BytesView] = []
  for j in 0..<lens.length() {
    let b = t_lcg_bytes(lens[j] + 32, 0xABC000UL + j.to_uint64() * 977UL)
    views.push(b[offs[j]:offs[j] + lens[j]])
  }
  let r_simd = @sha3.hash_many(views, simd=true)
  let r_scalar = @sha3.hash_many(views, simd=false)
  assert_eq(r_simd.length(), lens.length())
  assert_eq(r_simd, r_scalar)
  for j in 0..<lens.length() {
    let want = t_hex_bytes(exp_hex[j])
    assert_eq(r_simd[j], want)
    assert_eq(r_scalar[j], want)
    assert_eq(r_simd[j], @sha3.hash(views[j], simd=false))
    assert_eq(r_simd[j], @core_sha3.sum256(views[j]))
  }
}

///|
test "hash_many odd and even counts and mixed lengths with random view offsets" {
  let counts = [1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 31, 32, 33, 65]
  let pool = [0, 1, 135, 136, 137, 1000, 2, 271, 272, 273, 0, 136]
  let backing = t_lcg_bytes(120000, 0x2468ACEUL)
  let mut rng : UInt64 = 0x99887766UL
  for cnt in counts {
    for uniform in [true, false] {
      let views : Array[BytesView] = []
      for j in 0..<cnt {
        rng = rng * 6364136223846793005UL + 1442695040888963407UL
        let ln = if uniform { 137 } else { pool[(j * 5 + 3) % pool.length()] }
        rng = rng * 6364136223846793005UL + 1442695040888963407UL
        let off = (rng % 16UL).to_int()
        views.push(backing[off:off + ln])
      }
      let snapshot_starts : Array[Int32] = []
      for v in views {
        snapshot_starts.push(v.start_offset())
      }
      let r_false = @sha3.hash_many(views, simd=false)
      let r_true = @sha3.hash_many(views, simd=true)
      assert_eq(r_true.length(), cnt)
      assert_eq(r_false.length(), cnt)
      assert_eq(r_true, r_false)
      assert_false(physical_equal(r_true, r_false))
      for j in 0..<cnt {
        assert_eq(r_true[j], @sha3.hash(views[j], simd=false))
        assert_eq(r_true[j], @core_sha3.sum256(views[j]))
        assert_false(physical_equal(r_true[j], r_false[j]))
        assert_eq(views[j].start_offset(), snapshot_starts[j])
      }
    }
  }
}

///|
test "hash_many thousands of random heterogeneous messages match scalar and core" {
  let backing = t_lcg_bytes(150000, 0x13579BUL)
  let pool = [
    0, 1, 2, 7, 8, 63, 64, 127, 134, 135, 136, 137, 138, 271, 272, 273, 500,
  ]
  let mut rng : UInt64 = 0xABCDEF12345UL
  let mut total_msgs = 0
  for _batch in 0..<220 {
    rng = rng * 6364136223846793005UL + 1442695040888963407UL
    let cnt = (rng % 71UL).to_int()
    let views : Array[BytesView] = []
    for _j in 0..<cnt {
      rng = rng * 6364136223846793005UL + 1442695040888963407UL
      let ln = if (rng & 1UL) == 0UL {
        pool[((rng >> 8) % pool.length().to_uint64()).to_int()]
      } else {
        ((rng >> 16) % 1201UL).to_int()
      }
      rng = rng * 6364136223846793005UL + 1442695040888963407UL
      let off = (rng % 16UL).to_int()
      views.push(backing[off:off + ln])
    }
    let a = @sha3.hash_many(views, simd=false)
    let b = @sha3.hash_many(views, simd=true)
    assert_eq(a, b)
    for j in 0..<cnt {
      assert_eq(b[j], @sha3.hash(views[j], simd=false))
      assert_eq(b[j], @core_sha3.sum256(views[j]))
      total_msgs += 1
    }
  }
  assert_true(total_msgs > 5000)
}

///|
test "hash_many never mutates inputs and repeated calls do not leak scratch state" {
  let b1 = t_lcg_bytes(20000, 11UL)
  let b2 = t_lcg_bytes(20000, 22UL)
  let snap1 = t_lcg_bytes(20000, 11UL)
  let v1 : Array[BytesView] = [b1[0:300], b1[7:143], b1[20:20], b1[100:136]]
  let v2 : Array[BytesView] = [b2[0:300], b2[7:143], b2[20:20], b2[100:136]]
  let r1a = @sha3.hash_many(v1, simd=true)
  let r2 = @sha3.hash_many(v2, simd=true)
  let r1b = @sha3.hash_many(v1, simd=true)
  let r1s = @sha3.hash_many(v1, simd=false)
  assert_eq(r1a, r1b)
  assert_eq(r1a, r1s)
  assert_true(r1a[0] != r2[0] || v1[0] == v2[0])
  assert_eq(b1, snap1)
}
