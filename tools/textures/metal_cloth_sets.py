"""Metal, cloth, foliage and utility textures for the Quarter Court."""
import numpy as np
from PIL import Image, ImageDraw
from texlib import *

N = 2048
BRONZE = to_lin(srgb("AC8E60"))      # metals carry their colour in the reflection, so this is far brighter than paint
VERD = to_lin(srgb("5F8A7C"))


def _scratches(n, seed, count, lmin, lmax, horiz=0.0):
    """Hand-drawn scuffs and long arcs, wrapped at the tile edge (0..1 mask)."""
    r = rng(seed)
    im = Image.new("L", (n * 3, n * 3), 0)
    dr = ImageDraw.Draw(im)
    for _ in range(count):
        x, y = r.uniform(n, 2 * n, 2)
        a = r.uniform(0, np.pi) if r.random() > horiz else r.normal(0, 0.12)
        L = r.uniform(lmin, lmax) * n
        bend = r.normal(0, 0.25)
        t = np.linspace(-0.5, 0.5, 14)
        px = x + np.cos(a + bend * t) * L * t
        py = y + np.sin(a + bend * t) * L * t
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                dr.line([(p + ox, q + oy) for p, q in zip(px, py)], fill=int(r.uniform(70, 255)), width=int(r.choice([1, 1, 1, 2, 3])))
    return np.asarray(im, float)[n:2 * n, n:2 * n] / 255.0


