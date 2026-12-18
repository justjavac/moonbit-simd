# justjavac/pinyin

Fast, zero-dependency Chinese-to-pinyin conversion in MoonBit. Covers all
44,440 code points and 55,994 readings of `mozillazg/pinyin-data` v0.16.2,
with phrase-based polyphone disambiguation derived from
`mozillazg/phrase-pinyin-data` v0.20.1 (47,152 phrases compressed to 9,173
entries). Identical behavior on `native`, `wasm`, `wasm-gc` and `js`.

## Quick Start

```mbt check
///|
test {
  assert_eq(@pinyin.pinyin("你好，世界"), "nǐ hǎo，shì jiè")
  assert_eq(
    @pinyin.pinyin("重庆银行行长"),
    "chóng qìng yín háng háng zhǎng",
  )
  assert_eq(@pinyin.pinyin_plain("中国"), "zhong guo")
  assert_eq(@pinyin.pinyin_number("拼音"), "pin1 yin1")
  assert_eq(@pinyin.pinyin_initials("汉字"), "h z")
  assert_eq(
    @pinyin.pinyin_with(
      "汉字",
      @pinyin.Options::new(pattern=FirstLetter, separator=""),
    ),
    "hz",
  )
  assert_eq(
    @pinyin.pinyin_with("女绿略", @pinyin.Options::new(tone=NoTone, v=true)),
    "nv lv lve",
  )
  assert_eq(@pinyin.pinyin_array("你好"), ["nǐ", "hǎo"])
}
```

## API

- `pinyin(text)` — tone-marked pinyin separated by spaces.
- `pinyin_plain(text)` — pinyin without tones.
- `pinyin_number(text)` — pinyin with tone numbers (`0` for neutral tone).
- `pinyin_initials(text)` — first letter of each syllable.
- `pinyin_with(text, options)` — full control through
  `Options::new(tone~, pattern~, separator~, v~, phrase~)`.
- `pinyin_array(text)` / `pinyin_array_with(text, options)` — one element per
  character.
- `char_pinyin(c)`, `char_pinyin_with(c, tone~, v~)`, `char_pinyins(c)`,
  `char_first_letter(c)`, `is_polyphonic(c)`, `is_han(c)` — single-character
  lookup.

```mbt check
///|
test {
  assert_eq(@pinyin.char_pinyin('重'), Some("zhòng"))
  assert_eq(@pinyin.char_pinyins('重'), ["zhòng", "chóng", "tóng"])
  assert_eq(@pinyin.char_pinyin_with('女', tone=NoTone, v=true), Some("nv"))
  assert_eq(@pinyin.char_first_letter('中'), Some('z'))
  assert_eq(@pinyin.char_pinyin('a'), None)
  assert_true(@pinyin.is_han('中'))
  assert_true(@pinyin.is_polyphonic('重'))
  assert_eq(
    @pinyin.pinyin("Hello 世界 2024 年"),
    "Hello shì jiè 2024 nián",
  )
  assert_eq(@pinyin.pinyin("的"), "de")
  assert_eq(@pinyin.pinyin_number("的"), "de0")
}
```

## Size and Performance

- Three base64 blobs total 303,283 bytes (404,380 base64 characters); decoded
  lazily once on first use. The measured JS bundle increment is 437,554 bytes
  raw (268,674 bytes gzip), with each blob chunk present exactly once.
- Dense 16-bit table for U+3400..U+9FFF, bucketed binary search for other
  blocks, bigram hash for phrase longest-match, pre-rendered syllable tables,
  and a SIMD path on native and linear-memory Wasm: CI benchmarks measure
  4-15 ns/char on native, 6-17 ns/char on wasm, 11-38 ns/char on wasm-gc and
  18-54 ns/char on JS.
- See `SIZE.md` and `BENCHMARK.md` for the full reports.

## License

MIT. Data from [mozillazg/pinyin-data](https://github.com/mozillazg/pinyin-data)
(MIT) and
[mozillazg/phrase-pinyin-data](https://github.com/mozillazg/phrase-pinyin-data)
(MIT).
