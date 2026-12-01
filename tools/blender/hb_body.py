"""Grundkörper aus MPFB: Basis-Mesh, Morph-Shape-Keys, Skelett (game_engine-Rig) und CC0-Proxies
(Augen, Brauen, Wimpern, Zähne, Zunge aus dem MakeHuman-System-Asset-Pack).

Basis = weiblich, 25 Jahre, mittleres Gewicht/Muskeln/Größe. Jeder Shape Key ist die Differenz einer
MPFB-Einstellung zur Basis. Gewicht/Muskeln/Größe gibt es je Geschlecht ("f_*"/"m_*"), damit die
Mischung in Godot an den Ecken exakt der MPFB-Makro-Interpolation entspricht.
"""
import os

import bpy
import numpy as np

import hb_common as C

# ---------------------------------------------------------------- Morph-Tabelle
BASE_MACROS = {"gender": 0.0, "age": 0.5, "muscle": 0.5, "weight": 0.5, "proportions": 0.5,
               "height": 0.5, "cupsize": 0.5, "firmness": 0.5}

# name -> (macro-Änderungen, Referenz-Geschlecht für die Differenz)
MACRO_KEYS = {"male": ({"gender": 1.0}, 0.0)}
for _g, _gv in (("f", 0.0), ("m", 1.0)):
    for _k, _v, _s in (("weight", 1.0, "hi"), ("weight", 0.0, "lo"), ("muscle", 1.0, "hi"),
                       ("muscle", 0.0, "lo"), ("height", 1.0, "hi"), ("height", 0.0, "lo")):
        MACRO_KEYS["%s_%s_%s" % (_g, _k, _s)] = ({"gender": _gv, _k: _v}, _gv)
MACRO_KEYS["f_bust_hi"] = ({"cupsize": 1.0}, 0.0)
MACRO_KEYS["f_bust_lo"] = ({"cupsize": 0.0}, 0.0)


def _lr(name: str, w: float = 1.0) -> list:
    return [("l-" + name, w), ("r-" + name, w)]


# name -> Liste (Target-Pfad relativ zu data/targets ohne .target.gz, Gewicht)
DETAIL_KEYS = {
    "shoulders_pos": [("torso/measure-shoulder-dist-incr", 1.0)],
    "shoulders_neg": [("torso/measure-shoulder-dist-decr", 1.0)],
    "hips_pos": [("hip/hip-scale-horiz-incr", 1.0)],
    "hips_neg": [("hip/hip-scale-horiz-decr", 1.0)],
    "waist_pos": [("torso/measure-waist-circ-incr", 1.0)],
    "waist_neg": [("torso/measure-waist-circ-decr", 1.0)],
    "face_width_pos": [("head/head-scale-horiz-incr", 0.7), ("head/head-fat-incr", 0.5)],
    "face_width_neg": [("head/head-scale-horiz-decr", 0.7), ("head/head-fat-decr", 0.5)],
    "jaw_pos": [("chin/chin-width-incr", 0.8), ("chin/chin-bones-incr", 0.8)],
    "jaw_neg": [("chin/chin-width-decr", 0.8), ("chin/chin-bones-decr", 0.8)],
    "chin_pos": [("chin/chin-prominent-incr", 1.0), ("chin/chin-height-incr", 0.4)],
    "chin_neg": [("chin/chin-prominent-decr", 1.0), ("chin/chin-height-decr", 0.4)],
    "cheeks_pos": [("cheek/" + n, w) for n, w in _lr("cheek-bones-incr") + _lr("cheek-volume-incr", 0.5)],
    "cheeks_neg": [("cheek/" + n, w) for n, w in _lr("cheek-bones-decr") + _lr("cheek-volume-decr", 0.5)],
    "nose_pos": [("nose/nose-scale-horiz-incr", 0.8), ("nose/nose-scale-vert-incr", 0.6), ("nose/nose-scale-depth-incr", 0.6)],
    "nose_neg": [("nose/nose-scale-horiz-decr", 0.8), ("nose/nose-scale-vert-decr", 0.6), ("nose/nose-scale-depth-decr", 0.6)],
    "lips_pos": [("mouth/mouth-upperlip-volume-incr", 1.0), ("mouth/mouth-lowerlip-volume-incr", 1.0)],
    "lips_neg": [("mouth/mouth-upperlip-volume-decr", 1.0), ("mouth/mouth-lowerlip-volume-decr", 1.0)],
    "eyes_pos": [("eyes/" + n, w) for n, w in _lr("eye-scale-incr")],
    "eyes_neg": [("eyes/" + n, w) for n, w in _lr("eye-scale-decr")],
}

RACES = ("african", "asian", "caucasian")


