"""Builds the world-sound assets for Nen World: synthesised foley, ambience
beds, UI clicks, and processed CC0 recordings (Kenney packs, Wikimedia
Commons, OpenGameArt).

Usage: python -I gen.py <download dir> <project dir>
"""
import io
import json
import os
import subprocess
import sys

import numpy as np
import soundfile as sf
from scipy import signal

SR = 44100
DL = sys.argv[1]
PROJECT = sys.argv[2]
OUT = os.path.join(PROJECT, "assets", "audio")
KENNEY_IMPACT = os.path.join(DL, "impact", "Boyquotes-kenney-impact-sounds-for-godot-999dd16", "addons", "kenney impact sounds")
KENNEY_RPG = os.path.join(DL, "rpg50", "OGG")
RPG_PACK = os.path.join(DL, "rpg", "RPG Sound Pack")
AMB = os.path.join(DL, "amb")

REPORT = []


# --- IO -----------------------------------------------------------------------

def load(path, mono=True):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ar", str(SR), "-f", "wav", "-acodec", "pcm_f32le", "-"],
                         capture_output=True, check=True).stdout
    x, _ = sf.read(io.BytesIO(raw), always_2d=True)
    if mono:
        return x.mean(axis=1)
    return x


def write(rel, x, loop=False):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.asarray(x, dtype=np.float64)
    if path.endswith(".ogg"):
        tmp = path + ".tmp.wav"
        sf.write(tmp, x, SR, subtype="FLOAT")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", path], check=True)
        os.remove(tmp)
    else:
        sf.write(path, x, SR, subtype="PCM_16")
    REPORT.append((rel, len(x) / SR, peak_db(x), kloud(x)))


# --- DSP helpers --------------------------------------------------------------

rng = np.random.default_rng(20261203)


def sos(kind, f, order=2):
    return signal.butter(order, f, btype=kind, fs=SR, output="sos")


def filt(x, kind, f, order=2):
    return signal.sosfilt(sos(kind, f, order), x, axis=0)


def bp(x, lo, hi, order=2):
    return filt(x, "bandpass", [lo, hi], order)


def lp(x, f, order=2):
    return filt(x, "lowpass", f, order)


def hp(x, f, order=2):
    return filt(x, "highpass", f, order)


def noise(n):
    return rng.standard_normal(n)


def pink(n):
    # Voss-ish: filter white noise with -3 dB/oct approximation.
    b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
    a = [1, -2.494956002, 2.017265875, -0.522189400]
    return signal.lfilter(b, a, noise(n)) * 6.0


def brown(n):
    y = np.cumsum(noise(n))
    y = hp(y, 15, 1)
    return y / (np.std(y) + 1e-9)


def t_axis(n):
    return np.arange(n) / SR


def env_ad(n, attack, decay, curve=1.0):
    """Attack (s) then exponential decay with time-constant `decay` (s)."""
    t = t_axis(n)
    a = np.clip(t / max(attack, 1e-4), 0, 1) ** curve
    d = np.exp(-np.maximum(t - attack, 0) / max(decay, 1e-4))
    return a * d


def secs(s):
    return int(round(s * SR))


def place(buf, x, at):
    i = secs(at)
    if i >= len(buf):
        return buf
    m = min(len(x), len(buf) - i)
    buf[i:i + m] += x[:m]
    return buf


def resample(x, factor):
    """Pitch by `factor` (2 = an octave up, shorter)."""
    n = max(8, int(len(x) / factor))
    return signal.resample(x, n)


def modal(n, freqs, decays, amps, jitter=0.0):
    t = t_axis(n)
    y = np.zeros(n)
    for f, d, a in zip(freqs, decays, amps):
        f = f * (1 + rng.uniform(-jitter, jitter))
        y += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / d)
    return y


def grains(n, count, span, lo, hi, amp, dur=(0.0008, 0.004), start=0.0, shape=1.5):
    """Small resonant clicks scattered over `span` seconds (bias toward the start)."""
    y = np.zeros(n)
    for _ in range(int(count)):
        at = start + span * rng.random() ** shape
        d = rng.uniform(*dur)
        m = secs(d * 6)
        f = rng.uniform(lo, hi)
        tt = t_axis(m)
        g = np.sin(2 * np.pi * f * tt + rng.uniform(0, 6.28)) * np.exp(-tt / d)
        g += 0.6 * noise(m) * np.exp(-tt / (d * 0.5))
        place(y, g * amp * rng.uniform(0.2, 1.0), at)
    return y


def fade(x, fin=0.002, fout=0.01):
    x = x.copy()
    a = secs(fin)
    b = secs(fout)
    if a > 0:
        x[:a] *= np.linspace(0, 1, a)
    if b > 0:
        x[-b:] *= np.linspace(1, 0, b) ** 2
    return x


def trim(x, floor_db=-60):
    """Cut trailing silence below floor relative to the peak."""
    p = np.max(np.abs(x)) + 1e-12
    idx = np.where(np.abs(x) > p * 10 ** (floor_db / 20))[0]
    if len(idx) == 0:
        return x
    return x[: min(len(x), idx[-1] + secs(0.01))]


def peak_db(x):
    return 20 * np.log10(np.max(np.abs(x)) + 1e-12)


_K1 = None


