#!/usr/bin/env python3
"""Bundle the game scripts with the mock engine and run the bot playthrough.

    python3 tools/run_tests.py /path/to/luau [tests/other_harness.luau]

The game's modules are wrapped in functions (so each gets its own `script`),
the mock engine supplies Instance, Vector3, task and friends, and
tests/playthrough.luau drives bots through whole rounds in virtual time.
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODULES = {
    "Config": "src/ReplicatedStorage/Shared/Config.luau",
    "Layout": "src/ReplicatedStorage/Shared/Layout.luau",
    "HudLayout": "src/ReplicatedStorage/Shared/HudLayout.luau",
    "Build": "src/ServerScriptService/Evermall/Build.luau",
    "Decor": "src/ServerScriptService/Evermall/Decor.luau",
    "Analytics": "src/ServerScriptService/Evermall/Analytics.luau",
    "Data": "src/ServerScriptService/Evermall/Data.luau",
    "Lobby": "src/ServerScriptService/Evermall/Lobby.luau",
    "Mall": "src/ServerScriptService/Evermall/Mall.luau",
    "Manager": "src/ServerScriptService/Evermall/Manager.luau",
    "Main": "src/ServerScriptService/Evermall/Main.server.luau",
    "Client": "src/StarterPlayer/StarterPlayerScripts/Client.client.luau",
}


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


def main():
    luau = sys.argv[1] if len(sys.argv) > 1 else "luau"
    harness = sys.argv[2] if len(sys.argv) > 2 else "tests/playthrough.luau"
    out = ["local Mock = (function()", read("tests/mock_roblox.luau"), "end)()", "local modules = {}"]
    for name, rel in MODULES.items():
        # `export type` is only legal at the top of a real module.
        source = re.sub(r"(?m)^export type ", "type ", read(rel))
        out += ['modules["%s"] = function(script)' % name, source, "end"]
    out.append(read(harness))
    bundle = os.path.join(ROOT, "tests", "_bundle.luau")
    with open(bundle, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    return subprocess.call([luau, bundle])


if __name__ == "__main__":
    sys.exit(main())
