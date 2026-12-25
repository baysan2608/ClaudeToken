"""Clean garment edges: faired hems for simulated cloth, and strips / panels whose low poly is a regular grid."""
import numpy as np

from sdf import F, sstep


# --- boundary loops -------------------------------------------------------------------------------------------------
def loops(Q):
    """Ordered boundary loops [vertex index array] (closed; meshes without pinched rims)."""
    k = Q.shape[1]
    e = np.concatenate([Q[:, [i, (i + 1) % k]] for i in range(k)])
    s = np.sort(e, 1)
    _, inv, cnt = np.unique(s, axis=0, return_inverse=True, return_counts=True)
    nxt = {}
    for a, b in e[cnt[inv.ravel()] == 1]:
        nxt.setdefault(int(a), []).append(int(b))
    out = []
    while nxt:
        a = next(iter(nxt))
        lp, cur = [a], a
        while cur in nxt:
            c = nxt[cur].pop()
            if not nxt[cur]:
                del nxt[cur]
            if c == a:
                break
            lp.append(c)
            cur = c
        out.append(np.array(lp))
    return out


def _arc(P, closed):
    d = np.linalg.norm(np.diff(np.vstack([P, P[:1]]) if closed else P, axis=0), axis=1)
    return np.r_[0, np.cumsum(d)]


def _fair_open(P, sigma, n):
    """Gaussian-smoothed open curve with fixed end points, n evenly spaced points."""
    s = _arc(P, False)
    m = max(int(s[-1] / 0.002), 8)
    t = np.linspace(0, s[-1], m)
    C = np.stack([np.interp(t, s, P[:, k]) for k in range(3)], 1)
    k = max(int(round(sigma / (s[-1] / (m - 1)))), 1)
    r = min(3 * k, m - 1)
    ker = np.exp(-0.5 * (np.arange(-r, r + 1) / k) ** 2)
    ker /= ker.sum()
    E = np.vstack([2 * C[0] - C[r:0:-1], C, 2 * C[-1] - C[-2:-r - 2:-1]])      # point reflection keeps the ends in place
    C = np.stack([np.convolve(E[:, j], ker, "valid") for j in range(3)], 1)
    s = _arc(C, False)
    u = np.linspace(0, s[-1], n)
    return np.stack([np.interp(u, s, C[:, j]) for j in range(3)], 1)


def _fair_closed(P, sigma):
    s = _arc(P, True)
    m = max(int(s[-1] / 0.002), 16)
    t = np.arange(m) * s[-1] / m
    X = np.vstack([P, P[:1]])
    C = np.stack([np.interp(t, s, X[:, k]) for k in range(3)], 1)
    f = np.fft.fftfreq(m, s[-1] / m)
    g = np.exp(-2 * (np.pi * f * sigma) ** 2)
    C = np.real(np.fft.ifft(np.fft.fft(C, axis=0) * g[:, None], axis=0))
    s2 = _arc(C, True)
    # keep every vertex near its old place: same parameter, evenly spaced
    u = (np.arange(len(P)) / len(P)) * s2[-1]
    X = np.vstack([C, C[:1]])
    R = np.stack([np.interp(u, s2, X[:, j]) for j in range(3)], 1)
    sh = min(range(-6, 7), key=lambda k: ((np.roll(R, k, 0) - P) ** 2).sum())
    return np.roll(R, sh, 0)


def fair(V, Q, sigma=0.012, corner=50.0, win=0.016, spread=14):
    """Smooth every open edge of a sheet into a clean curve with evenly spaced vertices.  Corners sharper than `corner`
    degrees stay; the correction fades into the cloth."""
    from cloth import smooth
    V = np.asarray(V, F)
    D = np.zeros_like(V)
    on = np.zeros(len(V), bool)
    for lp in loops(Q):
        P = V[lp].astype(float)
        n = len(P)
        L = _arc(P, True)[-1]
        if n < 8 or L < 0.03:
            continue
        w = max(int(round(win / (L / n))), 2)
        a, b = P - np.roll(P, w, 0), np.roll(P, -w, 0) - P
        c = (a * b).sum(1) / np.maximum(np.linalg.norm(a, axis=1) * np.linalg.norm(b, axis=1), 1e-9)
        ang = np.degrees(np.arccos(np.clip(c, -1, 1)))
        cs = [i for i in range(n) if ang[i] > corner and ang[i] >= max(ang[(i + k) % n] for k in range(-w, w + 1))]
        keep = []
        for i in cs:
            if not keep or i - keep[-1] > w:
                keep.append(i)
        if len(keep) < 2:
            R = _fair_closed(P, sigma)
        else:
            R = P.copy()
            for i, j in zip(keep, keep[1:] + [keep[0] + n]):
                idx = np.arange(i, j + 1) % n
                if len(idx) > 3:
                    R[idx] = _fair_open(P[idx], sigma, len(idx))
        D[lp] = R - P
        on[lp] = True
    fix = np.where(on, 0.0, 1.0).astype(F)
    D = smooth(D, Q, spread, 0.6, fix)
    return (V + D).astype(F)


