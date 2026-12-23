# JSON structural scan and string unescape benchmarks (simdjson v5.5.0 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Three operation families are measured with family-specific label sets (never mixing different operations on one label): `struct-*` compares `structural_positions` against an independent byte-by-byte `in_string`/`escaped` scalar state machine (`reference`) on the same `BytesView`; `ws-*` compares `skip_whitespace` on `BytesView` against core `StringView::trim_start` with the four JSON whitespace characters on the same pure-ASCII view (returns skipped length, equal in bytes and UTF-16 code units on ASCII); `unesc-*` compares `unescape` from `BytesView` against core JSON `parse` on a pre-decoded `StringView` extracting `Json::String` (core receives UTF-16 `StringView` and does no UTF-8 decoding or conversion inside timing, whereas ours reads UTF-8 `BytesView` and builds UTF-16 `String` output). Results are asserted identical before timing and in a non-bench test on all 4 backends.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length `view.length()`; for `ws-early-12`/`ws-early-4k` that includes a 7-byte `{"a":1}` suffix after 12/4096 whitespace bytes (skipped bytes are 12/4096), and for `unesc-unicode-16k` it is 16384 UTF-8 bytes while core's prepared `StringView` has 14971 UTF-16 code units. `param` means: view byte offset (`view.start_offset()`, 0 or 1); for `core` string adapters it is also the `StringView.start_offset()` in its backing string.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **structural compact 4 KiB (GiB/s)** (`4096:0`): median SIMD speedup **2.661x** (range 1.004–4.638x); median best-ours vs fastest comparison **2.867x** (range 1.089–4.97x)
- **structural strings-heavy 64 KiB (GiB/s)** (`65536:0`): median SIMD speedup **3.089x** (range 0.982–5.787x); median best-ours vs fastest comparison **3.119x** (range 0.693–5.644x)
- **structural 1 MiB position-dense (GiB/s)** (`1048576:0`): median SIMD speedup **1.477x** (range 1.024–3.845x); median best-ours vs fastest comparison **1.949x** (range 1.304–3.77x)
- **skip-ws pure mixed whitespace 64 KiB (GiB/s)** (`65536:1`): median SIMD speedup **4.544x** (range 0.94–9.613x); median best-ours vs fastest comparison **3.093x** (range 1.967–4.535x)
- **skip-ws early stop after 12 ws bytes (size 19 view, ns)** (`19:1`): median SIMD speedup **1.066x** (range 0.968–1.465x); median best-ours vs fastest comparison **2.486x** (range 1.658–2.942x)
- **unescape 64 KiB pure ASCII literal (ns, input view bytes)** (`65536:0`): median SIMD speedup **3.095x** (range 0.877–5.364x); median best-ours vs fastest comparison **1.352x** (range 0.716–7.046x)
- **unescape 64 KiB frequent escapes (ns)** (`65536:1`): median SIMD speedup **1.375x** (range 0.997–3.889x); median best-ours vs fastest comparison **1.893x** (range 0.698–3.61x)
- **unescape 16 KiB surrogate-heavy escapes (ns)** (`16384:0`): median SIMD speedup **1.003x** (range 0.904–1.084x); median best-ours vs fastest comparison **1.869x** (range 0.597–2.341x)

## structural compact 4 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.504 | **2.335** | 0.47 | 4.638x | 4.97x |
| windows / wasm | 0.483 | **2.085** | 0.485 | 4.314x | 4.296x |
| windows / wasm-gc | 0.513 | **0.515** | 0.473 | 1.004x | 1.089x |
| windows / js | 0.39 | **0.393** | 0.273* | 1.007x | 1.438x* |

## structural strings-heavy 64 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.542 | **2.75** | 0.487 | 5.077x | 5.644x |
| windows / wasm | 0.546 | **3.161** | 0.607 | 5.787x | 5.203x |
| windows / wasm-gc | 0.361* | 0.355* | **0.521*** | 0.982x* | 0.693x* |
| windows / js | 0.296* | **0.326** | 0.315* | 1.101x* | 1.035x* |

