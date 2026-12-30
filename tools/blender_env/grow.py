"""Trees and shrubs as they grow: a skeleton by space colonisation (buds reach for free places in the crown and use them up), limbs as thick as what
they carry, bark tubes down to two fingers, and on the last shoots cards with the pictures of modelled twigs (build_twigs.py, twigs.py).

A plant lands in the "leaf" surface of a Kit: bark and twigs share one sheet and one draw. Vertex data as env_foliage reads it:
  tone (COLOR.a)  how open this place of the crown is to the sky (the bake replaces the rest of COLOR by light that really arrives there)
  UV2.x  how freely it moves: 0 at the root, 0.15 to 0.45 on limbs, 1 at the tip of a twig; UV2.y  tint of the card, -1 for bark
Everything is seeded by the tree, never by the kit, so one more tree changes no other."""
import math
import numpy as np
import twigs as T

UP = np.array([0.0, 1.0, 0.0])
TAU = 2 * math.pi


def unit(v):
    v = np.asarray(v, float)
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-9)


# height of the first fork (share of the height), picture on the cards, size of a card (m), length of a season's growth (m), bark, pull upwards, radius of the stem
# (share of the height), how many shoots carry a second card, how often one side of the crown is dead
KINDS = {
    "umbrella": dict(fork=0.62, sheet="pine", card=0.92, step=0.40, bark=0, up=0.10, thick=0.0185, per=1.5, dead=0.6),
    "round": dict(fork=0.34, sheet="olive", card=0.60, step=0.33, bark=1, up=0.05, thick=0.026, per=2.6, dead=0.5),
    "column": dict(fork=0.10, sheet="cypress", card=0.90, step=0.50, bark=1, up=0.55, thick=0.014, per=1.6, dead=0.15),
    "bush": dict(fork=0.02, sheet="bough", card=0.58, step=0.28, bark=1, up=0.08, thick=0.018, per=1.0, dead=0.3),
}


def masses(r, kind, h, s):
    """Leaf masses (centre, radii) of a crown of half width s on a plant h high, round the foot of the stem."""
    out = []
    if kind == "umbrella":      # flat pads side by side on a shallow dome, some below its edge, with air between them
        n = int(np.clip(round(4.4 * s + 1.5), 7, 15)); top = h - 0.16 * s
        for i in range(n):
            q = math.sqrt((i + 0.35) / n); a = i * 2.39996 + r.normal(0, 0.25)
            rad = s * r.uniform(0.26, 0.38) * (1.1 - 0.25 * q)
            y = top - 0.34 * s * q ** 2.4 + r.normal(0, 0.05) * s - (0.22 * s if r.random() < 0.18 else 0)
            out.append((np.array([math.cos(a) * q * (s - rad * 0.8), y, math.sin(a) * q * (s - rad * 0.8)]), np.array([rad, rad * 0.36, rad])))
    elif kind == "round":
        n = int(np.clip(round(5.5 * s), 7, 14)); lo = h * 0.36
        for i in range(n):
            v = (i + 0.5) / n; a = i * 2.39996 + r.normal(0, 0.3); q = math.sin(math.pi * (0.22 + 0.62 * v)) ** 0.8
            rad = s * r.uniform(0.32, 0.46)
            out.append((np.array([math.cos(a) * q * (s - rad * 0.7), lo + (h - lo - rad * 0.6) * v + r.normal(0, 0.04) * s, math.sin(a) * q * (s - rad * 0.7)]), np.array([rad, rad * 0.78, rad])))
    elif kind == "column":
        n = int(h / 0.55)
        for i in range(n):
            v = (i + 0.4) / n; q = s * min(1.0, 2.6 * v ** 0.7 + 0.25) * (1 - v ** 2.6) ** 0.8 + 0.04
            a = i * 2.39996
            out.append((np.array([math.cos(a) * q * 0.35, h * (0.07 + 0.90 * v), math.sin(a) * q * 0.35]) + r.normal(0, 0.05, 3) * s, np.array([q * 0.82, 0.62, q * 0.82]) * r.uniform(0.85, 1.12)))
    else:
        n = int(np.clip(round(5 * s + 2), 4, 9))
        for i in range(n):
            q = math.sqrt((i + 0.3) / n); a = i * 2.39996 + r.normal(0, 0.4); rad = s * r.uniform(0.34, 0.48)
            hh = h * (1 - 0.45 * q ** 2) * r.uniform(0.82, 1.08)
            out.append((np.array([math.cos(a) * q * (s - rad * 0.7), hh - rad * 0.62, math.sin(a) * q * (s - rad * 0.7)]), np.array([rad, rad * 0.75, rad])))
    return out


