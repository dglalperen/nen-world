"""Renders the sounds of composed Hatsu into assets/audio/hatsu/.

The palette (see scripts/audio/hatsu/hatsu_sfx.gd for how it is played):
- carriers: each has a lifecycle (form / travel-sustain loop / contact / end),
  built from the aura's own vocabulary: breath, pressure, displaced air, low
  body thumps. White aura is smoke and pressure, never a laser.
- properties colour a carrier with a layer on form and contact and a texture
  loop under its sustain: elastic (rubbery stretch, twang), adhesive (tacky,
  wet pulls), edged (thin metallic shing), electric (crackle, snap), heavy
  (low thud, rumble), mist (airy, almost nothing).
- effects: an onset per effect and, for lasting ones, a quiet loop (bind
  creak, drain siphon, seal hush, stun ring, slow drag, compel tug, shield
  hum, mark chime) and a release.

Everything is synthesised with numpy/scipy (self-contained: no recipe
modules needed). One-shots are mono (they are played positionally): short
ones as .wav, longer ones as .ogg; loops are seamless mono .ogg.

usage: python gen_hatsu.py [name-filter ...]
       (needs numpy, scipy and ffmpeg on PATH)
"""
import os
import subprocess
import sys
import zlib
from multiprocessing import Pool

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "hatsu")
ROOT = os.path.normpath(ROOT)
## One-shots longer than this (s) are written as .ogg to keep the repo small.
WAV_MAX = 0.55


# --- Toolkit ------------------------------------------------------------------

def N(t):
    return int(round(t * SR))


def time(n):
    return np.arange(n) / SR


class Rand:
    def __init__(self, seed):
        self.r = np.random.default_rng(seed)

    def white(self, n):
        return self.r.standard_normal(n)

    def pink(self, n):
        return colored(self.white(n), -1.0)

    def brown(self, n):
        return colored(self.white(n), -2.0)

    def u(self, a=0.0, b=1.0, size=None):
        return self.r.uniform(a, b, size)

    def smooth(self, n, rate_hz, lo=0.0, hi=1.0):
        """Smooth random control (cubic) with about rate_hz changes per second."""
        from scipy.interpolate import CubicSpline
        k = max(2, int(n / SR * rate_hz) + 3)
        pts = self.r.uniform(lo, hi, k)
        cs = CubicSpline(np.linspace(0, n, k), pts, bc_type="natural")
        return np.clip(cs(np.arange(n)), min(lo, hi) - abs(hi - lo) * 0.2, max(lo, hi) + abs(hi - lo) * 0.2)

    def loop_smooth(self, n, cycles, lo=0.0, hi=1.0):
        """A smooth control that is periodic over n samples (for loops)."""
        t = np.arange(n) / n
        out = np.zeros(n)
        for k in range(1, 4):
            out += self.r.uniform(0.3, 1.0) / k * np.sin(2 * np.pi * (cycles * k) * t + self.r.uniform(0, 6.28))
        out = (out - out.min()) / (out.max() - out.min() + 1e-9)
        return lo + (hi - lo) * out


def colored(x, slope):
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = f[1]
    X *= f ** (slope / 2.0)
    X *= 1.0 / (1.0 + (28.0 / f) ** 4)
    y = np.fft.irfft(X, n)
    return y / (np.std(y) + 1e-12)


def _sos(kind, f, order=2):
    nyq = SR / 2
    if kind in ("lowpass", "highpass"):
        return signal.butter(order, min(max(f, 5.0), nyq * 0.98) / nyq, btype=kind, output="sos")
    lo, hi = f
    lo = max(lo, 5.0)
    hi = min(hi, nyq * 0.98)
    return signal.butter(order, [lo / nyq, hi / nyq], btype="bandpass", output="sos")


def lp(x, f, order=2):
    return signal.sosfilt(_sos("lowpass", f, order), x)


def hp(x, f, order=2):
    return signal.sosfilt(_sos("highpass", f, order), x)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(_sos("bandpass", (lo, hi), order), x)


def block_bp(x, center, width_oct=1.0, block=256, order=2):
    """Band-pass with a moving centre (Hz, array or scalar)."""
    n = len(x)
    center = np.broadcast_to(np.asarray(center, float), (n,))
    width = np.broadcast_to(np.asarray(width_oct, float), (n,))
    out = np.zeros(n)
    zi = None
    for s in range(0, n, block):
        e = min(n, s + block)
        c = float(np.mean(center[s:e]))
        w = float(np.mean(width[s:e]))
        sos = _sos("bandpass", (c / 2 ** (w / 2), c * 2 ** (w / 2)), order)
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        out[s:e], zi = signal.sosfilt(sos, x[s:e], zi=zi)
    return out


def block_lp(x, cutoff, block=256, order=2):
    n = len(x)
    cutoff = np.broadcast_to(np.asarray(cutoff, float), (n,))
    out = np.zeros(n)
    zi = None
    for s in range(0, n, block):
        e = min(n, s + block)
        sos = _sos("lowpass", float(np.mean(cutoff[s:e])), order)
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        out[s:e], zi = signal.sosfilt(sos, x[s:e], zi=zi)
    return out


def reson(x, f, q):
    b, a = signal.iirpeak(min(f, SR * 0.45), q, fs=SR)
    return signal.lfilter(b, a, x)


def osc(freq, n=None, phase=0.0):
    if np.isscalar(freq):
        freq = np.full(n, float(freq))
    return np.sin(phase + 2 * np.pi * np.cumsum(freq) / SR)


def env_exp(n, tau, attack=0.002):
    t = time(n)
    return np.clip(t / max(attack, 1e-5), 0, 1) * np.exp(-t / tau)


def env_points(n, pts):
    ts = np.array([p[0] for p in pts]) * SR
    vs = np.array([p[1] for p in pts])
    return np.interp(np.arange(n), ts, vs)


