#!/usr/bin/env python3
"""Fourfold procedural SFX synthesizer.

Generates the complete Fourfold sound-effect library from scratch (no samples,
no recordings, no third-party audio) into ``game/assets/audio/``:

* 16-bit mono PCM WAV, 44.1 kHz
* peak-normalised to -3 dBFS, short fades, silence trimmed, manifest volume from a K-weighted mix table
* loops are periodic by construction (circular spectral noise, integer-cycle LFOs,
  wrapped event scatter, warm-started time-varying filters, phase-aligned Shepard
  glissandi) so the loop seam is continuous without an audible crossfade; each loop
  WAV also carries a ``smpl`` chunk (loop 0..N-1) which Godot reads on import
* fully deterministic: every sound owns a fixed seed (crc32 of its name), so two runs
  produce byte-identical files

Usage (from the repo root):

    python3 tools/audio/synth_sfx.py                 # render everything
    python3 tools/audio/synth_sfx.py --only deflect block
    python3 tools/audio/synth_sfx.py --out /tmp/sfx  # render somewhere else
    python3 tools/audio/synth_sfx.py --list

Requirements: numpy, scipy (see tools/audio/requirements.txt).

Sound design notes
------------------
Everything is layered transient + body + tail.  Low "thuds" are deliberately
saturated (tanh) so that they carry harmonics in the 150-600 Hz range; phone and
tablet speakers cannot reproduce true sub-bass, so the weight has to be implied.
The musical UI/reward material shares one tonal centre (D, pentatonic) so the
element motifs, deflect ping and unlock fanfare sit together as one family.
"""
from __future__ import annotations

import argparse
import json
import struct
import sys
import zlib
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.interpolate import PchipInterpolator

SR = 44100
MASTER_SEED = 0x4F0F01D
TWO_PI = 2.0 * np.pi

# ---------------------------------------------------------------------------
# registry
# ---------------------------------------------------------------------------


@dataclass
class Spec:
    name: str
    category: str
    fn: callable
    level: float          # target playback level: loudest-100 ms RMS in dBFS (drives suggested_volume_db)
    voices: int           # suggested max simultaneous voices
    notes: str
    loop: bool = False
    peak: float = -3.0    # target peak (dBFS)
    crest: float | None = None  # soft-limit crest factor (dB) before normalising
    trim: float = -50.0   # silence threshold (dB below peak) for one-shots
    fade_in: float = 0.0007
    fade_out: float | None = None
    max_dur: float = 1.2  # one-shots are hard-capped (with a fade) at this length
    group: str = ""       # sounds sharing a group are interchangeable variants
    priority: int = 0     # voice-stealing rank (0 = take the category default)
    variant: int = 0


SOUNDS: list[Spec] = []
VARIANT = 0   # index of the variant being rendered (0 = the base take)


def sfx(name, category, vol, voices, notes, variants=1, **kw):
    """Register a sound. variants > 1 renders name, name_2, ... from the same recipe with their own seeds; recipes
    use vr() to nudge pitches and timings so the takes are audibly different, not just different noise."""
    def deco(fn):
        for i in range(variants):
            nm = name if i == 0 else f"{name}_{i + 1}"
            extra = dict(kw)
            extra.setdefault("group", name)
            SOUNDS.append(Spec(nm, category, fn, vol, voices, notes, variant=i, **extra))
        return fn
    return deco


def vr(r, value, spread):
    """value nudged by +/- spread (fraction) on variant takes; unchanged on the base take."""
    return value if VARIANT == 0 else value * (1.0 + r.uniform(-spread, spread))


def make_rng(name: str) -> np.random.Generator:
    return np.random.default_rng([MASTER_SEED, zlib.crc32(name.encode())])


# ---------------------------------------------------------------------------
# primitives
# ---------------------------------------------------------------------------

AUDIT: list | None = None   # filled when --audit is given: layers that get truncated while still audible
_CUR = ""
_LOOP = False               # loops are periodic: never taper/fade their buffers


def _lvl_db(y, k):
    """Level of the last k samples of y relative to y's own peak (dB)."""
    pk = float(np.max(np.abs(y)))
    if pk < 1e-12 or len(y) < k:
        return -200.0
    return 20 * np.log10(max(float(np.sqrt(np.mean(y[-k:] ** 2))), 1e-12) / pk)


def taper(y, tag="", ms=10.0, audit=True):
    """Cosine-taper the end of a finite layer so a truncated decay can never click."""
    k = min(int(ms * SR / 1000), len(y) // 4)
    if k < 2 or _LOOP:
        return y
    if AUDIT is not None and audit and len(y) > int(0.02 * SR):
        lv = _lvl_db(y, max(int(0.004 * SR), 1))
        if lv > -38:
            AUDIT.append((_CUR, tag, round(lv, 1), round(len(y) / SR, 3)))
    y = y.copy()
    y[-k:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(k) / k)
    return y


def ns(sec: float) -> int:
    return int(round(sec * SR))


def tarr(n: int) -> np.ndarray:
    return np.arange(n, dtype=np.float64) / SR


def norm_std(x):
    s = float(np.std(x))
    return x / s if s > 1e-12 else x


def white(r, n):
    return r.standard_normal(n)


def filt(x, kind, fc, order=2):
    nyq = SR / 2
    if kind == "bp":
        lo, hi = fc
        sos = signal.butter(order, [max(lo, 5.0), min(hi, nyq * 0.97)], "bandpass", fs=SR, output="sos")
    else:
        sos = signal.butter(order, min(max(fc, 5.0), nyq * 0.97), "lowpass" if kind == "lp" else "highpass",
                            fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def fnoise(r, n, lo=None, hi=None, order=2):
    """Causal Butterworth-filtered white noise, unit std."""
    x = white(r, n)
    if lo and hi:
        x = filt(x, "bp", (lo, hi), order)
    elif lo:
        x = filt(x, "hp", lo, order)
    elif hi:
        x = filt(x, "lp", hi, order)
    return norm_std(x)


# --- circular (exactly periodic) spectral noise ----------------------------


def m_bp(lo, hi, order=2):
    def fn(f):
        f = np.maximum(f, 1e-3)
        return 1.0 / np.sqrt(1 + (f / hi) ** (2 * order)) / np.sqrt(1 + (lo / f) ** (2 * order))
    return fn


def m_lp(fc, order=2):
    return lambda f: 1.0 / np.sqrt(1 + (np.maximum(f, 1e-3) / fc) ** (2 * order))


def m_hp(fc, order=2):
    return lambda f: 1.0 / np.sqrt(1 + (fc / np.maximum(f, 1e-3)) ** (2 * order))


def m_pow(slope):
    return lambda f: np.maximum(f, 1.0) ** slope


def mprod(*fns):
    def fn(f):
        out = np.ones_like(f)
        for g in fns:
            out = out * g(f)
        return out
    return fn


def snoise(r, n, mag):
    """White noise shaped in the frequency domain; periodic over n samples."""
    spec = np.fft.rfft(white(r, n))
    f = np.fft.rfftfreq(n, 1.0 / SR)
    spec = spec * mag(f)
    spec[0] = 0.0
    return norm_std(np.fft.irfft(spec, n))


def loop_mod(r, n, fc, depth):
    """Periodic log-normal amplitude modulator (slow random flutter)."""
    return np.exp(depth * snoise(r, n, m_lp(fc, 2)))


def lfo(n, cycles, phase=0.0):
    return np.sin(TWO_PI * cycles * np.arange(n) / n + phase)


def circ_hp(x, fc):
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    u = np.clip((f - fc * 0.5) / (fc * 0.5), 0, 1)
    spec *= u * u * (3 - 2 * u)
    return np.fft.irfft(spec, len(x))


# --- time-varying biquad ----------------------------------------------------


def _rbj(kind, fc, q):
    fc = min(max(fc, 20.0), 0.45 * SR)
    w0 = TWO_PI * fc / SR
    c, s = np.cos(w0), np.sin(w0)
    al = s / (2.0 * q)
    if kind == "bp":
        b = np.array([al, 0.0, -al])
    elif kind == "lp":
        b = np.array([(1 - c) / 2, 1 - c, (1 - c) / 2])
    else:
        b = np.array([(1 + c) / 2, -(1 + c), (1 + c) / 2])
    a = np.array([1 + al, -2 * c, 1 - al])
    return b / a[0], a / a[0]


def tv_biquad(x, kind, f, q, block=48):
    """Biquad whose centre/cut-off frequency (and Q) vary per block."""
    n = len(x)
    f = np.broadcast_to(np.asarray(f, float), (n,))
    q = np.broadcast_to(np.asarray(q, float), (n,))
    y = np.empty(n)
    z = np.zeros(2)
    for s in range(0, n, block):
        e = min(n, s + block)
        m = (s + e) // 2
        b, a = _rbj(kind, f[m], q[m])
        y[s:e], z = signal.lfilter(b, a, x[s:e], zi=z)
    return y


def filt_loop(x, kind, fc, order=2):
    """Static causal filter for periodic material (warm-up period discarded, so the loop stays seamless)."""
    return filt(np.tile(x, 2), kind, fc, order)[len(x):]


def tv_loop(x, kind, f, q, block=48):
    """tv_biquad for periodic material: warm up one period, keep the second."""
    n = len(x)
    f = np.broadcast_to(np.asarray(f, float), (n,))
    q = np.broadcast_to(np.asarray(q, float), (n,))
    return tv_biquad(np.tile(x, 2), kind, np.tile(f, 2), np.tile(q, 2), block)[n:]


# --- envelopes / contours ---------------------------------------------------


def ad(t, att, tau):
    up = np.sin(0.5 * np.pi * np.clip(t / att, 0, 1)) if att > 0 else 1.0
    return up * np.exp(-np.maximum(t - att, 0.0) / tau)


def swell(n, p=2.0, q=2.0):
    x = np.linspace(0, 1, n)
    b = x ** p * (1 - x) ** q
    return b / max(b.max(), 1e-12)


def curve(n, pts, log=False):
    """Smooth monotone contour through (time_s, value) knots."""
    xs = np.array([p[0] for p in pts], float)
    ys = np.array([p[1] for p in pts], float)
    if log:
        ys = np.log(ys)
    out = PchipInterpolator(xs, ys, extrapolate=False)(np.clip(tarr(n), xs[0], xs[-1]))
    return np.exp(out) if log else out


def sat(y, d):
    if d <= 0:
        return y
    return np.tanh(d * y) / np.tanh(d)


def warm(x, d=1.5, pct=99.5):
    """Soft saturation scaled to the signal's own level (percentile of |x| maps to 1.0)."""
    u = x / max(float(np.percentile(np.abs(x), pct)), 1e-12)
    return np.tanh(d * u) / np.tanh(d)


# --- placement ---------------------------------------------------------------


def add_at(buf, sig, start, gain=1.0, wrap=False, check=True):
    n, m = len(buf), len(sig)
    if wrap:
        start %= n
        k = min(m, n - start)
        buf[start:start + k] += gain * sig[:k]
        rest = m - k
        while rest > 0:
            k2 = min(rest, n)
            buf[:k2] += gain * sig[m - rest:m - rest + k2]
            rest -= k2
        return
    if start >= n or start + m <= 0:
        return
    s0 = max(start, 0)
    e0 = min(start + m, n)
    part = sig[s0 - start:e0 - start]
    if check:
        part = taper(part, "placed layer cut/ends audibly", 5.0)
    buf[s0:e0] += gain * part


def place(buf, sig, t, gain=1.0, wrap=False, check=True):
    add_at(buf, sig, ns(t), gain, wrap, check)


# --- oscillators / voices ---------------------------------------------------


def dsine(f, tau, phase=0.0, g=0.0, att=0.0004, ln=7.0, g_tau=None):
    """Damped sinusoid; optional upward chirp (bubbles / droplets)."""
    m = max(int(ln * tau * SR), int(0.004 * SR))
    t = tarr(m)
    if g:
        fr = f * (1 + g * (1 - np.exp(-t / (g_tau or tau * 0.8))))
        ph = TWO_PI * np.cumsum(fr) / SR
    else:
        ph = TWO_PI * f * t
    return taper(np.sin(ph + phase) * np.exp(-t / tau) * (1 - np.exp(-t / att)), "dsine", 2.0, audit=False)


def thump(dur, f0, f1, tau_f=0.02, tau_a=0.08, att=0.0015, drive=0.0, phase=0.0):
    n = ns(max(dur, 6.0 * tau_a + att))   # dur is a minimum: the decay always runs its course
    t = tarr(n)
    f = f1 + (f0 - f1) * np.exp(-t / tau_f)
    y = np.sin(TWO_PI * np.cumsum(f) / SR + phase) * ad(t, att, tau_a)
    return taper(sat(y, drive), audit=False)


def burst(r, dur, lo=None, hi=None, att=0.0005, tau=0.02, order=2):
    n = ns(max(dur, 6.0 * tau + att))
    return taper(fnoise(r, n, lo, hi, order) * ad(tarr(n), att, tau), audit=False)


def click(r, tau=0.0025, lo=2500, dur=0.03):
    return burst(r, dur, lo=lo, att=0.0002, tau=tau)


def tone(f, dur, tau, harm=((1, 1.0, 1.0),), att=0.003, bend=0.0, bend_tau=0.02):
    n = ns(max(dur, 6.0 * tau * max(h[2] for h in harm)))
    t = tarr(n)
    fr = f * (1 + bend * np.exp(-t / bend_tau))
    ph = TWO_PI * np.cumsum(fr) / SR
    y = np.zeros(n)
    for mult, amp, tm in harm:
        y += amp * np.sin(mult * ph) * np.exp(-t / (tau * tm))
    return taper(y * np.sin(0.5 * np.pi * np.clip(t / att, 0, 1)), audit=False)


def fm_bell(f, dur, tau, ratio=1.0, index=2.0, index_tau=0.08, att=0.002):
    n = ns(max(dur, 6.0 * tau))
    t = tarr(n)
    mod = index * np.exp(-t / index_tau) * np.sin(TWO_PI * f * ratio * t)
    return taper(np.sin(TWO_PI * f * t + mod) * ad(t, att, tau), audit=False)


def harm_osc(f, nh=30, rolloff=1.0, odd=False, maxf=18000.0, phase0=0.0):
    f = np.asarray(f, float)
    ph = TWO_PI * np.cumsum(f) / SR + phase0
    y = np.zeros(len(f))
    for k in range(1, nh + 1):
        if odd and k % 2 == 0:
            continue
        y += (k ** -rolloff) * (k * f < maxf) * np.sin(k * ph)
    return y


def modal(freqs, amps, taus, dur=None, phase=0.0):
    dur = max(dur or 0.0, 6.0 * max(taus))
    n = ns(dur)
    t = tarr(n)
    y = np.zeros(n)
    for f, a, tau in zip(freqs, amps, taus):
        y += a * np.sin(TWO_PI * f * t + phase) * np.exp(-t / tau)
    return taper(y * (1 - np.exp(-t / 0.0003)), audit=False)


# --- event scatter -----------------------------------------------------------


def poisson(r, dur, rate, shape=None):
    """Event times from an (optionally thinned) Poisson process."""
    out, t = [], 0.0
    while True:
        t += r.exponential(1.0 / rate)
        if t >= dur:
            break
        if shape is None or r.random() < shape(t):
            out.append(t)
    return np.array(out)


def strat(r, m, dur):
    """m event times spread evenly over dur with random jitter inside each slot (periodic-friendly)."""
    return (np.arange(m) + r.random(m)) / m * dur


def crackle(r, buf, times, fmin, fmax, tau_min, tau_max, amp=1.0, power=2.0, wrap=False, g=0.0):
    for ts in times:
        f = float(np.exp(r.uniform(np.log(fmin), np.log(fmax))))
        tau = r.uniform(tau_min, tau_max)
        a = amp * (0.08 + 0.92 * r.random() ** power)
        add_at(buf, dsine(f, tau, phase=r.uniform(0, TWO_PI), g=g), int(ts * SR), a, wrap)
    return buf


def reverb(r, x, rt60=0.4, wet=0.2, lp_hz=6000.0, pre=0.006):
    x = taper(x, "reverb input", 15.0)
    ln = ns(rt60 * 1.15)
    t = tarr(ln)
    ir = r.standard_normal(ln) * np.exp(-6.9078 * t / rt60) * (1 - np.exp(-t / 0.004))
    ir = filt(ir, "lp", lp_hz, 2)
    ir /= np.sqrt(np.sum(ir ** 2))
    ir = np.concatenate([np.zeros(ns(pre)), ir])
    w = signal.fftconvolve(x, ir)
    out = wet * w
    out[:len(x)] += x
    return out


def fit(x, n, tag="mix layer"):
    if len(x) > n:
        return taper(x[:n], tag + " cut by buffer")
    return np.concatenate([taper(x, tag + " ends audibly") if len(x) < n else x, np.zeros(n - len(x))])


def mixn(n, *layers):
    """Sum (signal, gain) layers into a buffer of n samples."""
    out = np.zeros(n)
    for sig, gain in layers:
        out += gain * fit(sig, n)
    return out


# --- shared recipes -----------------------------------------------------------


def front(n, att=0.010, tau=0.075, tail=0.35, p=1.2, q=2.2):
    """Envelope of something that answers a press or a contact: there within `att` s, its body gone after `tau`, and the
    swell that gives it size only behind that, `tail` as loud."""
    return np.maximum(ad(tarr(n), att, tau), tail * swell(n, p, q))


def whoosh(r, dur, f_pts, q, p=2.0, qq=2.5, body=0.0, air=0.0, flutter=0.0, comp=0.5, env=None):
    """Moving air: a broad swept band plus a swept low-passed rush (no single narrow resonance, so it reads as
    cloth and air rather than a whistle), turbulence, optional low body and airy top."""
    n = ns(dur)
    f = curve(n, f_pts, log=True)
    env = swell(n, p, qq) if env is None else env
    fref = float(np.exp(np.mean(np.log(f))))
    band = norm_std(tv_biquad(white(r, n), "bp", f, q * 0.55) * (fref / f) ** comp)
    rush = norm_std(tv_biquad(white(r, n), "lp", f * 0.8, 0.7))
    main = norm_std(0.8 * band + 0.6 * rush)
    turb = 1 + 0.18 * fnoise(r, n, hi=14)
    if flutter:
        turb = turb + 1.4 * flutter * fnoise(r, n, hi=42)
    out = main * env * np.clip(turb, 0.15, None)
    if body:
        lo = tv_biquad(white(r, n), "lp", f * 0.35, 0.8)
        out = out + body * norm_std(lo) * env ** 1.4
    if air:
        out = out + air * fnoise(r, n, lo=4500, order=2) * env ** 2.2
    return out


def grind(r, dur, rate_pts, lo, hi, tau=(0.006, 0.02), base=0.22, grit=0.45):
    """Stone-on-stone grinding: irregular stick-slip events (random times and strengths) driving band-limited
    noise, over a quiet continuous scrape. rate_pts: (time, events/s) contour."""
    n = ns(dur)
    rate = curve(n, rate_pts)
    peak = float(rate.max())
    times = poisson(r, dur, peak, lambda t: rate[min(int(t * SR), n - 1)] / peak)
    env = np.zeros(n)
    for ts in times:
        tau_i = r.uniform(*tau)
        k = tarr(int(6 * tau_i * SR))
        add_at(env, (1 - np.exp(-k / 0.0012)) * np.exp(-k / tau_i), int(ts * SR), r.uniform(0.25, 1.0) ** 1.5,
               check=False)
    env = base + env / max(float(np.percentile(env, 97)), 1e-9)
    body = fnoise(r, n, lo, hi) + grit * fnoise(r, n, lo=hi, hi=hi * 4)
    return body * env


def shepard(L, f0=27.5, noct=10, center=500.0, sigma=1.1, harm=((1, 1.0),)):
    """Endlessly rising Shepard-Risset glissando, exactly periodic over L seconds."""
    n = ns(L)
    x = np.arange(n) / n
    y = np.zeros(n)
    c = f0 * L / np.log(2.0)
    for k in range(noct):
        fk0 = f0 * 2 ** k
        phase0 = TWO_PI * c * (2 ** k - 1)
        ph = phase0 + TWO_PI * fk0 * L / np.log(2.0) * (2 ** x - 1)
        fr = fk0 * 2 ** x
        a = np.exp(-0.5 * (np.log2(fr / center) / sigma) ** 2)
        for mult, amp in harm:
            y += amp * a * (mult * fr < 18000) * np.sin(mult * ph)
    return y


# --- the four elements as they arise in nature (docs/AUDIO.md, "How the elements are made") ---------


def bubbles(r, n, times, lo, hi, slope=2.0, rise=0.10, shallow=0.35, loud=1.0, wrap=False, out=None):
    """Water sounds because air is caught in it: every bubble rings once. Radius lo..hi in mm, small ones far more often (power
    law `slope`); pitch 3.26 m/s / radius (Minnaert); damping by heat and radiation; those near the surface chirp upward."""
    out = np.zeros(n) if out is None else out
    m = len(times)
    if m == 0:
        return out
    u, k = r.random(m), 1.0 - slope
    rad = (lo ** k + u * (hi ** k - lo ** k)) ** (1 / k) if abs(k) > 1e-6 else lo * (hi / lo) ** u
    d = (130.0 / rad + 227.7 * rad ** -1.5) * r.uniform(1.0, 2.2, m)                                # neighbours damp each other: a crowd rings shorter than one
    f0 = np.minimum(3260.0 / rad, 15000.0)
    up = np.where(r.random(m) < shallow, r.uniform(0.3, 1.0, m), 0.0) * rise * d
    a = (rad / hi) ** loud * (0.15 + 0.85 * r.random(m) ** 2)
    ph = r.uniform(0, 0.6, m)
    for i, tt in enumerate(times):
        k = tarr(max(int(6.0 / d[i] * SR), 60))
        ring = np.sin(TWO_PI * f0[i] * (k + 0.5 * up[i] * k * k) + ph[i]) * np.exp(-d[i] * k) * (1 - np.exp(-k * f0[i] * 2.0))
        add_at(out, ring, int(tt * SR), a[i], wrap, check=False)
    return out


def drops(r, n, times, lo=1.1, hi=3.2, amp=1.0, wrap=False):
    """A drop that falls into water: a tick as it lands and, 4 to 14 ms later, the one bubble it drags under, which chirps."""
    out = np.zeros(n)
    for tt in times:
        a = amp * r.uniform(0.35, 1.0)
        add_at(out, burst(r, 0.006, lo=3500, hi=12000, att=0.0001, tau=0.0008), int(tt * SR), 0.16 * a, wrap, check=False)
        rad = r.uniform(lo, hi)
        add_at(out, dsine(3260.0 / rad, 0.006 * rad ** 0.9, g=r.uniform(0.12, 0.45)), int((tt + r.uniform(0.004, 0.014)) * SR), a, wrap, check=False)
    return out


def slap(r, dur, size=1.0, bright=1.0):
    """A sheet of water that hits something flat: the higher the band the sooner it is over; under it the air it traps."""
    n = ns(dur)
    out = np.zeros(n)
    for lo, hi, tau, g in ((160 / size, 700 / size, 0.050 * size, 0.75), (650, 2200, 0.026 * size, 1.0), (2000, 6000, 0.013, 0.62 * bright), (5500, 13000, 0.006, 0.34 * bright)):
        place(out, burst(r, 0.02, lo=lo, hi=hi, att=0.0012, tau=tau), 0.0, g, check=False)
    place(out, dsine(3260.0 / (13.0 * size), 0.030 * size, g=0.25), 0.004, 1.0, check=False)
    return out


def flicker(r, n, depth, lo=8.0, hi=12.0, wrap=False):
    """Level of a flame, 1 on average: it breathes 8 to 12 times a second and never evenly."""
    x = snoise(r, n, lambda f: np.exp(-0.5 * ((f - 0.5 * (lo + hi)) / (0.5 * (hi - lo))) ** 2)) if wrap else fnoise(r, n, lo=lo, hi=hi)
    slow = snoise(r, n, m_lp(3.0)) if wrap else fnoise(r, n, hi=3.0)
    y = np.exp(depth * (np.clip(x, -2.2, 2.2) + 0.45 * np.clip(slow, -2, 2)))
    return y / y.mean()


def flame(r, n, wrap=False, depth=0.42, low=110.0):
    """Burning gas: a roar that falls with pitch, whose level flickers; what is louder is also brighter."""
    e = flicker(r, n, depth, wrap=wrap)
    band = (lambda lo, hi: snoise(r, n, m_bp(lo, hi))) if wrap else (lambda lo, hi: fnoise(r, n, lo=lo, hi=hi))
    return 1.0 * band(low, 380) * e + 0.62 * band(350, 1100) * e ** 1.5 + 0.26 * band(1000, 3200) * e ** 2.2 + 0.10 * band(3000, 9000) * e ** 3


def snaps(r, n, times, wrap=False, lo=900, hi=5200):
    """Wood and gas that crackle: at random, in small volleys, most of them faint and a few loud (power law)."""
    out = np.zeros(n)
    for tt in times:
        a = min(0.10 * (1.0 - r.random()) ** -0.75, 1.0)
        for k in range(1 + r.poisson(0.7)):
            add_at(out, burst(r, 0.004, lo=1800, att=0.0001, tau=r.uniform(0.0004, 0.0012)), int((tt + 0.007 * k * r.uniform(0.6, 1.6)) * SR), a * 0.7 ** k, wrap, check=False)
            add_at(out, dsine(float(np.exp(r.uniform(np.log(lo), np.log(hi)))), r.uniform(0.0008, 0.003), phase=r.uniform(0, 6)), int(tt * SR), 0.8 * a * 0.7 ** k, wrap, check=False)
    return out


def knock(r, kg, hard=1.0, dead=1.0):
    """One stone struck by another: a handful of modes, uneven like no bell, lower with the cube root of the mass and dead within
    a few swings; a hard contact is short and lets the high ones speak."""
    base = 1500.0 * (4.0 / kg) ** (1 / 3) * r.uniform(0.93, 1.07)
    ratio = np.array([1.0, 1.47, 2.09, 2.56, 3.39, 4.25, 5.6]) * r.uniform(0.95, 1.05, 7)
    amps = np.array([0.7, 1.0, 0.85, 0.7, 0.55, 0.42, 0.3]) * r.uniform(0.6, 1.0, 7) * np.exp(-ratio / (4.0 * hard))
    return modal(base * ratio, amps, 9.0 / (np.pi * base * ratio ** 0.8) / dead, dur=0.05, phase=r.uniform(0, 1.5))


def rattle(r, n, times, kg_lo, kg_hi, wrap=False, slope=1.8, hard=1.0):
    """Rubble: single small knocks, light ones often and heavy ones seldom, louder when heavier."""
    out = np.zeros(n)
    k = 1.0 - slope
    for tt in times:
        kg = (kg_lo ** k + r.random() * (kg_hi ** k - kg_lo ** k)) ** (1 / k)
        a = (kg / kg_hi) ** 0.33 * r.uniform(0.3, 1.0)
        add_at(out, knock(r, kg, hard), int(tt * SR), a, wrap, check=False)
        add_at(out, burst(r, 0.004, lo=1500, hi=9000, att=0.0001, tau=0.0011), int(tt * SR), 0.55 * a, wrap, check=False)
    return out


def scrape(r, n, rate, lo, hi, wrap=False):
    """Stone dragged over stone: it sticks and slips, `rate` times a second and unevenly, each slip a grain of its own."""
    t, env = 0.0, np.zeros(n)
    while t < n / SR:
        t += r.gamma(2.2, 1.0 / (2.2 * rate))
        tau = r.uniform(0.25, 0.8) / rate
        k = tarr(int(5 * tau * SR))
        add_at(env, (1 - np.exp(-k / 0.0006)) * np.exp(-k / tau), int(t * SR), r.random() ** 1.5 + 0.1, wrap, check=False)
    env = 0.12 + env / np.percentile(env, 95)
    x = snoise(r, n, m_bp(lo, hi)) + 0.35 * snoise(r, n, m_bp(hi, 3.2 * hi))
    return x * env


def vortices(r, n, speed, sizes, wrap=False, gust=0.10, q=4.5):
    """Wind: air that sheds eddies behind what it passes sings at 0.2 * speed / width, so the pitch rises and falls with the speed
    and the level with a power of it. speed: m/s over time; sizes: widths in m."""
    g = snoise(r, n, m_lp(7.0)) if wrap else fnoise(r, n, hi=7.0)
    u = np.maximum(np.asarray(speed) * np.exp(gust * np.clip(g, -2.5, 2.5)), 0.5)
    out = np.zeros(n)
    top = float(np.max(u))
    for i, d in enumerate(sizes):
        f = np.clip(0.2 * u / d, 60.0, 9000.0)
        if wrap:
            v = tv_loop(snoise(r, n, m_bp(60, 12000)), "bp", f, q) * loop_mod(r, n, 11, 0.35)
        else:
            v = tv_biquad(white(r, n), "bp", f, q) * np.exp(0.35 * np.clip(fnoise(r, n, hi=11), -2, 2))
        out += norm_std(v) * r.uniform(0.7, 1.0) * 0.93 ** i
    broad = snoise(r, n, mprod(m_bp(150, 2600), m_pow(-0.35))) if wrap else fnoise(r, n, lo=150, hi=2600)
    return (norm_std(out) + 0.55 * broad) * (u / top) ** 2.2


def leaves(r, n, times, wrap=False):
    """Dry leaves in the wind: papery flutters, a few beats each."""
    out = np.zeros(n)
    for tt in times:
        beat, a = r.uniform(0.009, 0.020), r.uniform(0.3, 1.0)
        for k in range(r.integers(2, 6)):
            add_at(out, burst(r, 0.008, lo=2600, hi=9500, att=0.0008, tau=0.0028), int((tt + k * beat * r.uniform(0.8, 1.2)) * SR), a * 0.8 ** k, wrap, check=False)
    return out


# ---------------------------------------------------------------------------
# MOVEMENT
# ---------------------------------------------------------------------------


def _step(r, tap, scuff_lo, scuff_hi, ring, toe_dt, toe_gain, grit):
    n = ns(0.26)
    heel = mixn(n,
                (thump(0.12, tap * 1.25, tap * 0.7, 0.010, 0.026, drive=2.0), 0.55),
                (burst(r, 0.08, lo=300, hi=1800, att=0.0006, tau=0.013), 0.85),
                (click(r, 0.002, lo=2200), 0.45),
                (dsine(ring, 0.020, phase=1.0), 0.10),
                (burst(r, 0.12, lo=scuff_lo, hi=scuff_hi, att=0.012, tau=0.035), 0.20 * grit))
    out = np.zeros(n)
    out += heel
    toe = mixn(n,
               (thump(0.08, tap * 1.5, tap * 0.95, 0.008, 0.02, drive=1.5), 0.40),
               (burst(r, 0.05, lo=600, hi=3500, att=0.0005, tau=0.009), 0.45),
               (dsine(ring * 1.33, 0.012, phase=0.4), 0.06))
    place(out, toe, toe_dt, toe_gain)
    g = np.zeros(n)
    crackle(r, g, r.uniform(0.0, 0.11, 7), 1800, 5500, 0.0008, 0.003, amp=0.5)
    return out + 0.22 * grit * g


_STEPS = [
    dict(tap=215, scuff_lo=1800, scuff_hi=4500, ring=1250, toe_dt=0.062, toe_gain=0.50, grit=1.0),
    dict(tap=190, scuff_lo=1400, scuff_hi=3600, ring=980, toe_dt=0.070, toe_gain=0.42, grit=1.2),
    dict(tap=240, scuff_lo=2200, scuff_hi=5200, ring=1560, toe_dt=0.056, toe_gain=0.55, grit=0.8),
    dict(tap=203, scuff_lo=1600, scuff_hi=4000, ring=1120, toe_dt=0.066, toe_gain=0.46, grit=1.4),
]
for _i, _p in enumerate(_STEPS, 1):
    sfx(f"step_stone_{_i}", "movement", -28, 2,
        "Light stone footstep (heel tap + toe tap + grit); rotate the 4 variants, add +/-1.5 dB random volume and "
        "+/-4% pitch.", fade_out=0.02, group="step_stone")(lambda r, p=_p: _step(r, **p))


@sfx("land", "movement", -20, 3, "Landing from a jump/knockback: low thump, dust and a small scuff.", variants=2)
def land(r):
    n = ns(0.8)
    g = np.zeros(n)
    crackle(r, g, r.uniform(0.01, 0.22, 22), 400, 2800, 0.002, 0.008, amp=0.5)
    out = mixn(n,
               (thump(0.4, 125, 46, 0.04, 0.09, drive=2.6), 0.6),
               (thump(0.15, 250, 140, 0.015, 0.05, drive=1.8), 0.9),
               (burst(r, 0.3, lo=150, hi=1500, att=0.001, tau=0.07), 0.95),
               (click(r, 0.003, lo=1800), 0.22),
               (burst(r, 0.2, lo=900, hi=4200, att=0.02, tau=0.05), 0.18),
               (g, 0.4))
    return reverb(r, out, 0.25, 0.14, 4000)


@sfx("evade_whoosh", "movement", -22, 2, "Quick body-evade swish: narrow cloth-like band sweep, low in level.",
     fade_out=0.04, variants=3)
def evade_whoosh(r):
    n = ns(0.42)
    e = front(n, 0.012, vr(r, 0.085, 0.15), 0.30, 1.4, 2.4)
    w = whoosh(r, 0.42, [(0, vr(r, 950, 0.2)), (0.05, vr(r, 1900, 0.22)), (0.42, vr(r, 600, 0.2))], q=1.8, body=0.3, air=0.0,
               flutter=0.10, env=e)
    cloth = fnoise(r, n, lo=3000, hi=7500) * front(n, 0.006, 0.030, 0.25, 1.8, 2.8)
    return w + 0.22 * cloth


@sfx("dash_air", "movement", -20, 2, "Air-propelled dash: pressure pop, bright rising sweep and a hissing tail.",
     fade_out=0.05)
def dash_air(r):
    n = ns(0.58)
    w = whoosh(r, 0.58, [(0, 900), (0.06, 3200), (0.58, 1000)], q=1.5, body=0.35, air=0.4, env=front(n, 0.014, 0.11, 0.45, 1.6, 2.2))
    pop = burst(r, 0.12, lo=700, hi=5000, att=0.002, tau=0.018)
    tail = fnoise(r, n, lo=3200, hi=9500) * ad(tarr(n), 0.12, 0.16)
    return mixn(n, (w, 1.0), (pop, 0.7), (tail, 0.14),
                (thump(0.12, 120, 70, 0.02, 0.03, drive=1.4), 0.3))


# ---------------------------------------------------------------------------
# GENERIC COMBAT
# ---------------------------------------------------------------------------


@sfx("whoosh_light", "combat", -22, 3, "Fast light strike swish; mid-high band sweep.", fade_out=0.03, variants=3)
def whoosh_light(r):
    d = vr(r, 0.3, 0.12)
    return whoosh(r, d, [(0, vr(r, 1500, 0.2)), (0.035, vr(r, 2600, 0.2)), (0.3, vr(r, 1100, 0.2))], q=2.0,
                  body=0.22, air=0.16, flutter=0.08, env=front(ns(d), 0.010, 0.055, 0.30, 1.4, 2.2))


@sfx("whoosh_heavy", "combat", -18, 3, "Heavy strike swing: lower, wider, with body and saturation.", fade_out=0.06, variants=2)
def whoosh_heavy(r):
    w = whoosh(r, 0.6, [(0, vr(r, 600, 0.2)), (0.05, vr(r, 1300, 0.2)), (0.6, vr(r, 380, 0.2))], q=1.3, body=0.6, air=0.18,
               flutter=0.09, env=front(ns(0.6), 0.014, 0.13, 0.40, 1.5, 2.2))
    return warm(w, 1.6)


# The takes of the sound heard most often in a fight: a knuckle, a forearm, a slap, a thud, a crack. Each with its own pitch (Hz from, to), length
# of the knock, band of the slap, share of slap, click and thud, so that a row of jabs is five blows and not one blow five times.
_JABS = [
    dict(f=(290, 130), tau=0.038, slap=(700, 5200), g=(0.75, 1.00, 0.85), body=(250, 1100, 0.026)),
    dict(f=(205, 92), tau=0.055, slap=(350, 2400), g=(0.55, 0.45, 1.15), body=(160, 700, 0.040)),
    dict(f=(430, 215), tau=0.024, slap=(1500, 8000), g=(1.05, 1.25, 0.55), body=(500, 2000, 0.016)),
    dict(f=(250, 150), tau=0.030, slap=(480, 3200), g=(1.10, 0.70, 0.60), body=(900, 2600, 0.050)),
    dict(f=(345, 98), tau=0.046, slap=(1000, 4200), g=(0.50, 1.50, 1.00), body=(300, 900, 0.020)),
]


@sfx("hit_light", "combat", -18, 4, "Light impact: crisp click, slap and short body knock; five clearly different blows.", crest=18.0, variants=5)
def hit_light(r):
    n = ns(0.4)
    j = _JABS[VARIANT % len(_JABS)]
    slap, tick_, thud = j["g"]
    lo, hi, tau = j["body"]
    out = mixn(n,
               (click(r, 0.0022, lo=2600), tick_),
               (burst(r, 0.1, lo=j["slap"][0], hi=j["slap"][1], att=0.0005, tau=0.017), slap),
               (thump(0.15, j["f"][0], j["f"][1], 0.012, j["tau"], drive=2.0), thud),
               (burst(r, 0.1, lo=lo, hi=hi, att=0.0006, tau=tau), 0.55),
               (thump(0.15, 105, 70, 0.02, 0.035, drive=1.5), 0.16))
    if VARIANT == 3:                                     # the open hand: two contacts, twelve milliseconds apart
        place(out, burst(r, 0.05, lo=900, hi=4200, att=0.0004, tau=0.010), 0.012, 0.8)
    return reverb(r, out, 0.15, 0.10, 6000, 0.004)


@sfx("hit_heavy", "combat", -14, 3, "Heavy impact: crack, saturated body thud, crunch and room tail.", crest=18.0, variants=3)
def hit_heavy(r):
    n = ns(0.95)
    g = np.zeros(n)
    crackle(r, g, r.uniform(0.004, 0.14, 26), 300, 3200, 0.002, 0.007, amp=0.6)
    out = mixn(n,
               (click(r, 0.0028, lo=2000), 0.8),
               (burst(r, 0.12, lo=550, hi=6000, att=0.0004, tau=0.028), 0.85),
               (thump(0.5, vr(r, 155, 0.12), vr(r, 52, 0.1), 0.03, 0.085, drive=3.2), 0.75),
               (thump(0.2, vr(r, 310, 0.15), 170, 0.015, 0.055, drive=2.0), 1.0),
               (burst(r, 0.2, lo=180, hi=1200, att=0.0008, tau=0.06), 0.85),
               (g, 0.5))
    return reverb(r, out, 0.35, 0.20, 5000)


@sfx("block", "combat", -18, 3, "Dull solid thud for a blocked hit, with the dry tick of the contact (1 to 3 kHz) that a phone's speaker can still "
     "tell. No ring, no top end; contrasts with deflect.",
     trim=-50, fade_out=0.03, variants=3)
def block(r):
    n = ns(0.45)
    out = mixn(n,
               (thump(0.22, vr(r, 235, 0.13), vr(r, 140, 0.1), 0.02, vr(r, 0.06, 0.2), drive=1.7), 1.0),
               (burst(r, 0.1, hi=1300, att=0.0008, tau=0.024, order=3), 0.8),
               (burst(r, 0.15, lo=200, hi=800, att=0.002, tau=0.045), 0.55),
               (thump(0.2, 100, 70, 0.03, 0.06, drive=1.3), 0.18))
    contact = np.zeros(n)
    place(contact, burst(r, 0.03, lo=1100, hi=2900, att=0.0003, tau=0.0045, order=3), 0.0, 1.0)
    place(contact, modal([vr(r, 1320, 0.1), vr(r, 2050, 0.1)], [0.5, 0.3], [0.007, 0.005]), 0.0, 0.6)
    return filt(out, "lp", 1700, 2) + 0.62 * contact


def _ping(r, f, n, bright=1.0):
    """Clean, bright glassy ping (slightly inharmonic, with detuned shimmer pair)."""
    parts = [(1.0, 1.00, 0.17), (1.0035, 0.55, 0.15), (2.0, 0.34, 0.10), (2.76, 0.26, 0.055),
             (3.0, 0.16, 0.07), (5.40, 0.10, 0.03)]
    freqs = [f * m for m, _, _ in parts]
    amps = [a for _, a, _ in parts]
    taus = [t for _, _, t in parts]
    ring = modal(freqs, amps, taus, dur=n / SR)
    tink = burst(r, 0.03, lo=5200, hi=13000, att=0.0002, tau=0.0035)
    tick = burst(r, 0.03, lo=2200, hi=4200, att=0.0002, tau=0.004)
    return mixn(n, (ring, 1.0), (tink, 0.55 * bright), (tick, 0.35))


@sfx("deflect", "combat", -16, 3, "Bright clean ring/ping for a successful deflect. Rewarding, distinct from block.",
     crest=20.0, fade_out=0.05, variants=3)
def deflect(r):
    n = ns(1.15)
    x = _ping(r, (1760.0, 1567.98, 2093.0)[VARIANT % 3], n)
    return reverb(r, x, 0.5, 0.16, 9500, 0.004)


@sfx("perfect_deflect", "combat", -14, 2, "Deflect ping that opens upward into the notes of the score (D E G A), glass on top of "
     "air: the premium variant. The only combat sound that rises.", crest=20.0, fade_out=0.06, variants=2)
def perfect_deflect(r):
    n = ns(1.3)
    x = _ping(r, 1760.0, n, bright=1.2)
    sh = np.zeros(n)
    steps = [(1760, 2349.3, 2637, 3520, 4698.6, 5274, 7040), (1567.98, 2349.3, 3135.96, 3520, 4698.6, 6271.9, 7040)][VARIANT % 2]
    for i, f in enumerate(steps):
        place(sh, dsine(f, 0.15 - 0.010 * i, phase=0.7 * i), 0.030 + 0.034 * i, 0.60 - 0.045 * i)
        place(sh, dsine(f * 1.004, 0.12 - 0.010 * i, phase=0.3 * i), 0.030 + 0.034 * i, 0.30 - 0.025 * i)
    m = ns(0.5)
    sweep = tv_biquad(white(r, m), "bp", curve(m, [(0, 2200), (0.4, 8500), (0.5, 9000)], log=True), 3.0)
    sweep = norm_std(sweep) * swell(m, 1.4, 1.8)
    out = mixn(n, (x, 0.75), (sh, 1.15), (thump(0.2, 420, 260, 0.02, 0.05, drive=1.5), 0.30))
    place(out, sweep, 0.03, 0.16)
    return reverb(r, out, 0.75, 0.22, 9500, 0.006)


@sfx("control_lost", "combat", -20, 2, "Loss of elemental control: a grip that slips. A strained low tone wavers, lets go and drops, "
     "with a dry scrape and the weight falling.", crest=14.0, fade_out=0.08, variants=2)
def control_lost(r):
    n = ns(0.62)
    t = tarr(n)
    f = curve(n, [(0, vr(r, 250, 0.08)), (0.16, 268), (0.24, 205), (0.6, 88)], log=True)
    f = f * np.exp(0.030 * fnoise(r, n, hi=24))
    slip = np.sin(TWO_PI * np.cumsum(f) / SR + 1.6 * np.sin(TWO_PI * np.cumsum(f * 0.5) / SR))
    grit = grind(r, 0.62, [(0, 60), (0.2, 95), (0.62, 24)], 300, 2100)
    env = ad(t, 0.010, 1.0) * np.clip((0.60 - t) / 0.22, 0, 1)
    scrape = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 1900), (0.2, 2300), (0.6, 600)], log=True), 1.6))
    out = (0.55 * sat(slip, 1.8) + 0.9 * norm_std(grit) * 0.5 + 0.22 * scrape) * env
    place(out, thump(0.25, 150, 62, 0.04, 0.07, drive=2.2), 0.22, 0.8)
    place(out, burst(r, 0.1, lo=250, hi=1800, att=0.001, tau=0.03), 0.22, 0.4)
    return out


