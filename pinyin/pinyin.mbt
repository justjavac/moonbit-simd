///|
/// # Pinyin
///
/// `@pinyin` converts Chinese text to Hanyu Pinyin with tone marks, tone
/// numbers or without tones, and extracts pinyin initials.
///
/// The character table covers every code point in
/// [mozillazg/pinyin-data](https://github.com/mozillazg/pinyin-data)
/// v0.16.2 (44,440 code points, 55,994 readings) and the phrase table is
/// derived from
/// [mozillazg/phrase-pinyin-data](https://github.com/mozillazg/phrase-pinyin-data)
/// v0.20.1 (47,152 phrases, compressed to 9,173 disambiguation entries).
///
/// Lookup is O(1) per character: a dense 16-bit table for U+3400..U+9FFF,
/// bucketed sparse tables for the remaining blocks, and a bigram hash plus
/// length-ordered scan for phrase longest-match.  Tables are stored as
/// base64 `const` strings and decoded once on first use.
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin.pinyin("你好，世界"), "nǐ hǎo，shì jiè")
///   assert_eq(@pinyin.pinyin_plain("中国"), "zhong guo")
///   assert_eq(@pinyin.pinyin_number("拼音"), "pin1 yin1")
///   assert_eq(@pinyin.pinyin_initials("汉字"), "h z")
///   assert_eq(@pinyin.char_pinyin('重'), Some("zhòng"))
///   assert_eq(@pinyin.char_pinyins('重'), ["zhòng", "chóng", "tóng"])
/// }
/// ```

// ---------------------------------------------------------------------------
// Public types
// ---------------------------------------------------------------------------

///|
/// Tone rendering style.
#derive(Eq, Debug)
pub(all) enum ToneStyle {
  /// Tone marks: `hàn`.
  ToneMark
  /// Tone number suffix: `han4` (neutral tone is `0`).
  ToneNumber
  /// No tone: `han`.
  NoTone
}

///|
/// Output pattern.
#derive(Eq, Debug)
pub(all) enum Pattern {
  /// Full syllable: `hàn`.
  Full
  /// First letter of the syllable: `h`.
  FirstLetter
}

///|
/// Conversion options.
#derive(Eq, Debug)
pub struct Options {
  tone : ToneStyle
  pattern : Pattern
  separator : String
  v : Bool
  phrase : Bool
}

///|
/// Create conversion options.  All arguments are optional and labeled.
///
/// - `tone`: tone style, default `ToneMark`.
/// - `pattern`: output pattern, default `Full`.
/// - `separator`: string placed between adjacent syllables, default `" "`.
/// - `v`: when `true`, `ü` is written as `v` in `NoTone` and `ToneNumber`
///   output, default `false`.
/// - `phrase`: enable phrase-based polyphone disambiguation, default `true`.
pub fn Options::new(
  tone~ : ToneStyle = ToneMark,
  pattern~ : Pattern = Full,
  separator~ : String = " ",
  v~ : Bool = false,
  phrase~ : Bool = true,
) -> Options {
  { tone, pattern, separator, v, phrase, }
}

// ---------------------------------------------------------------------------
// Lazy state
// ---------------------------------------------------------------------------

///|
/// Decoded tables and rendered syllable strings, built once on first use.
priv struct State {
  syl_tone : Array[String]
  syl_plain : Array[String]
  syl_plain_v : Array[String]
  syl_num : Array[String]
  syl_num_v : Array[String]
  syl_first : Array[String]
  chars : Bytes
  phrases : Bytes
}

///|
let global_state : Ref[State?] = { val: None, }

///|
/// Return the decoded state, initializing it on first use.
fn get_state() -> State {
  match global_state.val {
    Some(st) => st
    None => {
      let st = build_state()
      global_state.val = Some(st)
      st
    }
  }
}

// ---------------------------------------------------------------------------
// Base64 decoding
// ---------------------------------------------------------------------------

///|
/// Decode one base64 ASCII code unit to its 6-bit value (`0` for padding).
fn b64_value(code : Int32) -> Int32 {
  if code >= 65 && code <= 90 {
    code - 65
  } else if code >= 97 && code <= 122 {
    code - 71
  } else if code >= 48 && code <= 57 {
    code + 4
  } else if code == 43 {
    62
  } else if code == 47 {
    63
  } else {
    0
  }
}