def kweight(x):
    # Approximate ITU-R BS.1770 K-weighting: high shelf (+4 dB above ~1.6 kHz) and a 38 Hz high-pass.
    global _K1
    if _K1 is None:
        f0, gain, q = 1681.97, 3.99984, 0.7071752
        k = np.tan(np.pi * f0 / SR)
        vh = 10 ** (gain / 20)
        vb = vh ** 0.4996667741545416
        a0 = 1 + k / q + k * k
        b = [(vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0]
        a = [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]
        _K1 = (b, a, sos("highpass", 38, 2))
    b, a, h = _K1
    y = signal.lfilter(b, a, x, axis=0)
    return signal.sosfilt(h, y, axis=0)


def kloud(x):
    """Loudness of the active part: K-weighted RMS over 50 ms blocks within 20 dB of the loudest block."""
    y = kweight(x)
    if y.ndim > 1:
        y = y.mean(axis=1)
    blk = secs(0.05)
    nb = max(1, len(y) // blk)
    e = np.array([np.mean(y[i * blk:(i + 1) * blk] ** 2) for i in range(nb)]) + 1e-20
    top = e.max()
    act = e[e > top * 0.01]
    return 10 * np.log10(np.mean(act))


def normalize(x, target_db, ceiling_db=-1.0):
    g = 10 ** ((target_db - kloud(x)) / 20)
    y = x * g
    p = np.max(np.abs(y))
    ceil = 10 ** (ceiling_db / 20)
    if p > ceil * 1.6:
        y = y * (ceil * 1.6) / p  # Far over: pull down first, so the knee only shapes the tips.
    if np.max(np.abs(y)) > ceil:
        knee = 0.7 * ceil
        a = np.abs(y)
        over = a > knee
        a[over] = knee + (ceil - knee) * np.tanh((a[over] - knee) / (ceil - knee))
        y = np.sign(y) * a
    return y


def seamless(x, overlap):
    """Turns len(x) - overlap samples into a loop that wraps without a seam.
    The first half second is dropped (filter start-up)."""
    x = x[secs(0.5):]
    n = len(x) - overlap
    out = x[:n].copy()
    w = np.linspace(0, np.pi / 2, overlap)
    fi = np.sin(w)
    fo = np.cos(w)
    if x.ndim > 1:
        fi = fi[:, None]
        fo = fo[:, None]
    out[:overlap] = x[:overlap] * fi + x[n:n + overlap] * fo
    return out


def smooth_random(n, rate_hz, seed_scale=1.0):
    """Smooth random curve 0..1 changing on the order of 1/rate_hz seconds."""
    k = max(4, int(n / SR * rate_hz) + 4)
    pts = rng.random(k)
    xs = np.linspace(0, n, k)
    y = np.interp(np.arange(n), xs, pts)
    y = lp(y, max(rate_hz, 0.05), 2)
    y = (y - y.min()) / (y.max() - y.min() + 1e-9)
    return y


def gate(x, ratio=3.0, floor=0.06, smooth_hz=25):
    e = lp(np.abs(x), smooth_hz, 2)
    e = np.maximum(e, 0)
    thr = np.percentile(e, 40) * ratio
    g = np.clip((e - thr) / (thr + 1e-12), 0, 1)
    g = lp(g, 40, 1)
    g = np.clip(g, 0, 1)
    return x * (floor + (1 - floor) * g)


def phrases(x, min_len=0.5, max_len=4.0, gap=0.35, pad=0.15, ratio=2.5):
    e = lp(np.abs(x), 12, 2)
    thr = np.percentile(e, 50) * ratio
    on = e > thr
    regions = []
    i = 0
    n = len(x)
    while i < n:
        if on[i]:
            j = i
            while j < n and (on[j] or (np.any(on[j:j + secs(gap)]))):
                j += secs(0.02)
            regions.append((i, min(j, n)))
            i = j
        else:
            i += secs(0.01)
    out = []
    for a, b in regions:
        d = (b - a) / SR
        if min_len <= d <= max_len:
            a = max(0, a - secs(pad))
            b = min(n, b + secs(pad))
            out.append(x[a:b])
    return out


# --- Footsteps ----------------------------------------------------------------

SURFACES = ["grass", "earth", "gravel", "stone", "rock", "wood", "tatami", "plaster"]
_samples = {}


def sample(path):
    if path not in _samples:
        _samples[path] = trim(load(path))
    return _samples[path]


def kenney_step(name):
    return sample(os.path.join(KENNEY_IMPACT, "footstep_%s_%03d.ogg" % (name, rng.integers(0, 5))))


def rpg_step():
    x = sample(os.path.join(KENNEY_RPG, "footstep%02d.ogg" % rng.integers(0, 10)))
    # Keep the first strike only (the files hold heel and toe).
    i0 = np.argmax(np.abs(x) > np.max(np.abs(x)) * 0.2)
    return fade(x[max(0, i0 - 40): i0 + secs(0.07)], 0.001, 0.03)


def thud(n, cutoff, decay, amp):
    return lp(noise(n), cutoff, 2) * env_ad(n, 0.003, decay) * amp * 3.0


def strike(surface, strength, run):
    """One foot contact (heel or toe) on a surface. `strength` 0..1.5."""
    n = secs(0.45)
    y = np.zeros(n)
    s = strength
    bright = 1.0 if run else 0.7
    if surface == "grass":
        y += thud(n, 170, 0.035, 0.5 * s)
        y += bp(noise(n), 1200, 6000) * env_ad(n, 0.008, 0.045 if not run else 0.06) * 0.3 * s * bright
        y += grains(n, 22 * s, 0.11, 2000, 7000, 0.16 * bright, dur=(0.0005, 0.0018))
        k = resample(kenney_step("grass"), rng.uniform(0.85, 1.1))
        k = k * env_ad(len(k), 0.001, 0.05)
        y += place(np.zeros(n), k * 0.25 * s, 0.0)
        y = lp(y, 9000)
    elif surface == "earth":
        y += thud(n, 240, 0.04, 0.75 * s)
        crunch = bp(noise(n), 500, 3800) * env_ad(n, 0.004, 0.05) * 0.25 * s
        crunch *= 0.4 + 0.6 * (lp(np.abs(noise(n)), 300, 1) > 0.6)
        y += crunch * bright
        y += grains(n, 16 * s, 0.07, 900, 5000, 0.12 * bright)
        y += place(np.zeros(n), resample(rpg_step(), rng.uniform(0.9, 1.05)) * 0.45 * s, 0.0)
    elif surface == "gravel":
        y += thud(n, 200, 0.03, 0.45 * s)
        y += grains(n, 70 * s, 0.15 if run else 0.18, 1200, 6500, 0.3 * bright, dur=(0.0012, 0.005), shape=2.0)
        y += bp(noise(n), 1500, 7000) * env_ad(n, 0.004, 0.035) * 0.08 * s
        snow = hp(resample(kenney_step("snow"), rng.uniform(1.15, 1.3)), 600)
        y += place(np.zeros(n), snow * 0.25 * s, 0.0)
        y = lp(y, 10000)
    elif surface in ("stone", "plaster"):
        y += thud(n, 300, 0.022, 0.6 * s)
        click = bp(noise(n), 1200, 6500) * env_ad(n, 0.0005, 0.006) * 0.55 * s * bright
        y += click
        y += modal(n, [2100, 3700], [0.012, 0.008], [0.05 * s, 0.03 * s], 0.15)
        y += grains(n, 7 * s, 0.05, 3000, 9000, 0.07 * bright)
        y += place(np.zeros(n), resample(kenney_step("concrete"), rng.uniform(0.9, 1.1)) * 0.35 * s, 0.0)
        if surface == "plaster":
            y = lp(y, 3500)
    elif surface == "rock":
        y += thud(n, 260, 0.028, 0.6 * s)
        y += bp(noise(n), 800, 4500) * env_ad(n, 0.0006, 0.008) * 0.45 * s * bright
        y += grains(n, 26 * s, 0.09, 1500, 7000, 0.12 * bright, dur=(0.0006, 0.003))
        y += place(np.zeros(n), resample(kenney_step("concrete"), rng.uniform(0.75, 0.9)) * 0.3 * s, 0.0)
    elif surface == "wood":
        base = rng.uniform(0.9, 1.15)
        y += modal(n, [105 * base, 230 * base, 510 * base, 1080 * base], [0.07, 0.05, 0.035, 0.02],
                   [0.55 * s, 0.35 * s, 0.18 * s, 0.08 * s], 0.08)
        y += bp(noise(n), 1800, 7000) * env_ad(n, 0.0005, 0.005) * 0.22 * s * bright
        y += place(np.zeros(n), resample(kenney_step("wood"), rng.uniform(0.9, 1.1)) * 0.5 * s, 0.0)
    elif surface == "tatami":
        y += thud(n, 200, 0.045, 0.55 * s)
        y += bp(noise(n), 1500, 5000) * env_ad(n, 0.008, 0.06) * 0.1 * s * bright
        y += grains(n, 30 * s, 0.08, 1800, 6000, 0.05 * bright, dur=(0.0005, 0.002))
        y += place(np.zeros(n), lp(resample(kenney_step("carpet"), rng.uniform(0.85, 1.0)), 3500) * 0.35 * s, 0.0)
    return y


def footstep(surface, run):
    n = secs(0.5)
    y = np.zeros(n)
    heel = strike(surface, rng.uniform(0.9, 1.1), run)
    gap = rng.uniform(0.022, 0.04) if run else rng.uniform(0.075, 0.11)
    toe = strike(surface, rng.uniform(0.4, 0.55) if not run else rng.uniform(0.55, 0.75), run)
    place(y, heel, 0.0)
    place(y, toe, gap)
    if not run:
        y = lp(y, 6500)
    return fade(trim(y, -50), 0.0005, 0.03)


def scuff(surface):
    d = rng.uniform(0.18, 0.32)
    n = secs(d + 0.08)
    e = np.clip(t_axis(n) / 0.03, 0, 1) * np.clip((d - t_axis(n)) / 0.09, 0, 1) ** 1.5
    e = np.maximum(e, 0)
    rough = 0.5 + 0.5 * lp(noise(n), 60, 1) / 0.25
    rough = np.clip(rough, 0.1, 2)
    if surface == "grass":
        y = lp(bp(noise(n), 1000, 5500) * e * 0.4 + grains(n, 40, d, 2000, 7000, 0.12, dur=(0.0005, 0.0015), shape=1.0) * e, 8000)
    elif surface == "earth":
        y = bp(noise(n), 350, 3000) * e * rough * 0.4 + grains(n, 50, d, 800, 4500, 0.1, shape=1.0) * e
    elif surface == "gravel":
        y = grains(n, 200, d, 1200, 6500, 0.25, dur=(0.0012, 0.005), shape=1.0) * e + bp(noise(n), 1500, 6000) * e * 0.04
        y = lp(y, 9000)
    elif surface in ("stone", "plaster"):
        y = bp(noise(n), 1500, 6000) * e * rough * 0.22 + grains(n, 70, d, 3000, 9000, 0.08, shape=1.0) * e
        if surface == "plaster":
            y = lp(y, 3000)
    elif surface == "rock":
        y = bp(noise(n), 900, 5000) * e * rough * 0.28 + grains(n, 120, d, 1500, 7000, 0.1, shape=1.0) * e
    elif surface == "wood":
        y = bp(noise(n), 400, 3500) * e * rough * 0.3 + modal(n, [190, 420], [0.06, 0.04], [0.08, 0.05]) * e
    else:  # tatami
        y = bp(noise(n), 1800, 6000) * e * 0.18 + grains(n, 90, d, 2000, 7000, 0.04, dur=(0.0004, 0.0015), shape=1.0) * e
    # The foot's weight at the start of the slide.
    y += strike(surface, 0.45, True)[:n] * 0.6
    return fade(y, 0.002, 0.04)


def body_thump(n, amp=1.0):
    t = t_axis(n)
    f = 68 * (1 + 0.6 * np.exp(-t / 0.02))
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.11)
    return (s * 0.8 + lp(noise(n), 140, 2) * env_ad(n, 0.004, 0.07) * 1.6) * amp


def landing(surface):
    n = secs(0.6)
    y = body_thump(n, 0.75)
    place(y, strike(surface, rng.uniform(1.2, 1.4), True), 0.0)
    place(y, strike(surface, rng.uniform(1.0, 1.3), True), rng.uniform(0.012, 0.03))
    return fade(trim(y, -50), 0.0005, 0.05)


def hands(surface):
    n = secs(0.35)
    y = np.zeros(n)
    for i, at in enumerate([0.0, rng.uniform(0.02, 0.045)]):
        m = secs(0.25)
        slap = bp(noise(m), 700, 5000) * env_ad(m, 0.0008, 0.012) * 0.7
        slap += lp(noise(m), 220, 2) * env_ad(m, 0.002, 0.03) * 1.2
        if surface in ("stone", "rock"):
            slap += grains(m, 25, 0.06, 2500, 9000, 0.12)
            slap += bp(noise(m), 1500, 6000) * env_ad(m, 0.0005, 0.004) * 0.3
        elif surface == "wood":
            b = rng.uniform(0.9, 1.1)
            slap += modal(m, [310 * b, 720 * b, 1500 * b], [0.04, 0.025, 0.012], [0.35, 0.2, 0.08])
        elif surface == "plaster":
            slap = lp(slap, 2800) + bp(noise(m), 2000, 6000) * env_ad(m, 0.005, 0.05) * 0.06
        place(y, slap * (1.0 if i == 0 else rng.uniform(0.7, 0.9)), at)
    return fade(trim(y, -50), 0.0005, 0.03)


def cloth_swish():
    d = rng.uniform(0.12, 0.25)
    n = secs(d + 0.05)
    t = t_axis(n)
    e = np.sin(np.pi * np.clip(t / d, 0, 1)) ** 1.5
    flutter = 0.6 + 0.4 * np.sin(2 * np.pi * rng.uniform(25, 45) * t + rng.uniform(0, 6))
    y = bp(noise(n), rng.uniform(500, 800), rng.uniform(3000, 4500)) * e * flutter
    y += grains(n, 12, d, 2000, 7000, 0.05, shape=1.0)
    return fade(y, 0.003, 0.03)


def build_foley():
    for surface in SURFACES:
        if surface == "plaster":
            continue  # Feet on plaster use the stone set (wall tops are tiled).
        for i in range(10):
            write("foley/steps/%s_walk/%02d.wav" % (surface, i), normalize(footstep(surface, False), -20))
            write("foley/steps/%s_run/%02d.wav" % (surface, i), normalize(footstep(surface, True), -20))
        for i in range(5):
            write("foley/scuff/%s/%02d.wav" % (surface, i), normalize(scuff(surface), -22))
            write("foley/land/%s/%02d.wav" % (surface, i), normalize(landing(surface), -17))
    for surface in ["stone", "rock", "wood", "plaster"]:
        for i in range(4):
            write("foley/hands/%s/%02d.wav" % (surface, i), normalize(hands(surface), -20))
    # Heavy body weight, for hard landings (Kenney impact_soft_heavy under a synthetic sub).
    for i in range(5):
        n = secs(0.6)
        y = body_thump(n, 1.0)
        k = sample(os.path.join(KENNEY_IMPACT, "impact_soft_heavy_%03d.ogg" % i))
        place(y, lp(k, 900) * 0.6, 0.0)
        write("foley/body/thump/%02d.wav" % i, normalize(fade(trim(y, -50)), -17))
    # Cloth: Kenney RPG cloth (light), the RPG Sound Pack's cloth (heavy), synthetic swishes.
    for i, f in enumerate(["cloth1.ogg", "cloth2.ogg", "cloth3.ogg", "cloth4.ogg"]):
        x = sample(os.path.join(KENNEY_RPG, f))
        write("foley/cloth/light/%02d.wav" % i, normalize(fade(hp(x, 150)), -24))
    for i, f in enumerate(["cloth-heavy.wav", "cloth.wav"]):
        x = sample(os.path.join(RPG_PACK, "inventory", f))
        write("foley/cloth/heavy/%02d.wav" % i, normalize(fade(hp(x, 120)), -22))
        write("foley/cloth/heavy/%02d.wav" % (i + 2), normalize(fade(hp(resample(x, 0.85), 120)), -22))
    for i in range(6):
        write("foley/cloth/swish/%02d.wav" % i, normalize(cloth_swish(), -26))


# --- Props --------------------------------------------------------------------

def prop_hit(kind):
    n = secs(0.7)
    y = np.zeros(n)
    if kind == "wood_light":
        k = sample(os.path.join(KENNEY_IMPACT, "impact_wood_light_%03d.ogg" % rng.integers(0, 5)))
        place(y, k * 0.6, 0)
        b = rng.uniform(0.85, 1.2)
        y += modal(n, [320 * b, 610 * b, 980 * b, 1650 * b], [0.05, 0.035, 0.02, 0.012], [0.4, 0.3, 0.15, 0.08], 0.05)
        y += bp(noise(n), 1500, 7000) * env_ad(n, 0.0005, 0.005) * 0.3
        y += grains(n, 6, 0.04, 1500, 5000, 0.08)  # loose battens
    elif kind == "wood_heavy":
        k = sample(os.path.join(KENNEY_IMPACT, "impact_wood_heavy_%03d.ogg" % rng.integers(0, 5)))
        place(y, k * 0.7, 0)
        b = rng.uniform(0.85, 1.15)
        y += modal(n, [120 * b, 260 * b, 470 * b, 820 * b], [0.09, 0.06, 0.04, 0.025], [0.6, 0.4, 0.2, 0.1], 0.05)
        y += bp(noise(n), 1200, 5000) * env_ad(n, 0.0008, 0.008) * 0.25
        y += grains(n, 10, 0.06, 1000, 4000, 0.1)
    elif kind == "rattan":
        b = rng.uniform(0.9, 1.15)
        y += modal(n, [420 * b, 900 * b], [0.025, 0.015], [0.25, 0.12])
        y += bp(noise(n), 1500, 7000) * env_ad(n, 0.0005, 0.01) * 0.4
        y += grains(n, 40, 0.06, 1800, 7000, 0.15, dur=(0.0005, 0.002))  # woven strips rattling
    elif kind == "leather":
        y += lp(noise(n), 260, 2) * env_ad(n, 0.002, 0.04) * 1.6
        y += bp(noise(n), 500, 3000) * env_ad(n, 0.001, 0.014) * 0.5
        t = t_axis(n)
        y += np.sin(2 * np.pi * rng.uniform(140, 180) * t) * np.exp(-t / 0.035) * 0.4
    elif kind == "stone_light":
        t = t_axis(n)
        y += np.sin(2 * np.pi * rng.uniform(110, 150) * t) * np.exp(-t / 0.05) * 0.6
        y += lp(noise(n), 300, 2) * env_ad(n, 0.002, 0.05) * 1.4
        y += bp(noise(n), 1000, 5000) * env_ad(n, 0.0005, 0.007) * 0.45
        y += grains(n, 30, 0.08, 1500, 7000, 0.12)
    elif kind == "stone_heavy":
        t = t_axis(n)
        f = 55 * (1 + 0.5 * np.exp(-t / 0.03))
        y += np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.16) * 0.8
        y += lp(noise(n), 180, 2) * env_ad(n, 0.003, 0.12) * 1.8
        y += bp(noise(n), 700, 4000) * env_ad(n, 0.001, 0.012) * 0.4
        y += grains(n, 70, 0.18, 1000, 6000, 0.15, dur=(0.0008, 0.004))
    return fade(trim(y, -50), 0.0005, 0.05)


