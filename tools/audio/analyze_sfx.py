#!/usr/bin/env python3
"""Perceptual-ish metrics and picture sheets for the Fourfold audio (nobody can listen on the build machine).

    python3 tools/audio/analyze_sfx.py                               # metrics table for every WAV in the SFX folder
    python3 tools/audio/analyze_sfx.py --sheet out.png name1 name2   # waveform + spectrogram sheet (needs Pillow)
    python3 tools/audio/analyze_sfx.py --dir DIR --sheet out.png FILE.ogg ...   (ogg/any format via ffmpeg)

Columns: dur, peak dBFS, loud = loudest 100 ms (K-weighted, phone high-pass), eff = loud + manifest volume (the
level the game plays it at), crest dB, attack ms (to 70 % of peak), t-30 ms (until the envelope stays 30 dB under
peak), energy share per band (%), harsh = loudest 2.5-5 kHz third-octave share, step = largest sample-to-sample jump.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy import signal

ROOT = Path(__file__).resolve().parents[2]
SFX = ROOT / "game" / "assets" / "audio"
SR = 44100
BANDS = [(0, 120), (120, 500), (500, 2000), (2000, 5000), (5000, 10000), (10000, 22050)]


def load(path: Path) -> np.ndarray:
    """(samples, channels) float array, any format ffmpeg reads."""
    info = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=channels", "-of", "csv=p=0",
                           str(path)], capture_output=True, text=True, check=True).stdout.strip()
    ch = int(info.split("\n")[0])
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-ar", str(SR), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(np.float64).reshape(-1, ch)


def k_weight(x: np.ndarray) -> np.ndarray:
    """ITU-R BS.1770 pre-filter (44.1 kHz design) plus a 120 Hz phone-speaker high-pass."""
    def shelf(f0, gain_db, q):
        k = np.tan(np.pi * f0 / SR)
        vh = 10 ** (gain_db / 20)
        vb = vh ** 0.4996667741545416
        a0 = 1 + k / q + k * k
        b = [(vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0]
        a = [1.0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]
        return b, a
    b, a = shelf(1681.974450955533, 3.999843853973347, 0.7071752369554196)
    y = signal.lfilter(b, a, x, axis=0)
    sos = signal.butter(2, 120.0, "highpass", fs=SR, output="sos")
    return signal.sosfilt(sos, y, axis=0)


def loudest(x: np.ndarray, win_s: float = 0.1) -> float:
    """Loudest window of K-weighted mono-summed power, dB."""
    y = k_weight(x)
    p = np.mean(y ** 2, axis=1)
    w = int(win_s * SR)
    if len(p) <= w:
        return 10 * np.log10(max(float(p.sum() / w), 1e-12))
    cs = np.concatenate([[0.0], np.cumsum(p)])
    st = np.arange(0, len(p) - w + 1, w // 4)
    return 10 * np.log10(max(float(((cs[st + w] - cs[st]) / w).max()), 1e-12))


def metrics(x: np.ndarray) -> dict:
    m = x.mean(axis=1)
    pk = float(np.max(np.abs(x)))
    spec = np.abs(np.fft.rfft(m)) ** 2
    f = np.fft.rfftfreq(len(m), 1 / SR)
    tot = max(float(spec.sum()), 1e-20)
    bands = [100 * float(spec[(f >= lo) & (f < hi)].sum()) / tot for lo, hi in BANDS]
    edges = 2500 * 2 ** (np.arange(0, 4) / 3)
    harsh = max(100 * float(spec[(f >= lo) & (f < lo * 2 ** (1 / 3))].sum()) / tot for lo in edges)
    env = np.abs(m)
    w = int(0.002 * SR)
    env = signal.lfilter(np.ones(w) / w, [1], env)
    epk = max(float(env.max()), 1e-12)
    attack = 1000 * float(np.argmax(env >= 0.7 * epk)) / SR
    above = np.nonzero(env > epk * 10 ** (-30 / 20))[0]
    t30 = 1000 * float(above[-1]) / SR if len(above) else 0.0
    rms = float(np.sqrt(np.mean(m ** 2)))
    return {
        "dur": len(m) / SR, "peak": 20 * np.log10(max(pk, 1e-12)), "loud": loudest(x), "dc": float(m.mean()),
        "crest": 20 * np.log10(max(pk, 1e-12) / max(rms, 1e-12)), "attack": attack, "t30": t30, "bands": bands,
        "harsh": harsh, "step": float(np.max(np.abs(np.diff(x, axis=0)))),
    }


def sheet(paths: list[Path], out: Path, cols: int = 3) -> None:
    from PIL import Image, ImageDraw
    cw, ch = 440, 220
    rows = (len(paths) + cols - 1) // cols
    img = Image.new("RGB", (cw * cols, ch * rows), (18, 18, 22))
    d = ImageDraw.Draw(img)
    stops = np.array([[0, 0, 4], [60, 15, 110], [150, 40, 120], [230, 90, 60], [250, 180, 60], [252, 253, 191]], float)
    for i, p in enumerate(paths):
        x0, y0 = (i % cols) * cw, (i // cols) * ch
        x = load(p).mean(axis=1)
        dur = len(x) / SR
        # waveform
        wh = 60
        n = cw - 10
        seg = np.array_split(x, n)
        for k, s in enumerate(seg):
            if len(s):
                d.line([(x0 + 5 + k, y0 + 18 + wh / 2 - s.max() * wh / 2),
                        (x0 + 5 + k, y0 + 18 + wh / 2 - s.min() * wh / 2)], fill=(150, 200, 210))
        # spectrogram (log frequency 40 Hz .. 16 kHz)
        nper = 1024
        hop = max(1, min(256, len(x) // n))
        _, _, S = signal.spectrogram(np.pad(x, (nper // 2, nper)), SR, nperseg=nper, noverlap=nper - hop)
        db = 10 * np.log10(S + 1e-12)
        sh = ch - wh - 24
        fsel = np.clip((40 * (16000 / 40) ** (np.linspace(1, 0, sh)) / (SR / nper)).astype(int), 0, S.shape[0] - 1)
        tsel = np.clip((np.linspace(0, 1, n) * (len(x) / hop)).astype(int), 0, S.shape[1] - 1)
        v = np.clip((db[fsel][:, tsel] + 100) / 70, 0, 1) * (len(stops) - 1)
        lo = np.floor(v).astype(int)
        hi = np.minimum(lo + 1, len(stops) - 1)
        rgb = stops[lo] + (stops[hi] - stops[lo]) * (v - lo)[..., None]
        img.paste(Image.fromarray(rgb.astype(np.uint8)), (x0 + 5, y0 + 20 + wh))
        for hz, lab in ((100, "100"), (1000, "1k"), (5000, "5k")):
            yy = y0 + 20 + wh + int((1 - np.log(hz / 40) / np.log(400)) * sh)
            d.text((x0 + 7, yy - 6), lab, fill=(200, 200, 200))
        d.text((x0 + 6, y0 + 4), f"{p.stem}  {dur:.2f}s  pk {20*np.log10(max(np.abs(x).max(),1e-9)):.1f}",
               fill=(235, 225, 200))
    out.parent.mkdir(parents=True, exist_ok=True)
    img.save(out)
    print("sheet:", out)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", type=Path, default=SFX)
    ap.add_argument("--sheet", type=Path)
    ap.add_argument("--cols", type=int, default=3)
    ap.add_argument("names", nargs="*")
    a = ap.parse_args()
    man = {}
    if (a.dir / "manifest.json").exists():
        man = json.loads((a.dir / "manifest.json").read_text())
    if a.names:
        paths = [Path(n) if Path(n).suffix else a.dir / f"{n}.wav" for n in a.names]
    else:
        paths = sorted(a.dir.glob("*.wav"))
    if a.sheet:
        sheet(paths, a.sheet, a.cols)
        return 0
    print(f"{'name':26s}{'dur':>6s}{'peak':>6s}{'loud':>6s}{'eff':>6s}{'crest':>6s}{'atk':>6s}{'t-30':>6s}"
          f"  {'<120':>5s}{'-500':>5s}{'-2k':>5s}{'-5k':>5s}{'-10k':>5s}{'10k+':>5s}{'harsh':>6s}{'step':>6s}  cat")
    for p in paths:
        r = metrics(load(p))
        e = man.get(p.stem, {})
        vol = e.get("suggested_volume_db")
        eff = f"{r['loud'] + vol:6.1f}" if vol is not None else "     -"
        print(f"{p.stem:26s}{r['dur']:6.2f}{r['peak']:6.1f}{r['loud']:6.1f}{eff}{r['crest']:6.1f}{r['attack']:6.0f}"
              f"{r['t30']:6.0f}  " + "".join(f"{b:5.0f}" for b in r["bands"]) +
              f"{r['harsh']:6.1f}{r['step']:6.2f}  {e.get('category', '')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
