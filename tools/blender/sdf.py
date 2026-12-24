"""Small signed-distance-field sculpting kit (numpy).

Shapes are plain functions of an (N, 3) float array in the authoring frame A (x = character left, y = forward, z = up;
metres) returning (N,) distances, negative inside.  `surface_nets` turns a field into a clean quad mesh; only blocks that
can contain the surface are evaluated at full resolution, so millimetre voxels over a whole body stay cheap.
"""
import numpy as np

F = np.float32


def v3(*p):
    return np.array(p if len(p) == 3 else p[0], dtype=F)


def norm(v):
    v = np.asarray(v, dtype=F)
    return v / max(float(np.linalg.norm(v)), 1e-9)


# --- primitives -----------------------------------------------------------------------------------------------------
def sphere(P, c, r):
    return np.linalg.norm(P - v3(c), axis=1) - r


def ellipsoid(P, c, r, R=None):
    """R: optional 3x3 whose ROWS are the local axes of the ellipsoid."""
    q = P - v3(c)
    if R is not None:
        q = q @ np.asarray(R, dtype=F).T
    r = v3(r)
    k0 = np.linalg.norm(q / r, axis=1)
    k1 = np.linalg.norm(q / (r * r), axis=1)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)


def capsule(P, a, b, ra, rb=None):
    """Capsule whose radius goes linearly from ra (at a) to rb (at b)."""
    rb = ra if rb is None else rb
    a, b = v3(a), v3(b)
    ab = b - a
    t = np.clip(((P - a) @ ab) / float(ab @ ab), 0.0, 1.0)
    return np.linalg.norm(P - a - t[:, None] * ab, axis=1) - (ra + (rb - ra) * t)


def flat_capsule(P, a, b, ra, rb, wide, ratio):
    """Capsule squashed along `wide`-perpendicular direction: cross-section is `ratio` times wider along `wide`."""
    a, b, w = v3(a), v3(b), norm(wide)
    ab = b - a
    t = np.clip(((P - a) @ ab) / float(ab @ ab), 0.0, 1.0)
    q = P - a - t[:, None] * ab
    c = q @ w
    q = q - (c * (1.0 - 1.0 / ratio))[:, None] * w
    return (np.linalg.norm(q, axis=1) - (ra + (rb - ra) * t)) * 0.9


def polyline(P, pts, radii):
    d = None
    for i in range(len(pts) - 1):
        e = capsule(P, pts[i], pts[i + 1], radii[i], radii[i + 1])
        d = e if d is None else np.minimum(d, e)
    return d


def box(P, c, h, r=0.0, R=None):
    q = P - v3(c)
    if R is not None:
        q = q @ np.asarray(R, dtype=F).T
    q = np.abs(q) - (v3(h) - r)
    return np.linalg.norm(np.maximum(q, 0.0), axis=1) + np.minimum(q.max(axis=1), 0.0) - r


def plane(P, p, n):
    """Half space: negative on the side opposite to n."""
    return (P - v3(p)) @ norm(n)


