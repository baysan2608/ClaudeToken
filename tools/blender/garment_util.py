"""Shared garment helpers: mirroring, sash / trouser volumes that outer layers rest on, swept ribbons, projections."""
import numpy as np

import clay  # noqa: F401  (bpy first)
import sculpt_body as sb
import sdf
from sdf import F, capsule, ellipsoid, interp, smin, sstep

TAU = 2 * np.pi


def mirror(P):
    P = P.copy()
    P[:, 0] = np.abs(P[:, 0])
    return P


def leg_y(z):
    """Forward offset of the leg axis."""
    return interp(z, [0.085, 0.495, 0.9], [-0.005, 0.045, 0.0])


def trousers_field(P0, extra=0.0):
    P = mirror(P0)
    d = smin(sb.torso(P) - 0.014 - extra, ellipsoid(P, (0, -0.012, 0.930), (0.160 + extra, 0.118 + extra, 0.12)), 0.03)
    k = smin(capsule(P, (0.099, -0.002, 0.88), (0.099, 0.040, 0.50), 0.098 + extra, 0.084 + extra),
             capsule(P, (0.099, 0.040, 0.50), (0.095, 0.000, 0.30), 0.084 + extra, 0.066), 0.04)
    return smin(d, k, 0.03)


def project(field, P, off=0.0, it=6):
    """Move points onto the iso-surface field = off along the gradient; returns points and outward normals."""
    P = np.array(P, F)
    for _ in range(it):
        g = sdf.gradient(field, P)
        d = field(P) - off
        P = P - (d / np.maximum((g * g).sum(1), 0.05))[:, None] * g
    g = sdf.gradient(field, P)
    return P.astype(F), g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6)


# --- strips swept over a surface ------------------------------------------------------------------------------------
def resample(pts, n):
    from scipy.interpolate import CubicSpline
    pts = np.asarray(pts, float)
    t = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
    c = CubicSpline(t, pts)
    s = np.linspace(0, t[-1], n)
    return c(s), s


def ribbon(center, normal, width, thick, nv=8, ripple=None, round_edge=0.35, wave=None):
    """Closed flat strip: center (n,3), normal (n,3), width scalar/array.  Returns V, Q, attrs(edge distance)."""
    C = np.asarray(center, float)
    n = len(C)
    T = np.gradient(C, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    N = np.asarray(normal, float)
    N = N - T * (N * T).sum(1, keepdims=True)
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    B = np.cross(T, N)
    width = np.broadcast_to(width, n)
    # cross-section loop: top side left to right, then bottom side back
    u = np.linspace(-1, 1, nv)
    prof = [(a, 0.5 * (1 - round_edge * abs(a) ** 6)) for a in u] + [(a, -0.5 * (1 - round_edge * abs(a) ** 6)) for a in u[::-1]]
    m = len(prof)
    V = np.zeros((n, m, 3))
    E = np.zeros((n, m))
    for j, (a, h) in enumerate(prof):
        off = thick * h
        if ripple is not None:
            off = off + ripple(np.arange(n) / (n - 1), a)
        V[:, j] = C + B * (a * width / 2)[:, None] + N * (np.broadcast_to(off, n))[:, None]
        E[:, j] = (1 - abs(a)) * width / 2
    Q = []
    for i in range(n - 1):
        for j in range(m):
            k = (j + 1) % m
            Q.append((i * m + j, i * m + k, (i + 1) * m + k, (i + 1) * m + j))
    half = nv
    for i, flip in ((0, False), (n - 1, True)):
        for j in range(half - 1):
            q = (i * m + j, i * m + m - 1 - j, i * m + m - 2 - j, i * m + j + 1)
            Q.append(q if not flip else q[::-1])
    V = V.reshape(-1, 3)
    Q = np.array(Q)
    # orient outwards
    c = V[Q].mean(1)
    nn = np.cross(V[Q[:, 2]] - V[Q[:, 0]], V[Q[:, 3]] - V[Q[:, 1]])
    if (nn * (c - V.mean(0))).sum() < 0:
        Q = Q[:, ::-1]
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))]
    ends = np.minimum(s, s[-1] - s)
    return V.astype(F), Q, {"edge": np.minimum(E, ends[:, None]).ravel().astype(F)}


def drop_to(P, V, Q):
    """Closest point and outward normal on a mesh (A frame)."""
    from mathutils.bvhtree import BVHTree
    t = BVHTree.FromPolygons(V.tolist(), Q.tolist())
    out, nrm = [], []
    for p in P:
        c, n, i, d = t.find_nearest(p.tolist())
        out.append(c)
        nrm.append(n)
    return np.array(out), np.array(nrm)


def cast_front(P, V, Q, d=(0, -1, 0), start=0.3):
    from mathutils.bvhtree import BVHTree
    t = BVHTree.FromPolygons(V.tolist(), Q.tolist())
    out, nrm = [], []
    d = np.asarray(d, float)
    for p in P:
        c, n, i, dist = t.ray_cast((p - d * start).tolist(), d.tolist())
        if c is None:
            c, n, i, dist = t.find_nearest(p.tolist())
        n = np.array(n)
        if n @ d > 0:
            n = -n
        out.append(c)
        nrm.append(n)
    return np.array(out), np.array(nrm)


def _smooth_rows(A, it):
    A = np.array(A)
    for _ in range(it):
        A[1:-1] = 0.25 * A[:-2] + 0.5 * A[1:-1] + 0.25 * A[2:]
    return A
