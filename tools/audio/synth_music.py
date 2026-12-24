#!/usr/bin/env python3
"""Fourfold music and ambience synthesiser.

Writes game/assets/audio/music/*.ogg plus music.json, all from scratch (oscillators, modal banks, filtered noise).

    python3 tools/audio/synth_music.py                  # everything (about 1 min)
    python3 tools/audio/synth_music.py --only drums victory
    python3 tools/audio/synth_music.py --wav DIR        # also keep the uncompressed renders (for analysis)

Needs numpy, scipy and ffmpeg with libvorbis. Encoding uses the bit-exact flags, so two runs give identical files.

The score of the Quarter Court
------------------------------
90 BPM, 4/4, 16 bars (42.667 s, exactly 1 881 600 samples), modal on D with no third (D E G A C, plus an E-flat
rub in the tension layer). Four stems of identical length that loop sample-exactly and stack:

    bed      low drone, sparse bronze bowls, isolated plucked strings, a faint frame-drum breath
    pulse    frame-drum heartbeat, muted plucked ostinato, wood ticks
    drums    full frame-drum / clapper / stone pattern with fills
    tension  bowed-string tremolo and risers, marcato low bows, grit sixteenths, bronze swells

Every event and every reverb tail wraps around the loop end, so the seam is periodic by construction.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import wave
import zlib
from pathlib import Path

import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).resolve().parent))
import synth_sfx as S  # noqa: E402  (shared primitives; importing does not render anything)
from analyze_sfx import loudest  # noqa: E402

SR = S.SR
TWO_PI = S.TWO_PI
OUT = Path(__file__).resolve().parents[2] / "game" / "assets" / "audio" / "music"

BPM = 90
BEATS_PER_BAR = 4
BARS = 16
BEAT = SR * 60 // BPM           # 29 400 samples
BAR = BEAT * BEATS_PER_BAR
LOOP_N = BAR * BARS             # 1 881 600 samples
LOOP_S = LOOP_N / SR

# pitches (Hz)
D2, A2, C3, D3, E3, G3, A3 = 73.42, 110.00, 130.81, 146.83, 164.81, 196.00, 220.00
C4, D4, EB4, E4, G4, A4, BB4 = 261.63, 293.66, 311.13, 329.63, 392.00, 440.00, 466.16
D5, E5, A5 = 587.33, 659.26, 880.00


def rng(name: str) -> np.random.Generator:
    return np.random.default_rng([S.MASTER_SEED, zlib.crc32(("music:" + name).encode())])


def ns(t: float) -> int:
    return int(round(t * SR))


def tarr(n: int) -> np.ndarray:
    return np.arange(n) / SR


def fade_tail(x, sec=0.03):
    k = min(ns(sec), len(x) // 2)
    x[-k:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(k) / k)
    return x


def bp(x, lo, hi, order=2):
    return S.filt(x, "bp", (lo, hi), order)


def lp(x, fc, order=2):
    return S.filt(x, "lp", fc, order)


def hp(x, fc, order=2):
    return S.filt(x, "hp", fc, order)


# ---------------------------------------------------------------------------
# instruments (mono, one event each)
# ---------------------------------------------------------------------------

MEMBRANE = np.array([1.0, 1.593, 2.136, 2.296, 2.653, 2.917, 3.501])


def frame_drum(r, f0, strike="doum", vel=1.0):
    """Struck skin: circular-membrane modes with a tension pitch glide, plus the hand/beater slap."""
    n = ns(1.3 if strike == "doum" else 0.6)
    t = tarr(n)
    if strike == "doum":
        amps = [0.85, 0.62, 0.40, 0.32, 0.22, 0.16, 0.10]
        taus = [0.30, 0.19, 0.15, 0.13, 0.11, 0.085, 0.07]
        slap = bp(S.white(r, n), 260, 2600) * np.exp(-t / 0.016) * 0.8 + bp(S.white(r, n), 1800, 5000) * np.exp(-t / 0.004) * 0.3
    elif strike == "tek":
        amps = [0.16, 0.55, 0.45, 0.55, 0.40, 0.34, 0.26]
        taus = [0.10, 0.085, 0.075, 0.065, 0.055, 0.048, 0.04]
        slap = bp(S.white(r, n), 1700, 7000) * np.exp(-t / 0.006) * 0.75
    else:   # ghost finger tap
        amps = [0.10, 0.25, 0.22, 0.30, 0.22, 0.18, 0.12]
        taus = [0.05, 0.045, 0.04, 0.035, 0.03, 0.025, 0.022]
        slap = bp(S.white(r, n), 1200, 5000) * np.exp(-t / 0.004) * 0.45
    glide = 1.0 + 0.09 * vel * np.exp(-t / 0.022)
    base = TWO_PI * np.cumsum(f0 * glide) / SR
    y = np.zeros(n)
    for ratio, a, tau in zip(MEMBRANE, amps, taus):
        y += a * np.sin(ratio * base + r.uniform(-0.3, 0.3)) * np.exp(-t / (tau * (0.9 + 0.2 * r.random())))
    y = np.tanh(2.2 * y) / np.tanh(2.2)
    y = (y + slap * (0.6 + 0.4 * vel)) * (1 - np.exp(-t / 0.0007))
    return fade_tail(y * vel, 0.08)


def wood(r, f, vel=1.0):
    """Wooden block / clapper: three short inharmonic modes and a dry click."""
    n = ns(0.25)
    t = tarr(n)
    y = np.zeros(n)
    for ratio, a, tau in ((1.0, 1.0, 0.040), (2.57, 0.45, 0.018), (4.9, 0.2, 0.008)):
        y += a * np.sin(TWO_PI * f * ratio * t) * np.exp(-t / tau)
    y += 0.5 * bp(S.white(r, n), 1800, 6500) * np.exp(-t / 0.0022)
    return fade_tail(y * (1 - np.exp(-t / 0.0003)) * vel)


def stone(r, f, vel=1.0):
    """Two struck stones: brittle inharmonic partials with grit."""
    n = ns(0.3)
    t = tarr(n)
    y = np.zeros(n)
    for ratio, a, tau in ((1.0, 1.0, 0.030), (2.31, 0.6, 0.022), (3.87, 0.35, 0.012), (5.9, 0.2, 0.008)):
        y += a * np.sin(TWO_PI * f * ratio * (1 + r.uniform(-0.01, 0.01)) * t + r.uniform(0, 6)) * np.exp(-t / tau)
    y += 0.6 * bp(S.white(r, n), 2500, 9000) * np.exp(-t / 0.003)
    return fade_tail(y * (1 - np.exp(-t / 0.0003)) * vel)


def grain(r, vel=1.0, lo=3500, hi=9000):
    """A tiny scrape of grit (shaker-like sixteenth)."""
    n = ns(0.09)
    t = tarr(n)
    env = (1 - np.exp(-t / 0.006)) * np.exp(-t / 0.018)
    return fade_tail(bp(S.white(r, n), lo, hi) * env * vel)


def pluck(r, f, vel=1.0, tau=0.9, pos=0.17, bright=1.0):
    """Plucked gut-like string on a wooden body (additive: harmonics with position comb and damping)."""
    n = ns(min(6 * tau, 3.5) + 0.05)
    t = tarr(n)
    y = np.zeros(n)
    for k in range(1, 28):
        fk = k * f * np.sqrt(1 + 0.00012 * k * k)
        if fk > 7500:
            break
        a = np.sin(np.pi * k * pos) / k ** 1.05 * np.exp(-k / (11.0 * bright))
        y += a * np.sin(TWO_PI * fk * t) * np.exp(-t * (1 + 0.11 * k ** 1.45) / tau)
    y *= 1 - np.exp(-t / 0.0015)
    y += 0.10 * bp(S.white(r, n), 1400, 5200) * np.exp(-t / 0.004)
    body = y + 0.9 * bp(y, 150, 300, 1) + 0.45 * bp(y, 900, 1700, 1)
    return fade_tail(body * vel, 0.06)


def bowed(r, f, dur, vel=1.0, att=0.5, rel=0.6, trem=0.0, f_end=None, bright=1.0):
    """Bowed string: two slightly detuned sawtooth-like voices, bow noise, wooden-body formants. trem > 0 adds
    irregular bow-stroke tremolo; f_end slides the pitch (riser / fall)."""
    n = ns(dur)
    t = tarr(n)
    base_f = np.full(n, f)
    if f_end is not None:
        u = np.clip(t / dur, 0, 1)
        base_f = f * (f_end / f) ** (u * u * (3 - 2 * u))
    vib = 1 + 0.0042 * np.sin(TWO_PI * 5.2 * t + r.uniform(0, 6)) * np.clip((t - 0.25) / 0.6, 0, 1)
    jit = 1 + 0.0016 * S.norm_std(lp(S.white(r, n), 9))
    y = np.zeros(n)
    for det in (0.9978, 1.0024):
        ph = TWO_PI * np.cumsum(base_f * det * vib * jit) / SR + r.uniform(0, 6)
        top = float(np.max(base_f)) * det
        for k in range(1, 24):
            if k * top > 8500:
                break
            y += np.sin(k * ph) * (1.0 / k) * np.exp(-k / (14.0 * bright))
    noise = bp(S.white(r, n), 1800, 5200) * 0.05
    y = y + noise * (1 + 0.6 * np.sin(TWO_PI * np.cumsum(base_f) / SR))
    body = 0.45 * lp(y, 1500) + 0.9 * bp(y, 240, 380, 1) + 0.8 * bp(y, 600, 850, 1) + 0.55 * bp(y, 1300, 1800, 1)
    body += 0.3 * bp(y, 2500, 3200, 1)
    env = np.minimum(1.0, t / max(att, 1e-3))
    env = 0.5 - 0.5 * np.cos(np.pi * env)
    r_u = np.clip((dur - t) / max(rel, 1e-3), 0, 1)
    env *= 0.5 - 0.5 * np.cos(np.pi * r_u)
    if trem > 0:
        rate = 11.0 * np.exp(0.12 * S.norm_std(lp(S.white(r, n), 3)))
        stroke = 0.5 - 0.5 * np.cos(TWO_PI * np.cumsum(rate) / SR)
        env = env * (1 - trem + trem * stroke ** 0.6)
    return body * env * vel


def bronze(r, f, vel=1.0, tau=3.0, strike=1.0):
    """Struck bronze plate / bowl: beating partial pairs, long inharmonic ring, soft mallet."""
    n = ns(min(tau * 3.2, 9.0))
    t = tarr(n)
    y = np.zeros(n)
    for ratio, a, tm in ((1.0, 1.0, 1.0), (1.0037, 0.7, 0.9), (2.005, 0.42, 0.62), (2.414, 0.3, 0.45),
                         (3.012, 0.22, 0.34), (4.53, 0.1, 0.2), (5.37, 0.06, 0.13)):
        y += a * np.sin(TWO_PI * f * ratio * t + r.uniform(0, 1.0)) * np.exp(-t / (tau * tm))
    y *= 1 - np.exp(-t / 0.004)
    y += strike * 0.35 * lp(S.white(r, n), 1800) * np.exp(-t / 0.006)
    return fade_tail(y * vel, 0.6)


def bronze_swell(r, f, dur, vel=1.0):
    """A rolled bronze plate: crescendo into a soft edge."""
    n = ns(dur)
    t = tarr(n)
    y = np.zeros(n)
    for ratio, a in ((1.0, 1.0), (2.005, 0.6), (2.414, 0.5), (3.012, 0.4), (4.53, 0.25), (5.37, 0.2),
                     (6.8, 0.12)):
        for det in (0.997, 1.004):
            y += a * np.sin(TWO_PI * f * ratio * det * t + r.uniform(0, 6))
    y += 1.4 * S.norm_std(bp(S.white(r, n), 2000, 6500))
    roll = 0.75 + 0.25 * np.sin(TWO_PI * np.cumsum(np.linspace(7, 16, n)) / SR)
    env = (t / dur) ** 2.6 * np.clip((dur - t) / 0.06, 0, 1)
    return y * env * roll * vel * 0.25


# ---------------------------------------------------------------------------
# mixing
# ---------------------------------------------------------------------------


class Bus:
    """Stereo dry buffer + mono reverb send, periodic (loop=True) or open-ended."""

    def __init__(self, n: int, loop: bool):
        self.n = n
        self.loop = loop
        self.dry = np.zeros((2, n))
        self.send = np.zeros(n)

    def put(self, x, at: int, gain=1.0, pan=0.0, rev=0.2):
        a = (pan + 1) * np.pi / 4
        for ch, g in enumerate((np.cos(a), np.sin(a))):
            S.add_at(self.dry[ch], x, at, gain * g * 1.3, wrap=self.loop, check=False)
        S.add_at(self.send, x, at, gain * rev, wrap=self.loop, check=False)

    def add_stereo(self, left, right, gain=1.0, rev=0.2):
        self.dry[0] += gain * left
        self.dry[1] += gain * right
        self.send += gain * rev * 0.5 * (left + right)

    def mixdown(self, name: str, rt60=2.2, pre=0.018, damp=4200.0, wet=1.0):
        """Stereo room: decorrelated noise IRs; circular convolution for loops so tails wrap seamlessly."""
        r = rng(name + ":ir")
        ln = ns(rt60 * 1.1)
        t = tarr(ln)
        out = np.zeros((2, self.n))
        for ch in range(2):
            ir = r.standard_normal(ln) * np.exp(-6.9078 * t / rt60) * (1 - np.exp(-t / 0.012))
            ir = lp(ir, damp)
            ir = hp(ir, 140)
            for dt, g in ((0.011 + 0.004 * ch, 2.2), (0.023 - 0.005 * ch, 1.6), (0.041 + 0.003 * ch, 1.1)):
                ir[ns(dt)] += g * np.sqrt(np.mean(ir ** 2)) * 12
            ir /= np.sqrt(np.sum(ir ** 2))
            ir = np.concatenate([np.zeros(ns(pre)), ir])
            if self.loop:
                size = self.n
                h = np.zeros(size)
                h[:len(ir)] = ir
                out[ch] = np.fft.irfft(np.fft.rfft(self.send) * np.fft.rfft(h), size)
            else:
                out[ch] = signal.fftconvolve(self.send, ir)[:self.n]
        return self.dry + wet * out


def speaker_eq(x: np.ndarray, low_db: float, presence_db: float, loop: bool) -> np.ndarray:
    """Zero-phase tilt for phone and tablet speakers: trim what they cannot reproduce, lift the slap and wood.
    Circular for loops (stays exactly periodic)."""
    n = x.shape[-1]
    size = n if loop else 1 << int(np.ceil(np.log2(n * 2)))
    f = np.maximum(np.fft.rfftfreq(size, 1.0 / SR), 1.0)
    low = 10 ** (low_db / 20 / (1 + (f / 140.0) ** 4))
    pres = 10 ** (presence_db / 20 * np.exp(-0.5 * (np.log2(f / 1900.0) / 1.2) ** 2))
    return np.fft.irfft(np.fft.rfft(x, size) * low * pres, size)[..., :n]


def finish(x: np.ndarray, loud: float, loop: bool, peak_ceiling=-4.0, hp_hz=38.0, drive=1.6, low_db=0.0,
           presence_db=0.0) -> np.ndarray:
    """High-pass, soft-limit and level a stereo render to a K-weighted short-window loudness."""
    x = x.copy()
    if low_db or presence_db:
        x = speaker_eq(x, low_db, presence_db, loop)
    for ch in range(2):
        if loop:
            x[ch] = S.circ_hp(x[ch] - x[ch].mean(), hp_hz)
        else:
            x[ch] = signal.sosfiltfilt(signal.butter(2, hp_hz, "highpass", fs=SR, output="sos"), x[ch])
    if not loop:
        k = ns(0.25)
        x[:, -k:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(k) / k)
        x[:, :ns(0.002)] *= np.linspace(0, 1, ns(0.002))
        x[:, -1] = 0.0
    # level first, then tame the transients that exceed the ceiling (smooth knee, no gain pumping)
    for _ in range(2):
        g = 10 ** ((loud - loudest(x.T, 0.4)) / 20)
        x *= g
        ceil = 10 ** (peak_ceiling / 20)
        knee = ceil * 0.62
        mag = np.abs(x)
        over = mag > knee
        x[over] = np.sign(x[over]) * (knee + (ceil - knee) * np.tanh(drive * (mag[over] - knee) / (ceil - knee)) /
                                      np.tanh(drive * 4))
        x = np.clip(x, -ceil, ceil)
    return x


# ---------------------------------------------------------------------------
# stems
# ---------------------------------------------------------------------------


def at(bar: int, beat: float = 0.0) -> int:
    """Sample position of (bar 0-based, beat 0-based)."""
    return int(round(bar * BAR + beat * BEAT))


def human(r, pos: int, ms=4.0) -> int:
    return pos + int(r.normal(0, ms / 1000 * SR * 0.6))


def periodic_drone(r, f, harmonics, cycles_swell, phase, lpf):
    """Exactly periodic drone: every partial completes whole cycles per loop."""
    n = LOOP_N
    t = np.arange(n) / SR
    out = np.zeros((2, n))
    for ch in range(2):
        for det, amp in ((0, 1.0), (3 + ch, 0.6), (-2 - ch, 0.5)):
            base = round(f * LOOP_S) + det
            for k in range(1, harmonics + 1):
                fk = base * k / LOOP_S
                if fk > lpf * 3:
                    break
                a = amp / k ** 1.1 / np.sqrt(1 + (fk / lpf) ** 4)
                out[ch] += a * np.sin(TWO_PI * fk * t + r.uniform(0, 6))
        swell = 0.72 + 0.28 * np.sin(TWO_PI * cycles_swell * np.arange(n) / n + phase + 0.5 * ch)
        out[ch] *= swell
    return out


def stem_bed():
    r = rng("bed")
    bus = Bus(LOOP_N, True)
    for f, harm, cyc, ph, gain, cut in ((D2, 10, 2, -1.2, 0.20, 520), (A2, 8, 3, 1.4, 0.10, 620),
                                        (D3, 6, 5, 2.6, 0.035, 900)):
        d = periodic_drone(r, f, harm, cyc, ph, cut * 1.6)
        bus.add_stereo(d[0], d[1], gain, rev=0.25)
    # air moving over the drone, very low
    for ch in range(2):
        air = S.snoise(r, LOOP_N, S.m_bp(700, 2600)) * S.loop_mod(r, LOOP_N, 0.25, 0.7)
        bus.dry[ch] += 0.006 * air
    for bar, f, g, pan in ((0, D4, 0.20, -0.35), (4, A3, 0.17, 0.4), (8, E4, 0.14, 0.15), (10.5, A4, 0.07, -0.5),
                           (12, C4, 0.15, -0.15)):
        bus.put(bronze(r, f, 1.0, 2.8), at(0, bar * 4), g, pan, rev=0.7)
    # isolated plucked notes: punctuation, never a tune
    for bar, beat, f, g, pan in ((1, 2.0, D3, 0.55, -0.2), (2, 0.5, A2, 0.45, 0.1), (3, 3.5, D3, 0.25, 0.3),
                                 (5, 2.5, E3, 0.45, 0.25), (6, 1.0, D3, 0.5, -0.1), (7, 3.0, A2, 0.3, -0.3),
                                 (9, 1.5, G3, 0.4, -0.25), (10, 3.0, A3, 0.3, 0.3), (13, 2.0, D3, 0.5, 0.2),
                                 (14, 0.0, A2, 0.45, -0.15), (15, 2.5, C3, 0.35, 0.1)):
        bus.put(pluck(r, f, 1.0, 1.1, 0.16, 0.8), human(r, at(bar, beat), 8), g * 0.55, pan, rev=0.55)
    # slow bowed breaths
    for bar, f, dur, g, pan in ((2, D3, 7.0, 0.10, -0.4), (6, A3, 6.0, 0.06, 0.4), (10, E3, 7.0, 0.09, 0.3),
                                (13.5, D3, 6.0, 0.08, -0.3)):
        bus.put(bowed(r, f, dur, 1.0, att=3.0, rel=3.0, bright=0.6), at(0, bar * 4), g, pan, rev=0.6)
    for bar in (0, 8):
        bus.put(frame_drum(r, 94, "doum", 0.7), at(bar, 0), 0.20, 0.0, rev=0.5)
        bus.put(frame_drum(r, 94, "doum", 0.45), at(bar, 0.75), 0.12, 0.0, rev=0.5)
    for bar, beat, pan in ((3, 2.0, 0.6), (7, 1.5, -0.55), (11, 3.0, 0.5), (15, 1.0, -0.6)):
        bus.put(stone(r, 1350 + 200 * r.random(), 1.0), at(bar, beat), 0.05, pan, rev=0.9)
    return finish(bus.mixdown("bed", rt60=3.0, wet=0.75), -23.0, True, low_db=-5.0, presence_db=2.0)


def stem_pulse():
    r = rng("pulse")
    bus = Bus(LOOP_N, True)
    patterns = {
        "a": [D3, None, D3, A2, None, D3, None, E3],
        "b": [D3, None, C3, D3, None, A2, None, C3],
        "c": [D3, None, D3, G3, None, D3, A2, None],
        "t": [D3, None, D3, A3, None, G3, E3, C3],   # turnaround
    }
    form = "aaabaaatccbcaaat"
    for bar in range(BARS):
        for step, f in enumerate(patterns[form[bar]]):
            if f is None:
                continue
            accent = 1.0 if step in (0, 3, 6) else 0.66
            note = pluck(r, f, accent, 0.30, 0.12, 0.9 + 0.2 * accent)
            bus.put(note, human(r, at(bar, step * 0.5), 3), 0.40, -0.28, rev=0.16)
        # heartbeat
        bus.put(frame_drum(r, 100, "doum", 0.85), human(r, at(bar, 0.0)), 0.46, 0.0, rev=0.16)
        bus.put(frame_drum(r, 100, "doum", 0.55), human(r, at(bar, 2.5)), 0.32, 0.0, rev=0.16)
        if bar % 2 == 1:
            bus.put(frame_drum(r, 168, "ka", 0.8), human(r, at(bar, 1.75)), 0.22, 0.2, rev=0.2)
        if bar % 4 == 3:
            bus.put(frame_drum(r, 168, "tek", 0.6), human(r, at(bar, 3.5)), 0.20, 0.2, rev=0.25)
        for beat, f, g in ((1.5, 760, 0.10), (3.0, 640, 0.075)):
            bus.put(wood(r, f * (1 + 0.01 * r.random()), 1.0), human(r, at(bar, beat)), g, 0.45, rev=0.25)
    return finish(bus.mixdown("pulse", rt60=1.4, wet=0.55), -22.0, True, low_db=-5.0, presence_db=4.0)


def stem_drums():
    r = rng("drums")
    bus = Bus(LOOP_N, True)
    # sixteenth grid: D = big drum, d = big drum soft, T = rim, g = ghost, W = clapper, S = stone
    main = [
        {"D": (0, 6), "d": (3, 10), "T": (4, 12), "g": (7, 9, 15), "W": (8,)},
        {"D": (0, 10), "d": (3, 6, 11), "T": (4, 12), "g": (2, 14, 15), "W": (8, 13)},
        {"D": (0, 6, 8), "d": (3,), "T": (4, 12), "g": (7, 10, 14), "W": (11,)},
        {"D": (0, 3, 10), "d": (6, 8), "T": (4, 12, 14), "g": (13, 15), "W": (2, 11)},
    ]
    for bar in range(BARS):
        p = main[bar % 4]
        fill = bar % 8 == 7
        for key, steps in p.items():
            for s in steps:
                if fill and s >= 8:
                    continue
                pos = human(r, at(bar, s * 0.25), 3.5)
                v = 0.85 + 0.3 * r.random()
                if key == "D":
                    bus.put(frame_drum(r, 126, "doum", v), pos, 0.62 if s == 0 else 0.5, -0.08, rev=0.14)
                elif key == "d":
                    bus.put(frame_drum(r, 134, "doum", v * 0.7), pos, 0.33, 0.22, rev=0.14)
                elif key == "T":
                    bus.put(frame_drum(r, 185, "tek", v), pos, 0.42, -0.3, rev=0.2)
                elif key == "g":
                    bus.put(frame_drum(r, 220, "ka", v * 0.8), pos, 0.24, 0.35, rev=0.15)
                elif key == "W":
                    bus.put(wood(r, 1040 + 30 * r.random(), v), pos, 0.20, 0.5, rev=0.3)
        if fill:
            hits = [(8, "d"), (9, "g"), (10, "T"), (11, "g"), (12, "d"), (12.5, "g"), (13, "T"), (13.5, "g"),
                    (14, "d"), (14.5, "T"), (15, "T"), (15.5, "D")]
            for k, (s, key) in enumerate(hits):
                cres = 0.55 + 0.6 * k / len(hits)
                pos = human(r, at(bar, s * 0.25), 2.5)
                if key == "d":
                    bus.put(frame_drum(r, 126, "doum", cres), pos, 0.42 * cres, 0.15, rev=0.2)
                elif key == "T":
                    bus.put(frame_drum(r, 190, "tek", cres), pos, 0.42 * cres, -0.25, rev=0.2)
                elif key == "D":
                    bus.put(frame_drum(r, 96, "doum", 1.0), pos, 0.45, 0.0, rev=0.2)
                else:
                    bus.put(frame_drum(r, 230, "ka", cres), pos, 0.3 * cres, 0.35, rev=0.2)
        if bar % 4 == 0:
            bus.put(frame_drum(r, 90, "doum", 1.0), at(bar, 0), 0.5, 0.0, rev=0.45)
            bus.put(stone(r, 980, 1.0), at(bar, 0), 0.22, -0.55, rev=0.5)
        if bar % 2 == 1:
            bus.put(stone(r, 1500, 0.8), human(r, at(bar, 3.75)), 0.13, 0.6, rev=0.4)
    return finish(bus.mixdown("drums", rt60=1.3, wet=0.5), -19.0, True, peak_ceiling=-5.0, low_db=-8.0, presence_db=5.0)


def stem_tension():
    r = rng("tension")
    bus = Bus(LOOP_N, True)
    # tremolo clusters that swell and rub
    for bar, a, b, dur, g in ((0, D4, EB4, 5.6, 0.26), (2, A4, BB4, 5.6, 0.16), (4, D4, EB4, 5.6, 0.28),
                              (8, E4, D4, 5.6, 0.25), (10, BB4, A4, 5.6, 0.17), (12, D4, EB4, 5.6, 0.29)):
        bus.put(bowed(r, a, dur, 1.0, att=2.6, rel=1.4, trem=0.75), at(bar), g, -0.55, rev=0.45)
        bus.put(bowed(r, b, dur - 0.5, 1.0, att=3.0, rel=1.2, trem=0.75), at(bar, 0.6), g * 0.8, 0.55, rev=0.45)
    # risers into the half and the top of the loop
    for bar, f0, f1, pan in ((6, D4, A4, -0.2), (14, D4, D5, 0.2)):
        bus.put(bowed(r, f0, 5.33, 1.0, att=4.6, rel=0.12, trem=0.55, f_end=f1, bright=1.3), at(bar), 0.34, pan,
                rev=0.4)
    for bar, f in ((7, D4), (15, A3)):
        bus.put(bronze_swell(r, f, 2.66, 1.0), at(bar), 0.55, 0.0, rev=0.4)
        bus.put(bronze(r, f, 1.0, 1.6, 1.3), at((bar + 1) % BARS), 0.20, 0.0, rev=0.7)
    for bar in range(BARS):
        # marcato low bow
        root = D2 if bar % 8 not in (3, 7) else C3 / 2
        bus.put(bowed(r, root * 2, 0.42, 1.0, att=0.02, rel=0.2, bright=1.2), human(r, at(bar, 0.0)), 0.42, -0.1,
                rev=0.2)
        bus.put(bowed(r, root * 2, 0.24, 1.0, att=0.015, rel=0.12, bright=1.2), human(r, at(bar, 1.5)), 0.26, -0.1,
                rev=0.2)
        bus.put(bowed(r, (root if bar % 4 != 2 else A2 / 2) * 2, 0.3, 1.0, att=0.015, rel=0.15, bright=1.2),
                human(r, at(bar, 2.75)), 0.34, 0.1, rev=0.2)
        # grit sixteenths, 3+3+2 accents
        for s in range(16):
            acc = 1.0 if s in (0, 3, 6, 8, 11, 14) else 0.42
            if bar % 8 >= 6:
                acc *= 1.0 + 0.3 * (s / 16)
            bus.put(grain(r, acc * (0.85 + 0.3 * r.random())), human(r, at(bar, s * 0.25), 2.5), 0.085,
                    0.5 if s % 2 else 0.3, rev=0.12)
    return finish(bus.mixdown("tension", rt60=2.0, wet=0.6), -20.5, True, low_db=-3.0, presence_db=2.0)


# ---------------------------------------------------------------------------
# stingers
# ---------------------------------------------------------------------------


# Victory and defeat say everything within STINGER_RESOLVE_S: the round resets 2.5 s after a KO, about 2.2 s
# into the cue, and whatever still rings then is faded out. Short rings, a short room.
STINGER_RESOLVE_S = 1.9
STINGER_S = 3.0


def short_ring(x, start=STINGER_RESOLVE_S, end=STINGER_S - 0.15):
    """Closes a stereo render: untouched up to `start`, falling away to nothing by `end`."""
    t = np.arange(x.shape[1]) / SR
    u = np.clip((t - start) / (end - start), 0, 1)
    return x * (10 ** (-30 * u / 20)) * (0.5 + 0.5 * np.cos(np.pi * u))


def stinger_victory():
    r = rng("victory")
    bus = Bus(ns(STINGER_S), False)
    bus.put(frame_drum(r, 90, "doum", 1.0), 0, 0.75, 0.0, rev=0.35)
    for k, (t, f) in enumerate(((0.02, D3), (0.17, A3), (0.32, E4), (0.60, A4))):
        bus.put(pluck(r, f, 1.0, 0.6, 0.14, 1.1), ns(t), 0.55 - 0.03 * k, -0.45 + 0.3 * k, rev=0.4)
    bus.put(frame_drum(r, 170, "tek", 0.8), ns(0.32), 0.35, 0.3, rev=0.35)
    bus.put(frame_drum(r, 80, "doum", 1.0), ns(0.62), 0.8, 0.0, rev=0.4)
    bus.put(bronze(r, D4, 1.0, 0.6, 1.2), ns(0.62), 0.34, -0.2, rev=0.45)
    bus.put(bronze(r, A4, 1.0, 0.5), ns(0.66), 0.18, 0.3, rev=0.45)
    for f, pan, g in ((D3, -0.4, 0.20), (A3, 0.4, 0.17), (E4, 0.0, 0.09)):
        bus.put(bowed(r, f, 1.9, 1.0, att=0.3, rel=1.0, bright=0.9), ns(0.58), g, pan, rev=0.35)
    x = short_ring(bus.mixdown("victory", rt60=1.3, wet=0.7))
    return finish(x, -15.0, False, peak_ceiling=-3.0, low_db=-4.0, presence_db=2.0)


def stinger_defeat():
    r = rng("defeat")
    bus = Bus(ns(STINGER_S), False)
    bus.put(frame_drum(r, 76, "doum", 1.0), 0, 0.85, 0.0, rev=0.45)
    bus.put(frame_drum(r, 76, "doum", 0.6), ns(0.55), 0.5, 0.0, rev=0.45)
    bus.put(frame_drum(r, 72, "doum", 0.4), ns(1.30), 0.4, 0.0, rev=0.5)
    # the fall: both bows sag while the two plucked notes step down to rest on the low A
    bus.put(bowed(r, D3, 2.1, 1.0, att=0.15, rel=1.0, f_end=C3, bright=0.75), ns(0.05), 0.34, -0.25, rev=0.4)
    bus.put(bowed(r, A2, 2.1, 1.0, att=0.3, rel=1.0, f_end=A2 * 0.985, bright=0.6), ns(0.05), 0.30, 0.25, rev=0.4)
    bus.put(bowed(r, EB4, 1.4, 1.0, att=0.5, rel=0.8, f_end=D4, bright=0.5), ns(0.4), 0.08, 0.0, rev=0.5)
    bus.put(bronze(r, A2, 1.0, 0.8, 0.8), ns(0.02), 0.22, 0.0, rev=0.45)
    bus.put(pluck(r, D3, 1.0, 0.55, 0.2, 0.55), ns(0.85), 0.4, 0.15, rev=0.45)
    bus.put(pluck(r, A2, 1.0, 0.65, 0.2, 0.5), ns(1.32), 0.42, -0.15, rev=0.45)
    x = short_ring(bus.mixdown("defeat", rt60=1.3, wet=0.7))
    return finish(x, -16.5, False, peak_ceiling=-3.0, low_db=-4.0, presence_db=2.0)


def stinger_mastery():
    r = rng("mastery")
    bus = Bus(ns(5.0), False)
    bus.put(wood(r, 820, 1.0), 0, 0.3, -0.3, rev=0.3)
    bus.put(wood(r, 1100, 1.0), ns(0.16), 0.3, 0.3, rev=0.3)
    bus.put(frame_drum(r, 72, "doum", 1.0), ns(0.33), 0.7, 0.0, rev=0.45)
    for k, f in enumerate((D4, E4, A4, D5)):
        bus.put(pluck(r, f, 1.0, 1.2, 0.13, 1.2), ns(0.36 + 0.085 * k), 0.34, -0.5 + 0.33 * k, rev=0.55)
    bus.put(bronze(r, D5, 1.0, 1.5), ns(0.66), 0.22, -0.3, rev=0.8)
    bus.put(bronze(r, A5, 1.0, 1.1), ns(0.76), 0.11, 0.35, rev=0.8)
    bus.put(bronze(r, D3, 1.0, 2.0), ns(0.66), 0.22, 0.0, rev=0.6)
    for f, pan in ((A3, -0.35), (E4, 0.35)):
        bus.put(bowed(r, f, 3.2, 1.0, att=0.7, rel=2.0, bright=0.8), ns(0.6), 0.11, pan, rev=0.6)
    return finish(bus.mixdown("mastery", rt60=2.4, wet=0.8), -16.0, False, peak_ceiling=-3.0, low_db=-4.0, presence_db=2.0)


# ---------------------------------------------------------------------------
# ambience
# ---------------------------------------------------------------------------


def amb_mesa():
    """Evening wind on a high mesa: deep moving air, a broad mid rush that rises and falls in gusts, faint hiss of
    grit. Periodic over 40 s, decorrelated left/right, no events (events are separate positional one-shots)."""
    r = rng("mesa")
    n = ns(40.0)
    out = np.zeros((2, n))
    x = np.arange(n) / n
    gust = 0.55 + 0.22 * np.sin(TWO_PI * 3 * x + 0.4) + 0.14 * np.sin(TWO_PI * 5 * x + 2.2) \
        + 0.09 * np.sin(TWO_PI * 11 * x + 4.0)
    for ch in range(2):
        g = np.roll(gust, ch * ns(0.7))
        low = S.snoise(r, n, S.mprod(S.m_pow(-0.6), S.m_bp(60, 340, 2))) * S.loop_mod(r, n, 0.35, 0.35)
        rush = S.tv_loop(S.snoise(r, n, S.m_bp(220, 2200)), "bp",
                         430 * 2 ** (1.1 * (g - 0.55)) * (1 + 0.06 * ch), 0.9, block=256)
        ridge = S.tv_loop(S.snoise(r, n, S.m_bp(400, 3000)), "bp", 900 * 2 ** (1.6 * (g - 0.55)), 3.5, block=256)
        hiss = S.snoise(r, n, S.m_bp(2800, 7500)) * S.loop_mod(r, n, 1.3, 0.7)
        out[ch] = 0.85 * low * (0.6 + 0.4 * g) + 0.75 * S.norm_std(rush) * g ** 1.6 \
            + 0.16 * S.norm_std(ridge) * np.clip(g - 0.45, 0, None) ** 1.5 * 2 + 0.05 * hiss * g ** 2
    out = finish(out, -30.0, True, peak_ceiling=-12.0, hp_hz=45)
    return out


def amb_spout():
    """A distant water spout into a stone cistern: thin falling stream, splashing body, plinks (mono, 7 s loop)."""
    r = rng("spout")
    L = 7.0
    n = ns(L)
    flow = S.snoise(r, n, S.m_bp(900, 4200)) * S.loop_mod(r, n, 9, 0.35) * (0.8 + 0.2 * S.lfo(n, 2, 1.0))
    body = S.snoise(r, n, S.m_bp(260, 900)) * S.loop_mod(r, n, 6, 0.6)
    bub = S._bubbles(r, n, S.strat(r, 120, L), 500, 2400, 0.008, 0.035, 0.7, 0.9, wrap=True)
    glug = S._bubbles(r, n, S.strat(r, 11, L), 180, 420, 0.03, 0.07, 0.5, 1.0, wrap=True)
    mono = 0.55 * flow + 0.4 * body + 0.8 * bub + 0.6 * glug
    st = finish(np.stack([mono, mono]), -22.0, True, peak_ceiling=-6.0, hp_hz=120)
    return st[:1]


STEMS = {"bed": stem_bed, "pulse": stem_pulse, "drums": stem_drums, "tension": stem_tension}
STINGERS = {"victory": stinger_victory, "defeat": stinger_defeat, "mastery": stinger_mastery}
AMBIENCE = {"amb_mesa": amb_mesa, "amb_spout": amb_spout}
FULL_GAINS = (0.72, 1.0, 1.0, 1.0)     # MusicIntensity.layer_gains(1.0)
QUALITY = {"bed": 3.5, "pulse": 4.0, "drums": 4.0, "tension": 3.5, "victory": 4.0, "defeat": 4.0,
           "mastery": 4.0, "amb_mesa": 2.0, "amb_spout": 2.0}


def encode(x: np.ndarray, path: Path, q: float):
    ch = x.shape[0]
    raw = np.ascontiguousarray(x.T).astype("<f4").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-",
                    "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", str(q), "-flags:a", "+bitexact",
                    "-fflags", "+bitexact", str(path)], input=raw, check=True)


def write_wav(x: np.ndarray, path: Path):
    q = np.clip(np.round(x.T * 32767), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(x.shape[0])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(q.tobytes())


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Render the Fourfold score and ambience.")
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--only", nargs="*")
    ap.add_argument("--wav", type=Path, help="also write uncompressed renders here")
    a = ap.parse_args(argv)
    a.out.mkdir(parents=True, exist_ok=True)
    meta_path = a.out / "music.json"
    meta = json.loads(meta_path.read_text()) if meta_path.exists() else {}
    meta.update({"bpm": BPM, "beats_per_bar": BEATS_PER_BAR, "bars": BARS, "sample_rate": SR,
                 "loop_samples": LOOP_N, "stems": list(STEMS), "stingers": list(STINGERS),
                 "ambience": list(AMBIENCE)})
    files = meta.setdefault("files", {})
    stems = {}
    for group, table, loop in (("stem", STEMS, True), ("stinger", STINGERS, False), ("ambience", AMBIENCE, True)):
        for name, fn in table.items():
            if a.only and name not in a.only:
                continue
            x = fn()
            if group == "stem":
                stems[name] = x
            encode(x, a.out / f"{name}.ogg", QUALITY[name])
            if a.wav:
                a.wav.mkdir(parents=True, exist_ok=True)
                write_wav(x, a.wav / f"{name}.wav")
            seam = float(np.max(np.abs(x[:, 0] - x[:, -1]))) if loop else 0.0
            files[name] = {"kind": group, "loop": loop, "samples": int(x.shape[1]), "channels": int(x.shape[0]),
                           "peak_db": round(float(20 * np.log10(np.max(np.abs(x)))), 2),
                           "loudness_db": round(float(loudest(x.T, 0.4)), 2)}
            print(f"{name:10s} {x.shape[1] / SR:7.3f} s  peak {files[name]['peak_db']:6.2f}  loud "
                  f"{files[name]['loudness_db']:6.2f}  seam {seam:.4f}  "
                  f"{(a.out / f'{name}.ogg').stat().st_size / 1024:7.1f} KiB")
    if len(stems) == len(STEMS):
        # everything the director can play at once, at its full-intensity layer gains (loudest 100 ms)
        full = sum(g * stems[n] for n, g in zip(STEMS, FULL_GAINS))
        meta["full_mix_loudness_db"] = round(float(loudest(full.T, 0.1)), 2)
    meta["files"] = {k: files[k] for k in sorted(files)}
    meta_path.write_text(json.dumps(meta, indent=2) + "\n")
    total = sum(p.stat().st_size for p in a.out.glob("*.ogg"))
    print(f"total {total / 1024 / 1024:.2f} MiB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
