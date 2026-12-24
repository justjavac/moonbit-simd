# Unsigned LEB128 varint benchmarks (varint-simd 0.4.1 port)

Attempt 1 of [CI run 51632018512](https://github.com/justjavac/moonbit-simd/actions/runs/51632018512) measured [c2160bd](https://github.com/justjavac/moonbit-simd/commit/c2160bd95a413e1f2b3a8b77ed53c73049a985bb). Three systems, four backends, and 72 cases per backend (**864 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports unsigned 64-bit LEB128 (`varint-simd` 0.4.1 minus its BMI2 `pdep`/`pext` CPU feature path, which this repository does not assume; our `pext56` bit packing is a pure SWAR shift/mask butterfly, not the BMI2 instruction). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `moonvar` (`moonbitstack/moonvar/leb128@0.4.0`). All cases measure nanoseconds per public call and keep results with `bench.keep`. Actual measured dispatch (`simd=true`): `encode_u64` runs the same direct exact-size byte loop for both `simd` settings on all backends (measured faster than `pdep` butterfly packing and `clz` formulas on native MSVC); `decode_u64` uses a 16-byte `V128` `i8x16_bitmask` + `pext56` fast path when `>=16` view bytes remain and 8-byte SWAR for `8..15` remaining bytes on `native`/`wasm`, scalar loop otherwise; `encode_u64s` uses a `V128` `i32x4` four-value pass-1 byte-length kernel for all-`u32` groups on `native`/`wasm` (scalar pass 1 for groups containing values `>= 2^32` and on `wasm-gc`/`js`) and a shared single-allocation pass 2; `decode_u64s` checks a 16-byte `i8x16_bitmask` per 16 values on `native`/`wasm` and widens `m == 0` (16 consecutive 1-octet values) blocks via `V128` extension chains while running an inline scalar 16-value span for mixed blocks. `enc-one` allocates fresh `Bytes` per call in all labels; `dec-one` decodes a 7-octet value at `at = param` inside a `size`-byte view; `enc-seq` `moonvar` uses a fresh core `Buffer()` plus `@mv.write` loop and `to_bytes()` inside timing; `dec-seq` `moonvar` allocates a fresh `Array[UInt64]` and loops `try! @mv.decode(view, at=offset)` inside timing. All timed inputs are canonical encodings verified equal across labels in `verify()` outside timing (strict `Overflow` on 10th octet `> 0x01` vs `moonvar`'s silent bit drop is covered in separate correctness tests). Snapshot provenance: the three OS records in this report all come from one complete single-library `workflow_dispatch` run on attempt 1 (`run_id` shown above) on source commit `c2160bd95a413e1f2b3a8b77ed53c73049a985bb`; the five batch-5 libraries were measured in separate per-library CI runs to stay within runner queue limits, and each module snapshot is internally one run, one attempt, one commit.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: canonical LEB128 byte length L of the value for enc-one (1, 2, 3, 5, 8, 10); backing BytesView byte length V for dec-one (10, 16, 32); number of u64 values N for enc-seq and dec-seq (128, 4096, 65536). `param` means: value variant seed (0 or 1, selecting 1/4 or 3/4 of the canonical length range) for enc-one; decode at byte offset (0 or 1) inside the view for dec-one; value distribution code (0 = tiny 0..255, 1 = mixed 1..10-byte u64, 2 = 32-bit range u32 values) for enc-seq and dec-seq.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **enc-one (size=1, param=0, ns/call)** (`1:0`): median SIMD speedup **0.95x** (range 0.517–1.067x); median best-ours vs fastest comparison **2.696x** (range 1.804–4.39x)
- **enc-one (size=5, param=0, ns/call)** (`5:0`): median SIMD speedup **0.988x** (range 0.962–1.095x); median best-ours vs fastest comparison **2.619x** (range 1.017–3.367x)
- **enc-one (size=10, param=0, ns/call)** (`10:0`): median SIMD speedup **0.999x** (range 0.742–1.15x); median best-ours vs fastest comparison **3.266x** (range 0.894–4.531x)
- **dec-one (size=16, param=0, ns/call)** (`16:0`): median SIMD speedup **1.002x** (range 0.684–1.345x); median best-ours vs fastest comparison **1.095x** (range 0.969–1.583x)
- **enc-seq (size=4096, param=0, ns/call)** (`4096:0`): median SIMD speedup **1.074x** (range 0.717–1.369x); median best-ours vs fastest comparison **1.371x** (range 0.684–3.763x)
- **enc-seq (size=4096, param=1, ns/call)** (`4096:1`): median SIMD speedup **0.999x** (range 0.747–1.248x); median best-ours vs fastest comparison **1.451x** (range 0.79–3.245x)
- **enc-seq (size=4096, param=2, ns/call)** (`4096:2`): median SIMD speedup **1.177x** (range 0.957–1.686x); median best-ours vs fastest comparison **1.652x** (range 0.774–4.104x)
- **dec-seq (size=4096, param=0, ns/call)** (`4096:0`): median SIMD speedup **1x** (range 0.676–2.035x); median best-ours vs fastest comparison **4.434x** (range 0.973–25.109x)
- **dec-seq (size=4096, param=1, ns/call)** (`4096:1`): median SIMD speedup **1.009x** (range 0.961–1.202x); median best-ours vs fastest comparison **2.462x** (range 0.986–9.653x)
- **dec-seq (size=4096, param=2, ns/call)** (`4096:2`): median SIMD speedup **1.006x** (range 0.951–1.214x); median best-ours vs fastest comparison **2.299x** (range 0.973–8.573x)
- **dec-seq (size=65536, param=1, ns/call)** (`65536:1`): median SIMD speedup **0.987x** (range 0.948–1.037x); median best-ours vs fastest comparison **2.013x** (range 0.834–8.108x)

## enc-one (size=1, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **17.333** | 18.725 | 57.569 | 0.926x | 3.321x |
| linux / wasm | 46.777 | **46.716** | 125.768 | 1.001x | 2.692x |
| linux / wasm-gc | **11.524** | 11.578 | 30.922 | 0.995x | 2.683x |
| linux / js | **49.302** | 57.652 | 216.426 | 0.855x | 4.39x |
| macos / native | 22.788* | **21.366*** | 82.106* | 1.067x* | 3.843x* |
| macos / wasm | **65.662*** | 80.202* | 238.3* | 0.819x* | 3.629x* |
| macos / wasm-gc | **12.426*** | 24.023* | 41.708* | 0.517x* | 3.357x* |
| macos / js | **60.091*** | 83.418* | 158.692* | 0.72x* | 2.641x* |
| windows / native | 66.338 | **66.125** | 177.877 | 1.003x | 2.69x |
| windows / wasm | 47.823 | **47.473** | 128.121 | 1.007x | 2.699x |
| windows / wasm-gc | **11.863** | 12.184 | 31.219 | 0.974x | 2.632x |
| windows / js | **52.666** | 60.156 | 95.023 | 0.875x | 1.804x |

## enc-one (size=5, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **20.639** | 20.913 | 58.038 | 0.987x | 2.812x |
| linux / wasm | **47.719** | 49.626 | 132.392 | 0.962x | 2.774x |
| linux / wasm-gc | **15.41** | 15.573 | 38.012 | 0.99x | 2.467x |
| linux / js | **223.11** | 225.474 | 354.584 | 0.99x | 1.589x |
| macos / native | 33.678* | **31.676*** | 106.667* | 1.063x* | 3.367x* |
| macos / wasm | 90.566* | **82.726*** | 258.927* | 1.095x* | 3.13x* |
| macos / wasm-gc | **21.849*** | 22.217* | 47.461* | 0.983x* | 2.172x* |
| macos / js | **299.671*** | 306.463* | 400.417* | 0.978x* | 1.336x* |
| windows / native | **68.143** | 68.883 | 188.829 | 0.989x | 2.771x |
| windows / wasm | 48.573 | **48.49** | 136.49 | 1.002x | 2.815x |
| windows / wasm-gc | **15.893** | 16.525 | 39.121 | 0.962x | 2.462x |
| windows / js | **242.141** | 246.489 | 246.33* | 0.982x | 1.017x* |

## enc-one (size=10, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **23.49** | 23.838 | 77.955 | 0.985x | 3.319x |
| linux / wasm | **53.012** | 53.101 | 219.677 | 0.998x | 4.144x |
| linux / wasm-gc | **20.545** | 20.585 | 64.123 | 0.998x | 3.121x |
| linux / js | 475.937 | **474.605** | 566.774 | 1.003x | 1.194x |
| macos / native | **39.898*** | 53.777* | 141.737* | 0.742x* | 3.552x* |
| macos / wasm | 94.899* | **92.406*** | 418.705* | 1.027x* | 4.531x* |
| macos / wasm-gc | 32.332* | **28.115*** | 88.802* | 1.15x* | 3.158x* |
| macos / js | 623.842* | **596.691*** | 681.637* | 1.046x* | 1.142x* |
| windows / native | 71.343 | **71.333** | 236.014 | 1x | 3.309x |
| windows / wasm | 52.406 | **52.013** | 193.76 | 1.008x | 3.725x |
| windows / wasm-gc | **20.703** | 21.46* | 66.75 | 0.965x* | 3.224x |
| windows / js | 523.189 | 526.857 | **467.778** | 0.993x | 0.894x |

## dec-one (size=16, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 20.504 | **17.57** | 19.851 | 1.167x | 1.13x |
| linux / wasm | **48.108** | 52.584 | 54.221 | 0.915x | 1.127x |
| linux / wasm-gc | 19.647 | 19.882 | **19.041** | 0.988x | 0.969x |
| linux / js | 104.146 | 104.424 | **101.813** | 0.997x | 0.978x |
| macos / native | 28.699* | **21.345*** | 32.41* | 1.345x* | 1.518x* |
| macos / wasm | **48.413*** | 70.743* | 76.648* | 0.684x* | 1.583x* |
| macos / wasm-gc | 34.005* | **29.5*** | 30.864* | 1.153x* | 1.046x* |
| macos / js | **124.823*** | 173.551* | 149.265* | 0.719x* | 1.196x* |
| windows / native | 77.463* | **68.927** | 72.987 | 1.124x* | 1.059x |
| windows / wasm | **45.535** | 51.511 | 53.2 | 0.884x | 1.168x |
| windows / wasm-gc | 19.822 | 19.691 | **19.33** | 1.007x | 0.982x |
| windows / js | 116.308* | **107.488** | 114.183 | 1.082x* | 1.062x |

## enc-seq (size=4096, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 7831.798 | 6197.789 | **6184.047** | 1.264x | 0.998x |
| linux / wasm | 9995.68 | **9171.116** | 16544.405 | 1.09x | 1.804x |
| linux / wasm-gc | 9653.55 | **9639.137** | 20617.747 | 1.001x | 2.139x |
| linux / js | 299643.869 | 302608.975 | **207595.747** | 0.99x | 0.693x |
| macos / native | 13995.691* | **10783.935*** | 14231.393* | 1.298x* | 1.32x* |
| macos / wasm | 41167.46* | **30075.937*** | 32749.091* | 1.369x* | 1.089x* |
| macos / wasm-gc | **21031.91*** | 29319.425* | 29896.674* | 0.717x* | 1.421x* |
| macos / js | 322829.045 | 305087.476 | **235095.569** | 1.058x | 0.771x |
| windows / native | 6915.482 | **5812.133** | 21870.439 | 1.19x | 3.763x |
| windows / wasm | 10111.917 | **9240.755** | 16777.752 | 1.094x | 1.816x |
| windows / wasm-gc | **10343.335*** | 10664.203 | 21811.92* | 0.97x* | 2.109x* |
| windows / js | 325041.189 | 326451.987 | **222306.904** | 0.996x | 0.684x |

## enc-seq (size=4096, param=1, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 17647.555 | **15724.068** | 20603.176 | 1.122x | 1.31x |
| linux / wasm | **17872.983** | 23802.332 | 43701.349 | 0.751x | 2.445x |
| linux / wasm-gc | **18426.709** | 18496.869 | 33862.495 | 0.996x | 1.838x |
| linux / js | 817364.216 | 820449.762 | **658270.676** | 0.996x | 0.805x |
| macos / native | 35567.768 | **28497.823*** | 32946.583* | 1.248x* | 1.156x* |
| macos / wasm | **46582.181*** | 47444.51* | 71704.041* | 0.982x* | 1.539x* |
| macos / wasm-gc | 38716.706* | **38669.942** | 52672.344* | 1.001x* | 1.362x* |
| macos / js | 1030677.797* | 906167.172* | **716018.473** | 1.137x* | 0.79x* |
| windows / native | **13945.496** | 14027.699 | 45246.726 | 0.994x | 3.245x |
| windows / wasm | **17931.781** | 24013.883 | 43878.981 | 0.747x | 2.447x |
| windows / wasm-gc | 21217.91* | **18573.185** | 40347.187* | 1.142x* | 2.172x* |
| windows / js | 1011616.832* | 924019.183 | **745001.745*** | 1.095x* | 0.806x* |

## enc-seq (size=4096, param=2, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 19234.803 | **11909.834** | 17071.758 | 1.615x | 1.433x |
| linux / wasm | 19565.793 | **16191.303** | 51414.943 | 1.208x | 3.175x |
| linux / wasm-gc | 19844.287 | **19755.598** | 36485.8 | 1.004x | 1.847x |
| linux / js | 916790.829 | 913497.093 | **732722.56** | 1.004x | 0.802x |
| macos / native | 33873.575* | **20086.498*** | 30923.787* | 1.686x* | 1.54x* |
| macos / wasm | 34222.642* | **27794.734*** | 78342.418* | 1.231x* | 2.819x* |
| macos / wasm-gc | 31647.637* | **28854.866** | 39126.291* | 1.097x* | 1.356x* |
| macos / js | 1080759.049* | 942811.553* | **832878.638*** | 1.146x* | 0.883x* |
| windows / native | 15474.075 | **11848.069** | 48628.797 | 1.306x | 4.104x |
| windows / wasm | 19621.869 | **16247.239** | 52210.845 | 1.208x | 3.214x |
| windows / wasm-gc | **21378.65*** | 22022.241* | 37734.296 | 0.971x* | 1.765x* |
| windows / js | 1052727.04 | 1099837.204* | **815035.571** | 0.957x* | 0.774x |

## dec-seq (size=4096, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **6358.106** | 6573.299 | 43340.251 | 0.967x | 6.817x |
| linux / wasm | **11586.397** | 12010.522 | 93036.144 | 0.965x | 8.03x |
| linux / wasm-gc | **10141.201** | 10150.984 | 24702.877 | 0.999x | 2.436x |
| linux / js | 92607.088* | **88954.612** | 89098.246 | 1.041x* | 1.002x |
| macos / native | 9149.584* | **9135.816*** | 81147.993* | 1.002x* | 8.882x* |
| macos / wasm | 29442.295* | **27346.465*** | 152874.502* | 1.077x* | 5.59x* |
| macos / wasm-gc | **12004.711*** | 17771.087* | 39336.134* | 0.676x* | 3.277x* |
| macos / js | 205748.411* | **101115.037** | 106742.682* | 2.035x* | 1.056x* |
| windows / native | **6069.701** | 8089.616 | 152407.032 | 0.75x | 25.109x |
| windows / wasm | **11718.216** | 12100.252 | 96910.31 | 0.968x | 8.27x |
| windows / wasm-gc | 10408.417 | **10226.537** | 25412.991 | 1.018x | 2.485x |
| windows / js | 103791.547* | 95549.952* | **92996.166*** | 1.086x* | 0.973x* |

## dec-seq (size=4096, param=1, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 16206.038 | **15137.312** | 46660.116 | 1.071x | 3.082x |
| linux / wasm | **22215.38** | 23038.474 | 107990.215 | 0.964x | 4.861x |
| linux / wasm-gc | 20955.25 | **20954.88** | 38485.236 | 1x | 1.837x |
| linux / js | 308862.224 | 308893.553 | **304559.006** | 1x | 0.986x |
| macos / native | 15925.377* | **15648.712*** | 85224.118* | 1.018x* | 5.446x* |
| macos / wasm | 36080.889* | **34064.698*** | 142122.503* | 1.059x* | 4.172x* |
| macos / wasm-gc | 26453.6 | **25877.064** | 47659.289* | 1.022x | 1.842x* |
| macos / js | 373321.13* | **310709.102** | 335402.053* | 1.202x* | 1.079x* |
| windows / native | **16527.081** | 16852.489 | 159533.472 | 0.981x | 9.653x |
| windows / wasm | **22329.414** | 23223.933 | 109878.427 | 0.961x | 4.921x |
| windows / wasm-gc | **21046.642** | 21251.029 | 37943.861 | 0.99x | 1.803x |
| windows / js | 325871.376* | **317797.06** | 325409.126* | 1.025x* | 1.024x* |

## dec-seq (size=4096, param=2, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 18178.985 | **16682.615** | 48119.869* | 1.09x | 2.884x* |
| linux / wasm | **24490.667** | 25732.069 | 108774.667 | 0.952x | 4.441x |
| linux / wasm-gc | **22959.648** | 22966.298 | 39364.147 | 1x | 1.714x |
| linux / js | 351097.007 | 350410.015 | **340978.898** | 1.002x | 0.973x |
| macos / native | 20208.023* | **19440.544*** | 74606.562* | 1.039x* | 3.838x* |
| macos / wasm | **36885.214*** | 37492.778* | 141275.778* | 0.984x* | 3.83x* |
| macos / wasm-gc | 31498.424* | **29374.91** | 43807.29 | 1.072x* | 1.491x |
| macos / js | 400284.67* | **329696.244** | 418967.192* | 1.214x* | 1.271x* |
| windows / native | 19309.272 | **19025.198** | 163097.265* | 1.015x | 8.573x* |
| windows / wasm | **24643.001** | 25914.348 | 111261.774 | 0.951x | 4.515x |
| windows / wasm-gc | 23684.174 | **23435.043** | 39591.284 | 1.011x | 1.689x |
| windows / js | **370464.145*** | 373107.362* | 384651.089* | 0.993x* | 1.038x* |

## dec-seq (size=65536, param=1, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 306571.07 | **303826.21** | 757938.219 | 1.009x | 2.495x |
| linux / wasm | **417439.188** | 427545.913 | 1741455.68 | 0.976x | 4.172x |
| linux / wasm-gc | **617586.952** | 620944.161 | 879528.03 | 0.995x | 1.424x |
| linux / js | 10507996.424* | 10649665.891* | **10069339.383*** | 0.987x* | 0.958x* |
| macos / native | **290905.857*** | 297213.597* | 1264700.844* | 0.979x* | 4.347x* |
| macos / wasm | 628292.548* | **611039.571*** | 2369977.773* | 1.028x* | 3.879x* |
| macos / wasm-gc | 530916.788 | **511777.629** | 779113.059 | 1.037x | 1.522x |
| macos / js | 10721801.179* | 11002581.437* | **8944016.762*** | 0.974x* | 0.834x* |
| windows / native | **324789.906** | 338479.78 | 2633505.167 | 0.96x | 8.108x |
| windows / wasm | **423296.841** | 429141.539 | 1750314.527 | 0.986x | 4.135x |
| windows / wasm-gc | 509998.475 | **505446.619** | 774499.606 | 1.009x | 1.532x |
| windows / js | 10401803.682* | 10967022.167* | **9220827.727*** | 0.948x* | 0.886x* |

## Interpretation and bottleneck notes

All `varint` cases use unit `ns` per public call. Ratios are 3-OS medians of unrounded mean-time ratios (`SIMD speedup` = `own-scalar` / `own-simd` time; `best-ours` vs `moonvar` = `moonvar` time / best `own-*` time, **above 1 = ours faster**). CV >= 5% is common on shared CI runners (especially `js`, where ~44% of cases have CV >= 5%), so single-varint sub-100 ns differences within ~1.1x should be treated as noise.

**Strong cases (bulk decode and single encode).**
- **Bulk decode `dec-seq` is 4-10x faster than `moonvar` on `native` and `wasm`, and 1.5-2.6x on `wasm-gc`.** `best-ours vs moonvar` medians on `native` are **10.19x (`128:0`) and 8.88x (`4096:0`)** on tiny values, **5.45-5.67x** on mixed `param=1` (`dec-seq:65536:1` **4.35x**), and **3.84x** on `u32` range `param=2`; on `wasm` **6.65x / 8.03x** (`128:0`/`4096:0`), **4.13-4.86x** mixed, **4.44x** `u32`; on `wasm-gc` **1.52-2.56x**. Concrete CI medians (3-OS median of mean ns per call): `dec-seq:4096:0` `own-scalar` **6,358 ns** on native and **11,718 ns** on `wasm` vs `moonvar` **81,148 ns** and **96,910 ns**; `dec-seq:65536:1` `own-simd` **303,826 ns** native and **429,142 ns** `wasm` vs `moonvar` **1,264,701 ns** and **1,750,315 ns**. Cause: `moonvar` has no bulk array API, so its adapter loops `@mv.decode` per element, where a raising function returning `(UInt64, Int32)` incurs a function call plus error-union/tuple boxing per element on linear-memory backends; our `decode_u64s` decodes all `count` values in ONE inline loop with zero per-element calls or heap tuples (and both `own-scalar` and `own-simd` share nearly all of this win  -  see SIMD caveat below).
- **Single encode `enc-one` beats `moonvar` by ~2.6-3.3x on native, ~2.6-4.1x on `wasm`, ~2.3-3.2x on `wasm-gc`, and 1.1-2.6x on `js`.** Native medians `2.74-3.32x` (`enc-one:2:0` CI means: ours **19 ns scalar / 22 ns SIMD** vs `moonvar` **66 ns**), `wasm` `2.57-4.14x` (47 vs 131 ns at `2:0`), `wasm-gc` `2.33-3.16x`. Cause: `encode_u64` computes exact length and writes directly into ONE exact-length `FixedArray[Byte]` returned zero-copy via `unsafe_reinterpret_as_bytes()`, whereas `moonvar` `encode` allocates and copies via its encoding path. **Note `encode_u64` intentionally uses the same direct byte loop for `simd=true` and `simd=false`** on every backend (`SIMD/sc` ~1.0)  -  measured release benchmarks showed `UInt64::clz` lowering to a software runtime call on MSVC and `pdep56` butterfly packing losing to a simple byte loop on 1-10 byte outputs, so `encode_u64` does not claim a SIMD speedup.

**Weak or SIMD-limited cases and reasons.**
- **Bulk encode `enc-seq` is SLOWER than `moonvar` on `js` (`best-ours` **0.69-0.87x**, ours ~1.15-1.45x slower; `own-scalar` even slower at `0.69-0.83x` of `moonvar`).** Cause: `encode_u64s` uses **two passes** over `values` (pass 1 exact byte-length sum, pass 2 byte stores), and pass 1 uses `leb128_size_loop` which loops `value >> 7` in `UInt64`; on `js` `UInt64` is `BigInt`, so our sizing pass performs ~1-10 BigInt shift operations per value on top of pass 2's BigInt shifts. `moonvar` `write` does ONE pass appending into a geometrically growing core `Buffer`, and `Buffer.to_bytes()` copies the accumulated bytes in native TypedArray copy code  -  far cheaper on JS than an extra BigInt shift pass per value, outweighing our single-allocation advantage.
- **Bulk decode `dec-seq` and single decode `dec-one` show almost NO SIMD speedup over our own scalar (`SIMD/sc` medians ~0.96-1.04 for `dec-seq` and ~0.88-1.17 for `dec-one`).** `dec-seq` vector path only widens blocks where the 16-byte continuation mask `m == 0` (16 consecutive values `< 0x80`, i.e. 1-octet values). Even our `param=0` 'tiny' distribution draws values from **`0..=255`** (`rand & 0xFF`), and values `128..255` encode as **two-octet** LEB128 with first byte `0x80..0xFF` (MSB set)  -  so on `param=0` roughly half the octets have MSB set and a run of 16 consecutive MSB-clear octets occurs with probability ~(0.5)^16 (~1 in 65,536 blocks)! Mixed `param=1` and `u32` `param=2` streams also virtually never hit `m == 0`. Consequently `decode_u64s_vector_linear` almost always falls into its `m != 0` branch which runs the **same inline 16-value scalar span** plus one extra 16-byte `V128` load, `i8x16_bitmask` and branch per 16 values (e.g. native `dec-seq:4096:0` 3-OS median means are `6,358 ns` scalar vs `8,090 ns` SIMD for one workload where vector checks added overhead, and ~parity elsewhere). Our `dec-seq` 4-10x win on native/`wasm` over `moonvar` is therefore an **API/bulk-loop structural win (no per-element raising call or tuple allocation), not a SIMD vectorization win**. Similarly `dec-one` (`moonvar` vs best-ours medians `1.04-1.14x` native, `0.98-1.38x` other backends, `~1.0x` on `js`) is dominated by the per-call `raise` result-tuple boxing (`moonbit_result`) and call overhead rather than LEB128 math; its `V128`/`pext56` fast path gives only modest ~1.04-1.17x gains on native `dec-one:16` (where ~2-5 ns per 21-29 ns call is visible).
- **Vector pass-1 sizing in `encode_u64s` is distribution-alignment sensitive.** On `native`, `SIMD/sc` is **1.62x on `4096:2` (`u32` range)** and **1.26x on `4096:0`** (pure `<256` values where all groups enter the `V128` `i32x4` 4-value sizing path), but only **1.08-1.12x on mixed `param=1`** and **~1.08x on `65536:1`**. On `wasm` mixed `param=1`, SIMD pass-1 sizing is **slower than scalar (`SIMD/sc` 0.75-0.82 on `enc-seq:128:1`/`4096:1`, 0.82 on `65536:1`)** even though `enc-seq` overall still beats `moonvar` on `wasm` (1.73-2.45x). Cause is deterministic alignment between the benchmark generator and the SIMD group width: `param=1` places full-`UInt64` values (`>= 2^32` with probability 1 - 2^-32) at fixed indices `i % 4 == 3`, while the vector kernel groups values in strides of 4 starting at `i = 0, 4, 8, ...`. Therefore **every single 4-value group contains a `>= 2^32` value at lane 3** and fails the group precheck `(v0|v1|v2|v3) <= 0xFFFFFFFF`  -  **0% of groups on `param=1` ever enter the vector sizing body** (vector path is only exercised on `param=0` and `param=2`!), while still paying per-group 4 `UInt64` loads, `UInt64` OR + compare and branch overhead before running 4 scalar `leb128_size_loop` calls. On native branch prediction hides most of that overhead (~1.08-1.12x residual gain from loop/code layout); on `wasm` the wasted group precheck and flushed-accumulator bookkeeping cost ~18-25% extra pass-1 time. Shuffling the same multiset of values so `>= 2^32` values are not deterministically aligned to every 4th lane would allow a large fraction of groups into the vector kernel.

## Runners

- linux · AMD EPYC 9V74 80-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V74 80-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
