#!/usr/bin/env python3
"""The air of the courts: stereo beds, loops that sit at real places, and rare single events. From scratch, no samples.

    python3 tools/audio/synth_ambience.py [--only rain_bed flame] [--wav DIR]

Writes game/assets/audio/ambience/*.ogg and ambience.json. Where and when each one plays: game/audio/ambience_places.gd.

Two rules shape everything here. The rivals' warnings live between 700 Hz and 5 kHz with a clear attack, so the beds are
soft there and nothing in them has an edge. And thunder in the distance must never be read as the lightning warning, which
is a rising, bright crackle: thunder here starts over 0.4 s, falls, and has nothing above 900 Hz.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import zlib
from pathlib import Path

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")

import numpy as np  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
import meters as M  # noqa: E402
import synth_sfx as S  # noqa: E402
from synth_music import encode, eq, write_wav  # noqa: E402
import instruments as I  # noqa: E402

SR = S.SR
OUT = Path(__file__).resolve().parents[2] / "game" / "assets" / "audio" / "ambience"
ns, TAU = S.ns, 2 * np.pi


def rng(name):
    return np.random.default_rng([S.MASTER_SEED, zlib.crc32(("air:" + name).encode())])


def cconv(train, grain):
    """Circular convolution of an event train with one grain."""
    g = np.zeros(len(train))
    g[:len(grain)] = grain[:len(train)]
    return np.fft.irfft(np.fft.rfft(train) * np.fft.rfft(g), len(train))


def drops(r, n, per_s, grains, spread=1.6, shape=None):
    """Many small events: `per_s` of them spread over the given grains, levels log-normal like drop sizes, in stereo."""
    out = np.zeros((2, n))
    for g in grains:
        m = max(int(per_s * n / SR / len(grains)), 1)
        at = r.integers(0, n, m)
        a = np.exp(np.clip(r.normal(0, spread * 0.5, m), -3, spread))         # no single drop stands out
        if shape is not None:
            a = a * shape[at]
        pan = r.random(m) * np.pi / 2
        for ch, w in enumerate((np.cos(pan), np.sin(pan))):
            tr = np.zeros(n)
            np.add.at(tr, at, a * w)
            out[ch] += cconv(tr, g)
    return out


def ping(r, f, tau, rise=0.0, dur=None, soft=0.0006):
    """A drop's own sound: a damped tone, sliding up when it is a bubble closing under water."""
    t = np.arange(ns(dur or tau * 6)) / SR
    ph = TAU * f * (t + 0.5 * rise * t * t / max(tau, 1e-4))
    return np.sin(ph + r.uniform(0, 6)) * np.exp(-t / tau) * (1 - np.exp(-t / soft))


def tick(r, lo, hi, tau, soft=0.0005):
    n = ns(tau * 7)
    x = S.filt(r.standard_normal(n + 400), "bp", (lo, hi))[400:]
    t = np.arange(n) / SR
    x = x * np.exp(-t / tau) * (1 - np.exp(-t / soft))
    return x / max(np.sqrt(np.sum(x ** 2)), 1e-9)


def level(x, lufs, ceil_db=-6.0):
    """Moves a file to a loudness. A mono file is measured as one channel of two that play the same."""
    two = np.vstack([x, x]) if x.shape[0] == 1 else x
    x = x * 10 ** ((lufs - M.lufs(two)) / 20)
    c = 10 ** (ceil_db / 20)
    over = np.abs(x) > 0.7 * c
    x[over] = np.sign(x[over]) * (0.7 * c + 0.3 * c * np.tanh((np.abs(x[over]) - 0.7 * c) / (0.3 * c)))
    return x


# ------------------------------------------------------------------ beds (stereo, periodic)


