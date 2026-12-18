# justjavac/pinyin_initials

A zero-dependency MoonBit library that maps Chinese characters to their pinyin
initials (`a`–`z`). It is designed for client-side search indexes (for example
a documentation site compiled to wasm, js or native): typing `az` can match
「安装」 without shipping a full pinyin dictionary.

- **Small:** the lookup table is 4,365 bytes in binary and 5,820 base64
  characters; the measured raw JS bundle increment is **5,820 bytes**.
- **Portable:** identical behavior on `native`, `wasm`, `wasm-gc` and `js`. No `Intl`,
  no `extern "js"`, no runtime file or network access.
- **Fast:** a release JS build resolves a character in about 0.2 µs; a full
  12,000-Han-character string is converted in about 2.4 ms.
- **Honest:** characters outside the table return `None`; the library never
  guesses an initial or silently drops characters.

## Installation

```bash
moon add justjavac/pinyin_initials
```

## Quick Start

```moonbit
assert_eq(@pinyin_initials.first_letter('安'), Some('a'))
assert_eq(@pinyin_initials.first_letter('装'), Some('z'))
assert_eq(@pinyin_initials.first_letters("安装 MoonBit"), "az MoonBit")
assert_eq(@pinyin_initials.is_han('中'), true)
```

`first_letters` turns a whole string into a search key while keeping every
non-Han character in place:

```moonbit
assert_eq(@pinyin_initials.first_letters("渲染浏览器"), "xrllq")
assert_eq(@pinyin_initials.first_letters("熵阈值 123！"), "syz 123！")
assert_eq(@pinyin_initials.first_letters("安装 MoonBit 0.1！"), "az MoonBit 0.1！")
```

## API

| Function | Returns | Description |
| --- | --- | --- |
| `is_han(c : Char) -> Bool` | `Bool` | `true` for U+4E00..U+9FFF (basic block) and U+3400..U+4DBF (extension A). |
| `first_letter(c : Char) -> Char?` | `'a'..'z'` or `None` | Lowercase initial of a table character. Returns `None` for non-Han characters, extension A, and Han characters missing from the table. |
| `first_letters(s : String) -> String` | `String` | Replaces every table character with its initial and keeps all other characters unchanged. |

### Semantics

- **One reading per character.** The first reading from the source data is
  used; polyphonic characters are not disambiguated (see Known Gaps for
  entries the source itself flags for verification).
- **Simplified Chinese only.** GB2312 level 1 is simplified; traditional
  characters are not included.
- **`first_letters` is lossless in length.** A Han character without a known
  initial is kept as-is, so the output has the same number of characters as
  the input.
- **`is_han` is a range check.** It can return `true` while `first_letter`
  returns `None` (extension A, rare characters, or the three source gaps
  below).

## Coverage

The table contains **3,817 characters**:

| Source | Characters | Notes |
| --- | ---: | --- |
| GB2312 level 1 from `kMandarin_8105.txt` | 3,752 | GB2312 level 1 has 3,755 characters; `矽` (U+77FD), `硷` (U+7877) and `磺` (U+78FA) are absent from `kMandarin_8105.txt`. |
| Curated exceptions | 65 | `浏 渲 熵 阈` (technical writing), frequent name characters, and `忐 忑 尴 尬 圳 帷`. |
| **Total** | **3,817** | |

### Real-text coverage

Measured with `python tools/verify.py <file>` (independent decoder; counts
only Han characters in U+3400..U+9FFF):