def plate():
    """Brushed, bolted bronze-steel deck: 2 m tile holding four 1 m plates with raised grip bars, bolts and scratches."""
    M, n, s = 2.0, N, 1100
    rm = [(x, y, 1.0, 1.0) for y in range(2) for x in range(2)]
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.0, corner=(0.02, 0.02))
    r = rng(s)
    brushx = spectral(n, s + 1, 0.6, 40, 1000, aniso=(0.04, 1.0))
    brushy = spectral(n, s + 2, 0.6, 40, 1000, aniso=(1.0, 0.04))
    alt = (ids % 2) ^ (ids // 2 % 2)
    brush = np.where(alt == 1, brushx, brushy)
    mid = spectral(n, s + 3, 1.9, 2, 90)
    fine = spectral(n, s + 4, 0.8, 100, 900)
    top = smooth(0.004, 0.010, d)
    ax, ay = np.abs(U), np.abs(V)
    # bolts: eight per plate, domed hexagon-ish heads in a dished washer
    bolt = np.zeros((n, n)); ring = np.zeros((n, n))
    for bx, by in ((0.86, 0.86), (0.86, 0.0), (0.0, 0.86)):
        q = np.hypot((ax - bx) * 0.5, (ay - by) * 0.5)
        bolt = np.maximum(bolt, np.sqrt(np.clip(1 - (q / 0.020) ** 2, 0, 1)))
        ring = np.maximum(ring, smooth(0.034, 0.031, q) - smooth(0.024, 0.020, q))
    # raised lozenge grip: short bars alternating direction on a 12.5 cm lattice, only inside a border frame
    g = (np.arange(n) + 0.5) / n * M
    Y, X = np.meshgrid(g, g, indexing="ij")
    c = 0.125
    ix, iy = np.floor(X / c).astype(int), np.floor(Y / c).astype(int)
    fx, fy = (X / c - ix - 0.5) * c, (Y / c - iy - 0.5) * c
    sgn = np.where((ix + iy) % 2 == 0, 1.0, -1.0)
    a, b = (fx + sgn * fy) * 0.7071, (fy - sgn * fx) * 0.7071
    bar = smooth(0.0055, 0.0030, np.hypot(np.maximum(np.abs(a) - 0.034, 0), b))
    frame = smooth(0.74, 0.72, np.maximum(ax, ay))
    bar *= frame
    groove = smooth(0.010, 0.004, np.abs(np.maximum(ax, ay) - 0.745) * 0.5)
    scr = _scratches(n, s + 7, 260, 0.02, 0.22)
    scr = np.maximum(scr, 0.6 * _scratches(n, s + 8, 700, 0.005, 0.05))
    h = top * 0.004 + bolt * 0.007 - ring * 0.0012 + bar * 0.0026 - groove * 0.0022 * top
    h += (brush - 0.5) * 0.00016 + (mid - 0.5) * 0.0010 - gauss(scr, 0.7) * 0.0003
    ao = ao_from_height(h, M, (0.003, 0.010, 0.03), 1.4)
    steel = to_lin(srgb("B5AEA2"))
    base = lerp(BRONZE * 1.05, steel, 0.45)
    tone = r.random(4)
    alb = base * (0.86 + 0.22 * tone[ids])[..., None] * (0.86 + 0.28 * brush)[..., None] * (0.80 + 0.40 * mid)[..., None]
    alb = lerp(alb, to_lin(srgb("DCCFB2")), (np.clip(scr, 0, 1) * 0.45)[..., None])
    alb = lerp(alb, to_lin(srgb("D8C493")), (bar * 0.35 * smooth(0.35, 0.65, mid))[..., None])
    crev = np.clip((1 - ao) * 2.2, 0, 1)
    pat = np.clip(crev * 0.9 + smooth(0.62, 0.82, spectral(n, s + 12, 2.0, 2, 80)) * (1 - smooth(0.05, 0.30, d)) * 0.8 + ring * 0.4, 0, 1)
    pat *= smooth(0.35, 0.6, spectral(n, s + 13, 1.6, 4, 200))
    alb = lerp(alb, VERD * (0.55 + 0.5 * fine[..., None]), (pat * 0.55)[..., None])
    grime = np.clip(crev + (1 - top), 0, 1)
    alb = lerp(alb, np.array([0.035, 0.030, 0.026]), (grime * 0.6)[..., None])
    metal = np.clip(1 - pat * 0.75 - grime * 0.6, 0, 1)
    rough = 0.36 + 0.20 * (brush - 0.5) + 0.16 * smooth(0.4, 0.8, mid) + 0.35 * pat + 0.3 * grime - 0.08 * scr + 0.05 * (1 - bar)
    save_set("plate", alb, h, ao, rough, metal, M)


def bronze():
    """Cast bronze with verdigris in the hollows, for fittings and inlays, 1 m tile."""
    M, n, s = 1.0, N, 1300
    broad = spectral(n, s, 2.0, 1, 30)
    mid = spectral(n, s + 1, 1.6, 10, 200)
    fine = spectral(n, s + 2, 0.8, 100, 900)
    scr = _scratches(n, s + 5, 420, 0.02, 0.18)
    h = (mid - 0.5) * 0.0007 + (fine - 0.5) * 0.0001 - scr * 0.0002
    pat = smooth(0.56, 0.86, 0.6 * broad + 0.4 * (1 - mid))
    tarnish = smooth(0.30, 0.68, spectral(n, s + 8, 1.7, 2, 60))
    alb = BRONZE * (0.66 + 0.40 * tarnish)[..., None] * (0.85 + 0.3 * broad)[..., None] * (0.86 + 0.28 * mid)[..., None]
    alb = lerp(alb, to_lin(srgb("DCC084")), (scr * 0.4)[..., None])
    alb = lerp(alb, VERD * (0.6 + 0.5 * fine[..., None]), (pat * 0.55)[..., None])
    ao = ao_from_height(h, M, (0.003, 0.01), 1.0)
    metal = 1 - pat * 0.7
    rough = 0.40 + 0.18 * (1 - tarnish) + 0.22 * (mid - 0.5) + 0.36 * pat - 0.06 * scr
    save_set("bronze", alb, h, ao, rough, metal, M, out=512)


def grunge():
    """Utility noise, 512: R broad mottling, G vertical streaks/leaks, B fine grain, A wind ripple / water height."""
    n, s = 1024, 1500
    a = norm01(spectral(n, s, 2.0, 1, 40))
    b = norm01(spectral(n, s + 1, 1.5, 2, 120, aniso=(1.0, 8.0)))
    c = norm01(spectral(n, s + 2, 0.9, 20, 400))
    d = norm01(spectral(n, s + 3, 2.6, 3, 40))
    im = np.stack([down(x, 512) for x in (a, b, c, d)], -1)
    save("grunge", im, hq=True)
    # water ripples: normal in RG, caustic web in B
    k = 1024
    r1 = norm01(spectral(k, s + 10, 2.8, 2, 26)); r2 = norm01(spectral(k, s + 12, 2.2, 6, 60))
    h = r1 * 0.030 + r2 * 0.012
    nv = normal_from_height(h, 2.0)
    # caustics: refract a regular photon grid through the ripple height field and count where the light lands
    lens = norm01(spectral(k, s + 14, 3.2, 3, 14))
    gy, gx = np.gradient(np.pad(lens, 1, mode="wrap"))
    gy, gx = gy[1:-1, 1:-1], gx[1:-1, 1:-1]
    up = 3
    Y, X = np.meshgrid(np.arange(k * up) / up, np.arange(k * up) / up, indexing="ij")
    ii = (np.floor(Y).astype(int) % k, np.floor(X).astype(int) % k)
    f = 2600.0
    sy = (Y + gauss(gy, 2)[ii] * f) % k
    sx = (X + gauss(gx, 2)[ii] * f) % k
    H, _, _ = np.histogram2d(sy.ravel(), sx.ravel(), bins=k, range=[[0, k], [0, k]])
    ca = gauss(H, 1.3) / (up * up)
    ca = np.clip(ca / 5.0, 0, 1) ** 0.8
    im = np.concatenate([nv[..., :2], ca[..., None]], -1)
    save("water_ripple", down(im, 512), hq=True)


# ---------------------------------------------------------------- cloth

def glyph_lines(kind):
    """Element marks as poly-lines in unit space (y down), the same geometric language as the HUD (original designs)."""
    A = lambda cx, cy, r, a0, a1, k=24: [(cx + np.cos(np.radians(a)) * r, cy + np.sin(np.radians(a)) * r) for a in np.linspace(a0, a1, k)]
    if kind == "earth":
        return [[(-1.0, 0.62), (-0.42, -0.34), (-0.08, 0.12), (0.34, -0.7), (1.0, 0.62), (-1.0, 0.62)], [(0.34, -0.7), (0.18, -0.34), (0.5, -0.34)]]
    if kind == "water":
        return [[(0.0, -1.0)] + A(0, 0.26, 0.66, -31.3, 211.3, 40) + [(0.0, -1.0)], A(0, 0.3, 0.3, 20, 100)]
    if kind == "fire":
        def ch(p, it):
            for _ in range(it):
                q = []
                for i in range(len(p)):
                    a, b = np.array(p[i]), np.array(p[(i + 1) % len(p)])
                    q += [tuple(a * 0.75 + b * 0.25), tuple(a * 0.25 + b * 0.75)]
                p = q
            return p + [p[0]]
        f = [(0.12, -1.0), (0.4, -0.55), (0.66, 0.05), (0.58, 0.52), (0.28, 0.88), (-0.1, 0.96), (-0.46, 0.76), (-0.64, 0.38), (-0.55, -0.02), (-0.34, -0.3), (-0.14, -0.04), (-0.1, -0.5)]
        i = [(0.02, 0.28), (0.24, 0.58), (0.06, 0.82), (-0.2, 0.62)]
        return [ch(f, 2), ch(i, 2)]
    return [[(-0.95, -0.42), (0.28, -0.42)] + A(0.28, -0.7, 0.28, 90, -150), [(-0.95, 0.04), (0.62, 0.04)] + A(0.62, 0.32, 0.28, -90, 150),
            [(-0.6, 0.5), (0.1, 0.5)] + A(0.1, 0.72, 0.22, -90, 120)]


def cloth():
    """Cloth atlas, 1024: four 256 x 768 banners (earth, water, fire, air) over plain and striped awning canvas. Each banner has hung for another
    number of years: bleached from the top, creased where it was folded in the chest, thin and stained at the hem. env_cloth adds a little more age by place."""
    k = 2
    W, H = 1024 * k, 1024 * k
    r = rng(1700)
    ground = {"earth": "8C3B2A", "water": "34436A", "fire": "8C3B2A", "air": "34436A"}
    canvas, ochre = srgb("D8CDB4"), srgb("B88A4C")
    im = Image.new("RGB", (W, H), tuple(int(c * 255) for c in canvas))
    dr = ImageDraw.Draw(im)
    rgb = lambda c, f=1.0: tuple(int(np.clip(x * f, 0, 1) * 255) for x in (srgb(c) if isinstance(c, str) else c))
    bw, bh = 256 * k, 768 * k
    for i, e in enumerate(("earth", "water", "fire", "air")):
        x0 = i * bw
        g = ground[e]
        dr.rectangle([x0, 0, x0 + bw - 1, bh - 1], fill=rgb(g))
        m = 14 * k
        # canvas selvedge, one ochre rule, stepped hem: water-gauge ticks (surveyors, not heraldry)
        dr.rectangle([x0, 0, x0 + m, bh], fill=rgb(canvas)); dr.rectangle([x0 + bw - m, 0, x0 + bw, bh], fill=rgb(canvas))
        dr.rectangle([x0 + m + 8 * k, 0, x0 + m + 12 * k, bh], fill=rgb(ochre)); dr.rectangle([x0 + bw - m - 12 * k, 0, x0 + bw - m - 8 * k, bh], fill=rgb(ochre))
        dr.rectangle([x0, 0, x0 + bw, 34 * k], fill=rgb(canvas))
        cx, cy, R = x0 + bw / 2, 250 * k, 74 * k
        dr.ellipse([cx - R * 1.22, cy - R * 1.22, cx + R * 1.22, cy + R * 1.22], outline=rgb(ochre), width=4 * k)
        for ln in glyph_lines(e):
            pts = [(cx + x * R * 0.80, cy + y * R * 0.80) for x, y in ln]
            dr.line(pts, fill=rgb(canvas), width=11 * k, joint="curve")
            for p in pts:
                dr.ellipse([p[0] - 5 * k, p[1] - 5 * k, p[0] + 5 * k, p[1] + 5 * k], fill=rgb(canvas))
        for j in range(7):   # graduated gauge under the mark
            y = (400 + j * 34) * k
            half = (62 if j % 3 == 0 else 34) * k
            dr.rectangle([cx - half, y, cx + half, y + 7 * k], fill=rgb(canvas if j % 3 == 0 else ochre))
        dr.rectangle([x0, bh - 74 * k, x0 + bw, bh - 60 * k], fill=rgb(ochre))
        dr.rectangle([x0, bh - 46 * k, x0 + bw, bh], fill=rgb(canvas))
    y0 = bh
    for j in range(8):   # awning stripes, bottom quarter
        if j % 2:
            dr.rectangle([j * 128 * k, y0, (j + 1) * 128 * k - 1, H], fill=rgb("9A5A3C" if j < 4 else "46506A"))
    a = to_lin(np.asarray(im, float) / 255.0)
    n = W
    warp_ = spectral(n, 1710, 0.2, 300, 1000, aniso=(1.0, 0.15)); weft = spectral(n, 1712, 0.2, 300, 1000, aniso=(0.15, 1.0))
    weave = 0.5 * (warp_ + weft); fade = spectral(n, 1716, 2.0, 1, 40); fold = spectral(n, 1714, 2.2, 1, 20, aniso=(1.0, 3.0))
    yy, xx = (np.arange(H)[:, None] + 0.5) / k, (np.arange(W)[None] + 0.5) / k; hung = yy < 768; u = (xx / 256) % 1; v = np.minimum(yy / 768, 1)
    lum = lambda q: (q * [0.30, 0.59, 0.11]).sum(-1, keepdims=True)
    a = np.where(hung[..., None], lerp(lum(a), a, 0.70), lerp(lum(a), a, 0.66))      # dyes from plants, never quite even
    age, folds, crease = np.zeros((1, W)), np.zeros((H, W)), np.zeros((H, W))
    for i, (years, seed) in enumerate(((0.62, 1), (0.95, 2), (0.40, 3), (0.72, 4))):
        q = rng(1730 + seed); at = (xx >= i * 256) & (xx < (i + 1) * 256); age = np.where(at, years, age); m = u - 0.5
        for c in range(5):      # folds run down from the rod, spread and lose themselves; the light side of each beside its dark side
            x0, d, w = q.uniform(-0.42, 0.42), q.uniform(-0.10, 0.10), q.uniform(0.035, 0.075); e = (m - x0 - d * v - 0.02 * np.sin(v * q.uniform(4, 9) + c)) / (w * (0.7 + 0.8 * v)); folds += at * q.uniform(0.5, 1.0) * (-e * np.exp(-e * e)) * (0.35 + 0.65 * np.sin(np.pi * np.clip(v * q.uniform(0.7, 1.1) + 0.12, 0, 1)))
        for y in (0.27, 0.51, 0.76):      # laid in thirds in the chest for years
            e = (v - y - 0.004 * np.sin(u * 9 + i)) / 0.0035; crease += at * (0.6 * np.exp(-e * e) - 0.5 * np.exp(-((e - 1.6) / 1.2) ** 2)) * q.uniform(0.5, 1.0)
    folds, crease = folds * hung, crease * hung
    sun = np.where(hung, age * (0.62 * smooth(0.55, 0.0, v) + 0.18 + 0.30 * smooth(0.45, 0.8, fade)), 0.10 + 0.22 * smooth(0.5, 0.8, fade))
    a = lerp(a, lum(a) * np.array([1.06, 1.02, 0.90]) * 0.75 + 0.10 * np.array([1.0, 0.94, 0.80]), np.clip(sun, 0, 0.75)[..., None])      # bleached
    worn = hung * age * smooth(0.52, 0.80, spectral(n, 1718, 0.9, 30, 400) * 0.6 + 0.55 * weave); a = lerp(a, a * 0.55 + 0.45 * to_lin(srgb("8A7C68")), (0.55 * worn)[..., None])      # paint rubbed off the threads
    ragged = 0.985 - 0.035 * age * spectral(n, 1720, 1.2, 8, 200, aniso=(0.05, 1.0))      # the hem has come undone: warp threads over the dark behind them
    loose = hung * smooth(-0.004, 0.004, v - ragged); a = lerp(a, a * 0.32, (loose * (0.35 + 0.65 * (warp_ < 0.55)))[..., None])
    hem = hung * smooth(0.80, 1.0, v); a *= (1 - (0.22 + 0.22 * age) * hem * (0.4 + fade))[..., None]      # splashed and dusty below
    a *= ((0.74 + 0.52 * weave) * (0.88 + 0.24 * fold) * (1 + 0.62 * folds + 0.16 * crease))[..., None]
    save("cloth_albedo", to_srgb(down(a, 1024)), hq=True)


def foliage():
    """Leaf atlas, 1024 RGBA (cutout). Top: two round leaf masses for tree crowns, thinning towards a ragged rim. Bottom: a broad and a
    narrow upright spray for shrubs. Inner leaves are painted first and darker, so each mass has depth of its own."""
    k = 3
    W = 1024 * k
    r = rng(1900)
    col = Image.new("RGB", (W, W), (74, 82, 52)); al = Image.new("L", (W, W), 0)
    dc, da = ImageDraw.Draw(col), ImageDraw.Draw(al)
    half = W // 2
    greens = np.array([[104, 114, 68], [88, 102, 62], [122, 124, 78], [132, 118, 70]])

    def leaf(q, x, y, a, L, w, f):
        ax, ay = np.cos(a), np.sin(a)
        u = np.linspace(0, 1, 7)
        prof = np.sin(np.pi * u ** 0.8) * w
        P = [(x + ax * L * i - ay * p, y + ay * L * i + ax * p) for i, p in zip(u, prof)] + [(x + ax * L * i + ay * p, y + ay * L * i - ax * p) for i, p in zip(u[::-1], prof[::-1])]
        X, Y = [p[0] for p in P], [p[1] for p in P]
        if min(X) < (q % 2) * half + 10 or max(X) > (q % 2 + 1) * half - 10 or min(Y) < (q // 2) * half + 10 or max(Y) > (q // 2 + 1) * half - 4:
            return
        c = greens[r.choice(4, p=[0.4, 0.35, 0.17, 0.08])] * f
        dc.polygon(P, fill=tuple(int(np.clip(v, 0, 255)) for v in c)); da.polygon(P, fill=255)
        dc.line([(x, y), (x + ax * L, y + ay * L)], fill=tuple(int(np.clip(v * 1.15, 0, 255)) for v in c), width=k)

    for q in (0, 1):
        ox, oy = (q % 2 + 0.5) * half, 0.5 * half
        lob = [(r.uniform(0, 2 * np.pi), r.uniform(0.06, 0.13), n) for n in (2, 3, 5, 7)]      # wavy outline
        todo = []
        for i in range(620):
            a = r.uniform(0, 2 * np.pi); t = np.sqrt(r.random())
            rim = 0.36 * (1 + sum(m * np.cos(n * a + p) for p, m, n in lob))
            if t > 0.80 and r.random() < 0.45:
                continue
            todo.append((t + r.normal(0, 0.12), a, t * rim * half))
        for key, a, d in sorted(todo, key=lambda v: v[0] * 0.6 + r.random() * 0.8):
            L = k * r.uniform(26, 44)
            depth = np.clip(key * 0.6 + r.random() * 0.5, 0, 1)
            leaf(q, ox + np.cos(a) * d, oy + np.sin(a) * d * 0.92, a + r.normal(0, 0.8), L, L * r.uniform(0.20, 0.30), 0.62 + 0.50 * depth)
    for q in (2, 3):
        ox, oy = (q % 2) * half + half / 2, half + half * 0.93
        narrow = q == 3
        leaves = []
        for b in range(26 if not narrow else 30):
            a = np.radians(r.uniform(-172, -8) if not narrow else r.uniform(-145, -35))
            L = half * r.uniform(0.36, 0.84)
            bend = r.normal(0, 0.45)
            pts = [(ox + np.cos(a + bend * t) * L * t * 0.60, oy + np.sin(a + bend * t) * L * t) for t in np.linspace(0, 1, 22)]
            dc.line(pts, fill=(86, 74, 50), width=3 * k); da.line(pts, fill=255, width=3 * k)
            for t in range(3, 22):
                for side in (-1, 1):
                    if r.random() > 0.10:
                        leaves.append((pts[t], a + bend * t / 21 + side * r.uniform(0.35, 1.1), t / 21))
        r.shuffle(leaves)
        for (x, y), a, t in leaves:
            L = k * (r.uniform(22, 36) if not narrow else r.uniform(30, 54))
            leaf(q, x, y, a, L, L * (0.27 if not narrow else 0.11), r.uniform(0.66, 1.12) * (0.70 + 0.42 * t))
    c = np.asarray(col, float) / 255.0; a = np.asarray(al, float) / 255.0
    c, a = down(c, 1024), down(a, 1024)
    # bleed leaf colour outwards so mip-maps have no dark fringe
    fill = np.zeros_like(c); wsum = np.zeros_like(a) + 1e-6
    for s in (2, 6, 18, 54):
        g = np.exp(-s / 8.0) + 1e-3
        fill += np.stack([ndi.gaussian_filter(c[..., i] * a, s) for i in range(3)], -1) * g; wsum += ndi.gaussian_filter(a, s) * g
    c = c * a[..., None] + (fill / wsum[..., None]) * (1 - a[..., None])
    save("foliage", np.concatenate([c, a[..., None]], -1), hq=True)


def wood():
    """Weathered timber for doors, racks, posts and trunks, 512, 1 m tile, grain along v."""
    M, n, s = 1.0, 1024, 2100
    g = spectral(n, s, 1.3, 3, 400, aniso=(1.0, 14.0))
    ring = 0.5 + 0.5 * np.sin(spectral(n, s + 2, 2.4, 1, 14, aniso=(1.0, 6.0)) * 90.0)
    fine = spectral(n, s + 3, 0.6, 60, 500, aniso=(1.0, 9.0))
    check = smooth(0.74, 0.82, spectral(n, s + 5, 1.2, 8, 260, aniso=(1.0, 12.0)))
    h = (g - 0.5) * 0.0022 + (ring - 0.5) * 0.0006 + (fine - 0.5) * 0.0005 - check * 0.003
    base = to_lin(srgb("7A5E42"))
    alb = base * (0.62 + 0.55 * g)[..., None] * (0.84 + 0.24 * ring)[..., None] * (0.9 + 0.2 * fine)[..., None]
    grey = smooth(0.45, 0.8, spectral(n, s + 7, 2.0, 1, 30))
    alb = lerp(alb, to_lin(srgb("8C8273")) * (0.6 + 0.6 * g[..., None]), (grey * 0.45)[..., None])
    alb *= (1 - 0.6 * check)[..., None]
    ao = np.clip(ao_from_height(h, M, (0.003, 0.01), 1.0) - 0.4 * check, 0, 1)
    save_set("wood", alb, h, ao, 0.72 + 0.18 * (fine - 0.5) + 0.1 * grey, np.full_like(h, 0.5), M, out=512)


def clouds():
    """Tiling cloud deck, 1024, seen from below on a plane overhead: R low layer cover, G its sun-side light, B high streaks.
    The light is marched once towards the evening sun (Godot -X, slightly +Z), so drifting the texture keeps it valid."""
    n, s = 1024, 2300
    a = spectral(n, s, 3.0, 2, 200, aniso=(1.0, 1.4))
    b = np.abs(spectral(n, s + 2, 2.4, 5, 200) - 0.5) * 2                      # billows: round lobes with creases between
    b2 = np.abs(spectral(n, s + 6, 2.2, 16, 300) - 0.5) * 2
    f = a + 0.30 * (0.35 - b) + 0.10 * (0.35 - b2)
    dens = smooth(0.46, 0.80, f)
    sun = np.array([-0.93, 0.37])                    # texture (x, z) direction towards the sun
    thick = np.clip(f - 0.44, 0, 1) * 3.2
    tau = np.zeros((n, n))
    for i in range(1, 17):
        d = i * 3.0
        tau += ndi.shift(thick, (-sun[1] * d, -sun[0] * d), order=1, mode="grid-wrap") * 0.16
    light = gauss(np.exp(-tau), 1.5)
    light = np.clip(light * 0.9 + 0.25 * (1 - dens) ** 2, 0, 1)
    hi = spectral(n, s + 8, 2.0, 2, 300, aniso=(2.2, 0.35))
    hi = warp(hi, (spectral(n, s + 9, 3.0, 1, 8) - 0.5) * 120, 0 * a)
    hi = smooth(0.42, 0.95, hi) * smooth(0.35, 0.65, spectral(n, s + 11, 2.6, 1, 6))
    save("clouds", np.stack([dens, light, hi], -1), hq=True)
