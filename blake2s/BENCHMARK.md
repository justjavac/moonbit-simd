# BLAKE2s hashing and keyed hashing ported from RustCrypto blake2 (u32x4 SIMD)

Attempt 1 of [CI run 51839044273](https://github.com/justjavac/moonbit-simd/actions/runs/51839044273) measured [f2970cb](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports unkeyed and keyed **BLAKE2s** (RFC 7693: 64-byte blocks, 8x32-bit state, 10 rounds with 16/12/8/7-bit rotations, output length `out_len` 1..32 default 32, parameter block XOR `0x01010000 ^ (key_len << 8) ^ out_len`, non-empty key zero-padded to a 64-byte first block; keyed empty message compresses that key block as final with `t=64`, non-empty compresses it non-final before message blocks) after RustCrypto `blake2` 0.10.6 `u32x4` row kernel (`src/simd.rs`, `src/simd/simd_opt/u32x4.rs`, `src/macros.rs`, tag `blake2-v0.10.6`, commit `1f727ce37ff40fa0cce84eb8543a45bdd3ca4a4e`). Labels are `own-scalar` (`simd=false`, scalar `UInt32` 10-round kernel on all backends), `own-simd` (`simd=true`: on `native` and `wasm` runs the `V128` `i32x4` `u32x4` row kernel for **every** compressed block, including non-final full blocks, buffered full blocks, and the final zero-padded block, with **no byte-length cutoff and no scalar tail-block fallback**; on `wasm-gc`/`js` falls back to the scalar kernel), and `mooncrypt` (`moonbitstack/mooncrypt/hash/blake2@0.5.2` `hash` and `Hasher`, all non-raising, called with explicit `kind=Blake2s`, `len=out_len`, `key=key`). SIMD row permutes on `native` use `i64x2` lane extract/splat/replace and shifts (no SSSE3 `pshufb` or `swizzle`); `wasm` uses `i8x16.shuffle` in a `wasm`-only target file. Public one-shot `hash(input, out_len~, key~, simd~)` (keyed iff `key` non-empty; `out_len=0` raises `InvalidOutputLength` whereas mooncrypt `len=0` means default 32, and benchmarks never pass `out_len=0`) is used for `hash-*`/`keyed-*` allocating fresh digest `Bytes` per call: `out_len=32` except `hash-out16-64k` (`out_len=16`), a fixed 32-byte key only on `keyed-64k` (others unkeyed); `hash-empty` and `hash-64` are reported in ns. `stream-*` pre-slices chunks outside timing and constructs a fresh `Blake2s` / mooncrypt `Hasher` inside each timed callback for every label, writes all pre-sliced chunks (chunk size `<param>`: `1024`, `4096`, `64`, or `16384` bytes), and finalizes once (`digest()` non-consuming on local copies for ours, non-consuming `finish()` on local copies for mooncrypt). Throughput GiB/s counts uncompressed input bytes (`byte_count=size`). Results are kept via a dedicated `@bench` keep sink; `verify()` runs outside timing in both the non-bench inventory test and before each timed `bench` and checks all three digests equal offline Python `hashlib.blake2s` expected hex.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length (uncompressed message bytes) for hash-*/keyed-* and total message bytes across pre-sliced write chunks for stream-*. `param` means: view byte offset in backing Bytes (0 or 1) for hash-*/keyed-*, and target write chunk byte size (1024, 4096, 64, or 16384) for stream-*.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **BLAKE2s unkeyed hash-empty, 0 input bytes (ns)** (`0:0`): median SIMD speedup **0.922x** (range 0.571–1.164x); median best-ours vs fastest comparison **3.394x** (range 1.809–4.857x)
- **BLAKE2s hash-64, 64 input bytes (ns)** (`64:0`): median SIMD speedup **0.906x** (range 0.651–1.087x); median best-ours vs fastest comparison **3.158x** (range 1.808–5.371x)
- **BLAKE2s hash-4k-off1, 4096 bytes at offset 1 (GiB/s)** (`4096:1`): median SIMD speedup **0.729x** (range 0.272–1.095x); median best-ours vs fastest comparison **6.132x** (range 2.197–14.883x)
- **BLAKE2s hash-1m, 1 MiB input (GiB/s)** (`1048576:0`): median SIMD speedup **0.739x** (range 0.259–1.058x); median best-ours vs fastest comparison **6.282x** (range 2.159–15.138x)
- **BLAKE2s keyed-64k (32-byte key, 64 KiB input, GiB/s)** (`65536:0`): median SIMD speedup **0.782x** (range 0.305–1.126x); median best-ours vs fastest comparison **6.899x** (range 2.491–14.9x)
- **BLAKE2s stream-64k, 4096-byte writes (GiB/s)** (`65536:4096`): median SIMD speedup **0.606x** (range 0.27–1.008x); median best-ours vs fastest comparison **6.772x** (range 2.335–15.608x)
- **BLAKE2s stream-small-chunks, 64-byte writes (GiB/s)** (`65536:64`): median SIMD speedup **0.784x** (range 0.344–1.118x); median best-ours vs fastest comparison **4.632x** (range 2.292–12.878x)

## BLAKE2s unkeyed hash-empty, 0 input bytes (ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **303.433** | 386.266 | 918.118 | 0.786x | 3.026x |
| linux / wasm | **647.343** | 931.756 | 3144.449 | 0.695x | 4.857x |
| linux / wasm-gc | 355.984 | **355.366** | 683.192 | 1.002x | 1.923x |
| linux / js | 717.131 | **714.172** | 2686.579 | 1.004x | 3.762x |
| macos / native | **306.94*** | 489.378* | 742.368* | 0.627x* | 2.419x* |
| macos / wasm | **682.366** | 1194.722* | 2911.269 | 0.571x* | 4.266x |
| macos / wasm-gc | 471.083* | **404.632*** | 778.82* | 1.164x* | 1.925x* |
| macos / js | 770.842* | **730.76*** | 3078.696* | 1.055x* | 4.213x* |
| windows / native | **542.479*** | 613.957* | 1431.551* | 0.884x* | 2.639x* |
| windows / wasm | **507.274** | 782.925 | 2433.72 | 0.648x | 4.798x |
| windows / wasm-gc | **284.915** | 296.706 | 515.359 | 0.96x | 1.809x |
| windows / js | **539.895** | 546.235 | 2077.97 | 0.988x | 3.849x |

## BLAKE2s hash-64, 64 input bytes (ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **345.134** | 422.489 | 1034.985 | 0.817x | 2.999x |
| linux / wasm | **753.678** | 1007.348 | 3829.24 | 0.748x | 5.081x |
| linux / wasm-gc | 417.109 | **413.721** | 792.996 | 1.008x | 1.917x |
| linux / js | 909.01 | **907.384** | 3009.876 | 1.002x | 3.317x |
| macos / native | **368.917*** | 566.303* | 742.979* | 0.651x* | 2.014x* |
| macos / wasm | **814.801*** | 1238.419 | 3582.739* | 0.658x* | 4.397x* |
| macos / wasm-gc | **414.73*** | 428.134* | 910.389* | 0.969x* | 2.195x* |
| macos / js | 920.5* | **846.681*** | 3019.467* | 1.087x* | 3.566x* |
| windows / native | **512.187** | 607.689 | 1520.749 | 0.843x | 2.969x |
| windows / wasm | **575.14** | 831.428 | 3089.113 | 0.692x | 5.371x |
| windows / wasm-gc | 336.321 | **334.86** | 605.577 | 1.004x | 1.808x |
| windows / js | 678.124 | **672.909** | 2310.377 | 1.008x | 3.433x |

## BLAKE2s hash-4k-off1, 4096 bytes at offset 1 (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.47** | 0.272 | 0.089 | 0.577x | 5.266x |
| linux / wasm | **0.348** | 0.15 | 0.023 | 0.43x | 14.883x |
| linux / wasm-gc | **0.325** | 0.325 | 0.12 | 1x | 2.701x |
| linux / js | **0.267** | 0.267 | 0.038 | 0.999x | 7.022x |
| macos / native | **0.37*** | 0.172* | 0.168* | 0.466x* | 2.197x* |
| macos / wasm | **0.35** | 0.095* | 0.026* | 0.272x* | 13.328x* |
| macos / wasm-gc | 0.314* | **0.344*** | 0.109* | 1.095x* | 3.145x* |
| macos / js | **0.309*** | 0.27* | 0.044* | 0.874x* | 6.987x* |
| windows / native | **0.447** | 0.261 | 0.085 | 0.585x | 5.277x |
| windows / wasm | **0.443** | 0.155 | 0.031 | 0.349x | 14.348x |
| windows / wasm-gc | 0.428 | **0.429** | 0.16 | 1.002x | 2.677x |
| windows / js | **0.395** | 0.394 | 0.049 | 0.997x | 8.143x |

## BLAKE2s hash-1m, 1 MiB input (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.491** | 0.276 | 0.09 | 0.562x | 5.457x |
| linux / wasm | **0.373** | 0.154 | 0.025 | 0.413x | 15.138x |
| linux / wasm-gc | **0.333** | 0.332 | 0.121 | 0.998x | 2.74x |
| linux / js | 0.283 | **0.283** | 0.039 | 1x | 7.333x |
| macos / native | **0.352*** | 0.164* | 0.163* | 0.467x* | 2.159x* |
| macos / wasm | **0.358*** | 0.093* | 0.028* | 0.259x* | 12.675x* |
| macos / wasm-gc | **0.358** | 0.324* | 0.125* | 0.905x* | 2.857x* |
| macos / js | 0.339 | **0.358*** | 0.05 | 1.058x* | 7.107x* |
| windows / native | **0.468** | 0.268 | 0.087 | 0.572x | 5.393x |
| windows / wasm | **0.468** | 0.159 | 0.031 | 0.34x | 15.024x |
| windows / wasm-gc | **0.435** | 0.435 | 0.163 | 0.999x | 2.676x |
| windows / js | **0.425** | 0.423 | 0.049 | 0.996x | 8.63x |

## BLAKE2s keyed-64k (32-byte key, 64 KiB input, GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.489** | 0.276 | 0.09 | 0.563x | 5.447x |
| linux / wasm | **0.367** | 0.153 | 0.025 | 0.417x | 14.9x |
| linux / wasm-gc | **0.333** | 0.332 | 0.121 | 0.998x | 2.747x |
| linux / js | 0.322 | **0.323** | 0.039 | 1.001x | 8.351x |
| macos / native | **0.399*** | 0.18 | 0.16* | 0.451x* | 2.491x* |
| macos / wasm | **0.318*** | 0.097* | 0.026* | 0.305x* | 12.04x* |
| macos / wasm-gc | 0.293* | **0.33*** | 0.112 | 1.126x* | 2.949x* |
| macos / js | 0.37 | **0.379** | 0.043* | 1.024x | 8.712x* |
| windows / native | **0.464** | 0.266 | 0.087 | 0.574x | 5.336x |
| windows / wasm | **0.463** | 0.16 | 0.031 | 0.345x | 14.779x |
| windows / wasm-gc | **0.438** | 0.437 | 0.162 | 0.998x | 2.703x |
| windows / js | **0.429** | 0.425 | 0.049 | 0.99x | 8.778x |

## BLAKE2s stream-64k, 4096-byte writes (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.488** | 0.276 | 0.09 | 0.564x | 5.453x |
| linux / wasm | **0.369** | 0.149 | 0.024 | 0.404x | 15.608x |
| linux / wasm-gc | **0.331** | 0.331 | 0.12 | 0.998x | 2.753x |
| linux / js | **0.319** | 0.319 | 0.039 | 0.999x | 8.091x |
| macos / native | **0.399*** | 0.173* | 0.171 | 0.432x* | 2.335x* |
| macos / wasm | **0.37*** | 0.1* | 0.028* | 0.27x* | 13.047x* |
| macos / wasm-gc | 0.309 | **0.312*** | 0.113* | 1.008x* | 2.752x* |
| macos / js | **0.342*** | 0.217* | 0.038* | 0.635x* | 8.878x* |
| windows / native | **0.464** | 0.268 | 0.087 | 0.578x | 5.315x |
| windows / wasm | **0.465** | 0.159 | 0.031 | 0.343x | 14.905x |
| windows / wasm-gc | 0.433 | **0.437** | 0.162 | 1.008x | 2.698x |
| windows / js | **0.424** | 0.423 | 0.049 | 0.999x | 8.587x |

## BLAKE2s stream-small-chunks, 64-byte writes (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.427** | 0.263 | 0.089 | 0.616x | 4.793x |
| linux / wasm | **0.31** | 0.14 | 0.024 | 0.452x | 12.878x |
| linux / wasm-gc | **0.284** | 0.284 | 0.121 | 1x | 2.354x |
| linux / js | 0.16 | **0.161** | 0.039 | 1.006x | 4.089x |
| macos / native | **0.422*** | 0.194* | 0.182* | 0.459x* | 2.316x* |
| macos / wasm | **0.296*** | 0.102* | 0.028* | 0.344x* | 10.623x* |
| macos / wasm-gc | 0.261* | **0.291*** | 0.115* | 1.118x* | 2.541x* |
| macos / js | **0.17** | 0.162* | 0.034* | 0.951x* | 4.988x* |
| windows / native | **0.415** | 0.253 | 0.087 | 0.61x | 4.756x |
| windows / wasm | **0.39** | 0.151 | 0.031 | 0.389x | 12.532x |
| windows / wasm-gc | **0.368** | 0.366 | 0.161 | 0.995x | 2.292x |
| windows / js | 0.218 | **0.22** | 0.049 | 1.007x | 4.508x |

## Interpretation and bottleneck notes

**Headline: our scalar kernel is much faster than `mooncrypt`, but our `u32x4` V128 kernel is slower than our own scalar.** On `native`/`wasm`, `own-simd` runs V128 on every compressed block and loses to `own-scalar` on every one of the 12 groups: 3-OS `SIMD/scalar` group medians are `0.57` on native (range `0.56-0.82`) and `0.35` on `wasm` (range `0.34-0.69`); per-OS medians for bulk unkeyed `hash-*` are `[0.56, 0.47, 0.58]` on native and `[0.42, 0.28, 0.34]` on `wasm` (`[linux, macos, windows]`). Code-level causes: scalar BLAKE2s rotates (`16/12/8/7`) compile to single `ror`/`i32.rotr` instructions on fully unrolled `UInt32` registers, whereas SSSE3-free V128 rotates need shift+shift+or, native row permutes use `i64x2` extract/splat/replace plus 64-bit shifts, and message words are gathered per round via `v128_load32_zero`/`v128_load32_lane` (`pinsrw` sequences on SSE2). That overhead exceeds row-wise vector arithmetic gains for 64-byte state blocks. Consequently on native the `best-ours` winner is `own-scalar`, not `own-simd`: bulk `hash-*` `sc/ref` median is `5.33` vs `simd/ref` `3.06` on native (`14.83` vs `5.07` on `wasm`). **Where ours still wins big vs `mooncrypt`:** even `own-simd` beats `mooncrypt` (`simd/ref` `3.06` native, `5.07` `wasm` on bulk `hash-*`), while `best-ours` (`own-scalar`) beats `mooncrypt` by `5.33x` median on native (OS medians `[5.44, 2.16, 5.33]`), `14.83x` on `wasm`, `2.75x` on `wasm-gc`, and `7.33x` on `js`. `mooncrypt`'s scalar Narrow kernel loops over SIGMA index tables instead of unrolled register words, so it loses heavily on every backend. macOS native gap vs `mooncrypt` is smaller (`best-ours` OS median `2.16` on bulk unkeyed vs `5.44` Linux / `5.33` Windows): `mooncrypt` on Apple M1 runs relatively closer to ours (`~6 us` for 64 KiB vs `~11 us` on Linux x86). **Weak and flat cases:** (1) Tiny `hash-empty`/`hash-64` have `SIMD/scalar` medians of `0.80` on native and `0.67` on `wasm` (< 1, SIMD slower even on 0-64 byte inputs): these tiny inputs DO run V128 on `native`/`wasm` (no length cutoff), but fixed parameter-block init plus one-shot `Blake2s`/`digest()` small `FixedArray` allocations dominate while V128 compress of 1 block cannot beat unrolled scalar rotates. (2) `stream-small-chunks` (64-byte writes) on `js` drops to `best/ref` `4.51` (`SIMD/scalar` ~1.0) because per-chunk buffering and state copies outweigh hash throughput and V8 executes both labels' scalar path. (3) `wasm-gc`/`js` `SIMD/scalar` is `~1.00` by scalar fallback (`1.17%` median CV on `js`; `130/432` summaries have CV >= 5%, so near-1.0 deltas are noise).

## Runners

- linux · AMD EPYC 7763 64-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V74 80-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
