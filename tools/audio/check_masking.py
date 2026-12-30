#!/usr/bin/env python3
"""Can every warning be heard through the air of each court and the whole score? Measured in third-octave bands.

    python3 tools/audio/check_masking.py [--sheet FILE.png]

Takes the warnings as a rival 12 m away sounds (file, manifest volume, distance), the beds, places and events of
game/audio/ambience_places.gd as the engine mixes them for a fighter in the middle of the court, and the score with every layer
up at the default volume: its whole loop, once with the tune, once with the answer, once with both; the worst of the three counts.
A band counts as heard when it stands 6 dB over the masked threshold there (meters.masked_margin).
Every warning needs three such bands, one of them by 10 dB, in every court; thunder has to be nothing like the lightning
warning. Exit code 1 if one fails.
"""
from __future__ import annotations

import argparse
import ast
import json
import re
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import meters as M  # noqa: E402
from analyze_music import load  # noqa: E402

SR = 44100
GAME = Path(__file__).resolve().parents[2] / "game"
SFX, AIR, MUSIC = (GAME / "assets" / "audio" / d for d in ("", "ambience", "music"))
EAR = np.array([0.0, 1.8, 3.0])
FAR_WARNING_DB = -2.4                                   # VoicePool.distance_db(12, true)
SCORE_DB = -7.0 + 40 * np.log10(0.9)                    # headroom and the default slider
SCORE_DUCK_DB, SCORE_DUCK_QUICK_DB = -3.5, -2.5         # AudioDirector.DUCKS
AIR_STEPS_BACK_DB = -5.0                                # AmbienceBed.WARN_DB
VOICES = ((1.0, 0.0), (0.0, 1.0), (1.0, 0.62))           # VOICES of music_sets.gd: the tune, the answer, both
NEED_BANDS, NEED_DB = 3, 10.0
SHOVE_THREAT_DB = 4.0                                   # CombatCues: a wall sent at you


def courts() -> dict:
    """COURTS of ambience_places.gd; the table is plain data, so a few replacements make it Python."""
    s = (GAME / "audio" / "ambience_places.gd").read_text()
    s = re.sub(r"\s#[^\n\"]*(?=\n)", "", s)
    s = re.sub(r"Vector3\(([^)]*)\)", r"(\1)", s).replace("true", "True").replace("false", "False")
    spout = re.search(r"const LAB_SPOUT := (\{.*\})", s)[1]
    body = re.search(r"const COURTS := (\{.*?\n\})", s, re.S)[1].replace("LAB_SPOUT", spout)
    return ast.literal_eval(body)


def score_of(court: str) -> str:
    """MusicSets.for_place"""
    return next((s for s in ("cistern", "kiln") if court.startswith(s)), "court")


