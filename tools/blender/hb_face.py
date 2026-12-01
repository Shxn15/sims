"""Stilisiertes Gesicht (Sims-ähnlich, semi-realistisch):

* Wimpern/Brauen: die MakeHuman-Karten (folgen Blinzeln & Morphs) bekommen eigene, gerade UVs
  (u = innen -> außen, v = Ansatz -> Spitze bzw. unten -> oben). Darauf werden einfache Formen gemalt:
  Wimpern als Lidstrich + wenige spitze Cluster (Kanal R, Frauen) bzw. nur dünne Linie (Kanal G, Männer),
  Brauen weich und schlicht (R Frauen, G Männer etwas buschiger).
* Haut: gebackene weiche Schattierung (Umgebungsverdeckung + Krümmung) statt fleckiger Fototextur,
  Lippen als glatte Form (Abstandsfeld zur Lippenkante) mit Lippenlinie und Glanzlicht.
"""
import math
import os

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import hb_common as C
import hb_garments as G
import hb_textures as T


# ============================================================== Karten-UVs
def _components(n, faces):
    parent = list(range(n))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for f in faces:
        for i in f[1:]:
            ra, rb = find(f[0]), find(i)
            if ra != rb:
                parent[ra] = rb
    comps = {}
    for i in range(n):
        comps.setdefault(find(i), []).append(i)
    return list(comps.values())


def _bfs(starts, nb, n):
    dist = np.full(n, -1)
    q = list(starts)
    for s in q:
        dist[s] = 0
    k = 0
    while k < len(q):
        v = q[k]
        k += 1
        for u in nb[v]:
            if dist[u] < 0:
                dist[u] = dist[v] + 1
                q.append(u)
    return dist


def card_grid_uv(ob, root_fn, inner_fn, v_offset=lambda comp_co: 0.0, v_scale=1.0):
    """Setzt UVs für Quad-Streifen: u = Spalte/(C-1) (innen=0), v = Zeile/(R-1) (Ansatz=0).
    root_fn(side_points) -> Bewertung (kleiner = Ansatzseite); inner_fn(points) -> kleiner = innen."""
    me = ob.data
    co = np.array([v.co[:] for v in me.vertices])
    faces = [tuple(p.vertices) for p in me.polygons]
    n = len(co)
    nb = [set() for _ in range(n)]
    for f in faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            nb[a].add(b)
            nb[b].add(a)
    bnd = G.boundary_edges(faces)
    bnext = {}
    for a, b in bnd:
        bnext[a] = b
    uv_v = np.zeros((n, 2))
    for comp in _components(n, faces):
        cs = set(comp)
        corners = [i for i in comp if len(nb[i]) == 2]
        if len(corners) != 4:
            raise ValueError("Karte ist kein Quad-Raster: %s (%d Ecken)" % (ob.name, len(corners)))
        # Randschleife ab einer Ecke ablaufen und an Ecken teilen
        start = corners[0]
        loop = [start]
        v = bnext[start]
        while v != start:
            loop.append(v)
            v = bnext[v]
        sides, cur = [], [loop[0]]
        for v in loop[1:]:
            cur.append(v)
            if v in corners:
                sides.append(cur)
                cur = [v]
        cur.append(loop[0])
        sides.append(cur)
        sides.sort(key=len, reverse=True)
        long_sides, short_sides = sides[:2], sides[2:]
        root = min(long_sides, key=lambda s: root_fn(co[s]))
        inner = min(short_sides, key=lambda s: inner_fn(co[s]))
        sub_nb = [[u for u in nb[i] if u in cs] for i in range(n)]
        row = _bfs(root, sub_nb, n)
        col = _bfs(inner, sub_nb, n)
        rmax = max(row[i] for i in comp)
        cmax = max(col[i] for i in comp)
        off = v_offset(co[comp])
        for i in comp:
            uv_v[i] = (col[i] / max(cmax, 1), off + v_scale * row[i] / max(rmax, 1))
    uvl = me.uv_layers.active.data
    for loop in me.loops:
        u, vv = uv_v[loop.vertex_index]
        uvl[loop.index].uv = (u, 1.0 - vv)        # Blender-v unten; glTF/Godot-v = vv (oben = 0)


