"""Kleidung, die aus der Körperform abgeleitet wird: T-Shirt, Jeans, Kleid, Sneaker.

Jedes Kleidungsstück wird für JEDEN Morph-Key neu aus der entsprechenden Körperform berechnet
(Abstand zur Haut, Faltenwurf unter der Brust, gerades Hosenbein, ausgestellter Rock ...). Die
Differenzen werden als gleichnamige Shape Keys gespeichert -> die Kleidung passt sich in Godot
live an alle Körper-Regler an. Stoffdicke: Säume bekommen einen echten Rand (Kante nach innen).

Vertex-Farbe der Kleidung: R = Abstand zum Saum (0..1 auf 10 cm, für Nähte im Shader),
G = Teil (0 Rumpf, 0.5 Ärmel/Bein, 1 Sohle bei Schuhen), B = Zusatzmaske (Bündchen/Schnürung), A = 1.
UV: zylindrische Abwicklung in Metern (u = Umfang, v = Höhe) -> Stoffmuster laufen senkrecht.
"""
import heapq
import math

import bpy
import numpy as np

import hb_body
import hb_common as C

ARM_BONES = {"l": ["upperarm_l", "lowerarm_l", "hand_l"], "r": ["upperarm_r", "lowerarm_r", "hand_r"]}
LEG_BONES = {"l": ["thigh_l", "calf_l", "foot_l", "ball_l"], "r": ["thigh_r", "calf_r", "foot_r", "ball_r"]}
TORSO_BONES = ["pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"]
HEAD_BONES = ["neck_01", "head"]


# ============================================================== Analyse des Körpers
class BodyInfo:
    """Regionen, Parameter entlang Armen/Beinen und Normalen je Morph-Layer."""

    def __init__(self, ctx: dict):
        self.ctx = ctx
        body = ctx["body"]
        self.body = body
        self.layers = ["Basis"] + hb_body.all_key_names()
        self.coords = {"Basis": ctx["coords"]["__base"]}
        for k in hb_body.all_key_names():
            self.coords[k] = ctx["coords"][k]
        self.mask = ctx["body_mask"]
        self.bone_names = [b.name for b in ctx["armature"].data.bones]
        self.W = C.weights_matrix(body, self.bone_names)
        bi = {n: i for i, n in enumerate(self.bone_names)}

        def wsum(names):
            out = np.zeros(len(self.W))
            for n in names:
                if n in bi:
                    out += self.W[:, bi[n]]
            return out

        fingers = {"l": [n for n in self.bone_names if n.endswith("_l") and n.split("_")[0] in
                         ("thumb", "index", "middle", "ring", "pinky")],
                   "r": [n for n in self.bone_names if n.endswith("_r") and n.split("_")[0] in
                         ("thumb", "index", "middle", "ring", "pinky")]}
        self.w_head = wsum(HEAD_BONES)
        self.w_neck = wsum(["neck_01"])
        self.w_torso = wsum(TORSO_BONES)
        self.w_arm = {s: wsum(ARM_BONES[s] + fingers[s]) for s in "lr"}
        self.w_upperarm = {s: wsum(["upperarm_" + s]) for s in "lr"}
        self.w_leg = {s: wsum(LEG_BONES[s]) for s in "lr"}
        self.w_foot = {s: wsum(["foot_" + s, "ball_" + s]) for s in "lr"}
        self.w_thigh = {s: wsum(["thigh_" + s]) for s in "lr"}
        self.w_pelvis = wsum(["pelvis"])
        # Körper-Faces (nur Haut, ohne Helfer)
        me = body.data
        self.faces_all = [tuple(p.vertices) for p in me.polygons]
        self.body_faces = [f for f in self.faces_all if all(self.mask[i] for i in f)]
        self.normals = {}
        self.bones = {}
        cubes = {}
        for vg in body.vertex_groups:
            if vg.name.startswith("joint-"):
                cubes[vg.name] = np.where(C.vertex_group_mask(body, vg.name, 0.01))[0]
        import json
        rig_json = json.load(open(C.mpfb_data("rigs", "standard", "rig.%s.json" % hb_body.RIG)))
        for L in self.layers:
            self.normals[L] = C.face_normals_and_vertex_normals(self.coords[L], self.body_faces)
            self.bones[L] = hb_body.bone_positions(rig_json, self.coords[L], cubes)
        co = self.coords["Basis"]
        # Parameter entlang Arm (0 Schulter, 1 Ellbogen, 2 Handgelenk) und Bein (0 Hüfte, 1 Knie, 2 Knöchel)
        self.t_arm = {s: self._chain_t(co, self.bones["Basis"], ["upperarm_" + s, "lowerarm_" + s, "hand_" + s]) for s in "lr"}
        self.t_leg = {s: self._chain_t(co, self.bones["Basis"], ["thigh_" + s, "calf_" + s, "foot_" + s]) for s in "lr"}
        self.side = np.where(co[:, 0] >= 0, "l", "r")

    @staticmethod
    def _chain_t(co, bones, chain):
        pts = [np.array(bones[chain[0]][0]), np.array(bones[chain[1]][0]), np.array(bones[chain[2]][0])]
        best_d = np.full(len(co), 1e9)
        t = np.zeros(len(co))
        for k in range(2):
            a, b = pts[k], pts[k + 1]
            ab = b - a
            s = np.clip(((co - a) @ ab) / (ab @ ab), -0.5, 1.5)
            d = np.linalg.norm(co - (a + np.outer(np.clip(s, 0, 1), ab)), axis=1)
            better = d < best_d
            best_d = np.where(better, d, best_d)
            t = np.where(better, s + k, t)
        return t

    def arm_w(self):
        return self.w_arm["l"] + self.w_arm["r"]

    def leg_w(self):
        return self.w_leg["l"] + self.w_leg["r"]

    def t_arm_v(self):
        return np.where(self.w_arm["l"] >= self.w_arm["r"], self.t_arm["l"], self.t_arm["r"])

    def t_leg_v(self):
        return np.where(self.w_leg["l"] >= self.w_leg["r"], self.t_leg["l"], self.t_leg["r"])

    def landmark_z(self, layer: str, bone: str, end: int = 0) -> float:
        return float(self.bones[layer][bone][end][2])


