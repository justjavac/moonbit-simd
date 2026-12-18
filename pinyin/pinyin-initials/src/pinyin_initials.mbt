///|
/// # Pinyin Initials
///
/// `@pinyin_initials` maps Chinese characters to their pinyin initial
/// (`'a'..'z'`) using a compact base64 lookup table.
///
/// The table covers the 3,752 GB2312 level-1 characters present in
/// `mozillazg/pinyin-data` (`kMandarin_8105.txt`) plus 65 curated exceptions,
/// for 3,817 entries in total.  Characters that are not in the table return
/// `None`; the library never guesses an initial.
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin_initials.first_letter('安'), Some('a'))
///   assert_eq(@pinyin_initials.first_letter('装'), Some('z'))
///   assert_eq(@pinyin_initials.first_letters("安装"), "az")
///   assert_eq(@pinyin_initials.is_han('中'), true)
/// }
/// ```

///|
/// Number of symbols in the 23-letter alphabet `abcdefghjklmnopqrstwxyz`:
/// `a..z` without `i`, `u` and `v`, which are never pinyin initials.
const LETTER_COUNT : Int32 = 23

///|
/// High byte of the first bucket (U+4E00).
const BUCKET_BASE : Int32 = 0x4E

///|
/// Number of buckets covered by one coarse offset (2^3 = 8).
const COARSE_SHIFT : Int32 = 3

///|
/// Bytes of coarse offsets: 11 big-endian 16-bit payload offsets, one for
/// buckets 0, 8, 16, ..., 80.
const COARSE_SIZE : Int32 = 22

///|
/// Bytes of bucket header: coarse offsets followed by two bytes
/// `[byte_len, first_low]` per bucket (22 + 82 * 2 = 186).
const HEADER_SIZE : Int32 = 186

///|
/// Codes `0..229` are direct `(delta, letter)` pairs (10 delta classes of 23
/// letters), codes `230..252` are escapes that carry a letter and are
/// followed by a LEB128 delta varint.
const ESCAPE_BASE : Int32 = 230

///|
/// Returns whether `c` is a Han character in the basic CJK unified ideograph
/// block (U+4E00..U+9FFF) or in CJK extension A (U+3400..U+4DBF).
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin_initials.is_han('中'), true)
///   assert_eq(@pinyin_initials.is_han('\u{3400}'), true)
///   assert_eq(@pinyin_initials.is_han('a'), false)
///   assert_eq(@pinyin_initials.is_han('，'), false)
/// }
/// ```
pub fn is_han(c : Char) -> Bool {
  let cp = c.to_int()
  (cp >= 0x4E00 && cp <= 0x9FFF) || (cp >= 0x3400 && cp <= 0x4DBF)
}

///|
/// Decode one base64 ASCII code unit to its 6-bit value (`-1` if invalid).
fn b64_value(code : Int32) -> Int32 {
  if code >= 65 && code <= 90 {
    code - 65 // A-Z
  } else if code >= 97 && code <= 122 {
    code - 71 // a-z
  } else if code >= 48 && code <= 57 {
    code + 4 // 0-9
  } else if code == 43 {
    62 // +
  } else if code == 47 {
    63 // /
  } else {
    -1
  }
}

///|
/// Read the byte at `index` of the base64-decoded table without decoding the
/// whole table.
///
/// `TABLE` is a `const`, and the JS backend inlines a `const` string at every
/// reference; binding it to a local first keeps a single copy of the base64
/// literal in the generated JS.
fn table_byte(index : Int32) -> Int32 {
  let t = TABLE
  let group = index / 3 * 4
  let offset = index % 3
  let v0 = b64_value(t.unsafe_get(group).to_int())
  let v1 = b64_value(t.unsafe_get(group + 1).to_int())
  if offset == 0 {
    (v0 << 2) | (v1 >> 4)
  } else {
    let v2 = b64_value(t.unsafe_get(group + 2).to_int())
    if offset == 1 {
      ((v1 & 15) << 4) | (v2 >> 2)
    } else {
      let v3 = b64_value(t.unsafe_get(group + 3).to_int())
      ((v2 & 3) << 6) | v3
    }
  }
}

