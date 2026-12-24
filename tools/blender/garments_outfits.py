"""Outfit variants worn over the base fighter.  Each builder returns raw sculpt meshes (A frame)."""
import numpy as np

import clay  # noqa: F401
import cloth
import garments_base as gb
import sculpt_body as sb
import sculpt_head as sh
import sdf
from garment_util import _smooth_rows, cast_front, drop_to, mirror, project, resample, ribbon, trousers_field
from parts import cached
from sdf import (F, box, capsule, ellipsoid, interp, noise, norm, polyline, smax, smin, sphere, sstep, sub, v3)

MODS = ("sdf", "sculpt_body", "garment_util", "cloth")


def dressed(P0, extra=0.0):
    """Volume of the base outfit (tunic + trousers) that the outer layers rest on."""
    P = mirror(P0)
    d = smin(sb.torso(P) - 0.0165, trousers_field(P0, -0.006), 0.02)
    d = smin(d, sb.armpit(P) - 0.004, 0.03)
    return smin(d, sb.arm(P) - 0.001, 0.02) - extra


@cached(MODS)
def dressed_mesh():
    return sdf.surface_nets(dressed, (-0.42, -0.25, 0.10), (0.42, 0.28, 1.52), 0.0085)


def coat_field(P0, off, sleeve_r=None, sleeve_grow=0.0):
    """Upper-body shell `off` over the dressed torso, with optional tube sleeves."""
    P = mirror(P0)
    d = sb.torso(P) - 0.0165 - off
    d = smin(d, capsule(P, (0.040, -0.004, 1.418), (0.165, -0.004, 1.398), 0.056 + off, 0.058 + off), 0.03)
    if sleeve_r is not None:
        a, b = sb.SH, sb.EL
        d = smin(d, capsule(P, a, b, sleeve_r, sleeve_r + sleeve_grow), 0.03)
    return d


def along_arm(P):
    """0 at the shoulder joint, 1 at the elbow, 2 at the wrist (left or right arm)."""
    M = mirror(P)
    s1 = ((M - sb.SH) @ sb.UA) / float(np.linalg.norm(sb.EL - sb.SH))
    s2 = ((M - sb.EL) @ sb.FA) / float(np.linalg.norm(sb.WR - sb.EL))
    return np.where(s1 < 1, s1, 1 + np.clip(s2, 0, 1))


def neck_hole(C, r=0.078, z0=1.40):
    return (np.hypot(C[:, 0] / 1.05, C[:, 1] + 0.006) < r) & (C[:, 2] > z0)


def cinch(V, z0, z1, s, dz):
    """Pinned target ring for the sash line."""
    z = V[:, 2]
    band = (z > z0) & (z < z1)
    T = V.copy()
    T[band, 0] *= s
    T[band, 1] *= s
    T[band, 2] += dz
    return band, T


def edge_trim(V, Q, path, normal_hint, width=0.020, thick=0.0050, lift=0.004, n=120, nv=7):
    """Ribbon along a path dropped on a mesh."""
    p, s = resample(path, n)
    c, nn = drop_to(p, V, Q)
    c = _smooth_rows(c, 4)
    nn = _smooth_rows(nn * np.sign((nn * normal_hint).sum(1, keepdims=True) + 1e-6), 8)
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    return ribbon(c + nn * lift, nn, width, thick, nv=nv)


# --- player: one-sleeved half jacket with a hanging side panel --------------------------------------------------------
def _pl_front(x, z):
    """Diagonal front edge from the neck (left) to the right hip: > 0 on the covered side."""
    return x - interp(z, [0.84, 1.02, 1.10, 1.25, 1.40, 1.47], [0.020, -0.075, -0.066, -0.020, 0.052, 0.070])