## structural 1 MiB position-dense (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.467 | **0.901** | 0.367* | 1.931x | 2.458x* |
| windows / wasm | 0.497 | **1.912*** | 0.507* | 3.845x* | 3.77x* |
| windows / wasm-gc | 0.408* | **0.417** | 0.32 | 1.024x* | 1.304x |
| windows / js | 0.264* | **0.27*** | 0.188 | 1.024x* | 1.44x* |

## skip-ws pure mixed whitespace 64 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 2.393 | **19.306*** | 5.337 | 8.069x* | 3.617x* |
| windows / wasm | 1.344* | **12.919** | 5.028 | 9.613x* | 2.569x |
| windows / wasm-gc | **1.533** | 1.441* | 0.779* | 0.94x* | 1.967x* |
| windows / js | 1.654* | **1.686*** | 0.372* | 1.02x* | 4.535x* |

## skip-ws early stop after 12 ws bytes (size 19 view, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 33.39 | **29.715** | 77.749 | 1.124x | 2.617x |
| windows / wasm | 32.436* | **22.143** | 65.157 | 1.465x* | 2.942x |
| windows / wasm-gc | **16.608*** | 17.152 | 27.537 | 0.968x* | 1.658x* |
| windows / js | 20.486 | **20.334** | 47.91 | 1.007x | 2.356x |

## unescape 64 KiB pure ASCII literal (ns, input view bytes) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 64611.042 | 12508.217 | **8960.236** | 5.165x | 0.716x |
| windows / wasm | 70472.801 | **13137.013*** | 92561.142* | 5.364x* | 7.046x* |
| windows / wasm-gc | **190303.043*** | 217112.464* | 284414.119* | 0.877x* | 1.495x* |
| windows / js | 115797.819* | **113047.931*** | 136820.013 | 1.024x* | 1.21x* |

## unescape 64 KiB frequent escapes (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 74311.896 | **43051.114** | 122293.188 | 1.726x | 2.841x |
| windows / wasm | 99054.832* | **25470.647** | 91946.077 | 3.889x* | 3.61x |
| windows / wasm-gc | 183088.218* | 178729.148* | **168968.454** | 1.024x* | 0.945x* |
| windows / js | 228193.528 | 228793.247 | **159227.857** | 0.997x | 0.698x |

## unescape 16 KiB surrogate-heavy escapes (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **19725.288** | 20699.235 | 40554.79 | 0.953x | 2.056x |
| windows / wasm | 17451.11* | **16557.131** | 38757.407 | 1.054x* | 2.341x |
| windows / wasm-gc | 19731.116* | **18207.618** | 30615.493 | 1.084x* | 1.681x |
| windows / js | 110531.621 | 122304.985* | **65943.779*** | 0.904x* | 0.597x* |

## Interpretation and bottleneck notes

**Mechanisms behind vector wins:** `structural` classifies 64 bytes per block into bitmasks and computes quote/escape parity with shift-XOR prefix parity (no PCLMULQDQ or non-SSSE3 swizzle on native) and extracts set positions via `ctz`; `skip-ws` finds the first non-whitespace byte via vector compares and `ctz` in ~6 vector ops per 16 bytes instead of scalar per-byte branching. **Why SIMD gains narrow or invert on some workloads:** `unesc-ascii-64k` has an input-representation asymmetry: core's `StringView` input is already UTF-16 and its string fast path can scan UTF-16 and slice/copy UTF-16 directly with zero UTF-8 decode, while ours must widen UTF-8 ASCII bytes into `UInt16` code units and then blit into an exact-length `String` backing buffer (two buffer touches/allocation copies), even though `own-simd` accelerates our own scalar path substantially. On `unesc-surrogate-16k` and dense-escape inputs, once a backslash is found the adjacent-escape inner loop runs scalarly, so `own-simd` converges toward `own-scalar` (both can still beat full JSON parser `core`). On position-dense `struct-1m`, emitting and storing a large `Int32` position per ~4 bytes (`ctz` + bit clear + store + final staging-to-array copy) bounds throughput more than vector classification. On `ws-early-12` the 19-byte view executes one 16-byte vector block and stops at offset 12, so vector setup cost roughly matches a tiny scalar loop (noise-level difference).

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261221 (d34308b 2026-12-21)
moonc v1.0.0-rc3+af7ca5108-nightly (2026-12-20)
moonrun 0.1.20261221 (d34308b 2026-12-21)
```
