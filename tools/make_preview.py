#!/usr/bin/env python3
"""Turn tests/dump_map.luau output into the data file for the 3D browser preview.

    python3 tools/run_tests.py /path/to/luau tests/dump_map.luau > /tmp/map.tsv
    python3 tools/make_preview.py /tmp/map.tsv build/preview/parts.json

build/preview/index.html loads parts.json and draws every part as a box.
"""
import json
import sys

rows = []
for line in open(sys.argv[1], encoding="utf-8"):
    f = line.rstrip("\n").split("\t")
    if f[0] != "PART":
        continue
    rows.append([f[1]] + [float(v) for v in f[2:9]] + [int(v) for v in f[9:13]] + [f[13], f[14], float(f[15])])
with open(sys.argv[2], "w", encoding="utf-8") as out:
    out.write("[\n" + ",\n".join(json.dumps(r, separators=(",", ":"), ensure_ascii=False) for r in rows) + "\n]\n")
print("wrote", sys.argv[2], len(rows), "parts")
