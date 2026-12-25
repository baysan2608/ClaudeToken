"""Meters shared by the generators and the analysis tools: ITU-R BS.1770 loudness, true peak, third-octave balance, a phone
speaker, stereo width, masking of a cue by what plays around it. Arrays are (channels, samples)."""
from __future__ import annotations

import numpy as np
from scipy import signal

SR = 44100


def _shelf(f0=1681.974450955533, gain_db=3.999843853973347, q=0.7071752369554196):
    k = np.tan(np.pi * f0 / SR)
    vh = 10 ** (gain_db / 20)
    vb = vh ** 0.4996667741545416
    a0 = 1 + k / q + k * k
    return ([(vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0],
            [1.0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0])


def _rlb(f0=38.13547087602444, q=0.5003270373238773):
    k = np.tan(np.pi * f0 / SR)
    a0 = 1 + k / q + k * k
    return [1.0, -2.0, 1.0], [1.0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]


def k_filter(x):
    b, a = _shelf()
    y = signal.lfilter(b, a, np.atleast_2d(x), axis=1)
    b, a = _rlb()
    return signal.lfilter(b, a, y, axis=1)


def _blocks(x, win, hop):
    p = np.sum(k_filter(x) ** 2, axis=0)
    w, h = int(win * SR), int(hop * SR)
    if len(p) < w:
        return np.array([p.sum() / w])
    cs = np.concatenate([[0.0], np.cumsum(p)])
    st = np.arange(0, len(p) - w + 1, h)
    return (cs[st + w] - cs[st]) / w


def lufs(x) -> float:
    """Integrated loudness with both gates. A mono file counts as one channel (3 dB under the same signal in two)."""
    b = _blocks(x, 0.4, 0.1)
    b = b[b > 10 ** ((-70 + 0.691) / 10)]
    if not len(b):
        return -120.0
    g = b[b > np.mean(b) * 0.1]
    return float(-0.691 + 10 * np.log10(np.mean(g)))


def short_term_max(x, win=3.0) -> float:
    return float(-0.691 + 10 * np.log10(max(_blocks(x, win, 0.1).max(), 1e-12)))


def loudness_range(x) -> float:
    b = _blocks(x, 3.0, 0.5)
    b = b[b > max(np.mean(b) * 0.01, 1e-10)]
    db = 10 * np.log10(b)
    return float(np.percentile(db, 95) - np.percentile(db, 10)) if len(db) > 2 else 0.0


def true_peak(x) -> float:
    """dBTP, four times oversampled."""
    pk = 0.0
    for ch in np.atleast_2d(x):
        for i in range(0, len(ch), 1 << 19):
            pk = max(pk, float(np.max(np.abs(signal.resample_poly(ch[max(0, i - 64):i + (1 << 19) + 64], 4, 1)))))
    return float(20 * np.log10(max(pk, 1e-9)))


CENTRES = 1000.0 * 2.0 ** (np.arange(-14, 13) / 3)


def third_octaves(x) -> np.ndarray:
    """Power per third-octave band, dB, mean over channels."""
    x = np.atleast_2d(x)
    n = 1 << 14
    f, p = signal.welch(x, SR, nperseg=min(n, x.shape[1]), axis=1)
    p = p.mean(axis=0) * (f[1] - f[0])
    out = [p[(f >= c * 2 ** (-1 / 6)) & (f < c * 2 ** (1 / 6))].sum() for c in CENTRES]
    return 10 * np.log10(np.maximum(out, 1e-14))


# Balance the scores aim for, dB per third octave relative to the 250 Hz .. 2 kHz mean: full but not heavy underneath
# (a phone plays nothing down there, headphones do), an even middle, a top that never hisses.
TARGET = {50: -7.0, 63: -3.5, 80: -0.5, 100: 1.5, 125: 2.5, 160: 3.0, 200: 3.0, 250: 3.0, 315: 2.8, 400: 2.2, 500: 1.4, 630: 0.6,
          800: -0.4, 1000: -1.4, 1250: -2.4, 1600: -3.6, 2000: -5.0, 2500: -6.6, 3150: -8.4, 4000: -10.4, 5000: -12.8, 6300: -15.6,
          8000: -19.0, 10000: -23.0}


def target_curve() -> np.ndarray:
    k = np.array(sorted(TARGET))
    return np.interp(np.log2(CENTRES), np.log2(k), [TARGET[i] for i in k], left=-16, right=-32)


def balance(x) -> np.ndarray:
    """Third-octave levels relative to their own 250 Hz .. 2 kHz mean, comparable with target_curve()."""
    b = third_octaves(x)
    t = target_curve()
    m = (CENTRES > 240) & (CENTRES < 2100)
    return b - (b[m].mean() - t[m].mean())


def phone(x) -> np.ndarray:
    """What a phone's own speaker leaves: mono, nothing under about 350 Hz, a hump at 2-4 kHz, softer above 10 kHz."""
    m = np.atleast_2d(x).mean(axis=0)
    y = signal.sosfilt(signal.butter(3, 380, "highpass", fs=SR, output="sos"), m)
    y = y + 0.35 * signal.sosfilt(signal.butter(1, [1800, 4500], "bandpass", fs=SR, output="sos"), y)
    return signal.sosfilt(signal.butter(2, 13000, "lowpass", fs=SR, output="sos"), y)[None]


def width(x) -> dict:
    """Side/mid energy (dB) over all and under 150 Hz, correlation, and the loudness lost when folded to mono."""
    l, r = x[0], x[-1]
    mid, side = (l + r) / 2, (l - r) / 2
    lo = signal.butter(4, 150, "lowpass", fs=SR, output="sos")
    ml, sl = signal.sosfilt(lo, mid), signal.sosfilt(lo, side)
    e = lambda y: float(np.mean(y ** 2)) + 1e-14  # noqa: E731
    return {"side_db": round(10 * np.log10(e(side) / e(mid)), 1), "low_side_db": round(10 * np.log10(e(sl) / e(ml)), 1),
            "corr": round(float(np.corrcoef(l, r)[0, 1]), 2),
            "mono_loss_db": round(lufs(np.stack([mid, mid])) - lufs(np.stack([l, r])), 2)}


def onset_strength(x, hop=256) -> np.ndarray:
    """Spectral flux per frame (log magnitude, half-wave rectified)."""
    m = np.atleast_2d(x).mean(axis=0)
    _, _, s = signal.stft(m, SR, nperseg=1024, noverlap=1024 - hop)
    mag = np.log1p(300 * np.abs(s))
    d = np.diff(mag, axis=1)
    return np.concatenate([[0.0], np.maximum(d, 0).mean(axis=0)])


def pulse_clarity(x, bpm, hop=256) -> float:
    """Beat strength on the phone: onset strength at the beats over the mean between them (1 = no pulse)."""
    o = onset_strength(phone(x), hop)
    beat = 60.0 / bpm * SR / hop
    on, off = [], []
    for i in range(int(len(o) / beat) - 1):
        c = int(round(i * beat)) + 1
        on.append(o[max(c - 3, 0):c + 5].max())
        a, b = int(c + beat * 0.12), int(c + beat * 0.88)
        off.append(np.mean(o[a:b]))
    return float(np.mean(on) / max(np.mean(off), 1e-9))


def band_levels(x, win=0.1) -> np.ndarray:
    """Third-octave levels of the loudest `win` seconds in each band, dB."""
    m = np.atleast_2d(x)
    out = []
    w = int(win * SR)
    for c in CENTRES:
        hi = min(c * 2 ** (1 / 6), SR * 0.49)
        y = signal.sosfilt(signal.butter(2, [c * 2 ** (-1 / 6), hi], "bandpass", fs=SR, output="sos"), m, axis=1)
        p = np.concatenate([[0.0], np.cumsum(np.mean(y ** 2, axis=0))])
        st = np.arange(0, max(len(p) - w, 1), w // 4)
        e = np.minimum(st + w, len(p) - 1)
        out.append(((p[e] - p[st]) / w).max())
    return 10 * np.log10(np.maximum(out, 1e-14))


def masked_margin(cue_bands: np.ndarray, bed_bands: np.ndarray) -> tuple[float, int]:
    """(best band's level over the masked threshold, how many bands stand at least 6 dB over it). The threshold in a band
    is the noise there less 4 dB, or what spreads up from lower bands (-9 dB per third octave) and down (-24)."""
    thr = bed_bands - 4.0
    spread = thr.copy()
    for i in range(1, len(thr)):
        spread[i] = max(spread[i], spread[i - 1] - 9.0)
    for i in range(len(thr) - 2, -1, -1):
        spread[i] = max(spread[i], spread[i + 1] - 24.0)
    d = cue_bands - spread
    strong = cue_bands > cue_bands.max() - 20
    return float(np.max(np.where(strong, d, -99))), int(np.sum((d >= 6.0) & strong))