def tile(x, n):
    return np.tile(x, (1, n // x.shape[1] + 1))[:, :n]


def air(court: dict, files: dict, events: bool, n=20 * SR) -> np.ndarray:
    """20 s of a court as heard in its middle, without the step back. Events: the loudest wide one on top all along."""
    out = np.zeros((2, n))
    for f, db in court["beds"].items():
        out += tile(files[f], n) * 10 ** (db / 20)
    for p in court["places"]:
        d = max(float(np.linalg.norm(np.array(p["at"]) - EAR)), 0.01)
        gain = min(20 * np.log10(p["unit"] / d), 0.0) + p["db"]
        out += tile(files[p["file"]], n) * 10 ** (gain / 20) / np.sqrt(2)
    if events:
        for e in court["events"].values():
            if e.get("wide"):
                out += tile(files[e["files"][0]], n) * 10 ** (e["db"] / 20)
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sheet", type=Path)
    a = ap.parse_args()
    man = json.loads((SFX / "manifest.json").read_text())
    table = courts()
    files = {p.stem: load(p) for p in AIR.glob("*.ogg")}
    score = {}
    for s in ("court", "cistern", "kiln"):
        st = {r: load(MUSIC / f"{s}_{r}.ogg") for r in ("bed", "pulse", "drums", "tension", "lead", "alt")}
        under = st["bed"] + st["pulse"] + st["drums"] + st["tension"]
        score[s] = [under + a * st["lead"] + b * st["alt"] for a, b in VOICES]
    cues = {}
    for nm, e in man.items():
        if nm.startswith("tell_") or nm == "charge_ready" or nm.endswith("_fly_loop") or nm == "wall_shove_loop":
            x = load(SFX / f"{nm}.wav") / np.sqrt(2)             # a centred source: PAN_COMP_DB gives back the pan law
            cues[nm] = M.band_levels(x, 0.06) + 3.0 + e["suggested_volume_db"] + FAR_WARNING_DB + (SHOVE_THREAT_DB if nm == "wall_shove_loop" else 0.0)
    bad, rows = [], []
    print(f"{'':20s}" + "".join(f"{c:>26s}" for c in table) + "     best band, dB over the masked threshold (bands heard)")
    beds = {}
    for c, d in table.items():
        x = air(d, files, True)
        beds[c] = (M.band_levels(x, 0.4), [M.band_levels(x, 0.4) for x in score[score_of(c)]])
        print(f"  {c}: air {M.lufs(air(d, files, False)):.1f} LUFS, with events {M.lufs(x):.1f}; score {M.lufs(score[score_of(c)][0]) + SCORE_DB:.1f}")
    for nm, lv in cues.items():
        quick = nm.rsplit("_", 1)[0] in ("tell_flare", "tell_gust", "tell_lash") or nm in ("tell_flare", "tell_gust", "tell_lash")
        line = f"{nm:20s}"
        for c in table:
            one, music = beds[c]
            duck = SCORE_DUCK_QUICK_DB if quick else SCORE_DUCK_DB if nm.startswith("tell") else 0.0
            alone = M.masked_margin(lv, one + AIR_STEPS_BACK_DB)
            both = min((M.masked_margin(lv, 10 * np.log10(10 ** ((one + AIR_STEPS_BACK_DB) / 10) + 10 ** ((m + SCORE_DB + duck) / 10))) for m in music),
                       key=lambda q: q[0])
            line += f"   air {alone[0]:4.0f} ({alone[1]:2d}) all {both[0]:3.0f} ({both[1]:2d})"
            if alone[0] < NEED_DB or alone[1] < NEED_BANDS:
                bad.append(f"{nm} in {c}: {alone[0]:.0f} dB, {alone[1]} bands over the air alone")
            if both[0] < 6.0:
                bad.append(f"{nm} in {c}: only {both[0]:.0f} dB over air and score")
        print(line)
    # thunder against the lightning warning: slow, low, and falling where the warning is quick, bright and rising
    bright = lambda x: float((np.sum(10 ** (M.third_octaves(x)[M.CENTRES > 1500] / 10)) / np.sum(10 ** (M.third_octaves(x) / 10))))  # noqa: E731
    warn = load(SFX / "tell_lightning.wav")
    for k in (1, 2, 3):
        x = files[f"thunder_{k}"]
        env = np.sqrt(np.convolve(np.mean(x ** 2, axis=0), np.ones(441) / 441, "same"))
        rise = int(np.argmax(env > 0.7 * env.max())) / SR
        print(f"thunder_{k}: {rise * 1000:.0f} ms to its first swell, {100 * bright(x):.2f}% above 1.5 kHz (the warning: {100 * bright(warn):.0f}%)")
        if rise < 0.2 or bright(x) > 0.02:
            bad.append(f"thunder_{k} could be taken for a strike")
    if a.sheet:
        from PIL import Image, ImageDraw
        w, h = 760, 420
        im = Image.new("RGB", (w * len(table), h), (18, 20, 26))
        d = ImageDraw.Draw(im)
        for i, c in enumerate(table):
            xs = lambda k: i * w + 40 + k * (w - 60) / (len(M.CENTRES) - 1)  # noqa: E731, B023
            ys = lambda v: 24 + (-20 - v) / 80 * (h - 60)  # noqa: E731
            for g in range(-100, -19, 20):
                d.line([(xs(0), ys(g)), (xs(26), ys(g))], fill=(50, 54, 64))
                d.text((i * w + 6, ys(g) - 6), str(g), fill=(130, 134, 144))
            for k in range(2, 27, 4):
                d.text((xs(k) - 10, h - 20), f"{M.CENTRES[k]:.0f}", fill=(130, 134, 144))
            d.text((i * w + 44, 6), f"{c}: air (blue), score ducked (grey), warnings at 12 m (orange; quick ones yellow)", fill=(255, 255, 255))
            draw = lambda v, col, wd: d.line([(xs(k), min(max(ys(q), 20), h - 24)) for k, q in enumerate(v)], fill=col, width=wd)  # noqa: E731, B023
            for nm, lv in cues.items():
                if nm.startswith("tell") and not nm.endswith("_2"):
                    draw(lv, (250, 220, 90) if nm in ("tell_flare", "tell_gust", "tell_lash") else (240, 140, 60), 1)
            draw(np.maximum.reduce(beds[c][1]) + SCORE_DB + SCORE_DUCK_DB, (150, 154, 164), 2)
            draw(beds[c][0] + AIR_STEPS_BACK_DB, (90, 170, 250), 3)
        a.sheet.parent.mkdir(parents=True, exist_ok=True)
        im.save(a.sheet)
    print("PASS" if not bad else "FAIL\n  " + "\n  ".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
