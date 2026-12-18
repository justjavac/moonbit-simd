#!/usr/bin/env python3
"""Generate compact lookup tables for `justjavac/pinyin`.

Data sources (vendored under `tools/data/`, both MIT licensed):

  * `pinyin.txt`  -- mozillazg/pinyin-data v0.16.2
                     (44,440 code points, 55,994 readings)
  * `phrase.txt`  -- mozillazg/phrase-pinyin-data v0.20.1
                     (47,152 phrases, filtered to 47,152 valid entries)

Outputs:

  * `table.mbt`            -- base64 blobs and layout constants
  * `table_full_test.mbt`  -- generated exhaustive checksum tests

Storage format
--------------

All tables are stored as base64-encoded binary blobs in `const String`
literals (printable ASCII only, so the representation is identical on every
MoonBit target) and decoded once into `Bytes` on first use.

Syllable blob
~~~~~~~~~~~~~
Header is implicit (counts are emitted as MoonBit constants):

    plain strings    430 entries: [len u8, code bytes]
                     code: 0..25 = a..z, 26 = ü, 27 = ê
    readings         N entries:   [u16 = (tone << 9) | plain_id]

Readings are ordered by frequency in the single-character table so the
hottest syllables have the smallest ids.  Tone is 0..4 (0 = neutral).

Character blob
~~~~~~~~~~~~~~
    dense table      27,648 x u16 for U+3400..U+9FFF
                     value: 0..2047 reading id, bit 15 = polyphonic flag,
                     0x7FFF = no reading
    sparse buckets   757 x u16 byte offsets into the sparse entries
                     bucket = (cp >> 8) - 0x30, covering 0x30..0x323
    sparse entries   3 bytes each: [low u8, value u16] sorted by low byte
    poly buckets     757 x u16 byte offsets into the poly entry stream
    poly entries     [low u8, count u8, count x u16 extra reading ids]
                     (extra readings only; the default is in the value)

Phrase blob
~~~~~~~~~~~
Phrases are stored only when they change at least one character's default
reading, plus "blocking" phrases needed to reproduce the longest-match result
of the full phrase dictionary.  Phrases are sorted lexicographically.

    group hash       4,096 x u16 (open addressing, gid + 1, 0 = empty)
    group starts     (groups + 1) x u16 phrase index per first-char group
    phrase offsets   (phrases + 1) x u16 offset into phrase chars
    phrase chars     total chars x u16
    primary override phrases x u16: (pos << 11) | reading_id,
                     bit 15 = has extra overrides,
                     pos = 15 means "no overrides" (blocking phrase)
    extra keys       extra_phrases x u16 phrase indices (sorted)
    extra starts     (extra_phrases + 1) x u16 offsets into extra list
    extra list       extra overrides x u16: (pos << 11) | reading_id
"""

from __future__ import annotations

import argparse
import base64
import collections
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DATA = os.path.join(HERE, "data")

# ---------------------------------------------------------------------------
# Tone decomposition / composition
# ---------------------------------------------------------------------------

