#!/usr/bin/env python3
"""Draw a top-down floor plan of one generated mall from tests/dump_map.luau output."""
import math
import sys
from PIL import Image, ImageDraw, ImageFont

src, out = sys.argv[1], sys.argv[2]
S = 5  # pixels per stud
PAD = 60
W, H = 280 * S + PAD * 2, 320 * S + PAD * 2 + 120
img = Image.new("RGB", (W, H), (16, 16, 20))
d = ImageDraw.Draw(img)


def font(size, bold=False):
    for name in (["DejaVuSans-Bold.ttf"] if bold else []) + ["DejaVuSans.ttf"]:
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def pt(x, z):
    return (PAD + x * S, PAD + z * S)


def rect(x, z, sx, sz, yaw, fill, outline=None):
    c, s = math.cos(yaw), math.sin(yaw)
    pts = []
    for ax, az in ((-sx / 2, -sz / 2), (sx / 2, -sz / 2), (sx / 2, sz / 2), (-sx / 2, sz / 2)):
        # local X axis is (cos, sin) in world XZ; local Z is perpendicular
        pts.append(pt(x + ax * c - az * s, z + ax * s + az * c))
    d.polygon(pts, fill=fill, outline=outline)


parts, code = [], ""
for line in open(src, encoding="utf-8"):
    f = line.rstrip("\n").split("\t")
    if f[0] == "CODE":
        code = f[1]
    elif f[0] == "PART":
        parts.append(dict(name=f[1], x=float(f[2]), y=float(f[3]), z=float(f[4]), sx=float(f[5]), sy=float(f[6]),
                          sz=float(f[7]), yaw=float(f[8]), color=(int(f[9]), int(f[10]), int(f[11])), solid=f[12] == "1",
                          text=f[13] if len(f) > 13 else ""))

SKIP = {"Ceiling", "LightPanel", "StoreLight", "Lintel", "MarketLight", "WorkLight", "OfficeLight", "LostLight",
        "BoothTop", "LampShade", "Clock", "Monitor", "StoreSign", "FreezerGlow",
        "HangingSign", "AisleSign", "SignRod", "AtriumSign", "AtriumTrim", "DoorTrim", "DisplayCase", "DisplayShelf", "Rug"}
order = {"Floor": 0, "Wall": 5, "Shutter": 6}
for p in sorted(parts, key=lambda p: (order.get(p["name"], 2), p["y"])):
    n = p["name"]
    if n in SKIP:
        continue
    col = p["color"]
    if n == "Floor":
        col = tuple(int(c * 0.55) for c in col)
    if n == "Wall":
        col = (235, 232, 222)
    if n == "Shutter":
        rect(p["x"], p["z"], p["sx"], 1.2, p["yaw"], (120, 130, 150))
        continue
    rect(p["x"], p["z"], p["sx"], p["sz"], p["yaw"], col)

MARK = {"Fuse": ((255, 214, 70), "F"), "Battery": ((110, 255, 150), "B"), "SaleTag": (None, "S"),
        "Register": ((120, 255, 150), "R"), "Keypad": ((120, 220, 255), "K"), "ClaimDesk": ((255, 200, 110), "L"),
        "Breaker": ((255, 160, 80), "M"), "StampMachine": ((120, 220, 255), "2"), "Directory": ((255, 255, 255), "D"),
        "BoothCurtain": ((200, 70, 90), "H"), "ExitLight": ((235, 245, 255), "X"), "LostItem": (None, "P"),
        "Phone": ((255, 205, 70), "T"), "TimeClock": ((255, 150, 60), "C")}
fm = font(15, True)
for p in parts:
    if p["name"] in MARK:
        col, letter = MARK[p["name"]]
        col = col or p["color"]
        x, y = pt(p["x"], p["z"])
        d.ellipse((x - 11, y - 11, x + 11, y + 11), fill=col, outline=(0, 0, 0), width=2)
        d.text((x, y), letter, fill=(0, 0, 0), font=fm, anchor="mm")

fs = font(11, True)
for p in parts:
    if p["name"] == "StoreSign" and p["text"]:
        x, y = pt(p["x"], p["z"])
        tw = d.textlength(p["text"], font=fs)
        d.rectangle((x - tw / 2 - 3, y - 8, x + tw / 2 + 3, y + 8), fill=(0, 0, 0))
        d.text((x, y), p["text"], fill=(255, 220, 140), font=fs, anchor="mm")

ft = font(22, True)
fl = font(14)
d.text((PAD, 18), "EVERMALL  ·  one generated floor plan (it is different every dream)", fill=(255, 120, 170), font=ft)
ly = PAD + 320 * S + 22
legend = [("D", "directory: colour order"), ("S", "sale tag: one digit"), ("K", "security keypad (code %s here)" % code),
          ("2", "security stamp desk"), ("R", "register"), ("F", "fuse"), ("M", "main breaker"),
          ("B", "battery"), ("H", "hiding booth"), ("L", "Lost & Found desk"), ("P", "lost property (bonus)"), ("X", "exit"),
          ("T", "pay phone"), ("C", "time clock")]
x = PAD
for i, (letter, label) in enumerate(legend):
    if i in (6, 12):
        x, ly = PAD, ly + 30
    d.ellipse((x, ly, x + 22, ly + 22), fill=(230, 230, 230))
    d.text((x + 11, ly + 11), letter, fill=(0, 0, 0), font=fm, anchor="mm")
    d.text((x + 30, ly + 11), label, fill=(230, 226, 214), font=fl, anchor="lm")
    x += 44 + d.textlength(label, font=fl)
d.text((PAD, ly + 36), "Grey bars are security shutters; a different set drops every time the mall shifts. Players start in the middle. A real dream uses three of the five stamp puzzles.",
       fill=(150, 148, 140), font=fl)
img.save(out)
print("saved", out, img.size)
