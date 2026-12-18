#!/usr/bin/env python3
"""Independently decode `src/table.mbt` and verify it against the source data.

Usage:
  python tools/verify.py                 # verify table integrity
  python tools/verify.py FILE [FILE...]  # also print coverage stats for UTF-8 text files
"""

from __future__ import annotations

import base64
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

from generate import (  # noqa: E402
    ALPHABET,
    BUCKET_LO,
    BUCKET_COUNT,
    COARSE_COUNT,
    COARSE_SIZE,
    COARSE_STEP,
    DIRECT_CODES,
    EXCEPTIONS,
    HEADER_SIZE,
    gb2312_level1,
    parse_source,
)

BUCKET_BASE = BUCKET_LO
ESCAPE_BASE = DIRECT_CODES
LETTER_COUNT = len(ALPHABET)


def load_table() -> dict[int, str]:
    text = open(os.path.join(ROOT, "src", "table.mbt"), encoding="utf-8").read()
    m = re.search(r'const TABLE : String = "([^"]*)"', text)
    if not m:
        raise SystemExit("cannot find TABLE literal in src/table.mbt")
    b64 = m.group(1)
    if len(b64) % 4 != 0:
        raise SystemExit(f"base64 length {len(b64)} is not a multiple of 4")
    blob = base64.b64decode(b64, validate=True)

    entries: dict[int, str] = {}
    coarse = []
    for k in range(COARSE_COUNT):
        coarse.append((blob[k * 2] << 8) | blob[k * 2 + 1])
    offset = HEADER_SIZE
    for bucket in range(BUCKET_COUNT):
        if bucket % COARSE_STEP == 0:
            expected = coarse[bucket // COARSE_STEP]
            if expected != offset - HEADER_SIZE:
                raise SystemExit(
                    f"coarse offset for bucket {bucket} is {expected}, expected {offset - HEADER_SIZE}"
                )
        byte_len = blob[COARSE_SIZE + bucket * 2]
        first_low = blob[COARSE_SIZE + bucket * 2 + 1]
        end = offset + byte_len
        if byte_len == 0:
            if first_low != 0:
                raise SystemExit(f"empty bucket {bucket} has non-zero first_low")
            continue
        pos = offset
        cur = ((BUCKET_BASE + bucket) << 8) | first_low
        code = blob[pos]
        pos += 1
        if code >= len(ALPHABET):
            raise SystemExit(f"bucket {bucket}: first letter index {code} out of range")
        if cur in entries:
            raise SystemExit(f"duplicate code point U+{cur:04X}")
        entries[cur] = ALPHABET[code]
        while pos < end:
            code = blob[pos]
            pos += 1
            if code < ESCAPE_BASE:
                delta = code // LETTER_COUNT + 1
                li = code % LETTER_COUNT
            else:
                li = code - ESCAPE_BASE
                if li >= LETTER_COUNT:
                    raise SystemExit(f"bucket {bucket}: invalid escape code {code}")
                delta = 0
                shift = 0
                while True:
                    if pos >= end:
                        raise SystemExit(f"bucket {bucket}: truncated varint")
                    v = blob[pos]
                    pos += 1
                    delta |= (v & 0x7F) << shift
                    if v < 128:
                        break
                    shift += 7
            cur += delta
            if (cur >> 8) - BUCKET_BASE != bucket:
                raise SystemExit(f"bucket {bucket}: code point U+{cur:04X} left its bucket")
            if cur in entries:
                raise SystemExit(f"duplicate code point U+{cur:04X}")
            entries[cur] = ALPHABET[li]
        offset = end
    if offset != len(blob):
        raise SystemExit(f"payload ends at {offset}, blob has {len(blob)} bytes")
    return entries


def verify() -> dict[int, str]:
    source = parse_source(os.path.join(HERE, "kMandarin_8105.txt"))
    entries = load_table()
    level1 = gb2312_level1()

    expected = {cp: source[cp] for cp in level1 if cp in source}
    for ch in EXCEPTIONS:
        cp = ord(ch)
        if cp in level1:
            raise SystemExit(f"exception {ch} is already level 1")
        expected[cp] = source[cp]

    if set(entries) != set(expected):
        extra = sorted(set(entries) - set(expected))
        missing = sorted(set(expected) - set(entries))
        raise SystemExit(
            f"table character set mismatch: extra={[hex(c) for c in extra[:10]]} "
            f"missing={[hex(c) for c in missing[:10]]}"
        )
    for cp in sorted(entries):
        if entries[cp] != expected[cp]:
            raise SystemExit(
                f"U+{cp:04X} {chr(cp)}: table says {entries[cp]}, source says {expected[cp]}"
            )
    return entries


def coverage(entries: dict[int, str], paths: list[str]) -> None:
    for path in paths:
        text = open(path, encoding="utf-8").read()
        han = [ch for ch in text if 0x3400 <= ord(ch) <= 0x9FFF]
        distinct = sorted(set(han))
        missing_distinct = [ch for ch in distinct if ord(ch) not in entries]
        missing_occurrences = sum(1 for ch in han if ord(ch) not in entries)
        pct_distinct = 100.0 * (len(distinct) - len(missing_distinct)) / len(distinct)
        pct_occurrences = 100.0 * (len(han) - missing_occurrences) / len(han)
        print(f"text: {path}")
        print(f"  han characters: {len(han)}, distinct: {len(distinct)}")
        print(
            f"  missing distinct: {len(missing_distinct)} "
            f"({pct_distinct:.2f}% distinct covered)"
        )
        print(
            f"  missing occurrences: {missing_occurrences} "
            f"({pct_occurrences:.2f}% occurrences covered)"
        )
        if missing_distinct:
            print("  missing chars: " + "".join(missing_distinct))


def main() -> int:
    entries = verify()
    print(f"table verified: {len(entries)} entries match kMandarin_8105.txt")
    if len(sys.argv) > 1:
        coverage(entries, sys.argv[1:])
    return 0


if __name__ == "__main__":
    sys.exit(main())
