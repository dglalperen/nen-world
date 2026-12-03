"""Renders every Nen/combat sound into the project.

usage: python gen.py [name-filter ...]
"""
import os
import sys
import zlib
from multiprocessing import Pool
import numpy as np
from synth import *
import recipes_aura, recipes_combat, recipes_hatsu, recipes_div

ROOT = "/Users/dglalperen/Desktop/coding/gamedev/nen-world/assets/audio"
ALL = recipes_aura.SOUNDS + recipes_combat.SOUNDS + recipes_hatsu.SOUNDS + recipes_div.SOUNDS


def out_path(cat, name, kind, i, variants):
    if cat.endswith("loops"):
        return os.path.join(ROOT, cat, f"{name}.{kind}")
    return os.path.join(ROOT, cat, name, f"{name}_{i + 1:02d}.{kind}")


def render(job):
    cat, name, fn, kind, loud, variants, i = job
    seed = zlib.crc32(name.encode()) % 100000 + i * 7919
    np.random.seed(seed)
    x = fn(seed)
    loop = kind == "ogg"
    x = np.nan_to_num(x)
    if not loop:
        x = fade(x, 0.0005, 0.02)
        # Trim trailing near-silence.
        m = np.abs(x if x.ndim == 1 else x.max(axis=1))
        thr = m.max() * 10 ** (-60 / 20)
        last = np.nonzero(m > thr)[0]
        if len(last):
            x = fade(x[: min(len(x), last[-1] + N(0.02))], 0.0005, 0.02)
    x = normalize(x, loud, -1.0, loop)
    path = out_path(cat, name, kind, i, variants)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    (write_ogg if loop else write_wav)(path, x)
    ch = 1 if x.ndim == 1 else 2
    return f"{os.path.relpath(path, ROOT):48s} {len(x) / SR:5.2f}s ch={ch} peak={peak_db(x):6.1f} rms={rms_db(x):6.1f} st={short_rms_db(x):6.1f}"


if __name__ == "__main__":
    filt = sys.argv[1:]
    jobs = []
    for cat, name, fn, kind, loud, variants in ALL:
        if filt and not any(f in name for f in filt):
            continue
        for i in range(variants):
            jobs.append((cat, name, fn, kind, loud, variants, i))
    with Pool(8) as pool:
        for line in pool.imap(render, jobs):
            print(line, flush=True)
