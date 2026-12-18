///|
/// White-box tests for internal helpers.

///|
fn combining(tone : Int32) -> String {
  combining_tone(tone).unsafe_to_char().to_string()
}

///|
test "b64_value" {
  assert_eq(b64_value(65), 0) // A
  assert_eq(b64_value(90), 25) // Z
  assert_eq(b64_value(97), 26) // a
  assert_eq(b64_value(122), 51) // z
  assert_eq(b64_value(48), 52) // 0
  assert_eq(b64_value(57), 61) // 9
  assert_eq(b64_value(43), 62) // +
  assert_eq(b64_value(47), 63) // /
  assert_eq(b64_value(61), 0) // =
  assert_eq(b64_value(32), 0)
}

///|
test "decode_base64" {
  let b = decode_base64(["TWFu"])
  assert_eq(b.length(), 3)
  assert_eq(b.unsafe_get(0).to_int(), 77)
  assert_eq(b.unsafe_get(1).to_int(), 97)
  assert_eq(b.unsafe_get(2).to_int(), 110)
  let padded = decode_base64(["TWE="])
  assert_eq(padded.length(), 3)
  assert_eq(padded.unsafe_get(0).to_int(), 77)
  assert_eq(padded.unsafe_get(1).to_int(), 97)
  assert_eq(padded.unsafe_get(2).to_int(), 0)
  let multi = decode_base64(["TWFu", "TQ=="])
  assert_eq(multi.length(), 6)
  assert_eq(multi.unsafe_get(0).to_int(), 77)
  assert_eq(multi.unsafe_get(2).to_int(), 110)
  assert_eq(multi.unsafe_get(3).to_int(), 77)
  assert_eq(multi.unsafe_get(4).to_int(), 0)
  assert_eq(multi.unsafe_get(5).to_int(), 0)
  let empty = decode_base64([])
  assert_eq(empty.length(), 0)
}

///|
test "read_u16 is little-endian" {
  let a : FixedArray[Byte] = FixedArray::make(3, b'\x00')
  a.unsafe_set(0, (0x34).to_byte())
  a.unsafe_set(1, (0x12).to_byte())
  a.unsafe_set(2, (0xFF).to_byte())
  let b = a.unsafe_reinterpret_as_bytes()
  assert_eq(read_u16(b, 0), 0x1234)
  assert_eq(read_u16(b, 1), 0xFF12)
}

///|
test "plain_letter" {
  assert_eq(plain_letter(0), 'a')
  assert_eq(plain_letter(25), 'z')
  assert_eq(plain_letter(26), 'ü')
  assert_eq(plain_letter(27), 'ê')
}

///|
test "tone_index" {
  assert_eq(tone_index("a"), 0)
  assert_eq(tone_index("hao"), 1) // a
  assert_eq(tone_index("guo"), 2) // o
  assert_eq(tone_index("liu"), 2) // last of i/u
  assert_eq(tone_index("ui"), 1) // last of i/u
  assert_eq(tone_index("iu"), 1)
  assert_eq(tone_index("you"), 1) // o before u
  assert_eq(tone_index("zhi"), 2) // last i
  assert_eq(tone_index("xue"), 2) // e
  assert_eq(tone_index("lüe"), 2) // e
  assert_eq(tone_index("nü"), 1) // ü
  assert_eq(tone_index("ng"), 0) // n
  assert_eq(tone_index("hm"), 1) // last m
  assert_eq(tone_index("hng"), 1) // last n
  assert_eq(tone_index("ê"), 0) // ê
  assert_eq(tone_index("m"), 0)
  assert_eq(tone_index("shuang"), 3) // a
  assert_eq(tone_index("xiong"), 2) // o
  assert_eq(tone_index("xyz"), -1)
}

