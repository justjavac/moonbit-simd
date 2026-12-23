# ChaCha20 benchmarks (RFC 8439, chacha20 0.10.2 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

`stream` and `block` use `Cipher` instances prebuilt outside timing for every label, while every `xor` call allocates its fresh output `Bytes` inside timing. `setup-xor` includes `Cipher::new(key)` inside the timer for all three labels. All timed calls use fixed nonce/counter inputs and verify identical output against an independent ChaCha20 reference before timing.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input bytes read per call for `stream`/`setup-xor`; keystream bytes produced per block (64) for `block` (not input bytes read). `param` means: view byte offset for `stream` (0 or 1) and `setup-xor` (0); block counter value for `block` (0 or 1). XOR counter is fixed to 1.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **stream xor (prebuilt Cipher), 64 bytes at offset 0** (`64:0`): median SIMD speedup **0.999x** (range 0.66–1.045x); median best-ours vs fastest comparison **4.212x** (range 3.428–7.104x)
- **stream xor (prebuilt Cipher), 256 bytes at offset 0** (`256:0`): median SIMD speedup **1.138x** (range 0.998–1.874x); median best-ours vs fastest comparison **5.366x** (range 4.05–16.342x)
- **stream xor (prebuilt Cipher), 4096 bytes at offset 0** (`4096:0`): median SIMD speedup **1.188x** (range 0.953–2.199x); median best-ours vs fastest comparison **6.498x** (range 3.881–20.497x)
- **stream xor (prebuilt Cipher), 1048576 bytes at offset 0** (`1048576:0`): median SIMD speedup **1.13x** (range 0.949–2.169x); median best-ours vs fastest comparison **5.937x** (range 3.801–20.076x)
- **stream xor (prebuilt Cipher), 1048576 bytes at offset 1** (`1048576:1`): median SIMD speedup **1.13x** (range 0.972–2.059x); median best-ours vs fastest comparison **6.437x** (range 3.772–21.69x)
- **setup-xor (Cipher::new + xor), 4096 bytes** (`4096:0`): median SIMD speedup **1.147x** (range 0.877–2.168x); median best-ours vs fastest comparison **6.674x** (range 4.012–20.028x)
- **setup-xor (Cipher::new + xor), 1048576 bytes** (`1048576:0`): median SIMD speedup **1.149x** (range 0.929–2.202x); median best-ours vs fastest comparison **5.855x** (range 3.685–20.625x)
- **block, one 64-byte keystream block (counter 0)** (`64:0`): median SIMD speedup **1.012x** (range 0.863–1.15x); median best-ours vs fastest comparison **4.981x** (range 3.258–7.308x)

## stream xor (prebuilt Cipher), 64 bytes at offset 0 (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 164.598 | **163.797** | 582.532 | 1.005x | 3.556x |
| windows / wasm | 158.087 | **151.278** | 1074.628 | 1.045x | 7.104x |
| windows / wasm-gc | **134.534** | 135.365 | 461.23 | 0.994x | 3.428x |
| windows / js | **215.022** | 325.643 | 1046.471 | 0.66x | 4.867x |

## stream xor (prebuilt Cipher), 256 bytes at offset 0 (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.596 | **0.752** | 0.127 | 1.262x | 5.922x |
| windows / wasm | 0.531 | **0.996** | 0.061 | 1.874x | 16.342x |
| windows / wasm-gc | 0.522 | **0.529** | 0.131* | 1.013x | 4.05x* |
| windows / js | **0.264*** | 0.264* | 0.055* | 0.998x* | 4.81x* |

## stream xor (prebuilt Cipher), 4096 bytes at offset 0 (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.751 | **1.027** | 0.141 | 1.368x | 7.288x |
| windows / wasm | 0.616* | **1.355** | 0.066 | 2.199x* | 20.497x |
| windows / wasm-gc | **0.55** | 0.524* | 0.142 | 0.953x* | 3.881x |
| windows / js | 0.358* | **0.361** | 0.063* | 1.008x* | 5.707x* |

## stream xor (prebuilt Cipher), 1048576 bytes at offset 0 (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.648 | **0.81** | 0.136 | 1.25x | 5.965x |
| windows / wasm | 0.628 | **1.362** | 0.068 | 2.169x | 20.076x |
| windows / wasm-gc | 0.495 | **0.5** | 0.131 | 1.009x | 3.801x |
| windows / js | **0.379*** | 0.36* | 0.064 | 0.949x* | 5.909x* |

## stream xor (prebuilt Cipher), 1048576 bytes at offset 1 (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.646 | **0.816*** | 0.133 | 1.263x* | 6.155x* |
| windows / wasm | 0.643 | **1.323** | 0.061* | 2.059x | 21.69x* |
| windows / wasm-gc | **0.492** | 0.491 | 0.13 | 0.998x | 3.772x |
| windows / js | **0.399*** | 0.388* | 0.059* | 0.972x* | 6.719x* |

## setup-xor (Cipher::new + xor), 4096 bytes (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 5184.915 | **3753.077** | 26770.781 | 1.382x | 7.133x |
| windows / wasm | 6172.121* | **2847.509** | 57031.035 | 2.168x* | 20.028x |
| windows / wasm-gc | **7133.137** | 7813.655* | 28619.505* | 0.913x* | 4.012x* |
| windows / js | **10412.773*** | 11868.19* | 64717.797* | 0.877x* | 6.215x* |

## setup-xor (Cipher::new + xor), 1048576 bytes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.633 | **0.825** | 0.136 | 1.302x | 6.06x |
| windows / wasm | 0.62 | **1.365** | 0.066 | 2.202x | 20.625x |
| windows / wasm-gc | **0.489** | 0.454* | 0.133 | 0.929x* | 3.685x |
| windows / js | **0.364*** | 0.362* | 0.064* | 0.995x* | 5.65x* |

## block, one 64-byte keystream block (counter 0) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 169.935* | **160.35** | 605.729* | 1.06x* | 3.778x* |
| windows / wasm | **138.334** | 160.25* | 1010.897 | 0.863x* | 7.308x |
| windows / wasm-gc | 145.102* | **126.191*** | 411.182* | 1.15x* | 3.258x* |
| windows / js | **151.438** | 157.043 | 936.665 | 0.964x | 6.185x |

## Interpretation and bottleneck notes

Native multi-block `xor` uses four-block lane-parallel `i32x4` batches with zero in-round lane shuffles, which avoids the native SSE2 build's scalar byte-shuffle fallback. Native single-block work (`block` and `xor` below 256 bytes) intentionally stays on our scalar word kernel because native `i32x4` variable-count shifts and scalarized lane shuffles made single-block SIMD slower than scalar words; consequently `own-simd` equals `own-scalar` on those paths (differences are noise) while linear-memory Wasm runs its row `V128` kernel for `block`. At bulk 1 MiB sizes, fresh output allocation/zero-filling and cache/memory traffic temper throughput relative to L2-resident 64 KiB runs. `mooncrypt` uses byte-indexed word assembly and copies its output buffer, adding structural per-byte and copy overhead relative to direct 32-bit word XOR.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261221 (d34308b 2026-12-21)
moonc v1.0.0-rc3+af7ca5108-nightly (2026-12-20)
moonrun 0.1.20261221 (d34308b 2026-12-21)
```
