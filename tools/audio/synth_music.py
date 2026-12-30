#!/usr/bin/env python3
"""Fourfold score synthesiser: renders the written music of score.py with the models of instruments.py.

Writes game/assets/audio/music/*.ogg plus music.json, all from scratch.

    python3 tools/audio/synth_music.py                       # everything, four processes (about 4 min)
    python3 tools/audio/synth_music.py --only court_lead victory
    python3 tools/audio/synth_music.py --wav DIR             # also keep uncompressed renders (analyze_music.py, preview.py)
    python3 tools/audio/synth_music.py --check               # only the composition rules

Needs numpy, scipy and ffmpeg with libvorbis. Encoding is bit-exact, so two runs give identical files.

    court_*     the Quarter Court: 90 BPM, 40 bars, bamboo flute and plucked zither over frame drums
    cistern_*   the Cistern: 72 BPM in 12/8, 32 bars, struck dulcimer and viol over barrel drums, bowls and a wet room
    kiln_*      the Kiln Yard: 112.5 BPM in a limping 10/8 (2+3+2+3), 40 bars, reed pipe and skin-bellied lute over clay
                jars, a smith's paired blows and bellows
    theme_*     title and menus: 60 BPM, 20 bars
    ending      credits: 58 s, plays once
    stingers    1 to 2 s each, on notes that sit in every set (D E G A C)

A set is six stems of one length that loop sample-exactly: bed, pulse, drums, tension, lead, alt. MusicDirector decides
at run time which sound. Every event and every reverb tail wraps around the loop end, so the seam is periodic.
"""
from __future__ import annotations

import argparse
import json
import multiprocessing as mp
import os
import subprocess
import sys
import time
import wave
import zlib
from pathlib import Path

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")      # one worker per stem is parallel enough
os.environ.setdefault("OMP_NUM_THREADS", "1")

import numpy as np  # noqa: E402
from scipy import signal  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
import instruments as I  # noqa: E402
import meters as M  # noqa: E402
import score as W  # noqa: E402
import synth_sfx as S  # noqa: E402
from analyze_sfx import loudest  # noqa: E402

SR = S.SR
OUT = Path(__file__).resolve().parents[2] / "game" / "assets" / "audio" / "music"
ROLES = ("bed", "pulse", "drums", "tension", "lead", "alt")
ns, tarr, hz = I.ns, I.tarr, W.hz


def rng(name: str) -> np.random.Generator:
    return np.random.default_rng([S.MASTER_SEED, zlib.crc32(("score:" + name).encode())])


# ---------------------------------------------------------------------------
# mixing
# ---------------------------------------------------------------------------


class Bus:
    """Stereo dry buffer and a stereo send into one room; periodic (loop) or open-ended."""

    def __init__(self, n: int, loop: bool, r):
        self.n, self.loop, self.r = n, loop, r
        self.dry = np.zeros((2, n))
        self.send = np.zeros((2, n))

    def put(self, x, at: int, gain=1.0, pan=0.0, rev=0.2):
        if not self.loop and at >= self.n:
            return
        a = (pan + 1) * np.pi / 4
        for ch, g in enumerate((np.cos(a), np.sin(a))):
            S.add_at(self.dry[ch], x, at, gain * g * 1.3, wrap=self.loop, check=False)
            g2 = 0.35 + 0.65 * g                       # the room hears a source from both sides
            S.add_at(self.send[ch], x, at, gain * rev * g2, wrap=self.loop, check=False)

    def mixdown(self, room: str, wet=1.0) -> np.ndarray:
        ir = I.room_ir(room)
        out = np.zeros((2, self.n))
        for ch in range(2):
            if self.loop:
                h = np.zeros(self.n)
                k = min(ir.shape[1], self.n)
                h[:k] = ir[ch, :k]
                out[ch] = np.fft.irfft(np.fft.rfft(self.send[ch]) * np.fft.rfft(h), self.n)
            else:
                out[ch] = signal.fftconvolve(self.send[ch], ir[ch])[:self.n]
        return self.dry + wet * out


def eq(x, bells=(), low_db=0.0, low_hz=140.0, high_db=0.0, high_hz=6000.0, loop=True):
    """Zero-phase equaliser: shelves and bells (Hz, dB, octaves). Circular for loops, so they stay periodic."""
    n = x.shape[-1]
    size = n if loop else 1 << int(np.ceil(np.log2(n * 1.5)))
    f = np.maximum(np.fft.rfftfreq(size, 1.0 / SR), 1.0)
    db = low_db / (1 + (f / low_hz) ** 4) + high_db / (1 + (high_hz / f) ** 4)
    for fc, g, octv in bells:
        db = db + g * np.exp(-0.5 * (np.log2(f / fc) / octv) ** 2)
    return np.fft.irfft(np.fft.rfft(x, size) * 10 ** (db / 20), size)[..., :n]


def comp(x, thr_db, ratio, att=0.006, rel=0.12, loop=True, make=0.0):
    """Feed-forward compressor, stereo linked, gain computed per millisecond. Twice around for loops."""
    hop = 44
    p = np.max(np.abs(x), axis=0)
    m = len(p) // hop + 1
    e = np.pad(p, (0, m * hop - len(p))).reshape(m, hop).max(axis=1)
    lvl = 20 * np.log10(np.maximum(e, 1e-6))
    want = -np.maximum(lvl - thr_db, 0) * (1 - 1 / ratio)
    ka, kr = np.exp(-hop / SR / att), np.exp(-hop / SR / rel)
    g, out = 0.0, np.empty(m)
    for turn in range(2 if loop else 1):
        for i in range(m):
            k = ka if want[i] < g else kr
            g = want[i] + (g - want[i]) * k
            out[i] = g
    gain = 10 ** ((np.interp(np.arange(x.shape[1]) / hop - 0.5, np.arange(m), out) + make) / 20)
    return x * gain


def ceiling(x, ceil_db):
    """Smooth knee into a peak ceiling; only the few loudest strikes reach it."""
    c = 10 ** (ceil_db / 20)
    knee = c * 0.7
    mag = np.abs(x)
    over = mag > knee
    y = x.copy()
    y[over] = np.sign(x[over]) * (knee + (c - knee) * np.tanh((mag[over] - knee) / (c - knee)))
    return y