def skeleton(r, kind, h, s, lobes, lean):
    """Nodes (position, parent). First a trunk that wanders, then buds grow towards the points that are nearest to them until those are used up."""
    K = KINDS[kind]
    P, par, chains = [np.zeros(3)], [-1], []
    stems = 1 if kind in ("umbrella", "column") else (2 if kind == "round" and r.random() < 0.6 else 1) if kind == "round" else 4
    st = K["step"]
    for j in range(stems):
        tip = np.array([lean[0], h * K["fork"], lean[1]]) + (r.normal(0, 0.22 * s, 3) * [1, 0.3, 1] if stems > 1 else 0)
        if kind == "column":
            tip = np.array([lean[0], h * 0.93, lean[1]])
        n = max(2, int(round(np.linalg.norm(tip) / (st if kind != "column" else 0.8))))
        w = r.normal(0, 0.055 if kind != "column" else 0.02, 2) * h
        k = 0; chains.append((len(P), len(P) + n))
        for i in range(1, n + 1):
            t = i / n
            q = tip * t + np.array([w[0], 0, w[1]]) * math.sin(math.pi * t) * (1 - 0.3 * t) + r.normal(0, 0.018 * h * (kind != "column"), 3) * [1, 0, 1] * (t < 1)
            P.append(q); par.append(k); k = len(P) - 1
    # points to reach: in the outer, upper part of each mass
    A = []
    for c, R in lobes:
        m = int((26 if kind != "column" else 13) * (0.35 + R[0] * R[0] / (s * s) * 5))
        d = unit(r.normal(size=(m, 3))); d[:, 1] = np.abs(d[:, 1]) * (0.9 if kind != "umbrella" else 0.5) - (0.35 if kind != "umbrella" else 0.05)
        A.append(c + d * R * r.uniform(0.45, 0.98, (m, 1)) + [lean[0] * 1.1, 0, lean[1] * 1.1])
    A = np.concatenate(A)
    kill = st * (0.80 if kind != "column" else 0.62)
    free = 1 if kind != "column" else 2
    for it in range(90):
        N = np.array(P)
        d = np.linalg.norm(A[:, None] - N[None, free:], axis=2)
        near = d.argmin(1); dist = d[np.arange(len(A)), near]
        A, near = A[dist > kill], near[dist > kill]
        if len(A) == 0:
            break
        grown = 0
        for k in np.unique(near):
            p = N[free + k]
            v = unit(A[near == k] - p).sum(0)
            back = p - N[par[free + k]] if par[free + k] >= 0 else UP
            v = unit(unit(v) + 0.45 * unit(back) + K["up"] * UP + r.normal(0, 0.10, 3))
            q = p + v * st
            if np.linalg.norm(N - q, axis=1).min() > st * 0.35:
                P.append(q); par.append(free + int(k)); grown += 1
        if not grown:
            break
    P = np.array(P)
    if kind != "column":      # the stems keep their wandering and lose its kinks; what has grown on them stays where it is
        for i, j in chains:
            for _ in range(3):
                q = np.concatenate([P[:1], P[i:j]]); P[i:j - 1] = 0.25 * q[:-2] + 0.5 * q[1:-1] + 0.25 * q[2:]
    return P, np.array(par)