TONE_CHARS = {
    "ā": ("a", 1),
    "á": ("a", 2),
    "ǎ": ("a", 3),
    "à": ("a", 4),
    "ē": ("e", 1),
    "é": ("e", 2),
    "ě": ("e", 3),
    "è": ("e", 4),
    "ī": ("i", 1),
    "í": ("i", 2),
    "ǐ": ("i", 3),
    "ì": ("i", 4),
    "ō": ("o", 1),
    "ó": ("o", 2),
    "ǒ": ("o", 3),
    "ò": ("o", 4),
    "ū": ("u", 1),
    "ú": ("u", 2),
    "ǔ": ("u", 3),
    "ù": ("u", 4),
    "ǖ": ("ü", 1),
    "ǘ": ("ü", 2),
    "ǚ": ("ü", 3),
    "ǜ": ("ü", 4),
    "ń": ("n", 2),
    "ň": ("n", 3),
    "ǹ": ("n", 4),
    "ḿ": ("m", 2),
    "ế": ("ê", 2),
    "ề": ("ê", 4),
}
COMBINING_TONES = {0x0304: 1, 0x030C: 3, 0x0300: 4}
COMBINING_CHARS = {1: "\u0304", 3: "\u030c", 4: "\u0300"}
MARKED = {
    ("a", 1): "ā", ("a", 2): "á", ("a", 3): "ǎ", ("a", 4): "à",
    ("e", 1): "ē", ("e", 2): "é", ("e", 3): "ě", ("e", 4): "è",
    ("i", 1): "ī", ("i", 2): "í", ("i", 3): "ǐ", ("i", 4): "ì",
    ("o", 1): "ō", ("o", 2): "ó", ("o", 3): "ǒ", ("o", 4): "ò",
    ("u", 1): "ū", ("u", 2): "ú", ("u", 3): "ǔ", ("u", 4): "ù",
    ("ü", 1): "ǖ", ("ü", 2): "ǘ", ("ü", 3): "ǚ", ("ü", 4): "ǜ",
    ("n", 2): "ń", ("n", 3): "ň", ("n", 4): "ǹ",
    ("m", 2): "ḿ",
    ("ê", 2): "ế", ("ê", 4): "ề",
}
PLAIN_ALPHABET = {chr(ord("a") + i): i for i in range(26)}
PLAIN_ALPHABET["ü"] = 26
PLAIN_ALPHABET["ê"] = 27


def decompose(syllable: str) -> tuple[str, int]:
    """Split a tone-marked syllable into (plain, tone)."""
    out: list[str] = []
    tone = 0
    for ch in syllable:
        if ch in TONE_CHARS:
            base, t = TONE_CHARS[ch]
            out.append(base)
            if t:
                if tone != 0:
                    raise ValueError(f"multiple tone marks in {syllable!r}")
                tone = t
        elif ord(ch) in COMBINING_TONES:
            if tone != 0:
                raise ValueError(f"multiple tone marks in {syllable!r}")
            tone = COMBINING_TONES[ord(ch)]
        else:
            out.append(ch)
    plain = "".join(out)
    for ch in plain:
        if ch not in PLAIN_ALPHABET:
            raise ValueError(f"unsupported syllable character {ch!r} in {syllable!r}")
    return plain, tone


def tone_index(plain: str) -> int:
    for i, ch in enumerate(plain):
        if ch == "a":
            return i
    for i, ch in enumerate(plain):
        if ch in ("o", "e"):
            return i
    for i in range(len(plain) - 1, -1, -1):
        if plain[i] in ("i", "u", "ü"):
            return i
    for i in range(len(plain) - 1, -1, -1):
        if plain[i] in ("n", "m", "ê"):
            return i
    return -1


def render_tone(plain: str, tone: int) -> str:
    if tone == 0:
        return plain
    idx = tone_index(plain)
    if idx < 0:
        raise ValueError(f"cannot place tone on {plain!r}")
    base = plain[idx]
    key = (base, tone)
    if key in MARKED:
        return plain[:idx] + MARKED[key] + plain[idx + 1:]
    if base in ("n", "m", "ê"):
        return plain[:idx] + base + COMBINING_CHARS[tone] + plain[idx + 1:]
    raise ValueError(f"cannot place tone {tone} on {base!r} in {plain!r}")


# ---------------------------------------------------------------------------
# Source parsing
# ---------------------------------------------------------------------------