def wind_court():
    """Evening wind over the walls: slow swells, a faint tone where it crosses the parapet, a little grit."""
    r = rng("wind_court")
    n = ns(36.0)
    x = np.arange(n) / n
    gust = 0.55 + 0.22 * np.sin(TAU * 3 * x + 0.4) + 0.14 * np.sin(TAU * 5 * x + 2.2) + 0.09 * np.sin(TAU * 11 * x + 4.0)
    out = np.zeros((2, n))
    for ch in range(2):
        g = np.roll(gust, ch * ns(0.7))
        low = S.snoise(r, n, S.mprod(S.m_pow(-0.6), S.m_bp(90, 380, 2))) * S.loop_mod(r, n, 0.35, 0.35)
        rush = S.tv_loop(S.snoise(r, n, S.m_bp(220, 2000)), "bp", 420 * 2 ** (1.1 * (g - 0.55)) * (1 + 0.06 * ch), 0.9, block=256)
        ridge = S.tv_loop(S.snoise(r, n, S.m_bp(400, 2400)), "bp", 760 * 2 ** (1.4 * (g - 0.55)), 4.0, block=256)
        hiss = S.snoise(r, n, S.m_bp(4500, 9000)) * S.loop_mod(r, n, 1.3, 0.7)
        out[ch] = 0.8 * low * (0.6 + 0.4 * g) + 0.8 * S.norm_std(rush) * g ** 1.7 \
            + 0.13 * S.norm_std(ridge) * np.clip(g - 0.45, 0, None) ** 1.5 * 2 + 0.03 * hiss * g ** 2
    return out


def air_cistern():
    """The vault itself: slow air in stone, the room's own low notes barely sounding, water moving somewhere below."""
    r = rng("air_cistern")
    n = ns(32.0)
    out = np.zeros((2, n))
    for ch in range(2):
        air = S.snoise(r, n, S.mprod(S.m_pow(-0.8), S.m_bp(90, 700, 2))) * S.loop_mod(r, n, 0.2, 0.4)
        out[ch] = 0.8 * air
        for f, a in ((110, 0.25), (165, 0.20), (233, 0.10), (330, 0.06)):          # standing notes of the vault, all noise-fed
            out[ch] += a * S.norm_std(S.snoise(r, n, S.m_bp(f * 0.985, f * 1.015, 3))) * S.loop_mod(r, n, 0.15, 0.7)
    lap = drops(r, n, 16, [ping(r, f, 0.02, 0.5) for f in np.geomspace(260, 900, 12)], 1.2,
                0.4 + 0.6 * np.clip(np.sin(TAU * 7 * np.arange(n) / n + 1), 0, 1) ** 2)
    ir = I.room_ir("cistern")
    wet = np.stack([cconv(lap[c], ir[c][:n]) for c in range(2)])
    return out + 0.5 * wet / max(np.std(wet), 1e-9) * 0.35


def rain_bed():
    """Steady rain heard from the open middle of the court: on roof tiles, on wet stone and on the pool, with slow sheets
    of heavier rain passing over. The grains are resolved, so it sounds like drops and not like a hiss."""
    r = rng("rain_bed")
    n = ns(30.0)
    x = np.arange(n) / n
    sheet = 0.78 + 0.16 * np.sin(TAU * 2 * x + 0.7) + 0.10 * np.sin(TAU * 5 * x + 2.9)
    roof = drops(r, n, 420, [tick(r, f * 0.7, f * 1.4, 0.007, 0.0012) for f in np.geomspace(380, 1100, 10)], 1.5, sheet)
    stone = drops(r, n, 900, [tick(r, f * 0.8, f * 1.3, 0.0022, 0.0004) for f in np.geomspace(3600, 9500, 12)], 1.7, sheet)
    pool = drops(r, n, 260, [ping(r, f, 0.006 + 5.0 / f, 0.35) for f in np.geomspace(700, 3000, 18)], 1.4, sheet)
    out = np.zeros((2, n))
    for ch in range(2):
        far = S.snoise(r, n, S.mprod(S.m_pow(-0.75), S.m_bp(260, 7000, 1))) * np.roll(sheet, ch * 900) * S.loop_mod(r, n, 3.0, 0.15)
        low = S.snoise(r, n, S.mprod(S.m_pow(-0.5), S.m_bp(140, 420, 2))) * S.loop_mod(r, n, 0.5, 0.3)
        out[ch] = 0.55 * far + 0.30 * low + 0.62 * S.norm_std(roof[ch]) + 0.42 * S.norm_std(stone[ch]) + 0.30 * S.norm_std(pool[ch])
    return eq(out, bells=[(1700, -5.0, 0.75), (3000, -3.0, 0.5)], low_db=0.0)       # a hollow where the warnings are