///|
/// Decode base64 chunks into bytes.  Every chunk except possibly the last
/// must have a length that is a multiple of 4.  `=` padding is accepted; the
/// decoded length is `(total_len / 4) * 3` bytes, so trailing padding bytes
/// are zero.
fn decode_base64(parts : Array[String]) -> Bytes {
  let mut total = 0
  for part in parts {
    total += part.length()
  }
  let out_len = total / 4 * 3
  let arr : FixedArray[Byte] = FixedArray::make(out_len, b'\x00')
  let mut o = 0
  for part in parts {
    let n = part.length()
    let mut i = 0
    while i + 3 < n {
      let v0 = b64_value(part.unsafe_get(i).to_int())
      let v1 = b64_value(part.unsafe_get(i + 1).to_int())
      let v2 = b64_value(part.unsafe_get(i + 2).to_int())
      let v3 = b64_value(part.unsafe_get(i + 3).to_int())
      let triple = (v0 << 18) | (v1 << 12) | (v2 << 6) | v3
      arr.unsafe_set(o, ((triple >> 16) & 0xFF).to_byte())
      arr.unsafe_set(o + 1, ((triple >> 8) & 0xFF).to_byte())
      arr.unsafe_set(o + 2, (triple & 0xFF).to_byte())
      i += 4
      o += 3
    }
  }
  arr.unsafe_reinterpret_as_bytes()
}

// ---------------------------------------------------------------------------
// Little-endian readers over decoded blobs
// ---------------------------------------------------------------------------

///|
/// Read a little-endian `u16` at byte offset `pos`.
#inline
fn read_u16(b : Bytes, pos : Int32) -> Int32 {
  b.unsafe_get(pos).to_int() | (b.unsafe_get(pos + 1).to_int() << 8)
}

// ---------------------------------------------------------------------------
// Syllable table
// ---------------------------------------------------------------------------

///|
/// Map a plain-syllable alphabet code to its character: `0..25` = `a..z`,
/// `26` = `ü`, `27` = `ê`.
fn plain_letter(code : Int32) -> Char {
  if code < 26 {
    (97 + code).unsafe_to_char()
  } else if code == 26 {
    'ü'
  } else {
    'ê'
  }
}

///|
/// Return the index of the vowel that carries the tone mark, or `-1`.
fn tone_index(plain : String) -> Int32 {
  let n = plain.length()
  // 1. a
  let mut i = 0
  while i < n {
    if plain.unsafe_get(i).to_int() == 97 {
      return i
    }
    i += 1
  }
  // 2. o or e
  i = 0
  while i < n {
    let c = plain.unsafe_get(i).to_int()
    if c == 111 || c == 101 {
      return i
    }
    i += 1
  }
  // 3. last i, u or ü
  i = n - 1
  while i >= 0 {
    let c = plain.unsafe_get(i).to_int()
    if c == 105 || c == 117 || c == 252 {
      return i
    }
    i -= 1
  }
  // 4. last n, m or ê
  i = n - 1
  while i >= 0 {
    let c = plain.unsafe_get(i).to_int()
    if c == 110 || c == 109 || c == 234 {
      return i
    }
    i -= 1
  }
  -1
}