# ============================================================== Mesh-Werkzeuge
def submesh(faces_all, vsel: np.ndarray):
    """Faces, deren Vertices alle ausgewählt sind; liefert (alte Indizes, neue Faces)."""
    faces = [f for f in faces_all if all(vsel[i] for i in f)]
    used = sorted({i for f in faces for i in f})
    remap = {o: n for n, o in enumerate(used)}
    return np.array(used), [tuple(remap[i] for i in f) for f in faces]


def keep_largest_parts(idx, faces, min_faces=40):
    """Entfernt kleine abgetrennte Inseln (Ausfransen an Schnittkanten)."""
    n = len(idx)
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
    count = {}
    for f in faces:
        r = find(f[0])
        count[r] = count.get(r, 0) + 1
    faces = [f for f in faces if count[find(f[0])] >= min_faces]
    used = sorted({i for f in faces for i in f})
    remap = {o: k for k, o in enumerate(used)}
    return idx[used], [tuple(remap[i] for i in f) for f in faces]


def edges_of(faces):
    cnt = {}
    for f in faces:
        for i in range(len(f)):
            e = (f[i], f[(i + 1) % len(f)])
            k = (min(e), max(e))
            cnt.setdefault(k, []).append(e)
    return cnt


def boundary_edges(faces):
    """Gerichtete Randkanten (in Face-Umlaufrichtung)."""
    return [v[0] for k, v in edges_of(faces).items() if len(v) == 1]


def neighbors(n, faces):
    nb = [set() for _ in range(n)]
    for f in faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            nb[a].add(b)
            nb[b].add(a)
    return [np.array(sorted(s), dtype=int) for s in nb]


def geodesic_from(seeds, co, nb, limit=0.3):
    dist = np.full(len(co), limit)
    h = []
    for s in seeds:
        dist[s] = 0.0
        h.append((0.0, s))
    heapq.heapify(h)
    while h:
        d, v = heapq.heappop(h)
        if d > dist[v]:
            continue
        for u in nb[v]:
            nd = d + float(np.linalg.norm(co[u] - co[v]))
            if nd < dist[u]:
                dist[u] = nd
                heapq.heappush(h, (nd, u))
    return dist


def padded_neighbors(nb):
    m = max(len(n) for n in nb)
    idx = np.full((len(nb), m), -1, dtype=int)
    for i, n in enumerate(nb):
        idx[i, :len(n)] = n
    cnt = (idx >= 0).sum(axis=1)
    idx_safe = np.where(idx >= 0, idx, np.arange(len(nb))[:, None])
    return idx_safe, cnt, idx >= 0


def smooth(co, nbp, iters, lam, fixed_mask=None):
    idx, cnt, valid = nbp
    co = co.copy()
    for _ in range(iters):
        avg = (co[idx] * valid[..., None]).sum(axis=1) / np.maximum(cnt, 1)[:, None]
        new = co + lam * (avg - co)
        if fixed_mask is not None:
            new[fixed_mask] = co[fixed_mask]
        co = new
    return co


# ============================================================== Kleidungsstück-Container
class Garment:
    def __init__(self, name: str):
        self.name = name
        self.layers = {}      # layer -> (n,3)
        self.faces = []
        self.weights = None   # (n, nbones)
        self.uv = None        # per loop (Liste von (u,v)) in Face-Reihenfolge
        self.color = None     # (n,4)
        self.material_slots = ["M_" + name]
        self.face_mat = None

    def build_object(self, bone_names, armature) -> bpy.types.Object:
        base = self.layers["Basis"]
        ob = C.new_object(self.name, base, self.faces)
        me = ob.data
        if self.uv is not None:
            uvl = me.uv_layers.new(name="UVMap")
            flat = np.array([c for f in self.uv for c in f], dtype=np.float32).ravel()
            uvl.data.foreach_set("uv", flat)
        if self.color is not None:
            attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
            attr.data.foreach_set("color", self.color.astype(np.float32).ravel())
            me.color_attributes.active_color = attr
        for s in self.material_slots:
            mat = bpy.data.materials.get(s) or bpy.data.materials.new(s)
            me.materials.append(mat)
        if self.face_mat is not None:
            me.polygons.foreach_set("material_index", self.face_mat)
        C.smooth_shade(ob)
        if getattr(self, "custom_normals", None) is not None:
            me.normals_split_custom_set_from_vertices([tuple(n) for n in self.custom_normals])
        ob.shape_key_add(name="Basis")
        for L, co in self.layers.items():
            if L == "Basis":
                continue
            ob.shape_key_add(name=L)
            C.set_key_coords(ob, L, co)
        assign_weights(ob, self.weights, bone_names)
        ob.parent = armature
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = armature
        return ob


def assign_weights(ob, W, bone_names, max_influences=4):
    for j, n in enumerate(bone_names):
        col = W[:, j]
        nz = np.where(col > 1e-4)[0]
        if len(nz) == 0:
            continue
        vg = ob.vertex_groups.new(name=n)
        for i in nz:
            vg.add([int(i)], float(col[i]), "REPLACE")


def normalize_weights(W, k=4):
    W = W.copy()
    if W.shape[1] > k:
        thr = -np.sort(-W, axis=1)[:, k - 1:k]
        W[W < thr] = 0
    s = W.sum(axis=1, keepdims=True)
    return W / np.maximum(s, 1e-9)


# ============================================================== UV-Abwicklung
def cylinder_uv(co, faces, part, axes):
    """part[i] -> Index in axes: (origin, axis_dir, ref_dir, radius). Liefert UV je Loop (Meter)."""
    uv_faces = []
    for f in faces:
        p = np.bincount([part[i] for i in f]).argmax()
        o, ax, ref, rad = axes[p]
        ref2 = np.cross(ax, ref)
        vals = []
        for i in f:
            d = co[i] - o
            h = d @ ax
            a = math.atan2(d @ ref2, d @ ref)
            vals.append([a * rad, h])
        us = [v[0] for v in vals]
        if max(us) - min(us) > math.pi * rad:
            for v in vals:
                if v[0] < 0:
                    v[0] += 2 * math.pi * rad
        # Teile im UV-Raum versetzen, damit Muster nicht exakt gleich anfangen
        for v in vals:
            v[0] += p * 1.7
        uv_faces.append([tuple(v) for v in vals])
    return uv_faces