# --- operators ------------------------------------------------------------------------------------------------------
def smin(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def smax(a, b, k):
    return -smin(-a, -b, k)


def sub(a, b, k):
    """a minus b with a rounded edge."""
    return smax(a, -b, k)


def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def gauss(*terms):
    """gauss((value, sigma), ...) = product of Gaussians."""
    s = 0.0
    for v, sg in terms:
        s = s + (v / sg) ** 2
    return np.exp(-s)


def interp(x, xs, ys):
    """Monotone-ish smooth (pchip) interpolation through control points."""
    from scipy.interpolate import PchipInterpolator
    f = PchipInterpolator(np.asarray(xs, float), np.asarray(ys, float), extrapolate=False)
    return f(np.clip(x, xs[0], xs[-1])).astype(F)


def mirrored(f):
    """Evaluate a left-side field on both sides."""
    def g(P):
        Q = P.copy()
        Q[:, 0] = np.abs(Q[:, 0])
        return f(Q)
    return g


# --- noise ----------------------------------------------------------------------------------------------------------
_RS = np.random.RandomState(7)
_G = _RS.normal(size=(32, 32, 32)).astype(F)


def noise(P, scale, seed=0):
    """Smooth value noise, roughly in [-1, 1]; `scale` = feature size in metres."""
    q = P / scale + seed * 7.31 + 100.0
    i = np.floor(q).astype(np.int64)
    f = (q - i).astype(F)
    f = f * f * (3 - 2 * f)
    i = i & 31
    j = (i + 1) & 31
    g = _G

    def L(a, b, t):
        return a + (b - a) * t
    x0, y0, z0, x1, y1, z1 = i[:, 0], i[:, 1], i[:, 2], j[:, 0], j[:, 1], j[:, 2]
    c00 = L(g[x0, y0, z0], g[x1, y0, z0], f[:, 0])
    c10 = L(g[x0, y1, z0], g[x1, y1, z0], f[:, 0])
    c01 = L(g[x0, y0, z1], g[x1, y0, z1], f[:, 0])
    c11 = L(g[x0, y1, z1], g[x1, y1, z1], f[:, 0])
    return L(L(c00, c10, f[:, 1]), L(c01, c11, f[:, 1]), f[:, 2]) * 0.7


# --- iso-surface ----------------------------------------------------------------------------------------------------
def gradient(field, P, h=4e-4):
    g = np.empty_like(P)
    for a in range(3):
        d = np.zeros(3, dtype=F)
        d[a] = h
        g[:, a] = (field(P + d) - field(P - d)) / (2 * h)
    return g


_FIELD = None
WORKERS = 4


def _work(P):
    return _FIELD(P).astype(F)


def _pmap(field, chunks):
    """Evaluate in forked worker processes (the field may be any closure)."""
    global _FIELD
    import multiprocessing as mp
    _FIELD = field
    with mp.get_context("fork").Pool(WORKERS) as pool:
        return pool.map(_work, chunks)


def _eval(field, P, chunk=60000):
    if len(P) <= chunk * 2:
        return field(P).astype(F)
    return np.concatenate(_pmap(field, [P[i:i + chunk] for i in range(0, len(P), chunk)]))


def _grad(field, P, h=4e-4):
    n = len(P)
    Q = np.concatenate([P + s * h * np.eye(3, dtype=F)[a] for a in range(3) for s in (1, -1)])
    d = _eval(field, Q).reshape(6, n)
    return np.stack([d[0] - d[1], d[2] - d[3], d[4] - d[5]], 1) / (2 * h)


def surface_nets(field, lo, hi, vox, project=2):
    """Returns (verts (N,3), quads (M,4)), quads wound so that normals point outwards in the A frame."""
    lo, hi = np.asarray(lo, float), np.asarray(hi, float)
    B = 8
    n = (np.ceil((hi - lo) / vox / B).astype(int)) * B + 1
    ax = [lo[a] + vox * np.arange(n[a]) for a in range(3)]
    D = np.full(n, 1.0, dtype=F)
    # block centres
    nb = (n - 1) // B
    cb = [lo[a] + vox * (np.arange(nb[a]) * B + B / 2) for a in range(3)]
    C = np.stack(np.meshgrid(*cb, indexing="ij"), -1).reshape(-1, 3).astype(F)
    dc = _eval(field, C)
    act = np.abs(dc) < vox * B * 1.45
    sgn = np.where(dc < 0, -1.0, 1.0)
    bi = np.stack(np.unravel_index(np.arange(len(C)), nb), 1)
    # fill signs everywhere, then evaluate the active blocks exactly
    big = np.repeat(np.repeat(np.repeat(sgn.reshape(nb), B, 0), B, 1), B, 2).astype(F)
    D[:-1, :-1, :-1] = big
    mask = np.zeros(n, bool)
    for (i, j, k) in bi[act]:
        mask[i * B:i * B + B + 1, j * B:j * B + B + 1, k * B:k * B + B + 1] = True
    idx = np.argwhere(mask)
    P = np.stack([ax[a][idx[:, a]] for a in range(3)], 1).astype(F)
    D[mask] = _eval(field, P)
    # cells with a sign change
    s = D < 0
    c = [s[(i & 1):n[0] - 1 + (i & 1), ((i >> 1) & 1):n[1] - 1 + ((i >> 1) & 1), ((i >> 2) & 1):n[2] - 1 + ((i >> 2) & 1)] for i in range(8)]
    cnt = sum(x.astype(np.int8) for x in c)
    cells = (cnt > 0) & (cnt < 8)
    ci = np.argwhere(cells)
    vid = np.full(cells.shape, -1, dtype=np.int64)
    vid[cells] = np.arange(len(ci))
    # vertex = mean of edge crossings
    acc = np.zeros((len(ci), 3), F)
    num = np.zeros(len(ci), F)
    corner = np.array([[i & 1, (i >> 1) & 1, (i >> 2) & 1] for i in range(8)])
    val = np.stack([D[ci[:, 0] + co[0], ci[:, 1] + co[1], ci[:, 2] + co[2]] for co in corner], 1)
    for a in range(8):
        for b in range(a + 1, 8):
            if np.abs(corner[a] - corner[b]).sum() != 1:
                continue
            va, vb = val[:, a], val[:, b]
            x = (va < 0) != (vb < 0)
            t = np.where(x, va / np.where(x, va - vb, 1.0), 0.0)
            acc += np.where(x[:, None], corner[a] + t[:, None] * (corner[b] - corner[a]), 0.0)
            num += x
    V = (lo + vox * (ci + acc / num[:, None])).astype(F)
    # quads: one per sign-changing grid edge
    quads = []
    for a in range(3):
        u, v = (a + 1) % 3, (a + 2) % 3
        sl0 = [slice(1, n[k] - 1) for k in range(3)]
        sl0[a] = slice(0, n[a] - 1)
        sl1 = list(sl0)
        sl1[a] = slice(1, n[a])
        s0, s1 = s[tuple(sl0)], s[tuple(sl1)]
        e = np.argwhere(s0 != s1)
        ins = s0[tuple(e.T)]
        off = np.ones(3, int)
        off[a] = 0
        g = e + off
        du = np.zeros(3, int); du[u] = 1
        dv = np.zeros(3, int); dv[v] = 1
        q = np.stack([vid[tuple((g - du - dv).T)], vid[tuple((g - dv).T)], vid[tuple(g.T)], vid[tuple((g - du).T)]], 1)
        q[~ins] = q[~ins][:, ::-1]
        quads.append(q)
    Q = np.concatenate(quads)
    Q = Q[(Q >= 0).all(1)]
    for _ in range(project):
        d = _eval(field, V)
        g = _grad(field, V)
        gl = np.maximum((g * g).sum(1), 0.05)
        step = -(d / gl)[:, None] * g
        ln = np.linalg.norm(step, axis=1, keepdims=True)
        step *= np.minimum(1.0, 0.6 * vox / np.maximum(ln, 1e-9))
        V = V + step.astype(F)
    return V, Q