///|
/// Return the tone-marked form of `base` at tone `tone` (`1..4`), or `-1`
/// when the mark is a combining character that must be appended separately.
fn marked_char(base : Int32, tone : Int32) -> Int32 {
  // a
  if base == 97 {
    return [0x101, 0xE1, 0x1CE, 0xE0][tone - 1]
  }
  // e
  if base == 101 {
    return [0x113, 0xE9, 0x11B, 0xE8][tone - 1]
  }
  // i
  if base == 105 {
    return [0x12B, 0xED, 0x1D0, 0xEC][tone - 1]
  }
  // o
  if base == 111 {
    return [0x14D, 0xF3, 0x1D2, 0xF2][tone - 1]
  }
  // u
  if base == 117 {
    return [0x16B, 0xFA, 0x1D4, 0xF9][tone - 1]
  }
  // ü
  if base == 252 {
    return [0x1D6, 0x1D8, 0x1DA, 0x1DC][tone - 1]
  }
  // n: tone 1 uses n + U+0304
  if base == 110 {
    if tone == 1 {
      return -1
    }
    return [0, 0x144, 0x148, 0x1F9][tone - 1]
  }
  // m: tone 2 is ḿ, other tones use m + combining mark
  if base == 109 {
    if tone == 2 {
      return 0x1E3F
    }
    return -1
  }
  // ê: tone 2 is ế, tone 4 is ề, tones 1 and 3 use ê + combining mark
  if base == 234 {
    if tone == 2 {
      return 0x1EBF
    }
    if tone == 4 {
      return 0x1EC1
    }
    return -1
  }
  -1
}

///|
/// Return the combining tone mark appended after `base` (U+0304, U+0301,
/// U+030C or U+0300).
fn combining_tone(tone : Int32) -> Int32 {
  if tone == 1 {
    0x304
  } else if tone == 2 {
    0x301
  } else if tone == 3 {
    0x30C
  } else {
    0x300
  }
}

///|
/// Render `plain` with the given tone into a fresh string.
fn render_tone(plain : String, tone : Int32) -> String {
  if tone == 0 {
    return plain
  }
  let idx = tone_index(plain)
  let n = plain.length()
  let sb = StringBuilder(capacity=n + 2)
  let mut i = 0
  while i < n {
    if i == idx {
      let base = plain.unsafe_get(i).to_int()
      let marked = marked_char(base, tone)
      if marked >= 0 {
        sb.write_char(marked.unsafe_to_char())
      } else {
        sb.write_char(base.unsafe_to_char())
        sb.write_char(combining_tone(tone).unsafe_to_char())
      }
    } else {
      sb.write_char(plain.unsafe_get(i).to_int().unsafe_to_char())
    }
    i += 1
  }
  sb.to_string()
}

