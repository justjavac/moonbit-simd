# justjavac/jsonscan

Pure MoonBit JSON byte-level structural scanning, JSON whitespace skipping, and
JSON string literal unescaping ported from [simdjson](https://github.com/simdjson/simdjson)
stage 1 and stage 2 string parsing. Production code is pure MoonBit using
`V128` intrinsics from `moonbitlang/core/simd` and UTF-8 decoding from
`moonbitlang/core/encoding/utf8` — no C/C++, Rust, assembly, FFI, or native stubs.

## Upstream and ported sources

- Project: **simdjson**
- Version: **v5.5.0**
- Repository: <https://github.com/simdjson/simdjson>
- Pinned revision: `5944e49b46fcad12cb6ca4d12d632263992e95d0`
- License: dual `Apache-2.0 OR MIT` upstream; this port chooses **MIT**
  (`Copyright 2018-2025 The simdjson authors`). See [LICENSE](LICENSE).

| Upstream file | Ported items | Where in this module |
| --- | --- | --- |
| `src/generic/stage1/json_escape_scanner.h` | `json_escape_scanner::next`, `next_escape_and_terminal_code`, `ODD_BITS`, `next_is_escaped` carry across blocks | `escape_terminal_code`, `escaped_bits_for_block`, `next_escape_carry` |
| `src/generic/stage1/json_string_scanner.h` | `json_string_scanner::next` quote unescaping (`in.eq('"') & ~escaped`), `outside_string = prefix_xor(quote) ^ prev_outside_string`, `prev_outside_string` carry and `finish()` unclosed check | `structural_positions_simd`, `structural_positions_scalar` |
| `include/simdjson/westmere/bitmask.h`, `include/simdjson/arm64/bitmask.h` | `prefix_xor` inclusive prefix XOR (`0x24 -> 0x1C`); shift-XOR cascade form (no `pclmulqdq` needed in pure MoonBit) | `prefix_xor64` |
| `src/generic/stage1/json_structural_indexer.h` | `bit_indexer` lowest-set-bit extraction (`ctz` + clear lowest bit `m & (m - 1)`), string-outside masking of structural characters | `structural_positions_simd` bit loop |
| `src/generic/json_character_block.h`, `src/westmere.cpp`, `src/haswell.cpp` | `json_character_block::classify` `op_table` and `whitespace_table` nibble tables and `curlified` (`\| 0x20`) operator reduction | Wasm `structural_mask16` and `ws_mask16` (adapted for exactness — see below); native uses exact `i8x16_eq` reductions |
| `src/generic/stage2/stringparsing.h` | `escape_map[256]` exact values, `parse_string` / `parse_string_safe` backslash-and-quote scan with copy-and-find store, adjacent escape handling, `handle_unicode_codepoint` surrogate-pair combination and strict (`allow_replacement = false`) rejection | `escape_map`, `unescape_simd`, `unescape_scalar`, `decode_escape_into` |
| `include/simdjson/generic/jsoncharutils.h`, `include/simdjson/internal/jsoncharutils_tables.h`, `src/internal/jsoncharutils_tables.cpp` | `codepoint_to_utf8` UTF-8 emission (JS byte pipeline; non-JS writes UTF-16 code units directly), `hex_to_u32_nocheck` shift/OR layout and `digit_to_val32` hex values | `write_codepoint_utf8` (JS), `decode_escape_u16` UTF-16 emission (non-JS), `hex_val32`, `hex4_bits` |
| `include/simdjson/westmere/stringparsing_defs.h` | `backslash_and_quote` copy-and-find / store-then-overwrite idea | `unescape_simd` non-special run copy |

### Intentional scope adaptations vs upstream

- **Six structurals only, exact.** Upstream `json_block::structural_start()` also
  indexes scalar starts (`_follows_scalar_end & ~whitespace`), appends three `len`
  sentinels (`structural_indexes[n] = len`, `[n+1] = len`, `[n+2] = 0`), and lets
  `json_character_block::classify`'s `| 0x20` curlify alias control bytes `0x0C`
  and `0x1A` to `,` and `:` (filtered later in stage 2). This module returns
  only the exact byte offsets of `{`, `}`, `[`, `]`, `:`, `,` outside string
  literals: native uses exact `i8x16_eq` comparisons, and Wasm adds an explicit
  `v > 0x1F` guard to its swizzle LUT so `0x0C`/`0x1A` and bytes `>= 0x80` never
  produce false positives. Both classifiers are exact on all 256 byte values.
- **No full UTF-8 stage-1 pass, no stage-1 control-char error, no grammar check.**
  Upstream `json_structural_indexer` runs `utf8_checker` (lookup4 UTF-8
  validation) and `unescaped_chars_error` (`lteq(0x1F)` inside strings), plus
  stage-2 grammar/scalar validation. `structural_positions` deliberately omits
  all three (see exact rules below). `unescape` validates UTF-8 of raw string
  content with `core/utf8` lead/continuation range rules during its direct UTF-16
  decode on non-JS backends and via `@utf8.decode` on `js`.
- **Strict surrogates by default (`allow_replacement = false`).** Upstream's
  `handle_unicode_codepoint` can substitute `U+FFFD` when `allow_replacement` is
  true. This module fixes replacement off (matching core `@json.parse`):
  unpaired surrogates are rejected with `InvalidSurrogate`, and U+FFFD is never
  substituted. There is no WTF-8 / wobbly string mode.
- **Unpadded views, tight output allocation.** Upstream requires `SIMDJSON_PADDING`
  readable bytes past the input and writes speculative 32-byte stores. Here every
  vector load satisfies `offset + 16 <= view.length()`, and every 16-unit
  `@simd.v128_store` store into the UTF-16LE byte output buffer is proven to stay
  inside its preallocated byte capacity (`dst + 16 <= input.length() - content_start`
  whenever `pos + 16 <= input.length()`, with `2 * (input.length() - content_start)`
  allocated bytes). Pure MoonBit facilities (same-element `Byte` buffer identity
  from `UninitializedArray[Byte]` to `FixedArray[Byte]` as in core `buffer_to_fixedarray`,
  plus `Bytes::to_unchecked_string(len=out_len * 2)` on non-JS — the exact buffer
  and conversion path `core` `encoding/utf16` and `encoding/hex` SIMD encoders use)
  construct the final `String` without C/FFI, stubs, or cross-element pointer casts.

## Installation and import

Add to your `moon.mod` (or `moon add justjavac/jsonscan`):

```sh
moon add justjavac/jsonscan
```

Package import in `moon.pkg`:

```mbt nocheck
import {
  "justjavac/jsonscan",
}
```

The module is pure MoonBit and depends only on core (`simd` and
`encoding/utf8`), declared in `jsonscan/moon.pkg`. `json` in `moon.pkg` is
imported only `for "test"` for cross-checking tests.

## Public API

| Function | Signature | Result / raises |
| --- | --- | --- |
| `structural_positions` | `pub fn structural_positions(data : BytesView, simd~ : Bool = true) -> Array[Int32] raise ScanError` | Ascending view-relative byte offsets of `{`, `}`, `[`, `]`, `:`, `,` outside strings. Raises `ScanError::UnclosedString(offset)`. |
| `skip_whitespace` | `pub fn skip_whitespace(data : BytesView, start~ : Int32 = 0, simd~ : Bool = true) -> Int32` | Index of first non-whitespace byte at or after clamped `start`, or `data.length()`. Total, never raises or panics. |
| `unescape` | `pub fn unescape(input : BytesView, simd~ : Bool = true) -> String raise UnescapeError` | Decoded `String` of one complete JSON string token (quotes included). Raises `UnescapeError`. |

### Error types

Both are `pub(all) suberror` types deriving `Eq` and `Debug` and implementing
`Show` (with `.to_string()` promoted as a method):

```text
pub(all) suberror ScanError {
  UnclosedString(Int32)
}

pub(all) suberror UnescapeError {
  NotStringLiteral
  UnclosedString
  TrailingCharacters(Int32)
  InvalidEscape(Int32)
  InvalidControlChar(Int32)
  InvalidSurrogate(Int32)
  InvalidUtf8(Int32)
}
```

## Exact contracts and edge rules

All offset payloads in `ScanError` and `UnescapeError` are **byte offsets relative
to index `0` of the `BytesView` passed to that call**, never absolute indices in
the backing `Bytes` buffer. Every result is `Int32` (MoonBit `Int`).

### `structural_positions`

- Returns byte offsets of `{` (`0x7B`), `}` (`0x7D`), `[` (`0x5B`), `]` (`0x5D`),
  `:` (`0x3A`), and `,` (`0x2C`) that are outside string literals, ascending.
  Quotes themselves are not structural characters and are never returned.
  Braces/brackets/colons/commas **inside** string literals are excluded.
- Quote/escape rules follow upstream stage 1 (`json_escape_scanner` +
  `json_string_scanner`): backslash escape state (`next_is_escaped` and the
  bit-parallel odd-run transform) is computed over the whole byte stream. Thus
  `\"` inside a string does not close it, `\\` before a quote makes that quote a
  real (unescaped) closing quote, and `\\\"` escapes it. A trailing backslash run
  at byte 63 of one 64-byte block carries into byte 64 of the next block.
  Like upstream stage 1, a backslash run immediately **outside** a string also
  affects whether a following `"` is escaped (upstream rejects stray outside
  backslashes in stage 2). In valid JSON there are never backslashes outside
  strings; for arbitrary byte fuzzing the automaton rule is exactly:
  a byte is escaped iff it immediately follows an unescaped backslash (with
  carry from the previous byte), and unescaped `"` toggles `in_string`.
- Not a grammar validator: `structural_positions(b"{:,,}")` returns
  `[0, 1, 2, 3, 4]`, `b"]}"` returns `[0, 1]`, `b""` returns `[]`.
- No UTF-8 validation: non-ASCII bytes (`>= 0x80`, valid or invalid UTF-8) and
  control bytes outside strings are treated as ordinary non-structural bytes and
  never raise. Unescaped control bytes `< 0x20` inside strings are also ignored
  by `structural_positions` (they only matter for quote/backslash parity and are
  rejected by `unescape`).
- `UnclosedString(offset)`: raised iff string parity is inside a string at the
  end of `data` (after processing all `data.length()` bytes). `offset` is the
  exact view-relative byte index of the opening unescaped `"` of that final
  still-open string literal (not merely the start of the last 64-byte block).
  Example: `b"{\"a\": \"bc"` raises `UnclosedString(6)`. If a string opened and
  closed and another opened and stayed open, `offset` names the second opener.
  When raised, no partial position array is returned.

### `skip_whitespace`

- JSON whitespace is exactly `0x20` (` `), `0x09` (`\t`), `0x0A` (`\n`), and
  `0x0D` (`\r`). Other whitespace-like bytes (`0x0B` vertical tab, `0x0C` form
  feed, `0x85`, non-ASCII spaces) are **not** skipped.
- `start` is clamped into `[0, data.length()]`: `start < 0` becomes `0` (including
  `-2147483648`), `start > data.length()` becomes `data.length()`. Total for all
  `Int32` values of `start` — never panics.
- Returns the smallest `i` in `[s, data.length())` with non-whitespace
  `data[i]`, or `data.length()`. Only bytes in `[s, data.length())` of the view
  are read; guard bytes outside an unaligned subview are never examined.

### `unescape`

- **Token and whitespace rule.** Optional leading JSON whitespace is skipped
  (using `skip_whitespace` semantics); the next byte must be `"`. Empty input,
  all-whitespace input, or a first non-whitespace byte other than `"` raises
  `NotStringLiteral` (even for `b"null"` or `b"123"` — this is a string-token
  decoder, not a general JSON value parser). After the matching unescaped
  closing `"`, only JSON whitespace may remain before `input` ends; the first
  non-whitespace byte raises `TrailingCharacters(offset)` at its view-relative
  byte offset. This acceptance rule matches core `@json.parse` on string-token
  inputs (core also allows leading/trailing JSON whitespace around a string).
- **Escapes.** `\"` -> `"`, `\\` -> `\`, `\/` -> `/`, `\b` -> `0x08`, `\f` -> `0x0C`,
  `\n` -> `0x0A`, `\r` -> `0x0D`, `\t` -> `0x09` via `escape_map`. Any other byte
  after `\` (including raw non-ASCII bytes or `'x'`) raises `InvalidEscape(bs)`
  at the backslash's view-relative offset `bs`. A control byte `< 0x20`
  immediately after `\` is consumed as the escape target and raises
  `InvalidEscape` at the backslash (not `InvalidControlChar`).
- **`\uXXXX` and surrogates.** Exactly four ASCII hex digits `0-9`, `a-f`, `A-F`
  (any case mixture). Non-hex bytes among those four slots raise `InvalidEscape(bs)`
  at that `\u` escape's backslash. A high surrogate `0xD800..=0xDBFF` must be
  followed immediately by `\u` and four hex digits of a low surrogate
  `0xDC00..=0xDFFF`, combining via
  `(((hi - 0xD800) << 10) | (lo - 0xDC00)) + 0x10000` into `0x10000..=0x10FFFF`.
  Lone low surrogates and unpaired high surrogates raise `InvalidSurrogate(bs)`
  at the offending (first) surrogate escape's backslash. Specifically for a
  high surrogate at `bs` (its hex digits occupy `bs+2..bs+6`):
  - `bs + 6 >= input.length()` (EOF right after its four hex digits, no byte
    after the hex digits at all): `UnclosedString`.
  - Byte at `bs + 6` is not `\`: `InvalidSurrogate(bs)` (even if that byte is the
    closing quote `"`).
  - Byte at `bs + 7` is not `u` (when `bs + 6` was `\`): `InvalidSurrogate(bs)`.
  - Among the four hex slots `bs + 8 .. bs + 12`: a non-hex byte before EOF raises
    `InvalidEscape(bs + 6)` (second backslash); reaching `input.length()` before
    all four hex slots are valid hex digits raises `UnclosedString` (unless a
    non-hex byte was already present earlier in those slots, which raises
    `InvalidEscape(bs + 6)` first in left-to-right order). All four valid hex
    digits but value outside `0xDC00..=0xDFFF`: `InvalidSurrogate(bs)`.
- **Truncated `\uXXXX` at EOF.** For a `\u` at `bs` where fewer than 4 bytes
  remain after `'u'` (`bs + 6 > input.length()`): bytes are checked left to right
  at `bs + 2`, `bs + 3`, `bs + 4`, `bs + 5`; a non-hex byte at an index `< n`
  raises `InvalidEscape(bs)`, while running out of bytes (`idx >= n`) after only
  valid hex digits raises `UnclosedString`. A backslash as the final byte of the
  view (`bs + 1 >= n`) also raises `UnclosedString`. On unclosed strings (no
  closing quote reached before end of view), `UnclosedString` is raised and its
  variant carries no payload.
- **Control characters.** Any unescaped raw byte `< 0x20` (`0x00`..`0x1F`)
  inside the string raises `InvalidControlChar(pos)` at its view-relative byte
  offset `pos`. Escaped control codes (`\n`, `\u0000`, etc.) are legal and emit
  their decoded bytes into the result `String`.
- **UTF-8 validation scope.** Valid `\uXXXX` escapes always emit scalar values
  (surrogates are rejected or paired), so malformed UTF-8 can only originate in
  raw non-escape input bytes `>= 0x80`. On **non-JS** backends (`native`, `wasm`,
  `wasm-gc`), raw non-ASCII bytes are decoded directly into 1 or 2 `UInt16` code
  units during the scan using exact `core/utf8` lead/continuation range rules
  (rejecting overlong sequences, raw surrogate byte sequences like `ED A0 80`,
  out-of-range `> U+10FFFF` leads, invalid continuations, and sequences
  truncated by the closing quote or view end). A malformed raw sequence records
  its lead's view-relative input byte offset in `bad_pos` (only the first one is
  kept) and writes a `0xFFFD` placeholder that is never returned. Valid raw
  sequences never cross `"` or `\` because continuation bytes `0x80..0xBF` never
  equal those bytes. On **`js`**, raw bytes are copied and decoded once with
  `@utf8.decode(view)` (`ignore_bom=false` default preserves U+FEFF); on failure
  `find_malformed_utf8` finds the sequence start and `input_offset_of_output_byte`
  maps it back to the input view byte offset. Both pipelines therefore produce
  the **identical** `InvalidUtf8(offset)` input offset and preserve a leading
  U+FEFF (`\uFEFF` or raw `EF BB BF` inside the string) exactly like core
  `@json.parse`.
- **Error precedence.** Content is scanned left to right: the first content
  error (`InvalidControlChar`, `InvalidEscape`, `InvalidSurrogate`) or reaching
  EOF without closing (`UnclosedString`) is raised first. Only after a closing
  quote is found does `TrailingCharacters` get checked, and only after that
  `InvalidUtf8`. `NotStringLiteral` precedes everything. `simd=true` and
  `simd=false` always raise identical variants with identical offsets.

## State, ownership, and aliasing

All functions are stateless and thread-safe: they borrow `data` / `input` only
for the duration of the call and retain no reference to the input view or its
backing buffer. Return values are freshly owned: a new `Array[Int32]`, an `Int32`,
or a new `String` decoded from a fresh per-call buffer. There are no mutable
public structs, so aliasing or `copy()` concerns do not arise. Unescaping never
mutates its input view.

## Backend portability and SIMD dispatch

`moon.mod` declares `preferred_target = "wasm"`, but behavior is selected by
build target (`#cfg` / `moon.pkg` `targets` map) and `simd~`:

| Backend | `structural_positions` `simd=true` | `skip_whitespace` `simd=true` | `unescape` `simd=true` | `simd=false` (all backends) |
| --- | --- | --- | --- | --- |
| `native` (SSE2 baseline MSVC/x86) | 64-byte blocks: four `V128` loads per block, exact `i8x16_eq` + `or_` + `i8x16_bitmask` structural mask (no swizzle/shuffle scalar loops, no unsigned `lt_u`/`gt_u`), scalar `UInt64` escape/prefix-XOR math, `ctz` index extraction into `FixedArray[Int32]` staging buffer + one `make_and_blit` copy into result `Array[Int32]`; `< 64` byte scalar tail | 16-byte `eq`/`or_`/`bitmask` blocks (`pmovmskb`), `ctz` of non-whitespace mask; `< 16` byte scalar tail | Direct UTF-16LE byte output into an uninitialized `Byte` buffer (`FixedArray[Byte]` view): 16-byte plain-ASCII runs (`special_mask16` + high-bit `bitmask` both zero) widened via `i16x8_extend_low/high` + two `@simd.v128_store` (`_mm_storeu_si128`) vector stores at byte offsets `dst * 2` and `dst * 2 + 16`; partial runs store `k` prefix (`bad != 0` so `k` in `0..15`); adjacent-escape inner loop; scalar UTF-8-to-UTF-16LE decode with `bad_pos` recording; `< 16` byte scalar tail; finish via `Bytes::to_unchecked_string` | Scalar direct-UTF-16LE loop `unescape_u16_scalar` (table `escape_map` + `write_u16le_unit` byte writes) on all lengths |
| `wasm` (linear-memory Wasm SIMD) | 64-byte blocks: native Wasm `i8x16.swizzle` `op_table` classifier (`0x0F` masked + `> 0x1F` guard) for structurals, `i8x16.eq` + `i8x16.bitmask` for quotes/backslashes; `FixedArray` staging buffer + one copy; `< 64` byte scalar tail | 16-byte native Wasm swizzle `whitespace_table` + `eq` + `bitmask`; `< 16` byte scalar tail | Same direct-UTF-16 structure with native Wasm SIMD (`i8x16.swizzle`/`i8x16.lt_u`/`i8x16.eq` + `i8x16.bitmask` masks, `i16x8` widen + native `v128.store`); `< 16` byte scalar tail | Scalar direct-UTF-16 loop `unescape_u16_scalar` on all lengths |
| `wasm-gc` | Scalar byte loop (`simd` ignored) | Scalar byte loop (`simd` ignored) | Scalar direct-UTF-16 loop `unescape_u16_scalar` (`simd` ignored) + one `UninitializedArray` block copy + `String` wrap | Scalar direct-UTF-16 loop `unescape_u16_scalar` |
| `js` | Scalar byte loop (`simd` ignored) | Scalar byte loop (`simd` ignored) | Scalar byte loop (`simd` ignored) into `FixedArray[Byte]` + one `@utf8.decode` (`TextDecoder`) + `find_malformed_utf8`/`input_offset_of_output_byte` on error | Scalar byte loop `unescape_scalar` + `@utf8.decode` |

Short-input thresholds:
- `structural_positions`: uses the 64-byte vector block loop only when
  `n - pos >= 64`; all bytes after the last full 64-byte block go through the
  scalar automaton with exact escape/string carry. On `native`/`wasm` inputs of
  length `< 64` `simd=true` therefore scans via the block-carry scalar tail
  (equivalent results and errors to `simd=false`). Staging buffer initial
  capacity is `n / 4 + 64` `Int32` slots, grown by cold `grow_i32_fixed` on demand.
- `skip_whitespace`: with `simd=true` on `native`/`wasm`, uses 16-byte vector
  blocks whenever `n - i >= 16` from the clamped start, then scalar tail.
- `unescape`: with `simd=true` on `native`/`wasm`, leading whitespace uses the
  16-byte vector whitespace skipper and content uses 16-byte vector
  plain-ASCII widening store blocks whenever `n - pos >= 16`, then scalar tail.
  Adjacent backslash escapes are consumed in an inner scalar loop without
  returning to the 16-byte vector loop. Non-JS `unescape` builds the `String`
  directly in UTF-16 rather than calling `@utf8.decode` on a byte buffer:
  measured locally, core's non-JS `@utf8.decode` slice-pattern pass alone cost
  roughly ~280 µs per 64 KiB of ASCII, dominating a vector byte copy loop
  (~3 µs); direct UTF-16 decoding eliminates that pass and emits `\uXXXX`
  values as single `UInt16` code units.

## Tests and benchmarks

Black-box tests (`*_test.mbt`) exercise the public API against an independent
byte-by-byte state machine, against core `@core_json.parse` on string literals,
and over malformed inputs and exact error offsets. White-box tests
(`*_wbtest.mbt`) test `prefix_xor64`, `escape_terminal_code`, escape carry,
block masks, and backend `*_mask16` classifiers over all 256 byte values and
random masks. Benchmarks live in `benchmarks/jsonscan/benchmark_wbtest.mbt` and
compare `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and independent
`reference` / core adapters; CI benchmark snapshots and methodology are
published in [BENCHMARK.md](BENCHMARK.md).

Validation commands (from repository root):

```sh
moon check ./jsonscan --target all --deny-warn
moon test ./jsonscan --target all
moon test ./jsonscan --target native --enable-coverage
moon info ./jsonscan
moon fmt ./jsonscan
```

## Performance summary (CI snapshot)

Measured across three OSes and four backends on CI (45 cases per backend, 540 measurements,
attempt 1 on source commit `e5dcc96`). Labels are family-specific (`struct-*`:
`own-scalar, own-simd, reference`; `ws-*` and `unesc-*`: `own-scalar, own-simd, core`).
Full tables, run links, and statistics are in [BENCHMARK.md](BENCHMARK.md) and
`BENCHMARK-DATA.json`.

**Strengths on native and linear-memory `wasm`:**
- Whitespace skipping (`skip_whitespace`) hits `SIMD/scalar` medians of **~9.4x on both native
  and `wasm`** on 64 KiB mixed whitespace and `best-ours` ~2.7x native / ~1.7x `wasm` over
  core `StringView.trim_start` skipped length. Even on `wasm-gc`/`js` (scalar path) `best-ours`
  medians are ~1.5x/~3.0x over core here.
- Structural indexing (`structural_positions`) reaches `SIMD/scalar` medians of **~2.5–3.4x
  on native** and **~3.9–5.8x on `wasm`** (~2.5–5.1x over the independent scalar `reference`)
  via 64-byte bitmask blocks and shift-XOR prefix parity (no carry-less multiply needed).
- Note that cross-backend summary medians for `struct` look close to 1.0x **because `wasm-gc`
  and `js` run scalar fallback** for `structural_positions`, `skip_whitespace`, and `unescape`
  (`SIMD/scalar` ~1.0x on those two backends); check per-backend rows in `BENCHMARK.md` to
  see the native/`wasm` vector results separately.

**Weak cases and why:**
- **`unesc-ascii-64k` on native trails `core`:** native `best-ours` vs `core` median is
  **~0.49x** (range ~0.29–1.41 across native OS runs) even though `own-simd` is ~3.4x faster
  than `own-scalar`. Cause: `core` receives a pre-decoded UTF-16 `StringView` and its string
  fast path scans and slices UTF-16 directly with zero UTF-8 decoding, while ours reads raw
  UTF-8 bytes, widens ASCII into UTF-16LE in a staging buffer, and then copies exact bytes
  into a fresh `String` via `to_unchecked_string` (extra buffer touch and allocation copy).
  On linear-memory `wasm`, where `core` must decode from UTF-8 bytes, ours wins strongly
  (`best-ours` vs `core` median **~7.3x**).
- **Surrogate-heavy / escape-dense `unescape` (`unesc-surrogate-16k`):** once a backslash is
  found, adjacent escapes decode in a scalar inner loop, so `SIMD/scalar` is **~1.0x**
  (`own-simd` and `own-scalar` share the escape decoder; `best-ours` still beats `core` full
  JSON `parse` on average on vector backends).
- **Position-dense 1 MiB scan and tiny early-stop `ws`:** `struct-1m` is bounded by writing
  an `Int32` position per ~4 bytes plus final buffer copy; `ws-early-12` (19-byte view,
  stops at byte 12) is too short for vector setup to matter beyond noise.

## License

MIT. Adapted from `simdjson` v5.5.0 (revision
`5944e49b46fcad12cb6ca4d12d632263992e95d0`, <https://github.com/simdjson/simdjson>),
originally dual-licensed `Apache-2.0 OR MIT` with
`Copyright 2018-2025 The simdjson authors`; MIT option chosen. Full text and
adapted file list in [LICENSE](LICENSE).
