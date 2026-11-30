#!/usr/bin/env python3
"""Erzeugt die neuen Klänge für Version 0.3 (Strand, Boote, umgefahrene Laternen/Bäume) prozedural.

Aufruf:  python3 tools/gen_sounds_coast.py [zielordner]   (Standard: assets/sounds)

Schleifen (surf, jetski_engine, boat_engine, water_splash, ship_horn) sind nahtlos: Rauschen wird
kreisförmig gefiltert (FFT), periodische Hüllkurven passen ganzzahlig in die Schleifenlänge.
"""
import os
import sys
import wave

import numpy as np

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")
os.makedirs(OUT, exist_ok=True)
RNG = np.random.default_rng(20261130)


def save(name, y, gain_db=-1.5):
    y = np.asarray(y, dtype=np.float64)
    y = y - np.mean(y)
    peak = np.max(np.abs(y)) + 1e-12
    y = y / peak * (10 ** (gain_db / 20.0))
    data = (np.clip(y, -1, 1) * 32767).astype(np.int16)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("%-16s %5.2f s" % (name, len(y) / SR))


def fft_filter(x, lo=None, hi=None, slope=4.0):
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    g = np.ones_like(f)
    if lo:
        g *= 1.0 / (1.0 + (lo / np.maximum(f, 1e-3)) ** slope)
    if hi:
        g *= 1.0 / (1.0 + (f / hi) ** slope)
    return np.fft.irfft(X * g, n)


def circ_conv(x, h):
    n = len(x)
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(h, n), n)


def pulse_engine(f0, seconds, formants, noise_amt, seed, jitter=0.0):
    """Zündimpulse mit Grundfrequenz f0 regen gedämpfte Resonanzen an (nahtlos)."""
    rng = np.random.default_rng(seed)
    cycles = max(8, int(round(f0 * seconds)))
    n = int(round(cycles / f0 * SR))
    period = n / cycles
    imp = np.zeros(n)
    for c in range(cycles):
        pos = c * period + (rng.normal(0, jitter * period) if jitter else 0.0)
        i = int(pos) % n
        frac = pos - int(pos)
        amp = 1.0 + rng.normal(0, 0.12)
        imp[i] += amp * (1 - frac)
        imp[(i + 1) % n] += amp * frac
    t = np.arange(int(SR * 0.08)) / SR
    h = np.zeros_like(t)
    for f, decay, a in formants:
        h += np.exp(-t * decay) * np.sin(2 * np.pi * f * t) * a
    y = circ_conv(imp, h)
    noise = fft_filter(rng.normal(0, 1, n), 300, 5000)
    env = circ_conv(np.abs(imp), np.exp(-np.arange(int(SR * 0.01)) / (SR * 0.002)))
    y += noise * env * noise_amt
    return y


def gen_surf():
    """Brandung: rauschende Wellen, die alle paar Sekunden anrollen und auslaufen."""
    seconds = 12.0
    n = int(SR * seconds)
    t = np.arange(n) / SR
    noise = RNG.normal(0, 1, n)
    body = fft_filter(noise, 120, 1800, 3.0)
    fizz = fft_filter(RNG.normal(0, 1, n), 2500, 9000, 3.0)
    # drei Wellen pro Schleife, jeweils Anrollen (Swell) und Auslaufen (Zischen)
    waves = 3
    ph = (t / seconds * waves) % 1.0
    swell = np.sin(np.pi * np.clip(ph / 0.55, 0, 1)) ** 2
    hiss = np.clip((ph - 0.35) / 0.15, 0, 1) * np.exp(-np.clip(ph - 0.5, 0, None) * 6.0)
    slow = 0.75 + 0.25 * np.sin(2 * np.pi * t / seconds)
    y = body * (0.25 + 0.75 * swell) * slow + fizz * hiss * 0.55
    save("surf", y, -3.0)


def gen_jetski():
    f0 = 110.0
    y = pulse_engine(f0, 1.0, [(420, 260, 1.0), (980, 520, 0.6), (2200, 1300, 0.25), (3600, 2400, 0.12)], 0.9, 5, jitter=0.03)
    save("jetski_engine", y, -2.0)


def gen_boat_engine():
    f0 = 34.0
    y = pulse_engine(f0, 1.5, [(70, 60, 1.0), (145, 110, 0.7), (320, 260, 0.35), (700, 600, 0.1)], 0.4, 6, jitter=0.01)
    y = fft_filter(y, 30, 2500)
    save("boat_engine", y, -2.0)


