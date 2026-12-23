///|
/// Precomputed non-ASCII multi-word match rows and open-address lookup tables.
priv struct MultiPm {
  /// Per-character match bitvectors laid out in rows of fixed stride, row 0 all zero.
  pm : FixedArray[UInt64]
  /// Open-address keys (`-1` marks an empty slot, never a `UInt16` code unit).
  keys : FixedArray[Int32]
  /// Element offset into `pm` for each hash slot (`0` for empty slots).
  rows : FixedArray[Int32]
  /// Bit mask `capacity - 1` for power-of-two table capacity.
  mask : Int32
  /// Right shift for Fibonacci hashing into `capacity` buckets.
  shift : Int32
}

///|
/// Computes power-of-two hash table `(mask, shift)` with load factor below 0.5.
fn table_params(m : Int32) -> (Int32, Int32) {
  guard m < 0x2000_0000 else { abort("levenshtein: input too long") }
  let mut cap = 16
  let mut log = 4
  while cap / 2 <= m {
    cap = cap << 1
    log = log + 1
  }
  (cap - 1, 32 - log)
}

///|
/// Finds the slot of `ch` or the first empty slot for `ch` by linear probing.
#inline
fn hash_slot(
  keys : FixedArray[Int32],
  mask : Int32,
  shift : Int32,
  ch : Int32,
) -> Int32 {
  let mut slot = ((ch.reinterpret_as_uint() * 40503U) >> shift).reinterpret_as_int() &
    mask
  let mut k = keys.unsafe_get(slot)
  while k != -1 && k != ch {
    slot = (slot + 1) & mask
    k = keys.unsafe_get(slot)
  }
  slot
}

///|
/// Checks whether all pattern code units are ASCII (`< 128`).
fn is_ascii_pattern(pat : StringView) -> Bool {
  let m = pat.length()
  for i in 0..<m {
    if pat.unsafe_get(i).to_int() >= 128 {
      return false
    }
  }
  true
}

///|
/// Counts matching leading code units up to `limit` on scalar loads.
fn common_prefix_scalar(a : StringView, b : StringView, limit : Int32) -> Int32 {
  let mut p = 0
  while p < limit && a.unsafe_get(p) == b.unsafe_get(p) {
    p += 1
  }
  p
}

///|
/// Counts matching trailing code units up to `min_len - p` after prefix `p`.
fn common_suffix_scalar(a : StringView, b : StringView, p : Int32) -> Int32 {
  let limit = a.length().min(b.length()) - p
  let la = a.length()
  let lb = b.length()
  let mut s = 0
  while s < limit && a.unsafe_get(la - 1 - s) == b.unsafe_get(lb - 1 - s) {
    s += 1
  }
  s
}

///|
/// Single-word ASCII Hyyrö (2003) Myers over `pat` (`m <= 64`) and `text`.
///
/// Uses a fixed 128-entry `UInt64` PM table (allocated once per call) and
/// tracks the score at pattern bit `m - 1`. Text code units `>= 128` have an
/// all-zero `PM` row. Returns the exact distance in `0..=max(m, n)`.
fn myers1_ascii(pat : StringView, text : StringView) -> Int32 {
  let pm = FixedArray::make(128, 0UL)
  let m = pat.length()
  for i in 0..<m {
    let c = pat.unsafe_get(i).to_int()
    if c < 128 {
      pm.unsafe_set(c, pm.unsafe_get(c) | (1UL << i))
    }
  }
  let mut vp = 0xFFFF_FFFF_FFFF_FFFFUL
  let mut vn = 0UL
  let mut dist = m
  let top = 1UL << (m - 1)
  let n = text.length()
  for j in 0..<n {
    let c = text.unsafe_get(j).to_int()
    let x = if c < 128 { pm.unsafe_get(c) } else { 0UL }
    let d0 = (((x & vp) + vp) ^ vp) | x | vn
    let hp = vn | (d0 | vp).lnot()
    let hn = d0 & vp
    dist = dist + ((hp & top) != 0UL).to_int() - ((hn & top) != 0UL).to_int()
    let hp_s = (hp << 1) | 1UL
    let hn_s = hn << 1
    vp = hn_s | (d0 | hp_s).lnot()
    vn = hp_s & d0
  }
  dist
}