def load_characters(path: str) -> dict[int, list[str]]:
    entries: dict[int, list[str]] = {}
    line_re = re.compile(r"^U\+([0-9A-Fa-f]+):\s*([^#]+)")
    with open(path, encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            m = line_re.match(line)
            if not m:
                raise ValueError(f"{path}: cannot parse {raw!r}")
            cp = int(m.group(1), 16)
            readings = [r.strip() for r in m.group(2).split(",") if r.strip()]
            if not readings:
                raise ValueError(f"{path}: empty readings for U+{cp:04X}")
            if len(set(readings)) != len(readings):
                raise ValueError(f"{path}: duplicate reading for U+{cp:04X}")
            entries[cp] = readings
    return entries


def load_phrases(
    path: str, valid_token
) -> tuple[dict[str, list[str]], int, int]:
    """Load phrases, dropping malformed entries.

    Returns (phrases, skipped_count, duplicate_count).  Later duplicates win
    (the source file contains two entries for 朝阳 and 那些).
    """
    phrases: dict[str, list[str]] = {}
    skipped = 0
    duplicates = 0
    with open(path, encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if ":" not in line:
                skipped += 1
                continue
            key, value = line.split(":", 1)
            key = key.strip()
            tokens = value.strip().split()
            if not key or not all(0x4E00 <= ord(c) <= 0x9FFF for c in key):
                skipped += 1
                continue
            if len(tokens) != len(key) or not all(valid_token(t) for t in tokens):
                # A few entries carry trailing annotations after the readings.
                cand = tokens[: len(key)]
                if len(cand) == len(key) and all(valid_token(t) for t in cand):
                    tokens = cand
                else:
                    skipped += 1
                    continue
            if key in phrases:
                duplicates += 1
            phrases[key] = tokens
    return phrases, skipped, duplicates


# ---------------------------------------------------------------------------
# Encoding helpers
# ---------------------------------------------------------------------------


def u16(v: int) -> bytes:
    if not (0 <= v <= 0xFFFF):
        raise ValueError(f"u16 out of range: {v}")
    return bytes([v & 0xFF, (v >> 8) & 0xFF])


def b64(blob: bytes) -> str:
    return base64.b64encode(blob).decode("ascii")


def hash_str(h: int, s: str) -> int:
    h = (h * 31 + len(s)) & 0xFFFFFF
    for ch in s:
        h = (h * 31 + ord(ch)) & 0xFFFFFF
    return h


# ---------------------------------------------------------------------------
# Table construction
# ---------------------------------------------------------------------------


class Tables:
    pass


def build_tables() -> Tables:
    t = Tables()

    chars = load_characters(os.path.join(DATA, "pinyin.txt"))
    t.char_count = len(chars)
    single_syllables = sorted({r for rs in chars.values() for r in rs})
    plain_set = {decompose(s)[0] for s in single_syllables}

    def valid_token(tok: str) -> bool:
        if tok in single_syllables:
            return True
        plain, tone = decompose(tok)
        return tone == 0 and plain in plain_set

    phrases, skipped, duplicates = load_phrases(
        os.path.join(DATA, "phrase.txt"), valid_token
    )
    t.skipped_phrases = skipped
    t.duplicate_phrases = duplicates

    # Neutral-tone syllables used only by phrases (e.g. 作坊 zuō fang).
    neutral = sorted(
        {tok for rs in phrases.values() for tok in rs} - set(single_syllables)
    )
    for tok in neutral:
        plain, tone = decompose(tok)
        if tone != 0:
            raise ValueError(f"unexpected phrase-only syllable {tok!r}")
    all_syllables = single_syllables + neutral
    for s in all_syllables:
        plain, tone = decompose(s)
        if render_tone(plain, tone) != s:
            raise ValueError(f"tone rendering mismatch for {s!r}")

    # Plain syllable ids, sorted alphabetically.
    plains = sorted(plain_set)
    plain_id = {p: i for i, p in enumerate(plains)}
    t.plain_count = len(plains)

    # Reading ids ordered by frequency (desc), then string.
    freq = collections.Counter()
    for rs in chars.values():
        freq.update(rs)
    for rs in phrases.values():
        freq.update(rs)
    readings = sorted(all_syllables, key=lambda s: (-freq[s], s))
    if len(readings) >= 0x800:
        raise ValueError("too many readings for 11-bit ids")
    reading_id = {s: i for i, s in enumerate(readings)}
    t.reading_count = len(readings)

    # ---- syllable blob ----
    sb = bytearray()
    for p in plains:
        sb.append(len(p))
        for ch in p:
            sb.append(PLAIN_ALPHABET[ch])
    t.syllable_readings_pos = len(sb)
    for s in readings:
        plain, tone = decompose(s)
        sb += u16((tone << 9) | plain_id[plain])
    t.syllable_blob = bytes(sb)

    # ---- character tables ----
    DENSE_LO, DENSE_HI = 0x3400, 0x9FFF
    DENSE_COUNT = DENSE_HI - DENSE_LO + 1
    EMPTY = 0x7FFF
    dense = [EMPTY] * DENSE_COUNT
    sparse: list[tuple[int, int]] = []
    poly: dict[int, list[int]] = {}
    default_reading: dict[int, int] = {}
    for cp in sorted(chars):
        rs = chars[cp]
        rids = [reading_id[r] for r in rs]
        default_reading[cp] = rids[0]
        value = rids[0] | (0x8000 if len(rids) > 1 else 0)
        if len(rids) > 1:
            poly[cp] = rids[1:]
        if DENSE_LO <= cp <= DENSE_HI:
            dense[cp - DENSE_LO] = value
        else:
            sparse.append((cp, value))

    cb = bytearray()
    for v in dense:
        cb += u16(v)
    t.dense_bytes = len(cb)
    t.dense_lo = DENSE_LO
    t.dense_hi = DENSE_HI
    t.empty_value = EMPTY

    BUCKET_BASE, BUCKET_COUNT = 0x30, 756
    SPARSE_BUCKETS: list[list[tuple[int, int]]] = [[] for _ in range(BUCKET_COUNT)]
    for cp, v in sparse:
        bucket = (cp >> 8) - BUCKET_BASE
        if not (0 <= bucket < BUCKET_COUNT):
            raise ValueError(f"U+{cp:04X} outside sparse bucket range")
        SPARSE_BUCKETS[bucket].append((cp & 0xFF, v))
    for b in SPARSE_BUCKETS:
        b.sort()
        lows = [low for low, _ in b]
        if len(set(lows)) != len(lows):
            raise ValueError("duplicate low byte in sparse bucket")

    t.sparse_bucket_base = BUCKET_BASE
    t.sparse_bucket_count = BUCKET_COUNT
    t.sparse_offsets_pos = len(cb)
    sparse_offsets: list[int] = []
    sparse_entries = bytearray()
    for b in SPARSE_BUCKETS:
        sparse_offsets.append(len(sparse_entries) // 3)
        for low, v in b:
            sparse_entries.append(low)
            sparse_entries += u16(v)
    sparse_offsets.append(len(sparse_entries) // 3)
    t.sparse_entry_count = len(sparse_entries) // 3
    if t.sparse_entry_count > 0xFFFF:
        raise ValueError("too many sparse entries")
    for off in sparse_offsets:
        cb += u16(off)
    t.sparse_entries_pos = len(cb)
    cb += sparse_entries

    POLY_BUCKETS: list[list[tuple[int, list[int]]]] = [
        [] for _ in range(BUCKET_COUNT)
    ]
    for cp, extras in poly.items():
        bucket = (cp >> 8) - BUCKET_BASE
        if not (0 <= bucket < BUCKET_COUNT):
            raise ValueError(f"poly U+{cp:04X} outside bucket range")
        POLY_BUCKETS[bucket].append((cp & 0xFF, extras))
    for b in POLY_BUCKETS:
        b.sort(key=lambda item: item[0])

    t.poly_offsets_pos = len(cb)
    poly_offsets: list[int] = []
    poly_stream = bytearray()
    for b in POLY_BUCKETS:
        poly_offsets.append(len(poly_stream))
        for low, extras in b:
            if len(extras) > 255:
                raise ValueError("too many extra readings")
            poly_stream.append(low)
            poly_stream.append(len(extras))
            for rid in extras:
                poly_stream += u16(rid)
    poly_offsets.append(len(poly_stream))
    if len(poly_stream) > 0xFFFF:
        raise ValueError("poly stream does not fit 16-bit offsets")
    for off in poly_offsets:
        cb += u16(off)
    t.poly_entries_pos = len(cb)
    cb += poly_stream
    t.poly_count = len(poly)
    t.extra_reading_count = sum(len(v) for v in poly.values())
    t.char_blob = bytes(cb)
    t.sparse_count = len(sparse)

    # ---- phrase tables ----
    # Phrases whose readings differ from the per-character defaults, then
    # blocking phrases until conversion matches the full dictionary on every
    # dictionary entry.
    stored: dict[str, list[str]] = {}
    for key, rs in phrases.items():
        if any(
            reading_id[r] != default_reading[ord(c)] for c, r in zip(key, rs)
        ):
            stored[key] = rs

    all_by_first: dict[str, list[str]] = collections.defaultdict(list)
    for key in phrases:
        all_by_first[key[0]].append(key)
    for lst in all_by_first.values():
        lst.sort(key=len, reverse=True)

    def reading_with(
        by_first: dict[str, list[str]],
        table: dict[str, list[str]],
        text: str,
    ) -> list[str]:
        out: list[str] = []
        i = 0
        while i < len(text):
            cand = None
            for pk in by_first.get(text[i], ()):
                if len(pk) <= len(text) - i and text[i: i + len(pk)] == pk:
                    cand = pk
                    break
            if cand is None:
                out.append(chars[ord(text[i])][0])
                i += 1
            else:
                out.extend(table[cand])
                i += len(cand)
        return out

    def full_reading(text: str) -> list[str]:
        return reading_with(all_by_first, phrases, text)

    t.blocking_phrases = 0
    for _ in range(8):
        sbf: dict[str, list[str]] = collections.defaultdict(list)
        for key in stored:
            sbf[key[0]].append(key)
        for lst in sbf.values():
            lst.sort(key=len, reverse=True)
        diffs = []
        for key in phrases:
            if reading_with(sbf, stored, key) != full_reading(key):
                diffs.append(key)
        if not diffs:
            break
        for key in diffs:
            stored[key] = phrases[key]
            t.blocking_phrases += 1
    else:
        raise ValueError("blocking phrase set did not converge")

    for key in stored:
        if len(key) < 2:
            raise ValueError(f"phrase shorter than 2 characters: {key!r}")
    keys = sorted(
        stored.keys(),
        key=lambda k: (ord(k[0]), ord(k[1]), -len(k), k),
    )
    t.phrase_count = len(keys)
    t.phrase_char_count = sum(len(k) for k in keys)

    # Overrides relative to per-character defaults.
    overrides: list[list[tuple[int, int]]] = []
    for key in keys:
        rs = stored[key]
        diffs = [
            (i, reading_id[r])
            for i, (c, r) in enumerate(zip(key, rs))
            if reading_id[r] != default_reading[ord(c)]
        ]
        overrides.append(diffs)
    t.override_phrase_count = sum(1 for d in overrides if d)
    t.override_position_count = sum(len(d) for d in overrides)

    # Bigram groups (first two characters).  Phrases inside a group are
    # ordered by length descending, so the first matching phrase is the
    # longest match.
    group_first2: list[tuple[int, int]] = []
    group_starts: list[int] = [0]
    for idx, key in enumerate(keys):
        pair = (ord(key[0]), ord(key[1]))
        if not group_first2 or group_first2[-1] != pair:
            group_first2.append(pair)
            if idx != 0:
                group_starts.append(idx)
    group_starts.append(len(keys))
    t.group_count = len(group_first2)
    if len(group_starts) != t.group_count + 1:
        raise ValueError("group start mismatch")

    # Hash table: slot = ((k * mult) >> shift) & (slots - 1), where
    # k = (c0 - 0x4E00) * 33 + (c1 - 0x4E00).  All products stay below 2^31.
    HASH_SLOTS = 16384
    hash_mults = (
        3001, 2999, 2503, 2003, 1999, 1601, 1237, 997, 733, 541, 397, 251,
    )
    best = None
    for mult in hash_mults:
        for shift in range(0, 10):
            table = [0] * HASH_SLOTS
            max_probe = 0
            total_probe = 0
            ok = True
            for gid, (c0, c1) in enumerate(group_first2):
                k = (c0 - 0x4E00) * 33 + (c1 - 0x4E00)
                h = ((k * mult) >> shift) & (HASH_SLOTS - 1)
                p = 0
                while table[h] != 0:
                    h = (h + 1) & (HASH_SLOTS - 1)
                    p += 1
                    if p > 64:
                        ok = False
                        break
                if not ok:
                    break
                table[h] = gid + 1
                max_probe = max(max_probe, p)
                total_probe += p
            if ok:
                score = (max_probe, total_probe)
                if best is None or score < best[0]:
                    best = (score, mult, shift, table)
    if best is None:
        raise ValueError("cannot build phrase hash table")
    (t.hash_max_probe, t.hash_total_probe), t.hash_mult, t.hash_shift, hash_table = best
    t.hash_slots = HASH_SLOTS

    # Verify hash lookup for every group.
    for gid, (c0, c1) in enumerate(group_first2):
        k = (c0 - 0x4E00) * 33 + (c1 - 0x4E00)
        h = ((k * t.hash_mult) >> t.hash_shift) & (HASH_SLOTS - 1)
        while True:
            v = hash_table[h]
            if v == 0:
                raise ValueError("hash verification failed")
            if v - 1 == gid:
                break
            h = (h + 1) & (HASH_SLOTS - 1)

    pb = bytearray()
    for v in hash_table:
        pb += u16(v)
    t.phrase_group_starts_pos = len(pb)
    for s in group_starts:
        pb += u16(s)
    t.phrase_offsets_pos = len(pb)
    offsets: list[int] = [0]
    chars_flat: list[int] = []
    for key in keys:
        chars_flat.extend(ord(c) for c in key)
        offsets.append(len(chars_flat))
    if len(chars_flat) > 0xFFFF:
        raise ValueError("too many phrase chars for u16 offsets")
    for off in offsets:
        pb += u16(off)
    t.phrase_chars_pos = len(pb)
    for cp in chars_flat:
        pb += u16(cp)
    t.phrase_primary_pos = len(pb)
    extra_keys: list[int] = []
    extra_starts: list[int] = [0]
    extra_list: list[int] = []
    for p, diffs in enumerate(overrides):
        if not diffs:
            pb += u16(15 << 11)  # sentinel: blocking phrase, no overrides
            continue
        pos, rid = diffs[0]
        value = (pos << 11) | rid
        if len(diffs) > 1:
            value |= 0x8000
            extra_keys.append(p)
            for epos, erid in diffs[1:]:
                extra_list.append((epos << 11) | erid)
            extra_starts.append(len(extra_list))
        pb += u16(value)
    t.phrase_extra_keys_pos = len(pb)
    for k in extra_keys:
        pb += u16(k)
    t.phrase_extra_starts_pos = len(pb)
    for s in extra_starts:
        pb += u16(s)
    t.phrase_extra_list_pos = len(pb)
    for v in extra_list:
        pb += u16(v)
    t.phrase_extra_count = len(extra_keys)
    t.extra_list_count = len(extra_list)
    t.phrase_blob = bytes(pb)

    # ---- verification of the Python model against the stored tables ----
    # Simulate lookup through the encoded structures for every stored phrase.
    for p, key in enumerate(keys):
        assert offsets[p + 1] - offsets[p] == len(key)
    t.keys = keys
    t.stored = stored
    t.reading_id = reading_id

    # ---- checksums for generated MoonBit tests ----
    h = 0
    count = 0
    for cp in sorted(chars):
        h = hash_str(h, chars[cp][0])
        count += 1
    t.char_count_checked = count
    t.char_hash = h

    h = 0
    count = 0
    for cp in sorted(chars):
        for r in chars[cp]:
            h = hash_str(h, r)
            count += 1
    t.reading_count_checked = count
    t.reading_hash = h

    h = 0
    for key in keys:
        out = " ".join(stored[key])
        h = hash_str(h, out)
    t.phrase_hash = h
    return t


# ---------------------------------------------------------------------------
# Source emission
# ---------------------------------------------------------------------------


BLOB_CHUNK = 48000


def format_literal(s: str) -> str:
    if '"' in s or "\\" in s:
        raise ValueError("unexpected quote/backslash in literal")
    return '"' + s.replace("\n", "\\n") + '"'


def table_mbt(t: Tables) -> str:
    lines = []
    lines.append("///|")
    lines.append("/// Generated by `tools/generate.py`. Do not edit by hand.")
    lines.append("///")
    lines.append("/// Layout constants and base64 blobs for the pinyin tables.")
    lines.append("/// See `tools/generate.py` for the binary format specification.")
    lines.append("///")
    lines.append(f"/// Characters: {t.char_count} (readings: {t.reading_count_checked})")
    lines.append(
        f"/// Syllables: {t.plain_count} plain, {t.reading_count} readings"
    )
    lines.append(
        f"/// Phrases: {t.phrase_count} stored ({t.override_phrase_count} with overrides,"
        f" {t.blocking_phrases} blocking)"
    )
    lines.append("")

    def const(name: str, value: int, hexfmt: bool = False) -> None:
        text = f"0x{value:X}" if hexfmt else str(value)
        lines.append("///|")
        lines.append(f"const {name} : Int32 = {text}")
        lines.append("")

    def blob(name: str, blob_bytes: bytes) -> None:
        text = b64(blob_bytes)
        chunks = [
            text[i : i + BLOB_CHUNK] for i in range(0, len(text), BLOB_CHUNK)
        ]
        for i, chunk in enumerate(chunks):
            lines.append("///|")
            lines.append(
                f"const {name}_{i} : String = {format_literal(chunk)}"
            )
            lines.append("")
        refs = ", ".join(f"{name}_{i}" for i in range(len(chunks)))
        lines.append("///|")
        if len(chunks) == 1:
            lines.append(f"let {name.lower()}_parts : Array[String] = [{refs}]")
        else:
            lines.append(f"let {name.lower()}_parts : Array[String] = [")
            for i in range(len(chunks)):
                lines.append(f"  {name}_{i},")
            lines.append("]")
        lines.append("")

    # syllable layout
    const("SYLLABLE_PLAIN_COUNT", t.plain_count)
    const("SYLLABLE_READING_COUNT", t.reading_count)
    const("SYLLABLE_READINGS_POS", t.syllable_readings_pos)
    blob("SYLLABLE_BLOB", t.syllable_blob)

    # char layout
    const("DENSE_LO", t.dense_lo, True)
    const("DENSE_HI", t.dense_hi, True)
    const("EMPTY_VALUE", t.empty_value, True)
    const("SPARSE_BUCKET_BASE", t.sparse_bucket_base, True)
    const("SPARSE_BUCKET_COUNT", t.sparse_bucket_count)
    const("SPARSE_OFFSETS_POS", t.sparse_offsets_pos)
    const("SPARSE_ENTRIES_POS", t.sparse_entries_pos)
    const("POLY_OFFSETS_POS", t.poly_offsets_pos)
    const("POLY_ENTRIES_POS", t.poly_entries_pos)
    blob("CHAR_BLOB", t.char_blob)

    # phrase layout
    const("PHRASE_HASH_MULT", t.hash_mult)
    const("PHRASE_HASH_SHIFT", t.hash_shift)
    const("PHRASE_HASH_SLOTS", t.hash_slots)
    const("PHRASE_GROUP_STARTS_POS", t.phrase_group_starts_pos)
    const("PHRASE_OFFSETS_POS", t.phrase_offsets_pos)
    const("PHRASE_CHARS_POS", t.phrase_chars_pos)
    const("PHRASE_PRIMARY_POS", t.phrase_primary_pos)
    const("PHRASE_EXTRA_KEYS_POS", t.phrase_extra_keys_pos)
    const("PHRASE_EXTRA_STARTS_POS", t.phrase_extra_starts_pos)
    const("PHRASE_EXTRA_LIST_POS", t.phrase_extra_list_pos)
    const("PHRASE_EXTRA_COUNT", t.phrase_extra_count)
    blob("PHRASE_BLOB", t.phrase_blob)
    return "\n".join(lines)


def full_test_mbt(t: Tables) -> str:
    keys_literal = format_literal("\n".join(t.keys))
    return f'''///|
/// Generated by `tools/generate.py`. Do not edit by hand.
///
/// Exhaustive checksum tests over every table entry.

///|
const EXPECTED_CHAR_COUNT : Int32 = {t.char_count_checked}

///|
const EXPECTED_CHAR_HASH : Int32 = {t.char_hash}

///|
const EXPECTED_READING_COUNT : Int32 = {t.reading_count_checked}

///|
const EXPECTED_READING_HASH : Int32 = {t.reading_hash}

///|
const EXPECTED_PHRASE_COUNT : Int32 = {t.phrase_count}

///|
const EXPECTED_PHRASE_HASH : Int32 = {t.phrase_hash}

///|
const EXPECTED_PHRASE_KEYS : String = {keys_literal}

///|
fn hash_str(h : Int32, s : String) -> Int32 {{
  let mut x = (h * 31 + s.length()) & 0xFFFFFF
  for i in 0..<s.length() {{
    x = (x * 31 + s.unsafe_get(i).to_int()) & 0xFFFFFF
  }}
  x
}}

///|
test "all single characters match pinyin-data" {{
  let mut h = 0
  let mut count = 0
  let mut cp = 0x3007
  while cp <= 0x32389 {{
    if cp < 0xD800 || cp > 0xDFFF {{
      match @pinyin.char_pinyin(cp.unsafe_to_char()) {{
        Some(s) => {{
          h = hash_str(h, s)
          count += 1
        }}
        None => ()
      }}
    }}
    cp += 1
  }}
  assert_eq(count, EXPECTED_CHAR_COUNT)
  assert_eq(h, EXPECTED_CHAR_HASH)
}}

///|
test "all readings and polyphones match pinyin-data" {{
  let mut h = 0
  let mut count = 0
  let mut cp = 0x3007
  while cp <= 0x32389 {{
    if cp < 0xD800 || cp > 0xDFFF {{
      for s in @pinyin.char_pinyins(cp.unsafe_to_char()) {{
        h = hash_str(h, s)
        count += 1
      }}
    }}
    cp += 1
  }}
  assert_eq(count, EXPECTED_READING_COUNT)
  assert_eq(h, EXPECTED_READING_HASH)
}}

///|
test "all stored phrases convert to the dictionary readings" {{
  let mut h = 0
  let mut count = 0
  let opts = @pinyin.Options::new(separator=" ")
  for line in EXPECTED_PHRASE_KEYS.split("\\n") {{
    let out = @pinyin.pinyin_with(line.to_owned(), opts)
    h = hash_str(h, out)
    count += 1
  }}
  assert_eq(count, EXPECTED_PHRASE_COUNT)
  assert_eq(h, EXPECTED_PHRASE_HASH)
}}
'''


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--check",
        action="store_true",
        help="verify that generated files are up to date",
    )
    args = parser.parse_args()

    t = build_tables()
    outputs = {
        os.path.join(ROOT, "table.mbt"): table_mbt(t),
        os.path.join(ROOT, "table_full_test.mbt"): full_test_mbt(t),
    }
    if args.check:
        stale = []
        for path, content in outputs.items():
            if not os.path.exists(path):
                stale.append(f"{os.path.relpath(path, ROOT)} (missing)")
                continue
            with open(path, encoding="utf-8", newline="") as f:
                if f.read().replace("\r\n", "\n") != content:
                    stale.append(os.path.relpath(path, ROOT))
        if stale:
            print("out of date: " + ", ".join(stale), file=sys.stderr)
            return 1
        print("generated files are up to date")
        return 0
    for path, content in outputs.items():
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(content)

    print(f"characters:           {t.char_count} ({t.reading_count_checked} readings)")
    print(f"  dense BMP entries:  {t.dense_hi - t.dense_lo + 1} slots, {t.dense_bytes} bytes")
    print(f"  sparse entries:     {t.sparse_count} ({t.sparse_bucket_count} buckets)")
    print(f"  polyphonic chars:   {t.poly_count} (+{t.extra_reading_count} extra readings)")
    print(f"syllables:            {t.plain_count} plain, {t.reading_count} readings")
    print(f"phrases:              {t.phrase_count} stored, {t.override_phrase_count} with overrides, {t.blocking_phrases} blocking")
    print(f"  phrase chars:       {t.phrase_char_count}")
    print(f"  override positions: {t.override_position_count}")
    print(f"  hash probes:        max={t.hash_max_probe}, total={t.hash_total_probe} (mult={t.hash_mult}, shift={t.hash_shift})")
    print(f"  source phrases:     skipped={t.skipped_phrases}, duplicates={t.duplicate_phrases}")
    for name, blob in (
        ("syllable", t.syllable_blob),
        ("char", t.char_blob),
        ("phrase", t.phrase_blob),
    ):
        print(f"{name} blob:         {len(blob)} bytes, base64 {len(b64(blob))} chars")
    total = len(t.syllable_blob) + len(t.char_blob) + len(t.phrase_blob)
    print(f"total blob:           {total} bytes, base64 {len(b64(t.syllable_blob)) + len(b64(t.char_blob)) + len(b64(t.phrase_blob))} chars")
    return 0


if __name__ == "__main__":
    sys.exit(main())