def gen_spray():
    seconds = 3.0
    n = int(SR * seconds)
    t = np.arange(n) / SR
    y = fft_filter(RNG.normal(0, 1, n), 900, 7000, 3.0)
    mod = 0.7 + 0.3 * np.sin(2 * np.pi * t * 3 / seconds) * np.sin(2 * np.pi * t * 7 / seconds)
    save("water_splash", y * mod, -4.0)


def gen_splash():
    n = int(SR * 1.1)
    t = np.arange(n) / SR
    burst = fft_filter(RNG.normal(0, 1, n), 300, 8000, 2.0) * np.exp(-t * 6.0) * np.clip(t / 0.01, 0, 1)
    bubbles = np.zeros(n)
    for k in range(14):
        st = RNG.uniform(0.05, 0.7)
        f = RNG.uniform(500, 1400)
        tt = np.clip(t - st, 0, None)
        bubbles += np.sin(2 * np.pi * f * (1 + 2.0 * tt) * tt) * np.exp(-tt * 35) * (t > st) * 0.25
    thump = np.sin(2 * np.pi * 70 * t) * np.exp(-t * 18) * 0.7
    save("splash", burst + bubbles + thump, -2.0)


def gen_boat_start():
    n = int(SR * 1.3)
    t = np.arange(n) / SR
    starter = np.sin(2 * np.pi * (180 + 40 * np.sin(2 * np.pi * 9 * t)) * t) * (t < 0.55) * 0.35
    eng = pulse_engine(40.0, 1.3, [(80, 60, 1.0), (160, 120, 0.6), (350, 300, 0.3)], 0.4, 9)[:n]
    ramp = np.clip((t - 0.45) / 0.25, 0, 1)
    save("boat_start", starter + eng * ramp * np.exp(-np.clip(t - 1.0, 0, None) * 4.0), -3.0)


def gen_ship_horn():
    seconds = 1.5
    n = int(SR * seconds)
    t = np.arange(n) / SR
    f = 110.0 * round(seconds * 110.0) / (seconds * 110.0)
    y = np.zeros(n)
    for k in range(1, 12):
        y += np.sin(2 * np.pi * f * k * t) / k ** 1.1
    y += 0.5 * np.sin(2 * np.pi * f * 1.5 * t)
    y = fft_filter(y, 60, 1500)
    save("ship_horn", y, -3.0)


def gen_lamp_hit():
    n = int(SR * 1.6)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for f, d, a in [(380, 3.5, 1.0), (1012, 5.0, 0.7), (1890, 7.0, 0.5), (2730, 9.0, 0.3), (4120, 14.0, 0.2)]:
        y += np.sin(2 * np.pi * f * t) * np.exp(-t * d) * a
    hit = fft_filter(RNG.normal(0, 1, n), 1500, 9000) * np.exp(-t * 60) * 1.2
    save("lamp_hit", y + hit, -2.0)


def gen_tree_crack():
    n = int(SR * 1.4)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for k in range(22):
        st = 0.02 + RNG.uniform(0, 0.35) * (k / 22.0) ** 0.5
        tt = np.clip(t - st, 0, None)
        y += fft_filter(RNG.normal(0, 1, n), 800, 6000) * np.exp(-tt * 140) * (t > st) * RNG.uniform(0.3, 1.0)
    thud = np.sin(2 * np.pi * 55 * t) * np.exp(-np.clip(t - 0.75, 0, None) * 10) * (t > 0.75) * 1.2
    rustle = fft_filter(RNG.normal(0, 1, n), 2000, 8000) * np.exp(-np.abs(t - 0.8) * 6) * 0.25
    save("tree_crack", y + thud + rustle, -2.0)


def gen_phone_ping():
    n = int(SR * 0.45)
    t = np.arange(n) / SR
    y = np.sin(2 * np.pi * 1320 * t) * np.exp(-t * 14) * (t < 0.2)
    t2 = np.clip(t - 0.12, 0, None)
    y += np.sin(2 * np.pi * 1760 * t2) * np.exp(-t2 * 10) * (t > 0.12)
    save("phone_ping", y, -6.0)


if __name__ == "__main__":
    gen_surf()
    gen_jetski()
    gen_boat_engine()
    gen_spray()
    gen_splash()
    gen_boat_start()
    gen_ship_horn()
    gen_lamp_hit()
    gen_tree_crack()
    gen_phone_ping()
