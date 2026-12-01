#!/usr/bin/env python3
"""Klänge für Version 0.4 (Werkstatt & Tuning) – prozedural erzeugt, keine fremden Aufnahmen.

Aufruf:  python3 tools/gen_sounds_garage.py [zielordner]   (Standard: assets/sounds)

Reifen: Das alte Quietschen war ein reiner Sinuston (~1,65 kHz) und klang "piepsig". Echtes
Reifenquietschen entsteht durch Haft-Gleit-Effekte im Gummi: mehrere schmalbandige, unruhig
wandernde Resonanzen (500-1400 Hz) in breitbandigem Rauschen, mit zufälligen Lautstärkeschwankungen.
Dazu kommen ein leises "Schieben" der Reifen in schnellen Kurven (tire_scrub) und das Abrollgeräusch
auf Asphalt (tire_roll). Alle Schleifen sind nahtlos (kreisförmige Filterung über FFT).
"""
import os
import sys
import wave

import numpy as np

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")
os.makedirs(OUT, exist_ok=True)


def save(name, y, gain_db=-1.5):
    y = np.asarray(y, dtype=np.float64)
    y = y - np.mean(y)
    peak = np.max(np.abs(y)) + 1e-12
    y = y / peak * (10 ** (gain_db / 20.0))
    data = (np.clip(y, -1, 1) * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("%-18s %5.2f s" % (name, len(y) / SR))


def fft_filter(x, lo=None, hi=None, slope=6.0):
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    g = np.ones_like(f)
    if lo:
        g *= 1.0 / (1.0 + (lo / np.maximum(f, 1e-3)) ** slope)
    if hi:
        g *= 1.0 / (1.0 + (f / hi) ** slope)
    return np.fft.irfft(X * g, n)


def smooth_noise(n, rate, rng):
    """Langsame, nahtlose Zufallskurve (-1..1) mit ca. 'rate' Schwankungen pro Sekunde."""
    x = rng.standard_normal(n)
    y = fft_filter(x, None, rate, 2)
    return y / (np.max(np.abs(y)) + 1e-9)


def env_ad(n, attack, decay):
    t = np.arange(n) / SR
    return np.minimum(t / max(attack, 1e-4), 1.0) * np.exp(-t / decay)


def pad(*parts):
    n = max(len(p[1]) + p[0] for p in parts)
    y = np.zeros(n)
    for off, sig in parts:
        y[off:off + len(sig)] += sig
    return y


def gen_tires():
    rng = np.random.default_rng(71)
    dur = 3.0
    n = int(dur * SR)
    t = np.arange(n) / SR
    # Quietschen: 4 Stimmen mit wandernder Tonhöhe und Lautstärke
    y = np.zeros(n)
    for k, base in enumerate((620.0, 790.0, 1010.0, 1280.0)):
        wander = smooth_noise(n, 3.0 + k, rng) * base * 0.06 + smooth_noise(n, 18.0, rng) * base * 0.015
        f = base + wander
        phase = 2 * np.pi * np.cumsum(f) / SR
        amp = np.clip(0.55 + 0.6 * smooth_noise(n, 4.0 + k * 1.3, rng), 0.0, 1.0) ** 1.5
        voice = np.sin(phase) + 0.25 * np.sin(2 * phase + 0.7) + 0.08 * np.sin(3 * phase)
        y += voice * amp * (0.9 ** k)
    # Rauschen mit Gummi-Resonanzen
    nz = rng.standard_normal(n)
    X = np.fft.rfft(nz)
    fr = np.fft.rfftfreq(n, 1.0 / SR)
    g = np.zeros_like(fr)
    for c, bw, a in ((700, 160, 1.0), (1100, 260, 0.8), (1800, 500, 0.45), (400, 120, 0.5)):
        g += a * np.exp(-0.5 * ((fr - c) / bw) ** 2)
    band = np.fft.irfft(X * g, n)
    band /= np.max(np.abs(band)) + 1e-9
    grain = np.clip(0.6 + 0.5 * smooth_noise(n, 25.0, rng), 0.1, 1.0)
    y = y / (np.max(np.abs(y)) + 1e-9) * 0.7 + band * grain * 0.55
    y = np.tanh(y * 1.4)
    save("tire_screech", fft_filter(y, 250, 3800, 3), -4.0)

    # Schieben in schnellen Kurven: dumpfes, körniges Gummirauschen ohne Ton
    nz = rng.standard_normal(n)
    X = np.fft.rfft(nz)
    X /= np.sqrt(np.maximum(fr, 30.0))
    scrub = np.fft.irfft(X, n)
    scrub = fft_filter(scrub, 140, 1300, 3)
    scrub /= np.max(np.abs(scrub)) + 1e-9
    scrub *= np.clip(0.7 + 0.4 * smooth_noise(n, 9.0, rng), 0.2, 1.0)
    save("tire_scrub", scrub, -6.0)

    # Abrollgeräusch: tiefes Rumpeln + feines Asphalt-Rauschen
    nz = rng.standard_normal(n)
    X = np.fft.rfft(nz)
    X /= np.maximum(fr, 25.0) ** 0.8
    roll = np.fft.irfft(X, n)
    roll = fft_filter(roll, 35, 520, 2)
    roll /= np.max(np.abs(roll)) + 1e-9
    hiss = fft_filter(rng.standard_normal(n), 900, 4000, 2)
    hiss /= np.max(np.abs(hiss)) + 1e-9
    roll = roll + hiss * 0.12
    save("tire_roll", roll, -6.0)


def gen_turbo():
    rng = np.random.default_rng(83)
    n = int(1.0 * SR)
    t = np.arange(n) / SR
    f0 = 2600.0
    whistle = np.sin(2 * np.pi * f0 * t + 0.4 * np.sin(2 * np.pi * 7.0 * t)) * 0.6
    whistle += 0.25 * np.sin(2 * np.pi * f0 * 1.5 * t)
    hiss = fft_filter(rng.standard_normal(n), 1500, 7000, 3)
    hiss /= np.max(np.abs(hiss)) + 1e-9
    save("turbo_spool", whistle + hiss * 0.5, -10.0)
    # Abblasventil: "Pschhh" mit Flattern
    m = int(0.7 * SR)
    tm = np.arange(m) / SR
    burst = fft_filter(rng.standard_normal(m), 900, 6500, 3)
    burst /= np.max(np.abs(burst)) + 1e-9
    flutter = 0.65 + 0.35 * np.sign(np.sin(2 * np.pi * (34 - 18 * tm) * tm))
    env = np.minimum(tm / 0.008, 1.0) * np.exp(-tm / 0.18)
    save("turbo_blowoff", burst * env * flutter, -3.0)


def resonant_hit(n, rng, freqs, decay, noise=0.5):
    t = np.arange(n) / SR
    y = np.zeros(n)
    for f in freqs:
        y += rng.uniform(0.3, 1.0) * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / (decay * rng.uniform(0.6, 1.3)))
    nz = fft_filter(rng.standard_normal(n), 400, 6000, 2) * np.exp(-t / 0.015)
    return y + nz * noise