def slide_loop(kind, seconds):
    n = secs(seconds + 1.0)
    stick = lp(noise(n), rng.uniform(18, 30), 2)
    stick = np.clip(stick / (np.std(stick) + 1e-9) * 0.5 + 0.7, 0.05, 1.6)
    if kind == "wood":
        y = bp(noise(n), 250, 2400) * stick * 0.5 + grains(n, 220 * seconds, seconds + 1, 800, 4000, 0.05, shape=1.0)
    elif kind == "stone":
        y = bp(noise(n), 120, 1500) * stick * 0.6 + grains(n, 600 * seconds, seconds + 1, 1000, 6000, 0.06, shape=1.0)
    else:  # roll
        t = t_axis(n)
        y = bp(noise(n), 60, 420) * (0.75 + 0.25 * np.sin(2 * np.pi * 3.2 * t)) + grains(n, 50 * seconds, seconds + 1, 600, 3000, 0.04, shape=1.0)
    return seamless(lp(y, 6000), secs(1.0))


def build_props():
    for kind, count in [("wood_light", 8), ("wood_heavy", 6), ("rattan", 5), ("leather", 5), ("stone_light", 5), ("stone_heavy", 5)]:
        for i in range(count):
            write("foley/props/%s/%02d.wav" % (kind, i), normalize(prop_hit(kind), -18))
    write("foley/props/loops/slide_wood.ogg", normalize(slide_loop("wood", 4.0), -24))
    write("foley/props/loops/slide_stone.ogg", normalize(slide_loop("stone", 4.0), -24))
    write("foley/props/loops/roll.ogg", normalize(slide_loop("roll", 3.0), -24))


