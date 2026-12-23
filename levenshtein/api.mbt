///|
/// Computes the Levenshtein edit distance in UTF-16 code units between `a` and `b`.
///
/// Each code-unit insertion, deletion, and substitution costs 1 (unit-cost
/// Levenshtein, not Damerau-Levenshtein: a transposition costs 2). The unit is
/// UTF-16 code units, identical to `StringView::length()`, `s[i]` indexing,
/// and `moonbitlang/core/diff` `edit_distance_str` — unlike Python RapidFuzz on
/// `str`, which counts Unicode code points. Astral characters such as emoji
/// occupy two code units, and surrogate pairs may even be split by raw
/// code-unit subviews without affecting code-unit counting. The distance is
/// symmetric (`distance(a, b) == distance(b, a)`), `0` iff the views contain
/// identical code-unit sequences, and at most `max(a.length(), b.length())`.
///
/// Inputs are borrowed read-only `StringView`s; the functions are pure and
/// stateless, never mutate inputs, and never retain views after returning.
/// Common prefixes and suffixes are trimmed first as zero-copy subviews.
/// Per-call scratch allocations hold pattern match tables (`FixedArray`) and
/// `VP`/`VN` state: O(1) extra beyond tables proportional to the pattern
/// alphabet size (`<= 128` `UInt64` entries for ASCII patterns, open-address
/// tables of capacity `>= 2 * m + 2` (strictly `> 2 * m`) with load factor `< 0.5` for non-ASCII
/// patterns — never a 65,536-entry table). `distance` never fails on valid
/// `StringView` inputs except inputs too large for `Int32` scratch tables
/// (pattern length `>= 2^29` for hash tables, `>= 2^28` for multi-word ASCII PM,
/// or `>= 2^30` `UInt64` words in a multi-word hash PM table).
///
/// Backend and `simd` behavior (after trimming, on pattern length `m` of the
/// shorter remaining view):
/// - `m == 0`: returns the other remaining length directly (no allocation).
/// - `1 <= m <= 64`: single-word `UInt64` Myers bit-parallel SWAR (Hyyrö 2003)
///   on every backend. With ASCII pattern code units, a fixed 128-entry
///   `UInt64` table supplies `PM` masks; otherwise an open-address table maps
///   `UInt16` code units to `PM` words. This path is scalar `UInt64` SWAR, not
///   `V128` vectors, even when `simd=true`.
/// - `m > 64` with `simd=false`: multi-word `UInt64` Myers blocks on every
///   backend, combining words via `HP`/`HN` carries and final popcounts.
/// - `m > 64` with `simd=true` on `native` and linear-memory `wasm`: `V128`
///   `i64x2` two-word (128 pattern bits per vector) Myers blocks with cross-lane
///   carry propagation. Prefix/suffix trimming also uses `i16x8` comparisons
///   when `simd=true` on `native`/`wasm`.
/// - `m > 64` with `simd=true` on `wasm-gc` and `js`: scalar `UInt64`
///   multi-word Myers (no `V128` execution on these backends).
///
/// ```mbt check
/// test {
///   assert_eq(@levenshtein.distance("kitten", "sitting"), 3)
///   // UTF-16 code-unit units: 🍎 and 🍏 share high surrogate 0xD83C
///   assert_eq(@levenshtein.distance("🍎", "🍏"), 1)
///   assert_eq(@levenshtein.distance("🙂", "🍎"), 2)
///   assert_eq(@levenshtein.distance("🍎", "🍏", simd=false), 1)
/// }
/// ```
pub fn distance(a : StringView, b : StringView, simd~ : Bool = true) -> Int32 {
  let min_len = a.length().min(b.length())
  let p = common_prefix_dispatch(a, b, min_len, simd)
  let sfx = common_suffix_dispatch(a, b, p, simd)
  let la = a.length() - p - sfx
  let lb = b.length() - p - sfx
  if la == 0 {
    return lb
  }
  if lb == 0 {
    return la
  }
  let pat = if la <= lb {
    a.unsafe_view(start=p, end=a.length() - sfx)
  } else {
    b.unsafe_view(start=p, end=b.length() - sfx)
  }
  let text = if la <= lb {
    b.unsafe_view(start=p, end=b.length() - sfx)
  } else {
    a.unsafe_view(start=p, end=a.length() - sfx)
  }
  let m = pat.length()
  if m <= 64 {
    if is_ascii_pattern(pat) {
      myers1_ascii(pat, text)
    } else {
      myers1_hash(pat, text)
    }
  } else {
    myers_multi_dispatch(pat, text, simd)
  }
}