@cached(MODS)
def player_jacket():
    def keep(C):
        x, y, z = C.T
        s = along_arm(C)
        front = (y > 0.0) & (_pl_front(x, z) < 0)
        back = (y <= 0.0) & (x < interp(z, [0.7, 1.02, 1.25, 1.42, 1.47], [-0.010, -0.040, -0.034, -0.030, -0.030]))
        side = (x < -0.045) & (y <= 0) | (x < -0.10)
        low = z > 0.985
        sleeve = (sb.torso(mirror(C)) - 0.0265 < 0.012) & (z < 1.36) | (x < 0.12) | (s < 0.62)
        return ~front & ~back & ~side & low & sleeve & ~neck_hole(C)
    V, Q = cloth.shell(lambda P: coat_field(P, 0.0100, 0.0730, 0.012), (-0.30, -0.20, 0.95), (0.36, 0.22, 1.54), 0.0080, keep)
    pin = np.where(V[:, 2] > 1.425, 1.0, 0.0)
    band, T = cinch(V, 0.98, 1.062, 0.965, 0.018)
    pin[band] = 1.0
    O = cloth.simulate(V, Q, dressed_mesh(), pin, frames=36, target=T, bend=0.8, stiff=18, move_frames=16)
    O = cloth.smooth(O, Q, 3, 0.5)
    s = along_arm(V)
    hem = np.where((V[:, 0] > 0.15) & (s > 0.3), np.abs(s - 0.57) * 0.3, 1.0)
    return O, Q, {"seam": np.minimum(hem, np.where(V[:, 2] > 1.38, np.abs(V[:, 1] + 0.004) * 1.0 + (V[:, 0] > 0.17), 1.0))}


@cached(MODS)
def player_panel():
    """Hanging side panel: wraps the left hip from the front to the middle of the back, hem cut on the diagonal."""
    nu, nz = 74, 50
    th = np.linspace(np.radians(50), np.radians(188), nu)       # 0 = front, 90 = left, 180 = back
    V, tgt = [], []
    for i in range(nz):
        t = i / (nz - 1)
        for a in th:
            length = 0.400 + 0.060 * np.sin(a * 0.9) - 0.09 * (a > np.pi * 0.5) * (a - np.pi * 0.5)
            z = 1.030 - length * t
            fl = 1 + 0.42 * t
            V.append((0.172 * np.sin(a) * fl, 0.142 * np.cos(a) * fl - 0.004, z))
    V = np.array(V, F)
    Q = np.array([(i * nu + j, (i + 1) * nu + j, (i + 1) * nu + j + 1, i * nu + j + 1) for i in range(nz - 1) for j in range(nu - 1)])
    pin = np.zeros(len(V))
    top = V[:, 2] > 1.005
    pin[top] = 1
    T = V.copy()
    T[top, 0] *= 0.94
    T[top, 1] *= 0.94
    O = cloth.simulate(V, Q, dressed_mesh(), pin, frames=44, target=T, bend=1.2, stiff=15, move_frames=14)
    O = cloth.smooth(O, Q, 2, 0.5)
    i, j = np.divmod(np.arange(len(V)), nu)
    e = np.minimum(np.minimum(j, nu - 1 - j) * 0.0085, (nz - 1 - i) * 0.0085)
    return O, Q[:, ::-1], {"edge": e.astype(F)}


@cached(MODS)
def player_trim():
    """Binding along the whole open edge of the jacket: up the front, around the neck, down the back."""
    V, Q, _ = player_jacket()
    e = np.concatenate([Q[:, [i, (i + 1) % 4]] for i in range(4)])
    _, inv, cnt = np.unique(np.sort(e, 1), axis=0, return_inverse=True, return_counts=True)
    nxt = {int(p): int(q) for p, q in e[cnt[inv.ravel()] == 1]}
    a = min(nxt, key=lambda i: np.linalg.norm(V[i] - np.array([-0.071, 0.13, 1.080])))
    b = min(nxt, key=lambda i: np.linalg.norm(V[i] - np.array([-0.038, -0.12, 1.080])))

    def walk(i, j):
        out = [i]
        while out[-1] != j and len(out) < 3000:
            out.append(nxt[out[-1]])
        return V[out]
    top = np.array([0.080, 0.0, 1.45])
    p = min((walk(a, b), walk(b, a)[::-1]), key=lambda w: np.linalg.norm(w - top, axis=1).min())
    p = _smooth_rows(resample([tuple(q) for q in p], 220)[0], 5)
    w = sstep(1.375, 1.400, p[:, 2]) * sstep(-0.060, -0.035, p[:, 1])          # round off the corner where front edge and neckline meet
    p = p + (_smooth_rows(p, 45) - p) * w[:, None]
    hint = p - np.stack([np.full(len(p), 0.04), 0 * p[:, 1], np.minimum(p[:, 2], 1.36)], 1)
    c, nn = drop_to(p, V, Q)
    nn = _smooth_rows(nn * np.sign((nn * hint).sum(1, keepdims=True) + 1e-6), 8)
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    return ribbon(p + nn * 0.0035, nn, 0.025, 0.0065, nv=7)


