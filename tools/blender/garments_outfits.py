"""Outfit variants worn over the base fighter.  Each builder returns raw sculpt meshes (A frame)."""
import numpy as np

import clay  # noqa: F401
import cloth
import folds
import garments_base as gb
import lowpoly as lp
import sculpt_body as sb
import sculpt_head as sh
import sdf
import skinning as sk
from garment_util import TAU, _smooth_rows, cast_front, drop_to, mirror, project, resample, ribbon, trousers_field
from hems import fair, grid_low, loops, strip
from parts import cached
from sdf import (F, box, capsule, ellipsoid, interp, noise, norm, polyline, smax, smin, sphere, sstep, sub, v3)

MODS = ("sdf", "sculpt_body", "garment_util", "cloth")
WORK = MODS + ("skinning", "hems")          # garments modelled in the workshop pose (arms lifted, see skinning.py)


def dressed(P0, extra=0.0):
    """Volume of the base outfit (tunic + trousers) that the outer layers rest on."""
    P = mirror(P0)
    d = smin(sb.torso(P) - 0.0165, trousers_field(P0, -0.006), 0.02)
    d = smin(d, sb.armpit(P) - 0.004, 0.03)
    return smin(d, sb.arm(P) - 0.001, 0.02) - extra


@cached(MODS)
def dressed_mesh():
    return sdf.surface_nets(dressed, (-0.42, -0.25, 0.10), (0.42, 0.28, 1.52), 0.0085)


@cached(WORK)
def dressed_work():
    """The dressed body with lifted arms: collider for everything that has sleeves or armholes."""
    def f(P0):
        P = mirror(P0)
        d = smin(sb.torso(P) - 0.0165, trousers_field(P0, -0.006), 0.02)
        return smin(d, sk.arm_field(P) - 0.0015, 0.03)
    return sdf.surface_nets(f, (-0.72, -0.25, 0.60), (0.72, 0.28, 1.52), 0.0085)


def coat_field(P0, off, sleeve=None, side=0, web=0.034):
    """Upper-body shell `off` over the dressed torso and the lifted shoulders, workshop pose.
    sleeve: [(point, radius), ...] centre line of a tube sleeve; side = 1: left arm only; web: how far the underarm is filled in
    (a deep, soft gusset has cloth to spare when the arm goes up)."""
    P = mirror(P0)
    d = sb.torso(P) - 0.0165 - off
    d = smin(d, capsule(P, (0.040, -0.004, 1.418), (0.150, -0.004, 1.402), 0.056 + off, 0.058 + off), 0.03)
    if sleeve is None:
        return d
    c = polyline(P, [p for p, _ in sleeve], [r for _, r in sleeve])
    c = smin(c, sk.arm_field(P) - 0.0100, 0.012)
    if side:
        c = np.where(P0[:, 0] * side > 0, c, 1.0)
    return smin(d, c, web)


def sleeve_seams(P, hem):
    """Distance to the armhole seam and to the stitched hem of a sleeve that ends at `hem` (units of sk.along)."""
    s, r = sk.along(P)
    t = np.where(s < 1, s * sk.L1, sk.L1 + (s - 1) * sk.L2)
    on = (r < 0.125) & (np.abs(P[:, 0]) > 0.13)
    h = hem * sk.L1 if hem < 1 else sk.L1 + (hem - 1) * sk.L2
    return np.where(on, np.minimum(np.abs(t - 0.004), np.abs(t - h + 0.011)), 1.0)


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


def edge_trim(V, Q, path, normal_hint, width=0.020, thick=0.0050, lift=0.004, n=120, nv=7, nseg=20):
    """Band along a path dropped on a mesh."""
    p, s = resample(path, n)
    c, nn = drop_to(p, V, Q)
    c = _smooth_rows(c, 8)
    nn = _smooth_rows(nn * np.sign((nn * normal_hint).sum(1, keepdims=True) + 1e-6), 12)
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    return strip(c + nn * lift, nn, width, thick, nseg, nv=nv)


# --- player: one-sleeved half jacket with a hanging side panel --------------------------------------------------------
BACK_X = -0.036


def _pl_front(x, z):
    """Diagonal front edge from the neck (left) to the right hip: > 0 on the covered side."""
    return x - interp(z, [0.84, 1.02, 1.10, 1.25, 1.40, 1.47], [0.020, -0.075, -0.066, -0.020, 0.052, 0.070])


@cached(WORK)
def player_jacket():
    def keep(C):
        x, y, z = C.T
        s, r = sk.along(C)
        front = (y > 0.0) & (_pl_front(x, z) < 0)
        back = (y <= 0.0) & (x < BACK_X)
        sleeve = (x > 0.13) & (r < 0.120) & (s > 0.05)
        return ~front & ~back & (x > -0.10) & np.where(sleeve, s < 0.62, z > 0.985) & ~neck_hole(C)
    tube = [(sk.SH, 0.0640), (sk.SH + sk.UA * 0.10, 0.0660), (sk.SH + sk.UA * 0.21, 0.0760)]
    V, Q = cloth.shell(lambda P: coat_field(P, 0.0100, tube, 1, web=0.075), (-0.30, -0.20, 0.95), (0.48, 0.22, 1.56), 0.0080, keep)
    pin = np.where((V[:, 2] > 1.425) & (V[:, 0] < 0.14), 1.0, 0.0)
    band, T = cinch(V, 0.98, 1.062, 0.965, 0.018)
    pin[band] = 1.0
    O = cloth.simulate(V, Q, dressed_work(), pin, frames=36, target=T, bend=0.8, stiff=18, move_frames=16)
    O = cloth.smooth(O, Q, 3, 0.5)
    O = fair(O, Q)
    return O, Q, {"seam": np.minimum(sleeve_seams(V, 0.60), np.where((V[:, 2] > 1.36) & (V[:, 0] < 0.17), np.abs(V[:, 1] + 0.004), 1.0)).astype(F)}