///|
/// Single-word Hyyrö (2003) Myers with open-address PM table for non-ASCII patterns.
///
/// Handles arbitrary `UInt16` code units (including surrogates) without a
/// 65,536-entry table: `cap` is a power of two strictly greater than `2 * m`,
/// `vals` holds `PM` bitmasks for occupied slots and `0` for empty slots, so a
/// probe ending at an empty slot yields `0UL` without a separate miss branch.
fn myers1_hash(pat : StringView, text : StringView) -> Int32 {
  let m = pat.length()
  let (mask, shift) = table_params(m)
  let cap = mask + 1
  let keys = FixedArray::make(cap, -1)
  let vals = FixedArray::make(cap, 0UL)
  for i in 0..<m {
    let ch = pat.unsafe_get(i).to_int()
    let slot = hash_slot(keys, mask, shift, ch)
    keys.unsafe_set(slot, ch)
    vals.unsafe_set(slot, vals.unsafe_get(slot) | (1UL << i))
  }
  let mut vp = 0xFFFF_FFFF_FFFF_FFFFUL
  let mut vn = 0UL
  let mut dist = m
  let top = 1UL << (m - 1)
  let n = text.length()
  for j in 0..<n {
    let ch = text.unsafe_get(j).to_int()
    let x = vals.unsafe_get(hash_slot(keys, mask, shift, ch))
    let d0 = (((x & vp) + vp) ^ vp) | x | vn
    let hp = vn | (d0 | vp).lnot()
    let hn = d0 & vp
    dist = dist + ((hp & top) != 0UL).to_int() - ((hn & top) != 0UL).to_int()
    let hp_s = (hp << 1) | 1UL
    let hn_s = hn << 1
    vp = hn_s | (d0 | hp_s).lnot()
    vn = hp_s & d0
  }
  dist
}

///|
/// Builds multi-word ASCII `PM` rows of `stride` words (`129` rows; row 0 zero).
fn build_pm_multi_ascii(pat : StringView, stride : Int32) -> FixedArray[UInt64] {
  let m = pat.length()
  guard m < 0x1000_0000 else { abort("levenshtein: input too long") }
  let pm = FixedArray::make(129 * stride, 0UL)
  for i in 0..<m {
    let c = pat.unsafe_get(i).to_int()
    if c < 128 {
      let off = (c + 1) * stride + (i >> 6)
      pm.unsafe_set(off, pm.unsafe_get(off) | (1UL << (i & 63)))
    }
  }
  pm
}

///|
/// Builds multi-word `PM` rows at `rows[slot]` for distinct pattern code units.
fn build_pm_multi_hash(pat : StringView, stride : Int32) -> MultiPm {
  let m = pat.length()
  let (mask, shift) = table_params(m)
  let cap = mask + 1
  let keys = FixedArray::make(cap, -1)
  let rows = FixedArray::make(cap, 0)
  let mut next_off = stride
  for i in 0..<m {
    let ch = pat.unsafe_get(i).to_int()
    let slot = hash_slot(keys, mask, shift, ch)
    if keys.unsafe_get(slot) == -1 {
      guard next_off <= 0x3FFF_FFFF - stride else {
        abort("levenshtein: pattern match table exceeds Int32 capacity")
      }
      keys.unsafe_set(slot, ch)
      rows.unsafe_set(slot, next_off)
      next_off += stride
    }
  }
  let pm = FixedArray::make(next_off, 0UL)
  for i in 0..<m {
    let ch = pat.unsafe_get(i).to_int()
    let slot = hash_slot(keys, mask, shift, ch)
    let off = rows.unsafe_get(slot) + (i >> 6)
    pm.unsafe_set(off, pm.unsafe_get(off) | (1UL << (i & 63)))
  }
  { pm, keys, rows, mask, shift, }
}

///|
/// Computes the `pm` row start offset for each text code unit on ASCII rows.
fn build_rows_ascii(text : StringView, stride : Int32) -> FixedArray[Int32] {
  let n = text.length()
  let rb = FixedArray::make(n, 0)
  for j in 0..<n {
    let ch = text.unsafe_get(j).to_int()
    if ch < 128 {
      rb.unsafe_set(j, (ch + 1) * stride)
    }
  }
  rb
}