def offset_proxy(ob, dist: float) -> None:
    """Schiebt eine Karte (alle Shape Keys) entlang ihrer Normalen nach außen (aus der Haut heraus)."""
    me = ob.data
    faces = [tuple(p.vertices) for p in me.polygons]
    for kb in me.shape_keys.key_blocks:
        co = C.key_coords(ob, kb.name)
        nrm = C.face_normals_and_vertex_normals(co, faces)
        # Normalen der Karte zeigen evtl. nach innen -> an der Stirn ausrichten (nach vorne/oben)
        flip = np.sign(np.sum(nrm * np.array([0.0, -1.0, 0.3]), axis=1, keepdims=True))
        C.set_key_coords(ob, kb.name, co + nrm * flip * dist)


def restyle_cards(proxies: dict) -> None:
    eyes = np.array([v.co[:] for v in proxies["Eyes"].data.vertices])
    centers = {s: eyes[(eyes[:, 0] > 0) == (s > 0)].mean(axis=0) for s in (1, -1)}

    def eye_dist(pts):
        c = centers[1 if pts[:, 0].mean() > 0 else -1]
        return float(np.linalg.norm(pts - c, axis=1).mean())

    def lash_offset(pts):
        c = centers[1 if pts[:, 0].mean() > 0 else -1]
        return 0.0 if pts[:, 2].mean() > c[2] else 0.5      # oben: obere Bildhälfte, unten: untere

    card_grid_uv(proxies["Lashes"], root_fn=eye_dist, inner_fn=lambda p: float(np.abs(p[:, 0]).mean()),
                 v_offset=lash_offset, v_scale=0.5)
    brow_uv(proxies["Brows"])
    offset_proxy(proxies["Brows"], 0.0016)


def brow_uv(ob):
    """Brauen-Karten sind kein Raster: u = Lage entlang der Braue (innen 0 -> außen 1),
    v = Höhe relativ zu einer angepassten Mittellinie (0 unten, 1 oben)."""
    me = ob.data
    co = np.array([v.co[:] for v in me.vertices])
    faces = [tuple(p.vertices) for p in me.polygons]
    uv_v = np.zeros((len(co), 2))
    for comp in _components(len(co), faces):
        p = co[comp]
        ax = np.abs(p[:, 0])
        u = (ax - ax.min()) / max(np.ptp(ax), 1e-6)
        coef = np.polyfit(u, p[:, 2], 2)
        dz = p[:, 2] - np.polyval(coef, u)
        half = max(np.abs(dz).max(), 1e-6)
        for k, i in enumerate(comp):
            uv_v[i] = (u[k], 0.5 + 0.5 * dz[k] / half)
    uvl = me.uv_layers.active.data
    for loop in me.loops:
        u, vv = uv_v[loop.vertex_index]
        uvl[loop.index].uv = (u, vv)          # Blender-v: oben = 1


# ============================================================== Gemalte Texturen
def _save_topdown(img, name):
    """img: (H, W, 4), Zeile 0 = oben (Godot-UV v = 0)."""
    T.save(img[::-1].copy(), os.path.join(C.TEX_DIR, name))


def paint_lashes():
    W, H = 512, 512
    u = (np.arange(W) + 0.5)[None, :] / W
    vv = (np.arange(H) + 0.5)[:, None] / H
    out = np.zeros((H, W, 4))
    out[..., :3] = 1.0
    out[..., 3] = 1.0

    def spikes(v, positions, base_w, heights, lean, start):
        a = np.zeros(np.broadcast(u, v).shape)
        for p, h in zip(positions, heights):
            t = np.clip((v - start) / (h - start), 0, 1)
            inside = (v >= start - 0.02) & (v <= h)
            cx = p + lean * t ** 1.5
            half = base_w * (1 - t) ** 1.3
            a = np.maximum(a, np.clip(1 - np.abs(u - cx) / np.maximum(half, 1e-4), 0, 1) ** 0.6 * inside)
        return a

    # Obere Hälfte (v 0..0.5): Ansatz bei v=0
    v_up = vv / 0.5
    band_f = (v_up < 0.3 + 0.16 * u ** 2.2).astype(float) * (u > 0.04)
    wing = np.clip(1 - np.abs(v_up - (0.08 + 0.55 * np.clip(u - 0.82, 0, 1) * 4)) / 0.08, 0, 1) * (u > 0.82)
    sp_f = spikes(v_up, [0.36, 0.48, 0.59, 0.69, 0.78, 0.87, 0.95], 0.034,
                  [0.68, 0.74, 0.8, 0.86, 0.91, 0.95, 0.99], 0.04, 0.25)
    up_f = np.maximum(np.maximum(band_f, wing), sp_f)
    band_m = (v_up < 0.2 + 0.06 * u ** 2).astype(float) * (u > 0.06) * (u < 0.98)
    sp_m = spikes(v_up, [0.6, 0.74, 0.86, 0.95], 0.018, [0.34, 0.38, 0.42, 0.46], 0.02, 0.18) * 0.7
    up_m = np.maximum(band_m, sp_m)
    # Untere Hälfte (v 0.5..1): kleine einzelne Striche
    v_lo = (vv - 0.5) / 0.5
    lo_f = spikes(v_lo, [0.42, 0.55, 0.66, 0.76, 0.85, 0.93], 0.016, [0.4, 0.45, 0.5, 0.55, 0.58, 0.6], 0.02, 0.0)
    lo_m = lo_f * 0.0
    upper = vv < 0.5
    out[..., 0] = np.where(upper, up_f, lo_f)
    out[..., 1] = np.where(upper, up_m, lo_m)
    out[..., 2] = 0.0
    out[..., 3] = 1.0
    _save_topdown(out, "lashes.png")