# ============================================================== Saum / Stoffdicke
def add_hem(g: Garment, nbp_normals_fn, thickness: float, extend: dict = None):
    """Hängt an jede Randkante eine Kante nach innen (Stoffdicke). extend: optional Verlängerung
    {vertex_mask_fn: (richtung_fn, länge)} wird hier nicht genutzt."""
    faces = g.faces
    bnd = boundary_edges(faces)
    bverts = sorted({v for e in bnd for v in e})
    n0 = len(g.layers["Basis"])
    new_index = {v: n0 + k for k, v in enumerate(bverts)}
    for L, co in g.layers.items():
        nrm = nbp_normals_fn(co)
        inner = co[bverts] - nrm[bverts] * thickness
        g.layers[L] = np.vstack([co, inner])
    new_faces = []
    for a, b in bnd:
        # Original-Face hat a->b; die Randkante zeigt nach außen, neue Fläche b->a->a'->b'
        new_faces.append((b, a, new_index[a], new_index[b]))
    g.faces = faces + new_faces
    if g.weights is not None:
        g.weights = np.vstack([g.weights, g.weights[bverts]])
    if g.color is not None:
        c = g.color[bverts].copy()
        c[:, 0] = 0.0
        g.color = np.vstack([g.color, c])
    if g.uv is not None:
        # UV der neuen Flächen: von den angrenzenden Loops übernehmen
        loop_uv = {}
        for f, uvs in zip(faces, g.uv):
            for i, v in enumerate(f):
                loop_uv.setdefault(v, uvs[i])
        for a, b in bnd:
            ua, ub = loop_uv[a], loop_uv[b]
            g.uv.append([ub, ua, (ua[0], ua[1] - thickness * 2), (ub[0], ub[1] - thickness * 2)])
    if g.face_mat is not None:
        g.face_mat = list(g.face_mat) + [g.face_mat[0]] * len(new_faces)
    return bverts


def garment_normals_fn(faces):
    def fn(co):
        return C.face_normals_and_vertex_normals(co, faces)
    return fn


# ============================================================== Gemeinsamer Ablauf "Haut-Kopie"
def smooth_hems(Q, P, Nb, data, hem_gap):
    """Glättet die Saumkanten entlang des Randes (gegen Treppenstufen der Vertex-Auswahl) und zieht
    den Rand an die Haut (Stoffkante liegt an). hem_gap(P) -> Abstand am Rand."""
    bm = data["bmask"]
    idx = np.where(bm)[0]
    nbs = [data["bnb"][i] for i in idx]
    ok = np.array([len(n) == 2 for n in nbs])
    idx = idx[ok]
    a = np.array([n[0] for n, o in zip(nbs, ok) if o])
    b = np.array([n[1] for n, o in zip(nbs, ok) if o])
    Q = Q.copy()
    for _ in range(14):
        Q[idx] = Q[idx] * 0.5 + (Q[a] + Q[b]) * 0.25
    if hem_gap is not None:
        gap = hem_gap(P)
        # Rand und erster Ring: an die Haut legen (Abstand gap), aber nie in die Haut
        near = data["hem_dist"] < 0.02
        d = ((Q - P) * Nb).sum(axis=1)
        w = np.clip(1 - data["hem_dist"] / 0.02, 0, 1) * near * (gap > 0)
        target = np.where(gap > 0, gap, d)
        Q = Q + Nb * ((target - d) * w)[:, None]
    return push_outside(Q, P, Nb, np.full(len(Q), 0.0015))


def skin_garment(info: BodyInfo, name: str, vsel: np.ndarray, part_of, axes_fn, shape_fn,
                 thickness: float, smooth_iters=6, extra_color=None, hem_gap=None) -> Garment:
    """Kleidung aus ausgewählten Körper-Faces. shape_fn(layer, P, Nb, idx, nbp, data) -> neue Positionen."""
    idx, faces = submesh(info.body_faces, vsel)
    idx, faces = keep_largest_parts(idx, faces)
    g = Garment(name)
    g.faces = faces
    nb = neighbors(len(idx), faces)
    nbp = padded_neighbors(nb)
    bnd = boundary_edges(faces)
    bmask = np.zeros(len(idx), bool)
    for a, b in bnd:
        bmask[a] = bmask[b] = True
    base_co = info.coords["Basis"][idx]
    hem_dist = geodesic_from(np.where(bmask)[0], base_co, nb, limit=0.1)
    bnb = [[] for _ in range(len(idx))]
    for a, b in bnd:
        bnb[a].append(b)
        bnb[b].append(a)
    data = {"bmask": bmask, "hem_dist": hem_dist, "nb": nb, "bnb": bnb}
    for L in info.layers:
        P = info.coords[L][idx]
        Nb = info.normals[L][idx]
        Q = shape_fn(L, P, Nb, idx, nbp, data)
        g.layers[L] = smooth_hems(Q, P, Nb, data, hem_gap)
    part = part_of(idx)
    g.uv = cylinder_uv(g.layers["Basis"], faces, part, axes_fn())
    g.weights = normalize_weights(info.W[idx])
    col = np.ones((len(idx), 4))
    col[:, 0] = np.clip(hem_dist / 0.1, 0, 1)
    col[:, 1] = np.where(part > 0, 0.5, 0.0)
    col[:, 2] = 0.0 if extra_color is None else extra_color(idx, data)
    g.color = col
    g.source_idx = idx
    add_hem(g, garment_normals_fn(faces), thickness)
    return g