def girth(par, tip, power=2.25):
    """What a limb carries decides how thick it is (cross-sections add up)."""
    n = len(par); a = np.zeros(n); kids = np.zeros(n, int)
    for i in range(n - 1, 0, -1):
        if kids[i] == 0:
            a[i] = tip ** power
        a[par[i]] += a[i]; kids[par[i]] += 1
    return a ** (1 / power), kids


def tube(part, P, R, seg, bark, sway, seed):
    """A limb: bark picture round it, normals smooth, one ring per point."""
    x0, y0, x1, y1 = T.bark(bark)
    n = len(P); D = np.gradient(P, axis=0) if n > 2 else np.repeat(P[1:] - P[:1], 2, 0); D = unit(D)
    ref = np.eye(3)[np.argmin(np.abs(D).max(0))]
    a = unit(np.cross(D, ref)); b = np.cross(D, a)
    t = np.linspace(0, TAU, seg + 1)
    ring = a[:, None] * np.cos(t)[None, :, None] + b[:, None] * np.sin(t)[None, :, None]
    V = P[:, None] + ring * R[:, None, None]
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))] / 4.0 + seed % 1
    v = np.abs((L % 2) - 1)                                       # up and down the strip, so it never leaves the bark
    uv = np.stack([np.broadcast_to(x0 + (x1 - x0) * t / TAU, (n, seg + 1)), np.broadcast_to((y0 + (y1 - y0) * v)[:, None], (n, seg + 1))], -1)
    F = []
    for i in range(n - 1):
        for k in range(seg):
            q = i * (seg + 1) + k
            F += [(q, q + 1, q + seg + 2), (q, q + seg + 2, q + seg + 1)]
    F = np.array(F); V = V.reshape(-1, 3); N = ring.reshape(-1, 3)
    if ((np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]) * N[F[:, 0]]).sum(1)).mean() < 0:
        F = F[:, ::-1]
    s = np.broadcast_to(np.asarray(sway, float)[:, None], (n, seg + 1)).ravel()
    part.add(V, N, uv.reshape(-1, 2), F, 0.8, np.stack([s, np.full(len(s), -1.0)], -1))
    return len(F)


def ribbon(part, P, R, bark, sway, seen):
    """A shoot too thin to be round at this distance: one flat strip of bark, turned to where it is looked at from."""
    x0, y0, x1, y1 = T.bark(bark); n = len(P); D = unit(np.gradient(P, axis=0) if n > 2 else np.repeat(P[1:] - P[:1], 2, 0)); a = np.cross(D, seen); a = unit(np.where(np.linalg.norm(a, axis=1, keepdims=True) < 0.1, [[1.0, 0.0, 0.0]], a))
    V = np.stack([P - a * R[:, None], P + a * R[:, None]], 1).reshape(-1, 3); N = unit(np.stack([seen - 0.8 * a, seen + 0.8 * a], 1)).reshape(-1, 3)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))] / 4.0; v = y0 + (y1 - y0) * np.abs((L % 2) - 1)
    part.add(V, N, np.stack([np.tile([x0 + 0.3 * (x1 - x0), x0 + 0.5 * (x1 - x0)], n), np.repeat(v, 2)], -1), [t for i in range(n - 1) for t in ((2 * i, 2 * i + 1, 2 * i + 3), (2 * i, 2 * i + 3, 2 * i + 2))],
             0.75, np.stack([np.repeat(np.asarray(sway, float), 2), np.full(2 * n, -1.0)], -1))
    return 2 * (n - 1)


ROUND = 0.024      # m: limbs thinner than this are strips


