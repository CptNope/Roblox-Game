#!/usr/bin/env python3
"""Package src/ into a Roblox place file (Evermall.rbxlx) that opens in Roblox Studio.

Uses the same file-name rules as Rojo:
    Name.luau          -> ModuleScript
    Name.server.luau   -> Script
    Name.client.luau   -> LocalScript
    a folder           -> Folder (or the service, at the top level)

Also writes sourcemap.json so luau-lsp can type-check the project.

    python3 tools/build_place.py            # from the project root
"""
import json
import os
import sys
from xml.sax.saxutils import escape

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")
OUT = os.path.join(ROOT, "build", "Evermall.rbxlx")

# Top-level folders in src/ map to services. Nested entries are child containers
# that must be a specific class rather than a plain Folder.
SERVICES = ["Workspace", "Lighting", "ReplicatedStorage", "ServerScriptService", "StarterPlayer"]
SPECIAL_CLASSES = {("StarterPlayer", "StarterPlayerScripts"): "StarterPlayerScripts"}

# Properties set on the services themselves.
#   Workspace.StreamingEnabled off: the client scripts expect the whole mall to
#     be there (ceiling lights, phones, spectating), and it is only ~1,100 parts.
#   Lighting.Technology 4 (Future): lamps light and shade properly, which a dark
#     mall depends on. It cannot be set from a script, only in the place file.
SERVICE_PROPERTIES = {
    "Workspace": ['<bool name="StreamingEnabled">false</bool>'],
    "Lighting": ['<token name="Technology">4</token>'],
}

_next_ref = 0


def ref():
    global _next_ref
    _next_ref += 1
    return "RBX%08d" % _next_ref


def cdata(text):
    # "]]>" cannot appear inside a CDATA section, so split it across two.
    return "<![CDATA[" + text.replace("]]>", "]]]]><![CDATA[>") + "]]>"


def script_kind(filename):
    if filename.endswith(".server.luau"):
        return "Script", filename[: -len(".server.luau")]
    if filename.endswith(".client.luau"):
        return "LocalScript", filename[: -len(".client.luau")]
    if filename.endswith(".luau"):
        return "ModuleScript", filename[: -len(".luau")]
    return None, None


def build(path, name, class_name, parents):
    """Return (xml lines, sourcemap node) for a directory."""
    lines = ['<Item class="%s" referent="%s">' % (class_name, ref())]
    extra = "".join(SERVICE_PROPERTIES.get(name, [])) if not parents else ""
    lines.append('<Properties><string name="Name">%s</string>%s</Properties>' % (escape(name), extra))
    node = {"name": name, "className": class_name, "children": []}
    if os.path.isdir(path):
        for entry in sorted(os.listdir(path)):
            full = os.path.join(path, entry)
            if os.path.isdir(full):
                child_class = SPECIAL_CLASSES.get((name, entry), "Folder")
                child_lines, child_node = build(full, entry, child_class, parents + [name])
                lines += child_lines
                node["children"].append(child_node)
            else:
                kind, script_name = script_kind(entry)
                if not kind:
                    continue
                with open(full, encoding="utf-8") as f:
                    source = f.read()
                lines.append('<Item class="%s" referent="%s">' % (kind, ref()))
                lines.append("<Properties>")
                lines.append('<string name="Name">%s</string>' % escape(script_name))
                lines.append('<ProtectedString name="Source">%s</ProtectedString>' % cdata(source))
                lines.append("</Properties>")
                lines.append("</Item>")
                node["children"].append(
                    {"name": script_name, "className": kind, "filePaths": [os.path.relpath(full, ROOT)]}
                )
    lines.append("</Item>")
    return lines, node


def main():
    out = ['<roblox version="4">']
    sourcemap = {"name": "Evermall", "className": "DataModel", "children": []}
    for service in SERVICES:
        lines, node = build(os.path.join(SRC, service), service, service, [])
        out += lines
        sourcemap["children"].append(node)
    out.append("</roblox>")

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out) + "\n")
    with open(os.path.join(ROOT, "sourcemap.json"), "w", encoding="utf-8") as f:
        json.dump(sourcemap, f, indent=1)
    print("wrote", os.path.relpath(OUT, ROOT), "(%d bytes)" % os.path.getsize(OUT))


if __name__ == "__main__":
    sys.exit(main())
