"""Physical-ish instrument models and rooms for the Fourfold score. Everything is computed; there are no samples.

    string()       digital waveguide (extended Karplus-Strong): plucked zither, struck dulcimer, plucked bass
    bowed_line()   bowed string: a phrase with bow changes, portamento, vibrato that arrives late, bow noise, wooden body
    flute_line()   blown pipe: a phrase in one breath, chiff, scooped onsets, air noise that follows the note, vibrato
    drum()         circular membrane (Bessel modes, strike position, tension glide) on a shell, with hand or beater noise
    bowl()         struck metal or glass bowl: split mode pairs that beat, optional water bend
    gong()         bronze plate whose upper modes bloom after the strike
    clapper(), stones(), shaker()   dry percussion
    reed_line()    reed pipe of cylindrical bore: a phrase whose partials open with the breath, bent and trilled by the lip
    anvil()        a smith's anvil: modes of a solid of steel computed by finite elements (anvil_modes()), bare or under hot iron
    jar()          a clay jar: two coupled air modes and the wall modes as measured on a real pot drum
    tongue()       struck metal tongue with the overtones measured on thumb pianos
    bellows(), furnace()   breath and drone of the kiln
    room_ir()      shoebox room: image-source early reflections, then a diffuse tail that decays band by band

All functions return mono float arrays (rooms: stereo pairs) and take the numpy Generator they draw from.
"""
from __future__ import annotations

import sys
from functools import lru_cache
from pathlib import Path

import numpy as np
from scipy import signal, special

sys.path.insert(0, str(Path(__file__).resolve().parent))
import synth_sfx as S  # noqa: E402

SR = S.SR
TWO_PI = 2 * np.pi


def ns(t: float) -> int:
    return int(round(t * SR))


def tarr(n: int) -> np.ndarray:
    return np.arange(n) / SR


def bp(x, lo, hi, order=2):
    return S.filt(x, "bp", (lo, hi), order)


def lp(x, fc, order=2):
    return S.filt(x, "lp", fc, order)


def hp(x, fc, order=2):
    return S.filt(x, "hp", fc, order)