def push_outside(P, Bp, Bn, gap):
    """Hält Punkte mindestens gap vor der Haut (entlang der Haut-Normalen des Ursprungs-Vertex)."""
    d = ((P - Bp) * Bn).sum(axis=1)
    need = np.maximum(gap - d, 0.0)
    return P + Bn * need[:, None]


def radial(P, origin, axis):
    d = P - origin
    h = d @ axis
    r_vec = d - np.outer(h, axis)
    r = np.linalg.norm(r_vec, axis=1)
    return h, r, r_vec / np.maximum(r, 1e-9)[:, None]


# ============================================================== T-Shirt
def make_tshirt(info: BodyInfo) -> Garment:
    co = info.coords["Basis"]
    L0 = "Basis"
    z_pelvis = info.landmark_z(L0, "pelvis", 0)
    z_neck = info.landmark_z(L0, "neck_01", 0)
    t_arm = info.t_arm_v()
    arm_w = info.arm_w()
    hem_z = z_pelvis - 0.06
    neck = np.array(info.bones[L0]["neck_01"][0])
    # Rundhals: Ellipse um die Halsbasis (vorne etwas tiefer ausgeschnitten)
    ey = np.where(co[:, 1] < neck[1], 0.068, 0.058)
    inside_collar = ((co[:, 0] / 0.074) ** 2 + ((co[:, 1] - neck[1] + 0.004) / ey) ** 2 < 1.0) & (co[:, 2] > neck[2] - 0.075)
    vsel = (info.mask & (info.w_head < 0.25) & ~inside_collar & (co[:, 2] < neck[2] + 0.02)
            & (co[:, 2] > hem_z)
            & ((arm_w < 0.5) | (t_arm < 0.42)))
    yc = float(np.median(co[info.mask & (info.w_torso > 0.8), 1]))

    def part_of(idx):
        p = np.zeros(len(idx), int)
        p[(info.w_arm["l"][idx] > 0.5)] = 1
        p[(info.w_arm["r"][idx] > 0.5)] = 2
        return p

    def axes():
        b = info.bones["Basis"]
        out = [(np.array([0, yc, 0.0]), np.array([0, 0, 1.0]), np.array([0, -1.0, 0]), 0.16)]
        for s in "lr":
            a = np.array(b["upperarm_" + s][0])
            e = np.array(b["lowerarm_" + s][0])
            ax = (e - a) / np.linalg.norm(e - a)
            out.append((a, ax, np.array([0, -1.0, 0]), 0.05))
        return out

    def shape(L, P, Nb, idx, nbp, data):
        b = info.bones[L]
        is_arm = (info.w_arm["l"][idx] + info.w_arm["r"][idx]) > 0.5
        z_hem = float(b["pelvis"][0][2]) - 0.06
        # Grundabstand: unten etwas mehr (liegt über dem Hosenbund)
        gap = 0.0055 + 0.0065 * np.clip((z_hem + 0.09 - P[:, 2]) / 0.06, 0, 1)
        gap = gap + 0.002 * np.clip(1 - data["hem_dist"] / 0.025, 0, 1)
        Q = P + Nb * gap[:, None]
        # Faltenwurf am Rumpf: Stoff hängt von Brust/Schulterblättern gerade nach unten
        tor = ~is_arm
        origin = np.array([0.0, yc, 0.0])
        h, r, rd = radial(Q, origin, np.array([0, 0, 1.0]))
        th = np.arctan2(rd[:, 0], -rd[:, 1])
        ti = np.where(tor)[0]
        dth = np.abs(((th[ti][:, None] - th[ti][None, :]) + np.pi) % (2 * np.pi) - np.pi)
        dz = h[ti][None, :] - h[ti][:, None]
        ok = (dth < 0.10) & (dz > 0) & (dz < 0.22)
        cand = np.where(ok, r[ti][None, :] - 0.22 * dz, -1.0)
        rmax = np.maximum(r[ti], cand.max(axis=1))
        r2 = r.copy()
        r2[ti] = rmax
        Q[tor] = origin + np.outer(h[tor], [0, 0, 1.0]) + rd[tor] * r2[tor][:, None]
        # Ärmel: lockerer, zum Saum hin weiter
        for s in "lr":
            m = (info.w_arm[s][idx] > 0.5)
            if not m.any():
                continue
            a = np.array(b["upperarm_" + s][0])
            e = np.array(b["lowerarm_" + s][0])
            ax = (e - a) / np.linalg.norm(e - a)
            hh, rr, rdd = radial(Q[m], a, ax)
            ease = 0.004 + 0.012 * np.clip(hh / np.linalg.norm(e - a), 0, 1) ** 1.5
            Q[m] = a + np.outer(hh, ax) + rdd * (rr + ease)[:, None]
        # Glätten (Stoff überbrückt Mulden), dann wieder vor die Haut schieben
        for _ in range(3):
            Q = smooth(Q, nbp, 4, 0.5, fixed_mask=data["bmask"])
            Q = push_outside(Q, P, Nb, gap)
        return Q

    def collar(idx, data):
        z = co[idx, 2]
        return np.where((data["hem_dist"] < 0.018) & (z > z_neck - 0.1), 1.0, 0.0)

    z_low = hem_z + 0.12

    def hem_gap(P):
        return np.where(P[:, 2] > z_low, 0.0028, -1.0)

    g = skin_garment(info, "Shirt", vsel, part_of, axes, shape, thickness=0.0035, extra_color=collar, hem_gap=hem_gap)
    return g


