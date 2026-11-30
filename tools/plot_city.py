#!/usr/bin/env python3
"""Entwickler-Werkzeug: zeichnet tools/dump_city.gd-Ausgabe als PNG (Draufsicht)."""
import json, sys
from PIL import Image, ImageDraw

src, dst = sys.argv[1], sys.argv[2]
scale = float(sys.argv[3]) if len(sys.argv) > 3 else 2.0
d = json.load(open(src))
size = int(620 * scale)
img = Image.new("RGB", (size, size), (120, 170, 100))
dr = ImageDraw.Draw(img)

def P(x, z):
    return ((x + 310) * scale, (z + 310) * scale)

# Höhen-Farbe der Straßen
for e in d["edges"]:
    pts = [P(p[0], p[2]) for p in e["pts"]]
    w = (e["w"] + e["sw"]) * 2 * scale
    dr.line(pts, fill=(200, 200, 195), width=max(1, int(w)))
for e in d["edges"]:
    pts = [P(p[0], p[2]) for p in e["pts"]]
    dr.line(pts, fill=(70, 72, 80), width=max(1, int(e["w"] * 2 * scale)))
for n in d["nodes"]:
    if len(n["poly"]) >= 3:
        dr.polygon([P(p[0], p[1]) for p in n["poly"]], fill=(90, 60, 60))
    for c in n["curbs"]:
        dr.line([P(p[0], p[1]) for p in c], fill=(255, 220, 60), width=1)
        for p in c[::3]:
            a = P(p[0], p[1]); b = P(p[0] + p[2] * p[4], p[1] + p[3] * p[4])
            dr.line([a, b], fill=(255, 255, 255), width=1)
for b in d["buildings"]:
    col = {"shop": (230, 120, 90), "apt": (200, 150, 210), "house": (250, 220, 120), "villa": (120, 200, 230)}.get(b["type"], (240, 240, 240))
    dr.polygon([P(c[0], c[1]) for c in b["corners"]], fill=col, outline=(40, 40, 40))
for e in d["edges"]:
    mid = e["pts"][len(e["pts"]) // 2]
    dr.text(P(mid[0], mid[2]), "%s %.0f%%" % (e["name"][:10], e["grade"] * 100), fill=(0, 0, 0))
img.save(dst)
print("saved", dst, "buildings", len(d["buildings"]))
