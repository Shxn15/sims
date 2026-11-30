#!/usr/bin/env python3
"""Erzeugt alle Spielklänge prozedural (keine fremden Aufnahmen -> keine Lizenzfragen).

Aufruf:  python3 tools/gen_sounds.py [zielordner]   (Standard: assets/sounds)

Motor: Zündimpulse eines Vierzylinders (2 Zündungen pro Umdrehung) regen Resonanzen
("Formanten") an; dazu Verbrennungsrauschen und Kurbelwellen-Brummen. Für jede von drei
Drehzahlen gibt es eine Variante unter Last ("on", Gas gegeben) und ohne Last ("off").
Im Spiel werden die Schichten je nach Drehzahl/Gas überblendet und in der Tonhöhe angepasst.
Alle Schleifen sind nahtlos (kreisförmige Faltung/Filterung über FFT, ganzzahlige Perioden).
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
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("%-18s %5.2f s" % (name, len(y) / SR))


def fft_filter(x, lo=None, hi=None, slope=6.0):
    """Kreisförmiger Bandpass (weiche Flanken) – erhält Nahtlosigkeit von Schleifen."""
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


def damped(freqs, t, load):
    """Antwort eines Zündimpulses: gedämpfte Sinusschwingungen (Auspuff-/Ansaugresonanzen)."""
    out = np.zeros_like(t)
    for f, decay, amp, load_amp in freqs:
        out += np.exp(-t * decay) * np.sin(2 * np.pi * f * t) * (amp + load_amp * load)
    return out


ENGINE_FORMANTS = [
    # Frequenz, Abklingrate, Amplitude, Zusatz unter Last
    (75.0, 45.0, 1.0, 0.25),
    (160.0, 85.0, 0.65, 0.3),
    (330.0, 170.0, 0.28, 0.42),
    (720.0, 420.0, 0.08, 0.3),
    (1650.0, 1100.0, 0.02, 0.12),
]


def engine_loop(rpm, load, seed, seconds=1.2):
    rng = np.random.default_rng(seed)
    f0 = rpm / 60.0 * 2.0
    cycles = max(8, int(round(f0 * seconds / 8.0)) * 8)
    n = int(round(cycles / f0 * SR))
    # exakte Periode in Samples: Impulse mit linearer Interpolation setzen
    period = n / cycles
    pulses = np.zeros(n)
    pattern = [1.0, 0.8, 0.94, 0.76]
    for k in range(cycles):
        pos = k * period
        i = int(pos)
        frac = pos - i
        a = pattern[k % 4] * (1.0 + 0.06 * rng.standard_normal())
        if load < 0.5 and rng.random() < 0.05:
            a *= 0.45  # leichtes Stottern ohne Last
        pulses[i % n] += a * (1 - frac)
        pulses[(i + 1) % n] += a * frac
    t = np.arange(int(0.08 * SR)) / SR
    y = circ_conv(pulses, damped(ENGINE_FORMANTS, t, load))
    # Verbrennungsrauschen im Takt der Zündungen
    env = circ_conv(pulses, np.exp(-t * (140.0 + 60 * load)))
    noise = fft_filter(rng.standard_normal(n), 180, 2600 + 1800 * load, 4)
    noise /= np.max(np.abs(noise)) + 1e-9
    y = y / (np.max(np.abs(y)) + 1e-9)
    y += noise * env / (np.max(np.abs(env)) + 1e-9) * (0.12 + 0.3 * load)
    # Kurbelwelle (halbe Zündfrequenz) für Volumen
    tt = np.arange(n) / SR
    y += (0.22 + 0.1 * (1 - load)) * np.sin(2 * np.pi * (cycles / 2) / (n / SR) * tt)
    # Sättigung: unter Last "knurriger", aber nicht kratzig
    drive = 1.3 + 1.1 * load
    y = np.tanh(y * drive / (np.max(np.abs(y)) + 1e-9))
    y = fft_filter(y, 25, 1300 + 1500 * load, 2)
    return y - np.mean(y)


def gen_engine():
    for label, rpm in (("low", 1000), ("mid", 2600), ("high", 4600)):
        save("engine_%s_on" % label, engine_loop(rpm, 1.0, 11 + rpm), -2.0)
        save("engine_%s_off" % label, engine_loop(rpm, 0.0, 23 + rpm), -4.0)


def gen_screech():
    rng = np.random.default_rng(5)
    dur = 2.0
    n = int(dur * SR)
    t = np.arange(n) / SR
    band = fft_filter(rng.standard_normal(n), 900, 3400, 4)
    band /= np.max(np.abs(band))
    f = 1650 + 70 * np.sin(2 * np.pi * 5.5 * t) + 45 * np.sin(2 * np.pi * 1.5 * t + 1.0)
    phase = 2 * np.pi * np.cumsum(f) / SR
    squeal = np.sin(phase) + 0.35 * np.sin(2 * phase) + 0.12 * np.sin(3 * phase)
    am = 0.72 + 0.28 * np.sin(2 * np.pi * 3.0 * t)
    y = 0.5 * band + 0.55 * squeal * am
    save("tire_screech", fft_filter(y, 500, 6000, 2), -3.0)


def gen_wind():
    rng = np.random.default_rng(9)
    n = int(3.0 * SR)
    x = rng.standard_normal(n)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    X /= np.sqrt(np.maximum(f, 20.0))  # rosa Rauschen
    y = np.fft.irfft(X, n)
    y = fft_filter(y, 80, 1800, 2)
    t = np.arange(n) / SR
    y *= 0.8 + 0.2 * np.sin(2 * np.pi * (1.0 / 3.0) * t * 2)
    save("wind", y, -6.0)


def gen_horn():
    n = SR  # 1 s, ganzzahlige Perioden
    t = np.arange(n) / SR
    y = np.zeros(n)
    for f, amp in ((415.0, 1.0), (523.0, 0.85)):
        for h in range(1, 9):
            y += amp / h ** 1.1 * np.sin(2 * np.pi * f * h * t + h * 0.3)
    y = np.tanh(y * 0.9)
    save("horn", fft_filter(y, 200, 4500, 2), -3.0)


def env_ad(n, attack, decay):
    t = np.arange(n) / SR
    return np.minimum(t / max(attack, 1e-4), 1.0) * np.exp(-t / decay)


def click(n, rng, f_lo=2000, f_hi=7000, decay=0.006):
    x = fft_filter(rng.standard_normal(n), f_lo, f_hi, 4)
    return x / (np.max(np.abs(x)) + 1e-9) * env_ad(n, 0.0005, decay)


def thump(n, freq, decay, rng, noise_amt=0.4):
    t = np.arange(n) / SR
    body = np.sin(2 * np.pi * freq * t * (1 - 0.25 * t)) * np.exp(-t / decay)
    nz = fft_filter(rng.standard_normal(n), 60, 900, 3)
    nz = nz / (np.max(np.abs(nz)) + 1e-9) * np.exp(-t / (decay * 0.5))
    return body + noise_amt * nz


def pad(*parts):
    n = max(len(p[1]) + p[0] for p in parts)
    y = np.zeros(n)
    for off, sig in parts:
        y[off:off + len(sig)] += sig
    return y


def gen_doors():
    rng = np.random.default_rng(3)
    n = int(0.5 * SR)
    # Autotür auf: Riegel-Klick + leises Lösen
    save("car_door_open", pad((0, click(n, rng, 2500, 8000, 0.008)), (int(0.03 * SR), 0.45 * thump(n, 140, 0.03, rng, 0.3)),
                              (int(0.09 * SR), 0.35 * click(n, rng, 1500, 5000, 0.01))), -6.0)
    # Autotür zu: satter Schlag + Klick
    save("car_door_close", pad((0, thump(n, 68, 0.07, rng, 0.55)), (0, 0.5 * thump(n, 190, 0.03, rng, 0.2)),
                               (int(0.012 * SR), 0.55 * click(n, rng, 2000, 7000, 0.01))), -2.0)
    # Haustür: Klinke + Knarren
    m = int(0.9 * SR)
    t = np.arange(m) / SR
    f = 380 + 160 * t + 25 * np.sin(2 * np.pi * 7 * t)
    phase = 2 * np.pi * np.cumsum(f) / SR
    stick = (np.sin(2 * np.pi * 46 * t) > 0.2).astype(float)
    creak = (np.sign(np.sin(phase)) * 0.5 + np.sin(2 * phase) * 0.5) * stick
    creak = fft_filter(creak, 250, 2500, 2) * np.minimum(t / 0.08, 1.0) * np.exp(-t / 0.45)
    save("door_open", pad((0, click(m, rng, 1800, 6000, 0.012)), (int(0.05 * SR), 0.5 * creak)), -6.0)
    save("door_close", pad((0, 0.25 * creak[: int(0.25 * SR)]), (int(0.22 * SR), thump(n, 95, 0.05, rng, 0.5)),
                           (int(0.23 * SR), 0.6 * click(n, rng, 1800, 6000, 0.01))), -3.0)


def gen_engine_start():
    rng = np.random.default_rng(17)
    crank = int(0.75 * SR)
    t = np.arange(crank) / SR
    am = 0.55 + 0.45 * np.sin(2 * np.pi * 9.0 * t) ** 2
    starter = fft_filter(rng.standard_normal(crank), 150, 2500, 3) * am
    starter = starter / np.max(np.abs(starter))
    starter += 0.5 * np.sin(2 * np.pi * (210 + 20 * t) * t) * am
    starter *= np.minimum(t / 0.05, 1.0)
    # Motor springt an: Drehzahl 450 -> 1900 -> 950
    run = int(1.3 * SR)
    tr = np.arange(run) / SR
    rpm = 450 + 1450 * np.exp(-((tr - 0.25) / 0.17) ** 2) * (tr < 0.25) + \
        np.where(tr >= 0.25, 950 + 950 * np.exp(-(tr - 0.25) / 0.25), 0)
    rpm = np.where(tr < 0.25, 450 + 1450 * (tr / 0.25) ** 1.5, rpm)
    f0 = rpm / 60.0 * 2.0
    phase = np.cumsum(f0) / SR
    pulses = np.zeros(run)
    k_prev = 0
    for i in range(run):
        k = int(phase[i])
        if k != k_prev:
            pulses[i] += [1.0, 0.8, 0.94, 0.76][k % 4]
            k_prev = k
    th = np.arange(int(0.08 * SR)) / SR
    y = np.convolve(pulses, damped(ENGINE_FORMANTS, th, 0.8))[:run]
    y = np.tanh(y * 2.2 / (np.max(np.abs(y)) + 1e-9)) * np.minimum(tr / 0.03, 1.0)
    y *= np.where(tr > 1.0, np.clip(1.0 - (tr - 1.0) / 0.3, 0, 1), 1.0)
    save("engine_start", pad((0, 0.55 * starter), (int(0.7 * SR), y)), -2.5)


def gen_impact():
    rng = np.random.default_rng(29)
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    y = thump(n, 58, 0.09, rng, 0.9)
    crash = fft_filter(rng.standard_normal(n), 300, 5000, 2) * np.exp(-t / 0.11)
    y += 0.6 * crash / (np.max(np.abs(crash)) + 1e-9)
    for _ in range(6):
        f = rng.uniform(650, 3600)
        y += rng.uniform(0.08, 0.2) * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / rng.uniform(0.08, 0.3))
    save("impact", y, -1.5)


def gen_ui():
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    ping = (np.sin(2 * np.pi * 880 * t) + 0.6 * np.sin(2 * np.pi * 1320 * t) + 0.25 * np.sin(2 * np.pi * 1760 * t)) * np.exp(-t / 0.09)
    save("waypoint", ping * np.minimum(t / 0.004, 1), -6.0)
    rng = np.random.default_rng(31)
    m = int(0.32 * SR)
    tm = np.arange(m) / SR
    sweep = fft_filter(rng.standard_normal(m), 300, 3000, 2) * np.sin(np.pi * tm / (m / SR)) ** 2
    save("map_open", sweep, -12.0)
    blip = np.sin(2 * np.pi * 660 * t[: int(0.12 * SR)]) * np.exp(-t[: int(0.12 * SR)] / 0.03)
    save("goal_reached", pad((0, blip), (int(0.1 * SR), np.sin(2 * np.pi * 990 * t) * np.exp(-t / 0.12))), -6.0)


def gen_skid_thump():
    rng = np.random.default_rng(41)
    n = int(0.35 * SR)
    save("curb", thump(n, 85, 0.05, rng, 0.6), -4.0)


if __name__ == "__main__":
    gen_engine()
    gen_screech()
    gen_wind()
    gen_horn()
    gen_doors()
    gen_engine_start()
    gen_impact()
    gen_ui()
    gen_skid_thump()
