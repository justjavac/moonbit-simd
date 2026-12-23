# Hex codec benchmarks (hex-simd port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

All adapters check results against independent spec references before timing. `decode` passes `core` a pre-decoded `StringView` while ours and `moonbase` take `BytesView`; each is given its native zero-conversion input view. `is_valid` compares against an independent scalar reference because neither core nor moonbase exposes a non-allocating even-length hex validator.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input bytes read per timed call (binary bytes for encode/encode_bytes, hex text bytes for decode/is_valid). `param` means: input view byte offset in backing storage (0 or 1).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **encode String, 16 binary input bytes** (`16:0`): median SIMD speedup **0.962x** (range 0.934–1.05x); median best-ours vs fastest comparison **1.294x** (range 0.291–4.577x)
- **encode_bytes, 64 binary input bytes** (`64:0`): median SIMD speedup **1.023x** (range 0.736–1.133x); median best-ours vs fastest comparison **7.317x** (range 4.454–13.751x)
- **encode_bytes, 4096 binary input bytes** (`4096:0`): median SIMD speedup **1.447x** (range 1.005–4.238x); median best-ours vs fastest comparison **17.722x** (range 8.715–38.79x)
- **encode String, 1048576 binary input bytes** (`1048576:0`): median SIMD speedup **1.105x** (range 1.006–2.284x); median best-ours vs fastest comparison **1.149x** (range 0.015–3.338x)
- **decode, 32 hex input bytes (param 0)** (`32:0`): median SIMD speedup **0.987x** (range 0.815–1.558x); median best-ours vs fastest comparison **2.79x** (range 1.065–3.624x)
- **decode, 8192 hex input bytes (param 0)** (`8192:0`): median SIMD speedup **1.917x** (range 0.991–4.338x); median best-ours vs fastest comparison **3.145x** (range 2.138–32.784x)
- **is_valid, 8192 hex input bytes** (`8192:0`): median SIMD speedup **3.565x** (range 0.955–15.094x); median best-ours vs fastest comparison **10.591x** (range 2.05–32.767x)
- **is_valid, 2097152 hex input bytes** (`2097152:0`): median SIMD speedup **4.067x** (range 1–14.684x); median best-ours vs fastest comparison **13.668x** (range 2.039–33.926x)
- **decode, 2097152 hex input bytes (param 1)** (`2097152:1`): median SIMD speedup **1.42x** (range 0.985–4.979x); median best-ours vs fastest comparison **3.133x** (range 2.177–19.286x)

## encode String, 16 binary input bytes (ns)

| OS / backend | own-scalar | own-simd | core | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| windows / native | **89.21** | 91.3* | 408.339 | 431.096 | 0.977x* | 4.577x |
| windows / wasm | 79.527 | 84.018 | **72.106** | 209.142 | 0.947x | 0.907x |
| windows / wasm-gc | 64.491 | **61.395** | 103.247 | 131.004 | 1.05x | 1.682x |
| windows / js | 193.917* | 207.509 | **56.395** | 250.192 | 0.934x* | 0.291x* |

## encode_bytes, 64 binary input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.798 | **0.904** | 0.066 | 1.133x | 13.751x |
| windows / wasm | 0.52* | **0.582*** | 0.131* | 1.12x* | 4.454x* |
| windows / wasm-gc | **0.839*** | 0.618* | 0.102 | 0.736x* | 8.202x* |
| windows / js | **0.189** | 0.175* | 0.029 | 0.926x* | 6.432x |

## encode_bytes, 4096 binary input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 3.875 | **6.905** | 0.178 | 1.782x | 38.79x |
| windows / wasm | 1.5 | **6.356** | 0.286 | 4.238x | 22.219x |
| windows / wasm-gc | 1.056 | **1.061** | 0.122 | 1.005x | 8.715x |
| windows / js | 0.475* | **0.528*** | 0.04 | 1.111x* | 13.224x* |