def smoothstep(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def thump(n, f0, f1, decay, drop_time=0.08, harm=0.25):
    """A body thump: a sine falling f0 -> f1 with an exponential decay."""
    t = time(n)
    f = f1 + (f0 - f1) * np.exp(-t / max(drop_time / 3, 1e-4))
    return (osc(f, n) + harm * osc(f * 2, n, 0.3)) * env_exp(n, decay, 0.0015)


def poisson_times(rate_fn, dur, rand, max_events=20000):
    out = []
    t = 0.0
    peak = max(rate_fn(x) for x in np.linspace(0, dur, 200)) + 1e-6
    while t < dur and len(out) < max_events:
        t += rand.r.exponential(1.0 / peak)
        if t < dur and rand.u() < rate_fn(t) / peak:
            out.append(t)
    return out


def crackle(rand, n, rate_fn, band=(1200, 7000), dur=0.003, amp_jitter=0.8):
    """Tiny filtered impulses at a varying rate (events/s as fn of t)."""
    out = np.zeros(n)
    for t0 in poisson_times(rate_fn, n / SR, rand):
        s = int(t0 * SR)
        L = max(6, N(dur * rand.u(0.5, 1.5)))
        g = rand.white(L) * env_exp(L, dur * 0.35, 0.0001) * (1 - amp_jitter * rand.u() ** 2)
        e = min(n, s + L)
        out[s:e] += g[: e - s]
    return bp(out, band[0], band[1])


def whoosh(rand, dur, f_from, f_to, peak_at, width_oct=1.2, attack_curve=2.0, release_curve=2.5):
    """Air moving past: band-passed noise whose centre sweeps, swelling to peak_at."""
    n = N(dur)
    t = time(n)
    centre = f_from * (f_to / f_from) ** np.clip(t / dur, 0, 1)
    x = block_bp(rand.white(n), centre, width_oct)
    e = np.where(t < peak_at, (t / max(peak_at, 1e-3)) ** attack_curve,
                 np.clip(1 - (t - peak_at) / max(dur - peak_at, 1e-3), 0, 1) ** release_curve)
    return x * e * (1 + 0.15 * rand.smooth(n, 40, -1, 1))


def air_burst(rand, dur, f_from, f_to, decay):
    """A pressure front: broadband noise, cutoff falling, fast attack."""
    n = N(dur)
    t = time(n)
    cutoff = f_to + (f_from - f_to) * np.exp(-t / (decay * 0.7))
    return block_lp(rand.white(n), cutoff) * env_exp(n, decay, 0.004)


def breath(rand, n, centre, width=1.4, env=None, pink=True):
    """An airy breath: pink noise through a moving band."""
    x = block_bp(rand.pink(n) if pink else rand.white(n), centre, width)
    return x * (env if env is not None else 1.0)


def stick_slip(rand, n, rate_hz, res=((180, 12), (420, 10), (900, 8)), jitter=0.3, amp_env=None):
    """Creak: an impulse train with a wandering rate through resonances."""
    rate = np.broadcast_to(np.asarray(rate_hz, float), (n,))
    imp = np.zeros(n)
    i = 0.0
    while i < n:
        idx = int(i)
        imp[idx] = rand.u(0.5, 1.0) * (1 if rand.u() > 0.1 else 0)
        i += SR / max(5.0, rate[idx] * (1 + jitter * rand.u(-1, 1)))
    out = np.zeros(n)
    for f, q in res:
        out += reson(imp, f, q)
    return out * (amp_env if amp_env is not None else 1.0)


def modal(n, modes, attack=0.0005, rand=None):
    """Struck object: modes = [(freq, decay_s, amp), ...]."""
    out = np.zeros(n)
    rng = rand.r if rand else np.random
    for f, d, a in modes:
        if f < SR * 0.45:
            out += a * osc(f, n, rng.uniform(0, 6.28)) * env_exp(n, d, attack)
    return out


def reverb_ir(rand, t60=1.0, predelay=0.01, lp_hz=5000):
    n = N(t60 * 1.2)
    x = lp(rand.white(n) * np.exp(-6.9 * time(n) / t60), lp_hz)
    x[: N(predelay)] = 0
    return x / np.sqrt(np.sum(x ** 2))


def verb(x, rand, wet=0.15, t60=0.9, lp_hz=4500):
    w = signal.fftconvolve(x, reverb_ir(rand, t60, 0.012, lp_hz))[: len(x)]
    return x * (1 - wet) + w * wet * 3.0


def sat(x, drive=1.5):
    return np.tanh(x * drive) / np.tanh(drive)


def mix_at(dst, src, t0, gain=1.0):
    s = int(t0 * SR)
    if s >= len(dst):
        return dst
    e = min(len(dst), s + len(src))
    dst[s:e] += src[: e - s] * gain
    return dst


def pad(x, seconds):
    return np.concatenate([x, np.zeros(N(seconds))])


def fade(x, fin=0.002, fout=0.01):
    n = len(x)
    e = np.ones(n)
    a = min(n, max(1, N(fin)))
    b = min(n, max(1, N(fout)))
    e[:a] = np.linspace(0, 1, a)
    e[n - b:] = np.minimum(e[n - b:], np.linspace(1, 0, b))
    return x * e


def loopify(x, xfade_s):
    """Seamless loop: the extra tail crossfades into the head."""
    k = N(xfade_s)
    body = x[:-k].copy()
    w = np.sin(np.linspace(0, np.pi / 2, k)) ** 2
    body[:k] = body[:k] * w + x[-k:] * (1 - w)
    return body


# --- Shared aura gestures -------------------------------------------------------

def twang(rand, dur, f0, bend=1.7, decay=0.18, wobble=7.0):
    """Rubber: a low pluck that starts stretched sharp and wobbles down."""
    n = N(dur)
    t = time(n)
    f = f0 * (1 + (bend - 1) * np.exp(-t / 0.035)) * (1 + 0.04 * np.sin(2 * np.pi * wobble * t) * np.exp(-t / 0.2))
    tone = osc(f, n) + 0.45 * osc(f * 2.01, n, 0.4) + 0.2 * osc(f * 3.02, n, 1.1)
    body = lp(tone, 900) * env_exp(n, decay, 0.002)
    rub = bp(rand.white(n), 250, 1100) * env_exp(n, 0.03, 0.001) * 0.4
    return body + rub


def shing(rand, dur, base, decay=0.5, scrape=0.6):
    """A thin metallic ring with a scrape: inharmonic partials, high."""
    n = N(dur)
    ratios = (1.0, 1.47, 2.09, 2.56, 3.37)
    modes = [(base * r * rand.u(0.995, 1.005), decay / (0.6 + 0.4 * i), 1.0 / (1 + i * 0.7)) for i, r in enumerate(ratios)]
    ring = modal(n, modes, 0.0015, rand)
    t = time(n)
    sc = block_bp(rand.white(n), 3000 + 5000 * smoothstep(t / 0.08), 1.2) * env_exp(n, 0.04, 0.002)
    return 0.5 * ring + scrape * sc


def zap(rand, dur, rate=900.0, tail=0.06, buzz=0.25):
    """An aura discharge: a dense crackle and a brief rough buzz (organic, not a laser)."""
    n = N(dur)
    t = time(n)
    cr = crackle(rand, n, lambda tt: rate * np.exp(-tt / tail), (1500, 9000), 0.002)
    f = 95 * (1 + 0.1 * rand.smooth(n, 30, -1, 1))
    tone = sum(osc(f * k, n, rand.u(0, 6.28)) / k for k in range(1, 9))
    rough = bp(tone * (0.5 + 0.5 * rand.smooth(n, 120, 0, 1)), 300, 3500) * env_exp(n, tail * 0.8, 0.001)
    snap = hp(rand.white(n), 2500) * env_exp(n, 0.004, 0.0001)
    return 1.2 * cr + buzz * rough + 0.6 * snap


def wet_pops(rand, n, rate_fn, lo=180, hi=650):
    """Tacky, wet: little bubbles and squelches."""
    out = np.zeros(n)
    for t0 in poisson_times(rate_fn, n / SR, rand):
        L = N(rand.u(0.02, 0.06))
        tt = time(L)
        f0 = rand.u(lo, hi)
        g = osc(f0 * (1 + 0.9 * (1 - np.exp(-tt / 0.01))), L) * env_exp(L, L / SR * 0.3, 0.001)
        g += lp(rand.white(L), 900) * env_exp(L, 0.008, 0.0005) * 0.6
        mix_at(out, g * rand.u(0.3, 1.0), t0)
    return out


def peel(rand, n, rate=240.0, env=None):
    """A sticky surface letting go: fast stick-slip through soft resonances."""
    return lp(stick_slip(rand, n, rate, ((700, 6), (1400, 5), (2600, 4)), 0.5, env), 4000)


# --- Carriers -------------------------------------------------------------------

def charge_in(seed):
    """Aura drawn into the hands: a short inhale that tightens."""
    r = Rand(seed)
    n = N(0.7)
    t = time(n)
    b = breath(r, n, 500 + 1300 * smoothstep(t / 0.5), 1.3, env_points(n, [(0, 0), (0.45, 1.0), (0.6, 0.4), (0.7, 0)]))
    low = thump(n, 90, 60, 0.12) * env_points(n, [(0, 0), (0.42, 0), (0.45, 1), (0.7, 0.2)]) * 0.5
    return b + low


def charge_loop(seed):
    """Aura gathering between the palms: a breathy swirl. 3 s; pitch rides the charge."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    t = time(n)
    r = Rand(seed)
    phase = 2 * np.pi * 4.0 * t
    swirl = block_bp(r.pink(n), 700 * 2 ** (0.7 * np.sin(phase)), 1.1, 128) * (0.6 + 0.4 * np.sin(phase) ** 2)
    core = lp(r.brown(n), 180) * 0.5
    air = hp(r.white(n), 5000) * 0.05 * r.smooth(n, 6, 0.5, 1.0)
    return loopify(swirl + core + air, xf)


def armed_set(seed):
    """Aura sealed into the fists, waiting: a low tick of pressure and a held breath."""
    r = Rand(seed)
    n = N(0.5)
    t = time(n)
    tick = thump(n, 160, 90, 0.05, harm=0.5)
    held = breath(r, n, 900 * np.exp(-t / 0.3) + 300, 1.0, env_exp(n, 0.15, 0.01)) * 0.6
    return tick + held


def armed_loop(seed):
    """Lying in wait: a slow, low breathing pulse (period 1.5 s). 3 s."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    t = time(n)
    r = Rand(seed)
    pulse = 0.55 + 0.45 * np.sin(2 * np.pi * t / 1.5) ** 2
    low = lp(r.brown(n), 160) * pulse
    breath_ = block_bp(r.pink(n), 420, 1.0) * pulse * 0.5
    tone = osc(72, n) * 0.25 * pulse
    return loopify(low + breath_ + tone, xf)


def form_generic(seed):
    """A move taking shape: aura pulled together, then a soft set."""
    r = Rand(seed)
    n = N(0.6)
    t = time(n)
    b = breath(r, n, 400 + 1500 * smoothstep(t / 0.35), 1.2, env_points(n, [(0, 0), (0.3, 1.0), (0.38, 0.3), (0.6, 0)]))
    s = thump(n, 140, 80, 0.07) * env_points(n, [(0, 0), (0.33, 0), (0.35, 1), (0.6, 1)]) * 0.6
    return b + s


def contact_generic(seed):
    """Aura arriving on something: a puff of pressure and a soft slap."""
    r = Rand(seed)
    n = N(0.55)
    t = time(n)
    slap = thump(n, 170, 70, 0.07, harm=0.4)
    puff = block_bp(r.white(n), 1800 * np.exp(-t / 0.1) + 350, 1.8) * env_exp(n, 0.09, 0.002)
    return slap + 0.8 * puff


def end_generic(seed):
    """It lets go: a soft exhale dissolving into the air."""
    r = Rand(seed)
    n = N(0.9)
    t = time(n)
    return breath(r, n, 1400 * np.exp(-t / 0.4) + 250, 1.6, env_points(n, [(0, 0), (0.06, 1.0), (0.9, 0)]))


def body_form(seed):
    """The body drawing aura in: a chest-deep swell of pressure."""
    r = Rand(seed)
    n = N(0.9)
    t = time(n)
    swell = osc(46 + 20 * smoothstep(t / 0.5), n) * env_points(n, [(0, 0), (0.5, 1.0), (0.9, 0)])
    b = breath(r, n, 300 + 600 * smoothstep(t / 0.5), 1.4, env_points(n, [(0, 0), (0.45, 0.8), (0.9, 0)]))
    return sat(0.8 * swell, 1.4) + b


def body_pulse(seed):
    """A ring of pressure pushed out of the body."""
    r = Rand(seed)
    n = N(0.9)
    t = time(n)
    push = thump(n, 120, 48, 0.16, harm=0.35)
    ring = block_bp(r.white(n), 2200 * np.exp(-t / 0.18) + 300, 1.6) * env_points(n, [(0, 0), (0.02, 1.0), (0.4, 0.25), (0.9, 0)])
    return verb(push + 0.7 * ring, r, 0.12)


def strike_form(seed):
    """Fists clenching full of aura: a tight creak over a low squeeze."""
    r = Rand(seed)
    n = N(0.6)
    t = time(n)
    creak = stick_slip(r, n, 40 + 60 * smoothstep(t / 0.4), ((140, 10), (320, 9), (760, 7)), 0.35,
                       env_points(n, [(0, 0), (0.05, 1.0), (0.45, 0.7), (0.6, 0)]))
    squeeze = osc(58, n) * env_points(n, [(0, 0), (0.3, 0.8), (0.6, 0)]) * 0.6
    return creak + squeeze + breath(r, n, 500, 1.2, env_points(n, [(0, 0), (0.2, 0.3), (0.6, 0)]))


def strike_contact(seed):
    """Aura riding a blow in: compressed air bursting off the knuckles."""
    r = Rand(seed)
    n = N(0.45)
    pop = air_burst(r, 0.45, 5000, 300, 0.05)
    body = thump(n, 210, 75, 0.06, harm=0.5)
    return pop + 0.9 * body


def strike_end(seed):
    r = Rand(seed)
    n = N(0.5)
    t = time(n)
    return breath(r, n, 900 * np.exp(-t / 0.2) + 250, 1.2, env_exp(n, 0.16, 0.01))


def one_point_form(seed):
    """Aura narrowing to a point: a breath that pinches up into a fine hiss."""
    r = Rand(seed)
    n = N(0.6)
    t = time(n)
    b = breath(r, n, 500 * 2 ** (3.0 * smoothstep(t / 0.5)), 1.6 - 1.0 * smoothstep(t / 0.5),
               env_points(n, [(0, 0), (0.4, 1.0), (0.6, 0)]))
    return b


def one_point_contact(seed):
    """All of it on one spot: a sharp, dense crack with a deep body under it."""
    r = Rand(seed)
    n = N(0.5)
    crack = crackle(r, n, lambda tt: 9000 * np.exp(-tt / 0.008), (1500, 10000), 0.0015)
    body = thump(n, 260, 60, 0.08, 0.05, harm=0.6)
    snap = hp(r.white(n), 3000) * env_exp(n, 0.003, 0.0001)
    return 1.1 * crack + body + 0.8 * snap


def current_form(seed):
    """A current of aura set running: a fast rushing stream that passes."""
    r = Rand(seed)
    return whoosh(r, 0.8, 600, 2000, 0.25, 1.4, 1.6, 2.0) + 0.3 * lp(r.brown(N(0.8)), 200) * env_exp(N(0.8), 0.3, 0.05)


def seeker_loop(seed):
    """A seeking shot: a wavering, searching breath-whistle. 2 s."""
    loop, xf = 2.0, 0.25
    n = N(loop + xf)
    r = Rand(seed)
    t = time(n)
    seek = r.loop_smooth(n, 3, 0, 1)
    whistle = block_bp(r.white(n), 900 * 2 ** (1.0 * seek), 0.35) * 0.9
    roar = block_bp(r.white(n), 600, 1.6) * 0.4
    return loopify(whistle + roar + lp(r.brown(n), 220) * 0.4, xf)


def mine_set(seed):
    """Aura pressed into the ground: a soft thud and a settling hush."""
    r = Rand(seed)
    n = N(0.7)
    t = time(n)
    thud = thump(n, 110, 50, 0.09, harm=0.3)
    settle = breath(r, n, 800 * np.exp(-t / 0.2) + 200, 1.3, env_points(n, [(0, 0), (0.03, 0.8), (0.7, 0)]))
    return thud + 0.6 * settle


def mine_loop(seed):
    """An armed mine: a slow sub-breath under the ground. 2.4 s (two pulses)."""
    loop, xf = 2.4, 0.3
    n = N(loop + xf)
    t = time(n)
    r = Rand(seed)
    pulse = 0.3 + 0.7 * np.sin(np.pi * t / 1.2) ** 4
    return loopify(lp(r.brown(n), 140) * pulse + osc(55, n) * 0.35 * pulse + block_bp(r.pink(n), 300, 1.0) * 0.2 * pulse, xf)


def mine_trip(seed):
    """Something stepped close: a sharp intake of air just before it goes."""
    r = Rand(seed)
    n = N(0.35)
    t = time(n)
    return breath(r, n, 600 + 2600 * (t / 0.35) ** 2, 1.2, env_points(n, [(0, 0), (0.3, 1.0), (0.35, 0)]), pink=False)


def beam_open(seed):
    """The ray tearing open: a pressure front and a roar opening up."""
    r = Rand(seed)
    n = N(1.3)
    t = time(n)
    front = air_burst(r, 1.3, 6000, 300, 0.12)
    push = thump(n, 120, 42, 0.25, 0.06, harm=0.5)
    roar = block_bp(r.white(n), 500 + 700 * smoothstep(t / 0.2), 2.0) * env_points(n, [(0, 0), (0.05, 1.0), (0.5, 0.5), (1.3, 0)])
    return verb(front + push + 0.6 * roar, r, 0.15)


def beam_loop(seed):
    """The beam held: a stream of pressure, roaring and churning. 2 s."""
    loop, xf = 2.0, 0.25
    n = N(loop + xf)
    r = Rand(seed)
    churn = r.loop_smooth(n, 9, 0.6, 1.0)
    roar = block_bp(r.white(n), 650 * 2 ** (0.5 * r.loop_smooth(n, 4, -1, 1)), 2.0) * churn
    low = lp(r.brown(n), 160) * 0.9
    hiss = hp(r.white(n), 5000) * 0.08 * churn
    return loopify(roar + low + hiss, xf)


def beam_contact(seed):
    """The beam's end grinding on something: a short sizzle of aura splashing."""
    r = Rand(seed)
    n = N(0.4)
    t = time(n)
    fizz = block_bp(r.white(n), 2600 * np.exp(-t / 0.1) + 700, 1.6) * env_exp(n, 0.12, 0.004)
    spat = crackle(r, n, lambda tt: 400 * np.exp(-tt / 0.1), (800, 4000), 0.004)
    return fizz + 0.7 * spat + 0.4 * thump(n, 140, 80, 0.04)


def beam_end(seed):
    """The ray collapses: the roar drops and pulls back into the palm."""
    r = Rand(seed)
    n = N(0.9)
    t = time(n)
    fall = block_bp(r.white(n), 1600 * np.exp(-t / 0.25) + 180, 1.8) * env_points(n, [(0, 1.0), (0.9, 0)]) ** 2
    return fall + 0.4 * thump(n, 90, 40, 0.15)


def field_throw(seed):
    """A seed of aura lobbed out: a soft rising-falling whoosh."""
    r = Rand(seed)
    return whoosh(r, 0.7, 500, 1300, 0.2, 1.2, 1.5, 2.0)


def field_bloom(seed):
    """A field opening: a wide exhale of pressure over a low thud."""
    r = Rand(seed)
    n = N(1.6)
    t = time(n)
    thud = thump(n, 100, 38, 0.35, 0.08, harm=0.3)
    exhale = block_bp(r.pink(n), 300 + 900 * np.exp(-t / 0.5), 2.2) * env_points(n, [(0, 0), (0.06, 1.0), (0.7, 0.4), (1.6, 0)])
    return verb(thud + exhale, r, 0.2, 1.4)


def field_loop(seed):
    """Inside the field: a low dome slowly breathing. 4 s (two breaths)."""
    loop, xf = 4.0, 0.4
    n = N(loop + xf)
    t = time(n)
    r = Rand(seed)
    breathe = 0.6 + 0.4 * np.sin(np.pi * t / 2.0) ** 2
    dome = block_bp(r.pink(n), 260 * (1 + 0.15 * np.sin(np.pi * t / 2.0)), 1.6) * breathe
    low = lp(r.brown(n), 110) * 0.8
    air = block_bp(r.white(n), 2400, 1.0) * 0.08 * breathe
    return loopify(dome + low + air, xf)


def field_pulse(seed):
    """Someone inside the field: a soft push of the dome."""
    r = Rand(seed)
    n = N(0.7)
    t = time(n)
    return breath(r, n, 600 * np.exp(-t / 0.3) + 200, 1.4, env_points(n, [(0, 0), (0.08, 1.0), (0.7, 0)])) + 0.4 * thump(n, 80, 50, 0.12)


def field_close(seed):
    """The field drawn back in: an inhale that collapses inward."""
    r = Rand(seed)
    n = N(1.0)
    t = time(n)
    inhale = block_bp(r.pink(n), 250 + 1400 * smoothstep(t / 0.8), 1.8) * env_points(n, [(0, 0), (0.75, 1.0), (0.82, 0.2), (1.0, 0)])
    return inhale + 0.5 * thump(n, 110, 60, 0.08) * env_points(n, [(0, 0), (0.78, 0), (0.8, 1), (1, 1)])


def pillar_erupt(seed):
    """A pillar thrusting up out of the ground: rumble, crack, and a column of air."""
    r = Rand(seed)
    n = N(1.4)
    t = time(n)
    rum = lp(r.brown(n), 120, 4) * env_points(n, [(0, 0), (0.05, 1.0), (0.6, 0.5), (1.4, 0)])
    crack = crackle(r, n, lambda tt: 3000 * np.exp(-tt / 0.03), (600, 7000), 0.003)
    boom = thump(n, 110, 34, 0.3, 0.06, harm=0.5)
    col = whoosh(r, 1.4, 300, 1800, 0.18, 1.4)
    return verb(sat(rum + boom, 1.4) + crack + 0.6 * col, r, 0.15)


def bulwark_set(seed):
    """A wide wall setting down: a heavy, slightly hollow settle."""
    r = Rand(seed)
    n = N(1.1)
    t = time(n)
    thud = thump(n, 90, 36, 0.3, 0.07, harm=0.5)
    hollow = reson(r.white(n) * env_exp(n, 0.25, 0.005), 180, 6) * 0.15
    dust = block_bp(r.white(n), 1500, 1.5) * env_exp(n, 0.2, 0.02) * 0.4
    return verb(thud + hollow + dust, r, 0.2, 1.1)


def tether_throw(seed):
    """A line of aura cast out: a soft whip crack and the air behind it."""
    r = Rand(seed)
    n = N(0.6)
    t = time(n)
    crack = hp(r.white(n), 2000) * env_exp(n, 0.005, 0.0002) * 0.9
    whip = osc(1500 * np.exp(-t / 0.04) + 260, n) * env_exp(n, 0.05, 0.001) * 0.25
    air = whoosh(r, 0.6, 2000, 500, 0.05, 1.5)
    return crack + whip + air


def tether_fly(seed):
    """The line paying out: a whirring rope-through-air sound. 1.5 s."""
    loop, xf = 1.5, 0.2
    n = N(loop + xf)
    t = time(n)
    r = Rand(seed)
    whirl = 0.5 + 0.5 * np.sin(2 * np.pi * 12.0 * t) ** 2
    return loopify(block_bp(r.white(n), 1100, 1.2) * whirl + block_bp(r.pink(n), 400, 1.0) * 0.4, xf)


def tether_latch(seed):
    """The head bites and the line goes taut: a grip and a low twang."""
    r = Rand(seed)
    n = N(0.7)
    grip = thump(n, 220, 100, 0.04, harm=0.5) + bp(r.white(n), 800, 4000) * env_exp(n, 0.01, 0.0005) * 0.6
    tw = np.zeros(n)
    mix_at(tw, twang(r, 0.65, 110 * r.u(0.95, 1.05), 1.35, 0.22, 11.0), 0.015)
    return grip + 0.8 * tw


def tether_taut(seed):
    """A line held under strain: a low tension hum with creaks. 3 s."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    hum_f = 140 * (1 + 0.01 * r.loop_smooth(n, 3, -1, 1))
    hum = osc(hum_f, n) * 0.4 + osc(hum_f * 2.01, n) * 0.15
    bow = block_bp(r.white(n), 520, 0.6) * r.loop_smooth(n, 5, 0.4, 1.0)
    creak_env = np.zeros(n)
    for t0 in r.u(0.2, 2.6, 4):
        creak_env += env_points(n, [(0, 0), (t0, 0), (t0 + 0.05, 1), (t0 + 0.3, 0), (n / SR, 0)])
    creak = stick_slip(r, n, 60, ((200, 10), (480, 8), (1100, 6)), 0.3, creak_env) * 0.5
    return loopify(hum + bow * 0.6 + creak, xf)


def tether_yank(seed):
    """Hauling on the line: a heavy pull of air and a jerk."""
    r = Rand(seed)
    n = N(0.7)
    return whoosh(r, 0.7, 300, 900, 0.12, 1.4) + thump(n, 150, 60, 0.08, harm=0.4) + 0.5 * twang(r, 0.7, 90, 1.5, 0.15)


def tether_snap(seed):
    """The line breaks: a hard snap and a fraying whip back."""
    r = Rand(seed)
    n = N(0.8)
    t = time(n)
    snap = hp(r.white(n), 1500) * env_exp(n, 0.006, 0.0001)
    fray = crackle(r, n, lambda tt: 800 * np.exp(-tt / 0.15), (900, 6000), 0.004)
    back = whoosh(r, 0.8, 1800, 300, 0.04, 1.6)
    return 1.2 * snap + 0.8 * fray + 0.7 * back


def tether_slack(seed):
    """The line goes slack and frays to smoke."""
    r = Rand(seed)
    n = N(0.7)
    t = time(n)
    return breath(r, n, 1200 * np.exp(-t / 0.25) + 300, 1.4, env_points(n, [(0, 0), (0.04, 0.8), (0.7, 0)]))


def weapon_form(seed):
    """Aura condensing into a shape in the hand: drawn in and pressed tight."""
    r = Rand(seed)
    n = N(0.8)
    t = time(n)
    draw = block_bp(r.pink(n), 300 * 2 ** (2.2 * smoothstep(t / 0.6)), 1.3) * env_points(n, [(0, 0), (0.6, 1.0), (0.66, 0.2), (0.8, 0)])
    tone = osc(180 * 2 ** (1.0 * smoothstep(t / 0.6)), n) * env_points(n, [(0, 0), (0.6, 0.25), (0.8, 0)])
    return draw + tone


def weapon_set(seed):
    """The shape goes solid: a dense thunk with a faint ring."""
    r = Rand(seed)
    n = N(0.7)
    thunk = thump(n, 230, 120, 0.05, harm=0.6)
    ring = modal(n, [(880, 0.25, 0.25), (1320, 0.2, 0.15), (1990, 0.15, 0.08)], 0.001, r)
    return thunk + ring + bp(r.white(n), 1500, 5000) * env_exp(n, 0.01, 0.0005) * 0.4


def weapon_contact(seed):
    """A conjured weapon landing: dense aura parting on impact."""
    r = Rand(seed)
    n = N(0.5)
    t = time(n)
    hit = thump(n, 240, 90, 0.05, harm=0.5)
    part = block_bp(r.white(n), 3000 * np.exp(-t / 0.06) + 600, 1.5) * env_exp(n, 0.07, 0.001)
    return hit + 0.8 * part


def weapon_loop(seed):
    """A conjured weapon held: a faint dense hum. 3 s."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    hum = osc(110, n) * 0.5 + osc(220.3, n) * 0.2 + osc(331, n) * 0.08
    return loopify(hum * r.loop_smooth(n, 3, 0.7, 1.0) + block_bp(r.pink(n), 500, 1.0) * 0.3, xf)


def weapon_vanish(seed):
    """The weapon falls apart into smoke."""
    r = Rand(seed)
    n = N(0.7)
    t = time(n)
    return block_bp(r.white(n), 2000 * np.exp(-t / 0.2) + 400, 1.6) * env_points(n, [(0, 0), (0.02, 1.0), (0.7, 0)]) \
        + 0.3 * thump(n, 160, 110, 0.04)


def sentinel_form(seed):
    """A construct coalescing out of the aura: a swirl that settles."""
    r = Rand(seed)
    n = N(1.0)
    t = time(n)
    swirl = block_bp(r.pink(n), 500 * 2 ** (0.8 * np.sin(2 * np.pi * 6 * t) * np.exp(-t / 0.4)), 1.2) * env_points(n, [(0, 0), (0.3, 1.0), (1.0, 0)])
    settle = thump(n, 130, 70, 0.12) * env_points(n, [(0, 0), (0.55, 0), (0.57, 1), (1, 1)])
    return swirl + 0.6 * settle


def sentinel_loop(seed):
    """A construct hovering on its own: a breathing, slightly hollow hum. 3 s."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    t = time(n)
    r = Rand(seed)
    breathe = 0.65 + 0.35 * np.sin(np.pi * t / 1.5) ** 2
    hollow = reson(r.pink(n), 240, 8) * 0.5 + reson(r.pink(n), 610, 10) * 0.25
    return loopify((hollow + lp(r.brown(n), 150) * 0.5) * breathe, xf)


def puppet_strings(seed):
    """Finger threads held on a body: thin taut threads shimmering. 3 s."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    out = np.zeros(n)
    for k, f in enumerate((660, 742, 990, 1110)):
        vib = 1 + 0.006 * r.loop_smooth(n, 4 + k, -1, 1)
        out += (osc(f * vib, n) + 0.3 * osc(2.003 * f * vib, n)) * r.loop_smooth(n, 3 + k, 0.2, 1.0) * 0.18
    bow = block_bp(r.white(n), 900, 0.8) * 0.5 * r.loop_smooth(n, 5, 0.3, 1.0)
    return loopify(out + bow, xf)


def rewind_form(seed):
    """Time pulled back: a reversed breath swelling in."""
    r = Rand(seed)
    n = N(0.9)
    t = time(n)
    fwd = block_bp(r.pink(n), 1800 * np.exp(-t / 0.3) + 250, 1.5) * env_exp(n, 0.3, 0.005)
    return fwd[::-1].copy()


def rewind_snap(seed):
    """Back where it was: a reverse whoosh ending in a soft pop."""
    r = Rand(seed)
    n = N(0.6)
    rev = whoosh(r, 0.5, 400, 2200, 0.48, 1.3, 3.0, 1.0)
    out = np.zeros(n)
    mix_at(out, rev, 0)
    mix_at(out, thump(N(0.15), 260, 120, 0.03, harm=0.5) + hp(r.white(N(0.15)), 2500) * env_exp(N(0.15), 0.004), 0.48)
    return out


def vow_break(seed):
    """A broken vow: a deep crack and the aura sucked hollow."""
    r = Rand(seed)
    n = N(2.0)
    t = time(n)
    crack = crackle(r, n, lambda tt: 5000 * np.exp(-tt / 0.02), (400, 6000), 0.004) + hp(r.white(n), 1000) * env_exp(n, 0.01)
    boom = thump(n, 90, 30, 0.5, 0.1, harm=0.4)
    suck = block_bp(r.pink(n), 1200 * np.exp(-t / 0.4) + 120, 2.0) * env_points(n, [(0, 0), (0.1, 0.8), (1.3, 0.3), (2.0, 0)])
    return verb(sat(boom, 1.6) + crack + suck, r, 0.25, 1.6)


# --- Properties -------------------------------------------------------------------

def prop_elastic_form(seed):
    """Rubbery: a stretch creaking up, a little wobble."""
    r = Rand(seed)
    n = N(0.5)
    t = time(n)
    stretch = lp(stick_slip(r, n, 90 + 220 * smoothstep(t / 0.4), ((260, 6), (520, 5)), 0.2,
                            env_points(n, [(0, 0), (0.05, 1.0), (0.4, 0.6), (0.5, 0)])), 2000)
    return stretch + 0.5 * twang(r, 0.5, 150, 1.2, 0.15)[::-1] * env_points(n, [(0, 0), (0.5, 1)])


def prop_elastic_contact(seed):
    """Rubbery: a boing as it stretches round what it hit and snaps back."""
    r = Rand(seed)
    return twang(r, 0.55, r.u(120, 150), 1.8, 0.16, 9.0)


def prop_elastic_loop(seed):
    """Rubber under slow stretch: a soft wobbling groan. 2 s."""
    loop, xf = 2.0, 0.25
    n = N(loop + xf)
    r = Rand(seed)
    f = 95 * (1 + 0.12 * r.loop_smooth(n, 3, -1, 1))
    groan = lp(osc(f, n) + 0.5 * osc(f * 2, n) + 0.25 * osc(f * 3, n), 700)
    return loopify(groan * r.loop_smooth(n, 4, 0.4, 1.0) * 0.6 + bp(r.white(n), 300, 900) * 0.2, xf)


def prop_adhesive_form(seed):
    """Tacky: a wet pull, strands stretching."""
    r = Rand(seed)
    n = N(0.5)
    return wet_pops(r, n, lambda tt: 40 * np.exp(-tt / 0.2)) + 0.6 * peel(r, n, 220, env_points(n, [(0, 0), (0.05, 1.0), (0.5, 0)]))


def prop_adhesive_contact(seed):
    """Tacky: a splat and a sticky peel as it holds on."""
    r = Rand(seed)
    n = N(0.6)
    t = time(n)
    splat = lp(r.white(n), 1200) * env_exp(n, 0.03, 0.001) + thump(n, 180, 90, 0.04)
    return splat + wet_pops(r, n, lambda tt: 60 * np.exp(-tt / 0.15)) + 0.4 * peel(r, n, 300, env_exp(n, 0.15, 0.05))


def prop_adhesive_loop(seed):
    """Tacky strands: slow squelches and pulls. 2.5 s."""
    loop, xf = 2.5, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    pops = wet_pops(r, n, lambda tt: 9.0)
    pull = peel(r, n, 160, r.loop_smooth(n, 3, 0.0, 1.0) ** 2) * 0.4
    return loopify(pops + pull + lp(r.brown(n), 300) * 0.15, xf)


def prop_edged_form(seed):
    """Edged: a thin shing as the edge forms."""
    r = Rand(seed)
    return shing(r, 0.55, r.u(2300, 2600), 0.3, 0.5)


def prop_edged_contact(seed):
    """Edged: a slice and a thin ring."""
    r = Rand(seed)
    n = N(0.55)
    t = time(n)
    slice_ = block_bp(r.white(n), 6000 * np.exp(-t / 0.03) + 2000, 1.0) * env_exp(n, 0.04, 0.0005)
    return slice_ + 0.7 * shing(r, 0.55, r.u(2700, 3200), 0.22, 0.2)


def prop_edged_loop(seed):
    """Edged: a faint high singing, like a wetted rim. 2 s."""
    loop, xf = 2.0, 0.25
    n = N(loop + xf)
    r = Rand(seed)
    sing = sum(osc(f * (1 + 0.002 * r.loop_smooth(n, 3, -1, 1)), n) * a for f, a in ((2480, 1.0), (3646, 0.4), (5183, 0.15)))
    return loopify(sing * r.loop_smooth(n, 4, 0.5, 1.0) * 0.3 + block_bp(r.white(n), 6000, 0.8) * 0.1, xf)


def prop_electric_form(seed):
    r = Rand(seed)
    return zap(r, 0.4, 700, 0.1, 0.2)


def prop_electric_contact(seed):
    r = Rand(seed)
    return zap(r, 0.4, 1400, 0.05, 0.35)


def prop_electric_loop(seed):
    """Electric: a restless crackle bed. 2 s."""
    loop, xf = 2.0, 0.2
    n = N(loop + xf)
    r = Rand(seed)
    dens = r.loop_smooth(n, 6, 0.1, 1.0)
    cr = crackle(r, n, lambda tt: 300 * np.interp(tt, time(n), dens), (1500, 9000), 0.002)
    buzz = bp(sum(osc(95 * k, n, r.u(0, 6)) / k for k in range(1, 7)), 300, 2500) * dens * 0.12
    return loopify(cr + buzz, xf)


def prop_heavy_form(seed):
    """Heavy: a low groan of weight settling into the aura."""
    r = Rand(seed)
    n = N(0.7)
    t = time(n)
    groan = sat(osc(42 + 8 * np.exp(-t / 0.2), n) * env_points(n, [(0, 0), (0.15, 1.0), (0.7, 0)]), 1.5)
    return groan + 0.5 * lp(r.brown(n), 150) * env_exp(n, 0.3, 0.05)


def prop_heavy_contact(seed):
    """Heavy: a deep thud and a sub drop."""
    r = Rand(seed)
    n = N(0.9)
    thud = sat(thump(n, 100, 32, 0.35, 0.06, harm=0.5) * 1.3, 1.5)
    dirt = block_bp(r.white(n), 900, 1.5) * env_exp(n, 0.06, 0.002) * 0.4
    return thud + dirt


def prop_heavy_loop(seed):
    """Heavy: a low rumble. 2.5 s."""
    loop, xf = 2.5, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    return loopify(lp(r.brown(n), 90, 4) * r.loop_smooth(n, 5, 0.5, 1.0) + osc(38, n) * 0.25, xf)


def prop_mist_form(seed):
    """Mist: an airy hiss, barely there."""
    r = Rand(seed)
    n = N(0.6)
    return hp(r.white(n), 3500) * env_points(n, [(0, 0), (0.2, 1.0), (0.6, 0)]) * (0.7 + 0.3 * r.smooth(n, 20, 0, 1))


def prop_mist_contact(seed):
    """Mist: a soft puff of nothing much."""
    r = Rand(seed)
    n = N(0.4)
    t = time(n)
    return block_bp(r.white(n), 4000 * np.exp(-t / 0.15) + 1500, 1.4) * env_points(n, [(0, 0), (0.03, 1.0), (0.4, 0)])


def prop_mist_loop(seed):
    """Mist: a faint airy hiss. 2.5 s."""
    loop, xf = 2.5, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    return loopify(hp(r.white(n), 3000) * r.loop_smooth(n, 4, 0.5, 1.0) + block_bp(r.pink(n), 1500, 1.5) * 0.4, xf)


# --- Effects -------------------------------------------------------------------------

def heal_on(seed):
    """A warm swell: breath rising under a soft open chord."""
    r = Rand(seed)
    n = N(1.4)
    t = time(n)
    e = env_points(n, [(0, 0), (0.35, 1.0), (1.4, 0)])
    chord = sum(osc(f * (1 + 0.003 * np.sin(2 * np.pi * 4.5 * t + i)), n, r.u(0, 6)) * a
                for i, (f, a) in enumerate(((196, 1.0), (294, 0.7), (392, 0.5), (587, 0.25))))
    warm = breath(r, n, 700 + 300 * smoothstep(t / 0.4), 1.6) * 0.8
    return verb((0.35 * lp(chord, 1500) + warm) * e, r, 0.25, 1.4)


def heal_tick(seed):
    r = Rand(seed)
    n = N(0.6)
    t = time(n)
    e = env_points(n, [(0, 0), (0.15, 1.0), (0.6, 0)])
    return (0.3 * (osc(392, n) + 0.6 * osc(588, n)) + breath(r, n, 900, 1.4)) * e


def shield_on(seed):
    """A glassy layer forming: shimmering partials rising out of a breath."""
    r = Rand(seed)
    n = N(1.0)
    t = time(n)
    glass = sum(osc(f, n, r.u(0, 6)) * a * env_points(n, [(0, 0), (0.08 + 0.04 * i, 1.0), (1.0, 0)])
                for i, (f, a) in enumerate(((1180, 1.0), (1793, 0.6), (2620, 0.35), (3890, 0.2))))
    swell = breath(r, n, 600 + 1800 * smoothstep(t / 0.15), 1.4, env_points(n, [(0, 0), (0.12, 1.0), (0.5, 0)]))
    return verb(0.3 * glass + swell, r, 0.2)


def shield_hum(seed):
    """A hardened layer held: a soft glassy hum. 3 s."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    hum = sum(osc(f * (1 + 0.002 * r.loop_smooth(n, 2, -1, 1)), n) * a * r.loop_smooth(n, 3 + i, 0.5, 1.0)
              for i, (f, a) in enumerate(((590, 1.0), (885, 0.5), (1312, 0.3), (1960, 0.12))))
    return loopify(0.3 * hum + block_bp(r.pink(n), 1200, 1.2) * 0.3, xf)


def shield_hit(seed):
    """A blow on the hardened layer: a glassy tick."""
    r = Rand(seed)
    n = N(0.5)
    return modal(n, [(1450, 0.12, 1.0), (2210, 0.09, 0.6), (3320, 0.06, 0.35)], 0.0005, r) * 0.6 \
        + thump(n, 300, 160, 0.02) * 0.5


def shield_off(seed):
    """The layer melts back: partials sagging into a hiss."""
    r = Rand(seed)
    n = N(0.8)
    t = time(n)
    sag = 1 - 0.12 * smoothstep(t / 0.6)
    glass = sum(osc(f * sag, n) * a for f, a in ((1180, 1.0), (1793, 0.5)))
    return (0.25 * glass + breath(r, n, 2500, 1.2)) * env_points(n, [(0, 1.0), (0.8, 0)]) ** 2


def knock_burst(seed):
    """Thrown: a blast of pressure punching the body away."""
    r = Rand(seed)
    n = N(0.8)
    return air_burst(r, 0.8, 4000, 200, 0.12) + thump(n, 130, 45, 0.15, harm=0.4) + 0.6 * whoosh(r, 0.8, 1500, 300, 0.05, 1.6)


def pull_draw(seed):
    """Drawn in: a reversed rush ending in a soft catch."""
    r = Rand(seed)
    n = N(0.7)
    rev = whoosh(r, 0.6, 400, 1800, 0.58, 1.4, 2.5, 1.0)
    out = np.zeros(n)
    mix_at(out, rev, 0)
    mix_at(out, thump(N(0.12), 160, 90, 0.03), 0.58, 0.8)
    return out


def compel_on(seed):
    """Compelled: a low tug on the body, a string plucked downward."""
    r = Rand(seed)
    n = N(0.8)
    return twang(r, 0.8, 75, 1.4, 0.3, 4.0) + breath(r, n, 400, 1.0, env_exp(n, 0.2, 0.01)) * 0.6


def compel_tug(seed):
    """Steered: a slow, pulsing tug. 2 s (two tugs)."""
    loop, xf = 2.0, 0.25
    n = N(loop + xf)
    t = time(n)
    r = Rand(seed)
    tug = np.sin(np.pi * t / 1.0) ** 6
    return loopify(osc(70, n) * tug * 0.5 + block_bp(r.pink(n), 350, 1.0) * (0.3 + 0.7 * tug) * 0.5, xf)


def mark_on(seed):
    """Marked: a tiny, private chime."""
    r = Rand(seed)
    n = N(0.9)
    return modal(n, [(2637, 0.35, 1.0), (3951, 0.25, 0.5), (5274, 0.15, 0.25)], 0.002, r) * 0.5 \
        + hp(r.white(n), 5000) * env_exp(n, 0.05, 0.005) * 0.3


def mark_chime(seed):
    """A mark seen under Gyo: sparse soft chimes over a shimmer. 4 s."""
    loop, xf = 4.0, 0.4
    n = N(loop + xf)
    r = Rand(seed)
    out = np.zeros(n)
    for t0 in (0.3, 1.5, 2.4, 3.4):
        f = r.u(2400, 3300)
        mix_at(out, modal(N(0.9), [(f, 0.3, 1.0), (f * 1.5, 0.2, 0.4)], 0.003, r) * r.u(0.4, 0.8), t0)
    shimmer = hp(r.white(n), 6000) * r.loop_smooth(n, 3, 0.2, 0.6) * 0.15
    return loopify(out * 0.5 + shimmer, xf)


def bind_on(seed):
    """Bound: strands whipping round and creaking tight."""
    r = Rand(seed)
    n = N(0.9)
    t = time(n)
    wrap = whoosh(r, 0.9, 800, 2200, 0.2, 1.0) * 0.7
    tight = stick_slip(r, n, 30 + 120 * smoothstep(t / 0.5), ((200, 10), (450, 9), (1000, 7)), 0.3,
                       env_points(n, [(0, 0), (0.15, 0.3), (0.45, 1.0), (0.9, 0)]))
    return wrap + tight


def bind_creak(seed):
    """Held bound: strands creaking under strain. 3 s."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    strain = r.loop_smooth(n, 4, 0.2, 1.0) ** 2
    creak = stick_slip(r, n, 45 + 40 * strain, ((180, 10), (410, 9), (930, 7)), 0.35, strain)
    return loopify(creak + lp(r.brown(n), 200) * 0.2, xf)


def bind_off(seed):
    """The strands fray and let go."""
    r = Rand(seed)
    n = N(0.7)
    t = time(n)
    fray = crackle(r, n, lambda tt: 300 * np.exp(-tt / 0.2), (700, 4000), 0.005)
    return fray + breath(r, n, 1000 * np.exp(-t / 0.3) + 250, 1.4, env_exp(n, 0.25, 0.01)) * 0.7


def seal_on(seed):
    """Sealed: a thud, and the air goes dead (a hush sucked to silence)."""
    r = Rand(seed)
    n = N(1.2)
    t = time(n)
    thud = thump(n, 85, 34, 0.22, 0.05, harm=0.4)
    hush = block_lp(r.pink(n), 3500 * np.exp(-t / 0.18) + 80) * env_points(n, [(0, 0), (0.03, 1.0), (0.5, 0.15), (0.62, 0)])
    return sat(thud, 1.4) + 0.8 * hush


def seal_hush(seed):
    """Nodes held shut: a muffled pressure, as if in cotton. 3 s."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    return loopify(lp(r.brown(n), 160, 4) * r.loop_smooth(n, 2, 0.6, 1.0) + lp(r.pink(n), 500) * 0.15, xf)


def seal_off(seed):
    """The seal lifts: a pop and the aura breathing out again."""
    r = Rand(seed)
    n = N(0.8)
    t = time(n)
    pop = thump(n, 240, 130, 0.025, harm=0.5) + hp(r.white(n), 2000) * env_exp(n, 0.004)
    out_ = breath(r, n, 300 + 1500 * smoothstep(t / 0.3), 1.5, env_points(n, [(0, 0), (0.05, 1.0), (0.8, 0)]))
    return pop + out_


def slow_on(seed):
    """Slowed: a smear of air dragged downward."""
    r = Rand(seed)
    n = N(1.0)
    t = time(n)
    smear = block_bp(r.pink(n), 1600 * 2 ** (-2.5 * smoothstep(t / 0.8)), 1.4) * env_points(n, [(0, 0), (0.08, 1.0), (1.0, 0)])
    groan = osc(80 * 2 ** (-0.6 * smoothstep(t / 0.8)), n) * env_points(n, [(0, 0), (0.1, 0.4), (1.0, 0)])
    return smear + groan


def slow_drag(seed):
    """Dragging: a thick, syrupy low swirl. 3 s."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    return loopify(block_bp(r.pink(n), 220 * 2 ** (0.3 * r.loop_smooth(n, 2, -1, 1)), 1.2) * r.loop_smooth(n, 3, 0.5, 1.0)
                   + lp(r.brown(n), 120) * 0.5, xf)


