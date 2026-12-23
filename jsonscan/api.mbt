///|
/// Scans `data` for JSON structural characters `{`, `}`, `[`, `]`, `:`, `,` that
/// lie outside JSON string literals, returning their zero-based byte offsets
/// relative to the start of `data` in ascending order.
///
/// This is a pure byte-level stage-1 structural indexer in the style of simdjson
/// stage 1, scoped to the six structural bytes only (it does not add simdjson's
/// scalar pseudo-structural start offsets, nor the three trailing sentinel
/// indices that simdjson appends for its parser). It is NOT a JSON grammar
/// validator: input such as `b"{:,,}"` returns all five positions.
///
/// String and escape rules:
/// - An unescaped `"` toggles string membership. `\"` inside a string does not
///   close it, and an even run of backslashes before `"` (`\\"`) leaves `"` as a
///   closing quote while an odd run (`\"`, `\\\"`) escapes it.
/// - Escape parity carries across 16-byte vector lanes and 64-byte blocks, and
///   between the last full block and the scalar tail.
/// - Like upstream simdjson stage 1 (`json_escape_scanner`), backslash escape
///   parity is tracked over the whole byte stream, so an unescaped `\` outside a
///   string also escapes an immediately following `"` (simdjson leaves rejecting
///   stray backslashes outside strings to stage 2). On valid JSON documents
///   there are no backslashes outside strings.
///
/// Validation scope and errors:
/// - Bytes `>= 0x80` and control bytes outside strings are treated as ordinary
///   non-structural bytes. This function does NOT validate UTF-8 anywhere and
///   does NOT reject unescaped control characters inside strings (upstream
///   couples `utf8_checker` and `unescaped_chars_error` into its structural
///   indexer; both are deliberately out of scope here).
/// - Raises `ScanError::UnclosedString(offset)` if an unclosed string remains at
///   the end of `data`, where `offset` is the view-relative byte index of its
///   unmatched opening `"`. When raised, no position array is returned.
///
/// Backends and `simd`:
/// - `native`: `simd=true` scans 64-byte blocks with SSE2 `eq`/`or_`/`bitmask`
///   vector masks plus scalar `UInt64` bit math, writing positions via direct
///   `unsafe_set` into an uninitialized `FixedArray[Int32]` staging buffer that
///   is block-copied once into the exact-length returned `Array[Int32]`; tails
///   `< 64` bytes use the scalar automaton.
/// - `wasm`: `simd=true` scans 64-byte blocks with native Wasm SIMD swizzle LUT
///   classification (`op_table`) for structurals and `eq` for quotes/backslashes.
/// - `wasm-gc` and `js`: always scalar byte loop (`simd` ignored).
/// - `simd=false`: always scalar byte loop on every backend.
///
/// `data` is borrowed only for the duration of the call and never retained;
/// the returned `Array[Int32]` is freshly allocated and owned by the caller.
///
/// ```mbt check
/// test {
///   let positions = @jsonscan.structural_positions(b"{\"a\":[1, 2]}")
///   assert_eq(positions, [0, 4, 5, 7, 10, 11])
///   assert_eq(@jsonscan.structural_positions(b"{:,,}", simd=false), [
///     0, 1, 2, 3, 4,
///   ])
/// }
/// ```
pub fn structural_positions(
  data : BytesView,
  simd~ : Bool = true,
) -> Array[Int32] raise ScanError {
  structural_dispatch(data, simd)
}

///|
/// Returns the view-relative index of the first byte at or after `start` that
/// is not one of the four JSON whitespace bytes `0x20` (space), `0x09` (tab),
/// `0x0A` (line feed), and `0x0D` (carriage return), or `data.length()` if all
/// bytes in `[s, data.length())` are JSON whitespace (or `s == data.length()`).
///
/// Here `s` is `start` clamped into `[0, data.length()]`: negative `start`
/// values (including `Int32` minimum) clamp to `0`, and `start` greater than
/// `data.length()` clamps to `data.length()`. This function is total and never
/// panics for any `start`. Only bytes inside the `data` view in `[s, length)` are
/// examined — bytes before `s` and after the end of the view are never read, so
/// sentinel bytes surrounding a subview cannot affect the result.
///
/// Backends and `simd`:
/// - `native` and `wasm`: `simd=true` scans 16-byte blocks with `V128` equality
///   masks and `i8x16_bitmask` (`pmovmskb` on SSE2, `i8x16.bitmask` on Wasm) and
///   returns via trailing-zero count (`ctz`) of the non-whitespace mask at the
///   first non-whitespace byte; tails `< 16` bytes are scalar.
/// - `wasm-gc` and `js`: scalar loop on all lengths (`simd` ignored).
/// - `simd=false`: scalar loop on every backend.
///
/// ```mbt check
/// test {
///   assert_eq(@jsonscan.skip_whitespace(b" \t\n\r {\"a\":1}", start=0), 5)
///   assert_eq(@jsonscan.skip_whitespace(b"   ", start=10), 3)
///   assert_eq(@jsonscan.skip_whitespace(b"  x", start=-4), 2)
/// }
/// ```
pub fn skip_whitespace(
  data : BytesView,
  start~ : Int32 = 0,
  simd~ : Bool = true,
) -> Int32 {
  let n = data.length()
  let s = if start < 0 { 0 } else if start > n { n } else { start }
  skip_ws_dispatch(data, s, simd)
}

