#!/usr/bin/env python3
"""Short mixes to listen to, made from the shipped files the way the game plays them: which layers are up when, the leading
voice changing hands every eight bars, the air of the place, the stingers.

    python3 tools/audio/preview.py [--out build/scratch/previews]

Writes MP3s under 3 MB each (needs ffmpeg with libmp3lame). Not part of the game.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_masking as C  # noqa: E402
import meters as M  # noqa: E402
from analyze_music import load  # noqa: E402

SR, ROOT = 44100, Path(__file__).resolve().parents[2]
# per section: gains of bed, pulse, drums, tension, lead, alt
FIGHT = [(1, 0, 0, 0, .75, 0), (1, 1, 0, 0, 0, .85), (.9, 1, .8, 0, 1, 0), (.72, 1, 1, 1, 0, 1), (.72, 1, 1, 0, 1, .62)]


def ramp(steps, n_sec, n):
    at = np.repeat(np.array(steps, float), n_sec)[:n]
    at = np.concatenate([at, np.full(max(n - len(at), 0), at[-1])])
    k = np.hanning(int(0.08 * SR))
    return np.convolve(np.pad(at, len(k) // 2, "edge"), k / k.sum(), "valid")[:n]


def fight(name, order):
    info = json.loads((C.MUSIC / "music.json").read_text())["sets"][name]
    n, sec = info["loop_samples"], int(info["loop_samples"] / (info["bars"] / info["section_bars"]))
    out = np.zeros((2, n))
    for i, r in enumerate(("bed", "pulse", "drums", "tension", "lead", "alt")):
        out += load(C.MUSIC / f"{name}_{r}.ogg") * ramp([FIGHT[k][i] for k in order], sec, n)
    return out


def save(x, path, lufs=-16.0):
    x = x * min(10 ** ((lufs - M.lufs(x)) / 20), 10 ** (-1.2 / 20) / 10 ** (M.true_peak(x) / 20))
    x[:, :2000] *= np.linspace(0, 1, 2000)
    x[:, -SR:] *= np.linspace(1, 0, SR) ** 1.5
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libmp3lame", "-b:a", "160k",
                    str(path)], input=np.ascontiguousarray(x.T).astype("<f4").tobytes(), check=True)
    print(f"{path}  {x.shape[1] / SR:.0f} s  {M.lufs(x):.1f} LUFS  {path.stat().st_size / 1048576:.2f} MiB")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, default=ROOT / "build" / "scratch" / "previews")
    a = ap.parse_args()
    table, files = C.courts(), {p.stem: load(p) for p in C.AIR.glob("*.ogg")}
    level = 10 ** (C.SCORE_DB / 20)                      # the score as it sits over the air in the game
    x = fight("court", (0, 1, 2, 3, 4))
    save(x * level + C.air(table["lab"], files, False, x.shape[1]), a.out / "1_quarter_court.mp3")
    x = fight("cistern", (0, 1, 2, 3))
    y = C.air(table["cistern_storm"], files, False, x.shape[1])
    for at, nm, db in ((9, "gust_1", 2), (24, "thunder_1", 1), (47, "gust_2", 2), (66, "thunder_2", 1)):
        e = files[nm]
        y[:, at * SR:at * SR + e.shape[1]] += e * 10 ** (db / 20)
    save(x * level + y, a.out / "2_cistern_storm.mp3")
    save(load(C.MUSIC / "theme_bed.ogg") + load(C.MUSIC / "theme_lead.ogg"), a.out / "3_title_theme.mp3")
    save(load(C.MUSIC / "ending.ogg"), a.out / "4_ending.mp3")
    st = []
    for nm in ("round_start", "knockout", "victory", "defeat", "medal", "chapter", "technique", "rival_earth", "rival_water", "rival_fire", "rival_air"):
        st += [load(C.MUSIC / f"{nm}.ogg"), np.zeros((2, SR))]
    save(np.concatenate(st, axis=1), a.out / "5_stingers.mp3")
    man = json.loads((C.SFX / "manifest.json").read_text())
    fx = []
    for grp in (("tell_flare", "tell_gust", "tell_lash"), ("tell_earth", "tell_earth_heavy", "tell_heat", "tell_lightning"),
                ("hit_stone", "hit_water", "hit_ice", "hit_fire", "hit_air", "hit_bolt"), ("block", "deflect", "perfect_deflect", "guard_break", "knockdown"),
                ("stone_launch", "water_whip", "fire_jab", "air_push", "lightning_strike"), ("heat_draw_loop", "melt_rise", "lava_pour", "steam_hiss", "crust_hiss", "cool_crack")):
        for nm in grp:
            s = load(C.SFX / f"{nm}.wav")[:, :int(1.6 * SR)]
            fx += [s * 10 ** (man[nm]["suggested_volume_db"] / 20), np.zeros((2, int(0.45 * SR)))]
        fx.append(np.zeros((2, SR)))
    save(np.concatenate(fx, axis=1), a.out / "6_effects.mp3", -18.0)
    save(np.concatenate([C.air(table[c], files, False, 14 * SR) * np.minimum(1, np.minimum(np.arange(14 * SR), np.arange(14 * SR)[::-1]) / SR) for c in table], axis=1),
         a.out / "7_air_of_the_courts.mp3", -24.0)
    return 0


if __name__ == "__main__":
    sys.exit(main())