def peak_ride(sums, ceil_db):
    """Gain per sample that keeps every one of the given periodic mixes under a true peak: dips 12 ms wide, nothing else."""
    hop, n = 32, sums[0].shape[1]
    top = np.zeros(n // hop)
    for x in sums:
        for ch in x:
            up = np.abs(signal.resample_poly(np.concatenate([ch[-64:], ch, ch[:64]]), 4, 1))[256:256 + 4 * n]
            top = np.maximum(top, up.reshape(-1, hop * 4).max(axis=1))
    want = np.minimum(1.0, 10 ** (ceil_db / 20) / np.maximum(top, 1e-9))
    k = 9
    low = np.min(np.stack([np.roll(want, i) for i in range(-k, k + 1)]), axis=0)
    h = np.hanning(2 * k + 1)[1:-1]
    m = (len(h) - 1) // 2
    soft = np.convolve(np.concatenate([low[-m:], low, low[:m]]), h / h.sum(), "valid")
    at = (np.arange(n) - hop / 2) / hop
    return np.interp(at, np.arange(-1, len(soft) + 1), np.concatenate([soft[-1:], soft, soft[:1]]))


def master(x, lufs, loop, ceil_db=-3.0, hp_hz=36.0):
    """High-pass, level to an integrated loudness, tame what still exceeds the ceiling."""
    x = x.copy()
    for ch in range(2):
        if loop:
            x[ch] = S.circ_hp(x[ch] - x[ch].mean(), hp_hz)
        else:
            x[ch] = signal.sosfiltfilt(signal.butter(2, hp_hz, "highpass", fs=SR, output="sos"), x[ch])
    for _ in range(3):
        x = ceiling(x * 10 ** ((lufs - M.lufs(x)) / 20), ceil_db)
    if not loop:
        k = ns(0.25)
        x[:, -k:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(k) / k)
        x[:, :ns(0.0015)] *= np.linspace(0, 1, ns(0.0015))
        x[:, -1] = 0.0
    return x


class Clock:
    """Bars and beats of a piece in samples."""

    def __init__(self, p: dict):
        self.p = p
        self.bar = SR * 60 * p["beats_per_bar"] / p["bpm"]
        self.unit = self.bar / p["unit_per_bar"]
        self.unit_s = self.unit / SR
        self.n = int(round(self.bar * p["bars"]))

    def at(self, bar, unit=0.0) -> int:
        return int(round(bar * self.bar + unit * self.unit))


def human(r, pos: int, ms=4.0) -> int:
    return pos + int(np.clip(r.normal(0, ms * 0.6), -ms * 1.5, ms * 1.5) / 1000 * SR)


def phrases(notes, clock, gap=0.05):
    """Splits a line at its rests into breaths: lists of (start s, length s, midi, tongued), start relative to the breath."""
    out, cur = [], []
    for a, d, m, tg in notes:
        a_s, d_s = a * clock.unit_s, d * clock.unit_s
        if cur and a_s > cur[-1][0] + cur[-1][1] + gap:
            out.append(cur)
            cur = []
        cur.append((a_s, d_s, m, tg))
    if cur:
        out.append(cur)
    return out


def sing(r, voice, notes, clock, shape=0.18, base=0.78, longest=6.5, **kw):
    """Plays a written line on a flute or bow: yields (sample position, sound). Phrases breathe: they swell towards their
    longest high note; a phrase that is too long for one breath is taken in two."""
    for ph in phrases(notes, clock):
        while ph:
            t0 = ph[0][0]
            cut = next((i for i, q in enumerate(ph) if i > 1 and q[0] - t0 > longest and q[3]), len(ph))
            part, ph = ph[:cut], ph[cut:]
            hi = max(range(len(part)), key=lambda i: part[i][2] + 2.0 * part[i][1])
            ev = []
            for i, (a, d, m, tg) in enumerate(part):
                dist = abs(i - hi) / max(len(part) - 1, 1)
                v = base + shape * (1 - dist) + 0.03 * r.normal()
                slur = i > 0 and not tg
                held = d if i + 1 < len(part) and not part[i + 1][3] else d * 0.93
                ev.append((a - t0, held, hz(m), float(np.clip(v, 0.3, 1.1)), slur))
            yield int(round(t0 * SR)), level(voice(r, ev, **kw), ev)


def level(x, ev, amount=0.75):
    """A body answers some notes louder than others. Evens a line out by `amount` of that difference."""
    n = len(x)
    w = ns(0.09) | 1
    h = np.hanning(w) / np.sum(np.hanning(w))
    env = np.sqrt(np.maximum(signal.fftconvolve(x ** 2, h, mode="same"), 1e-12))
    want = np.zeros(n)
    for a, d, _f, v, _s in ev:
        want[ns(a):min(ns(a + d), n)] = v
    want = np.maximum(signal.fftconvolve(want, np.hanning(w) / np.sum(np.hanning(w)), mode="same"), 1e-4)
    on = want > 0.2
    ratio = np.log(env / want)
    mid = np.median(ratio[on])
    corr = np.where(on, -(ratio - mid) * amount, 0.0)
    corr = signal.fftconvolve(np.clip(corr, -1.2, 0.9), h, mode="same")
    y = x * np.exp(corr)
    return y / max(np.percentile(np.abs(y), 99.5), 1e-9) * np.max([v for *_, v, _ in ev])


# ---------------------------------------------------------------------------
# I. the Quarter Court
# ---------------------------------------------------------------------------


def pads(bus, r, p, c, bars_each, gain, bright, rev, chop=0.96, pans=(-0.55, 0.5, 0.0), press=0.8):
    """Three quiet bows on the chords, each holding its note through as long as the next chord allows."""
    har = p["harmony"]
    for v in range(3):
        b = 0
        while b < p["bars"]:
            nm = W.CHORDS[har[b]][1][v]
            e = b + bars_each
            while e < p["bars"] and W.CHORDS[har[e]][1][v] == nm and e - b < 4:
                e += bars_each
            dur = (e - b) * c.bar / SR
            x = I.bowed_line(r, [(0, dur * 0.5, hz(nm), 0.62, False), (dur * 0.5, dur * 0.5 * chop + 0.35, hz(nm), 0.7, True)],
                             bright=bright, press=press, vib=6)
            t = tarr(len(x))
            env = np.clip(t / 1.1, 0, 1) ** 1.3 * np.clip((dur + 0.5 - t) / 0.9, 0, 1)
            bus.put(x * env, c.at(b) - ns(0.25) + ns(0.05 * v), gain * (1.0 - 0.12 * v), pans[v], rev=rev)
            b = e


def deep_roots(bus, r, p, c, gain):
    """The root of the chord, bowed deep, a new bow every two bars. Headphones only: a phone does not play it."""
    dur = 2 * c.bar / SR
    for bar in range(0, p["bars"], 2):
        m = W.midi(W.CHORDS[p["harmony"][bar]][0])
        m += 12 if m < 36 else 0
        x = I.bowed_line(r, [(0, dur * 1.03, hz(m), 0.7, False)], bright=0.6, vib=3)
        bus.put(x * np.clip(tarr(len(x)) / 0.6, 0, 1), c.at(bar), gain, 0.0, rev=0.25)


def court_bed():
    p, r = W.COURT, rng("court_bed")
    c = Clock(p)
    b = Bus(c.n, True, r)
    pads(b, r, p, c, 2, 0.16, 0.5, 0.55)
    # a drone string plucked slowly, fifth - octave - octave - root, the oldest accompaniment there is
    for bar in range(p["bars"]):
        root = W.CHORDS[p["harmony"][bar]][0]
        m = W.midi(root)
        for beat, off, v in ((0, 0, 0.9), (1, 19, 0.5), (2, 12, 0.62), (3, 12, 0.45)):
            f = hz(m + off)
            x = I.string(r, f, v, ring=2.8, high=0.5, pos=0.22, touch=0.0022, body_kind="bass", take=(bar + beat) % 3)
            b.put(x, human(r, c.at(bar, beat), 9), 0.115, (-0.3, 0.35, -0.1, 0.25)[beat], rev=0.35)
    deep_roots(b, r, p, c, 0.11)
    for sec, notes in enumerate((("D4", "A4"), ("D4", "E5"), ("Bb3", "F4"), ("G4", "D5"), ("D4", "A4"))):
        for k, nm in enumerate(notes):
            b.put(I.bowl(r, hz(nm), 1.0, 3.4, 0.25), c.at(sec * 8 + 2 * k, 0), 0.11 - 0.03 * k, -0.4 + 0.8 * k, rev=0.8)
        b.put(I.drum(r, 92, "doum", 0.7), c.at(sec * 8), 0.16, 0.0, rev=0.5)
    for bar, u, f, pan in ((3, 2.5, 1450, 0.6), (13, 3.5, 1320, -0.6), (22, 1.5, 1520, 0.5), (31, 3, 1380, -0.55), (38, 2.5, 1480, 0.55)):
        b.put(I.stones(r, f, 1.0), c.at(bar, u), 0.05, pan, rev=0.9)
    return b.mixdown(p["room"], 0.85), dict(low_db=2.0, bells=[(290, -4.0, 0.6), (900, 1.0, 1.0)])


def court_pulse():
    p, r = W.COURT, rng("court_pulse")
    c = Clock(p)
    b = Bus(c.n, True, r)
    # eighth-note figures: 0 root, 5 fifth, 8 octave, 7 lower seventh ... per bar of a two-bar call and answer
    figs = {"a": (0, None, 12, 7, None, 12, None, 10), "b": (0, None, 12, 12, None, 7, None, 5), "c": (0, 12, None, 7, 0, None, 12, None),
            "d": (0, None, None, 12, None, 7, 10, 12), "e": (0, None, 7, None, 12, None, 7, 5), "t": (0, 7, 12, None, 14, 12, 10, 7)}
    form = "abadabat" "abacabet" "eeccddet" "cdcdeeat" "abadcbat"
    for bar in range(p["bars"]):
        root = W.midi(W.CHORDS[p["harmony"][bar]][0])
        root += 12 if root < 40 else 0
        for step, off in enumerate(figs[form[bar]]):
            if off is None:
                continue
            acc = {0: 1.0, 3: 0.86, 6: 0.8}.get(step, 0.66)
            x = I.string(r, hz(root + off), acc, ring=0.8, high=0.3, pos=0.12, touch=0.0008, noise=0.3, body_kind="zither",
                         stop=0.17 if step % 2 else 0.24, take=(bar + step) % 4)
            b.put(x, human(r, c.at(bar, step * 0.5), 3.5), 0.42, -0.25, rev=0.14)
        half = 16 <= bar < 24
        b.put(I.drum(r, 98, "doum", 0.85), human(r, c.at(bar, 0)), 0.46, 0.0, rev=0.14)
        if not half or bar % 2:
            b.put(I.drum(r, 98, "doum", 0.6), human(r, c.at(bar, 2.5)), 0.34, 0.0, rev=0.14)
        b.put(I.drum(r, 176, "ka", 0.75), human(r, c.at(bar, 1.75 if bar % 2 else 3.5)), 0.24, 0.22, rev=0.2)
        for u, f, g in ((1.0, 690, 0.12), (3.0, 620, 0.10)) if not half else ((2.0, 655, 0.13),):
            b.put(I.clapper(r, f, 0.8, 0.032), human(r, c.at(bar, u)), g, 0.4, rev=0.3)
        if form[bar] == "t":
            for k, u in enumerate((3.0, 3.25, 3.5, 3.75)):
                b.put(I.drum(r, 182, "tek", 0.5 + 0.12 * k), human(r, c.at(bar, u), 2), 0.22, 0.2, rev=0.2)
    return b.mixdown(p["room"], 0.5), dict(low_db=0.0, bells=[(2000, 3.0, 1.0)])


COURT_GROOVES = {   # sixteenths. D big drum, d softer, T rim, S slap, g ghost, W clappers, s stones
    "a": {"D": (0, 6), "d": (3, 10), "T": (4, 12), "g": (7, 9, 15), "W": (8,)},
    "b": {"D": (0, 10), "d": (3, 6, 11), "T": (4, 12), "g": (2, 14, 15), "W": (8, 13)},
    "c": {"D": (0, 6, 8), "d": (3,), "T": (4, 12), "g": (7, 10, 14), "W": (11,)},
    "d": {"D": (0, 3, 10), "d": (6, 8), "T": (4, 12, 14), "g": (13, 15), "W": (2, 11)},
    # half time: room for the long notes of the middle section
    "h": {"D": (0,), "d": (7, 10), "S": (8,), "g": (3, 5, 13, 15), "s": (12,)},
    "i": {"D": (0, 11), "d": (6,), "S": (8,), "g": (2, 5, 14), "s": (4, 12)},
    # the cell itself as a drum rhythm: short long short long
    "m": {"D": (0, 2), "S": (8, 10), "g": (5, 6, 13, 15), "W": (2, 10)},
    "n": {"D": (0, 2, 13), "S": (8, 10), "T": (5,), "g": (6, 14, 15), "W": (2, 10), "s": (12,)},
}
FILLS = ["dgTg D.TT dgTT", "ggTT ddTT DDSS", "D.d. S.S. DdTS", "TgTg dgdg DTDS", "D... .TgT DSDS"]


def court_drums():
    p, r = W.COURT, rng("court_drums")
    c = Clock(p)
    b = Bus(c.n, True, r)
    kit = {"D": (124, "doum", 0.62, -0.06, 0.13), "d": (136, "doum", 0.36, 0.2, 0.13), "T": (188, "tek", 0.40, -0.3, 0.18),
           "S": (150, "slap", 0.58, -0.12, 0.22), "g": (222, "ka", 0.26, 0.36, 0.14)}
    form = "abacabdF" "abcdabcF" "hihihihF" "mnmnmndF" "abcdmnaF"

    def hit(key, pos, v):
        if key == "W":
            b.put(I.clapper(r, 1010, v), pos, 0.24, 0.5, rev=0.3)
        elif key == "s":
            b.put(I.stones(r, 1420, v), pos, 0.20, 0.55, rev=0.35)
        else:
            f, kind, g, pan, rev = kit[key]
            b.put(I.drum(r, f, kind, v), pos, g, pan, rev=rev)

    for bar in range(p["bars"]):
        sec = bar // 8
        g = form[bar]
        if g == "F":
            for key, steps in COURT_GROOVES["h" if sec == 2 else "a"].items():
                for s in steps:
                    if s < 4:
                        hit(key, human(r, c.at(bar, s * 0.25), 3), 0.9)
            for k, ch in enumerate(FILLS[sec].replace(" ", "")):
                if ch != ".":
                    hit(ch, human(r, c.at(bar, 1 + k * 0.25), 2.5), 0.55 + 0.5 * k / 11)
            continue
        for key, steps in COURT_GROOVES[g].items():
            for s in steps:
                acc = 1.0 if s == 0 else 0.86
                hit(key, human(r, c.at(bar, s * 0.25), 3.5), acc * r.uniform(0.86, 1.08))
        if bar % 4 == 0:
            b.put(I.drum(r, 84, "barrel", 1.0), c.at(bar), 0.5, 0.0, rev=0.35)
        if bar % 8 == 0:
            b.put(I.gong(r, 196, 0.8, 1.8), c.at(bar), 0.16, -0.5, rev=0.5)
    x = b.mixdown(p["room"], 0.5)
    return comp(x, -18, 2.6, 0.006, 0.09), dict(low_db=-1.0, bells=[(420, 1.0, 0.8), (2200, 4.5, 1.1)])


def tremolo(bus, r, c, bar, unit, nm, dur, gain, pan, rev=0.35, end=None, dep=0.8, bright=1.1, att=0.45, rel=0.12):
    """Tremolo bow that grows; `end` slides it up on the way."""
    f0 = hz(nm)
    notes = [(0, dur, f0, 0.9, False)]
    x = I.bowed_line(r, notes, bright=bright, press=1.3, trem=dep, vib=4)
    if end is not None:
        u = np.clip(tarr(len(x)) / dur, 0, 1)
        x = I.warp(x, (hz(end) / f0) ** (u * u * (3 - 2 * u)))
        dur *= 0.76
    t = tarr(len(x))
    x = x * np.clip(t / (dur * att), 0, 1) ** 1.6 * np.clip((dur - t) / (dur * rel), 0, 1)
    x /= max(np.percentile(np.abs(x), 99.5), 1e-9)
    bus.put(x, c.at(bar, unit), gain, pan, rev=rev)


def court_tension():
    p, r = W.COURT, rng("court_tension")
    c = Clock(p)
    b = Bus(c.n, True, r)
    bar_s = c.bar / SR
    # pairs a step apart, rubbing, that follow the harmony; every second pair is a bar long and higher
    rub = {"D": ("D4", "Eb4"), "C": ("D4", "Eb4"), "G": ("D4", "C4"), "A": ("E4", "F4"), "F": ("C4", "Db4"), "Bb": ("F4", "E4")}
    for bar in range(0, p["bars"], 2):
        lo, hi = rub[p["harmony"][bar]]
        if bar % 8 == 6:
            continue
        tremolo(b, r, c, bar, 0, lo, bar_s * 2.05, 0.20, -0.5)
        tremolo(b, r, c, bar, 1, hi, bar_s * 1.7, 0.15, 0.5)
    for sec, (f0, f1) in enumerate((("D4", "A4"), ("D4", "D5"), ("E4", "A4"), ("D4", "D5"), ("D4", "A4"))):
        tremolo(b, r, c, sec * 8 + 6, 0, f0, bar_s * 2.6, 0.25, 0.15 * (-1) ** sec, end=f1, dep=0.6, bright=1.3, att=0.9, rel=0.03)
        b.put(I.gong_swell(r, 147 if sec % 2 else 131, bar_s, 1.0), c.at(sec * 8 + 7), 0.34, 0.0, rev=0.4)
    # low bows: a stabbing answer to the drums
    figs = ((0, 1.5, 2.75), (0, 0.5, 2.5), (0, 1.5, 2.0, 3.25), (0, 2.75, 3.5))
    for bar in range(p["bars"]):
        root = W.midi(W.CHORDS[p["harmony"][bar]][0]) + 12
        for k, u in enumerate(figs[bar % 4 if bar % 8 != 7 else 2]):
            d = 0.40 if k == 0 else 0.24
            x = I.bowed_line(r, [(0, d, hz(root + (0, 0, 7, 12)[k]), 1.0, False)], bright=1.5, press=2.2, vib=0)
            t = tarr(len(x))
            x = x * np.clip(t / 0.012, 0, 1) * np.exp(-np.maximum(t - 0.05, 0) / (d * 0.45))
            x /= max(np.max(np.abs(x)), 1e-9)
            b.put(x, human(r, c.at(bar, u), 3), 0.36 if k == 0 else 0.26, -0.12 + 0.12 * k, rev=0.2)
        for s in range(16):
            acc = 1.0 if s in (0, 3, 6, 8, 11, 14) else 0.45
            acc *= 1.0 + (0.35 * s / 16 if bar % 8 >= 6 else 0)
            b.put(I.shaker(r, acc * r.uniform(0.85, 1.15)), human(r, c.at(bar, s * 0.25), 3), 0.20, 0.45 if s % 2 else 0.25, rev=0.1)
    return b.mixdown(p["room"], 0.6), dict(low_db=-3.0, bells=[(2800, -2.0, 0.8), (700, 1.5, 0.9)])


def court_lead():
    p, r = W.COURT, rng("court_lead")
    c = Clock(p)
    b = Bus(c.n, True, r)
    for pos, x in sing(r, I.flute_line, W.parse(p["lead"], 4), c):
        b.put(x, human(r, pos, 6), 0.5, -0.12, rev=0.42)
    return b.mixdown(p["room"], 0.9), dict(low_db=-6.0, low_hz=260, bells=[(2600, -1.5, 0.8)])


def pick_line(b, r, notes, c, gain, pan, rev, body_kind="zither", ring=2.0, graces=True):
    """A written line on the zither: accents on long notes, a grace or a pushed string now and then, never on every note."""
    last = None
    for i, (a, d, m, _tg) in enumerate(notes):
        v = float(np.clip(0.66 + 0.16 * min(d, 1.5) + 0.07 * r.normal(), 0.4, 1.0))
        x = I.string(r, hz(m), v, ring=min(ring, 0.7 + d * c.unit_s * 2.2), high=1.0, pos=0.13, touch=0.0005, body_kind=body_kind, take=i % 3)
        long = d * c.unit_s >= 0.6
        if long and last is not None and r.random() < 0.45:
            x = I.slide_in(x, 200 if m > last else -100, 0.075)
        elif long:
            x = I.shake(x, 14, 5.6)
        pos = human(r, int(a * c.unit), 5)
        b.put(x, pos, gain, pan, rev=rev)
        if graces and long and r.random() < 0.35:
            g = I.string(r, hz(m + 12 if m < 69 else m - 12), 0.42, ring=0.9, high=0.35, pos=0.1, touch=0.0008, body_kind=body_kind)
            b.put(g, pos + ns(0.012), gain * 0.7, pan + 0.08, rev=rev)
        last = m


def court_alt():
    p, r = W.COURT, rng("court_alt")
    c = Clock(p)
    b = Bus(c.n, True, r)
    pick_line(b, r, W.parse(p["alt"], 4), c, 0.42, 0.28, 0.3)
    return b.mixdown(p["room"], 0.8), dict(low_db=-3.0, bells=[(1500, 1.5, 1.0)])


# ---------------------------------------------------------------------------
# II. the Cistern
# ---------------------------------------------------------------------------


def cistern_bed():
    p, r = W.CISTERN, rng("cistern_bed")
    c = Clock(p)
    b = Bus(c.n, True, r)
    pads(b, r, p, c, 2, 0.17, 0.42, 0.75, pans=(-0.6, 0.55, 0.05), press=0.6)
    bar_s = c.bar / SR
    # bowls with water in them: rubbed until they sing, or struck and tilted
    for bar in range(p["bars"]):
        _, pad, _ = W.CHORDS[p["harmony"][bar]]
        if bar % 4 == 0:
            b.put(I.bowl(r, hz(W.midi(pad[1]) + 12), 1.0, 5.0, 0.1, rub=bar_s * 0.9), c.at(bar), 0.09, -0.35, rev=0.8)
        if bar % 4 == 2:
            b.put(I.bowl(r, hz(W.midi(pad[2]) + 12), 1.0, 4.0, 0.1, rub=bar_s * 0.7), c.at(bar, 3), 0.07, 0.45, rev=0.8)
        for u, k, v in (((5, 1, 0.8), (9, 2, 0.5)) if bar % 3 == 1 else ((8, 2, 0.6),) if bar % 3 == 2 else ((0, 1, 0.7),)):
            b.put(I.bowl(r, hz(W.midi(pad[k]) + 24), v, 2.6, 0.45, bend=38), human(r, c.at(bar, u), 9), 0.055, r.uniform(-0.7, 0.7), rev=0.95)
    # a low pipe far down the vault: the cell in slow notes
    for bar, nm, d in ((1, "A3", 0.8), (6, "Bb3", 1.4), (11, "C4", 1.5), (17, "D4", 1.6), (22, "E4", 1.3), (27, "D4", 1.1), (31, "A3", 0.9)):
        x = I.flute_line(r, [(0, d * bar_s, hz(nm), 0.8, False)], air=0.9, dark=0.9)
        t = tarr(len(x))
        b.put(x * np.clip(t / 0.7, 0, 1) ** 1.5, c.at(bar, 6), 0.10, 0.3, rev=1.0)
    deep_roots(b, r, p, c, 0.13)
    return b.mixdown(p["room"], 0.9), dict(low_db=-2.0, bells=[(240, -1.5, 0.6)])


def cistern_pulse():
    p, r = W.CISTERN, rng("cistern_pulse")
    c = Clock(p)
    b = Bus(c.n, True, r)
    figs = {"a": ((0, 0, 1.0), (2, 0, 0.5), (3, 7, 0.75), (5, 0, 0.5), (6, 0, 0.9), (8, 10, 0.55), (9, 12, 0.72), (11, 7, 0.5)),
            "b": ((0, 0, 1.0), (3, 12, 0.7), (4, 7, 0.5), (6, 0, 0.85), (7, 0, 0.45), (9, 7, 0.7), (10, 8, 0.5), (11, 7, 0.5)),
            "c": ((0, 0, 1.0), (1, 7, 0.5), (2, 12, 0.6), (6, 0, 0.9), (7, 7, 0.5), (8, 12, 0.6)),
            "t": ((0, 0, 1.0), (3, 7, 0.7), (4, 8, 0.6), (5, 7, 0.55), (6, 12, 0.8), (7, 10, 0.6), (8, 8, 0.6), (9, 7, 0.8), (10, 5, 0.65), (11, 3, 0.65))}
    form = "aabaabat" "abababat" "ccaaccbt" "abcaabat"
    for bar in range(p["bars"]):
        root = W.midi(W.CHORDS[p["harmony"][bar]][0])
        root += 12 if root < 40 else 0
        minor = p["harmony"][bar] in ("Ap", "Dp", "Gp")
        for k, (u, off, v) in enumerate(figs[form[bar]]):
            off = {10: 10 if minor else 9, 8: 8 if p["harmony"][bar] in ("Ap", "Dp") else 9, 3: 3 if minor else 4}.get(off, off)
            if p["harmony"][bar] == "Bbp" and off == 5:
                off = 4
            x = I.string(r, hz(root + off), v, ring=1.5, high=0.35, pos=0.16, touch=0.0014, noise=0.2, body_kind="bass", stop=0.34, take=k % 4)
            b.put(x, human(r, c.at(bar, u), 4), 0.50, 0.18, rev=0.18)
        b.put(I.drum(r, 78, "barrel", 0.8), human(r, c.at(bar, 0)), 0.40, 0.0, rev=0.2)
        b.put(I.drum(r, 78, "barrel", 0.5), human(r, c.at(bar, 10 if bar % 2 else 6)), 0.30, 0.0, rev=0.2)
        # drops: small hard sounds with a long room, the same places in the bar, so that the ear counts them
        for u, f, g in ((3, 1180, 0.13), (9, 1560, 0.10)) if bar % 2 == 0 else ((3, 1180, 0.13), (7, 1320, 0.07), (9, 1560, 0.10)):
            b.put(I.clapper(r, f, 0.75, 0.02), human(r, c.at(bar, u), 3), g, -0.45, rev=0.55)
    return b.mixdown(p["room"], 0.5), dict(low_db=-3.5, bells=[(1900, 4.0, 1.0), (330, -3.0, 0.6)])


CISTERN_GROOVES = {   # eighths. B barrel, b softer, O tom, r rim, W clappers, s stones
    "a": {"B": (0,), "b": (4, 10), "O": (6,), "r": (2, 3, 5, 8, 9, 11), "W": (9,)},
    "b": {"B": (0, 7), "b": (5,), "O": (3, 9), "r": (2, 4, 8, 10, 11), "W": (6,)},
    "c": {"B": (0, 6), "b": (2, 8), "O": (4, 10), "r": (1, 3, 5, 7, 9, 11)},              # three across four
    "d": {"B": (0, 4, 8), "O": (6,), "r": (2, 3, 9, 10), "W": (3, 9), "s": (11,)},          # four across three
    "m": {"B": (0, 1), "O": (6, 7), "r": (3, 4, 9, 10, 11), "W": (1, 7)},                   # the cell
    "s": {"B": (0,), "O": (9,), "r": (5, 11), "s": (3,)},
}
CISTERN_FILLS = ["O.OrOObOOBBO", "OrrOrrOOrBOO", "BO.BO.BOOBOO", "OOOBrrOOBBBB"]


def cistern_drums():
    p, r = W.CISTERN, rng("cistern_drums")
    c = Clock(p)
    b = Bus(c.n, True, r)
    kit = {"B": (84, "barrel", 0.64, 0.0, 0.15), "b": (92, "barrel", 0.38, 0.12, 0.15), "O": (132, "tom", 0.55, -0.25, 0.2),
           "r": (128, "barrel_rim", 0.22, 0.34, 0.2)}
    form = "ababacaF" "bcbcbdbF" "ssaassdF" "mamabdcF"

    def hit(key, pos, v):
        if key == "W":
            b.put(I.clapper(r, 860, v, 0.06), pos, 0.25, -0.5, rev=0.4)
        elif key == "s":
            b.put(I.stones(r, 1180, v), pos, 0.22, 0.55, rev=0.5)
        else:
            f, kind, g, pan, rev = kit[key]
            b.put(I.drum(r, f, kind, v), pos, g, pan, rev=rev)

    for bar in range(p["bars"]):
        g = form[bar]
        if g == "F":
            for k, ch in enumerate(CISTERN_FILLS[bar // 8]):
                if ch != ".":
                    hit(ch, human(r, c.at(bar, k), 3), 0.55 + 0.5 * k / 11)
            continue
        for key, steps in CISTERN_GROOVES[g].items():
            for s in steps:
                acc = 1.0 if s == 0 else 0.92 if s % 3 == 0 else 0.76
                hit(key, human(r, c.at(bar, s), 4), acc * r.uniform(0.86, 1.08))
        if bar % 8 == 0:
            b.put(I.gong(r, 110, 1.0, 3.0), c.at(bar), 0.26, 0.4, rev=0.45)
    x = b.mixdown(p["room"], 0.42)
    return comp(x, -18, 2.6, 0.006, 0.10), dict(low_db=-5.0, bells=[(480, 1.0, 0.8), (2300, 5.0, 1.1)])


def cistern_tension():
    p, r = W.CISTERN, rng("cistern_tension")
    c = Clock(p)
    b = Bus(c.n, True, r)
    bar_s = c.bar / SR
    rub = {"Ap": ("E3", "F3", "Bb3"), "Bbp": ("F3", "E3", "A3"), "Gp": ("D3", "Eb3", "A3"), "Dp": ("F3", "E3", "A3"), "Fp": ("C3", "B2", "G3"),
           "Cp": ("G3", "F#3", "C4")}
    for bar in range(0, p["bars"], 2):
        lo, hi, top = rub[p["harmony"][bar]]
        if bar % 8 == 6:
            continue
        tremolo(b, r, c, bar, 0, lo, bar_s * 2.05, 0.22, -0.55, bright=1.3)
        tremolo(b, r, c, bar, 4, hi, bar_s * 1.6, 0.15, 0.55, bright=1.3)
        tremolo(b, r, c, bar + 1, 0, top, bar_s * 1.0, 0.13, 0.1, bright=1.2)
    for sec, (f0, f1) in enumerate((("A3", "E4"), ("A3", "A4"), ("Bb3", "E4"), ("A3", "A4"))):
        tremolo(b, r, c, sec * 8 + 6, 0, f0, bar_s * 2.6, 0.27, -0.1, end=f1, dep=0.65, bright=1.4, att=0.9, rel=0.03)
        b.put(I.gong_swell(r, 110, bar_s * 1.0, 1.0), c.at(sec * 8 + 7), 0.36, 0.0, rev=0.45)
        # a rubbed bowl that bends down: something large moves under the water
        x = I.bowl(r, hz("Bb4"), 1.0, 3.0, 0.2, rub=1.2)
        u = np.clip(tarr(len(x)) / 3.5, 0, 1)
        b.put(I.warp(x, 2 ** (-3 * u / 12)), c.at(sec * 8 + 3), 0.10, 0.6, rev=0.9)
    for bar in range(p["bars"]):
        root = W.midi(W.CHORDS[p["harmony"][bar]][0])
        root += 12 if root < 36 else 0
        for k, u in enumerate(((0, 4, 8) if bar % 2 else (0, 1, 7))):
            x = I.bowed_line(r, [(0, 0.34, hz(root + (0, 0, 7)[k]), 1.0, False)], bright=1.7, press=2.4, vib=0)
            t = tarr(len(x))
            x = x * np.clip(t / 0.012, 0, 1) * np.exp(-np.maximum(t - 0.06, 0) / 0.16)
            x /= max(np.max(np.abs(x)), 1e-9)
            b.put(x, human(r, c.at(bar, u), 3), 0.36 if k == 0 else 0.27, 0.1 - 0.12 * k, rev=0.25)
        for s in range(12):
            acc = 1.0 if s % 3 == 0 else 0.5
            b.put(I.shaker(r, acc * r.uniform(0.85, 1.15), 0.09, 2600, 7200), human(r, c.at(bar, s), 4), 0.17, -0.4 if s % 2 else -0.2, rev=0.2)
    return b.mixdown(p["room"], 0.55), dict(low_db=-3.0, bells=[(320, -2.0, 0.6), (900, 1.5, 0.9)])


def cistern_lead():
    p, r = W.CISTERN, rng("cistern_lead")
    c = Clock(p)
    b = Bus(c.n, True, r)
    for i, (a, d, m, _t) in enumerate(W.parse(p["lead"], 12)):
        v = float(np.clip(0.68 + 0.05 * min(d, 6) + 0.05 * r.normal(), 0.4, 1.0))
        x = I.string(r, hz(m), v, ring=2.4, high=1.2, pos=0.17, touch=0.0004, noise=0.4, course=3, spread=0.8, body_kind="dulcimer", take=i % 3)
        pos = human(r, int(a * c.unit), 5)
        b.put(x, pos, 0.36, -0.24, rev=0.34)
        if d >= 5:                       # long notes are rolled: the hammers bounce, softer and closer
            k, gap, at = 0, 0.155, 0.42
            while at < d * c.unit_s - 0.25 and k < 9:
                y = I.string(r, hz(m), round(0.40 - 0.02 * k, 2), ring=1.6, high=0.9, pos=0.17, touch=0.0005, noise=0.2, course=3, spread=0.8,
                             body_kind="dulcimer", take=k % 3)
                b.put(y, pos + ns(at) + int(r.normal(0, 90)), 0.30, -0.24 + 0.06 * (-1) ** k, rev=0.34)
                at += gap
                gap *= 0.985
                k += 1
    return b.mixdown(p["room"], 0.8), dict(low_db=-3.0, bells=[(2200, 1.5, 0.8)])


def cistern_alt():
    p, r = W.CISTERN, rng("cistern_alt")
    c = Clock(p)
    b = Bus(c.n, True, r)
    for pos, x in sing(r, I.bowed_line, W.parse(p["alt"], 12), c, shape=0.22, longest=4.5, bright=1.15, vib=15):
        b.put(x, human(r, pos, 7), 0.42, 0.2, rev=0.36)
    return b.mixdown(p["room"], 0.85), dict(low_db=-3.0, bells=[(300, -2.5, 0.6), (1700, 3.0, 0.9)])


# ---------------------------------------------------------------------------
# III. the Kiln Yard
# ---------------------------------------------------------------------------

# Milliseconds that everybody in the yard plays off the grid, by eighth of the bar: the first long step hangs back a little, the second
# less, and the notes after it lean into the next one. One table for all stems, so that they limp together.
LILT = (0, -2, 9, 3, -5, 2, -3, 8, 1, -7)


def limp(c, bar, u) -> int:
    k = int(u) % 10
    ms = LILT[k] + (LILT[(k + 1) % 10] - LILT[k]) * (u % 1)
    return c.at(bar, u) + int(ms / 1000 * SR)


# sixteenths of the bar, 4+6+4+6 (section three: 6+6+4+4). x strong, o softer, . nothing
KILN_GROOVES = {   # D floor drum, J low jar, O open jar, S slap on the skin, W finger on the clay, N ring on the neck, H blow on hot iron, A tap on the bare anvil
    # the light strokes keep out of the sixteenth of a blow and of the one after it, where the hammer taps the bare face
    "a": {"D": "x.........x......o..", "J": "....x.........x.....", "S": "....x.........xo....", "W": "..o...o.o...o...o.oo", "N": ".......o...o.......o", "H": "....x..............."},
    "b": {"D": "x.......o.x.........", "J": "....x.........x..o..", "S": "....x.........x.....", "W": "..oo..o...o.o....o.o", "N": "......o.o.......oo..", "H": "....x.........x....."},
    "c": {"D": "x..o......x..o......", "O": "....x...o.....x...o.", "S": "....xo........x.....", "W": "..o....o..o......o.o", "N": "......o...o.......o.", "H": "..............x....."},
    "d": {"D": "xo........xo........", "J": "....x.........x.....", "O": "........o.........o.", "S": "....x.........x.x...", "W": "..o...o...o.o...o...", "H": "....x.........x....."},
    # the other way round and half as many: 3+3+2+2 for the long notes
    "h": {"D": "x...................", "J": "......x.........o...", "O": "............x.......", "W": "..o.....o.o...o...o.", "N": "....o.....o.......oo"},
    "i": {"D": "x.........o.........", "J": "......x.............", "O": "............x...o...", "W": "...o....o.o...o...o.", "N": "..o.......o...o.....", "H": "............x......."},
    # all hands on the four notes of the cell, and the smiths' answer in the bars where the reed holds its breath
    "m": {"D": "x...x.....x...x.....", "J": "x...x.....x...x.....", "S": "....x.........x.....", "W": ".......oo........oo.", "N": "..o.........o......."},
    "s": {"D": "x...................", "J": "x.........o.........", "S": "..............x...x.", "H": "..........x...x.....", "W": "....o...o.......o..o"},
    # the tune comes back: drum and hammers under it, and the clay only between its long notes
    "e": {"D": "x.....o...x.....o...", "J": "....x.........x.....", "S": "....x.........x...x.", "W": "..o.....o.o.o.....oo", "N": "..o.........o.......", "H": "....x.........x....."},
}
KILN_FORM = "abacabcF" "bcbdbcbF" "hihihiiF" "msmsebeF" "eaebedeF"
KILN_FILLS = ["D...S.S.WWD.J.JJSSDS", "J.JOJ.JOS.SSD.D.SSSS", "D.....J.....O...J.SS", "DD..SS..DD..SS..DSDS", "D.WWJ.WWS.D.JJSSDDSS"]
KILN_EDGE = 1318.5                                                          # E6, the anvil's loudest partial: it rings on the home note
# The clay is tuned to the yard as well: a low stroke climbs to 0.825 of the open pot (I.POT_AIR), so these land on B2 and E3
KILN_POT, KILN_SMALL_POT, KILN_FLOOR = 149.7, 199.8, 110.0


KILN_RETURN_DB = 1.8                                                         # the reed in the last section, over the other four
KILN_BOWS_BACK_DB = -2.8                                                     # the tremolo while the tune sounds


def blow_and_tap(b, r, c, bar, u, v, gain, pan, rev, tap=True, big=True):
    """What a smith does: one blow on the hot iron, then the hammer falls once more by its own weight on the bare anvil. The bounce has its
    own time (about 0.12 s), not the bar's."""
    at = human(r, limp(c, bar, u), 4)
    f = KILN_EDGE if big else KILN_EDGE * 2 ** (5 / 12)
    b.put(I.anvil(r, f, v, hot=True, ring=1.0 if big else 0.7), at, gain, pan, rev=rev)
    if tap:
        b.put(I.anvil(r, f, 0.62 * v, ring=0.75 if big else 0.45), at + ns(0.118 + 0.007 * r.normal()), gain * 0.65, pan, rev=rev * 1.5)


def kiln_bed():
    p, r = W.KILN, rng("kiln_bed")
    c = Clock(p)
    b = Bus(c.n, True, r)
    bar_s = c.bar / SR
    pads(b, r, p, c, 1, 0.12, 0.45, 0.5, pans=(-0.6, 0.55, 0.1), press=0.7)
    # the furnace under everything: E whatever the harmony does, breathing once a bar with the bellows; its fifth joins on the way home,
    # and drawing back under F and D, which would beat against it
    for bar in range(p["bars"]):
        b.put(I.furnace(r, hz("E2"), bar_s + 0.5, 1 / bar_s), c.at(bar) - ns(0.25), {"Fk": 0.08, "Dk": 0.11}.get(p["harmony"][bar], 0.16), 0.0, rev=0.25)
        if bar % 8 in (0, 6):
            b.put(I.furnace(r, hz("B2"), 2 * bar_s + 0.5, 1 / bar_s), c.at(bar) - ns(0.25), 0.06, 0.25, rev=0.35)
    # tongues hung in the draught: they ring when the fire does, never twice in the same order
    hang = ("E4", "B4", "D5", "G4", "A4", "E5")
    for bar in range(p["bars"]):
        chord = {W.midi(t + "4") % 12 for t in W.CHORDS[p["harmony"][bar]][2].split()[:4]}
        ok = [n for n in hang if W.midi(n) % 12 in chord]
        for k, u in enumerate(((0, 7), (2,), (5, 7.5), (0, 3))[bar % 4]):
            nm = ok[(bar * 3 + 2 * k + bar // 8) % len(ok)]
            b.put(I.tongue(r, hz(nm), 0.75 + 0.2 * r.random(), 3.4, 0.22), human(r, limp(c, bar, u), 14), 0.085 - 0.02 * k,
                  (-0.65, 0.6, -0.3, 0.35)[(bar + k) % 4], rev=0.8)
        if bar % 8 == 0:
            b.put(I.jar(r, KILN_POT, "low", 0.9, 1.6), c.at(bar), 0.18, 0.0, rev=0.5)
    return b.mixdown(p["room"], 0.9), dict(low_db=0.0, bells=[(255, -4.0, 0.6), (700, 2.5, 0.9)])


def kiln_pulse():
    p, r = W.KILN, rng("kiln_pulse")
    c = Clock(p)
    b = Bus(c.n, True, r)
    bar_s = c.bar / SR
    # eighths: offset from the root, None rests. 7 stands for the chord's own fifth, 10 for the tone under the octave
    figs = {"a": (0, None, 12, None, 7, 0, None, 12, 10, None), "b": (0, None, 12, 7, None, 0, 0, 12, None, 7),
            "c": (0, 0, 7, None, 12, 0, None, 10, 12, None), "d": (0, None, 7, 12, 7, 0, None, 7, 12, 10),
            "h": (0, None, None, 7, None, None, 12, None, 7, None), "i": (0, None, None, 12, None, 7, 12, None, 7, 5),
            "t": (0, 7, 12, None, 12, 10, None, 7, 5, 7)}
    form = "abacacat" "cbcbdbct" "hihihiht" "aaaabdct" "abdcabdt"             # c, without the fifth, where the reed holds a B over F
    white = {0, 2, 4, 5, 7, 9, 11}                                           # E phrygian has no black keys
    for bar in range(p["bars"]):
        root = W.midi(W.CHORDS[p["harmony"][bar]][0])
        root += 12 if root < 40 else 0
        mid = bar // 8 == 2
        for step, off in enumerate(figs[form[bar]]):
            if off is None:
                continue
            m = root + off
            m -= 0 if m % 12 in white else 1
            strong = step in ((0, 3, 6, 8) if mid else (0, 2, 5, 7))
            v = (1.0 if step == 0 else 0.88 if strong else 0.62) * r.uniform(0.93, 1.05)
            x = I.string(r, hz(m), v, ring=1.1, high=0.30, pos=0.11, touch=0.0011, noise=0.35, body_kind="skin", stop=0.23 if strong else 0.15,
                         take=(bar * 3 + step) % 5)
            b.put(x, human(r, limp(c, bar, step), 4), 0.44, -0.2, rev=0.14)
        # clay keeps the limp: low, neck, low, neck; the small hammer strikes in pairs on the long steps
        long_, low = ((3, 8), (0, 6)) if mid else ((2, 7), (0, 5))
        for u, v in zip(low, (0.95, 0.7)):
            b.put(I.jar(r, KILN_POT, "low" if u == 0 else "open", v), human(r, limp(c, bar, u), 4), 0.44, 0.05, rev=0.16)
        for u, v in zip(long_, (0.85, 0.75)):
            b.put(I.jar(r, KILN_POT, "neck", v), human(r, limp(c, bar, u), 4), 0.25, 0.3, rev=0.22)
        for u in ((4, 9.5) if bar % 2 else (4, 9)):
            b.put(I.jar(r, KILN_POT, "wall", 0.6 * r.uniform(0.8, 1.1)), human(r, limp(c, bar, u), 5), 0.20, 0.35, rev=0.22)
        if bar % 4 != 3:
            blow_and_tap(b, r, c, bar, long_[bar % 2], 0.6, 0.15, 0.55, 0.35, big=False)
        b.put(I.bellows(r, bar_s * 0.24, bar_s * 0.42, 0.9 + 0.1 * r.random()), human(r, limp(c, bar, 7.6), 9), 0.20, -0.55, rev=0.25)
        if form[bar] == "t":
            for k in range(4):
                b.put(I.jar(r, KILN_POT, "neck" if k % 2 else "wall", 0.55 + 0.13 * k), human(r, limp(c, bar, 8 + 0.5 * k), 3), 0.24, 0.3, rev=0.2)
    return b.mixdown(p["room"], 0.55), dict(low_db=-1.0, bells=[(1900, 3.0, 1.0), (300, -1.5, 0.6)])


def kiln_drums():
    p, r = W.KILN, rng("kiln_drums")
    c = Clock(p)
    b = Bus(c.n, True, r)

    def hit(key, pos, v):
        x, g, pan, rev = {
            "D": lambda: (I.drum(r, KILN_FLOOR, "doum", v), 0.60, 0.0, 0.13), "J": lambda: (I.jar(r, KILN_SMALL_POT, "low", v), 0.50, -0.15, 0.15),
            "O": lambda: (I.jar(r, KILN_SMALL_POT * 1.1, "open", v), 0.44, 0.25, 0.18), "S": lambda: (I.drum(r, 164.8, "slap", v), 0.46, -0.1, 0.2),
            "W": lambda: (I.jar(r, KILN_SMALL_POT, "wall", v), 0.24, 0.42, 0.2), "N": lambda: (I.jar(r, KILN_POT, "neck", v), 0.23, -0.42, 0.2)}[key]()
        b.put(x, pos, g, pan, rev=rev)

    for bar in range(p["bars"]):
        sec = bar // 8
        g = KILN_FORM[bar]
        swell = 0.94 + 0.10 * (bar % 8) / 7                                    # each section leans forward a little
        if g == "F":
            for k, ch in enumerate(KILN_FILLS[sec]):
                if ch != ".":
                    hit(ch, human(r, limp(c, bar, k * 0.5), 3), (0.62 + 0.45 * k / 19) * r.uniform(0.92, 1.06))
            blow_and_tap(b, r, c, bar, 0, 1.0, 0.42, -0.4, 0.3)
            continue
        for key, steps in KILN_GROOVES[g].items():
            for s, ch in enumerate(steps):
                if ch == ".":
                    continue
                v = (1.0 if ch == "x" else 0.64) * (1.06 if s == 0 else 1.0) * swell * r.uniform(0.85, 1.08)
                if key == "H":
                    blow_and_tap(b, r, c, bar, s * 0.5, v, 0.42, -0.4 if s < 12 else 0.45, 0.3)
                else:
                    hit(key, human(r, limp(c, bar, s * 0.5), 3.5), v)
        if bar % 4 == 0:
            b.put(I.drum(r, 82, "barrel", 1.0), c.at(bar), 0.46, 0.0, rev=0.3)
        if bar % 8 == 0:                                                       # the master's anvil opens a section, bare and long
            b.put(I.anvil(r, KILN_EDGE / 2, 1.0, ring=1.9), c.at(bar), 0.20, 0.4, rev=0.6)
    x = b.mixdown(p["room"], 0.5)
    return comp(x, -18, 2.6, 0.006, 0.09), dict(low_db=-2.0, bells=[(420, 1.5, 0.8), (2300, 5.0, 1.1)])


def kiln_tension():
    p, r = W.KILN, rng("kiln_tension")
    c = Clock(p)
    b, bows = Bus(c.n, True, r), Bus(c.n, True, r)
    bar_s = c.bar / SR
    # E against F, B against C: the mode's two half steps, held open
    rub = {"Ek": ("E4", "F4"), "Fk": ("E4", "F4"), "Dk": ("A3", "B3"), "Gk": ("B3", "C4"), "Ak": ("B3", "C4"), "Ck": ("B3", "C4")}
    for bar in range(0, p["bars"], 2):
        lo, hi = rub[p["harmony"][bar]]
        if bar % 8 == 6:
            continue
        tremolo(bows, r, c, bar, 0, lo, bar_s * 2.0, 0.19, -0.55, bright=1.25)
        tremolo(bows, r, c, bar, 5, hi, bar_s * 1.45, 0.14, 0.55, bright=1.25)
    for sec, (f0, f1) in enumerate((("B3", "E4"), ("E4", "B4"), ("D4", "F4"), ("E4", "C5"), ("B3", "E4"))):
        tremolo(bows, r, c, sec * 8 + 6, 0, f0, bar_s * 2.6, 0.21, 0.15 * (-1) ** sec, end=f1, dep=0.6, bright=1.35, att=0.9, rel=0.03)
        b.put(I.gong_swell(r, 124, bar_s, 1.0), c.at(sec * 8 + 7), 0.26, 0.0, rev=0.4)
        # the sledge gathers speed on the edge of the anvil through the last bar and a half; on E6, an even partial of the
        # low E that the reed holds there and so nearly missing in it
        at, gap, k = 0.0, 0.30, 0
        while at < bar_s * 1.46:
            u = at / (bar_s * 1.46)
            b.put(I.anvil(r, KILN_EDGE, 0.30 + 0.6 * u, hot=k % 2 == 0, ring=0.4), c.at(sec * 8 + 6, 5) + ns(at), 0.06 + 0.14 * u, 0.5 - 0.3 * u, rev=0.3)
            at += gap
            gap = max(gap * 0.925, 0.085)
            k += 1
    # the shaking bows step back while the tune sounds and close in again in its rests
    hop = 480                                                                # divides the loop, so that the curve closes
    on = np.zeros(c.n // hop)
    for a, d, _m, _tg in W.parse(p["lead"], 10):
        # further where they climb at the end of a section: there they arrive on the very note that the reed holds
        on[int(a * c.unit / hop):int((a + d) * c.unit / hop)] = 2.0 if a // 10 % 8 >= 6 else 1.0
    h = np.hanning(33)
    on = np.convolve(np.concatenate([on[-16:], on, on[:16]]), h / h.sum(), "valid")
    back = 10 ** (KILN_BOWS_BACK_DB / 20 * np.interp(np.arange(c.n) / hop, np.arange(len(on) + 1), np.append(on, on[0])))
    b.dry += bows.dry * back
    b.send += bows.send * back
    # low bows three against the limp: 3+3+2+2 under 2+3+2+3, and turned round in the middle section
    figs = ((0, 3, 6, 8), (0, 3, 8), (0, 1, 6, 8), (0, 3, 6))
    for bar in range(p["bars"]):
        root = W.midi(W.CHORDS[p["harmony"][bar]][0]) + 12
        for k, u in enumerate((0, 2, 5, 7) if bar // 8 == 2 else figs[bar % 4]):
            d = 0.38 if k == 0 else 0.22
            x = I.bowed_line(r, [(0, d, hz(root), 1.0, False)], bright=1.6, press=2.4, vib=0)
            t = tarr(len(x))
            x = x * np.clip(t / 0.010, 0, 1) * np.exp(-np.maximum(t - 0.05, 0) / (d * 0.45))
            x /= max(np.max(np.abs(x)), 1e-9)
            b.put(x, human(r, limp(c, bar, u), 3), 0.34 if k == 0 else 0.26, 0.12 - 0.1 * k, rev=0.2)
        blows = [i + k for i, ch in enumerate(KILN_GROOVES.get(KILN_FORM[bar], {}).get("H", "")) if ch == "x" for k in (0, 1)]
        for s in range(20):                                                    # small coal in a sieve
            acc = 1.0 if s in (0, 4, 10, 14) else 0.42 + 0.14 * (s % 2 == 0)
            acc *= 1.0 + (0.4 * s / 20 if bar % 8 >= 6 else 0)
            acc *= 0.7 if s in blows else 1.0                                  # leaves room for the ring of the hammer that falls here
            b.put(I.shaker(r, acc * r.uniform(0.8, 1.15), 0.06, 1500, 5200), human(r, limp(c, bar, s * 0.5), 4), 0.17, -0.45 if s % 2 else -0.2, rev=0.12)
    return b.mixdown(p["room"], 0.6), dict(low_db=-3.0, bells=[(3300, -4.0, 0.7), (760, 1.5, 0.9)])


def kiln_lead():
    p, r = W.KILN, rng("kiln_lead")
    c = Clock(p)
    b = Bus(c.n, True, r)
    for pos, x in sing(r, I.reed_line, W.parse(p["lead"], 10), c, shape=0.20, base=0.76, longest=5.0):
        b.put(x, human(r, pos + ns(0.008), 6), 0.5, -0.1, rev=0.38)
    # a hand on the fader: the soft low notes come up two thirds of the way to the high ones, and the tune's return in the last section stands higher
    hop = 480
    p2 = np.maximum((b.dry ** 2).sum(axis=0).reshape(-1, hop).mean(axis=1), 1e-9)
    h = np.hanning(103)                                                      # about a second
    wrap = lambda q: np.convolve(np.concatenate([q[-51:], q, q[:51]]), h / h.sum(), "valid")  # noqa: E731
    on = p2 > 0.03 * np.median(p2)
    lvl = 10 * np.log10(wrap(p2 * on) / np.maximum(wrap(on * 1.0), 1e-3) + 1e-9)
    ride = wrap(np.clip(-0.65 * (lvl - np.median(lvl[on])), -2.0, 4.5) * on)
    ride += KILN_RETURN_DB * np.interp(np.arange(len(ride)) * hop, [c.at(32) - ns(0.4), c.at(32) - ns(0.1), c.n - ns(0.3), c.n], [0, 1, 1, 0])
    gain = 10 ** (np.interp(np.arange(c.n) / hop, np.arange(len(ride) + 1), np.append(ride, ride[0])) / 20)
    b.dry *= gain
    b.send *= gain
    for a, d, m, _tg in W.parse(p["lead"], 10):                              # there the metal tongues say it with the reed, an octave up
        if a >= 320 and d >= 2:
            b.put(I.tongue(r, hz(m + 12), 0.85, 0.8 + 0.30 * d, 0.45), human(r, limp(c, int(a // 10), a % 10) + ns(0.014), 5), 0.13, 0.35, rev=0.5)
    return b.mixdown(p["room"], 0.9), dict(low_db=-6.0, low_hz=260, bells=[(3300, -3.0, 0.7)])


def kiln_alt():
    p, r = W.KILN, rng("kiln_alt")
    c = Clock(p)
    b = Bus(c.n, True, r)
    notes = W.parse(p["alt"], 10)
    for i, (a, d, m, _tg) in enumerate(notes):
        bar, u = int(a // 10), a % 10
        pair = d <= 0.5                                                      # down and up of the plectrum
        up = pair and i > 0 and notes[i - 1][1] <= 0.5
        v = float(np.clip((0.92 if u in (0, 2, 5, 7) else 0.70) * (0.82 if up else 1.0) + 0.05 * r.normal(), 0.4, 1.05))
        x = I.string(r, hz(m), v, ring=min(1.7, 0.55 + 0.45 * d), high=0.55 if not up else 0.4, pos=0.10 if not up else 0.16, touch=0.0004,
                     noise=0.7, course=2, spread=1.4, body_kind="skin", take=i % 5)
        if d >= 2 and r.random() < 0.5:
            x = I.slide_in(x, -100 if r.random() < 0.4 else 100, 0.06)
        elif d >= 2:
            x = I.shake(x, 16, 5.2)
        pos = human(r, limp(c, bar, u), 5)
        b.put(x, pos, 0.42, 0.26, rev=0.26)
        if d >= 2:                                                           # a tongue an octave up says the same, a shade late
            b.put(I.tongue(r, hz(m + 12), 0.8, 0.9 + 0.35 * d, 0.45), pos + ns(0.011), 0.105, 0.42, rev=0.5)
    return b.mixdown(p["room"], 0.8), dict(low_db=-3.0, bells=[(1500, 2.0, 1.0), (300, -2.0, 0.6)])


# ---------------------------------------------------------------------------
# IV. title and menus
# ---------------------------------------------------------------------------


def theme_bed():
    p, r = W.THEME, rng("theme_bed")
    c = Clock(p)
    b = Bus(c.n, True, r)
    pads(b, r, p, c, 2, 0.17, 0.5, 0.6, press=0.5)
    shapes = ((0, 7, 12, 14, 19, 14, 12, 7), (0, 7, 12, 16, 19, 16, 12, 7), (0, 12, 7, 14, 12, 19, 14, 7))
    for bar in range(p["bars"]):
        chord = p["harmony"][bar]
        root = W.midi(W.CHORDS[chord][0]) + (12 if W.midi(W.CHORDS[chord][0]) < 40 else 0)
        third = {"Em": 3, "Asus": 5}.get(chord, 4)
        shape = shapes[(0, 1, 2, 1)[bar % 4]]
        for s, off in enumerate(shape):
            if (bar % 4 == 3 and s in (3, 5, 7)) or (s and r.random() < 0.10):
                continue
            off = 12 + third if off == 16 else off
            x = I.string(r, hz(root + off), 0.72 if s == 0 else 0.5 + 0.08 * r.random(), ring=2.6, high=0.9, pos=0.18, touch=0.0008,
                         body_kind="zither", take=(s + bar) % 3)
            b.put(x, human(r, c.at(bar, s * 0.5), 10), 0.26, -0.35 + 0.1 * s, rev=0.45)
        if bar % 2 == 0:
            nm = W.midi(W.CHORDS[chord][1][1 + (bar // 2) % 2]) + 12
            b.put(I.bowl(r, hz(nm), 0.8, 4.0, 0.2), c.at(bar, 2 if bar % 4 else 0), 0.085, 0.5 if bar % 4 else -0.45, rev=0.8)
        if bar % 4 == 0:
            b.put(I.drum(r, 88, "doum", 0.55), c.at(bar), 0.20, 0.0, rev=0.6)
            b.put(I.drum(r, 88, "doum", 0.35), c.at(bar, 0.75), 0.15, 0.0, rev=0.6)
    deep_roots(b, r, p, c, 0.80)
    return b.mixdown(p["room"], 0.9), dict(low_db=5.0, bells=[(260, -4.0, 0.7), (2200, 2.0, 0.9)])


def theme_lead():
    p, r = W.THEME, rng("theme_lead")
    c = Clock(p)
    b = Bus(c.n, True, r)
    for pos, x in sing(r, I.flute_line, W.parse(p["lead"], 4), c, base=0.66, shape=0.2, air=1.1, dark=0.15):
        b.put(x, human(r, pos, 8), 0.5, 0.08, rev=0.5)
    # a second pipe answers from across the hall, a third below, only at the ends of phrases
    for bar, u, nm, d in ((1, 3, "A4", 0.9), (3, 3, "C5", 0.9), (7, 3, "F#4", 1.0), (9, 3, "G4", 0.9), (13, 3, "G4", 0.9), (15, 2.6, "B4", 1.2)):
        x = I.flute_line(r, [(0, d, hz(nm), 0.55, False)], air=1.0, dark=0.35)
        b.put(x, c.at(bar, u), 0.22, -0.5, rev=0.8)
    return b.mixdown(p["room"], 0.95), dict(low_db=-6.0, low_hz=240, bells=[(2600, -1.5, 0.8)])


# ---------------------------------------------------------------------------
# V. the ending
# ---------------------------------------------------------------------------


def ending():
    p, r = W.ENDING, rng("ending")
    c = Clock(p)
    n = c.n + ns(p["tail_s"])
    b = Bus(n, False, r)
    lead = W.parse(p["lead"], 4)
    part = lambda a, z: [x for x in lead if a * 4 <= x[0] < z * 4]  # noqa: E731
    shift = lambda ln, o: [(a, d, m + o, t) for a, d, m, t in ln]  # noqa: E731
    pads(b, r, p, c, 1, 0.15, 0.6, 0.55, press=0.6)
    for bar in range(16):                                            # drone and arpeggio, thicker by the phrase
        root = W.midi(W.CHORDS[p["harmony"][bar]][0])
        root += 12 if root < 38 else 0
        offs = (0, None, 7, None, 12, None, 7, None) if bar < 4 else (0, 7, 12, 14, 12, 7, 12, 7) if bar < 15 else (0, 7, 12, 19)
        for s, off in enumerate(offs):
            if off is None:
                continue
            x = I.string(r, hz(root + off), 0.75 if s == 0 else 0.52, ring=2.2, high=0.8, pos=0.18, touch=0.0008, take=(s + bar) % 3)
            b.put(x, human(r, c.at(bar, s * 0.5), 7), 0.20, -0.4 + 0.1 * s, rev=0.35)
    pick_line(b, r, part(0, 4), c, 0.42, 0.25, 0.4)                  # zither alone
    for pos, x in sing(r, I.flute_line, part(4, 8), c, base=0.7):     # then the flute
        b.put(x, pos, 0.42, -0.15, rev=0.45)
    for pos, x in sing(r, I.bowed_line, shift(part(8, 12), -12), c, bright=1.1, vib=14):      # the viol
        b.put(x, pos, 0.40, 0.2, rev=0.35)
    for grp, g in ((part(8, 12), 0.18), (part(12, 16), 0.26)):       # struck strings over it
        for i, (a, d, m, _t) in enumerate(grp):
            x = I.string(r, hz(m), 0.8, ring=2.2, high=1.1, pos=0.17, touch=0.0004, course=3, spread=0.8, body_kind="dulcimer", take=i % 3)
            b.put(x, human(r, int(a * c.unit), 5), g, -0.3, rev=0.35)
    for pos, x in sing(r, I.flute_line, part(12, 16), c, base=0.8):   # and all of them
        b.put(x, pos, 0.40, -0.1, rev=0.45)
    for pos, x in sing(r, I.bowed_line, shift(part(12, 16), -12), c, bright=1.2, vib=14):
        b.put(x, pos, 0.30, 0.3, rev=0.4)
    for bar in range(4, 16):                                         # drums walk in with the flute
        v = 0.55 + 0.03 * (bar - 4)
        for u, kind, f, g in ((0, "doum", 104, 0.40), (2.5, "doum", 104, 0.26), (1.0, "ka", 180, 0.12), (3.0, "tek", 186, 0.14)):
            if bar == 15 and u > 0:
                continue
            b.put(I.drum(r, f, kind, v), human(r, c.at(bar, u)), g, 0.0 if kind == "doum" else 0.3, rev=0.3)
        if bar >= 8 and bar < 15:
            for s in (1.5, 2.0, 3.5, 3.75):
                b.put(I.drum(r, 150 if s != 2.0 else 128, "slap" if s != 2.0 else "tom", v), human(r, c.at(bar, s)), 0.16, -0.25, rev=0.3)
            b.put(I.drum(r, 82, "barrel", v), c.at(bar), 0.32, 0.0, rev=0.3)
    deep_roots(b, r, p, c, 0.45)
    b.put(I.gong_swell(r, 147, c.bar / SR, 0.9), c.at(14), 0.20, 0.0, rev=0.4)
    for k, nm in enumerate(("D3", "A3", "D4", "E4", "A4", "D5")):     # the last chord, spread by hand
        b.put(I.string(r, hz(nm), 0.9, ring=4.5, high=0.6, pos=0.16, touch=0.0012, take=k % 3), c.at(15) + ns(0.028 * k), 0.24, -0.5 + 0.2 * k, rev=0.5)
    b.put(I.gong(r, 147, 1.0, 4.0), c.at(15), 0.24, 0.0, rev=0.5)
    b.put(I.drum(r, 80, "barrel", 1.0), c.at(15), 0.5, 0.0, rev=0.5)
    for k, nm in enumerate(("A4", "D5", "E5", "C5", "D5")):           # and the cell once more, on bowls, leaving
        b.put(I.bowl(r, hz(nm) * 2, 0.6 - 0.05 * k, 3.5, 0.35), c.at(15, 3.2) + ns(0.0) + ns((0, 0.4, 1.35, 1.75, 2.7)[k]), 0.07, -0.4 + 0.2 * k, rev=0.9)
    x = b.mixdown(p["room"], 0.8)
    t = tarr(n)
    x = x * np.clip((n / SR - t) / 2.2, 0, 1) ** 1.2
    return comp(x, -16, 1.8, 0.015, 0.2, loop=False), dict(low_db=-1.5, bells=[(260, -2.0, 0.6), (3000, 0.8, 0.9)])


# ---------------------------------------------------------------------------
# VI. stingers: one gesture each, over by two seconds, on tones every set contains (D E G A C)
# ---------------------------------------------------------------------------


def shut(x, start, end):
    """Untouched to `start`, gone by `end`: a round or a card comes next."""
    t = np.arange(x.shape[1]) / SR
    u = np.clip((t - start) / (end - start), 0, 1)
    return x * 10 ** (-30 * u / 20) * (0.5 + 0.5 * np.cos(np.pi * u))


class Stinger:
    def __init__(self, name, dur, hold, room="court"):
        self.r, self.dur, self.hold, self.room = rng(name), dur, hold, room
        self.b = Bus(ns(dur), False, self.r)

    def pluck(self, t, nm, v=0.9, g=0.40, pan=0.0, ring=1.6, course=1, rev=0.3, slide=0):
        x = I.string(self.r, hz(nm), v, ring=ring, high=1.0, pos=0.15, touch=0.0005, course=course, spread=0.8,
                     body_kind="dulcimer" if course > 1 else "zither")
        self.b.put(I.slide_in(x, slide, 0.07) if slide else x, ns(t), g, pan, rev=rev)

    def drum(self, t, f, kind, v=1.0, g=0.5, pan=0.0, rev=0.25):
        self.b.put(I.drum(self.r, f, kind, v), ns(t), g, pan, rev=rev)

    def bow(self, t, notes, g=0.3, pan=0.0, rev=0.3, **kw):
        ev = [(a, d, hz(nm), v, s) for a, d, nm, v, s in notes]
        self.b.put(level(I.bowed_line(self.r, ev, **kw), ev, 0.6), ns(t), g, pan, rev=rev)

    def pipe(self, t, notes, g=0.35, pan=0.0, rev=0.35, **kw):
        ev = [(a, d, hz(nm), v, s) for a, d, nm, v, s in notes]
        self.b.put(level(I.flute_line(self.r, ev, **kw), ev, 0.6), ns(t), g, pan, rev=rev)

    def bowl(self, t, nm, v=0.9, g=0.2, pan=0.0, ring=2.0, hard=0.4, rev=0.5, **kw):
        self.b.put(I.bowl(self.r, hz(nm), v, ring, hard, **kw), ns(t), g, pan, rev=rev)

    def gong(self, t, f, v=1.0, g=0.3, ring=1.6, rev=0.35):
        self.b.put(I.gong(self.r, f, v, ring), ns(t), g, 0.0, rev=rev)

    def done(self):
        x = self.b.mixdown(self.room, 0.6)
        return shut(x, self.hold, self.dur - 0.02), dict(low_db=-2.0, bells=[(1900, 1.5, 1.1)], loop=False)


def st_round_start():
    s = Stinger("round_start", 1.7, 0.85)
    s.drum(0, 176, "tek", 0.8, 0.3, 0.25)
    s.drum(0.14, 176, "tek", 0.9, 0.3, -0.25)
    s.drum(0.30, 84, "barrel", 1.1, 0.75)
    s.b.put(I.clapper(s.r, 980, 1.0), ns(0.30), 0.35, 0.3, rev=0.3)
    s.pluck(0.02, "A3", 0.8, 0.40, -0.2)
    s.pluck(0.30, "D4", 1.0, 0.5, 0.1, course=2)
    s.pluck(0.305, "A4", 0.9, 0.3, 0.25, course=2)
    return s.done()


def st_knockout():
    s = Stinger("knockout", 1.9, 1.0)
    s.drum(0, 72, "barrel", 1.2, 0.9)
    s.drum(0.004, 128, "slap", 1.1, 0.5, 0.15)
    s.gong(0.0, 98, 1.0, 0.5, 1.8)
    s.bow(0.02, [(0, 1.1, "D3", 1.0, False)], 0.32, -0.2, bright=1.5, press=2)
    s.bow(0.02, [(0, 1.1, "A2", 1.0, False)], 0.30, 0.2, bright=1.4, press=2)
    s.drum(0.42, 84, "barrel", 0.55, 0.45)
    x, e = s.done()
    return x, {**e, "bells": [(400, -6.0, 0.35), (2200, 4.0, 1.1)]}


def st_victory():
    s = Stinger("victory", 2.4, 1.45)
    for k, (t, nm) in enumerate(((0, "A4"), (0.10, "D5"), (0.38, "E5"), (0.48, "G5"))):
        s.pluck(t, nm, 0.95, 0.36, -0.3 + 0.2 * k, course=3)
    s.pluck(0.76, "A5", 1.0, 0.34, 0.1, course=3)
    s.pipe(0, [(0, 0.10, "A4", 0.8, False), (0.10, 0.28, "D5", 0.95, True), (0.38, 0.10, "E5", 0.85, True), (0.48, 0.28, "G5", 0.95, True),
               (0.76, 0.85, "A5", 1.0, True)], 0.36, -0.1)
    s.drum(0, 104, "doum", 0.9, 0.5)
    s.drum(0.38, 184, "tek", 0.8, 0.25, 0.3)
    s.drum(0.76, 84, "barrel", 1.1, 0.7)
    s.gong(0.76, 147, 0.9, 0.22, 1.4)
    for nm, pan in (("D3", -0.4), ("A3", 0.4)):
        s.bow(0.74, [(0, 1.1, nm, 0.9, False)], 0.2, pan)
    return s.done()


def st_defeat():
    s = Stinger("defeat", 2.4, 1.5)
    s.drum(0, 76, "barrel", 1.0, 0.7)
    s.drum(0.62, 76, "barrel", 0.55, 0.45)
    s.bow(0.02, [(0, 0.16, "E4", 0.9, False), (0.16, 0.46, "C4", 0.9, True), (0.62, 0.16, "D4", 0.75, True), (0.78, 0.85, "A3", 0.8, True)], 0.42, -0.1, bright=0.8, vib=8)
    s.bow(0.02, [(0, 0.62, "A2", 0.9, False), (0.62, 1.0, "D3", 0.75, True)], 0.26, 0.25, bright=0.7)
    s.pluck(0.02, "A3", 0.7, 0.26, 0.2)
    s.pluck(0.78, "D3", 0.7, 0.36, -0.2)
    s.bowl(0.78, "A4", 0.6, 0.10, 0.4, 1.6, 0.2)
    return s.done()


def st_medal():
    s = Stinger("medal", 2.0, 1.2, "hall")
    for k, (t, nm) in enumerate(((0, "D5"), (0.09, "A5"), (0.18, "D6"), (0.36, "E6"))):
        s.bowl(t, nm, 0.95, 0.24 - 0.02 * k, -0.45 + 0.3 * k, 1.8, 0.75)
        s.pluck(t, nm if k < 2 else nm[0] + "5", 0.9, 0.26, 0.3 - 0.2 * k, course=2)
    s.drum(0, 104, "doum", 0.8, 0.42)
    s.drum(0.36, 98, "doum", 0.9, 0.5)
    return s.done()


def st_chapter():
    s = Stinger("chapter", 2.3, 1.5, "hall")
    s.drum(0, 80, "barrel", 1.1, 0.7)
    s.gong(0, 110, 1.0, 0.30, 2.0)
    s.pipe(0.06, [(0, 0.17, "A4", 0.8, False), (0.17, 0.48, "D5", 0.95, True), (0.65, 0.17, "E5", 0.85, True), (0.82, 1.0, "C5", 0.9, True)], 0.34, -0.15)
    for t, nm in ((0.06, "A4"), (0.23, "D5"), (0.71, "E5"), (0.88, "C5")):
        s.pluck(t, nm, 0.9, 0.28, 0.25, course=3)
    for nm, pan in (("D3", -0.45), ("A3", 0.45), ("G3", 0.0)):
        s.bow(0.05, [(0, 1.7, nm, 0.85, False)], 0.19, pan)
    s.drum(0.88, 98, "doum", 0.9, 0.5)
    return s.done()


def st_technique():
    s = Stinger("technique", 2.1, 1.3, "hall")
    for k, nm in enumerate(("D4", "A4", "C5", "D5", "E5", "A5")):
        s.pluck(0.045 * k, nm, 0.85, 0.27, -0.5 + 0.2 * k)
    s.pipe(0.26, [(0, 0.09, "D5", 0.7, False), (0.09, 0.95, "E5", 0.95, True)], 0.34, 0.0, air=1.3)
    s.bowl(0.35, "A5", 0.8, 0.16, 0.4, 2.0, 0.5)
    s.bowl(0.35, "E5", 0.8, 0.14, -0.4, 2.0, 0.5)
    s.drum(0.35, 104, "doum", 0.9, 0.5)
    return s.done()


def st_rival_earth():
    s = Stinger("rival_earth", 2.1, 1.3)
    for t, v in ((0, 1.1), (0.14, 0.8), (0.56, 1.0), (0.70, 0.9)):       # the cell as four blows
        s.drum(t, 76, "barrel", v, 0.75)
        s.b.put(I.stones(s.r, 760, v), ns(t), 0.34, 0.3, rev=0.4)
    s.pluck(0.0, "D3", 1.0, 0.45, -0.2, course=2)
    s.pluck(0.70, "D3", 1.0, 0.5, -0.2, course=2)
    s.pluck(0.70, "A3", 0.9, 0.3, 0.2, course=2)
    return s.done()


def st_rival_water():
    s = Stinger("rival_water", 2.1, 1.35, "cistern")
    for k, (t, nm) in enumerate(((0, "A5"), (0.12, "D6"), (0.24, "C6"), (0.40, "A5"), (0.60, "G5"))):
        s.bowl(t, nm, 0.9 - 0.07 * k, 0.20, -0.5 + 0.25 * k, 1.8, 0.45, bend=60)
    for k, nm in enumerate(("D5", "C5", "A4", "G4", "E4", "D4")):
        s.pluck(0.03 + 0.075 * k, nm, 0.75, 0.26, 0.5 - 0.18 * k, course=2)
    s.pipe(0.55, [(0, 0.12, "E4", 0.7, False), (0.12, 0.9, "D4", 0.9, True)], 0.34, 0.1, dark=0.8)
    s.drum(0.55, 92, "barrel", 0.8, 0.45)
    return s.done()


def st_rival_fire():
    s = Stinger("rival_fire", 1.9, 1.15)
    for t, nm, v in ((0, "A3", 0.9), (0.09, "A3", 0.8), (0.18, "A3", 0.9), (0.27, "D4", 1.0), (0.45, "E4", 1.0), (0.54, "E4", 0.9), (0.63, "G4", 1.1)):
        x = I.bowed_line(s.r, [(0, 0.13 if t < 0.6 else 0.7, hz(nm), v, False)], bright=1.9, press=3.0, vib=9)
        x = x * np.clip(tarr(len(x)) / 0.006, 0, 1)
        s.b.put(x / np.max(np.abs(x)), ns(t), 0.40, -0.15, rev=0.25)
        s.b.put(I.bowed_line(s.r, [(0, 0.12 if t < 0.6 else 0.7, hz(nm) / 1.5, v, False)], bright=1.6, press=2.5, vib=0) * 0.6, ns(t), 0.3, 0.2, rev=0.25)
    for k, t in enumerate((0, 0.09, 0.18, 0.27, 0.45, 0.54, 0.63)):
        s.drum(t, 150 if k not in (3, 6) else 118, "slap" if k not in (3, 6) else "doum", 0.8 + 0.05 * k, 0.36, 0.25 * (-1) ** k)
    s.b.put(I.shaker(s.r, 1.0, 0.5), ns(0.63), 0.5, 0.0, rev=0.3)
    x, e = s.done()
    return x, {**e, "bells": [(2600, 7.0, 1.1), (240, -3.0, 0.6)]}


def st_rival_air():
    s = Stinger("rival_air", 2.1, 1.35, "hall")
    s.pipe(0, [(0, 0.12, "D5", 0.8, False), (0.12, 0.10, "E5", 0.8, True), (0.22, 0.10, "G5", 0.85, True), (0.32, 0.42, "A5", 1.0, True),
               (0.74, 0.12, "G5", 0.8, True), (0.86, 0.75, "E5", 0.9, True)], 0.42, 0.1, air=1.8)
    s.pipe(0.36, [(0, 0.35, "D5", 0.6, False), (0.40, 0.75, "A4", 0.65, True)], 0.22, -0.5, air=1.6)
    for k, t in enumerate((0.0, 0.32, 0.86)):
        s.b.put(I.shaker(s.r, 0.8, 0.16, 2200, 7000), ns(t), 0.45, -0.4 + 0.4 * k, rev=0.4)
    s.drum(0.32, 196, "ka", 0.9, 0.3, -0.2)
    s.drum(0.86, 112, "doum", 0.7, 0.34)
    return s.done()


# ---------------------------------------------------------------------------
# tables
# ---------------------------------------------------------------------------

# integrated loudness of each stem; the sum is then moved to SET_LUFS
STEMS = {
    "court": {"bed": (court_bed, -26.0), "pulse": (court_pulse, -23.0), "drums": (court_drums, -20.0), "tension": (court_tension, -22.5),
              "lead": (court_lead, -22.0), "alt": (court_alt, -23.0)},
    "cistern": {"bed": (cistern_bed, -26.0), "pulse": (cistern_pulse, -23.0), "drums": (cistern_drums, -20.0),
                "tension": (cistern_tension, -22.5), "lead": (cistern_lead, -22.5), "alt": (cistern_alt, -22.5)},
    "kiln": {"bed": (kiln_bed, -26.0), "pulse": (kiln_pulse, -23.0), "drums": (kiln_drums, -20.0), "tension": (kiln_tension, -22.5),
             "lead": (kiln_lead, -19.3), "alt": (kiln_alt, -21.4)},
    "theme": {"bed": (theme_bed, -21.5), "lead": (theme_lead, -20.0)},
}
SET_LUFS = -16.0
FULL = {"court": {"bed": 0.72, "alt": 0.0}, "cistern": {"bed": 0.72, "alt": 0.0}, "kiln": {"bed": 0.72, "alt": 0.0}, "theme": {}}      # what sounds when everything is up
SONGS = {"ending": (ending, -16.0)}
STINGERS = {"round_start": (st_round_start, -17.0), "knockout": (st_knockout, -16.0), "victory": (st_victory, -16.0),
            "defeat": (st_defeat, -17.5), "medal": (st_medal, -17.0), "chapter": (st_chapter, -16.0), "technique": (st_technique, -17.0),
            "rival_earth": (st_rival_earth, -16.5), "rival_water": (st_rival_water, -17.0), "rival_fire": (st_rival_fire, -16.5),
            "rival_air": (st_rival_air, -17.0)}
# Vorbis quality; a negative number is a bit rate in kbit/s, for stems of steady noise that quality 0 spends too much on
QUALITY = {"bed": -56, "pulse": 0.0, "drums": 1.0, "tension": -56, "lead": 0.0, "alt": 0.0, "song": 3.0, "theme": 2.0, "sting": 3.5}


def encode(x: np.ndarray, path: Path, q: float):
    how = ["-q:a", str(q)] if q >= 0 else ["-b:a", f"{-q:g}k"]
    raw = np.ascontiguousarray(x.T).astype("<f4").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(x.shape[0]), "-i", "-",
                    "-map_metadata", "-1", "-c:a", "libvorbis", *how, "-flags:a", "+bitexact",
                    "-fflags", "+bitexact", str(path)], input=raw, check=True)


def write_wav(x: np.ndarray, path: Path):
    q = np.clip(np.round(np.atleast_2d(x).T * 32767), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(q.shape[1])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(q.tobytes())


def render_job(job):
    """One stem, song or stinger, equalised and levelled on its own. Runs in a worker."""
    kind, name = job
    if kind == "stem":
        st, role = name
        x, e = STEMS[st][role][0]()
        # nothing worth hearing lies under 60 Hz: only drums and roots may go near it
        return job, master(eq(x, **e), STEMS[st][role][1], True, -4.0, 42.0 if role in ("drums", "pulse", "bed") else 80.0)
    fn, loud = (SONGS if kind == "song" else STINGERS)[name]
    x, e = fn()
    e.setdefault("loop", False)
    return job, master(eq(x, **e), loud, False, -2.0)


def describe(x, loop, kind, path):
    return {"kind": kind, "loop": loop, "samples": int(x.shape[1]), "channels": int(x.shape[0]),
            "peak_db": round(M.true_peak(x), 2), "lufs": round(M.lufs(x), 2), "loudness_db": round(float(loudest(x.T, 0.1)), 2),
            "kib": round(path.stat().st_size / 1024)}


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Render the Fourfold score.")
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--only", nargs="*", help="names such as court_lead, ending, victory; a set name renders its stems")
    ap.add_argument("--wav", type=Path, help="also write uncompressed renders here")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--jobs", type=int, default=4)
    a = ap.parse_args(argv)
    facts = {k: W.check(k, p) for k, p in W.PIECES.items()}
    for k, v in facts.items():
        print(k, v)
    if a.check:
        return 0
    a.out.mkdir(parents=True, exist_ok=True)
    if a.wav:
        a.wav.mkdir(parents=True, exist_ok=True)
    want = lambda n, s="": not a.only or n in a.only or s in a.only  # noqa: E731
    # a set is levelled as a whole, so all its stems are rendered when one is asked for
    sets = [s for s in STEMS if any(want(f"{s}_{r}", s) for r in STEMS[s])]
    jobs = [("stem", (s, r)) for s in sets for r in STEMS[s]]
    jobs += [("song", n) for n in SONGS if want(n)] + [("stinger", n) for n in STINGERS if want(n)]
    done, began = {}, time.time()
    with mp.get_context("fork").Pool(a.jobs) as pool:
        for job, x in pool.imap_unordered(render_job, jobs, chunksize=1):
            done[job] = x
            print(f"  rendered {job[1]} {time.time() - began:.0f} s", flush=True)
    meta_path = a.out / "music.json"
    meta = json.loads(meta_path.read_text()) if meta_path.exists() else {}
    files = meta.get("files", {})
    set_info = meta.get("sets", {})
    for s in sets:
        p = W.PIECES[s]
        stems = {r: done[("stem", (s, r))] for r in STEMS[s]}
        g = {r: FULL[s].get(r, 1.0) for r in stems}
        move = 10 ** ((SET_LUFS - M.lufs(sum(g[r] * stems[r] for r in stems))) / 20)
        stems = {r: ceiling(x * move, -4.5 if r == "drums" else -5.5) for r, x in stems.items()}
        full = sum(g[r] * stems[r] for r in stems)
        other = full if "alt" not in stems else full - stems["lead"] + stems["alt"]
        ride = peak_ride([full, other], -1.6)          # the same few dips on every stem, so that they still belong together
        stems = {r: x * ride for r, x in stems.items()}
        full = full * ride
        for r, x in stems.items():
            nm = f"{s}_{r}"
            encode(x, a.out / f"{nm}.ogg", QUALITY["theme"] if s == "theme" else QUALITY[r])
            if a.wav:
                write_wav(x, a.wav / f"{nm}.wav")
            files[nm] = describe(x, True, "stem", a.out / f"{nm}.ogg")
        c = Clock(p)
        set_info[s] = {"bpm": p["bpm"], "beats_per_bar": p["beats_per_bar"], "bars": p["bars"], "section_bars": p["section_bars"],
                       "loop_samples": c.n, "stems": list(stems), "full_lufs": round(M.lufs(full), 2),
                       "full_true_peak_db": round(M.true_peak(full), 2), "full_mix_loudness_db": round(float(loudest(full.T, 0.1)), 2),
                       "cell_count": facts[s]["lead"]["cell"]}
        print(s, set_info[s], f"{sum(files[f'{s}_{r}']['kib'] for r in stems) / 1024:.2f} MiB")
    for (kind, n), x in done.items():
        if kind == "stem":
            continue
        encode(x, a.out / f"{n}.ogg", QUALITY["song" if kind == "song" else "sting"])
        if a.wav:
            write_wav(x, a.wav / f"{n}.wav")
        files[n] = describe(x, False, kind, a.out / f"{n}.ogg")
        print(f"{n:14s}", files[n])
    known = {f"{s}_{r}" for s in STEMS for r in STEMS[s]} | set(SONGS) | set(STINGERS)
    meta = {"sample_rate": SR, "sets": {k: set_info[k] for k in STEMS if k in set_info}, "songs": list(SONGS), "stingers": list(STINGERS),
            "files": {k: files[k] for k in sorted(files) if k in known}}
    meta_path.write_text(json.dumps(meta, indent=1) + "\n")
    print(f"total {sum(p.stat().st_size for p in a.out.glob('*.ogg')) / 1024 / 1024:.2f} MiB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
