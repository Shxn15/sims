"""Zwei selbst erzeugte Frisuren aus Strähnen-Bändern ("Hair Cards"), per Skript gewachsen:

* Bob   – Mittelscheitel, kinnlang, leicht zerzaust, Spitzen nach außen (ähnlich Referenz 1)
* Kurz  – kurze Seiten, längeres, nach hinten gelegtes, welliges Deckhaar (ähnlich Referenz 3/4)

Jede Strähne wächst Schritt für Schritt von der Kopfhaut aus (Richtung je Frisur, Schwerkraft,
Kollision mit dem Kopf über einen KD-Baum). Dazu eine Haar-Kappe auf der Kopfhaut, damit keine Haut
durchscheint. Die Normalen werden zur Kopfmitte hin geglättet -> weiche, ruhige Schattierung.

Vertex-Farbe: R = Position entlang der Strähne (0 Ansatz, 1 Spitze), G = Zufallswert je Strähne,
B = Lage (0 innen, 1 außen) für Selbstverschattung, A = 1 (0 = Haar-Kappe).
Shape Keys: jede Strähne folgt starr dem nächstgelegenen Kopf-Vertex ihres Ansatzes.
"""
import math

import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

import hb_garments as G


class HeadInfo:
    def __init__(self, info: G.BodyInfo):
        co = info.coords["Basis"]
        self.info = info
        self.head = info.mask & (info.w_head > 0.5) & (info.w_neck < 0.6)
        idx = np.where(self.head)[0]
        hc = co[idx]
        self.nose_i = idx[np.argmin(hc[:, 1])]
        self.nose = co[self.nose_i]
        self.top_z = hc[:, 2].max()
        chin_c = idx[(np.abs(hc[:, 0]) < 0.02) & (hc[:, 1] < self.nose[1] + 0.045)]
        self.chin_z = co[chin_c, 2].min()
        upper = idx[co[idx, 2] > self.nose[2] + 0.02]
        self.center = np.array([0.0, (co[upper, 1].min() + co[upper, 1].max()) / 2, (co[upper, 2].min() + self.top_z) / 2])
        self.idx = idx
        self.kd = KDTree(len(idx))
        for k, i in enumerate(idx):
            self.kd.insert(Vector(co[i]), k)
        self.kd.balance()
        self.normals = info.normals["Basis"]
        self.co = co

    def nearest(self, p):
        v, k, d = self.kd.find(Vector(p))
        i = self.idx[k]
        return i, self.co[i], self.normals[i]

    def push_out(self, p, off):
        i, q, n = self.nearest(p)
        d = float(np.dot(p - q, n))
        if d < off:
            p = p + n * (off - d)
        # zusätzlich: nicht ins Kopfinnere (Kugelnäherung um die Schädelmitte)
        return p, i


def _sample_scalp(hi: HeadInfo, rng, count, region_fn):
    info = hi.info
    co = hi.co
    faces = [f for f in info.body_faces if all(hi.head[i] for i in f)]
    tris = []
    for f in faces:
        for k in range(1, len(f) - 1):
            tris.append((f[0], f[k], f[k + 1]))
    tris = np.array(tris)
    cent = co[tris].mean(axis=1)
    keep = region_fn(cent)
    tris = tris[keep]
    a = co[tris[:, 1]] - co[tris[:, 0]]
    b = co[tris[:, 2]] - co[tris[:, 0]]
    area = np.linalg.norm(np.cross(a, b), axis=1) / 2
    pick = rng.choice(len(tris), size=count, p=area / area.sum())
    u = rng.random(count)
    v = rng.random(count)
    flip = u + v > 1
    u[flip], v[flip] = 1 - u[flip], 1 - v[flip]
    t = tris[pick]
    pts = co[t[:, 0]] + (co[t[:, 1]] - co[t[:, 0]]) * u[:, None] + (co[t[:, 2]] - co[t[:, 0]]) * v[:, None]
    return pts, keep, tris


def _sph(hi: HeadInfo, p):
    d = p - hi.center
    az = np.arctan2(d[..., 0], -d[..., 1])          # 0 = vorne, +-pi = hinten
    el = np.arctan2(d[..., 2], np.linalg.norm(d[..., :2], axis=-1))
    return az, el


def _hairline(hi: HeadInfo, style: str, shrink: float = 0.0):
    def region(p):
        az, el = _sph(hi, p)
        a = np.abs(az)
        if style == "bob":
            # vorne Stirn-Haaransatz, an den Seiten über den Ohren, hinten tief (Nacken)
            lim = np.interp(a, [0.0, 0.5, 1.0, 1.45, 1.9, 2.4, np.pi], [0.30, 0.27, 0.12, 0.02, -0.12, -0.42, -0.55])
        else:
            lim = np.interp(a, [0.0, 0.5, 0.9, 1.3, 1.9, 2.4, np.pi], [0.30, 0.26, 0.08, -0.06, -0.16, -0.34, -0.45])
        return el > lim + shrink
    return region