@sfx("guard_break", "combat", -13, 2, "Guard shattered: a double crack, a falling cluster of splitting stone, shards that rain "
     "down and a dull boom. The only combat sound that falls in pitch and breaks twice.", crest=17.0, variants=3)
def guard_break(r):
    n = ns(1.35)
    out = mixn(n,
               (click(r, 0.003, lo=1500), 1.0),
               (burst(r, 0.12, lo=900, hi=7500, att=0.0003, tau=0.016), 1.0),
               (thump(0.5, 122, 44, 0.05, 0.12, drive=3.4), 0.55),
               (thump(0.3, 330, 150, 0.03, 0.08, drive=2.2), 0.9))
    second = vr(r, 0.062, 0.18)                     # cr-ACK: the guard gives, then it goes
    place(out, click(r, 0.0035, lo=1200), second, 1.25)
    place(out, burst(r, 0.16, lo=600, hi=6500, att=0.0003, tau=0.034), second, 1.25)
    top = vr(r, 1450, 0.08)                         # plates splitting: every partial slides down by a fifth or more
    for m_, a, tau in ((1.0, 1.0, 0.11), (1.37, 0.8, 0.09), (1.83, 0.6, 0.075), (2.71, 0.45, 0.05), (3.9, 0.3, 0.035)):
        k = ns(6 * tau)
        f = top * m_ * (0.42 + 0.58 * np.exp(-tarr(k) / 0.07))
        rough = 1 + 0.7 * fnoise(r, k, hi=70)
        place(out, np.sin(TWO_PI * np.cumsum(f) / SR) * np.exp(-tarr(k) / tau) * rough, second, 0.30 * a)
    g = np.zeros(n)
    crackle(r, g, second + np.sort(r.random(110) ** 1.6) * 0.75, 1300, 7500, 0.0015, 0.007, amp=0.75)
    crackle(r, g, second + np.sort(r.random(30) ** 1.2) * 0.8, 350, 1300, 0.004, 0.012, amp=0.6)
    fall = np.clip(1.15 - tarr(n), 0, 1)
    out += 0.8 * g * fall + 0.28 * fnoise(r, n, hi=700, order=3) * ad(tarr(n), 0.01, 0.2)
    return reverb(r, out, 0.5, 0.2, 7000)


@sfx("knockdown", "combat", -13, 2, "Body slam to the ground: big thud, smaller bounce, gravel slide and dust.",
     crest=17.0, variants=3)
def knockdown(r):
    n = ns(1.4)
    g = np.zeros(n)
    crackle(r, g, np.sort(r.uniform(0.04, 0.8, 55) ** 1.4 * 0.8 / 0.8 ** 0.4), 350, 3200, 0.002, 0.008, amp=0.5)
    slide = fnoise(r, n, lo=150, hi=1800) * swell(n, 0.5, 2.2) * np.exp(0.6 * fnoise(r, n, hi=25))
    out = mixn(n,
               (thump(0.7, 102, 38, 0.05, 0.15, drive=3.2), 0.8),
               (thump(0.3, 230, 120, 0.02, 0.07, drive=1.8), 0.6),
               (burst(r, 0.3, lo=120, hi=1600, att=0.001, tau=0.08), 0.8),
               (click(r, 0.004, lo=1400), 0.3),
               (slide, 0.28), (g, 0.45))
    place(out, thump(0.3, vr(r, 140, 0.15), 62, 0.03, 0.09, drive=2.4), vr(r, 0.19, 0.2), 0.45)
    place(out, burst(r, 0.15, lo=100, hi=1400, att=0.001, tau=0.05), 0.19, 0.3)
    return reverb(r, out, 0.5, 0.2, 4500)


@sfx("near_miss", "combat", -17, 2, "An attack rushes past the ear: air torn open at once, falling in pitch as it goes by, and nothing at the end "
     "of it.", crest=14.0, fade_out=0.06, variants=3)
def near_miss(r):
    n = ns(0.5)
    t = tarr(n)
    top = vr(r, 2900, 0.12)
    f = curve(n, [(0, top), (0.06, top * 0.86), (0.16, top * 0.42), (0.5, top * 0.22)], log=True)
    env = front(n, 0.012, 0.085, 0.16, 1.2, 2.0)
    rush = norm_std(tv_biquad(white(r, n), "bp", f, 2.6)) * env
    second = norm_std(tv_biquad(white(r, n), "bp", 0.5 * f, 2.0)) * env ** 1.2
    whirr = 1 + 0.45 * np.sin(TWO_PI * np.cumsum(curve(n, [(0, 62), (0.5, 30)])) / SR)      # it turns as it passes
    return mixn(n, (rush * whirr, 1.0), (second, 0.55), (fnoise(r, n, lo=5000, hi=10000) * ad(t, 0.006, 0.03), 0.14))


@sfx("body_slam", "combat", -14, 2, "A body thrown against stone: flat heavy smack, the breath knocked out, grit running down the wall.",
     crest=16.0, fade_out=0.08, variants=2)
def body_slam(r):
    n = ns(0.85)
    out = mixn(n, (thump(0.4, vr(r, 170, 0.1), 60, 0.03, 0.09, drive=3.0), 0.9), (thump(0.2, vr(r, 330, 0.1), 165, 0.014, 0.05, drive=2.0), 0.8),
               (burst(r, 0.12, lo=350, hi=3600, att=0.0005, tau=0.030), 1.0), (click(r, 0.003, lo=1500), 0.55),
               (_debris(r, n, 0.05, 0.75, 46, 900, 4600, 0.0015, 0.006, 0.55, 1.5), 0.6))
    place(out, thump(0.2, 210, 110, 0.02, 0.05, drive=1.8), vr(r, 0.085, 0.2), 0.45)       # shoulder, then back
    place(out, burst(r, 0.1, lo=250, hi=1700, att=0.004, tau=0.030), vr(r, 0.085, 0.2), 0.4)
    return reverb(r, out, 0.32, 0.16, 4800)


# ---------------------------------------------------------------------------
# WHAT HIT YOU: one short layer per element, played with hit_light / hit_heavy. Louder and lower with the energy of the hit
# (CombatCues.hit_layer). Each has its own attack: stone cracks, water slaps, ice snaps, fire opens, air pops, current buzzes.
# ---------------------------------------------------------------------------


@sfx("hit_stone", "combat", -16, 3, "Struck by stone: a dense dead knock with two overtones and chips falling after it.", crest=17.0,
     fade_out=0.05, variants=3, group="hit_stone")
def hit_stone(r):
    n = ns(0.5)
    kg = vr(r, 14.0, 0.3)
    out = mixn(n, (knock(r, kg, dead=1.25), 0.9), (thump(0.1, 390, 210, 0.010, 0.024, drive=1.8), 0.75), (burst(r, 0.08, lo=600, hi=3400, att=0.0003, tau=0.012), 0.95), (click(r, 0.002, lo=1500), 0.65),
               (rattle(r, n, 0.04 + np.sort(r.random(20) ** 1.4) * 0.38, 0.02, 0.5), 0.5))
    place(out, knock(r, kg * 0.7), r.uniform(0.008, 0.014), 0.5)
    return reverb(r, out, 0.18, 0.09, 5000)


@sfx("hit_water", "combat", -16, 3, "Struck by water: a flat wet slap that opens downward, drops flung off it.", crest=16.0,
     fade_out=0.06, variants=3, group="hit_water")
def hit_water(r):
    n = ns(0.55)
    dr = drops(r, n, 0.05 + np.sort(r.random(13) ** 1.3) * 0.42, 0.9, 2.8, 0.8)
    crowd = bubbles(r, n, r.exponential(0.055, 260) + 0.002, 0.5, vr(r, 7.0, 0.15), 1.7, 0.10)
    spray = bubbles(r, n, 0.004 + r.exponential(0.07, 420), 0.24, 0.8, 2.0, 0.0)
    return mixn(n, (slap(r, 0.5, vr(r, 0.95, 0.08)), 1.0), (norm_std(crowd), 0.26), (norm_std(spray), 0.13), (dr, 0.55))


@sfx("hit_ice", "combat", -16, 3, "Struck by ice: a glassy snap with splinters.", crest=18.0, fade_out=0.05, variants=3, group="hit_ice")
def hit_ice(r):
    n = ns(0.5)
    b = vr(r, 2350, 0.12)
    out = mixn(n, (click(r, 0.0015, lo=3000), 1.0), (modal(b * np.array([1, 1.53, 2.14, 2.9]), [0.8, 0.7, 0.5, 0.3], [0.028, 0.020, 0.014, 0.010]), 0.6),
               (burst(r, 0.06, lo=2200, hi=9500, att=0.0002, tau=0.010), 0.9), (thump(0.1, 480, 300, 0.01, 0.02), 0.4))
    sp = np.zeros(n)
    crackle(r, sp, 0.015 + np.sort(r.random(40) ** 1.6) * 0.38, 2800, 8500, 0.002, 0.010, amp=0.6)
    return reverb(r, out + 0.5 * sp, 0.2, 0.10, 9000)


@sfx("hit_fire", "combat", -16, 3, "Struck by flame: no click at all, a round gulp of air that flares and spits.", crest=14.0,
     fade_out=0.08, variants=3, group="hit_fire")
def hit_fire(r):
    n = ns(0.6)
    t = tarr(n)
    wall = norm_std(tv_biquad(white(r, n), "lp", curve(n, [(0, 400), (0.03, vr(r, 3200, 0.15)), (0.15, 1100), (0.6, 420)], log=True), 1.0))
    wall *= ad(t, 0.012, 0.10)
    lick = flame(r, n, depth=0.5) * ad(t, 0.03, 0.17)
    return mixn(n, (wall, 0.85), (norm_std(lick), 0.45), (thump(0.25, 220, 92, 0.03, 0.06, att=0.006, drive=1.6), 0.6),
                (snaps(r, n, 0.03 + np.sort(r.random(26) ** 1.2) * 0.5), 0.8))


@sfx("hit_air", "combat", -16, 3, "Struck by wind: a hollow pop, like a sail filling, and the air rushing on past.", crest=15.0,
     fade_out=0.08, variants=3, group="hit_air")
def hit_air(r):
    n = ns(0.55)
    t = tarr(n)
    f = vr(r, 560, 0.12) * np.exp(-t / 0.05) + 210
    pop = np.sin(TWO_PI * np.cumsum(f) / SR) * ad(t, 0.006, 0.050)
    past = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 620), (0.10, 1050), (0.55, 380)], log=True), 3.2)) * ad(t, 0.035, 0.15)
    return mixn(n, (sat(pop, 1.6), 0.9), (past, 0.62), (fnoise(r, n, lo=250, hi=700) * ad(t, 0.006, 0.05), 0.5))


@sfx("hit_bolt", "combat", -16, 3, "Struck by current: a snap and a torn buzz that chatters out.", crest=15.0, fade_out=0.05,
     variants=3, group="hit_bolt")
def hit_bolt(r):
    n = ns(0.45)
    t = tarr(n)
    rate = curve(n, [(0, 210), (0.12, 120), (0.45, 60)], log=True) * np.exp(0.25 * fnoise(r, n, hi=35))
    ph = np.cumsum(rate) / SR
    chat = (np.mod(ph, 1.0) < 0.35).astype(float)
    buzz = fnoise(r, n, lo=1400, hi=8500) * chat * ad(t, 0.001, 0.10)
    hum = sat(np.sin(TWO_PI * ph * 2), 3.0) * ad(t, 0.002, 0.07)
    return mixn(n, (click(r, 0.0015, lo=2500), 1.0), (buzz, 1.0), (hum, 0.35), (burst(r, 0.05, lo=1800, hi=9000, att=0.0002, tau=0.007), 0.8))


