# justjavac/pinyin_initials

Map Chinese characters to their pinyin initials (`a`–`z`) in MoonBit with a
compact base64 lookup table. Zero dependencies, identical behavior on `native`, `wasm`, `wasm-gc` and `js`, and a raw JS increment of **5,820 bytes** (under 6 KB).

## Quick Start

```mbt check
///|
test {
  assert_eq(@pinyin_initials.first_letter('安'), Some('a'))
  assert_eq(@pinyin_initials.first_letter('装'), Some('z'))
  assert_eq(@pinyin_initials.first_letters("安装 MoonBit"), "az MoonBit")
  assert_eq(@pinyin_initials.first_letters("渲染浏览器"), "xrllq")
}
```

## API

- `is_han(c : Char) -> Bool` — `true` for U+4E00..U+9FFF and U+3400..U+4DBF.
- `first_letter(c : Char) -> Char?` — lowercase initial, or `None` when the
  character is not Han or not in the table (never guesses).
- `first_letters(s : String) -> String` — replaces covered Han characters with
  their initial and keeps every other character unchanged.

```mbt check
///|
test {
  assert_eq(@pinyin_initials.first_letter('浏'), Some('l'))
  assert_eq(@pinyin_initials.first_letter('a'), None)
  assert_eq(@pinyin_initials.first_letter('\u{3400}'), None)
  assert_eq(@pinyin_initials.first_letters("熵阈值 123！"), "syz 123！")
  assert_eq(@pinyin_initials.first_letters(""), "")
}
```

## Coverage and Size

- 3,817 entries: 3,752 GB2312 level-1 characters from
  `mozillazg/pinyin-data` (`kMandarin_8105.txt`) plus 65 curated exceptions.
- 4,365-byte binary blob, 5,820 base64 characters, 5,820-byte raw JS increment.
- Missing characters return `None`; `first_letters` preserves them in place.

## License

MIT. Data from [mozillazg/pinyin-data](https://github.com/mozillazg/pinyin-data) (MIT).
