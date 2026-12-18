# pinyin benchmark: justjavac/pinyin vs walkzzz/pinyin vs wjhfather/pinyin-toolkit

## Environment

- OS: Windows (Git Bash), 13th Gen Intel(R) Core(TM) i7-13650HX, 23.7 GB RAM
- Node.js: v22.23.4 (JS target)
- MoonBit: `moon 0.1.20261215 (721347e 2026-12-15)`,
  `moonc v1.0.0-rc2+5c9cb3262-nightly (2026-12-14)`
- Packages:
  - `justjavac/pinyin` 0.1.0 (this repository, local workspace member)
  - `walkzzz/pinyin` 0.8.2
  - `wjhfather/pinyin-toolkit` 0.1.0

## Method

- Both targets are built with `--release`: `moon run --target js --release src`
  and `moon run --target native --release src`.
- Timing uses `@bench.monotonic_clock_start` / `monotonic_clock_end`
  (microseconds). Every case runs one warm-up call, then 3 timed trials; the
  fastest trial is reported. Output length is accumulated into a checksum so
  the compiler cannot eliminate the conversion.
- Text benchmarks convert **100-character chunks** (sentence/paragraph-level
  calls) and include per-call overhead. Corpora (`gen_corpus.py`):
  - `prose`: 50,000 UTF-16 code units of classical Chinese prose
    (岳阳楼记 / 桃花源记 / 陋室铭 / 爱莲说 repeated).
  - `phrase`: 191,171 code units, all 47,152 dictionary phrases joined by `，`
    (phrase-disambiguation stress test).
  - `single`: 62,096 UTF-16 code units covering all 44,440 code points in
    `pinyin-data` (rare and non-BMP characters included).
  - `mixed`: 30,000 code units of mixed Han, ASCII words, digits and
    punctuation.
- `char_pinyins` benchmark calls the "all readings of a character" API for all
  44,440 code points:
  - `justjavac/pinyin`: `char_pinyins(c)`
  - `walkzzz/pinyin`: `PinyinHelper::convert_to_pinyin_array(c)`
  - `wjhfather/pinyin-toolkit`: `lookup_readings(c.to_int())` then
    `ReadingSet::readings()`
- Library settings are the defaults for each package: tone marks, separator
  `" "`, built-in phrase disambiguation enabled where available.
  `wjhfather/pinyin-toolkit` ships **no phrase dictionary** and requires a
  caller-provided `Lexicon`; the benchmark uses an empty lexicon (the
  documented default), because building a 47k-entry lexicon through
  `LexiconBuilder::add` performs a linear duplicate check per insertion and is
  a separate setup cost.
- `SCALE` converts one contiguous string of 1,000 / 2,000 / 4,000 / 8,000
  characters (`prose_text[:len]`) per call, with iterations 8 / 4 / 2 / 1.

Raw results: `out_js.txt`, `out_native.txt`.

## Results

### JS target (`moon run --target js --release`)

| Case | chars | justjavac ns/char | walkzzz ns/char | toolkit ns/char | vs walkzzz | vs toolkit |
|---|---:|---:|---:|---:|---:|---:|
| prose (100-char chunks) | 50000 | 37.8 | 1304.9 | 465.7 | 34.51x | 12.31x |
| phrase corpus (100-char chunks) | 191171 | 30.8 | 1320.7 | 1602.4 | 42.91x | 52.07x |
| single chars (100-char chunks) | 62096 | 106.0 | 3382.7 | 1260.9 | 31.93x | 11.90x |
| mixed ASCII/Han (100-char chunks) | 30000 | 92.9 | 4607.7 | 1096.5 | 49.59x | 11.80x |
| char_pinyins all readings | 44440 | 188.5 | 377.6 | 620.5 | 2.00x | 3.29x |

Throughput (Mchars/s):

| Case | justjavac | walkzzz | toolkit |
|---|---:|---:|---:|
| prose | 26.44 | 0.77 | 2.15 |
| phrase corpus | 32.49 | 0.76 | 0.62 |
| single chars | 9.44 | 0.30 | 0.79 |
| mixed ASCII/Han | 10.76 | 0.22 | 0.91 |
| char_pinyins all readings | 5.31 | 2.65 | 1.61 |

Single-call scaling (ns/char):

| Length | justjavac | walkzzz | toolkit |
|---:|---:|---:|---:|
| 1000 | 147.5 | 27034.9 | 696.8 |
| 2000 | 54.3 | 30159.4 | 820.7 |
| 4000 | 55.6 | 56063.8 | 668.8 |
| 8000 | 53.3 | 255977.7 | 2630.7 |

### Native target (`moon run --target native --release`)

