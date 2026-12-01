#!/usr/bin/env python3
"""Lädt die CC0-Stofftexturen von Poly Haven (1K, JPG) nach assets/characters/textures/.

Aufruf (aus dem Repo-Wurzelordner):  python3 tools/blender/fetch_textures.py
Alle Poly-Haven-Assets sind CC0 (https://polyhaven.com/license).
"""
import json
import os
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "characters", "textures")

# Asset-ID -> Verwendungszweck
ASSETS = {
    "cotton_jersey": "T-Shirt",
    "denim_fabric": "Jeans",
    "crepe_satin": "Kleid",
    "leather_white": "Sneaker (Obermaterial)",
}
MAPS = {"Diffuse": "diff", "nor_gl": "nor", "Rough": "rough"}


def fetch(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "projekt-leben-asset-fetch"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for asset, use in ASSETS.items():
        files = json.loads(fetch("https://api.polyhaven.com/files/" + asset))
        for key, short in MAPS.items():
            url = files[key]["1k"]["jpg"]["url"]
            path = os.path.join(OUT, "%s_%s.jpg" % (asset, short))
            if not os.path.exists(path):
                with open(path, "wb") as f:
                    f.write(fetch(url))
            print(use.ljust(24), path)


if __name__ == "__main__":
    main()
