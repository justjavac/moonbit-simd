///|
/// Black-box tests for the public API.

///|
test "empty and plain ASCII input" {
  assert_eq(@pinyin.pinyin(""), "")
  assert_eq(@pinyin.pinyin_plain(""), "")
  assert_eq(@pinyin.pinyin_number(""), "")
  assert_eq(@pinyin.pinyin_initials(""), "")
  assert_eq(@pinyin.pinyin_array(""), [])
  assert_eq(@pinyin.pinyin("hello world"), "hello world")
  assert_eq(@pinyin.pinyin("12345"), "12345")
  assert_eq(@pinyin.pinyin("!@#"), "!@#")
  assert_eq(@pinyin.pinyin("   "), "   ")
  assert_eq(@pinyin.pinyin("\n"), "\n")
}

///|
test "basic tone-mark conversion" {
  assert_eq(@pinyin.pinyin("你好"), "nǐ hǎo")
  assert_eq(@pinyin.pinyin("世界"), "shì jiè")
  assert_eq(@pinyin.pinyin("中国"), "zhōng guó")
  assert_eq(@pinyin.pinyin("你好世界"), "nǐ hǎo shì jiè")
}

///|
test "punctuation is copied and resets adjacency" {
  assert_eq(@pinyin.pinyin("你好，世界！"), "nǐ hǎo，shì jiè！")
  assert_eq(@pinyin.pinyin("中,文"), "zhōng,wén")
  assert_eq(@pinyin.pinyin("中 文"), "zhōng wén")
  assert_eq(@pinyin.pinyin("《中》"), "《zhōng》")
  assert_eq(@pinyin.pinyin("。"), "。")
}

///|
test "ASCII alphanumeric runs stay verbatim and separate from syllables" {
  assert_eq(@pinyin.pinyin("Hello 世界"), "Hello shì jiè")
  assert_eq(@pinyin.pinyin("第1章"), "dì 1 zhāng")
  assert_eq(@pinyin.pinyin("世界2024年"), "shì jiè 2024 nián")
  assert_eq(@pinyin.pinyin("A中B"), "A zhōng B")
  assert_eq(@pinyin.pinyin("abc中"), "abc zhōng")
  assert_eq(@pinyin.pinyin("中abc"), "zhōng abc")
}

///|
test "non-Han Unicode is preserved" {
  assert_eq(@pinyin.pinyin("中文😀测试"), "zhōng wén😀cè shì")
  assert_eq(@pinyin.pinyin("café"), "café")
  assert_eq(@pinyin.pinyin("中😀文"), "zhōng😀wén")
}

///|
test "tone styles" {
  assert_eq(@pinyin.pinyin_plain("中国"), "zhong guo")
  assert_eq(@pinyin.pinyin_number("拼音"), "pin1 yin1")
  assert_eq(@pinyin.pinyin_number("重庆"), "chong2 qing4")
  assert_eq(
    @pinyin.pinyin_with("重庆", @pinyin.Options::new(tone=ToneNumber)),
    "chong2 qing4",
  )
  assert_eq(
    @pinyin.pinyin_with("重庆", @pinyin.Options::new(tone=NoTone)),
    "chong qing",
  )
}

///|
test "neutral tone" {
  assert_eq(@pinyin.pinyin("的"), "de")
  assert_eq(@pinyin.pinyin_plain("的"), "de")
  assert_eq(@pinyin.pinyin_number("的"), "de0")
  assert_eq(@pinyin.pinyin("什么"), "shén me")
  assert_eq(@pinyin.pinyin_plain("什么"), "shen me")
  assert_eq(@pinyin.pinyin_number("什么"), "shen2 me0")
  assert_eq(@pinyin.pinyin_number("便宜"), "pian2 yi0")
}

///|
test "u-umlaut rendering and v option" {
  assert_eq(@pinyin.pinyin("女绿略"), "nǚ lǜ lüè")
  assert_eq(@pinyin.pinyin_plain("女绿略"), "nü lü lüe")
  assert_eq(@pinyin.pinyin_number("女绿略"), "nü3 lü4 lüe4")
  assert_eq(
    @pinyin.pinyin_with("女绿略", @pinyin.Options::new(tone=NoTone, v=true)),
    "nv lv lve",
  )
  assert_eq(
    @pinyin.pinyin_with(
      "女绿略",
      @pinyin.Options::new(tone=ToneNumber, v=true),
    ),
    "nv3 lv4 lve4",
  )
  // `v` does not affect tone-mark output.
  assert_eq(
    @pinyin.pinyin_with("女绿略", @pinyin.Options::new(v=true)),
    "nǚ lǜ lüè",
  )
}