def paint_brows():
    W, H = 512, 256
    rng = np.random.default_rng(4)
    u = (np.arange(W) + 0.5)[None, :] / W
    vv = (np.arange(H) + 0.5)[:, None] / H
    v = 1.0 - vv                         # v = 0 unten (Ansatzseite), 1 oben

    def brow(th_in, th_out, soft, arch, density):
        vc = 0.36 + arch * np.sin(np.pi * np.clip(u / 0.95, 0, 1) ** 0.75)
        th = th_in + (th_out - th_in) * np.clip(u, 0, 1) ** 1.25
        d = np.abs(v - vc) - th / 2
        a = np.clip(-d / soft, 0, 1)
        a *= np.clip((u - 0.03) / 0.12, 0, 1) * np.clip((0.99 - u) / 0.06, 0, 1)
        # wenige weiche, schräge Striche (nur angedeutet)
        strokes = np.zeros_like(a)
        for _ in range(70):
            x0 = rng.uniform(0.05, 0.95)
            ang = 0.9 - 0.8 * x0
            dist = np.abs((u - x0) * math.sin(ang) - (v - vc) * math.cos(ang) * 0.35)
            strokes = np.maximum(strokes, np.clip(1 - dist / 0.006, 0, 1) * rng.uniform(0.3, 0.7))
        return np.clip(a * (density + (1 - density) * strokes) + strokes * 0.25 * np.clip(-d / 0.05 + 0.6, 0, 1), 0, 1)

    out = np.ones((H, W, 4))
    out[..., 0] = brow(0.42, 0.1, 0.07, 0.12, 0.9)       # Frauen: weich, schmal auslaufend
    out[..., 1] = brow(0.58, 0.26, 0.09, 0.07, 0.85)     # Männer: buschiger, flacher
    out[..., 2] = 0.0
    _save_topdown(out, "brows.png")


