"""Projekt Leben – Figuren-Pipeline. Erzeugt assets/characters/human.glb, human_hair.glb + human_morphs.json.

Aufruf (aus dem Repo-Wurzelordner):
    blender --background --python tools/blender/build_human.py -- --assets=<makehuman_system_assets_cc0-Ordner>

Voraussetzungen (siehe tools/blender/README.md):
  * Blender 4.5 LTS mit MPFB 2.0.x (extensions.blender.org; Code GPL-3, erzeugte Meshes frei nutzbar,
    MakeHuman-Basismesh/Targets CC0)
  * MakeHuman-System-Asset-Pack (CC0) entpackt (Augen, Brauen, Wimpern, Zähne, Zunge, Hautdetail)
  * Stofftexturen per tools/blender/fetch_textures.py (Poly Haven, CC0)
Optional: --blend=<datei.blend> speichert zusätzlich die Blender-Szene (zum Ansehen/Debuggen).
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402

import hb_body  # noqa: E402
import hb_common as C  # noqa: E402
import hb_face as F  # noqa: E402
import hb_garments as G  # noqa: E402
import hb_hair as H  # noqa: E402
import hb_textures as T  # noqa: E402


def arg(name: str, default=None):
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for a in argv:
        if a.startswith("--" + name + "="):
            return a.split("=", 1)[1]
        if a == "--" + name:
            return True
    return default


def to_godot(v) -> list:
    """Blender (Z oben, -Y vorne) -> glTF/Godot (Y oben, +Z vorne)."""
    return [round(float(v[0]), 6), round(float(v[2]), 6), round(float(-v[1]), 6)]


def finish_body(info: G.BodyInfo, garments: dict) -> None:
    body = info.body
    me = body.data
    bits = G.body_hide_masks(info, garments)
    fm = G.face_masks(info)
    # Schattierung, Lippen, Bart über die UVs in skin_detail.png backen (siehe hb_face.bake_face)
    beard = G.beard_mask(info, fm[:, 1])
    uvl = me.uv_layers.active.data
    tris = []
    for poly in me.polygons:
        vs = list(poly.vertices)
        ls = list(poly.loop_indices)
        if not all(info.mask[v] for v in vs):
            continue
        for k in range(1, len(vs) - 1):
            tri = (0, k, k + 1)
            tris.append(([tuple(uvl[ls[t]].uv) for t in tri], [vs[t] for t in tri]))
    F.bake_face(info, tris, fm[:, 1], beard)
    col = np.ones((len(me.vertices), 4))
    col[:, :3] = fm
    col[:, 3] = bits / 15.0
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    attr.data.foreach_set("color", col.astype(np.float32).ravel())
    me.color_attributes.active_color = attr
    for m in list(body.modifiers):
        if m.type != "ARMATURE":
            body.modifiers.remove(m)
    # Helfer-Geometrie (Joint-Würfel, Kleidungs-Helfer) entfernen – Shape Keys bleiben erhalten
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    helpers = [bm.verts[i] for i in np.where(~info.mask)[0]]
    bmesh.ops.delete(bm, geom=helpers, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    # Nur Knochen-Gruppen behalten
    bones = set(info.bone_names)
    for vg in list(body.vertex_groups):
        if vg.name not in bones:
            body.vertex_groups.remove(vg)
    me.materials.clear()
    me.materials.append(bpy.data.materials.get("M_Skin") or bpy.data.materials.new("M_Skin"))
    C.smooth_shade(body)


def clean_proxy(ob, bone_names) -> None:
    ob.data.materials.clear()
    mat = bpy.data.materials.get("M_" + ob.name) or bpy.data.materials.new("M_" + ob.name)
    ob.data.materials.append(mat)
    for vg in list(ob.vertex_groups):
        if vg.name not in bone_names:
            ob.vertex_groups.remove(vg)
    C.smooth_shade(ob)


def sparsify_keys(arm, threshold=0.0003) -> None:
    """Winzige Morph-Deltas (< 0.3 mm, Haare < 1 mm) auf 0 setzen -> glTF speichert sie dünn besetzt."""
    for ob in arm.children:
        if ob.type != "MESH" or ob.data.shape_keys is None:
            continue
        thr = 0.001 if ob.name.startswith("Hair") else threshold
        base = C.key_coords(ob, "Basis")
        for kb in ob.data.shape_keys.key_blocks[1:]:
            co = C.key_coords(ob, kb.name)
            d = co - base
            d[np.linalg.norm(d, axis=1) < thr] = 0.0
            C.set_key_coords(ob, kb.name, base + d)


def export(arm, out_path: str, hair: bool) -> None:
    """hair=False: Körper, Kleidung, Proxies (mit Morph-Normalen). hair=True: nur Frisuren, ohne
    Morph-Normalen (Haare hängen starr am Kopf) -> spart viel Speicher."""
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    for ob in arm.children:
        ob.select_set(ob.name.startswith("Hair") == hair)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=out_path, export_format="GLB", use_selection=True,
        export_yup=True, export_apply=False, export_animations=False,
        export_skins=True, export_morph=True, export_morph_normal=not hair, export_morph_tangent=False,
        export_try_sparse_sk=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_materials="PLACEHOLDER", export_normals=True, export_tangents=False,
        export_def_bones=False, export_rest_position_armature=True,
    )


def main() -> None:
    assets = arg("assets")
    if not assets or not os.path.isdir(assets):
        raise SystemExit("--assets=<Pfad zum entpackten makehuman_system_assets_cc0> fehlt")
    os.makedirs(C.OUT_DIR, exist_ok=True)
    print("Texturen ...")
    T.build_all(assets)
    ctx = hb_body.build_body()
    ctx["proxies"] = hb_body.add_proxies(ctx, assets)
    info = G.BodyInfo(ctx)
    arm = ctx["armature"]
    print("Kleidung ...")
    garments = {
        "Shirt": G.make_tshirt(info),
        "Jeans": G.make_jeans(info),
        "Dress": G.make_dress(info),
        "Sneakers": G.make_sneakers(info),
    }
    print("Frisuren ...")
    garments["HairLong"] = H.make_hair(info, "long", "HairLong")
    garments["HairMiddle"] = H.make_hair(info, "short", "HairMiddle")
    for name, g in garments.items():
        ob = g.build_object(info.bone_names, arm)
        print("  %-10s %6d Vertices %6d Faces" % (name, len(ob.data.vertices), len(ob.data.polygons)))
    for ob in ctx["proxies"].values():
        clean_proxy(ob, set(info.bone_names))
        ob.parent = arm
    F.restyle_cards(ctx["proxies"])
    F.paint_lashes()
    F.paint_brows()
    finish_body(info, garments)

    # ---- Metadaten für Godot
    coords = ctx["coords"]
    mask = ctx["body_mask"]
    heights = {k: float(coords[k][mask, 2].max() - coords[k][mask, 2].min()) for k in coords}
    meta = {
        "keys": hb_body.all_key_names(),
        "macro_keys": list(hb_body.MACRO_KEYS),
        "detail_keys": list(hb_body.DETAIL_KEYS),
        "expression_keys": list(hb_body.EXPRESSION_KEYS),
        "height_base_f": heights["__base"],
        "height_delta": {k: heights[k] - heights["__base"] for k in hb_body.MACRO_KEYS},
        "bone_rest": {b: to_godot(h) for b, (h, t) in ctx["base_bones"].items()},
        "bone_deltas": {k: {b: to_godot(d) for b, d in v.items()} for k, v in ctx["bone_deltas"].items()},
        "parts": ["Body"] + list(garments) + list(ctx["proxies"]),
        "source": "MPFB 2 (MakeHuman, CC0-Daten) + eigene Blender-Skripte tools/blender/",
    }
    with open(os.path.join(C.OUT_DIR, "human_morphs.json"), "w") as f:
        json.dump(meta, f, indent=1)
    if arg("blend"):
        bpy.ops.wm.save_as_mainfile(filepath=arg("blend"))
    out = os.path.join(C.OUT_DIR, "human.glb")
    sparsify_keys(arm)
    export(arm, out, hair=False)
    out_hair = os.path.join(C.OUT_DIR, "human_hair.glb")
    export(arm, out_hair, hair=True)
    for p in (out, out_hair):
        print("Export:", p, "%.1f MB" % (os.path.getsize(p) / 1e6))


main()