# ---------------------------------------------------------------------------
# EARTH
# ---------------------------------------------------------------------------


def _debris(r, n, t0, t1, count, fmin, fmax, tau_min, tau_max, amp=0.5, skew=1.0):
    g = np.zeros(n)
    times = t0 + (t1 - t0) * np.sort(r.random(count) ** skew)
    crackle(r, g, times, fmin, fmax, tau_min, tau_max, amp=amp)
    return g


STONE_MODES = np.array([1.0, 1.62, 2.41, 3.35, 4.6])


def _stone_ring(base, gain=1.0, dur=0.3):
    return gain * modal(base * STONE_MODES, [0.35, 0.26, 0.16, 0.09, 0.05], [0.07, 0.05, 0.036, 0.026, 0.018],
                        dur=dur)


@sfx("stone_rip", "earth", -18, 2, "Stone pulled out of the ground: initial crack then stick-slip grind and a release pop.",
     crest=16.0, fade_out=0.05, variants=2)
def stone_rip(r):
    n = ns(1.0)
    t = tarr(n)
    gr = grind(r, 1.0, [(0, 22), (0.6, 45), (1.0, 60)], 70, 1100)
    env = swell(n, 0.45, 1.7) * (1 + 0.7 * (t < 0.62)) * np.clip((0.97 - t) / 0.1, 0, 1)
    out = mixn(n, (gr * env, 0.75),
               (click(r, 0.003, lo=1400), 1.1),                     # the paving gives on the press
               (burst(r, 0.14, lo=220, hi=2600, att=0.0006, tau=0.032), 1.5),
               (thump(0.25, 190, 80, 0.02, 0.055, drive=2.4), 1.2),
               (_stone_ring(620, 0.7, 0.3), 0.9),
               (_debris(r, n, 0.05, 0.9, 70, 400, 2600, 0.002, 0.009, 0.5, 1.0), 0.5))
    place(out, thump(0.2, 135, 68, 0.03, 0.06, drive=2.5), 0.62, 0.7)
    place(out, click(r, 0.004, lo=1000), 0.62, 0.55)
    place(out, burst(r, 0.15, lo=200, hi=2200, att=0.001, tau=0.04), 0.62, 0.5)
    return reverb(r, out, 0.3, 0.12, 5000)


@sfx("stone_launch", "earth", -18, 3, "Stone thrown: low release thump with grit, then a receding whoosh.",
     crest=16.0, fade_out=0.06, variants=3)
def stone_launch(r):
    n = ns(0.78)
    fl = whoosh(r, 0.78, [(0, 1500), (0.1, 1300), (0.78, 420)], q=1.3, p=0.7, qq=2.6, body=0.5, air=0.1)
    out = mixn(n,
               (thump(0.35, vr(r, 142, 0.14), 55, 0.03, 0.1, drive=3.0), 1.0),
               (burst(r, 0.12, lo=160, hi=2600, att=0.001, tau=0.03), 0.8),
               (click(r, 0.003, lo=1500), 0.45),
               (fl, 0.8),
               (_debris(r, n, 0.0, 0.3, 24, 400, 3000, 0.002, 0.007, 0.5, 1.4), 0.5))
    return reverb(r, out, 0.3, 0.12, 5000)


def _impact(r, kg, n_debris, shatter, dur=0.9):
    n = ns(dur)
    out = mixn(n, (click(r, 0.0022, lo=1800), 0.7), (burst(r, 0.12, lo=500, hi=4600, att=0.0003, tau=0.016), 0.8),
               (thump(0.3, 210 * (20 / kg) ** 0.33, 88, 0.014, 0.05, drive=1.8), 0.85), (burst(r, 0.2, lo=130, hi=800, att=0.0008, tau=0.045), 0.65),
               (rattle(r, n, 0.03 + np.sort(r.random(n_debris) ** 1.9) * 0.62, 0.02, 1.2), 0.55),
               (fnoise(r, n, lo=900, hi=5200) * ad(tarr(n), 0.03, 0.10), 0.045))
    for k, tt in enumerate((0.0, r.uniform(0.007, 0.012), r.uniform(0.022, 0.034))):                # it never lands on one point: two or three corners
        place(out, knock(r, kg * r.uniform(0.7, 1.4)), tt, 0.95 * 0.6 ** k)
        place(out, click(r, 0.0016, lo=1600), tt, 0.35 * 0.6 ** k)
    if shatter:
        for tt, g in ((0.012, 0.6), (0.031, 0.45), (0.055, 0.3)):
            place(out, click(r, 0.003, lo=1000), tt, g)
            place(out, knock(r, kg * 0.25, 1.4), tt, 0.7 * g)
        place(out, burst(r, 0.12, lo=700, hi=4800, att=0.0004, tau=0.03), 0.014, 0.4)
    return reverb(r, out, 0.4, 0.15, 5200)


@sfx("stone_impact_1", "earth", -14, 4, "Boulder/stone hit: solid body thud, dead stone ring, a spray of debris.",
     crest=17.0, group="stone_impact")
def stone_impact_1(r):
    return _impact(r, 24.0, 30, False)


@sfx("stone_impact_2", "earth", -14, 4, "Stone hit, cracking/crumbling variant: split-crack, lower thump, more debris.",
     crest=17.0, group="stone_impact")
def stone_impact_2(r):
    return _impact(r, 30.0, 85, True, 0.9)


@sfx("stone_impact_3", "earth", -14, 4, "Stone hit, dry variant: a flat slap of rock on rock, short, with a skittering chip.",
     crest=17.0, group="stone_impact")
def stone_impact_3(r):
    x = _impact(r, 15.0, 40, False, 0.8)
    for k, tt in enumerate((0.11, 0.19, 0.25, 0.295, 0.33)):                                       # one chip skips away
        place(x, knock(r, 0.35), tt, 0.32 * 0.75 ** k, check=False)
    return x


@sfx("stone_roll_loop", "earth", -24, 2, "Boulder rolling: lumpy low rumble, gritty mids, pebble ticks (loop 2.0 s).",
     loop=True, crest=12.0)
def stone_roll_loop(r):
    L = 2.0
    n = ns(L)
    k = 7
    rot = 0.5 + 0.5 * lfo(n, k, r.uniform(0, TWO_PI))
    low = snoise(r, n, mprod(m_lp(170, 3), m_hp(30, 2))) * (0.55 + 0.45 * rot) * loop_mod(r, n, 4, 0.3)
    mid = snoise(r, n, m_bp(250, 1900)) * (0.30 + 0.70 * rot ** 1.5) * loop_mod(r, n, 12, 0.45)
    grit = snoise(r, n, m_bp(1800, 6000)) * (0.25 + 0.75 * rot ** 2) * loop_mod(r, n, 25, 0.6)
    th = np.zeros(n)
    for i in range(k):
        tt = (i + r.uniform(-0.12, 0.12)) / k * L
        place(th, thump(0.18, r.uniform(95, 125), r.uniform(58, 72), 0.02, 0.05, drive=2.0), tt,
              r.uniform(0.55, 1.0), wrap=True)
    peb = np.zeros(n)
    crackle(r, peb, strat(r, 50, L), 700, 4200, 0.002, 0.006, amp=0.5, wrap=True)
    out = mixn(n, (low, 1.0), (mid, 0.55), (grit, 0.17), (th, 0.9), (peb, 0.35))
    return warm(out, 1.6)


@sfx("wall_raise", "earth", -14, 2, "Stone wall rising: a short tearing rush out of the ground, the slam as it "
     "stands (0.13 s), then rubble settling at its foot.",
     crest=17.0, fade_out=0.07)
def wall_raise(r):
    n = ns(1.2)
    t = tarr(n)
    slam_t = 0.134                    # the wall is up after 0.14 s (EarthWallView): the slam is that moment, not half a second later
    pre = np.clip(t / slam_t, 0, 1) ** 0.8 * np.clip((slam_t + 0.05 - t) / 0.05, 0, 1)
    gr = grind(r, 1.2, [(0, 60), (slam_t, 130), (1.2, 20)], 160, 2400, tau=(0.004, 0.014))
    rum = fnoise(r, n, lo=90, hi=420, order=2)
    settle = np.clip((t - slam_t) / 0.03, 0, 1) * np.exp(-np.maximum(t - slam_t, 0) / 0.26)
    out = mixn(n, (gr * pre, 0.62), (rum * pre, 0.45), (rum * settle * np.exp(0.5 * fnoise(r, n, hi=30)), 0.42), (gr * settle, 0.22),
               (click(r, 0.003, lo=1500), 0.45), (burst(r, 0.08, lo=300, hi=2600, att=0.0006, tau=0.018), 0.4))
    place(out, thump(0.5, 140, 48, 0.04, 0.10, drive=4.0), slam_t, 1.0)
    place(out, thump(0.25, 290, 140, 0.02, 0.09, drive=2.4), slam_t, 1.3)
    place(out, click(r, 0.004, lo=1400), slam_t, 0.65)
    place(out, burst(r, 0.3, lo=90, hi=2600, att=0.0008, tau=0.09), slam_t, 1.0)
    place(out, _stone_ring(300, 1.0, 0.4), slam_t, 0.5)
    place(out, _debris(r, ns(0.9), 0.0, 0.8, 60, 300, 3000, 0.002, 0.01, 0.5, 1.7), slam_t + 0.02, 0.6)
    return reverb(r, out, 0.3, 0.14, 4500)


@sfx("wall_crumble", "earth", -16, 2, "Wall collapsing: cracks, falling blocks, dense then thinning rubble and dust.",
     crest=17.0, fade_out=0.08)
def wall_crumble(r):
    n = ns(1.3)
    t = tarr(n)
    rum = fnoise(r, n, hi=320, order=2) * ad(t, 0.03, 0.30) * np.exp(0.5 * fnoise(r, n, hi=40))
    out = mixn(n, (rum, 0.9),
               (_debris(r, n, 0.0, 1.0, 230, 250, 3600, 0.002, 0.012, 0.6, 1.9), 0.75),
               (fnoise(r, n, lo=2500, hi=8000) * ad(t, 0.1, 0.3), 0.07))
    for tt, g in ((0.0, 1.5), (0.05, 0.7), (0.11, 0.7)):
        place(out, click(r, 0.004, lo=1200), tt, g)
        place(out, _stone_ring(r.uniform(420, 700), 0.8, 0.25), tt, 0.4)
    for tt, g in zip((0.08, 0.22, 0.4, 0.62), (1.0, 0.7, 0.5, 0.32)):
        place(out, thump(0.3, r.uniform(95, 125), r.uniform(48, 62), 0.03, 0.09, drive=2.8), tt, g)
        place(out, burst(r, 0.12, lo=100, hi=1800, att=0.001, tau=0.03), tt, 0.6 * g)
    return reverb(r, out, 0.3, 0.12, 4500)


# ---------------------------------------------------------------------------
# THERMAL / LAVA
# ---------------------------------------------------------------------------


@sfx("heat_crackle_loop", "thermal", -28, 2, "Stone heating: ticks, resonant cracks, faint sizzle (loop 2.0 s).",
     loop=True, crest=14.0)
def heat_crackle_loop(r):
    L = 2.0
    n = ns(L)
    ticks = np.zeros(n)
    crackle(r, ticks, strat(r, 36, L), 2200, 7500, 0.0006, 0.0025, amp=1.0, power=2.5, wrap=True)
    cracks = np.zeros(n)
    crackle(r, cracks, strat(r, 14, L), 500, 1700, 0.005, 0.016, amp=1.0, power=1.0, wrap=True)
    big = np.zeros(n)
    crackle(r, big, strat(r, 6, L), 380, 900, 0.018, 0.035, amp=0.8, power=0.8, wrap=True)
    sizzle = snoise(r, n, m_bp(4500, 10500)) * loop_mod(r, n, 18, 0.9)
    warm = snoise(r, n, mprod(m_lp(140, 3), m_hp(45))) * loop_mod(r, n, 1.5, 0.4)
    out = mixn(n, (ticks, 0.55), (cracks, 0.65), (big, 0.5), (sizzle, 0.045), (warm, 0.10))
    return out


@sfx("melt_rise", "thermal", -20, 2, "Stone giving way to melt: the rock groans and slackens, the grain blurs into a thick bubbling "
     "glow that swells and stays under the pour that follows.", fade_out=0.12, variants=2)
def melt_rise(r):
    n = ns(1.15)
    t = tarr(n)
    slack = np.clip(t / 0.75, 0, 1)
    groan = grind(r, 1.15, [(0, 75), (0.45, 30), (1.15, 14)], 160, 900) * (1 - slack) ** 0.8
    f = curve(n, [(0, vr(r, 190, 0.1)), (0.5, 120), (1.15, 82)], log=True) * np.exp(0.02 * fnoise(r, n, hi=12))
    moan = sat(np.sin(TWO_PI * np.cumsum(f) / SR) + 0.5 * np.sin(TWO_PI * np.cumsum(2.02 * f) / SR) + 0.3 * np.sin(TWO_PI * np.cumsum(3.1 * f) / SR), 1.8)
    env = swell(n, 1.6, 1.0) * np.clip((1.15 - t) / 0.15, 0, 1)
    glow = norm_std(tv_biquad(white(r, n), "lp", curve(n, [(0, 200), (0.8, 2600), (1.15, 1700)], log=True), 0.9)) * env
    glow *= 1 + 0.45 * fnoise(r, n, hi=16)
    bub = np.zeros(n)
    for tt in np.sort(0.25 + 0.75 * r.random(18) ** 0.8):
        place(bub, dsine(r.uniform(110, 420), r.uniform(0.03, 0.07), g=0.5), tt, r.uniform(0.4, 1.0), check=False)
        place(bub, burst(r, 0.05, lo=300, hi=1500, att=0.001, tau=0.010), tt + 0.04, r.uniform(0.1, 0.4), check=False)
    tk = np.zeros(n)
    crackle(r, tk, np.sort(r.uniform(0.0, 1.0, 34)), 1400, 5500, 0.0008, 0.004, amp=0.8)
    return mixn(n, (filt(norm_std(groan), "hp", 260), 0.85), (filt(moan * env, "hp", 200), 0.30), (filt(glow, "hp", 420), 0.65), (sat(bub, 1.5), 0.8), (tk, 0.35))


def _bubbles(r, n, times, flo, fhi, tau_lo, tau_hi, g, amp=1.0, wrap=False, pop=0.0):
    b = np.zeros(n)
    for tt in times:
        f = float(np.exp(r.uniform(np.log(flo), np.log(fhi))))
        tau = r.uniform(tau_lo, tau_hi)
        a = amp * r.uniform(0.45, 1.0)
        add_at(b, dsine(f, tau, g=g), int(tt * SR), a, wrap)
        if pop:
            add_at(b, burst(r, 0.05, hi=700, att=0.001, tau=0.012), int((tt + tau * 0.9) * SR), a * pop, wrap)
    return b


@sfx("lava_bubble_loop", "thermal", -24, 2, "Thick, low viscous bubbling with soft pops and faint crackle (loop 2.0 s).",
     loop=True, crest=12.0)
def lava_bubble_loop(r):
    L = 2.0
    n = ns(L)
    m = 19
    times = (np.arange(m) + r.uniform(0.1, 0.9, m)) / m * L
    bub = _bubbles(r, n, times, 85, 300, 0.05, 0.12, 0.4, 1.0, wrap=True, pop=0.5)
    big = _bubbles(r, n, (np.arange(4) + r.uniform(0.2, 0.8, 4)) / 4 * L, 55, 95, 0.12, 0.18, 0.3, 0.8, wrap=True,
                   pop=0.3)
    drone = snoise(r, n, mprod(m_lp(130, 3), m_hp(35))) * loop_mod(r, n, 1.2, 0.35)
    gurgle = snoise(r, n, m_bp(180, 700)) * loop_mod(r, n, 6, 0.9)
    cr = np.zeros(n)
    crackle(r, cr, strat(r, 12, L), 1200, 4200, 0.001, 0.004, amp=0.7, wrap=True)
    mids = snoise(r, n, m_bp(320, 1300)) * loop_mod(r, n, 9, 1.0)
    out = mixn(n, (bub, 1.0), (big, 0.7), (drone, 0.34), (gurgle, 0.3), (mids, 0.16), (cr, 0.16))
    return filt_loop(warm(out, 1.8), "lp", 2600, 2)


@sfx("lava_wave_loop", "thermal", -22, 2, "Rushing viscous lava flow: dark thick surge with slow swells and slow "
     "gurgle (loop 2.0 s).", loop=True, crest=12.0)
def lava_wave_loop(r):
    L = 2.0
    n = ns(L)
    ph = r.uniform(0, TWO_PI)
    surge = 0.62 + 0.38 * lfo(n, 1, ph) + 0.18 * lfo(n, 3, ph * 1.7)
    brown = snoise(r, n, mprod(m_pow(-1.0), m_lp(900, 2), m_hp(28, 2)))
    body = tv_loop(brown, "lp", 260 + 520 * (0.5 + 0.5 * lfo(n, 1, ph + 1.1)), 0.9)
    mid = snoise(r, n, m_bp(130, 520)) * loop_mod(r, n, 9, 0.9)
    thick = tv_loop(snoise(r, n, m_bp(60, 400)), "bp", 120 + 140 * (0.5 + 0.5 * lfo(n, 2, ph)), 3.0)
    bub = _bubbles(r, n, (np.arange(6) + r.uniform(0.2, 0.8, 6)) / 6 * L, 60, 200, 0.06, 0.14, 0.35, 1.0, wrap=True,
                   pop=0.2)
    cr = np.zeros(n)
    crackle(r, cr, strat(r, 9, L), 1000, 3500, 0.001, 0.004, amp=0.6, wrap=True)
    rush = snoise(r, n, m_bp(350, 1500)) * loop_mod(r, n, 14, 0.8)
    out = mixn(n, (body, 0.8), (mid, 0.6), (thick, 0.5), (bub, 0.55), (rush, 0.16), (cr, 0.14))
    out = out * np.clip(surge, 0.05, None)
    return filt_loop(warm(out, 1.9), "lp", 2200, 2)


@sfx("lava_splat", "thermal", -16, 3, "Lava poured onto the ground: wet slap, low thud, viscous blobs and sizzle.",
     crest=15.0, fade_out=0.06, variants=2)
def lava_splat(r):
    n = ns(0.7)
    t = tarr(n)
    bub = np.zeros(n)
    for tt, g in zip((0.06, 0.13, 0.2, 0.3, 0.42), (1.0, 0.8, 0.7, 0.5, 0.35)):
        place(bub, dsine(r.uniform(90, 240), r.uniform(0.05, 0.09), g=0.4), tt, g)
        place(bub, burst(r, 0.05, hi=700, att=0.001, tau=0.012), tt + 0.05, 0.3 * g)
    tk = np.zeros(n)
    crackle(r, tk, np.sort(r.uniform(0.05, 0.6, 18)), 1300, 5000, 0.001, 0.004, amp=0.6)
    out = mixn(n,
               (burst(r, 0.25, lo=150, hi=2300, att=0.002, tau=0.05), 1.0),
               (thump(0.4, 108, 48, 0.035, 0.10, drive=2.6), 0.55),
               (sat(bub, 1.5), 0.6),
               (fnoise(r, n, lo=3500, hi=9500) * ad(t, 0.01, 0.2), 0.18),
               (tk, 0.35),
               (_debris(r, n, 0.01, 0.2, 18, 300, 2400, 0.003, 0.012, 0.4, 1.0), 0.4))
    return reverb(r, filt(out, "lp", 6000, 2), 0.25, 0.1, 4000)


@sfx("crust_hiss", "thermal", -26, 2, "Melt setting to rock: a low sizzle that dries out while the skin ticks and clinks as it "
     "shrinks. Darker and drier than the steam of a quench.", fade_out=0.1, variants=2)
def crust_hiss(r):
    n = ns(1.1)
    t = tarr(n)
    fizz = np.exp(0.8 * fnoise(r, n, hi=55)) * ad(t, 0.02, 0.33)
    hiss = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 4200), (0.4, 2600), (1.1, 1500)], log=True), 0.9))
    tk = np.zeros(n)
    crackle(r, tk, np.sort(r.random(46) ** 1.3) * 1.0, 1100, 4200, 0.0008, 0.004, amp=1.0, power=2.5)
    clink = np.zeros(n)
    for tt in np.sort(r.uniform(0.18, 0.95, 5)):                 # skin plates snapping tight
        b = r.uniform(900, 1700)
        place(clink, modal([b, b * 2.32, b * 3.9], [1.0, 0.5, 0.25], [0.020, 0.012, 0.007]), tt, r.uniform(0.4, 1.0), check=False)
    body = fnoise(r, n, lo=220, hi=900) * ad(t, 0.02, 0.25)
    return mixn(n, (hiss * fizz, 0.55), (tk, 0.6), (clink, 0.55), (body, 0.35))


@sfx("cool_crack", "thermal", -20, 3, "Rock cracking as it sets: quick series of dwindling resonant cracks and a tiny "
     "settle.", crest=15.0, fade_out=0.05, variants=2)
def cool_crack(r):
    n = ns(0.85)
    out = np.zeros(n)
    for tt, g in zip((0.0, 0.07, 0.152, 0.3), (1.0, 0.72, 0.5, 0.3)):
        place(out, click(r, 0.002, lo=1800), tt, 0.8 * g)
        place(out, dsine(r.uniform(1200, 3200), r.uniform(0.012, 0.03), phase=r.uniform(0, 6)), tt, 0.6 * g)
        place(out, dsine(r.uniform(280, 420), 0.03, phase=1.0), tt, 0.45 * g)
        place(out, dsine(r.uniform(4200, 6500), 0.05), tt, 0.10 * g)
    tk = np.zeros(n)
    crackle(r, tk, r.uniform(0.0, 0.4, 14), 2000, 6500, 0.0006, 0.002, amp=0.5)
    place(out, thump(0.2, 100, 62, 0.03, 0.07, drive=2.0), 0.34, 0.3)
    return out + 0.5 * tk


@sfx("heat_draw_loop", "thermal", -24, 2, "Tonal inward-pulling whoosh: endlessly rising Shepard glide under a "
     "breathy inhale (loop 2.0 s).", loop=True, crest=12.0)
def heat_draw_loop(r):
    L = 2.0
    n = ns(L)
    tonal = shepard(L, 27.5, 10, 520.0, 1.05, harm=((1, 1.0), (2, 0.18), (3, 0.08)))
    br = snoise(r, n, m_bp(350, 2800)) * (0.7 + 0.3 * lfo(n, 1, 0.8)) * loop_mod(r, n, 7, 0.25)
    xs = np.arange(n) / n
    sw = np.zeros(n)
    for off in (0.0, 0.5):   # two sweeps half a loop apart, each windowed to silence where it wraps
        xo = (xs + off) % 1.0
        sw += tv_loop(snoise(r, n, m_bp(200, 5000)), "bp", 300 * 2 ** (3.2 * xo), 4.0) * np.sin(np.pi * xo)
    hot = snoise(r, n, m_bp(2500, 7000)) * loop_mod(r, n, 12, 0.5)
    out = mixn(n, (norm_std(tonal), 1.0), (br, 0.22), (norm_std(sw), 0.22), (hot, 0.02))
    return warm(out, 1.3)


@sfx("vent_heat", "thermal", -18, 2, "Exhaling flame burst: soft-attack breathy roar with pressure thump and "
     "dwindling crackle.", crest=15.0, fade_out=0.1)
def vent_heat(r):
    n = ns(0.88)
    t = tarr(n)
    push = norm_std(tv_biquad(white(r, n), "lp", curve(n, [(0, 2500), (0.12, 2000), (0.88, 520)], log=True), 0.7)) * ad(t, 0.030, 0.17)
    burn = norm_std(flame(r, n, depth=0.45)) * ad(t, 0.05, 0.27)
    out = mixn(n, (push, 0.8), (burn, 0.75), (snaps(r, n, poisson(r, 0.8, 38, lambda x: np.exp(-x / 0.4))), 0.8))
    place(out, thump(0.3, 84, 50, 0.04, 0.11, drive=2.0), 0.010, 0.75)
    return reverb(r, out, 0.3, 0.1, 4500)


# ---------------------------------------------------------------------------
# WATER / ICE
# ---------------------------------------------------------------------------


@sfx("water_draw_loop", "water", -24, 2, "Water being drawn in: flowing band, rolling swirl resonance, bubbly plinks "
     "(loop 2.0 s).", loop=True, crest=12.0)
def water_draw_loop(r):
    L = 2.0
    n = ns(L)
    glug = np.concatenate([tt + np.sort(r.random(9)) * 0.085 for tt in strat(r, 11, L)])       # air rushes in where water leaves: in gulps
    deep = bubbles(r, n, glug, 2.2, 10.0, 1.4, 0.16, 0.8, 0.45, wrap=True)
    run = 0.5 + 0.5 * lfo(n, 2, r.uniform(0, 6))
    t = r.uniform(0, L, 5200)
    t = t[r.random(len(t)) < 0.35 + 0.65 * run[(t * SR).astype(int)]]
    stream = bubbles(r, n, t, 0.45, 4.5, 2.1, 0.06, wrap=True)
    foam = bubbles(r, n, strat(r, 4000, L), 0.22, 0.9, 2.0, 0.0, wrap=True)
    fall = drops(r, n, strat(r, 17, L), 1.0, 2.6, 1.0, wrap=True)
    wash = snoise(r, n, m_bp(260, 1500)) * loop_mod(r, n, 8, 0.5)
    return mixn(n, (norm_std(deep), 0.55), (norm_std(stream), 0.70), (fall, 1.1), (wash, 0.20), (norm_std(foam), 0.20))


@sfx("water_whip", "water", -18, 3, "Water lash: the wet crack on the strike itself, the sheet rushing out behind it, then droplet spray.",
     crest=17.0, fade_out=0.06, variants=3)
def water_whip(r):
    n = ns(0.46)
    t = tarr(n)
    cr = vr(r, 0.010, 0.3)
    out = np.zeros(n)
    place(out, slap(r, 0.3, 0.62, 1.7), cr, 1.0)
    place(out, click(r, 0.0016, lo=2600), cr, 0.8)
    torn = np.clip(1.0 + 0.9 * fnoise(r, n, hi=90), 0.05, None)                                  # the rope of water tears into drops as it flies
    rope = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, vr(r, 2600, 0.12)), (0.09, 1700), (0.46, 620)], log=True), 1.2))
    out += 0.42 * rope * torn * front(n, 0.010, 0.075, 0.22, 1.3, 2.2)
    out += 0.26 * norm_std(bubbles(r, n, cr + r.exponential(0.075, 420), 0.32, 4.0, 1.9, 0.08))
    out += drops(r, n, np.sort(r.uniform(cr + 0.07, 0.41, 9)), 0.8, 2.2, 0.55)
    return out * np.clip((0.46 - t) / 0.02, 0, 1)


@sfx("water_splash", "water", -16, 3, "Splash: bright noise burst that darkens, droplet/bubble scatter, watery body.",
     crest=15.0, fade_out=0.08, variants=3)
def water_splash(r):
    n = ns(0.8)
    dive = bubbles(r, n, 0.012 + r.exponential(0.075, 150), 1.6, vr(r, 11.0, 0.12), 1.3, 0.14, 0.6)     # what the body drags under
    crowd = bubbles(r, n, r.exponential(0.13, 900), 0.4, 3.5, 2.0, 0.08)
    foam = bubbles(r, n, r.exponential(0.16, 1800), 0.22, 0.9, 2.0, 0.0)
    fall = drops(r, n, 0.12 + np.sort(r.beta(1.6, 2.6, 26)) * 0.62, 0.9, 3.0, 0.75)
    return reverb(r, mixn(n, (slap(r, 0.6, 1.15, 1.3), 1.0), (norm_std(dive), 0.24), (norm_std(crowd), 0.27), (norm_std(foam), 0.17), (fall, 0.75)), 0.3, 0.09, 6500)