# --- mason: apron and shoulder wrap -----------------------------------------------------------------------------------
@cached(MODS)
def mason_apron():
    nu, nz = 46, 96
    V = []
    for i in range(nz):
        t = i / (nz - 1)
        z = 1.345 - 0.865 * t
        hw = float(interp(np.array([z]), [0.45, 0.80, 1.02, 1.12, 1.345], [0.178, 0.170, 0.146, 0.118, 0.098])[0])
        for j in range(nu):
            u = 2 * j / (nu - 1) - 1
            V.append((hw * u, 0.190 - 0.045 * u * u + 0.02 * t, z))
    V = np.array(V, F)
    Q = np.array([(i * nu + j, i * nu + j + 1, (i + 1) * nu + j + 1, (i + 1) * nu + j) for i in range(nz - 1) for j in range(nu - 1)])
    i, j = np.divmod(np.arange(len(V)), nu)
    u = 2 * j / (nu - 1) - 1
    DV, DQ = dressed_mesh()
    top = (i < 3)
    belt = (V[:, 2] > 1.005) & (V[:, 2] < 1.055)
    hit, n = cast_front(V[top | belt], DV, DQ)
    T = V.copy()
    T[top | belt] = hit + n * 0.010
    pin = np.where(top | belt, 1.0, 0.0)
    O = cloth.simulate(V, Q, (DV, DQ), pin, frames=48, target=T, bend=6.0, stiff=25, mass=0.45, move_frames=18)
    O = cloth.smooth(O, Q, 2, 0.5)
    O[:, 1] += 0.007 * sstep(1.06, 1.12, V[:, 2])            # clear of the collar bands underneath
    e = np.minimum(np.minimum(j, nu - 1 - j) * 0.0065, np.minimum(i, nz - 1 - i) * 0.0085)
    return O, Q, {"edge": e.astype(F)}


@cached(MODS)
def mason_mantle():
    def f(P0):
        P = mirror(P0)
        x, y, z = P0.T
        base = smin(sb.torso(P) - 0.018, capsule(P, sb.SH, sb.SH + sb.UA * 0.10, 0.0600, 0.0600), 0.05)
        rad = np.hypot(P0[:, 0] / 1.35, y + 0.006)
        # height of the wrap over the shoulders: three heavy, slightly tilted folds
        th = np.arctan2(x, y)
        d = None
        for k, (z0, r0, tk, tilt) in enumerate(((1.338, 0.140, 0.0225, 0.010), (1.392, 0.118, 0.0240, -0.012), (1.446, 0.092, 0.0235, 0.008))):
            zz = z - z0 - tilt * np.sin(th + 0.4 + k) + (0.42 - 0.10 * k) * np.maximum(np.abs(x) - 0.10, 0.0) - 0.020 * np.cos(th) * -1.0 * (k == 0)
            wr = 0.0022 * np.sin(zz * 260 + 3 * np.sin(2 * th + k) + 4 * noise(P0, 0.05, k)) * sstep(0.034, 0.018, np.abs(zz))
            q1 = np.abs(base - 0.004 - 0.004 * k) - tk * 0.75 - wr
            q2 = np.abs(zz) - 0.034
            e = np.hypot(np.maximum(q1 + 0.012, 0), np.maximum(q2 + 0.012, 0)) + np.minimum(np.maximum(q1, q2) + 0.012, 0) - 0.012
            d = e if d is None else smin(d, e, 0.005)
        d = smax(d, 0.0590 - np.hypot(P0[:, 0] / 1.05, y + 0.006), 0.012)
        # end of the cloth thrown over the right chest
        end = ellipsoid(P0, (-0.085, 0.122, 1.285), (0.050, 0.016, 0.085))
        end = end + 0.0022 * np.sin((x * 0.95 + (z - 1.3) * 0.3) * 330)
        d = smin(d, smax(end, -(z - 1.228 - 0.10 * (x + 0.085)), 0.004), 0.008)
        return d * 0.8
    return sdf.surface_nets(f, (-0.36, -0.22, 1.16), (0.36, 0.23, 1.56), 0.0038)


