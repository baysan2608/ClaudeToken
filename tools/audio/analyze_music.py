#!/usr/bin/env python3
"""Listens to the score with meters, because its author cannot: loudness, true peak, balance against a target curve, width,
mono and phone-speaker behaviour, pulse, seams, how often anything repeats, and a sheet of pictures per set.

    python3 tools/audio/analyze_music.py [--wav DIR] [--sheet DIR] [set|name ...]
    python3 tools/audio/analyze_music.py --read [--wav DIR] [set ...]     # reads the written music back out of the sound, set by set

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


# ---------------------------------------------------------------------------
# reading the music back out of the sound
# ---------------------------------------------------------------------------


def peaks(x, count=24):
    """The strongest partials of a stretch of sound: [(Hz, amplitude)], amplitude relative to the strongest."""
    n = 1 << 16
    w = x.mean(axis=0) if x.ndim > 1 else x
    w = w[:n]
    mag = np.abs(np.fft.rfft(w * np.hanning(len(w)), n))
    f = np.fft.rfftfreq(n, 1 / SR)
    k = np.flatnonzero((mag[1:-1] > mag[:-2]) & (mag[1:-1] >= mag[2:])) + 1
    k = k[(f[k] > 60) & (f[k] < 5000)]
    k = k[np.argsort(-mag[k])]
    kept = []
    for i in k:
        if all(abs(np.log2(f[i] / f[j])) > 0.02 for j in kept):
            kept.append(i)
        if len(kept) == count:
            break
    return [(f[i], mag[i] / mag[kept[0]]) for i in kept] if kept else []


def roughness(pk) -> float:
    """Sensory dissonance of a set of partials (Plomp and Levelt's curve, summed over pairs, per unit of power)."""
    if len(pk) < 2:
        return 0.0
    f, a = np.array(pk).T
    lo, d = np.minimum(f[:, None], f), np.abs(f[:, None] - f)
    s = 0.24 / (0.0207 * lo + 18.96)
    r = np.minimum(a[:, None], a) * (np.exp(-3.51 * s * d) - np.exp(-5.75 * s * d))
    return float(np.triu(r, 1).sum() / a.sum())


def sung(x, p) -> dict:
    """Follows a one-voice stem note by note: how many written notes are the strongest pitch of their time, and how far off they are."""
    unit = SR * 60 * p["beats_per_bar"] / p["bpm"] / p["unit_per_bar"]
    m = x.mean(axis=0)
    good, octave, cents = 0, 0, []
    notes = W.parse(p[x_part(p)], p["unit_per_bar"])
    for a, d, nm, _t in notes:
        i, k = int(a * unit) + int(0.05 * SR), int(max(d * unit - 0.04 * SR, 0.08 * SR))
        seg = m[i:i + min(k, SR)]
        n = 1 << 17
        mag = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), n))
        # harmonic sum over the semitones of four octaves
        best = {}
        for q in range(45, 90):
            tot = 0.0
            for h in range(1, 6):
                c = W.hz(q) * h * n / SR
                tot += mag[int(c * 0.985):int(c * 1.015) + 2].max() / h ** 0.6
            best[q] = tot
        got = max(best, key=best.get)
        if got == nm:
            good += 1
            c = W.hz(nm) * n / SR
            lo = int(c * 0.97)
            cents.append(1200 * np.log2((lo + np.argmax(mag[lo:int(c * 1.03) + 1])) / c))
        octave += got != nm and (got - nm) % 12 == 0
    return {"notes": len(notes), "right": good, "an octave off": octave, "median_cents": round(float(np.median(cents)), 1), "spread_cents": round(float(np.std(cents)), 1)}


_part = "lead"


def x_part(_p):
    return _part


def onsets(x):
    """[(s, strength)] of the attacks of a stem."""
    hop = 128
    o = M.onset_strength(x, hop)
    base = signal.medfilt(o, 101)
    e = np.maximum(o - base, 0)
    k = np.flatnonzero((e[1:-1] > e[:-2]) & (e[1:-1] >= e[2:])) + 1
    k = k[e[k] > 0.12 * np.percentile(e[k], 98)]
    out = []
    for i in k:
        if out and (i - out[-1][0]) * hop / SR < 0.045:
            if e[i] > out[-1][1]:
                out[-1] = (i, e[i])
        else:
            out.append((i, e[i]))
    return [(i * hop / SR, float(v)) for i, v in out]