///|
test "marked_char and combining_tone" {
  assert_eq(marked_char(97, 1), 0x101)
  assert_eq(marked_char(101, 3), 0x11B)
  assert_eq(marked_char(105, 4), 0xEC)
  assert_eq(marked_char(111, 2), 0xF3)
  assert_eq(marked_char(117, 3), 0x1D4)
  assert_eq(marked_char(252, 1), 0x1D6)
  assert_eq(marked_char(252, 4), 0x1DC)
  assert_eq(marked_char(110, 1), -1)
  assert_eq(marked_char(110, 2), 0x144)
  assert_eq(marked_char(110, 3), 0x148)
  assert_eq(marked_char(110, 4), 0x1F9)
  assert_eq(marked_char(109, 2), 0x1E3F)
  assert_eq(marked_char(109, 1), -1)
  assert_eq(marked_char(234, 2), 0x1EBF)
  assert_eq(marked_char(234, 4), 0x1EC1)
  assert_eq(marked_char(234, 1), -1)
  assert_eq(marked_char(120, 1), -1)
  assert_eq(combining_tone(1), 0x304)
  assert_eq(combining_tone(2), 0x301)
  assert_eq(combining_tone(3), 0x30C)
  assert_eq(combining_tone(4), 0x300)
}

///|
test "render_tone" {
  assert_eq(render_tone("hao", 0), "hao")
  assert_eq(render_tone("hao", 3), "hǎo")
  assert_eq(render_tone("a", 1), "ā")
  assert_eq(render_tone("lü", 4), "lǜ")
  assert_eq(render_tone("lüe", 4), "lüè")
  assert_eq(render_tone("n", 1), "n" + combining(1))
  assert_eq(render_tone("n", 2), "ń")
  assert_eq(render_tone("n", 3), "ň")
  assert_eq(render_tone("n", 4), "ǹ")
  assert_eq(render_tone("m", 1), "m" + combining(1))
  assert_eq(render_tone("m", 2), "ḿ")
  assert_eq(render_tone("m", 3), "m" + combining(3))
  assert_eq(render_tone("m", 4), "m" + combining(4))
  assert_eq(render_tone("ê", 1), "ê" + combining(1))
  assert_eq(render_tone("ê", 2), "ế")
  assert_eq(render_tone("ê", 3), "ê" + combining(3))
  assert_eq(render_tone("ê", 4), "ề")
}

///|
test "plain_to_v" {
  assert_eq(plain_to_v("lü"), "lv")
  assert_eq(plain_to_v("lüe"), "lve")
  assert_eq(plain_to_v("nü"), "nv")
  assert_eq(plain_to_v("hao"), "hao")
  assert_eq(plain_to_v(""), "")
}

///|
test "runtime state is built once and complete" {
  let st = get_state()
  assert_eq(st.syl_tone.length(), SYLLABLE_READING_COUNT)
  assert_eq(st.syl_plain.length(), SYLLABLE_READING_COUNT)
  assert_eq(st.syl_plain_v.length(), SYLLABLE_READING_COUNT)
  assert_eq(st.syl_num.length(), SYLLABLE_READING_COUNT)
  assert_eq(st.syl_num_v.length(), SYLLABLE_READING_COUNT)
  assert_eq(st.syl_first.length(), SYLLABLE_READING_COUNT)
  assert_true(st.chars.length() >= POLY_ENTRIES_POS)
  assert_true(st.phrases.length() >= PHRASE_EXTRA_LIST_POS)
  let st2 = get_state()
  assert_eq(st2.chars.length(), st.chars.length())
  assert_eq(st2.syl_tone[0], st.syl_tone[0])
  // Spot-check pre-rendered tables for the default reading of 中.
  let rid = lookup_reading(st, '中'.to_int())
  assert_true(rid >= 0)
  assert_eq(st.syl_tone[rid], "zhōng")
  assert_eq(st.syl_plain[rid], "zhong")
  assert_eq(st.syl_num[rid], "zhong1")
  assert_eq(st.syl_first[rid], "z")
  // The SIMD path stores every syllable in a 16-byte block (and in a
  // separator-prefixed 16-byte block), so the longest rendering must fit in
  // at most 7 UTF-16 code units.
  for
    tbl in [
      st.syl_tone,
      st.syl_plain,
      st.syl_plain_v,
      st.syl_num,
      st.syl_num_v,
      st.syl_first,
    ] {
    for s in tbl {
      assert_true(s.length() <= 7)
    }
  }
}

