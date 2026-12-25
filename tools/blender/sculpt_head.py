"""Head and neck sculpt (A frame, metres): skull, face planes, lids around separate eyeballs, nose, lips, ears, neck."""
import numpy as np

from sdf import (F, box, capsule, ellipsoid, gauss, interp, noise, polyline, smax, smin, sphere, sstep, sub, v3)

EYE_C = (0.0318, 0.0735, 1.6335)      # eyeball centre (left)
EYE_R = 0.0142
LID_T = 0.0021


def eye_opening(x, z):
    """Signed height field of the almond opening in the face plane: negative inside (x is |x|)."""
    t = (x - EYE_C[0]) / 0.0142
    up = 0.0054 * np.sqrt(np.clip(1 - np.abs(t + 0.10) ** 2.3, 0, 1)) + 0.0006 * t
    lo = 0.0036 * np.sqrt(np.clip(1 - np.abs(t - 0.12) ** 2.2, 0, 1)) - 0.0010 * t
    zz = z - (EYE_C[2] + 0.0010 * t)
    inside = np.maximum(zz - up, -zz - lo)
    return np.where(np.abs(t) < 1, inside, np.maximum(inside, (np.abs(t) - 1) * 0.0142))


def skull(P):
    d = ellipsoid(P, (0, -0.010, 1.660), (0.0735, 0.0925, 0.0850))
    d = smin(d, ellipsoid(P, (0, 0.026, 1.672), (0.0615, 0.0600, 0.0530)), 0.03)
    d = smin(d, ellipsoid(P, (0, 0.030, 1.603), (0.0535, 0.0560, 0.0700)), 0.03)
    return d


def head_only(P0):
    P = P0.copy()
    P[:, 0] = np.abs(P[:, 0])
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    d = skull(P)
    # jaw line, chin, cheekbones
    d = smin(d, polyline(P, [(0.0515, -0.004, 1.584), (0.0465, 0.012, 1.5565), (0.0235, 0.065, 1.5310), (0, 0.077, 1.5280)],
                         [0.0110, 0.0115, 0.0120, 0.0125]), 0.034)
    d = smin(d, ellipsoid(P, (0, 0.0800, 1.5310), (0.0170, 0.0150, 0.0125)), 0.012)
    d = smin(d, ellipsoid(P, (0.0440, 0.0520, 1.6080), (0.0190, 0.0230, 0.0145)), 0.030)
    d = smin(d, ellipsoid(P, (0.0370, 0.0560, 1.5800), (0.0180, 0.0190, 0.0210)), 0.026)          # soft cheek below it
    # muzzle under the nose
    d = smin(d, ellipsoid(P, (0, 0.0660, 1.5670), (0.0290, 0.0300, 0.0250)), 0.020)
    # brow
    d = smin(d, polyline(P, [(0.0, 0.0790, 1.6530), (0.0180, 0.0800, 1.6530), (0.0420, 0.0690, 1.6575), (0.0590, 0.0460, 1.6500)],
                         [0.0085, 0.0098, 0.0085, 0.0060]), 0.013)
    # sockets
    d = sub(d, ellipsoid(P, (0.0325, 0.0935, 1.6350), (0.0185, 0.0160, 0.0125)), 0.012)
    d = sub(d, ellipsoid(P, (0.0135, 0.0980, 1.6365), (0.0065, 0.0130, 0.0085)), 0.010)
    # nose
    n = polyline(P, [(0, 0.0800, 1.6480), (0, 0.0880, 1.6310), (0, 0.1010, 1.6035)], [0.0060, 0.0062, 0.0080])
    n = smin(n, sphere(P, (0, 0.1035, 1.5985), 0.0100), 0.008)
    n = smin(n, ellipsoid(P, (0.0118, 0.0925, 1.5945), (0.0070, 0.0110, 0.0072)), 0.006)
    n = smin(n, capsule(P, (0, 0.092, 1.590), (0, 0.103, 1.5925), 0.0038), 0.004)
    d = smin(d, n, 0.011)
    d = sub(d, ellipsoid(P, (0.0062, 0.0985, 1.5862), (0.0032, 0.0062, 0.0042)), 0.0035)
    d = sub(d, capsule(P, (0.0205, 0.0930, 1.5985), (0.0180, 0.0905, 1.5880), 0.0012), 0.0050)
    # nasolabial and philtrum
    d = sub(d, capsule(P, (0.0215, 0.0870, 1.5905), (0.0320, 0.0800, 1.5680), 0.0010), 0.0085)
    d = sub(d, capsule(P, (0, 0.0985, 1.5850), (0, 0.0985, 1.5745), 0.0014), 0.0045)
    # lips
    up = polyline(P, [(0, 0.0915, 1.5698), (0.0065, 0.0922, 1.5708), (0.0150, 0.0880, 1.5690), (0.0245, 0.0790, 1.5655)],
                  [0.0050, 0.0052, 0.0044, 0.0018])
    lo = polyline(P, [(0, 0.0905, 1.5595), (0.0100, 0.0892, 1.5597), (0.0235, 0.0785, 1.5648)], [0.0062, 0.0058, 0.0018])
    d = smin(d, up, 0.0055)
    d = smin(d, lo, 0.0055)
    d = sub(d, polyline(P, [(0, 0.0975, 1.5648), (0.0070, 0.0970, 1.5656), (0.0150, 0.0930, 1.5650), (0.0270, 0.0800, 1.5650)],
                        [0.0009, 0.0009, 0.0009, 0.0010]), 0.0035)
    d = sub(d, sphere(P, (0.0285, 0.0800, 1.5645), 0.0006), 0.0050)
    d = sub(d, capsule(P, (0, 0.0945, 1.5475), (0.0110, 0.0905, 1.5475), 0.0028), 0.0110)
    # temples, cheek hollow
    d = sub(d, ellipsoid(P, (0.0862, 0.0360, 1.6620), (0.0120, 0.0230, 0.0230)), 0.03)
    d = sub(d, ellipsoid(P, (0.0722, 0.0470, 1.5760), (0.0110, 0.0200, 0.0180)), 0.030)
    # lids: a shell around the eyeball, opened with an almond slit
    lid = sphere(P, EYE_C, EYE_R + LID_T)
    d = smin(d, lid, 0.0045)
    fold = np.abs(np.linalg.norm(P - v3(EYE_C), axis=1) - EYE_R - LID_T) + 100 * (y < 0.074)
    zc = 1.6432 + 0.0010 * (x - 0.0318) / 0.0142 - 0.0036 * ((x - 0.0300) / 0.0165) ** 2
    d = d + 0.0011 * np.exp(-((z - zc) / 0.0011) ** 2) * sstep(0.019, 0.013, np.abs(x - EYE_C[0])) * (fold < 0.012)
    op = smax(eye_opening(x, z), 0.0720 - y, 0.002)
    d = smax(d, -op, 0.0012)
    return d


