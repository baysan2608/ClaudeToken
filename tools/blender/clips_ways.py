"""How each element walks at fighting distance: strafe left and right, forward, back. Earth slides wide and flat, Water crosses its feet and turns,
Fire hops in pairs on the balls of the feet, Air goes edge on along a circle. Drawn for the legs, hips, trunk and hands together;
LocomotionBlender (WAYS, STRIDE_OF, LIFTS_OF) shows them instead of the shared strafe while there is a rival.

The feet are planted as in fighter_clips.gait: a sole on the floor moves back at exactly the speed of the clip. Here each foot has its own moment
of touching down and its own way through the air."""
import math

from fighter_clips import _reg, _ss
from fighter_dsl import ClipDef, Fd, Hd

TAU = 2 * math.pi
FPS = 30.0


def _foot(ph, td, s, v, T, d, lane, yaw, land, push, lift, arc, late=0.5, ball=0.0):
    """One foot at phase ph. td: touches down, s: share of the cycle on the floor, land/push: pitch at touching down and pushing off (- = on the ball),
    ball: pitch held in between, arc: (x, y) m it swings out of the straight line."""
    phi = (ph - td) % 1.0
    a = v * T * s / 2.0
    heel, toe = -0.075, 0.135
    z, bx, by = 0.0, 0.0, 0.0
    if phi < s:
        u = phi / s
        o = a * (1 - 2 * u)
        pitch = land + (ball - land) * _ss(u / 0.16) + (push - ball) * _ss((u - 0.55) / 0.45)
        pv = toe if land < 0 or ball < 0 else (heel + (toe - heel) * _ss((u - 0.16) / 0.35) if land > 0 or push < 0 else 0.0)
    else:
        u = (phi - s) / (1 - s)
        ts, w = (1 - s) * T, _ss((u - 0.10) / 0.80)
        r = 0.045
        o = (-a - v * r * math.tanh(u * ts / r)) * (1 - w) + (a + v * r * math.tanh((1 - u) * ts / r)) * w
        z = lift * math.sin(math.pi * u ** (1.5 - late))
        pitch = push * (1 - _ss(u / 0.5)) + land * _ss((u - 0.5) / 0.5)
        p1 = toe if land < 0 or ball < 0 else (heel if land > 0 or push < 0 else 0.0)
        p0 = toe if push < 0 else p1
        pv = p0 + (p1 - p0) * _ss((u - 0.3) / 0.5)
        k = math.sin(math.pi * u)
        bx, by = arc[0] * k, arc[1] * k
    ya = math.radians(yaw)
    x, y = lane[0] + d[0] * o + bx, lane[1] + d[1] * o + by
    return Fd(x=x + pv * math.sin(ya), y=y + pv * math.cos(ya), lift=z, yaw=yaw, pitch=pitch, pv=pv)


def _mirrored(spec):
    def h(q):
        r = dict(q)
        for k in ("p", "f", "m", "e"):
            r[k] = (-q[k][0], q[k][1], q[k][2])
        return r

    def f(q):
        return dict(q, x=-q["x"], yaw=-q["yaw"])
    out = {k: (v[0], -v[1], -v[2]) for k, v in spec.items() if k in ("hips", "spine", "chest", "neck", "head")}
    out["hp"] = (-spec["hp"][0], spec["hp"][1], spec["hp"][2])
    out["sl"], out["sr"] = spec["sr"], spec["sl"]
    out["hl"], out["hr"] = h(spec["hr"]), h(spec["hl"])
    out["fl"], out["fr"] = f(spec["fr"]), f(spec["fl"])
    return out


def _turned(hips, spine, chest, pitch=0.0, roll=0.0, chin=0.0, look=1.0):
    """The trunk with its turns, and a head that looks at the rival all the same."""
    y = (hips + spine + chest) * look
    return dict(hips=(0, roll, hips), spine=(pitch * 0.5, -roll * 0.6, spine), chest=(pitch * 0.5, -roll * 0.4, chest),
                neck=(-pitch * 0.5 + chin * 0.5, 0, -y * 0.45), head=(-pitch * 0.5 + chin * 0.5, 0, -y * 0.55))


def R(p, f, m, e):
    return Hd(p=p, f=f, m=m, e=e, sp="rt")