def read(s, info, st):
    """Pitch, harmony, metre, density and evenness of one set, from its rendered stems."""
    global _part
    p = W.PIECES[s]
    n = info["loop_samples"]
    bar = n / p["bars"]
    print(f"== {s}")
    for _part in ("lead", "alt"):
        print(f"  {_part}: ", sung(st[_part], p))
    pitched = st["bed"] * 0.72 + st["pulse"]
    full = pitched + st["drums"] + st["tension"] + st["lead"]
    row, inside = [], []
    for b in range(p["bars"]):
        i = int(b * bar)
        pk = peaks(pitched[:, i + int(0.04 * SR):i + int(bar)], 16)
        tones = {W.midi(t + "4") % 12 for t in W.CHORDS[p["harmony"][b]][2].split()}
        pw = np.array([a * a for _f, a in pk])
        ok = np.array([round(69 + 12 * np.log2(f / 440)) % 12 in tones for f, _a in pk])
        inside.append(float(pw[ok].sum() / pw.sum()))
        row.append([roughness(peaks((pitched + st[v])[:, i:i + int(bar)])) for v in ("lead", "alt")] + [roughness(peaks(full[:, i:i + int(bar)]))])
    row = np.array(row)
    print(f"  harmony: {100 * np.mean(inside):.0f}% of the power of bed and pulse on the written chord (worst bar {int(np.argmin(inside)) + 1}: {100 * min(inside):.0f}%)")
    print(f"  dissonance: under the lead {row[:, 0].mean():.3f} (worst bar {int(row[:, 0].argmax()) + 1} {p['harmony'][int(row[:, 0].argmax())]}: {row[:, 0].max():.3f}), under the alt {row[:, 1].mean():.3f} "
          f"(bar {int(row[:, 1].argmax()) + 1}: {row[:, 1].max():.3f}), everything {row[:, 2].mean():.3f} (bar {int(row[:, 2].argmax()) + 1}: {row[:, 2].max():.3f})")
    cells = 20 if p["unit_per_bar"] == 10 else 16 if p["unit_per_bar"] == 4 else 24
    for r in ("pulse", "drums"):
        on = onsets(st[r])
        grid = bar / SR / cells
        pos = np.array([t / grid for t, _v in on])
        near = np.round(pos)
        off = (pos - near) * grid * 1000
        v = np.array([q for _t, q in on])
        prof = np.zeros((p["bars"] // p["section_bars"], cells))
        for q, k in zip(v, near):
            k = int(k) % (cells * p["bars"])
            prof[k // cells // p["section_bars"], k % cells] += q
        prof /= p["section_bars"]
        top = prof.mean(axis=0)
        per_bar = np.bincount((near.astype(int) // cells) % p["bars"], minlength=p["bars"])
        same = [float(np.corrcoef(prof[i], prof[j])[0, 1]) for i in range(len(prof)) for j in range(i)]
        first = near % cells == 0
        print(f"  {r}: {len(on)} attacks, {per_bar.min()}..{per_bar.max()} a bar, {len(on) / (n / SR):.1f} a second; off the grid {np.median(off):+.0f} ms, spread {np.std(off):.1f} ms; "
              f"force on beat one varies {100 * np.std(v[first]) / np.mean(v[first]):.0f}%, overall {100 * np.std(v) / np.mean(v):.0f}%; sections alike {np.mean(same):.2f} (r)")
        for i in [None] + list(range(len(prof))):
            q = top if i is None else prof[i]
            print("     " + ("all " if i is None else f" {chr(65 + i)}  ") + "".join(" .:-=+*#%@"[min(int(9.99 * a / prof.max()), 9)] for a in q))
    flux = np.array([M.lufs(full[:, int(b * bar):int((b + 1) * bar)]) for b in range(p["bars"])])
    print("  loudness by section:", " ".join(f"{flux[i:i + p['section_bars']].mean():.1f}" for i in range(0, p["bars"], p["section_bars"])))


OVER_FIGHT = ("round_start", "knockout", "victory", "defeat", "technique", "rival_earth", "rival_water", "rival_fire", "rival_air")


def stingers_over(sets, get):
    """How much each stinger rubs against each score: roughness of the two together as the game plays them (the score 4 dB down for its
    headroom and 9 dB for the stinger) less that of the stinger alone, mean over all bars, and against the worst one."""
    print("stinger over score, added roughness (mean, worst bar)" + "".join(f"{s:>18s}" for s in sets))
    for nm in OVER_FIGHT:
        x = get(nm)
        i = int(0.35 * SR)
        x = x[:, i:i + int(1.2 * SR)]                               # from the end of the pick-up to the end of the held tone
        alone = roughness(peaks(x))
        line = f"  {nm:51s}"
        for s, st in sets.items():
            y = sum(g * st[r] for r, g in {"bed": 0.9, "pulse": 1.0, "lead": 0.8}.items()) * 10 ** (-13 / 20)
            bar = y.shape[1] / W.PIECES[s]["bars"]
            q = [roughness(peaks(x + y[:, int(b * bar):int(b * bar) + x.shape[1]])) - alone for b in range(W.PIECES[s]["bars"] - 1)]
            line += f"    {np.mean(q):+.3f} {max(q):+.3f}"
        print(line)


def thirds(sets):
    """Third-octave balance of the full mixes beside each other."""
    names = list(sets)
    b = {k: M.balance(sum(g * sets[k][r] for r, g in MIXES["full"].items())) for k in names}
    b |= {f"{k} calm": M.balance(sum(g * sets[k][r] for r, g in MIXES["calm"].items())) for k in names}
    print("Hz      " + "".join(f"{c:7.0f}" for c in M.CENTRES))
    for k, v in b.items():
        print(f"{k:14s}"[:14] + "".join(f"{q:7.1f}" for q in v)[2:])
    print(f"{'target':14s}" + "".join(f"{q:7.1f}" for q in M.target_curve())[2:])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--wav", type=Path)
    ap.add_argument("--dir", type=Path, default=MUSIC)
    ap.add_argument("--sheet", type=Path)
    ap.add_argument("--read", action="store_true")
    a = ap.parse_args()
    meta = json.loads((a.dir / "music.json").read_text())
    get = lambda n: load(a.wav / f"{n}.wav" if a.wav else a.dir / f"{n}.ogg")  # noqa: E731
    if a.read:
        sets = {s: {r: get(f"{s}_{r}") for r in i["stems"]} for s, i in meta["sets"].items() if "alt" in i["stems"] and (not a.names or s in a.names)}
        for s, st in sets.items():
            read(s, meta["sets"][s], st)
        thirds(sets)
        stingers_over(sets, lambda n: load(a.dir / f"{n}.ogg"))
        return 0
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