def dusk_life():
    """Insects in the scrub outside the walls: three kinds, far away, coming and going, never all at once."""
    r = rng("dusk_life")
    n = ns(38.0)
    t = np.arange(n) / SR
    out = np.zeros((2, n))
    for f, trill, chirp, on, pan, amp in ((4350, 41.0, 1.9, 3, 0.15, 0.7), (4720, 37.0, 2.4, 2, 0.85, 0.6), (5900, 63.0, 0.0, 2, 0.65, 0.32),
                                          (3650, 29.0, 1.2, 4, 0.4, 0.45)):
        env = np.clip(np.sin(TAU * on * t / t[-1] + r.uniform(0, 6)) + 0.25, 0, 1) ** 1.2
        tr = 0.5 - 0.5 * np.cos(TAU * round(trill * n / SR) * np.arange(n) / n)
        if chirp:
            k = round(chirp * n / SR)
            env = env * np.clip(np.sin(TAU * k * np.arange(n) / n), 0, 1) ** 0.7
        car = S.snoise(r, n, S.m_bp(f * 0.988, f * 1.012, 3))
        for ch, w in enumerate((np.cos(pan * np.pi / 2), np.sin(pan * np.pi / 2))):
            out[ch] += amp * w * S.norm_std(car) * tr ** 1.5 * env
    ir = I.room_ir("court")
    wet = np.stack([cconv(out[c], ir[c]) for c in range(2)])
    return 0.35 * out + 0.9 * wet


def kiln_night():
    """The yard after dark, no wind in it: the kilns draw one slow breath after another, embers tick all round, the night is still."""
    r = rng("kiln_night")
    n = ns(37.0)
    x = np.arange(n) / n
    breath = 0.5 - 0.5 * np.cos(TAU * 7 * x + 0.6 * np.sin(TAU * 2 * x + 1.0))      # about five seconds a breath, never quite even
    out = np.zeros((2, n))
    for ch in range(2):
        b = np.roll(breath, ch * ns(0.35))
        draught = S.tv_loop(S.snoise(r, n, S.mprod(S.m_pow(-0.4), S.m_bp(90, 1100, 2))), "bp", 175 * 2 ** (0.75 * b), 1.3, block=256)
        flue = sum(a * S.norm_std(S.snoise(r, n, S.m_bp(f * 0.97, f * 1.03, 3))) * S.loop_mod(r, n, 0.2, 0.6) for f, a in ((98, 0.5), (147, 0.32), (221, 0.14)))
        still = S.snoise(r, n, S.mprod(S.m_pow(-0.9), S.m_bp(200, 1600, 1))) * S.loop_mod(r, n, 0.3, 0.3)
        out[ch] = S.norm_std(draught) * (0.35 + 0.65 * b) + 0.45 * flue * (0.5 + 0.5 * b) + 0.22 * S.norm_std(still)
    embers = drops(r, n, 5.5, [tick(r, f * 0.7, f * 1.35, 0.0035, 0.0010) for f in np.geomspace(320, 1500, 9)], 0.9, 0.55 + 0.45 * breath)
    ir = I.room_ir("court")
    wet = np.stack([cconv(embers[c], ir[c]) for c in range(2)])
    return out + 0.10 * embers / max(np.std(embers), 1e-9) + 0.20 * wet / max(np.std(wet), 1e-9)


def crickets():
    """Three crickets a long way down the hill, one at a time, with long rests."""
    r = rng("crickets")
    n = ns(41.0)
    t = np.arange(n) / n
    out = np.zeros((2, n))
    for f, per_s, at, dur, pan, amp in ((4480, 1.55, 0.04, 0.30, 0.2, 0.7), (4260, 1.32, 0.40, 0.26, 0.85, 0.6), (4850, 1.74, 0.72, 0.22, 0.5, 0.4)):
        u = (t - at) % 1.0 / dur
        env = np.where(u < 1, np.sin(np.pi * np.clip(u, 0, 1)) ** 0.6, 0.0)
        k = round(per_s * n / SR)
        ph = (k * t) % 1.0      # a chirp is three quick strokes, then a pause
        stroke = np.where(ph < 0.42, np.clip(np.sin(TAU * ph / 0.28), 0, 1) ** 1.3, 0.0) * np.interp(ph, [0, 0.42], [0.75, 1.0])
        car = S.snoise(r, n, S.m_bp(f * 0.994, f * 1.006, 3))
        for ch, w in enumerate((np.cos(pan * np.pi / 2), np.sin(pan * np.pi / 2))):
            out[ch] += amp * w * S.norm_std(car) * stroke * env
    ir = I.room_ir("court")
    return 0.22 * out + 1.0 * np.stack([cconv(out[c], ir[c]) for c in range(2)])


