"""Gemeinsame Helfer für die Figuren-Pipeline (Blender 4.5 LTS + MPFB 2).

Alle Koordinaten hier sind Blender-Weltkoordinaten in Metern: Z oben, die Figur schaut nach -Y,
+X ist die linke Körperseite der Figur. Der glTF-Export dreht später nach Godot (Y oben).
"""
import os

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT_DIR = os.path.join(ROOT, "assets", "characters")
TEX_DIR = os.path.join(OUT_DIR, "textures")


def mpfb_data(*parts: str) -> str:
    from bl_ext.user_default.mpfb.services.locationservice import LocationService
    return os.path.join(LocationService.get_mpfb_data(), *parts)


def mix_coords(obj: bpy.types.Object) -> np.ndarray:
    """Aktuelle Mischung aller Shape Keys als (N, 3)-Array."""
    me = obj.data
    if me.shape_keys is None:
        co = np.empty(len(me.vertices) * 3, np.float64)
        me.vertices.foreach_get("co", co)
        return co.reshape(-1, 3)
    sk = obj.shape_key_add(name="__mix", from_mix=True)
    co = np.empty(len(me.vertices) * 3, np.float64)
    sk.data.foreach_get("co", co)
    obj.shape_key_remove(sk)
    return co.reshape(-1, 3)


def key_coords(obj: bpy.types.Object, name: str) -> np.ndarray:
    kb = obj.data.shape_keys.key_blocks[name]
    co = np.empty(len(kb.data) * 3, np.float64)
    kb.data.foreach_get("co", co)
    return co.reshape(-1, 3)


def set_key_coords(obj: bpy.types.Object, name: str, co: np.ndarray) -> None:
    kb = obj.data.shape_keys.key_blocks[name]
    kb.data.foreach_set("co", co.astype(np.float32).ravel())


def vertex_group_mask(obj: bpy.types.Object, group: str, threshold: float = 0.5) -> np.ndarray:
    gi = obj.vertex_groups[group].index
    mask = np.zeros(len(obj.data.vertices), bool)
    for v in obj.data.vertices:
        for g in v.groups:
            if g.group == gi and g.weight >= threshold:
                mask[v.index] = True
    return mask


def weights_matrix(obj: bpy.types.Object, names: list) -> np.ndarray:
    """(N, len(names)) Gewichte der angegebenen Vertex-Gruppen."""
    idx = {obj.vertex_groups[n].index: i for i, n in enumerate(names) if n in obj.vertex_groups}
    w = np.zeros((len(obj.data.vertices), len(names)))
    for v in obj.data.vertices:
        for g in v.groups:
            j = idx.get(g.group)
            if j is not None:
                w[v.index, j] = g.weight
    return w


def face_normals_and_vertex_normals(co: np.ndarray, faces: list) -> np.ndarray:
    """Flächengewichtete Vertex-Normalen für beliebige Polygone (Fan-Triangulierung)."""
    vn = np.zeros_like(co)
    tris = []
    for f in faces:
        for i in range(1, len(f) - 1):
            tris.append((f[0], f[i], f[i + 1]))
    t = np.array(tris)
    n = np.cross(co[t[:, 1]] - co[t[:, 0]], co[t[:, 2]] - co[t[:, 0]])
    for k in range(3):
        np.add.at(vn, t[:, k], n)
    ln = np.linalg.norm(vn, axis=1, keepdims=True)
    return vn / np.maximum(ln, 1e-12)


def new_object(name: str, verts, faces, collection=None) -> bpy.types.Object:
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    me.update()
    ob = bpy.data.objects.new(name, me)
    (collection or bpy.context.scene.collection).objects.link(ob)
    return ob


def smooth_shade(ob: bpy.types.Object) -> None:
    ob.data.polygons.foreach_set("use_smooth", [True] * len(ob.data.polygons))
