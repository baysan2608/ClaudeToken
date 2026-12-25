"""One face per outfit.  All heads share one sculpt; each outfit wears its own copy, bent by a smooth displacement field after
unwrapping and weighting (so sculpt, UV cuts and rig stay common) and painted differently (brows, stubble, lips, lines, iris).

Coordinates: A frame (x = left, y = forward, z = up), metres; handles are given for the left half and mirrored."""
import numpy as np

from sdf import F, sstep

# push: (centre, radii, displacement); width: (z centre, z radius, relative change of x)
FACES = {
    # late twenties, even features, a day's stubble
    "player": dict(
        push=[((0.0, 0.080, 1.530), (0.030, 0.030, 0.018), (0, 0.0010, 0.0005))],
        width=[(1.552, 0.028, 0.015)],
        stubble=0.42, brow=dict(w=1.0, dark=0.91, arch=0.0, tilt=0.0), lip=((0.80, 0.56, 0.52), 0.70), iris=((0.085, 0.045, 0.022), (0.190, 0.105, 0.048))),
    # heavy jaw, broad nose, deep brow, furrowed forehead
    "mason": dict(
        push=[((0.0135, 0.0930, 1.5945), (0.013, 0.018, 0.012), (0.0036, 0.0005, 0)), ((0.0, 0.1030, 1.6000), (0.014, 0.014, 0.014), (0, 0.0010, -0.0012)),
              ((0.0250, 0.0780, 1.6560), (0.034, 0.018, 0.010), (0, 0.0042, -0.0016)), ((0.0, 0.0800, 1.5300), (0.032, 0.030, 0.018), (0, 0.0034, -0.0034)),
              ((0.0, 0.0910, 1.5650), (0.024, 0.014, 0.012), (0, 0.0020, 0)), ((0.0, 0.0880, 1.6280), (0.010, 0.014, 0.016), (0.0016, 0, 0))],
        width=[(1.548, 0.036, 0.085), (1.665, 0.050, 0.030)],
        stubble=0.85, brow=dict(w=1.30, dark=0.965, arch=-0.0010, tilt=-0.0010), lip=((0.74, 0.52, 0.48), 0.60), iris=((0.050, 0.026, 0.014), (0.110, 0.058, 0.028)),
        lines=0.85),
    # oval, soft jaw, small nose, full lips, eyes that rise outwards
    "tide": dict(
        push=[((0.0120, 0.0930, 1.5945), (0.011, 0.016, 0.011), (-0.0026, -0.0006, 0.0002)), ((0.0, 0.1040, 1.5990), (0.013, 0.014, 0.012), (0, -0.0036, 0.0018)),
              ((0.0, 0.0900, 1.6220), (0.010, 0.014, 0.016), (-0.0012, -0.0022, 0)), ((0.0, 0.0915, 1.5650), (0.021, 0.014, 0.0105), (0, 0.0026, 0.0004)),
              ((0.0450, 0.0720, 1.6350), (0.011, 0.018, 0.011), (0.0004, 0, 0.0022)), ((0.0300, 0.0790, 1.6430), (0.020, 0.018, 0.006), (0, 0, 0.0012)),
              ((0.0280, 0.0780, 1.6560), (0.034, 0.018, 0.010), (0, -0.0036, 0.0010)), ((0.0, 0.0800, 1.5300), (0.026, 0.030, 0.016), (0, -0.0026, 0.0036)),
              ((0.0400, 0.0560, 1.5920), (0.018, 0.022, 0.018), (0.0014, 0.0018, 0.0010))],
        width=[(1.545, 0.030, -0.105), (1.590, 0.018, 0.010)],
        stubble=0.0, brow=dict(w=0.72, dark=0.92, arch=0.0020, tilt=0.0014), lip=((0.80, 0.42, 0.42), 0.95), iris=((0.060, 0.070, 0.058), (0.150, 0.185, 0.150)),
        lash=1.0),
    # lean and angular: high cheekbones, hollow cheeks, sharp chin, an old burn scar over the right brow
    "ember": dict(
        push=[((0.0470, 0.0530, 1.6080), (0.017, 0.022, 0.014), (0.0036, 0.0010, 0.0014)), ((0.0460, 0.0560, 1.5740), (0.017, 0.024, 0.016), (-0.0050, -0.0026, 0)),
              ((0.0, 0.0800, 1.5290), (0.020, 0.026, 0.016), (0, 0.0040, -0.0030)), ((0.0125, 0.0930, 1.5945), (0.011, 0.016, 0.011), (-0.0016, 0, 0.0008)),
              ((0.0, 0.0920, 1.6200), (0.009, 0.014, 0.014), (0, 0.0022, 0)), ((0.0460, 0.0720, 1.6350), (0.011, 0.018, 0.010), (0, 0, 0.0024)),
              ((0.0160, 0.0800, 1.6540), (0.016, 0.018, 0.010), (0, 0.0010, -0.0016))],
        width=[(1.550, 0.026, -0.065)],
        stubble=0.0, brow=dict(w=0.92, dark=0.86, arch=0.0014, tilt=0.0030), lip=((0.80, 0.50, 0.46), 0.75), iris=((0.150, 0.070, 0.018), (0.300, 0.150, 0.045)),
        scar=1.0),
    # long and narrow, high-bridged nose, wind-burnt, pale brows
    "vane": dict(
        push=[((0.0, 0.0920, 1.6200), (0.010, 0.016, 0.016), (0, 0.0046, 0)), ((0.0, 0.1035, 1.5985), (0.013, 0.014, 0.013), (0, 0.0030, -0.0026)),
              ((0.0, 0.0800, 1.5300), (0.026, 0.034, 0.020), (0, 0.0006, -0.0058)), ((0.0450, 0.0520, 1.6070), (0.017, 0.020, 0.013), (0.0018, 0.0010, 0.0010)),
              ((0.0, 0.0915, 1.5650), (0.024, 0.014, 0.012), (0, -0.0010, -0.0014)), ((0.0440, 0.0560, 1.5760), (0.018, 0.024, 0.016), (-0.0030, -0.0016, 0))],
        width=[(1.556, 0.038, -0.060), (1.665, 0.050, -0.025)],
        stubble=0.16, brow=dict(w=0.95, dark=0.45, arch=0.0012, tilt=0.0), lip=((0.82, 0.60, 0.56), 0.60), iris=((0.090, 0.110, 0.120), (0.230, 0.280, 0.290)),
        lines=0.45, freckles=1.0, scalp=0.40),
    "dummy": dict(push=[], width=[], stubble=0.0, brow=dict(w=0.0, dark=0.0, arch=0.0, tilt=0.0), lip=((1, 1, 1), 0.0), iris=((0.1, 0.1, 0.1), (0.1, 0.1, 0.1))),
}


def warp(face):
    """P -> P: the displacement field of one face; the identity below the jaw."""
    spec = FACES[face]
    if not spec["push"] and not spec["width"]:
        return None

    def f(P):
        P = np.asarray(P, F)
        s = np.where(P[:, 0] < 0, -1.0, 1.0)
        M = P * np.stack([s, np.ones(len(P)), np.ones(len(P))], 1)
        D = np.zeros_like(M)
        for c, r, d in spec["push"]:
            w = np.exp(-(((M - np.array(c)) / np.array(r)) ** 2).sum(1))
            D += w[:, None] * np.array(d)
        for zc, zr, k in spec["width"]:
            D[:, 0] += k * M[:, 0] * np.exp(-((M[:, 2] - zc) / zr) ** 2) * sstep(-0.05, 0.01, M[:, 1])
        D[:, 0] *= np.minimum(M[:, 0] / 0.010, 1.0)                # the midline stays in place
        D *= sstep(1.478, 1.520, M[:, 2])[:, None]
        M = M + D
        M[:, 0] *= s
        return M.astype(F)
    return f


def key(face):
    """Text for cache keys: everything the painter reads."""
    return repr({k: v for k, v in FACES[face].items() if k not in ("push", "width")})