def limbs(part, P, par, R, kids, r, bark, least, root, h, spread, seen, whole=True):
    """Chains from fork to fork, the thickest child goes on; shoots thinner than ROUND are flat strips, but every one of them is there, down to the leaves it
    carries (whole; otherwise what is thinner than `least` is left out: inside a cypress nobody sees it). Returns what was drawn, as segments (from, to, thickness)."""
    n = len(P); ch = [[] for _ in range(n)]
    for i in range(1, n):
        ch[par[i]].append(i)
    far = np.linalg.norm(P - P[0], axis=1) / (h + spread)
    A, B, W, todo = [], [], [], [(0, None)]
    top = P[:, 1].copy()
    for i in range(n - 1, 0, -1):
        top[par[i]] = max(top[par[i]], top[i])

    def draw(q, rr, fr, frm):
        if len(q) < 2:
            return
        if rr.max() < ROUND:
            pick = np.unique(np.r_[0, np.arange(0, len(q), 2), len(q) - 1]); q, rr, fr = q[pick], np.maximum(rr[pick], 0.010), fr[pick]; ribbon(part, q, rr, bark, 0.10 + 0.42 * fr, seen)
        else:
            big = rr.max()
            if big < 0.09 and len(q) > 3:      # slim limbs need no point at every step
                pick = np.unique(np.r_[0, np.arange(0, len(q), 2 if big > 0.035 else 3), len(q) - 1]); q, rr, fr = q[pick], rr[pick], fr[pick]
            tube(part, q, rr, 7 if big > 0.16 else 5 if big > 0.09 else 4 if big > 0.055 else 3, bark, 0.10 + 0.42 * fr if frm is not None else 0.35 * fr, r.random())
        A.append(q[:-1]); B.append(q[1:]); W.append(np.maximum(rr[:-1], rr[1:]))
    while todo:
        k, frm = todo.pop()
        run = [k] if frm is None else [frm, k]
        while True:
            c = sorted(ch[run[-1]], key=lambda i: -(R[i] if whole or frm is not None else top[i]))      # the stem of a cypress goes up to its top
            if not c:
                break
            todo += [(q, run[-1]) for q in c[1:]]
            run.append(c[0])
        rr = R[run].copy()
        if frm is not None:
            rr[0] = min(R[run[0]] * 0.8, rr[1] * 1.25)      # a side limb is not thicker at its root than its own first length
        keep = rr >= (ROUND if whole else least)
        m = max(int(np.nonzero(keep)[0].max()) + 1, 2) if keep.sum() >= 2 else 0
        if not whole and frm is None:
            m = len(run); rr = np.maximum(rr, np.linspace(root, 0.02, m))
        q, fr = P[run], far[run]
        thin = max(m - 1, 0)
        if whole:
            draw(q[thin:], rr[thin:], fr[thin:], frm)
        if m:
            q, rr, fr = q[:m], rr[:m], fr[:m]
            if frm is None and root > 0:      # the foot spreads into the ground
                q = np.concatenate([q[:1] - [0, 0.25 * root, 0], q[:1] + (q[1:2] - q[:1]) * 0.12, q[:1] + (q[1:2] - q[:1]) * 0.45, q[1:]]); rr = np.r_[rr[0] * 1.9, rr[0] * 1.30, rr[0] * 1.05, rr[1:]]; fr = np.r_[0, 0, 0, fr[1:]]
            draw(q, rr, fr, frm)
    return np.concatenate(A), np.concatenate(B), np.concatenate(W)


def nearest(q, A, B, W):
    """The point of the segments A-B that is closest to q, and how thick the wood is there."""
    d = B - A; t = np.clip(((q - A) * d).sum(1) / ((d * d).sum(1) + 1e-12), 0, 1)[:, None]; p = A + t * d
    i = np.argmin(((p - q) ** 2).sum(1)); return p[i], W[i]


ROOTS = []      # (kind, half width, world point, how deep it sits in the wood) of every card of a tree: build_far.py looks whether there is wood under each


def card(part, p, d, face, size, box, tint, tone, normals, sway=(0.35, 1.0), flip=False, bend=0.0):
    """One twig: grows from p along d, turned towards `face`; `box` = (uv corners, left, right, top) of the cut-out picture in units of a cell."""
    (x0, y0, x1, y1), l, rgt, top, low = box
    d = unit(d); s = unit(np.cross(d, face))
    if flip:
        x0, x1, l, rgt = x1, x0, -rgt, -l
    a = p + d * low * size
    V = [a + s * l * size, a + s * rgt * size, p + d * top * size + s * rgt * size, p + d * top * size + s * l * size]
    part.add(V, normals, [(x0, y1), (x1, y1), (x1, y0), (x0, y0)], [(0, 1, 2), (0, 2, 3)], tone, [[sway[0], tint], [sway[0], tint], [sway[1], tint], [sway[1], tint]])