def ear(P0):
    P = P0.copy()
    P[:, 0] = np.abs(P[:, 0])
    # local frame: o = outward, b = backward along the ear plate, u = up (tilted back a little)
    c = v3(0.0745, -0.0080, 1.6300)
    out = np.array([0.940, 0.340, 0.0], F)             # plate normal (faces out and forward)
    up = np.array([-0.05, -0.17, 0.984], F)
    up = up - out * (up @ out)
    up /= np.linalg.norm(up)
    bk = np.cross(up, out)
    bk = bk if bk[1] < 0 else -bk
    q = P - c
    o, b, u = q @ out, q @ bk, q @ up
    Q = np.stack([o, b, u], 1) / 0.92

    def outline(s):
        # egg-shaped outline (b, u), wider on top
        pts = [(-0.010, 0.004), (-0.010, 0.018), (-0.002, 0.0285), (0.0095, 0.0275), (0.0165, 0.016), (0.0150, 0.000),
               (0.0085, -0.0135), (0.0010, -0.0245), (-0.0070, -0.0250), (-0.0090, -0.0140)]
        return [(s, p[0], p[1]) for p in pts]
    d = ellipsoid(Q, (-0.001, 0.002, 0.007), (0.0038, 0.0145, 0.0200))
    d = smin(d, ellipsoid(Q, (-0.001, -0.003, -0.015), (0.0036, 0.0075, 0.0110)), 0.008)
    rim = polyline(Q, outline(0.0015)[0:8], [0.0016, 0.0024, 0.0029, 0.0030, 0.0029, 0.0027, 0.0026, 0.0030])
    d = smin(d, rim, 0.0045)
    anti = polyline(Q, [(0.0014, 0.004, 0.018), (0.0020, 0.0088, 0.008), (0.0020, 0.0065, -0.004), (0.0018, 0.000, -0.0125)],
                    [0.0016, 0.0022, 0.0022, 0.0024])
    d = smin(d, anti, 0.003)
    d = sub(d, ellipsoid(Q, (0.0040, -0.0005, -0.0015), (0.0055, 0.0062, 0.0088)), 0.003)
    d = smin(d, ellipsoid(Q, (0.0020, -0.0085, -0.0035), (0.0030, 0.0030, 0.0050)), 0.003)      # tragus
    # attachment
    d = smin(d, ellipsoid(Q, (-0.006, -0.005, 0.000), (0.0080, 0.0085, 0.0190)), 0.006)
    return d * 0.92


def neck(P0):
    P = P0.copy()
    P[:, 0] = np.abs(P[:, 0])
    d = capsule(P, (0, -0.010, 1.400), (0, -0.002, 1.560), 0.0500, 0.0455)
    d = smin(d, capsule(P, (0.0470, -0.018, 1.585), (0.0140, 0.036, 1.4300), 0.0125, 0.0100), 0.012)   # sternomastoid
    d = smin(d, ellipsoid(P, (0, 0.0370, 1.4920), (0.0110, 0.0120, 0.0160)), 0.014)                      # larynx
    d = smin(d, capsule(P, (0.018, -0.036, 1.560), (0.060, -0.040, 1.455), 0.0240, 0.0260), 0.03)       # trapezius
    d = smax(d, -(z_cut(P)), 0.004)
    return d


def z_cut(P):
    return P[:, 2] - 1.380


def head(P):
    d = smin(head_only(P), ear(P), 0.0035)
    return smin(d, neck(P), 0.020)


def eyeballs(P0):
    P = P0.copy()
    P[:, 0] = np.abs(P[:, 0])
    d = sphere(P, EYE_C, EYE_R)
    return smin(d, sphere(P, (EYE_C[0] - 0.0004, EYE_C[1] + 0.0065, EYE_C[2]), 0.0086), 0.002)