@sfx("water_shield_loop", "water", -26, 2, "A body of water held in the air: it sways and laps over itself and drips "
     "(loop 2.0 s).", loop=True, crest=11.0)
def water_shield_loop(r):
    L = 2.0
    n = ns(L)
    ph = r.uniform(0, TWO_PI)
    sway = np.clip(lfo(n, 3, ph), 0, 1) ** 1.6                                                    # it swings back and forth and laps over itself
    t = r.uniform(0, L, 3600)
    t = t[r.random(len(t)) < 0.10 + 0.90 * sway[(t * SR).astype(int)]]
    lap = bubbles(r, n, t, 0.7, 7.5, 1.8, 0.10, 0.5, wrap=True)
    heave = tv_loop(snoise(r, n, m_bp(90, 2600)), "bp", 330 * 2 ** (0.8 * lfo(n, 3, ph - 0.5)), 1.6) * (0.15 + 0.85 * sway)
    drip = drops(r, n, strat(r, 9, L), 1.2, 3.0, 1.0, wrap=True)
    skin = bubbles(r, n, strat(r, 500, L), 0.3, 0.9, 2.0, 0.0, wrap=True)
    return mixn(n, (norm_std(lap), 0.62), (norm_std(heave), 0.34), (drip, 1.5), (norm_std(skin), 0.07))


@sfx("freeze", "water", -20, 2, "Water crystallizing: dense glassy crunch grains, icy twinkles, cold hiss "
     "(~0.9 s).", crest=15.0, fade_out=0.08)
def freeze(r):
    n = ns(1.3)
    t = tarr(n)
    g = np.zeros(n)
    times = []
    while len(times) < 220:
        tt = r.uniform(0, 0.85)
        if r.random() < np.interp(tt, [0, 0.2, 0.55, 0.85], [0.5, 1.0, 0.5, 0.1]):
            times.append(tt)
    crackle(r, g, np.sort(times), 2500, 9500, 0.0005, 0.003, amp=1.0, power=1.6)
    crunch = fnoise(r, n, lo=2200, hi=8000) * np.clip(fnoise(r, n, hi=140) * 1.2 + 0.1, 0, None) ** 1.5
    crunch *= np.interp(t, [0, 0.2, 0.6, 0.9], [0.5, 1.0, 0.5, 0.0])
    tw = np.zeros(n)
    for tt in np.sort(r.uniform(0.08, 0.7, 9)):
        place(tw, dsine(float(r.choice([3520.0, 4699.0, 5274.0, 7040.0, 3951.0])), r.uniform(0.05, 0.12)), tt,
              r.uniform(0.3, 0.8))
    low = fnoise(r, n, lo=300, hi=1500) * ad(t, 0.01, 0.18)
    cold = fnoise(r, n, lo=5000, hi=10000) * swell(n, 1.0, 1.4)
    out = mixn(n, (g, 0.55), (crunch, 0.26), (tw, 0.40), (low, 0.2), (cold, 0.07))
    return reverb(r, out, 0.4, 0.15, 9000)


@sfx("ice_shatter", "water", -15, 3, "Ice breaking: bright crack, small body knock, shower of glassy shards.",
     crest=17.0, fade_out=0.08, variants=2)
def ice_shatter(r):
    n = ns(0.86)
    t = tarr(n)
    times = np.sort(r.exponential(0.2, 130))
    times = times[times < 0.72]
    shards = np.zeros(n)
    crackle(r, shards, times, 2000, 11000, 0.003, 0.025, amp=1.0, power=1.4)
    tink = np.zeros(n)
    crackle(r, tink, np.sort(r.uniform(0.02, 0.5, 13)), 3000, 7500, 0.05, 0.12, amp=1.0, power=0.8)
    out = mixn(n,
               (click(r, 0.002, lo=2500), 1.0),
               (burst(r, 0.1, lo=1500, hi=10000, att=0.0003, tau=0.014), 1.0),
               (thump(0.2, 210, 90, 0.015, 0.05, drive=1.6), 0.5),
               (shards, 0.6), (tink, 0.22),
               (fnoise(r, n, lo=6000) * ad(t, 0.002, 0.12), 0.14))
    return reverb(r, out, 0.45, 0.2, 9000)


@sfx("ice_melt_drip", "water", -26, 3, "Three melting drips with a faint trickle and small-room echo.",
     fade_out=0.08)
def ice_melt_drip(r):
    n = ns(0.78)
    t = tarr(n)
    out = np.zeros(n)
    for tt, f, g in ((0.02, 1050, 1.0), (0.27, 1450, 0.72), (0.52, 880, 0.52)):
        place(out, dsine(f, 0.045, g=0.9, g_tau=0.03), tt, g)
        place(out, dsine(f * 2.01, 0.022, g=0.9, g_tau=0.03), tt, 0.28 * g)
        place(out, burst(r, 0.02, lo=2500, hi=7000, att=0.0002, tau=0.0025), tt, 0.25 * g)
    trick = fnoise(r, n, lo=1200, hi=5000) * np.exp(0.8 * fnoise(r, n, hi=25)) * ad(t, 0.02, 0.4)
    return reverb(r, out + 0.06 * trick, 0.35, 0.28, 6500, 0.012)


@sfx("steam_hiss", "water", -24, 2, "Quench: water flashing to steam on something hot. A hard spit, a screaming jet that spreads and "
     "falls, sputtering that slows, then a soft white tail.", fade_out=0.12, variants=3, max_dur=1.3)
def steam_hiss(r):
    n = ns(1.25)
    t = tarr(n)
    jet = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 7800), (0.10, 5200), (0.5, 3600), (1.25, 2300)], log=True), 0.7))
    whistle = np.zeros(n)
    for f0, a in ((vr(r, 2900, 0.12), 1.0), (vr(r, 4300, 0.12), 0.6)):          # the narrow scream inside the jet
        whistle += a * norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, f0 * 1.25), (0.12, f0), (0.6, f0 * 0.62), (1.25, f0 * 0.5)], log=True), 14.0))
    rate = curve(n, [(0, 46), (0.3, 26), (1.25, 9)], log=True)
    sput = 0.62 + 0.38 * np.sin(TWO_PI * np.cumsum(rate * np.exp(0.25 * fnoise(r, n, hi=9))) / SR)
    env = ad(t, 0.004, 0.09) * 0.8 + ad(t, 0.02, 0.38)
    soft = fnoise(r, n, lo=700, hi=2600) * ad(t, 0.08, 0.32)
    boil = _bubbles(r, n, np.sort(r.random(26) ** 1.4 * 0.9), 260, 1100, 0.010, 0.030, 0.6, 0.35)
    out = mixn(n, (jet * env * sput, 0.8), (whistle * ad(t, 0.012, 0.16) * sput, 0.26), (soft, 0.30), (boil, 0.45))
    place(out, burst(r, 0.05, lo=1500, hi=9000, att=0.0004, tau=0.008), 0.0, 1.6)
    return out


# ---------------------------------------------------------------------------
# FIRE
# ---------------------------------------------------------------------------


@sfx("fire_jab", "fire", -18, 3, "Quick flame punch: sharp flare burst, snappy thump, pops and a short ember tail.",
     crest=16.0, fade_out=0.04, variants=3)
def fire_jab(r):
    n = ns(0.32)
    t = tarr(n)
    flare = norm_std(tv_biquad(white(r, n), "lp", curve(n, [(0, vr(r, 5200, 0.15)), (0.10, vr(r, 1700, 0.2)), (0.32, 520)], log=True), 0.8)) * ad(t, 0.0014, 0.055)
    lick = flame(r, n, depth=0.5) * ad(t, 0.02, 0.095)
    return mixn(n, (flare, 0.85), (norm_std(lick), 0.38), (thump(0.2, vr(r, 160, 0.15), 78, 0.02, 0.05, drive=2.0), 0.8),
                (click(r, 0.002, lo=2800), 0.3), (snaps(r, n, np.sort(r.uniform(0.01, 0.24, 12))), 0.7))


@sfx("fire_charge_loop", "fire", -22, 1, "Fire energy building: low roar with flutter, flame hiss and crackle, "
     "subtle rising tone (loop 2.0 s).", loop=True, crest=12.0)
def fire_charge_loop(r):
    L = 2.0
    n = ns(L)
    rise = shepard(L, 27.5, 10, 330.0, 0.9, harm=((1, 1.0), (2, 0.3)))
    out = mixn(n, (norm_std(flame(r, n, wrap=True, depth=0.42)), 1.0), (snaps(r, n, np.sort(r.uniform(0, L, 40)), wrap=True), 1.5), (norm_std(rise), 0.11))
    return warm(out, 1.2)


@sfx("fire_release", "fire", -12, 2, "Fire blast release: pressure thump, wide roar that falls in pitch, whoosh, "
     "crackle tail.", crest=16.0, fade_out=0.1, variants=2)
def fire_release(r):
    n = ns(1.4)
    t = tarr(n)
    roar = norm_std(tv_biquad(white(r, n), "lp", curve(n, [(0, 4800), (0.25, 1700), (1.05, 460)], log=True), 0.7)) * ad(t, 0.012, 0.20)
    burn = norm_std(flame(r, n, depth=0.5)) * ad(t, 0.05, 0.34)
    out = mixn(n, (roar, 1.0), (burn, 0.72), (snaps(r, n, poisson(r, 1.15, 60, lambda x: np.exp(-x / 0.45))), 1.1),
               (thump(0.5, 98, 42, 0.04, 0.14, drive=2.8), 1.05), (click(r, 0.003, lo=2000), 0.3))
    return reverb(r, out, 0.5, 0.16, 4500)


@sfx("fire_ignite", "fire", -18, 3, "Ignition: a spark, and the air itself catches in one round 'fwoomp' "
     "that flutters out.", crest=15.0, fade_out=0.08, variants=3)
def fire_ignite(r):
    n = ns(0.85)
    t = tarr(n)
    out = np.zeros(n)
    place(out, click(r, 0.0015, lo=3000), 0.0, 0.7)
    for k in range(4):
        place(out, dsine(r.uniform(3800, 6400), 0.002), 0.004 + 0.007 * k, 0.5 * 0.75 ** k)
    at = vr(r, 0.014, 0.2)
    m = n - ns(at)
    tt = tarr(m)
    wall = norm_std(tv_biquad(white(r, m), "lp", curve(m, [(0, 260), (0.035, 4200), (0.16, 1500), (0.7, 500)], log=True), 1.0))
    rate = curve(m, [(0, 34), (0.2, 22), (0.8, 13)], log=True)
    flut = 1 + 0.42 * np.sin(TWO_PI * np.cumsum(rate * np.exp(0.2 * fnoise(r, m, hi=8))) / SR) * np.clip(tt / 0.1, 0, 1)
    place(out, wall * ad(tt, 0.022, 0.17) * flut, at, 1.0, check=False)
    place(out, thump(0.35, 205, 74, 0.05, 0.10, att=0.008, drive=2.4), at, 1.0, check=False)
    tk = np.zeros(n)
    crackle(r, tk, np.sort(r.uniform(0.12, 0.7, 26)), 1300, 5500, 0.0008, 0.004, amp=0.8)
    return reverb(r, out + 0.5 * tk, 0.25, 0.08, 5000)


# ---------------------------------------------------------------------------
# LIGHTNING
# ---------------------------------------------------------------------------


def _crack(r, n, at=0.0, gain=1.0, zap_up=False):
    out = np.zeros(n)
    place(out, burst(r, 0.02, lo=500, att=0.0001, tau=0.0004), at, 1.0 * gain)
    place(out, burst(r, 0.15, lo=1200, hi=15000, att=0.0002, tau=0.011), at, 1.0 * gain)
    place(out, burst(r, 0.2, lo=600, hi=9000, att=0.0003, tau=0.034), at + 0.018, 0.65 * gain)
    zl = ns(0.25)
    tz = tarr(zl)
    fz = 1200 * 5 ** (np.exp(-tz / 0.02)) if not zap_up else 1000 * 5 ** (1 - np.exp(-tz / 0.03))
    zap = np.sin(TWO_PI * np.cumsum(fz) / SR) * ad(tz, 0.0005, 0.04)
    place(out, zap, at, 0.38 * gain)
    return out


@sfx("lightning_charge_loop", "lightning", -24, 1, "Building electrical buzz: beating mains-style hum, bright spark "
     "ticks and a rising whine (loop 2.0 s).", loop=True, crest=12.0)
def lightning_charge_loop(r):
    L = 2.0
    n = ns(L)
    t = np.arange(n) / SR
    ph = r.uniform(0, TWO_PI)
    b1 = harm_osc(np.full(n, 100.0), 45, 0.75, phase0=2.1)
    b2 = harm_osc(np.full(n, 123.0), 38, 0.8, phase0=1.3)
    form = 900 * 2 ** (1.3 * (0.5 + 0.5 * lfo(n, 2, ph)))
    buzz = tv_loop(b1 + 0.8 * b2, "bp", form, 1.6)
    grit = snoise(r, n, m_bp(1500, 8000)) * (0.5 + 0.5 * loop_mod(r, n, 60, 1.0))
    sp = np.zeros(n)
    times = []
    while len(times) < 70:
        tt = r.uniform(0, L)
        if r.random() < 0.2 + 0.8 * (0.5 + 0.5 * np.sin(TWO_PI * tt / L + ph)):
            times.append(tt)
    crackle(r, sp, np.array(times), 2500, 11000, 0.0004, 0.0015, amp=1.0, power=1.8, wrap=True)
    rise = shepard(L, 27.5, 10, 1700.0, 0.8)
    whine = np.sin(TWO_PI * 3200.0 * t) * (0.4 + 0.6 * lfo(n, 8, 0.5) ** 2)
    out = mixn(n, (norm_std(buzz), 1.0), (grit, 0.10), (sp, 0.5), (norm_std(rise), 0.22), (whine, 0.02))
    out = out * (0.8 + 0.2 * lfo(n, 4, ph))
    return warm(out, 1.6)


def _buzz_tail(r, n, f_pts, form_pts, q, tau, am_depth, nh=40):
    t = tarr(n)
    f = curve(n, f_pts, log=True)
    osc = harm_osc(f, nh, 0.7)
    form = tv_biquad(osc, "bp", curve(n, form_pts, log=True), q)
    am = 1 - am_depth + am_depth * np.clip(0.5 + fnoise(r, n, hi=220), 0, 1.5)
    return norm_std(form) * am * ad(t, 0.004, tau)


@sfx("lightning_strike", "lightning", -14, 2, "Sharp crack with zap, low boom and a buzzy sizzling tail.",
     crest=17.0, fade_out=0.1, variants=2)
def lightning_strike(r):
    n = ns(1.4)
    tail = _buzz_tail(r, n, [(0, 112), (0.5, 100), (1.0, 92)], [(0, 1900), (1.0, 650)], 1.5, 0.22, 0.8)
    sz = np.zeros(n)
    crackle(r, sz, poisson(r, 0.9, 75, lambda x: np.exp(-x / 0.35)), 2000, 9500, 0.0004, 0.0015, amp=1.0,
            power=1.8)
    out = mixn(n, (_crack(r, n), 1.0), (warm(tail, 2.0), 0.75), (sz, 0.45),
               (thump(0.5, 88, 44, 0.04, 0.14, drive=3.0), 0.35))
    return reverb(r, out, 0.35, 0.15, 7500, 0.004)


@sfx("lightning_redirect", "lightning", -14, 2, "Strike that twists mid-air: first crack, warbling pitch-bent buzz, "
     "a second rising zap.", crest=17.0, fade_out=0.1)
def lightning_redirect(r):
    n = ns(1.4)
    f_pts = [(0, 135), (0.14, 430), (0.3, 190), (0.5, 68), (0.72, 260), (1.0, 150)]
    tail = _buzz_tail(r, n, f_pts, [(0, 2100), (0.4, 900), (1.0, 1300)], 1.6, 0.3, 0.7)
    twist = np.sin(TWO_PI * np.cumsum(curve(n, [(0, 300), (0.3, 1500), (0.6, 400), (1.0, 700)])) / SR)
    tail = tail * (0.6 + 0.4 * twist)
    sz = np.zeros(n)
    crackle(r, sz, poisson(r, 0.9, 70, lambda x: np.exp(-x / 0.4)), 1800, 9000, 0.0004, 0.0015, amp=1.0,
            power=1.8)
    out = mixn(n, (_crack(r, n, 0.0, 0.9), 1.0), (_crack(r, n, 0.3, 0.65, zap_up=True), 1.0),
               (warm(tail, 2.2), 0.8), (sz, 0.4),
               (thump(0.5, 95, 46, 0.04, 0.14, drive=3.0), 0.3))
    return reverb(r, out, 0.35, 0.15, 7500, 0.004)


@sfx("conduct_buzz", "lightning", -20, 2, "Short electrical buzz crossing water/metal: gated harmonic buzz, "
     "metallic ring, sparks.", crest=14.0, fade_out=0.07)
def conduct_buzz(r):
    n = ns(0.6)
    t = tarr(n)
    f = curve(n, [(0, 128), (0.42, 112)], log=True)
    buzz = tv_biquad(harm_osc(f, 36, 0.7), "bp", curve(n, [(0, 2600), (0.42, 1500)], log=True), 1.8)
    gate = np.clip(0.55 + 0.45 * np.sign(np.sin(TWO_PI * np.cumsum(curve(n, [(0, 46), (0.42, 62)])) / SR)), 0.15, 1)
    gate = filt(gate, "lp", 400, 2)
    out = norm_std(buzz) * gate * ad(t, 0.004, 0.2)
    ring = np.zeros(n)
    for tt in (0.0, 0.11, 0.2):
        place(ring, dsine(2200, 0.05), tt, 0.5)
        place(ring, dsine(3450, 0.035), tt, 0.35)
        place(ring, dsine(5100, 0.02), tt, 0.2)
    sp = np.zeros(n)
    crackle(r, sp, r.uniform(0, 0.38, 26), 2500, 10000, 0.0004, 0.0015, amp=1.0, power=1.6)
    grit = fnoise(r, n, lo=2500, hi=8000) * ad(t, 0.003, 0.12)
    return mixn(n, (warm(out, 1.8), 1.0), (ring, 0.35), (sp, 0.5), (grit, 0.12))


# ---------------------------------------------------------------------------
# AIR
# ---------------------------------------------------------------------------


@sfx("air_push", "air", -18, 3, "Palm air push: low pressure pulse, quick band-passed gust, airy tail.",
     crest=15.0, fade_out=0.06, variants=3)
def air_push(r):
    n = ns(0.56)
    v = curve(n, [(0, vr(r, 15, 0.1)), (0.03, vr(r, 27, 0.1)), (0.56, 6)])
    g = vortices(r, n, v, (0.0022, 0.0036, 0.0065, 0.013), q=2.6) * front(n, 0.010, 0.10, 0.33, 1.1, 2.2)
    return mixn(n, (g, 1.0), (thump(0.2, 230, 135, 0.03, 0.05, drive=1.3), 0.45), (burst(r, 0.1, lo=1200, hi=6500, att=0.003, tau=0.030), 0.36))


@sfx("air_gust", "air", -20, 2, "Wide wind blast: a deep pressure front that is there at once, then a long resonant band of turbulence "
     "rolling away.", crest=14.0, fade_out=0.12, variants=2)
def air_gust(r):
    n = ns(0.95)
    v = curve(n, [(0, 11), (0.06, vr(r, 26, 0.08)), (0.35, 17), (0.95, 5)])
    env = front(n, 0.028, 0.22, 0.52, 1.3, 2.0)
    g = vortices(r, n, v, (0.0028, 0.0045, 0.0075, 0.014, 0.026), q=2.4)
    low = norm_std(fnoise(r, n, lo=110, hi=480)) * env ** 1.2
    lf = leaves(r, n, np.sort(0.05 + r.beta(1.4, 2.6, 13) * 0.75))
    return mixn(n, (g * env, 1.1), (low, 0.55), (lf, 0.30), (thump(0.4, vr(r, 210, 0.08), 78, 0.05, 0.11, att=0.006, drive=2.2), 1.35),
                (burst(r, 0.2, lo=300, hi=2200, att=0.004, tau=0.045), 0.7))


@sfx("glide_loop", "air", -28, 1, "Gentle gliding wind: smooth wandering resonances, no events (loop 2.0 s).",
     loop=True, crest=11.0)
def glide_loop(r):
    L = 2.0
    n = ns(L)
    v = 8.5 * np.exp(0.16 * lfo(n, 1, r.uniform(0, 6)) + 0.09 * lfo(n, 3, r.uniform(0, 6)))
    out = vortices(r, n, v, (0.0013, 0.0022, 0.0040, 0.0075), wrap=True, gust=0.12, q=3.2)
    return mixn(n, (out, 1.0), (snoise(r, n, m_bp(140, 520)) * loop_mod(r, n, 1.5, 0.35), 0.5))


# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------

D4, E4, FS4, A4, B4 = 293.66, 329.63, 369.99, 440.00, 493.88
D5, E5, FS5, A5, B5 = 587.33, 659.26, 739.99, 880.00, 987.77
D6, E6, A6 = 1174.66, 1318.51, 1760.0


@sfx("ui_tap", "ui", -28, 4, "Soft tick for taps and hovers.", fade_out=0.015, trim=-50)
def ui_tap(r):
    n = ns(0.14)
    return mixn(n,
                (burst(r, 0.04, lo=2200, hi=5200, att=0.0003, tau=0.004), 0.7),
                (dsine(1450, 0.022), 0.6),
                (dsine(2900, 0.012), 0.15),
                (thump(0.06, 420, 230, 0.01, 0.018, drive=1.2), 0.35))


@sfx("ui_select", "ui", -22, 3, "Confirm: soft rising pair (D5 to A5).", fade_out=0.04)
def ui_select(r):
    n = ns(0.4)
    a = tone(D5, 0.2, 0.05, ((1, 1.0, 1.0), (2, 0.25, 0.6), (3, 0.08, 0.4)), att=0.004)
    b = tone(A5, 0.2, 0.07, ((1, 1.0, 1.0), (2, 0.2, 0.6), (3, 0.06, 0.4)), att=0.004)
    out = np.zeros(n)
    place(out, a, 0.0, 0.8)
    place(out, b, 0.07, 1.0)
    place(out, burst(r, 0.02, lo=2500, hi=6000, att=0.0003, tau=0.003), 0.07, 0.15)
    return reverb(r, out, 0.18, 0.1, 6000, 0.004)


@sfx("ui_back", "ui", -24, 3, "Back/cancel: softer falling pair (A5 to D5), a little darker.", fade_out=0.04)
def ui_back(r):
    n = ns(0.4)
    a = tone(A5, 0.2, 0.045, ((1, 1.0, 1.0), (2, 0.18, 0.5)), att=0.004)
    b = tone(D5, 0.2, 0.06, ((1, 1.0, 1.0), (2, 0.2, 0.6), (3, 0.05, 0.4)), att=0.004)
    out = np.zeros(n)
    place(out, a, 0.0, 0.7)
    place(out, b, 0.065, 1.0)
    return filt(reverb(r, out, 0.15, 0.08, 5000, 0.004), "lp", 4200, 2)


@sfx("element_earth", "ui", -22, 2, "Earth motif: low warm A3-D4 pluck pair with a stone knock.", fade_out=0.04,
     max_dur=0.34, trim=-45)
def element_earth(r):
    n = ns(0.5)
    h = ((1, 1.0, 1.0), (2, 0.55, 0.7), (3, 0.28, 0.5), (4, 0.12, 0.4))
    out = np.zeros(n)
    place(out, sat(tone(220.0, 0.28, 0.07, h, att=0.003), 1.4), 0.0, 0.9)
    place(out, sat(tone(D4, 0.28, 0.05, h, att=0.003), 1.4), 0.075, 1.0)
    place(out, thump(0.12, 160, 90, 0.015, 0.035, drive=1.8), 0.0, 0.5)
    place(out, burst(r, 0.05, lo=500, hi=2200, att=0.0005, tau=0.01), 0.075, 0.25)
    return filt(out, "lp", 3600, 2)


@sfx("element_water", "ui", -22, 2, "Water motif: falling droplet-like D5-A4 ripple, soft vibrato glass.",
     fade_out=0.04, max_dur=0.34, trim=-45)
def element_water(r):
    n = ns(0.5)
    h = ((1, 1.0, 1.0), (2, 0.22, 0.5), (3, 0.06, 0.4))
    out = np.zeros(n)
    place(out, tone(A5, 0.2, 0.055, h, att=0.003, bend=0.05, bend_tau=0.02), 0.0, 0.8)
    place(out, tone(FS5, 0.2, 0.06, h, att=0.003, bend=0.05, bend_tau=0.02), 0.06, 0.9)
    place(out, tone(D5, 0.25, 0.045, h, att=0.003, bend=0.05, bend_tau=0.02), 0.12, 1.0)
    place(out, _bubbles(r, ns(0.2), [0.0, 0.05], 1500, 2800, 0.008, 0.016, 0.6, 0.18), 0.0, 1.0)
    return reverb(r, out, 0.2, 0.12, 7000, 0.004)


@sfx("element_fire", "ui", -22, 2, "Fire motif: quick rising D4-F#4-A4-D5 arpeggio, bright with a crackle accent.",
     fade_out=0.04, max_dur=0.34, trim=-45)
def element_fire(r):
    n = ns(0.5)
    h = ((1, 1.0, 1.0), (2, 0.5, 0.6), (3, 0.38, 0.5), (4, 0.25, 0.4), (5, 0.12, 0.3))
    out = np.zeros(n)
    for i, f in enumerate((D4, FS4, A4, D5)):
        place(out, tone(f, 0.2, 0.04 + 0.006 * i, h, att=0.002), 0.048 * i, 0.75 + 0.1 * i)
    tk = np.zeros(n)
    crackle(r, tk, r.uniform(0.0, 0.2, 9), 2000, 6000, 0.0008, 0.003, amp=0.8)
    return filt(out + 0.35 * tk, "lp", 7000, 2)


@sfx("element_air", "ui", -22, 2, "Air motif: high breathy A5-E6 sigh with a soft upward glide.", fade_out=0.04,
     max_dur=0.34, trim=-45)
def element_air(r):
    n = ns(0.5)
    h = ((1, 1.0, 1.0), (2, 0.12, 0.5))
    out = np.zeros(n)
    place(out, tone(A5, 0.25, 0.06, h, att=0.01, bend=-0.04, bend_tau=0.04), 0.0, 0.9)
    place(out, tone(E6, 0.25, 0.06, h, att=0.01, bend=-0.03, bend_tau=0.04), 0.075, 1.0)
    br = tv_biquad(white(r, n), "bp", curve(n, [(0, 2800), (0.3, 5200)], log=True), 1.2) * swell(n, 1.2, 1.8)
    out += 0.03 * norm_std(br)
    return reverb(r, out, 0.22, 0.14, 8000, 0.004)


@sfx("unlock", "ui", -16, 1, "Step done: three struck bowls going up (D A D) with a plucked string under them. Belongs to the score: "
     "D, E and A only, so it sits on every chord.")
def unlock(r):
    n = ns(1.3)
    out = np.zeros(n)
    for tt, f, g in ((0.0, D5, 0.8), (0.075, A5, 0.9), (0.165, D6, 1.0), (0.165, E6, 0.35)):
        place(out, modal([f, f * 1.0025, f * 2.71, f * 5.15], [0.7, 0.45, 0.28, 0.08], [0.30, 0.26, 0.10, 0.035]), tt, 0.5 * g, check=False)
        place(out, burst(r, 0.02, lo=2500, hi=8000, att=0.0003, tau=0.003), tt, 0.10 * g, check=False)
    k = ns(1.1)
    for tt, f in ((0.0, D4), (0.165, A4)):                        # a string: the partials die from the top
        t = tarr(k)
        st = sum(np.sin(TWO_PI * f * h * t) * np.sin(np.pi * h * 0.16) / h * np.exp(-t / (0.42 / (1 + 0.45 * (h - 1)))) for h in range(1, 14))
        place(out, st * (1 - np.exp(-t / 0.0008)), tt, 0.42, check=False)
    return reverb(r, out, 0.55, 0.20, 7000, 0.008)