# ============================================================== Haut-Schattierung + Lippen
def bake_face(info: G.BodyInfo, body_uv_tris, lips_mask: np.ndarray, beard: np.ndarray) -> None:
    """Schreibt skin_detail.png neu: R weiche Schattierung (0.5 neutral), G Lippen-Abstandsfeld
    (0.5 = Lippenkante, >0.5 innen), B Bart-Maske, A Lippen-Glanz/Schatten (0.5 neutral)."""
    co = info.coords["Basis"]
    nrm = info.normals["Basis"]
    mask = info.mask
    n = len(co)
    faces = info.body_faces
    bvh = BVHTree.FromPolygons([tuple(p) for p in co], faces, all_triangles=False)
    # Umgebungsverdeckung (lokal, 5 cm) mit festen Hemisphären-Richtungen
    dirs = []
    k = 24
    for i in range(k):
        z = (i + 0.5) / k
        r = math.sqrt(1 - z * z)
        a = i * 2.39996
        dirs.append((r * math.cos(a), r * math.sin(a), z))
    dirs = np.array(dirs)
    ao = np.ones(n)
    for i in np.where(mask)[0]:
        nn = nrm[i]
        t = np.cross(nn, [0, 0, 1] if abs(nn[2]) < 0.9 else [1, 0, 0])
        t /= np.linalg.norm(t)
        b = np.cross(nn, t)
        p = Vector(co[i] + nn * 0.0008)
        hit = 0.0
        for d in dirs:
            w = d[0] * t + d[1] * b + d[2] * nn
            loc, _, _, dist = bvh.ray_cast(p, Vector(w), 0.05)
            if loc is not None:
                hit += d[2] * (1 - dist / 0.05)
        ao[i] = 1 - hit / dirs[:, 2].sum() * 1.6
    ao = np.clip(ao, 0, 1)
    # Krümmung (konvex hell, konkav dunkel)
    nb = G.neighbors(n, faces)
    curv = np.zeros(n)
    for i in np.where(mask)[0]:
        if len(nb[i]):
            curv[i] = float(np.dot(co[i] - co[nb[i]].mean(axis=0), nrm[i]))
    curv = np.clip(curv / 0.0012, -1, 1)
    shade = 0.5 + 0.42 * (ao - 1.0) + 0.1 * curv
    # Lippen: Abstandsfeld zur Kante der Lippen-Gruppe
    lips = lips_mask > 0.5
    d_out = G.geodesic_from(np.where(lips)[0], co, nb, limit=0.02)
    edge_in = np.array([lips[i] and (~lips[nb[i]]).any() for i in range(n)])
    d_in = G.geodesic_from(np.where(edge_in)[0], co, nb, limit=0.02)
    sdist = np.where(lips, -d_in, d_out)
    lipf = np.clip(0.5 - sdist / 0.012, 0, 1)
    # Lippen-Glanz: Unterlippe Mitte, kleiner Punkt Oberlippe; Mundwinkel dunkler
    lip_i = np.where(lips)[0]
    zm = np.median(co[lip_i, 2])
    zmin, zmax = co[lip_i, 2].min(), co[lip_i, 2].max()
    xmax = np.abs(co[lip_i, 0]).max()
    hl = np.exp(-((co[:, 0] / 0.0085) ** 2 + ((co[:, 2] - (zmin + 0.62 * (zm - zmin))) / 0.0028) ** 2))
    hl += 0.5 * np.exp(-((co[:, 0] / 0.006) ** 2 + ((co[:, 2] - (zm + 0.55 * (zmax - zm))) / 0.0018) ** 2))
    corner = np.clip((np.abs(co[:, 0]) - 0.7 * xmax) / (0.3 * xmax), 0, 1)
    gloss = 0.5 + 0.5 * np.clip(hl, 0, 1) * (lipf > 0.4) - 0.25 * corner * (lipf > 0.3)
    vals = {0: shade, 1: lipf, 2: beard, 3: gloss}
    path = os.path.join(C.TEX_DIR, "skin_detail.png")
    size = 1024
    img = np.zeros((size, size, 4))
    for ch, v in vals.items():
        acc, cov = rasterize(body_uv_tris, v, size)
        # Ränder der UV-Inseln auffüllen, dann weich zeichnen (ohne Hintergrund einzumischen)
        sig = 2.5 if ch == 0 else 1.2
        num = T.blur(acc * cov, sig)
        den = T.blur(cov, sig)
        fill = {0: 0.5, 1: 0.0, 2: 0.0, 3: 0.5}[ch]
        img[..., ch] = np.where(den > 1e-3, num / np.maximum(den, 1e-6), fill)
    T.save(np.clip(img, 0, 1), path)


def rasterize(tris, vals, size):
    acc = np.zeros((size, size))
    cov = np.zeros((size, size))
    for uv, vi in tris:
        p = np.array(uv) * size
        m = vals[list(vi)]
        x0, y0 = np.floor(p.min(axis=0)).astype(int)
        x1, y1 = np.ceil(p.max(axis=0)).astype(int)
        x0, y0 = max(x0, 0), max(y0, 0)
        x1, y1 = min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        a, b, c = p
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-12:
            continue
        l1 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / den
        l2 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / den
        l3 = 1 - l1 - l2
        inside = (l1 >= -0.01) & (l2 >= -0.01) & (l3 >= -0.01)
        val = l1 * m[0] + l2 * m[1] + l3 * m[2]
        acc[y0:y1 + 1, x0:x1 + 1][inside] = val[inside]
        cov[y0:y1 + 1, x0:x1 + 1][inside] = 1.0
    return acc, cov