@cached(WORK + ("folds",))
def player_jacket_worn():
    return folds.jacket(*player_jacket())


@cached(MODS)
def player_panel():
    """Hanging side panel: wraps the left hip from the front to the middle of the back, hem cut on the diagonal."""
    nu, nz = 74, 50
    th = np.linspace(np.radians(50), np.radians(188), nu)       # 0 = front, 90 = left, 180 = back
    V, tgt = [], []
    for i in range(nz):
        t = i / (nz - 1)
        for a in th:
            length = 0.440 + 0.020 * np.sin(a) - 0.110 * float(sstep(1.5, 3.4, np.array([a]))[0])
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
    low = sstep(1.0, 0.70, V[:, 2])                              # broad folds only towards the hem, which the coarse grid can follow
    O = fair(cloth.smooth(O, Q, 22, 0.5, low.astype(F)), Q, 0.026)
    i, j = np.divmod(np.arange(len(V)), nu)
    e = np.minimum(np.minimum(j, nu - 1 - j) * 0.0085, (nz - 1 - i) * 0.0085)
    return O, Q[:, ::-1], {"edge": e.astype(F)}


PANEL_GRID = (74, 50, 20, 9)


@cached(WORK + ("folds",))
def player_trim():
    """Binding of the jacket: one band up the front and around the neck, a straight one down the middle of the back whose upper
    end is tucked under the neckband."""
    V, Q, _ = player_jacket_worn()
    e = np.concatenate([Q[:, [i, (i + 1) % 4]] for i in range(4)])
    _, inv, cnt = np.unique(np.sort(e, 1), axis=0, return_inverse=True, return_counts=True)
    nxt = {int(p): int(q) for p, q in e[cnt[inv.ravel()] == 1]}
    a = min(nxt, key=lambda i: np.linalg.norm(V[i] - np.array([-0.071, 0.13, 1.080])))
    b = min(nxt, key=lambda i: np.linalg.norm(V[i] - np.array([BACK_X, -0.09, 1.440])))

    def walk(i, j):
        out = [i]
        while out[-1] != j and len(out) < 3000:
            out.append(nxt[out[-1]])
        return V[out]
    top = np.array([0.080, 0.0, 1.45])
    p = min((walk(a, b), walk(b, a)[::-1]), key=lambda w: np.linalg.norm(w - top, axis=1).min())
    p = p[(p[:, 1] > -0.02) | (p[:, 2] > 1.425) & (p[:, 0] > BACK_X + 0.012)]          # stops where the back edge turns down
    p = np.vstack([p, p[-1] + [-0.014, 0.002, 0.001]])
    p = _smooth_rows(resample([tuple(q) for q in p[::3]] + [tuple(p[-1])], 160)[0], 12)
    c, nn = drop_to(p, V, Q)
    hint = p - np.stack([np.full(len(p), 0.04), 0 * p[:, 1], np.minimum(p[:, 2], 1.36)], 1)
    nn = _smooth_rows(nn * np.sign((nn * hint).sum(1, keepdims=True) + 1e-6), 14)
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    neck_c = p + nn * 0.0040
    neck = strip(neck_c, nn, 0.026, 0.0070, 26, nv=7)
    # back: a vertical centre line laid on the smoothed back
    z = np.linspace(1.4520, 1.0480, 90)          # ends 2-3 cm below the upper edge of the sash, tucked inside it
    E = V[np.array(sorted(nxt))]                       # the back edge itself: a cast could slip past it
    E = E[(E[:, 1] < -0.05) & (E[:, 0] < -0.012) & (E[:, 2] > 1.01)]
    E = E[np.argsort(E[:, 2])]
    x, y = (_smooth_rows(np.interp(z, E[:, 2], E[:, k])[:, None], 60)[:, 0] for k in (0, 1))
    h, m = drop_to(np.stack([x + 0.0100, y - 0.004, z], 1), V, Q)
    h = _smooth_rows(h, 12)
    m = _smooth_rows(m * np.sign(-m[:, 1:2]), 30)
    m[:, 0] *= 0.5
    m /= np.linalg.norm(m, axis=1, keepdims=True)
    c = h + m * (0.0056 + 0.0050 * sstep(1.150, 1.090, z))[:, None]          # stays on top of the cloth that blouses over the sash
    # the upper end runs on into the neckband
    up = np.linspace(0, 1, 14)[1:, None]
    end = neck_c[-3] + nn[-3] * 0.0005
    mid = c[0] + np.array([0, 0.002, 0.020])
    q = (1 - up) ** 2 * c[0] + 2 * up * (1 - up) * mid + up ** 2 * end
    c = np.vstack([q[::-1], c])
    m = np.vstack([np.repeat(m[:1], len(q), 0), m])
    c = _smooth_rows(c, 8)
    back = strip(c, m, 0.026, 0.0060, 14, nv=7)
    return [neck, back]