///|
/// Replace `ü` with `v` in a plain syllable (no-op when absent).
fn plain_to_v(plain : String) -> String {
  let mut has_u = false
  for i in 0..<plain.length() {
    if plain.unsafe_get(i).to_int() == 252 {
      has_u = true
      break
    }
  }
  if !has_u {
    return plain
  }
  let n = plain.length()
  let sb = StringBuilder(capacity=n)
  for i in 0..<n {
    let c = plain.unsafe_get(i).to_int()
    if c == 252 {
      sb.write_char('v')
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
/// Build all runtime tables from the generated base64 blobs.
fn build_state() -> State {
  // ---- syllables ----
  let sb = decode_base64(syllable_blob_parts)
  let plain_arr : Array[String] = Array(capacity=SYLLABLE_PLAIN_COUNT)
  let mut pos = 0
  for _ in 0..<SYLLABLE_PLAIN_COUNT {
    let len = sb.unsafe_get(pos).to_int()
    pos += 1
    let str_sb = StringBuilder(capacity=len)
    for _ in 0..<len {
      str_sb.write_char(plain_letter(sb.unsafe_get(pos).to_int()))
      pos += 1
    }
    plain_arr.push(str_sb.to_string())
  }
  let plain_v_arr : Array[String] = Array(capacity=SYLLABLE_PLAIN_COUNT)
  for p in plain_arr {
    plain_v_arr.push(plain_to_v(p))
  }
  let syl_tone : Array[String] = Array(capacity=SYLLABLE_READING_COUNT)
  let syl_plain : Array[String] = Array(capacity=SYLLABLE_READING_COUNT)
  let syl_plain_v : Array[String] = Array(capacity=SYLLABLE_READING_COUNT)
  let syl_num : Array[String] = Array(capacity=SYLLABLE_READING_COUNT)
  let syl_num_v : Array[String] = Array(capacity=SYLLABLE_READING_COUNT)
  let syl_first : Array[String] = Array(capacity=SYLLABLE_READING_COUNT)
  let mut rpos = SYLLABLE_READINGS_POS
  for _ in 0..<SYLLABLE_READING_COUNT {
    let v = read_u16(sb, rpos)
    rpos += 2
    let pid = v & 0x1FF
    let tone = v >> 9
    let plain = plain_arr[pid]
    let plain_v = plain_v_arr[pid]
    syl_tone.push(render_tone(plain, tone))
    syl_plain.push(plain)
    syl_plain_v.push(plain_v)
    let digit = (48 + tone).unsafe_to_char()
    syl_num.push(plain + digit.to_string())
    if plain_v == plain {
      syl_num_v.push(syl_num[syl_num.length() - 1])
    } else {
      syl_num_v.push(plain_v + digit.to_string())
    }
    syl_first.push(plain[0:1].to_owned())
  }
  // ---- characters and phrases ----
  let chars = decode_base64(char_blob_parts)
  let phrases = decode_base64(phrase_blob_parts)
  {
    syl_tone,
    syl_plain,
    syl_plain_v,
    syl_num,
    syl_num_v,
    syl_first,
    chars,
    phrases,
  }
}

// ---------------------------------------------------------------------------
// Single-character lookup
// ---------------------------------------------------------------------------

///|
/// Read the raw table value for code point `cp`: the default reading id in
/// bits 0..14, the polyphonic flag in bit 15, or `EMPTY_VALUE` when absent.
fn lookup_value(st : State, cp : Int32) -> Int32 {
  let cb = st.chars
  if cp >= DENSE_LO && cp <= DENSE_HI {
    let off = (cp - DENSE_LO) * 2
    cb.unsafe_get(off).to_int() | (cb.unsafe_get(off + 1).to_int() << 8)
  } else {
    sparse_lookup(cb, cp)
  }
}

///|
/// Look up `cp` in the bucketed sparse table.
fn sparse_lookup(cb : Bytes, cp : Int32) -> Int32 {
  let bucket = (cp >> 8) - SPARSE_BUCKET_BASE
  if bucket < 0 || bucket >= SPARSE_BUCKET_COUNT {
    return EMPTY_VALUE
  }
  let low = cp & 0xFF
  let off_pos = SPARSE_OFFSETS_POS + bucket * 2
  let mut lo = read_u16(cb, off_pos)
  let mut hi = read_u16(cb, off_pos + 2)
  while lo < hi {
    let mid = (lo + hi) >> 1
    let e = SPARSE_ENTRIES_POS + mid * 3
    let e_low = cb.unsafe_get(e).to_int()
    if e_low < low {
      lo = mid + 1
    } else if e_low > low {
      hi = mid
    } else {
      return cb.unsafe_get(e + 1).to_int() |
        (cb.unsafe_get(e + 2).to_int() << 8)
    }
  }
  EMPTY_VALUE
}

///|
/// Look up the default reading ID of code point `cp`, or `-1` when the code
/// point has no reading.
#inline
fn lookup_reading(st : State, cp : Int32) -> Int32 {
  let v = lookup_value(st, cp)
  if v == EMPTY_VALUE {
    -1
  } else {
    v & 0x7FFF
  }
}

///|
/// Whether `v` (a dense or sparse table value) marks a polyphonic character.
#inline
fn has_extra_readings(v : Int32) -> Bool {
  (v & 0x8000) != 0
}

///|
/// Collect the extra reading IDs of a polyphonic character into `out`.
fn collect_extra_readings(st : State, cp : Int32, out : Array[Int32]) -> Unit {
  let cb = st.chars
  let bucket = (cp >> 8) - SPARSE_BUCKET_BASE
  if bucket < 0 || bucket >= SPARSE_BUCKET_COUNT {
    return
  }
  let low = cp & 0xFF
  let off_pos = POLY_OFFSETS_POS + bucket * 2
  let mut p = read_u16(cb, off_pos)
  let end = read_u16(cb, off_pos + 2)
  let base = POLY_ENTRIES_POS
  while p < end {
    let e_low = cb.unsafe_get(base + p).to_int()
    let count = cb.unsafe_get(base + p + 1).to_int()
    if e_low == low {
      let mut q = base + p + 2
      for _ in 0..<count {
        out.push(read_u16(cb, q))
        q += 2
      }
      return
    }
    p += 2 + count * 2
  }
}

// ---------------------------------------------------------------------------
// Phrase lookup
// ---------------------------------------------------------------------------

///|
/// Number of characters in phrase `p`.
#inline
fn phrase_len(pb : Bytes, p : Int32) -> Int32 {
  read_u16(pb, PHRASE_OFFSETS_POS + (p + 1) * 2) -
  read_u16(pb, PHRASE_OFFSETS_POS + p * 2)
}

///|
/// Whether phrase `p` is a prefix of `text[i..n]`.
fn is_phrase_prefix(
  pb : Bytes,
  p : Int32,
  text : String,
  i : Int32,
  n : Int32,
) -> Bool {
  let start = read_u16(pb, PHRASE_OFFSETS_POS + p * 2)
  let len = read_u16(pb, PHRASE_OFFSETS_POS + (p + 1) * 2) - start
  if i + len > n {
    return false
  }
  let chars_pos = PHRASE_CHARS_POS + start * 2
  for j in 0..<len {
    if read_u16(pb, chars_pos + j * 2) != text.unsafe_get(i + j).to_int() {
      return false
    }
  }
  true
}

///|
/// Return the index of the longest stored phrase matching `text[i..n]`, or
/// `-1` when no phrase matches.
///
/// Phrases are grouped by their first two characters (bigram hash) and
/// ordered by length descending inside each group, so the first matching
/// phrase is the longest one.
fn match_phrase(st : State, text : String, i : Int32, n : Int32) -> Int32 {
  if i + 1 >= n {
    return -1
  }
  let pb = st.phrases
  let c0 = text.unsafe_get(i).to_int()
  let c1 = text.unsafe_get(i + 1).to_int()
  if c1 < 0x4E00 || c1 > 0x9FFF {
    return -1
  }
  let k = (c0 - 0x4E00) * 33 + (c1 - 0x4E00)
  let mut slot = ((k * PHRASE_HASH_MULT) >> PHRASE_HASH_SHIFT) &
    (PHRASE_HASH_SLOTS - 1)
  let mut gid = -1
  while true {
    let v = read_u16(pb, slot * 2)
    if v == 0 {
      break
    }
    let g = v - 1
    let g_start = read_u16(pb, PHRASE_GROUP_STARTS_POS + g * 2)
    let first_off = read_u16(pb, PHRASE_OFFSETS_POS + g_start * 2)
    if read_u16(pb, PHRASE_CHARS_POS + first_off * 2) == c0 &&
      read_u16(pb, PHRASE_CHARS_POS + (first_off + 1) * 2) == c1 {
      gid = g
      break
    }
    slot = (slot + 1) & (PHRASE_HASH_SLOTS - 1)
  }
  if gid < 0 {
    return -1
  }
  let g_start = read_u16(pb, PHRASE_GROUP_STARTS_POS + gid * 2)
  let g_end = read_u16(pb, PHRASE_GROUP_STARTS_POS + (gid + 1) * 2)
  for p in g_start..<g_end {
    if is_phrase_prefix(pb, p, text, i, n) {
      return p
    }
  }
  -1
}

///|
/// Locate the range of extra overrides for phrase `p` inside the extra list.
fn extra_range(pb : Bytes, p : Int32) -> (Int32, Int32) {
  let mut lo = 0
  let mut hi = PHRASE_EXTRA_COUNT
  while lo < hi {
    let mid = (lo + hi) >> 1
    let key = read_u16(pb, PHRASE_EXTRA_KEYS_POS + mid * 2)
    if key < p {
      lo = mid + 1
    } else if key > p {
      hi = mid
    } else {
      return (
        read_u16(pb, PHRASE_EXTRA_STARTS_POS + mid * 2),
        read_u16(pb, PHRASE_EXTRA_STARTS_POS + (mid + 1) * 2),
      )
    }
  }
  (0, 0)
}

///|
/// Return the overridden reading ID for character `j` of phrase `p`, or `-1`
/// when position `j` uses the character's default reading.
fn phrase_override(
  pb : Bytes,
  j : Int32,
  opos : Int32,
  orid : Int32,
  extra_start : Int32,
  extra_end : Int32,
) -> Int32 {
  if j == opos {
    return orid
  }
  let mut q = extra_start
  while q < extra_end {
    let ev = read_u16(pb, PHRASE_EXTRA_LIST_POS + q * 2)
    if ((ev >> 11) & 0xF) == j {
      return ev & 0x7FF
    }
    q += 1
  }
  -1
}

// ---------------------------------------------------------------------------
// Conversion
// ---------------------------------------------------------------------------

///|
/// Select the syllable string table matching the options.
fn select_table(st : State, opts : Options) -> Array[String] {
  if opts.pattern == FirstLetter {
    st.syl_first
  } else if opts.tone == ToneMark {
    st.syl_tone
  } else if opts.tone == ToneNumber {
    if opts.v {
      st.syl_num_v
    } else {
      st.syl_num
    }
  } else if opts.v {
    st.syl_plain_v
  } else {
    st.syl_plain
  }
}

///|
/// Write one syllable, inserting the separator when the previous output was
/// a syllable or an ASCII alphanumeric run.
#cfg(any(target="js", target="wasm-gc"))
#inline
fn emit_syllable(
  out : StringBuilder,
  tbl : Array[String],
  sep : String,
  rid : Int32,
  prev : Int32,
) -> Int32 {
  if prev != 0 {
    out.write_string(sep)
  }
  out.write_string(tbl[rid])
  1
}

///|
/// Whether `c` is an ASCII alphanumeric code unit.
#inline
fn is_ascii_alnum(c : Int32) -> Bool {
  (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
}

///|
/// Emit all syllables of a matched phrase and return the new previous-kind
/// marker.
#cfg(any(target="js", target="wasm-gc"))
fn emit_phrase(
  st : State,
  out : StringBuilder,
  tbl : Array[String],
  sep : String,
  text : String,
  i : Int32,
  p : Int32,
  prev : Int32,
) -> Int32 {
  let pb = st.phrases
  let len = phrase_len(pb, p)
  let v = read_u16(pb, PHRASE_PRIMARY_POS + p * 2)
  let opos = (v >> 11) & 0xF
  let orid = v & 0x7FF
  let extra = (v & 0x8000) != 0
  let (extra_start, extra_end) = if extra { extra_range(pb, p) } else { (0, 0) }
  let mut prev_kind = prev
  for j in 0..<len {
    let mut rid = phrase_override(pb, j, opos, orid, extra_start, extra_end)
    if rid < 0 {
      rid = lookup_reading(st, text.unsafe_get(i + j).to_int())
    }
    prev_kind = emit_syllable(out, tbl, sep, rid, prev_kind)
  }
  prev_kind
}

///|
/// Convert `text` to pinyin according to `options`.
///
/// Han characters become syllables; other characters are copied unchanged.
/// `separator` is inserted between adjacent syllables, and between a syllable
/// and an adjacent ASCII alphanumeric run.  Punctuation and whitespace are
/// copied verbatim and reset the adjacency.
#cfg(any(target="js", target="wasm-gc"))
pub fn pinyin_with(text : String, options : Options) -> String {
  let n = text.length()
  if n == 0 {
    return ""
  }
  let st = get_state()
  let tbl = select_table(st, options)
  let sep = options.separator
  let use_phrase = options.phrase
  let out = StringBuilder(capacity=n * 5)
  let mut i = 0
  let mut prev = 0
  while i < n {
    let code = text.unsafe_get(i).to_int()
    if code < 0x80 {
      if is_ascii_alnum(code) {
        if prev == 1 {
          out.write_string(sep)
        }
        out.write_char(code.unsafe_to_char())
        prev = 2
      } else {
        out.write_char(code.unsafe_to_char())
        prev = 0
      }
      i += 1
      continue
    }
    // Decode a possible surrogate pair.
    let mut cp = code
    let mut step = 1
    if code >= 0xD800 && code <= 0xDBFF && i + 1 < n {
      let lo = text.unsafe_get(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        cp = 0x10000 + ((code - 0xD800) << 10) + (lo - 0xDC00)
        step = 2
      }
    }
    if cp >= 0x4E00 && cp <= 0x9FFF && use_phrase {
      let p = match_phrase(st, text, i, n)
      if p >= 0 {
        prev = emit_phrase(st, out, tbl, sep, text, i, p, prev)
        i += phrase_len(st.phrases, p)
        continue
      }
    }
    let rid = lookup_reading(st, cp)
    if rid >= 0 {
      prev = emit_syllable(out, tbl, sep, rid, prev)
    } else if step == 2 {
      out.write_stringview(text[i:i + 2])
      prev = 0
    } else if code >= 0xD800 && code <= 0xDFFF {
      // Unpaired surrogate: copy the code unit unchanged.
      out.write_stringview(text[i:i + 1])
      prev = 0
    } else {
      out.write_char(cp.unsafe_to_char())
      prev = 0
    }
    i += step
  }
  out.to_string()
}

///|
/// Convert `text` to tone-marked pinyin separated by spaces.
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin.pinyin("重庆"), "chóng qìng")
///   assert_eq(@pinyin.pinyin("你好，世界"), "nǐ hǎo，shì jiè")
///   assert_eq(@pinyin.pinyin("Hello 世界"), "Hello shì jiè")
/// }
/// ```
pub fn pinyin(text : String) -> String {
  pinyin_with(text, Options::new())
}

///|
/// Convert `text` to pinyin without tone marks.
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin.pinyin_plain("中国"), "zhong guo")
/// }
/// ```
pub fn pinyin_plain(text : String) -> String {
  pinyin_with(text, Options::new(tone=NoTone))
}

///|
/// Convert `text` to pinyin with tone numbers (`0` for neutral tone).
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin.pinyin_number("拼音"), "pin1 yin1")
/// }
/// ```
pub fn pinyin_number(text : String) -> String {
  pinyin_with(text, Options::new(tone=ToneNumber))
}

///|
/// Return the first letter of each Han character's pinyin, separated by
/// spaces.
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin.pinyin_initials("汉字"), "h z")
///   assert_eq(
///     @pinyin.pinyin_with(
///       "汉字",
///       @pinyin.Options::new(pattern=FirstLetter, separator=""),
///     ),
///     "hz",
///   )
/// }
/// ```
pub fn pinyin_initials(text : String) -> String {
  pinyin_with(text, Options::new(pattern=FirstLetter))
}