# --- Ambience -----------------------------------------------------------------

def stereo(fn, n):
    return np.stack([fn(n), fn(n)], axis=1)


def wind_low(seconds):
    n = secs(seconds + 4)
    out = np.zeros((n, 2))
    gust = 0.35 + 0.65 * smooth_random(n, 0.12) ** 1.3
    gust2 = smooth_random(n, 0.5)
    for c in range(2):
        b = brown(n) * 0.6 + pink(n) * 0.4
        dark = lp(b, 260, 2)
        bright = bp(b, 200, 900, 1)
        mix = gust * 0.8 + 0.2 * gust2
        out[:, c] = (dark * (0.7 + 0.3 * mix) + bright * mix ** 1.6 * 0.7) * (0.35 + 0.65 * mix)
    return seamless(out, secs(4))


def wind_high(seconds):
    n = secs(seconds + 4)
    out = np.zeros((n, 2))
    gust = smooth_random(n, 0.18) ** 1.6
    t = t_axis(n)
    for c in range(2):
        y = lp(bp(pink(n), 900, 4500, 1), 7000, 2) * (0.15 + 0.85 * gust)
        # A faint whistle that glides with the gusts (wind over edges and stalks).
        f = 650 + 500 * smooth_random(n, 0.08) + 250 * gust
        ph = 2 * np.pi * np.cumsum(f) / SR
        # A narrow band around f: a sine ring-modulated by slow noise.
        nb = lp(noise(n), 40, 2)
        tone = np.sin(ph) * nb * 0.12 * gust ** 2
        out[:, c] = y + tone
    return seamless(out, secs(4))


