"""Offline check of the composed-Hatsu mix: renders a short scene of three Nen
users fighting with composed Hatsu (as the game would play it, by the levels
in scripts/audio/hatsu/hatsu_sfx.gd and scripts/audio/nen/nen_sfx.gd), and
measures it. Also prints peak / RMS / loudest-100-ms of every Hatsu asset.

The scene, heard from the local player at the origin:
  - you (0 m): a charge gather, a beam held 2 s with electric texture, its
    contacts, then a heavy one-point blow;
  - a rival at 6 m: a tether thrown, latched and held taut (elastic), a bind
    creaking on you, then a yank and a snap;
  - Tsumugi at 9 m: an adhesive field opening and breathing, drain siphon
    and stun ring on a dummy, a seal, a swap;
  - everyone's aura (Ten hum / Ren rumble) under it all, and plain impacts.
Positional sounds use Godot's inverse-distance law (gain = unit_size / d
beyond unit_size). Bus dynamics are approximated: a 2.5:1 glue over -16 dB
on Nen-bus sounds, 3:1 over -12 dB on all of SFX, and a hard ceiling at
the end, as NenBuses sets up.

usage: python mix_hatsu.py [out.wav]     (needs numpy, scipy, ffmpeg)
"""
import os
import re
import subprocess
import sys

import numpy as np

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.normpath(os.path.join(HERE, "..", ".."))
AUDIO = os.path.join(PROJECT, "assets", "audio")