///|
/// Convert `text` to an array with one element per character: Han characters
/// become syllables and other characters are kept unchanged.
pub fn pinyin_array(text : String) -> Array[String] {
  pinyin_array_with(text, Options::new())
}

///|
/// Convert `text` to an array with one element per character, honoring
/// `options`.
pub fn pinyin_array_with(text : String, options : Options) -> Array[String] {
  let out : Array[String] = []
  let n = text.length()
  if n == 0 {
    return out
  }
  let st = get_state()
  let tbl = select_table(st, options)
  let use_phrase = options.phrase
  let mut i = 0
  while i < n {
    let code = text.unsafe_get(i).to_int()
    let mut cp = code
    let mut step = 1
    if code >= 0xD800 && code <= 0xDBFF && i + 1 < n {
      let lo = text.unsafe_get(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        cp = 0x10000 + ((code - 0xD800) << 10) + (lo - 0xDC00)
        step = 2
      }
    }
    if cp >= 0x4E00 && cp <= 0x9FFF && use_phrase {
      let p = match_phrase(st, text, i, n)
      if p >= 0 {
        let pb = st.phrases
        let len = phrase_len(pb, p)
        let v = read_u16(pb, PHRASE_PRIMARY_POS + p * 2)
        let opos = (v >> 11) & 0xF
        let orid = v & 0x7FF
        let extra = (v & 0x8000) != 0
        let (extra_start, extra_end) = if extra {
          extra_range(pb, p)
        } else {
          (0, 0)
        }
        for j in 0..<len {
          let mut rid = phrase_override(
            pb, j, opos, orid, extra_start, extra_end,
          )
          if rid < 0 {
            rid = lookup_reading(st, text.unsafe_get(i + j).to_int())
          }
          out.push(tbl[rid])
        }
        i += len
        continue
      }
    }
    let rid = lookup_reading(st, cp)
    if rid >= 0 {
      out.push(tbl[rid])
    } else {
      out.push(text[i:i + step].to_owned())
    }
    i += step
  }
  out
}

