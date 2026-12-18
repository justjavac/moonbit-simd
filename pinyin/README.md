# justjavac/pinyin

A zero-dependency MoonBit library that converts Chinese text to Hanyu Pinyin
with tone marks, tone numbers or plain letters, extracts pinyin initials, and
disambiguates polyphones using a phrase dictionary. It runs unchanged on
`native`, `wasm`, `wasm-gc` and `js`.

- **Complete character coverage:** all **44,440 code points** and **55,994
  readings** of [`mozillazg/pinyin-data`](https://github.com/mozillazg/pinyin-data)
  v0.16.2, including Extension A/B and other supplementary CJK blocks, plus
  `〇`.
- **Phrase disambiguation:** **47,152 phrases** from
  [`mozillazg/phrase-pinyin-data`](https://github.com/mozillazg/phrase-pinyin-data)
  v0.20.1 are compressed to **9,173** override/blocking entries and matched
  with a bigram hash table plus length-ordered scan (longest match).
- **Fast:** O(1) character lookup (dense 16-bit table for U+3400..U+9FFF,
  bucketed binary search elsewhere), pre-rendered syllable strings, and a SIMD
  path on native and linear-memory Wasm. Repository CI measures **4-15 ns/char
  on native**, **6-17 ns/char on wasm**, **11-38 ns/char on wasm-gc** and
  **18-54 ns/char on JS** for 100-character prose, phrase, single-character and
  mixed chunks, **19-204x** faster than `walkzzz/pinyin` and **13-379x** faster
  than `wjhfather/pinyin-toolkit`; see [BENCHMARK.md](BENCHMARK.md).
- **Compact:** three base64 blobs total **303,283 bytes** (404,380 base64
  characters), decoded lazily once on first use. Measured raw JS bundle
  increment **437,554 bytes** (268,674 bytes gzip), with every blob chunk
  emitted exactly once; see [SIZE.md](SIZE.md).

## Installation

```bash
moon add justjavac/pinyin
```

## Quick Start

```moonbit
fn main {
  println(@pinyin.pinyin("你好，世界！"))
  // nǐ hǎo，shì jiè！
  println(@pinyin.pinyin("重庆银行行长说：音乐很好听。"))
  // chóng qìng yín háng háng zhǎng shuō：yīn yuè hěn hǎo tīng。
  println(@pinyin.pinyin_plain("中国"))
  // zhong guo
  println(@pinyin.pinyin_number("拼音"))
  // pin1 yin1
  println(@pinyin.pinyin_initials("汉字"))
  // h z
  println(@pinyin.char_pinyin('重'))
  // Some("zhòng")
  println(@pinyin.char_pinyins('重'))
  // ["zhòng", "chóng", "tóng"]
}
```

A runnable version is in `examples/basic`:

```bash
moon run --target js --release examples/basic
```

## API

### Text conversion

| Function | Description |
| --- | --- |
| `pinyin(text : String) -> String` | Tone-marked pinyin separated by spaces. |
| `pinyin_plain(text : String) -> String` | Pinyin without tone marks (`zhong guo`). |
| `pinyin_number(text : String) -> String` | Tone numbers appended to each syllable (`pin1 yin1`); neutral tone is `0`. |
| `pinyin_initials(text : String) -> String` | First letter of each syllable separated by spaces (`h z`). |
| `pinyin_with(text : String, options : Options) -> String` | Conversion with explicit options. |
| `pinyin_array(text : String) -> Array[String]` | One element per character; Han characters become syllables, others are kept as-is. |
| `pinyin_array_with(text : String, options : Options) -> Array[String]` | Same as `pinyin_array` with options. |

### Options

`Options::new` takes labeled optional arguments:

```moonbit
pub fn Options::new(
  tone~ : ToneStyle = ToneMark,
  pattern~ : Pattern = Full,
  separator~ : String = " ",
  v~ : Bool = false,
  phrase~ : Bool = true,
) -> Options
```

| Option | Type | Default | Meaning |
| --- | --- | --- | --- |
| `tone` | `ToneStyle` (`ToneMark`, `ToneNumber`, `NoTone`) | `ToneMark` | Tone rendering style. |
| `pattern` | `Pattern` (`Full`, `FirstLetter`) | `Full` | Full syllable or first letter. `FirstLetter` takes precedence over `tone`. |
| `separator` | `String` | `" "` | Inserted between adjacent syllables and between a syllable and an adjacent ASCII alphanumeric run. |
| `v` | `Bool` | `false` | Write `ü` as `v` in `NoTone` and `ToneNumber` output. Does not affect `ToneMark` or `FirstLetter`. |
| `phrase` | `Bool` | `true` | Enable phrase-based polyphone disambiguation. |

```moonbit
@pinyin.pinyin_with("汉字", @pinyin.Options::new(pattern=FirstLetter, separator=""))
// "hz"
@pinyin.pinyin_with("女绿略", @pinyin.Options::new(tone=NoTone, v=true))
// "nv lv lve"
@pinyin.pinyin_with("重庆", @pinyin.Options::new(phrase=false))
// "zhòng qìng"
```

### Single-character API

| Function | Description |
| --- | --- |
| `is_han(c : Char) -> Bool` | Whether `c` is in a covered CJK block (including `〇`; private-use code points are excluded). |
| `char_pinyin(c : Char) -> String?` | Default (first) reading with tone marks, or `None`. |
| `char_pinyin_with(c : Char, tone~ : ToneStyle = ToneMark, v~ : Bool = false) -> String?` | Default reading in the requested style. |
| `char_pinyins(c : Char) -> Array[String]` | All readings with tone marks, most common first; `[]` when absent. |
| `char_first_letter(c : Char) -> Char?` | Lowercase initial of the default reading. |
| `is_polyphonic(c : Char) -> Bool` | Whether `c` has more than one reading. |

## Semantics

### Non-Han characters

Han characters become syllables; every other character is copied unchanged.
The separator is inserted only:

1. between two adjacent syllables, and
2. between a syllable and an adjacent ASCII alphanumeric run (both directions).

Punctuation, whitespace and other non-ASCII characters are copied verbatim and
reset the adjacency, so no extra separator is added around them. ASCII
alphanumeric runs (`Hello`, `2024`) are copied verbatim as a unit.

| Input | Output (`pinyin`) |
| --- | --- |
| `你好，世界！` | `nǐ hǎo，shì jiè！` |
| `Hello 世界` | `Hello shì jiè` |
| `第1章` | `dì 1 zhāng` |
| `世界2024年` | `shì jiè 2024 nián` |
| `中,文` | `zhōng,wén` |
| `中文😀测试` | `zhōng wén😀cè shì` |

`pinyin_array` returns one element per Unicode code point: each Han character
becomes one syllable (phrases are expanded per character), other characters
are preserved as single elements.

### Tones and `ü`

- `ToneMark` uses standard tone placement (a; o/e; last i/u/ü; last n/m/ê).
  `ń`, `ň`, `ǹ`, `ḿ`, `ế`, `ề` are precomposed; `m̄`, `ê̄`, `ê̌`, `m̀` use a
  combining mark.
- `ToneNumber` appends `1`–`4`, and `0` for the neutral tone (`de0`,
  `shen2 me0`, `pian2 yi0`).
- `v=true` only rewrites `ü` to `v` in `NoTone` and `ToneNumber` output
  (`nǚ` → `nv3`); tone-mark output always keeps `ü`.

### Polyphones and phrases

The default reading of a character is its first reading in `pinyin-data`.
When `phrase=true` (the default), the converter scans for the **longest**
matching phrase from the phrase table and applies its per-position overrides.
Phrases whose readings match per-character defaults are omitted unless they are
needed as *blocking* phrases (376 such entries) to preserve longest-match
behavior with the full 47,152-entry dictionary; the remaining 8,797 stored
entries carry 9,471 override positions.

```moonbit
@pinyin.pinyin("重庆")        // chóng qìng
@pinyin.pinyin("银行行长")     // yín háng háng zhǎng
@pinyin.pinyin("朝夕")        // zhāo xī
@pinyin.pinyin("长处")        // cháng chù
@pinyin.pinyin("便宜")        // pián yi
@pinyin.pinyin("便宜") // with phrase=false: biàn yí
```

Known limits:

- No tone sandhi (`一`, `不`, third-tone sandhi) is applied.
- Polyphone disambiguation is limited to the phrase dictionary; characters
  outside any stored phrase use the default reading.
- No custom dictionary API and no word segmentation beyond longest phrase
  match.
- The character table reflects `pinyin-data` as published, including its
  readings for CJK compatibility/extension blocks and 70 private-use code
  points (U+E815..U+E864). Those private-use code points are converted like
  other characters with readings, but `is_han` returns `false` for them.

### Coverage

| Metric | Count |
| --- | ---: |
| Code points | 44,440 |
| Readings | 55,994 |
| Polyphonic characters | 8,634 (+11,554 extra readings) |
| Dense BMP slots (U+3400..U+9FFF) | 27,648 |
| Sparse entries outside the dense block | 17,728 (756 buckets) |
| Plain syllables | 426 |
| Syllable readings (tone variants) | 1,504 |
| Stored phrase entries | 9,173 (8,797 with overrides + 376 blocking) |
| Source phrase entries | 47,152 |

## Performance

Measured by repository CI on Linux, macOS and Windows runners across four
backends against `walkzzz/pinyin` 0.8.2 and `wjhfather/pinyin-toolkit` 0.1.0
(100-character chunks, default settings, tone marks, separator `" "`). Values
are nanoseconds per character; ranges span the three CI runners:

| Backend | prose | phrase corpus | single chars | mixed ASCII/Han | all readings |
| --- | ---: | ---: | ---: | ---: | ---: |
| native (SIMD) | 4.7-10.7 | 8.0-14.7 | 4.7-8.3 | 4.0-8.4 | 45-164 |
| wasm (SIMD) | 6.7-13.6 | 10.1-17.0 | 7.2-12.4 | 6.3-11.2 | 99-172 |
| wasm-gc (scalar) | 12.9-21.1 | 22.3-38.1 | 18.4-33.1 | 10.7-20.7 | 38-75 |
| js (scalar) | 26.7-53.5 | 27.0-45.3 | 19.7-40.5 | 17.5-36.7 | 56-123 |

On the conversion workloads, `justjavac/pinyin` is **19-204x** faster than
`walkzzz/pinyin` and **13-379x** faster than `wjhfather/pinyin-toolkit`; on
`char_pinyins` all-readings lookups the gap is smaller (**1.3-2.8x** and
**2.0-7.0x**), because all three libraries allocate an array per character.
`wjhfather/pinyin-toolkit` ships no phrase dictionary by design (empty lexicon
used); `walkzzz/pinyin` is quadratic in single-call text length because it
rebuilds the remaining suffix for every character, which the scaling test makes
visible (8,000-character call: 4-43 ns/char for `justjavac/pinyin` versus up to
82,500 ns/char for `walkzzz/pinyin`). Full per-OS/backend tables, scaling,
sample outputs and the complete JSON snapshot are in
[BENCHMARK.md](BENCHMARK.md) and [BENCHMARK-DATA.json](BENCHMARK-DATA.json).

## Size

| Metric | Value |
| --- | ---: |
| Syllable blob | 4,805 B (base64 6,408 chars) |
| Character blob | 151,884 B (base64 202,512 chars) |
| Phrase blob | 146,594 B (base64 195,460 chars) |
| Total binary blob | 303,283 B |
| Total base64 | 404,380 chars |
| JS increment (raw) | 437,554 B (1.0820× base64) |
| JS increment (gzip) | 268,674 B |
| Copies of each blob chunk in JS | 1 (11/11 chunks) |

See [SIZE.md](SIZE.md) for the binary layout breakdown and measurement method.

## Development

```bash
python tools/generate.py        # regenerate table.mbt and table_full_test.mbt
python tools/generate.py --check
python tools/verify.py          # independent decoder + full dictionary check
python tools/measure_js_size.py # JS bundle size and single-copy check
moon check --target js --deny-warn
moon test --target js
moon test --target wasm
moon test --target native
```

The generated test suite checks every character and reading against checksums
of the source data and every stored phrase against the dictionary; hand-written
black-box and white-box tests cover the public API, internal helpers, tone
placement, phrase matching and edge cases (99.6% line coverage on native).
`tools/verify.py` independently decodes the binary tables and verifies that the
stored table reproduces all 47,152 source phrases.

## License

MIT. Character data from
[mozillazg/pinyin-data](https://github.com/mozillazg/pinyin-data) (MIT,
copyright 2016 mozillazg) and phrase data from
[mozillazg/phrase-pinyin-data](https://github.com/mozillazg/phrase-pinyin-data)
(MIT, copyright 2017 mozillazg). License texts are in `tools/`.