def _expr(units: list) -> list:
    out = []
    for name, w in units:
        for race in RACES:
            out.append(("expression/units/%s/%s" % (race, name), w / len(RACES)))
    return out


EXPRESSION_KEYS = {
    "blink": _expr([("eye-left-closure", 1.0), ("eye-right-closure", 1.0)]),
    "smile": _expr([("mouth-corner-puller", 0.85), ("mouth-elevation", 0.15), ("eye-left-slit", 0.25), ("eye-right-slit", 0.25)]),
    "mouth_open": _expr([("mouth-open", 0.7)]),
    "mouth_o": _expr([("mouth-pursing", 0.6), ("mouth-open", 0.25)]),
}

PROXIES = {
    "Eyes": "eyes/high-poly/high-poly.mhclo",
    "Brows": "eyebrows/eyebrow001/eyebrow001.mhclo",
    "Lashes": "eyelashes/eyelashes01/eyelashes01.mhclo",
    "Teeth": "teeth/teeth_base/teeth_base.mhclo",
    "Tongue": "tongue/tongue01/tongue01.mhclo",
}

RIG = "game_engine"


def all_key_names() -> list:
    return list(MACRO_KEYS) + list(DETAIL_KEYS) + list(EXPRESSION_KEYS)


# ---------------------------------------------------------------- MPFB-Aufrufe
def _set_macros(basemesh, macros: dict) -> None:
    from bl_ext.user_default.mpfb.entities.objectproperties import HumanObjectProperties
    from bl_ext.user_default.mpfb.services.targetservice import TargetService
    for k, v in macros.items():
        HumanObjectProperties.set_value(k, v, entity_reference=basemesh)
    TargetService.reapply_macro_details(basemesh)


def _grounded(co: np.ndarray, body_mask: np.ndarray) -> np.ndarray:
    co = co.copy()
    co[:, 2] -= co[body_mask, 2].min()
    return co


def compute_configurations(basemesh, body_mask) -> dict:
    """Vertex-Positionen (alle Vertices inkl. Helfer) für Basis und jeden Shape Key."""
    from bl_ext.user_default.mpfb.services.targetservice import TargetService
    coords = {}
    _set_macros(basemesh, BASE_MACROS)
    coords["__base"] = _grounded(C.mix_coords(basemesh), body_mask)
    _set_macros(basemesh, dict(BASE_MACROS, gender=1.0))
    male_avg = _grounded(C.mix_coords(basemesh), body_mask)
    for name, (changes, ref_gender) in MACRO_KEYS.items():
        _set_macros(basemesh, dict(BASE_MACROS, **changes))
        co = _grounded(C.mix_coords(basemesh), body_mask)
        ref = coords["__base"] if ref_gender == 0.0 else male_avg
        coords[name] = coords["__base"] + (co - ref)
        print("  macro key %-14s max %.4f m" % (name, np.abs(co - ref).max()))
    _set_macros(basemesh, BASE_MACROS)
    tdir = C.mpfb_data("targets")
    for table in (DETAIL_KEYS, EXPRESSION_KEYS):
        for name, targets in table.items():
            loaded = []
            for i, (path, w) in enumerate(targets):
                full = os.path.join(tdir, path + ".target.gz")
                if not os.path.exists(full):
                    raise IOError("Target fehlt: " + full)
                kname = "__t%d" % i
                TargetService.load_target(basemesh, full, weight=w, name=kname)
                loaded.append(kname)
            co = _grounded(C.mix_coords(basemesh), body_mask)
            for kname in loaded:
                basemesh.shape_key_remove(basemesh.data.shape_keys.key_blocks[kname])
            coords[name] = co
            print("  detail key %-14s max %.4f m" % (name, np.abs(co - coords["__base"]).max()))
    return coords


def bone_positions(rig_json: dict, coords: np.ndarray, cubes: dict) -> dict:
    """Kopf/Ende jedes Knochens aus den Joint-Würfeln (wie MPFB-Rig-Fitting, Strategie CUBE/VERTEX/MEAN)."""
    out = {}
    for bone, info in rig_json.items():
        if bone.startswith("_") or not isinstance(info, dict) or "head" not in info:
            continue
        pair = []
        for end in ("head", "tail"):
            e = info[end]
            s = e["strategy"]
            if s == "CUBE":
                p = coords[cubes[e["cube_name"]]].mean(axis=0)
            elif s == "VERTEX":
                p = coords[e["vertex_index"]]
            elif s == "MEAN":
                p = coords[e["vertex_indices"]].mean(axis=0)
            else:
                raise ValueError(s)
            pair.append(p)
        out[bone] = pair
    return out