@sfx("tick", "ui", -20, 2, "Count and confirm: one dry tap on wood with a small bowl behind it.", fade_out=0.05)
def tick(r):
    n = ns(0.32)
    out = mixn(n, (modal([1240, 1985, 3120], [1.0, 0.5, 0.25], [0.012, 0.008, 0.005]), 1.0),
               (burst(r, 0.03, lo=2000, hi=8000, att=0.0002, tau=0.003), 0.5),
               (modal([A5, A5 * 2.71], [1.0, 0.25], [0.07, 0.03]), 0.45))
    return reverb(r, out, 0.2, 0.12, 7000)


@sfx("challenge_fail", "ui", -20, 1, "Restrained fail cue: muted falling F4-D4 pluck pair over a soft low knock; "
     "no buzzer.", fade_out=0.1, max_dur=0.9)
def challenge_fail(r):
    n = ns(1.0)
    h = ((1, 1.0, 1.0), (2, 0.5, 0.6), (3, 0.3, 0.4), (4, 0.15, 0.3))
    out = np.zeros(n)
    place(out, filt(tone(349.23, 0.4, 0.1, h, att=0.004), "lp", 1400, 2), 0.0, 0.9)
    place(out, filt(tone(D4, 0.6, 0.16, h, att=0.004), "lp", 1100, 2), 0.18, 1.0)
    place(out, filt(tone(D4 * 1.007, 0.6, 0.16, h, att=0.004), "lp", 1100, 2), 0.18, 0.5)
    place(out, thump(0.25, 120, 65, 0.03, 0.08, drive=2.0), 0.18, 0.55)
    place(out, burst(r, 0.08, lo=300, hi=1500, att=0.001, tau=0.02), 0.18, 0.2)
    return reverb(r, out, 0.4, 0.14, 3500, 0.006)


# ---------------------------------------------------------------------------
# FOLEY: cloth and surface footsteps
# ---------------------------------------------------------------------------


@sfx("cloth", "movement", -31, 3, "Soft cloth rustle of wraps and sash for attacks, guards and recoveries.",
     variants=4, fade_out=0.04, crest=15.0)
def cloth(r):
    n = ns(vr(r, 0.3, 0.3))
    env = swell(n, 0.9, 2.2) * np.exp(0.9 * fnoise(r, n, hi=34))
    swish = fnoise(r, n, lo=vr(r, 900, 0.3), hi=vr(r, 4200, 0.3)) * env
    low = fnoise(r, n, lo=250, hi=900) * swell(n, 1.0, 2.0)
    snap = burst(r, 0.04, lo=1500, hi=6000, att=0.001, tau=0.006)
    out = mixn(n, (swish, 0.7), (low, 0.35))
    place(out, snap, vr(r, 0.03, 0.8), 0.5)
    return out


@sfx("step_water", "movement", -26, 2, "Footstep in shallow water: heel slap, small splash and droplets.",
     variants=3, fade_out=0.04, group="step_water")
def step_water(r):
    n = ns(0.4)
    dr = drops(r, n, np.sort(r.uniform(0.08, 0.32, 5)), 1.0, 2.6, 0.5)
    crowd = bubbles(r, n, 0.004 + r.exponential(0.05, 130), 0.6, vr(r, 6.5, 0.2), 1.6, 0.12, 0.5)
    return mixn(n, (slap(r, 0.35, vr(r, 0.8, 0.15), 0.8), 0.8), (norm_std(crowd), 0.30), (dr, 0.8))


@sfx("step_metal", "movement", -27, 2, "Footstep on the bronze plate: soft heel knock with a short damped plate ring.",
     variants=3, fade_out=0.04, group="step_metal")
def step_metal(r):
    n = ns(0.35)
    f = vr(r, 410, 0.08)
    ring = modal([f, f * 2.73, f * 4.11, f * 6.2], [0.5, 0.35, 0.22, 0.12], [0.09, 0.065, 0.045, 0.028], dur=0.3)
    out = mixn(n, (thump(0.1, vr(r, 240, 0.15), 140, 0.01, 0.022, drive=2.0), 0.6),
               (burst(r, 0.05, lo=500, hi=3000, att=0.0005, tau=0.01), 0.7),
               (click(r, 0.0018, lo=2600), 0.4), (ring, 0.45))
    place(out, burst(r, 0.04, lo=700, hi=4000, att=0.0005, tau=0.008), vr(r, 0.062, 0.2), 0.35)
    return out


@sfx("guard_up", "movement", -24, 2, "Guard raised: wrap snap, sleeve rustle and a planted-foot knock.",
     variants=2, fade_out=0.04, crest=16.0)
def guard_up(r):
    n = ns(0.3)
    out = mixn(n, (thump(0.1, vr(r, 175, 0.15), 100, 0.012, 0.035, drive=1.8), 0.7),
               (fnoise(r, n, lo=800, hi=3600) * swell(n, 0.5, 2.6), 0.28),
               (burst(r, 0.05, lo=900, hi=5000, att=0.0006, tau=0.009), 0.55))
    place(out, burst(r, 0.05, lo=1200, hi=6000, att=0.0005, tau=0.006), vr(r, 0.055, 0.3), 0.45)
    return out


# ---------------------------------------------------------------------------
# EARTH by mass
# ---------------------------------------------------------------------------


@sfx("stone_impact_small", "earth", -19, 3, "Pebble / small stone hit: dry click, high stone knock, a few chips.",
     variants=3, crest=17.0, group="stone_impact_small")
def stone_impact_small(r):
    n = ns(0.4)
    kg = vr(r, 4.0, 0.35)
    out = mixn(n, (click(r, 0.0016, lo=2200), 0.7), (burst(r, 0.08, lo=800, hi=6000, att=0.0002, tau=0.009), 0.7),
               (thump(0.12, vr(r, 330, 0.2), 190, 0.01, 0.024, drive=1.6), 0.5), (knock(r, kg), 1.0),
               (rattle(r, n, 0.02 + np.sort(r.random(13) ** 1.6) * 0.3, 0.01, 0.25), 0.5))
    place(out, knock(r, kg * 0.8), r.uniform(0.010, 0.020), 0.5)
    return reverb(r, out, 0.22, 0.10, 6000)


@sfx("stone_impact_heavy", "earth", -11, 2, "Boulder landing: ground-shaking thud, split crack, grinding settle and "
     "a long rubble tail.", variants=2, crest=15.0, group="stone_impact_heavy", fade_out=0.12, max_dur=1.45)
def stone_impact_heavy(r):
    n = ns(1.5)
    t = tarr(n)
    kg = vr(r, 90.0, 0.25)
    rum = fnoise(r, n, lo=100, hi=460) * ad(t, 0.01, 0.24) * np.exp(0.4 * fnoise(r, n, hi=30))
    out = mixn(n, (click(r, 0.004, lo=1400), 0.6), (burst(r, 0.14, lo=350, hi=3800, att=0.0005, tau=0.030), 0.85),
               (thump(0.6, vr(r, 128, 0.12), 46, 0.035, 0.12, drive=3.0), 0.58), (thump(0.3, vr(r, 270, 0.12), 130, 0.016, 0.06, drive=1.9), 0.8),
               (burst(r, 0.3, lo=150, hi=900, att=0.001, tau=0.08), 0.85), (rum, 0.5),
               (rattle(r, n, 0.04 + np.sort(r.random(120) ** 1.8) * 1.15, 0.03, 4.0), 0.70))
    for k, tt in enumerate((0.0, r.uniform(0.010, 0.018), vr(r, 0.11, 0.3))):
        place(out, knock(r, kg * r.uniform(0.6, 1.2)), tt, 1.0 * 0.65 ** k)
    place(out, thump(0.3, 105, 55, 0.02, 0.08, drive=2.2), vr(r, 0.11, 0.3), 0.45)
    out += 0.16 * scrape(r, n, 34, 300, 1500) * ad(t, 0.12, 0.22)
    return reverb(r, out, 0.5, 0.16, 4800)


@sfx("stone_rip_heavy", "earth", -14, 1, "A heavy block torn out of the floor: deep splitting cracks, long grind and "
     "a low release boom.", crest=15.0, fade_out=0.1, max_dur=1.45)
def stone_rip_heavy(r):
    n = ns(1.45)
    t = tarr(n)
    gr = grind(r, 1.45, [(0, 16), (0.8, 40), (1.45, 50)], 55, 800, tau=(0.01, 0.035))
    env = swell(n, 0.4, 1.6) * (1 + 0.8 * (t < 0.9)) * np.clip((1.4 - t) / 0.15, 0, 1)
    out = mixn(n, (gr * env, 0.95), (click(r, 0.004, lo=1100), 0.8), (_stone_ring(360, 0.8, 0.4), 0.55),
               (_debris(r, n, 0.05, 1.3, 120, 300, 2400, 0.002, 0.011, 0.5, 1.0), 0.55))
    for tt, g in ((0.02, 0.8), (0.34, 0.6), (0.9, 1.0)):
        place(out, thump(0.35, 130, 42, 0.035, 0.1, drive=3.4), tt, g)
        place(out, burst(r, 0.12, lo=200, hi=2600, att=0.0008, tau=0.035), tt, 0.7 * g)
        place(out, click(r, 0.004, lo=900), tt, 0.6 * g)
    return reverb(r, out, 0.4, 0.15, 4500)


@sfx("stone_tumble", "earth", -19, 2, "A stone tumbling to rest: irregular diminishing knocks and a gravel skid.",
     variants=2, crest=16.0, fade_out=0.08)
def stone_tumble(r):
    n = ns(1.0)
    out = np.zeros(n)
    tt, g, gap = 0.0, 1.0, vr(r, 0.2, 0.25)
    while tt < 0.7 and g > 0.12:
        place(out, thump(0.15, r.uniform(150, 260), 90, 0.012, 0.035, drive=2.4), tt, g)
        place(out, _stone_ring(r.uniform(600, 1000), 1.0, 0.16), tt, 0.45 * g)
        place(out, burst(r, 0.05, lo=500, hi=3600, att=0.0005, tau=0.01), tt, 0.7 * g)
        tt += gap * r.uniform(0.75, 1.2)
        gap *= 0.72
        g *= 0.7
    skid = fnoise(r, n, lo=600, hi=3000) * swell(n, 1.0, 2.0) * np.exp(0.8 * fnoise(r, n, hi=30))
    return reverb(r, mixn(n, (out, 1.0), (skid, 0.12),
                          (_debris(r, n, 0.05, 0.8, 30, 700, 4000, 0.001, 0.006, 0.45, 1.4), 0.5)), 0.25, 0.1, 5000)


@sfx("stone_fly_loop", "earth", -22, 2, "A thrown stone in flight: tumbling air roar with grit (directional threat "
     "cue, loop 1.5 s).", loop=True, crest=12.0)
def stone_fly_loop(r):
    L = 1.5
    n = ns(L)
    tumble = 0.62 + 0.38 * lfo(n, 11, 0.3)
    rush = snoise(r, n, m_bp(280, 1500)) * tumble * loop_mod(r, n, 9, 0.35)
    low = snoise(r, n, m_bp(70, 300)) * (0.7 + 0.3 * lfo(n, 11, 1.9))
    edge = snoise(r, n, m_bp(1700, 4200)) * tumble ** 3 * loop_mod(r, n, 30, 0.6)
    return mixn(n, (rush, 1.0), (low, 0.5), (edge, 0.22))


# ---------------------------------------------------------------------------
# LAVA / WATER / ICE extras
# ---------------------------------------------------------------------------


@sfx("lava_pour", "thermal", -16, 2, "Melt poured out as a wave: one heavy viscous gush, slabs of it folding over each other, then a "
     "glowing roll with fat slow bubbles.", crest=14.0, fade_out=0.15, max_dur=1.5, variants=2)
def lava_pour(r):
    n = ns(1.45)
    t = tarr(n)
    gush = norm_std(tv_biquad(white(r, n), "lp", curve(n, [(0, 220), (0.16, vr(r, 1900, 0.15)), (0.7, 950), (1.45, 430)], log=True), 1.1))
    gush *= ad(t, 0.08, 0.5) * (1 + 0.5 * fnoise(r, n, hi=18))
    out = 0.9 * gush
    for k, tt in enumerate((0.02, vr(r, 0.24, 0.15), vr(r, 0.47, 0.12), vr(r, 0.76, 0.1))):      # slabs landing, thick and close together
        a = (1.0, 0.75, 0.6, 0.4)[k]
        place(out, thump(0.4, 165 - 14 * k, 66, 0.045, 0.10, drive=2.8), tt, 0.75 * a, check=False)
        place(out, burst(r, 0.2, lo=240, hi=1500, att=0.006, tau=0.055), tt, 0.7 * a, check=False)
    bub = np.zeros(n)
    for tt in np.sort(r.uniform(0.1, 1.2, 24)):
        place(bub, dsine(r.uniform(120, 420), r.uniform(0.035, 0.08), g=0.5), tt, r.uniform(0.4, 1.0), check=False)
    siz = fnoise(r, n, lo=2600, hi=7000) * ad(t, 0.12, 0.45) * np.exp(0.7 * fnoise(r, n, hi=45))
    tk = np.zeros(n)
    crackle(r, tk, np.sort(r.uniform(0.1, 1.25, 44)), 1100, 4800, 0.001, 0.004, amp=0.6)
    out = out + 0.7 * sat(bub, 1.5) + 0.12 * siz + 0.35 * tk
    return reverb(r, filt(out, "lp", 6500, 2), 0.3, 0.1, 4000)


@sfx("water_splash_big", "water", -13, 2, "A large body of water hitting stone: deep slap, wide spray, falling "
     "droplets.", variants=2, crest=14.0, fade_out=0.12, max_dur=1.45)
def water_splash_big(r):
    n = ns(1.45)
    t = tarr(n)
    sheet = norm_std(tv_biquad(white(r, n), "lp", curve(n, [(0, vr(r, 7000, 0.15)), (0.2, 3000), (1.45, 700)], log=True), 0.8)) * ad(t, 0.006, 0.13)
    sheet *= np.clip(1 + 0.6 * fnoise(r, n, hi=70), 0.1, None)
    dive = bubbles(r, n, 0.015 + r.exponential(0.14, 300), 2.2, vr(r, 19.0, 0.12), 1.2, 0.14, 0.6)
    crowd = bubbles(r, n, r.exponential(0.24, 2600), 0.4, 4.0, 2.0, 0.08)
    foam = bubbles(r, n, r.exponential(0.30, 4200), 0.22, 0.9, 2.0, 0.0)
    fall = drops(r, n, 0.2 + np.sort(r.beta(1.6, 2.4, 60)) * 1.05, 0.9, 3.4, 0.7)
    out = mixn(n, (slap(r, 0.8, 1.7, 1.3), 1.0), (sheet, 0.60), (norm_std(dive), 0.30), (norm_std(crowd), 0.30), (norm_std(foam), 0.18), (fall, 0.75),
               (thump(0.4, 150, 66, 0.03, 0.09, drive=1.6), 0.40))
    return reverb(r, out, 0.4, 0.11, 6500)


@sfx("ice_crack", "water", -17, 3, "Ice cracking under stress: two or three sharp glassy snaps with a short creak.",
     variants=3, crest=17.0, fade_out=0.05)
def ice_crack(r):
    n = ns(0.45)
    out = np.zeros(n)
    tt = 0.0
    for g in (1.0, 0.7, 0.45):
        place(out, click(r, 0.0016, lo=2600), tt, 0.9 * g)
        place(out, burst(r, 0.05, lo=1800, hi=9000, att=0.0003, tau=0.008), tt, 0.7 * g)
        for f, tau, a in ((vr(r, 2350, 0.2), 0.03, 0.5), (vr(r, 3900, 0.2), 0.022, 0.35), (vr(r, 640, 0.2), 0.025, 0.4)):
            place(out, dsine(f * r.uniform(0.95, 1.05), tau, phase=r.uniform(0, 6)), tt, a * g)
        tt += r.uniform(0.045, 0.11)
    creak = fnoise(r, n, lo=900, hi=2600) * np.clip(fnoise(r, n, hi=90), 0, None) ** 2 * swell(n, 0.8, 1.6)
    return reverb(r, out + 0.08 * creak, 0.25, 0.14, 8500)


@sfx("water_fly_loop", "water", -22, 2, "A water stream in flight: rushing flow with flicked droplets (directional "
     "threat cue, loop 1.5 s).", loop=True, crest=12.0)
def water_fly_loop(r):
    L = 1.5
    n = ns(L)
    torn = np.clip(1.0 + 0.8 * snoise(r, n, m_lp(60)), 0.08, None)
    rope = snoise(r, n, m_bp(420, 2600)) * torn * loop_mod(r, n, 14, 0.35)
    crowd = bubbles(r, n, strat(r, 2600, L), 0.4, 5.0, 1.9, 0.08, wrap=True)
    fall = drops(r, n, strat(r, 24, L), 0.9, 2.4, 1.0, wrap=True)
    return mixn(n, (rope, 0.62), (norm_std(crowd), 0.62), (fall, 0.8))


@sfx("ice_fly_loop", "water", -22, 2, "An ice lance in flight: keen airy whistle with glassy shimmer (directional "
     "threat cue, loop 1.5 s).", loop=True, crest=11.0)
def ice_fly_loop(r):
    L = 1.5
    n = ns(L)
    a = tv_loop(snoise(r, n, m_bp(800, 7000)), "bp", 2300 * 2 ** (0.12 * lfo(n, 3, 0.2)), 6.0)
    b = tv_loop(snoise(r, n, m_bp(1200, 9000)), "bp", 3450 * 2 ** (0.1 * lfo(n, 5, 1.4)), 7.0)
    air = snoise(r, n, m_bp(900, 5000)) * loop_mod(r, n, 12, 0.4)
    gl = np.zeros(n)
    crackle(r, gl, strat(r, 30, L), 4200, 9000, 0.004, 0.012, amp=0.5, wrap=True)
    return mixn(n, (norm_std(a), 0.55), (norm_std(b), 0.35), (air, 0.45), (gl, 0.6))


# ---------------------------------------------------------------------------
# LIGHTNING / AIR extras
# ---------------------------------------------------------------------------


@sfx("spark", "lightning", -20, 2, "Small discharge: a tick of arc and a short dry buzz (grounding, stray sparks).",
     variants=2, crest=16.0, fade_out=0.03)
def spark(r):
    n = ns(0.28)
    t = tarr(n)
    buzz = tv_biquad(harm_osc(np.full(n, vr(r, 140, 0.2)), 36, 0.7), "bp", curve(n, [(0, 3200), (0.28, 1500)],
                                                                                 log=True), 1.6)
    sp = np.zeros(n)
    crackle(r, sp, np.sort(r.uniform(0, 0.18, 16)), 2500, 10000, 0.0004, 0.0015, amp=1.0, power=1.5)
    return mixn(n, (click(r, 0.0012, lo=2500), 0.9), (norm_std(buzz) * ad(t, 0.002, 0.05), 0.55), (sp, 0.6))


@sfx("charge_ready", "lightning", -15, 1, "Lightning is ready to release: a fast rising zip that locks into a bright "
     "ring (telegraph).", crest=15.0, fade_out=0.06, priority=100)
def charge_ready(r):
    n = ns(0.45)
    t = tarr(n)
    zl = ns(0.11)
    f = curve(zl, [(0, 500), (0.11, 3300)], log=True)
    zip_ = np.sin(TWO_PI * np.cumsum(f) / SR) * ad(tarr(zl), 0.01, 0.2) * np.clip((0.11 - tarr(zl)) / 0.01, 0, 1)
    out = np.zeros(n)
    place(out, zip_, 0.0, 0.55)
    place(out, modal([3300, 4950, 6600], [0.5, 0.3, 0.15], [0.1, 0.07, 0.05], dur=0.32), 0.1, 0.8)
    place(out, click(r, 0.0016, lo=3000), 0.1, 0.8)
    sp = np.zeros(n)
    crackle(r, sp, np.sort(r.uniform(0.0, 0.3, 24)), 2500, 9000, 0.0004, 0.0015, amp=1.0, power=1.4)
    hum = harm_osc(np.full(n, 210.0), 24, 0.8) * ad(t, 0.01, 0.12)
    return mixn(n, (out, 1.0), (sp, 0.45), (norm_std(hum), 0.16))


@sfx("air_bend", "air", -20, 2, "Air current turning a projectile aside: a quick curling gust.", variants=2,
     crest=15.0, fade_out=0.08)
def air_bend(r):
    n = ns(0.55)
    w = whoosh(r, 0.55, [(0, vr(r, 1200, 0.2)), (0.04, vr(r, 2100, 0.2)), (0.30, 850), (0.55, 1500)], q=1.6, body=0.25, air=0.12, flutter=0.10,
               env=front(n, 0.012, 0.11, 0.42, 1.2, 1.8))
    return mixn(n, (w, 1.0))


# ---------------------------------------------------------------------------
# TELEGRAPH CUES (rival wind-ups; must cut through everything)
# ---------------------------------------------------------------------------


@sfx("tell_earth", "cue", -15, 2, "Rival is about to throw stone: a short rising grind with two stone ticks.",
     variants=2, crest=14.0, fade_out=0.05)
def tell_earth(r):
    n = ns(0.5)
    t = tarr(n)
    gr = grind(r, 0.5, [(0, 30), (0.5, 90)], 350, 2400) * np.clip(t / 0.32, 0, 1) ** 1.3 * np.clip((0.48 - t) / 0.1, 0, 1)
    tone_ = np.sin(TWO_PI * np.cumsum(curve(n, [(0, vr(r, 190, 0.08)), (0.45, vr(r, 390, 0.08))], log=True)) / SR)
    out = mixn(n, (gr, 0.75), (sat(tone_, 2.0) * swell(n, 1.4, 0.8), 0.3))
    for tt, g in ((0.02, 0.7), (0.24, 1.0)):
        place(out, click(r, 0.002, lo=2000), tt, g)
        place(out, _stone_ring(vr(r, 880, 0.1), 1.0, 0.18), tt, 0.7 * g)
    return out


@sfx("tell_earth_heavy", "cue", -13, 1, "Rival winds up a heavy boulder throw: deep rising rumble, grind and a "
     "warning knock.", crest=14.0, fade_out=0.08)
def tell_earth_heavy(r):
    n = ns(0.85)
    t = tarr(n)
    ramp = np.clip(t / 0.68, 0, 1) ** 1.4 * np.clip((0.84 - t) / 0.14, 0, 1)
    gr = grind(r, 0.85, [(0, 18), (0.85, 80)], 160, 1600) * ramp
    low = sat(np.sin(TWO_PI * np.cumsum(curve(n, [(0, 70), (0.8, 210)], log=True)) / SR), 2.6) * ramp
    out = mixn(n, (gr, 0.8), (low, 0.55), (fnoise(r, n, lo=900, hi=3000) * ramp ** 2, 0.1))
    for tt, g in ((0.01, 0.9), (0.3, 0.75), (0.52, 1.0)):
        place(out, click(r, 0.003, lo=1400), tt, 0.7 * g)
        place(out, _stone_ring(520, 1.0, 0.22), tt, 0.8 * g)
    return out


@sfx("tell_lightning", "cue", -12, 1, "Rival is charging lightning: accelerating sparks and a climbing whine.",
     crest=14.0, fade_out=0.06, priority=100)
def tell_lightning(r):
    n = ns(0.7)
    t = tarr(n)
    sp = np.zeros(n)
    tt = 0.0
    gap = 0.085
    while tt < 0.64:
        place(sp, click(r, 0.0012, lo=2600), tt, 0.6 + tt)
        place(sp, dsine(r.uniform(2600, 5200), 0.008, phase=r.uniform(0, 6)), tt, 0.5 + tt * 0.6)
        tt += gap
        gap = max(0.014, gap * 0.84)
    f = curve(n, [(0, 420), (0.68, 2500)], log=True)
    whine = np.sin(TWO_PI * np.cumsum(f) / SR) + 0.4 * np.sin(TWO_PI * np.cumsum(f * 1.5) / SR)
    am = 0.6 + 0.4 * np.sin(TWO_PI * np.cumsum(curve(n, [(0, 18), (0.7, 55)])) / SR)
    env = np.clip(t / 0.55, 0, 1) ** 1.2 * np.clip((0.69 - t) / 0.06, 0, 1)
    return mixn(n, (sp, 0.75), (whine * am * env, 0.3), (norm_std(harm_osc(f * 0.25, 20, 0.8)) * env, 0.12))


@sfx("tell_heat", "cue", -15, 2, "Rival reaches to draw heat: a sharp inward breath of flame.", crest=14.0,
     fade_out=0.04)
def tell_heat(r):
    n = ns(0.45)
    t = tarr(n)
    f = curve(n, [(0, 500), (0.42, 3200)], log=True)
    suck = norm_std(tv_biquad(white(r, n), "bp", f, 1.6))
    env = np.clip(t / 0.4, 0, 1) ** 2.0 * np.clip((0.44 - t) / 0.035, 0, 1)
    tone_ = np.sin(TWO_PI * np.cumsum(curve(n, [(0, 293.66), (0.4, 587.33)], log=True)) / SR)
    tk = np.zeros(n)
    crackle(r, tk, np.sort(r.uniform(0.02, 0.4, 18)), 1500, 6000, 0.0008, 0.004, amp=0.8)
    return mixn(n, (suck * env, 0.9), (sat(tone_, 1.5) * env, 0.25), (tk * np.clip(t / 0.4, 0, 1), 0.6))


@sfx("tell_flare", "cue", -17, 2, "Rival about to jab with flame: a quick dry in-breath that ends in a spit. Quiet and short.",
     crest=14.0, fade_out=0.015, variants=2)
def tell_flare(r):
    n = ns(0.24)
    t = tarr(n)
    u = np.clip(t / 0.19, 0, 1)
    suck = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 1500), (0.19, vr(r, 4300, 0.08)), (0.24, 4400)], log=True), 2.0))
    env = u ** 1.6 * np.clip((0.205 - t) / 0.015, 0, 1)
    tk = np.zeros(n)
    crackle(r, tk, np.sort(r.uniform(0.03, 0.19, 14)), 1800, 5200, 0.0008, 0.003, amp=0.9)
    out = suck * env + 0.6 * tk * u
    place(out, burst(r, 0.03, lo=2200, hi=6500, att=0.0004, tau=0.006), 0.195, 1.0, check=False)
    return out


@sfx("tell_gust", "cue", -17, 2, "Rival about to push with wind: a soft double hoot, breath over a pipe, falling. Quiet and short.",
     crest=14.0, fade_out=0.03, variants=2)
def tell_gust(r):
    n = ns(0.30)
    t = tarr(n)
    v = 1130.0 if VARIANT == 0 else 1290.0
    f = curve(n, [(0, v), (0.09, 1.12 * v), (0.13, 0.85 * v), (0.30, 0.70 * v)], log=True)
    env = np.clip(t / 0.018, 0, 1) * np.exp(-np.maximum(t - 0.04, 0) / 0.035) + 0.9 * np.clip((t - 0.125) / 0.02, 0, 1) * np.exp(-np.maximum(t - 0.15, 0) / 0.05)
    ph = TWO_PI * np.cumsum(f) / SR
    hoot = np.sin(ph) + 0.22 * np.sin(2 * ph) + 0.10 * np.sin(3 * ph)
    breath = norm_std(tv_biquad(white(r, n), "bp", 1.9 * f, 1.6))
    return (hoot + 0.16 * breath) * env


