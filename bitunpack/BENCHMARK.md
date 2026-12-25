# LSB-first packed integer bit unpacking with V128 lanes ported from Apache Arrow bpacking

Attempt 1 of [CI run 51841136878](https://github.com/justjavac/moonbit-simd/actions/runs/51841136878) measured [f2970cb](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **LSB-first contiguous packed-integer bit unpacking** (unsigned `bit_width`-bit values starting at stream bit `j*bit_width`, bit 0 = LSB of first byte, least significant bit of each value first, **no group-of-8 padding**, Parquet bit-packed value run layout - byte-identical layout to `colenc` `bit_unpack`) after Apache Arrow `apache-arrow-27.0.0` (commit `c346f5f6a51cc6bf7b902d7d4dfd74050ab0e6ae`) `cpp/src/arrow/util` `bpacking` LSB-first semantics (`bpacking_scalar_codegen.py` provenance from `lemire/FrameOfReference` `turbopacking64.py` noted in `NOTICE`; Apache-2.0 `LICENSE-APACHE`). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `colenc` (`superbigcup325/colenc/primitives@0.2.0` `bit_unpack`). Public `unpack(data, bit_width, count, max_values~=16777216, simd~=true)` supports `bit_width` in `0..=32` and returns a fresh non-negative `Array[Int64]` of `count` values (`0 ..= 2^bit_width - 1`), validating width, `count >= 0`, `count <= max_values`, and byte sufficiency `need = ceil(count*bit_width/8) <= view.length()` (computed in `Int64`) before allocation or reads; trailing view bytes are never read and no SIMD window reads past `need`. **Exact `own-simd` dispatch**: widths `{8, 16, 32}` always use specialized scalar fixed-stride `u8`/`u16`/`u32` loops for **both** `own-scalar` and `own-simd` on all backends (byte-aligned load/store bound). The other 28 widths (`1..=32` except `8, 16, 32`) on `native`/`wasm` with `simd=true` and `count >= 64` run a **4-block `i64x2` V128 cycle-slot kernel**: period `cycle = 8/gcd(bit_width, 8)` in `{1, 2, 4, 8}`, byte stride `cycle*bit_width/8` per block group, constant per-slot byte offset and uniform shift `shift_s = (s*bit_width)&7` via `i64x2_shr_u` + mask (`shift_s + bit_width <= 39` bits so one `u64` window covers each value), bounded by precomputed per-slot `b_vec_end` so every 8-byte window read ends `<= need`, followed by bounded scalar cleanup of leftover blocks and `count % cycle` tail values. All other cases (`simd=false` on any backend, `count < 64` on vector backends, `bit_width=0`, `wasm-gc`/`js`) use the scalar `u64` window kernel (two `unsafe_read_uint32_le` assembly for unaligned safety) or fixed-stride loops for `{8,16,32}`. Consequently benchmark shapes with `bit_width=8` (`4096:8`) and `bit_width=32` (`16384:32`, `262144:32`) run the identical scalar loop under `own-scalar` and `own-simd`, whereas 9 benchmark shapes spanning 8 distinct widths (`12` at both `count=64` and `16384`, plus `31, 1, 17, 24, 10, 21, 13`, all with `count >= 64`) run V128 on `native`/`wasm` `own-simd`. `<size>` is `count` and `<param>` is `bit_width`; GiB/s throughput basis is packed input bytes `byte_count = (count*bit_width)/8` (not output `8*count` bytes), and `bit_width` `12` and `31` at `count=64` are ns. Timed calls allocate the fresh `Array[Int64]` inside timing and pass `max_values=16777216` explicitly to both ours and `colenc` on identical view-offset-0 slices, keeping results via `@bench` keep sink; `verify()` outside timing checks full array equality across all three labels, per-element closed-form values, and `@core_sha256.sum256` of 8-byte LE output bytes against Python SHA-256 digests.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: number of integer values `count` unpacked from the packed LSB-first byte stream per call (output is a fresh Array[Int64] of length `count`). `param` means: bit width `bit_width` in bits per packed value (12, 31, 1, 8, 17, 24, 32, 10, 21, or 13); packed input byte length is `(count * bit_width) / 8` (all benchmark count*width products are exact multiples of 8).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **LSB-first bit unpack count=64 width=12 (ns per call)** (`64:12`): median SIMD speedup **1.01x** (range 0.901–1.602x); median best-ours vs fastest comparison **1.098x** (range 0.647–1.431x)
- **LSB-first bit unpack count=64 width=31 (ns per call)** (`64:31`): median SIMD speedup **0.998x** (range 0.842–1.785x); median best-ours vs fastest comparison **1.766x** (range 1.165–2.842x)
- **LSB-first bit unpack width=8 count=4096 (GiB/s of packed input)** (`4096:8`): median SIMD speedup **1.001x** (range 0.911–1.073x); median best-ours vs fastest comparison **2.915x** (range 1.974–8.558x)
- **LSB-first bit unpack width=12 count=16384 (GiB/s of packed input)** (`16384:12`): median SIMD speedup **1.178x** (range 0.932–3.678x); median best-ours vs fastest comparison **1.647x** (range 0.68–3.788x)
- **LSB-first bit unpack width=32 count=16384 (GiB/s of packed input)** (`16384:32`): median SIMD speedup **1.004x** (range 0.979–1.21x); median best-ours vs fastest comparison **7.07x** (range 1.266–14.603x)
- **LSB-first bit unpack width=21 count=65536 (GiB/s of packed input)** (`65536:21`): median SIMD speedup **1.089x** (range 0.864–2.383x); median best-ours vs fastest comparison **2.258x** (range 0.842–3.021x)
- **LSB-first bit unpack width=32 count=262144, 1 MiB packed (GiB/s)** (`262144:32`): median SIMD speedup **1.001x** (range 0.911–1.15x); median best-ours vs fastest comparison **6.729x** (range 1.451–18.982x)

## LSB-first bit unpack count=64 width=12 (ns per call) (ns)

| OS / backend | own-scalar | own-simd | colenc | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 162.552 | 147.105 | **138.945** | 1.105x | 0.945x |
| linux / wasm | 305.863 | **272.189** | 333.362 | 1.124x | 1.225x |
| linux / wasm-gc | 410.003 | 406.763 | **283.267** | 1.008x | 0.696x |
| linux / js | **3434.314** | 3492.337 | 3991.799 | 0.983x | 1.162x |
| macos / native | 307.803* | **192.097*** | 202.62* | 1.602x* | 1.055x* |
| macos / wasm | 321.591* | **316.991*** | 409.739* | 1.015x* | 1.293x* |
| macos / wasm-gc | 373.918* | 409.582* | **242.041*** | 0.913x* | 0.647x* |
| macos / js | **2756.503*** | 3059.794* | 3945.746* | 0.901x* | 1.431x* |
| windows / native | 146.858 | **145.065** | 152.487 | 1.012x | 1.051x |
| windows / wasm | 153.36 | **153.278** | 186.493 | 1.001x | 1.217x |
| windows / wasm-gc | 227.508 | 222.994 | **154.017** | 1.02x | 0.691x |
| windows / js | **1931.28** | 1962.421 | 2203.819 | 0.984x | 1.141x |

## LSB-first bit unpack count=64 width=31 (ns per call) (ns)

| OS / backend | own-scalar | own-simd | colenc | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **151.952** | 158.642 | 249.703 | 0.958x | 1.643x |
| linux / wasm | 294.1 | **277.628** | 531.396 | 1.059x | 1.914x |
| linux / wasm-gc | 409.023 | **406.455** | 473.6 | 1.006x | 1.165x |
| linux / js | **3547.509** | 3665.844 | 8753.648 | 0.968x | 2.468x |
| macos / native | 272.128* | **152.476*** | 433.359* | 1.785x* | 2.842x* |
| macos / wasm | 315.542* | **286.558*** | 498.33* | 1.101x* | 1.739x* |
| macos / wasm-gc | **399.384*** | 461.69* | 511.357* | 0.865x* | 1.28x* |
| macos / js | 3648.872* | **3305.718** | 7595.362* | 1.104x* | 2.298x* |
| windows / native | **143.654** | 145.288* | 224.018 | 0.989x* | 1.559x |
| windows / wasm | **149.289** | 177.292 | 267.687 | 0.842x | 1.793x |
| windows / wasm-gc | 233.049 | **222.032** | 268.842 | 1.05x | 1.211x |
| windows / js | **2010.388** | 2103.494 | 4468.912 | 0.956x | 2.223x |

## LSB-first bit unpack width=8 count=4096 (GiB/s of packed input) (GiB/s)

| OS / backend | own-scalar | own-simd | colenc | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.567** | 1.566 | 0.794 | 0.999x | 1.974x |
| linux / wasm | **1.089** | 1.088 | 0.351 | 1x | 3.098x |
| linux / wasm-gc | **0.627** | 0.623 | 0.254 | 0.994x | 2.472x |
| linux / js | **0.131** | 0.13 | 0.021 | 0.991x | 6.228x |
| macos / native | **2.803*** | 2.554* | 0.449* | 0.911x* | 6.244x* |
| macos / wasm | 0.815* | **0.838*** | 0.348* | 1.028x* | 2.409x* |
| macos / wasm-gc | 0.568* | **0.579*** | 0.279* | 1.019x* | 2.073x* |
| macos / js | 0.167 | **0.179*** | 0.026* | 1.073x* | 6.906x* |
| windows / native | 2.86 | **2.877** | 1.053 | 1.006x | 2.732x |
| windows / wasm | 2.078 | **2.089** | 0.487 | 1.005x | 4.29x |
| windows / wasm-gc | **1.362** | 1.355 | 0.555 | 0.995x | 2.456x |
| windows / js | 0.347 | **0.347** | 0.041 | 1.003x | 8.558x |

## LSB-first bit unpack width=12 count=16384 (GiB/s of packed input) (GiB/s)

| OS / backend | own-scalar | own-simd | colenc | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.78 | **1.457** | 0.9 | 1.869x | 1.618x |
| linux / wasm | 0.486 | **0.841** | 0.41* | 1.73x | 2.052x* |
| linux / wasm-gc | 0.133 | 0.133 | **0.167** | 1.005x | 0.798x |
| linux / js | 0.024 | **0.024** | 0.017 | 1.003x | 1.384x |
| macos / native | 0.396* | **1.455*** | 0.54* | 3.678x* | 2.693x* |
| macos / wasm | 0.568* | **0.817*** | 0.216* | 1.438x* | 3.788x* |
| macos / wasm-gc | 0.141* | 0.132* | **0.208*** | 0.932x* | 0.68x* |
| macos / js | 0.032* | **0.032*** | 0.019* | 1.011x* | 1.676x* |
| windows / native | 1.404 | **2.544** | 1.294 | 1.812x | 1.967x |
| windows / wasm | 1.045 | **1.38** | 0.682 | 1.321x | 2.024x |
| windows / wasm-gc | 0.25 | 0.246 | **0.311** | 0.986x | 0.802x |
| windows / js | 0.043* | **0.045** | 0.033 | 1.034x* | 1.371x |

## LSB-first bit unpack width=32 count=16384 (GiB/s of packed input) (GiB/s)

| OS / backend | own-scalar | own-simd | colenc | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 7.108 | **7.124** | 1.141 | 1.002x | 6.243x |
| linux / wasm | **4.252** | 4.25 | 0.611 | 1x | 6.963x |
| linux / wasm-gc | 0.49 | **0.493** | 0.327 | 1.006x | 1.508x |
| linux / js | **0.297** | 0.295 | 0.025 | 0.995x | 11.662x |
| macos / native | 10.409* | **10.988*** | 0.752* | 1.056x* | 14.603x* |
| macos / wasm | 2.335* | **2.541** | 0.601* | 1.088x* | 4.227x* |
| macos / wasm-gc | 0.59* | **0.714*** | 0.49 | 1.21x* | 1.458x* |
| macos / js | 0.423* | **0.426*** | 0.03* | 1.008x* | 13.988x* |
| windows / native | 12.623 | **12.761** | 1.734 | 1.011x | 7.358x |
| windows / wasm | **8.432** | 8.279 | 1.175 | 0.982x | 7.178x |
| windows / wasm-gc | **0.745** | 0.729 | 0.589 | 0.979x | 1.266x |
| windows / js | **0.531** | 0.521 | 0.049 | 0.982x | 10.886x |

## LSB-first bit unpack width=21 count=65536 (GiB/s of packed input) (GiB/s)

| OS / backend | own-scalar | own-simd | colenc | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.403 | **1.998** | 1.072 | 1.424x | 1.863x |
| linux / wasm | 0.849 | **1.36** | 0.543 | 1.602x | 2.505x |
| linux / wasm-gc | 0.249 | 0.253 | **0.27** | 1.016x | 0.937x |
| linux / js | 0.034 | **0.034** | 0.015* | 1.01x | 2.323x* |
| macos / native | 0.655* | **1.561*** | 0.708* | 2.383x* | 2.204x* |
| macos / wasm | 1.082* | **1.142*** | 0.544* | 1.055x* | 2.098x* |
| macos / wasm-gc | 0.312* | 0.35* | **0.416*** | 1.124x* | 0.842x* |
| macos / js | **0.045*** | 0.039* | 0.016* | 0.864x* | 2.847x* |
| windows / native | 2.387 | **3.716** | 1.566 | 1.557x | 2.373x |
| windows / wasm | 1.825* | **2.337** | 1.011 | 1.281x* | 2.312x |
| windows / wasm-gc | 0.536 | 0.545 | **0.585** | 1.015x | 0.931x |
| windows / js | **0.058** | 0.058 | 0.019* | 0.986x | 3.021x* |

## LSB-first bit unpack width=32 count=262144, 1 MiB packed (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | colenc | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 7.329 | **7.409** | 1.151 | 1.011x | 6.435x |
| linux / wasm | 4.267 | **4.272** | 0.608 | 1.001x | 7.023x |
| linux / wasm-gc | 0.553 | **0.553** | 0.362 | 1.001x | 1.527x |
| linux / js | **0.172*** | 0.172* | 0.018 | 0.997x* | 9.666x* |
| macos / native | **14.657*** | 13.536* | 0.772* | 0.923x* | 18.982x* |
| macos / wasm | 2.296* | **2.58*** | 0.571* | 1.124x* | 4.515x* |
| macos / wasm-gc | 0.573* | **0.658*** | 0.386* | 1.15x* | 1.706x* |
| macos / js | **0.287*** | 0.261* | 0.018* | 0.911x* | 15.872x* |
| windows / native | 2.484 | **2.5** | 1.233 | 1.006x | 2.027x |
| windows / wasm | **8.42** | 8.138* | 1.146 | 0.966x* | 7.347x |
| windows / wasm-gc | **1.111** | 1.11 | 0.766 | 0.999x | 1.451x |
| windows / js | 0.328* | **0.33*** | 0.035 | 1.007x* | 9.379x* |

## Interpretation and bottleneck notes

**Headline: our fixed-stride scalar specializations for `8`/`16`/`32` beat `colenc` strongly without SIMD; V128 helps non-byte widths on `native`/`wasm` moderately, but width `1` and `wasm-gc` scalar fallback lag `colenc`.** **Non-SIMD strength (do not credit SIMD):** widths `8`/`16`/`32` always run specialized scalar fixed-stride `u8`/`u16`/`u32` loops under both `own-scalar` and `own-simd`, so their `SIMD/scalar` is `~1.00` (`1.01` native, `1.00` `wasm`). Yet `best/ref` vs `colenc` on those `8`/`32` benchmark shapes is huge: native median `6.43` (range `2.73-7.36` - `bit_width=8` `2.73`, `bit_width=32` `7.36`/`6.43`), `wasm` `6.96` (`3.10-7.02`), `wasm-gc` `1.53`, and `js` `9.67` (`6.91-11.66`). `colenc`'s `bit_unpack` runs its general variable-width bit-window loop even for 8/32-bit strides, whereas direct byte/LE-word loads with zero bit shifts win big on all backends including `js` (`UInt32` word loads avoid BigInt-style shifts). **Where V128 works (6 mid/large non-narrow widths, excluding `1`, `8`, `32`):** across `unpack:16384:12`, `16384:17`, `16384:24`, `65536:10`, `65536:21`, `262144:13` (`bit_width` `12, 17, 24, 10, 21, 13` with `count` `16384..262144`), the V128 cycle-slot uniform `i64x2_shr_u` kernel beats our scalar `u64` window loop: `SIMD/scalar` per-group 3-OS medians are `1.71` median native (range `0.97-1.95`; per-OS medians `[1.64, 2.89, 1.65]` in `[linux, macos, windows]` order) and `1.33` on `wasm` (per-OS `[1.69, 1.32, 1.30]`). Against `colenc` these 6 groups reach `best/ref` per-group 3-OS medians of `1.99` native (range `1.04-3.39`) and `2.07` on `wasm`. **Weak cases and causes:** (1) **`bit_width = 1` (`unpack:4096:1`)**: `SIMD/scalar` on native is `1.82` (per-OS `[1.82, 4.05, 1.38]` in `[linux, macos, windows]` order - beats our scalar), but `best/ref` vs `colenc` is only `0.94` native, `0.40` `wasm-gc`, and `0.57` `js`. Code-level cause: at `bit_width=1` each value uses only 1 bit, yet the slot kernel loads one `u64` (8-byte) window per lane per slot step (`cycle = 8` slots -> 16 vector window loads per 32 values, i.e. ~4 bytes of input windows touched per 1-bit output), and scatters values one by one; `colenc`'s word-shift loop extracts many 1-bit fields from a register before reloading. (2) **`count = 64` small batches (`unpack:64:12` and `unpack:64:31`)**: V128 runs at `count >= 64` but setup (`b_vec_end` precompute for `cycle` slots) dominates tiny counts: `SIMD/scalar` is `1.11` and `0.99` on native (`1.11`/`0.99` medians), and `unpack:64:12` `best/ref` is `1.05` native / `0.69` `wasm-gc`. (3) **`wasm-gc` scalar fallback on non-byte widths lags `colenc`:** `best/ref` median is `0.80` (`0.40-0.97`; e.g. width `12` at 16384 values `0.80`). Both labels run scalar there, and our scalar `u64` window loop uses `UInt64` masks/rotates and `extract_bounded` byte assembly on tails, which costs more per value on `wasm-gc` than `colenc`'s tighter bit accumulator. (4) **Very large output arrays dilute SIMD gains:** `unpack:262144:13` allocates a fresh `2 MiB` `Array[Int64]` per call and scatters values at `cycle`-stride offsets (slot `s` writes every `cycle`-th element); output allocation, cache misses, and scattered store layout bound throughput, so its native `SIMD/scalar` group median is `0.97` (per-OS `[0.62, 2.05, 0.97]`, with Linux low outlier and high CV) and `best/ref` `1.04` native (vs `js` `1.88` where ours wins scalar comparison).

## Runners

- linux · Intel(R) Xeon(R) Platinum 8370C CPU @ 2.80GHz (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V45 96-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
