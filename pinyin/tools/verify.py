#!/usr/bin/env python3
"""Independently decode `table.mbt` and verify it against the source data.

This script does not import the generator.  It parses the layout constants and
base64 blobs from `table.mbt`, decodes the binary structures from scratch,
and checks that they reproduce `tools/data/pinyin.txt` and
`tools/data/phrase.txt` exactly.

Usage:
  python tools/verify.py
"""

from __future__ import annotations

import base64
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DATA = os.path.join(HERE, "data")

LETTERS = "abcdefghijklmnopqrstuvwxyzüê"
TONE_MARKS = {
    "ā": ("a", 1), "á": ("a", 2), "ǎ": ("a", 3), "à": ("a", 4),
    "ē": ("e", 1), "é": ("e", 2), "ě": ("e", 3), "è": ("e", 4),
    "ī": ("i", 1), "í": ("i", 2), "ǐ": ("i", 3), "ì": ("i", 4),
    "ō": ("o", 1), "ó": ("o", 2), "ǒ": ("o", 3), "ò": ("o", 4),
    "ū": ("u", 1), "ú": ("u", 2), "ǔ": ("u", 3), "ù": ("u", 4),
    "ǖ": ("ü", 1), "ǘ": ("ü", 2), "ǚ": ("ü", 3), "ǜ": ("ü", 4),
    "ń": ("n", 2), "ň": ("n", 3), "ǹ": ("n", 4), "ḿ": ("m", 2),
    "ế": ("ê", 2), "ề": ("ê", 4),
}
COMBINING = {"\u0304": 1, "\u0301": 2, "\u030c": 3, "\u0300": 4}


def fail(message: str) -> None:
    raise SystemExit("VERIFY FAILED: " + message)


def parse_syllable(s: str) -> tuple[str, int]:
    """Return (plain, tone) for a pinyin syllable."""
    tone = 0
    out = []
    i = 0
    while i < len(s):
        ch = s[i]
        if ch in TONE_MARKS:
            base, t = TONE_MARKS[ch]
            if tone:
                fail(f"multiple tone marks in {s!r}")
            tone = t
            out.append(base)
        elif ch in COMBINING:
            if tone:
                fail(f"multiple tone marks in {s!r}")
            tone = COMBINING[ch]
        else:
            out.append(ch)
        i += 1
    return "".join(out), tone