@sfx("tell_lash", "cue", -17, 2, "Rival about to whip water: a run of small rising drops, drawn together. Quiet and short.",
     crest=15.0, fade_out=0.02, variants=2)
def tell_lash(r):
    n = ns(0.26)
    out = np.zeros(n)
    base = vr(r, 900, 0.06)
    for k in range(6):
        f = base * 1.22 ** k
        place(out, dsine(f, 0.018 - 0.0012 * k, g=0.45), 0.036 * k * (1 - 0.03 * k), 0.55 + 0.09 * k, check=False)
        place(out, burst(r, 0.02, lo=2200, hi=6500, att=0.0005, tau=0.003), 0.036 * k * (1 - 0.03 * k), 0.16, check=False)
    m = ns(0.2)
    pull = norm_std(tv_biquad(white(r, m), "bp", curve(m, [(0, 900), (0.2, 2700)], log=True), 3.0)) * np.linspace(0, 1, m) ** 1.5 * np.clip((0.2 - tarr(m)) / 0.02, 0, 1)
    place(out, pull, 0.0, 0.22, check=False)
    return out


@sfx("tell_ice", "cue", -14, 2, "Rival freezes a lance: a thin sheet of ice creaking tighter, three ticks climbing, a glassy note that is drawn up.",
     crest=14.0, fade_out=0.03, variants=2)
def tell_ice(r):
    n = ns(0.36)
    t = tarr(n)
    u = np.clip(t / 0.30, 0, 1)
    b = vr(r, 1480, 0.07)
    f = curve(n, [(0, b), (0.30, 1.72 * b)], log=True)
    ph = TWO_PI * np.cumsum(f) / SR
    glass = (np.sin(ph) + 0.5 * np.sin(1.503 * ph) + 0.28 * np.sin(2.76 * ph)) * (0.7 + 0.3 * u) * np.clip((0.33 - t) / 0.03, 0, 1) * np.clip(t / 0.01, 0, 1)
    out = 0.5 * glass
    for k, tt in enumerate((0.0, 0.11, 0.20)):
        place(out, click(r, 0.0016, lo=2600), tt, 1.0, check=False)
        place(out, modal(b * 1.25 ** k * np.array([1.6, 2.45, 3.9]), [0.6, 0.4, 0.2], [0.030, 0.020, 0.012]), tt, 0.7 + 0.1 * k, check=False)
    creak = fnoise(r, n, lo=1700, hi=5200) * np.clip(fnoise(r, n, hi=110), 0, None) ** 2 * u
    return (out + 0.22 * creak) * np.clip((0.345 - t) / 0.04, 0, 1)


@sfx("tell_cyclone", "cue", -14, 2, "Rival gathers a cyclone: a hollow rotor spinning up, each turn quicker and higher than the last.", crest=14.0,
     fade_out=0.03, variants=2)
def tell_cyclone(r):
    n = ns(0.38)
    t = tarr(n)
    f = curve(n, [(0, vr(r, 330, 0.07)), (0.34, vr(r, 880, 0.07))], log=True)
    turn = np.cumsum(curve(n, [(0, 11), (0.34, 30)], log=True)) / SR
    gate = 0.12 + 0.88 * (0.5 + 0.5 * np.cos(TWO_PI * turn)) ** 1.5              # begins on a beat
    ph = TWO_PI * np.cumsum(f) / SR
    pipe = np.sin(ph) + 0.55 * np.sin(2 * ph) + 0.30 * np.sin(3 * ph) + 0.16 * np.sin(4 * ph)
    wind = norm_std(tv_biquad(white(r, n), "bp", 2.6 * f, 1.8))
    return (pipe + 0.75 * wind) * gate * (0.55 + 0.45 * np.clip(t / 0.3, 0, 1)) * np.clip((0.36 - t) / 0.03, 0, 1) * np.clip(t / 0.006, 0, 1)


def _rotor(r, n, lo, hi):
    """The turn of tell_cyclone: pitch and gate of a hollow rotor that spins up."""
    f = curve(n, [(0, vr(r, lo, 0.07)), (0.36, vr(r, hi, 0.07))], log=True)
    turn = np.cumsum(curve(n, [(0, 11), (0.36, 30)], log=True)) / SR
    return f, 0.12 + 0.88 * (0.5 + 0.5 * np.cos(TWO_PI * turn)) ** 1.5


@sfx("tell_fire_whirl", "cue", -14, 2, "Rival's cyclone takes up fire: the rotor of the cyclone, an octave lower, made of flame that flutters and crackles.",
     crest=13.0, fade_out=0.03, variants=2)
def tell_fire_whirl(r):
    n = ns(0.42)
    t = tarr(n)
    f, gate = _rotor(r, n, 165, 420)
    growl = sat(harm_osc(f, 12, 0.85) * 0.6, 2.0)
    roar = norm_std(tv_biquad(white(r, n), "bp", 3.4 * f + 300, 1.0))
    tk = np.zeros(n)
    crackle(r, tk, np.sort(r.uniform(0.02, 0.38, 22)), 900, 3600, 0.001, 0.005, amp=1.0)
    env = (0.5 + 0.5 * np.clip(t / 0.34, 0, 1)) * np.clip((0.40 - t) / 0.03, 0, 1) * np.clip(t / 0.006, 0, 1)
    return (0.6 * growl + 0.8 * roar) * gate * env + 0.55 * tk * env


@sfx("tell_waterspout", "cue", -14, 2, "Rival's cyclone takes up water: the rotor of the cyclone gurgling, drops that run upward in pitch.",
     crest=13.0, fade_out=0.03, variants=2)
def tell_waterspout(r):
    n = ns(0.42)
    t = tarr(n)
    f, gate = _rotor(r, n, 300, 760)
    ph = TWO_PI * np.cumsum(f * (1 + 0.10 * np.sin(TWO_PI * 19 * t))) / SR
    wet = norm_std(tv_biquad(white(r, n), "bp", 1.6 * f + 200, 2.6))
    out = (0.7 * np.sin(ph) + 0.2 * np.sin(2 * ph) + 0.9 * wet) * gate
    for i, at in enumerate(np.linspace(0.02, 0.33, 9)):
        k = ns(0.055)
        q = np.linspace(0, 1, k)
        lo = 520 * 1.13 ** i * vr(r, 1.0, 0.06)
        place(out, np.sin(TWO_PI * np.cumsum(lo * (1 + 0.8 * q)) / SR) * np.exp(-q * 4.0) * np.clip(q / 0.04, 0, 1), at, 1.1, check=False)
    return out * (0.5 + 0.5 * np.clip(t / 0.34, 0, 1)) * np.clip((0.40 - t) / 0.03, 0, 1) * np.clip(t / 0.006, 0, 1)


@sfx("tell_blaze", "cue", -14, 2, "Rival draws breath for a blaze: a low growl of flame that opens upward and flutters, no spark of the bolt in it.",
     crest=13.0, fade_out=0.03, variants=2)
def tell_blaze(r):
    n = ns(0.36)
    t = tarr(n)
    u = np.clip(t / 0.30, 0, 1)
    f = curve(n, [(0, vr(r, 150, 0.07)), (0.30, vr(r, 300, 0.07))], log=True)
    growl = sat(harm_osc(f, 14, 0.9) * 0.6, 2.2)
    roar = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 520), (0.30, 1900)], log=True), 1.2))
    flut = 1 + 0.55 * np.sin(TWO_PI * np.cumsum(curve(n, [(0, 21), (0.3, 34)])) / SR)
    env = (0.5 + 0.5 * u) * np.clip(t / 0.010, 0, 1) * np.clip((0.34 - t) / 0.03, 0, 1)
    tk = np.zeros(n)
    crackle(r, tk, np.sort(r.uniform(0.0, 0.3, 16)), 900, 3400, 0.001, 0.005, amp=0.9)
    out = (0.55 * growl + 0.85 * roar) * flut * env + 0.5 * tk
    place(out, burst(r, 0.05, lo=500, hi=2600, att=0.001, tau=0.012), 0.0, 1.0, check=False)
    return out


# ---------------------------------------------------------------------------
# YOUR OWN CHARGE: a loop per element while the button is down, and a short rising tick when it is full. Quiet and near; a rival's loop is
# lifted into a warning by the director.
# ---------------------------------------------------------------------------


@sfx("earth_charge_loop", "earth", -24, 1, "Stone gathering overhead: grit running together, slow heavy grind, pebbles clicking home (loop 2.0 s).",
     loop=True, crest=12.0)
def earth_charge_loop(r):
    L = 2.0
    n = ns(L)
    turn = 0.6 + 0.4 * lfo(n, 9, 0.4)
    low = snoise(r, n, m_bp(90, 330)) * loop_mod(r, n, 9, 0.35)
    mid = snoise(r, n, m_bp(320, 1700)) * turn * loop_mod(r, n, 26, 0.55)
    grit = snoise(r, n, m_bp(1900, 5200)) * turn ** 2 * loop_mod(r, n, 40, 0.8)
    peb = np.zeros(n)
    crackle(r, peb, strat(r, 34, L), 700, 3000, 0.002, 0.007, amp=0.8, wrap=True)
    return warm(mixn(n, (low, 0.8), (mid, 0.75), (grit, 0.20), (peb, 0.55)), 1.4)


@sfx("water_charge_loop", "water", -24, 1, "Water held at the edge of ice: a tight cold trickle, glass humming under it, small creaks (loop 2.0 s).",
     loop=True, crest=12.0)
def water_charge_loop(r):
    L = 2.0
    n = ns(L)
    t = np.arange(n) / SR
    cold = snoise(r, n, m_bp(2600, 7500)) * loop_mod(r, n, 14, 0.6)
    flow = snoise(r, n, m_bp(500, 1900)) * loop_mod(r, n, 7, 0.4)
    hum = np.zeros(n)
    for f, c, a in ((740.0, 7, 1.0), (1108.5, 9, 0.7), (2093.0, 11, 0.35)):
        hum += a * np.sin(TWO_PI * round(f * L) / L * t + r.uniform(0, 6)) * (0.6 + 0.4 * lfo(n, c, r.uniform(0, 6)))
    ck = np.zeros(n)
    crackle(r, ck, strat(r, 40, L), 2200, 7000, 0.001, 0.006, amp=0.9, wrap=True)
    return mixn(n, (cold, 0.28), (flow, 0.34), (hum, 0.32), (ck, 0.6))


@sfx("air_charge_loop", "air", -24, 1, "Air wound around the arms: a hollow rush going round and round, five turns a second (loop 2.0 s).",
     loop=True, crest=11.0)
def air_charge_loop(r):
    L = 2.0
    n = ns(L)
    spin = 0.5 + 0.5 * lfo(n, 10, 0.0)
    pipe = tv_loop(snoise(r, n, m_bp(200, 5000)), "bp", 620 * 2 ** (0.55 * lfo(n, 10, 0.6)), 3.2)
    high = tv_loop(snoise(r, n, m_bp(400, 7000)), "bp", 1650 * 2 ** (0.45 * lfo(n, 10, 2.2)), 2.6)
    low = snoise(r, n, m_bp(120, 420)) * (0.6 + 0.4 * lfo(n, 10, 1.6))
    return mixn(n, (norm_std(pipe) * (0.35 + 0.65 * spin), 0.9), (norm_std(high) * (0.25 + 0.75 * spin ** 1.5), 0.45), (low, 0.45))


def _full(r, notes, step, body):
    """Two or three short notes upward, the last one held a little: ready."""
    n = ns(0.26)
    out = np.zeros(n)
    for k, f in enumerate(notes):
        place(out, body(f, k == len(notes) - 1), step * k, 0.75 + 0.25 * k / max(len(notes) - 1, 1), check=False)
    return out


@sfx("full_earth", "earth", -20, 1, "Your heave is ready: two stones knock together, the second higher.", crest=16.0, fade_out=0.04, priority=78)
def full_earth(r):
    return _full(r, (520, 780), 0.045, lambda f, last: mixn(ns(0.16), (modal(f * STONE_MODES, [0.7, 0.4, 0.22, 0.12, 0.06], [0.034 if last else 0.018, 0.022, 0.014, 0.01, 0.007]), 1.0),
                                                            (click(r, 0.002, lo=1500), 0.5)))


@sfx("full_water", "water", -20, 1, "Your lance is ready: a drop turns to glass, two notes up.", crest=16.0, fade_out=0.04, priority=78)
def full_water(r):
    return _full(r, (1318.5, 1975.5), 0.045, lambda f, last: mixn(ns(0.2), (modal([f, f * 1.504, f * 2.71], [0.8, 0.35, 0.16], [0.045 if last else 0.016, 0.026, 0.014]), 1.0),
                                                                  (click(r, 0.0012, lo=3000), 0.35)))


@sfx("full_fire", "fire", -20, 1, "Your blaze is ready: two sparks catch, the second brighter.", crest=15.0, fade_out=0.04, priority=78)
def full_fire(r):
    return _full(r, (440, 740), 0.045, lambda f, last: mixn(ns(0.18), (tone(f, 0.1, 0.030 if last else 0.014, ((1, 1.0, 1.0), (2, 0.6, 0.7), (3, 0.4, 0.5), (4, 0.2, 0.4)), att=0.002), 0.8),
                                                            (burst(r, 0.05, lo=1500, hi=6500, att=0.0005, tau=0.010), 0.9)))


@sfx("full_air", "air", -20, 1, "Your cyclone is ready: a double breath over a pipe, the second higher.", crest=15.0, fade_out=0.04, priority=78)
def full_air(r):
    def puff(f, last):
        k = ns(0.17)
        e = ad(tarr(k), 0.005, 0.040 if last else 0.018)
        return (np.sin(TWO_PI * f * tarr(k)) + 0.25 * np.sin(TWO_PI * 2 * f * tarr(k)) + 0.55 * norm_std(tv_biquad(white(r, k), "bp", 2.0 * f, 2.2))) * e
    return _full(r, (660, 990), 0.050, puff)


@sfx("tell_launch", "cue", -16, 1, "The training launcher loads a stone: wooden catch, bronze latch, settling knock.",
     crest=15.0, fade_out=0.05)
def tell_launch(r):
    n = ns(0.55)
    out = np.zeros(n)
    for tt, f, g in ((0.0, 700, 0.8), (0.11, 940, 1.0)):
        place(out, click(r, 0.0022, lo=1800), tt, 0.8 * g)
        place(out, modal([f, f * 2.57, f * 4.9], [0.8, 0.35, 0.15], [0.035, 0.016, 0.008], dur=0.12), tt, g)
    place(out, modal([523, 1262, 1710, 2900], [0.35, 0.28, 0.2, 0.1], [0.13, 0.09, 0.07, 0.04], dur=0.4), 0.11, 0.55)
    place(out, thump(0.15, 200, 110, 0.015, 0.04, drive=2.0), 0.24, 0.6)
    place(out, _stone_ring(700, 1.0, 0.2), 0.24, 0.4)
    return out


# ---------------------------------------------------------------------------
# WHAT THE FOUR ELEMENTS DO TO EACH OTHER AND TO THE COURT: the sent wall, stone on stone, the rides, the hearths, the loaded wind
# ---------------------------------------------------------------------------


@sfx("tell_shove", "cue", -14, 2, "Rival is about to send his wall: the blocks shake in their bed, faster and harder, and grit runs off them.",
     crest=11.5, fade_out=0.03, variants=2)
def tell_shove(r):
    n = ns(0.34)
    t = tarr(n)
    out = np.zeros(n)
    tt, k = 0.0, 0
    while tt < 0.31:                                                                                # knocks that crowd together
        u = tt / 0.31
        place(out, knock(r, 26.0 / (1 + 1.6 * u), 1.3), tt, 1.0 + 0.9 * u, check=False)
        place(out, thump(0.05, 260 + 120 * u, 170, 0.006, 0.016, drive=1.6), tt, 0.36 + 0.26 * u, check=False)
        place(out, burst(r, 0.008, lo=900, hi=5500, att=0.0002, tau=0.0035), tt, 0.7 + 0.5 * u, check=False)
        tt += (0.050 - 0.028 * u) * r.uniform(0.85, 1.15)
        k += 1
    grit = scrape(r, n, 60, 700, 2600) * (0.25 + 0.75 * np.clip(t / 0.3, 0, 1)) * np.clip((0.33 - t) / 0.03, 0, 1)
    return (out + 0.40 * grit) * np.clip((0.338 - t) / 0.03, 0, 1) ** 1.5


@sfx("wall_shove", "earth", -14, 2, "The wall breaks loose and goes: a crack along its foot, a jolt, the first grind.", crest=16.0, fade_out=0.08)
def wall_shove(r):
    n = ns(0.5)
    t = tarr(n)
    out = mixn(n, (click(r, 0.003, lo=1200), 0.8), (burst(r, 0.12, lo=260, hi=3200, att=0.0005, tau=0.028), 1.3), (thump(0.3, 230, 105, 0.022, 0.050, drive=2.4), 0.8),
               (scrape(r, n, 48, 190, 1300) * ad(t, 0.03, 0.15), 0.42), (rattle(r, n, 0.02 + np.sort(r.random(34) ** 1.4) * 0.4, 0.03, 2.0), 0.6))
    for k, tt in enumerate((0.0, 0.021, 0.052)):
        place(out, knock(r, 60.0), tt, 0.9 * 0.65 ** k)
    return reverb(r, out, 0.3, 0.11, 4500)


@sfx("wall_shove_loop", "earth", -20, 2, "A wall grinding over paving: it sticks and slips, knocks at the joints, sheds grit (loop 1.5 s; level and pitch "
     "by speed).", loop=True, crest=12.0)
def wall_shove_loop(r):
    L = 1.5
    n = ns(L)
    body = scrape(r, n, 42, 150, 950, wrap=True)
    fine = scrape(r, n, 95, 900, 3400, wrap=True)
    low = snoise(r, n, m_bp(70, 240)) * loop_mod(r, n, 14, 0.5)
    joints = np.zeros(n)
    for tt in strat(r, 13, L):                                                                       # one joint of the paving every 0.8 m or so
        a = r.uniform(0.5, 1.0)
        add_at(joints, thump(0.08, 190, 95, 0.012, 0.030, drive=1.8), int(tt * SR), a, True)
        add_at(joints, knock(r, 45.0), int(tt * SR), 0.8 * a, True, check=False)
    peb = rattle(r, n, r.uniform(0, L, 46), 0.02, 0.8, wrap=True)
    return mixn(n, (body, 0.85), (fine, 0.22), (low, 0.5), (joints, 0.75), (peb, 0.6))


@sfx("wall_shove_end", "earth", -15, 2, "The sent wall stops dead: the grind bites, the upper blocks lurch on and knock. (That it breaks is wall_crumble.)",
     crest=16.0, fade_out=0.08)
def wall_shove_end(r):
    n = ns(0.5)
    t = tarr(n)
    out = mixn(n, (thump(0.3, 210, 98, 0.020, 0.045, drive=2.4), 0.8), (burst(r, 0.1, lo=220, hi=2400, att=0.0006, tau=0.024), 1.2),
               (scrape(r, n, 30, 170, 1100) * ad(t, 0.004, 0.06), 0.45), (rattle(r, n, 0.03 + np.sort(r.random(30) ** 1.3) * 0.38, 0.05, 6.0), 0.75))
    for tt, g in ((0.0, 0.9), (0.045, 0.7), (0.10, 0.5), (0.19, 0.3)):
        place(out, knock(r, r.uniform(25, 60)), tt, g)
    return reverb(r, out, 0.3, 0.10, 4500)


@sfx("stone_clash", "earth", -11, 3, "Two stones meet in the air: one hard dry crack that both ring to, splinters, and nothing under it (mass and speed: "
     "level and pitch).", crest=10.0, fade_out=0.05, variants=3)
def stone_clash(r):
    n = ns(0.42)
    out = mixn(n, (click(r, 0.0011, lo=2400), 1.3), (burst(r, 0.02, lo=900, hi=7500, att=0.0001, tau=0.0055), 1.25), (knock(r, vr(r, 13.0, 0.25), 2.2, 0.8), 1.5),
               (knock(r, vr(r, 21.0, 0.25), 1.8, 0.8), 1.2), (thump(0.06, 520, 330, 0.006, 0.010, drive=1.5), 0.45),
               (rattle(r, n, 0.012 + np.sort(r.random(30) ** 2.0) * 0.36, 0.004, 0.25, hard=1.5), 0.50))
    place(out, knock(r, 9.0, 2.2), r.uniform(0.005, 0.009), 0.7)                                    # the second corner
    place(out, click(r, 0.0010, lo=2600), 0.007, 0.5)
    return reverb(r, out, 0.35, 0.07, 7000)


@sfx("ride_water_loop", "water", -20, 2, "A wave underfoot: it breaks forward all the time, foam and gulps under the feet, drops falling behind (loop 1.5 s).",
     loop=True, crest=12.0)
def ride_water_loop(r):
    L = 1.5
    n = ns(L)
    curl = 0.6 + 0.4 * lfo(n, 4, r.uniform(0, 6))
    foam = bubbles(r, n, strat(r, 5200, L), 0.35, 3.2, 2.1, 0.05, wrap=True) * curl
    gulp = bubbles(r, n, np.concatenate([tt + r.random(10) * 0.09 for tt in strat(r, 9, L)]), 2.5, 14.0, 1.3, 0.14, 0.7, 0.5, wrap=True)
    rush = snoise(r, n, mprod(m_bp(150, 1500), m_pow(-0.3))) * curl * loop_mod(r, n, 9, 0.35)
    fall = drops(r, n, strat(r, 15, L), 0.9, 2.6, 1.0, wrap=True)
    return mixn(n, (norm_std(foam), 0.62), (norm_std(gulp), 0.45), (rush, 0.55), (fall, 0.7))


@sfx("ride_earth_loop", "earth", -20, 2, "A slab ridden over broken ground: heavy scrape, it jolts from stone to stone, gravel sprays (loop 1.5 s).",
     loop=True, crest=12.0)
def ride_earth_loop(r):
    L = 1.5
    n = ns(L)
    jolt = np.zeros(n)
    for tt in strat(r, 11, L):
        a = r.uniform(0.35, 1.0)
        add_at(jolt, thump(0.1, 150, 78, 0.016, 0.040, drive=2.0), int(tt * SR), a, True)
        add_at(jolt, knock(r, 20.0, dead=1.2), int(tt * SR), 0.9 * a, True, check=False)
        add_at(jolt, knock(r, 20.0), int((tt + 0.028) * SR), 0.4 * a, True, check=False)
    return mixn(n, (scrape(r, n, 55, 180, 1200, wrap=True), 0.70), (snoise(r, n, m_bp(70, 260)) * loop_mod(r, n, 12, 0.5), 0.45), (jolt, 0.9),
                (rattle(r, n, r.uniform(0, L, 130), 0.01, 0.5, wrap=True), 0.65))


@sfx("ride_fire_loop", "fire", -19, 2, "Two jets of flame under the feet: a hard steady roar in two pitches that beat, flicker on top, spitting (loop 1.5 s).",
     loop=True, crest=12.0)
def ride_fire_loop(r):
    L = 1.5
    n = ns(L)
    jets = np.zeros(n)
    for f, q in ((205, 1.4), (290, 1.5), (620, 1.1)):                                               # burning gas that is pushed: narrower and higher than a hearth
        jets += norm_std(tv_loop(snoise(r, n, m_bp(70, 5000)), "bp", f * np.exp(0.07 * snoise(r, n, m_lp(9))), q)) * flicker(r, n, 0.24, wrap=True)
    hiss = snoise(r, n, m_bp(1500, 6500)) * flicker(r, n, 0.45, wrap=True) ** 1.5
    out = mixn(n, (norm_std(jets), 1.0), (norm_std(flame(r, n, wrap=True, depth=0.42)), 0.55), (hiss, 0.17), (snaps(r, n, np.sort(r.uniform(0, L, 26)), wrap=True), 0.9))
    return warm(out, 1.3)


@sfx("ride_air_loop", "air", -20, 2, "Riding the wind: eddies that sing with the speed, dust and dry leaves in them (loop 1.5 s).", loop=True, crest=11.0)
def ride_air_loop(r):
    L = 1.5
    n = ns(L)
    v = 17.0 * np.exp(0.13 * lfo(n, 2, r.uniform(0, 6)) + 0.07 * lfo(n, 5, r.uniform(0, 6)))
    wind = vortices(r, n, v, (0.0020, 0.0034, 0.0060, 0.0115), wrap=True, gust=0.10, q=3.4)
    dust = snoise(r, n, m_bp(3200, 9000)) * loop_mod(r, n, 24, 0.9)
    return mixn(n, (wind, 1.0), (snoise(r, n, m_bp(110, 420)) * loop_mod(r, n, 5, 0.35), 0.5), (dust, 0.09), (leaves(r, n, r.uniform(0, L, 15), wrap=True), 0.36))


@sfx("flame_out", "fire", -20, 1, "A jet of flame let go: one last flap, the roar sinks and flutters out.", crest=15.0, fade_out=0.08)
def flame_out(r):
    n = ns(0.48)
    t = tarr(n)
    rate = curve(n, [(0, 26), (0.48, 9)], log=True)
    flap = 0.35 + 0.65 * (0.5 + 0.5 * np.cos(TWO_PI * np.cumsum(rate) / SR)) ** 1.4
    roar = norm_std(tv_biquad(white(r, n), "lp", curve(n, [(0, 2200), (0.12, 900), (0.48, 260)], log=True), 0.9)) * flap * ad(t, 0.006, 0.13)
    return mixn(n, (roar, 1.0), (thump(0.2, 170, 82, 0.03, 0.05, att=0.004, drive=1.5), 0.6), (snaps(r, n, np.sort(r.uniform(0.02, 0.35, 9))), 0.6))


@sfx("hearth_draw_loop", "fire", -20, 2, "Fire sucked out of a hearth: the flames lean over and are torn away in gulps, a hollow draught in the flue, embers "
     "rattling (loop 1.5 s).", loop=True, crest=12.0)
def hearth_draw_loop(r):
    L = 1.5
    n = ns(L)
    pull = 0.30 + 0.70 * ((np.arange(n) / n * 15.0) % 1.0) ** 1.3                                    # ten gulps a second, each swelling and cut off
    pull = filt_loop(pull, "lp", 120, 1)
    torn = flame(r, n, wrap=True, depth=0.40, low=140.0) * pull
    flue = tv_loop(snoise(r, n, m_bp(100, 3000)), "bp", 420 * 2 ** (0.35 * lfo(n, 2, r.uniform(0, 6))), 5.0)
    thin = snoise(r, n, m_bp(1400, 5200)) * pull ** 2
    ember = snaps(r, n, np.sort(r.uniform(0, L, 34)), wrap=True, lo=1400, hi=6500)
    return mixn(n, (norm_std(torn), 0.9), (norm_std(flue), 0.42), (thin, 0.17), (ember, 1.0))


@sfx("hearth_out", "fire", -15, 1, "A hearth quenched: water slaps into the embers, it screams, spits and sinks to wet bubbling and steam.", crest=15.0,
     fade_out=0.12)
def hearth_out(r):
    n = ns(0.95)
    t = tarr(n)
    hiss = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 6200), (0.12, 4300), (0.95, 2000)], log=True), 0.7))
    hiss *= (0.7 * ad(t, 0.006, 0.10) + ad(t, 0.03, 0.27)) * np.clip(1 + 0.5 * fnoise(r, n, hi=38), 0.1, None)
    boil = bubbles(r, n, 0.02 + r.exponential(0.22, 170), 1.8, 9.0, 1.4, 0.18, 0.8)
    spit = snaps(r, n, np.sort(r.exponential(0.16, 30)), lo=700, hi=3500)
    out = mixn(n, (slap(r, 0.5, 1.1), 0.75), (hiss, 0.62), (norm_std(boil), 0.42), (spit, 0.8), (fnoise(r, n, lo=140, hi=600) * ad(t, 0.02, 0.16), 0.35))
    return reverb(r, out, 0.4, 0.14, 5000)