def fade_tail(x, sec=0.03):
    k = min(ns(sec), len(x) // 2)
    if k > 1:
        x[-k:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(k) / k)
    return x


def smooth_noise(r, n, hz):
    """Slow random wander, unit deviation. Built coarse and interpolated, so long phrases stay cheap."""
    step = max(1, int(SR / (hz * 12)))
    m = n // step + 8
    x = r.standard_normal(m)
    sos = signal.butter(2, min(hz / (SR / step / 2), 0.9), output="sos")
    y = signal.sosfilt(sos, np.concatenate([x, x]))[m:]
    y = y / max(np.std(y), 1e-9)
    return np.interp(np.arange(n) / step, np.arange(m), y)


def warp(x, ratio):
    """Plays x at a varying speed (ratio per output sample): slides and bends on sounds rendered at one pitch."""
    pos = np.concatenate([[0.0], np.cumsum(ratio)[:-1]])
    return np.interp(pos, np.arange(len(x)), x, right=0.0)


# ---------------------------------------------------------------------------
# bodies
# ---------------------------------------------------------------------------

BODIES = {
    # name: (seed, modes, low Hz, high Hz, Q range, direct share)
    "zither": (11, 16, 170, 3400, (9, 26), 0.55),
    "dulcimer": (23, 18, 150, 4200, (8, 22), 0.60),
    "viol": (37, 20, 190, 3600, (6, 16), 0.45),
    "bass": (41, 12, 110, 1500, (7, 16), 0.50),
    "skin": (53, 15, 165, 2600, (3.5, 8), 0.30),          # a hide stretched over a bowl: many short, broad resonances
}


@lru_cache(maxsize=None)
def _body_ir(kind: str) -> np.ndarray:
    seed, modes, lo, hi, (q0, q1), direct = BODIES[kind]
    r = np.random.default_rng([S.MASTER_SEED, 7000 + seed])
    n = ns(0.12)
    t = tarr(n)
    ir = np.zeros(n)
    fs = lo * (hi / lo) ** ((np.arange(modes) + r.uniform(0.15, 0.85, modes)) / modes)
    for i, f in enumerate(fs):
        tau = r.uniform(q0, q1) / (np.pi * f)
        a = (f / lo) ** -0.28 * r.uniform(0.6, 1.0) * r.choice([-1.0, 1.0])
        ir += a * np.sin(TWO_PI * f * t) * np.exp(-t / tau) * TWO_PI * f / SR
    ir /= np.sqrt(np.sum(ir ** 2))
    ir *= 1 - direct
    ir[0] += direct
    return fade_tail(ir, 0.02)


def body(x, kind: str):
    ir = _body_ir(kind)
    return signal.fftconvolve(x, ir)[:len(x)]


# ---------------------------------------------------------------------------
# waveguide strings
# ---------------------------------------------------------------------------


def _loop_coeffs(f, t60_low, t60_high):
    """(delay N, FIR taps of the loop) of a string at f Hz whose partials die in t60_low seconds at the fundamental
    and t60_high at 5 kHz: loss filter times fractional delay."""
    p = SR / f
    w1, w2 = TWO_PI * f / SR, TWO_PI * 5000.0 / SR
    g1 = 10 ** (-3.0 * p / (SR * t60_low))
    g2 = 10 ** (-3.0 * p / (SR * min(t60_high, t60_low)))
    # g (1 - b + b cos w) = g1 at w1, g2 at w2
    c1, c2 = np.cos(w1), np.cos(w2)
    q = g2 / g1
    b = (1 - q) / ((1 - c2) - q * (1 - c1))
    b = float(np.clip(b, 0.0, 0.5))
    g = min(g1 / (1 - b + b * c1), 0.99995)
    loss = g * np.array([b / 2, 1 - b, b / 2])          # delay 1
    rest = p - 1.0
    n = int(np.floor(rest)) - 1
    d = rest - n                                        # 1 .. 2: middle of a cubic interpolator
    k = np.arange(4)
    lag = np.array([np.prod([(d - m) / (i - m) for m in k if m != i]) for i in k])
    return n, np.convolve(loss, lag)


def _waveguide(exc, f, t60_low, t60_high):
    n, taps = _loop_coeffs(f, t60_low, t60_high)
    a = np.zeros(n + len(taps))
    a[0] = 1.0
    a[n:n + len(taps)] -= taps
    return signal.lfilter([1.0], a, exc)


_strings = {}


def string(r, f, vel=1.0, ring=1.4, high=0.35, pos=0.14, touch=0.0011, noise=0.12, course=1, spread=2.5,
           body_kind="zither", stop=None, take=0):
    """One string (or a course of several, `spread` cents apart). ring / high: seconds to -60 dB at the fundamental and at
    5 kHz; pos: where it is plucked or struck; touch: width of the finger, plectrum or hammer in seconds (longer = softer);
    stop: damped after this many seconds. Notes are cached by pitch and take, scaled by velocity."""
    v = round(float(np.clip(vel, 0.1, 1.2)) * 6) / 6
    key = (round(f, 3), v, ring, high, pos, touch, noise, course, spread, body_kind, stop, take)
    if key not in _strings:
        rr = np.random.default_rng([S.MASTER_SEED, 8100 + take, int(f * 100), int(v * 100)])
        dur = min(ring * 1.05 + 0.1, 6.0) if stop is None else stop + 0.12
        n = ns(dur)
        w = max(3, ns(touch * (1.35 - 0.45 * v)))
        pulse = np.hanning(w + 2)[1:-1]
        pulse = pulse / np.sum(pulse)
        out = np.zeros(n)
        for c in range(course):
            cents = 0.0 if course == 1 else spread * (2 * c / (course - 1) - 1) + rr.uniform(-0.4, 0.4)
            fc = f * 2 ** (cents / 1200)
            exc = np.zeros(n)
            exc[:len(pulse)] += pulse
            m = ns(0.004)
            burst = rr.standard_normal(m) * np.hanning(m)
            exc[:m] += noise * 0.10 * burst / np.sqrt(np.sum(burst ** 2)) * v
            k = max(1, int(round(pos * SR / fc)))        # the comb of the plucking point
            d = np.zeros(n)
            d[k:] = exc[:-k]
            y = _waveguide(exc - d, fc, ring * rr.uniform(0.94, 1.06), high * rr.uniform(0.9, 1.1))
            out += y * (1.0 if course == 1 else (0.62, 1.0, 0.48, 0.4)[c])     # unequal strings beat without cancelling
        out = hp(out, 45)
        out = body(out / np.sqrt(course), body_kind)
        if stop is not None:
            t = tarr(n)
            out *= np.exp(-np.maximum(t - stop, 0) / 0.022)
        out /= max(np.max(np.abs(out)), 1e-9)
        _strings[key] = fade_tail(out, 0.06)
    return _strings[key] * vel


def slide_in(x, cents, sec):
    """A plucked note that is pushed up (or let down) to its pitch: the left hand on the string."""
    n = len(x)
    t = tarr(n)
    u = np.clip(t / sec, 0, 1)
    return warp(x, 2 ** (cents * (1 - u * u * (3 - 2 * u)) / 1200))


def shake(x, cents, rate, start=0.12):
    """Left-hand vibrato on a ringing string."""
    t = tarr(len(x))
    return warp(x, 2 ** (cents * np.sin(TWO_PI * rate * np.maximum(t - start, 0)) * np.clip((t - start) / 0.2, 0, 1) / 1200))


# ---------------------------------------------------------------------------
# lines: flute and bowed string play phrases, not notes
# ---------------------------------------------------------------------------


def _line_contours(r, notes, glide, scoop):
    """notes: (start s, length s, Hz, velocity, slurred). Returns n, pitch, loudness, onset strength per sample."""
    end = max(a + b for a, b, *_ in notes)
    n = ns(end + 0.45)
    t = tarr(n)
    lf = np.zeros(n)
    amp = np.zeros(n)
    onset = np.zeros(n)
    logs = [np.log2(x[2]) for x in notes]
    lf[:] = logs[0]
    for i, (a, d, f, v, slur) in enumerate(notes):
        ia = ns(a)
        lf[ia:] = logs[i]
        if slur and i > 0:
            g = min(glide * (0.7 + 0.6 * abs(logs[i] - logs[i - 1]) * 3), 0.11)
            k0, k1 = max(ia - ns(g * 0.4), 0), min(ia + ns(g * 0.6), n)
            u = np.linspace(0, 1, k1 - k0)
            lf[k0:k1] = logs[i - 1] + (logs[i] - logs[i - 1]) * (u * u * (3 - 2 * u))
        elif scoop:
            k1 = min(ia + ns(0.07), n)
            u = np.linspace(0, 1, k1 - ia)
            lf[ia:k1] += scoop / 1200 * (1 - u) ** 2 * r.uniform(0.6, 1.2)
        m = ns(d)
        x = np.arange(m) / max(m, 1)
        swell = 0.86 + 0.14 * np.sin(np.pi * np.clip(x * 1.15, 0, 1)) if d > 0.7 else np.ones(m)
        att = 0.030 if slur and i > 0 else 0.055
        env = np.minimum(1, (np.arange(m) / SR) / att)
        if slur and i > 0:
            env = 0.78 + 0.22 * env
        last = i + 1 >= len(notes) or notes[i + 1][0] > a + d + 0.02 or not notes[i + 1][4]
        if last:
            env = env * np.clip((d - np.arange(m) / SR) / min(0.10, d * 0.35), 0, 1) ** 0.7
        e = min(ia + m, n)
        amp[ia:e] = np.maximum(amp[ia:e], (v * swell * env)[:e - ia])
        if not (slur and i > 0):
            k = min(ns(0.05), n - ia)
            onset[ia:ia + k] = np.maximum(onset[ia:ia + k], v * np.exp(-np.arange(k) / SR / 0.012))
    sm = np.hanning(ns(0.012) | 1)
    amp = signal.fftconvolve(amp, sm / sm.sum(), mode="same")
    return n, t, lf, np.maximum(amp, 0), onset


def _late_vibrato(r, notes, n, depth_cents, rate, delay):
    """Vibrato that only settles in on long notes."""
    d = np.zeros(n)
    for a, ln, *_ in notes:
        if ln < delay + 0.2:
            continue
        i0, i1 = ns(a), min(ns(a + ln), n)
        t = np.arange(i1 - i0) / SR
        d[i0:i1] = np.clip((t - delay) / 0.45, 0, 1)
    d = signal.fftconvolve(d, np.hanning(ns(0.06)) / np.sum(np.hanning(ns(0.06))), mode="same")
    ph = TWO_PI * np.cumsum(rate * (1 + 0.05 * smooth_noise(r, n, 1.2))) / SR
    return depth_cents * d * np.sin(ph), d * np.sin(ph + 0.6)


def flute_line(r, notes, air=1.0, dark=0.0):
    """A phrase on an end-blown pipe. dark 0..1: from a clear bamboo pipe to a hollow, low, breathy one."""
    n, t, lf, amp, onset = _line_contours(r, notes, 0.05, -45)
    vib, vam = _late_vibrato(r, notes, n, 13, 5.1, 0.32)
    drift = 3.0 * smooth_noise(r, n, 1.6)
    f = 2 ** (lf + (vib + drift + 14 * (amp - 0.8)) / 1200)     # blown harder, a pipe goes sharp
    ph = TWO_PI * np.cumsum(f) / SR
    press = np.clip(amp * (1 + 0.10 * vam + 0.04 * smooth_noise(r, n, 7)), 0, 1.4)
    y = np.zeros(n)
    tilt = 1.0 + 0.9 * dark
    for k, (a, p) in enumerate(((1.0, 1.0), (0.46, 1.6), (0.24, 2.1), (0.085, 2.7), (0.05, 3.2), (0.02, 3.8)), 1):
        a = a * (0.35 if k == 2 and dark > 0.5 else 1.0)      # a stopped pipe has weak even partials
        y += a / k ** (tilt - 1) * press ** p * np.sin(k * ph + 0.35 * k + 0.12 * vam * (k > 1))
    # air: a broad breath, and noise that the pipe itself colours (narrow bands riding on the note)
    w = r.standard_normal(n)
    breath = bp(w, 1500, 6500, 1) * 0.042 + bp(w, 500, 1500, 1) * 0.04
    ride = np.zeros(n)
    base = lp(r.standard_normal(n), 60 + 70 * dark, 1)
    base2 = lp(r.standard_normal(n), 90, 1)
    base, base2 = base / np.std(base), base2 / np.std(base2)
    ride += 0.115 * base * np.sin(ph) + 0.075 * base2 * np.sin(2 * ph) + 0.05 * base * np.sin(3 * ph)
    turb = 1 + 0.25 * smooth_noise(r, n, 18)
    y += air * (0.7 + 0.8 * dark) * (breath + ride) * (0.25 * np.sqrt(np.clip(press, 0, 1)) + 0.75 * press) * turb
    chiff = bp(r.standard_normal(n), 1800, 5200) * onset * 0.30 + bp(r.standard_normal(n), 400, 1400) * onset * 0.25
    y += air * chiff
    y += 0.10 * onset * np.sin(2.98 * ph)                        # the overblown squeak of a tongued attack
    return fade_tail(hp(y, 150, 1), 0.1)


def bowed_line(r, notes, bright=1.0, press=1.0, trem=0.0, trem_rate=10.5, vib=11.0, sul=0.11, glide=0.06):
    """A phrase on a bowed string (Helmholtz motion as a band-limited saw, shaped by the bowing point `sul`, on a viol
    body). trem 0..1: strength of a measured-but-human tremolo."""
    n, t, lf, amp, onset = _line_contours(r, notes, glide, -22)
    vibc, vam = _late_vibrato(r, notes, n, vib, 5.4, 0.22)
    f = 2 ** (lf + (vibc + 2.6 * smooth_noise(r, n, 5)) / 1200)
    if trem > 0:
        rate = trem_rate * np.exp(0.10 * smooth_noise(r, n, 2.5))
        tph = np.cumsum(rate) / SR
        stroke = 0.5 - 0.5 * np.cos(TWO_PI * tph)
        amp = amp * (1 - trem + trem * stroke ** 0.65) * (1 + 0.10 * smooth_noise(r, n, 5))
    ph = TWO_PI * np.cumsum(f) / SR
    y = np.zeros(n)
    top = float(f.max())
    grip = np.clip(amp, 0, 1.2)
    for k in range(1, 40):
        if k * top > 9500:
            break
        a = np.sin(np.pi * k * sul) / (np.pi * k * sul) / k ** 0.92
        roll = np.exp(-k * (0.036 / bright) * (1.6 - 0.6 * grip))
        y += a * roll * np.sin(k * ph + 0.02 * k * vam)
    w = r.standard_normal(n)
    # rosin: noise that is let through once per period, stronger at the start of every stroke
    slip = 0.35 + 0.65 * (0.5 + 0.5 * np.cos(ph)) ** 3
    rosin = (bp(w, 1300, 5200, 1) * 0.10 + bp(w, 350, 1300, 1) * 0.06) * slip * (0.5 + 1.8 * onset)
    y = (y + press * rosin) * grip * (1 + 0.05 * smooth_noise(r, n, 9))
    y = body(y, "viol")
    y = y + 0.35 * bp(y, 420, 620, 1) - 0.15 * bp(y, 1500, 2300, 1)
    return fade_tail(hp(y, 55), 0.12)


# ---------------------------------------------------------------------------
# skins
# ---------------------------------------------------------------------------

_MODES = [(m, k) for m in range(6) for k in range(1, 4)]
_Z01 = special.jn_zeros(0, 1)[0]
SKINS = {
    # name: strike radius, contact ms, ring s at the fundamental, noise lo, hi, noise s, noise gain, glide, shell Hz, shell
    "doum": (0.18, 1.6, 0.42, 250, 2600, 0.013, 0.45, 0.10, 0, 0.0),
    "tek": (0.93, 0.35, 0.16, 1500, 7500, 0.006, 0.62, 0.02, 0, 0.0),
    "ka": (0.88, 0.5, 0.09, 1100, 5200, 0.0045, 0.40, 0.01, 0, 0.0),
    "slap": (0.62, 0.30, 0.20, 700, 6500, 0.009, 0.80, 0.05, 0, 0.0),
    "barrel": (0.30, 2.0, 0.62, 180, 1900, 0.016, 0.38, 0.13, 236, 0.35),
    "barrel_rim": (0.97, 0.25, 0.10, 1300, 6000, 0.004, 0.42, 0.0, 612, 0.75),
    "tom": (0.42, 1.0, 0.30, 350, 3200, 0.010, 0.45, 0.09, 330, 0.25),
}
_skins = {}


def drum(r, f0, strike="doum", vel=1.0, ring=1.0):
    """One stroke on a drum of fundamental f0. Eight takes per kind and strength are made and reused."""
    v = round(float(np.clip(vel, 0.15, 1.25)) * 8) / 8
    take = int(r.integers(0, 5))
    key = (round(f0, 1), strike, v, ring, take)
    if key not in _skins:
        rr = np.random.default_rng([S.MASTER_SEED, 9100 + take, int(f0 * 10), sum(map(ord, strike)), int(v * 100)])
        rho, contact, tau0, nlo, nhi, ntau, ng, glide, shell_f, shell_g = SKINS[strike]
        rho = float(np.clip(rho + rr.uniform(-0.05, 0.05), 0.02, 0.98))
        tau0 *= ring
        n = ns(min(tau0 * 7 + 0.05, 2.6))
        t = tarr(n)
        bend = 1.0 + glide * v ** 1.5 * np.exp(-t / 0.030)
        base = TWO_PI * np.cumsum(f0 * bend) / SR
        y = np.zeros(n)
        tc = contact * 1e-3 * (1.3 - 0.4 * v)
        for m, k in _MODES:
            z = special.jn_zeros(m, k)[-1]
            ratio = z / _Z01
            f = f0 * ratio
            if f > 7000:
                continue
            a = abs(special.jv(m, z * rho)) / abs(special.jv(m + 1, z)) * np.exp(-(f * tc) ** 2 * 3.5)
            tau = tau0 * (0.62 if (m, k) == (0, 1) else 1.0) / ratio ** 0.85     # the piston mode radiates and dies first
            for det, share in ((-0.0035, 0.55), (0.0035, 0.45)):                 # no skin is evenly tensioned
                y += a * share * np.sin(ratio * (1 + det) * base + rr.uniform(-0.4, 0.4)) * np.exp(-t / (tau * rr.uniform(0.9, 1.1)))
        y /= max(np.max(np.abs(y)), 1e-9)
        y = np.tanh(1.9 * y) / np.tanh(1.9)
        w = rr.standard_normal(n)
        nz = bp(w, nlo, nhi) * np.exp(-t / ntau)
        nz /= max(np.max(np.abs(nz)), 1e-9)
        y += ng * (0.45 + 0.65 * v) * nz
        if shell_g:
            for j, ratio in enumerate((1.0, 1.83, 2.71, 4.2)):
                y += shell_g / (1 + j) * np.sin(TWO_PI * shell_f * ratio * rr.uniform(0.98, 1.02) * t) * np.exp(-t / (0.045 / (1 + 0.6 * j)))
        y *= 1 - np.exp(-t / 0.0006)
        y /= max(np.max(np.abs(y)), 1e-9)
        _skins[key] = fade_tail(y, 0.08)
    return _skins[key] * vel


# ---------------------------------------------------------------------------
# metal, glass, wood, stone
# ---------------------------------------------------------------------------


def bowl(r, f, vel=1.0, ring=2.6, hard=0.4, rub=0.0, bend=0.0):
    """A bowl. hard 0..1: felt to wood; rub: seconds of slow onset instead of a strike; bend: cents that the pitch dips
    while water swings in it."""
    n = ns(min(ring * 2.4 + rub, 8.0))
    t = tarr(n)
    y = np.zeros(n)
    for ratio, a, tm in ((1.0, 1.0, 1.0), (2.76, 0.42 + 0.3 * hard, 0.52), (5.18, 0.10 + 0.35 * hard, 0.27),
                         (8.16, 0.02 + 0.2 * hard, 0.15), (11.6, 0.10 * hard, 0.09)):
        if f * ratio > 11000:
            break
        beat = r.uniform(0.5, 1.6) * ratio ** 0.4
        env = np.exp(-t / (ring * tm * 0.5))
        for s, g in ((-0.5, 0.6), (0.5, 0.4)):
            y += a * g * np.sin(TWO_PI * (f * ratio + s * beat) * t + r.uniform(0, 1.2)) * env
    if rub:
        y *= np.sin(0.5 * np.pi * np.clip(t / rub, 0, 1)) ** 2
    else:
        y *= 1 - np.exp(-t / (0.004 - 0.003 * hard))
        y += (0.05 + 0.25 * hard) * S.filt(r.standard_normal(n), "bp", (900, 2600 + 5000 * hard)) * np.exp(-t / 0.004)
    if bend:
        y = warp(y, 2 ** (-bend * np.sin(TWO_PI * r.uniform(1.4, 2.2) * t) * np.exp(-t / 0.9) * np.clip(t / 0.08, 0, 1) / 1200))
    return fade_tail(y * vel, 0.4)


def gong(r, f, vel=1.0, ring=3.0, bloom=0.10):
    """Bronze plate: low modes at once, a shimmer of upper modes that opens a moment later."""
    n = ns(min(ring * 2.2, 8.0))
    t = tarr(n)
    y = np.zeros(n)
    ratios = [1.0, 1.52, 1.98, 2.44, 2.93, 3.41, 4.07, 4.72, 5.51, 6.3, 7.4, 8.6, 9.9]
    for i, ratio in enumerate(ratios):
        fr = f * ratio * r.uniform(0.992, 1.008)
        if fr > 9000:
            break
        tau = ring * 0.5 / (1 + 0.45 * i)
        a = 1.0 / (1 + 0.30 * i)
        on = 1 - np.exp(-t / (0.003 + bloom * min(i, 6) / 6 / max(vel, 0.3)))
        beat = r.uniform(0.6, 2.4)
        y += a * on * np.exp(-t / tau) * (np.sin(TWO_PI * fr * t + r.uniform(0, 6)) + 0.6 * np.sin(TWO_PI * (fr + beat) * t))
    y /= max(np.max(np.abs(y)), 1e-9)
    y += 0.25 * lp(r.standard_normal(n), 1500) * np.exp(-t / 0.008)
    return fade_tail(y * vel, 0.5)


def gong_swell(r, f, dur, vel=1.0):
    """A rolled plate that grows and is then choked."""
    n = ns(dur)
    t = tarr(n)
    u = t / dur
    y = np.zeros(n)
    for i, ratio in enumerate([1.0, 1.52, 1.98, 2.44, 2.93, 3.41, 4.07, 4.72, 5.51, 6.3, 7.4, 8.6]):
        fr = f * ratio
        if fr > 9000:
            break
        for det in (0.9975, 1.003):
            y += np.sin(TWO_PI * fr * det * t + r.uniform(0, 6)) / (1 + 0.22 * i) * u ** (1.2 + 0.25 * i)
    roll = 0.72 + 0.28 * np.sin(TWO_PI * np.cumsum(9 + 7 * u) / SR)
    y = y / np.max(np.abs(y)) + 0.35 * bp(r.standard_normal(n), 2200, 6500) * u ** 4
    return y * roll * u ** 1.6 * np.clip((dur - t) / 0.05, 0, 1) * vel


def clapper(r, f, vel=1.0, ring=0.05):
    """Hardwood clappers: two free bars that meet, a dry crack and a short woody body."""
    n = ns(0.3)
    t = tarr(n)
    y = np.zeros(n)
    for ratio, a, tau in ((1.0, 1.0, ring), (2.76, 0.6, ring * 0.45), (5.4, 0.3, ring * 0.22), (8.9, 0.12, ring * 0.12)):
        fr = f * ratio * r.uniform(0.985, 1.015)
        if fr < 14000:
            y += a * np.sin(TWO_PI * fr * t + r.uniform(0, 1)) * np.exp(-t / tau)
    y += 0.7 * bp(r.standard_normal(n), 1600, 8000) * np.exp(-t / 0.0018)
    second = ns(r.uniform(0.0008, 0.0025))
    y[second:] += 0.4 * y[:-second].copy()
    return fade_tail(y * (1 - np.exp(-t / 0.0002)) * vel * 0.8)


def stones(r, f, vel=1.0):
    n = ns(0.25)
    t = tarr(n)
    y = np.zeros(n)
    for ratio, a, tau in ((1.0, 1.0, 0.024), (1.47, 0.7, 0.020), (2.31, 0.5, 0.015), (3.87, 0.35, 0.010), (5.9, 0.2, 0.006)):
        y += a * np.sin(TWO_PI * f * ratio * r.uniform(0.98, 1.02) * t + r.uniform(0, 6)) * np.exp(-t / tau)
    y += 0.6 * bp(r.standard_normal(n), 2500, 9000) * np.exp(-t / 0.0025)
    return fade_tail(y * (1 - np.exp(-t / 0.0002)) * vel * 0.7)


def shaker(r, vel=1.0, dur=0.07, lo=3200, hi=8500):
    """Seeds in a gourd: a cloud of tiny collisions with a soft front."""
    n = ns(dur + 0.03)
    t = tarr(n)
    e = np.zeros(n)
    for ts in dur * r.beta(2.0, 3.0, 26):
        k = ns(ts)
        m = min(ns(0.006), n - k)
        e[k:k + m] += r.uniform(0.3, 1.0) * np.exp(-np.arange(m) / SR / 0.0014)
    y = bp(r.standard_normal(n), lo, hi) * e
    return fade_tail(y * vel * 0.4, 0.01)


# ---------------------------------------------------------------------------
# the kiln yard: reed, steel, clay, bellows
# ---------------------------------------------------------------------------


def reed_line(r, notes, bright=1.0, growl=0.25, vib=24.0, trills=0.5):
    """A phrase on a reed pipe. The bore is a cylinder closed by the reed, so the even partials are weak at the bottom of the
    spectrum and catch up above the pitch where the finger holes stop reflecting (about 1.4 kHz); blown harder, the reed
    beats against its lay and every partial rises faster than the one under it. Repeated notes are separated by a flick of the
    finger above, long ones begin a little flat and settle, and shake late and slowly."""
    n, t, lf, amp, onset = _line_contours(r, notes, 0.045, -65)
    # flicks: a repeated note is cut by the finger above, some long notes start with a mordent
    for i, (a, d, f, v, slur) in enumerate(notes):
        again = i > 0 and abs(notes[i - 1][2] - f) < 0.5
        if again or (d > 0.5 and not slur and r.random() < trills):
            for k in range(1 if again or d < 0.7 else 2):
                i0 = ns(a + 0.012 + 0.105 * k)
                m = ns(0.042)
                if i0 + m < n:
                    u = np.arange(m) / m
                    lf[i0:i0 + m] += (2.0 if again else 1.6) / 12 * np.sin(np.pi * np.clip(u * 1.15, 0, 1)) ** 0.7
    vibc, vam = _late_vibrato(r, notes, n, vib, 4.7, 0.34)
    lf = signal.fftconvolve(np.pad(lf, 200, "edge"), np.hanning(401) / np.sum(np.hanning(401)), "valid")[:n]
    f = 2 ** (lf + (vibc + 4.5 * smooth_noise(r, n, 2.2) - 16 * np.clip(0.8 - amp, 0, 0.5)) / 1200)
    ph = TWO_PI * np.cumsum(f) / SR
    press = np.clip(amp * (1 + 0.13 * vam + 0.05 * smooth_noise(r, n, 6)), 0, 1.3)
    y = np.zeros(n)
    # every tongued note bites and then relaxes: most of an accent is colour, a little of it is force
    bite = np.zeros(n)
    for i, (a, d, _f, v, slur) in enumerate(notes):
        if not slur or i == 0:
            i0 = ns(a)
            k = min(ns(d), n - i0)
            bite[i0:i0 + k] = v * np.exp(-np.arange(k) / SR / 0.14) * np.clip(np.arange(k) / SR / 0.02, 0, 1)
    open_ = (0.60 + 0.58 * bright * press) * (1 + 0.42 * bite)             # how far the reed opens the spectrum
    for k in range(1, 26):
        fk = k * f
        if fk.min() > 9000:
            break
        even = 1.0 if k % 2 else 0.16 + 0.62 / (1 + (1400.0 / fk) ** 4)
        a = even * np.exp(-0.46 * (k - 1) ** 0.86 / open_) / (1 + (fk / 3600.0) ** 4)
        y += a * np.sin(k * ph + 0.5 * k * k % 6.28 + 0.10 * vam * k ** 0.5)
    y *= press ** 1.15 * (1 + 0.45 * bite)
    # the throat: a slow roughness that comes with force
    rough = np.sin(TWO_PI * np.cumsum(33 * (1 + 0.06 * smooth_noise(r, n, 3))) / SR)
    y *= 1 + growl * np.clip(press - 0.72, 0, 1) * 1.6 * rough
    w = r.standard_normal(n)
    slit = 0.3 + 0.7 * (0.5 + 0.5 * np.sin(ph)) ** 2                       # air passes while the reed is open
    y += (bp(w, 900, 4200, 1) * 0.055 + bp(w, 300, 900, 1) * 0.03) * slit * press ** 0.8 * (1 + 0.3 * smooth_noise(r, n, 14))
    y += onset * (0.30 * bp(r.standard_normal(n), 700, 2600) + 0.10 * np.sin(3.02 * ph))     # the reed catches
    y = y + 0.9 * bp(y, 480, 820, 1) + 0.55 * bp(y, 1150, 1700, 1) - 0.25 * bp(y, 2500, 4500, 1)
    return fade_tail(hp(y, 160, 1), 0.1)


# modes of an anvil: frequency over the first, and how far the edge of the face, its middle and the horn move in each (signed,
# over the rms of the mode). Written by anvil_modes(); a solid keeps these ratios at any size.
ANVIL = (
    (1.0, 0.58, 0.47, -4.21),
    (1.2, 0.71, 0.0, 0.0),
    (1.292, 0.59, 0.5, -0.78),
    (1.831, 1.24, 0.0, 0.0),
    (1.896, 0.68, 0.24, -0.5),
    (2.028, 0.62, 0.94, 0.18),
    (2.419, 1.01, 0.0, 0.0),
    (2.502, 0.27, 0.0, 0.0),
    (2.668, 0.08, -0.61, 0.94),
    (3.034, 0.29, 0.0, 0.0),
    (3.083, 0.6, 0.7, 0.01),
    (3.52, 0.89, 0.0, 0.0),
    (3.581, 1.15, -0.16, -1.76),
    (3.86, 1.47, 0.0, 0.0),
    (4.185, 2.04, 1.38, -1.96),
)


def _hex8(h, young=205e9, nu=0.29, rho=7850.0):
    """Stiffness and mass of a steel cube of edge h with eight nodes and incompatible modes, so that it bends freely."""
    lam, mu = young * nu / ((1 + nu) * (1 - 2 * nu)), young / (2 * (1 + nu))
    d = np.zeros((6, 6))
    d[:3, :3] = lam
    d[range(3), range(3)] += 2 * mu
    d[range(3, 6), range(3, 6)] = mu
    c = np.array([[i, j, k] for k in (-1, 1) for j in (-1, 1) for i in (-1, 1)], float)

    def strain(g):
        b = np.zeros((6, 3 * len(g)))
        for i, (x, y, z) in enumerate(g):
            b[(0, 3, 5), 3 * i] = x, y, z
            b[(1, 3, 4), 3 * i + 1] = y, x, z
            b[(2, 4, 5), 3 * i + 2] = z, y, x
        return b

    kuu, kua, kaa, mass = np.zeros((24, 24)), np.zeros((24, 9)), np.zeros((9, 9)), np.zeros((24, 24))
    vol = (h / 2) ** 3
    for q in c / np.sqrt(3):
        t = 1 + c * q
        grad = np.stack([c[:, 0] * t[:, 1] * t[:, 2], c[:, 1] * t[:, 0] * t[:, 2], c[:, 2] * t[:, 0] * t[:, 1]], 1) / 8 / (h / 2)
        bu, ba = strain(grad), strain(np.diag(-2 * q) / (h / 2))
        kuu += bu.T @ d @ bu * vol
        kua += bu.T @ d @ ba * vol
        kaa += ba.T @ d @ ba * vol
        shape = np.kron(np.prod(t, axis=1) / 8, np.eye(3))
        mass += rho * shape.T @ shape * vol
    return kuu - kua @ np.linalg.solve(kaa, kua.T), mass


def anvil_modes(h=0.01, count=15):
    """Free vibration of an anvil 44 cm long and 21 cm high, of cubes of edge h: rows for ANVIL and the first mode in Hz.
    Only modes that the hammer can reach (they move the face up and down). python3 tools/audio/instruments.py prints them."""
    from scipy import sparse
    from scipy.sparse.linalg import eigsh
    size, top = (0.44, 0.10, 0.21), 0.21
    nx, ny, nz = (int(round(b / h)) for b in size)
    x, y, z = np.meshgrid(*[(np.arange(k) + 0.5) * h for k in (nx, ny, nz)], indexing="ij")
    u, y = x / size[0], np.abs(y - 0.05)                                   # 0 the heel .. 1 the tip of the horn
    block = (u < 0.62) & (z > top - 0.075) & ~((u < 0.2) & (z < top - 0.045 - 0.03 * u / 0.2))
    horn = (u >= 0.62) & (np.hypot(y, z - (top - 0.05)) < 0.045 * np.sqrt(np.clip((1 - u) / 0.38, 0, 1)))
    waist = (z <= top - 0.075) & (z > 0.05) & (y < 0.036) & (np.abs(u - 0.41) < 0.13 + 0.08 * np.clip((z - 0.08) / 0.06, 0, 1))
    foot = (z <= 0.05) & (u > 0.14) & (u < 0.68)
    el = np.argwhere(block | horn | waist | foot)
    corner = np.stack([((el[:, 0] + i) * (ny + 1) + el[:, 1] + j) * (nz + 1) + el[:, 2] + k for k in (0, 1) for j in (0, 1) for i in (0, 1)], 1)
    used, conn = np.unique(corner, return_inverse=True)
    pos = np.stack([used // ((ny + 1) * (nz + 1)), used // (nz + 1) % (ny + 1), used % (nz + 1)], 1) * h
    dof = (conn.reshape(len(el), 8)[:, :, None] * 3 + np.arange(3)).reshape(len(el), 24)
    ke, me = _hex8(h)
    at = np.repeat(dof, 24, 1).ravel(), np.tile(dof, (1, 24)).ravel()
    k, m = (sparse.csc_matrix((np.tile(e.ravel(), len(el)), at)) for e in (ke, me))
    lam, v = eigsh(k, 46, m, sigma=-(TWO_PI * 300) ** 2, v0=np.ones(k.shape[0]))
    f = np.sqrt(np.maximum(lam, 0)) / TWO_PI
    spots = [int(np.argmin(np.sum((pos - np.array(p)) ** 2, 1))) for p in ((0.21, 0.09, top), (0.17, 0.05, top), (0.36, 0.05, 0.19))]
    rows = []
    for i in range(6, len(f)):
        g = v[:, i] / np.sqrt(np.mean(v[:, i] ** 2))
        w = [g[3 * j + 2] for j in spots]
        if max(abs(w[0]), abs(w[1])) > 0.25:
            rows.append((f[i], *(q * np.sign(w[0]) for q in w)))
    return [(round(q[0] / rows[0][0], 3), *(round(float(c), 2) for c in q[1:])) for q in rows[:count]], rows[0][0]


_steel = {}


def anvil(r, f, vel=1.0, hot=False, ring=1.0, spot=0):
    """A blow on an anvil whose loudest partial (the second of the table) is f. hot: on glowing iron, which gives way: a longer contact,
    no top, a ring that the piece chokes; else the light tap of the resting hammer on the bare face. spot 0 the edge, 1 the middle."""
    v = round(float(np.clip(vel, 0.2, 1.2)) * 8) / 8
    take = int(r.integers(0, 6))
    key = (round(f, 1), v, hot, round(ring, 2), spot, take)
    if key not in _steel:
        rr = np.random.default_rng([S.MASTER_SEED, 9700 + take, int(f * 10), int(v * 100) + 1000 * hot, int(ring * 100), spot])
        n = ns((0.9 if hot else 2.4) * ring)
        t = tarr(n)
        y = np.zeros(n)
        contact = (0.00095 if hot else 0.00026) * (1.25 - 0.35 * v)       # half a sine of force, this long
        for i, (ratio, *at) in enumerate(ANVIL):
            fr = f * ratio / ANVIL[1][0] * (1 + rr.uniform(-0.0012, 0.0012))
            if fr > 13500:
                continue
            x = fr * contact
            force = abs(np.cos(np.pi * x) / max(abs(1 - 4 * x * x), 0.05))
            a = (at[spot] + rr.normal(0, 0.22)) * force / ratio ** 0.35       # he never hits the same place twice
            tau = ring * (0.075 if hot else 0.42) / (1 + 0.55 * (ratio - 1)) * (0.45 if i == 0 else 1.0)     # the stump eats the lowest
            y += a * np.sin(TWO_PI * fr * t) * np.exp(-t / tau)
        y /= max(np.max(np.abs(y)), 1e-9)
        w = rr.standard_normal(n)
        # face of the hammer, stump under the anvil, scale that jumps off
        y += (0.55 if hot else 0.22) * bp(w, 500 if hot else 1400, 2600 if hot else 6500) * np.exp(-t / (0.0045 if hot else 0.0012))
        y += (0.75 if hot else 0.12) * np.sin(TWO_PI * 148 * t * (1 + 0.10 * np.exp(-t / 0.02))) * np.exp(-t / 0.045)
        y *= 1 - np.exp(-t / 0.00012)
        y /= max(np.max(np.abs(y)), 1e-9)
        _steel[key] = fade_tail(y, 0.12)
    return _steel[key] * vel


# A clay pot drum with a side hole and a neck, measured by laser vibrometry (B. E. Anderson and others, J. Acoust. Soc.
# Am. 133, 1718, 2013): air at 73 Hz with one hole covered, 113 with the other, 137 with both open; walls at the frequencies below,
# the first strongest when struck in the middle, the second beside the hole. Ratios are to the open pot.
POT_AIR = (73 / 137, 113 / 137, 1.0)
POT_WALL = tuple(x / 137 for x in (556, 970, 1108, 1378, 1470, 1644, 1898))
POT_MIDDLE = (1.0, 0.12, 0.55, 0.25, 0.2, 0.4, 0.14)
POT_HOLE = (0.12, 1.0, 0.3, 0.45, 0.4, 0.2, 0.42)
_pots = {}


def jar(r, f, kind="low", vel=1.0, ring=1.0):
    """One stroke on a clay jar whose open pot sounds at f. low: palm on the side hole with the neck covered, lifted at once, so that
    the note climbs; open: both holes free; wall: a finger in the middle; neck: a ring finger beside the hole; slap: flat hand."""
    v = round(float(np.clip(vel, 0.2, 1.2)) * 8) / 8
    take = int(r.integers(0, 5))
    key = (round(f, 1), kind, v, round(ring, 2), take)
    if key not in _pots:
        rr = np.random.default_rng([S.MASTER_SEED, 9900 + take, int(f * 10), sum(map(ord, kind)), int(v * 100), int(ring * 100)])
        n = ns(0.75 * ring + 0.1)
        t = tarr(n)
        air, tau_a, wall, tau_w, shape, slap, contact = {
            "low": (1.0, 0.17, 0.30, 0.030, POT_HOLE, 0.30, 0.0011), "open": (0.85, 0.11, 0.42, 0.034, POT_HOLE, 0.32, 0.0008),
            "wall": (0.05, 0.05, 1.0, 0.050, POT_MIDDLE, 0.16, 0.00035), "neck": (0.08, 0.05, 1.0, 0.042, POT_HOLE, 0.20, 0.00028),
            "slap": (0.50, 0.07, 0.85, 0.028, POT_HOLE, 0.75, 0.0005)}[kind]
        lift = 1 / (1 + np.exp(-(t - rr.uniform(0.028, 0.042)) / 0.009))
        ratio = POT_AIR[0] + (POT_AIR[1] - POT_AIR[0]) * lift if kind == "low" else 1.0 - 0.05 * np.exp(-t / 0.02) * v
        ph = TWO_PI * np.cumsum(f * ratio * np.ones(n)) / SR
        y = air * (np.sin(ph) + 0.16 * np.sin(2 * ph) + 0.07 * np.sin(3 * ph)) * np.exp(-t / (tau_a * ring)) * (1 - np.exp(-t / 0.0025))
        w = np.zeros(n)
        for q, g in zip(POT_WALL, shape):
            fr = f * q * rr.uniform(0.985, 1.015)
            x = fr * contact * (1.2 - 0.3 * v)
            a = g * rr.uniform(0.75, 1.2) * abs(np.cos(np.pi * x) / max(abs(1 - 4 * x * x), 0.05))
            w += a * np.sin(TWO_PI * fr * t + rr.uniform(0, 0.6)) * np.exp(-t / (tau_w * ring * (4.06 / q) ** 0.6))
        y += wall * w / max(np.max(np.abs(w)), 1e-9)
        z = bp(rr.standard_normal(n), 500, 5200, 1) * np.exp(-t / (0.007 if kind == "slap" else 0.0035))
        y += slap * z / max(np.max(np.abs(z)), 1e-9) * (0.5 + 0.6 * v)
        y *= 1 - np.exp(-t / 0.0002)
        _pots[key] = fade_tail(y / max(np.max(np.abs(y)), 1e-9), 0.06)
    return _pots[key] * vel


def tongue(r, f, vel=1.0, ring=2.2, hard=0.35):
    """A metal tongue riveted at one end. Its overtones lie near 5 and 14 times the note (as measured on thumb pianos by McNeil
    and Mitran, J. Acoust. Soc. Am. 123, 2008), short beside it; the frame adds a little of the plain octave and twelfth."""
    n = ns(min(ring * 2.0, 6.0))
    t = tarr(n)
    y = np.zeros(n)
    for ratio, a, tm in ((1.0, 1.0, 1.0), (2.0, 0.10, 0.5), (3.0, 0.05, 0.35), (5.0 * r.uniform(0.99, 1.02), 0.22 + 0.4 * hard, 0.16),
                         (14.0 * r.uniform(0.99, 1.02), 0.16 * hard, 0.05)):
        if f * ratio > 11000:
            break
        y += a * np.sin(TWO_PI * f * ratio * t) * np.exp(-t / (ring * tm * 0.42))
        if ratio == 1.0:
            y += 0.35 * np.sin(TWO_PI * (f + r.uniform(0.5, 1.3)) * t + 0.7) * np.exp(-t / (ring * 0.36))
    y *= 1 - np.exp(-t / (0.0022 - 0.0016 * hard))
    y += 0.20 * hard * bp(r.standard_normal(n), 900, 3800) * np.exp(-t / 0.0025)
    return fade_tail(y / np.max(np.abs(y)) * vel, 0.3)


def bellows(r, draw, blow, vel=1.0):
    """One stroke of a leather bellows: the flap knocks, air is drawn in dull and narrow, the flap shuts, and the same air leaves
    through the pipe into the fire, wider and lower as it slackens."""
    n = ns(draw + blow + 0.1)
    t = tarr(n)
    w, w2 = r.standard_normal(n), r.standard_normal(n)
    turb = 1 + 0.35 * smooth_noise(r, n, 9)
    u1, u2 = np.clip(t / draw, 0, 1), np.clip((t - draw) / blow, 0, 1)
    e1 = np.sin(np.pi * u1) ** 1.3 * (t < draw)
    e2 = np.where(t >= draw, np.clip(u2 / 0.10, 0, 1) ** 0.7 * (1 - u2) ** 1.4, 0)
    y = 0.30 * bp(w, 420, 1100) * e1 + (0.85 * bp(w2, 230, 760) + 0.16 * bp(w2, 760, 1900) * (1 - u2)) * e2
    y *= turb
    for at, g in ((0.0, 0.10), (draw, 0.17)):                              # leather flap on wood
        k = ns(at + 0.004)
        m = ns(0.08)
        if k + m < n:
            tt = tarr(m)
            knock = np.sin(TWO_PI * 210 * tt) * np.exp(-tt / 0.012) + 0.5 * np.sin(TWO_PI * 515 * tt) * np.exp(-tt / 0.007)
            y[k:k + m] += g * knock
    return fade_tail(y * vel, 0.05)


def furnace(r, f, dur, breath, vel=1.0):
    """A low drone as a fire makes in its flue: partials of f that a slow breath (cycles a second) opens and closes, and a rumble that
    takes the colour of the same flue. Enters and leaves over half a second."""
    n = ns(dur)
    t = tarr(n)
    open_ = 0.5 - 0.5 * np.cos(TWO_PI * breath * t + 0.8) + 0.12 * smooth_noise(r, n, 1.5)
    ph = TWO_PI * np.cumsum(f * 2 ** (3 * smooth_noise(r, n, 0.8) / 1200)) / SR
    y = np.zeros(n)
    for k in range(1, 15):
        flicker = 1 + 0.22 * smooth_noise(r, n, 3 + 0.5 * k)
        y += k ** -0.9 * np.exp(-0.30 * (k - 1) * (1.35 - 0.8 * open_)) * flicker * np.sin(k * ph + r.uniform(0, 6))
    w = r.standard_normal(n)
    y = y / 2.2 + 0.30 * (bp(w, f * 1.6, f * 2.6, 1) + 0.6 * bp(w, f * 4, f * 7, 1) * open_) * (1 + 0.4 * smooth_noise(r, n, 11))
    env = np.clip(t / 0.5, 0, 1) * np.clip((dur - t) / 0.5, 0, 1)
    return y * (0.48 + 0.52 * np.clip(open_, 0, 1)) * np.sin(0.5 * np.pi * env) * vel


# ---------------------------------------------------------------------------
# rooms
# ---------------------------------------------------------------------------

ROOMS = {
    # size m, listener and source as fractions, wall reflection, tail RT60 by band, early/late balance, pre-delay s
    "court": ((26, 9, 30), 0.74, {125: 1.15, 250: 1.30, 500: 1.35, 1000: 1.25, 2000: 1.00, 4000: 0.70, 8000: 0.40}, 0.60),
    "cistern": ((17, 11, 22), 0.90, {125: 2.10, 250: 2.70, 500: 2.90, 1000: 2.60, 2000: 1.90, 4000: 1.10, 8000: 0.50}, 0.45),
    "kiln": ((21, 7, 18), 0.70, {125: 0.75, 250: 0.90, 500: 1.05, 1000: 1.00, 2000: 0.80, 4000: 0.50, 8000: 0.28}, 0.68),    # clay walls, open sky
    "hall": ((19, 10, 24), 0.80, {125: 1.90, 250: 2.10, 500: 2.15, 1000: 2.00, 2000: 1.60, 4000: 1.05, 8000: 0.55}, 0.40),
}


@lru_cache(maxsize=None)
def room_ir(name: str) -> np.ndarray:
    """(2, n) impulse response, unit energy per channel, no direct sound."""
    (lx, ly, lz), refl, rts, early_share = ROOMS[name]
    r = np.random.default_rng([S.MASTER_SEED, 5200 + sum(map(ord, name))])
    n = ns(max(rts.values()) * 1.15)
    t = tarr(n)
    src = np.array([lx * 0.44, ly * 0.22, lz * 0.38])
    ear = np.array([lx * 0.52, ly * 0.17, lz * 0.66])
    early = np.zeros((2, n))
    direct = np.linalg.norm(src - ear)
    for ix in range(-3, 4):
        for iy in range(-2, 3):
            for iz in range(-3, 4):
                order = abs(ix) + abs(iy) + abs(iz)
                if order == 0 or order > 4:
                    continue
                img = np.array([ix * lx + (src[0] if ix % 2 == 0 else lx - src[0]),
                                iy * ly + (src[1] if iy % 2 == 0 else ly - src[1]),
                                iz * lz + (src[2] if iz % 2 == 0 else lz - src[2])])
                for ch, off in enumerate((-0.17, 0.17)):
                    v = img - (ear + np.array([off, 0, 0]))
                    d = np.linalg.norm(v)
                    side = v[0] / d * (-1 if ch == 0 else 1)
                    g = refl ** order / d * (0.72 + 0.28 * side)
                    k = (d - direct) / 343.0 * SR
                    i = int(k)
                    if i + 40 >= n:
                        continue
                    w = 6 + 3 * order                       # each bounce rounds the click
                    h = np.hanning(w + 2)[1:-1]
                    early[ch, i:i + w] += g * h / h.sum() * r.choice([1, 1, -1])
    early /= np.sqrt(np.mean(np.sum(early ** 2, axis=1)))
    late = np.zeros((2, n))
    for ch in range(2):
        for fc, rt in rts.items():
            w = S.filt(r.standard_normal(n), "bp", (fc / 1.41, fc * 1.41), 2)
            late[ch] += w * np.exp(-6.9078 * t / rt) * (fc / 1000.0) ** -0.18
        late[ch] *= 1 - np.exp(-(t / 0.045) ** 1.5)
        late[ch] /= np.sqrt(np.sum(late[ch] ** 2))
    ir = np.sqrt(early_share) * early + np.sqrt(1 - early_share) * late
    ir = np.stack([S.filt(c, "hp", 150, 2) for c in ir])     # no low mud from the room
    ir *= np.clip((n / SR - t) / 0.1, 0, 1)
    return ir / np.sqrt(np.sum(ir ** 2, axis=1, keepdims=True))


if __name__ == "__main__":
    table, first = anvil_modes()
    print(f"first mode {first:.0f} Hz")
    for row in table:
        print(f"    {row},")