def forest_wind(seconds):
    n = secs(seconds + 5)
    out = np.zeros((n, 2))
    swell = 0.3 + 0.7 * smooth_random(n, 0.09) ** 1.2
    for c in range(2):
        s2 = 0.6 + 0.4 * smooth_random(n, 0.35)
        roar = bp(pink(n), 280, 2400, 2) * swell * s2
        needles = bp(pink(n), 2500, 7000, 2) * swell ** 2 * 0.3
        out[:, c] = roar + needles
    return seamless(out, secs(5))


def insects(seconds):
    n = secs(seconds + 4)
    out = np.zeros((n, 2))
    t = t_axis(n)
    # Crickets: carrier ~4-5 kHz, 3-4 pulses per chirp, chirps every half second or so.
    for v in range(7):
        f = rng.uniform(4100, 5200)
        dist = rng.uniform(0.15, 1.0)
        pan = rng.uniform(0.15, 0.85)
        pulses = int(rng.integers(3, 5))
        pr = rng.uniform(26, 34)
        period = rng.uniform(0.38, 0.85)
        y = np.zeros(n)
        at = rng.uniform(0, period)
        pause_until = 0.0
        while at < seconds + 4 - 0.3:
            if at > pause_until and rng.random() < 0.02:
                pause_until = at + rng.uniform(2, 7)  # Falls silent for a while.
            if at > pause_until:
                for p in range(pulses):
                    m = secs(0.022)
                    tt = t_axis(m)
                    g = np.sin(2 * np.pi * f * tt) * np.sin(np.pi * tt / 0.022) ** 2
                    g += 0.25 * np.sin(2 * np.pi * 2 * f * tt) * np.sin(np.pi * tt / 0.022) ** 2
                    place(y, g * rng.uniform(0.8, 1.0), at + p / pr)
            at += period * rng.uniform(0.92, 1.08)
        y = lp(y, 9000 - 5000 * dist) * (1.0 - 0.75 * dist) * 0.25
        out[:, 0] += y * (1 - pan)
        out[:, 1] += y * pan
    # Grasshoppers: buzzy phrases.
    for v in range(4):
        y = np.zeros(n)
        at = rng.uniform(0, 6)
        while at < seconds:
            d = rng.uniform(0.8, 2.5)
            m = secs(d)
            tt = t_axis(m)
            am = (0.5 + 0.5 * np.sin(2 * np.pi * rng.uniform(14, 22) * tt)) ** 3
            g = bp(noise(m), 6000, 12000) * am * np.sin(np.pi * tt / d) ** 0.5
            place(y, g * 0.18, at)
            at += d + rng.uniform(3, 10)
        pan = rng.uniform(0.2, 0.8)
        y = lp(y, rng.uniform(7000, 11000))
        out[:, 0] += y * (1 - pan)
        out[:, 1] += y * pan
    # A faint haze of distant insects under the individual voices.
    haze = 0.6 + 0.4 * smooth_random(n, 0.1)
    for c in range(2):
        out[:, c] += bp(noise(n), 3800, 6000, 2) * haze * 0.004
    return seamless(out, secs(4))