@sfx("carried", "air", -18, 2, "The cyclone takes a loose stone: it scrapes, knocks once and is gone round, whirring.", crest=15.0, fade_out=0.05, variants=2)
def carried(r):
    n = ns(0.42)
    t = tarr(n)
    turn = 0.45 + 0.55 * np.cos(TWO_PI * np.cumsum(curve(n, [(0, 9), (0.42, 17)])) / SR + 0.4)
    whirr = vortices(r, n, curve(n, [(0, 9), (0.42, 16)]), (0.0045, 0.0085), q=3.0) * np.clip(turn, 0.1, 1) * ad(t, 0.05, 0.22)
    out = mixn(n, (whirr, 0.75), (scrape(r, n, 70, 400, 2200) * ad(t, 0.002, 0.045), 0.50), (rattle(r, n, np.sort(r.random(12) ** 1.4) * 0.25, 0.02, 0.6), 0.6))
    place(out, knock(r, vr(r, 14, 0.4)), 0.004, 0.9)
    return out


@sfx("spray", "water", -17, 2, "A puddle torn up by the wind: the sheet lifts with a rip, drops hiss around and patter down.", crest=15.0, fade_out=0.07)
def spray(r):
    n = ns(0.62)
    t = tarr(n)
    rip = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 700), (0.06, 1900), (0.62, 2600)], log=True), 0.9)) * np.clip(1 + 0.9 * fnoise(r, n, hi=85), 0.05, None)
    mist = bubbles(r, n, 0.01 + r.exponential(0.14, 2600), 0.25, 2.6, 2.1, 0.03, loud=0.5)
    return mixn(n, (slap(r, 0.3, 0.75), 0.75), (rip * ad(t, 0.012, 0.09), 0.55), (norm_std(mist), 0.34), (drops(r, n, 0.12 + np.sort(r.random(13)) * 0.45, 0.9, 2.8, 0.8), 0.55))


# ---------------------------------------------------------------------------
# AMBIENCE one-shots that belong to the library (everything else in the air: synth_ambience.py)
# ---------------------------------------------------------------------------


@sfx("vane_creak", "ambience", -26, 1, "A bronze wind vane turning: slow stick-slip metal creak with a dull ring.",
     variants=3, crest=14.0, fade_out=0.15, max_dur=1.45)
def vane_creak(r):
    n = ns(vr(r, 1.3, 0.1))
    t = tarr(n)
    dur = n / SR
    rate = curve(n, [(0, vr(r, 38, 0.3)), (dur * 0.45, vr(r, 120, 0.35)), (dur, vr(r, 30, 0.3))])
    rate = rate * np.exp(0.22 * fnoise(r, n, hi=9))
    phase = np.cumsum(rate) / SR
    ticks = np.zeros(n)
    ticks[1:][np.diff(np.floor(phase)) > 0] = 1.0
    ticks *= 0.5 + 0.5 * r.random(n)
    base = vr(r, 610, 0.12)
    y = np.zeros(n)
    for mult, q, g in ((1.0, 34, 1.0), (1.71, 40, 0.7), (2.63, 46, 0.5), (4.07, 50, 0.3)):
        y += g * norm_std(tv_biquad(ticks, "bp", base * mult * (1 + 0.04 * np.sin(TWO_PI * t / dur)), q))
    env = swell(n, 1.2, 1.4)
    return reverb(r, y * env + 0.05 * fnoise(r, n, lo=200, hi=900) * env, 0.6, 0.18, 4500)


@sfx("chime", "ambience", -26, 4, "One bronze tube of the chimes on the high ledge (Quiet Hour): the partials of a free bar, long and soft.", max_dur=3.2)
def chime(r):
    out = mixn(ns(2.6), (modal([A5, A5 * 1.003, A5 * 2.756, A5 * 5.404], [0.8, 0.5, 0.45, 0.12], [0.42, 0.38, 0.20, 0.06]), 1.0),
               (burst(r, 0.02, lo=2500, hi=7000, att=0.0004, tau=0.004), 0.10))
    return reverb(r, out, 0.8, 0.25, 7000, 0.01)


@sfx("stump_hum", "ambience", -30, 4, "Wind over a broken column of the Cistern (Quiet Hour): an open pipe that hums, breathy, a note to each.", loop=True)
def stump_hum(r):
    n = ns(2.0); t = tarr(n); f = 220.0          # whole periods in 2 s, so the loop closes
    y = sum(a * np.sin(TWO_PI * f * h * t + p) for h, a, p in ((1, 1.0, 0.0), (2, 0.32, 0.7), (3, 0.14, 1.9), (5, 0.04, 0.3))) * (1 + 0.10 * np.sin(TWO_PI * 1.5 * t) + 0.05 * np.sin(TWO_PI * 4.0 * t + 1))
    b = np.fft.irfft(np.fft.rfft(white(r, n)) * np.exp(-((np.fft.rfftfreq(n, 1 / SR) - 2 * f) / 160.0) ** 2), n)
    return y + 0.35 * norm_std(b)


@sfx("hollow_step", "movement", -22, 2, "A step on a slab with nothing under it (Quiet Hour): a dull knock and the room below it.")
def hollow_step(r):
    out = mixn(ns(0.55), (modal([96, 151, 238, 412], [1.0, 0.7, 0.35, 0.15], [0.085, 0.060, 0.035, 0.015]), 1.0),
               (fnoise(r, ns(0.05), lo=500, hi=2600) * np.exp(-tarr(ns(0.05)) / 0.008), 0.10))
    return reverb(r, out, 0.35, 0.30, 1800, 0.012)


@sfx("find_open", "ui", -20, 1, "Something the court has kept shows itself (Quiet Hour): low bowl, then two high ones that answer. D and A only.", max_dur=3.6)
def find_open(r):
    out = np.zeros(ns(3.0))
    for tt, f, g in ((0.0, D4, 1.0), (0.35, A4, 0.6), (0.80, D5, 0.55), (1.35, A5, 0.35)):
        place(out, modal([f, f * 1.0025, f * 2.71, f * 5.15], [0.7, 0.5, 0.22, 0.05], [0.50, 0.44, 0.16, 0.04]), tt, 0.5 * g, check=False)
    return reverb(r, out, 0.9, 0.28, 5000, 0.012)


def _pot(r, f, size=1.0):
    """One knock on fired clay: a short hollow bowl, dull above it."""
    m = [f, f * 2.14, f * 3.46, f * 5.1]
    return modal([q * r.uniform(0.985, 1.015) for q in m], [1.0, 0.55, 0.28, 0.10], [0.055 * size, 0.032 * size, 0.018 * size, 0.008])


@sfx("clay_knock", "earth", -26, 2, "A jar that rocks on its foot or knocks against the next one: two or three hollow taps.", variants=2)
def clay_knock(r):
    out = np.zeros(ns(0.42)); f = vr(r, 330, 430); tt, g = 0.0, 1.0
    for _ in range(3):
        place(out, _pot(r, f), tt, g); place(out, click(r, 0.003, lo=1200), tt, 0.25 * g)
        tt += r.uniform(0.075, 0.11); g *= 0.5
    return reverb(r, out, 0.25, 0.10, 4200)


@sfx("clay_burst_small", "earth", -21, 2, "A small pot goes to pieces: a crack, its last hollow note, shards that patter down.", variants=2)
def clay_burst_small(r):
    n = ns(0.75)
    crack = burst(r, 0.05, lo=900, hi=7000, att=0.0004, tau=0.010)
    out = mixn(n, (crack, 1.0), (_pot(r, vr(r, 420, 520), 0.7), 0.7))
    for _ in range(9):
        tt = 0.06 + 0.48 * r.random() ** 1.4
        place(out, _pot(r, r.uniform(900, 2300), 0.35), tt, 0.32 * (1 - tt))
    return reverb(r, out, 0.3, 0.12, 5200)


@sfx("clay_burst_large", "earth", -19, 2, "A tall jar bursts: a thud, a deep hollow bowl that breaks off, heavy shards and small ones after them.", variants=2)
def clay_burst_large(r):
    n = ns(1.05)
    out = mixn(n, (thump(0.18, 190, 85, 0.012, 0.05, drive=2.0), 0.9), (burst(r, 0.09, lo=400, hi=5000, att=0.0005, tau=0.018), 0.9), (_pot(r, vr(r, 205, 250), 1.3), 0.9))
    for _ in range(14):
        tt = 0.07 + 0.70 * r.random() ** 1.3
        place(out, _pot(r, r.uniform(480, 1500), 0.5), tt, 0.42 * (1 - 0.9 * tt))
    return reverb(r, out, 0.35, 0.14, 4600)


@sfx("wood_clatter", "earth", -24, 2, "Split wood or a staff falls over: dry knocks of two lengths, close together.", variants=2)
def wood_clatter(r):
    out = np.zeros(ns(0.70)); tt, g = 0.0, 1.0
    for k in range(5):
        f = r.uniform(420, 560) * (1.0 if k % 2 else 0.74)
        place(out, modal([f, f * 2.76, f * 5.4], [1.0, 0.45, 0.18], [0.030, 0.016, 0.007]), tt, g)
        place(out, burst(r, 0.02, lo=500, hi=2800, att=0.0005, tau=0.005), tt, 0.35 * g)
        tt += r.uniform(0.05, 0.13); g *= 0.68
    return reverb(r, out, 0.25, 0.10, 3800)


@sfx("lantern_chain", "earth", -27, 2, "A lantern knocked on its chain: links that slip, a thin bronze shell.", variants=2)
def lantern_chain(r):
    out = np.zeros(ns(0.95))
    place(out, modal([1180, 1890, 3020, 4470], [0.6, 0.45, 0.25, 0.1], [0.16, 0.10, 0.06, 0.03]), 0.0, 0.8)
    for _ in range(9):
        tt = 0.62 * r.random() ** 1.2
        f = r.uniform(2300, 4300)
        place(out, modal([f, f * 1.52], [0.5, 0.3], [0.018, 0.010]), tt, 0.40 * (1 - tt))
    return reverb(r, out, 0.4, 0.12, 6000)


# ---------------------------------------------------------------------------
# THE GREAT FORMS and the open land (docs/OPEN_LAND.md): a cinema sound, huge and deep. The blows are saturated low thuds (a phone hears
# their harmonics), a crack on top and a long tail; the loops are periodic and grow in the game by level and pitch.
# ---------------------------------------------------------------------------


def _great(name, vol, voices, notes, loop=False, variants=1, max_dur=1.5, priority=82, crest=11.0, fade_out=None):
    return sfx(name, "great", vol, voices, notes, variants=variants, loop=loop, max_dur=max_dur, priority=priority, crest=crest,
               fade_out=fade_out, trim=-55.0)


def _sub(r, f0, f1, tau_f, tau_a, drive=3.5, att=0.003):
    """The weight of a great blow: a falling sine driven hard."""
    return thump(0.2, vr(r, f0, 0.08), vr(r, f1, 0.08), tau_f, tau_a, att=att, drive=drive)


def _rumble(r, n, lo, hi, pts, rough=6.0, depth=0.5):
    """A low roll along a written contour of (time s, level) knots, uneven."""
    x = fnoise(r, n, lo=lo, hi=hi) * np.exp(depth * np.clip(fnoise(r, n, hi=rough), -2.5, 2.5))
    return norm_std(x) * curve(n, pts)


def _cracks(r, n, at, count, spread, kg_lo, kg_hi, snap=0.8):
    """Rock that tears: big knocks with a hard dry snap each, crowded after `at`."""
    out = np.zeros(n)
    for k in range(count):
        tt = at + (0.0 if k == 0 else spread * r.random() ** 1.6)
        g = 1.0 if k == 0 else r.uniform(0.25, 0.8)
        add_at(out, knock(r, r.uniform(kg_lo, kg_hi), hard=1.6, dead=0.7), ns(tt), g, check=False)
        add_at(out, burst(r, 0.05, lo=900, hi=9000, att=0.0002, tau=r.uniform(0.004, 0.012)), ns(tt), snap * g, check=False)
    return out


def _fall_of_stones(r, n, t0, t1, count, kg_lo=0.05, kg_hi=30.0):
    times = t0 + (t1 - t0) * np.sort(r.random(count)) ** 1.8
    fade = np.clip((t1 - tarr(n)) / max(t1 - t0, 0.1), 0, 1) ** 0.7
    return rattle(r, n, times, kg_lo, kg_hi) * fade


# --- gathering: a loop per element for as long as the button is held --------------------------------------------------------------------


@_great("great_gather_earth_loop", -15, 1, "Gathering, earth: the ground grinding deep under the feet, stones chattering (loop 3.0 s).",
        loop=True, priority=80)
def great_gather_earth_loop(r):
    L = 3.0
    n = ns(L)
    deep = warm(snoise(r, n, m_bp(38, 130)) * loop_mod(r, n, 5, 0.5), 3.0)
    grind_ = scrape(r, n, 26, 110, 700, wrap=True)
    split = np.zeros(n)
    for tt in strat(r, 7, L):
        add_at(split, knock(r, r.uniform(25, 90), dead=0.8), ns(tt), r.uniform(0.4, 1.0), True, check=False)
        add_at(split, thump(0.2, 95, 45, 0.03, 0.09, drive=2.5), ns(tt), 0.7, True)
    peb = rattle(r, n, r.uniform(0, L, 90), 0.02, 1.0, wrap=True)
    return warm(mixn(n, (deep, 0.9), (norm_std(grind_), 0.55), (split, 1.4), (peb, 0.5)), 1.5)


@_great("great_gather_water_loop", -15, 1, "Gathering, water: a whole river drawn up, heavy swells and boiling bubbles (loop 3.0 s).",
        loop=True, priority=80)
def great_gather_water_loop(r):
    L = 3.0
    n = ns(L)
    swell_ = 0.65 + 0.35 * lfo(n, 4, 0.5)
    deep = warm(snoise(r, n, m_bp(55, 220)) * swell_ * loop_mod(r, n, 4, 0.3), 2.2)
    body = snoise(r, n, m_bp(220, 900)) * loop_mod(r, n, 9, 0.45) * swell_
    spray_ = snoise(r, n, m_bp(2000, 7000)) * swell_ ** 3
    bub = bubbles(r, n, r.uniform(0, L, 480), 1.5, 14.0, wrap=True)
    glug = bubbles(r, n, strat(r, 24, L), 9.0, 30.0, loud=0.3, wrap=True)
    return mixn(n, (deep, 0.8), (body, 0.55), (spray_, 0.16), (norm_std(bub), 0.55), (norm_std(glug), 0.45))


@_great("great_gather_fire_loop", -14, 2, "The sun that hangs: a furnace the size of a house, a deep beating hum and spitting flame "
        "(loop 3.0 s). Gathered, and carried along while it falls.", loop=True, priority=84)
def great_gather_fire_loop(r):
    L = 3.0
    n = ns(L)
    t = np.arange(n) / SR
    hum = np.zeros(n)
    for f, a in ((48.0, 1.0), (50.0, 0.8), (73.0, 0.5), (97.0, 0.35)):       # whole cycles in the loop: the pairs beat
        hum += a * np.sin(TWO_PI * round(f * L) / L * t + r.uniform(0, 6))
    hum = warm(hum * (0.85 + 0.15 * lfo(n, 6)), 2.6)
    roar = flame(r, n, wrap=True, depth=0.5, low=55.0)
    sear = snoise(r, n, m_bp(3000, 9000)) * flicker(r, n, 0.6, wrap=True) ** 2
    sp = snaps(r, n, np.sort(r.uniform(0, L, 40)), wrap=True)
    return warm(mixn(n, (hum, 0.6), (norm_std(roar), 0.75), (sear, 0.10), (sp, 1.0)), 1.3)


@_great("great_gather_air_loop", -15, 1, "Gathering, air: the whole sky wound round, a hollow moan going faster (loop 3.0 s).",
        loop=True, priority=80)
def great_gather_air_loop(r):
    L = 3.0
    n = ns(L)
    spin = 0.5 + 0.5 * lfo(n, 9)
    wind = vortices(r, n, 11.0 * (1.0 + 0.45 * lfo(n, 9, 0.5)), [0.012, 0.007, 0.004], wrap=True)
    deep = warm(snoise(r, n, m_bp(60, 180)) * (0.6 + 0.4 * lfo(n, 9, 1.8)), 2.2)
    moan = tv_loop(snoise(r, n, m_bp(120, 1800)), "bp", 340 * 2 ** (0.5 * lfo(n, 3, 0.2)), 6.0)
    return mixn(n, (norm_std(wind) * (0.45 + 0.55 * spin), 0.85), (deep, 0.55), (norm_std(moan), 0.4))


@_great("great_full", -12, 1, "Everything is gathered: one deep toll, a drum and a bronze that hang in the air.", max_dur=2.0,
        priority=86, crest=13.0, fade_out=0.4)
def great_full(r):
    n = ns(2.0)
    bronze = modal([110, 164.8, 221, 293.7, 440], [1.0, 0.7, 0.55, 0.35, 0.18], [0.55, 0.45, 0.35, 0.25, 0.18], dur=1.9)
    return reverb(r, mixn(n, (_sub(r, 120, 55, 0.05, 0.22, 2.6), 1.0), (bronze, 0.5), (burst(r, 0.1, lo=200, hi=1600, tau=0.03), 0.35)), 0.9, 0.2)


# --- let loose -------------------------------------------------------------------------------------------------------------------------


@_great("great_loose_earth", -9, 1, "The earth is let loose: a double stamp, the ground splits and runs away.", max_dur=2.4,
        priority=92, crest=9.0, fade_out=0.35)
def great_loose_earth(r):
    n = ns(2.4)
    stamp = mixn(n, (_sub(r, 130, 36, 0.05, 0.28), 1.0))
    place(stamp, _sub(r, 110, 34, 0.04, 0.22), 0.11, 0.7, check=False)
    split = _cracks(r, n, 0.004, 22, 0.55, 15, 140)
    roll = _rumble(r, n, 55, 420, [(0, 0.3), (0.12, 1.0), (0.9, 0.45), (2.4, 0.0)])
    return reverb(r, warm(mixn(n, (stamp, 1.2), (split, 0.75), (roll, 0.28), (_fall_of_stones(r, n, 0.2, 2.0, 60), 0.3)), 1.5), 0.8, 0.16)


@_great("great_loose_water", -9, 1, "The wave is let loose: a wall of water stands up and starts to run.", max_dur=2.8, priority=92,
        crest=10.0, fade_out=0.5)
def great_loose_water(r):
    n = ns(2.8)
    head = mixn(n, (_sub(r, 100, 38, 0.07, 0.3, 2.8), 1.0), (slap(r, 0.6, size=3.2, bright=0.8), 0.9))
    rise = _rumble(r, n, 90, 1800, [(0, 0.45), (0.45, 1.0), (1.3, 0.6), (2.8, 0.0)], rough=11)
    foam = _rumble(r, n, 1500, 8000, [(0, 0.1), (0.6, 1.0), (1.6, 0.45), (2.8, 0.0)], rough=20)
    bub = bubbles(r, n, r.uniform(0.05, 2.2, 320), 3.0, 24.0)
    return reverb(r, mixn(n, (head, 1.0), (rise, 0.34), (foam, 0.09), (norm_std(bub), 0.08)), 0.8, 0.14)


@_great("great_sun_fall", -10, 1, "The sun is thrown down: a rush of fire and torn air that rises in pitch and level until it strikes "
        "(about 1.6 s).", max_dur=1.9, priority=92, crest=10.0, fade_out=0.12)
def great_sun_fall(r):
    d = 1.75
    n = ns(d)
    up = curve(n, [(0, 0.22), (0.5, 0.30), (1.1, 0.55), (1.6, 1.0), (1.75, 0.9)])
    f = curve(n, [(0, 220), (1.0, 500), (1.75, 2600)], log=True)
    rush = norm_std(tv_biquad(white(r, n), "bp", f, 0.9))
    howl = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 130), (1.75, 620)], log=True), 7.0))
    roar = norm_std(flame(r, n, depth=0.45, low=60.0))
    scream = harm_osc(curve(n, [(0, 90), (1.75, 420)], log=True), 18, 1.1) * up ** 2
    start = _sub(r, 90, 45, 0.05, 0.14, 2.4)
    return warm(mixn(n, (rush * up ** 1.5, 0.7), (howl * up, 0.3), (roar * up, 0.55), (norm_std(scream), 0.16), (start, 1.2)), 1.3)


@_great("great_loose_air", -10, 1, "The storm is let loose: the air opens with a deep clap and climbs away howling.", max_dur=2.8,
        priority=92, crest=10.0, fade_out=0.6)
def great_loose_air(r):
    n = ns(2.8)
    clap = mixn(n, (_sub(r, 95, 34, 0.06, 0.32, 2.6), 1.0), (burst(r, 0.2, lo=150, hi=2500, att=0.001, tau=0.07), 0.7))
    env = curve(n, [(0, 0.5), (0.35, 1.0), (1.4, 0.7), (2.8, 0.0)])
    howl = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 180), (0.7, 900), (2.8, 420)], log=True), 3.5)) * env
    body = _rumble(r, n, 90, 1200, [(0, 0.4), (0.3, 1.0), (2.8, 0.0)], rough=9)
    return reverb(r, mixn(n, (clap, 1.0), (howl, 0.3), (body, 0.3), (leaves(r, n, r.uniform(0.1, 2.0, 40)), 0.25)), 0.9, 0.16)


# --- earth: the teeth and the peak ------------------------------------------------------------------------------------------------------


@_great("great_earth_run_loop", -13, 2, "Rock breaking through the ground in a running line: rumble and hard cracks (loop 1.5 s).",
        loop=True, priority=88, crest=11.0)
def great_earth_run_loop(r):
    L = 1.5
    n = ns(L)
    deep = warm(snoise(r, n, m_bp(42, 160)) * loop_mod(r, n, 9, 0.5), 3.0)
    mid = scrape(r, n, 45, 160, 1100, wrap=True)
    hit = np.zeros(n)
    for tt in strat(r, 14, L):
        a = r.uniform(0.45, 1.0)
        add_at(hit, thump(0.15, 140, 52, 0.018, 0.05, drive=2.8), ns(tt), a, True)
        add_at(hit, knock(r, r.uniform(10, 60), hard=1.5), ns(tt), a, True, check=False)
        add_at(hit, burst(r, 0.02, lo=1200, hi=8000, att=0.0002, tau=0.004), ns(tt), 0.55 * a, True, check=False)
    return warm(mixn(n, (deep, 0.8), (norm_std(mid), 0.4), (hit, 1.3), (rattle(r, n, r.uniform(0, L, 110), 0.02, 3.0, wrap=True), 0.5)), 1.4)


@_great("great_tooth", -13, 3, "One tooth of rock breaks out of the ground: crack, thud, grit.", variants=3, max_dur=0.9, priority=83,
        crest=12.0, fade_out=0.12)
def great_tooth(r):
    n = ns(0.9)
    return mixn(n, (_sub(r, 150, 50, 0.02, 0.09, 3.0), 0.9), (_cracks(r, n, 0.001, 6, 0.09, vr(r, 30, 0.5), 80), 0.9),
                (_rumble(r, n, 120, 1400, [(0, 0.8), (0.06, 1.0), (0.9, 0.0)], rough=18), 0.22), (_fall_of_stones(r, n, 0.1, 0.75, 16), 0.35))


@_great("great_earth_peak", -7.5, 1, "The peak bursts out: a sub blow, rock tearing apart, debris raining down for seconds.",
        max_dur=4.6, priority=98, crest=9.0, fade_out=0.9)
def great_earth_peak(r):
    n = ns(4.6)
    blow = mixn(n, (_sub(r, 150, 27, 0.09, 0.6, 4.0), 1.0))
    place(blow, _sub(r, 100, 30, 0.06, 0.4, 3.5), 0.13, 0.75, check=False)
    place(blow, _sub(r, 80, 28, 0.05, 0.3, 3.0), 0.55, 0.4, check=False)
    tear = scrape(r, n, 60, 250, 2400) * curve(n, [(0, 0.9), (0.15, 1.0), (1.0, 0.35), (1.7, 0.0), (4.6, 0.0)])
    split = _cracks(r, n, 0.002, 40, 1.1, 20, 260, snap=1.0)
    roll = _rumble(r, n, 45, 320, [(0, 0.7), (0.3, 1.0), (1.8, 0.45), (3.0, 0.22), (4.6, 0.0)], rough=5)
    rain = _fall_of_stones(r, n, 0.45, 4.2, 260, 0.05, 45.0)
    thuds = np.zeros(n)
    for tt in (0.95, 1.35, 1.6, 2.15, 2.7, 3.3):
        add_at(thuds, _sub(r, 120, 45, 0.02, 0.09, 2.5), ns(vr(r, tt, 0.05) + r.uniform(-0.08, 0.08)), r.uniform(0.3, 0.7) * (1.0 - tt / 5), check=False)
    x = mixn(n, (blow, 1.6), (split, 0.8), (norm_std(tear), 0.20), (roll, 0.30), (rain, 0.55), (thuds, 0.8))
    return reverb(r, warm(x, 1.6), 1.2, 0.16)


# --- water: the wave ---------------------------------------------------------------------------------------------------------------------


@_great("great_wave_loop", -11, 2, "The wave as high as a house: a churning roar with sheets of water slapping over (loop 3.0 s).",
        loop=True, priority=90, crest=11.0)
def great_wave_loop(r):
    L = 3.0
    n = ns(L)
    deep = warm(snoise(r, n, m_bp(45, 190)) * loop_mod(r, n, 3, 0.35), 2.8)
    roar = snoise(r, n, mprod(m_bp(160, 2400), m_pow(-0.3))) * loop_mod(r, n, 7, 0.35) * (0.82 + 0.18 * lfo(n, 4, 1.0))
    foam = snoise(r, n, m_bp(2200, 8500)) * loop_mod(r, n, 16, 0.45)
    sl = np.zeros(n)
    for tt in strat(r, 9, L):
        add_at(sl, slap(r, 0.35, size=r.uniform(1.6, 3.0), bright=0.7), ns(tt), r.uniform(0.3, 0.8), True, check=False)
    bub = bubbles(r, n, r.uniform(0, L, 420), 2.0, 20.0, wrap=True)
    return mixn(n, (deep, 0.7), (roar, 0.8), (foam, 0.16), (sl, 0.4), (norm_std(bub), 0.3))


@_great("great_wave_break", -8, 2, "The wave strikes a height and breaks: a thunderclap of water, then tons of spray falling back.",
        max_dur=3.6, priority=95, crest=9.5, fade_out=0.8)
def great_wave_break(r):
    n = ns(3.6)
    head = mixn(n, (_sub(r, 130, 32, 0.07, 0.36, 3.2), 1.0), (slap(r, 0.8, size=3.6, bright=1.1), 1.3))
    place(head, slap(r, 0.5, size=2.0), 0.12, 0.6, check=False)
    fall = _rumble(r, n, 300, 4000, [(0, 1.0), (0.4, 0.8), (1.4, 0.3), (3.6, 0.0)], rough=14)
    rain = _rumble(r, n, 2500, 9000, [(0, 0.2), (0.7, 1.0), (1.8, 0.4), (3.6, 0.0)], rough=30)
    dr = drops(r, n, np.sort(r.uniform(0.6, 3.1, 90)))
    return reverb(r, mixn(n, (head, 1.0), (fall, 0.33), (rain, 0.11), (dr, 0.3), (norm_std(bubbles(r, n, r.uniform(0.05, 2.0, 260), 3, 22)), 0.07)), 1.0, 0.15)


# --- fire: the burst ---------------------------------------------------------------------------------------------------------------------


@_great("great_sun_burst", -7, 1, "The sun strikes: a white-hot crack, the floor drops out in a sub boom, then thunder rolls away "
        "for five seconds.", max_dur=5.8, priority=99, crest=8.5, fade_out=1.4)