///|
test "first-letter pattern" {
  assert_eq(@pinyin.pinyin_initials("汉字"), "h z")
  assert_eq(
    @pinyin.pinyin_with(
      "汉字",
      @pinyin.Options::new(pattern=FirstLetter, separator=""),
    ),
    "hz",
  )
  assert_eq(
    @pinyin.pinyin_with("汉字", @pinyin.Options::new(pattern=FirstLetter)),
    "h z",
  )
  assert_eq(@pinyin.pinyin_initials("重庆银行"), "c q y h")
  // Pattern takes precedence over tone style.
  assert_eq(
    @pinyin.pinyin_with(
      "汉字",
      @pinyin.Options::new(pattern=FirstLetter, tone=ToneNumber),
    ),
    "h z",
  )
}

///|
test "custom separators" {
  assert_eq(
    @pinyin.pinyin_with("你好世界", @pinyin.Options::new(separator="-")),
    "nǐ-hǎo-shì-jiè",
  )
  assert_eq(
    @pinyin.pinyin_with("你好世界", @pinyin.Options::new(separator="")),
    "nǐhǎoshìjiè",
  )
  assert_eq(
    @pinyin.pinyin_with("你好", @pinyin.Options::new(separator="'")),
    "nǐ'hǎo",
  )
  // Separator also joins ASCII runs and syllables.
  assert_eq(
    @pinyin.pinyin_with("第1章", @pinyin.Options::new(separator="_")),
    "dì_1_zhāng",
  )
}

///|
test "phrase disambiguation" {
  assert_eq(@pinyin.pinyin("重庆"), "chóng qìng")
  assert_eq(@pinyin.pinyin("银行行长"), "yín háng háng zhǎng")
  assert_eq(@pinyin.pinyin("音乐"), "yīn yuè")
  assert_eq(@pinyin.pinyin("朝夕"), "zhāo xī")
  assert_eq(@pinyin.pinyin("长处"), "cháng chù")
  assert_eq(@pinyin.pinyin("会计"), "kuài jì")
  assert_eq(@pinyin.pinyin("睡觉"), "shuì jiào")
  assert_eq(@pinyin.pinyin("重新"), "chóng xīn")
  assert_eq(@pinyin.pinyin("地藏"), "dì zàng")
  assert_eq(@pinyin.pinyin("头发"), "tóu fà")
  assert_eq(
    @pinyin.pinyin("重庆银行行长说：音乐很好听。"),
    "chóng qìng yín háng háng zhǎng shuō：yīn yuè hěn hǎo tīng。",
  )
}

///|
test "phrase option disables disambiguation" {
  let off = @pinyin.Options::new(phrase=false)
  assert_eq(@pinyin.pinyin_with("重庆", off), "zhòng qìng")
  assert_eq(@pinyin.pinyin_with("银行", off), "yín xíng")
  assert_eq(@pinyin.pinyin_with("音乐", off), "yīn lè")
  assert_eq(@pinyin.pinyin_with("朝夕", off), "cháo xī")
  assert_eq(@pinyin.pinyin_with("长处", off), "zhǎng chù")
  assert_eq(@pinyin.pinyin_with("会计", off), "huì jì")
  assert_eq(@pinyin.pinyin_with("睡觉", off), "shuì jué")
  assert_eq(@pinyin.pinyin_with("重新", off), "zhòng xīn")
  assert_eq(@pinyin.pinyin_with("地藏", off), "dì cáng")
  assert_eq(@pinyin.pinyin_with("头发", off), "tóu fā")
  assert_eq(@pinyin.pinyin_with("便宜", off), "biàn yí")
  // Phrase overrides also apply to tone styles and initials.
  assert_eq(
    @pinyin.pinyin_with(
      "银行",
      @pinyin.Options::new(tone=ToneNumber, phrase=true),
    ),
    "yin2 hang2",
  )
}

///|
test "extension blocks and special Han characters" {
  assert_eq(@pinyin.pinyin("㐀"), "qiū")
  assert_eq(@pinyin.pinyin("〇"), "líng")
  assert_eq(@pinyin.pinyin("𠀀"), "hē")
  assert_eq(@pinyin.pinyin("𠀀中"), "hē zhōng")
  assert_eq(@pinyin.char_pinyin('㐀'), Some("qiū"))
  assert_eq(@pinyin.char_pinyin('〇'), Some("líng"))
  assert_eq(@pinyin.char_pinyin('𠀀'), Some("hē"))
  assert_eq(@pinyin.char_pinyin('a'), None)
  assert_eq(@pinyin.char_pinyin('😀'), None)
}

///|
test "extension I and private-use code points" {
  // CJK Extension I (U+2EBF0..U+2EE5F) is covered by both the table and is_han.
  assert_eq(@pinyin.pinyin("\u{2EBF4}"), "ní")
  assert_eq(@pinyin.pinyin("\u{2EE5D}"), "tà")
  assert_eq(@pinyin.char_pinyin('\u{2EBF4}'), Some("ní"))
  assert_true(@pinyin.is_han('\u{2EBF4}'))
  // pinyin-data also assigns readings to a few private-use code points;
  // they convert, but are not Han characters.
  assert_eq(@pinyin.pinyin("\u{E815}"), "yè")
  assert_eq(@pinyin.char_pinyin('\u{E815}'), Some("yè"))
  assert_false(@pinyin.is_han('\u{E815}'))
}