# --- mason: apron and shoulder wrap -----------------------------------------------------------------------------------
@cached(WORK)
def mason_apron():
    """Farrier's cut: a bib that hangs over the belt and one leather panel per leg, so a knee can rise without tearing it."""
    DV, DQ = dressed_mesh()
    out = []
    nu, nz = 40, 44
    V = []
    for i in range(nz):
        t = i / (nz - 1)
        z = 1.345 - 0.293 * t
        hw = float(interp(np.array([z]), [1.00, 1.12, 1.345], [0.128, 0.116, 0.092])[0])
        for j in range(nu):
            u = 2 * j / (nu - 1) - 1
            V.append((hw * u, 0.190 - 0.045 * u * u, z))
    V = np.array(V, F)
    Q = np.array([(i * nu + j, i * nu + j + 1, (i + 1) * nu + j + 1, (i + 1) * nu + j) for i in range(nz - 1) for j in range(nu - 1)])
    i, j = np.divmod(np.arange(len(V)), nu)
    pin = np.where((i < 3) | (V[:, 2] < 1.072), 1.0, 0.0)
    hit, n = cast_front(V[pin > 0], DV, DQ)
    T = V.copy()
    T[pin > 0] = hit + n * 0.008
    low = V[:, 2] < 1.072                                   # the lower edge lies over the belt
    hit, n = cast_front(V[low], *gb.sash())
    T[low] = hit + n * 0.0205
    O = cloth.simulate(V, Q, (DV, DQ), pin, frames=40, target=T, bend=6.0, stiff=25, mass=0.45, move_frames=18)
    e = np.minimum(np.minimum(j, nu - 1 - j) * 0.0060, i * 0.0078)
    out.append((cloth.smooth(O, Q, 4, 0.5), Q, {"edge": e.astype(F)}, grid_low(O, nu, nz, 8, 9)))
    # leg panel (left): from the centre line to the outside of the thigh, rounded lower corners
    nu, nz = 44, 72
    V = []
    for i in range(nz):
        t = i / (nz - 1)
        for j in range(nu):
            u = j / (nu - 1)
            a = np.radians(0.4 + 74.6 * u)                 # 0 = straight ahead, 90 = left
            z = 1.040 - (0.545 - 0.045 * u ** 3 - 0.030 * (1 - u) ** 5) * t
            r = 0.185 + 0.040 * t
            V.append((0.0005 + r * np.sin(a) * 1.02, r * np.cos(a) * 0.97, z))
    V = np.array(V, F)
    Q = np.array([(i * nu + j, i * nu + j + 1, (i + 1) * nu + j + 1, (i + 1) * nu + j) for i in range(nz - 1) for j in range(nu - 1)])
    i, j = np.divmod(np.arange(len(V)), nu)
    pin = np.where(i < 5, 1.0, 0.0)
    c, n = drop_to(V[pin > 0] * np.array([0.80, 0.80, 1.0]), DV, DQ)
    T = V.copy()
    T[pin > 0] = c + n * 0.009
    T[pin > 0, 2] = V[pin > 0, 2]
    O = cloth.simulate(V, Q, (DV, DQ), pin, frames=48, target=T, bend=7.0, stiff=25, mass=0.45, move_frames=18)
    O = fair(cloth.smooth(O, Q, 4, 0.5), Q, 0.016)
    e = np.minimum(np.minimum(j, nu - 1 - j) * 0.0060, (nz - 1 - i) * 0.0078)
    out.append((O, Q, {"edge": e.astype(F)}))
    return out


LEG_GRID = (44, 72, 10, 12)


KNOT = np.array([-0.052, 0.137, 1.338], F)          # where the shawl is tied, on the right of the chest


def _pleats(t, sharp=1.7):
    """0..1..0 per unit of t: a soft round back and a narrow valley, as heavy wool folds."""
    q = np.abs(2.0 * (t - np.floor(t)) - 1.0)
    return 1.0 - q ** sharp