def water(seconds):
    n = secs(seconds + 2)
    y = np.zeros(n)
    t_total = seconds + 2
    # Bubbles (resonating air pockets): a sine whose pitch rises as it decays.
    count = int(70 * t_total)
    for _ in range(count):
        at = rng.uniform(0, t_total - 0.05)
        f0 = np.exp(rng.uniform(np.log(500), np.log(2800)))
        d = rng.uniform(0.004, 0.018) * (1200 / f0) ** 0.5
        m = secs(d * 7)
        tt = t_axis(m)
        f = f0 * (1 + 0.9 * tt / (d * 7))
        b = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / d)
        place(y, b * rng.uniform(0.05, 0.35) ** 1.5, at)
    # The pouring thread of water from the spout, and its splash.
    pour = bp(noise(n), 700, 5000) * (0.6 + 0.4 * lp(noise(n), 8, 1) / 0.15)
    splash = bp(noise(n), 2500, 9000) * 0.25
    y = y * 1.0 + pour * 0.05 + splash * 0.03
    return seamless(y, secs(2))


def banner(seconds):
    n = secs(seconds + 3)
    t = t_axis(n)
    gust = 0.25 + 0.75 * smooth_random(n, 0.2) ** 1.4
    rate = 4 + 7 * gust
    ph = 2 * np.pi * np.cumsum(rate) / SR
    flap = (0.5 + 0.5 * np.sin(ph + 0.6 * np.sin(ph * 0.37))) ** 4
    flap = lp(flap, 40, 1)
    y = bp(noise(n), 160, 2400) * flap * gust * 0.8
    y += bp(noise(n), 2000, 6000) * flap ** 2 * gust ** 2 * 0.25
    # Snaps when the cloth pulls taut in a gust.
    at = 0.5
    while at < seconds + 2:
        if rng.random() < 0.6:
            m = secs(0.06)
            s = bp(noise(m), 300, 4000) * env_ad(m, 0.001, 0.012)
            g = gust[min(n - 1, secs(at))]
            place(y, s * 0.9 * g ** 2, at)
        at += rng.uniform(0.4, 2.2)
    return seamless(y, secs(3))