def great_sun_burst(r):
    n = ns(5.8)
    crack = mixn(n, (burst(r, 0.12, lo=1800, att=0.0001, tau=0.018), 1.0), (click(r, 0.0015, lo=5000), 1.0),
                 (burst(r, 0.3, lo=500, hi=5000, att=0.0005, tau=0.08), 0.8))
    drop = _sub(r, 170, 24, 0.16, 0.85, 4.5)
    bloom = norm_std(flame(r, n, depth=0.5, low=50.0)) * curve(n, [(0, 0.6), (0.08, 1.0), (0.9, 0.35), (2.2, 0.06), (5.8, 0.0)])
    roll = _rumble(r, n, 40, 260, [(0, 0.6), (0.25, 0.9), (0.8, 0.4), (1.25, 0.85), (1.9, 0.35), (2.5, 0.6), (3.4, 0.25), (4.0, 0.35), (5.8, 0.0)],
                   rough=5, depth=0.55)
    sky = _rumble(r, n, 200, 900, [(0, 0.8), (0.9, 0.3), (1.35, 0.6), (2.6, 0.2), (5.8, 0.0)], rough=9)
    x = mixn(n, (crack, 0.9), (drop, 1.9), (bloom, 0.5), (roll, 0.55), (sky, 0.16), (snaps(r, n, np.sort(r.uniform(0.3, 4.0, 70))), 0.5))
    return reverb(r, warm(x, 1.5), 1.4, 0.18)


@_great("great_quench", -12, 1, "Water over the melt: a great roar of steam that thins away.", max_dur=2.8, priority=86, fade_out=0.6)
def great_quench(r):
    n = ns(2.8)
    hiss = _rumble(r, n, 1400, 9000, [(0, 0.7), (0.15, 1.0), (1.0, 0.45), (2.8, 0.0)], rough=18)
    body = _rumble(r, n, 200, 1200, [(0, 1.0), (0.5, 0.5), (2.8, 0.0)], rough=9)
    return mixn(n, (hiss, 0.6), (body, 0.45), (_sub(r, 90, 45, 0.04, 0.15, 2.2), 1.0), (snaps(r, n, np.sort(r.uniform(0.0, 1.8, 40))), 0.6))


# --- air: the storm -----------------------------------------------------------------------------------------------------------------------


@_great("great_storm_low_loop", -12, 2, "The storm's foot: a freight-train roar with things knocking about in it (loop 3.0 s).",
        loop=True, priority=90, crest=11.0)
def great_storm_low_loop(r):
    L = 3.0
    n = ns(L)
    turn = 0.75 + 0.25 * lfo(n, 5)
    deep = warm(snoise(r, n, m_bp(45, 170)) * loop_mod(r, n, 6, 0.4) * turn, 2.8)
    mid = snoise(r, n, mprod(m_bp(150, 900), m_pow(-0.4))) * loop_mod(r, n, 9, 0.4) * turn
    knk = np.zeros(n)
    for tt in strat(r, 11, L):
        add_at(knk, knock(r, r.uniform(3, 40), dead=1.3), ns(tt), r.uniform(0.3, 0.9), True, check=False)
    return mixn(n, (deep, 0.85), (mid, 0.75), (knk, 0.7))


@_great("great_storm_high_loop", -15, 2, "High in the storm: several howling voices that rise and fall against each other (loop 3.0 s).",
        loop=True, priority=86, crest=11.0)
def great_storm_high_loop(r):
    L = 3.0
    n = ns(L)
    out = np.zeros(n)
    for f, c, ph, q, g in ((430, 2, 0.0, 9.0, 1.0), (640, 3, 2.1, 8.0, 0.75), (1150, 2, 4.0, 6.0, 0.45), (250, 1, 1.0, 7.0, 0.8)):
        swing = 2 ** (0.42 * lfo(n, c, ph))
        out += g * norm_std(tv_loop(snoise(r, n, m_bp(100, 5000)), "bp", f * swing, q)) * (0.55 + 0.45 * lfo(n, c, ph - 0.4))
    air = snoise(r, n, m_bp(2500, 7000)) * loop_mod(r, n, 8, 0.5)
    return mixn(n, (norm_std(out), 1.0), (air, 0.18), (leaves(r, n, r.uniform(0, L, 26), wrap=True), 0.6))


@_great("great_storm_end", -11, 1, "The storm comes apart: the howl sinks away and what it carried comes down.", max_dur=3.6,
        priority=88, fade_out=0.8)
def great_storm_end(r):
    n = ns(3.6)
    env = curve(n, [(0, 0.9), (0.3, 1.0), (1.6, 0.35), (3.6, 0.0)])
    howl = norm_std(tv_biquad(white(r, n), "bp", curve(n, [(0, 700), (3.6, 110)], log=True), 4.0)) * env
    body = _rumble(r, n, 80, 800, [(0, 1.0), (1.2, 0.35), (3.6, 0.0)], rough=8)
    thuds = np.zeros(n)
    for tt in (0.5, 0.82, 1.05, 1.5, 1.95, 2.6):
        add_at(thuds, _sub(r, 130, 48, 0.02, 0.08, 2.5), ns(tt + r.uniform(-0.08, 0.08)), r.uniform(0.35, 0.85), check=False)
    return reverb(r, mixn(n, (howl, 0.5), (body, 0.4), (thuds, 0.8), (_fall_of_stones(r, n, 0.3, 2.9, 90, 0.05, 20.0), 0.45)), 0.9, 0.15)


# --- the land itself ------------------------------------------------------------------------------------------------------------------------


@_great("great_tree_crack", -13, 2, "A trunk gives way: sharp wooden cracks, then a long groan as it goes over.", max_dur=1.6,
        priority=70, crest=13.0, fade_out=0.3)
def great_tree_crack(r):
    n = ns(1.6)
    snap = np.zeros(n)
    for tt, a in ((0.0, 1.0), (0.05, 0.6), (0.13, 0.75), (0.31, 0.4), (0.62, 0.3)):
        f = r.uniform(230, 420)
        add_at(snap, modal([f, f * 2.3, f * 3.9, f * 6.1], [1.0, 0.7, 0.45, 0.25], [0.030, 0.018, 0.010, 0.006]), ns(tt), a, check=False)
        add_at(snap, burst(r, 0.04, lo=1200, hi=9000, att=0.0002, tau=0.006), ns(tt), 0.8 * a, check=False)
    rate = curve(n, [(0, 30), (0.7, 55), (1.6, 110)])
    pulses = (np.diff(np.floor(np.cumsum(rate) / SR), prepend=0) > 0) * r.uniform(0.5, 1.0, n)
    creak = tv_biquad(pulses, "bp", curve(n, [(0, 520), (1.6, 300)], log=True), 9.0)
    creak = norm_std(creak) * curve(n, [(0, 0.0), (0.25, 0.7), (1.1, 1.0), (1.6, 0.0)])
    return mixn(n, (snap, 1.0), (creak, 0.14), (leaves(r, n, np.sort(r.uniform(0.3, 1.45, 30))), 0.25))


@_great("great_tree_fall", -11, 3, "A great tree comes down: the trunk strikes, branches break, the crown thrashes and settles.",
        variants=2, max_dur=2.4, priority=78, crest=10.5, fade_out=0.5)
def great_tree_fall(r):
    n = ns(2.4)
    brk = np.zeros(n)
    for tt in np.sort(r.random(24)) ** 2 * 0.55:
        f = r.uniform(260, 900)
        add_at(brk, modal([f, f * 2.4, f * 4.2], [1.0, 0.6, 0.3], [0.016, 0.009, 0.005]), ns(tt), r.uniform(0.2, 0.8), check=False)
        add_at(brk, burst(r, 0.02, lo=1500, hi=9000, att=0.0002, tau=0.004), ns(tt), r.uniform(0.2, 0.7), check=False)
    crown = _rumble(r, n, 1600, 8000, [(0, 0.7), (0.1, 1.0), (0.7, 0.4), (2.4, 0.0)], rough=28)
    thrash = leaves(r, n, np.sort(r.random(90)) ** 1.5 * 1.8)
    trunk = mixn(n, (_sub(r, 140, 42, 0.03, 0.18, 3.2), 1.0), (burst(r, 0.2, lo=100, hi=900, att=0.001, tau=0.06), 0.7))
    place(trunk, _sub(r, 100, 45, 0.03, 0.1, 2.5), vr(r, 0.3, 0.3), 0.45, check=False)
    return reverb(r, mixn(n, (trunk, 1.1), (brk, 0.6), (crown, 0.16), (thrash, 0.4)), 0.7, 0.12)


@_great("great_rock_thud", -11, 3, "Tons of rock meet the ground: a deep thud, stone on stone, grit.", variants=3, max_dur=1.6,
        priority=80, crest=10.0, fade_out=0.3)
def great_rock_thud(r):
    n = ns(1.6)
    return reverb(r, mixn(n, (_sub(r, 125, 34, 0.035, 0.22, 3.5), 1.2), (_cracks(r, n, 0.001, 7, 0.14, vr(r, 80, 0.4), 220, snap=0.5), 0.75),
                          (_rumble(r, n, 70, 700, [(0, 1.0), (0.2, 0.6), (1.6, 0.0)], rough=14), 0.25),
                          (_fall_of_stones(r, n, 0.1, 1.2, 36, 0.05, 6.0), 0.35)), 0.6, 0.12)


@_great("great_ruin_collapse", -10, 2, "Masonry comes down: block after block thuds and clatters into a heap, dust hissing after.",
        max_dur=3.8, priority=84, crest=9.0, fade_out=0.8)
def great_ruin_collapse(r):
    n = ns(3.8)
    heap = np.zeros(n)
    for k in range(20):
        tt = 0.0 if k == 0 else 2.2 * r.random() ** 1.3
        a = 1.0 if k == 0 else r.uniform(0.3, 0.9) * (1.0 - tt / 3.0)
        add_at(heap, _sub(r, r.uniform(100, 160), r.uniform(36, 55), 0.02, 0.09, 3.0), ns(tt), a, check=False)
        add_at(heap, knock(r, r.uniform(40, 200), hard=1.3, dead=0.9), ns(tt), a, check=False)
        add_at(heap, burst(r, 0.05, lo=600, hi=6000, att=0.0003, tau=0.012), ns(tt), 0.5 * a, check=False)
    roll = _rumble(r, n, 55, 360, [(0, 0.8), (0.4, 1.0), (1.8, 0.4), (3.8, 0.0)], rough=7)
    dust = _rumble(r, n, 1800, 7000, [(0, 0.1), (0.8, 1.0), (2.0, 0.5), (3.8, 0.0)], rough=6, depth=0.2)
    return reverb(r, mixn(n, (heap, 1.0), (roll, 0.3), (dust, 0.05), (_fall_of_stones(r, n, 0.1, 3.0, 150, 0.1, 30.0), 0.5)), 0.9, 0.14)


@_great("great_big_splash", -12, 2, "Something huge lands in the water: a deep gulp, a column of water and its long fall back.",
        max_dur=2.8, priority=76, crest=11.0, fade_out=0.6)
def great_big_splash(r):
    n = ns(2.8)
    head = mixn(n, (_sub(r, 110, 40, 0.05, 0.2, 2.5), 0.8), (slap(r, 0.6, size=2.6), 1.0), (dsine(3260 / 48, 0.12, g=0.5), 0.7))
    back = _rumble(r, n, 700, 6000, [(0, 0.1), (0.45, 0.2), (0.75, 1.0), (1.5, 0.35), (2.8, 0.0)], rough=22)
    return mixn(n, (head, 1.0), (back, 0.22), (drops(r, n, np.sort(r.uniform(0.6, 2.4, 50))), 0.35),
                (norm_std(bubbles(r, n, r.uniform(0.03, 1.4, 160), 3, 26)), 0.11))


@_great("great_wildfire_loop", -18, 2, "Land on fire: a broad low roar, many trees and grass crackling and popping (loop 3.0 s).",
        loop=True, priority=60, crest=13.0)
def great_wildfire_loop(r):
    L = 3.0
    n = ns(L)
    roar = flame(r, n, wrap=True, depth=0.5, low=80.0) + 0.6 * snoise(r, n, m_bp(90, 500)) * loop_mod(r, n, 2, 0.4)
    sp = snaps(r, n, np.sort(r.uniform(0, L, 130)), wrap=True)
    pops = np.zeros(n)
    for tt in strat(r, 7, L):
        add_at(pops, modal([r.uniform(180, 340), r.uniform(600, 900)], [1.0, 0.5], [0.02, 0.01]), ns(tt), r.uniform(0.3, 1.0), True)
    return mixn(n, (norm_std(roar), 0.7), (sp, 1.6), (pops, 0.6))


# ---------------------------------------------------------------------------
# MIX: the one place where relative playback levels are balanced
# (K-weighted loudest-100 ms, before 3D attenuation and bus volume)
# ---------------------------------------------------------------------------

MIX_TRIM = -2.0   # headroom for the whole table, so the loudest targets stay reachable with volume <= 0 dB

MIX = {
    # player feedback and telegraphs sit on top
    "perfect_deflect": -10.0, "deflect": -13.0, "block": -15.5, "guard_break": -11.0, "knockdown": -13.0,
    "hit_heavy": -12.0, "hit_light": -15.0, "control_lost": -18.0, "charge_ready": -10.0,
    "tell_lightning": -8.5, "tell_earth": -10.0, "tell_earth_heavy": -10.0, "tell_heat": -10.0, "tell_launch": -12.0,
    "tell_flare": -14.0, "tell_gust": -14.0, "tell_lash": -14.0, "tell_ice": -11.0, "tell_cyclone": -11.0, "tell_fire_whirl": -11.0, "tell_waterspout": -11.0, "tell_blaze": -11.0, "tell_shove": -11.0,
    "near_miss": -15.0, "body_slam": -13.0,
    # the element in a hit, on top of hit_light / hit_heavy
    "hit_stone": -16.0, "hit_water": -16.0, "hit_ice": -16.5, "hit_fire": -15.5, "hit_air": -16.0, "hit_bolt": -16.0,
    # big events
    "lightning_strike": -10.0, "lightning_redirect": -11.0, "fire_release": -10.5, "wall_raise": -12.5,
    "wall_crumble": -14.5, "stone_impact_heavy": -11.0, "stone_impact": -14.0, "stone_impact_small": -19.0,
    "stone_rip": -15.5, "stone_rip_heavy": -13.0, "ice_shatter": -12.5, "water_splash_big": -12.5,
    "water_splash": -15.0, "lava_splat": -15.0, "lava_pour": -15.0,
    # actions
    "stone_launch": -16.0, "stone_tumble": -20.0, "whoosh_light": -20.0, "whoosh_heavy": -17.0, "fire_jab": -15.0,
    "fire_ignite": -18.0, "vent_heat": -16.0, "water_whip": -15.0, "freeze": -16.0, "ice_crack": -17.0,
    "air_push": -15.0, "air_gust": -13.0, "air_bend": -20.0, "conduct_buzz": -16.0, "spark": -20.0,
    "melt_rise": -16.5, "crust_hiss": -20.0, "cool_crack": -19.0, "steam_hiss": -17.0, "ice_melt_drip": -25.0,
    "dash_air": -17.0, "evade_whoosh": -20.0, "land": -20.0,
    "stone_clash": -10.5, "wall_shove": -13.5, "wall_shove_end": -15.0, "flame_out": -19.0, "hearth_out": -15.0, "carried": -18.0, "spray": -17.0,
    # foley
    "step_stone": -28.0, "step_water": -26.0, "step_metal": -26.0, "cloth": -30.0, "guard_up": -23.0,
    # loops
    "heat_crackle_loop": -25.0, "heat_draw_loop": -23.0, "lava_bubble_loop": -23.0, "lava_wave_loop": -20.0,
    "stone_roll_loop": -23.0, "water_draw_loop": -22.0, "water_shield_loop": -23.0, "fire_charge_loop": -19.0,
    "lightning_charge_loop": -19.0, "glide_loop": -26.0, "stone_fly_loop": -11.0, "water_fly_loop": -11.0,
    "ice_fly_loop": -11.0, "earth_charge_loop": -20.0, "water_charge_loop": -20.5, "air_charge_loop": -20.0,
    "wall_shove_loop": -16.0, "ride_water_loop": -19.0, "ride_earth_loop": -18.5, "ride_fire_loop": -18.5, "ride_air_loop": -19.5, "hearth_draw_loop": -19.0,
    "full_earth": -17.0, "full_water": -17.5, "full_fire": -17.0, "full_air": -17.0,
    # interface
    "ui_tap": -27.0, "ui_select": -22.0, "ui_back": -24.0, "element_earth": -21.0, "element_water": -21.0,
    "element_fire": -21.0, "element_air": -21.0, "unlock": -16.0, "tick": -22.0, "challenge_fail": -19.0,
    "vane_creak": -26.0, "chime": -27.0, "hollow_step": -21.0, "stump_hum": -29.0, "find_open": -20.0,
    # the great forms and the open land: their blows are the loudest things in the game
    "great_gather_earth_loop": -15.0, "great_gather_water_loop": -15.5, "great_gather_fire_loop": -14.0, "great_gather_air_loop": -15.0,
    "great_full": -11.0, "great_loose_earth": -8.5, "great_loose_water": -8.5, "great_sun_fall": -10.0, "great_loose_air": -9.5,
    "great_earth_run_loop": -12.0, "great_tooth": -13.0, "great_earth_peak": -7.0, "great_wave_loop": -11.0, "great_wave_break": -8.0,
    "great_sun_burst": -7.0, "great_quench": -13.0, "great_storm_low_loop": -12.0, "great_storm_high_loop": -15.0, "great_storm_end": -11.0,
    "great_tree_crack": -14.0, "great_tree_fall": -11.5, "great_rock_thud": -11.0, "great_ruin_collapse": -10.0, "great_big_splash": -12.0,
    "great_wildfire_loop": -18.0,
    # small things in the walls: under every blow
    "clay_knock": -27.0, "clay_burst_small": -23.0, "clay_burst_large": -20.5, "wood_clatter": -25.0, "lantern_chain": -28.0,
}

PRIORITY = {"cue": 100, "combat": 80, "ui": 90, "lightning": 70, "earth": 60, "fire": 60, "water": 55,
            "thermal": 50, "air": 45, "great": 82, "movement": 20, "ambience": 10}
FEEDBACK = {"hit_light": 90, "hit_heavy": 92, "block": 90, "deflect": 95, "perfect_deflect": 96,
            "guard_break": 96, "knockdown": 94, "control_lost": 85, "whoosh_light": 40, "whoosh_heavy": 45,
            "cloth": 15, "stone_tumble": 30, "clay_knock": 14, "clay_burst_small": 28, "clay_burst_large": 30, "wood_clatter": 16, "lantern_chain": 14, "near_miss": 88, "body_slam": 91, "hit_stone": 74, "hit_water": 74, "hit_ice": 74, "hit_fire": 74, "hit_air": 74, "hit_bolt": 74, "lightning_strike": 85, "fire_release": 75, "stone_clash": 78}


def priority_of(spec: Spec) -> int:
    base = FEEDBACK.get(spec.group, PRIORITY.get(spec.category, 40))
    # managed loops carry state the player needs to hear; they outrank one-shot garnish of the same family
    return min(base + 5, 99) if spec.loop else base


# ---------------------------------------------------------------------------
# finishing / output
# ---------------------------------------------------------------------------


def best_loop_start(x: np.ndarray) -> int:
    """Pick the rotation of a periodic loop at whose start Godot's compression (QOA) errs least, and among those the one with the steadiest level across it.

    The loop is periodic, so every rotation has a smooth seam. But at the start the decoder knows nothing of what went before:
    it expects silence that goes on in a straight line. A loop that begins far from zero comes back with a burst of errors in its
    first samples, and that ticks once in every turn. So it begins where the line through zero is flat."""
    n = 20                                                   # samples of a slice: they share one step of loudness
    a, b, c = x, np.roll(x, -1), np.roll(x, -2)
    bend = np.abs(c - 2.0 * b + a)
    bend = np.concatenate([bend, bend[:n]])
    most = np.lib.stride_tricks.sliding_window_view(bend, n - 2)[:len(x)].max(axis=1)
    err = np.maximum(np.maximum(np.abs(a), np.abs(b - 2.0 * a)), most) / np.max(np.abs(x))
    good = np.nonzero(err <= max(1.6 * err.min(), 0.003))[0]
    cs = np.concatenate([[0.0], np.cumsum(np.concatenate([x, x, x]) ** 2)])
    jump = np.zeros(len(good))
    for w in (ns(0.025), ns(0.1)):
        k = good + len(x)
        jump += np.abs(np.log10((cs[k + w] - cs[k] + 1e-12) / (cs[k] - cs[k - w] + 1e-12)))
    return int(good[np.argmin(jump)])


def finish(x: np.ndarray, spec: Spec) -> np.ndarray:
    x = np.asarray(x, dtype=np.float64)
    if spec.crest:
        rms = float(np.sqrt(np.mean(x ** 2)))
        ceil = rms * 10 ** (spec.crest / 20)
        x = ceil * np.tanh(x / ceil)
    if spec.loop:
        x = circ_hp(x - x.mean(), 22.0)
        x = np.roll(x, -best_loop_start(x))
    else:
        x = x - x.mean()
        sos = signal.butter(2, 22.0, "highpass", fs=SR, output="sos")
        x = signal.sosfiltfilt(sos, x)
        pk = np.max(np.abs(x))
        w = ns(0.005)
        pad = (-len(x)) % w
        env = np.abs(np.concatenate([x, np.zeros(pad)])).reshape(-1, w).max(axis=1)
        idx = np.nonzero(env > pk * 10 ** (spec.trim / 20))[0]
        a = max(idx[0] * w - ns(0.001), 0)
        b = min((idx[-1] + 1) * w + ns(0.004), len(x))
        x = x[a:b].copy()
        capped = len(x) > ns(spec.max_dur)
        if capped:
            x = x[:ns(spec.max_dur)].copy()
        fo = ns(spec.fade_out if spec.fade_out else min(0.03, 0.12 * len(x) / SR))
        if capped:
            fo = max(fo, ns(0.15 if spec.max_dur > 0.5 else 0.05))
        fo = min(fo, len(x) // 2)
        fi = min(ns(spec.fade_in), len(x) // 2)
        if fi:
            x[:fi] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(fi) / fi)
        if fo:
            x[-fo:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(fo) / fo)
        x[-1] = 0.0
        win = np.sin(np.pi * (np.arange(len(x)) + 0.5) / len(x)) ** 2   # zero at both ends
        x = x - win * (np.mean(x) / np.mean(win))                      # remove residual DC, keep fades
    return x * (10 ** (spec.peak / 20) / np.max(np.abs(x)))


def wav_bytes(x: np.ndarray, loop: bool) -> bytes:
    q = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    data = q.tobytes()
    fmt = struct.pack("<HHIIHH", 1, 1, SR, SR * 2, 2, 16)
    chunks = b"fmt " + struct.pack("<I", len(fmt)) + fmt
    if loop:
        smpl = struct.pack("<9I", 0, 0, int(round(1e9 / SR)), 60, 0, 0, 0, 1, 0)
        smpl += struct.pack("<6I", 0, 0, 0, len(q) - 1, 0, 0)
        chunks += b"smpl" + struct.pack("<I", len(smpl)) + smpl
    chunks += b"data" + struct.pack("<I", len(data)) + data
    return b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks


def momentary_db(x: np.ndarray) -> float:
    """Loudest 100 ms RMS (50% hop) in dBFS."""
    w = ns(0.1)
    if len(x) <= w:
        return 20 * np.log10(max(float(np.sqrt(np.mean(x ** 2))), 1e-9))
    cs = np.concatenate([[0.0], np.cumsum(x ** 2)])
    starts = np.arange(0, len(x) - w + 1, w // 2)
    rms = np.sqrt((cs[starts + w] - cs[starts]) / w)
    return 20 * np.log10(max(float(rms.max()), 1e-9))


def k_momentary_db(x: np.ndarray) -> float:
    """Loudest 100 ms of the K-weighted (ITU-R BS.1770) signal after a 120 Hz phone-speaker high-pass, in dB."""
    def shelf(f0, gain_db, q):
        k = np.tan(np.pi * f0 / SR)
        vh = 10 ** (gain_db / 20)
        vb = vh ** 0.4996667741545416
        a0 = 1 + k / q + k * k
        return ([(vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0],
                [1.0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0])
    b, a = shelf(1681.974450955533, 3.999843853973347, 0.7071752369554196)
    y = signal.lfilter(b, a, x)
    y = signal.sosfilt(signal.butter(2, 120.0, "highpass", fs=SR, output="sos"), y)
    return momentary_db(y)


def suggested_volume(x: np.ndarray, level: float) -> float:
    """Volume (dB, <= 0) that brings this file's perceived (K-weighted) level to the mix target."""
    return float(np.clip(round((level + MIX_TRIM - k_momentary_db(x)) * 2) / 2, -24.0, 0.0))


def render(spec: Spec) -> np.ndarray:
    global _CUR, _LOOP, VARIANT
    _CUR, _LOOP, VARIANT = spec.name, spec.loop, spec.variant
    raw = spec.fn(make_rng(spec.name))
    return finish(raw, spec)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    default_out = Path(__file__).resolve().parents[2] / "game" / "assets" / "audio"
    ap.add_argument("--out", type=Path, default=default_out, help="output directory (default: %(default)s)")
    ap.add_argument("--only", nargs="*", help="render only these names")
    ap.add_argument("--list", action="store_true", help="list sound names and exit")
    ap.add_argument("--audit", action="store_true", help="report layers that are cut off while still audible")
    args = ap.parse_args(argv)
    if args.list:
        for s in SOUNDS:
            print(f"{s.name:24s} {s.category:10s} {'loop' if s.loop else ''}")
        return 0
    names = [s.name for s in SOUNDS]
    unknown = sorted(set(MIX) - {s.group for s in SOUNDS})
    if unknown:
        raise SystemExit(f"mix table names unknown sounds: {unknown}")
    if len(set(names)) != len(names):
        raise SystemExit("duplicate sound names")
    global AUDIT
    AUDIT = [] if args.audit else None
    todo = SOUNDS if not args.only else [s for s in SOUNDS if s.name in set(args.only)]
    if args.only and len(todo) != len(set(args.only)):
        raise SystemExit(f"unknown names: {sorted(set(args.only) - set(names))}")
    args.out.mkdir(parents=True, exist_ok=True)
    manifest = {}
    for spec in todo:
        x = render(spec)
        dur = len(x) / SR
        if spec.loop and not 1.0 <= dur <= (8.0 if spec.category == "ambience" else 3.0):
            raise SystemExit(f"{spec.name}: loop length {dur:.3f}s outside 1-3 s")
        if not spec.loop and not 0.1 <= dur <= spec.max_dur + 1e-6:
            raise SystemExit(f"{spec.name}: one-shot length {dur:.3f}s outside 0.1-{spec.max_dur} s")
        (args.out / f"{spec.name}.wav").write_bytes(wav_bytes(x, spec.loop))
        manifest[spec.name] = {
            "category": spec.category,
            "loop": spec.loop,
            "duration_s": round(dur, 3),
            "suggested_volume_db": suggested_volume(x, MIX.get(spec.group, spec.level)),
            "loudness_db": round(k_momentary_db(x), 2),
            "max_voices": spec.voices,
            "group": spec.group,
            "priority": spec.priority or priority_of(spec),
            "notes": spec.notes,
        }
        print(f"{spec.name:24s} {dur:6.3f}s")
    if AUDIT:
        print("\nAUDIT: layers cut by their buffer while still audible (name, layer, level re layer peak dB, length s)")
        for row in AUDIT:
            print("  ", row)
    elif AUDIT is not None:
        print("\nAUDIT: no layer is truncated while audible")
    if not args.only:
        (args.out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