@cached(MODS)
def mason_mantle():
    """A heavy shawl: it lies on neck and shoulders and takes their outline, its folds run from the points of the shoulders to the knot and
    hang through between them, behind they hang from shoulder to shoulder; the hem is no line, and one finger thick."""
    def f(P0):
        P = mirror(P0)
        x, y, z = P0.T
        ax = np.abs(x)
        base = smin(sb.torso(P) - 0.012, np.minimum(capsule(P, sb.SH + (-0.004, 0, 0.002), sb.SH + sb.UA * 0.16, 0.0530, 0.0520), sb.arm(P) - 0.0040), 0.045)
        front = sstep(-0.035, 0.045, y)
        # ---- folds in front: a fan out of the knot, each hanging through on its way up to the shoulder
        dx, dz = x - KNOT[0], z - KNOT[2]
        r = np.hypot(dx, dz) + 1e-5
        reach = np.where(dx > 0, 0.26, 0.16)
        u = np.clip(r / reach, 0, 1)
        phi = np.arctan2(dz + 0.050 * np.sin(np.pi * u) ** 1.2, np.abs(dx) + 0.012)          # 0: level, pi/2: straight up
        n1 = noise(P0, 0.075, 3)
        fan = _pleats(phi * np.where(dx > 0, 3.3, 2.6) + 0.22 * n1 + 0.15)
        minor = _pleats(phi * np.where(dx > 0, 7.7, 6.1) + 0.30 * noise(P0, 0.05, 5) + 0.4, 1.3)
        amp = 0.0125 * sstep(0.02, 0.10, r) * (0.75 + 0.35 * noise(P0, 0.11, 8)) * (1 - 0.35 * sstep(0.75, 1.0, u))
        hf = amp * fan + 0.0030 * sstep(0.03, 0.09, r) * minor
        # ---- behind and over the shoulders: long bows that hang from one shoulder to the other
        bow = z + 0.050 * np.cos(np.pi * np.clip(ax / 0.16, 0, 1)) - 0.36 * np.maximum(ax - 0.150, 0) + 0.010 * noise(P0, 0.09, 11)
        hb = 0.0105 * _pleats(bow / 0.052 + 0.3 + 0.10 * n1) * (0.75 + 0.35 * noise(P0, 0.10, 12)) + 0.0022 * _pleats(bow / 0.021 + 0.25 * noise(P0, 0.06, 13), 1.3)
        h = hb * (1 - front) + hf * front
        flat = sstep(0.030, 0.0, z - 1.470 + 0.0)                                   # calm where it goes up to the neck
        d = base - 0.0085 - h * (0.35 + 0.65 * flat) * (1 - 0.45 * sstep(0.19, 0.26, ax))
        # ---- one side lies over the other: from the left shoulder across the chest to the knot
        over = (z - KNOT[2]) - 0.62 * (x - KNOT[0]) - 0.020 * np.sin(np.pi * np.clip((x - KNOT[0]) / 0.20, 0, 1)) + 0.004 * noise(P0, 0.04, 21)
        d = d - 0.0065 * sstep(0.0035, -0.0035, over) * front * sstep(-0.05, 0.0, dx)
        # ---- the hem: deep behind, over the outer third of the upper arm, up to the knot in front
        th = np.arctan2(x, y)
        low = interp(np.degrees(th), [-180, -140, -100, -75, -45, -21, 0, 30, 55, 80, 105, 145, 180],
                     [1.236, 1.262, 1.302, 1.312, 1.304, 1.300, 1.290, 1.268, 1.284, 1.304, 1.300, 1.258, 1.236])
        low = low + 0.0060 * noise(P0, 0.090, 31) + 0.0035 * np.sin(th * 9.0 + 1.3) + 0.35 * h
        low = low - 0.05 * np.maximum(ax - 0.165, 0)
        d = smax(d, low - z, 0.0055)
        # ---- round the neck: a fold laid over, lower in front, not one tube
        rr = np.hypot(x / 1.06, y + 0.012) - 0.0790
        zr = z - (1.4570 - 0.027 * np.cos(th) - 0.006 * np.cos(2 * th) + 0.005 * np.sin(2 * th + 1.0))
        a = np.arctan2(zr, rr)
        ring = np.hypot(rr * 0.92, zr * (1.0 + 0.25 * (zr < 0))) - 0.0185 * (1 + 0.10 * np.sin(3 * a + 2.0 * th + 0.8 * n1) + 0.05 * np.sin(5 * a - 3 * th))
        d = smin(d, ring, 0.016)
        d = smax(d, 0.0600 - np.hypot(x / 1.05, y + 0.008), 0.006)
        # ---- the knot
        q = P0 - KNOT
        k = ellipsoid(P0, KNOT + (0, 0.004, 0), (0.030, 0.020, 0.024))
        k = k - 0.0030 * np.sin(q[:, 0] * 150 + q[:, 2] * 95) - 0.0018 * np.sin(q[:, 2] * 260 - q[:, 0] * 60)
        d = smin(d, k, 0.007)
        return d * 0.75
    return sdf.surface_nets(f, (-0.32, -0.22, 1.16), (0.32, 0.23, 1.56), 0.0036)


@cached(MODS)
def mason_shawl_end():
    """What hangs out of the knot: one end of the shawl, gathered above, opening into folds."""
    t = np.linspace(0, 1, 60)
    z = KNOT[2] + 0.004 - 0.168 * t
    x = KNOT[0] - 0.012 * t - 0.005 * np.sin(5.0 * t)
    ys = np.linspace(0.02, 0.24, 441)
    y = [ys[np.nonzero(sb.torso(np.stack([np.full(441, abs(px)), ys, np.full(441, pz)], 1).astype(F)) < 0.034)[0].max()] for px, pz in zip(x, z)]
    c = _smooth_rows(np.stack([x, np.maximum.accumulate(np.array(y)[::-1])[::-1], z], 1), 8)
    n = np.tile((0.0, 1.0, 0.10), (60, 1))
    wide = 0.034 + 0.058 * sstep(0.0, 0.8, t)
    V, Q, at, (L, T) = strip(c, n, wide, 0.0085, 9, nv=17, low_nv=9, ripple=lambda u, k: 0.0095 * sstep(0.05, 0.55, u) * np.sin(k * 5.2 + 0.7 + 0.6 * u), sheet=True)

    def askew(P):
        P = np.array(P, F)
        k = np.clip((KNOT[2] - P[:, 2]) / 0.168, 0, 1)
        P[:, 2] += 0.42 * (P[:, 0] - KNOT[0] + 0.012) * k * k
        return P
    return askew(V), Q, at, (askew(L), T)


@cached(WORK)
def mason_straps():
    """Apron ties around the waist (over the sash) with a side knot."""
    th = np.linspace(-np.pi * 1.006, np.pi * 1.006, 140)
    p = np.stack([0.30 * np.sin(th), 0.30 * np.cos(th), 1.060 + 0.010 * np.cos(th)], 1)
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
    return strip(c + np.array(n) * 0.0100, n, 0.036, 0.0070, 32, nv=7)