def gen_garage_sfx():
    rng = np.random.default_rng(97)
    # Teil fällt ab und klappert auf dem Asphalt
    n = int(0.25 * SR)
    hits = []
    off = 0
    for k in range(5):
        amp = 1.0 / (1 + k * 0.7)
        hits.append((off, amp * resonant_hit(n, rng, rng.uniform(300, 2800, 5), 0.05, 0.8)))
        off += int(rng.uniform(0.07, 0.16) * SR)
    save("part_fall", pad(*hits), -3.0)
    # Rolltor: rhythmisches Rattern + Motor
    m = int(2.6 * SR)
    t = np.arange(m) / SR
    clicks = np.zeros(m)
    for k in range(int(2.4 * 11)):
        p = int((k / 11.0 + rng.uniform(0, 0.01)) * SR)
        seg = resonant_hit(int(0.06 * SR), rng, rng.uniform(500, 2200, 3), 0.02, 0.6)
        end = min(m, p + len(seg))
        clicks[p:end] += seg[: end - p] * rng.uniform(0.6, 1.0)
    motor = np.sin(2 * np.pi * 95 * t) * 0.3 + np.sin(2 * np.pi * 190 * t) * 0.15
    motor += fft_filter(rng.standard_normal(m), 80, 600, 2) * 0.08
    env = np.minimum(t / 0.15, 1.0) * np.clip((2.6 - t) / 0.2, 0, 1)
    save("roller_door", (clicks * 0.6 + motor) * env, -5.0)
    # Ratsche (Leistungsteile einbauen)
    hits = []
    for k in range(9):
        hits.append((int(k * 0.075 * SR), resonant_hit(int(0.06 * SR), rng, [2400, 3600, 5200], 0.012, 0.9)))
    hits.append((int(0.75 * SR), 0.8 * resonant_hit(int(0.3 * SR), rng, [180, 420, 960], 0.08, 0.4)))
    save("wrench", pad(*hits), -4.0)
    # Lackierpistole
    m = int(1.1 * SR)
    t = np.arange(m) / SR
    spray = fft_filter(rng.standard_normal(m), 2200, 9000, 3)
    spray /= np.max(np.abs(spray)) + 1e-9
    spray *= np.minimum(t / 0.05, 1.0) * np.clip((1.1 - t) / 0.12, 0, 1) * (0.85 + 0.15 * np.sin(2 * np.pi * 13 * t))
    save("spray", spray, -7.0)
    # Kasse ("Ka-tsching")
    m = int(0.9 * SR)
    t = np.arange(m) / SR
    bell = np.zeros(m)
    for f, a in ((2093, 1.0), (2637, 0.7), (3136, 0.5), (4186, 0.3)):
        bell += a * np.sin(2 * np.pi * f * t) * np.exp(-t / 0.35)
    drawer = resonant_hit(int(0.15 * SR), rng, [180, 340, 900], 0.04, 0.8)
    save("cash", pad((0, drawer), (int(0.09 * SR), bell * np.minimum(t / 0.003, 1.0))), -5.0)
    # Werkstatt-Ambiente (Schleife): leises Brummen der Leuchtstoffröhren + Raumrauschen
    m = int(4.0 * SR)
    t = np.arange(m) / SR
    hum = np.sin(2 * np.pi * 100 * t) * 0.25 + np.sin(2 * np.pi * 200 * t) * 0.08
    room = fft_filter(rng.standard_normal(m), 60, 900, 2)
    room /= np.max(np.abs(room)) + 1e-9
    save("garage_ambience", hum + room * 0.35, -16.0)


if __name__ == "__main__":
    gen_tires()
    gen_turbo()
    gen_garage_sfx()
