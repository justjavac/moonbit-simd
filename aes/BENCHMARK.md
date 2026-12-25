# Bitsliced AES benchmarks (RustCrypto aes 0.9.4 fixslice port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Ports software **fixsliced bitsliced AES-128/192/256** (no hardware AES-NI path) after RustCrypto `aes` 0.9.4 `backends/fixslice` (bitsliced S-box Boolean circuit, ShiftRows, MixColumns, key expansion), with `simd=false` running scalar bit-plane words on all backends and `simd=true` running portable `V128` parallel bitslice batches on `native` and `wasm` (scalar fallback on `wasm-gc`/`js`). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/cipher/aes@0.5.2` plus `cipher/mode` `Ctr`  -  `mooncrypt` uses BearSSL CT64 4-block bitsliced batches in `encrypt_blocks`/`decrypt_blocks`). `ecb-*` prebuilds `Cipher` objects (round keys expanded) outside timing for all three labels and times `encrypt_blocks(view)`/`decrypt_blocks(view)` returning fresh exact-length `Bytes` with no padding; raw ECB block operations are deterministic per block (benchmarked here as a block-permutation primitive, not recommended for semantic encryption without an IV mode). `ctr-*` times stateless one-shot `ctr_xor(iv, view)` on prebuilt `Cipher` (local full-width big-endian counter block initialized inside each timed call) against `mooncrypt` fresh `Ctr::new(mc_cipher, iv)` inside each timed callback followed by `.apply(view)` (fresh `Ctr` required because `mooncrypt` `Ctr` mutates its counter on `apply`; `mc_cipher` prebuilt outside timing). Throughput uses input bytes (`GiB/s`) except 64-byte `ecb128-enc-64` in ns.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length processed per call (plaintext or ciphertext bytes for ECB, input/output bytes XORed for CTR; 64, 4096, 65536, 65537, 1048576). `param` means: input view byte offset in backing Bytes (0 or 1 for aligned/unaligned view variants; 0 otherwise).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **AES-128 ECB encrypt 64 bytes (4 blocks, offset 0, ns)** (`64:0`): median SIMD speedup **0.987x** (range 0.913–1.018x); median best-ours vs fastest comparison **2.931x** (range 1.317–36.607x)
- **AES-128 ECB encrypt 65536 bytes (offset 0)** (`65536:0`): median SIMD speedup **1.446x** (range 0.605–2.729x); median best-ours vs fastest comparison **9.081x** (range 2.353–46.497x)
- **AES-128 ECB encrypt 1048576 bytes (offset 0)** (`1048576:0`): median SIMD speedup **1.472x** (range 0.985–2.701x); median best-ours vs fastest comparison **7.182x** (range 1.487–44.158x)
- **AES-128 ECB decrypt 65536 ciphertext bytes (offset 0)** (`65536:0`): median SIMD speedup **1.673x** (range 1.022–2.881x); median best-ours vs fastest comparison **7.042x** (range 1.279–37.946x)
- **AES-256 ECB encrypt 65536 bytes (offset 0)** (`65536:0`): median SIMD speedup **1.806x** (range 0.908–2.722x); median best-ours vs fastest comparison **8.151x** (range 1.319–44.355x)
- **AES-128-CTR XOR 65536 bytes at view offset 1 with fixed 16-byte IV** (`65536:1`): median SIMD speedup **1.968x** (range 1.096–2.8x); median best-ours vs fastest comparison **9.329x** (range 1.682–33.362x)
- **AES-256-CTR XOR 1048576 bytes with fixed 16-byte IV (offset 0)** (`1048576:0`): median SIMD speedup **1.86x** (range 0.795–2.858x); median best-ours vs fastest comparison **8.78x** (range 1.374–35.921x)
- **AES-128-CTR XOR 65537 bytes including partial 1-byte tail block (offset 0)** (`65537:0`): median SIMD speedup **1.884x** (range 0.972–2.806x); median best-ours vs fastest comparison **9.782x** (range 1.534–41.198x)