///|
/// Computes the `pm` row start offset for each text code unit via hash slots.
fn build_rows_multi_hash(mp : MultiPm, text : StringView) -> FixedArray[Int32] {
  let n = text.length()
  let rb = FixedArray::make(n, 0)
  for j in 0..<n {
    let ch = text.unsafe_get(j).to_int()
    let slot = hash_slot(mp.keys, mp.mask, mp.shift, ch)
    rb.unsafe_set(j, mp.rows.unsafe_get(slot))
  }
  rb
}

///|
/// Runs unbanded multi-word Myers over `UInt64` blocks using `rb` row offsets.
///
/// Pattern length `m >= 1` spans `words = ceil(m / 64)` words; every row in
/// `pm` (including miss row 0) holds at least `stride >= words` words and
/// `rb` entries are valid row starts. Distance is recovered from final-column
/// vertical deltas `n + popcnt(VP) - popcnt(VN)` over the low `m` bits.
fn myers_multi_scalar(
  pm : FixedArray[UInt64],
  stride : Int32,
  rb : FixedArray[Int32],
  m : Int32,
) -> Int32 {
  let words = (m + 63) >> 6
  let vp_arr = FixedArray::make(stride, 0xFFFF_FFFF_FFFF_FFFFUL)
  let vn_arr = FixedArray::make(stride, 0UL)
  let n = rb.length()
  for j in 0..<n {
    let row_base = rb.unsafe_get(j)
    let mut hp_c = 1UL
    let mut hn_c = 0UL
    // `w < words <= stride`, and every row in `pm` owns `stride` words starting
    // at `row_base`, so `row_base + w` is in bounds for all rows including row 0.
    for w in 0..<words {
      let idx = row_base + w
      let vp = vp_arr.unsafe_get(w)
      let vn = vn_arr.unsafe_get(w)
      let x = pm.unsafe_get(idx) | hn_c
      let d0 = (((x & vp) + vp) ^ vp) | x | vn
      let hp = vn | (d0 | vp).lnot()
      let hn = d0 & vp
      let hp_c_next = hp >> 63
      let hn_c_next = hn >> 63
      let hp_s = (hp << 1) | hp_c
      let hn_s = (hn << 1) | hn_c
      vp_arr.unsafe_set(w, hn_s | (d0 | hp_s).lnot())
      vn_arr.unsafe_set(w, hp_s & d0)
      hp_c = hp_c_next
      hn_c = hn_c_next
    }
  }
  let mut dist = n
  for w in 0..<words {
    let rem = m - w * 64
    let mask = if rem >= 64 {
      0xFFFF_FFFF_FFFF_FFFFUL
    } else {
      (1UL << rem) - 1UL
    }
    dist += (vp_arr.unsafe_get(w) & mask).popcnt() -
      (vn_arr.unsafe_get(w) & mask).popcnt()
  }
  dist
}

///|
/// Scalar multi-word dispatch entry used on all backends for `simd=false`.
fn multi_scalar_entry(pat : StringView, text : StringView) -> Int32 {
  let m = pat.length()
  let words = (m + 63) >> 6
  let stride = (words + 1) & 0x7FFF_FFFE
  if is_ascii_pattern(pat) {
    let pm = build_pm_multi_ascii(pat, stride)
    let rb = build_rows_ascii(text, stride)
    myers_multi_scalar(pm, stride, rb, m)
  } else {
    let mp = build_pm_multi_hash(pat, stride)
    let rb = build_rows_multi_hash(mp, text)
    myers_multi_scalar(mp.pm, stride, rb, m)
  }
}

///|
/// Extracts the 64-bit sliding band window of `PM` at bit offset `start_pos`.
///
/// Caller guarantees `-63 <= start_pos` and, when `start_pos >= 0`,
/// `(start_pos >> 6) < words`. `row_base` starts a row of `words` words in `pm`
/// (`stride = words`), so all indexed words lie inside that row. Shifts by
/// `-start_pos` (at most 62 when `k >= 1`) and `64 - word_pos` (only when
/// `word_pos != 0`) are always in `1..=63`.
#inline
fn small_band_x(
  pm : FixedArray[UInt64],
  row_base : Int32,
  words : Int32,
  start_pos : Int32,
) -> UInt64 {
  if start_pos < 0 {
    pm.unsafe_get(row_base) << -start_pos
  } else {
    let word = start_pos >> 6
    let word_pos = start_pos & 63
    let mut w = pm.unsafe_get(row_base + word) >> word_pos
    if word + 1 < words && word_pos != 0 {
      w = w | (pm.unsafe_get(row_base + word + 1) << (64 - word_pos))
    }
    w
  }
}

