#!/usr/bin/env python3
"""Are the effects different enough from each other, and the takes of one effect alike but not the same?

    python3 tools/audio/review_sfx.py [--dir DIR] [--all]

Every sound becomes a small picture: its loudness in 20 bands (Bark-like, 100 Hz to 12 kHz) in six time slices that grow with
time, levelled. The distance of two sounds is the mean difference of these pictures in dB. Prints attack, body, centroid,
crest and the nearest other sound per group, checks the families that a player has to tell apart, and exits 1 on a failure.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).resolve().parent))
from analyze_sfx import load, metrics  # noqa: E402

SR = 44100
EDGES = np.geomspace(100, 12000, 21)
SLICES = (0.0, 0.012, 0.035, 0.08, 0.17, 0.35, 0.8)
# members of a family are heard in the same situation and mean different things
FAMILIES = {
    "what hit me": (["hit_stone", "hit_water", "hit_ice", "hit_fire", "hit_air", "hit_bolt"], 5.0),
    "guard": (["block", "deflect", "perfect_deflect", "guard_break", "control_lost", "knockdown"], 5.5),
    "melt, pour, quench, draw": (["melt_rise", "lava_pour", "steam_hiss", "crust_hiss", "heat_draw_loop", "vent_heat"], 4.5),
    "launch": (["stone_launch", "water_whip", "fire_jab", "air_push", "freeze", "lightning_strike"], 4.5),
    "warnings": (["tell_earth", "tell_earth_heavy", "tell_lightning", "tell_heat", "tell_launch", "tell_flare", "tell_gust", "tell_lash"], 5.0),
}
FREQUENT = ["hit_light", "hit_heavy", "block", "deflect", "guard_break", "knockdown", "stone_launch", "stone_impact", "water_whip", "water_splash",
            "fire_jab", "air_push", "steam_hiss", "step_stone", "step_water", "step_metal", "whoosh_light", "evade_whoosh", "cloth",
            "hit_stone", "hit_water", "hit_ice", "hit_fire", "hit_air", "hit_bolt"]


def picture(x: np.ndarray) -> np.ndarray:
    m = x.mean(axis=1)
    on = int(np.argmax(np.abs(m) > 0.1 * np.max(np.abs(m))))
    m = np.concatenate([m[max(on - 60, 0):], np.zeros(SR)])[:SR]
    out = np.empty((20, 6))
    for b in range(20):
        y = signal.sosfilt(signal.butter(2, [EDGES[b], EDGES[b + 1]], "bandpass", fs=SR, output="sos"), m) ** 2
        for s in range(6):
            out[b, s] = np.mean(y[int(SLICES[s] * SR):int(SLICES[s + 1] * SR)])
    db = 10 * np.log10(np.maximum(out, 1e-12))
    return np.maximum(db - db.max(), -40.0)


def dist(a, b) -> float:
    return float(np.mean(np.abs(a - b)))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", type=Path, default=Path(__file__).resolve().parents[2] / "game" / "assets" / "audio")
    ap.add_argument("--all", action="store_true", help="the table for every group, not only the families")
    a = ap.parse_args()
    man = json.loads((a.dir / "manifest.json").read_text())
    groups: dict[str, list[str]] = {}
    for k, v in man.items():
        groups.setdefault(v["group"], []).append(k)
    snd = {k: load(a.dir / f"{k}.wav") for k in man}
    pic = {k: picture(x) for k, x in snd.items()}
    bad = []
    names = list(groups) if a.all else sorted({n for f, _ in FAMILIES.values() for n in f} | set(FREQUENT))
    print(f"{'group':18s} takes attack  body cent.  crest  loud  takes apart  nearest other sound")
    for g in names:
        ks = groups[g]
        q = metrics(snd[ks[0]])
        p = np.abs(np.fft.rfft(snd[ks[0]].mean(axis=1))) ** 2
        cen = float(np.sum(np.fft.rfftfreq(len(snd[ks[0]]), 1 / SR) * p) / p.sum())
        within = [dist(pic[x], pic[y]) for i, x in enumerate(ks) for y in ks[i + 1:]]
        near = min(((dist(pic[ks[0]], pic[o[0]]), n) for n, o in groups.items() if n != g), default=(0, ""))
        print(f"{g:18s} {len(ks)}   {q['attack']:6.1f} {q['t30']:6.0f} {cen:5.0f} {q['crest']:6.1f} {q['loud']:6.1f}  "
              f"{(f'{min(within):4.1f}..{max(within):4.1f}' if within else '   -      ')}  {near[0]:4.1f} {near[1]}")
        if g in FREQUENT and len(ks) < 3:
            bad.append(f"{g}: only {len(ks)} takes")
        if within and min(within) < 0.8:
            bad.append(f"{g}: two takes are the same sound ({min(within):.1f})")
    for fam, (mem, least) in FAMILIES.items():
        pairs = sorted((min(dist(pic[x], pic[y]) for x in groups[p] for y in groups[q]), p, q) for i, p in enumerate(mem) for q in mem[i + 1:])
        print(f"{fam}: closest " + ", ".join(f"{p}/{q} {d:.1f}" for d, p, q in pairs[:3]))
        bad += [f"{fam}: {p} and {q} are too alike ({d:.1f} < {least})" for d, p, q in pairs if d < least]
    print("PASS" if not bad else "FAIL\n  " + "\n  ".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