# ============================================================== Jeans
def make_jeans(info: BodyInfo) -> Garment:
    co = info.coords["Basis"]
    L0 = "Basis"
    z_pelvis = info.landmark_z(L0, "pelvis", 0)
    t_leg = info.t_leg_v()
    top_z = z_pelvis + 0.035
    vsel = (info.mask & (info.arm_w() < 0.5) & (co[:, 2] < top_z)
            & ((info.leg_w() < 0.5) | (t_leg < 1.93))
            & (info.w_foot["l"] + info.w_foot["r"] < 0.35))

    def part_of(idx):
        p = np.zeros(len(idx), int)
        p[(info.w_leg["l"][idx] > 0.5)] = 1
        p[(info.w_leg["r"][idx] > 0.5)] = 2
        return p

    def axes():
        b = info.bones["Basis"]
        yc = float(np.median(co[info.mask & (info.w_pelvis > 0.6), 1]))
        out = [(np.array([0, yc, 0.0]), np.array([0, 0, 1.0]), np.array([0, -1.0, 0]), 0.17)]
        for s in "lr":
            a = np.array(b["thigh_" + s][0])
            e = np.array(b["foot_" + s][0])
            ax = (e - a) / np.linalg.norm(e - a)
            out.append((a, -ax, np.array([0, -1.0, 0]), 0.07))
        return out

    def shape(L, P, Nb, idx, nbp, data):
        b = info.bones[L]
        gap = 0.0045 + 0.003 * np.clip(1 - data["hem_dist"] / 0.035, 0, 1) * (P[:, 2] > float(b["pelvis"][0][2]) - 0.05)
        Q = P + Nb * gap[:, None]
        for s in "lr":
            m = (info.w_leg[s][idx] > 0.5)
            hip = np.array(b["thigh_" + s][0])
            knee = np.array(b["calf_" + s][0])
            ankle = np.array(b["foot_" + s][0])
            # Bein-Achse: Hüfte -> Knöchel (gerade geschnittenes Hosenbein)
            ax = (ankle - hip) / np.linalg.norm(ankle - hip)
            hh, rr, rdd = radial(Q[m], hip, ax)
            tl = hh / np.linalg.norm(ankle - hip)
            thigh_len = np.linalg.norm(knee - hip) / np.linalg.norm(ankle - hip)
            # Mindestradius: ab Mitte Oberschenkel gerade, zum Saum leicht ausgestellt
            rmin = np.interp(tl, [0.0, thigh_len * 0.6, thigh_len, 1.0], [0.0, 0.072, 0.064, 0.071])
            rnew = np.maximum(rr, rmin)
            # weich überblenden, damit keine Kante entsteht
            k = np.clip((tl - thigh_len * 0.35) / 0.15, 0, 1)
            rnew = rr + (rnew - rr) * k
            Q[m] = hip + np.outer(hh, ax) + rdd * rnew[:, None]
        for _ in range(2):
            Q = smooth(Q, nbp, 3, 0.5, fixed_mask=data["bmask"])
            Q = push_outside(Q, P, Nb, gap)
        return Q

    def band(idx, data):
        z = co[idx, 2]
        return np.where((data["hem_dist"] < 0.04) & (z > z_pelvis - 0.05), 1.0, 0.0)

    g = skin_garment(info, "Jeans", vsel, part_of, axes, shape, thickness=0.004, smooth_iters=4, extra_color=band)
    extend_leg_hems(info, g, length=0.055)
    return g


def extend_leg_hems(info: BodyInfo, g: Garment, length: float):
    """Verlängert die Hosenbeine über den Knöchel (fällt auf den Schuh)."""
    base = g.layers["Basis"]
    # Saum-Ringe: Hem-Innenkante (neu angelegte Vertices) unterhalb Knie
    low = np.where(base[:, 2] < 0.25)[0]
    if len(low) == 0:
        return
    for L in g.layers:
        co = g.layers[L].copy()
        zmin_body = info.coords[L][info.mask, 2].min()
        # Unterste 4 cm nach unten strecken
        z_ankle = co[low, 2].min()
        w = np.clip(1 - (co[low, 2] - z_ankle) / 0.05, 0, 1)
        co[low, 2] -= w * length
        co[low, 2] = np.maximum(co[low, 2], zmin_body + 0.02)
        g.layers[L] = co


# ============================================================== Kleid (Oberteil aus Haut + gelofteter Rock)
def make_dress(info: BodyInfo):
    co = info.coords["Basis"]
    L0 = "Basis"
    z_pelvis = info.landmark_z(L0, "pelvis", 0)
    arm_w = info.arm_w()
    w_up = info.w_upperarm["l"] + info.w_upperarm["r"]
    neck = np.array(info.bones[L0]["neck_01"][0])
    z_arm = float(info.bones[L0]["upperarm_l"][0][2]) - 0.075
    waist_z = z_pelvis + 0.07
    ax = np.abs(co[:, 0])
    strap = np.abs(ax - 0.088) < 0.021
    front = co[:, 1] < neck[1] - 0.02
    # Ausschnitt vorne (zwischen den Trägern) und hinten, unterhalb der Achsel nur Rumpf
    upper = co[:, 2] > z_arm
    neckline_f = front & (ax < 0.068) & (co[:, 2] > z_arm - 0.012)
    neckline_b = ~front & (ax < 0.066) & (co[:, 2] > z_arm + 0.01)
    keep_upper = strap & ~neckline_f & ~neckline_b
    vsel = (info.mask & (info.w_head < 0.2) & (info.w_neck < 0.35) & (arm_w < 0.25) & (w_up < 0.1)
            & (co[:, 2] > waist_z - 0.03) & (co[:, 2] < neck[2] + 0.01) & (info.leg_w() < 0.3)
            & (~upper | keep_upper) & ~neckline_f)
    yc = float(np.median(co[info.mask & (info.w_torso > 0.8), 1]))

    def part_of(idx):
        return np.zeros(len(idx), int)

    def axes():
        return [(np.array([0, yc, 0.0]), np.array([0, 0, 1.0]), np.array([0, -1.0, 0]), 0.16)]

    def shape(L, P, Nb, idx, nbp, data):
        gap = 0.003 + 0.0015 * np.clip(1 - data["hem_dist"] / 0.02, 0, 1)
        Q = P + Nb * gap[:, None]
        origin = np.array([0.0, yc, 0.0])
        h, r, rd = radial(Q, origin, np.array([0, 0, 1.0]))
        th = np.arctan2(rd[:, 0], -rd[:, 1])
        dth = np.abs(((th[:, None] - th[None, :]) + np.pi) % (2 * np.pi) - np.pi)
        dz = h[None, :] - h[:, None]
        ok = (dth < 0.09) & (dz > 0) & (dz < 0.16)
        cand = np.where(ok, r[None, :] - 0.35 * dz, -1.0)
        r2 = np.maximum(r, cand.max(axis=1))
        Q = origin + np.outer(h, [0, 0, 1.0]) + rd * r2[:, None]
        for _ in range(2):
            Q = smooth(Q, nbp, 3, 0.5, fixed_mask=data["bmask"])
            Q = push_outside(Q, P, Nb, gap)
        return Q

    top = skin_garment(info, "DressTop", vsel, part_of, axes, shape, thickness=0.003,
                       hem_gap=lambda P: np.where(P[:, 2] > waist_z + 0.08, 0.0022, -1.0))
    skirt = make_skirt(info, yc, waist_z)
    return merge_garments("Dress", [top, skirt])