# ------------------------------------------------------------------ loops at a place (mono, periodic)


def spout():
    r, L = rng("spout"), 9.0
    n = ns(L)
    flow = S.snoise(r, n, S.m_bp(700, 3400)) * S.loop_mod(r, n, 9, 0.35) * (0.8 + 0.2 * S.lfo(n, 2, 1.0))
    body = S.snoise(r, n, S.m_bp(260, 900)) * S.loop_mod(r, n, 6, 0.6)
    bub = S._bubbles(r, n, S.strat(r, 210, L), 450, 1900, 0.008, 0.035, 0.7, 0.9, wrap=True)
    glug = S._bubbles(r, n, S.strat(r, 18, L), 180, 420, 0.03, 0.07, 0.5, 1.0, wrap=True)
    return (0.42 * flow + 0.45 * body + 0.9 * bub + 0.7 * glug)[None]


def gutter():
    """Rain water running off the roof through a stone mouth: an irregular strand, slapping and gurgling."""
    r, L = rng("gutter"), 9.5
    n = ns(L)
    strand = S.loop_mod(r, n, 5, 0.9)
    slap = S.tv_loop(S.snoise(r, n, S.m_bp(400, 4000)), "bp", 1100 * 2 ** (0.7 * (strand - 1)), 1.1, block=128) * strand ** 2
    bub = S._bubbles(r, n, S.strat(r, 620, L), 420, 1700, 0.004, 0.016, 0.6, 0.6, wrap=True)
    throat = S._bubbles(r, n, S.strat(r, 46, L), 170, 380, 0.018, 0.045, 0.4, 1.0, wrap=True)
    run = S.snoise(r, n, S.m_bp(450, 2200, 2)) * S.loop_mod(r, n, 12, 0.5)
    x = 0.3 * S.norm_std(slap) + 0.34 * run + 0.9 * bub + 0.4 * throat
    return eq(x[None], bells=[(3000, -4.0, 0.8)], high_db=-14.0, high_hz=3800.0)


def lapping():
    """Small waves against a stone edge: every one swells, slaps softly and runs back."""
    r, L = rng("lapping"), 11.0
    n = ns(L)
    buf = np.zeros(n)
    for at in S.strat(r, 8, L):
        d = r.uniform(0.7, 1.2)
        k = ns(d)
        u = np.arange(k) / k
        env = np.interp(u, [0, 0.35, 0.45, 1], [0, 1, 0.8, 0]) ** 1.5
        w = S.tv_biquad(r.standard_normal(k), "bp", np.interp(u, [0, 0.4, 1], [260, 620, 330]), 1.0) * env
        S.add_at(buf, w / max(np.std(w), 1e-9), ns(at), r.uniform(0.3, 0.7), wrap=True, check=False)
        for q in np.sort(r.random(int(r.integers(4, 9)))) * d * 0.7 + d * 0.3:
            S.add_at(buf, ping(r, r.uniform(300, 950), 0.022, 0.5), ns(at + q), r.uniform(0.5, 1.6), wrap=True, check=False)
    return (buf + 0.12 * S.snoise(r, n, S.m_bp(200, 700)))[None]


def flame():
    """An open oil lamp: a soft flutter low down, a few dry ticks."""
    r, L = rng("flame"), 8.0
    n = ns(L)
    fl = np.clip(S.loop_mod(r, n, 7, 1.0), 0, 3)
    body = S.snoise(r, n, S.mprod(S.m_pow(-0.7), S.m_bp(150, 900, 1))) * fl ** 1.3
    hiss = S.snoise(r, n, S.m_bp(1500, 5000)) * fl ** 2
    buf = np.zeros(n)
    S.crackle(r, buf, S.strat(r, 26, L), 1800, 5200, 0.0008, 0.003, 1.0, 2.0, wrap=True)
    return (body + 0.08 * hiss + 0.5 * buf)[None]


