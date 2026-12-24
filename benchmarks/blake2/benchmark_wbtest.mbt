// BLAKE2b benchmark adapters and cross-backend equivalence checks against
// `moonbitstack/mooncrypt` (`hash/blake2`, Apache-2.0, v0.5.2).
//
// Case name contract: `<workload>:<implementation>:<size>:<param>`.
// Labels: `own-scalar` (`simd=false`), `own-simd` (`simd=true`), `mooncrypt`
// (`@mc_blake2` default `kind = Blake2b` with explicit `len`). For `hash-*` workloads
// `<size>` is view byte length and `<param>` is view byte offset; for `stream-*`
// `<size>` is total input bytes and `<param>` is write chunk size. Streaming timed
// closures construct a fresh hasher per call, write pre-sliced views, and read
// non-consuming `digest()` (ours) or `finish()` (`mooncrypt`).
// Set `BLAKE2_BENCHMARK_REVERSE=1` to reverse case iteration order.

///|
/// Benchmark case tuple: `(case_name, pre_timing_verify, timed_run)`.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Exact 17 `(workload, size, param)` triples from `_build/plans_batch5/blake2.md`.
let blake2_shapes : Array[(String, Int32, Int32)] = [
  ("hash-short", 64, 0),
  ("hash-chunk", 1024, 0),
  ("hash-chunk", 1024, 1),
  ("hash-mid", 4096, 0),
  ("hash-mid", 4096, 1),
  ("hash-mid", 65536, 0),
  ("hash-mid", 65536, 1),
  ("hash-bulk", 1048576, 0),
  ("hash-bulk", 1048576, 1),
  ("hash-keyed", 4096, 0),
  ("hash-keyed", 65536, 0),
  ("hash-len32", 4096, 0),
  ("stream-64k", 65536, 1024),
  ("stream-64k", 65536, 4096),
  ("stream-1m", 1048576, 4096),
  ("stream-1m", 1048576, 16384),
  ("stream-small-chunks", 65536, 128),
]

///|
/// Implementation labels in forward order shared by every shape triple.
let bench_labels : Array[String] = ["own-scalar", "own-simd", "mooncrypt"]

///|
/// Holds the active `@bench.T` so parameterless `all_bench_cases()` closures can
/// call `keep` on the collector that times them (default used by non-bench tests).
let bench_slot : FixedArray[@bench.T] = FixedArray::make(1, @bench.Bench())

///|
/// Deterministic LCG byte buffer with fresh state per call (built outside timing).
fn bench_bytes(length : Int32, seed : UInt32) -> Bytes {
  let mut state = seed
  Bytes::makei(length, _ => {
    state = state * 1664525U + 1013904223U
    ((state >> 24) & 0xFFU).to_byte()
  })
}

///|
/// Deterministic key bytes matching Python `gen_key` (formula shared with hashlib).
fn bench_key_bytes(klen : Int32) -> Bytes {
  Bytes::makei(klen, i => ((i * 131 + 17 + klen * 7) & 0xff).to_byte())
}

///|
/// Decodes lowercase hex into freshly allocated `Bytes` (test helper).
fn bench_decode_hex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let hi = s[i * 2].to_int()
    let lo = s[i * 2 + 1].to_int()
    let h = if hi >= 'a'.to_int() {
      hi - 'a'.to_int() + 10
    } else {
      hi - '0'.to_int()
    }
    let l = if lo >= 'a'.to_int() {
      lo - 'a'.to_int() + 10
    } else {
      lo - '0'.to_int()
    }
    out[i] = ((h << 4) | l).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Collects all 17 shapes x 3 labels = 51 cases in forward plan/label order.