## AES-128 ECB encrypt 64 bytes (4 blocks, offset 0, ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 392.868 | **392.49** | 722.202 | 1.001x | 1.84x |
| windows / wasm | 417.84* | **410.279*** | 1649.89* | 1.018x* | 4.021x* |
| windows / wasm-gc | **397.395** | 435.036* | 523.501* | 0.913x* | 1.317x* |
| windows / js | **408.12** | 419.343 | 14939.876* | 0.973x | 36.607x* |

## AES-128 ECB encrypt 65536 bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.05* | **0.106** | 0.019 | 2.137x* | 5.562x |
| windows / wasm | 0.044* | **0.119*** | 0.009* | 2.729x* | 12.599x* |
| windows / wasm-gc | **0.061*** | 0.037 | 0.026 | 0.605x* | 2.353x* |
| windows / js | **0.034** | 0.026* | 0.001* | 0.755x* | 46.497x* |

## AES-128 ECB encrypt 1048576 bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.039* | **0.105** | 0.019 | 2.701x* | 5.488x |
| windows / wasm | 0.041* | **0.079*** | 0.009 | 1.931x* | 8.876x* |
| windows / wasm-gc | 0.036 | **0.037** | 0.025 | 1.012x | 1.487x |
| windows / js | **0.034** | 0.033* | 0.001 | 0.985x* | 44.158x |

## AES-128 ECB decrypt 65536 ciphertext bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.035* | **0.102** | 0.017 | 2.881x* | 5.939x |
| windows / wasm | 0.036 | **0.083** | 0.01 | 2.295x | 8.145x |
| windows / wasm-gc | 0.031* | **0.032** | 0.025* | 1.022x* | 1.279x* |
| windows / js | 0.028* | **0.029** | 0.001* | 1.051x* | 37.946x* |

## AES-256 ECB encrypt 65536 bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.031 | **0.084** | 0.016 | 2.722x | 5.151x |
| windows / wasm | 0.029 | **0.077** | 0.007 | 2.669x | 11.15x |
| windows / wasm-gc | **0.026*** | 0.025* | 0.02* | 0.942x* | 1.319x* |
| windows / js | **0.025** | 0.022* | 0.001* | 0.908x* | 44.355x* |

## AES-128-CTR XOR 65536 bytes at view offset 1 with fixed 16-byte IV (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.037* | **0.103*** | 0.016 | 2.8x* | 6.513x* |
| windows / wasm | 0.037* | **0.099*** | 0.008* | 2.696x* | 12.144x* |
| windows / wasm-gc | 0.029* | **0.032*** | 0.019* | 1.096x* | 1.682x* |
| windows / js | 0.021* | **0.027** | 0.001 | 1.241x* | 33.362x |

## AES-256-CTR XOR 1048576 bytes with fixed 16-byte IV (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.028 | **0.08** | 0.014 | 2.858x | 5.795x |
| windows / wasm | 0.028 | **0.076*** | 0.006 | 2.724x* | 11.765x* |
| windows / wasm-gc | **0.023** | 0.023 | 0.017 | 0.995x | 1.374x |
| windows / js | **0.021** | 0.017* | 0.001 | 0.795x* | 35.921x |

## AES-128-CTR XOR 65537 bytes including partial 1-byte tail block (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.039 | **0.108** | 0.016 | 2.773x | 6.66x |
| windows / wasm | 0.035* | **0.098*** | 0.008* | 2.806x* | 12.903x* |
| windows / wasm-gc | **0.03*** | 0.03 | 0.02 | 0.995x* | 1.534x* |
| windows / js | **0.027*** | 0.026* | 0.001* | 0.972x* | 41.198x* |

## Interpretation and bottleneck notes

Initial qualitative notes (measured CI ratios and verified root causes are recorded after the CI snapshot run): bitsliced fixslice processes multiple independent blocks per Boolean S-box circuit evaluation, so block-batched `encrypt_blocks`/`decrypt_blocks` and counter-batched `ctr_xor` can parallelize across lanes cleanly without table lookups. Small block counts (`ecb128-enc-64`) pay transposition overhead over few batches. `mooncrypt` uses BearSSL CT64 4-lane batches (pure `UInt64` operations, which on `js` become BigInt if our fallback or mooncrypt path uses 64-bit words  -  record measured JS ratios and exact causes from CI data). `wasm-gc`/`js` `simd=true` runs scalar fallback for our `V128` path as documented.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