def fire_mouth():
    """In front of a kiln mouth: the draught pulls through the bars in a low flutter, coals tick and settle."""
    r, L = rng("fire_mouth"), 10.0
    n = ns(L)
    fl = np.clip(S.loop_mod(r, n, 4.5, 0.9), 0, 3)
    body = S.norm_std(S.snoise(r, n, S.mprod(S.m_pow(-0.8), S.m_bp(110, 620, 1)))) * fl ** 1.2
    pull = S.norm_std(S.tv_loop(S.snoise(r, n, S.m_bp(180, 1400)), "bp", 330 * 2 ** (0.5 * (fl - 1)), 1.6, block=256)) * fl
    buf = np.zeros(n)
    S.crackle(r, buf, S.strat(r, 34, L), 900, 3400, 0.0010, 0.0045, 1.0, 2.0, wrap=True)
    for at in S.strat(r, 3, L):      # a coal drops through
        S.add_at(buf, tick(r, 240, 780, 0.016, 0.002) * 6.0, ns(at), r.uniform(0.4, 0.8), wrap=True, check=False)
    return (body + 0.45 * pull + 0.40 * buf)[None]


def banner():
    """Heavy cloth in the wind: slow bellying, now and then a soft snap at the hem."""
    r, L = rng("banner"), 11.0
    n = ns(L)
    belly = np.clip(S.loop_mod(r, n, 1.4, 1.0), 0, 3)
    x = S.tv_loop(S.snoise(r, n, S.m_bp(120, 1500)), "bp", 260 * 2 ** (0.6 * (belly - 1)), 0.8, block=256)
    x = S.norm_std(x) * belly ** 1.8 * 0.6
    for at in S.strat(r, 7, L):
        for j in range(int(r.integers(1, 4))):
            k = tick(r, 260, r.uniform(1100, 1900), r.uniform(0.012, 0.03), 0.004)
            S.add_at(x, k * 9.0, ns(at + 0.11 * j), r.uniform(0.35, 0.8) * 0.7 ** j, wrap=True, check=False)
    return x[None]


def wheel():
    """The water wheel behind the vault: a wet wooden turn, one creak each round, buckets emptying in step."""
    r, L = rng("wheel"), 12.0
    n = ns(L)
    buf = np.zeros(n)
    for k in range(8):                                    # eight buckets a round
        at = k * L / 8 + r.normal(0, 0.03)
        S.add_at(buf, S.tv_biquad(r.standard_normal(ns(0.9)), "bp", np.linspace(900, 420, ns(0.9)), 1.2)
                 * np.sin(np.pi * np.linspace(0, 1, ns(0.9))) ** 1.5, ns(at) % n, 1.3, wrap=True, check=False)
        for q in r.random(9) * 0.8:
            S.add_at(buf, ping(r, r.uniform(280, 1100), 0.025, 0.5), ns(at + q) % n, r.uniform(0.3, 0.9), wrap=True, check=False)
        S.add_at(buf, ping(r, 118 * r.uniform(0.94, 1.06), 0.06, dur=0.36) + 0.5 * ping(r, 263, 0.03, dur=0.36), ns(at + 0.1) % n, 0.75, wrap=True, check=False)
    for at, f in ((2.2, 310), (7.9, 270)):                # wood on wood: stick and slip, slow
        d = 0.9
        k = ns(d)
        u = np.arange(k) / k
        rate = np.interp(u, [0, 0.5, 1], [38, 62, 30])
        pulses = (np.diff(np.floor(np.cumsum(rate) / SR), prepend=0) > 0).astype(float) * r.uniform(0.6, 1.0, k)
        w = sum(np.convolve(pulses, ping(r, f * m, 0.012), "full")[:k] * a for m, a in ((1, 1), (2.3, 0.5), (3.7, 0.25)))
        S.add_at(buf, w * np.sin(np.pi * u), ns(at), 0.8, wrap=True, check=False)
    return (buf + 0.10 * S.snoise(r, n, S.m_bp(250, 1400)))[None]


# ------------------------------------------------------------------ single events