# ------------------------------------------------------------------ the four ways; each returns the pose at phase ph for a step to the left, forward or back
def earth(ph, v, T, way):
    s = 0.70
    side = way == "side"
    d = {"side": (1, 0), "fwd": (0, 1), "back": (0, -1)}[way]
    lane = 0.33 if side else 0.27
    spec = {}
    for c, sx, td in (("fl", 1, 0.0), ("fr", -1, 0.5)):
        spec[c] = _foot(ph, td, s, v, T, d, (sx * lane, 0.03), sx * 34, 0, 0, 0.022, (0, 0), late=0.35)
    hit = max(math.exp(-((ph % 0.5) / 0.07)), math.exp(-((0.5 - ph % 0.5) / 0.02)))        # set down hard: the knees take it, the shoulders stay level
    spec.update(hp=(0.045 * math.cos(TAU * (ph - 0.35)) if not side else 0.0, -0.02, -0.262 - 0.016 * hit), sl=(-5, 4), sr=(-5, 4))
    spec.update(_turned(0, 0, 0, pitch=7))
    for ch, sx, k in (("hl", 1, 0.0), ("hr", -1, 0.5)):                             # each palm presses down over the foot that takes the weight
        q = 0.5 + 0.5 * math.cos(TAU * (ph - k - 0.08))
        spec[ch] = R((sx * (0.36 + 0.07 * q), 0.27 + 0.10 * (1 - q), 0.92 - 0.17 * q - 0.02 * hit), (0.35 * sx, 1, 0.25), (0, 0.2, -1), (1.0 * sx, -0.5, 0.0))
    return spec


def water(ph, v, T, way):
    s = 0.62
    c, sn = math.cos(TAU * ph), math.sin(TAU * ph)
    spec = {}
    if way == "side":                              # to the left: the right foot crosses in front, the left one passes behind
        d = (1, 0)
        spec["fl"] = _foot(ph, 0.0, s, v, T, d, (0.03, -0.13), 26, 7, -20, 0.06, (0, -0.09))
        spec["fr"] = _foot(ph, 0.5, s, v, T, d, (-0.03, 0.15), 12, 8, -22, 0.06, (0, 0.10))
        turn = 2 - 24 * math.cos(TAU * (ph - 0.03))
    else:                                          # on one line, each foot comes round the other
        d = (0, 1 if way == "fwd" else -1)
        h = (10, -24) if way == "fwd" else (-14, -14)
        spec["fl"] = _foot(ph, 0.0, s, v, T, d, (-0.045, 0.0), 14, h[0], h[1], 0.06, (0.13, 0))
        spec["fr"] = _foot(ph, 0.5, s, v, T, d, (0.045, 0.0), -14, h[0], h[1], 0.06, (-0.13, 0))
        turn = -22 * math.cos(TAU * (ph - 0.03)) * (1 if way == "fwd" else -1)
    spec["hp"] = (0.03 * sn if way != "side" else 0.0, 0.0, -0.165)
    late = 2 - 24 * math.cos(TAU * (ph - 0.16))                                      # the trunk comes after the hips, the hands after the trunk
    spec.update(_turned(turn, late * 0.45, late * 0.45, pitch=2, roll=5 * sn))
    spec["sl"], spec["sr"] = (0, 0), (0, 0)
    for ch, sx, k in (("hl", 1, 0.26), ("hr", -1, 0.76)):                            # two hands that turn round one another, one high and out, one low
        q = TAU * (ph - k)
        x, z = math.sin(q), math.cos(q)
        spec[ch] = R((0.10 * sx + 0.34 * x, 0.36 + 0.10 * z, 1.07 + 0.25 * z), (0.5 * x, 1, 0.5 * z), (-0.4 * sx, 0.2, -1.0), (0.9 * sx, -0.4, -0.7))
    return spec


def fire(ph, v, T, way):
    s = 0.62
    spec = {}
    d = {"side": (1, 0), "fwd": (0, 1), "back": (0, -1)}[way]
    first = {"side": (0.0, 0.14), "fwd": (0.0, 0.14), "back": (0.14, 0.0)}[way]     # the foot on the side he goes to leaves and lands first, the other hops after it
    for c, sx, td, lane, yaw in (("fl", 1, first[0], (0.135, 0.17), -6), ("fr", -1, first[1], (-0.135, -0.19), -34)):
        spec[c] = _foot(ph, td, s, v, T, d, lane, yaw, -20, -30, 0.045, (0, 0), ball=-17)
    up = math.cos(TAU * (ph - 0.87))                                                 # highest while both feet are off
    spec["hp"] = (0.0, 0.04, -0.130 + 0.016 * up + 0.008 * math.cos(2 * TAU * (ph - 0.87)))
    spec.update(_turned(-26, -5, -5, pitch=17, chin=9))
    spec["sl"], spec["sr"] = (7, 5), (7, 5)
    b = 0.018 * math.cos(TAU * (ph - 0.95))
    j = max(math.cos(TAU * (ph - 0.35)), 0.0) ** 2                                   # the lead fist feels its way out and comes back with the hop
    spec["hl"] = Hd(p=(-0.05, 0.27 + 0.13 * j, 0.10 + b - 0.02 * j), f=(-0.15, 0.35, 1.0), m=(-0.7, -0.6, 0.0), e=(0.1, 0.25, -1.0))
    spec["hr"] = Hd(p=(-0.06, 0.18, 0.09 + b), f=(0.15, 0.35, 1.0), m=(0.7, -0.6, 0.0), e=(-0.1, 0.25, -1.0))
    return spec


