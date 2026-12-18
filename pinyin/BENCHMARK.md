# Pinyin conversion performance

Attempt 1 of [CI run 50297038599](https://github.com/justjavac/moonbit-simd/actions/runs/50297038599) measured [bbc7734](https://github.com/justjavac/moonbit-simd/commit/bbc77341a19b2511ad8d97f1985ae9b5593f706e).

Three systems, four backends, and 27 cases per backend. [Full data](BENCHMARK-DATA.json) retains all 324 measurements.

Conversion workloads run over 100-character chunks and include per-call overhead. The readings workload calls each library's all-readings API for every pinyin-data code point. Scaling converts one contiguous prose prefix per call. Every cell is nanoseconds per input character (mean latency divided by characters); lower is better. **Bold** marks the fastest mean in a row, and `*` marks CV >= 5% in either timing.

## Chunked prose conversion (ns per character)

| OS / backend | justjavac | walkzzz | toolkit | vs walkzzz | vs toolkit |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **4.704** | 530.451 | 732.564 | 112.761x | 155.726x |
| linux / wasm | **6.651** | 1311.575 | 2517.517 | 197.213x | 378.542x |
| linux / wasm-gc | **12.88** | 446.373* | 449.315 | 34.656x* | 34.885x |
| linux / js | **26.735** | 1057.756 | 413.891 | 39.564x | 15.481x |
| macos / native | **5.788** | 845.541 | 1051.71* | 146.074x | 181.691x* |
| macos / wasm | **13.624*** | 2781.733* | 4640.665* | 204.185x* | 340.635x* |
| macos / wasm-gc | **20.907*** | 949.195* | 883.99* | 45.401x* | 42.282x* |
| macos / js | **53.541*** | 2433.832* | 827.105* | 45.458x* | 15.448x* |
| windows / native | **10.708** | 2090.421 | 3577.493 | 195.223x | 334.1x |
| windows / wasm | **11.631** | 2301.051 | 4198.194 | 197.84x | 360.952x |
| windows / wasm-gc | **21.056** | 781.6 | 853.233 | 37.12x | 40.522x |
| windows / js | **45.792*** | 1899.291 | 814.526 | 41.476x* | 17.788x* |

## Dictionary phrase corpus (ns per character)

| OS / backend | justjavac | walkzzz | toolkit | vs walkzzz | vs toolkit |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **8.021*** | 546.355 | 712.028 | 68.112x* | 88.766x* |
| linux / wasm | **10.143** | 1368.357 | 2455.87 | 134.9x | 242.113x |
| linux / wasm-gc | **22.305** | 501.294 | 466.723 | 22.474x | 20.925x |
| linux / js | **26.955*** | 1092.071 | 423.921 | 40.514x* | 15.727x* |
| macos / native | **11.957*** | 1109.042* | 1345.278* | 92.751x* | 112.508x* |
| macos / wasm | **17.041*** | 2622.449* | 3986.852* | 153.893x* | 233.961x* |
| macos / wasm-gc | **38.112*** | 1076.671* | 833.854* | 28.25x* | 21.879x* |
| macos / js | **43.71*** | 1610.12* | 725.531* | 36.837x* | 16.599x* |
| windows / native | **14.706** | 2084.874 | 3519.403 | 141.77x | 239.317x |
| windows / wasm | **15.391** | 2345.188 | 4086.653 | 152.376x | 265.526x |
| windows / wasm-gc | **31.515** | 804.993 | 816.903 | 25.544x | 25.921x |
| windows / js | **45.275** | 2315.143* | 767.717 | 51.135x* | 16.957x |

## All pinyin-data characters, chunked (ns per character)

| OS / backend | justjavac | walkzzz | toolkit | vs walkzzz | vs toolkit |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **4.734** | 406.771 | 604.967 | 85.931x | 127.801x |
| linux / wasm | **7.234** | 1018.66 | 2028.029 | 140.82x | 280.355x |
| linux / wasm-gc | **18.42** | 370.91 | 372.021 | 20.136x | 20.196x |
| linux / js | **19.697*** | 841.09 | 331.223 | 42.702x* | 16.816x* |
| macos / native | **7.308*** | 753.55* | 1222.347* | 103.108x* | 167.253x* |
| macos / wasm | **9.512** | 1431.232* | 3493.43* | 150.46x* | 367.251x* |
| macos / wasm-gc | **33.053*** | 617.465* | 632.084* | 18.681x* | 19.123x* |
| macos / js | **40.461*** | 1316.802* | 516.712* | 32.545x* | 12.771x* |
| windows / native | **8.294** | 1351.233 | 3012.919 | 162.926x | 363.285x |
| windows / wasm | **12.358** | 1704.379 | 3386.613 | 137.912x | 274.031x |
| windows / wasm-gc | **27.065** | 556.749 | 695.078 | 20.571x | 25.682x |
| windows / js | **32.725*** | 1386.453 | 666.223* | 42.367x* | 20.358x* |

## Mixed Han, ASCII, digits, and punctuation (ns per character)

| OS / backend | justjavac | walkzzz | toolkit | vs walkzzz | vs toolkit |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **3.968*** | 380.165 | 538.233 | 95.796x* | 135.627x* |
| linux / wasm | **6.307** | 1017.738 | 1801.125* | 161.355x | 285.555x* |
| linux / wasm-gc | **10.697** | 311.441 | 307.823 | 29.114x | 28.776x |
| linux / js | **17.504** | 929.692 | 264.458 | 53.112x | 15.108x |
| macos / native | **6.88*** | 849.15* | 1201.772* | 123.421x* | 174.673x* |
| macos / wasm | **9.475*** | 1933.809* | 2877.009* | 204.089x* | 303.632x* |
| macos / wasm-gc | **18.97*** | 677.432* | 465.5* | 35.71x* | 24.538x* |
| macos / js | **29.448*** | 1727.142* | 452.073* | 58.651x* | 15.352x* |
| windows / native | **8.353** | 1643.583 | 2849.488 | 196.774x | 341.148x |
| windows / wasm | **11.211** | 1764.727 | 3158.298 | 157.413x | 281.718x |
| windows / wasm-gc | **20.737** | 564.256 | 583.362 | 27.21x | 28.131x |
| windows / js | **36.71*** | 1737.676 | 519.636 | 47.336x* | 14.155x* |

## All readings of every character (ns per character)

| OS / backend | justjavac | walkzzz | toolkit | vs walkzzz | vs toolkit |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **45.127** | 108.108 | 242.903 | 2.396x | 5.383x |
| linux / wasm | **98.898** | 250.208 | 627.322 | 2.53x | 6.343x |
| linux / wasm-gc | **37.941** | 85.905 | 147.871 | 2.264x | 3.897x |
| linux / js | **56.248** | 82.992 | 169.638 | 1.475x | 3.016x |
| macos / native | **105.89*** | 240.421* | 579.938* | 2.27x* | 5.477x* |
| macos / wasm | **171.905** | 378.632 | 1198.232* | 2.203x | 6.97x* |
| macos / wasm-gc | **74.947*** | 161.982* | 265.087* | 2.161x* | 3.537x* |
| macos / js | **123.419*** | 162.807* | 244.227* | 1.319x* | 1.979x* |
| windows / native | **164.331** | 451.424 | 1124.892 | 2.747x | 6.845x |
| windows / wasm | **159.149** | 442.771 | 1093.364 | 2.782x | 6.87x |
| windows / wasm-gc | **61.445** | 139.934 | 233.968 | 2.277x | 3.808x |
| windows / js | **91.838** | 120.732 | 300.071 | 1.315x | 3.267x |

## Single call, 1,000 characters (ns per character)

| OS / backend | justjavac | walkzzz | toolkit | vs walkzzz | vs toolkit |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **4.07** | 1323.894 | 757.577* | 325.242x | 186.114x* |
| linux / wasm | **5.413** | 2885.349 | 2399.654 | 533.041x | 443.314x |
| linux / wasm-gc | **11.79** | 1552.553 | 671.004 | 131.682x | 56.912x |
| linux / js | **28.167** | 7227.507 | 427.47* | 256.591x | 15.176x* |
| macos / native | **8.562*** | 3490.591* | 1628.229* | 407.707x* | 190.18x* |
| macos / wasm | **11.979*** | 6047.362* | 4047.472* | 504.819x* | 337.873x* |
| macos / wasm-gc | **22.39*** | 4402.971* | 1249.365* | 196.65x* | 55.8x* |
| macos / js | **43.843*** | 10529.937* | 973.799* | 240.176x* | 22.211x* |
| windows / native | **8.647** | 4529.77 | 3846.67 | 523.883x | 444.881x |
| windows / wasm | **9.511** | 5255.639 | 4117.769 | 552.591x | 432.953x |
| windows / wasm-gc | **19.85** | 3075.009 | 1241.123 | 154.912x | 62.525x |
| windows / js | **44.563*** | 11807.575 | 885.567* | 264.964x* | 19.872x* |

## Single call, 8,000 characters (ns per character)

| OS / backend | justjavac | walkzzz | toolkit | vs walkzzz | vs toolkit |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **3.97** | 7395.064 | 1286.955 | 1862.968x | 324.21x |
| linux / wasm | **5.272** | 14683.159 | 2747.039 | 2784.891x | 521.019x |
| linux / wasm-gc | **11.376** | 11140.092 | 2934.506 | 979.269x | 257.957x |
| linux / js | **27.463** | 48061.449 | 432.906* | 1750.043x | 15.763x* |
| macos / native | **7.977*** | 16854.85* | 3808.324* | 2112.917x* | 477.41x* |
| macos / wasm | **11.219*** | 34383.55 | 6575.72* | 3064.679x* | 586.108x* |
| macos / wasm-gc | **21.736*** | 26984.271 | 4268.383* | 1241.445x* | 196.372x* |
| macos / js | **38.638** | 63296.407 | 781.33* | 1638.202x | 20.222x* |
| windows / native | **8.348** | 21862.189 | 5919.334 | 2618.888x | 709.082x |
| windows / wasm | **9.152** | 28170.363 | 4795.576 | 3078.046x | 523.991x |
| windows / wasm-gc | **20.46** | 21570.183 | 5334.075* | 1054.276x | 260.711x* |
| windows / js | **43.303** | 82510.302 | 816.862 | 1905.407x | 18.864x |

## Runners

- linux · AMD EPYC 9V45 96-Core Processor (x86_64)
- macos · Apple M1 (Virtual) (arm64)
- windows · AMD EPYC 7763 64-Core Processor                 (AMD64)

```text
moon 0.1.20261218 (5275a5f 2026-12-18)
moonc v1.0.0-rc2+eb1e4db0e-nightly (2026-12-18)
moonrun 0.1.20261218 (5275a5f 2026-12-18)
```