@cached(MODS)
def mason_straps():
    """Apron ties around the waist (over the sash) with a side knot."""
    th = np.linspace(-np.pi * 0.86, np.pi * 0.86, 120)
    p = np.stack([0.30 * np.sin(th), 0.30 * np.cos(th), 1.052 + 0.010 * np.cos(th)], 1)
    SV, SQ = gb.sash()
    c, n = [], []
    from mathutils.bvhtree import BVHTree
    t = BVHTree.FromPolygons(SV.tolist(), SQ.tolist())
    for q in p:
        d = np.array([-q[0], -q[1], 0.0])
        d /= np.linalg.norm(d)
        h, nn, i, di = t.ray_cast(q.tolist(), d.tolist())
        c.append(h if h is not None else q * (0.6, 0.6, 1))
        n.append(-d)
    c = _smooth_rows(np.array(c), 6)
    return ribbon(c + np.array(n) * 0.004, n, 0.020, 0.0060, nv=7)


# --- tide: long fitted coat with split skirt --------------------------------------------------------------------------
@cached(MODS)
def tide_coat():
    def keep(C):
        x, y, z = C.T
        s = along_arm(C)
        open_front = (y > 0) & (np.abs(x) < interp(z, [1.0, 1.06, 1.20, 1.36, 1.43], [0.018, 0.022, 0.052, 0.080, 0.086]))
        return ~open_front & ~neck_hole(C, 0.074, 1.42) & (z > 0.985) | ((np.abs(x) > 0.20) & (s < 1.52) & (s > 0.3))

    def f(P0):
        P = mirror(P0)
        d = coat_field(P0, 0.0085)
        sl = smin(capsule(P, sb.SH, sb.EL, 0.0660, 0.0560), capsule(P, sb.EL, sb.EL + sb.FA * 0.16, 0.0560, 0.0640), 0.02)
        return smin(d, sl, 0.03)
    V, Q = cloth.shell(f, (-0.42, -0.2, 0.93), (0.42, 0.24, 1.54), 0.0085, keep)
    s = along_arm(V)
    x, y, z = V.T
    armv = (np.abs(x) > 0.19) & (s > 0.35)
    V2, Q2 = V, Q
    pin = np.where((z > 1.42) & ~armv, 1.0, 0.0)
    band, T = cinch(V, 0.98, 1.058, 0.965, 0.016)
    band &= ~armv
    T = np.where(band[:, None], T, V)
    pin[band] = 1.0
    cuff = armv & (s > 1.44)
    M = mirror(V)
    ax = sb.EL + ((M - sb.EL) @ sb.FA)[:, None] * sb.FA
    tg = ax + (M - ax) * 0.80 - sb.FA * 0.022
    tg[:, 0] *= np.sign(V[:, 0])
    T = np.where(cuff[:, None], tg, T).astype(F)
    pin[cuff] = 1.0
    O = cloth.simulate(V, Q, dressed_mesh(), pin, frames=36, target=T, bend=0.6, stiff=16, move_frames=16)
    O = cloth.smooth(O, Q, 3, 0.5)
    seam = np.where(armv, np.abs(s - 1.38) * 0.24, 1.0)
    return O, Q, {"seam": seam.astype(F)}