def thunder(k):
    """Thunder a long way off: arrives slowly, rolls in two or three waves, only the low part of the sound survives."""
    r = rng(f"thunder{k}")
    n = ns((5.5, 6.5, 5.0)[k])
    t = np.arange(n) / SR
    env = np.zeros(n)
    for at, a, up, dn in (((0.0, 1, 0.55, 0.9), (1.3, 0.6, 0.5, 1.0), (2.6, 0.35, 0.6, 0.8)), ((0.0, 0.55, 0.7, 0.8), (1.5, 1.0, 0.6, 1.1), (3.3, 0.5, 0.6, 0.9)),
                          ((0.0, 0.9, 0.5, 1.1), (1.9, 0.5, 0.6, 0.8)))[k]:
        u = np.maximum(t - at, 0)
        env += a * (1 - np.exp(-(u / up) ** 2)) * np.exp(-u / dn)
    out = []
    for _ in range(2):
        x = S.filt(r.standard_normal(n), "lp", 520, 2)
        x = S.filt(S.filt(x, "lp", 900, 4), "hp", 60, 2)
        rough = 1 + 0.55 * S.norm_std(S.filt(r.standard_normal(n), "lp", 9, 1))
        out.append(S.filt(x * np.clip(rough, 0.2, 3) * env, "lp", 800, 4))
    x = np.stack(out)
    x = eq(x, bells=[(190, 6.0, 0.7)], loop=False)          # what a phone can still play of it
    return x * np.clip((n / SR - t) / 1.2, 0, 1) ** 1.5


def gust(k):
    """Wind and thrown rain driving through the arches, up and away. Stereo, 4 s."""
    r = rng(f"gust{k}")
    n = ns(4.2)
    u = np.arange(n) / n
    p = (0.42, 0.55, 0.35)[k]
    env = np.where(u < p, (u / p) ** 2.0, ((1 - u) / (1 - p)) ** 1.6)
    side = np.clip(u + (-0.2, 0.0, 0.2)[k], 0, 1) if k != 1 else np.clip(1 - u, 0, 1)
    out = []
    for ch in range(2):
        a = S.tv_biquad(r.standard_normal(n), "bp", 230 * 2 ** (1.5 * env), 0.9)
        b = S.tv_biquad(r.standard_normal(n), "bp", 470 * 2 ** (1.1 * env), 5.0) * env
        sp = drops(r, n, 500, [tick(r, f * 0.8, f * 1.3, 0.003) for f in (3800, 5200, 7000)], 1.5, env ** 2)[ch]
        w = np.cos(side * np.pi / 2) if ch == 0 else np.sin(side * np.pi / 2)
        out.append((S.norm_std(a) + 0.22 * S.norm_std(b) + 0.18 * S.norm_std(sp)) * env ** 1.4 * (0.45 + 0.55 * w))
    return np.stack(out)


def drip(k):
    """One drop from the vault into still water, and the vault's answer."""
    r = rng(f"drip{k}")
    n = ns(1.8)
    x = np.zeros(n)
    f = (620, 840, 1050, 730, 560)[k]
    S.add_at(x, tick(r, 2500, 6000, 0.002), 0, 0.5, check=False)
    S.add_at(x, ping(r, f, 0.035, 0.45, 0.3, 0.002), ns(0.012), 1.0, check=False)
    if k % 2:
        S.add_at(x, ping(r, f * 1.35, 0.025, 0.5, 0.2, 0.002), ns(0.10), 0.45, check=False)
    ir = I.room_ir("cistern").mean(axis=0)
    return (x + 1.4 * np.convolve(x[:ns(0.4)], ir[:n], "full")[:n] * np.linspace(1, 0, n) ** 1.5)[None]


def settle(k):
    """Fired clay giving way as it cools: a dull knock deep inside a kiln, sometimes a second one after it."""
    r = rng(f"settle{k}")
    n = ns(1.6)
    x = np.zeros(n)
    f = (188, 226, 164)[k]
    for at, a in ((0.0, 1.0), *(((0.17, 0.5),) if k != 1 else ())):
        for m, g, tau in ((1.0, 1.0, 0.055), (2.63, 0.40, 0.026), (4.1, 0.16, 0.014)):
            S.add_at(x, ping(r, f * m * r.uniform(0.98, 1.02), tau, dur=0.4, soft=0.003), ns(at), a * g, check=False)
        S.add_at(x, tick(r, 300, 900, 0.012, 0.002) * 3.0, ns(at), 0.3 * a, check=False)
    ir = I.room_ir("court").mean(axis=0)
    return (0.5 * x + 1.2 * np.convolve(x[:ns(0.6)], ir[:n], "full")[:n] * np.linspace(1, 0, n))[None]


