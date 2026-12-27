#!/usr/bin/env python3
"""Compile every script with the real Luau compiler and report head room.

The type checker does not catch compile-time limits. The one that matters here
is 200 local registers per function, which a long script's top level can run
into (Client.client.luau did, inside the test harness, which adds its own
names on top). For each file this compiles the source as it is,
then again with extra top-level locals added (ones that are used: the compiler
drops unused ones) to find out how many more names the top level could hold.

usage: python3 tools/check_compile.py /path/to/luau
"""
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
MIN_HEADROOM = 8


def compiles(luau: str, source: str) -> str:
    """Return '' if the source compiles, else the compiler's message."""
    assert "]==========]" not in source
    probe = "local f, err = loadstring([==========[\n" + source + "]==========])\nif not f then print('COMPILE ERROR: ' .. tostring(err)) end\n"
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False) as handle:
        handle.write(probe)
    out = subprocess.run([luau, handle.name], capture_output=True, text=True)
    pathlib.Path(handle.name).unlink()
    text = (out.stdout + out.stderr).strip()
    return text


def padding(count: int) -> str:
    """`count` extra top-level locals the compiler has to keep: each is captured
    by a function, so none can be dropped as unused."""
    lines = [f"local _pad{i} = {{}}" for i in range(count)]
    for start in range(0, count, 40):
        names = ", ".join(f"_pad{i}" for i in range(start, min(start + 40, count)))
        lines.append(f"local function _keep{start}() return {names} end")
    return "\n".join(lines) + "\n"


def main() -> int:
    luau = sys.argv[1]
    failed = False
    for path in sorted((ROOT / "src").rglob("*.luau")):
        source = path.read_text()
        problem = compiles(luau, source)
        if problem:
            print(f"FAIL {path.relative_to(ROOT)}: {problem}")
            failed = True
            continue
        room = 0
        for extra in (4, 8, 16, 32, 64):
            # At the top, so it also works for modules (nothing may follow their return).
            padded = padding(extra) + source
            if compiles(luau, padded):
                break
            room = extra
        note = "64 or more" if room == 64 else f"at least {room}"
        flag = "" if room >= MIN_HEADROOM else "  <-- NEARLY FULL: put new code in a do-block or a module"
        print(f"ok   {path.relative_to(ROOT)}: room for {note} more top-level locals{flag}")
        if room < MIN_HEADROOM:
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