def room_tone(seconds):
    n = secs(seconds + 3)
    out = np.zeros((n, 2))
    for c in range(2):
        y = lp(brown(n), 160, 2) * 0.8 + bp(pink(n), 500, 2500, 1) * 0.06
        out[:, c] = y
    return seamless(out, secs(3))


def creak_synth():
    d = rng.uniform(0.6, 1.6)
    n = secs(d + 0.3)
    t = t_axis(n)
    # Stick-slip: a pulse train whose rate wanders, through wood resonances.
    rate = rng.uniform(25, 60) + rng.uniform(15, 60) * np.sin(np.pi * np.clip(t / d, 0, 1)) + 8 * lp(noise(n), 3, 1)
    ph = np.cumsum(rate) / SR
    pulses = (np.diff(np.floor(ph), prepend=0) > 0).astype(float)
    pulses *= rng.uniform(0.6, 1.0, n)
    e = np.sin(np.pi * np.clip(t / d, 0, 1)) ** 0.8
    y = np.zeros(n)
    b = rng.uniform(0.8, 1.2)
    for f, q, a in [(240 * b, 18, 1.0), (560 * b, 22, 0.7), (1150 * b, 25, 0.4), (2300 * b, 30, 0.15)]:
        bb, aa = signal.iirpeak(f, q, fs=SR)
        y += signal.lfilter(bb, aa, pulses) * a
    return fade(y * e, 0.01, 0.1)


def build_ambience():
    write("ambience/wind/wind_low.ogg", normalize(wind_low(67), -24), loop=True)
    write("ambience/wind/wind_high.ogg", normalize(wind_high(53), -27), loop=True)
    write("ambience/wind/forest_wind.ogg", normalize(forest_wind(71), -26), loop=True)
    write("ambience/beds/insects.ogg", normalize(insects(47), -30), loop=True)
    write("ambience/beds/room_tone.ogg", normalize(room_tone(41), -38), loop=True)
    write("ambience/water/basin_trickle.ogg", normalize(water(23), -24), loop=True)
    write("ambience/cloth/banner_flap.ogg", normalize(banner(31), -24), loop=True)
    # Forest bed: TinyWorlds' "Forest Ambience" (OGA, CC0), high-passed, levelled.
    fb = load(os.path.join(AMB, "Forest_Ambience.mp3"), mono=False)
    fb = hp(fb, 180, 2)
    write("ambience/beds/forest_birds.ogg", normalize(seamless(fb, secs(2.5)), -30), loop=True)
    # Songbirds: phrases cut from CC0 field recordings, rumble removed, background gated down.
    songs = []
    ch = gate(hp(load(os.path.join(AMB, "chaffinch.ogg")), 1500, 4), 2.5, 0.05)
    songs += [("chaffinch", p) for p in phrases(ch, 1.0, 4.5, 0.5, 0.2, 3.0)]
    wb = gate(hp(load(os.path.join(AMB, "warbler.mp3")), 1600, 4), 2.5, 0.05)
    songs += [("chiffchaff", p) for p in phrases(wb, 0.8, 4.5, 0.4, 0.2, 3.0)]
    sy = gate(hp(load(os.path.join(AMB, "birdchirping071414.wav")), 1500, 4), 2.0, 0.05)
    songs += [("chirp", p) for p in phrases(sy, 0.3, 2.5, 0.2, 0.12, 2.5)]
    counts = {}
    for name, p in songs:
        k = counts.get(name, 0)
        if k >= 8:
            continue
        counts[name] = k + 1
        write("ambience/birds/%s/%02d.wav" % (name, k), normalize(fade(p, 0.03, 0.08), -22))
    # Distant raptor: CC0 Roadside Hawk calls, plus slower, lower takes (buzzard-like).
    hk = gate(hp(load(os.path.join(AMB, "hawk.mp3")), 700, 4), 2.5, 0.03)
    calls = phrases(hk, 0.3, 2.5, 0.3, 0.15, 3.0)
    for i, c in enumerate(calls[:3]):
        write("ambience/birds/raptor/%02d.wav" % i, normalize(fade(c, 0.02, 0.1), -21))
        write("ambience/birds/raptor/%02d.wav" % (i + 3), normalize(fade(lp(resample(c, 0.82), 6000), 0.02, 0.1), -21))
    # Tree creaks: Kenney RPG creaks slowed down an octave and darkened, plus stick-slip synthesis.
    k = 0
    for f in ["creak1.ogg", "creak2.ogg", "creak3.ogg"]:
        x = sample(os.path.join(KENNEY_RPG, f))
        for factor in (0.5, 0.62):
            y = lp(resample(x, factor), 2600)
            write("ambience/creaks/%02d.wav" % k, normalize(fade(y, 0.02, 0.08), -24))
            k += 1
    for i in range(5):
        write("ambience/creaks/%02d.wav" % k, normalize(lp(creak_synth(), 3500), -24))
        k += 1