def bird(k):
    """A bird settling for the night, a long way outside: two to four soft sliding notes with the hills in them."""
    r = rng(f"bird{k}")
    calls = (((0, 0.16, 1950, 2300), (0.24, 0.30, 2250, 1750)), ((0, 0.10, 2600, 2750), (0.16, 0.10, 2620, 2760), (0.32, 0.34, 2700, 2050)),
             ((0, 0.42, 1500, 1380), (0.62, 0.42, 1500, 1330)), ((0, 0.08, 3100, 2700), (0.14, 0.08, 3080, 2650), (0.28, 0.08, 3000, 2600), (0.42, 0.2, 2900, 2300)))[k]
    n = ns(2.2)
    x = np.zeros(n)
    for at, d, f0, f1 in calls:
        m = ns(d)
        u = np.arange(m) / m
        f = f0 * (f1 / f0) ** u * (1 + 0.004 * np.sin(TAU * 26 * u * d))
        ph = TAU * np.cumsum(f) / SR
        S.add_at(x, (np.sin(ph) + 0.10 * np.sin(2 * ph)) * np.sin(np.pi * u) ** 1.2, ns(0.02 + at), 1.0, check=False)
    ir = I.room_ir("court").mean(axis=0)
    return (0.4 * x + 1.6 * S.filt(np.convolve(x, ir, "full")[:n], "lp", 3200, 1) * np.linspace(1, 0, n) ** 0.7)[None]


# ------------------------------------------------------------------ the open land


def wild_wind():
    """Wide wind over grass: nothing to stop it, so it is broad and low, and it swells and falls away again. The grass answers
    with a dry sift that rises a moment after the wind does."""
    r = rng("wild_wind")
    n = ns(34.0)
    x = np.arange(n) / n
    swell = 0.5 + 0.28 * np.sin(TAU * 2 * x + 0.9) + 0.16 * np.sin(TAU * 5 * x + 2.6) + 0.06 * np.sin(TAU * 13 * x)
    out = np.zeros((2, n))
    for ch in range(2):
        g = np.clip(np.roll(swell, ch * ns(1.1)), 0, 1)
        low = S.snoise(r, n, S.mprod(S.m_pow(-0.7), S.m_bp(70, 420, 2))) * S.loop_mod(r, n, 0.3, 0.3)
        wide = S.tv_loop(S.snoise(r, n, S.m_bp(150, 1600)), "bp", 330 * 2 ** (1.2 * (g - 0.5)), 0.7, block=256)
        grass = S.snoise(r, n, S.m_bp(3000, 8500)) * S.loop_mod(r, n, 7.0, 0.8)
        out[ch] = low * (0.5 + 0.7 * g) + 0.9 * S.norm_std(wide) * (0.2 + g ** 1.8) + 0.12 * grass * np.roll(g, ns(0.4)) ** 2.5
    return out


def swell(k):
    """A gust that comes a long way over the open ground: it builds, bows the grass and goes on."""
    r = rng(f"swell{k}")
    n = ns((5.5, 6.5)[k])
    u = np.arange(n) / n
    p = (0.5, 0.4)[k]
    env = np.where(u < p, np.sin(0.5 * np.pi * u / p) ** 2, np.cos(0.5 * np.pi * (u - p) / (1 - p)) ** 2)
    side = u if k == 0 else 1 - u
    out = []
    for ch in range(2):
        a = S.tv_biquad(r.standard_normal(n), "bp", 170 * 2 ** (1.4 * env), 0.8)
        grass = S.filt(r.standard_normal(n), "bp", (2500, 8000)) * np.exp(0.5 * np.clip(S.fnoise(r, n, hi=14), -2, 2))
        w = np.cos(side * np.pi / 2) if ch == 0 else np.sin(side * np.pi / 2)
        out.append((S.norm_std(a) + 0.14 * S.norm_std(grass) * env) * env ** 1.5 * (0.5 + 0.5 * w))
    return np.stack(out)


def river():
    """A river going by: a broad steady rush with the chatter of water over stones."""
    r, L = rng("river"), 9.0
    n = ns(L)
    rush = S.snoise(r, n, S.mprod(S.m_pow(-0.4), S.m_bp(250, 2600))) * S.loop_mod(r, n, 5, 0.25)
    bub = S._bubbles(r, n, S.strat(r, 700, L), 380, 1600, 0.005, 0.02, 0.6, 0.6, wrap=True)
    glug = S._bubbles(r, n, S.strat(r, 40, L), 160, 360, 0.02, 0.05, 0.4, 1.0, wrap=True)
    return eq((0.55 * rush + 0.8 * bub + 0.45 * glug)[None], bells=[(3000, -4.0, 0.8)], high_db=-10.0, high_hz=4500.0)


