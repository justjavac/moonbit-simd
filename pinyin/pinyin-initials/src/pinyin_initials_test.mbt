///|
test "is_han: basic block boundaries" {
  // U+4E00 一 and U+9FFF are the inclusive ends of the basic block.
  assert_eq(@pinyin_initials.is_han('\u{4E00}'), true)
  assert_eq(@pinyin_initials.is_han('\u{9FFF}'), true)
  // U+4DC0..U+4DFF (Yijing hexagram symbols) sit just below the block.
  assert_eq(@pinyin_initials.is_han('\u{4DFF}'), false)
  // U+A000 (Yi syllable) sits just above the block.
  assert_eq(@pinyin_initials.is_han('\u{A000}'), false)
}

///|
test "is_han: extension A boundaries" {
  assert_eq(@pinyin_initials.is_han('\u{3400}'), true)
  assert_eq(@pinyin_initials.is_han('\u{4DBF}'), true)
  assert_eq(@pinyin_initials.is_han('\u{33FF}'), false)
  assert_eq(@pinyin_initials.is_han('\u{4DC0}'), false)
}

///|
test "is_han: non-Han characters" {
  assert_eq(@pinyin_initials.is_han('a'), false)
  assert_eq(@pinyin_initials.is_han('Z'), false)
  assert_eq(@pinyin_initials.is_han('0'), false)
  assert_eq(@pinyin_initials.is_han(' '), false)
  assert_eq(@pinyin_initials.is_han('，'), false)
  assert_eq(@pinyin_initials.is_han('。'), false)
  assert_eq(@pinyin_initials.is_han('あ'), false)
  assert_eq(@pinyin_initials.is_han('한'), false)
  assert_eq(@pinyin_initials.is_han('\u{1F600}'), false)
}

///|
test "first_letter: common characters" {
  assert_eq(@pinyin_initials.first_letter('安'), Some('a'))
  assert_eq(@pinyin_initials.first_letter('装'), Some('z'))
  assert_eq(@pinyin_initials.first_letter('中'), Some('z'))
  assert_eq(@pinyin_initials.first_letter('文'), Some('w'))
  assert_eq(@pinyin_initials.first_letter('一'), Some('y'))
}

///|
test "first_letter: bucket starts and ends" {
  // First and last characters of bucket 0x4E.
  assert_eq(@pinyin_initials.first_letter('\u{4E00}'), Some('y')) // 一
  assert_eq(@pinyin_initials.first_letter('\u{4EFF}'), Some('f')) // 仿
  // First and last characters of bucket 0x4F.
  assert_eq(@pinyin_initials.first_letter('\u{4F01}'), Some('q')) // 企
  assert_eq(@pinyin_initials.first_letter('\u{4FFA}'), Some('a')) // 俺
  // First and last characters of the last non-empty bucket, 0x9F.
  assert_eq(@pinyin_initials.first_letter('\u{9F0E}'), Some('d')) // 鼎
  assert_eq(@pinyin_initials.first_letter('\u{9F9F}'), Some('g')) // 龟
}

///|
test "first_letter: curated exceptions" {
  assert_eq(@pinyin_initials.first_letter('浏'), Some('l'))
  assert_eq(@pinyin_initials.first_letter('渲'), Some('x'))
  assert_eq(@pinyin_initials.first_letter('熵'), Some('s'))
  assert_eq(@pinyin_initials.first_letter('阈'), Some('y'))
  assert_eq(@pinyin_initials.first_letter('鑫'), Some('x'))
  assert_eq(@pinyin_initials.first_letter('淼'), Some('m'))
  assert_eq(@pinyin_initials.first_letter('忐'), Some('t'))
  assert_eq(@pinyin_initials.first_letter('忑'), Some('t'))
  assert_eq(@pinyin_initials.first_letter('尴'), Some('g'))
  assert_eq(@pinyin_initials.first_letter('尬'), Some('g'))
  assert_eq(@pinyin_initials.first_letter('圳'), Some('z'))
  assert_eq(@pinyin_initials.first_letter('帷'), Some('w'))
  assert_eq(@pinyin_initials.first_letter('皓'), Some('h'))
  assert_eq(@pinyin_initials.first_letter('晖'), Some('h'))
  assert_eq(@pinyin_initials.first_letter('靓'), Some('j'))
}

///|
test "first_letter: escaped deltas including multi-byte varint" {
  // 乾 follows 亭 with a delta of 11: first escape class.
  assert_eq(@pinyin_initials.first_letter('亭'), Some('t'))
  assert_eq(@pinyin_initials.first_letter('乾'), Some('q'))
  // 巍 follows 嵌 with a delta of 129: two-byte LEB128 varint.
  assert_eq(@pinyin_initials.first_letter('嵌'), Some('q'))
  assert_eq(@pinyin_initials.first_letter('巍'), Some('w'))
  // 鑫 is an exception inserted after 鉴 across a large gap.
  assert_eq(@pinyin_initials.first_letter('鉴'), Some('j'))
  assert_eq(@pinyin_initials.first_letter('鑫'), Some('x'))
}