def build_body(log=print) -> dict:
    """Erzeugt Körper-Objekt (alle Vertices, alle Keys), Armature und Proxies. Gibt Kontext-Dict zurück."""
    import json
    from bl_ext.user_default.mpfb.services.humanservice import HumanService

    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    basemesh = HumanService.create_human(mask_helpers=False, feet_on_ground=False, macro_detail_dict=None)
    basemesh.name = "Body"
    body_mask = C.vertex_group_mask(basemesh, "body")
    log("Basis-Mesh: %d Vertices (%d Körper)" % (len(basemesh.data.vertices), body_mask.sum()))
    coords = compute_configurations(basemesh, body_mask)

    # Basis-Shape setzen, MPFB-Keys entfernen, eigene Keys anlegen
    _set_macros(basemesh, BASE_MACROS)
    basemesh.shape_key_clear()
    basemesh.data.vertices.foreach_set("co", coords["__base"].astype(np.float32).ravel())
    basemesh.data.update()
    basemesh.shape_key_add(name="Basis", from_mix=False)
    for name in all_key_names():
        basemesh.shape_key_add(name=name, from_mix=False)
        C.set_key_coords(basemesh, name, coords[name])

    # Joint-Würfel -> Knochenpositionen je Key (für Godot: Knochen folgen den Morphs)
    cubes = {}
    for vg in basemesh.vertex_groups:
        if vg.name.startswith("joint-"):
            cubes[vg.name] = np.where(C.vertex_group_mask(basemesh, vg.name, 0.01))[0]
    rig_json = json.load(open(C.mpfb_data("rigs", "standard", "rig.%s.json" % RIG)))
    base_bones = bone_positions(rig_json, coords["__base"], cubes)
    bone_deltas = {}
    for name in all_key_names():
        bp = bone_positions(rig_json, coords[name], cubes)
        d = {}
        for b, (h, t) in bp.items():
            dh = h - base_bones[b][0]
            if np.abs(dh).max() > 1e-5:
                d[b] = [float(x) for x in dh]
        bone_deltas[name] = d

    # Skelett (MPFB-Fitting auf die Basisform) + Gewichte
    arm = HumanService.add_builtin_rig(basemesh, RIG)
    arm.name = "Human"
    arm.data.name = "HumanSkeleton"
    log("Skelett: %d Knochen" % len(arm.data.bones))
    return {"body": basemesh, "armature": arm, "coords": coords, "body_mask": body_mask,
            "bone_deltas": bone_deltas, "base_bones": base_bones}


# ---------------------------------------------------------------- Proxies
def add_proxies(ctx: dict, assets_root: str, log=print) -> dict:
    """Lädt CC0-Proxies, rigged sie und berechnet ihre Shape Keys exakt per MHCLO-Fitting je Key."""
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.clothesservice import ClothesService
    from bl_ext.user_default.mpfb.entities.clothes.mhclo import Mhclo
    body = ctx["body"]
    keys = body.data.shape_keys.key_blocks
    out = {}
    for name, rel in PROXIES.items():
        path = os.path.join(assets_root, rel)
        before = set(bpy.data.objects)
        HumanService.add_mhclo_asset(path, body, asset_type="Proxymeshes" if name == "x" else _asset_type(name),
                                     subdiv_levels=0, material_type="MAKESKIN")
        new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        ob = new[0]
        ob.name = name
        for m in list(ob.modifiers):
            if m.type != "ARMATURE":
                ob.modifiers.remove(m)
        mhclo = Mhclo()
        mhclo.load(path)
        mhclo.clothes = ob
        # Positionen je Body-Key durch Refit
        per_key = {}
        for kb in keys:
            kb.value = 0.0
        for kname in ["Basis"] + all_key_names():
            if kname != "Basis":
                keys[kname].value = 1.0
            ClothesService.fit_clothes_to_human(ob, body, mhclo, set_parent=False)
            per_key[kname] = C.mix_coords(ob)
            if kname != "Basis":
                keys[kname].value = 0.0
        ob.shape_key_clear()
        ob.data.vertices.foreach_set("co", per_key["Basis"].astype(np.float32).ravel())
        ob.shape_key_add(name="Basis")
        for kname in all_key_names():
            ob.shape_key_add(name=kname)
            C.set_key_coords(ob, kname, per_key[kname])
        log("Proxy %-7s %5d Vertices" % (name, len(ob.data.vertices)))
        out[name] = ob
    # Body-Masken-Modifier (Delete-Gruppen) wurden ggf. angelegt -> entfernen, wir maskieren im Shader
    for m in list(body.modifiers):
        if m.type == "MASK":
            body.modifiers.remove(m)
    return out


def _asset_type(name: str) -> str:
    return {"Eyes": "Eyes", "Brows": "Eyebrows", "Lashes": "Eyelashes", "Teeth": "Teeth", "Tongue": "Tongue"}[name]