# --- tide: long fitted coat with split skirt --------------------------------------------------------------------------
@cached(WORK)
def tide_coat():
    def keep(C):
        x, y, z = C.T
        s, r = sk.along(C)
        open_front = (y > 0) & (np.abs(x) < interp(z, [1.0, 1.06, 1.20, 1.36, 1.43], [0.018, 0.022, 0.052, 0.080, 0.086]))
        sleeve = (np.abs(x) > 0.13) & (r < 0.120) & (s > 0.05)
        return np.where(sleeve, s < 1.50, z > 0.985) & ~(open_front & ~sleeve) & ~neck_hole(C, 0.074, 1.42)
    el = sk.EL - sk.BIS * 0 + np.array([0, -0.004, 0], F)
    tube = [(sk.SH, 0.0640), (sk.SH + sk.UA * 0.15, 0.0640), (el, 0.0600), (sk.EL + sk.FA * 0.15, 0.0660)]
    V, Q = cloth.shell(lambda P: coat_field(P, 0.0085, tube, web=0.070), (-0.64, -0.2, 0.93), (0.64, 0.28, 1.56), 0.0085, keep)
    s, r = sk.along(V)
    armv = (np.abs(V[:, 0]) > 0.15) & (r < 0.125) & (s > 0.10)
    pin = np.where((V[:, 2] > 1.42) & (np.abs(V[:, 0]) < 0.14), 1.0, 0.0)
    band, T = cinch(V, 0.98, 1.058, 0.965, 0.016)
    band &= ~armv
    T = np.where(band[:, None], T, V)
    pin[band] = 1.0
    cuff = armv & (s > 1.42)
    M = mirror(V)
    ax = sk.EL + ((M - sk.EL) @ sk.FA)[:, None] * sk.FA
    tg = ax + (M - ax) * 0.84 - sk.FA * 0.018
    tg[:, 0] *= np.sign(V[:, 0])
    T = np.where(cuff[:, None], tg, T).astype(F)
    pin[cuff] = 1.0
    O = cloth.simulate(V, Q, dressed_work(), pin, frames=36, target=T, bend=0.6, stiff=16, move_frames=16)
    O = fair(cloth.smooth(O, Q, 3, 0.5), Q)
    return O, Q, {"seam": sleeve_seams(V, 1.50).astype(F)}


@cached(WORK + ("folds",))
def tide_coat_worn():
    return folds.coat(*tide_coat())


SKIRT_GRID = (50, 80, 14, 9)