///|
test "first_letter: non-Han returns None" {
  assert_eq(@pinyin_initials.first_letter('a'), None)
  assert_eq(@pinyin_initials.first_letter('1'), None)
  assert_eq(@pinyin_initials.first_letter('，'), None)
  assert_eq(@pinyin_initials.first_letter(' '), None)
  assert_eq(@pinyin_initials.first_letter('\u{1F600}'), None)
}

///|
test "first_letter: extension A returns None" {
  // is_han accepts extension A, but the table only covers U+4E00..U+9FFF.
  assert_eq(@pinyin_initials.is_han('\u{3400}'), true)
  assert_eq(@pinyin_initials.first_letter('\u{3400}'), None)
  assert_eq(@pinyin_initials.first_letter('\u{4DBF}'), None)
}

///|
test "first_letter: Han characters outside the table return None" {
  // Empty buckets: 0x93 and 0x9D contain no GB2312 level-1 characters.
  assert_eq(@pinyin_initials.first_letter('\u{9300}'), None)
  assert_eq(@pinyin_initials.first_letter('\u{9D00}'), None)
  // U+9FFF is Han but not in GB2312 level 1.
  assert_eq(@pinyin_initials.first_letter('\u{9FFF}'), None)
  // 龘 is a rare level-2 character and is not an exception.
  assert_eq(@pinyin_initials.first_letter('龘'), None)
  // 嗯 is level 2 and is not an exception.
  assert_eq(@pinyin_initials.first_letter('嗯'), None)
}

///|
test "first_letter: Han character before a bucket's first entry returns None" {
  // U+4F00 is in bucket 0x4F but comes before its first entry, 企 (U+4F01).
  assert_eq(@pinyin_initials.is_han('\u{4F00}'), true)
  assert_eq(@pinyin_initials.first_letter('\u{4F00}'), None)
}

///|
test "first_letter: three GB2312 level-1 gaps return None" {
  // 矽 U+77FD, 硷 U+7877 and 磺 U+78FA are GB2312 level 1 but absent from
  // kMandarin_8105.txt; the library reports None instead of guessing.
  assert_eq(@pinyin_initials.first_letter('\u{77FD}'), None)
  assert_eq(@pinyin_initials.first_letter('\u{7877}'), None)
  assert_eq(@pinyin_initials.first_letter('\u{78FA}'), None)
}

///|
test "first_letters: replaces known Han characters" {
  assert_eq(@pinyin_initials.first_letters("安装"), "az")
  assert_eq(@pinyin_initials.first_letters("渲染浏览器"), "xrllq")
  assert_eq(@pinyin_initials.first_letters("熵阈值"), "syz")
  assert_eq(@pinyin_initials.first_letters("中文测试"), "zwcs")
}

///|
test "first_letters: preserves non-Han characters" {
  assert_eq(@pinyin_initials.first_letters(""), "")
  assert_eq(@pinyin_initials.first_letters("abc"), "abc")
  assert_eq(@pinyin_initials.first_letters("123 456"), "123 456")
  assert_eq(
    @pinyin_initials.first_letters("安装 MoonBit 0.1！"),
    "az MoonBit 0.1！",
  )
  assert_eq(
    @pinyin_initials.first_letters("，。！？（）【】"),
    "，。！？（）【】",
  )
  assert_eq(@pinyin_initials.first_letters("中文😀测试"), "zw😀cs")
}

///|
test "first_letters: preserves Han characters missing from the table" {
  // Extension A: is_han is true, first_letter is None, character is kept.
  assert_eq(@pinyin_initials.first_letters("㐀中文"), "㐀zw")
  // GB2312 level-1 gaps stay as-is.
  assert_eq(@pinyin_initials.first_letters("矽硷磺"), "矽硷磺")
  // Level-2 characters that are not exceptions stay as-is.
  assert_eq(@pinyin_initials.first_letters("嗯哦"), "嗯o")
}

///|
test "first_letters: output has the same number of characters" {
  let input = "渲染 MoonBit 文档，支持 wasm/js/native 🚀"
  let output = @pinyin_initials.first_letters(input)
  assert_eq(output.char_length(), input.char_length())
  assert_eq(output, "xr MoonBit wd，zc wasm/js/native 🚀")
}

///|
test "first_letters: result is stable under a second pass" {
  let once = @pinyin_initials.first_letters("浏览器渲染")
  assert_eq(once, "llqxr")
  assert_eq(@pinyin_initials.first_letters(once), once)
}