## encode String, 1048576 binary input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | core | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.511 | **0.522** | 0.041 | 0.156 | 1.022x | 3.338x |
| windows / wasm | 1.078* | **2.463** | 2.423* | 2.266* | 2.284x* | 1.017x* |
| windows / wasm-gc | 0.208* | **0.209** | 0.163 | 0.122 | 1.006x* | 1.28x |
| windows / js | 0.012* | 0.014* | **0.974** | 0.011* | 1.188x* | 0.015x* |

## decode, 32 hex input bytes (param 0) (ns)

| OS / backend | own-scalar | own-simd | core | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| windows / native | 74.506 | **72.877** | 260.417 | 265.728 | 1.022x | 3.573x |
| windows / wasm | 68.391 | **43.906*** | 46.775 | 263.151 | 1.558x* | 1.065x* |
| windows / wasm-gc | **36.473*** | 44.772* | 73.193 | 217.365 | 0.815x* | 2.007x* |
| windows / js | **53.423*** | 56.088 | 193.614* | 599.471 | 0.952x* | 3.624x* |

## decode, 8192 hex input bytes (param 0) (GiB/s)

| OS / backend | own-scalar | own-simd | core | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| windows / native | 3.687 | **10.222** | 0.163* | 0.312* | 2.772x | 32.784x* |
| windows / wasm | 1.114* | **4.834*** | 2.261* | 0.239* | 4.338x* | 2.138x* |
| windows / wasm-gc | **1.508** | 1.495 | 0.601* | 0.172* | 0.991x | 2.511x* |
| windows / js | 0.699* | **0.742*** | 0.196* | 0.068* | 1.061x* | 3.779x* |

## is_valid, 8192 hex input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 4.13 | **25.114*** | 1.317* | 6.081x* | 19.076x* |
| windows / wasm | 1.551* | **23.407** | 0.714 | 15.094x* | 32.767x |
| windows / wasm-gc | **1.537** | 1.468 | 0.73* | 0.955x | 2.106x* |
| windows / js | 1.779* | **1.866** | 0.911 | 1.049x* | 2.05x |

## is_valid, 2097152 hex input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 3.945* | **27.758** | 1.103* | 7.036x* | 25.157x* |
| windows / wasm | 1.647 | **24.184*** | 0.713 | 14.684x* | 33.926x* |
| windows / wasm-gc | 1.532 | **1.532** | 0.751 | 1x | 2.039x |
| windows / js | 1.643* | **1.804** | 0.828* | 1.098x* | 2.179x* |

## decode, 2097152 hex input bytes (param 1) (GiB/s)

| OS / backend | own-scalar | own-simd | core | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| windows / native | 2.56 | **4.645** | 0.155 | 0.241 | 1.814x | 19.286x |
| windows / wasm | 1.075* | **5.354** | 2.46* | 0.234* | 4.979x* | 2.177x* |
| windows / wasm-gc | 1.277* | **1.31** | 0.545 | 0.151 | 1.026x* | 2.404x |
| windows / js | **0.943*** | 0.929* | 0.244 | 0.02* | 0.985x* | 3.863x* |

## Interpretation and bottleneck notes

Bulk `decode` and `is_valid` use pure SSE2 saturating arithmetic and lane bitmasks that avoid byte swizzles (which scalarize on this toolchain's native SSE2 build), while `core`/`moonbase` decoding materializes or scans UTF-16 strings with multiple passes. Bulk `encode` to `String` writes and then copies multi-megabyte UTF-16 staging buffers, so allocation and memory copies bound SIMD gains at 1 MiB; `encode_bytes` avoids that second copy and reduces memory traffic. Short inputs (tens of bytes) are dominated by result allocation and call overhead, so SIMD and scalar overlap within run-to-run noise and `simd=true` can use scalar below the threshold.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261221 (d34308b 2026-12-21)
moonc v1.0.0-rc3+af7ca5108-nightly (2026-12-20)
moonrun 0.1.20261221 (d34308b 2026-12-21)
```