///|
/// Convert a letter index (`0..22`) back to its character.
fn letter_at(index : Int32) -> Char {
  if index <= 7 {
    (97 + index).unsafe_to_char() // a..h
  } else if index <= 18 {
    (106 + index - 8).unsafe_to_char() // j..t
  } else {
    (119 + index - 19).unsafe_to_char() // w..z
  }
}

///|
/// Return the pinyin initial of `c` as a lowercase ASCII letter
/// (`'a'..'z'`), or `None` if `c` is not a Han character or is not present
/// in the table.
///
/// Only the 3,817 characters in the generated table resolve to `Some`;
/// extension A, rare characters and the three GB2312 level-1 characters
/// missing from the source data return `None` instead of guessing.
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin_initials.first_letter('中'), Some('z'))
///   assert_eq(@pinyin_initials.first_letter('浏'), Some('l'))
///   assert_eq(@pinyin_initials.first_letter('a'), None)
///   assert_eq(@pinyin_initials.first_letter('\u{3400}'), None)
/// }
/// ```
pub fn first_letter(c : Char) -> Char? {
  let cp = c.to_int()
  if cp < 0x4E00 || cp > 0x9FFF {
    return None
  }
  let bucket = (cp >> 8) - BUCKET_BASE
  let byte_len = table_byte(COARSE_SIZE + bucket * 2)
  if byte_len == 0 {
    return None
  }
  let first_low = table_byte(COARSE_SIZE + bucket * 2 + 1)
  let coarse_index = bucket >> COARSE_SHIFT
  let coarse_pos = (table_byte(coarse_index * 2) << 8) |
    table_byte(coarse_index * 2 + 1)
  let mut pos = HEADER_SIZE + coarse_pos
  for i in (coarse_index << COARSE_SHIFT)..<bucket {
    pos += table_byte(COARSE_SIZE + i * 2)
  }
  let end = pos + byte_len
  let mut cur = ((BUCKET_BASE + bucket) << 8) | first_low
  let mut code = table_byte(pos)
  pos += 1
  // The first character of a bucket stores only its letter index.
  if cur == cp {
    return Some(letter_at(code))
  }
  if cur > cp {
    return None
  }
  while pos < end {
    code = table_byte(pos)
    pos += 1
    let mut delta = 0
    if code < ESCAPE_BASE {
      delta = code / LETTER_COUNT + 1
      code = code % LETTER_COUNT
    } else {
      code = code - ESCAPE_BASE
      let mut shift = 0
      while true {
        let b = table_byte(pos)
        pos += 1
        delta = delta | ((b & 0x7F) << shift)
        if b < 128 {
          break
        }
        shift += 7
      }
    }
    cur += delta
    if cur == cp {
      return Some(letter_at(code))
    }
    if cur > cp {
      return None
    }
  }
  None
}

///|
/// Replace every Han character with a known pinyin initial by its lowercase
/// initial; all other characters are kept unchanged.
///
/// Non-Han characters (ASCII, punctuation, digits, emoji, ...) and Han
/// characters that are not in the table pass through unchanged, so the result
/// always has the same number of characters as the input.
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin_initials.first_letters("安装"), "az")
///   assert_eq(@pinyin_initials.first_letters("渲染浏览器"), "xrllq")
///   assert_eq(
///     @pinyin_initials.first_letters("安装 MoonBit 0.1！"),
///     "az MoonBit 0.1！",
///   )
///   assert_eq(@pinyin_initials.first_letters(""), "")
/// }
/// ```
pub fn first_letters(s : String) -> String {
  let out = StringBuilder(capacity=s.length())
  for c in s {
    match first_letter(c) {
      Some(letter) => out.write_char(letter)
      None => out.write_char(c)
    }
  }
  out.to_string()
}