def stun_on(seed):
    """Stunned: a sharp ringing jolt."""
    r = Rand(seed)
    n = N(1.1)
    ring = (osc(3100, n) + 0.8 * osc(3170, n) + 0.3 * osc(4420, n)) * env_exp(n, 0.35, 0.002)
    knock = thump(n, 200, 90, 0.04, harm=0.5) + hp(r.white(n), 2500) * env_exp(n, 0.005)
    return 0.3 * ring + knock


def stun_ring(seed):
    """Reeling: a thin, beating whine. 2 s."""
    loop, xf = 2.0, 0.2
    n = N(loop + xf)
    r = Rand(seed)
    # 3000 and 3004 Hz beat at 4 Hz: whole cycles in the loop.
    return loopify((osc(3000, n) + 0.8 * osc(3004, n)) * 0.25 + hp(r.white(n), 7000) * 0.03, xf)


def drain_on(seed):
    """Drained: a siphon catching, aura sucked out."""
    r = Rand(seed)
    n = N(0.8)
    t = time(n)
    suck = block_bp(r.pink(n), 300 * 2 ** (2.0 * smoothstep(t / 0.6)), 1.2) * env_points(n, [(0, 0), (0.5, 1.0), (0.8, 0.2)])
    gulp = thump(n, 90, 160, 0.06) * 0.5
    return suck + gulp