def make_skirt(info: BodyInfo, yc: float, waist_z0: float) -> Garment:
    """Rock als Loft: Ringe von der Taille bis über das Knie, Radius je Winkel aus der konvexen
    Hülle des Körperquerschnitts (+Zugabe, Glockenform, weiche Falten)."""
    NA, NR = 64, 22
    g = Garment("Skirt")
    rng = np.random.default_rng(7)
    fold_phase = rng.uniform(0, 2 * np.pi, 3)
    lower_body = info.mask & (info.arm_w() < 0.3)
    angles = np.linspace(-np.pi, np.pi, NA, endpoint=False)
    for L in info.layers:
        co = info.coords[L]
        b = info.bones[L]
        z_waist = float(b["pelvis"][0][2]) + 0.07 + 0.02
        z_knee = float(b["calf_l"][0][2])
        z_hem = z_knee + 0.04
        ring_z = np.array([z_waist + (z_hem - z_waist) * (t ** 1.15) for t in np.linspace(0, 1, NR)])
        pts = np.zeros((NR, NA, 3))
        sel = co[lower_body]
        prev_r = None
        for k, z in enumerate(ring_z):
            band = sel[np.abs(sel[:, 2] - z) < 0.02]
            c = np.array([0.0, yc])
            d = band[:, :2] - c
            a = np.arctan2(d[:, 0], -d[:, 1])
            rr = np.linalg.norm(d, axis=1)
            # Radius je Winkel = maximaler Körperradius in einem Winkelfenster (konvexe Hülle-Näherung)
            r_ang = np.zeros(NA)
            for j, ang in enumerate(angles):
                dd = np.abs((a - ang + np.pi) % (2 * np.pi) - np.pi)
                m = dd < 0.35
                r_ang[j] = rr[m].max() if m.any() else (r_ang[j - 1] if j else 0.12)
            t = k / (NR - 1)
            ease = 0.008 + 0.012 * t
            if prev_r is not None:
                r_ang = np.maximum(r_ang, prev_r)   # A-Linie: Rock wird nach unten nicht enger
            flare = 1.0 + 0.10 * t ** 1.4
            folds = 1.0 + (0.035 * np.sin(9 * angles + fold_phase[0]) + 0.02 * np.sin(5 * angles + fold_phase[1])) * t ** 1.5
            r_fin = (r_ang + ease) * flare * folds
            # glätten über die Winkel
            r_fin = np.convolve(np.r_[r_fin[-3:], r_fin, r_fin[:3]], np.ones(5) / 5, mode="same")[3:-3]
            prev_r = r_ang
            pts[k, :, 0] = c[0] + np.sin(angles) * r_fin
            pts[k, :, 1] = c[1] - np.cos(angles) * r_fin
            pts[k, :, 2] = z
        g.layers[L] = pts.reshape(-1, 3)
    faces = []
    for k in range(NR - 1):
        for j in range(NA):
            a = k * NA + j
            b2 = k * NA + (j + 1) % NA
            faces.append((a, a + NA, b2 + NA, b2))
    g.faces = faces
    base = g.layers["Basis"]
    # UV: Umfang/Höhe in Metern
    uv = []
    for f in faces:
        vals = []
        for i in f:
            j = i % NA
            u = (j / NA) * 2 * np.pi * 0.2
            vals.append([u, base[i, 2]])
        if max(v[0] for v in vals) - min(v[0] for v in vals) > np.pi * 0.2:
            for v in vals:
                if v[0] < 0.2:
                    v[0] += 2 * np.pi * 0.2
        uv.append([tuple(v) for v in vals])
    g.uv = uv
    # Gewichte: oben Becken, unten Mischung Becken/Oberschenkel der Seite
    bi = {n: i for i, n in enumerate(info.bone_names)}
    W = np.zeros((len(base), len(info.bone_names)))
    for i in range(len(base)):
        k = i // NA
        t = k / (NR - 1)
        x = base[i, 0]
        side_l = np.clip(0.5 + x / 0.12, 0, 1)
        W[i, bi["pelvis"]] = 1.0 - 0.6 * t
        W[i, bi["thigh_l"]] = 0.6 * t * side_l
        W[i, bi["thigh_r"]] = 0.6 * t * (1 - side_l)
    g.weights = normalize_weights(W)
    col = np.ones((len(base), 4))
    zr = base[:, 2]
    col[:, 0] = np.clip(np.minimum(zr - zr.min(), zr.max() - zr) / 0.1, 0, 1)
    col[:, 1] = 0.5
    col[:, 2] = 0.0
    g.color = col
    add_hem(g, garment_normals_fn(faces), 0.003)
    return g


def merge_garments(name: str, parts: list) -> Garment:
    g = Garment(name)
    off = 0
    g.faces = []
    g.uv = []
    for p in parts:
        g.faces += [tuple(i + off for i in f) for f in p.faces]
        g.uv += p.uv
        off += len(p.layers["Basis"])
    for L in parts[0].layers:
        g.layers[L] = np.vstack([p.layers[L] for p in parts])
    g.weights = np.vstack([p.weights for p in parts])
    g.color = np.vstack([p.color for p in parts])
    if hasattr(parts[0], "source_idx"):
        g.source_idx = parts[0].source_idx
    return g