# --- UI -----------------------------------------------------------------------

def tok(pitch=1.0, amp=1.0, body=True):
    n = secs(0.18)
    b = pitch * rng.uniform(0.97, 1.03)
    y = modal(n, [880 * b, 2010 * b, 3460 * b, 5600 * b], [0.035, 0.02, 0.012, 0.006], [0.6, 0.3, 0.15, 0.06])
    y += bp(noise(n), 2500, 9000) * env_ad(n, 0.0003, 0.0018) * 0.35
    if body:
        y += lp(noise(n), 300, 2) * env_ad(n, 0.001, 0.012) * 0.5
    return fade(y * amp, 0.0003, 0.03)


def tick(pitch=1.0):
    n = secs(0.06)
    b = pitch * rng.uniform(0.96, 1.04)
    y = modal(n, [2800 * b, 5100 * b, 7900 * b], [0.008, 0.005, 0.003], [0.5, 0.25, 0.12])
    y += bp(noise(n), 3000, 10000) * env_ad(n, 0.0002, 0.001) * 0.3
    return fade(y, 0.0002, 0.01)


def shoji(opening=True):
    d = 0.32
    n = secs(d + 0.25)
    t = t_axis(n)
    s = np.clip(t / d, 0, 1)
    e = (np.sin(np.pi * s) ** 1.2) * (t < d)
    # Paper-and-wood slide: a soft brushed noise whose brightness follows the motion.
    lo = bp(noise(n), 300, 1800) * e * 0.35
    hi = bp(noise(n), 2000, 7000) * e ** 2 * 0.12
    rough = 0.7 + 0.3 * lp(noise(n), 90, 1) / 0.2
    y = (lo + hi) * np.clip(rough, 0.3, 1.5)
    if not opening:
        y = lp(y, 2500)
    end = tok(0.75 if opening else 0.62, 0.5)
    place(y, end, d - 0.01)
    return fade(y, 0.01, 0.05)


def build_ui():
    for i in range(3):
        write("ui/hover/%02d.wav" % i, normalize(tick(1.0), -32))
        write("ui/press/%02d.wav" % i, normalize(tok(1.0), -25))
        write("ui/back/%02d.wav" % i, normalize(tok(0.78), -26))
    for i in range(2):
        y = np.zeros(secs(0.2))
        place(y, tok(1.12, 1.0), 0)
        place(y, tick(1.3) * 0.5, 0.035)
        write("ui/toggle_on/%02d.wav" % i, normalize(y, -25))
        y = np.zeros(secs(0.2))
        place(y, tick(1.1) * 0.5, 0)
        place(y, tok(0.86, 1.0), 0.03)
        write("ui/toggle_off/%02d.wav" % i, normalize(y, -25))
    for i in range(4):
        write("ui/tick/%02d.wav" % i, normalize(tick(rng.uniform(0.9, 1.1)), -32))
    write("ui/open.wav", normalize(shoji(True), -24))
    write("ui/close.wav", normalize(shoji(False), -25))


def build_music():
    x = load(os.path.join(DL, "music", "self_discipline.mp3"), mono=False)
    write("music/self_discipline.ogg", normalize(x, -23))


if __name__ == "__main__":
    which = sys.argv[3:] or ["foley", "props", "ambience", "ui", "music"]
    if "foley" in which:
        build_foley()
    if "props" in which:
        build_props()
    if "ambience" in which:
        build_ambience()
    if "ui" in which:
        build_ui()
    if "music" in which:
        build_music()
    with open(os.path.join(os.path.dirname(__file__), "..", "levels.json"), "w") as f:
        json.dump(REPORT, f, indent=0)
    for rel, d, p, l in REPORT:
        print("%-48s %6.2fs peak %6.1f  loud %6.1f" % (rel, d, p, l))
