# Poly1305 message authentication code benchmarks (RustCrypto poly1305 0.9.1 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Ports RFC 8439 **Poly1305 one-time MAC** (32-byte key clamped into `r`, 16-byte pad `s`, modulus `2^130 - 5`) following RustCrypto `poly1305` 0.9.1 four-lane polynomial state machine (`backend/simd.rs`) and limb arithmetic ported to portable `V128` on `native` and `wasm` when `simd=true` (scalar limb path on `wasm-gc`/`js` and for `simd=false`). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/mac/poly1305@0.5.2`). `mac-*` calls one-shot `mac(key, view)` (`mooncrypt` `mac(key, msg)`) on a shared prebuilt 32-byte key and borrowed `BytesView` slices (offsets `0` or `1`), returning fresh 16-byte `Bytes` kept via `bench.keep`; `mac-empty` and `mac-64` are reported in ns, larger cases in GiB/s. `stream-*` pre-slices write chunks outside timing and inside each timed callback constructs a **fresh** `Poly1305` for all three labels, writes all pre-sliced chunks (including the 15-byte final chunk on `stream-unaligned-chunks`), and calls finalization **once**  -  our non-consuming `digest()` (computes on local copies of state) vs `mooncrypt` consuming `finish()` (mutates its fresh instance once per timed call). All outputs are verified outside timing against independent Python big-integer Poly1305 expected tags embedded offline.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for one-shot mac-* cases and total byte count across all pre-sliced write chunks (including the final short chunk) for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for mac-* cases; target write chunk byte size (1024, 4096, 16384, 64, or 65  -  for stream-unaligned-chunks 65535-byte total gives 1008 full 65-byte chunks plus a final 15-byte chunk) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **Poly1305 one-shot MAC on 0 input bytes (32B key, offset 0)** (`0:0`): median SIMD speedup **0.937x** (range 0.802–1.067x); median best-ours vs fastest comparison **1.59x** (range 1.318–7.415x)
- **Poly1305 one-shot MAC on 64 input bytes (32B key, offset 0)** (`64:0`): median SIMD speedup **0.648x** (range 0.235–3.162x); median best-ours vs fastest comparison **4.332x** (range 1.336–14.156x)
- **Poly1305 one-shot MAC on 1024 input bytes (32B key, offset 0)** (`1024:0`): median SIMD speedup **1.048x** (range 0.975–1.105x); median best-ours vs fastest comparison **2.967x** (range 1.64–16.815x)
- **Poly1305 one-shot MAC on 65536 input bytes (32B key, offset 0)** (`65536:0`): median SIMD speedup **1.135x** (range 0.996–1.557x); median best-ours vs fastest comparison **4.284x** (range 1.775–39.644x)
- **Poly1305 one-shot MAC on 1048576 input bytes (32B key, offset 0)** (`1048576:0`): median SIMD speedup **1.079x** (range 0.984–1.227x); median best-ours vs fastest comparison **4.621x** (range 1.61–29.621x)
- **Poly1305 streaming MAC on 1048576 total bytes in 16384-byte writes** (`1048576:16384`): median SIMD speedup **1.139x** (range 0.933–1.477x); median best-ours vs fastest comparison **4.583x** (range 1.785–36.193x)
- **Poly1305 streaming MAC on 65535 total bytes in 65-byte target chunks (final 15-byte chunk)** (`65535:65`): median SIMD speedup **0.978x** (range 0.752–1.045x); median best-ours vs fastest comparison **3.686x** (range 1.707–12.661x)

## Poly1305 one-shot MAC on 0 input bytes (32B key, offset 0) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **325.608** | 363.375* | 429.291 | 0.896x* | 1.318x |
| windows / wasm | **274.892** | 342.793* | 489.06 | 0.802x* | 1.779x |
| windows / wasm-gc | 81.054* | **75.937*** | 106.445 | 1.067x* | 1.402x* |
| windows / js | **923.853*** | 944.921 | 6850.055* | 0.978x* | 7.415x* |

## Poly1305 one-shot MAC on 64 input bytes (32B key, offset 0) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **358.574** | 1186.05* | 2394.861 | 0.302x* | 6.679x |
| windows / wasm | **311.614** | 1325.609* | 4411.096 | 0.235x* | 14.156x |
| windows / wasm-gc | **128.35*** | 129.267 | 171.428* | 0.993x* | 1.336x* |
| windows / js | 26674.678* | **8434.706*** | 16737.395 | 3.162x* | 1.984x* |

## Poly1305 one-shot MAC on 1024 input bytes (32B key, offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.29* | **0.303*** | 0.134 | 1.044x* | 2.258x* |
| windows / wasm | 0.327 | **0.362** | 0.022 | 1.105x | 16.815x |
| windows / wasm-gc | **0.288*** | 0.281* | 0.175* | 0.975x* | 1.64x* |
| windows / js | 0.025 | **0.026*** | 0.007* | 1.052x* | 3.677x* |

## Poly1305 one-shot MAC on 65536 input bytes (32B key, offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.612 | **0.776** | 0.188* | 1.268x | 4.13x* |
| windows / wasm | 0.504* | **0.785** | 0.02* | 1.557x* | 39.644x* |
| windows / wasm-gc | 0.331 | **0.331** | 0.186* | 1.001x | 1.775x* |
| windows / js | **0.034** | 0.034 | 0.008 | 0.996x | 4.438x |

## Poly1305 one-shot MAC on 1048576 input bytes (32B key, offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.667* | **0.819** | 0.187 | 1.227x* | 4.37x |
| windows / wasm | 0.58* | **0.645*** | 0.022* | 1.113x* | 29.621x* |
| windows / wasm-gc | 0.318* | **0.332** | 0.206 | 1.045x* | 1.61x |
| windows / js | **0.035** | 0.034* | 0.007 | 0.984x* | 4.872x |

## Poly1305 streaming MAC on 1048576 total bytes in 16384-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.606 | **0.781** | 0.189 | 1.289x | 4.125x |
| windows / wasm | 0.554 | **0.818** | 0.023 | 1.477x | 36.193x |
| windows / wasm-gc | **0.382*** | 0.357 | 0.214* | 0.933x* | 1.785x* |
| windows / js | **0.034** | 0.034 | 0.007 | 0.988x | 5.042x |

## Poly1305 streaming MAC on 65535 total bytes in 65-byte target chunks (final 15-byte chunk) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.394*** | 0.297* | 0.108* | 0.752x* | 3.657x* |
| windows / wasm | 0.219 | **0.229** | 0.018* | 1.045x | 12.661x* |
| windows / wasm-gc | **0.233** | 0.224 | 0.137 | 0.961x | 1.707x |
| windows / js | **0.027** | 0.027* | 0.007* | 0.995x* | 3.715x* |

## Interpretation and bottleneck notes

Initial qualitative notes (measured CI ratios and verified root causes are recorded after the CI snapshot run): Poly1305 evaluates a polynomial modulo 2^130 - 5. Four-lane parallel Horner evaluation breaks the serial accumulator chain within parallel groups at the cost of limb multiply/carry/fold vector instructions and power-of-R merge work at group boundaries. Short messages (`mac-empty`, `mac-64`) pay fixed setup and finalization costs and are reported in ns. On `js` `UInt64` arithmetic lowers to BigInt (or limb width chosen by scalar path)  -  measured ratios and root causes are filled from CI results. Streaming with 64-byte or 65-byte writes exercises buffer copies before SIMD groups can form.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
