# Bitsliced AES benchmarks (RustCrypto aes 0.9.4 fixslice port)

Attempt 1 of [CI run 51722245977](https://github.com/justjavac/moonbit-simd/actions/runs/51722245977) measured [1e3deb5](https://github.com/justjavac/moonbit-simd/commit/1e3deb5cf2f1bd126645176ae8787510bf4b91ae). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports software **fixsliced bitsliced AES-128/192/256** (no hardware AES-NI path) after RustCrypto `aes` 0.9.4 `backends/fixslice` (bitsliced S-box Boolean circuit, ShiftRows, MixColumns, `u16` MinWord key expansion). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/cipher/aes@0.5.2` plus `cipher/mode` `Ctr` - `mooncrypt` uses BearSSL CT64 `UInt64` 4-block bitsliced batches in `encrypt_blocks`/`decrypt_blocks`). Our scalar block kernel uses `u32` 2-block planes (zero `UInt64` arithmetic in the block loop); `simd=true` on `native`/`wasm` runs `V128` `i64x2` batches of **8 blocks per vector pass** (two `u64` 4-block plane sets in lanes 0 and 1, lane-local shift/or rotations, no `shuffle`/`swizzle`) for full 8-block groups of `encrypt_blocks`/`decrypt_blocks` and full 128-byte batches of `ctr_xor` (plus one final `V128` pass into a preallocated 128-byte buffer for `1..127` tail bytes). Inputs with `< 8` blocks (`ecb128-enc-64` = 4 blocks) and `encrypt_block`/`decrypt_block` use the scalar kernel on all backends; `wasm-gc`/`js` `simd=true` falls back to scalar. `ecb-*` prebuilds `Cipher` objects (round keys expanded) outside timing for all three labels and times `encrypt_blocks(view)`/`decrypt_blocks(view)` returning fresh exact-length `Bytes` with no padding; raw ECB block operations are benchmarked as a block-permutation primitive, not recommended for semantic encryption without an IV mode. `ctr-*` times stateless one-shot `ctr_xor(iv, view)` on prebuilt `Cipher` (full-width 128-bit big-endian counter increment initialized inside each timed call) against `mooncrypt` fresh `Ctr::new(mc_cipher, iv)` inside each timed callback followed by `.apply(view)` (`mc_cipher` prebuilt outside timing; fresh `Ctr` required because `mooncrypt` `Ctr` mutates its counter on `apply`). Throughput uses input bytes (`GiB/s`) except 64-byte `ecb128-enc-64` in ns. Timed outputs are kept via a dedicated `@bench` keep sink. Snapshot provenance: all three OS records in this report come from one complete single-library workflow_dispatch run 51722245977 (run_id 51722245977 shown above), run_attempt 1, source_commit 1e3deb5cf2f1bd126645176ae8787510bf4b91ae, with Measure (linux/macos/windows) and Generate module reports all success. The five batch-6 modules were measured in separate per-module CI runs to stay within runner queue limits, so run_id differs across the five modules while each module's own snapshot is internally one run, one attempt, one commit.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length processed per call (plaintext or ciphertext bytes for ECB, input/output bytes XORed for CTR; 64, 4096, 65536, 65537, 1048576). `param` means: input view byte offset in backing Bytes (0 or 1 for aligned/unaligned view variants; 0 otherwise).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **AES-128 ECB encrypt 64 bytes (4 blocks, offset 0, ns)** (`64:0`): median SIMD speedup **0.994x** (range 0.768–1.091x); median best-ours vs fastest comparison **2.73x** (range 1.29–31.682x)
- **AES-128 ECB encrypt 65536 bytes (offset 0)** (`65536:0`): median SIMD speedup **1.406x** (range 1–2.208x); median best-ours vs fastest comparison **5.512x** (range 1.267–35.629x)
- **AES-128 ECB encrypt 1048576 bytes (offset 0)** (`1048576:0`): median SIMD speedup **1.43x** (range 0.904–2.638x); median best-ours vs fastest comparison **6.054x** (range 1.283–34.949x)
- **AES-128 ECB decrypt 65536 ciphertext bytes (offset 0)** (`65536:0`): median SIMD speedup **1.447x** (range 0.964–3.914x); median best-ours vs fastest comparison **6.864x** (range 1.343–32.48x)
- **AES-256 ECB encrypt 65536 bytes (offset 0)** (`65536:0`): median SIMD speedup **1.456x** (range 0.974–3.375x); median best-ours vs fastest comparison **5.709x** (range 1.165–34.759x)
- **AES-128-CTR XOR 65536 bytes at view offset 1 with fixed 16-byte IV** (`65536:1`): median SIMD speedup **1.507x** (range 0.848–2.887x); median best-ours vs fastest comparison **7.186x** (range 1.341–34.084x)
- **AES-256-CTR XOR 1048576 bytes with fixed 16-byte IV (offset 0)** (`1048576:0`): median SIMD speedup **1.52x** (range 0.976–2.875x); median best-ours vs fastest comparison **6.778x** (range 1.244–30.355x)
- **AES-128-CTR XOR 65537 bytes including partial 1-byte tail block (offset 0)** (`65537:0`): median SIMD speedup **1.542x** (range 0.984–2.87x); median best-ours vs fastest comparison **7.574x** (range 1.36–31.622x)

## AES-128 ECB encrypt 64 bytes (4 blocks, offset 0, ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **301.935** | 318.122* | 416.871 | 0.949x* | 1.381x |
| linux / wasm | **331.865** | 333.551 | 1571.641 | 0.995x | 4.736x |
| linux / wasm-gc | 371.349 | **368.152** | 475.025 | 1.009x | 1.29x |
| linux / js | 439.438 | **419.762** | 13298.8 | 1.047x | 31.682x |
| macos / native | **554.634*** | 585.993* | 787.131* | 0.946x* | 1.419x* |
| macos / wasm | 680.615* | **638.857*** | 2425.644* | 1.065x* | 3.797x* |
| macos / wasm-gc | **602.014*** | 783.494* | 1001.055* | 0.768x* | 1.663x* |
| macos / js | 696.74* | **638.733*** | 15216.237* | 1.091x* | 23.823x* |
| windows / native | 414.94 | **412.049** | 636.136 | 1.007x | 1.544x |
| windows / wasm | **353.268** | 355.703 | 1607.958 | 0.993x | 4.552x |
| windows / wasm-gc | **390.595** | 400.906 | 504.774 | 0.974x | 1.292x |
| windows / js | **434.128** | 439.561 | 13308.978 | 0.988x | 30.657x |

## AES-128 ECB encrypt 65536 bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.208 | **0.39** | 0.15 | 1.874x | 2.594x |
| linux / wasm | 0.201 | **0.359** | 0.04 | 1.784x | 8.989x |
| linux / wasm-gc | **0.166** | 0.166 | 0.129 | 1x | 1.289x |
| linux / js | 0.16 | **0.162** | 0.005 | 1.014x | 35.629x |
| macos / native | 0.102* | **0.173*** | 0.069* | 1.693x* | 2.512x* |
| macos / wasm | 0.096* | **0.213*** | 0.027* | 2.208x* | 7.842x* |
| macos / wasm-gc | 0.083* | **0.093*** | 0.071* | 1.119x* | 1.314x* |
| macos / js | 0.114 | **0.117** | 0.004 | 1.027x | 28.137x |
| windows / native | 0.158 | **0.335** | 0.105 | 2.115x | 3.183x |
| windows / wasm | 0.191 | **0.346** | 0.039 | 1.809x | 8.856x |
| windows / wasm-gc | 0.157 | **0.159** | 0.125 | 1.008x | 1.267x |
| windows / js | 0.148 | **0.15** | 0.004 | 1.007x | 33.299x |

## AES-128 ECB encrypt 1048576 bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.208 | **0.387** | 0.151 | 1.862x | 2.554x |
| linux / wasm | 0.2 | **0.362** | 0.041 | 1.816x | 8.911x |
| linux / wasm-gc | **0.156** | 0.155 | 0.119 | 0.999x | 1.311x |
| linux / js | **0.162** | 0.162 | 0.005 | 1x | 34.949x |
| macos / native | 0.096* | **0.254*** | 0.073* | 2.638x* | 3.502x* |
| macos / wasm | 0.096* | **0.227*** | 0.026* | 2.368x* | 8.735x* |
| macos / wasm-gc | **0.086*** | 0.081* | 0.066* | 0.937x* | 1.315x* |
| macos / js | **0.116** | 0.105* | 0.004 | 0.904x* | 27.224x |
| windows / native | 0.161 | **0.33** | 0.105 | 2.049x | 3.143x |
| windows / wasm | 0.187 | **0.341** | 0.04 | 1.819x | 8.606x |
| windows / wasm-gc | 0.149 | **0.156** | 0.122 | 1.045x | 1.283x |
| windows / js | **0.153** | 0.153 | 0.005 | 0.998x | 32.858x |

## AES-128 ECB decrypt 65536 ciphertext bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.196 | **0.354** | 0.119 | 1.806x | 2.982x |
| linux / wasm | 0.179 | **0.367** | 0.052 | 2.046x | 7.05x |
| linux / wasm-gc | 0.155 | **0.156** | 0.116 | 1.003x | 1.343x |
| linux / js | **0.146** | 0.145 | 0.004 | 0.991x | 32.48x |
| macos / native | 0.095* | **0.373*** | 0.056* | 3.914x* | 6.677x* |
| macos / wasm | 0.102* | **0.248*** | 0.026* | 2.423x* | 9.365x* |
| macos / wasm-gc | **0.087*** | 0.084* | 0.061* | 0.964x* | 1.437x* |
| macos / js | 0.103* | **0.112** | 0.004* | 1.088x* | 31.648x* |
| windows / native | 0.142 | **0.327** | 0.09 | 2.305x | 3.643x |
| windows / wasm | 0.167 | **0.341** | 0.048 | 2.043x | 7.082x |
| windows / wasm-gc | 0.149 | **0.15** | 0.11 | 1.009x | 1.358x |
| windows / js | **0.131** | 0.127* | 0.004 | 0.964x* | 30.555x |

## AES-256 ECB encrypt 65536 bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.151 | **0.296** | 0.121 | 1.96x | 2.455x |
| linux / wasm | 0.147 | **0.274** | 0.032 | 1.867x | 8.65x |
| linux / wasm-gc | **0.122** | 0.122 | 0.105 | 0.999x | 1.167x |
| linux / js | **0.124** | 0.124 | 0.004 | 0.998x | 34.759x |
| macos / native | 0.079* | **0.268*** | 0.075 | 3.375x* | 3.57x* |
| macos / wasm | 0.063* | **0.157*** | 0.02* | 2.486x* | 7.848x* |
| macos / wasm-gc | **0.067*** | 0.065* | 0.057* | 0.974x* | 1.165x* |
| macos / js | 0.065* | **0.067*** | 0.002* | 1.03x* | 28.792x* |
| windows / native | 0.118 | **0.258** | 0.09 | 2.183x | 2.875x |
| windows / wasm | 0.138 | **0.264** | 0.031 | 1.922x | 8.615x |
| windows / wasm-gc | 0.117 | **0.12** | 0.103 | 1.02x | 1.166x |
| windows / js | 0.105* | **0.11*** | 0.003 | 1.045x* | 33.054x* |

## AES-128-CTR XOR 65536 bytes at view offset 1 with fixed 16-byte IV (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.184 | **0.387** | 0.127 | 2.102x | 3.051x |
| linux / wasm | 0.172 | **0.344** | 0.035 | 2x | 9.822x |
| linux / wasm-gc | 0.147 | **0.147** | 0.109 | 1.002x | 1.35x |
| linux / js | 0.14 | **0.14** | 0.004 | 1.001x | 31.153x |
| macos / native | 0.112* | **0.322*** | 0.064* | 2.887x* | 5.032x* |
| macos / wasm | 0.092* | **0.226** | 0.024* | 2.451x* | 9.34x* |
| macos / wasm-gc | **0.092*** | 0.078* | 0.069* | 0.848x* | 1.341x* |
| macos / js | **0.091*** | 0.089* | 0.003* | 0.973x* | 34.084x* |
| windows / native | 0.159 | **0.345** | 0.093 | 2.174x | 3.712x |
| windows / wasm | 0.165 | **0.332** | 0.032* | 2.013x | 10.365x* |
| windows / wasm-gc | 0.141 | **0.141** | 0.103 | 1.002x | 1.367x |
| windows / js | 0.13 | **0.132** | 0.005 | 1.014x | 29.189x |

## AES-256-CTR XOR 1048576 bytes with fixed 16-byte IV (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.138 | **0.291** | 0.106 | 2.113x | 2.743x |
| linux / wasm | 0.131 | **0.267** | 0.028 | 2.044x | 9.382x |
| linux / wasm-gc | 0.108 | **0.109** | 0.085 | 1.006x | 1.282x |
| linux / js | **0.106** | 0.104 | 0.004 | 0.981x | 30.355x |
| macos / native | 0.075* | **0.216*** | 0.051* | 2.875x* | 4.208x* |
| macos / wasm | 0.067* | **0.176*** | 0.018* | 2.625x* | 9.734x* |
| macos / wasm-gc | 0.069* | **0.071*** | 0.057 | 1.015x* | 1.244x* |
| macos / js | **0.059*** | 0.059* | 0.003* | 0.998x* | 22.998x* |
| windows / native | 0.117 | **0.253** | 0.076 | 2.171x | 3.345x |
| windows / wasm | 0.126 | **0.254** | 0.027 | 2.025x | 9.347x |
| windows / wasm-gc | **0.109** | 0.106 | 0.081 | 0.976x | 1.34x |
| windows / js | 0.103 | **0.103** | 0.003 | 1.002x | 29.472x |

## AES-128-CTR XOR 65537 bytes including partial 1-byte tail block (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.184 | **0.386** | 0.127 | 2.101x | 3.045x |
| linux / wasm | 0.172 | **0.35** | 0.035 | 2.035x | 10.015x |
| linux / wasm-gc | 0.147 | **0.148** | 0.109 | 1.001x | 1.36x |
| linux / js | **0.137** | 0.137 | 0.004* | 0.999x | 31.622x* |
| macos / native | 0.107* | **0.306*** | 0.059* | 2.87x* | 5.153x* |
| macos / wasm | 0.098 | **0.221*** | 0.022* | 2.249x* | 9.995x* |
| macos / wasm-gc | 0.088* | **0.093*** | 0.065* | 1.049x* | 1.429x* |
| macos / js | 0.084* | **0.086** | 0.003* | 1.015x* | 25.841x* |
| windows / native | 0.156 | **0.35** | 0.09 | 2.243x | 3.89x |
| windows / wasm | 0.164 | **0.334** | 0.033 | 2.036x | 10.018x |
| windows / wasm-gc | 0.139 | **0.142** | 0.103 | 1.025x | 1.388x |
| windows / js | **0.13** | 0.128 | 0.004 | 0.984x | 29.611x |

## Interpretation and bottleneck notes

Ratios are 3-OS medians of unrounded mean-time ratios (`SIMD/scalar` = `own-scalar` / `own-simd` time; `best-ours vs mooncrypt` = `mooncrypt` time / best `own-*` time, **above 1 = ours/SIMD faster**). CV >= 5% affects roughly a third of cases per backend (36/108 native, 35/108 wasm, 36/108 wasm-gc, 33/108 js); large multi-x gaps below are consistent across all three OSes.

**We beat `mooncrypt` on every case on every backend**, and `native`/`wasm` vector batches are large wins.
- **`js` is 29.5-35.1x faster than `mooncrypt` on every group** (3-OS medians `29.47x` to `35.13x`, including 64-byte `ecb128-enc-64` at 30.66x and bulk/CTR at 29.5-35.1x), with `SIMD/scalar` ~1.0 because both labels run our scalar fallback. Root cause is integer width on JS: `mooncrypt` BearSSL CT64 represents bit-planes as `UInt64`, which lowers to **`BigInt`** on JS; our scalar block loop (`scalar.mbt`) uses exclusively **`u32` words** (zero `UInt64` literals in the block kernel), which V8 executes as native 32-bit bitwise instructions without BigInt heap allocation.
- **`wasm` wins 8.5-8.9x on bulk ECB and 9.4-10.0x on CTR** (and 4.55x even at 64 B). `SIMD/scalar` is **~1.8-2.1x** across bulk ECB and CTR (`ecb128-dec-64k` 2.05, `ctr128-4k` 2.03, `ecb128-enc-64k` 1.81).
- **`native` `best-ours` is 2.59-3.96x on 64 KiB-1 MiB ECB and CTR** (`ecb128-dec` 3.49-3.64x, `ctr128-4k` 3.96x, `ctr128-partial` 3.89x; Linux `ecb128-dec-1m` `own-simd` 2765 us, ~0.35 GiB/s software fixsliced AES without AES-NI) and **1.42x** at 64 B. `SIMD/scalar` on native bulk/CTR is **1.81-2.32x** (`ecb128-dec-64k`/`dec-1m` **2.30-2.32x**, `ctr128` **2.17-2.28x**, `ecb128-enc` **1.87-2.11x**), and `own-scalar` alone beats `mooncrypt` by **1.25-1.74x**.
- Mechanism of the ~2x SIMD gain over our scalar: our scalar kernel packs **2 blocks per `u32` word** while the `V128` `i64x2` kernel packs **8 blocks per vector step** (lane 0 = 4-block `u64` planes, lane 1 = second 4-block set via `pair_u64`), running the same bitsliced S-box/ShiftRows/MixColumns Boolean circuit with lane-local `i64x2` shift/or rotations and zero per-batch heap allocations (SSA locals only, `pair_u64` via `splat`+`replace_lane`, no `shuffle`/`swizzle`). Why the ratio settles at ~2x rather than the 4x lane-width ratio: input/output bit-plane packing/unpacking uses scalar loads/stores and shifts/lane extracts (`pack4_lo` etc.) rather than gather or `shuffle`, and 1 MiB output allocation/write traffic adds a memory floor.

**Weak or flat cases and why.**
1. **`ecb128-enc-64` (64 bytes = 4 blocks) has `SIMD/scalar` ~1.0** (`0.95` native, `0.99` wasm, `0.97` wasm-gc, `1.05` js; unit `ns`). `encrypt_blocks_simd` vectorizes only full 8-block groups (`while i + 8 <= nblocks`) and hands `< 8` blocks to the same scalar `u32` tail loop that `own-scalar` runs, so 4-block inputs do **identical scalar block work** in both labels (the 0.95 native spread is tiny wrapper/branch cost). Likewise `encrypt_block`/`decrypt_block` single-block APIs always use scalar on all backends by design. Even here `best-ours vs mooncrypt` is `1.42x` native / `4.55x` wasm / `1.29x` wasm-gc / `30.66x` js.
2. **`wasm-gc` and `js` have no vector execution for `simd=true`** (scalar fallback), so `SIMD/scalar` is ~1.0 (`0.97-1.02` wasm-gc, `0.99-1.05` js). On `wasm-gc` our margin over `mooncrypt` narrows to **`1.17-1.40x`** (weakest on `ecb256-enc-*` at **1.17-1.21x**): unlike JS, Wasm-GC executes `UInt64` as native `i64` with no BigInt penalty, so `mooncrypt`'s CT64 4-block `i64` batches keep their throughput density and our advantage comes only from leaner `u32` layout/scheduling rather than SIMD. On `js` `UInt64` BigInt penalty is what produces the ~30-35x gap, not vector instructions.

## Runners

- linux · AMD EPYC 9V45 96-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V45 96-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