fn all_bench_cases() -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  let empty_key : Bytes = b""
  for shape_idx in 0..<blake2_shapes.length() {
    let (workload, size, param) = blake2_shapes[shape_idx]
    let seed = 0xB1A2E201U + shape_idx.reinterpret_as_uint() * 7919U
    if workload.has_prefix("hash-") {
      let buffer = bench_bytes(size + param + 64, seed)
      let view = buffer[param:param + size]
      let length : Int32 = if workload == "hash-keyed" ||
        workload == "hash-len32" {
        32
      } else {
        64
      }
      let key_bytes : Bytes = if workload == "hash-keyed" {
        bench_bytes(32, 0xB1A2C0DEU)
      } else {
        empty_key
      }
      let key : BytesView = key_bytes[:]
      for label in bench_labels {
        let name = "\{workload}:\{label}:\{size}:\{param}"
        let verify = fn() -> Unit raise {
          let expected = @blake2.hash(view, length~, key~, simd=false)
          let ds = @blake2.hash(view, length~, key~, simd=false)
          let dv = @blake2.hash(view, length~, key~, simd=true)
          let dm = @mc_blake2.hash(view, len=length, key~)
          assert_eq(ds, expected)
          assert_eq(dv, expected)
          assert_eq(dm, expected)
        }
        let run : () -> Unit = match label {
          "own-scalar" =>
            () => {
              let d = try! @blake2.hash(view, length~, key~, simd=false)
              bench_slot[0].keep(d)
            }
          "own-simd" =>
            () => {
              let d = try! @blake2.hash(view, length~, key~, simd=true)
              bench_slot[0].keep(d)
            }
          _ =>
            () => {
              let d = @mc_blake2.hash(view, len=length, key~)
              bench_slot[0].keep(d)
            }
        }
        out.push((name, verify, run))
      }
    } else {
      guard size % param == 0 else {
        abort("blake2 stream chunk must divide size")
      }
      let chunk_count = size / param
      let buffer = bench_bytes(size + 64, seed)
      let full_view = buffer[0:size]
      let chunks : Array[BytesView] = Array::makei(chunk_count, i => {
        buffer[i * param:(i + 1) * param]
      })
      for label in bench_labels {
        let name = "\{workload}:\{label}:\{size}:\{param}"
        let verify = fn() -> Unit raise {
          let expected = @blake2.hash(full_view, length=64, simd=false)
          let hs = @blake2.Hasher::new(length=64, simd=false)
          let hv = @blake2.Hasher::new(length=64, simd=true)
          let hm = @mc_blake2.Hasher::new(len=64)
          for i in 0..<chunk_count {
            hs.write(chunks[i])
            hv.write(chunks[i])
            hm.write(chunks[i])
          }
          let ds = hs.digest()
          let dv = hv.digest()
          let dm = hm.finish()
          assert_eq(ds, expected)
          assert_eq(dv, expected)
          assert_eq(dm, expected)
        }
        let run : () -> Unit = match label {
          "own-scalar" =>
            () => {
              let h = try! @blake2.Hasher::new(length=64, simd=false)
              for i in 0..<chunk_count {
                h.write(chunks[i])
              }
              bench_slot[0].keep(h.digest())
            }
          "own-simd" =>
            () => {
              let h = try! @blake2.Hasher::new(length=64, simd=true)
              for i in 0..<chunk_count {
                h.write(chunks[i])
              }
              bench_slot[0].keep(h.digest())
            }
          _ =>
            () => {
              let h = @mc_blake2.Hasher::new(len=64)
              for i in 0..<chunk_count {
                h.write(chunks[i])
              }
              bench_slot[0].keep(h.finish())
            }
        }
        out.push((name, verify, run))
      }
    }
  }
  out
}

