# Levenshtein edit distance (UTF-16 code units)

Bit-parallel and `V128` Myers Levenshtein distance adapted from RapidFuzz 4.0.1.
Counts distance in UTF-16 code units, matching `moonbitlang/core/diff`'s
`edit_distance_str` (so astral emoji occupy two code units, unlike Python
`rapidfuzz` on `str`).

```mbt check
///|
test "distance counts utf-16 code units" {
  assert_eq(@levenshtein.distance("kitten", "sitting"), 3)
  assert_eq(@levenshtein.distance("🍎", "🍏"), 1)
  assert_eq(@levenshtein.distance("🍎", ""), 2)
}
```

```mbt check
///|
test "distance_within returns exact option within threshold" {
  assert_eq(
    @levenshtein.distance_within("kitten", "sitting", max_distance=3),
    Some(3),
  )
  assert_eq(
    @levenshtein.distance_within("kitten", "sitting", max_distance=2),
    None,
  )
  assert_eq(
    @levenshtein.distance_within("kitten", "sitting", max_distance=-1),
    None,
  )
}
```
