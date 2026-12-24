# LZ4 block compression and decompression benchmarks (LZ4 v1.10.0 port)

Attempt 1 of [CI run 51629175723](https://github.com/justjavac/moonbit-simd/actions/runs/51629175723) measured [c2160bd](https://github.com/justjavac/moonbit-simd/commit/c2160bd95a413e1f2b3a8b77ed53c73049a985bb). Three systems, four backends, and 42 cases per backend (**504 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports the **LZ4 block format** (not the frame format: no magic number, content-size header, block checksums, or dictionary). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`, which runs vector kernels on `native` and `wasm` and falls back to scalar on `wasm-gc`/`js`), and `gaato` (`gaato/lz4@0.1.1` `compress_block`/`decompress_block` with `acceleration=1`, default no dictionary). All three labels receive identical borrowed `BytesView` slices (view offsets `0` or `1`); no timed `to_owned()` input conversion is needed. Compress cases return fresh `Bytes`; decompress cases pass `max_output=size, expected_size=size` to our decoder and `max_output=size` to `gaato`, with the compressed stream prepared once outside timing by our scalar compressor (cross-verified for byte/round-trip equality with `gaato` outside timing in `verify()`). Throughput in GiB/s is uncompressed payload bytes per second (uncompressed bytes read for `c-*`, uncompressed bytes produced for `d-*`). Snapshot provenance: the three OS records in this report all come from one complete single-library `workflow_dispatch` run on attempt 1 (`run_id` shown above) on source commit `c2160bd95a413e1f2b3a8b77ed53c73049a985bb`; the five batch-5 libraries were measured in separate per-library CI runs to stay within runner queue limits, and each module snapshot is internally one run, one attempt, one commit.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: uncompressed input view byte length (for both c-* compress and d-* decompress cases, so throughput GiB/s always uses uncompressed bytes read on c-* and uncompressed bytes produced on d-*). `param` means: input view byte offset in backing Bytes for c-* compress cases (0 or 1); compressed view byte offset in backing Bytes for d-* decompress cases (0, or 1 for d-zero-64k and d-offset-1).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **LZ4 block compress ascii-4k, 4096 uncompressed input bytes** (`4096:0`): median SIMD speedup **1.044x** (range 0.826–1.214x); median best-ours vs fastest comparison **1.304x** (range 0.868–1.526x)
- **LZ4 block compress text-64k, 65536 uncompressed input bytes** (`65536:0`): median SIMD speedup **0.952x** (range 0.673–1.196x); median best-ours vs fastest comparison **0.987x** (range 0.927–1.42x)
- **LZ4 block compress zero-64k, 65536 uncompressed input bytes** (`65536:0`): median SIMD speedup **1.078x** (range 0.929–1.719x); median best-ours vs fastest comparison **1.591x** (range 0.859–2.367x)
- **LZ4 block compress random-64k, 65536 uncompressed input bytes** (`65536:0`): median SIMD speedup **1.011x** (range 0.773–1.861x); median best-ours vs fastest comparison **1.118x** (range 0.36–2.86x)
- **LZ4 block compress repeat-1m, 1048576 uncompressed input bytes** (`1048576:0`): median SIMD speedup **1.085x** (range 0.986–1.744x); median best-ours vs fastest comparison **1.847x** (range 1.08–2.351x)
- **LZ4 block compress short-32, 32 uncompressed input bytes** (`32:0`): median SIMD speedup **1.005x** (range 0.601–1.17x); median best-ours vs fastest comparison **7.356x** (range 2.081–28.314x)
- **LZ4 block decompress ascii-4k, 4096 uncompressed output bytes** (`4096:0`): median SIMD speedup **1.048x** (range 0.843–2.708x); median best-ours vs fastest comparison **2.037x** (range 0.938–3.882x)
- **LZ4 block decompress text-64k, 65536 uncompressed output bytes** (`65536:0`): median SIMD speedup **0.989x** (range 0.854–1.256x); median best-ours vs fastest comparison **0.908x** (range 0.689–1.303x)
- **LZ4 block decompress random-64k, 65536 uncompressed output bytes** (`65536:0`): median SIMD speedup **1.094x** (range 0.944–4.524x); median best-ours vs fastest comparison **2.513x** (range 0.7–5.16x)
- **LZ4 block decompress repeat-1m, 1048576 uncompressed output bytes** (`1048576:0`): median SIMD speedup **1.019x** (range 0.849–2.156x); median best-ours vs fastest comparison **1.816x** (range 1.568–5.013x)
- **LZ4 block decompress offset-1, 32768 uncompressed output bytes** (`32768:1`): median SIMD speedup **1.001x** (range 0.859–1.37x); median best-ours vs fastest comparison **1.052x** (range 0.628–1.419x)
- **LZ4 block decompress short-32, 32 uncompressed output bytes** (`32:0`): median SIMD speedup **1.005x** (range 0.397–1.124x); median best-ours vs fastest comparison **12.667x** (range 9.583–29.341x)

## LZ4 block compress ascii-4k, 4096 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.722 | **1.929** | 1.617 | 1.12x | 1.193x |
| linux / wasm | 2.188 | **2.449** | 1.853 | 1.119x | 1.321x |
| linux / wasm-gc | 0.631 | 0.631 | **0.728** | 1.001x | 0.868x |
| linux / js | 0.157 | **0.16** | 0.122 | 1.02x | 1.315x |
| macos / native | **1.728*** | 1.711* | 1.703* | 0.99x* | 1.015x* |
| macos / wasm | 2.092* | **2.118*** | 1.598* | 1.012x* | 1.325x* |
| macos / wasm-gc | **0.453** | 0.374* | 0.449* | 0.826x* | 1.009x* |
| macos / js | 0.246 | **0.262** | 0.172* | 1.062x | 1.526x* |
| windows / native | 4.083 | **4.957** | 3.835 | 1.214x | 1.293x |
| windows / wasm | 4.156 | **4.989** | 3.698 | 1.201x | 1.349x |
| windows / wasm-gc | 1.175 | **1.206** | 1.155* | 1.027x | 1.044x* |
| windows / js | 0.319* | **0.339** | 0.248 | 1.062x* | 1.363x |

## LZ4 block compress text-64k, 65536 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.485 | 0.448 | **0.51** | 0.924x | 0.951x |
| linux / wasm | **0.467** | 0.403 | 0.465 | 0.863x | 1.004x |
| linux / wasm-gc | 0.256 | 0.251 | **0.266** | 0.98x | 0.963x |
| linux / js | 0.166 | **0.166** | 0.117 | 1.002x | 1.416x |
| macos / native | 0.354* | 0.239 | **0.379*** | 0.673x* | 0.935x* |
| macos / wasm | 0.344* | 0.237* | **0.37*** | 0.691x* | 0.927x* |
| macos / wasm-gc | 0.156* | 0.157* | **0.162*** | 1.007x* | 0.969x* |
| macos / js | 0.14* | **0.167** | 0.127 | 1.196x* | 1.314x |
| windows / native | 0.553 | 0.497 | **0.583** | 0.898x | 0.948x |
| windows / wasm | **0.728** | 0.626 | 0.723 | 0.859x | 1.007x |
| windows / wasm-gc | **0.417** | 0.415 | 0.408 | 0.993x | 1.024x |
| windows / js | 0.24* | **0.261** | 0.184 | 1.09x* | 1.42x |

## LZ4 block compress zero-64k, 65536 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 5.983 | **9.589** | 5.003 | 1.603x | 1.917x |
| linux / wasm | 6.382 | **9.321** | 5.751 | 1.46x | 1.621x |
| linux / wasm-gc | 0.845 | 0.845 | **0.984** | 1x | 0.859x |
| linux / js | 0.574 | **0.575** | 0.254 | 1.002x | 2.263x |
| macos / native | 6.17* | **8.424*** | 6.285* | 1.365x* | 1.34x* |
| macos / wasm | 5.168* | **5.961*** | 4.004* | 1.153x* | 1.489x* |
| macos / wasm-gc | **0.759*** | 0.734* | 0.715* | 0.967x* | 1.061x* |
| macos / js | **0.81** | 0.781* | 0.342 | 0.964x* | 2.367x |
| windows / native | 10.369 | **17.82** | 9.247* | 1.719x | 1.927x* |
| windows / wasm | 9.828 | **16.419** | 10.519 | 1.671x | 1.561x |
| windows / wasm-gc | 1.635 | 1.624 | **1.639** | 0.994x | 0.998x |
| windows / js | **0.886** | 0.823* | 0.434 | 0.929x* | 2.041x |

## LZ4 block compress random-64k, 65536 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 3.008 | **5.093** | 4.788 | 1.693x | 1.064x |
| linux / wasm | 2.118 | **3.351** | 2.924 | 1.582x | 1.146x |
| linux / wasm-gc | 0.705 | 0.704 | **1.694** | 1x | 0.416x |
| linux / js | **0.246** | 0.246 | 0.121 | 0.998x | 2.032x |
| macos / native | **6.673*** | 5.157* | 3.918* | 0.773x* | 1.703x* |
| macos / wasm | 1.603* | **2.361*** | 2.166* | 1.473x* | 1.09x* |
| macos / wasm-gc | 0.56* | 0.555* | **1.509*** | 0.99x* | 0.371x* |
| macos / js | **0.322*** | 0.251* | 0.112* | 0.78x* | 2.86x* |
| windows / native | 4.497 | **8.371** | 6.283* | 1.861x | 1.332x* |
| windows / wasm | 3.406 | **5.702** | 5.371 | 1.674x | 1.062x |
| windows / wasm-gc | 1.128 | 1.154 | **3.202** | 1.023x | 0.36x |
| windows / js | **0.444** | 0.429 | 0.231 | 0.966x | 1.921x |

## LZ4 block compress repeat-1m, 1048576 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 6.619 | **11.43** | 4.901 | 1.727x | 2.332x |
| linux / wasm | 6.29 | **9.426** | 5.145 | 1.499x | 1.832x |
| linux / wasm-gc | 0.596 | **0.597** | 0.503 | 1.002x | 1.187x |
| linux / js | **0.639** | 0.635 | 0.272 | 0.995x | 2.351x |
| macos / native | 8.286* | **10.489*** | 6.222* | 1.266x* | 1.686x* |
| macos / wasm | 5.437* | **6.234*** | 4.561* | 1.147x* | 1.367x* |
| macos / wasm-gc | 0.687* | **0.697*** | 0.645 | 1.014x* | 1.08x* |
| macos / js | **0.821*** | 0.814* | 0.353 | 0.992x* | 2.329x* |
| windows / native | 4.128 | **4.913** | 2.402 | 1.19x | 2.045x |
| windows / wasm | 10.254 | **17.88** | 9.604* | 1.744x | 1.862x* |
| windows / wasm-gc | **1.331*** | 1.313* | 1.176 | 0.986x* | 1.131x* |
| windows / js | 0.983 | **1.006** | 0.436 | 1.023x | 2.305x |

## LZ4 block compress short-32, 32 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.179 | **0.185** | 0.02 | 1.035x | 9.039x |
| linux / wasm | **0.099** | 0.09 | 0.042 | 0.91x | 2.375x |
| linux / wasm-gc | 0.122 | **0.123** | 0.014 | 1.003x | 8.962x |
| linux / js | 0.034 | **0.034** | 0.002 | 1.006x | 16.645x |
| macos / native | 0.201* | **0.235*** | 0.03* | 1.17x* | 7.79x* |
| macos / wasm | **0.07*** | 0.066* | 0.031* | 0.945x* | 2.3x* |
| macos / wasm-gc | 0.083* | **0.083*** | 0.019* | 1.004x* | 4.327x* |
| macos / js | **0.048*** | 0.029* | 0.002* | 0.601x* | 28.314x* |
| windows / native | 0.19 | **0.194*** | 0.058 | 1.024x* | 3.368x* |
| windows / wasm | **0.184** | 0.179 | 0.089 | 0.97x | 2.081x |
| windows / wasm-gc | 0.185 | **0.187** | 0.027 | 1.008x | 6.922x |
| windows / js | 0.076 | **0.077** | 0.005 | 1.006x | 14.53x |

## LZ4 block decompress ascii-4k, 4096 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 4.916 | **9.439** | 4.751 | 1.92x | 1.987x |
| linux / wasm | 3.411 | **7.398** | 2.448 | 2.169x | 3.022x |
| linux / wasm-gc | 1.065 | 1.067 | **1.138** | 1.002x | 0.938x |
| linux / js | **0.706** | 0.705 | 0.411 | 1x | 1.718x |
| macos / native | **12.558*** | 10.58* | 5.613* | 0.843x* | 2.237x* |
| macos / wasm | 2.556* | **6.523*** | 1.999* | 2.552x* | 3.264x* |
| macos / wasm-gc | **0.843*** | 0.839* | 0.699* | 0.996x* | 1.206x* |
| macos / js | **0.628*** | 0.618* | 0.301* | 0.985x* | 2.086x* |
| windows / native | 6.021* | **15.455*** | 4.22 | 2.567x* | 3.662x* |
| windows / wasm | 5.609 | **15.187** | 3.912 | 2.708x | 3.882x |
| windows / wasm-gc | **1.621** | 1.567 | 1.561 | 0.967x | 1.038x |
| windows / js | 1.024* | **1.121** | 0.614 | 1.095x* | 1.826x |

## LZ4 block decompress text-64k, 65536 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.437 | 0.444 | **0.639** | 1.014x | 0.694x |
| linux / wasm | 0.385 | 0.371 | **0.406** | 0.963x | 0.947x |
| linux / wasm-gc | **0.367** | 0.363 | 0.282 | 0.987x | 1.303x |
| linux / js | 0.11 | 0.109 | **0.151** | 0.99x | 0.728x |
| macos / native | 0.4* | 0.407* | **0.591*** | 1.018x* | 0.689x* |
| macos / wasm | **0.348*** | 0.297* | 0.338* | 0.854x* | 1.03x* |
| macos / wasm-gc | **0.333*** | 0.314* | 0.279* | 0.944x* | 1.194x* |
| macos / js | 0.079* | 0.1* | **0.129*** | 1.256x* | 0.771x* |
| windows / native | 0.819 | 0.834* | **0.959** | 1.017x* | 0.869x* |
| windows / wasm | 0.688* | **0.703** | 0.665 | 1.021x* | 1.056x |
| windows / wasm-gc | **0.758** | 0.749 | 0.619 | 0.988x | 1.223x |
| windows / js | 0.172 | 0.168 | **0.23*** | 0.979x | 0.748x* |

## LZ4 block decompress random-64k, 65536 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 5.425 | **20.447** | 5.76 | 3.769x | 3.55x |
| linux / wasm | 3.879 | **12.043** | 5.484 | 3.104x | 2.196x |
| linux / wasm-gc | 0.982 | **1.003** | 0.371 | 1.021x | 2.701x |
| linux / js | 0.663 | **0.674** | 0.3 | 1.016x | 2.243x |
| macos / native | **22.758*** | 21.476* | 4.411* | 0.944x* | 5.16x* |
| macos / wasm | 2.916* | **9.745*** | 3.381* | 3.342x* | 2.882x* |
| macos / wasm-gc | 0.914 | 0.913* | **1.306*** | 0.999x* | 0.7x* |
| macos / js | 0.749* | **0.846** | 0.347* | 1.13x* | 2.442x* |
| windows / native | 5.92* | **26.783** | 10.364 | 4.524x* | 2.584x |
| windows / wasm | 5.576 | **20.72** | 15.204 | 3.716x | 1.363x |
| windows / wasm-gc | 1.566 | **1.568** | 0.827 | 1.001x | 1.896x |
| windows / js | 1.041* | **1.101*** | 0.388* | 1.058x* | 2.84x* |

## LZ4 block decompress repeat-1m, 1048576 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **3.835** | 3.258 | 2.154 | 0.849x | 1.781x |
| linux / wasm | **3.358** | 3.136 | 2.105 | 0.934x | 1.595x |
| linux / wasm-gc | **0.689** | 0.685 | 0.38 | 0.994x | 1.811x |
| linux / js | **0.759** | 0.747 | 0.151 | 0.985x | 5.013x |
| macos / native | 3.962* | **5.685*** | 2.44* | 1.435x* | 2.329x* |
| macos / wasm | 3.146* | **6.783** | 2.285 | 2.156x* | 2.969x |
| macos / wasm-gc | 0.989* | **1.078** | 0.64* | 1.09x* | 1.684x* |
| macos / js | 0.735* | **0.757*** | 0.16* | 1.029x* | 4.731x* |
| windows / native | 3.099* | **3.229*** | 1.773* | 1.042x* | 1.821x* |
| windows / wasm | 6.108* | **7.382** | 4.707 | 1.209x* | 1.568x |
| windows / wasm-gc | 1.326 | **1.337** | 0.781* | 1.008x | 1.712x* |
| windows / js | **1.013** | 1.007 | 0.243 | 0.994x | 4.17x |

## LZ4 block decompress offset-1, 32768 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.515 | 0.502 | **0.652** | 0.974x | 0.79x |
| linux / wasm | **0.449** | 0.422 | 0.406 | 0.94x | 1.106x |
| linux / wasm-gc | 0.433 | **0.433** | 0.31 | 1x | 1.397x |
| linux / js | 0.108 | 0.108 | **0.15** | 1.002x | 0.722x |
| macos / native | 0.363* | 0.498* | **0.682*** | 1.37x* | 0.73x* |
| macos / wasm | **0.332*** | 0.285 | 0.322* | 0.859x* | 1.031x* |
| macos / wasm-gc | 0.407* | **0.464** | 0.345* | 1.138x* | 1.346x* |
| macos / js | 0.103* | 0.129 | **0.206** | 1.249x* | 0.628x |
| windows / native | **1.121** | 1.112 | 1.045 | 0.992x | 1.073x |
| windows / wasm | 0.844 | **0.891** | 0.628 | 1.056x | 1.419x |
| windows / wasm-gc | **0.789** | 0.783 | 0.668 | 0.992x | 1.181x |
| windows / js | 0.168 | 0.17 | **0.237** | 1.01x | 0.718x |

## LZ4 block decompress short-32, 32 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.806 | **0.907** | 0.075 | 1.124x | 12.095x |
| linux / wasm | **0.315** | 0.309 | 0.031 | 0.978x | 10.311x |
| linux / wasm-gc | **0.531** | 0.531 | 0.042 | 1x | 12.664x |
| linux / js | **0.246** | 0.232 | 0.008 | 0.942x | 29.341x |
| macos / native | **0.967*** | 0.384* | 0.067* | 0.397x* | 14.347x* |
| macos / wasm | **0.289*** | 0.235* | 0.023* | 0.815x* | 12.671x* |
| macos / wasm-gc | **0.587*** | 0.546* | 0.055 | 0.93x* | 10.638x* |
| macos / js | 0.352 | **0.356** | 0.018* | 1.01x | 19.478x* |
| windows / native | 0.486 | **0.498** | 0.052 | 1.024x | 9.583x |
| windows / wasm | 0.557 | **0.563** | 0.051* | 1.01x | 11.073x* |
| windows / wasm-gc | 0.832 | **0.845** | 0.058 | 1.015x | 14.496x |
| windows / js | 0.49 | **0.501** | 0.025 | 1.021x | 20.075x |

## Interpretation and bottleneck notes

All ratios below are medians across the three CI systems (`linux` x86-64 EPYC, `macos` ARM64 Apple M1, `windows` x86-64 AMD64/EPYC) computed from unrounded means within each OS/backend; `SIMD speedup` = `own-scalar` time / `own-simd` time and `best-ours vs gaato` = `gaato` time / best `own-*` time, so **values above 1 mean ours (or SIMD) is faster**. Shared GitHub runners show noticeable run-to-run variance on microsecond cases (~32-39% of `lz4` cases have CV >= 5%, marked `*` in tables), so treat ~0.9-1.1x differences as possible noise and weight large, cross-OS-consistent gaps.

**Strong SIMD and adapter cases.**
- **Long literal and RLE decompression (`d-*`)** is our strongest area. On `d-zero-64k` (`offset=1` view at `param=1`) SIMD speedup over `own-scalar` is **3.11x on native** (Linux 3.70x, Windows 3.11x, macOS ARM64 ~1.00x because native clang auto-vectorizes the simple scalar word copy loop) and **3.42x on `wasm`** (3.0-3.5x per OS), with `wasm-gc`/`js` at ~1.0x as expected for scalar fallback. Against `gaato`, best-ours is **44.7x faster on native** (per-OS 37.9-68.8x), **37.4x on `wasm`**, **2.45x on `wasm-gc`**, and **8.07x on `js`**. `d-random-64k` (one long literal run) shows SIMD speedup **3.77x native median** (Linux 3.77x, Windows 4.52x, macOS ARM64 0.94x for the same auto-vectorization reason) and **3.34x on `wasm`**, and best-ours vs `gaato` **3.55x / 2.20x / 1.90x / 2.44x** on `native`/`wasm`/`wasm-gc`/`js`. `d-repeat-1m` beats `gaato` by **1.82x / 1.60x / 1.71x / 4.73x**, `d-ascii-4k` by **2.24x / 3.26x** on native/`wasm` (SIMD speedup 1.92x/2.55x there), and `d-short-32` beats `gaato` by **11.1-20.1x** on all four backends. Causes: we decode into ONE exact-capacity `FixedArray[Byte]` and return it zero-copy (`unsafe_reinterpret_as_bytes`) when `out_len == limit`, using 16-byte `V128` copies, `i8x16` splat for `offset=1`, and bounded non-overlapping strides for `offset >= 16`; `gaato` decodes through its internal growable output/window structures and materializes a separate returned `Bytes`, so both allocation/copy overhead and inner copy width favor ours.
- **Tiny and repetitive compression.** `c-short-32` (32-byte input, mostly literal-only) beats `gaato` by **7.79x native, 2.30x `wasm`, 6.92x `wasm-gc`, 16.64x `js`**: `gaato` copies the input view into a fresh internal buffer before probing, while ours hashes the borrowed `BytesView` directly with a small pre-zeroed table. `c-zero-64k` shows SIMD speedup **1.60x native / 1.46x `wasm`** (16-byte `V128` match-extension compare bitmask) and best-ours vs `gaato` **1.92x / 1.56x / 1.00x / 2.26x**; `c-repeat-1m` beats `gaato` by **2.05x / 1.83x / 1.13x / 2.33x**.

**Weak cases where performance is not high (and why).**
- **Short-match text decompression trails `gaato` on native and `js`:** `d-text-64k` best-ours vs `gaato` is **0.69x on native** (ours takes ~1.45x as long) and **0.75x on `js`** (~1.33x as long), versus ~1.03x tie on `wasm` and 1.22x faster on `wasm-gc`; `d-offset-1` is **0.79x on native** (~1.27x slower) and **0.72x on `js`** (~1.39x slower), and SIMD speedup on these short-match streams is **0.94-1.02x** (no vector win). Root cause: we never write past a sequence's exact logical end, so every short literal/match run executes exact 4-byte word and byte tails plus explicit capacity checks, whereas `gaato`'s `decompress_block` writes into an internal slack-padded buffer and uses unconditional 16-byte `copy16` wild-copy stripes for short sequences. When average literal/match runs are only ~5-15 bytes, per-sequence branch/tail overhead dominates over vector width. On `js`, scalar word helpers (`unsafe_write_uint32_le` etc.) also run inside our extra dispatch/capacity structure rather than `gaato`'s single tight loop.
- **Text compression gains nothing from SIMD (`c-text-64k`, `c-offset-1`):** SIMD speedup is **0.90x / 0.88x on native** and **0.86x / 0.85x on `wasm`** (SIMD request is ~10-15% *slower* than `own-scalar`, ~24-31% slower on parts of `wasm`); best-ours vs `gaato` is near parity (~0.95-1.03x) on native/`wasm`/`wasm-gc` while faster on `js` (1.42x/1.61x). Two causes: (1) hash probing and skip-search (`LZ4_skipTrigger`) are inherently sequential scalar `FixedArray[Int32]` table updates shared identically by `simd=false` and `simd=true`, so they bound Amdahl's-law gains; (2) text matches are short (mostly 4-10 bytes), where `count_match_simd` pays 16-byte vector loads, `i8x16_eq`, `bitmask` and XOR/ctz setup per match while scalar `count_match_scalar` resolves a 4-8 byte match in one or two unaligned 32/64-bit XOR + `ctz` steps (or on JS avoids `V128` setup entirely, giving `js` `SIMD/sc` ~1.0-1.09x).
- **Incompressible `c-random-64k` compression is much slower than `gaato` on `wasm-gc` (0.37x best-ours, i.e. ours takes ~2.7x longer)** and trails on `native`/`wasm` for `own-scalar` (`sc/ref` = `gaato` time / our scalar time = **0.72x** on both native and `wasm`, so our scalar alone is ~1.4x slower than `gaato`, rescued to 1.33x/1.09x overall only by `own-simd`'s literal-copy speedup; macOS ARM64 native `SIMD/sc` is 0.77x because scalar word copy is auto-vectorized). On pure random input almost no matches are found, so compression is dominated by scalar hash-table probes and skip-search steps; ours probes `BytesView` (`unsafe_read_uint32_le` with view start-offset arithmetic per probe) without copying input, which wins when sequences are long enough for SIMD literal/match handling but adds per-probe view bookkeeping on `wasm-gc` where GC-array/view indexing is relatively expensive and `gaato`'s one-time input materialization into flat backing storage is amortized over 65,536 bytes of pure probing.
- **`wasm-gc` and `js` never vectorize (`SIMD/sc` ~1.0x by design):** SIMD kernels are `V128` and gated to `native`/`wasm`. Even there our decoder's single-allocation and bounded copy layout keeps decompress ahead of `gaato` on most corpora (`wasm-gc` `d-text-64k` 1.22x, `d-random-64k` 1.90x; `js` `d-zero-64k` 8.07x, `d-repeat-1m` 4.73x).

## Runners

- linux · AMD EPYC 7763 64-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V45 96-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