def drain_siphon(seed):
    """Aura flowing out: a gulping, rising siphon. 2 s (four gulps)."""
    loop, xf = 2.0, 0.25
    n = N(loop + xf)
    t = time(n)
    r = Rand(seed)
    gulp = np.sin(np.pi * t / 0.5) ** 2
    flow = block_bp(r.pink(n), 400 * 2 ** (1.2 * (t % 0.5) / 0.5), 1.0) * (0.4 + 0.6 * gulp)
    return loopify(flow + lp(r.brown(n), 180) * 0.3 * gulp, xf)


def drain_off(seed):
    r = Rand(seed)
    n = N(0.6)
    t = time(n)
    return block_bp(r.pink(n), 900 * np.exp(-t / 0.2) + 200, 1.2) * env_exp(n, 0.2, 0.01)


def swap(seed):
    """Places traded: a reversed whoosh into a pop, and air rushing in behind."""
    r = Rand(seed)
    n = N(1.0)
    out = np.zeros(n)
    mix_at(out, whoosh(r, 0.35, 500, 2600, 0.34, 1.2, 3.0, 1.0), 0)
    pop = thump(N(0.25), 320, 110, 0.04, harm=0.6) + hp(r.white(N(0.25)), 2000) * env_exp(N(0.25), 0.005)
    mix_at(out, pop, 0.34)
    mix_at(out, breath(r, N(0.6), 1200, 1.6, env_exp(N(0.6), 0.2, 0.01)), 0.36, 0.6)
    return verb(out, r, 0.15)


