# Figuren-Pipeline (Prototyp)

Erzeugt die neuen organischen Figuren reproduzierbar: `assets/characters/human.glb`,
`human_hair.glb`, `human_morphs.json` und die Texturen in `assets/characters/textures/`.
Lizenzen: siehe `assets/LIZENZEN.txt`.

## Einrichtung (einmalig)
1. Blender 4.5 LTS (z. B. `blender-4.5.17-linux-x64.tar.xz` von download.blender.org).
2. MPFB 2 von extensions.blender.org installieren:
   `blender -c extension install-file -r user_default -e add-on-mpfb-v2.0.18.zip`
3. MakeHuman-System-Assets (CC0) entpacken:
   `https://files2.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip`
4. Stofftexturen (Poly Haven, CC0): `python3 tools/blender/fetch_textures.py`

## Bauen
```
blender --background --python tools/blender/build_human.py -- --assets=<entpackter Asset-Ordner>
godot --headless --path . --import
```
Dauer ca. 30 s. Vorschau: `tests/human_preview.tscn` (siehe Kopf von `tests/human_preview.gd`).

## Aufbau
| Datei | Inhalt |
|---|---|
| `hb_body.py` | MPFB-Körper, Morph-Tabelle (Makro je Geschlecht, Detail-, Mimik-Keys), Rig `game_engine`, Proxies |
| `hb_garments.py` | T-Shirt, Jeans, Kleid, Sneaker – je Morph-Key neu aus der Körperform berechnet; Körper-Verdeckungsmasken, Gesichtsmasken |
| `hb_hair.py` | Frisuren als durchgehende Haarschale (Wurzeln entlang des Scheitels, Führungskurven mit Kopf-/Schulter-Kollision, Fläche mit Dicke, Rillen, spitze Partien) + Haar-Kappe |
| `hb_face.py` | Wimpern/Brauen (eigene UVs + gemalte Formen, Mann/Frau), gebackene Hautschattierung, Lippenform/-glanz |
| `hb_textures.py` | gemalte Haartextur, Augen-Grundtextur |
| `build_human.py` | Ablauf, Export glb + Metadaten (Knochen-Verschiebung je Key, Höhen) |

Godot-Seite: `scripts/player/human_figure.gd` (Klasse `HumanFigure`), Shader in `shaders/human/`.
Knochen folgen den Morphs: `human_morphs.json` enthält je Key die Verschiebung jedes Gelenks;
`HumanFigure` setzt daraus Ruhepose und Bind-Posen neu.
