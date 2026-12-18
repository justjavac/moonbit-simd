# Size Report

Reproduce with:

```bash
python tools/generate.py        # regenerate table.mbt and table_full_test.mbt
python tools/measure_js_size.py # build JS probes, report increments, check single copies
```

## Measured JS bundle size

Method (`tools/measure_js_size.py`):

1. Build an empty MoonBit executable to JS (baseline).
2. Build a minimal executable that calls `@pinyin.pinyin("你好")` to JS.
3. Build `examples/basic` to JS.
4. The library increment is (minimal probe) − (baseline). Every base64 chunk
   is checked to appear exactly once in both the probe and the example bundle.

```text
base64 chars:             404380
decoded blob bytes:       303285
baseline JS bytes:        102 (gzip 94)
minimal probe JS bytes:   437656 (gzip 268768)
example JS bytes:         448925 (gzip 270051)
JS increment (raw):       437554 bytes
JS increment (gzip):      268674 bytes
ratio to base64 chars:    1.0820x
ratio to decoded bytes:   1.4427x
probe chunks present once: 11/11
example chunks present once: 11/11
```

| Metric | Value |
| --- | ---: |
| Code points covered | 44,440 |
| Readings covered | 55,994 |
| Stored phrase entries | 9,173 |
| Syllable blob (binary) | 4,805 B |
| Character blob (binary) | 151,884 B |
| Phrase blob (binary) | 146,594 B |
| Total binary blob | 303,283 B |
| Total base64 characters | 404,380 |
| Base64 chunks | 11 (chunk size 48,000 chars) |
| **JS increment (raw)** | **437,554 B** |
| **JS increment (gzip)** | **268,674 B** |
| Example JS bundle (`examples/basic`) | 448,925 B |
| Copies of each chunk in the JS bundle | 1 |

The JS increment is slightly above the base64 length (1.0820×) because the
built bundle also contains the runtime/library code (decoder, lookup functions,
conversion loop) and the `Array[String]` holding the chunk constants; the
base64 strings themselves are printable ASCII and are embedded verbatim
without escaping. Gzip reduces the data-heavy bundle to 268,674 B (about 0.66×
of the base64 length).

Each blob is split into 48,000-character `const` chunks and referenced once
from a `let ..._parts : Array[String]`. The JS backend inlines `const` strings
at every reference, so keeping exactly one reference per chunk ensures each
chunk appears once in the bundle; `measure_js_size.py` asserts this (11/11
chunks present exactly once in both the minimal probe and the example).

## Binary layout

All blobs are little-endian. Integers are unsigned 16-bit unless noted.

### Syllable blob — 4,805 B (base64 6,408 chars)

| Component | Bytes |
| --- | ---: |
| 426 plain syllables: `[len : u8, letter codes...]` (codes: 0..25 = a..z, 26 = ü, 27 = ê) | 426 + 1,371 = 1,797 |
| 1,504 readings: `(tone << 9) | plain_id` as u16 | 3,008 |
| **Total** | **4,805** |

Readings are ordered by frequency (descending, then lexicographic) and
referenced by an 11-bit ID. Tone is 0..4.

### Character blob — 151,884 B (base64 202,512 chars)

| Component | Bytes |
| --- | ---: |
| Dense table U+3400..U+9FFF (27,648 slots × u16) | 55,296 |
| Sparse bucket offsets (756 + 1 entries × u16) | 1,514 |
| Sparse entries (17,728 × `[low : u8, value : u16]`, sorted by low byte) | 53,184 |
| Polyphonic bucket offsets (756 + 1 entries × u16) | 1,514 |
| Polyphonic stream: 8,634 entries `[low : u8, count : u8, rid : u16 × count]` (11,554 extra readings) | 40,376 |
| **Total** | **151,884** |

Dense value layout: bits 0..14 = default reading ID, bit 15 = has extra
readings, `0x7FFF` = no reading. Sparse values use the same layout.
`SPARSE_BUCKET_BASE = 0x30`, 756 buckets covering U+3000..U+323FF (the
non-dense blocks that appear in the data).

### Phrase blob — 146,594 B (base64 195,460 chars)

| Component | Bytes |
| --- | ---: |
| Bigram hash table (16,384 slots × u16; 0 = empty, else group ID + 1) | 32,768 |
| Group starts (7,450 + 1 entries × u16) | 14,902 |
| Phrase offsets (9,173 + 1 entries × u16) | 18,348 |
| Phrase characters (29,134 × u16) | 58,268 |
| Primary override (9,173 × u16): `(pos << 11) | rid`, bit 15 = extra overrides, `pos = 15` = blocking phrase | 18,346 |
| Extra keys (653 × u16, phrase index, ascending) | 1,306 |
| Extra starts (653 + 1 entries × u16) | 1,308 |
| Extra override list (674 × u16): `(pos << 11) | rid` | 1,348 |
| **Total** | **146,594** |

- Phrases are sorted by `(first char, second char, -length, text)`, so all
  phrases sharing a first-two-character bigram form one group, ordered by
  length descending. A longest-match scan probes the hash table (max 10
  probes; 2,923 total probes across 7,450 groups), then linearly checks the
  group's phrases; the first prefix match is the longest match.
- 8,797 stored phrases override at least one character; 653 of them override
  two or more positions (674 extra entries). 376 stored phrases are *blocking*
  entries with no overrides, kept so that longest-match conversion through the
  compressed table reproduces the full 47,152-entry dictionary on every source
  phrase (verified by `tools/verify.py`).
- 9,471 override positions in total.

## Decoding cost

All three blobs are decoded once on first use and cached in a global
`Ref[State?]`. The decoded state holds six `Array[String]` tables for the
1,504 readings (tone marks, plain, plain+v, tone numbers, tone numbers+v,
first letter) plus the decoded `Bytes` for characters and phrases. Decoding
cost is paid once per process; subsequent conversions do no allocation beyond
the output string.

## Why base64 `const` strings

MoonBit's JS backend embeds printable-ASCII string constants verbatim (1 byte
per character) and represents `Bytes`/`FixedArray[Byte]` literals as
`Uint8Array` with comma-separated numeric literals, which is larger. Base64
is also portable across all three targets without platform-specific external
data files. The 33% base64 overhead (303,283 B → 404,380 chars) is accepted in
exchange for compact JS output and zero I/O.

## Non-goals (by design)

- Runtime download or file loading of dictionaries.
- Custom user dictionaries (the generated tables are compile-time constants).
- Streaming / incremental conversion API.