// ---------------------------------------------------------------------------
// Single-character API
// ---------------------------------------------------------------------------

///|
/// Whether `c` is a Han character in a Unicode CJK block covered by this
/// package (including `〇`, U+3007).  Private-use code points are not Han
/// characters even when `pinyin-data` assigns them a reading.
pub fn is_han(c : Char) -> Bool {
  let cp = c.to_int()
  cp == 0x3007 ||
  (cp >= 0x3400 && cp <= 0x4DBF) ||
  (cp >= 0x4E00 && cp <= 0x9FFF) ||
  (cp >= 0xF900 && cp <= 0xFAFF) ||
  (cp >= 0x20000 && cp <= 0x2EBEF) ||
  (cp >= 0x2EBF0 && cp <= 0x2EE5F) ||
  (cp >= 0x2F800 && cp <= 0x2FA1F) ||
  (cp >= 0x30000 && cp <= 0x323AF)
}

///|
/// Return the default (most common) reading of `c` with tone marks, or
/// `None` when `c` has no reading.
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin.char_pinyin('中'), Some("zhōng"))
///   assert_eq(@pinyin.char_pinyin('a'), None)
/// }
/// ```
pub fn char_pinyin(c : Char) -> String? {
  let st = get_state()
  let rid = lookup_reading(st, c.to_int())
  if rid < 0 {
    None
  } else {
    Some(st.syl_tone[rid])
  }
}