///|
/// Offline Python `hashlib.blake2b` vectors `(msg_len, seed, key_len, digest_len, hex)`.
let hashlib_bench_vectors : Array[(Int32, UInt32, Int32, Int32, String)] = [
  (0, 74696U, 0, 1, "2e"),
  (0, 76661U, 0, 16, "cae66941d9efbd404e4d88758ea67670"),
  (0, 77185U, 0, 20, "3345524abf6bbe1809449224b5972c41790b6cf2"),
  (
    0, 80853U, 0, 48, "b32811423377f52d7862286ee1a72ee540524380fda1724a6f25d7978c6fd3244a6caf0498812673c5e05ef583825100",
  ),
  (
    0, 144294U, 1, 32, "82172e5fed41c7df415d48d4a75f18974eb9f26181f3162f95ffe67b246c8df5",
  ),
  (
    0, 148486U, 1, 64, "b98bc724ab4dd36e8375338c08e8227679f4ec635751f26287fd2163138ba38900e30a2ad865c815dc98707d494f2ed65f35f6827d6e0e00daedb26a4e738737",
  ),
  (
    0, 1127349U, 16, 32, "2e1035ab9a54ea9f45fa68a15afac9f8dac902d91baaf88fa3bb0a3934688224",
  ),
  (
    0, 1131541U, 16, 64, "1b4a0fa36d597a0d41831fe7591e1fd8c564ca58559468a10f3f4d84c047c6ac1bec54a81ac5e34fd289765ef58e764b5ce0dfa3c45772bdbceae80438df84cd",
  ),
  (
    0, 2175941U, 32, 32, "79b0baee0a5defd1ab4c7158a6b56281416885c792d394f757fe1b76b58a9b95",
  ),
  (
    0, 2180133U, 32, 64, "8f0daf7144327420f53310aedf6dce8860fe0990e8e09ab0a3634277d01a92e904c98ce62f1e716bf85300137e61ed958b74c0ea914f52d2c7ba5a78dfb2b345",
  ),
  (
    0, 4273125U, 64, 32, "3fd63d6490f3282f79668d82b60bea5361272d4ce754223ed678e390109eb455",
  ),
  (
    0, 4277317U, 64, 64, "c14e7d36f2814f16f604664066e58395d5b88c0f7085c624c68368daa1ca25fa30bc3a852086f2555805bb2b74b091fd8e964910ee44ed4403bff0da5470535c",
  ),
  (
    1, 2654514518U, 0, 32, "d4b098686fc9b243101e61d4b99c0ec7ade3bab54a4972881e0a23dd4a797052",
  ),
  (
    1, 2654518710U, 0, 64, "dd04be7b0cbc203b88bb81d5ed272ad6a810148c02ade289c1a92415f6287b70b9bcb7b4d5760232317bcae0b96c975fdcdb52d20e727bf655c3866af95a65a1",
  ),
  (
    1, 2654580055U, 1, 32, "cc8415203a078d52032c33b7303bca58c6d3c573d40d6240dbde5518711e9e64",
  ),
  (
    1, 2654584247U, 1, 64, "cd4e4baa02491c59cd63f6450f6c2885368e56a25f24b4d954beaabccf4caaa51753301545bbed7e89304a07126226f1742e7173dca0717f297c31f6aa521fb4",
  ),
  (
    1, 2655563110U, 16, 32, "374b0a592a93c04bc2e83b64714b55124a049db7d201847b4f088aeeba0a00ee",
  ),
  (
    1, 2655567302U, 16, 64, "0226feaad94fdd57ca9758f8d801a69ef8014d44b2ff961159f0421ba382a3d8bfe3c34bef3187f6cb226c53d1c9c9a1ad4fb4f5e2b2a9cebd9aed646e65b505",
  ),
  (1, 2656607641U, 32, 1, "9d"),
  (1, 2656609606U, 32, 16, "a550adfdc0046446e9cf9cc200f04ef3"),
  (1, 2656610130U, 32, 20, "d6355d775b31fb80446451fe872c75d5398df6bf"),
  (
    1, 2656613798U, 32, 48, "061918ad1e7f6ba00121d538a7aa456530b0c2729f326afecc742199be0ce233cb1613ecfc6aab938123a4e7dc3a3f5a",
  ),
  (
    1, 2658708886U, 64, 32, "06ebe61b531c110580e8dcee7ea9532087e0ed3df681b1f20d1c64b6ffa04c2d",
  ),
  (
    1, 2658713078U, 64, 64, "2db5195ec1968b16aeff1c62ebf19ce90227ec7aa11afc89ec48f4cbacdab49ee0f4a35cdfa030f59b6967e0164c456d20d32b3d2a32108da8ee6ce058ea986d",
  ),
  (63, 4020770391U, 0, 1, "fe"),
  (63, 4020772356U, 0, 16, "e3fa0c5021131acc69b77fc98b5fdf44"),
  (63, 4020772880U, 0, 20, "de4c638ecd766e703452ab993bce291ab652c588"),
  (
    63, 4020776548U, 0, 48, "6de0f720d36916776a00dabbda0e4116dde748fde7ac7a2cbf5abfcd09207dbc7696ccd104c8f5e730d9f4d32626e846",
  ),
  (
    63, 4020839989U, 1, 32, "361334a4ee2610805a7612caaf07a91080b852d1d2abe1aefd40bb5da2ac1d4f",
  ),
  (
    63, 4020844181U, 1, 64, "1072de7601e0e13557185e0d474c8cec067b507eccf17d856903c4ff8143532b5cc77186db01ce0d7b58ceffb0144d3c51eb6e8de5f0cb26f7eee92c55989f6e",
  ),
  (
    63, 4021823044U, 16, 32, "bf8eeea7e7511f20817ec16704b7e2318010fab8e9b6380589a076d4541d6c0d",
  ),
  (
    63, 4021827236U, 16, 64, "68cef9ebb70c0e0a45698740d761d4530344280cf466829d1f428568b3b8f85977576ae9e8aaf559bfc7c44ac8bbaf07fe221812fb57c3774ef5661f902461b2",
  ),
  (
    63, 4022871636U, 32, 32, "76ec76b328d3a93648f64d2f2c08d9f218fe8958d8a5872d906d208eb3ddcd07",
  ),
  (
    63, 4022875828U, 32, 64, "94461970670355bbb317d3aa5925298a1160ea927f147eabe00843ef3e5a5b292a1f659fa829e7584ed670c45d204d056c236e5862443cb0358c4fbfe37b3da5",
  ),
  (
    63, 4024968820U, 64, 32, "580cc8cbcc9e9f0bd9e66306c73420b41825c3202d21abb3d6650f417049a5df",
  ),
  (
    63, 4024973012U, 64, 64, "675cc7a97fd839d027ebbc932081da80ecbc5f6dfe75990a5614784ae58c52b7ef79051415dd0bf42ed2c17dfb6ba09971d39bbdf2088e71dc41ea0c3fcc3cdb",
  ),
  (
    64, 2380242917U, 0, 32, "fc4648b8a0d60710da865d6ad51a9123b66de6f04ac3a3d2a067b6192e8ac6c2",
  ),
  (
    64, 2380247109U, 0, 64, "764c4753cc5ec3d369d72385b6ad7aae5248f661fedb6fa721f23b487b2e65240e27f8fa9a6149a3ae02687f8b5ac74d52f4f67c33fd623cf7018ecfe63efd84",
  ),
  (
    64, 2380308454U, 1, 32, "d44ece11562205347bde0af78c8794987ead7511673a2e99d341b1665ecf3628",
  ),
  (
    64, 2380312646U, 1, 64, "3a3fbaf7251a57735c67f96afb13d0cf9f4b5c6ec5471f13c40b2553bd8a48bab8970dd6ae058fad2b8902fee8b457db4f6f3655d75dbeb80ee6ce8162181cfd",
  ),
  (
    64, 2381291509U, 16, 32, "f28d3fe34af23d5f9dbb0ffd9f27c7179b2b0c123d4274b0ecdcf6290c085dbb",
  ),
  (
    64, 2381295701U, 16, 64, "7b6e67a40a09821c699eb5ef8508c1fb45f3603075a727d1692aea2be052e25c28e946a70da7a9a7d7af7d2edbc1f2254eeba6238abc3b485cfc871fadf0db25",
  ),
  (64, 2382336040U, 32, 1, "5c"),
  (64, 2382338005U, 32, 16, "0ea07449dcb32ae1102f9dd28c7e7ddc"),
  (64, 2382338529U, 32, 20, "9432248cba8661a9e7ab71977a493a93cc97ecb8"),
  (
    64, 2382342197U, 32, 48, "6ba6c9fdcbd94d612fccf4662f874cc719f491a4455883802a375ecd9ae00ade5524729bc4ca0062ceddbcd36d64cb4e",
  ),
  (
    64, 2384437285U, 64, 32, "5e06a884fcfc2cadcea14ef69dbe2c523266a17a43a5f3b1a5c714bf9be2117e",
  ),
  (
    64, 2384441477U, 64, 64, "acafe5d12011b2593631f6fb93c24ef3181acbab720d437e2c87b3af54a4649f3c7e73b9205d98094b85b431125b58a48dff9b464f6986502a2ce12717239518",
  ),
  (
    65, 739711382U, 0, 32, "544aea09b315854c89db4b0d4ffa8192b01d603137fb9a96486ff82c5784eeed",
  ),
  (
    65, 739715574U, 0, 64, "1289c0d92cea97beb08b5691c0dcadf6dfbf1d650a9e74019b525b45d8f0c510ae58c2461d7c84ef1202cb4dd8e5064e426b1bf916c71bc421feb507273e6f9c",
  ),
  (65, 739772858U, 1, 1, "3c"),
  (65, 739774823U, 1, 16, "61e164770b4682b25b5797f0876b45e0"),
  (65, 739775347U, 1, 20, "5180e28eeb04f42bee3038eb87f60cb6952b94af"),
  (
    65, 739779015U, 1, 48, "87566f80030ca7ae693c3b0879b144a705f8450601e164c464dfc1137e79b449ecbc4c36d1781e2ece304c9730c8cc6e",
  ),
  (65, 740755913U, 16, 1, "ca"),
  (65, 740757878U, 16, 16, "ead45dae62a0f233fd84639482526c0c"),
  (65, 740758402U, 16, 20, "442f87e7b5b4a7b7e3b39abe47d834402681fe3d"),
  (
    65, 740762070U, 16, 48, "3114eacaa796a6fd165fa45f26c53094e99572dde7055ae540d05db417ed1ce7ee4397bdfa215341792b0526e7360f36",
  ),
  (
    65, 741808566U, 32, 32, "28dc4bfe42c9320c8f0a7e0bfffcf74737c1e233c09c32658a1a9ccff01b77ac",
  ),
  (
    65, 741812758U, 32, 64, "14445c9ded9a3fe10601f6d70762f7d62b7c48e60c784bd6f282bd30ae714727730d01344e3cf45d14fc58ee581e70e8dbb0c9788a2bbc5651240aa57291d886",
  ),
  (65, 743901689U, 64, 1, "92"),
  (65, 743903654U, 64, 16, "3974df3c00341ac6f6a379a83a729df4"),
  (65, 743904178U, 64, 20, "8fa959c4cd1fbc2f98f344db0a6c7fc165d5e1cc"),
  (
    65, 743907846U, 64, 48, "585c3f6e1f585ac75d2a955bbccee3832ce2a6fbdfe99f556357d5a0c067cc0345dba243699785fdc77db1c3f068d69c",
  ),
  (
    127, 2105971316U, 0, 32, "8061135ac4a70528a2268651ac9caca95e4dbc356634052cfdb0263f3bb8fc9c",
  ),
  (
    127, 2105975508U, 0, 64, "7e2430c1a39a7ddc52bf81e77ade51297272128d8b059e93acd85f77ee19d2333174393b0cccf4bb1dfc15bc12e7eccc3eddad93c31381ba42c02187c4ae435d",
  ),
  (
    127, 2106036853U, 1, 32, "7bf0d3e58c6128026a202a4c3d6ad3a8a42469d16a17d1d3da4d47d0579ea20e",
  ),
  (
    127, 2106041045U, 1, 64, "e15f2c1a0a4290a485b3ade572bd49f4f8ef3da8e424cc36d67f269158872459a7034add4321570ab88b69d8d2d758cc0332a2fdc594eb49ff5b7b4eed108240",
  ),
  (
    127, 2107019908U, 16, 32, "6bcbefcecd9793548beb6514c72008742637c1e65bf9b3a905c43f9d66284df6",
  ),
  (
    127, 2107024100U, 16, 64, "469b4e6bd6ee28f6c2f24ffc6441004aea483349d2bb7faadb433d028823e30be47498db1c8f3e51115c22879cf1e48a84d937462f006e01d4c991c2366582f3",
  ),
  (127, 2108064439U, 32, 1, "ce"),
  (127, 2108066404U, 32, 16, "a55db75efaebae5cbcb5748db91e28b2"),
  (127, 2108066928U, 32, 20, "6912a325fb0d330c3c54d2501cb7b586e67a9ccc"),
  (
    127, 2108070596U, 32, 48, "b70ed2092f1e438efa00187f8b60392efabce71f4b7d387b25cbba6af50df2c22f31ef60e55f01e301306ec275749717",
  ),
  (
    127, 2110165684U, 64, 32, "91f4a9d9de421fa675aeca594f76f5df0e8b4c6311b98a5cc973d82e30cc8c6d",
  ),
  (
    127, 2110169876U, 64, 64, "3cd5f027507245a789f112f9de2c4d4ca74a84e54e25c09118db8f60feae69fad924618a517f75c2f9f0a6d36d695a17422cd73c0b99e695c00b187420d3dfac",
  ),
  (
    128, 465439781U, 0, 32, "7c2c0b6d58f620f171feef2dc67cb9fea529aaf186a1364b7338a32cf053b806",
  ),
  (
    128, 465443973U, 0, 64, "866b19805b8583fea9c5acd2910bd0a2179ccef06da48138dcc1d4a884baf5d508b889541c292e6a023f8917010a76288d0d2abc8503d013d9b896944268a207",
  ),
  (128, 465501257U, 1, 1, "b3"),
  (128, 465503222U, 1, 16, "16517a039d5ea0bc0aa06ecd10579097"),
  (128, 465503746U, 1, 20, "ef9c876f3f1f2ac9124a657cbb8fd46e9fbb16d2"),
  (
    128, 465507414U, 1, 48, "a43376ccc7c7e3d4825b11187889155251b2753e2e82917fb895ebe622ea4489ad54b13c156cf7f3995eb44b78091844",
  ),
  (128, 466484312U, 16, 1, "5b"),
  (128, 466486277U, 16, 16, "635e3fc6cd95c801bc53df313e8efeda"),
  (128, 466486801U, 16, 20, "52d2ba50c6f30c52ef470e09d7d3e2a52e626265"),
  (
    128, 466490469U, 16, 48, "ab9447cf696b96eccd6015973582d9a0beeb1e9a5580bef92354fa80e16b4ec3b89e584396bae7567902e1f335dcd805",
  ),
  (
    128, 467536965U, 32, 32, "63926c1e2a048e5d761b3e69223c6da2cd8da0d0f0740b831d6dc9cad12440c6",
  ),
  (
    128, 467541157U, 32, 64, "9049a13139a8661a4c8ecd8fdc7b72c527b0cd0e9f27ab6407f4ffabd7f93eeafd4e678e84508ef31b1c1cd4e05a854f80f0a29103104f5126d40d325e8b6f73",
  ),
  (128, 469630088U, 64, 1, "48"),
  (128, 469632053U, 64, 16, "e8187d5d0544a83367d249ab2c935a6a"),
  (128, 469632577U, 64, 20, "642b4e69047c57911c64a657fde1c843d1b4f64b"),
  (
    128, 469636245U, 64, 48, "0a055c039c2abdc4043efab99811180274c716e1c1c46f7224cf3d780829bc0d3c9cd41e6106596959a6887cffcb1097",
  ),
  (129, 3119871481U, 0, 1, "b3"),
  (129, 3119873446U, 0, 16, "c86a5cbf130e3536f44e4dfb6ff46e2e"),
  (129, 3119873970U, 0, 20, "10770ed919dcb192df92e73dca4b5bff21f7cc29"),
  (
    129, 3119877638U, 0, 48, "bf7e0171ec1feb62b182cff00b3b0440f4336c74d333511aa4145e6a2e8e26b784ce908964f7088ab0df180bc2863a46",
  ),
  (
    129, 3119941079U, 1, 32, "944af2735cb49eac971fcee7389907386239a71531857e991a0f703e3c5cf952",
  ),
  (
    129, 3119945271U, 1, 64, "98bb406a473aada142ae7a2fbe0e5e833753492dd286e1e47c0837cd5ff0a04cdb2bc974fbcd317a597bc8d1a971db8b5ce6ac497038f9f3b21147a0b6318dd7",
  ),
  (
    129, 3120924134U, 16, 32, "bc4ced0ac6604d9890e963ff5b6005133da9364f62c1810e405e32f7bd142c9b",
  ),
  (
    129, 3120928326U, 16, 64, "346fe2b4df8b22106b607cbbb1008a0b870c0ac1963dddf040f2a50116607e9d3e9cf5caa11019ce5dcc89ff723968beddca676fae3fb3d2deecb2180cc2040b",
  ),
  (
    129, 3121972726U, 32, 32, "78abfdb0e07df3b1ffec4dd4c60f4dcf50c2740c9a9d7be711f7cd070c51c3d2",
  ),
  (
    129, 3121976918U, 32, 64, "d0e806b03aec1ae61509541f9ad5ea83bfee1d0c93b212cae362d75f8de3119f4ea0aa00547871177f6dffc910295b5fe4dc4bc53b73e4c7c8ee054b10bf790a",
  ),
  (
    129, 3124069910U, 64, 32, "3bd71e5c6809c3fa527744b28b8810386a6dfff45ea8b4cb6a98d28268eae7d5",
  ),
  (
    129, 3124074102U, 64, 64, "2f778cc3ceb951955e5fa445ed1af6fe650d98fb779b489529fe99d5f6c8d25028c2a2260a908de5ae9f93d25a878c6accf6a833e43c03002a04c80749c78ab4",
  ),
  (255, 2571328279U, 0, 1, "20"),
  (255, 2571330244U, 0, 16, "12aa0c48224324a343e03dfe1e66e4a3"),
  (255, 2571330768U, 0, 20, "7899910e34b8b606fcfb2ec668ce1c2f30e6e274"),
  (
    255, 2571334436U, 0, 48, "e2a082d420481779a58afcec2c5fa2570491eeb2bb4335df01b96aa6229af3037ef386ac3cc965d1d6acdd0b59e52436",
  ),
  (
    255, 2571397877U, 1, 32, "efc39e461e693ce29dfe4d2b64dca97e2e25a32520c1a3148427c91663eacf27",
  ),
  (
    255, 2571402069U, 1, 64, "94dce1bd9330fde908d155837906ee560a7cb2ea4261ab333c612758280629f9e0c1040b6e116badf64d3dda773b5b4a5ae00497fbf88749945b8f5bcb2ef8ed",
  ),
  (
    255, 2572380932U, 16, 32, "d715bd9c005216405c3f3709b2363ba5f89c2f8f6bc9c16054f446549ec12dbd",
  ),
  (
    255, 2572385124U, 16, 64, "c404fe429cace80fee9d0d69075613b3330949525e265b7fe7a0f82df533382b60e2d680616b707429364c5b307c0920995537f5007e40994493a5a0e5afd267",
  ),
  (
    255, 2573429524U, 32, 32, "da95eaf7ec27905e10c00a3856fe4f349742bb1d89599dedea45af879de5db74",
  ),
  (
    255, 2573433716U, 32, 64, "2b094f384d25cfa83aac69a76a0c6d844c5798debef155355020142271d8bec2a03594da872b23b1fd4e8958ef3b277abadbc11d1f79ebd1b61c9f89feba0fb2",
  ),
  (
    255, 2575526708U, 64, 32, "09cf65352c43a2bf55b40ecbc1b323ccb672952f0ccd4f5bdec29045dbfbc8ba",
  ),
  (
    255, 2575530900U, 64, 64, "99827b954f2d7b987ca0cfc488658d723a2826a4bc2ef564bded88b1c3839ba8970806ff9ec959002130f9c85010ea3bf708b1575ef632eb226be37c97536584",
  ),
  (
    256, 930800805U, 0, 32, "3eb9c0b0b2e6bfddd89d9cdf085097e86ec7e47001c1db0936d1018e453b10be",
  ),
  (
    256, 930804997U, 0, 64, "6748722bb871b61dbce22cb71408fc808243bbc9212f9efb0a1bd123978f41462e28541b6b14e59d3a8176a9305d20a5ee2911d96f2e80f899730a4fc79a3f72",
  ),
  (
    256, 930866342U, 1, 32, "24f3ff514fa17a3115e57d628c7ad51f4af248c4765a053c2aef10885623b68a",
  ),
  (
    256, 930870534U, 1, 64, "c84712d1b1e533688bcec81370aa86682519d1ea26fd606fdb783015a2ebdbf12c29a50d4c3bd3945853bf24738da2c2d1dbbb8e17332c4447ca9f285bb0b72c",
  ),
  (
    256, 931849397U, 16, 32, "95c86a75361d01669200974268e532e6d0b0d2cd171d6477e20a207500cd2241",
  ),
  (
    256, 931853589U, 16, 64, "079314440c9c4873f170c35d063d1d1a27ff5e229ea6af5044bb6ba4daa637333e859e894f0f006b2f5e80e319964c8a4fe48aa7d0462d46c4edd6a79aa7c38d",
  ),
  (256, 932893928U, 32, 1, "2e"),
  (256, 932895893U, 32, 16, "6a219f463ebeaaecc85d6d6de1f5f68b"),
  (256, 932896417U, 32, 20, "88398878bb44b261e0d3576122765fbf371e20d7"),
  (
    256, 932900085U, 32, 48, "036c3c27df621c402755a5dad885212e28e12ccad1139522ea468afe63373676e47c811698fff61a18e3229abc1314d8",
  ),
  (
    256, 934995173U, 64, 32, "3223938a5d45be55c98c70810e50353ac69e53faff333ddf61ff30bc6703e2a8",
  ),
  (
    256, 934999365U, 64, 64, "fdb1d713ffe3e3a04cd2bd629d92b6ad024da2d6168b0fe2d0460ad14d94b9a40096bbd322c166e53562efd6a510f748b35c51df2d2c4f09cc170c885723db3a",
  ),
  (
    257, 3585236566U, 0, 32, "a1a3a15dbcd2f21504a24f0ef7429f1e35f510223045bbb8c2508d2335f7073c",
  ),
  (
    257, 3585240758U, 0, 64, "f38744733ac0928bede31b1176150771b605d929ee7966e156d66112238886d8867d31d30def173dcea2aff91bee8c4edbca0fe6c78e0b1ce4aee5b2d1b3f123",
  ),
  (257, 3585298042U, 1, 1, "99"),
  (257, 3585300007U, 1, 16, "d1a4d78a8546babc6c7e3276ff1d00f7"),
  (257, 3585300531U, 1, 20, "7920f52aa7fcab98e9759b54e3260fdf980a6a0c"),
  (
    257, 3585304199U, 1, 48, "7e8206129ecbce874f7a69a0cccae0ad5d90bc385d86675190075ac0b7b559f08cc596e51394a081a51189ac7d5c3964",
  ),
  (257, 3586281097U, 16, 1, "c1"),
  (257, 3586283062U, 16, 16, "622d4b966959e3ee2c6306e4192772e3"),
  (257, 3586283586U, 16, 20, "9cc20f586356c51f6f7c68dc152e9ac0950f3bbe"),
  (
    257, 3586287254U, 16, 48, "c952f57db0f74f56da06913faeb33de46137df9117e91274be833dab4b4a350b26da1b97ae2b3a5650ab9d092d109363",
  ),
  (
    257, 3587333750U, 32, 32, "69c0cc03cc5b2a9e297b7e8bc011a8e7403e2a3f651e47e771f44b7d1fdf82b9",
  ),
  (
    257, 3587337942U, 32, 64, "3d1abf41662cba608a91cce0977cf99448b264a3cea32506680d505ed154821921735966ea31a67d9cb92463341f8038b285e4d605d1c5a602f82e23280be93e",
  ),
  (257, 3589426873U, 64, 1, "8d"),
  (257, 3589428838U, 64, 16, "a07b682bc8b92656612cac018e868dc2"),
  (257, 3589429362U, 64, 20, "ac26cf44435e2a1c0387a12ba1276b5c71c108cb"),
  (
    257, 3589433030U, 64, 48, "2c28a81d4b8f64389207c991b06050622a73a2082ab86702fdec011bb46b2c0197e69ef4175391569ea3e63cba381faf",
  ),
  (
    1024, 3722966949U, 0, 32, "9c201bf846d4765344aff60d1edfc02bdc03fca5642dbf934e87387397b56568",
  ),
  (
    1024, 3722971141U, 0, 64, "3aa8f513a9d91dc20c1e63baa506f270b3388a393b8e63bf5b61cda20d5f105e281e0d33f8b139e0ffda9ebd113bec4e08b7ec0f1d7bd042e2684694e5434bbc",
  ),
  (
    1024, 3723032486U, 1, 32, "3bbeed7694c0b7f39dffd42e4ad70d5c1a94e1897abec55b7b6e17cef90f150a",
  ),
  (
    1024, 3723036678U, 1, 64, "334520da9161518da7fca0aa6d46551a17f97fb1e2f332cf83e6fd43533ce6b6ae4ca39f7fdb8fae6ad5f2e3d20566864fb98d83baccf5a8c295876600e3a79a",
  ),
  (
    1024, 3724015541U, 16, 32, "6eeda36cac2949b071a2ea0d7aed628573bae57e8a62c5444f794f203f8d92b2",
  ),
  (
    1024, 3724019733U, 16, 64, "4a217bde0c7584cfed3fdf160f156d24381753deadc4d4bf8ba9e1fedaa8786447a21bab526f49487d0daf3f32261274950c5c26b27347782598345512952017",
  ),
  (1024, 3725060072U, 32, 1, "90"),
  (1024, 3725062037U, 32, 16, "e5db02d6bdc3d1cb2307a8b2c7443d6e"),
  (1024, 3725062561U, 32, 20, "be720920b71b033404e79ca6889ca3953dbbbf7a"),
  (
    1024, 3725066229U, 32, 48, "798ad9d61d1bda33ea69f3a580280c39f0cd38bff308351ac8b5998a5e1c72dd4c0fb543139e8e411d6271c05c9a277c",
  ),
  (
    1024, 3727161317U, 64, 32, "97c565097adc9be7e6eb6ca19640b5b66bce23407d87b3a72585e3ca714f6432",
  ),
  (
    1024, 3727165509U, 64, 64, "9b98d581ef5c475c32cb41a99ac355d878de4692fd741503b227ee423f6e70c857b030e637f264df7740103a47add2c50a93a188b9c32c5eaa5d61d30e995594",
  ),
]