def read_audio(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def first_file(folder):
    files = sorted(f for f in os.listdir(folder) if f.endswith((".wav", ".ogg")))
    return os.path.join(folder, files[0])


def hatsu_tables():
    src = os.path.join(PROJECT, "scripts", "audio", "hatsu", "hatsu_sfx.gd")
    events = {}
    text = open(src).read()
    for m in re.finditer(r'&"(\w+)": \[&"(\w+)", (-?[\d.]+), ([\d.]+), ([\d.]+), ([\d.]+)\]', text):
        events[m.group(1)] = {"bus": m.group(2), "db": float(m.group(3)), "unit": float(m.group(5))}
    loops = {}
    for m in re.finditer(r'&"(\w+)": \[(?:LOOP_DIR \+ )?"([^"]+)", &"(\w+)", (-?[\d.]+), ([\d.]+), ([\d.]+)', text):
        path = m.group(2)
        path = path.replace("res://", PROJECT + "/") if path.startswith("res://") else os.path.join(AUDIO, "hatsu", "loops", path)
        loops[m.group(1)] = {"path": path, "db": float(m.group(4)), "unit": float(m.group(5))}
    return events, loops


def nen_tables():
    src = os.path.join(PROJECT, "scripts", "audio", "nen", "nen_sfx.gd")
    out = {}
    for m in re.finditer(r'&"(\w+)": \[(NEN|COMBAT) \+ "(\w+)", &"(\w+)", (-?[\d.]+), [\d.]+, ([\d.]+)', open(src).read()):
        folder = os.path.join(AUDIO, "nen" if m.group(2) == "NEN" else "combat", m.group(3))
        out[m.group(1)] = {"path": folder, "bus": m.group(4), "db": float(m.group(5)), "unit": float(m.group(6))}
    return out


def dist_gain(unit, d):
    return 1.0 if d <= unit else unit / d


class Mix:
    def __init__(self, seconds):
        self.n = int(seconds * SR)
        self.nen = np.zeros(self.n)
        self.other = np.zeros(self.n)
        self.log = []

    def add(self, x, t, db, bus):
        s = int(t * SR)
        e = min(self.n, s + len(x))
        if s >= self.n:
            return
        g = 10 ** (db / 20)
        (self.nen if bus == "Nen" else self.other)[s:e] += x[: e - s] * g


def glue(x, threshold_db=-16.0, ratio=2.5, attack=0.003, release=0.16):
    env = 0.0
    out = np.empty_like(x)
    a = np.exp(-1 / (attack * SR))
    r = np.exp(-1 / (release * SR))
    thr = 10 ** (threshold_db / 20)
    for i, v in enumerate(np.abs(x)):
        env = a * env + (1 - a) * v if v > env else r * env + (1 - r) * v
        gain = 1.0 if env <= thr else (thr * (env / thr) ** (1 / ratio)) / env
        out[i] = x[i] * gain
    return out


def main():
    events, loops = hatsu_tables()
    nen = nen_tables()
    cache = {}

    def clip(kind, id_):
        key = (kind, id_)
        if key not in cache:
            if kind == "hatsu":
                cache[key] = read_audio(first_file(os.path.join(AUDIO, "hatsu", id_)))
            elif kind == "loop":
                cache[key] = read_audio(loops[id_]["path"])
            else:
                cache[key] = read_audio(first_file(nen[id_]["path"]))
        return cache[key]

    mix = Mix(12.0)

    def hatsu(id_, t, d, off=0.0):
        e = events[id_]
        mix.add(clip("hatsu", id_), t, e["db"] + off + 20 * np.log10(dist_gain(e["unit"], d)), e["bus"])

    def nsfx(id_, t, d, off=0.0):
        e = nen[id_]
        mix.add(clip("nen", id_), t, e["db"] + off + 20 * np.log10(dist_gain(e["unit"], d)), e["bus"])

    def loop(id_, t0, t1, d, gain=1.0, fade=0.3):
        l = loops[id_]
        x = clip("loop", id_)
        n = int((t1 - t0) * SR)
        y = np.tile(x, n // len(x) + 2)[:n]
        env = np.minimum(1, np.minimum(np.arange(n) / (fade * SR), (n - np.arange(n)) / (fade * SR)))
        mix.add(y * env * gain, t0, l["db"] + 20 * np.log10(dist_gain(l["unit"], d)), "Nen")

    def aura(id_, t0, t1, d, db):
        x = read_audio(os.path.join(AUDIO, "nen", "loops", id_ + ".ogg"))
        n = int((t1 - t0) * SR)
        mix.add(np.tile(x, n // len(x) + 2)[:n], t0, db + 20 * np.log10(dist_gain(3.5, d)), "Nen")

    # Everyone's aura.
    aura("ten_hum", 0, 12, 0.0, -8.0)
    aura("ren_low", 3, 7, 0.0, -3.0)
    aura("ten_hum", 0, 12, 6.0, -9.0)
    aura("ten_hum", 0, 12, 9.0, -9.0)
    # You: charge, beam, one point.
    hatsu("charge_in", 0.2, 0.0)
    loop("charge_loop", 0.3, 1.5, 0.0)
    loop("prop_electric_loop", 0.3, 1.5, 0.0, 0.6)
    hatsu("beam_open", 1.5, 0.5)
    loop("beam_loop", 1.6, 3.6, 0.5)
    loop("prop_electric_loop", 1.6, 3.6, 0.5, 0.8)
    for i in range(6):
        hatsu("beam_contact", 1.8 + i * 0.3, 6.0)
        hatsu("prop_electric_contact", 1.8 + i * 0.3, 6.0)
        nsfx("hit_weak", 1.8 + i * 0.3, 6.0, -8.0)
    hatsu("beam_end", 3.6, 0.5)
    hatsu("one_point_form", 8.0, 0.0)
    hatsu("one_point_contact", 9.0, 1.0)
    hatsu("prop_heavy_contact", 9.0, 1.0)
    nsfx("ko_impact", 9.0, 1.0)
    # A rival at 6 m: tether.
    hatsu("tether_throw", 2.0, 6.0)
    loop("tether_fly", 2.0, 2.4, 4.0)
    hatsu("tether_latch", 2.4, 1.0)
    hatsu("prop_elastic_contact", 2.4, 1.0)
    loop("tether_taut", 2.4, 5.5, 3.0)
    hatsu("bind_on", 2.5, 0.0)
    loop("bind_creak", 2.6, 6.0, 0.0)
    hatsu("tether_yank", 5.5, 6.0)
    hatsu("tether_snap", 5.8, 3.0)
    hatsu("bind_off", 6.0, 0.0)
    # Tsumugi at 9 m: field, drain, stun, seal, swap.
    hatsu("field_bloom", 4.0, 9.0)
    loop("field_loop", 4.0, 10.0, 9.0)
    loop("prop_adhesive_loop", 4.0, 10.0, 9.0, 0.8)
    hatsu("drain_on", 4.5, 8.0)
    loop("drain_siphon", 4.6, 8.0, 8.0)
    hatsu("stun_on", 5.0, 8.0)
    loop("stun_ring", 5.0, 6.2, 8.0)
    hatsu("seal_on", 6.5, 0.0)
    loop("seal_hush", 6.6, 9.5, 0.0)
    hatsu("swap", 10.0, 0.0)
    hatsu("swap", 10.0, 9.0)
    for t in (3.0, 4.2, 7.1, 7.4, 10.5):
        nsfx("hit_normal", t, 2.0)
        nsfx("swish_cross", t - 0.1, 2.0)

    raw = mix.nen + mix.other
    glued = glue(glue(mix.nen) + mix.other, -12.0, 3.0, 0.002, 0.2)
    ceiling = 10 ** (-0.5 / 20)
    final = np.clip(glued, -ceiling, ceiling)

    def db(v):
        return 20 * np.log10(max(v, 1e-12))

    win = int(0.4 * SR)
    st = np.sqrt(np.convolve(glued ** 2, np.ones(win) / win, mode="valid"))
    print(f"scene 12 s, three users: raw peak {db(np.max(np.abs(raw))):6.1f} dBFS, after the glue "
          f"{db(np.max(np.abs(glued))):6.1f} dBFS, RMS {db(np.sqrt(np.mean(glued ** 2))):6.1f} dBFS, "
          f"loudest 400 ms {db(st.max()):6.1f} dBFS, samples the Master limiter catches "
          f"{100 * np.mean(np.abs(glued) > ceiling):.2f}%")
    out = sys.argv[1] if len(sys.argv) > 1 else None
    if out:
        from scipy.io import wavfile
        wavfile.write(out, SR, (final * 32767).astype(np.int16))
        print("wrote", out)

    print("\nper asset (first variant): peak / RMS / loudest 100 ms (dBFS)")
    for id_ in sorted(events):
        x = clip("hatsu", id_)
        w = int(0.1 * SR)
        s100 = np.sqrt(np.convolve(x ** 2, np.ones(w) / w, mode="valid").max()) if len(x) > w else np.sqrt(np.mean(x ** 2))
        print(f"  {id_:24s} {db(np.max(np.abs(x))):6.1f} {db(np.sqrt(np.mean(x ** 2))):6.1f} {db(s100):6.1f}"
              f"   table {events[id_]['db']:+.0f} dB on {events[id_]['bus']}")


if __name__ == "__main__":
    main()