def air(ph, v, T, way):
    s = 0.58
    c, sn = math.cos(TAU * ph), math.sin(TAU * ph)
    spec = {}
    if way == "side":                              # to the left, turned to where he goes: a walk round the rival
        d = (1, 0)
        spec["fl"] = _foot(ph, 0.0, s, v, T, d, (0.02, -0.035), 66, -20, -36, 0.085, (0, -0.13))
        spec["fr"] = _foot(ph, 0.5, s, v, T, d, (0.02, 0.045), 54, -20, -36, 0.085, (0, 0.13))
        spec.update(_turned(44 - 5 * c, 8, 10, pitch=-5, roll=-3))
        near, far = "hr", "hl"
        n, m = -1, 1
    else:                                          # side on, the left shoulder to the rival, foot past foot
        d = (0, 1 if way == "fwd" else -1)
        spec["fl"] = _foot(ph, 0.0, s, v, T, d, (0.035, 0.02), -30, -20, -34, 0.085, (0.13, 0))
        spec["fr"] = _foot(ph, 0.5, s, v, T, d, (-0.035, 0.02), -58, -20, -34, 0.085, (-0.13, 0))
        spec.update(_turned(-44 - 5 * c, -8, -8, pitch=-5, roll=3))
        near, far = "hl", "hr"
        n, m = 1, -1
    spec["hp"] = (0.0, 0.0, -0.045 + 0.012 * math.cos(2 * TAU * (ph - 0.30)))
    spec["sl"], spec["sr"] = (4, 0), (4, 0)
    f = 0.075 * math.sin(TAU * ph)                                                   # one arm lies on the wind towards him, one behind
    spec[near] = R((0.02 * n, 0.56 + 0.05 * c, 1.26 + f), (0.0, 1, 0.55), (0.0, 0.5, -1), (n * 0.6, -0.2, -0.9))
    spec[far] = R((m * 0.50, -0.24 - 0.05 * c, 1.36 - f), (m * 1.0, -0.4, 0.35), (0.0, 0.2, -1), (m * 0.5, 0.2, -0.9))
    return spec


WAYS = {   # cycle s, strides m: side, forward, back
    "earth": (earth, 0.66, 0.60, 0.96, 0.86),
    "water": (water, 1.00, 1.24, 1.24, 1.06),
    "fire": (fire, 0.50, 0.62, 0.66, 0.60),
    "air": (air, 0.90, 1.20, 1.24, 1.08),
}

for _el, (_fn, _T, _side, _fwd, _back) in WAYS.items():
    for _name, _way, _stride, _d in (("strafe_l", "side", _side, (1, 0)), ("strafe_r", "side", _side, (-1, 0)), ("walk", "fwd", _fwd, (0, 1)), ("walk_back", "back", _back, (0, -1))):
        _keys = []
        _n = int(round(_T * FPS))
        for _f in range(_n):
            if _name == "strafe_r":
                _spec = _mirrored(_fn((_f / _n + (0.0 if _el == "fire" else 0.5)) % 1.0, _stride / _T, _T, _way))
            else:
                _spec = _fn(_f / _n, _stride / _T, _T, _way)
            _keys.append((_f / FPS, _spec, "lin"))
        _cd = ClipDef(f"{_name}_{_el}", _T, True, {}, _keys, None,
                      f"The way {_el.capitalize()} goes at fighting distance. Loop for {_stride / _T:.2f} m/s, stride {_stride:.2f} m; the soles on the floor move back at exactly that speed.",
                      lag={"neck": 1.0, "head": 1.0}, extra=dict(auto_hips=True))
        _cd.extra.update(stride=_stride, speed=_stride / _T, dir=_d)
        _reg(_cd)