///|
test "blake2 benchmark inventory has exact 51 unique names and verified adapters" {
  assert_eq(blake2_shapes.length(), 17)
  bench_slot[0] = @bench.Bench()
  let cases = all_bench_cases()
  assert_eq(cases.length(), 51)
  for i in 0..<cases.length() {
    let (name, verify, run) = cases[i]
    assert_eq(name.split(":").count(), 4)
    verify()
    run()
    for j in (i + 1)..<cases.length() {
      let (other_name, _, _) = cases[j]
      assert_true(name != other_name)
    }
  }
}

///|
test "hashlib ground-truth vectors match ours and mooncrypt on all backends" {
  assert_true(hashlib_bench_vectors.length() >= 120)
  for i in 0..<hashlib_bench_vectors.length() {
    let (ml, seed, kl, dl, expected_hex) = hashlib_bench_vectors[i]
    let msg = bench_bytes(ml, seed)
    let key = bench_key_bytes(kl)
    let expected = bench_decode_hex(expected_hex)
    assert_eq(
      try! @blake2.hash(msg[:], length=dl, key=key[:], simd=false),
      expected,
    )
    assert_eq(
      try! @blake2.hash(msg[:], length=dl, key=key[:], simd=true),
      expected,
    )
    assert_eq(@mc_blake2.hash(msg[:], len=dl, key=key[:]), expected)
    // Streaming cross-check with both hasher APIs and mooncrypt non-consuming finish
    let chunk = [1, 63, 128, 1000][i % 4]
    let ho = try! @blake2.Hasher::new(length=dl, key=key[:], simd=false)
    let hv = try! @blake2.Hasher::new(length=dl, key=key[:], simd=true)
    let hm = @mc_blake2.Hasher::new(len=dl, key=key[:])
    let mut pos = 0
    while ml - pos > chunk {
      ho.write(msg[pos:pos + chunk])
      hv.write(msg[pos:pos + chunk])
      hm.write(msg[pos:pos + chunk])
      pos += chunk
    }
    ho.write(msg[pos:ml])
    hv.write(msg[pos:ml])
    hm.write(msg[pos:ml])
    assert_eq(hm.finish(), expected)
    assert_eq(ho.digest(), expected)
    assert_eq(hv.digest(), expected)
    assert_eq(hm.finish(), hm.finish())
  }
}

