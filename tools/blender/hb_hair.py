"""Frisuren als zusammenhängendes 3D-Haarmodell (Sims-Stil, keine Einzelsträhnen):

* HairLong   – lang, wellig, Mittelscheitel, Gesicht umrahmende Partien (wie Referenz 3)
* HairMiddle – Männer-Mittelscheitel, Vorhang-Pony bis zu den Brauen, Ohren halb bedeckt (Referenz 4)

Aufbau: Führungskurven wachsen von der Kopfhaut (Richtung je Frisur, Schwerkraft, schmiegen sich an
Kopf und Schultern über einen KD-Baum des Körpers). Um jede Kurve wird eine breite, flache Röhre
("Haarpartie") gelegt: dick an der Wurzel, spitz zulaufend, mit analytisch glatten Normalen. Die Partien
überlappen sich und bilden so eine geschlossene, plastische Haarmasse mit weichen Rillen dazwischen.
Darunter liegt eine Haar-Kappe auf der Kopfhaut. Die Strähnenstruktur kommt aus einer gemalten Textur.

Vertex-Farbe: R = Position entlang der Partie (0 Ansatz, 1 Spitze), G = Zufall je Partie,
B = Lage (0 innen, 1 außen), A = 1 (0 = Kappe).
Knochen: Kopf, unterhalb des Halses zunehmend spine_03 (lange Haare liegen auf den Schultern).
Shape Keys speichern nur den Rest nach der Knochenverschiebung (Datei bleibt klein).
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
        self.co = co
        self.normals = info.normals["Basis"]
        self.head = info.mask & (info.w_head > 0.5) & (info.w_neck < 0.6)
        idx = np.where(self.head)[0]
        hc = co[idx]
        self.nose = co[idx[np.argmin(hc[:, 1])]]
        self.top_z = hc[:, 2].max()
        chin_c = idx[(np.abs(hc[:, 0]) < 0.02) & (hc[:, 1] < self.nose[1] + 0.045)]
        self.chin_z = co[chin_c, 2].min()
        upper = idx[co[idx, 2] > self.nose[2] + 0.02]
        self.center = np.array([0.0, (co[upper, 1].min() + co[upper, 1].max()) / 2,
                                (co[upper, 2].min() + self.top_z) / 2])
        self.neck_z = float(info.bones["Basis"]["neck_01"][0][2])
        self.idx = idx
        self.kd_head = self._kd(idx)
        # Kopf + Hals + Schultern/Brust/Rücken für lange Haare (ohne Arme)
        body = np.where(info.mask & (co[:, 2] > self.neck_z - 0.45) & (info.arm_w() < 0.5))[0]
        self.body_idx = body
        self.kd_body = self._kd(body)

    def _kd(self, idx):
        kd = KDTree(len(idx))
        for k, i in enumerate(idx):
            kd.insert(Vector(self.co[i]), k)
        kd.balance()
        return kd

    def nearest(self, p, body=False):
        kd, idx = (self.kd_body, self.body_idx) if body else (self.kd_head, self.idx)
        _, k, _ = kd.find(Vector(p))
        i = idx[k]
        return i, self.co[i], self.normals[i]


def _sph(hi: HeadInfo, p):
    d = p - hi.center
    az = np.arctan2(d[..., 0], -d[..., 1])          # 0 = vorne, +-pi = hinten
    el = np.arctan2(d[..., 2], np.linalg.norm(d[..., :2], axis=-1))
    return az, el


def _hairline(hi: HeadInfo, style: str, shrink: float = 0.0):
    def region(p):
        az, el = _sph(hi, p)
        a = np.abs(az)
        lim = np.interp(a, [0.0, 0.5, 0.9, 1.3, 1.9, 2.4, np.pi], [0.30, 0.26, 0.08, -0.06, -0.16, -0.36, -0.5])
        return el > lim + shrink
    return region


def part_roots(hi: HeadInfo, sx: float, count: int, back_el: float):
    """Wurzeln entlang des Mittelscheitels: Stirn-Haaransatz -> Scheitel -> Wirbel -> Nacken
    (Sagittal-Kreis um die Kopfmitte), leicht zur Seite sx versetzt. Rückgabe: Punkte + Winkel phi."""
    phi0, phi1 = 0.32, math.pi - back_el
    out, phis = [], []
    for k in range(count):
        phi = phi0 + (phi1 - phi0) * k / (count - 1)
        d = np.array([0.0, -math.cos(phi), math.sin(phi)])
        _, q, _ = hi.nearest(hi.center + d * 0.2)
        p = q.copy()
        p[0] = sx * (0.0015 + 0.0015 * max(0.0, math.sin(phi)))
        _, q2, _ = hi.nearest(p)
        out.append(q2 + np.array([p[0] - q2[0], 0.0, 0.0]))
        phis.append(phi)
    return np.array(out), np.array(phis)


def grow_one(hi: HeadInfo, p0, sx, style, phi, k_idx, period, rng, front_group):
    """Eine Führungskurve wachsen lassen (Anschmiegen an Kopf/Schultern, Gesicht frei)."""
    _, _, n = hi.nearest(p0)
    clump = 0.5 + 0.5 * math.cos(2 * math.pi * k_idx / period)        # 1 = Mitte einer Partie
    front = max(0.0, math.cos(phi)) ** 0.7                          # 1 = vorne an der Stirn
    if style == "long":
        steps, step_len = 36, 0.015
        off = 0.004 + 0.005 * math.sin(min(phi, math.pi))
        vel = 0.05 * n + np.array([sx * (0.75 - 0.2 * front), 0.25 * (1 - front), -0.6 - 0.45 * front])
        shoulder_z = hi.neck_z - 0.06
        z_end = shoulder_z - 0.2 + 0.04 * (1 - clump) + rng.normal(0, 0.008)
        if phi < 0.55:
            z_end = hi.chin_z - 0.04 + 0.03 * (1 - clump)   # Gesicht umrahmende Stufen
        grav = 0.15
    else:
        steps, step_len = 18, 0.0085
        off = 0.008 + 0.006 * math.sin(min(phi, math.pi))
        vel = 0.05 * n + np.array([sx * (0.55 + 0.25 * front), 0.4 * (1 - front) - 0.45 * front, -0.5])
        a = abs(math.pi / 2 - phi)
        brow_z = hi.nose[2] + 0.06
        ear_z = hi.nose[2] + 0.012
        nape_z = hi.chin_z + 0.035
        # vorne Pony bis zu den Brauen, Seiten bis Ohrmitte, hinten bis Nacken
        z_end = float(np.interp(phi, [0.32, 0.8, 1.4, 2.2, math.pi + 0.3], [brow_z, ear_z + 0.01, ear_z, nape_z + 0.01, nape_z]))
        z_end += 0.012 * (1 - clump) + rng.normal(0, 0.003) + 0.0 * a
        grav = 0.13
    vel = vel / np.linalg.norm(vel)
    pts = [p0.copy()]
    for k in range(steps):
        cur = pts[-1]
        vel = vel + np.array([0, 0, -grav])
        if style == "long" and cur[2] < hi.chin_z:
            vel = vel * np.array([0.45, 1.0, 1.0]) + np.array([0.0, -0.2 if front_group else 0.2, -0.1])
        vel = vel / np.linalg.norm(vel)
        _, q, n2 = hi.nearest(cur, body=cur[2] < hi.chin_z)
        dist = float(np.dot(cur - q, n2))
        lim = off * (1.0 + 0.4 * k / steps)
        if dist < lim + 0.02 and cur[2] > hi.chin_z:
            outward = float(np.dot(vel, n2))
            if outward > 0.0:
                vel = vel - n2 * outward * 0.92
        elif cur[2] > hi.chin_z + 0.02:
            vel = vel - n2 * (0.25 if style == "long" else 0.12)   # unterhalb der breitesten Stelle zum Kopf
        vel = vel / max(np.linalg.norm(vel), 1e-9)
        nxt = cur + vel * step_len
        _, q, n2 = hi.nearest(nxt, body=nxt[2] < hi.chin_z)
        d2 = float(np.dot(nxt - q, n2))
        if d2 < lim:
            nxt = nxt + n2 * (lim - d2)
        if style == "long" and nxt[2] < hi.chin_z and abs(nxt[0]) > 0.17:
            nxt[0] = math.copysign(0.17, nxt[0])
        top = hi.nose[2] + (0.05 if style == "short" else 0.085)
        if nxt[1] < hi.nose[1] + 0.085 and hi.chin_z - 0.01 < nxt[2] < top:
            lim_x = 0.074 if style == "long" else 0.069
            if abs(nxt[0]) < lim_x:
                nxt[0] = math.copysign(lim_x, sx)
        vel = (nxt - cur) / max(np.linalg.norm(nxt - cur), 1e-9)
        pts.append(nxt)
        if nxt[2] < z_end:
            break
    return _smooth_curve(np.array(pts), 4)


def _smooth_curve(pts, iters):
    """Glättet eine Führungskurve (Knicke durch Kollision entfernen), Wurzel bleibt fest."""
    p = pts.copy()
    for _ in range(iters):
        p[1:-1] = p[1:-1] * 0.5 + (p[:-2] + p[2:]) * 0.25
    return p


def _resample(pts, m):
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
    t = np.linspace(0, s[-1], m)
    return np.stack([np.interp(t, s, pts[:, i]) for i in range(3)], 1), s[-1]


def _wave(pts, hi, phase):
    """Weiche S-Wellen unterhalb der Ohren; benachbarte Kurven haben ähnliche Phase."""
    out = pts.copy()
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
    for k in range(1, len(pts)):
        amp = 0.008 * np.clip((hi.nose[2] - pts[k, 2]) / 0.15, 0, 1)
        radial = pts[k] - np.array([0.0, hi.center[1], pts[k, 2]])
        radial[2] = 0
        radial /= max(np.linalg.norm(radial), 1e-9)
        w = s[k] / 0.1 * 2 * np.pi + phase
        out[k] = pts[k] + radial * amp * math.sin(w) + np.array([0, 0, 1.0]) * amp * 0.3 * math.cos(w)
    return out


def build_sheets(info: G.BodyInfo, hi: HeadInfo, style: str, seed=3):
    """Haarschale: je Seite (und bei langen Haaren vor/hinter der Schulter) eine durchgehende Fläche aus
    benachbarten Führungskurven, mit Dicke (Außen-/Innenfläche + Ränder), Rillen und spitzen Partien."""
    rng = np.random.default_rng(seed)
    count = 46 if style == "long" else 40
    period = 3.4
    M = 34 if style == "long" else 16
    meshes = []
    for sx in (1.0, -1.0):
        roots, phis = part_roots(hi, sx, count, back_el=0.5 if style == "long" else 0.42)
        guides, fronts = [], []
        for k, (p0, phi) in enumerate(zip(roots, phis)):
            front_group = phi < 1.15
            g = grow_one(hi, p0, sx, style, phi, k, period, rng, front_group)
            if style == "long":
                g = _wave(g, hi, phase=0.6 * k)
            guides.append(g)
            fronts.append(front_group)
        meshes.append(_sheet(info, hi, guides, list(range(len(guides))), M, period, style, rng))
    return meshes


def _sheet(info, hi, guides, idxs, M, period, style, rng):
    N = len(guides)
    res = [_resample(g, M) for g in guides]
    P = np.stack([r[0] for r in res])          # (N, M, 3)
    L = np.array([r[1] for r in res])
    # quer über benachbarte Kurven glätten (keine Knitter zwischen den Kurven), Wurzeln bleiben
    for _ in range(3):
        Q = P.copy()
        Q[1:-1, 1:] = P[1:-1, 1:] * 0.5 + (P[:-2, 1:] + P[2:, 1:]) * 0.25
        P = Q
    # Außenrichtung je Punkt (von der Kopfmitte bzw. Körperoberfläche weg)
    out = np.zeros_like(P)
    for j in range(N):
        for m in range(M):
            p = P[j, m]
            if p[2] > hi.chin_z:
                d = p - hi.center
            else:
                d = hi.nearest(p, body=True)[2]
            out[j, m] = d / max(np.linalg.norm(d), 1e-9)
    clump = np.array([0.5 + 0.5 * math.cos(2 * math.pi * k / period) for k in idxs])
    tpos = np.linspace(0, 1, M)
    groove = 0.003 * (clump[:, None] - 0.5) * np.clip(tpos[None, :] * 4, 0, 1)
    thick_max = 0.011 if style == "long" else 0.012
    thick = thick_max * (1 - 0.75 * tpos[None, :] ** 1.5) * (0.75 + 0.5 * clump[:, None])
    outer = P + out * (groove + thick * 0.5)[..., None]
    inner = P - out * (thick * 0.5)[..., None]
    # Spitzen der Partien zusammenziehen (Rillen enden früher -> spitze Strähnen)
    for j in range(N):
        tip_pull = (1 - clump[j]) * 0.5
        outer[j, -3:] = outer[j, -3:] * (1 - tip_pull) + inner[j, -3:] * tip_pull
    verts = np.concatenate([outer.reshape(-1, 3), inner.reshape(-1, 3)])
    src = np.concatenate([P.reshape(-1, 3), P.reshape(-1, 3)])
    off = N * M

    def vid(j, m, layer):
        return layer * off + j * M + m

    faces, uv = [], []
    rnd = rng.random()
    for layer in (0, 1):
        for j in range(N - 1):
            for m in range(M - 1):
                q = [vid(j, m, layer), vid(j + 1, m, layer), vid(j + 1, m + 1, layer), vid(j, m + 1, layer)]
                if layer == 1:
                    q = q[::-1]
                faces.append(tuple(q))
                uv.append([(j * 0.11 + rnd, m / (M - 1) * L[j] / 0.35), ((j + 1) * 0.11 + rnd, m / (M - 1) * L[j + 1] / 0.35),
                           ((j + 1) * 0.11 + rnd, (m + 1) / (M - 1) * L[j + 1] / 0.35), (j * 0.11 + rnd, (m + 1) / (M - 1) * L[j] / 0.35)])
    # Ränder schließen: vorne/hinten (j = 0 / N-1) und unten (m = M-1)
    for j in (0, N - 1):
        for m in range(M - 1):
            q = [vid(j, m, 0), vid(j, m + 1, 0), vid(j, m + 1, 1), vid(j, m, 1)]
            faces.append(tuple(q if j == 0 else q[::-1]))
            uv.append([(0, m / (M - 1)), (0, (m + 1) / (M - 1)), (0.02, (m + 1) / (M - 1)), (0.02, m / (M - 1))])
    for j in range(N - 1):
        q = [vid(j, M - 1, 0), vid(j + 1, M - 1, 0), vid(j + 1, M - 1, 1), vid(j, M - 1, 1)]
        faces.append(tuple(q[::-1]))
        uv.append([(j * 0.11, 1.0), ((j + 1) * 0.11, 1.0), ((j + 1) * 0.11, 1.02), (j * 0.11, 1.02)])
    col = np.zeros((len(verts), 4))
    jj = np.tile(np.repeat(np.arange(N), M), 2)
    mm = np.tile(np.tile(np.arange(M), N), 2)
    col[:, 0] = mm / (M - 1)
    col[:, 1] = 0.35 + 0.5 * clump[jj]
    col[:, 2] = np.r_[np.ones(off), np.full(off, 0.35)]
    col[:, 3] = 1.0
    g = G.Garment("sheet")
    g.faces = faces
    g.uv = uv
    g.color = col
    nrm = C_normals(verts, faces)
    g.custom_normals = nrm
    wsp = np.clip((hi.neck_z + 0.03 - src[:, 2]) / 0.14, 0, 1)
    _layers_and_weights(info, hi, g, verts, wsp, src)
    return g


def C_normals(verts, faces):
    import hb_common as C
    return C.face_normals_and_vertex_normals(verts, faces)


def _layers_and_weights(info, hi, g, verts, wspine, src):
    """Shape Keys: Kopf-Teil folgt dem Kopf, Schulter-Teil der Körperoberfläche; gespeichert wird nur
    der Rest nach der Verschiebung der Knochen (Kopf bzw. spine_03)."""
    base_co = info.coords["Basis"]
    near_head = np.array([hi.nearest(p)[0] for p in src])
    near_body = np.array([hi.nearest(p, body=True)[0] for p in src])
    for L in info.layers:
        dh = info.coords[L][near_head] - base_co[near_head]
        db = info.coords[L][near_body] - base_co[near_body]
        delta = dh * (1 - wspine)[:, None] + db * wspine[:, None]
        sh = np.array(info.bones[L]["head"][0]) - np.array(info.bones["Basis"]["head"][0])
        ss = np.array(info.bones[L]["spine_03"][0]) - np.array(info.bones["Basis"]["spine_03"][0])
        shift = sh[None, :] * (1 - wspine)[:, None] + ss[None, :] * wspine[:, None]
        g.layers[L] = verts + delta - shift
    W = np.zeros((len(verts), len(info.bone_names)))
    W[:, info.bone_names.index("head")] = 1 - wspine
    W[:, info.bone_names.index("spine_03")] = wspine
    g.weights = W


def scalp_cap(info: G.BodyInfo, hi: HeadInfo, style: str, name: str) -> G.Garment:
    region = _hairline(hi, style, shrink=-0.02)
    co = info.coords["Basis"]
    idx, faces = G.submesh(info.body_faces, hi.head & region(co))
    idx, faces = G.keep_largest_parts(idx, faces, 20)
    g = G.Garment(name)
    g.faces = faces
    verts = co[idx] + info.normals["Basis"][idx] * 0.003
    g.uv = [[(co[i, 0] * 3 + 0.5, co[i, 1] * 3 + co[i, 2]) for i in f] for f in faces]
    c = np.zeros((len(idx), 4))
    nb = G.neighbors(len(idx), faces)
    bnd = sorted({v for e in G.boundary_edges(faces) for v in e})
    c[:, 0] = np.clip(G.geodesic_from(bnd, co[idx], nb, limit=0.05) / 0.02, 0, 1)
    c[:, 1] = 0.5
    c[:, 3] = 0.0          # Markierung "Kappe" für den Shader
    g.color = c
    out = co[idx] - hi.center
    g.custom_normals = out / np.linalg.norm(out, axis=1, keepdims=True)
    for L in info.layers:
        sh = np.array(info.bones[L]["head"][0]) - np.array(info.bones["Basis"]["head"][0])
        g.layers[L] = verts + (info.coords[L][idx] - co[idx]) - sh
    W = np.zeros((len(idx), len(info.bone_names)))
    W[:, info.bone_names.index("head")] = 1.0
    g.weights = W
    return g


def make_hair(info: G.BodyInfo, style: str, name: str) -> G.Garment:
    hi = HeadInfo(info)
    sheets = build_sheets(info, hi, style)
    cap = scalp_cap(info, hi, style, name + "Cap")
    merged = G.merge_garments(name, [cap] + sheets)
    merged.custom_normals = np.vstack([cap.custom_normals] + [sh.custom_normals for sh in sheets])
    merged.material_slots = ["M_Hair"]
    return merged