def reveal_on(seed):
    """Revealed: a shimmering bloom of fine glints spreading out."""
    r = Rand(seed)
    n = N(1.6)
    t = time(n)
    out = np.zeros(n)
    for _ in range(18):
        f = r.u(1800, 5200)
        mix_at(out, osc(f, N(0.5), r.u(0, 6)) * env_exp(N(0.5), 0.15, 0.01) * r.u(0.2, 0.6), r.u(0.0, 0.7) ** 1.5)
    bloom = breath(r, n, 1200 + 2500 * smoothstep(t / 0.5), 1.4, env_points(n, [(0, 0), (0.2, 1.0), (1.6, 0)]))
    return verb(0.25 * out + bloom * 0.7, r, 0.3, 1.5)


# --- Round 3 parts ------------------------------------------------------------------

def relay_send(seed):
    """Relay Burst sent: the palm snaps open and a bright point leaves it,
    a short whip of air with a needle of a spark at its head."""
    r = Rand(seed)
    n = N(0.5)
    t = time(n)
    snap = thump(n, 220, 120, 0.035, harm=0.5) * 0.7
    whip = block_bp(r.white(n), 1500 + 5000 * smoothstep(t / 0.12), 1.0) * env_points(n, [(0, 0), (0.03, 1.0), (0.12, 0.5), (0.5, 0)])
    tick = crackle(r, n, lambda tt: 500 * np.exp(-tt / 0.05), (2500, 9000), 0.0015) * 0.6
    return snap + 0.8 * whip + tick