# --- strips ---------------------------------------------------------------------------------------------------------
def strip(center, normal, width, thick, nseg, nv=9, low_nv=3, ripple=None, sheet=False, ends=True):
    """Band along a curve.  Returns (V, Q, attrs, (V_low, Q_low)): the closed sculpt for baking and a regular low poly, either
    a raised open band (top and two walls) or, for hanging tails, a single two-sided sheet."""
    from garment_util import _smooth_rows, resample, ribbon
    V, Q, at = ribbon(center, normal, width, thick, nv=nv, ripple=ripple)
    c = np.asarray(center, float)
    n = len(c)
    T = np.gradient(c, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    N = np.asarray(normal, float)
    N = N - T * (N * T).sum(1, keepdims=True)
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    b = np.cross(T, N)
    W = np.broadcast_to(np.asarray(width, float), n)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))]
    at_i = np.interp(np.linspace(0, s[-1], nseg + 1), s, np.arange(n))
    pick = lambda A: np.stack([np.interp(at_i, np.arange(n), A[:, k]) for k in range(A.shape[1])], 1)
    C, N2, B2, W2 = pick(c), pick(N), pick(b), np.interp(at_i, np.arange(n), W)
    u = np.linspace(-1, 1, low_nv)
    prof = [(a, 0.5) for a in u]
    if not sheet:
        prof = [(-1.0, -0.55)] + prof + [(1.0, -0.55)]
    m = len(prof)
    X = np.zeros((nseg + 1, m, 3))
    for j, (a, h) in enumerate(prof):
        rp = 0.0 if ripple is None else ripple(np.linspace(0, 1, nseg + 1), a)
        X[:, j] = C + B2 * (a * W2 / 2)[:, None] + N2 * np.broadcast_to(thick * h + rp, nseg + 1)[:, None]
    if ends and not sheet:                      # close the ends: pull the last rows down
        X[0] -= N2[0] * thick * 0.15
        X[-1] -= N2[-1] * thick * 0.15
    i, j = np.meshgrid(np.arange(nseg), np.arange(m - 1), indexing="ij")
    q = np.stack([i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j], -1).reshape(-1, 4)
    X = X.reshape(-1, 3)
    nn = np.cross(X[q[:, 2]] - X[q[:, 0]], X[q[:, 3]] - X[q[:, 1]])
    if (nn * np.repeat(N2[:-1], m - 1, 0)).sum() < 0:
        q = q[:, ::-1]
    return V, Q, at, (X.astype(F), q)


def grid_low(O, nu, nz, cu, cz, flip=False):
    """Low poly of a cloth panel that was simulated as an (nz, nu) vertex grid: cu x cz quads, exact hems."""
    a = np.round(np.linspace(0, nu - 1, cu + 1)).astype(int)
    b = np.round(np.linspace(0, nz - 1, cz + 1)).astype(int)
    G = O.reshape(nz, nu, 3)[b][:, a].reshape(-1, 3)
    m = cu + 1
    i, j = np.meshgrid(np.arange(cz), np.arange(cu), indexing="ij")
    q = np.stack([i * m + j, (i + 1) * m + j, (i + 1) * m + j + 1, i * m + j + 1], -1).reshape(-1, 4)
    return G.astype(F), (q[:, ::-1] if flip else q)


def band(center, rx, ry, height, thick, nseg=20, tilt=(0.0, 0.0), twist=0.0, n=112, nv=18):
    """Closed ring (tie, cuff) with a rounded profile round a vertical axis.  tilt = (dz/dx, dz/dy); twist adds cord grooves.
    Returns (V, Q, attrs, low) like strip()."""
    c = np.asarray(center, float)

    def ring(m, prof, bump=None):
        t = np.linspace(0, 2 * np.pi, m, endpoint=False)
        X = np.zeros((m, len(prof), 3))
        for j, (r, z) in enumerate(prof):
            b = 0.0 if bump is None else bump(t, j)
            rr = r + b
            x, y = (rx + rr) * np.sin(t), (ry + rr) * np.cos(t)
            X[:, j] = c + np.stack([x, y, z + tilt[0] * x + tilt[1] * y], 1)
        return X
    p = np.linspace(-np.pi, np.pi, nv, endpoint=False)
    e = 0.45
    prof = [(thick / 2 * np.sign(np.cos(a)) * abs(np.cos(a)) ** e, height / 2 * np.sign(np.sin(a)) * abs(np.sin(a)) ** e) for a in p]
    G = (lambda t, j: 0.0009 * np.sin(twist * t + 2.2 * p[j]) * (np.cos(p[j]) > 0.2)) if twist else None
    X = ring(n, prof, G)
    i, j = np.meshgrid(np.arange(n), np.arange(nv), indexing="ij")
    f = lambda i, j: (i % n) * nv + j % nv
    Q = np.stack([f(i, j), f(i + 1, j), f(i + 1, j + 1), f(i, j + 1)], -1).reshape(-1, 4)
    edge = np.tile(np.array([height / 2 - abs(z) for _, z in prof]), n)
    lo = [(-0.7 * thick, -0.42 * height), (thick / 2, -0.36 * height), (thick / 2, 0.36 * height), (-0.7 * thick, 0.42 * height)]
    Y = ring(nseg, lo)
    i, j = np.meshgrid(np.arange(nseg), np.arange(3), indexing="ij")
    f = lambda i, j: (i % nseg) * 4 + j
    q = np.stack([f(i, j), f(i + 1, j), f(i + 1, j + 1), f(i, j + 1)], -1).reshape(-1, 4)

    def out(V, Q):
        nn = np.cross(V[Q[:, 2]] - V[Q[:, 0]], V[Q[:, 3]] - V[Q[:, 1]])
        m = V[Q].mean(1) - c
        r = np.hypot(m[:, 0], m[:, 1])
        w = r > np.median(r)
        return Q if (nn[w, 0] * m[w, 0] + nn[w, 1] * m[w, 1]).sum() > 0 else Q[:, ::-1]
    V, Y = X.reshape(-1, 3), Y.reshape(-1, 3)
    return V.astype(F), out(V, Q), {"edge": edge.astype(F)}, (Y.astype(F), out(Y, q))