| Sample | Han characters | Distinct Han | Base 3,752 (distinct) | Full 3,817 (distinct) | Missing after exceptions |
| --- | ---: | ---: | ---: | ---: | --- |
| `拼音首字母表-任务书.md` (this project's brief) | 1,149 | 369 | 99.46% (2 missing: 浏 渲) | 100.00% | — |
| zh Wikipedia `MoonBit` (simplified) | 1,765 | 473 | 98.52% (7 missing) | 99.15% | 灣 臺 門 體 (traditional only) |

Occurrence-weighted coverage on the same samples is 99.74% → 100.00% and
99.38% → 99.60% respectively. Every remaining miss is a traditional Chinese
character, which is out of scope.

## Size

The size constraint is **≤ 6 KB raw JS increment**. Measured with
`python tools/measure_js_size.py`, which follows the acceptance method: build
a tiny JS executable with `const TABLE : String = ""` and a function that
references it, record the artifact size, replace the literal with the real
base64 table, rebuild, and subtract.

| Metric | Value |
| --- | ---: |
| Table entries | 3,817 |
| Header (11 coarse offsets × 2 B + 82 bucket entries × 2 B) | 186 B |
| Payload | 4,179 B |
| Binary blob | 4,365 B |
| Base64 string | 5,820 chars |
| Baseline JS artifact | 447 B |
| JS artifact with `TABLE` | 6,267 B |
| **JS increment (raw)** | **5,820 B** (1.0000× base64) |
| Example JS bundle (`src/examples/basic`, incl. runtime) | 11,875 B |
| Copies of `TABLE` in the example JS bundle | 1 |

- Limit check: 5,820 B ≤ 6,000 B ≤ 6,144 B (6 KiB) — **PASS**.
- Density: 1.144 B per character in binary, 1.525 base64 chars per character.
- The base64 string is stored as one printable-ASCII `const TABLE : String`;
  a String constant costs 1.00× in the JS backend (unlike `b"..."` byte
  literals, which the JS backend expands to `Uint8Array` literals).
- **One copy in the JS output.** The MoonBit JS backend inlines a `const`
  string at every reference; indexing `TABLE` four times inside `table_byte`
  would emit four copies of the 5,820-char literal (~23 KB). Binding it to a
  local first (`let t = TABLE`) keeps exactly one copy, which
  `tools/measure_js_size.py` asserts against the real example bundle.

### Performance

Measured on the development machine with MoonBit `0.1.20261215`, `--release`,
best of 5 runs (indicative only):

| Benchmark | JS | Native |
| --- | ---: | ---: |
| `first_letter` (representative 34-char sample × 100) | ~0.7 ms | ~0.44 ms |
| `first_letters` on 12,000 Han characters | ~2.4 ms | ~1.4 ms |

That is roughly 0.2 µs per Han character in JS; the worst-case lookup (last
bucket `0x9F`, scanning the whole bucket) takes about 0.11 µs per character.
A lookup decodes only the target bucket on demand; no array or map is built
and the full table is never decoded.

## Encoding

Characters are sorted by Unicode code point and split into **82 buckets** by
the high byte of the code point (`0x4E..0x9F`, i.e. U+4E00..U+9FFF). Two
buckets (`0x93`, `0x9D`) are empty for GB2312 level 1.

```text
header : 11 × coarse offset (2 B big-endian)       (22 bytes)
       + 82 × [byte_len, first_low]                (164 bytes)
payload: bucket 0 bytes, bucket 1 bytes, ...        (4,179 bytes)
```

- `coarse[k]` — payload byte offset of bucket `8k` (buckets 0, 8, ..., 80).
  A lookup starts there and sums the `byte_len` of at most 7 preceding
  buckets instead of all 82.
- `byte_len` — payload length of the bucket in bytes (`0` = empty bucket).
- `first_low` — low byte of the bucket's first code point; the high byte is
  `0x4E + bucket_index`, so the first code point is known without a delta.
- Payload, first character of a bucket: one byte holding the letter index
  (`0..22`).
- Payload, every later character: the code point delta from its predecessor
  plus the letter index packed into one byte over the **23-letter alphabet**
  `abcdefghjklmnopqrstwxyz` (`i`, `u` and `v` can never start a Mandarin
  syllable):

```text
code < 230  ->  delta = code / 23 + 1   (1..10),  letter = code % 23
code >= 230 ->  letter = code - 230     (0..22),  followed by a
               7-bit LEB128 varint holding the delta
```

With this layout, of the 3,737 non-first characters (3,817 entries minus 80
non-empty buckets), 3,376 use a direct delta and 361 need the escape varint
(one of them is two bytes, for the 129 gap `嵌` → `巍`).

The concatenation of header and payload is base64-encoded into a single
`const TABLE : String`. A lookup decodes only the bytes it touches:

1. `bucket = (cp >> 8) - 0x4E`;
2. read `[byte_len, first_low]` for that bucket;
3. `pos = 186 + coarse[bucket >> 3]`, then add the `byte_len` of buckets
   `(bucket >> 3) << 3 ..< bucket` (at most 7 entries);
4. scan the bucket sequentially (at most 120 characters) until the code point
   matches or is passed.

No array or map constant is built, and the full table is never decoded.

## Data Source and License

- **Data:** [`mozillazg/pinyin-data`](https://github.com/mozillazg/pinyin-data)
  `kMandarin_8105.txt` (MIT). It contains the most common reading of the 8,105
  characters in 《通用规范汉字表》 (2013), with Unihan and manual corrections.
  A verbatim copy is vendored at `tools/kMandarin_8105.txt` (168,050 B); it is
  input to the generator and is not part of the build output.
- **Initial extraction:** the pinyin is decomposed with Unicode NFD and the
  first ASCII `[a-z]` letter is taken as the initial (no hand-written table of
  accented vowels).
- **Project license:** MIT. See `LICENSE`.

## Regenerating

```bash
python tools/generate.py                 # writes src/table.mbt and src/table_full_test.mbt
python tools/generate.py --check         # verifies the checked-in files are up to date
python tools/verify.py [FILE ...]        # independently decodes TABLE, checks every entry, prints coverage
python tools/measure_js_size.py          # measures the raw JS increment and checks TABLE appears once
```

`tools/generate.py` fails loudly if an exception is missing from the source
data, duplicates another entry, falls outside U+4E00..U+9FFF, or would make a
bucket larger than 255 bytes. `tools/verify.py` re-decodes the checked-in
base64 literal with an independent implementation and compares all 3,817
entries against `kMandarin_8105.txt`.

## Known Gaps

- **Three GB2312 level-1 characters are absent from the source data:**
  `矽` (U+77FD), `硷` (U+7877) and `磺` (U+78FA). They return `None` and are
  preserved by `first_letters`. The task specification fixes the expected
  GB2312 level-1 count at 3,752 for this reason.
- **Extension A (U+3400..U+4DBF):** `is_han` returns `true`, but the table
  only covers U+4E00..U+9FFF, so `first_letter` returns `None`.
- **Traditional Chinese:** not supported; traditional-only characters return
  `None`.
- **GB2312 level 2:** only the 65 curated exceptions are included.
- **Polyphonic readings follow the source, including flagged entries.**
  `kMandarin_8105.txt` annotates 409 of its 8,105 entries with `->` / `?`
  verification notes; 117 of the 3,817 table entries carry such a note (for
  example `佛` → `fú` with `-> fó`, `晟` → `chéng` with `-> shèng`, `靓` →
  `jìng`). The library returns the source's first reading without
  second-guessing it; callers that need a different reading for a specific
  character should special-case it.
- **No full pinyin, tones, polyphonic disambiguation, word segmentation or
  script conversion.**

## License

This project is licensed under the MIT License. The vendored
`tools/kMandarin_8105.txt` is from `mozillazg/pinyin-data`, also MIT licensed.