def relay_spark(seed):
    """A spark running down the thread: a fizzing fuse of breath with a thin
    whistle riding it. 1.5 s (each spark lasts well under that)."""
    loop, xf = 1.5, 0.2
    n = N(loop + xf)
    t = time(n)
    r = Rand(seed)
    fizz = crackle(r, n, lambda tt: 380 + 0 * tt, (2500, 8500), 0.0012) * 0.5
    hiss = block_bp(r.white(n), 4200 * 2 ** (0.2 * r.loop_smooth(n, 5, -1, 1)), 0.8) * 0.5
    whistle = osc(1850 * (1 + 0.01 * np.sin(2 * np.pi * 9 * t)), n) * 0.06
    return loopify(fizz + hiss + whistle, xf)


def relay_burst(seed):
    """The spark bursts at the mark: a ring of smoke blown out from the body,
    a bright pop at its heart and a low push of air."""
    r = Rand(seed)
    n = N(0.75)
    t = time(n)
    pop = thump(n, 260, 70, 0.06, harm=0.5) + hp(r.white(n), 3000) * env_exp(n, 0.006, 0.0002) * 0.8
    ring = air_burst(r, 0.75, 3500, 500, 0.16) * 0.9
    sparkle = crackle(r, n, lambda tt: 600 * np.exp(-tt / 0.06), (2500, 9000), 0.0015) * 0.4
    return verb(pop + ring + sparkle, r, 0.15, 0.8)