def openness(q, lobes):
    """Rough share of the sky a point of the crown sees (used until the light is baked, and as the leaves' own shade)."""
    b = max([0.0] + [1 - float(np.linalg.norm((q - c) / R)) for c, R in lobes])
    return 1 - 1.1 * b


def plant(k, F, at, kind, h, s, seed, view=None, sway=1.0, lod=1.0, fringe=0.6):
    """Grow one plant at local point `at` of frame F: `kind` of KINDS, height h, half width s. `view`: where it is looked at from (world), cards turn half way
    towards it. Returns its leaf masses (centre, radii, world) for shadow stand-ins and the number of triangles."""
    r = np.random.default_rng(seed)
    K = KINDS[kind]
    o = F.p(*at)
    lean = r.normal(0, {"umbrella": 0.09, "round": 0.10, "column": 0.012, "bush": 0.04}[kind], 2) * h
    lobes = masses(r, kind, h, s)
    P, par = skeleton(r, kind, h, s, lobes, lean)
    lobes = [(c + [lean[0] * 1.1, 0, lean[1] * 1.1], R) for c, R in lobes]
    R, kids = girth(par, 0.011)
    full = K["thick"] * h
    R = np.maximum(0.008, 0.011 + (R - 0.011) * (full - 0.011) / (R.max() - 0.011) if kind != "bush" else np.minimum(R, 0.035))
    part = k.part("leaf")
    n0 = sum(len(f) for f in part.f)
    C = np.mean([c for c, _ in lobes], 0)
    seen = (np.asarray(view, float) - o) * [1, 0, 1] if view is not None else np.array([0, 0, 1.0])
    seen = unit(seen + [0, 0.15 * np.linalg.norm(seen), 0])
    wood = limbs(part, P + o, par, R, kids, r, K["bark"], 0.045, full, h, s, seen, kind != "column")
    tips = np.nonzero(kids == 0)[0]
    inner = np.nonzero((kids > 0) & (R < 0.028) & (np.arange(len(P)) > 2))[0]
    spots = [(i, 1.0) for i in tips if i > 0 and (kind != "column" or i % 2)] + [(i, 0.8) for i in inner if r.random() < (0.42 if kind != "column" else 0.25)]
    bare = r.random() < K["dead"]; stub = unit(np.array([r.normal(), 0.1, r.normal()]))
    tint = r.uniform(0.30, 0.70)
    for i, w in spots:
        p = P[i]; d = unit(p - P[par[i]])
        out = unit(p - C)
        dry = bare and float(unit((p - C) * [1, 0, 1]) @ stub) > 0.90 and p[1] < C[1] + 0.1 * s
        for c in range(1 + (r.random() < 0.55 * K["per"] and w == 1.0)):
            q = p + (r.normal(0, 0.10, 3) if c else 0) - d * 0.12; deep = 0.0
            if kind != "column":
                q, deep = nearest(q + o, *wood); q = q - o      # a twig grows from wood
            else:      # inside the flame
                q = q * [min(1.0, 0.9 * s / max(math.hypot(q[0], q[2]), 1e-6)), 1, min(1.0, 0.9 * s / max(math.hypot(q[0], q[2]), 1e-6))]
            e = unit(d * (0.75 if c == 0 else 0.4) + out * 0.40 + UP * (0.42 if kind != "bush" else 0.5) + r.normal(0, 0.30, 3))
            if kind == "column":
                e = unit(UP * 1.15 + out * [0.42, 0, 0.42] + r.normal(0, 0.10, 3))
            face = unit(seen * 0.95 + out * 0.35 + r.normal(0, 0.55, 3))
            ids = T.SPECIES["dead" if dry else K["sheet"]]
            box = T.cut(ids[int(r.integers(len(ids)))])
            z = K["card"] * r.uniform(0.80, 1.18) * w * lod
            # normals: a leaf mass shades as one round body, its twigs a little apart
            m = min(lobes, key=lambda L: np.linalg.norm((q - L[0]) / L[1]))
            N, tone = [], []
            for v in (0, 0, 1, 1):
                x = q + e * z * v
                g = unit((x - m[0]) / m[1] ** 1.0)
                N.append(unit(0.85 * g + 0.35 * unit(x - C) + 0.30 * UP + 0.18 * face))
                tone.append(np.clip(openness(x, lobes), 0.12, 1.0))
            ROOTS.append((kind, s, q + o, deep)); card(part, q + o, e, face, z, box, float(np.clip(tint + r.normal(0, 0.16), 0, 1)), tone, N, (0.45 * sway, sway), r.random() < 0.5)
    if kind == "column":
        # a cypress is one closed flame of upright sprays: filled evenly, with a wavering outline and a few gaps. Over that lie small sprays, their tips a hand's
        # breadth beyond the outline, so no edge is smooth; `fringe`: how many of them
        ph = r.uniform(0, 6, 2); n = int(12 * h * (0.45 + s)); m = int(15 * h * fringe); axis = lambda t: np.array([lean[0] * t, t * h, lean[1] * t]); ids = T.SPECIES["cypress"]
        wide = lambda t, a: s * (1 - t) ** 0.50 * min(1.0, (t / 0.16) ** 0.6) * (1.02 + 0.14 * math.sin(9 * t + ph[0] + a) + 0.10 * math.sin(21 * t + ph[1] - 2 * a))
        for j in range(n + m):
            small = j >= n; t = 0.10 + 0.86 * (j + r.random()) / n if not small else 0.05 + 0.93 * ((j - n) * 0.61803 % 1); a = 2.39996 * j + r.normal(0, 0.3); g = np.array([math.cos(a), 0.0, math.sin(a)])
            if not small and math.sin(3.1 * a + 17 * t + ph[0]) > 0.93:
                continue
            if small:      # half of them on the two flanks, where they stand against the sky
                if j % 2:
                    flank = unit(np.cross(seen, UP)) * (1 if j % 4 == 1 else -1); g = unit(flank + unit(seen * [1, 0, 1]) * r.normal(0.1, 0.35)); a = math.atan2(g[2], g[0])
                z = 0.44 * r.uniform(0.75, 1.3) * (1 - 0.25 * t); out = r.uniform(0.35, 0.75); e = unit(UP + g * out); q = axis(t) + g * max(0.0, wide(t, a) + r.uniform(0.02, 0.17) - z * out * 0.75) - UP * 0.12
            else:
                q = axis(t) + g * wide(t, a) * r.uniform(0.55, 0.92) - UP * 0.25; e = unit(UP + g * r.uniform(0.10, 0.38) + r.normal(0, 0.05, 3)); z = 0.74 * r.uniform(0.75, 1.2) * (1 - 0.35 * t)
            face = unit(seen + g * (0.7 if not small else 0.25) + r.normal(0, 0.35 if not small else 0.2, 3)); deep = 0.40 + 0.35 * t + 0.25 * r.random() if not small else 0.72 + 0.28 * r.random()
            ROOTS.append((kind, s, q + o, 0.0)); card(part, q + o, e, face, z, T.cut(ids[int(r.integers(len(ids)))]), float(np.clip(tint + r.normal(0.12 * small, 0.14), 0, 1)), [deep * 0.7] * 2 + [deep] * 2, [unit(g + UP * 0.35 + 0.2 * face)] * 4, (0.35 * sway * t, sway * (0.4 + 0.6 * t)), r.random() < 0.5)
    return [(c + o, R_) for c, R_ in lobes], sum(len(f) for f in part.f) - n0
