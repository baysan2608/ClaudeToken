#!/usr/bin/env python3
"""Listens to the score with meters, because its author cannot: loudness, true peak, balance against a target curve, width,
mono and phone-speaker behaviour, pulse, seams, how often anything repeats, and a sheet of pictures per set.

    python3 tools/audio/analyze_music.py [--wav DIR] [--sheet DIR] [set|name ...]

Reads the shipped .ogg files, or uncompressed renders from --wav (synth_music.py --wav DIR). Exit code 1 if a limit fails.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import signal

sys.path.insert(0, str(Path(__file__).resolve().parent))
import meters as M  # noqa: E402
import score as W  # noqa: E402

SR = 44100
MUSIC = Path(__file__).resolve().parents[2] / "game" / "assets" / "audio" / "music"
# what plays together in each state (music_sets.gd has the same weights)
MIXES = {"full": {"bed": 0.72, "pulse": 1, "drums": 1, "tension": 1, "lead": 1},
         "full_alt": {"bed": 0.72, "pulse": 1, "drums": 1, "tension": 1, "alt": 1},
         "fight": {"bed": 0.9, "pulse": 1, "drums": 0.8, "lead": 1}, "calm": {"bed": 1, "pulse": 0.5, "alt": 0.8}}


def load(path: Path) -> np.ndarray:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").reshape(-1, 2).T.astype(np.float64)


def seam(x) -> float:
    """Step across the loop point against the steps a normal moment of this file makes (1 = the median of the loudest)."""
    d = np.abs(np.diff(x, axis=1)).max(axis=0)
    return float(np.abs(x[:, 0] - x[:, -1]).max() / max(np.percentile(d, 99.5), 1e-9))


def spectro(x, w=1500, h=300, fmin=40.0, fmax=16000.0, lo=-95.0, hi=-25.0):
    n = 4096
    hop = max(x.shape[-1] // w, 1)
    m = np.atleast_2d(x).mean(axis=0)
    f, _, s = signal.stft(m, SR, nperseg=n, noverlap=n - hop if hop < n else 0)
    db = 20 * np.log10(np.abs(s) + 1e-9)
    rows = np.geomspace(fmax, fmin, h)
    idx = np.clip(np.searchsorted(f, rows), 0, len(f) - 1)
    v = np.clip((db[idx][:, :w] - lo) / (hi - lo), 0, 1)
    stops = np.array([[8, 10, 24], [52, 32, 104], [178, 60, 76], [246, 164, 64], [255, 250, 214]], float)
    p = v * 4
    i = np.minimum(p.astype(int), 3)
    fr = (p - i)[..., None]
    return Image.fromarray((stops[i] * (1 - fr) + stops[i + 1] * fr).astype(np.uint8))


def curve(x, w=520, h=300):
    im = Image.new("RGB", (w, h), (18, 20, 26))
    d = ImageDraw.Draw(im)
    b, t = M.balance(x), M.target_curve()
    xs = lambda i: 20 + i * (w - 40) / (len(b) - 1)  # noqa: E731
    ys = lambda v: 20 + (10 - v) / 50 * (h - 40)  # noqa: E731
    for g in (0, -10, -20, -30):
        d.line([(20, ys(g)), (w - 20, ys(g))], fill=(50, 54, 64))
        d.text((2, ys(g) - 5), str(g), fill=(130, 134, 144))
    for i, c in enumerate(M.CENTRES):
        if i % 4 == 2:
            d.text((xs(i) - 8, h - 14), f"{c:.0f}", fill=(130, 134, 144))
    d.polygon([(xs(i), ys(v + 5)) for i, v in enumerate(t)] + [(xs(i), ys(t[i] - 5)) for i in range(len(t) - 1, -1, -1)], fill=(36, 48, 52))
    d.line([(xs(i), ys(v)) for i, v in enumerate(b)], fill=(250, 170, 80), width=2)
    return im


def sheet(rows, path):
    W_, H = 1500 + 520 + 10, 316
    im = Image.new("RGB", (W_, H * len(rows)), (0, 0, 0))
    d = ImageDraw.Draw(im)
    for k, (nm, x) in enumerate(rows):
        im.paste(spectro(x), (0, k * H + 14))
        im.paste(curve(x), (1510, k * H + 14))
        d.text((4, k * H + 1), nm, fill=(255, 255, 255))
        for hzv in (100, 1000, 10000):
            y = k * H + 14 + 300 * np.log(16000 / hzv) / np.log(16000 / 40)
            d.text((2, y - 6), str(hzv), fill=(255, 255, 255))
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path)


def report(nm, x, bpm=None, loop=False):
    m = (M.CENTRES >= 63) & (M.CENTRES <= 8200)
    off = (M.balance(x) - M.target_curve())[m]
    w = M.width(x)
    ph = M.phone(x)
    r = {"lufs": round(M.lufs(x), 1), "tp": round(M.true_peak(x), 1), "lra": round(M.loudness_range(x), 1),
         "curve_rms": round(float(np.sqrt(np.mean(off ** 2))), 1), "curve_worst": f"{off[np.argmax(np.abs(off))]:+.0f}@{M.CENTRES[m][np.argmax(np.abs(off))]:.0f}",
         **w, "phone_loss": round(M.lufs(np.vstack([ph, ph])) - M.lufs(x), 1)}
    if bpm:
        r["pulse_phone"] = round(M.pulse_clarity(x, bpm), 2)
    if loop:
        r["seam"] = round(seam(x), 2)
    print(f"{nm:20s}", " ".join(f"{k}={v}" for k, v in r.items()), flush=True)
    return r


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--wav", type=Path)
    ap.add_argument("--dir", type=Path, default=MUSIC)
    ap.add_argument("--sheet", type=Path)
    a = ap.parse_args()
    meta = json.loads((a.dir / "music.json").read_text())
    get = lambda n: load(a.wav / f"{n}.wav" if a.wav else a.dir / f"{n}.ogg")  # noqa: E731
    bad = []
    for s, info in meta["sets"].items():
        if a.names and s not in a.names:
            continue
        st = {r: get(f"{s}_{r}") for r in info["stems"]}
        n = {x.shape[1] for x in st.values()}
        if n != {info["loop_samples"]}:
            bad.append(f"{s}: stem lengths {n}")
        rows = []
        for r, x in st.items():
            q = report(f"  {s}_{r}", x, info["bpm"], True)
            rows.append((f"{s}_{r}", x))
            if q["seam"] > 1.5:
                bad.append(f"{s}_{r}: seam {q['seam']}")
        for mix, g in (MIXES if s != "theme" else {"full": {"bed": 1, "lead": 1}}).items():
            x = sum(g[r] * st[r] for r in g)
            q = report(f"{s}: {mix}", x, info["bpm"], True)
            rows.append((f"{s}: {mix}", x))
            if q["tp"] > -1.0 and mix == "full":
                bad.append(f"{s} {mix}: true peak {q['tp']}")
            if q["mono_loss_db"] < -2.0:
                bad.append(f"{s} {mix}: loses {q['mono_loss_db']} dB in mono")
            if mix.startswith("full") and (q["curve_rms"] > (5 if s != "theme" else 11) or (s != "theme" and q["pulse_phone"] < 1.6)):
                bad.append(f"{s} {mix}: balance {q['curve_rms']} dB off, pulse {q['pulse_phone']}")
        if a.sheet:
            sheet(rows, a.sheet / f"music_{s}.png")
    singles = [n for n in meta["songs"] + meta["stingers"] if not a.names or n in a.names or "stingers" in a.names]
    rows = []
    for n in singles:
        x = get(n)
        report(n, x)
        rows.append((n, x))
    if a.sheet and rows:
        sheet(rows, a.sheet / "music_singles.png")
    print("PASS" if not bad else "FAIL\n  " + "\n  ".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