def relay_fizzle(seed):
    """Nothing marked in reach: a flicker in the palm, gone."""
    r = Rand(seed)
    n = N(0.35)
    t = time(n)
    return crackle(r, n, lambda tt: 200 * np.exp(-tt / 0.08), (2000, 7000), 0.0015) * 0.5 \
        + breath(r, n, 2000 * np.exp(-t / 0.1) + 500, 1.2, env_exp(n, 0.08, 0.003)) * 0.6


def echo_return(seed):
    """An echo answering: the aura remembers. A breath swelling backward into
    a soft, hollow tap, as if heard down a long corridor."""
    r = Rand(seed)
    n = N(0.8)
    t = time(n)
    swell = breath(r, n, 500 + 1400 * smoothstep(t / 0.5), 1.4, env_points(n, [(0, 0), (0.42, 1.0), (0.46, 0.15), (0.8, 0)]))
    tap = thump(n, 180, 120, 0.05, harm=0.3) * env_points(n, [(0, 0), (0.43, 0), (0.44, 1), (0.8, 1)])
    hollow = reson(tap, 520, 8) * 0.5 + reson(tap, 1170, 10) * 0.25
    out = 0.8 * swell + 0.5 * tap + hollow
    return verb(out, r, 0.35, 1.4, 3500)


def pact_on(seed):
    """A covenant sworn: a cord drawn about the chest and knotted. A low
    rising string-hum, a creak of the knot pulling tight and a soft, grave tone."""
    r = Rand(seed)
    n = N(1.2)
    t = time(n)
    draw = breath(r, n, 400 + 900 * smoothstep(t / 0.4), 1.2, env_points(n, [(0, 0), (0.3, 1.0), (0.5, 0.3), (1.2, 0)])) * 0.6
    knot = stick_slip(r, n, 60 + 160 * smoothstep((t - 0.3) / 0.2), ((210, 10), (470, 9), (980, 7)), 0.3,
                      env_points(n, [(0, 0), (0.3, 0), (0.42, 1.0), (0.55, 0)]))
    tone = modal(n, [(196, 0.9, 1.0), (294, 0.7, 0.4), (392, 0.5, 0.2)], 0.02, r) * env_points(n, [(0, 0), (0.45, 0), (0.47, 1), (1.2, 1)]) * 0.4
    return verb(draw + knot + tone, r, 0.2, 1.2)