///|
test "combining tone marks" {
  // ń uses a precomposed character; m̄ and m̀ use combining marks.
  assert_eq(@pinyin.pinyin("嗯"), "ń")
  assert_eq(@pinyin.pinyin_plain("嗯"), "n")
  assert_eq(@pinyin.pinyin_number("嗯"), "n2")
  assert_eq(@pinyin.char_pinyins('嗯').length(), 6)
  assert_eq(@pinyin.char_pinyins('嗯')[0], "ń")
}

///|
test "pinyin_array" {
  assert_eq(@pinyin.pinyin_array("你好，世界"), [
    "nǐ", "hǎo", "，", "shì", "jiè",
  ])
  assert_eq(@pinyin.pinyin_array("Hello 世界"), [
    "H", "e", "l", "l", "o", " ", "shì", "jiè",
  ])
  assert_eq(@pinyin.pinyin_array("𠀀中"), ["hē", "zhōng"])
  assert_eq(@pinyin.pinyin_array_with("重庆", @pinyin.Options::new()), [
    "chóng", "qìng",
  ])
  assert_eq(
    @pinyin.pinyin_array_with("重庆", @pinyin.Options::new(phrase=false)),
    ["zhòng", "qìng"],
  )
  assert_eq(
    @pinyin.pinyin_array_with(
      "汉字",
      @pinyin.Options::new(pattern=FirstLetter),
    ),
    ["h", "z"],
  )
  assert_eq(
    @pinyin.pinyin_array_with("女", @pinyin.Options::new(tone=NoTone, v=true)),
    ["nv"],
  )
  assert_eq(
    @pinyin.pinyin_array_with("的", @pinyin.Options::new(tone=ToneNumber)),
    ["de0"],
  )
  // Phrases with overrides at two positions (便 and 宜).
  assert_eq(@pinyin.pinyin_array("便宜"), ["pián", "yi"])
}

///|
test "single-character API" {
  assert_eq(@pinyin.char_pinyin('中'), Some("zhōng"))
  assert_eq(@pinyin.char_pinyin('重'), Some("zhòng"))
  assert_eq(@pinyin.char_pinyin_with('女', tone=NoTone, v=true), Some("nv"))
  assert_eq(@pinyin.char_pinyin_with('女', tone=ToneNumber), Some("nü3"))
  assert_eq(
    @pinyin.char_pinyin_with('女', tone=ToneNumber, v=true),
    Some("nv3"),
  )
  assert_eq(@pinyin.char_pinyin_with('女', tone=NoTone), Some("nü"))
  assert_eq(@pinyin.char_pinyin_with('女'), Some("nǚ"))
  assert_eq(@pinyin.char_pinyin_with('的', tone=ToneNumber), Some("de0"))
  assert_eq(@pinyin.char_pinyin_with('a'), None)
}

///|
test "all readings" {
  assert_eq(@pinyin.char_pinyins('重'), ["zhòng", "chóng", "tóng"])
  assert_eq(@pinyin.char_pinyins('安'), ["ān"])
  assert_eq(@pinyin.char_pinyins('a'), [])
  assert_eq(@pinyin.char_pinyins('😀'), [])
  assert_eq(@pinyin.char_pinyins('行').length(), 5)
}

///|
test "first letters and polyphony" {
  assert_eq(@pinyin.char_first_letter('中'), Some('z'))
  assert_eq(@pinyin.char_first_letter('安'), Some('a'))
  assert_eq(@pinyin.char_first_letter('女'), Some('n'))
  assert_eq(@pinyin.char_first_letter('a'), None)
  assert_eq(@pinyin.char_first_letter('𠀀'), Some('h'))
  assert_true(@pinyin.is_polyphonic('重'))
  assert_true(@pinyin.is_polyphonic('行'))
  assert_false(@pinyin.is_polyphonic('安'))
  assert_false(@pinyin.is_polyphonic('a'))
  assert_false(@pinyin.is_polyphonic('😀'))
}

///|
test "is_han" {
  assert_true(@pinyin.is_han('中'))
  assert_true(@pinyin.is_han('㐀'))
  assert_true(@pinyin.is_han('〇'))
  assert_true(@pinyin.is_han('𠀀'))
  assert_true(@pinyin.is_han('\u{9FFF}'))
  assert_true(@pinyin.is_han('\u{3400}'))
  assert_true(@pinyin.is_han('\u{2EBF0}'))
  assert_true(@pinyin.is_han('\u{2EE5F}'))
  assert_false(@pinyin.is_han('\u{2EE60}'))
  assert_false(@pinyin.is_han('\u{E815}'))
  assert_false(@pinyin.is_han('a'))
  assert_false(@pinyin.is_han('é'))
  assert_false(@pinyin.is_han('😀'))
  assert_false(@pinyin.is_han('，'))
  assert_false(@pinyin.is_han('\u{2FFF}'))
}
