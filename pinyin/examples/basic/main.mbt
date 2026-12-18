///|
/// Basic usage of `justjavac/pinyin`.
fn main {
  println(@pinyin.pinyin("你好，世界！"))
  println(@pinyin.pinyin("重庆银行行长说：音乐很好听。"))
  println(@pinyin.pinyin_plain("中国"))
  println(@pinyin.pinyin_number("拼音"))
  println(@pinyin.pinyin_initials("汉字"))
  println(
    @pinyin.pinyin_with(
      "汉字",
      @pinyin.Options::new(pattern=FirstLetter, separator=""),
    ),
  )
  println(@pinyin.pinyin_with("你好", @pinyin.Options::new(separator="-")))
  println(@pinyin.pinyin("Hello 世界 2024 年"))
  println(@pinyin.pinyin("女绿略"))
  println(
    @pinyin.pinyin_with("女绿略", @pinyin.Options::new(tone=NoTone, v=true)),
  )
  println(
    @pinyin.pinyin_with(
      "女绿略",
      @pinyin.Options::new(tone=ToneNumber, v=true),
    ),
  )
  match @pinyin.char_pinyin('重') {
    Some(s) => println(s)
    None => println("none")
  }
  println(@pinyin.char_pinyins('重').length())
  match @pinyin.char_first_letter('安') {
    Some(c) => println(c.to_string())
    None => println("none")
  }
  println(@pinyin.is_han('中'))
  println(@pinyin.is_han('a'))
  println(@pinyin.is_polyphonic('重'))
}
