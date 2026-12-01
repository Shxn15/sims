"""Texturen für die Figuren (läuft in Blender, nutzt nur numpy + bpy.data.images).

* hair_paint.png – prozedural: gemalte Strähnenstruktur für das 3D-Haarmodell (kein Alpha).
* eye_base.png   – CC0-MakeHuman-Augentextur (nur noch für die Lederhaut-Struktur), verkleinert.
Hautschattierung, Lippen, Wimpern und Brauen entstehen in hb_face.py.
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


def hair_paint() -> None:
    """Gemalte Haarstruktur (ohne Alpha): weiche Strähnen-Streifen entlang v, kachelbar."""
    rng = np.random.default_rng(11)
    w, h = 256, 512
    x = (np.arange(w) + 0.5)[None, :] / w
    y = (np.arange(h) + 0.5)[:, None] / h
    lum = np.full((h, w), 0.78)
    for _ in range(90):
        cx = rng.uniform(0, 1)
        width = rng.uniform(0.006, 0.03)
        amp = rng.uniform(-0.22, 0.25)
        k = rng.integers(1, 3)
        wob = 0.01 * np.sin(2 * np.pi * (k * y + rng.uniform(0, 1)))
        d = np.abs(((x - cx - wob) + 0.5) % 1.0 - 0.5)
        lum += amp * np.exp(-(d / width) ** 2)
    lum = np.clip(lum, 0.35, 1.15) / 1.15
    out = np.ones((h, w, 4))
    out[..., 0] = out[..., 1] = out[..., 2] = lum
    save(out, os.path.join(C.TEX_DIR, "hair_paint.png"))


def copies(assets: str) -> None:
    for src, dst, f in (("eyes/materials/brown_eye.png", "eye_base.png", 2),):
        px = downsample(load(os.path.join(assets, src)), f)
        save(px, os.path.join(C.TEX_DIR, dst))


def build_all(assets: str) -> None:
    os.makedirs(C.TEX_DIR, exist_ok=True)
    hair_paint()
    copies(assets)