# ============================================================== Sneaker (Loft aus dem Fußumriss)
def make_sneakers(info: BodyInfo) -> Garment:
    NA, NUP = 40, 9
    g = Garment("Sneakers")
    g.material_slots = ["M_Sneakers"]
    all_faces = []
    layers = {L: [] for L in info.layers}
    colors = []
    weights = []
    uv_along = []
    bi = {n: i for i, n in enumerate(info.bone_names)}
    angles = np.linspace(0, 2 * np.pi, NA, endpoint=False)
    offset = 0
    for s in "lr":
        foot_sel = info.mask & ((info.w_foot[s] > 0.3) | ((info.w_leg[s] > 0.5) & (info.coords["Basis"][:, 2] < 0.075)))
        for L in info.layers:
            co = info.coords[L]
            b = info.bones[L]
            fp = co[foot_sel]
            ankle = np.array(b["foot_" + s][0])
            toe = np.array(b["ball_" + s][1])
            zmin = co[info.mask, 2].min()
            # Fußumriss in XY: Radius je Winkel um den Fußmittelpunkt
            c = np.array([fp[:, 0].mean(), fp[:, 1].mean()])
            d = fp[:, :2] - c
            a = np.arctan2(d[:, 1], d[:, 0])
            rr = np.linalg.norm(d, axis=1)
            r_ang = np.zeros(NA)
            for j, ang in enumerate(angles):
                dd = np.abs((a - ang + np.pi) % (2 * np.pi) - np.pi)
                m = dd < 0.3
                r_ang[j] = rr[m].max() if m.any() else 0.05
            r_ang = np.convolve(np.r_[r_ang[-2:], r_ang, r_ang[:2]], np.ones(5) / 5, mode="same")[2:-2]
            outline = np.stack([c[0] + np.cos(angles) * (r_ang + 0.009), c[1] + np.sin(angles) * (r_ang + 0.009)], 1)
            sole_out = np.stack([c[0] + np.cos(angles) * (r_ang + 0.013), c[1] + np.sin(angles) * (r_ang + 0.013)], 1)
            # Knöchel-Öffnung (Ellipse um die Knöchelachse, etwas hinter der Mitte)
            ank = np.array([ankle[0], ankle[1] + 0.012])
            open_r = np.array([0.047, 0.055])
            opening = np.stack([ank[0] + np.cos(angles) * open_r[0], ank[1] + np.sin(angles) * open_r[1]], 1)
            # Höhe des Schaftrands je Winkel: hinten höher (Ferse), vorne auf dem Spann
            fwd = np.array([toe[0] - ank[0], toe[1] - ank[1]])
            fwd /= np.linalg.norm(fwd)
            dirs = np.stack([np.cos(angles), np.sin(angles)], 1)
            front_amt = np.clip(dirs @ fwd, -1, 1)
            z_sole = zmin + 0.028
            z_collar = zmin + 0.078 - 0.014 * front_amt
            rows = []
            rows.append(np.c_[sole_out, np.full(NA, zmin + 0.0)])          # Sohle unten
            rows.append(np.c_[sole_out, np.full(NA, z_sole)])               # Sohlenkante oben
            rows.append(np.c_[outline, np.full(NA, z_sole + 0.002)])        # Übergang zum Obermaterial
            for k in range(1, NUP + 1):
                t = k / NUP
                # Horizontal vom Umriss zur Öffnung; vorne (Zehen) zuerst flach, dann ansteigen
                hz = 1 - (1 - t) ** 2.2
                xy = outline + (opening - outline) * (t ** (1.0 + 0.9 * np.clip(front_amt, 0, 1)))[:, None]
                z = z_sole + (z_collar - z_sole) * hz
                # Zehenkappe gewölbt
                bulge = 0.012 * np.sin(np.pi * t) * np.clip(front_amt, 0, 1)
                rows.append(np.c_[xy, z + bulge])
            pts = np.concatenate(rows)
            layers[L].append(pts)
        nrows = 3 + NUP
        for k in range(nrows - 1):
            for j in range(NA):
                a_ = offset + k * NA + j
                b_ = offset + k * NA + (j + 1) % NA
                all_faces.append((a_, b_, b_ + NA, a_ + NA))
        # Sohlenboden (Fan um Mittelpunkt)
        center_idx = offset + nrows * NA
        for L in info.layers:
            sole = layers[L][-1][:NA]
            layers[L][-1] = np.vstack([layers[L][-1], [[sole[:, 0].mean(), sole[:, 1].mean(), sole[:, 2].mean()]]])
        for j in range(NA):
            all_faces.append((offset + (j + 1) % NA, offset + j, center_idx))
        nv = nrows * NA + 1
        col = np.ones((nv, 4))
        row = np.r_[np.repeat(np.arange(nrows), NA), 0]
        col[:, 1] = np.where(row <= 1, 1.0, 0.0)                     # Sohle
        col[:, 0] = np.clip((nrows - 1 - row) / (nrows - 1), 0, 1)    # Höhe (für Ösen/Kappe)
        base_pts = layers["Basis"][-1]
        ank = np.array(info.bones["Basis"]["foot_" + s][0])
        toe = np.array(info.bones["Basis"]["ball_" + s][1])
        fwd = (toe - ank)[:2] / np.linalg.norm((toe - ank)[:2])
        along = (base_pts[:, :2] - ank[:2]) @ fwd
        lat = np.abs((base_pts[:, :2] - ank[:2]) @ np.array([-fwd[1], fwd[0]]))
        col[:, 2] = np.where((row >= 6) & (along > 0.0) & (along < 0.11) & (lat < 0.03), 1.0, 0.0)  # Schnürung
        col[:, 2] = np.where((row >= 5) & (along < -0.045), 0.5, col[:, 2])                          # Fersenkappe
        uv_along.append(along)
        colors.append(col)
        W = np.zeros((nv, len(info.bone_names)))
        W[:, bi["foot_" + s]] = np.clip(1 - np.clip(along - 0.07, 0, 1) / 0.05, 0, 1)
        W[:, bi["ball_" + s]] = 1 - W[:, bi["foot_" + s]]
        weights.append(W)
        offset += nv
    for L in info.layers:
        g.layers[L] = np.vstack(layers[L])
    g.faces = all_faces
    g.color = np.vstack(colors)
    g.weights = normalize_weights(np.vstack(weights))
    base = g.layers["Basis"]
    along = np.concatenate(uv_along)
    # UV: u = Länge entlang des Fußes (m), v = Höhe (m) -> Schnürung/Profil laufen quer
    g.uv = [[(float(along[i]), float(base[i, 2])) for i in f] for f in all_faces]
    return g