///|
/// Decodes ONE complete JSON string token (including its surrounding double
/// quotes, with optional surrounding JSON whitespace) into a freshly owned
/// `String`.
///
/// Token and whitespace contract (matches core `@json.parse` acceptance for
/// string-literal inputs):
/// - Leading JSON whitespace (`0x20`, `0x09`, `0x0A`, `0x0D`) is skipped; the
///   next byte must be `"`, otherwise `NotStringLiteral` is raised (also raised
///   for empty or all-whitespace input).
/// - After the matching unescaped closing `"`, only JSON whitespace is allowed
///   through the end of `input`; the first other byte raises
///   `TrailingCharacters(offset)` at its view-relative byte offset.
///
/// Decoding rules:
/// - Standard simple escapes `\"`, `\\`, `\/`, `\b`, `\f`, `\n`, `\r`, `\t` decode
///   via upstream `escape_map`. Other escape characters (and malformed hex in
///   `\uXXXX`) raise `InvalidEscape(offset)` where `offset` is the backslash's
///   view-relative offset (for a malformed second `\u` after a high surrogate,
///   `offset` is the second backslash's offset). A control byte immediately
///   after `\` is an escape target and raises `InvalidEscape` at the backslash.
/// - `\uXXXX` accepts `0-9`, `a-f`, `A-F` (case-insensitive mix). A high surrogate
///   `\uD800`..`\uDBFF` must be immediately followed by `\u` and four hex digits
///   in `\uDC00`..`\uDFFF`; the pair combines to an astral code point and is
///   encoded as 4 UTF-8 bytes. Lone low surrogates and unpaired high surrogates
///   raise `InvalidSurrogate(offset)` (blaming the first escape's backslash).
///   This strict behavior matches both upstream `handle_unicode_codepoint` with
///   `allow_replacement=false` and core `@json.parse` (which also rejects lone
///   surrogates — verified by tests). Note upstream's `parse_string` caller in
///   `stringparsing.h` passes `allow_replacement` per configuration; we fix it
///   to `false` to reject invalid Unicode scalar values like core.
/// - Unescaped raw bytes `< 0x20` inside the string raise
///   `InvalidControlChar(offset)`. Raw bytes `>= 0x80` are validated as UTF-8
///   sequences using exact Unicode / `core` lead and continuation range rules:
///   on non-JS backends each valid sequence is decoded directly to 1 or 2
///   `UInt16` code units in the output buffer (and malformed sequences record
///   their first sequence lead's view-relative input offset for `InvalidUtf8`,
///   raised after the closing quote and trailing-whitespace checks); on `js`
///   raw bytes are copied to a byte buffer and decoded once with `@utf8.decode`
///   (`ignore_bom=false` default preserves U+FEFF on all backends, matching core
///   `@json.parse`). Valid `\u` escapes always emit valid scalar values, so
///   only raw input bytes can trigger `InvalidUtf8(offset)`.
/// - If no unescaped closing quote is reached before end of view, raises
///   `UnclosedString` — including EOF right after `\`, EOF before 4 hex digits
///   of `\uXXXX` (when all bytes present before EOF were hex digits; a non-hex
///   byte such as a closing quote encountered in a hex slot raises
///   `InvalidEscape` first), or EOF immediately after a high surrogate's four
///   hex digits.
///
/// Error order: content is scanned left to right (`InvalidControlChar`,
/// `InvalidEscape`, `InvalidSurrogate` at the first bad construct); after the
/// closing quote, `TrailingCharacters` is checked before `InvalidUtf8`.
/// Identical errors and offsets are raised for `simd=true` and `simd=false`.
///
/// Allocation and SIMD behavior:
/// - Non-JS (`native`, `wasm`, `wasm-gc`): decodes directly into UTF-16LE bytes
///   in one uninitialized `Byte` buffer (`FixedArray[Byte]` view) of capacity
///   `2 * (input.length() - content_start)` bytes (UTF-16 code-unit count is
///   always `<=` consumed input byte count, so zero reallocations). At the closing
///   quote, `Bytes::to_unchecked_string` copies the exact `out_len * 2` UTF-16LE
///   bytes into one exact-length `String` (no intermediate `String`, no second
///   UTF-8 decode pass, independent owned `String`). On `js`:
///   one byte buffer of capacity `input.length() - content_start` plus one
///   `@utf8.decode` (`TextDecoder`) conversion.
/// - `native` and `wasm` with `simd=true`: 16-byte vector runs of plain ASCII
///   (`"`, `\`, `< 0x20` and `>= 0x80` all absent via `special_mask16` +
///   `i8x16_bitmask`) are widened with `i16x8_extend_low/high_i8x16_u` and stored
///   via `@simd.v128_store` 16-byte vector stores at byte offsets `dst * 2` and
///   `dst * 2 + 16` into that `FixedArray[Byte]` UTF-16LE buffer;
///   adjacent backslash escapes decode in a scalar inner loop, and `< 16` tail
///   bytes run scalarly.
/// - `native` and `wasm` with `simd=false`, and `wasm-gc` for any `simd`: scalar
///   direct-UTF-16 loop (`unescape_u16_scalar`). On `js` `simd` is ignored and
///   the scalar byte loop with `@utf8.decode` runs.
///
/// ```mbt check
/// test {
///   assert_eq(@jsonscan.unescape(b"\"hello\\nworld\""), "hello\nworld")
///   assert_eq(@jsonscan.unescape(b"  \"\\uD83D\\uDE00\" \t"), "\u{1F600}")
/// }
/// ```
pub fn unescape(
  input : BytesView,
  simd~ : Bool = true,
) -> String raise UnescapeError {
  unescape_dispatch(input, simd)
}
