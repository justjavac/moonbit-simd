import collections


def parse(path):
    data = collections.defaultdict(dict)
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if "|" not in line:
            continue
        parts = line.split("|")
        if parts[0] not in ("CHUNKS", "CHAR", "SCALE"):
            continue
        kind, case, lib = parts[0], parts[1], parts[2]
        kv = dict(p.split("=", 1) for p in parts[3:])
        data[(kind, case)][lib] = (
            int(kv["chars"]),
            int(kv["iters"]),
            float(kv["us"]),
            float(kv["ns_per_char"]),
            float(kv["mchars_per_s"]),
        )
    return data


labels = [
    ("CHUNKS", "prose", "prose (100-char chunks)"),
    ("CHUNKS", "phrase", "phrase corpus (100-char chunks)"),
    ("CHUNKS", "single", "single chars (100-char chunks)"),
    ("CHUNKS", "mixed", "mixed ASCII/Han (100-char chunks)"),
    ("CHAR", "all_readings", "char_pinyins all readings"),
]
for target in ("js", "native"):
    d = parse(f"out_{target}.txt")
    print(f"### {target}\n")
    print(
        "| Case | chars | justjavac ns/char | walkzzz ns/char | toolkit ns/char | vs walkzzz | vs toolkit |"
    )
    print("|---|---:|---:|---:|---:|---:|---:|")
    for key in labels:
        row = d[(key[0], key[1])]
        chars = row["justjavac/pinyin"][0]
        m = row["justjavac/pinyin"][3]
        w = row["walkzzz/pinyin"][3]
        t = row["wjhfather/pinyin-toolkit"][3]
        print(
            f"| {key[2]} | {chars} | {m:.1f} | {w:.1f} | {t:.1f} | {w/m:.2f}x | {t/m:.2f}x |"
        )
    print()
    print("| Single-call length | justjavac ns/char | walkzzz ns/char | toolkit ns/char |")
    print("|---:|---:|---:|---:|")
    for ln in (1000, 2000, 4000, 8000):
        row = d[("SCALE", f"len={ln}")]
        print(
            f"| {ln} | {row['justjavac/pinyin'][3]:.1f} | {row['walkzzz/pinyin'][3]:.1f} | {row['wjhfather/pinyin-toolkit'][3]:.1f} |"
        )
    print()
    print("Throughput (Mchars/s):")
    print("| Case | justjavac | walkzzz | toolkit |")
    print("|---|---:|---:|---:|")
    for key in labels:
        row = d[(key[0], key[1])]
        print(
            f"| {key[2]} | {row['justjavac/pinyin'][4]:.2f} | {row['walkzzz/pinyin'][4]:.2f} | {row['wjhfather/pinyin-toolkit'][4]:.2f} |"
        )
    print()