| Case | chars | justjavac ns/char | walkzzz ns/char | toolkit ns/char | vs walkzzz | vs toolkit |
|---|---:|---:|---:|---:|---:|---:|
| prose (100-char chunks) | 50000 | 15.6 | 1696.5 | 2743.9 | 108.74x | 175.87x |
| phrase corpus (100-char chunks) | 191171 | 26.6 | 5902.4 | 15339.3 | 221.85x | 576.56x |
| single chars (100-char chunks) | 62096 | 138.4 | 6386.3 | 14832.0 | 46.16x | 107.21x |
| mixed ASCII/Han (100-char chunks) | 30000 | 50.1 | 6068.0 | 12388.4 | 121.07x | 247.18x |
| char_pinyins all readings | 44440 | 679.9 | 2420.7 | 4463.3 | 3.56x | 6.56x |

Throughput (Mchars/s):

| Case | justjavac | walkzzz | toolkit |
|---|---:|---:|---:|
| prose | 64.10 | 0.59 | 0.36 |
| phrase corpus | 37.59 | 0.17 | 0.07 |
| single chars | 7.23 | 0.16 | 0.07 |
| mixed ASCII/Han | 19.95 | 0.16 | 0.08 |
| char_pinyins all readings | 1.47 | 0.41 | 0.22 |

Single-call scaling (ns/char):

| Length | justjavac | walkzzz | toolkit |
|---:|---:|---:|---:|
| 1000 | 71.4 | 14260.7 | 13350.8 |
| 2000 | 74.1 | 18898.5 | 12793.9 |
| 4000 | 75.5 | 30731.3 | 16288.2 |
| 8000 | 64.9 | 57199.0 | 17542.2 |

## Analysis

1. **Character lookup is O(1).** `justjavac/pinyin` uses a dense 16-bit table
   for U+3400..U+9FFF and bucketed binary search for other blocks, with all
   syllable strings pre-rendered in six tables (tone marks, plain, plain+v,
   tone numbers, tone numbers+v, first letter). Text conversion therefore does
   no per-syllable string formatting and stays linear in input length.
2. **Phrase matching is hash-based and length-ordered.** Phrases are grouped by
   their first two characters and looked up through a 16,384-slot open-addressed
   hash table (max 10 probes, 2,923 total probes across 7,451 groups). Inside a
   group, phrases are sorted by length descending, so the first prefix match is
   the longest match. This is visible on the phrase-dense corpus: 30.8 ns/char
   on JS and 26.6 ns/char on native, essentially the same as ordinary prose.
3. **`walkzzz/pinyin` is quadratic in single-call text length.** Its
   `convert_to_pinyin_string` rebuilds the remaining suffix with
   `String::from_array(char_array[i:])` for every input character, then probes
   phrase tables of lengths 1..5. In the scaling test, JS ns/char grows from
   27,035 (1k) to 255,978 (8k); native grows from 14,261 to 57,199. Chunking
   text into 100-character sentences hides most of this, which is why the
   chunked benchmark still reports ~1.3-1.7 µs/char.
4. **`wjhfather/pinyin-toolkit` renders tokens with `+` concatenation.** Each
   token is formatted by parsing and re-formatting its reading, and
   `append_rendered` does `current + separator + rendered`, so a single call is
   quadratic in output length. On JS (rope strings) this is relatively cheap;
   on native it dominates (15.3 µs/char on the phrase corpus). It also has no
   bundled phrase data by design.
5. **Single-character "all readings" API.** `char_pinyins` is the only case
   where the gap is small (2.0x on JS, 3.6x on native), because the benchmark
   is dominated by allocating an `Array[String]` per character in all three
   libraries; the lookup itself is a small fraction of the cost.
6. **Semantic differences** (not part of the timing, shown for context):
   `重庆银行行长说：音乐很好听。` produces
   - `justjavac/pinyin`: `chóng qìng yín háng háng zhǎng shuō：yīn yuè hěn hǎo tīng。`
   - `walkzzz/pinyin`: `chóng qìng yín háng xíng háng cháng zhǎng shuō shuì yuè ： yīn yuè hěn hǎo hào tīng 。`
   - `wjhfather/pinyin-toolkit` (empty lexicon): `zhòng qìng yín xíng xíng zhǎng shuō：yīn lè hěn hǎo tīng。`

   The three libraries also differ in non-Han handling: `justjavac/pinyin`
   preserves punctuation and whitespace verbatim and only inserts the separator
   between adjacent syllables or between a syllable and an ASCII alphanumeric
   run; `walkzzz/pinyin` writes a separator after every syllable before
   trimming the trailing one; `wjhfather/pinyin-toolkit` preserves unknown
   characters with `PreserveUnknown`.

## Reproduce

```bash
cd bench
python gen_corpus.py
moon run --target js --release src
moon run --target native --release src
```

The module uses `moon.work` to resolve `justjavac/pinyin` from the sibling
`..` directory; `walkzzz/pinyin` and
`wjhfather/pinyin-toolkit` are resolved from Mooncakes.