# ============================================================== Masken für den Körper
def body_hide_masks(info: BodyInfo, garments: dict) -> np.ndarray:
    """Bitmaske je Körper-Vertex: unter welchem Kleidungsstück ist die Haut sicher verdeckt.
    Bit 0 Shirt, 1 Jeans, 2 Kleid, 3 Sneaker."""
    n = len(info.coords["Basis"])
    bits = np.zeros(n, int)
    nb_all = neighbors(n, info.body_faces)
    co = info.coords["Basis"]
    for bit, (name, margin) in enumerate([("Shirt", 0.022), ("Jeans", 0.02), ("Dress", 0.02), ("Sneakers", 0.0)]):
        g = garments.get(name)
        if g is None:
            continue
        if name == "Sneakers":
            cover = info.mask & ((info.w_foot["l"] + info.w_foot["r"] > 0.25) | (co[:, 2] < 0.07))
            bits[cover] |= 1 << bit
            continue
        cover = np.zeros(n, bool)
        if hasattr(g, "source_sets"):
            for s in g.source_sets:
                cover[s] = True
        else:
            cover[g.source_idx] = True
        edge = cover & np.array([not cover[nb_all[i]].all() if len(nb_all[i]) else True for i in range(n)])
        dist = geodesic_from(np.where(edge)[0], co, nb_all, limit=0.2)
        hide = cover & (dist > margin)
        if name == "Dress":
            # Unter dem Rock: Oberschenkel bis knapp über den Saum
            z_knee = info.landmark_z("Basis", "calf_l", 0)
            z_waist = info.landmark_z("Basis", "pelvis", 0) + 0.07
            legs = info.mask & (co[:, 2] > z_knee + 0.12) & (co[:, 2] < z_waist) & (info.arm_w() < 0.3)
            hide |= legs
        bits[hide] |= 1 << bit
    return bits


def beard_mask(info: BodyInfo, lips_mask: np.ndarray) -> np.ndarray:
    """Weiche Maske für Bartschatten/Stoppeln: Oberlippe, Kinn, Kieferlinie, untere Wangen, Koteletten."""
    co = info.coords["Basis"]
    head = info.mask & (info.w_head > 0.4)
    idx = np.where(head)[0]
    nose_i = idx[np.argmin(co[idx, 1])]
    nose = co[nose_i]
    ax = np.abs(co[:, 0])
    chin_c = idx[(np.abs(co[idx, 0]) < 0.02) & (co[idx, 1] < nose[1] + 0.045)]
    chin_z = co[chin_c, 2].min()
    line = nose[2] - 0.012 + 0.45 * np.maximum(ax - 0.022, 0.0)       # Wangenlinie steigt zu den Ohren
    soft_top = np.clip((line - co[:, 2]) / 0.012, 0, 1)
    soft_bottom = np.clip((co[:, 2] - (chin_z - 0.045)) / 0.015, 0, 1)
    front = np.clip((nose[1] + 0.085 - co[:, 1]) / 0.015, 0, 1)
    m = soft_top * soft_bottom * front * head
    # Koteletten vor den Ohren
    side = np.clip(1 - np.abs(co[:, 1] - (nose[1] + 0.075)) / 0.012, 0, 1) * (ax > 0.055) \
        * np.clip((nose[2] + 0.035 - co[:, 2]) / 0.01, 0, 1) * head
    m = np.maximum(m, side)
    m *= 1.0 - np.clip(lips_mask * 1.5, 0, 1)
    return np.clip(m, 0, 1)


def face_masks(info: BodyInfo) -> np.ndarray:
    """R = Wangenröte, G = Lippen, B = Sommersprossen-Bereich (Nase/Wangen) als weiche Masken."""
    body = info.body
    co = info.coords["Basis"]
    n = len(co)
    out = np.zeros((n, 3))
    lips = C.vertex_group_mask(body, "lips", 0.5) if "lips" in body.vertex_groups else np.zeros(n, bool)
    nb_all = neighbors(n, info.body_faces)
    if lips.any():
        # Lippen-Gruppe, Rand einen Ring weich auslaufen lassen
        out[lips, 1] = 1.0
        ring = np.array([(not lips[i]) and lips[nb_all[i]].any() for i in range(n)])
        out[ring, 1] = 0.35
    head = info.mask & (info.w_head > 0.5)
    hc = co[head]
    # Gesichts-Landmarken grob aus der Geometrie: Nasenspitze = vorderster Punkt des Kopfes
    nose_i = np.where(head)[0][np.argmin(hc[:, 1])]
    nose = co[nose_i]
    for side in (-1, 1):
        cheek = nose + np.array([0.042 * side, 0.018, 0.0])
        d = np.linalg.norm(co - cheek, axis=1)
        out[:, 0] = np.maximum(out[:, 0], np.clip(1 - d / 0.03, 0, 1) ** 1.5 * head)
    dn = np.linalg.norm((co - (nose + np.array([0, 0.012, 0.012]))) * np.array([0.8, 1.4, 1.6]), axis=1)
    out[:, 0] = np.maximum(out[:, 0], np.clip(1 - dn / 0.02, 0, 1) * 0.6 * head)
    df = np.linalg.norm((co - (nose + np.array([0, 0.022, 0.018]))) * np.array([0.6, 1.2, 1.7]), axis=1)
    out[:, 2] = np.clip(1 - df / 0.038, 0, 1) ** 0.7 * head * (co[:, 1] < nose[1] + 0.04)
    return out