def pact_cord(seed):
    """A covenant holding: a faint taut cord at the chest, thrumming slowly
    like a held pulse. 3 s (period 1 s)."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    t = time(n)
    r = Rand(seed)
    beat = np.exp(-((t % 1.0) / 0.12)) + 0.5 * np.exp(-(((t - 0.25) % 1.0) / 0.12))
    thrum = lp(osc(98 * (1 + 0.004 * r.loop_smooth(n, 3, -1, 1)), n) + 0.4 * osc(196.5, n), 600) * (0.25 + 0.6 * beat)
    air = block_bp(r.pink(n), 700, 1.0) * 0.15 * r.loop_smooth(n, 3, 0.4, 1.0)
    return loopify(0.6 * thrum + air, xf)


def pact_break(seed):
    """The covenant broken: the cord cracks and lashes back on the oath-breaker,
    a descending whip, a heavy blow of aura and a sour ring."""
    r = Rand(seed)
    n = N(1.1)
    t = time(n)
    crack = hp(r.white(n), 1800) * env_exp(n, 0.008, 0.0002) * 1.2
    lash = whoosh(r, 0.4, 3000, 500, 0.12, 1.0, 1.5, 2.0) * 0.8
    blow = np.zeros(n)
    mix_at(blow, thump(N(0.6), 120, 45, 0.18, harm=0.4), 0.14)
    sour = modal(n, [(311, 0.6, 1.0), (329, 0.6, 0.8), (466, 0.4, 0.4)], 0.003, r) * env_points(n, [(0, 0), (0.14, 0), (0.15, 1), (1.1, 1)]) * 0.35
    return verb(crack + np.pad(lash, (0, max(0, n - len(lash))))[:n] + blow + sour, r, 0.2, 1.1)


def pact_off(seed):
    """A covenant lapsing: the cord loosens and unravels into breath."""
    r = Rand(seed)
    n = N(0.8)
    t = time(n)
    fray = crackle(r, n, lambda tt: 150 * np.exp(-tt / 0.25), (500, 2500), 0.006) * 0.6
    return fray + breath(r, n, 700 * np.exp(-t / 0.4) + 220, 1.3, env_exp(n, 0.3, 0.02)) * 0.7


def _thorn_clicks(r, n, times, lo=2500, hi=5000, dur=0.006):
    out = np.zeros(n)
    for t0 in times:
        L = N(dur * r.u(0.7, 1.4))
        click = modal(L, [(r.u(lo, hi), dur * 2, 1.0), (r.u(lo, hi) * 1.6, dur, 0.5)], 0.0002, r) \
            + hp(r.white(L), 3000) * env_exp(L, dur * 0.4, 0.0001)
        mix_at(out, click * r.u(0.4, 1.0), t0)
    return out


def prop_barbed_form(seed):
    """Barbed: hooks unfolding from the aura, a quick prickling ratchet."""
    r = Rand(seed)
    n = N(0.45)
    times = np.sort(0.02 + 0.25 * r.u(0, 1, 9) ** 1.3)
    rasp = block_bp(r.white(n), 3200, 1.0) * env_points(n, [(0, 0), (0.05, 0.4), (0.3, 0.3), (0.45, 0)]) * 0.3
    return _thorn_clicks(r, n, times) + rasp


def prop_barbed_contact(seed):
    """Barbed: hooks catching in: a snag that tears a little, then holds."""
    r = Rand(seed)
    n = N(0.5)
    t = time(n)
    snag = stick_slip(r, n, 900 * np.exp(-t / 0.05) + 60, ((900, 6), (1900, 5), (3400, 4)), 0.5, env_exp(n, 0.07, 0.001))
    tear = block_bp(r.white(n), 2500 * np.exp(-t / 0.08) + 800, 1.2) * env_exp(n, 0.05, 0.001) * 0.6
    return lp(snag, 6000) + tear + _thorn_clicks(r, n, [0.0, 0.012, 0.03], 3000, 6000) * 0.6


def prop_barbed_loop(seed):
    """Barbed: a dry, restless prickle of thorns flexing. 2 s."""
    loop, xf = 2.0, 0.2
    n = N(loop + xf)
    r = Rand(seed)
    dens = r.loop_smooth(n, 4, 0.2, 1.0)
    pr = crackle(r, n, lambda tt: 70 * np.interp(tt, time(n), dens), (2500, 6500), 0.004)
    rustle = block_bp(r.white(n), 3000, 1.2) * dens * 0.08
    return loopify(pr + rustle, xf)


def barb_sting(seed):
    """A hook left in the wound stings: a small sharp prick and a hiss of aura bleeding off."""
    r = Rand(seed)
    n = N(0.4)
    t = time(n)
    prick = _thorn_clicks(r, n, [0.0], 3500, 5500, 0.008)
    hiss = breath(r, n, 2400 * np.exp(-t / 0.15) + 900, 1.0, env_exp(n, 0.12, 0.004)) * 0.5
    return prick + hiss


def barb_seep(seed):
    """Hooks in a body: a faint seep of aura bleeding off them. 3 s."""
    loop, xf = 3.0, 0.3
    n = N(loop + xf)
    r = Rand(seed)
    seep = block_bp(r.pink(n), 1600 * 2 ** (0.4 * r.loop_smooth(n, 4, -1, 1)), 1.0) * r.loop_smooth(n, 5, 0.3, 1.0)
    ticks = crackle(r, n, lambda tt: 8 + 0 * tt, (2500, 6000), 0.003) * 0.4
    return loopify(seep * 0.5 + ticks, xf)


# --- The list -----------------------------------------------------------------------

# (folder, name, fn, kind, loudness dB, variants). Loudness: loudest 100 ms
# for one-shots, overall RMS for loops.
SOUNDS = [
    # trigger / shared
    ("hatsu", "charge_in", charge_in, "shot", -18, 1),
    ("hatsu/loops", "charge_loop", charge_loop, "loop", -22, 1),
    ("hatsu", "armed_set", armed_set, "shot", -18, 1),
    ("hatsu/loops", "armed_loop", armed_loop, "loop", -24, 1),
    ("hatsu", "form_generic", form_generic, "shot", -17, 2),
    ("hatsu", "contact_generic", contact_generic, "shot", -14, 2),
    ("hatsu", "end_generic", end_generic, "shot", -18, 1),
    ("hatsu", "vow_break", vow_break, "shot", -11, 1),
    # carriers
    ("hatsu", "body_form", body_form, "shot", -15, 1),
    ("hatsu", "body_pulse", body_pulse, "shot", -13, 2),
    ("hatsu", "strike_form", strike_form, "shot", -16, 1),
    ("hatsu", "strike_contact", strike_contact, "shot", -13, 2),
    ("hatsu", "strike_end", strike_end, "shot", -19, 1),
    ("hatsu", "one_point_form", one_point_form, "shot", -17, 1),
    ("hatsu", "one_point_contact", one_point_contact, "shot", -12, 2),
    ("hatsu", "current_form", current_form, "shot", -16, 1),
    ("hatsu/loops", "seeker_loop", seeker_loop, "loop", -20, 1),
    ("hatsu", "mine_set", mine_set, "shot", -15, 1),
    ("hatsu/loops", "mine_loop", mine_loop, "loop", -24, 1),
    ("hatsu", "mine_trip", mine_trip, "shot", -15, 1),
    ("hatsu", "beam_open", beam_open, "shot", -11, 2),
    ("hatsu/loops", "beam_loop", beam_loop, "loop", -18, 1),
    ("hatsu", "beam_contact", beam_contact, "shot", -15, 2),
    ("hatsu", "beam_end", beam_end, "shot", -15, 1),
    ("hatsu", "field_throw", field_throw, "shot", -16, 1),
    ("hatsu", "field_bloom", field_bloom, "shot", -12, 1),
    ("hatsu/loops", "field_loop", field_loop, "loop", -22, 1),
    ("hatsu", "field_pulse", field_pulse, "shot", -18, 2),
    ("hatsu", "field_close", field_close, "shot", -15, 1),
    ("hatsu", "pillar_erupt", pillar_erupt, "shot", -11, 1),
    ("hatsu", "bulwark_set", bulwark_set, "shot", -12, 1),
    ("hatsu", "tether_throw", tether_throw, "shot", -14, 1),
    ("hatsu/loops", "tether_fly", tether_fly, "loop", -21, 1),
    ("hatsu", "tether_latch", tether_latch, "shot", -13, 2),
    ("hatsu/loops", "tether_taut", tether_taut, "loop", -22, 1),
    ("hatsu", "tether_yank", tether_yank, "shot", -13, 1),
    ("hatsu", "tether_snap", tether_snap, "shot", -12, 1),
    ("hatsu", "tether_slack", tether_slack, "shot", -19, 1),
    ("hatsu", "weapon_form", weapon_form, "shot", -16, 1),
    ("hatsu", "weapon_set", weapon_set, "shot", -14, 1),
    ("hatsu", "weapon_contact", weapon_contact, "shot", -13, 2),
    ("hatsu/loops", "weapon_loop", weapon_loop, "loop", -26, 1),
    ("hatsu", "weapon_vanish", weapon_vanish, "shot", -16, 1),
    ("hatsu", "sentinel_form", sentinel_form, "shot", -15, 1),
    ("hatsu/loops", "sentinel_loop", sentinel_loop, "loop", -23, 1),
    ("hatsu/loops", "puppet_strings", puppet_strings, "loop", -24, 1),
    ("hatsu", "rewind_form", rewind_form, "shot", -15, 1),
    ("hatsu", "rewind_snap", rewind_snap, "shot", -13, 1),
    # properties
    ("hatsu", "prop_elastic_form", prop_elastic_form, "shot", -18, 1),
    ("hatsu", "prop_elastic_contact", prop_elastic_contact, "shot", -15, 2),
    ("hatsu/loops", "prop_elastic_loop", prop_elastic_loop, "loop", -26, 1),
    ("hatsu", "prop_adhesive_form", prop_adhesive_form, "shot", -18, 1),
    ("hatsu", "prop_adhesive_contact", prop_adhesive_contact, "shot", -15, 2),
    ("hatsu/loops", "prop_adhesive_loop", prop_adhesive_loop, "loop", -26, 1),
    ("hatsu", "prop_edged_form", prop_edged_form, "shot", -19, 1),
    ("hatsu", "prop_edged_contact", prop_edged_contact, "shot", -15, 2),
    ("hatsu/loops", "prop_edged_loop", prop_edged_loop, "loop", -30, 1),
    ("hatsu", "prop_electric_form", prop_electric_form, "shot", -17, 1),
    ("hatsu", "prop_electric_contact", prop_electric_contact, "shot", -14, 2),
    ("hatsu/loops", "prop_electric_loop", prop_electric_loop, "loop", -26, 1),
    ("hatsu", "prop_heavy_form", prop_heavy_form, "shot", -16, 1),
    ("hatsu", "prop_heavy_contact", prop_heavy_contact, "shot", -12, 2),
    ("hatsu/loops", "prop_heavy_loop", prop_heavy_loop, "loop", -24, 1),
    ("hatsu", "prop_mist_form", prop_mist_form, "shot", -24, 1),
    ("hatsu", "prop_mist_contact", prop_mist_contact, "shot", -22, 1),
    ("hatsu/loops", "prop_mist_loop", prop_mist_loop, "loop", -30, 1),
    # effects
    ("hatsu", "heal_on", heal_on, "shot", -15, 1),
    ("hatsu", "heal_tick", heal_tick, "shot", -20, 1),
    ("hatsu", "shield_on", shield_on, "shot", -15, 1),
    ("hatsu/loops", "shield_hum", shield_hum, "loop", -27, 1),
    ("hatsu", "shield_hit", shield_hit, "shot", -16, 2),
    ("hatsu", "shield_off", shield_off, "shot", -18, 1),
    ("hatsu", "knock_burst", knock_burst, "shot", -12, 2),
    ("hatsu", "pull_draw", pull_draw, "shot", -14, 1),
    ("hatsu", "compel_on", compel_on, "shot", -15, 1),
    ("hatsu/loops", "compel_tug", compel_tug, "loop", -26, 1),
    ("hatsu", "mark_on", mark_on, "shot", -21, 1),
    ("hatsu/loops", "mark_chime", mark_chime, "loop", -28, 1),
    ("hatsu", "bind_on", bind_on, "shot", -14, 1),
    ("hatsu/loops", "bind_creak", bind_creak, "loop", -25, 1),
    ("hatsu", "bind_off", bind_off, "shot", -18, 1),
    ("hatsu", "seal_on", seal_on, "shot", -12, 1),
    ("hatsu/loops", "seal_hush", seal_hush, "loop", -28, 1),
    ("hatsu", "seal_off", seal_off, "shot", -16, 1),
    ("hatsu", "slow_on", slow_on, "shot", -15, 1),
    ("hatsu/loops", "slow_drag", slow_drag, "loop", -26, 1),
    ("hatsu", "stun_on", stun_on, "shot", -14, 1),
    ("hatsu/loops", "stun_ring", stun_ring, "loop", -30, 1),
    ("hatsu", "drain_on", drain_on, "shot", -15, 1),
    ("hatsu/loops", "drain_siphon", drain_siphon, "loop", -24, 1),
    ("hatsu", "drain_off", drain_off, "shot", -19, 1),
    ("hatsu", "swap", swap, "shot", -12, 2),
    ("hatsu", "reveal_on", reveal_on, "shot", -15, 1),
    # round 3: Relay Burst, echo, Covenant, Barbed
    ("hatsu", "relay_send", relay_send, "shot", -15, 2),
    ("hatsu/loops", "relay_spark", relay_spark, "loop", -26, 1),
    ("hatsu", "relay_burst", relay_burst, "shot", -12, 2),
    ("hatsu", "relay_fizzle", relay_fizzle, "shot", -21, 1),
    ("hatsu", "echo_return", echo_return, "shot", -19, 1),
    ("hatsu", "pact_on", pact_on, "shot", -15, 1),
    ("hatsu/loops", "pact_cord", pact_cord, "loop", -29, 1),
    ("hatsu", "pact_break", pact_break, "shot", -11, 1),
    ("hatsu", "pact_off", pact_off, "shot", -19, 1),
    ("hatsu", "prop_barbed_form", prop_barbed_form, "shot", -19, 2),
    ("hatsu", "prop_barbed_contact", prop_barbed_contact, "shot", -16, 2),
    ("hatsu/loops", "prop_barbed_loop", prop_barbed_loop, "loop", -27, 1),
    ("hatsu", "barb_sting", barb_sting, "shot", -20, 3),
    ("hatsu/loops", "barb_seep", barb_seep, "loop", -30, 1),
]


# --- Levels and output -------------------------------------------------------------

def short_rms_db(x, win=0.1):
    p = np.convolve(x ** 2, np.ones(N(win)) / N(win), mode="valid") if len(x) > N(win) else np.array([np.mean(x ** 2)])
    return 10 * np.log10(np.max(p) + 1e-12)


def rms_db(x):
    return 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-12)


def peak_db(x):
    return 20 * np.log10(np.max(np.abs(x)) + 1e-12)


def limit(x, ceiling_db=-1.0):
    c = 10 ** (ceiling_db / 20)
    if np.max(np.abs(x)) <= c:
        return x
    k = 0.7 * c
    return np.where(np.abs(x) <= k, x, np.sign(x) * (k + (c - k) * np.tanh((np.abs(x) - k) / (c - k))))


def normalize(x, loud_db, loop):
    x = x - (np.mean(x) if loop else 0)
    cur = rms_db(x) if loop else short_rms_db(x)
    return limit(x * 10 ** ((loud_db - cur) / 20), -1.0)


def write_wav(path, x):
    from scipy.io import wavfile
    wavfile.write(path, SR, (np.clip(x, -1, 1) * 32767).astype(np.int16))


def write_ogg(path, x, quality=4):
    tmp = path[:-4] + ".tmp.wav"
    write_wav(tmp, x)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(quality), path], check=True)
    os.remove(tmp)


def render(job):
    folder, name, fn, kind, loud, variants, i = job
    seed = zlib.crc32(name.encode()) % 100000 + i * 7919
    np.random.seed(seed)
    x = np.nan_to_num(np.asarray(fn(seed), dtype=np.float64))
    loop = kind == "loop"
    if not loop:
        x = fade(x, 0.0005, 0.02)
        m = np.abs(x)
        last = np.nonzero(m > m.max() * 10 ** (-60 / 20))[0]
        if len(last):
            x = fade(x[: min(len(x), last[-1] + N(0.02))], 0.0005, 0.02)
    x = normalize(x, loud, loop)
    if loop:
        path = os.path.join(ROOT, "loops", f"{name}.ogg")
    else:
        ext = "wav" if len(x) / SR <= WAV_MAX else "ogg"
        path = os.path.join(ROOT, name, f"{name}_{i + 1:02d}.{ext}")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    # Drop a stale file of the other format (a sound changed length).
    for other in ("wav", "ogg"):
        alt = path[:-3] + other
        if alt != path and os.path.exists(alt):
            os.remove(alt)
    (write_ogg if path.endswith(".ogg") else write_wav)(path, x)
    return f"{os.path.relpath(path, ROOT):44s} {len(x) / SR:5.2f}s peak={peak_db(x):6.1f} rms={rms_db(x):6.1f} st={short_rms_db(x):6.1f}"


if __name__ == "__main__":
    filt = sys.argv[1:]
    jobs = [(f, n, fn, k, l, v, i) for f, n, fn, k, l, v in SOUNDS if not filt or any(s in n for s in filt) for i in range(v)]
    with Pool(8) as pool:
        for line in pool.imap(render, jobs):
            print(line, flush=True)
