#!/usr/bin/env python3
"""Two states of the effects library side by side: numbers, pictures and a file to listen to.

    git worktree add /tmp/old <commit>                                       # the state before
    python3 tools/audio/compare_sfx.py /tmp/old/game/assets/audio            # table of every sound that changed or is new
    python3 tools/audio/compare_sfx.py DIR --sheet out.png water_whip ...    # waveform, spectrogram, third octaves, level curve
    python3 tools/audio/compare_sfx.py DIR --listen out.m4a                  # pairs, each at the level of the game; out.txt has the times

Table: length, level in the game (loudest 100 ms, K-weighted, with the manifest's volume), crest, share of energy per band, 7-13 Hz share of
the level's movement (a flame flickers there), flatness 0.3-6 kHz (1 = plain noise; single bubbles, knocks and eddies lower it).
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).resolve().parent))
import meters as M  # noqa: E402
from analyze_sfx import SFX, SR, load, metrics  # noqa: E402

LISTEN = ["water_draw_loop", "water_shield_loop", "water_whip", "hit_water", "water_splash", "water_splash_big", "water_fly_loop",
          "fire_jab", "fire_charge_loop", "fire_release", "stone_impact_1", "stone_impact_heavy", "hit_stone", "air_push", "air_gust", "glide_loop"]
LISTEN_NEW = ["tell_shove", "wall_shove", "wall_shove_loop", "wall_shove_end", "stone_clash", "ride_water_loop", "ride_earth_loop", "ride_fire_loop",
              "flame_out", "ride_air_loop", "hearth_draw_loop", "hearth_out", "carried", "spray"]
LOOP_S, GAP_S, PAIR_S = 1.8, 0.30, 0.70


def level_curve(x: np.ndarray, ms: float = 10.0) -> np.ndarray:
    w = int(ms / 1000 * SR)
    m = x.mean(axis=1)[:len(x) // w * w].reshape(-1, w)
    return np.sqrt(np.mean(m ** 2, axis=1))


def flicker(x: np.ndarray) -> float:
    e = level_curve(x)
    p = np.abs(np.fft.rfft((e - e.mean()) * np.hanning(len(e)), 2000)) ** 2
    f = np.fft.rfftfreq(2000, 0.01)
    return 100 * float(p[(f >= 7) & (f <= 13)].sum() / max(p[(f >= 1.5) & (f < 50)].sum(), 1e-20))


def flatness(x: np.ndarray) -> float:
    f, _, s = signal.spectrogram(x.mean(axis=1), SR, nperseg=2048, noverlap=1024)
    s = s[(f > 300) & (f < 6000)] + 1e-16
    s = s[:, s.sum(axis=0) > 0.01 * s.sum(axis=0).max()]
    s = s / np.exp(np.mean(np.log(s), axis=1, keepdims=True))          # against the sound's own colour
    return float(np.mean(np.exp(np.mean(np.log(s), axis=0)) / np.mean(s, axis=0)))


def sheet(pairs, out: Path) -> None:
    from PIL import Image, ImageDraw
    w, h, sp = 420, 330, 130
    im = Image.new("RGB", (w * 2 + 420, h * len(pairs)), (18, 18, 22))
    d = ImageDraw.Draw(im)
    stops = np.array([[0, 0, 4], [60, 15, 110], [150, 40, 120], [230, 90, 60], [250, 180, 60], [252, 253, 191]], float)
    col = ((120, 170, 250), (250, 170, 70))
    for i, (nm, xs) in enumerate(pairs):
        y0 = i * h
        dur = max(len(x) for x in xs if x is not None) / SR
        for k, x in enumerate(xs):
            d.text((k * w + 8, y0 + 4), f"{nm}  {('before', 'after')[k]}", fill=col[k])
            if x is None:
                continue
            m, n = x.mean(axis=1), int((w - 14) * len(x) / SR / dur)
            for q, s in enumerate(np.array_split(m, n)):
                d.line([(k * w + 7 + q, y0 + 50 - s.max() * 28), (k * w + 7 + q, y0 + 50 - s.min() * 28)], fill=(150, 200, 210))
            f, _, s = signal.spectrogram(np.pad(m, 512), SR, nperseg=1024, noverlap=1024 - max(1, min(128, len(m) // n)))
            rows = np.clip((60 * (16000 / 60) ** np.linspace(1, 0, sp) / f[1]).astype(int), 0, len(f) - 1)
            v = 10 * np.log10(s + 1e-12)[rows][:, np.linspace(0, s.shape[1] - 1, n).astype(int)]
            v = np.clip((v + 100) / 70, 0, 1) * 5
            lo = np.minimum(np.floor(v).astype(int), 4)
            im.paste(Image.fromarray((stops[lo] + (stops[lo + 1] - stops[lo]) * (v - lo)[..., None]).astype(np.uint8)), (k * w + 7, y0 + 82))
            for hz in (100, 1000, 5000):
                d.text((k * w + 9, y0 + 76 + int((1 - np.log(hz / 60) / np.log(16000 / 60)) * sp)), str(hz), fill=(210, 210, 210))
            c = 20 * np.log10(level_curve(x) + 1e-6)                    # level curve, 60 dB
            d.line([(k * w + 7 + q * n / len(c), y0 + 222 - max(float(v_ - c.max()), -60.0) * 1.6) for q, v_ in enumerate(c)], fill=col[k], width=2)
            t = M.third_octaves(x.T)
            t = t - 10 * np.log10(np.sum(10 ** (t / 10)))
            xq = lambda b: 2 * w + 30 + b * 370 / (len(t) - 1)  # noqa: E731
            d.line([(xq(b), y0 + 20 + min(-float(q) * 5.5, 280.0)) for b, q in enumerate(t)], fill=col[k], width=2)
        for b in range(1, 27, 4):
            d.text((2 * w + 22 + b * 370 / 26, y0 + h - 16), f"{M.CENTRES[b]:.0f}", fill=(130, 134, 144))
    out.parent.mkdir(parents=True, exist_ok=True)
    im.save(out)
    print("sheet:", out)


def listen(old: Path, new: Path, mans, out: Path) -> None:
    """Every sound at the level the game gives it; loops for a moment only. First the pairs, then what is new."""
    def one(d, man, nm):
        x = load(d / f"{nm}.wav").mean(axis=1) * 10 ** ((man[nm]["suggested_volume_db"] + 3.0) / 20)
        if man[nm]["loop"]:
            x = np.tile(x, 2)[:int(LOOP_S * SR)]
            r = int(0.06 * SR)
            x[:r] *= np.linspace(0, 1, r)
            x[-r:] *= np.linspace(1, 0, r)
            x = x * 2.0                                                 # they lie low in the mix: 6 dB up, both of a pair
        return x
    parts, lines, t = [], [], 0.0
    for nm in LISTEN + LISTEN_NEW:
        lines.append(f"{int(t // 60)}:{t % 60:04.1f}  {nm}  " + ("before, then after" if nm in LISTEN else "new"))
        for d, man in ((old, mans[0]), (new, mans[1])) if nm in LISTEN else ((new, mans[1]),):
            x = np.concatenate([one(d, man, nm), np.zeros(int(GAP_S * SR))])
            parts.append(x)
            t += len(x) / SR
        parts.append(np.zeros(int((PAIR_S - GAP_S) * SR)))
        t += len(parts[-1]) / SR
    x = np.concatenate(parts)
    x *= 0.89 / np.abs(x).max()
    with tempfile.NamedTemporaryFile(suffix=".wav") as f:
        with wave.open(f.name, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((x * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", f.name, "-c:a", "aac", "-b:a", "112k", "-fflags", "+bitexact", str(out)], check=True)
    out.with_suffix(".txt").write_text("\n".join(lines) + "\n")
    print(f"{out}: {t:.1f} s, {out.stat().st_size / 1e6:.2f} MB")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("before", type=Path)
    ap.add_argument("names", nargs="*")
    ap.add_argument("--after", type=Path, default=SFX)
    ap.add_argument("--sheet", type=Path)
    ap.add_argument("--listen", type=Path)
    a = ap.parse_intermixed_args()
    mans = [json.loads((d / "manifest.json").read_text()) for d in (a.before, a.after)]
    if a.listen:
        listen(a.before, a.after, mans, a.listen)
        return 0
    wav = lambda d, n: load(d / f"{n}.wav") if (d / f"{n}.wav").exists() else None  # noqa: E731
    same = lambda n: (a.before / f"{n}.wav").exists() and (a.before / f"{n}.wav").read_bytes() == (a.after / f"{n}.wav").read_bytes()  # noqa: E731
    pairs = [(n, (wav(a.before, n), wav(a.after, n))) for n in (a.names or [k for k in mans[1] if not same(k)])]
    if a.sheet:
        sheet(pairs, a.sheet)
        return 0
    print(f"{'':26s}{'s':>5s}{'level':>7s}{'crest':>6s}   <120 -500  -2k  -5k -10k 10k+ | 7-13 Hz  flat")
    for n, xs in pairs:
        for k, x in enumerate(xs):
            if x is not None:
                r = metrics(x)
                print(f"{'-+'[k]} {n:24s}{r['dur']:5.2f}{r['loud'] + mans[k][n]['suggested_volume_db']:7.1f}{r['crest']:6.1f}  "
                      + "".join(f"{b:5.0f}" for b in r["bands"]) + f" | {flicker(x):5.0f} % {flatness(x):5.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