///|
test "cross-check mooncrypt one-shot and streaming on ~320 combinations on all backends" {
  let key_lens = [0, 1, 2, 16, 31, 32, 63, 64]
  let offsets = [0, 1, 3, 7, 15]
  let key_offsets = [0, 1, 5]
  let msg_choices = [
    0, 1, 2, 63, 64, 65, 127, 128, 129, 255, 256, 257, 511, 512, 1024, 2048,
  ]
  let raw = bench_bytes(4096, 0x1234ABCDU)
  let kraw = bench_bytes(128, 0x55AA77EEU)
  for k in 0..<320 {
    let l = k * 7 % 64 + 1
    let kl = key_lens[k % key_lens.length()]
    let ml = if k < msg_choices.length() {
      msg_choices[k]
    } else {
      k * 37 % 2048
    }
    let off = offsets[k % offsets.length()]
    let koff = key_offsets[k % key_offsets.length()]
    let view = raw[off:off + ml]
    let kview = kraw[koff:koff + kl]
    let mc_one = @mc_blake2.hash(view, len=l, key=kview)
    assert_eq(try! @blake2.hash(view, length=l, key=kview, simd=false), mc_one)
    assert_eq(try! @blake2.hash(view, length=l, key=kview, simd=true), mc_one)

    let hm = @mc_blake2.Hasher::new(len=l, key=kview)
    let hs = try! @blake2.Hasher::new(length=l, key=kview, simd=false)
    let hv = try! @blake2.Hasher::new(length=l, key=kview, simd=true)
    let mut state = (k.to_uint64() + 17UL) * 0x9E3779B97F4A7C15UL
    let mut at = 0
    while at < ml {
      state = state * 6364136223846793005UL + 1442695040888963407UL
      let want = ((state >> 33) % 300UL).to_int() + 1
      let rem = ml - at
      let take = if rem < want { rem } else { want }
      let part = view[at:at + take]
      hm.write(part)
      hs.write(part)
      hv.write(part)
      // Intermittent non-consuming mid-stream reads must agree and not disturb state
      if at % 5 == 0 {
        assert_eq(hm.finish(), hs.digest())
        assert_eq(hv.digest(), hs.digest())
      }
      at += take
    }
    assert_eq(hm.finish(), mc_one)
    assert_eq(hs.digest(), mc_one)
    assert_eq(hv.digest(), mc_one)
    // Continue after finish/digest and compare
    let tail = bench_bytes(k % 200, k.reinterpret_as_uint())
    hm.write(tail[:])
    hs.write(tail[:])
    hv.write(tail[:])
    assert_eq(hs.digest(), hm.finish())
    assert_eq(hv.digest(), hm.finish())
    // reset on mooncrypt hasher too (non-consuming / independent states)
    hs.reset()
    hv.reset()
    hs.write(view)
    hv.write(view)
    assert_eq(hs.digest(), mc_one)
    assert_eq(hv.digest(), mc_one)
  }
}

///|
test "bench blake2 public APIs" (bench : @bench.T) {
  bench_slot[0] = bench
  let reversed = @env.get_env_var("BLAKE2_BENCHMARK_REVERSE") == Some("1")
  let cases = all_bench_cases()
  for i in 0..<cases.length() {
    let (name, verify, run) = cases[if reversed {
        cases.length() - i - 1
      } else {
        i
      }]
    verify()
    bench.bench(name~, run)
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