///|
/// Single-word banded Myers on ASCII `PM` rows; port of RapidFuzz `small_band`.
///
/// Requires `1 <= k <= 31`, `m > k`, `m >= text.length()`, and
/// `text.length() >= m - k`. Returns `Some(d)` with exact `d` when `d <= k`,
/// `None` otherwise (with early exit once `curr > 2 * k + n - m`).
fn small_band_ascii(pat : StringView, text : StringView, k : Int32) -> Int32? {
  let m = pat.length()
  let words = (m + 63) >> 6
  let pm = build_pm_multi_ascii(pat, words)
  let n = text.length()
  let mut vp = 0xFFFF_FFFF_FFFF_FFFFUL << (63 - k)
  let mut vn = 0UL
  let mut curr = k
  let diagonal_mask = 0x8000_0000_0000_0000UL
  let mut horizontal_mask = 0x4000_0000_0000_0000UL
  let break_score = 2 * k + n - m
  let phase1_end = m - k
  // `start_pos <= n - 1 + k - 63 < m` because `n <= m` and `k <= 31`, so
  // `word < words` whenever `start_pos >= 0`; `m >= n` also bounds row 0 and
  // every ASCII row (each owns `words` words in `pm`) to valid indices.
  for i in 0..<n {
    let ch = text.unsafe_get(i).to_int()
    let row_base = if ch < 128 { (ch + 1) * words } else { 0 }
    let x = small_band_x(pm, row_base, words, i + k + 1 - 64)
    let d0 = (((x & vp) + vp) ^ vp) | x | vn
    let hp = vn | (d0 | vp).lnot()
    let hn = d0 & vp
    if i < phase1_end {
      curr += ((d0 & diagonal_mask) == 0UL).to_int()
    } else {
      curr += ((hp & horizontal_mask) != 0UL).to_int() -
        ((hn & horizontal_mask) != 0UL).to_int()
      horizontal_mask = horizontal_mask >> 1
    }
    if curr > break_score {
      return None
    }
    let d0r = d0 >> 1
    vp = hn | (d0r | hp).lnot()
    vn = d0r & hp
  }
  if curr <= k {
    Some(curr)
  } else {
    None
  }
}

///|
/// Single-word banded Myers with hash `PM` rows for non-ASCII `pat` and `text`.
///
/// Same preconditions and exact-score contract as `small_band_ascii`.
fn small_band_hash(pat : StringView, text : StringView, k : Int32) -> Int32? {
  let m = pat.length()
  let words = (m + 63) >> 6
  let mp = build_pm_multi_hash(pat, words)
  let n = text.length()
  let mut vp = 0xFFFF_FFFF_FFFF_FFFFUL << (63 - k)
  let mut vn = 0UL
  let mut curr = k
  let diagonal_mask = 0x8000_0000_0000_0000UL
  let mut horizontal_mask = 0x4000_0000_0000_0000UL
  let break_score = 2 * k + n - m
  let phase1_end = m - k
  for i in 0..<n {
    let ch = text.unsafe_get(i).to_int()
    let slot = hash_slot(mp.keys, mp.mask, mp.shift, ch)
    let row_base = mp.rows.unsafe_get(slot)
    let x = small_band_x(mp.pm, row_base, words, i + k + 1 - 64)
    let d0 = (((x & vp) + vp) ^ vp) | x | vn
    let hp = vn | (d0 | vp).lnot()
    let hn = d0 & vp
    if i < phase1_end {
      curr += ((d0 & diagonal_mask) == 0UL).to_int()
    } else {
      curr += ((hp & horizontal_mask) != 0UL).to_int() -
        ((hn & horizontal_mask) != 0UL).to_int()
      horizontal_mask = horizontal_mask >> 1
    }
    if curr > break_score {
      return None
    }
    let d0r = d0 >> 1
    vp = hn | (d0r | hp).lnot()
    vn = d0r & hp
  }
  if curr <= k {
    Some(curr)
  } else {
    None
  }
}

///|
/// Entry for single-word banded Myers given longer pattern `pat` and shorter `text`.
fn small_band_entry(pat : StringView, text : StringView, k : Int32) -> Int32? {
  if is_ascii_pattern(pat) {
    small_band_ascii(pat, text, k)
  } else {
    small_band_hash(pat, text, k)
  }
}
