# Size Report

Target: **raw JS bundle increment ≤ 6 KB** (6,000 B or 6,144 B, both checked).

Reproduce with:

```bash
python tools/generate.py        # regenerates src/table.mbt
python tools/measure_js_size.py # builds the JS probe twice, reports the diff,
                                # and checks the real example bundle has one TABLE copy
```

## Measured result

Method (same as the task's acceptance criteria): build a tiny executable to JS
with `const TABLE : String = ""` and `fn table_len() -> Int { TABLE.length() }`,
record the artifact size; replace the literal with the real base64 table and
rebuild; the difference is the real increment. The probe module is created in
a temporary directory and does not modify this repository.

```text
TABLE base64 chars:   5820
baseline JS bytes:    447
with TABLE JS bytes:  6267
JS increment (raw):   5820 bytes
ratio to base64:      1.0000x
limit 6 KB (6144 B):  PASS
limit 6 KB (6000 B):  PASS
example JS bytes:     11875
TABLE copies in example JS: 1 (must be 1)
```

| Metric | Value |
| --- | ---: |
| Table entries | 3,817 |
| GB2312 level-1 entries | 3,752 |
| Curated exception entries | 65 |
| Header (11 coarse offsets × 2 B + 82 bucket entries × 2 B) | 186 B |
| Payload | 4,179 B |
| Binary blob | 4,365 B |
| Base64 string | 5,820 chars |
| **JS increment (raw)** | **5,820 B** |
| Example JS bundle (`src/examples/basic`, incl. runtime) | 11,875 B |
| Copies of `TABLE` in the example JS bundle | 1 |
| Base64 / binary ratio | 1.3333× |
| Binary bytes per entry | 1.144 |
| Base64 chars per entry | 1.525 |

The JS increment equals the base64 length exactly (1.0000×): the table is one
printable-ASCII `const TABLE : String` literal, so the JS backend embeds it
verbatim with no escaping or `Uint8Array` expansion.

## Single copy of the table in JS

The MoonBit JS backend **inlines a `const` string at every reference**. An
earlier version indexed `TABLE` four times inside `table_byte` (the four
base64 characters of a 3-byte group); the generated example bundle contained
**four copies** of the literal (28,631 B total, ~23 KB of table data) even
though the toy probe reported 5,792 B.

Binding the constant to a local first:

```moonbit
fn table_byte(index : Int32) -> Int32 {
  let t = TABLE // one syntactic reference -> one copy in JS
  ...
}
```

brings the example bundle down to 11,875 B with exactly one copy. The
`measure_js_size.py` script now builds `src/examples/basic` and asserts that
the base64 literal occurs exactly once, so this cannot regress silently.

## Payload breakdown

| Component | Bytes |
| --- | ---: |
| Coarse offsets (11 × 2, big-endian, buckets 0, 8, ..., 80) | 22 |
| Bucket entries (`[byte_len, first_low]` × 82) | 164 |
| First character of each non-empty bucket (80 × 1) | 80 |
| Direct-delta characters (3,376 × 1) | 3,376 |
| Escaped characters (361 × 1 code byte) | 361 |
| Escape varints (360 × 1 byte + 1 × 2 bytes) | 362 |
| **Total binary blob** | **4,365** |

The single two-byte varint encodes the 129-code-point gap `嵌` (U+5D4C) →
`巍` (U+5DCD). The largest bucket has 120 characters / 121 payload bytes, so a
lookup scans at most 120 entries.

## Notes on the encoding choice

The task brief sketches an 8-bit format with a 3-bit delta field (deltas
1..7, escape 7) and a 5-bit letter index, which yields 4,415 B binary /
5,888 B base64 for the 3,752-character GB2312 level-1 set before the bucket
index. Adding an 82-entry bucket index (and the first-code-point information
each bucket needs) pushes that design close to or over 6 KB.

This implementation keeps the same 82-bucket structure (high byte of the code
point, 2-byte bucket entry) and the same one-byte-per-character idea, but
exploits the fact that Mandarin pinyin initials are exactly 23 letters
(`i`, `u`, `v` never occur). A byte is therefore a mixed-radix code over
23 letters × 10 delta classes (230 direct codes), with the remaining 23 codes
used as per-letter escape codes followed by a LEB128 delta varint. This lowers
escapes from ~16% to ~9.7% and keeps the first-code-point information to one
low byte per bucket, bringing the 3,817-entry table (including 65 exceptions)
to 5,820 base64 characters — 180 bytes below 6,000 B and 324 bytes below
6,144 B.

The 22-byte coarse offset table removes the need to sum up to 82 bucket
lengths on every lookup (at most 7 remain). On the development machine
(`--release`, best of 5) this roughly halves lookup time: `first_letter` on a
representative sample drops from ~1.26 ms to ~0.7 ms, `first_letters` over
12,000 Han characters from ~4.7 ms to ~2.4 ms, and the worst-case lookup in
the last bucket from ~0.53 µs to ~0.11 µs (JS); native drops from ~2.8 ms to
~1.4 ms for the 12,000-character string. A streaming base64 reader was also
prototyped (~1.8 ms for the same 12,000 characters) but added ~2 KB of JS
code for a ~25% gain, so it was left out.

## Non-goals (by design)

- Full pinyin, tones, polyphonic disambiguation, word segmentation.
- Traditional Chinese.
- Network access or runtime file reads.
- Full 8,105-character set (would roughly double the payload).