///|
test "dense and sparse lookup" {
  let st = get_state()
  // Dense block boundaries.
  assert_true(lookup_reading(st, 0x3400) >= 0)
  assert_true(lookup_reading(st, 0x4E2D) >= 0)
  assert_true(lookup_reading(st, 0x9FFF) >= 0)
  // Sparse blocks: U+3007, U+20000.
  assert_true(lookup_reading(st, 0x3007) >= 0)
  assert_true(lookup_reading(st, 0x20000) >= 0)
  // Missing code points and out-of-range buckets.
  assert_eq(lookup_value(st, 0x0041), EMPTY_VALUE)
  assert_eq(lookup_value(st, 0x3040), EMPTY_VALUE)
  assert_eq(lookup_value(st, 0x10FFFF), EMPTY_VALUE)
  assert_eq(lookup_reading(st, 0x10FFFF), -1)
  // Sparse binary search helper directly.
  assert_eq(sparse_lookup(st.chars, 0x0041), EMPTY_VALUE)
  assert_eq(sparse_lookup(st.chars, 0x32400), EMPTY_VALUE)
  assert_true(sparse_lookup(st.chars, 0x3007) != EMPTY_VALUE)
  // Polyphony flag.
  assert_true(has_extra_readings(lookup_value(st, '中'.to_int())))
  assert_false(has_extra_readings(lookup_value(st, '安'.to_int())))
  let extras : Array[Int32] = []
  collect_extra_readings(st, '重'.to_int(), extras)
  assert_eq(extras.length(), 2)
  assert_eq(st.syl_tone[extras[0]], "chóng")
  assert_eq(st.syl_tone[extras[1]], "tóng")
  // Out-of-range code points are ignored.
  let none : Array[Int32] = []
  collect_extra_readings(st, 0x0041, none)
  collect_extra_readings(st, 0x10FFFF, none)
  assert_eq(none.length(), 0)
}

///|
test "phrase matching internals" {
  let st = get_state()
  let pb = st.phrases
  let text = "一不小心"
  let p = match_phrase(st, text, 0, text.length())
  assert_true(p >= 0)
  assert_eq(phrase_len(pb, p), 4)
  assert_true(is_phrase_prefix(pb, p, text, 0, text.length()))
  assert_false(is_phrase_prefix(pb, p, "一不x心", 0, text.length()))
  assert_eq(match_phrase(st, text, text.length() - 1, text.length()), -1)
  assert_eq(match_phrase(st, "重a", 0, 3), -1)
  // A phrase is found for its full text, and also when followed by more text.
  let cq = "重庆"
  let pcq = match_phrase(st, cq, 0, cq.length())
  assert_eq(phrase_len(pb, pcq), 2)
  assert_eq(match_phrase(st, "重庆银行", 0, 4), pcq)
  // 银行 and 行长 are two separate phrases.
  let bank = "银行行长"
  let p1 = match_phrase(st, bank, 0, bank.length())
  let p2 = match_phrase(st, bank, 2, bank.length())
  assert_eq(phrase_len(pb, p1), 2)
  assert_eq(phrase_len(pb, p2), 2)
  // A Han character without a phrase returns -1.
  assert_eq(match_phrase(st, "安", 0, 1), -1)
  assert_eq(match_phrase(st, "安好", 0, 2), -1)
}

///|
test "option table selection" {
  let st = get_state()
  assert_eq(select_table(st, Options::new()), st.syl_tone)
  assert_eq(select_table(st, Options::new(tone=NoTone)), st.syl_plain)
  assert_eq(select_table(st, Options::new(tone=NoTone, v=true)), st.syl_plain_v)
  assert_eq(select_table(st, Options::new(tone=ToneNumber)), st.syl_num)
  assert_eq(
    select_table(st, Options::new(tone=ToneNumber, v=true)),
    st.syl_num_v,
  )
  assert_eq(select_table(st, Options::new(pattern=FirstLetter)), st.syl_first)
}

///|
test "ascii alphanumeric helper" {
  assert_true(is_ascii_alnum(48))
  assert_true(is_ascii_alnum(57))
  assert_true(is_ascii_alnum(65))
  assert_true(is_ascii_alnum(90))
  assert_true(is_ascii_alnum(97))
  assert_true(is_ascii_alnum(122))
  assert_false(is_ascii_alnum(47))
  assert_false(is_ascii_alnum(58))
  assert_false(is_ascii_alnum(64))
  assert_false(is_ascii_alnum(91))
  assert_false(is_ascii_alnum(32))
  assert_false(is_ascii_alnum(0x4E2D))
}
