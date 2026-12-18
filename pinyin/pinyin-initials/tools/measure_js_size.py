#!/usr/bin/env python3
"""Measure the real JS bundle increment of the TABLE constant.

Method (from the task's acceptance criteria):

1. Build a tiny executable compiled to JS with `const TABLE : String = ""`
   and a function that references it -> record artifact size (baseline).
2. Replace the constant with the real base64 table -> build again.
3. Difference = real JS increment.

The probe module lives in a temporary directory, so the repository is not
modified.

It also builds the real `src/examples/basic` executable to JS and checks that
the base64 literal appears exactly once: the MoonBit JS backend inlines a
`const` string at every reference, so a library that indexes `TABLE` in
several places would otherwise ship several copies of the table.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

MOON_MOD = """name = "probe/size"

version = "0.1.0"

source = "src"

supported_targets = "js"
"""

MOON_PKG = """pkgtype(kind: "executable")
"""

MAIN_TEMPLATE = """const TABLE : String = {table}

fn table_len() -> Int {{
  TABLE.length()
}}

fn main {{
  println(table_len())
}}
"""


def extract_table() -> str:
    text = open(os.path.join(ROOT, "src", "table.mbt"), encoding="utf-8").read()
    m = re.search(r'const TABLE : String = "([^"]*)"', text)
    if not m:
        raise SystemExit("cannot find TABLE literal in src/table.mbt")
    return m.group(1)


def build_probe(probe_dir: str, table_literal: str) -> int:
    src_dir = os.path.join(probe_dir, "src")
    os.makedirs(src_dir, exist_ok=True)
    with open(os.path.join(probe_dir, "moon.mod"), "w", encoding="utf-8") as f:
        f.write(MOON_MOD)
    with open(os.path.join(src_dir, "moon.pkg"), "w", encoding="utf-8") as f:
        f.write(MOON_PKG)
    with open(os.path.join(src_dir, "main.mbt"), "w", encoding="utf-8") as f:
        f.write(MAIN_TEMPLATE.format(table=table_literal))

    result = subprocess.run(
        ["moon", "build", "--target", "js", "--release"],
        cwd=probe_dir,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        sys.stderr.write(result.stdout)
        sys.stderr.write(result.stderr)
        raise SystemExit("moon build failed for size probe")

    js_files = []
    for dirpath, _dirnames, filenames in os.walk(os.path.join(probe_dir, "_build")):
        for name in filenames:
            if name.endswith(".js"):
                js_files.append(os.path.join(dirpath, name))
    if len(js_files) != 1:
        raise SystemExit(f"expected one JS artifact, found {js_files}")
    return os.path.getsize(js_files[0])


def build_example() -> tuple[int, int]:
    """Build src/examples/basic to JS and return (artifact bytes, TABLE copies)."""
    out_dir = tempfile.mkdtemp(prefix="pinyin-example-")
    try:
        result = subprocess.run(
            [
                "moon",
                "build",
                "--target",
                "js",
                "--release",
                "--target-dir",
                out_dir,
                "src/examples/basic",
            ],
            cwd=ROOT,
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            sys.stderr.write(result.stdout)
            sys.stderr.write(result.stderr)
            raise SystemExit("moon build failed for the JS example")
        js_files = []
        for dirpath, _dirnames, filenames in os.walk(out_dir):
            for name in filenames:
                if name.endswith(".js"):
                    js_files.append(os.path.join(dirpath, name))
        if len(js_files) != 1:
            raise SystemExit(f"expected one JS artifact, found {js_files}")
        data = open(js_files[0], "rb").read()
        b64 = extract_table().encode("ascii")
        return len(data), data.count(b64)
    finally:
        shutil.rmtree(out_dir, ignore_errors=True)


def main() -> int:
    b64 = extract_table()
    probe_dir = tempfile.mkdtemp(prefix="pinyin-size-")
    try:
        baseline = build_probe(probe_dir, '""')
        with_table = build_probe(probe_dir, f'"{b64}"')
    finally:
        shutil.rmtree(probe_dir, ignore_errors=True)

    increment = with_table - baseline
    example_bytes, copies = build_example()
    print(f"TABLE base64 chars:   {len(b64)}")
    print(f"baseline JS bytes:    {baseline}")
    print(f"with TABLE JS bytes:  {with_table}")
    print(f"JS increment (raw):   {increment} bytes")
    print(f"ratio to base64:      {increment / len(b64):.4f}x")
    print(f"limit 6 KB (6144 B):  {'PASS' if increment <= 6144 else 'FAIL'}")
    print(f"limit 6 KB (6000 B):  {'PASS' if increment <= 6000 else 'FAIL'}")
    print(f"example JS bytes:     {example_bytes}")
    print(f"TABLE copies in example JS: {copies} (must be 1)")
    ok = increment <= 6144 and copies == 1
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
