"""Texturen für die Figuren (läuft in Blender, nutzt nur numpy + bpy.data.images).

* skin_detail.png  – aus der CC0-MakeHuman-Haut "young_caucasian_female": R = Helligkeits-Detail
                     (Poren, Falten; 0.5 = neutral), G = lokale Rötung (Lippen, Brustwarzen, Knie),
                     B = 0.5. Der Hautton selbst kommt stufenlos aus dem Shader.
* skin_normal.png  – Normal-Map (OpenGL) aus dem Hochpass der Helligkeit.
* hair_strands.png – prozedural: feine Haarsträhnen (RGB Helligkeit, A Deckkraft, Spitzen auslaufend).
* eye_base.png, brows.png, lashes.png – CC0-MakeHuman-Texturen, verkleinert.
"""
import os

import bpy
import numpy as np

import hb_common as C


def load(path: str) -> np.ndarray:
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(img)
    return px


def save(px: np.ndarray, path: str) -> None:
    h, w = px.shape[:2]
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.clip(px, 0, 1).astype(np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def downsample(px: np.ndarray, f: int) -> np.ndarray:
    h, w, c = px.shape
    return px.reshape(h // f, f, w // f, f, c).mean(axis=(1, 3))


def blur(a: np.ndarray, sigma: float) -> np.ndarray:
    h, w = a.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    k = np.exp(-2 * (np.pi * sigma) ** 2 * (fx ** 2 + fy ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * k))


def skin(assets: str) -> None:
    src = load(os.path.join(assets, "skins/young_caucasian_female/young_lightskinned_female_diffuse.png"))
    px = downsample(src, 2)
    rgb = px[..., :3]
    lum = rgb @ np.array([0.3, 0.59, 0.11])
    low = blur(lum, 18)
    detail = np.clip(lum / np.maximum(low, 1e-3), 0.6, 1.4)
    red = (rgb[..., 0] - rgb[..., 1]) / np.maximum(lum, 1e-3)
    red_low = blur(red, 3)
    ref = np.median(red_low)
    out = np.ones_like(px)
    out[..., 0] = 0.5 + (detail - 1.0) * 1.25
    out[..., 1] = np.clip(0.5 + (red_low - ref) * 1.6, 0, 1)
    out[..., 2] = 0.5
    save(out, os.path.join(C.TEX_DIR, "skin_detail.png"))
    # Normal-Map aus feinem Höhen-Hochpass
    hgt = lum - blur(lum, 3)
    gy, gx = np.gradient(hgt)
    s = 6.0
    n = np.dstack([-gx * s, gy * s, np.ones_like(hgt)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    nm = np.ones_like(px)
    nm[..., :3] = n * 0.5 + 0.5
    save(nm, os.path.join(C.TEX_DIR, "skin_normal.png"))


def hair_strands() -> None:
    rng = np.random.default_rng(11)
    w, h = 256, 512
    out = np.zeros((h, w, 4), np.float32)
    v = np.linspace(0, 1, h)[:, None]       # Bild-Zeile 0 = unten in Blender
    x = np.arange(w)[None, :]
    lum = np.full((h, w), 0.0)
    alpha = np.zeros((h, w))
    for _ in range(420):
        cx = rng.uniform(0, w)
        width = rng.uniform(0.6, 1.8)
        bright = rng.uniform(0.55, 1.0)
        length = rng.uniform(0.7, 1.0)
        wob = rng.uniform(-6, 6)
        cxv = cx + wob * v ** 2
        d = np.abs(((x - cxv) + w / 2) % w - w / 2)
        prof = np.clip(1 - d / width, 0, 1)
        # Zeile 0 (unten) = Ansatz, oben = Spitze; Spitzen laufen aus
        tip = np.clip((length - (1 - v)) / 0.12, 0, 1)
        a = prof * tip
        lum = np.maximum(lum, a * bright)
        alpha = np.maximum(alpha, a)
    # Blender-Zeile 0 = unten im Bild. Ansatz (oben im Bild) = UV v=0 in glTF/Godot.
    out[..., 0] = lum
    out[..., 1] = lum
    out[..., 2] = lum
    edge = np.clip(np.minimum(x, w - 1 - x) / 10.0, 0, 1)
    out[..., 3] = np.clip(alpha * 1.6, 0, 1) * (0.35 + 0.65 * edge)
    save(out, os.path.join(C.TEX_DIR, "hair_strands.png"))


def copies(assets: str) -> None:
    for src, dst, f in (("eyes/materials/brown_eye.png", "eye_base.png", 2),
                        ("eyebrows/eyebrow001/eyebrow001.png", "brows.png", 2),
                        ("eyelashes/eyelashes01/eyelashes01.png", "lashes.png", 2)):
        px = downsample(load(os.path.join(assets, src)), f)
        save(px, os.path.join(C.TEX_DIR, dst))


def build_all(assets: str) -> None:
    os.makedirs(C.TEX_DIR, exist_ok=True)
    skin(assets)
    hair_strands()
    copies(assets)


def bake_vertex_mask_into_skin(body_uv_tris, vertex_mask, channel=2) -> None:
    """Rastert eine Vertex-Maske über die Body-UVs in einen Kanal von skin_detail.png (B = Bart)."""
    path = os.path.join(C.TEX_DIR, "skin_detail.png")
    px = load(path)
    h, w = px.shape[:2]
    acc = np.zeros((h, w))
    for (uv, m) in body_uv_tris:
        if max(m) < 0.01:
            continue
        p = np.array(uv) * [w, h]
        x0, y0 = np.floor(p.min(axis=0)).astype(int)
        x1, y1 = np.ceil(p.max(axis=0)).astype(int)
        x0, y0 = max(x0, 0), max(y0, 0)
        x1, y1 = min(x1, w - 1), min(y1, h - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        a, b, c = p
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-9:
            continue
        l1 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / den
        l2 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / den
        l3 = 1 - l1 - l2
        inside = (l1 >= -0.02) & (l2 >= -0.02) & (l3 >= -0.02)
        val = l1 * m[0] + l2 * m[1] + l3 * m[2]
        sub = acc[y0:y1 + 1, x0:x1 + 1]
        sub[inside] = np.maximum(sub[inside], val[inside])
    acc = blur(acc, 1.5)
    px[..., channel] = np.clip(acc, 0, 1)
    save(px, path)
