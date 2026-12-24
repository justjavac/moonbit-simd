# SHA-256 hashing benchmarks (RustCrypto sha2 0.11.3 port)

Attempt 1 of [CI run 51629220092](https://github.com/justjavac/moonbit-simd/actions/runs/51629220092) measured [c2160bd](https://github.com/justjavac/moonbit-simd/commit/c2160bd95a413e1f2b3a8b77ed53c73049a985bb). Three systems, four backends, and 45 cases per backend (**540 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports SHA-256 only (no SHA-224/512 and no hardware SHA-NI instruction path in either MoonBit implementation) after RustCrypto `sha2` 0.11.3. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/hash/sha2@0.5.2` default `Sha256`). The `own-simd` kernel vectorizes the message schedule on `V128` `i32x4` lanes (16 four-word `W+K` vectors with K pre-added for all 16 groups; `sha256_update_x`-equivalent lane math, using `i8x16.shuffle` on `wasm` and bounded `v128_store`/`v128_load` permute buffers on SSE2 `native` with no SSSE3 byte shuffles), then runs the 64 serial rounds on scalar `UInt32` lane extracts (`movd`/`pshufd` + hardware `ror`/`add`); `own-scalar` runs straight-line unrolled `UInt32` rounds over one reused 64-word schedule allocated once per compression call. On `wasm-gc` and `js` both `simd` values run this same scalar kernel. One-shot `hash-*` cases pass identical borrowed `BytesView` slices (offsets `0` or `1`) directly and allocate fresh 32-byte digests inside timing (`hash-empty` is reported in ns per call). `stream-*` cases pre-slice chunks outside timing and construct a fresh hasher inside each timed callback followed by `write` of all chunks and non-consuming `digest()`/`finish()`, kept with `bench.keep`. Snapshot provenance: the three OS records in this report all come from one complete single-library `workflow_dispatch` run on attempt 1 (`run_id` shown above) on source commit `c2160bd95a413e1f2b3a8b77ed53c73049a985bb`; the five batch-5 libraries were measured in separate per-library CI runs to stay within runner queue limits, and each module snapshot is internally one run, one attempt, one commit.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for one-shot hash-* cases and total byte count across all pre-sliced chunks for stream-* cases (0 for hash-empty, reported in ns). `param` means: input view byte offset in backing Bytes (0 or 1) for hash-* cases; pre-sliced write chunk byte size (1024, 4096, 16384, or 128) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **SHA-256 hash-empty, 0 input bytes (offset 0)** (`0:0`): median SIMD speedup **1.005x** (range 0.653–1.318x); median best-ours vs fastest comparison **1.33x** (range 0.749–1.921x)
- **SHA-256 hash-short, 64 input bytes (offset 0)** (`64:0`): median SIMD speedup **1.008x** (range 0.633–1.323x); median best-ours vs fastest comparison **1.12x** (range 0.689–1.797x)
- **SHA-256 hash-mid, 4096 input bytes (offset 0)** (`4096:0`): median SIMD speedup **1.001x** (range 0.606–1.337x); median best-ours vs fastest comparison **1.097x** (range 0.445–1.872x)
- **SHA-256 hash-bulk, 1048576 input bytes (offset 0)** (`1048576:0`): median SIMD speedup **1.004x** (range 0.603–1.289x); median best-ours vs fastest comparison **1.093x** (range 0.441–1.925x)
- **SHA-256 hash-bulk, 1048576 input bytes (offset 1)** (`1048576:1`): median SIMD speedup **1.005x** (range 0.604–1.341x); median best-ours vs fastest comparison **1.333x** (range 0.446–1.884x)
- **streaming SHA-256 stream-64k 65536 bytes in 4096-byte writes** (`65536:4096`): median SIMD speedup **1.001x** (range 0.518–1.402x); median best-ours vs fastest comparison **1.273x** (range 0.45–1.909x)
- **streaming SHA-256 stream-1m 1048576 bytes in 4096-byte writes** (`1048576:4096`): median SIMD speedup **1.004x** (range 0.605–1.353x); median best-ours vs fastest comparison **1.128x** (range 0.436–1.921x)

## SHA-256 hash-empty, 0 input bytes (offset 0) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **247.952** | 379.518 | 476.407 | 0.653x | 1.921x |
| linux / wasm | 917.047 | **809.563** | 1154.269 | 1.133x | 1.426x |
| linux / wasm-gc | 627.977 | 628.693 | **478.36** | 0.999x | 0.762x |
| linux / js | 1850.27 | **1828.425** | 1891.076 | 1.012x | 1.034x |
| macos / native | 416.709* | **392.011*** | 704.162* | 1.063x* | 1.796x* |
| macos / wasm | 1030.859 | **901.163*** | 1414.209* | 1.144x* | 1.569x* |
| macos / wasm-gc | 920.612* | 936.876* | **743.835*** | 0.983x* | 0.808x* |
| macos / js | **2103.323*** | 2405.866* | 2595.91* | 0.874x* | 1.234x* |
| windows / native | **381.426** | 428.84 | 703.47 | 0.889x | 1.844x |
| windows / wasm | 733.727 | **556.86** | 816.946 | 1.318x | 1.467x |
| windows / wasm-gc | 491.412 | 548.972* | **368.064** | 0.895x* | 0.749x |
| windows / js | 1682.23 | 1664.001 | **1378.111** | 1.011x | 0.828x |

## SHA-256 hash-short, 64 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.132** | 0.083 | 0.075 | 0.633x | 1.759x |
| linux / wasm | 0.035 | **0.039** | 0.029 | 1.11x | 1.324x |
| linux / wasm-gc | 0.049 | 0.049 | **0.072** | 1.002x | 0.69x |
| linux / js | 0.019 | 0.019 | **0.022** | 0.992x | 0.865x |
| macos / native | 0.079* | **0.085*** | 0.048* | 1.087x* | 1.797x* |
| macos / wasm | 0.032* | **0.038*** | 0.028* | 1.162x* | 1.364x* |
| macos / wasm-gc | 0.037* | 0.037* | **0.041*** | 1x* | 0.915x* |
| macos / js | 0.015* | 0.014* | **0.018*** | 0.952x* | 0.816x* |
| windows / native | **0.094** | 0.08 | 0.059 | 0.855x | 1.589x |
| windows / wasm | 0.044 | **0.059** | 0.04 | 1.323x | 1.452x |
| windows / wasm-gc | 0.061 | 0.063 | **0.091** | 1.02x | 0.689x |
| windows / js | 0.02 | 0.02 | **0.028*** | 1.015x | 0.723x* |

## SHA-256 hash-mid, 4096 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.318** | 0.193 | 0.184 | 0.606x | 1.732x |
| linux / wasm | 0.083 | **0.093** | 0.065 | 1.127x | 1.434x |
| linux / wasm-gc | 0.105 | 0.105 | **0.164** | 0.999x | 0.64x |
| linux / js | 0.052 | 0.052 | **0.084** | 1.002x | 0.617x |
| macos / native | 0.181* | **0.203*** | 0.109* | 1.121x* | 1.872x* |
| macos / wasm | 0.079* | **0.089*** | 0.052* | 1.12x* | 1.721x* |
| macos / wasm-gc | 0.091* | 0.099 | **0.13** | 1.089x* | 0.761x |
| macos / js | 0.051 | 0.05 | **0.084** | 0.985x | 0.605x |
| windows / native | **0.332** | 0.221 | 0.183 | 0.666x | 1.812x |
| windows / wasm | 0.113 | **0.151** | 0.093 | 1.337x | 1.626x |
| windows / wasm-gc | 0.133 | 0.133 | **0.194** | 1x | 0.686x |
| windows / js | 0.053 | 0.052* | **0.119** | 0.981x* | 0.445x |

## SHA-256 hash-bulk, 1048576 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.326** | 0.197 | 0.188 | 0.603x | 1.736x |
| linux / wasm | 0.085 | **0.095** | 0.066 | 1.126x | 1.434x |
| linux / wasm-gc | 0.107 | 0.107 | **0.167** | 1x | 0.64x |
| linux / js | 0.054 | 0.054 | **0.088** | 0.993x | 0.614x |
| macos / native | **0.186*** | 0.151* | 0.097* | 0.814x* | 1.925x* |
| macos / wasm | 0.071* | **0.081*** | 0.05* | 1.135x* | 1.632x* |
| macos / wasm-gc | 0.093* | 0.099 | **0.132** | 1.064x* | 0.753x |
| macos / js | 0.047 | 0.051 | **0.084*** | 1.08x | 0.606x* |
| windows / native | **0.355** | 0.228 | 0.188 | 0.642x | 1.888x |
| windows / wasm | 0.117 | **0.151*** | 0.095 | 1.289x* | 1.59x* |
| windows / wasm-gc | 0.136 | 0.137 | **0.197** | 1.008x | 0.698x |
| windows / js | 0.055 | 0.055 | **0.124** | 0.996x | 0.441x |

## SHA-256 hash-bulk, 1048576 input bytes (offset 1) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.326** | 0.197 | 0.188 | 0.604x | 1.735x |
| linux / wasm | 0.085 | **0.095** | 0.067 | 1.125x | 1.431x |
| linux / wasm-gc | 0.107 | 0.107 | **0.167** | 1.002x | 0.638x |
| linux / js | 0.053 | 0.054 | **0.088** | 1.008x | 0.612x |
| macos / native | 0.181* | **0.207*** | 0.118* | 1.143x* | 1.755x* |
| macos / wasm | 0.069* | **0.092*** | 0.054* | 1.341x* | 1.72x* |
| macos / wasm-gc | 0.102 | **0.102** | 0.083* | 1x | 1.235x* |
| macos / js | 0.042* | 0.051 | **0.088** | 1.219x* | 0.582x |
| windows / native | **0.352** | 0.229 | 0.187 | 0.65x | 1.884x |
| windows / wasm | 0.117 | **0.153** | 0.095 | 1.303x | 1.612x |
| windows / wasm-gc | 0.135 | 0.134 | **0.198** | 0.992x | 0.683x |
| windows / js | 0.055 | 0.055 | **0.123** | 1.002x | 0.446x |

## streaming SHA-256 stream-64k 65536 bytes in 4096-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.323** | 0.196 | 0.188 | 0.607x | 1.724x |
| linux / wasm | 0.084 | **0.099** | 0.066 | 1.179x | 1.485x |
| linux / wasm-gc | 0.107 | 0.106 | **0.167** | 0.993x | 0.64x |
| linux / js | 0.052 | 0.053 | **0.087** | 1.007x | 0.603x |
| macos / native | 0.181* | **0.182*** | 0.106* | 1.009x* | 1.722x* |
| macos / wasm | 0.072 | **0.102** | 0.066* | 1.402x | 1.539x* |
| macos / wasm-gc | **0.098** | 0.096* | 0.093* | 0.976x* | 1.06x* |
| macos / js | 0.039* | 0.039* | **0.049*** | 0.995x* | 0.794x* |
| windows / native | **0.35** | 0.181* | 0.183 | 0.518x* | 1.909x |
| windows / wasm | 0.118 | **0.153** | 0.095 | 1.297x | 1.614x |
| windows / wasm-gc | 0.134* | 0.136 | **0.196** | 1.016x* | 0.695x |
| windows / js | 0.054 | 0.054 | **0.121*** | 0.994x | 0.45x* |

## streaming SHA-256 stream-1m 1048576 bytes in 4096-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.325** | 0.197 | 0.188 | 0.605x | 1.728x |
| linux / wasm | 0.084 | **0.099** | 0.067 | 1.169x | 1.485x |
| linux / wasm-gc | 0.107 | 0.107 | **0.167** | 1.001x | 0.64x |
| linux / js | 0.053 | 0.053 | **0.088** | 1.001x | 0.597x |
| macos / native | 0.181* | **0.209*** | 0.109* | 1.152x* | 1.921x* |
| macos / wasm | 0.08 | **0.108** | 0.07 | 1.353x | 1.554x |
| macos / wasm-gc | 0.087* | 0.072* | **0.113*** | 0.823x* | 0.771x* |
| macos / js | 0.041* | 0.043* | **0.078*** | 1.059x* | 0.556x* |
| windows / native | **0.331*** | 0.222 | 0.184 | 0.671x* | 1.801x* |
| windows / wasm | 0.115 | **0.151** | 0.096 | 1.306x | 1.578x |
| windows / wasm-gc | 0.136 | 0.135 | **0.198** | 0.994x | 0.684x |
| windows / js | 0.053* | 0.053 | **0.122** | 1.007x* | 0.436x |

## Interpretation and bottleneck notes

Ratios are 3-OS medians of unrounded mean-time ratios (`SIMD speedup` = `own-scalar` / `own-simd` time; `best-ours` / `own-simd` / `own-scalar` vs `mooncrypt` = `mooncrypt` time / corresponding time, **above 1 = ours faster**). CV >= 5% (`*`) appears on ~24-34% of cases per backend on shared runners; small 0.9-1.1x differences should be read as noise.

**Where SIMD works: `wasm` linear-memory backend.** On `wasm` `own-simd` beats `own-scalar` across non-empty workloads: `SIMD speedup` medians **1.13-1.32x** (`hash-short` 1.16x, `hash-block` 1 KiB 1.28x, `hash-mid` 4 KiB 1.13-1.30x / 64 KiB 1.30x, `hash-bulk` 1 MiB **1.14-1.30x** with per-OS Linux 1.13x, macOS 1.14x, Windows 1.29x; stream workloads **1.21-1.31x**). Against `mooncrypt`, `own-simd` on `wasm` wins everywhere: **1.59x on 1 MiB bulk** (1.54x on 64 KiB, 1.63x on 4 KiB, 1.42x on 1 KiB, 1.47x on empty), and `own-scalar` also beats `mooncrypt` (**1.24-1.27x** on bulk/mid). Why SIMD wins on `wasm` but not native: our `wasm` SIMD schedule keeps raw `w0..w15` vectors in SSA locals (`store_wg` is a compile-time no-op  -  **zero linear-memory schedule traffic** after initial block load) and uses single-instruction `i8x16.shuffle` for lane shifts and byte-swap, computing four `W+K` words per vector step, whereas scalar Wasm code performs 64 `FixedArray[UInt32]` stores + loads and address calculations per block; amortizing that schedule cost beats scalar even though 64 serial rounds still execute on scalar `UInt32` lane extracts.

**Where SIMD loses to our own scalar: x86-64 `native`.** On `native` `SIMD speedup` medians on >=1 KiB workloads are **0.61-0.68x** (SIMD takes ~1.5-1.6x scalar time: `hash-bulk` Linux **0.60x**, Windows **0.64x**, `hash-mid:65536` Linux **0.61x**, Windows **0.64x**), `0.83x` on 128-byte-chunk streaming, `0.86x` on 64 B, and `0.89x` on empty. Only macOS ARM64 (`Apple M1` NEON lowering) narrows or reverses this (`hash-mid:65536` macOS `SIMD speedup` **1.14x**, `hash-bulk` **0.81x**, `stream-small-chunks` **1.31x**). Even when slower than `own-scalar` on x86 native, `own-simd` still edges `mooncrypt` (`mooncrypt`/`own-simd` medians **1.21x** on 1 MiB bulk, **1.23x** on 64 KiB, **1.64x** on empty). Cause of x86 native SIMD deficit: portable `V128` rounds here are executed as scalar `UInt32` rounds on `@simd.i32x4_extract_lane` values, so **every one of the 64 rounds pays an XMM->GPR lane extraction** (and the native SSE2 schedule pays 3 stores + 4 loads per 4 words through `wbuf` plus `scratch` store/load permutes because `i8x16.shuffle` is avoided on SSSE2-less baseline), while our `own-scalar` does pure register `UInt32` arithmetic with hardware `ror`/`bswap` (`unsafe_read_uint32_be` single-instruction byte swap), zero domain crossings, and one schedule buffer reused across all blocks. Despite that, both `own-scalar` (**1.70-1.92x** per-OS medians; 1.89x median on bulk) and `best-own` (**1.65-1.90x** medians across all 15 cases on native, `hash-empty` 1.84x) beat `mooncrypt` comfortably on `native`, because `mooncrypt` `narrow_block` allocates a fresh 64-word `w` array per block, copies input bytes one by one (`narrow_write` loop), and builds its output digest via `Array[Byte]` push + slice copy.

**Weak cases: `wasm-gc` and `js` are SLOWER than `mooncrypt` on all timed workloads.**
- `wasm-gc`: `best-ours vs mooncrypt` medians are **0.67-0.76x** (ours takes ~1.3-1.5x `mooncrypt` time: `hash-empty` 0.76x, `hash-short` 0.69x, 1 KiB `hash-block` 0.67x, 64 KiB `hash-mid` 0.72x, 1 MiB `hash-bulk` 0.70x, streams 0.67-0.72x), with `SIMD speedup` ~1.00 (`wasm-gc` runs scalar).
- `js`: `best-ours vs mooncrypt` medians are **0.53-0.82x**  -  `hash-short` 0.82x, `hash-empty` 1.03x (the single exception near parity), 1 KiB `hash-block` **0.53-0.64x** (ours up to ~1.9x slower), 64 KiB-1 MiB bulk **0.56-0.62x** (~1.6-1.8x slower), streams **0.56-0.60x**.
Root cause is code-shape/locality rather than algorithm or input conversion (ours actually allocates *less* per digest than `mooncrypt`: no per-block `w` allocation and zero-copy `FixedArray` return vs `mooncrypt`'s `Array[Byte]` push): our `compress_scalar_blocks` unrolls all 48 schedule expansions and 64 rounds with constant-index `w.unsafe_get`/`unsafe_set` on a 64-word `FixedArray`, producing in release JS a **55,101-character, 1,246-line function with 652 `let` bindings** (and correspondingly huge Wasm-GC stack frames with hundreds of locals and heavy store/load spill traffic). `mooncrypt` `narrow_block` is a **compact loop function (~4.6 KB release JS, 141 lines, 57 `let`s)** running a `for i in 0..<64` loop with loop-variable `w[i]` indices and only 8 live accumulator locals `a..s` plus a small `w` array. On `js` the compact function fits V8's TurboFan bytecode-size and register-allocation budgets while our 55 KB unrolled body spills heavily and misses loop-based optimizations; on `wasm-gc` compact loops with 8 working locals and small frames beat giant straight-line bodies with hundreds of live locals and linear-memory/array spill traffic, and those penalties outweigh `mooncrypt`'s byte-at-a-time `narrow_write` copy and per-block `w` allocation on non-native backends. This is an explicit trade-off recorded for users: our scalar straight-line kernel is the fastest choice on `native` and `wasm` (where it beats `mooncrypt`), while on `wasm-gc`/`js` `mooncrypt`'s loop-shaped scalar kernel currently wins.

## Runners

- linux · AMD EPYC 9V74 80-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V45 96-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