///|
/// Returns `Some(d)` iff the UTF-16 code-unit Levenshtein distance `d` between
/// `a` and `b` is at most `max_distance`, and `None` otherwise.
///
/// When `Some(d)` is returned, `d` is always the exact full Levenshtein
/// distance (never a clamped or approximate value), matching
/// `moonbitlang/core/diff` `edit_distance_str_within` exactly:
/// - `max_distance < 0` always returns `None` (even for equal strings).
/// - `max_distance = 0` returns `Some(0)` iff `a` and `b` have identical
///   code-unit sequences, and `None` otherwise.
/// - Very large `max_distance` returns `Some(d)` with exact `d`.
/// - The result is symmetric in `a` and `b`, and units are UTF-16 code units
///   (so `"🍎"` vs `"🍏"` has distance `1` and `"🙂"` vs `"🍎"` has distance `2`).
///
/// Inputs are borrowed read-only `StringView`s and never copied or retained.
/// After trimming common affixes (`m` = longer remaining length, `n` = shorter):
/// length difference `m - n > max_distance` returns `None` immediately, and
/// `max_distance >= m` delegates to `distance` (since `d <= m` always holds
/// after affix trimming). Otherwise for `1 <= max_distance <= 31` a single-word
/// banded Hyyrö Myers algorithm (RapidFuzz's `small_band`, 64-bit band width)
/// computes the exact score or bails out early (`currDist > 2*k + n - m`).
/// For `32 <= max_distance < m`, exact multi-word Myers runs on the shorter
/// remaining string (`V128` `i64x2` blocks when `simd=true` on `native`/`wasm`,
/// scalar `UInt64` words otherwise and on `wasm-gc`/`js`), returning `Some(d)`
/// only when `d <= max_distance`. On all backends the banded small-`k` path is
/// scalar `UInt64` bit-parallel SWAR (one `UInt64` word holds up to 63 band
/// diagonals). Scratch allocations are per-call and proportional to pattern
/// alphabet size; no input strings are copied. Inputs abort only if pattern
/// length or the PM match table exceeds `Int32` scratch-array limits
/// (pattern length `>= 2^29` for hash tables, `>= 2^28` for multi-word ASCII PM,
/// or `>= 2^30` hash PM `UInt64` words).
///
/// ```mbt check
/// test {
///   assert_eq(
///     @levenshtein.distance_within("kitten", "sitting", max_distance=3),
///     Some(3),
///   )
///   assert_eq(
///     @levenshtein.distance_within("kitten", "sitting", max_distance=2),
///     None,
///   )
///   assert_eq(@levenshtein.distance_within("abc", "abc", max_distance=0), Some(0))
///   assert_eq(@levenshtein.distance_within("abc", "abc", max_distance=-1), None)
/// }
/// ```
pub fn distance_within(
  a : StringView,
  b : StringView,
  max_distance~ : Int32,
  simd~ : Bool = true,
) -> Int32? {
  if max_distance < 0 {
    return None
  }
  let min_len = a.length().min(b.length())
  let p = common_prefix_dispatch(a, b, min_len, simd)
  let sfx = common_suffix_dispatch(a, b, p, simd)
  let la = a.length() - p - sfx
  let lb = b.length() - p - sfx
  let m_long = la.max(lb)
  let m_short = la.min(lb)
  if m_long - m_short > max_distance {
    return None
  }
  if max_distance >= m_long {
    return Some(distance(a, b, simd~))
  }
  if max_distance == 0 {
    return None
  }
  if max_distance <= 31 {
    let pat = if la >= lb {
      a.unsafe_view(start=p, end=a.length() - sfx)
    } else {
      b.unsafe_view(start=p, end=b.length() - sfx)
    }
    let text = if la >= lb {
      b.unsafe_view(start=p, end=b.length() - sfx)
    } else {
      a.unsafe_view(start=p, end=a.length() - sfx)
    }
    return small_band_entry(pat, text, max_distance)
  }
  let pat = if la <= lb {
    a.unsafe_view(start=p, end=a.length() - sfx)
  } else {
    b.unsafe_view(start=p, end=b.length() - sfx)
  }
  let text = if la <= lb {
    b.unsafe_view(start=p, end=b.length() - sfx)
  } else {
    a.unsafe_view(start=p, end=a.length() - sfx)
  }
  let d = myers_multi_dispatch(pat, text, simd)
  if d <= max_distance {
    Some(d)
  } else {
    None
  }
}