@cached(MODS)
def tide_skirt():
    """Left and right coat tails: open at the front and at the centre back."""
    out = []
    nu, nz = 50, 80
    for side in (1, -1):
        th = np.linspace(np.radians(20), np.radians(177), nu)
        V = []
        for i in range(nz):
            t = i / (nz - 1)
            z = 1.035 - 0.640 * t
            fl = 1 + 0.62 * t
            for a in th:
                V.append((0.172 * np.sin(a) * fl, 0.142 * np.cos(a) * fl * (1 + 0.10 * t) - 0.004 - 0.015 * t, z - 0.03 * t * np.cos(a)))
        V = np.array(V, F)
        Q = np.array([(i * nu + j, i * nu + j + 1, (i + 1) * nu + j + 1, (i + 1) * nu + j) for i in range(nz - 1) for j in range(nu - 1)])
        pin = np.where(np.arange(len(V)) // nu < 4, 1.0, 0.0)
        T = V.copy()
        T[pin > 0, 0] *= 0.94
        T[pin > 0, 1] *= 0.94
        O = cloth.simulate(V, Q, dressed_mesh(), pin, frames=48, target=T, bend=1.5, stiff=15, move_frames=14)
        O = cloth.smooth(O, Q, 2, 0.5)
        i, j = np.divmod(np.arange(len(V)), nu)
        e = np.minimum(np.minimum(j, nu - 1 - j) * 0.011, (nz - 1 - i) * 0.0085)
        if side < 0:
            O = O.copy()
            O[:, 0] *= -1
            Q = Q[:, ::-1]
        out.append((O, Q[:, ::-1], {"edge": e.astype(F)}))
    return out


@cached(MODS)
def tide_collar():
    V, Q, _ = tide_coat()
    e = 0.006
    side = [(0.0180 + e, 0.13, 1.070), (0.0290 + e, 0.13, 1.120), (0.0520 + e, 0.125, 1.200), (0.0690 + e, 0.11, 1.300), (0.0830 + e, 0.065, 1.385),
            (0.0860, 0.010, 1.440), (0.0700, -0.052, 1.462), (0.0, -0.080, 1.468)]
    p = side + [(-a, b, c) for a, b, c in side[::-1][1:]]
    return edge_trim(V, Q, p, np.array([0.0, 0.3, 0.8]), 0.028, 0.0060, 0.0035, n=150)


# --- ember: high collar, layered sleeveless vest ----------------------------------------------------------------------
@cached(MODS)
def ember_vest():
    out = []
    for layer in (0, 1):
        def keep(C, layer=layer):
            x, y, z = C.T
            M = mirror(C)
            open_front = (y > 0) & (np.abs(x) < interp(z, [0.80, 1.02, 1.20, 1.42], [0.060, 0.026, 0.030, 0.062]))
            hem = z > (0.800 + 0.045 * np.exp(-(x / 0.05) ** 2) if layer == 0 else 1.150 + 0.9 * np.maximum(0.10 - np.abs(x), 0) * (y > 0))
            hole = (np.hypot((y + 0.004) / 0.074, (z - 1.345) / 0.080) < 1.0) & (np.abs(x) > 0.105)
            arm = ~hole & (z > 1.27) | (sb.arm(M) > 0.004) & (z <= 1.27)
            slit = (np.abs(y + 0.03) < 0.0055) & (z < 0.97) & (np.abs(x) > 0.1) | (np.abs(x) < 0.0055) & (y < 0) & (z < 0.955)
            cap = np.abs(x) < (np.where(z > 1.27, 0.165, 0.30) if layer == 0 else 0.232)
            return ~open_front & hem & (arm | (layer == 1)) & ~neck_hole(C, 0.080) & cap & ~slit

        def f(P0, layer=layer):
            P = mirror(P0)
            d = coat_field(P0, 0.0100 + 0.0100 * layer)
            z = P[:, 2]
            if layer == 0:
                w = interp(z, [0.76, 0.90, 1.00, 1.05], [0.228, 0.202, 0.172, 0.160])
                t = interp(z, [0.76, 0.90, 1.00, 1.05], [0.176, 0.154, 0.134, 0.124])
                k0 = np.sqrt((P[:, 0] / w) ** 2 + ((P[:, 1] + 0.004) / t) ** 2)
                d = smin(d, np.maximum((k0 - 1) * np.minimum(w, t), np.maximum(0.74 - z, z - 1.04)), 0.03)
            else:
                d = smin(d, capsule(P, sb.SH + (0, 0, 0.004), sb.SH + v3(0.075, 0, -0.012), 0.066, 0.070), 0.03)
            return d
        V, Q = cloth.shell(f, (-0.28, -0.22, 0.72), (0.28, 0.24, 1.54), 0.0080, keep)
        z = V[:, 2]
        pin = np.where((z > 1.415) & (np.abs(V[:, 0]) < 0.15), 1.0, 0.0)
        T = None
        if layer == 0:
            band, T = cinch(V, 1.000, 1.058, 0.95, 0.018)
            pin[band] = 1.0
        else:
            pin[(z > 1.425)] = 1.0
        O = cloth.simulate(V, Q, dressed_mesh(), pin, frames=32, target=T, bend=2.5 + 5 * layer, stiff=20, mass=0.35, move_frames=14)
        O = cloth.smooth(O, Q, 3, 0.5)
        hem = np.abs(z - (0.815 if layer == 0 else 1.168))
        back = np.where(V[:, 1] < 0, np.abs(V[:, 0]), 1.0)
        out.append((O, Q, {"seam": np.minimum(hem, back).astype(F)}))
    return out


@cached(MODS + ("sculpt_head",))
def ember_collar():
    """Standing collar, open at the throat."""
    nu, nz = 90, 14
    th = np.linspace(np.radians(34), np.radians(326), nu)
    pts, nrm = [], []
    for i in range(nz):
        t = i / (nz - 1)
        for a in th:
            back = 0.5 - 0.5 * np.cos(a)
            r = 0.0760 + 0.0140 * t + 0.006 * back
            pts.append((r * 1.06 * np.sin(a), r * np.cos(a) * 1.02 - 0.006 - 0.004 * t, 1.418 + 0.022 * back + t * (0.070 + 0.020 * back)))
    V = np.array(pts, F)
    n = V - np.array([0, -0.006, 0]) * 1.0
    n[:, 2] = -0.02
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    thk = 0.0040
    Vo, Vi = V + n * thk, V - n * thk
    idx = lambda i, j: i * nu + j
    N = len(V)
    Q = []
    for i in range(nz - 1):
        for j in range(nu - 1):
            q = (idx(i, j), idx(i, j + 1), idx(i + 1, j + 1), idx(i + 1, j))
            Q.append(q[::-1])
            Q.append(tuple(N + k for k in q))
    for j in range(nu - 1):
        for i, fl in ((0, False), (nz - 1, True)):
            q = (idx(i, j), idx(i, j + 1), N + idx(i, j + 1), N + idx(i, j))
            Q.append(q if not fl else q[::-1])
    for i in range(nz - 1):
        for j, fl in ((0, True), (nu - 1, False)):
            q = (idx(i, j), idx(i + 1, j), N + idx(i + 1, j), N + idx(i, j))
            Q.append(q[::-1] if fl else q)
    i, j = np.divmod(np.arange(N), nu)
    e = np.minimum(np.minimum(j, nu - 1 - j) * 0.0055, (nz - 1 - i) * 0.0065)
    return np.concatenate([Vo, Vi]).astype(F), np.array(Q), {"edge": np.r_[e, e].astype(F)}


@cached(MODS)
def ember_trim():
    out = []
    V, Q, _ = ember_vest()[1]
    for sx in (1, -1):
        p = [(sx * a, b, c) for a, b, c in ((0.036, 0.15, 1.245), (0.040, 0.14, 1.300), (0.052, 0.12, 1.360), (0.068, 0.08, 1.410))]
        out.append(edge_trim(V, Q, p, np.array([0, 1.0, 0.4]), 0.020, 0.0055, 0.003, n=50))
    return out


# --- vane: hood, mantle, wide sleeves ---------------------------------------------------------------------------------
@cached(MODS + ("sculpt_head",))
def vane_hood():
    def f(P0):
        P = mirror(P0)
        x, y, z = P.T
        out = ellipsoid(P, (0, -0.018, 1.660), (0.1065, 0.1220, 0.1180))
        out = smin(out, ellipsoid(P, (0, -0.085, 1.700), (0.050, 0.070, 0.050)), 0.05)              # soft peak at the back
        out = smin(out, capsule(P, (0, -0.030, 1.560), (0, -0.018, 1.470), 0.092, 0.100), 0.05)
        fold = 0.0032 * np.sin(18 * np.arctan2(z - 1.60, y + 0.20) + 2.0 * noise(P0, 0.06, 2)) * sstep(0.02, 0.07, x) * sstep(0.09, 0.0, y)
        out = out - fold
        inner = ellipsoid(P, (0, -0.014, 1.655), (0.0935, 0.1160, 0.1090))
        inner = smin(inner, capsule(P, (0, -0.026, 1.560), (0, -0.014, 1.440), 0.083, 0.091), 0.05)
        d = smax(out, -inner, 0.004)
        # opening with a rolled hem around the face
        e = (np.hypot(x / 0.0740, (z - 1.6200) / 0.1060) - 1) * 0.080
        d = smax(d, -np.maximum(e, 0.012 - y), 0.004)
        rim = np.hypot(e - 0.001, np.maximum(np.abs(out + 0.004) - 0.002, 0)) - 0.0072
        d = smin(d, np.maximum(rim, 0.010 - y), 0.004)
        return smax(d, 1.452 - z, 0.004) * 0.8
    return sdf.surface_nets(f, (-0.15, -0.20, 1.42), (0.15, 0.15, 1.82), 0.0036)


@cached(MODS)
def vane_scarf():
    """Soft coils of cloth around the throat."""
    def f(P):
        x, y, z = P.T
        th = np.arctan2(x, y + 0.006)
        d = None
        for k, (z0, r0, tr, tilt) in enumerate(((1.436, 0.118, 0.0330, 0.016), (1.484, 0.103, 0.0280, -0.013))):
            rr = np.hypot(x / 1.10, (y + 0.006) / 1.02) - r0 - 0.012 * np.cos(th) * (k == 0)
            zz = z - z0 - tilt * np.sin(th + k) + 0.018 * np.cos(th)
            a = np.arctan2(zz, rr)
            e = np.hypot(rr, zz) - tr * (1 + 0.10 * np.sin(3 * a + 2.3 * th + k * 2) + 0.05 * np.sin(7 * a - 3 * th))
            d = e if d is None else smin(d, e, 0.004)
        return d * 0.8
    return sdf.surface_nets(f, (-0.20, -0.20, 1.36), (0.20, 0.21, 1.56), 0.0036)


@cached(MODS)
def vane_mantle():
    def keep(C):
        x, y, z = C.T
        r = np.hypot(x / 1.35, y)
        M = mirror(C) - sb.SH
        under = (np.abs(x) > 0.165) & (M @ np.cross(sb.UA, (0, -1, 0)).astype(F) < 0.012)      # nothing between arm and ribs
        return ~neck_hole(C, 0.082) & (z > 1.222 - 0.020 * np.cos(np.arctan2(x, y) * 2)) & ~under

    def f(P0):
        P = mirror(P0)
        d = coat_field(P0, 0.018)
        return smin(d, capsule(P, sb.SH + v3(-0.01, 0, 0.006), sb.SH + sb.UA * 0.20 + v3(0.02, 0, 0), 0.078, 0.105), 0.05)
    V, Q = cloth.shell(f, (-0.40, -0.24, 1.05), (0.40, 0.26, 1.56), 0.0090, keep)
    pin = np.where(V[:, 2] > 1.432, 1.0, 0.0)
    O = cloth.simulate(V, Q, dressed_mesh(), pin, frames=34, bend=1.0, stiff=16)
    O = cloth.smooth(O, Q, 3, 0.5)
    from scipy.spatial import cKDTree
    # distance to the open rim
    e = np.sort(np.concatenate([Q[:, [0, 1]], Q[:, [1, 2]], Q[:, [2, 3]], Q[:, [3, 0]]]), axis=1)
    u, c = np.unique(e, axis=0, return_counts=True)
    rim = np.unique(u[c == 1])
    return O, Q, {"edge": cKDTree(V[rim]).query(V)[0].astype(F)}


@cached(MODS)
def vane_sleeve():
    """Left sleeve: a wide light tube that falls from the upper arm to the middle of the forearm."""
    nu, nz = 60, 64
    a0, a1 = sb.SH + sb.UA * 0.055, sb.EL + sb.FA * 0.175
    bend = sb.EL + v3(0.006, -0.004, 0)
    c, s = resample([a0, sb.SH + sb.UA * 0.18, bend, sb.EL + sb.FA * 0.09, a1], nz)
    T = np.gradient(c, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    V = []
    for i in range(nz):
        t = i / (nz - 1)
        e1 = np.cross(T[i], (1, 0, 0))
        e1 /= np.linalg.norm(e1)
        e2 = np.cross(T[i], e1)
        r = 0.0640 + 0.012 * t + 0.052 * t ** 1.6
        for j in range(nu):
            a = 2 * np.pi * j / nu
            V.append(c[i] + e1 * np.cos(a) * r + e2 * np.sin(a) * r * (1 - 0.10 * t) - np.array([0, 0.018, 0.0]) * t)
    V = np.array(V, F)
    Q = np.array([(i * nu + j, i * nu + (j + 1) % nu, (i + 1) * nu + (j + 1) % nu, (i + 1) * nu + j) for i in range(nz - 1) for j in range(nu)])
    n = np.cross(V[Q[:, 1]] - V[Q[:, 0]], V[Q[:, 3]] - V[Q[:, 0]])
    if (n * (V[Q].mean(1) - np.repeat(c[:-1], nu, 0))).sum() < 0:
        Q = Q[:, ::-1]
    pin = np.where(np.arange(len(V)) // nu < 4, 1.0, 0.0)
    O = cloth.simulate(V, Q, dressed_mesh(), pin, frames=40, bend=0.6, stiff=14)
    O = cloth.smooth(O, Q, 2, 0.5)
    i = np.arange(len(V)) // nu
    return O, Q, {"edge": ((nz - 1 - i) * 0.0065).astype(F)}


# --- dummy: quilted vest and featureless wrapped head -----------------------------------------------------------------
@cached(MODS)
def dummy_vest():
    def f(P0):
        P = mirror(P0)
        x, y, z = P0.T
        th = np.arctan2(x, y)
        t = sb.torso(P)
        t = smin(t, capsule(P, (0.040, -0.004, 1.410), (0.150, -0.004, 1.392), 0.050, 0.050), 0.03)
        # vertical stuffed channels crossed by two stitched belts
        ch = np.abs(np.sin(th * 9))
        puff = 0.0125 * np.sqrt(np.clip(ch, 0, 1))
        for zb in (1.265, 1.120):
            puff = puff * (1 - 0.85 * np.exp(-((z - zb) / 0.0075) ** 2))
        d = t - 0.0260 - puff
        M = P
        d = smax(d, 1.0830 - z - 0.010 * np.cos(2 * th), 0.010)
        d = smax(d, -(sb.arm(M) - 0.0120), 0.010)
        d = smax(d, P[:, 0] - 0.170, 0.012)
        d = smax(d, 0.0830 - np.hypot(x / 1.08, y + 0.004) - 0.35 * np.maximum(1.40 - z, 0) - 10 * (z < 1.36), 0.010)
        v = np.where(y > 0, (z - 1.335 - 2.0 * np.abs(x)) * 0.45, -1.0)
        return smax(d, v, 0.010) * 0.85
    V, Q = sdf.surface_nets(f, (-0.22, -0.20, 1.04), (0.22, 0.21, 1.52), 0.0036)
    keep = sb.torso(mirror(V[Q].mean(1))) > 0.012
    Q = Q[keep]
    u = np.unique(Q)
    m = np.full(len(V), -1)
    m[u] = np.arange(len(u))
    V, Q = V[u], m[Q]
    th = np.arctan2(V[:, 0], V[:, 1])
    seam = np.minimum(np.abs(((th * 9 / np.pi + 0.5) % 1) - 0.5) * 0.05, np.minimum(np.abs(V[:, 2] - 1.265), np.abs(V[:, 2] - 1.120)))
    return V, Q, {"seam": seam.astype(F)}


@cached(MODS + ("sculpt_head",))
def dummy_head():
    def f(P):
        t = smin(ellipsoid(P, (0, -0.006, 1.655), (0.0870, 0.1060, 0.0990)), ellipsoid(P, (0, 0.031, 1.584), (0.0710, 0.0870, 0.0930)), 0.05)
        t = smin(t, capsule(P, (0, -0.006, 1.52), (0, -0.014, 1.43), 0.0720, 0.0930), 0.03)
        t = smin(t, capsule(P, (-0.078, -0.01, 1.63), (0.078, -0.01, 1.63), 0.022, 0.022), 0.03)
        x, y, z = P.T
        # crossed bandage: two families of bands
        a = (z + 0.42 * x + 0.10 * y) / 0.034
        b = (z - 0.50 * x + 0.12 * y) / 0.040
        fa, fb = a - np.floor(a), b - np.floor(b)
        top = (np.sin(np.arctan2(x, y) * 2 + z * 30) > 0)
        h = np.where(top, fa, fb) ** 0.8
        d = t - 0.0020 - 0.0046 * h
        return smax(d, 1.436 - z, 0.006) * 0.8
    V, Q = sdf.surface_nets(f, (-0.12, -0.14, 1.40), (0.12, 0.13, 1.78), 0.0026)
    x, y, z = V.T
    a = (z + 0.42 * x + 0.10 * y) / 0.034
    b = (z - 0.50 * x + 0.12 * y) / 0.040
    fa, fb = a - np.floor(a), b - np.floor(b)
    top = (np.sin(np.arctan2(x, y) * 2 + z * 30) > 0)
    h = np.where(top, fa, fb)
    return V, Q, {"edge": (np.minimum(h, 1 - h) * 0.034).astype(F), "band": h.astype(F)}


@cached(MODS)
def dummy_belts():
    out = []
    V, Q, _ = dummy_vest()
    from mathutils.bvhtree import BVHTree
    t = BVHTree.FromPolygons(V.tolist(), Q.tolist())
    for zb in (1.265, 1.120):
        th = np.linspace(0, 2 * np.pi, 120)
        c, n = [], []
        for a in th:
            q = np.array([0.34 * np.sin(a), 0.34 * np.cos(a), zb])
            d = np.array([-np.sin(a), -np.cos(a), 0.0])
            # clear the arms: start just outside the vest
            h, nn, i, di = t.ray_cast((q * (0.75, 0.68, 1)).tolist(), d.tolist())
            c.append(h if h is not None else q * (0.5, 0.45, 1))
            n.append(-d)
        c, n = _smooth_rows(np.array(c), 14), np.array(n)
        out.append(ribbon(c + n * 0.006, n, 0.026, 0.0070, nv=7))
    return out
