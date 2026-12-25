# CRC-32C (Castagnoli) checksum with parallel braid V128 folding

Attempt 1 of [CI run 51843333627](https://github.com/justjavac/moonbit-simd/actions/runs/51843333627) measured [f2970cb](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **CRC-32C (Castagnoli, CRC-32/ISCSI)** reflected polynomial `0x82F63B78` (normal `0x1EDC6F41`, refin/refout true, raw init `0xFFFFFFFF`, final XOR `0xFFFFFFFF`) with public finalized-state continuation convention (`crc32c` one-shot equals `crc32c_update(0, view)` and `crc32c_update(crc32c_update(0, a), b) == crc32c(a || b)`), after `zlib-ng` `crc32_braid_c.c` braid structure (commit `36f1c6299900b4268d95c62cd764e68f1d1b7810`; all CRC-32C tables are derived from `0x82F63B78` at module init, never transcribed from IEEE braid tables). Labels are `own-scalar` (`simd=false`: scalar **slice-by-8** with 8-slice tables plus byte tail on all four backends), `own-simd` (`simd=true`), and `gaato` (`gaato/crc@0.1.1` `crc32c_update(crc, view)`, which is itself scalar slice-by-8 with the same finalized-state convention, cross-checked against `moonbitstack/mooncrypt` `sum/crc32` `Kind::Castagnoli`). Neither label uses SSE4.2 hardware `crc32` or PCLMULQDQ. Exact `own-simd` mechanism and threshold on `native`/`wasm`: a **4-lane `i32x4` braid** (`BRAID_N=4`, `BRAID_W=4`, 16-byte braid block = one `V128` of 4 u32 words) runs **only for views of `>= 256` bytes** (`SIMD_MIN_LEN = 256`); below 256 bytes and on `wasm-gc`/`js` (and for the `< 16`-byte tail after `m = n/16` full blocks) `own-simd` runs the same scalar slice-by-8 kernel as `own-scalar`. In the braid loop four partial raw CRCs live in the four `i32x4` lanes of `v_crc` (initialized `(c_raw, 0, 0, 0)`); each 16-byte block does `v128_load` + `v128_xor` with the lane states, extracts four lanes to scalars, folds each lane with 4-slice table lookups (16 table lookups per 16-byte block), and repacks via `i32x4_const`; after `m` blocks partial registers are combined once via precomputed `Z^(-4j)` GF(2) back-shift lookup tables (`c_bulk = c0 ^ Z^(-4)(c1) ^ Z^(-8)(c2) ^ Z^(-12)(c3)` XORed with lane 0, equivalent to zlib-ng `crc_word` combine and cross-verified via two-sided `Z` inverses and extended-Euclid polynomial arithmetic). Loads use backing offsets strictly inside `[view.start_offset(), view.start_offset() + view.length())`. Consequently `check-empty`, `check-16`, `check-64` (`<256` B) and `cont-small-chunks` (64-byte chunks, each `<256` B) run scalar slice-by-8 under both `own-scalar` and `own-simd`, while `check-256` and larger and `cont-*` with chunks `1024`/`4096`/`16384` run braid on `native`/`wasm` `own-simd`. `check-*` passes borrowed views at offset `param` (`0` or `1`); `cont-*` loops over pre-sliced contiguous chunks covering `size` bytes starting at finalized `acc = 0U` inside `run` and keeps final `UInt32` via `@bench` keep sink after the loop. `check-empty`, `check-16`, `check-64` are reported in ns, others in GiB/s of input bytes. `verify()` outside timing checks all three labels equal embedded Python CRC-32C oracle values and mooncrypt `Castagnoli`.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length in uncompressed checksum bytes for check-* one-shot calls and total byte count across all pre-sliced update chunks for cont-* loops. `param` means: input view byte offset in backing Bytes (0 or 1) for check-* cases and pre-sliced update chunk byte size (1024, 4096, 16384, or 64) for cont-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **CRC-32C check-empty, 0 input bytes (ns)** (`0:0`): median SIMD speedup **0.878x** (range 0.322–1.295x); median best-ours vs fastest comparison **1.103x** (range 0.95–3.431x)
- **CRC-32C check-16, 16 input bytes (ns)** (`16:0`): median SIMD speedup **0.921x** (range 0.654–1.092x); median best-ours vs fastest comparison **1.047x** (range 0.874–1.417x)
- **CRC-32C check-4k, 4 KiB input (GiB/s)** (`4096:0`): median SIMD speedup **0.916x** (range 0.84–1.017x); median best-ours vs fastest comparison **1.01x** (range 0.847–1.363x)
- **CRC-32C check-4k-off1 at view offset 1 (GiB/s)** (`4096:1`): median SIMD speedup **0.933x** (range 0.745–1.025x); median best-ours vs fastest comparison **1.001x** (range 0.889–1.159x)
- **CRC-32C check-1m, 1 MiB input (GiB/s)** (`1048576:0`): median SIMD speedup **0.991x** (range 0.853–1.063x); median best-ours vs fastest comparison **1x** (range 0.784–1.12x)
- **CRC-32C continuation loop 64 KiB in 4096-byte chunks (GiB/s)** (`65536:4096`): median SIMD speedup **0.957x** (range 0.813–1.029x); median best-ours vs fastest comparison **0.99x** (range 0.833–1.153x)
- **CRC-32C continuation loop 64 KiB in 64-byte chunks (GiB/s)** (`65536:64`): median SIMD speedup **1x** (range 0.968–1.034x); median best-ours vs fastest comparison **0.996x** (range 0.834–1.176x)

## CRC-32C check-empty, 0 input bytes (ns) (ns)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **8.523** | 8.794 | 8.787 | 0.969x | 1.031x |
| linux / wasm | **21.438** | 22.636 | 23.527 | 0.947x | 1.097x |
| linux / wasm-gc | 10.812 | **10.704** | 10.816 | 1.01x | 1.01x |
| linux / js | **7.278*** | 13.519 | 15.765 | 0.538x* | 2.166x* |
| macos / native | **11.859*** | 14.291* | 27.869* | 0.83x* | 2.35x* |
| macos / wasm | **19.981** | 28.455* | 24.921* | 0.702x* | 1.247x* |
| macos / wasm-gc | **9.17*** | 16.683* | 10.157* | 0.55x* | 1.108x* |
| macos / js | 19.205* | **14.827*** | 18.13* | 1.295x* | 1.223x* |
| windows / native | 44.938 | 44.578 | **44.465** | 1.008x | 0.997x |
| windows / wasm | **27.291** | 33.358* | 29.881 | 0.818x* | 1.095x |
| windows / wasm-gc | 15.439 | 16.655 | **14.669** | 0.927x | 0.95x |
| windows / js | **9.533*** | 29.58 | 32.707* | 0.322x* | 3.431x* |

## CRC-32C check-16, 16 input bytes (ns) (ns)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **12.168** | 13.541 | 12.735 | 0.899x | 1.047x |
| linux / wasm | **32.158** | 33.316 | 32.43 | 0.965x | 1.008x |
| linux / wasm-gc | 28.356 | 31.061 | **27.196** | 0.913x | 0.959x |
| linux / js | 29.98 | **29.864** | 32.836 | 1.004x | 1.1x |
| macos / native | 16.629* | 24.263* | **14.538*** | 0.685x* | 0.874x* |
| macos / wasm | **31.429*** | 48.02* | 44.532* | 0.654x* | 1.417x* |
| macos / wasm-gc | 35.479* | **32.492*** | 34.01* | 1.092x* | 1.047x* |
| macos / js | **30.152** | 39.96* | 33.539 | 0.755x* | 1.112x |
| windows / native | 52.093 | **50.442** | 53.076 | 1.033x | 1.052x |
| windows / wasm | **39.169** | 49.071* | 39.512 | 0.798x* | 1.009x |
| windows / wasm-gc | 34.347 | 36.975 | **32.656** | 0.929x | 0.951x |
| windows / js | 42.251* | **39.095*** | 43.846* | 1.081x* | 1.122x* |

## CRC-32C check-4k, 4 KiB input (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.702 | **1.73** | 1.702 | 1.017x | 1.016x |
| linux / wasm | **1.537** | 1.313 | 1.533 | 0.854x | 1.003x |
| linux / wasm-gc | 0.801 | 0.799 | **0.9** | 0.998x | 0.89x |
| linux / js | **1** | 0.992 | 0.911 | 0.992x | 1.097x |
| macos / native | 1.14* | 0.957* | **1.252*** | 0.84x* | 0.911x* |
| macos / wasm | **0.935*** | 0.796* | 0.81* | 0.851x* | 1.154x* |
| macos / wasm-gc | 0.532* | 0.529* | **0.593*** | 0.995x* | 0.897x* |
| macos / js | **0.864*** | 0.785* | 0.634* | 0.908x* | 1.363x* |
| windows / native | 1.652 | 1.527 | **1.657** | 0.924x | 0.997x |
| windows / wasm | **1.329** | 1.157 | 1.285* | 0.871x | 1.035x* |
| windows / wasm-gc | 0.648 | 0.643 | **0.765** | 0.993x | 0.847x |
| windows / js | **0.804*** | 0.677* | 0.668* | 0.842x* | 1.203x* |

## CRC-32C check-4k-off1 at view offset 1 (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.696 | **1.737** | 1.688 | 1.025x | 1.029x |
| linux / wasm | **1.536** | 1.312 | 1.531 | 0.854x | 1.004x |
| linux / wasm-gc | 0.801 | 0.797 | **0.9** | 0.995x | 0.889x |
| linux / js | **1** | 0.997 | 0.912 | 0.998x | 1.096x |
| macos / native | 1.508* | 1.197* | **1.611*** | 0.794x* | 0.936x* |
| macos / wasm | 0.767* | 0.689* | **0.798*** | 0.899x* | 0.96x* |
| macos / wasm-gc | **0.586*** | 0.553* | 0.569 | 0.943x* | 1.03x* |
| macos / js | **0.706*** | 0.669* | 0.657* | 0.947x* | 1.075x* |
| windows / native | 1.655 | 1.527 | **1.658** | 0.923x | 0.998x |
| windows / wasm | 1.257 | 1.097* | **1.311** | 0.873x* | 0.959x |
| windows / wasm-gc | 0.676 | 0.654 | **0.728*** | 0.967x | 0.929x* |
| windows / js | **0.811*** | 0.604* | 0.7* | 0.745x* | 1.159x* |

## CRC-32C check-1m, 1 MiB input (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.694 | **1.749** | 1.699 | 1.032x | 1.029x |
| linux / wasm | **1.53** | 1.306 | 1.527 | 0.853x | 1.002x |
| linux / wasm-gc | 0.803 | 0.804 | **0.901** | 1.001x | 0.892x |
| linux / js | 1.002 | **1.002** | 0.914 | 1.001x | 1.096x |
| macos / native | 1.012* | 0.916* | **1.292*** | 0.905x* | 0.784x* |
| macos / wasm | 0.835* | 0.828 | **0.939** | 0.992x* | 0.889x* |
| macos / wasm-gc | 0.518* | 0.542* | **0.645*** | 1.048x* | 0.841x* |
| macos / js | **0.8** | 0.734* | 0.739* | 0.918x* | 1.082x* |
| windows / native | 1.678 | 1.552 | **1.681** | 0.925x | 0.999x |
| windows / wasm | **1.21*** | 1.052 | 1.182* | 0.869x* | 1.023x* |
| windows / wasm-gc | 0.617* | 0.61* | **0.713*** | 0.99x* | 0.865x* |
| windows / js | 0.807* | **0.857** | 0.765 | 1.063x* | 1.12x |

## CRC-32C continuation loop 64 KiB in 4096-byte chunks (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.694 | **1.743** | 1.703 | 1.029x | 1.024x |
| linux / wasm | **1.555** | 1.318 | 1.549 | 0.847x | 1.004x |
| linux / wasm-gc | 0.791 | 0.791 | **0.904** | 0.999x | 0.875x |
| linux / js | 0.982 | **1.001** | 0.913 | 1.019x | 1.096x |
| macos / native | 1.265* | 1.028* | **1.518*** | 0.813x* | 0.833x* |
| macos / wasm | 0.859* | 0.839 | **0.984** | 0.976x* | 0.873x* |
| macos / wasm-gc | 0.599* | 0.562* | **0.611*** | 0.938x* | 0.981x* |
| macos / js | **0.823*** | 0.807* | 0.713* | 0.981x* | 1.153x* |
| windows / native | 1.687 | 1.541 | **1.689** | 0.913x | 0.999x |
| windows / wasm | 1.275 | 1.132 | **1.298** | 0.888x | 0.982x |
| windows / wasm-gc | 0.599* | 0.557* | **0.695*** | 0.931x* | 0.861x* |
| windows / js | 0.871 | **0.872** | 0.771 | 1x | 1.13x |

## CRC-32C continuation loop 64 KiB in 64-byte chunks (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.654 | 1.65 | **1.662** | 0.998x | 0.995x |
| linux / wasm | 1.447 | 1.434 | **1.45** | 0.991x | 0.998x |
| linux / wasm-gc | 0.777 | 0.777 | **0.864** | 1x | 0.899x |
| linux / js | 0.939 | **0.94** | 0.836 | 1x | 1.124x |
| macos / native | 1.52 | 1.472* | **1.623** | 0.968x* | 0.936x |
| macos / wasm | 0.911* | 0.942* | **0.949*** | 1.034x* | 0.992x* |
| macos / wasm-gc | 0.47* | 0.482* | **0.578*** | 1.027x* | 0.834x* |
| macos / js | 0.736* | **0.745** | 0.716 | 1.012x* | 1.04x |
| windows / native | 1.635 | 1.623 | **1.639** | 0.993x | 0.997x |
| windows / wasm | 1.243 | **1.246** | 1.245 | 1.003x | 1.001x |
| windows / wasm-gc | 0.591* | 0.575* | **0.646*** | 0.972x* | 0.916x* |
| windows / js | 0.812 | **0.826** | 0.703 | 1.017x | 1.176x |

## Interpretation and bottleneck notes

**Headline (classic non-CLMUL/non-hardware-CRC result): scalar slice-by-8 already breaks per-byte serial dependency, so the 4-lane V128 braid is not faster than `own-scalar` (it is ~8% slower median on native, ~15% slower on `wasm`), and `own-scalar` merely ties `gaato` because both are slice-by-8.** **SIMD vs our own scalar (`SIMD/scalar`):** for `check >= 256` views (where `simd=true` actually runs braid on `native`/`wasm`), `SIMD/scalar` medians are `0.92` on native (range `0.88-0.99`; per-OS medians `[1.02, 0.85, 0.92]` = `[linux, macos, windows]` - Linux native slightly positive at `~1.03x` median, macOS ~`0.85x`, Windows ~`0.92x`) and `0.85` on `wasm` (`[0.85, 0.90, 0.87]` per-OS medians). Big-chunk continuation `cont-*` (chunks `1024/4096/16384`) shows the same pattern (`SIMD/scalar` median `0.92` native / `0.86` `wasm`). Code-level cause: portable `V128` has **no hardware CRC32C instruction (SSE4.2 `crc32`) and no carry-less multiply (PCLMULQDQ)**. Our braid still performs the same **16 scalar table lookups per 16-byte block** as slice-by-8, but adds per-block `i32x4` lane extracts (`i32x4_extract_lane`), scalar XOR/fold into four separate lane states, and `i32x4_const` repacking (`_mm_set_epi64x`/insert sequences on SSE2) plus final `Z^(-4j)` back-shift table combine. Slice-by-8 instead XORs two aligned-in-register `u32` loads into the CRC register and folds 8 table lookups per 8 bytes directly in scalar registers with no vector-scalar round trips. On `wasm` `i32x4.extract_lane`/`replace_lane` round trips similarly outweigh overlap of partial CRCs. **Vs `gaato` (`gaato/crc` `crc32c_update` is itself scalar slice-by-8):** on `native`, `own-scalar` matches `gaato` to within ~1-3% (`best/ref` median `1.00` on `check >= 256`, `sc/ref` median `1.00`, range `1.00-1.03` - essentially algorithmic parity; `best/ref` uses `own-scalar` because braid is slower). On `wasm` `own-scalar` also matches `gaato` (`sc/ref` `1.00` vs `best/ref` `1.00` which mixes in `own-simd` only where braid wins slightly). **Weak / slower-than-`gaato` backends and flat cases:** (1) On `wasm-gc` our `own-scalar` slice-by-8 loop trails `gaato` by ~10-13% (`best/ref` median `0.89` on `check >= 256` and `0.88` on big-chunk continuation, range down to `~0.85`): both run scalar slice-by-8, so this is loop/byte-load codegen difference (`gaato` `fold8` inline byte assembly vs ours backing `Bytes`/`BytesView` loads and function structure), and `own-simd` is the same scalar slice-by-8 there. (2) On `js` our slice-by-8 beats `gaato` slightly (`best/ref` median `1.10` on `check >= 256`, `1.10` on continuation) with `SIMD/scalar` ~`1.00` (both labels scalar). (3) `check-empty`/`16`/`64` (`<256` bytes) and `cont-small-chunks` (64-byte chunks `< 256`) never enter braid on `native`/`wasm` (`SIMD_MIN_LEN = 256` per call), so `SIMD/scalar` is `~1.0` (`0.99` native for `cont-small-chunks`) except extreme tiny-input timer noise (e.g. `js` `check-empty` `SIMD/scalar` `0.54*` 3-OS median from per-OS values `[0.54, 1.30, 0.32]` - nanosecond-scale `mean` with very high CV on `js`/macOS, not real SIMD cost). Noise note: median `std_dev_pct` is low on native (`0.58%`) but higher on `wasm-gc`/`js` (`4.28%`/`4.44%`; `52`/`51` of 108 CV >= 5%), so the ~`0.85-0.92` braid deficits on `wasm`/macOS are modest single-digit-to-15% effects best read with the `*` flags in tables.

## Runners

- linux · AMD EPYC 9V74 80-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 7763 64-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