# name -> (render, loop, loudness, quality). Loudness: see docs/AUDIO.md, "The air".
BEDS = {"wind_court": (wind_court, True, -31.0, 0.0), "air_cistern": (air_cistern, True, -32.0, 0.0), "rain_bed": (rain_bed, True, -29.0, 1.0),
        "dusk_life": (dusk_life, True, -40.0, 0.0), "wild_wind": (wild_wind, True, -31.0, 0.0), "kiln_night": (kiln_night, True, -31.5, 0.0), "crickets": (crickets, True, -45.0, 0.0)}
PLACES = {"spout": (spout, True, -24.0, 1.0), "gutter": (gutter, True, -25.0, 1.0), "lapping": (lapping, True, -27.0, 0.0),
          "flame": (flame, True, -30.0, 0.0), "fire_mouth": (fire_mouth, True, -28.0, 0.0), "banner": (banner, True, -28.0, 0.0), "wheel": (wheel, True, -27.0, 0.0),
          "river": (river, True, -27.0, 0.0)}
EVENTS = {}
for _k in range(3):
    EVENTS[f"thunder_{_k + 1}"] = ((lambda k=_k: thunder(k)), False, -27.0, 0.0)
    EVENTS[f"settle_{_k + 1}"] = ((lambda k=_k: settle(k)), False, -31.0, 0.0)
    EVENTS[f"gust_{_k + 1}"] = ((lambda k=_k: gust(k)), False, -29.0, 0.0)
for _k in range(5):
    EVENTS[f"drip_{_k + 1}"] = ((lambda k=_k: drip(k)), False, -30.0, 1.0)
for _k in range(4):
    EVENTS[f"bird_{_k + 1}"] = ((lambda k=_k: bird(k)), False, -32.0, 1.0)
for _k in range(2):
    EVENTS[f"swell_{_k + 1}"] = ((lambda k=_k: swell(k)), False, -29.0, 0.0)
ALL = {**BEDS, **PLACES, **EVENTS}


def render(name):
    fn, loop, lufs, _q = ALL[name]
    x = fn()
    x = x / max(np.max(np.abs(x)), 1e-9) * 0.5
    if x.shape[0] == 2:                                   # a shared middle: one speaker loses little
        mid = x.mean(axis=0)
        x = 0.72 * x + 0.5 * mid
    if loop:
        x = np.stack([S.circ_hp(c - c.mean(), 70.0) for c in x])
    else:
        k = ns(0.03)
        x[:, :ns(0.002)] *= np.linspace(0, 1, ns(0.002))
        x[:, -k:] *= np.linspace(1, 0, k)
    return level(x, lufs)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Render the ambience.")
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--only", nargs="*")
    ap.add_argument("--wav", type=Path)
    a = ap.parse_args(argv)
    a.out.mkdir(parents=True, exist_ok=True)
    meta_path = a.out / "ambience.json"
    files = json.loads(meta_path.read_text())["files"] if meta_path.exists() else {}
    for name, (_fn, loop, lufs, q) in ALL.items():
        if a.only and name not in a.only:
            continue
        x = render(name)
        encode(x, a.out / f"{name}.ogg", q)
        if a.wav:
            a.wav.mkdir(parents=True, exist_ok=True)
            write_wav(x, a.wav / f"{name}.wav")
        size = (a.out / f"{name}.ogg").stat().st_size / 1024
        bands = M.third_octaves(x)
        cen = float(np.sum(M.CENTRES * 10 ** (bands / 10)) / np.sum(10 ** (bands / 10)))
        files[name] = {"loop": loop, "samples": int(x.shape[1]), "channels": int(x.shape[0]), "lufs": lufs,
                       "peak_db": round(float(20 * np.log10(np.max(np.abs(x)))), 1), "centroid_hz": round(cen), "kib": round(size)}
        print(f"{name:12s}", files[name], flush=True)
    meta_path.write_text(json.dumps({"files": {k: files[k] for k in ALL if k in files}}, indent=1) + "\n")
    print(f"total {sum(p.stat().st_size for p in a.out.glob('*.ogg')) / 1024 / 1024:.2f} MiB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