def load_source_chars() -> dict[int, list[str]]:
    entries: dict[int, list[str]] = {}
    line_re = re.compile(r"^U\+([0-9A-Fa-f]+):\s*([^#]+)")
    with open(os.path.join(DATA, "pinyin.txt"), encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            m = line_re.match(line)
            if not m:
                fail(f"cannot parse pinyin.txt line {raw!r}")
            cp = int(m.group(1), 16)
            entries[cp] = [r.strip() for r in m.group(2).split(",") if r.strip()]
    return entries


def load_source_phrases(
    valid_token,
) -> dict[str, list[str]]:
    phrases: dict[str, list[str]] = {}
    with open(os.path.join(DATA, "phrase.txt"), encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith("#") or ":" not in line:
                continue
            key, value = line.split(":", 1)
            key = key.strip()
            tokens = value.strip().split()
            if not key or not all(0x4E00 <= ord(c) <= 0x9FFF for c in key):
                continue
            if len(tokens) != len(key) or not all(valid_token(t) for t in tokens):
                cand = tokens[: len(key)]
                if len(cand) == len(key) and all(valid_token(t) for t in cand):
                    tokens = cand
                else:
                    continue
            phrases[key] = tokens
    return phrases


def parse_table() -> tuple[dict[str, int], dict[str, bytes]]:
    text = open(os.path.join(ROOT, "table.mbt"), encoding="utf-8").read()
    consts: dict[str, int] = {}
    for m in re.finditer(
        r"^const\s+([A-Z][A-Z0-9_]*)\s*:\s*(?:Int|Int32)\s*=\s*(0x[0-9A-Fa-f]+|\d+)\s*$",
        text,
        re.M,
    ):
        consts[m.group(1)] = int(m.group(2), 0)

    blobs: dict[str, list[tuple[int, str]]] = {}
    for m in re.finditer(
        r'^const\s+([A-Z][A-Z0-9_]*)_(\d+)\s*:\s*String\s*=\s*"([A-Za-z0-9+/=]*)"\s*$',
        text,
        re.M,
    ):
        blobs.setdefault(m.group(1), []).append((int(m.group(2)), m.group(3)))

    decoded: dict[str, bytes] = {}
    for name, chunks in blobs.items():
        chunks.sort()
        if [i for i, _ in chunks] != list(range(len(chunks))):
            fail(f"{name} chunks are not contiguous")
        b64 = "".join(s for _, s in chunks)
        if len(b64) % 4 != 0:
            fail(f"{name} base64 length {len(b64)} is not a multiple of 4")
        decoded[name] = base64.b64decode(b64, validate=True)
    return consts, decoded


def u16(blob: bytes, pos: int) -> int:
    return blob[pos] | (blob[pos + 1] << 8)


def decode_syllables(
    consts: dict[str, int], blob: bytes
) -> tuple[list[str], list[tuple[str, int]]]:
    pos = 0
    plains: list[str] = []
    for _ in range(consts["SYLLABLE_PLAIN_COUNT"]):
        n = blob[pos]
        pos += 1
        chars = []
        for _ in range(n):
            code = blob[pos]
            pos += 1
            if code >= len(LETTERS):
                fail(f"invalid plain letter code {code}")
            chars.append(LETTERS[code])
        plains.append("".join(chars))
    if pos != consts["SYLLABLE_READINGS_POS"]:
        fail(f"syllable readings start at {pos}, expected {consts['SYLLABLE_READINGS_POS']}")
    if len(set(plains)) != len(plains):
        fail("duplicate plain syllable")
    readings: list[tuple[str, int]] = []
    for _ in range(consts["SYLLABLE_READING_COUNT"]):
        v = u16(blob, pos)
        pos += 2
        pid = v & 0x1FF
        tone = v >> 9
        if pid >= len(plains) or tone > 4:
            fail(f"invalid syllable reading value {v}")
        readings.append((plains[pid], tone))
    if pos != len(blob) and pos + 1 != len(blob):
        fail(f"syllable blob has {len(blob) - pos} trailing bytes")
    return plains, readings


def decode_chars(
    consts: dict[str, int],
    blob: bytes,
    readings: list[tuple[str, int]],
) -> dict[int, tuple[int, list[int]]]:
    """Return cp -> (default reading id, extra reading ids)."""
    dense_lo = consts["DENSE_LO"]
    dense_hi = consts["DENSE_HI"]
    empty = consts["EMPTY_VALUE"]
    bucket_base = consts["SPARSE_BUCKET_BASE"]
    bucket_count = consts["SPARSE_BUCKET_COUNT"]
    n_readings = len(readings)

    out: dict[int, tuple[int, list[int]]] = {}
    dense_bytes = (dense_hi - dense_lo + 1) * 2
    if consts["SPARSE_OFFSETS_POS"] != dense_bytes:
        fail("sparse offsets do not start after the dense table")
    for idx in range(dense_hi - dense_lo + 1):
        v = u16(blob, idx * 2)
        if v == empty:
            continue
        cp = dense_lo + idx
        rid = v & 0x7FFF
        if rid >= n_readings:
            fail(f"dense U+{cp:04X}: reading id {rid} out of range")
        if (v & 0x8000) and rid >= n_readings:
            fail("bad poly flag")
        out[cp] = (rid, [])

    # Sparse entries.
    off_base = consts["SPARSE_OFFSETS_POS"]
    ent_base = consts["SPARSE_ENTRIES_POS"]
    if ent_base < off_base + (bucket_count + 1) * 2:
        fail("sparse entries overlap offsets")
    sparse_offsets = [u16(blob, off_base + i * 2) for i in range(bucket_count + 1)]
    if sparse_offsets[0] != 0 or sparse_offsets[-1] * 3 > consts["POLY_OFFSETS_POS"] - ent_base:
        fail("sparse offsets out of bounds")
    for b in range(bucket_count):
        lo, hi = sparse_offsets[b], sparse_offsets[b + 1]
        if lo > hi:
            fail(f"sparse bucket {b} offsets not monotonic")
        prev_low = -1
        for k in range(lo, hi):
            e = ent_base + k * 3
            low = blob[e]
            v = blob[e + 1] | (blob[e + 2] << 8)
            if low <= prev_low:
                fail(f"sparse bucket {b} entries not strictly sorted")
            prev_low = low
            cp = ((bucket_base + b) << 8) | low
            rid = v & 0x7FFF
            if v == empty or rid >= n_readings:
                fail(f"sparse U+{cp:04X}: invalid value {v}")
            if cp in out:
                fail(f"duplicate code point U+{cp:04X}")
            out[cp] = (rid, [])

    # Poly stream.
    poly_off_base = consts["POLY_OFFSETS_POS"]
    poly_ent_base = consts["POLY_ENTRIES_POS"]
    if poly_off_base != ent_base + sparse_offsets[-1] * 3:
        fail("poly offsets do not start after sparse entries")
    if poly_ent_base != poly_off_base + (bucket_count + 1) * 2:
        fail("poly entries do not start after poly offsets")
    poly_offsets = [u16(blob, poly_off_base + i * 2) for i in range(bucket_count + 1)]
    if poly_offsets[0] != 0 or poly_ent_base + poly_offsets[-1] != len(blob):
        fail("poly stream bounds mismatch")
    for b in range(bucket_count):
        lo, hi = poly_offsets[b], poly_offsets[b + 1]
        if lo > hi:
            fail(f"poly bucket {b} offsets not monotonic")
        p = lo
        prev_low = -1
        while p < hi:
            if p + 2 > hi:
                fail(f"poly bucket {b}: truncated entry")
            low = blob[poly_ent_base + p]
            count = blob[poly_ent_base + p + 1]
            if low <= prev_low:
                fail(f"poly bucket {b}: entries not sorted")
            prev_low = low
            if p + 2 + count * 2 > hi:
                fail(f"poly bucket {b}: entry exceeds bucket")
            extras = []
            for j in range(count):
                rid = u16(blob, poly_ent_base + p + 2 + j * 2)
                if rid >= n_readings:
                    fail(f"poly bucket {b}: reading id {rid} out of range")
                extras.append(rid)
            cp = ((bucket_base + b) << 8) | low
            if cp not in out:
                fail(f"poly entry for unknown code point U+{cp:04X}")
            if not extras:
                fail(f"poly entry for U+{cp:04X} has no extras")
            default, existing = out[cp]
            if existing:
                fail(f"duplicate poly entry for U+{cp:04X}")
            out[cp] = (default, extras)
            p += 2 + count * 2
        if p != hi:
            fail(f"poly bucket {b}: stream does not end on an entry boundary")
    return out


def decode_phrases(
    consts: dict[str, int],
    blob: bytes,
    n_readings: int,
) -> tuple[list[str], list[dict[int, int]]]:
    """Return (keys, overrides) where overrides maps position -> reading id."""
    slots = consts["PHRASE_HASH_SLOTS"]
    hash_table = [u16(blob, i * 2) for i in range(slots)]
    pos = slots * 2
    if pos != consts["PHRASE_GROUP_STARTS_POS"]:
        fail("group starts do not follow the hash table")
    gids = [v - 1 for v in hash_table if v != 0]
    if sorted(gids) != list(range(len(gids))):
        fail("hash table does not reference each group exactly once")
    n_groups = len(gids)
    group_starts = [u16(blob, pos + i * 2) for i in range(n_groups + 1)]
    if group_starts[0] != 0:
        fail("first group does not start at 0")
    pos += (n_groups + 1) * 2
    if pos != consts["PHRASE_OFFSETS_POS"]:
        fail("phrase offsets position mismatch")
    n_phrases = group_starts[-1]
    offsets = [u16(blob, pos + i * 2) for i in range(n_phrases + 1)]
    if offsets[0] != 0:
        fail("first phrase does not start at 0")
    for i in range(n_phrases):
        if offsets[i] > offsets[i + 1]:
            fail(f"phrase {i}: offsets not monotonic")
    pos += (n_phrases + 1) * 2
    if pos != consts["PHRASE_CHARS_POS"]:
        fail("phrase chars position mismatch")
    total_chars = offsets[-1]
    flat = [u16(blob, pos + i * 2) for i in range(total_chars)]
    pos += total_chars * 2
    if pos != consts["PHRASE_PRIMARY_POS"]:
        fail("phrase primary position mismatch")
    primary = [u16(blob, pos + i * 2) for i in range(n_phrases)]
    pos += n_phrases * 2
    if pos != consts["PHRASE_EXTRA_KEYS_POS"]:
        fail("phrase extra keys position mismatch")
    extra_count = consts["PHRASE_EXTRA_COUNT"]
    extra_keys = [u16(blob, pos + i * 2) for i in range(extra_count)]
    pos += extra_count * 2
    if pos != consts["PHRASE_EXTRA_STARTS_POS"]:
        fail("phrase extra starts position mismatch")
    extra_starts = [u16(blob, pos + i * 2) for i in range(extra_count + 1)]
    if extra_starts[0] != 0:
        fail("first extra range does not start at 0")
    pos += (extra_count + 1) * 2
    if pos != consts["PHRASE_EXTRA_LIST_POS"]:
        fail("phrase extra list position mismatch")
    extra_list = [u16(blob, pos + i * 2) for i in range(extra_starts[-1])]
    pos += extra_starts[-1] * 2
    if pos != len(blob) and pos + 1 != len(blob):
        fail(f"phrase blob has {len(blob) - pos} trailing bytes")

    if extra_keys != sorted(extra_keys):
        fail("extra keys not sorted")
    for i in range(extra_count):
        if extra_starts[i] > extra_starts[i + 1]:
            fail("extra starts not monotonic")
        if extra_keys[i] >= n_phrases:
            fail("extra key out of range")

    extra_map: dict[int, list[tuple[int, int]]] = {}
    for i, p in enumerate(extra_keys):
        items = []
        for q in range(extra_starts[i], extra_starts[i + 1]):
            ev = extra_list[q]
            items.append(((ev >> 11) & 0xF, ev & 0x7FF))
        extra_map[p] = items

    keys: list[str] = []
    overrides: list[dict[int, int]] = []
    for p in range(n_phrases):
        key = "".join(chr(cp) for cp in flat[offsets[p] : offsets[p + 1]])
        keys.append(key)
        v = primary[p]
        opos = (v >> 11) & 0xF
        orid = v & 0x7FF
        if (v & 0x8000) != 0:
            if p not in extra_map:
                fail(f"phrase {key!r}: extra flag without extra range")
            ov = {opos: orid}
            for epos, erid in extra_map[p]:
                if epos in ov:
                    fail(f"phrase {key!r}: duplicate override position {epos}")
                ov[epos] = erid
        elif opos == 15:
            if p in extra_map:
                fail(f"phrase {key!r}: sentinel with extra range")
            ov = {}
        else:
            if p in extra_map:
                fail(f"phrase {key!r}: unexpected extra range")
            ov = {opos: orid}
        for j, rid in ov.items():
            if j >= len(key) or rid >= n_readings:
                fail(f"phrase {key!r}: override ({j}, {rid}) out of range")
        overrides.append(ov)

    # Verify bigram grouping and hash lookups.
    def pair(key: str) -> tuple[int, int]:
        return (ord(key[0]), ord(key[1]))

    mult = consts["PHRASE_HASH_MULT"]
    shift = consts["PHRASE_HASH_SHIFT"]
    mask = slots - 1
    for g in range(n_groups):
        start, end = group_starts[g], group_starts[g + 1]
        if start >= end:
            fail(f"empty group {g}")
        p0 = pair(keys[start])
        for p in range(start + 1, end):
            if pair(keys[p]) != p0:
                fail(f"group {g} mixes bigrams")
            if len(keys[p]) > len(keys[p - 1]):
                fail(f"group {g} not ordered by length descending")
        k = (p0[0] - 0x4E00) * 33 + (p0[1] - 0x4E00)
        h = ((k * mult) >> shift) & mask
        probes = 0
        while True:
            v = hash_table[h]
            if v == 0:
                fail(f"group {g} {p0} not found in hash table")
            if v - 1 == g:
                break
            h = (h + 1) & mask
            probes += 1
            if probes > slots:
                fail("hash table full")
    return keys, overrides


def hash_str(h: int, s: str) -> int:
    x = (h * 31 + len(s)) & 0xFFFFFF
    for ch in s:
        x = (x * 31 + ord(ch)) & 0xFFFFFF
    return x


def verify() -> None:
    consts, blobs = parse_table()
    plains, readings = decode_syllables(consts, blobs["SYLLABLE_BLOB"])
    chars = decode_chars(consts, blobs["CHAR_BLOB"], readings)
    phrase_keys, phrase_overrides = decode_phrases(
        consts, blobs["PHRASE_BLOB"], len(readings)
    )

    reading_strings = [
        plain + ("" if tone == 0 else str(tone)) for plain, tone in readings
    ]
    # Map (plain, tone) -> reading id.
    reading_id = {(plain, tone): i for i, (plain, tone) in enumerate(readings)}
    if len(reading_id) != len(readings):
        fail("duplicate syllable readings")
    for plain in plains:
        parse_syllable(plain)

    # ---- characters ----
    source_chars = load_source_chars()
    if set(chars) != set(source_chars):
        extra = sorted(set(chars) - set(source_chars))[:10]
        missing = sorted(set(source_chars) - set(chars))[:10]
        fail(
            f"character set mismatch: extra={[hex(c) for c in extra]} "
            f"missing={[hex(c) for c in missing]}"
        )
    char_default: dict[int, tuple[str, int]] = {}
    for cp, rs in source_chars.items():
        want = []
        for r in rs:
            tok = parse_syllable(r)
            if tok not in reading_id:
                fail(f"U+{cp:04X}: syllable {r!r} missing from syllable table")
            want.append(reading_id[tok])
        default, extras = chars[cp]
        if default != want[0]:
            fail(
                f"U+{cp:04X}: default reading id {default} != {want[0]} ({rs[0]!r})"
            )
        if extras != want[1:]:
            fail(f"U+{cp:04X}: extra reading ids {extras} != {want[1:]}")
        char_default[cp] = readings[default]

    # ---- phrases ----
    def valid_token(tok: str) -> bool:
        plain, tone = parse_syllable(tok)
        if tone == 0:
            return plain in set(plains)
        return (plain, tone) in reading_id

    source_phrases = load_source_phrases(valid_token)
    stored: dict[str, list[str]] = {}
    for key, ov in zip(phrase_keys, phrase_overrides):
        if key not in source_phrases:
            fail(f"stored phrase {key!r} is not in the source dictionary")
        rs = []
        for j, ch in enumerate(key):
            cp = ord(ch)
            if j in ov:
                rs.append(readings[ov[j]])
            else:
                if cp not in char_default:
                    fail(f"phrase {key!r}: char U+{cp:04X} has no reading")
                rs.append(char_default[cp])
        want = [parse_syllable(r) for r in source_phrases[key]]
        if rs != want:
            fail(f"phrase {key!r}: decoded {rs} != source {want}")
        stored[key] = source_phrases[key]

    # Simulate longest-match conversion over every dictionary entry.
    by_first: dict[str, list[str]] = {}
    for key in stored:
        by_first.setdefault(key[0], []).append(key)
    for lst in by_first.values():
        lst.sort(key=len, reverse=True)

    for key, want in source_phrases.items():
        out: list[str] = []
        i = 0
        while i < len(key):
            match = None
            for cand in by_first.get(key[i], ()):
                if len(cand) <= len(key) - i and key[i : i + len(cand)] == cand:
                    match = cand
                    break
            if match is None:
                out.append(char_default[ord(key[i])])
                i += 1
            else:
                out.extend(parse_syllable(r) for r in stored[match])
                i += len(match)
        want = [parse_syllable(r) for r in want]
        if out != want:
            fail(
                f"phrase {key!r}: stored table converts to {out}, expected {want}"
            )

    # ---- checksums in table_full_test.mbt ----
    test_text = open(
        os.path.join(ROOT, "table_full_test.mbt"), encoding="utf-8"
    ).read()

    def expected(name: str) -> int:
        m = re.search(rf"const {name} : (?:Int|Int32) = (\d+)", test_text)
        if not m:
            fail(f"missing {name} in table_full_test.mbt")
        return int(m.group(1))

    h, count = 0, 0
    for cp in sorted(source_chars):
        h = hash_str(h, source_chars[cp][0])
        count += 1
    if count != expected("EXPECTED_CHAR_COUNT") or h != expected("EXPECTED_CHAR_HASH"):
        fail("character checksum mismatch")

    h, count = 0, 0
    for cp in sorted(source_chars):
        for r in source_chars[cp]:
            h = hash_str(h, r)
            count += 1
    if count != expected("EXPECTED_READING_COUNT") or h != expected("EXPECTED_READING_HASH"):
        fail("reading checksum mismatch")

    h = 0
    for key in phrase_keys:
        h = hash_str(h, " ".join(stored[key]))
    if len(phrase_keys) != expected("EXPECTED_PHRASE_COUNT") or h != expected("EXPECTED_PHRASE_HASH"):
        fail("phrase checksum mismatch")

    print(f"syllables:  {len(plains)} plain, {len(readings)} readings")
    print(f"characters: {len(chars)} verified against pinyin.txt")
    print(f"phrases:    {len(phrase_keys)} stored, {len(source_phrases)} source entries converted correctly")
    print("blobs:      " + ", ".join(f"{k}={len(v)}B" for k, v in blobs.items()))
    print("table verified")


if __name__ == "__main__":
    verify()