def grow_style(info: G.BodyInfo, style: str, seed=3):
    """Lässt die Strähnen wachsen. Nahe am Kopf wird die nach außen zeigende Richtung entfernt,
    so legen sich die Strähnen an die Kopfform an (statt abzustehen) und fallen erst unterhalb der
    breitesten Stelle frei nach unten."""
    hi = HeadInfo(info)
    rng = np.random.default_rng(seed)
    region = _hairline(hi, style)
    if style == "bob":
        n_strands, steps, step_len = 1250, 26, 0.012
    else:
        n_strands, steps, step_len = 1700, 12, 0.007
    roots, _, _ = _sample_scalp(hi, rng, n_strands, region)
    strands = []
    meta = []
    for s in range(n_strands):
        p = roots[s].copy()
        ri, q, n = hi.nearest(p)
        az, el = _sph(hi, p)
        layer = rng.random()
        sx = 1.0 if p[0] >= 0 else -1.0
        side = False
        if style == "bob":
            off = 0.002 + 0.007 * layer
            away = np.array([sx, 0.0, 0.0])
            if abs(p[0]) < 0.005:
                away = np.array([rng.choice([-1.0, 1.0]), 0.0, 0.0])
            back = np.array([0.0, 0.6, -0.3]) if abs(az) > 2.0 else np.zeros(3)
            vel = 0.1 * n + 0.75 * away + back + np.array([0, 0.05, -0.55])
            z_end = hi.chin_z - 0.01 + rng.normal(0, 0.008) - (0.01 if abs(az) > 2.2 else 0.0)
            grav = 0.2
            length_max = 0.40
            wave_amp = 0.0
        else:
            side = abs(az) > 0.95 and el < 0.55
            if side:
                off = 0.0025 + 0.003 * layer
                vel = 0.1 * n + np.array([0.0, 0.45, -1.0])
                grav = 0.12
                length_max = 0.02 + abs(rng.normal(0, 0.004))
                wave_amp = 0.0
            else:
                off = 0.004 + 0.009 * layer * np.clip(1.0 - abs(az) / 1.6, 0.3, 1.0)
                front = np.clip(1.0 - abs(az) / 0.8, 0, 1)
                vel = 0.12 * n + np.array([sx * 0.12, 1.0, 0.15 + 0.3 * front])
                grav = 0.025
                length_max = 0.05 + 0.025 * front + abs(rng.normal(0, 0.007))
                wave_amp = 0.005
            z_end = -10.0
        vel = vel / np.linalg.norm(vel)
        jitter = rng.normal(0, 0.1 if style == "bob" else 0.04, 3)
        pts = [p.copy()]
        travelled = 0.0
        phase = rng.uniform(0, 2 * np.pi)
        for k in range(steps):
            vel = vel + np.array([0, 0, -grav]) + jitter * 0.06
            cur = pts[-1]
            if style == "bob" and cur[2] < hi.chin_z + 0.045:
                rad = cur - np.array([0.0, hi.center[1], cur[2]])
                rad[2] = 0.0
                vel = vel + rad / max(np.linalg.norm(rad), 1e-6) * 0.18   # Spitzen nach außen
            vel = vel / np.linalg.norm(vel)
            _, q, n2 = hi.nearest(cur)
            dist = float(np.dot(cur - q, n2))
            lim = off * (1.0 + 0.5 * k / steps)
            if dist < lim + 0.015:
                outward = float(np.dot(vel, n2))
                if outward > 0.0:
                    vel = vel - n2 * outward * 0.9
                    vel = vel / max(np.linalg.norm(vel), 1e-9)
            elif style == "bob" and cur[2] > hi.chin_z + 0.04:
                # unterhalb der breitesten Stelle leicht zum Kopf ziehen (Bob fällt eng)
                vel = vel - n2 * 0.12
                vel = vel / max(np.linalg.norm(vel), 1e-9)
            np_ = cur + vel * step_len
            if wave_amp > 0:
                sd = np.cross(vel, n2)
                np_ = np_ + sd * wave_amp * math.sin(phase + k * 1.4) * 0.5
            np_, _ = hi.push_out(np_, lim)
            if style == "bob" and np_[1] < hi.nose[1] + 0.08 and np_[2] < hi.nose[2] + 0.08 and abs(np_[0]) < 0.074:
                np_[0] = math.copysign(0.074, np_[0] if np_[0] != 0 else sx)
            vel = (np_ - cur) / max(np.linalg.norm(np_ - cur), 1e-9)
            pts.append(np_)
            travelled += step_len
            if travelled > length_max or np_[2] < z_end:
                break
        if len(pts) < 3:
            continue
        strands.append(np.array(pts))
        meta.append((ri, layer, rng.random()))
    return hi, strands, meta