@cached(WORK)
def tide_skirt():
    """Left and right coat tails: open at the front and at the centre back."""
    out = []
    nu, nz = 50, 80
    for side in (1, -1):
        th = np.linspace(np.radians(20), np.radians(177), nu)
        V = []
        for i in range(nz):
            t = i / (nz - 1)
            z = 1.035 - 0.575 * t
            fl = 1 + 0.58 * t
            for a in th:
                V.append((0.172 * np.sin(a) * fl, 0.142 * np.cos(a) * fl * (1 + 0.10 * t) - 0.004 - 0.015 * t, z - 0.03 * t * np.cos(a)))
        V = np.array(V, F)
        Q = np.array([(i * nu + j, i * nu + j + 1, (i + 1) * nu + j + 1, (i + 1) * nu + j) for i in range(nz - 1) for j in range(nu - 1)])
        pin = np.where(np.arange(len(V)) // nu < 4, 1.0, 0.0)
        T = V.copy()
        T[pin > 0, 0] *= 0.94
        T[pin > 0, 1] *= 0.94
        O = cloth.simulate(V, Q, dressed_mesh(), pin, frames=48, target=T, bend=1.5, stiff=15, move_frames=14)
        O = fair(cloth.smooth(O, Q, 2, 0.5), Q, 0.016)
        i, j = np.divmod(np.arange(len(V)), nu)
        e = np.minimum(np.minimum(j, nu - 1 - j) * 0.011, (nz - 1 - i) * 0.0085)
        if side < 0:
            O = O.copy()
            O[:, 0] *= -1
            Q = Q[:, ::-1]
        out.append((O, Q[:, ::-1], {"edge": e.astype(F)}))
    return out


@cached(WORK + ("folds",))
def tide_collar():
    """The band runs along the edge of the coat itself: up the front, round the neck and down again."""
    V, Q, _ = tide_coat_worn()
    lp = max(loops(Q), key=lambda l: (V[l, 2].max(), len(l)))
    P = V[lp]
    ia, ib = (int(np.argmin(np.linalg.norm(P - np.array([sx * 0.022, 0.13, 1.066]), axis=1))) for sx in (1, -1))
    n = len(P)
    p = min((P[np.arange(a, a + (b - a) % n + 1) % n][::d] for a, b, d in ((ia, ib, 1), (ib, ia, -1))), key=lambda w: np.linalg.norm(w - np.array([0, -0.08, 1.46]), axis=1).min())
    p = _smooth_rows(resample([tuple(q) for q in p[:-2:3]] + [tuple(p[-1])], 170)[0], 12)
    c, nn = drop_to(p, V, Q)
    hint = p - np.stack([0 * p[:, 0], 0 * p[:, 1], np.minimum(p[:, 2], 1.36)], 1)
    nn = _smooth_rows(nn * np.sign((nn * hint).sum(1, keepdims=True) + 1e-6), 16)
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    return strip(p + nn * 0.0052, nn, 0.030, 0.0070, 30, nv=7)


UNDER_GRID = (81, 81, 8, 7)


@cached(MODS)
def under_wrap(kind):
    """What a woman wears next to the skin, seen in the neckline.  'cross': a shirt that closes below the throat, left over right; 'band':
    the bound chest of a fighter, one long strip of cloth wound round and round."""
    nu, nz = UNDER_GRID[:2]
    x = np.linspace(-0.108, 0.108, nu)
    X, t = np.meshgrid(x, np.linspace(0, 1, nz))
    top = 1.368 + 0.92 * np.abs(X - 0.004) if kind == "cross" else 1.352 + 0.22 * np.abs(X)
    Z = 1.120 + (np.minimum(top, 1.432) - 1.120) * t
    P = np.stack([X, np.full_like(X, 0.12), Z], -1).reshape(-1, 3).astype(F)
    body = lambda q: sb.torso(mirror(q))
    x, z = P[:, 0], P[:, 2]
    if kind == "cross":
        over = (z - 1.368) - 0.92 * (x - 0.004)                                # < 0: the left half, lying on top, up to its edge
        h = 0.0042 + 0.0026 * sstep(0.0015, -0.0015, over) + 0.0012 * np.exp(-((over + 0.006) / 0.004) ** 2)
        seam = np.abs(over + 0.011)
        h -= 0.0130 * sstep(0.008, 0.026, gb.NECK_V + 2.35 * np.abs(x) - z)      # where the tunic covers it, it stays well inside: two sheets this close would come through each other
    else:
        k = (z + 0.16 * x * np.sin(z * 90) - 1.10) / 0.021
        f = k % 1.0
        h = 0.0040 + 0.0024 * f ** 0.7 * sstep(1.0, 0.93, f) + 0.0005 * noise(P, 0.011, 81)
        seam = np.ones(len(P))
    out, n = project(body, P, 0.0)
    V = (out + n * h[:, None]).astype(F)
    i, j = np.meshgrid(np.arange(nz - 1), np.arange(nu - 1), indexing="ij")
    Q = np.stack([i * nu + j, (i + 1) * nu + j, (i + 1) * nu + j + 1, i * nu + j + 1], -1).reshape(-1, 4)
    return V, Q, {"seam": seam.astype(F)}


# --- ember: high collar, layered sleeveless vest ----------------------------------------------------------------------
TIER = 1.140            # hem of the short upper vest


def lapel_x(z):
    """Centre line of the ember lapels: right over the neckband of the tunic, closed below its V."""
    return interp(z, [0.80, 0.98, 1.03, gb.NECK_V - 0.004, gb.NECK_V + 0.078, gb.NECK_V + 0.142, 1.425], [0.074, 0.030, 0.0185, 0.0185, 0.0370, 0.0600, 0.0670])


@cached(WORK)
def ember_vest():
    """Under vest with a flared skirt (0) and a short, stiffer over vest with a slight cap at the shoulder (1)."""
    out = []
    for layer in (0, 1):
        def keep(C, layer=layer):
            x, y, z = C.T
            ax = np.abs(x)
            open_front = (y > 0) & (ax < lapel_x(z) - 0.007)
            hem = z > (0.800 + 0.045 * np.exp(-(x / 0.05) ** 2) if layer == 0 else TIER)
            # armhole: an upright oval around the joint, cut just outside the deltoid's root
            q = np.hypot((y + 0.004) / 0.070, (z - 1.352) / (0.076 if layer == 0 else 0.070))
            hole = (ax > 0.105) & (q < 1.0) if layer == 0 else (ax > 0.120) & (q < 1.0) & (z < 1.415)
            cap = ax < np.where(z > 1.27, 0.156 if layer == 0 else 0.176, np.where(z > 1.21, 0.183 + 0.007 * layer, 0.30))
            slit = (np.abs(y + 0.03) < 0.0055) & (z < 0.97) & (ax > 0.1) | (ax < 0.0055) & (y < 0) & (z < 0.955)
            if layer == 0:                                  # only a clean ring of the under vest runs on under the short one
                hem = hem & (z < TIER + 0.048)
            return ~open_front & hem & ~hole & ~neck_hole(C, 0.080) & cap & ~slit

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
                d = smin(d, capsule(P, (0.120, -0.004, 1.392), (0.200, -0.004, 1.396), 0.068, 0.062), 0.03)
            return d
        V, Q = cloth.shell(f, (-0.28, -0.22, 0.72), (0.28, 0.24, 1.54), 0.0080, keep)
        z = V[:, 2]
        pin = np.where((z > 1.415) & (np.abs(V[:, 0]) < 0.15), 1.0, 0.0)
        T = None
        if layer == 0:
            band, T = cinch(V, 1.000, 1.058, 0.95, 0.018)
            pin[band] = 1.0
            pin[z > TIER + 0.040] = 1.0
        else:
            pin[(z > 1.405)] = 1.0
        O = cloth.simulate(V, Q, dressed_mesh(), pin, frames=32, target=T, bend=2.5 + 5 * layer, stiff=20, mass=0.35, move_frames=14)
        O = fair(cloth.smooth(O, Q, 3, 0.5), Q)
        hem = np.abs(z - (0.815 if layer == 0 else TIER + 0.018))
        back = np.where(V[:, 1] < 0, np.abs(V[:, 0]), 1.0)
        side = np.where((np.abs(V[:, 0]) > 0.10) & (z < 1.28), np.abs(V[:, 1] + 0.004), 1.0)
        out.append((O, Q, {"seam": np.minimum(np.minimum(hem, back), side).astype(F)}))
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


def ember_trim(sheets):
    """One continuous lapel per side, sewn on the front edge of the short vest from under the standing collar down to its hem and on
    along the under vest into the sash.  sheets: the finished under vest and short vest."""
    (V0, Q0), (V1, Q1) = sheets
    E0, E1 = V0[np.concatenate(loops(Q0))], V1[np.concatenate(loops(Q1))]

    def front(E, sx, z0, z1):
        S = E * (sx, 1, 1)
        S = S[(S[:, 1] > 0.02) & (S[:, 0] > 0) & (S[:, 0] < 0.085) & (S[:, 2] > z0) & (S[:, 2] < z1)]
        S = S[np.argsort(S[:, 2])]
        return S[:, 2], _smooth_rows(S[:, :2], 6)
    out = []
    for sx in (1, -1):
        z = np.linspace(1.4900, 1.0480, 172)           # the vest's neckline climbs on to the collar
        zu, U = front(E0, sx, 1.035, TIER + 0.030)
        zv, S = front(E1, sx, TIER + 0.014, 1.497)
        k = sstep(TIER - 0.020, TIER + 0.030, z)
        x = (np.interp(z, zv, S[:, 0]) + 0.0060) * k + (np.interp(z, zu, U[:, 0]) + 0.0030) * (1 - k)
        y = np.interp(z, zv, S[:, 1]) * k + (np.interp(z, zu, U[:, 1]) + 0.0025) * (1 - k)
        c = _smooth_rows(np.stack([x, y, z], 1), 60)
        # across the ribbon: square to its run, lying on the vest; the inner edge leans in over the neckband
        t = np.gradient(c, axis=0)
        t /= np.linalg.norm(t, axis=1, keepdims=True)
        _, nv = drop_to((c + (0.014, 0, 0)) * (sx, 1, 1), V1, Q1)
        nv = nv * (sx, 1, 1)
        g = sdf.gradient(lambda P: sb.torso(mirror(P)), (c * (sx, 1, 1)).astype(F)) * (sx, 1, 1)
        nv = nv * np.sign((nv * g).sum(1, keepdims=True) + 1e-9)
        n = nv * k[:, None] + g / np.linalg.norm(g, axis=1, keepdims=True) * (1 - k[:, None]) - np.outer(0.15 * sstep(1.12, 1.20, z), (1, 0, 0))
        n = _smooth_rows(n - t * (n * t).sum(1, keepdims=True), 60)
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        w = 0.0370 - 0.015 * sstep(1.390, 1.480, z)               # narrows into the mitre under the collar
        lift = 0.0052 - 0.0060 * sstep(1.468, 1.490, z) + (0.0014 if sx > 0 else 0.0) * sstep(1.30, 1.20, z)
        out.append(strip((c + n * lift[:, None]) * (sx, 1, 1), n * (sx, 1, 1), w, 0.0060, 22, nv=7))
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


SCARF_GRID = (150, 40, 25, 7)


@cached(MODS)
def vane_scarf():
    """Two turns of a long scarf.  Each turn is a grid (along the cloth x across it), so the maps run straight along the strip; its
    two hems lie hidden on the inner side, the free ends are tucked in at the back."""
    out = []
    nu, nv = SCARF_GRID[:2]
    for k, (z0, r0, tr, tilt, start) in enumerate(((1.436, 0.116, 0.0340, 0.016, -3.75), (1.486, 0.102, 0.0290, -0.013, -2.75))):
        t = np.linspace(0, 1, nu)
        th = start + (TAU + 0.35) * t                                # the end lies over the beginning
        a = np.linspace(-2.62, 2.62, nv)                             # across: 0 = outside of the coil
        th, a = np.meshgrid(th, a, indexing="ij")
        T = np.repeat(t[:, None], nv, 1)
        tuck_in = 0.006 * sstep(0.10, 0.0, T) - 0.002 * sstep(0.90, 1.0, T)
        # soft folds that run along the cloth, drift across it and pinch a little at the back
        w = 1.1 * np.sin(th + 0.6 + 2 * k) + 0.5 * np.sin(2 * th + k)
        fold = 0.0038 * np.sin(3.1 * a + w) + 0.0017 * np.sin(6.3 * a - 1.4 * w + k) + 0.0008 * np.sin(11 * a + 2 * w)
        fold = fold * sstep(2.6, 1.9, np.abs(a)) * (1 + 0.25 * np.sin(th * 1.0 + 1.9))
        r = tr * (1 + 0.05 * np.sin(2 * th + 1.3 * k)) + fold - tuck_in
        out_, up = r * np.cos(a) * 0.92, r * np.sin(a) * 1.10
        rad = r0 + 0.012 * np.cos(th) * (k == 0) + out_
        x = rad * 1.10 * np.sin(th)
        y = rad * 1.02 * np.cos(th) - 0.006
        z = z0 + tilt * np.sin(th + k) - 0.018 * np.cos(th) + up
        V = np.stack([x, y, z], -1).reshape(-1, 3).astype(F)
        i, j = np.meshgrid(np.arange(nu - 1), np.arange(nv - 1), indexing="ij")
        Q = np.stack([i * nv + j, (i + 1) * nv + j, (i + 1) * nv + j + 1, i * nv + j + 1], -1).reshape(-1, 4)
        c = np.stack([r0 * 1.10 * np.sin(th), r0 * np.cos(th), z - up], -1).reshape(-1, 3)
        n = np.cross(V[Q[:, 2]] - V[Q[:, 0]], V[Q[:, 3]] - V[Q[:, 1]])
        if (n * (V - c)[Q[:, 0]]).sum() < 0:
            Q = Q[:, ::-1]
        e = np.minimum(T, 1 - T) * TAU * r0
        e = np.minimum(e, (np.minimum(np.arange(nv), nv - 1 - np.arange(nv)) * 0.0045)[None, :])
        out.append((V, Q, {"edge": e.reshape(-1).astype(F)}))
    return out


def scarf_low(V):
    nu, nv, cu, cv = SCARF_GRID
    return grid_low(V, nv, nu, cv, cu)


@cached(WORK)
def vane_robe():
    """Undershirt with wide sleeves, cut in one piece with its (hidden) body, workshop pose: nothing can open at the armhole."""
    def keep(C):
        x, y, z = C.T
        s, r = sk.along(C)
        sleeve = (np.abs(x) > 0.13) & (r < np.where(s > 0.55, 0.30, 0.125)) & (s > 0.05)
        mouth = 1.66 + 0.9 * (sk.EL[2] + 0.02 - z)               # cut slanting back
        return np.where(sleeve, s < np.clip(mouth, 1.60, 1.80), z > 1.155) & ~neck_hole(C, 0.080, 1.40)
    dn = np.array([0, 0, -1.0], F)
    tube = [(sk.SH, 0.0640), (sk.SH + sk.UA * 0.15, 0.0650), (sk.EL + np.array([0, -0.004, 0], F), 0.0660), (sk.EL + sk.FA * 0.24, 0.0720)]
    drop = [(sk.SH + sk.UA * 0.17, 0.0560), (sk.EL + dn * 0.030, 0.0660), (sk.EL + sk.FA * 0.10 + dn * 0.062, 0.0790), (sk.EL + sk.FA * 0.24 + dn * 0.092, 0.0850)]

    def f(P):
        d = coat_field(P, 0.0070, tube, web=0.070)
        M = mirror(P)
        return smin(d, np.where(M[:, 0] > 0.16, polyline(M, [p for p, _ in drop], [r for _, r in drop]), 1.0), 0.03)
    V, Q = cloth.shell(f, (-0.68, -0.22, 0.86), (0.68, 0.30, 1.56), 0.0085, keep)
    pin = np.where((V[:, 2] > 1.41) & (np.abs(V[:, 0]) < 0.14), 1.0, 0.0)
    pin[(V[:, 2] < 1.172) & (np.abs(V[:, 0]) < 0.17)] = 1.0
    O = cloth.simulate(V, Q, dressed_work(), pin, frames=40, bend=0.7, stiff=16)
    O = fair(cloth.smooth(O, Q, 3, 0.5), Q, 0.016)
    lift = 0.0060 * sstep(0.180, 0.240, np.abs(V[:, 0])) * sstep(0.480, 0.390, np.abs(V[:, 0]))
    O = (O + lp.normals(O, Q) * lift[:, None]).astype(F)          # room for the arm below the armpit: it came through in a fall
    from scipy.spatial import cKDTree
    s, _ = sk.along(V)
    rim = np.concatenate([V[l] for l in __import__("hems").loops(Q) if s[l].mean() > 1.2])
    return O, Q, {"seam": sleeve_seams(V, 1.99).astype(F), "edge": cKDTree(rim).query(V)[0].astype(F)}


@cached(WORK)
def vane_jerkin():
    """Sleeveless outer coat, closed in front and held by the sash; a yoke with a soft point is stitched on in front and behind."""
    def keep(C):
        x, y, z = C.T
        ax = np.abs(x)
        hole = (np.hypot((y + 0.004) / 0.074, (z - 1.352) / 0.080) < 1.0) & (ax > 0.105)
        return ~neck_hole(C, 0.108, 1.38) & (z > 0.985) & ~hole & (ax < np.where(z > 1.27, 0.158, np.where(z > 1.20, 0.178, 0.30)))
    V, Q = cloth.shell(lambda P: coat_field(P, 0.0190), (-0.28, -0.22, 0.93), (0.28, 0.24, 1.56), 0.0080, keep)
    x, y, z = V.T
    pin = np.where((z > 1.405) & (np.abs(x) < 0.15), 1.0, 0.0)
    band, T = cinch(V, 0.98, 1.060, 0.955, 0.017)
    pin[band] = 1.0
    O = cloth.simulate(V, Q, dressed_work(), pin, frames=34, target=T, bend=2.0, stiff=18, move_frames=16)
    O = fair(cloth.smooth(O, Q, 3, 0.5), Q)
    yoke = np.abs(z - (1.262 - 0.070 * np.exp(-(x / 0.060) ** 2) + 0.55 * np.maximum(np.abs(x) - 0.10, 0.0)))
    side = np.where((np.abs(x) > 0.10) & (z < 1.27), np.abs(y + 0.004), 1.0)
    wrap = np.where((y > 0) & (z < 1.19), np.abs(x + 0.030 + 0.20 * (1.19 - z)), 1.0) * 0.98                   # front overlap
    from scipy.spatial import cKDTree
    rim = np.concatenate([V[l] for l in __import__("hems").loops(Q)])
    return O, Q, {"seam": np.minimum(np.minimum(yoke, side), wrap).astype(F), "edge": np.where(z > 1.1, cKDTree(rim).query(V)[0], 1.0).astype(F)}


@cached(WORK + ("folds",))
def vane_jerkin_worn():
    return folds.jerkin(*vane_jerkin())


@cached(WORK + ("folds",))
def vane_robe_worn():
    return folds.robe(*vane_robe())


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


@cached(WORK)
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
        out.append(strip(c + n * 0.006, n, 0.026, 0.0070, 30, nv=7))
    return out
