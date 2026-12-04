"""Synthesises the valley's nature sounds for the day/night and weather
round: the waterfall, the stream, rain, night crickets and owl calls, the
falls' surge. All synthesised (no recordings), seeded, reproducible.

Usage: python -I gen_nature.py <project dir>
"""
import os
import subprocess
import sys

import numpy as np
import soundfile as sf
from scipy import signal

SR = 44100
OUT = os.path.join(sys.argv[1], "assets", "audio", "ambience")
rng = np.random.default_rng(20261204)


def secs(s):
    return int(round(s * SR))


def t_axis(n):
    return np.arange(n) / SR


def filt(x, kind, f, order=2):
    return signal.sosfilt(signal.butter(order, f, btype=kind, fs=SR, output="sos"), x)


def lp(x, f, o=2):
    return filt(x, "lowpass", f, o)


def hp(x, f, o=2):
    return filt(x, "highpass", f, o)


def bp(x, lo, hi, o=2):
    return filt(x, "bandpass", [lo, hi], o)


def noise(n):
    return rng.standard_normal(n)


def pink(n):
    b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
    a = [1, -2.494956002, 2.017265875, -0.522189400]
    return signal.lfilter(b, a, noise(n)) * 6.0


def brown(n):
    y = np.cumsum(noise(n))
    y = hp(y, 15, 1)
    return y / (np.std(y) + 1e-9)


def smooth_random(n, rate_hz):
    k = max(4, int(n / SR * rate_hz) + 4)
    pts = rng.random(k)
    y = np.interp(np.arange(n), np.linspace(0, n, k), pts)
    y = lp(y, max(rate_hz, 0.05), 2)
    return (y - y.min()) / (y.max() - y.min() + 1e-9)


def seamless(x, overlap):
    x = x[secs(0.5):]
    n = len(x) - overlap
    out = x[:n].copy()
    w = np.linspace(0, np.pi / 2, overlap)
    out[:overlap] = x[:overlap] * np.sin(w) + x[n:n + overlap] * np.cos(w)
    return out


def norm(x, peak_db):
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)


def write(rel, x):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp.wav"
    sf.write(tmp, x.astype(np.float32), SR, subtype="FLOAT")
    if path.endswith(".ogg"):
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", path], check=True)
    else:
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-c:a", "pcm_s16le", path], check=True)
    os.remove(tmp)
    print(rel, round(len(x) / SR, 2), "s")


def waterfall(seconds=14.0):
    n = secs(seconds + 2.0)
    body = lp(brown(n), 900, 2) * 0.9 + bp(pink(n), 300, 2500, 2) * 0.7
    hiss = hp(noise(n), 2500, 2) * 0.12
    swell = 0.85 + 0.15 * smooth_random(n, 0.4)
    churn = 0.8 + 0.2 * smooth_random(n, 6.0)
    y = (body * churn + hiss) * swell
    return norm(seamless(y, secs(1.5)), -3.0)


def stream(seconds=12.0):
    n = secs(seconds + 2.0)
    y = bp(pink(n), 400, 3000, 2) * 0.12
    t = t_axis(secs(0.08))
    for _ in range(int(seconds * 55)):
        f0 = rng.uniform(380, 1500)
        dur = rng.uniform(0.012, 0.05)
        m = secs(dur)
        tt = t[:m]
        f = f0 * (1 + rng.uniform(0.3, 1.2) * tt / dur)
        bubble = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / (dur * 0.35)) * np.minimum(1, tt / 0.002)
        at = rng.integers(0, n - m)
        y[at:at + m] += bubble * rng.uniform(0.05, 0.3)
    y = lp(y, 6000, 2)
    return norm(seamless(y, secs(1.0)), -6.0)


def rain(seconds=14.0):
    n = secs(seconds + 2.0)
    wash = hp(pink(n), 500, 2) * 0.35 + lp(brown(n), 400, 2) * 0.12
    drops = np.zeros(n)
    for _ in range(int(seconds * 900)):
        m = secs(rng.uniform(0.002, 0.008))
        at = rng.integers(0, n - m)
        drops[at:at + m] += noise(m) * np.exp(-np.arange(m) / (m * 0.3)) * rng.uniform(0.02, 0.25) ** 1.5
    drops = bp(drops, 1500, 9000, 2)
    y = wash * (0.85 + 0.15 * smooth_random(n, 0.3)) + drops * 2.5
    return norm(seamless(y, secs(1.5)), -4.0)


def crickets(seconds=12.0):
    n = secs(seconds + 2.0)
    y = np.zeros(n)
    t = t_axis(n)
    for k in range(7):
        f = rng.uniform(3800, 5200)
        rate = rng.uniform(1.6, 3.2)
        pulses = rng.integers(2, 4)
        level = rng.uniform(0.25, 1.0) ** 1.5
        phase = rng.uniform(0, 1)
        # Chirp envelope: `pulses` quick pulses at the start of each period.
        u = (t * rate + phase) % 1.0
        pulse_len = 0.018 * rate
        env = np.zeros(n)
        for p in range(pulses):
            start = p * pulse_len * 1.6
            env += np.clip(1 - np.abs((u - start - pulse_len / 2) / (pulse_len / 2)), 0, 1)
        drift = 0.7 + 0.3 * smooth_random(n, 0.15)
        y += np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * env ** 1.5 * level * drift
    y = bp(y, 2500, 8000, 2) + lp(brown(n), 300, 2) * 0.01
    return norm(seamless(y, secs(1.0)), -6.0)


def owl(kind):
    # A low hollow hoot: "hoo ... hu-hoooo", sine with a little breath.
    notes = [(0.0, 0.55, 410, 395), (0.95, 0.2, 400, 390), (1.25, 0.95, 415, 380)] if kind == 0 else \
        [(0.0, 0.7, 395, 370), (1.1, 0.5, 400, 385)]
    total = secs(3.0)
    y = np.zeros(total)
    for start, dur, f0, f1 in notes:
        m = secs(dur)
        tt = t_axis(m)
        f = np.linspace(f0, f1, m) * (1 + 0.012 * np.sin(2 * np.pi * 5.5 * tt))
        ph = 2 * np.pi * np.cumsum(f) / SR
        env = np.minimum(1, tt / 0.06) * np.minimum(1, (dur - tt) / 0.18) ** 1.5
        tone = np.sin(ph) + 0.12 * np.sin(2 * ph) + 0.04 * np.sin(3 * ph)
        breath = bp(noise(m), 300, 1200, 2) * 0.05
        at = secs(start)
        y[at:at + m] += (tone + breath) * env
    y = lp(y, 2000, 2)
    return norm(y, -3.0)


def surge():
    n = secs(2.4)
    t = t_axis(n)
    env = np.minimum(1, t / 0.9) * np.minimum(1, (2.4 - t) / 1.0)
    y = (lp(brown(n), 700, 2) + bp(pink(n), 200, 1800, 2) * 0.6) * env
    return norm(y, -3.0)


write("water/waterfall.ogg", waterfall())
write("water/stream.ogg", stream())
write("weather/rain.ogg", rain())
write("night/crickets.ogg", crickets())
write("night/owl/00.wav", owl(0))
write("night/owl/01.wav", owl(1))
write("water/surge.wav", surge())
