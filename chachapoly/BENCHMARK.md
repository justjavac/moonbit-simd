# RFC 8439 ChaCha20-Poly1305 AEAD with portable SIMD ChaCha20 block generation

Attempt 1 of [CI run 51833566153](https://github.com/justjavac/moonbit-simd/actions/runs/51833566153) measured [f2970cb](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **RFC 8439 ChaCha20-Poly1305 AEAD** (Section 2.8, 32-byte key, 12-byte nonce, 16-byte tag appended to ciphertext, one-time key from block 0 first 32 bytes, payload ChaCha20 counter starting at 1, MAC over `aad || pad16(aad) || ct || pad16(ct) || le64(aad_len) || le64(ct_len)`, constant-time XOR-fold tag comparison before decrypting) after RustCrypto `chacha20poly1305` 0.10.1 framing (`lib.rs`, `cipher.rs`, tag `chacha20poly1305-v0.10.1`, commit `c5c199953aba561261bed1c55f62b9c19d0f49cf`; ChaCha20 and Poly1305 arithmetic cross-checked against RustCrypto `chacha20` 0.10.2 and `poly1305` 0.9.1 structure, attribution in `NOTICE`). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/aead/chachapoly@0.5.2` `ChaChaPoly::new`/`seal`/`open`, stateless on prebuilt instances; `seal` non-raising, `open` raising and called via `try!` on pre-verified fixtures inside non-raising timed closures). Ours `ChaChaPoly` instances (`ChaChaPoly::new(key, simd=...)`) are prebuilt outside timing for all three labels (key schedule copied into fields, no caller key retention). Exact ChaCha20 dispatch: `simd=true` on `native`/`wasm` runs a **lane-parallel 4-block `V128` `i32x4` kernel** (each lane holds the same state-word position of one independent ChaCha20 block, counters `ctr..ctr+3`, 10 double rounds with lane-local shift/OR rotates and no shuffles inside rounds) for **full 256-byte spans** only; `<256`-byte remainder (so `seal-64` and `open-64` run entirely scalar ChaCha20 even for `own-simd`), partial blocks, and block 0 one-time-key generation use scalar ChaCha20 on all backends; `simd=false` on all backends and `simd=true` on `wasm-gc`/`js` use scalar ChaCha20 for all payload bytes. Native output uses lane `extract_lane` and byte assembly (no `v128_load`/`store` on native and no SSSE3 shuffles); `wasm` uses `i8x16.shuffle` 4x4 transpose in a `wasm`-only target file. **Poly1305 is scalar on all backends for both `simd` values** (5x26-bit `UInt64` limbs modulo `2^130-5` with intermediates bounded `< 2^64`, streamed AAD/ciphertext absorb with a 16-byte pending buffer rather than concatenating a MAC buffer, so no V128 speedup comes from Poly1305). `seal-*` times stateless `seal(nonce, view, aad=...)` returning fresh `ciphertext||tag` `Bytes`; `open-*` times stateless `open(nonce, ct_view, aad=...)` verifying tag then returning fresh plaintext `Bytes`. Throughput GiB/s uses original plaintext bytes (`size`, while `open` reads `size+16` input bytes); `param` is view byte offset (`0` or `1`); AAD length is `13` for `*-aad13-4k` and `0` otherwise; `seal-empty`, `open-empty`, `seal-64`, `open-64` are in ns. Results kept via `@bench` keep sink; `verify()` outside timing checks cross-label equality, Python oracle SHA-256 digests of `seal`, roundtrips, RFC 8439 Section 2.8.2 official vector, and tamper rejection on `open-*`.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: original plaintext byte length: for seal-* this is the input view byte length, and for open-* this is the recovered plaintext length while the input ciphertext-plus-tag view length is size + 16 bytes. `param` means: input view byte offset in backing Bytes (0 or 1) for every case; AAD byte length is fixed per workload name (0 for seal-*/open-* without aad in the name, 13 for seal-aad13-4k and open-aad13-4k).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **ChaCha20-Poly1305 seal-empty, 0-byte plaintext (ns)** (`0:0`): median SIMD speedup **0.994x** (range 0.798–1.049x); median best-ours vs fastest comparison **3.454x** (range 3.111–5.623x)
- **ChaCha20-Poly1305 seal-64, 64-byte plaintext (ns)** (`64:0`): median SIMD speedup **0.992x** (range 0.939–1.092x); median best-ours vs fastest comparison **3.365x** (range 1.844–6.553x)
- **ChaCha20-Poly1305 seal-4k-off1, 4 KiB at offset 1 (GiB/s)** (`4096:1`): median SIMD speedup **1.157x** (range 0.998–1.793x); median best-ours vs fastest comparison **4.83x** (range 2.048–20.168x)
- **ChaCha20-Poly1305 seal-1m, 1 MiB plaintext (GiB/s)** (`1048576:0`): median SIMD speedup **1.098x** (range 0.978–1.843x); median best-ours vs fastest comparison **4.813x** (range 2.398–21.535x)
- **ChaCha20-Poly1305 open-1k (GiB/s of plaintext bytes)** (`1024:0`): median SIMD speedup **1.077x** (range 0.959–1.641x); median best-ours vs fastest comparison **4.365x** (range 2.186–16.687x)
- **ChaCha20-Poly1305 open with 13-byte AAD at offset 1 (GiB/s)** (`4096:1`): median SIMD speedup **1.098x** (range 0.917–1.779x); median best-ours vs fastest comparison **4.558x** (range 2.188–20.169x)

## ChaCha20-Poly1305 seal-empty, 0-byte plaintext (ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 280.134 | **274.708** | 1062.32 | 1.02x | 3.867x |
| linux / wasm | **672.327** | 683.774 | 3375.335 | 0.983x | 5.02x |
| linux / wasm-gc | **298.783** | 303.205 | 1042.591 | 0.985x | 3.489x |
| linux / js | 1795.523 | **1736.809** | 5696.117 | 1.034x | 3.28x |
| macos / native | **226.839** | 233.687* | 902.137* | 0.971x* | 3.977x* |
| macos / wasm | **652.939*** | 656.283 | 2869.028* | 0.995x* | 4.394x* |
| macos / wasm-gc | 452.716* | **436.377*** | 1491.668* | 1.037x* | 3.418x* |
| macos / js | **1338.395*** | 1677.169* | 4222.123* | 0.798x* | 3.155x* |
| windows / native | 365.197 | **364.306** | 1182.774 | 1.002x | 3.247x |
| windows / wasm | **380.829** | 424.799 | 2141.39 | 0.896x | 5.623x |
| windows / wasm-gc | **196.104** | 197.29 | 610.175 | 0.994x | 3.111x |
| windows / js | 1043.12 | **994.655** | 3304.586 | 1.049x | 3.322x |

## ChaCha20-Poly1305 seal-64, 64-byte plaintext (ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **455.897** | 458.042 | 1783.171 | 0.995x | 3.911x |
| linux / wasm | **921.283** | 932.326 | 5807.93 | 0.988x | 6.304x |
| linux / wasm-gc | **568.188** | 581.129 | 1898.974 | 0.978x | 3.342x |
| linux / js | 3455.874 | **3453.742** | 11021.398 | 1.001x | 3.191x |
| macos / native | 697.374* | **638.784*** | 1177.877* | 1.092x* | 1.844x* |
| macos / wasm | **938.585** | 978.987 | 4852.268 | 0.959x | 5.17x |
| macos / wasm-gc | 782.084* | **749.979*** | 2518.539* | 1.043x* | 3.358x* |
| macos / js | **2061.914*** | 2196.433 | 7294.605 | 0.939x* | 3.538x* |
| windows / native | **479.259** | 505.475 | 1616.279 | 0.948x | 3.372x |
| windows / wasm | **538.083** | 564.876 | 3525.929 | 0.953x | 6.553x |
| windows / wasm-gc | 357.284 | **355.401** | 1119.32 | 1.005x | 3.149x |
| windows / js | 2072.499* | **1963.234** | 6053.52 | 1.056x* | 3.083x |

## ChaCha20-Poly1305 seal-4k-off1, 4 KiB at offset 1 (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.353 | **0.555** | 0.085 | 1.571x | 6.52x |
| linux / wasm | 0.285 | **0.511** | 0.025 | 1.793x | 20.168x |
| linux / wasm-gc | **0.244** | 0.244 | 0.075 | 0.998x | 3.247x |
| linux / js | 0.058 | **0.059** | 0.014 | 1.024x | 4.285x |
| macos / native | 0.276* | **0.321*** | 0.157* | 1.161x* | 2.048x* |
| macos / wasm | 0.238* | **0.347*** | 0.023* | 1.455x* | 15.349x* |
| macos / wasm-gc | 0.168* | **0.186*** | 0.061* | 1.11x* | 3.044x* |
| macos / js | 0.086* | **0.1*** | 0.017* | 1.161x* | 5.73x* |
| windows / native | 0.605 | **0.697** | 0.13 | 1.153x | 5.375x |
| windows / wasm | 0.499 | **0.741** | 0.041 | 1.484x | 17.912x |
| windows / wasm-gc | 0.387 | **0.387** | 0.133 | 1x | 2.911x |
| windows / js | 0.1* | **0.102** | 0.025 | 1.026x* | 4.132x |

## ChaCha20-Poly1305 seal-1m, 1 MiB plaintext (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.359 | **0.573** | 0.087 | 1.595x | 6.562x |
| linux / wasm | 0.303 | **0.559** | 0.026 | 1.843x | 21.535x |
| linux / wasm-gc | 0.221 | **0.222** | 0.066* | 1.008x | 3.367x* |
| linux / js | 0.06 | **0.061** | 0.013 | 1.005x | 4.719x |
| macos / native | 0.216* | **0.373*** | 0.156* | 1.727x* | 2.398x* |
| macos / wasm | 0.247* | **0.339*** | 0.02* | 1.372x* | 16.917x* |
| macos / wasm-gc | 0.195* | **0.213*** | 0.051* | 1.089x* | 4.173x* |
| macos / js | **0.116** | 0.116 | 0.019 | 0.998x | 5.975x |
| windows / native | 0.598 | **0.662** | 0.135 | 1.107x | 4.906x |
| windows / wasm | 0.557 | **0.82** | 0.043 | 1.472x | 18.885x |
| windows / wasm-gc | 0.37 | **0.371** | 0.126 | 1.003x | 2.95x |
| windows / js | **0.102** | 0.1 | 0.022* | 0.978x | 4.561x* |

## ChaCha20-Poly1305 open-1k (GiB/s of plaintext bytes) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.322 | **0.485** | 0.079 | 1.506x | 6.131x |
| linux / wasm | 0.24 | **0.394** | 0.024 | 1.641x | 16.687x |
| linux / wasm-gc | 0.224 | **0.229** | 0.076 | 1.023x | 3.018x |
| linux / js | 0.052 | **0.052** | 0.013 | 1.002x | 4.014x |
| macos / native | 0.269* | **0.376** | 0.172* | 1.4x* | 2.186x* |
| macos / wasm | 0.159* | **0.244*** | 0.018* | 1.534x* | 13.535x* |
| macos / wasm-gc | **0.172*** | 0.165* | 0.063* | 0.959x* | 2.718x* |
| macos / js | 0.09 | **0.096** | 0.014* | 1.064x | 6.694x* |
| windows / native | 0.503 | **0.547** | 0.116 | 1.089x | 4.715x |
| windows / wasm | 0.418* | **0.608** | 0.039 | 1.454x* | 15.395x |
| windows / wasm-gc | 0.342 | **0.358** | 0.134 | 1.047x | 2.671x |
| windows / js | 0.091 | **0.092** | 0.023* | 1.003x | 3.969x* |

## ChaCha20-Poly1305 open with 13-byte AAD at offset 1 (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.351 | **0.55** | 0.085 | 1.566x | 6.442x |
| linux / wasm | 0.286 | **0.508** | 0.025 | 1.779x | 20.169x |
| linux / wasm-gc | 0.236 | **0.243** | 0.081 | 1.027x | 2.998x |
| linux / js | **0.058** | 0.058 | 0.014 | 1x | 4.177x |
| macos / native | 0.361 | **0.481*** | 0.22 | 1.332x* | 2.188x* |
| macos / wasm | 0.201* | **0.307*** | 0.021* | 1.529x* | 14.634x* |
| macos / wasm-gc | **0.207*** | 0.19* | 0.06* | 0.917x* | 3.444x* |
| macos / js | 0.072* | **0.077*** | 0.013* | 1.07x* | 5.88x* |
| windows / native | 0.556 | **0.626** | 0.127 | 1.126x | 4.938x |
| windows / wasm | 0.515 | **0.748** | 0.042 | 1.453x | 17.878x |
| windows / wasm-gc | **0.381** | 0.378 | 0.145 | 0.99x | 2.635x |
| windows / js | 0.1 | **0.103** | 0.025 | 1.029x | 4.083x |

## Interpretation and bottleneck notes

**Headline: strongest all-around result of the batch against `mooncrypt` (`best-ours` > 1 on all 12 cases in all 12 environments), with honest SIMD ceilings set by scalar Poly1305 and `<256` tail policy.** **Where it wins:** for `>=1 KiB` payloads (`seal-1k/4k-off1/64k/1m/aad13-4k` and `open-*` counterparts), `best/ref` medians are `5.16` native (`4.91-5.63`), `17.99` `wasm` (`15.97-18.89`), `3.26` `wasm-gc`, and `4.37` `js` for `seal` (`4.94` / `17.88` / `2.98` / `4.18` for `open`). `SIMD/scalar` on `seal` `>=1 KiB` is `1.44` native (per-OS medians `[1.57, 1.44, 1.11]`) and `1.48` on `wasm` (`[1.79, 1.41, 1.47]`). **Why SIMD/scalar is ~1.4-1.6x rather than >3x:** only full 256-byte spans of ChaCha20 payload run in the 4-block `i32x4` lane-parallel kernel; block 0 one-time-key derivation and `<256` remainder blocks run scalar ChaCha20, and **Poly1305 MAC is scalar 5x26 `UInt64` limbs on every backend and both `simd` values**. Both labels pay the same scalar Poly1305 pass over AAD and ciphertext (plus streamed pending-buffer handling and tag fold on `open`), which bounds AEAD `SIMD/scalar` near the ChaCha20-only fraction. Even so, SIMD ChaCha20 groups do pay off (`SIMD/scalar` ~`1.34-1.60` on native/`wasm` bulk), unlike pure row-kernel hashes in this batch. Against `mooncrypt`, ours also uses precomputed one-time-key-independent key words in opaque `ChaChaPoly` (instances prebuilt outside timing) and streamed Poly1305 absorb without concatenating a MAC buffer, while `mooncrypt` is much slower per byte on `wasm` (e.g. `seal-64k` `mooncrypt` takes `~2350 us` on `wasm` vs ours `~109 us` `own-simd`). **Weak and flat cases:** (1) `seal-64`/`open-64` and `empty` cases (`<256` bytes or 0 bytes) run entirely scalar ChaCha20 under both `simd` flags, so `SIMD/scalar` is `~1.0` (`1.00` native, `0.96` `wasm` medians); they still beat `mooncrypt` by `best/ref` `3.38` native and `5.36` `wasm` thanks to fixed-cost framing/setup differences. (2) **macOS native gap vs `mooncrypt` is smaller on bulk** (`seal >=1k` per-OS `best/ref` median `~2.26` on macOS native vs `~6.52` Linux and `~5.16` Windows native): `mooncrypt`'s scalar ChaCha20/Poly1305 on Apple M1 is relatively stronger than its x86 scalar loop (M1 native `mooncrypt` `seal-64k` `~394 us` vs Linux `~700 us`), and on Windows native `seal-64k` our SIMD gain over our own scalar is smaller (`SIMD/scalar` per-OS Windows native `~1.11` vs Linux `~1.57`). (3) On `wasm-gc` and `js` ChaCha20 also falls back to scalar (`SIMD/scalar` ~`1.00`, and on `js` Poly1305 `UInt64` uses BigInt for both labels), but ours still wins `~3.0x` on `wasm-gc` and `~4.2x` on `js` because our scalar rounds and limb loop are tighter than `mooncrypt`'s.

## Runners

- linux · AMD EPYC 7763 64-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V45 96-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