def head_shift(info: G.BodyInfo, L: str) -> np.ndarray:
    """Verschiebung des Kopf-Knochens für diesen Key. Das Haar folgt in Godot direkt dem Knochen
    (Bind-Pose bleibt unverändert), der Shape Key speichert nur den Rest -> viel kleinere Datei."""
    return np.array(info.bones[L]["head"][0]) - np.array(info.bones["Basis"]["head"][0])


def strands_to_garment(info: G.BodyInfo, hi: HeadInfo, strands, meta, name, width, taper=0.75, rng_seed=5) -> G.Garment:
    rng = np.random.default_rng(rng_seed)
    verts, faces, uv, col, roots, normals = [], [], [], [], [], []
    for pts, (ri, layer, rnd) in zip(strands, meta):
        n = len(pts)
        w0 = width * (0.7 + 0.6 * rng.random())
        base = len(verts)
        for k in range(n):
            t = k / (n - 1)
            tang = pts[min(k + 1, n - 1)] - pts[max(k - 1, 0)]
            tang /= max(np.linalg.norm(tang), 1e-9)
            out = pts[k] - hi.center
            out /= np.linalg.norm(out)
            side = np.cross(tang, out)
            side /= max(np.linalg.norm(side), 1e-9)
            w = w0 * (1.0 - taper * t ** 2.5)
            soft_n = out * 0.85 + np.cross(side, tang) * 0.15
            soft_n /= np.linalg.norm(soft_n)
            for sgn in (-1, 1):
                verts.append(pts[k] + side * (w * 0.5 * sgn))
                col.append((t, rnd, layer, 1.0))
                roots.append(ri)
                normals.append(soft_n)
        for k in range(n - 1):
            a = base + 2 * k
            faces.append((a, a + 1, a + 3, a + 2))
            t0, t1 = k / (n - 1), (k + 1) / (n - 1)
            u0 = rnd * 0.75
            uv.append([(u0, t0), (u0 + 0.25, t0), (u0 + 0.25, t1), (u0, t1)])
    verts = np.array(verts)
    g = G.Garment(name)
    g.faces = faces
    g.uv = uv
    g.color = np.array(col)
    g.custom_normals = np.array(normals)
    roots = np.array(roots)
    base_co = info.coords["Basis"]
    for L in info.layers:
        g.layers[L] = verts + (info.coords[L][roots] - base_co[roots]) - head_shift(info, L)
    W = np.zeros((len(verts), len(info.bone_names)))
    W[:, info.bone_names.index("head")] = 1.0
    g.weights = W
    return g


def scalp_cap(info: G.BodyInfo, hi: HeadInfo, style: str, name: str) -> G.Garment:
    region = _hairline(hi, style, shrink=-0.03)
    co = info.coords["Basis"]
    vsel = hi.head & region(co)
    # Kappe etwas kleiner als der Strähnen-Bereich, damit der Rand unter den Strähnen liegt
    az, el = _sph(hi, co)
    idx, faces = G.submesh(info.body_faces, vsel)
    idx, faces = G.keep_largest_parts(idx, faces, 20)
    g = G.Garment(name)
    g.faces = faces
    for L in info.layers:
        g.layers[L] = info.coords[L][idx] + info.normals[L][idx] * 0.0025 - head_shift(info, L)
    g.uv = [[(co[i, 0] * 3 + 0.5, co[i, 1] * 3 + co[i, 2]) for i in f] for f in faces]
    c = np.zeros((len(idx), 4))
    # R = Abstand zum Kappenrand (0..1 auf 2.5 cm) -> ausgefranster Haaransatz im Shader
    nb = G.neighbors(len(idx), faces)
    bnd = sorted({v for e in G.boundary_edges(faces) for v in e})
    c[:, 0] = np.clip(G.geodesic_from(bnd, co[idx], nb, limit=0.05) / 0.025, 0, 1)
    c[:, 1] = 0.5
    c[:, 2] = 0.0
    c[:, 3] = 0.0          # Markierung "Kappe" für den Shader
    g.color = c
    out = co[idx] - hi.center
    g.custom_normals = out / np.linalg.norm(out, axis=1, keepdims=True)
    W = np.zeros((len(idx), len(info.bone_names)))
    W[:, info.bone_names.index("head")] = 1.0
    g.weights = W
    return g


def make_hair(info: G.BodyInfo, style: str, name: str) -> G.Garment:
    hi, strands, meta = grow_style(info, style)
    width = 0.018 if style == "bob" else 0.011
    g = strands_to_garment(info, hi, strands, meta, name, width, taper=0.45 if style == "bob" else 0.8)
    cap = scalp_cap(info, hi, style, name + "Cap")
    merged = G.merge_garments(name, [cap, g])
    merged.custom_normals = np.vstack([cap.custom_normals, g.custom_normals])
    merged.material_slots = ["M_Hair"]
    return merged