///|
/// Return the default reading of `c` in the requested style, or `None` when
/// `c` has no reading.
pub fn char_pinyin_with(
  c : Char,
  tone~ : ToneStyle = ToneMark,
  v~ : Bool = false,
) -> String? {
  let st = get_state()
  let rid = lookup_reading(st, c.to_int())
  if rid < 0 {
    None
  } else if tone == ToneMark {
    Some(st.syl_tone[rid])
  } else if tone == ToneNumber {
    if v {
      Some(st.syl_num_v[rid])
    } else {
      Some(st.syl_num[rid])
    }
  } else if v {
    Some(st.syl_plain_v[rid])
  } else {
    Some(st.syl_plain[rid])
  }
}

///|
/// Return every reading of `c` with tone marks, most common first.  Returns
/// an empty array when `c` has no reading.
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin.char_pinyins('重'), ["zhòng", "chóng", "tóng"])
///   assert_eq(@pinyin.char_pinyins('a'), [])
/// }
/// ```
pub fn char_pinyins(c : Char) -> Array[String] {
  let out : Array[String] = []
  let st = get_state()
  let cp = c.to_int()
  let v = lookup_value(st, cp)
  if v == EMPTY_VALUE {
    return out
  }
  out.push(st.syl_tone[v & 0x7FFF])
  if has_extra_readings(v) {
    let extras : Array[Int32] = []
    collect_extra_readings(st, cp, extras)
    for rid in extras {
      out.push(st.syl_tone[rid])
    }
  }
  out
}

///|
/// Return the pinyin initial of `c` (a lowercase letter), or `None` when `c`
/// has no reading.
///
/// # Example
/// ```mbt check
/// test {
///   assert_eq(@pinyin.char_first_letter('中'), Some('z'))
///   assert_eq(@pinyin.char_first_letter('a'), None)
/// }
/// ```
pub fn char_first_letter(c : Char) -> Char? {
  let st = get_state()
  let rid = lookup_reading(st, c.to_int())
  if rid < 0 {
    None
  } else {
    Some(st.syl_first[rid].unsafe_get(0).to_int().unsafe_to_char())
  }
}

///|
/// Whether `c` has more than one reading.
pub fn is_polyphonic(c : Char) -> Bool {
  let st = get_state()
  let v = lookup_value(st, c.to_int())
  v != EMPTY_VALUE && has_extra_readings(v)
}
