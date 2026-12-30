"""The painted finds of the Quiet Hour (game/core/finds.gd): one sheet a court, squares of 512 px, alpha = how much it shines (gold, glaze) or,
for what is laid over a wall or the water, how much of it covers.
Quarter Court: the tile with two hands pressed into the clay | the mosaic on the floor of the pool.
Cistern: two who catch the lightning, painted in the arches | under them, over the whole width, the words for the water.
Kiln Yard: the first cast | the crackled glaze with the way between the courts | under them the bird of sparks.
  python tools/blender_env/finds_paint.py [lab|cistern|kiln]"""
import math, os, sys
import numpy as np
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures"))
from texlib import save
S = 512
Y, X = np.mgrid[0:S, 0:S]; X = (X + 0.5) / S * 2 - 1; Y = 1 - (Y + 0.5) / S * 2      # -1..1, y up


def rgb(h):
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def noise(seed, *scales):
    r = np.random.default_rng(seed); out = np.zeros((S, S))
    for s, a in scales:
        n = ndi.gaussian_filter(r.standard_normal((S, S)), s, mode="wrap"); out += a * n / n.std()
    return out


def capsule(x, y, a, b, ra, rb):
    d = np.subtract(b, a); h = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1]) / (d @ d), 0, 1)
    return np.hypot(x - a[0] - d[0] * h, y - a[1] - d[1] * h) - (ra + (rb - ra) * h)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1); return b + (a - b) * h - k * h * (1 - h)


def hand(cx, cy, s, turn, flip):
    """Distance to an open hand, fingers up; the units are the sheet's."""
    c, q = np.cos(turn), np.sin(turn); x = ((X - cx) * c + (Y - cy) * q) / s * flip; y = (-(X - cx) * q + (Y - cy) * c) / s
    d = capsule(x, y, (-0.13, -0.22), (0.13, -0.20), 0.20, 0.19); d = smin(d, capsule(x, y, (-0.18, 0.05), (0.20, 0.05), 0.15, 0.13), 0.12)
    for a, b, r0, r1 in (((-0.25, 0.12), (-0.33, 0.56), 0.085, 0.062), ((-0.09, 0.16), (-0.11, 0.72), 0.088, 0.066), ((0.08, 0.16), (0.12, 0.66), 0.086, 0.064), ((0.23, 0.10), (0.33, 0.48), 0.074, 0.054), ((-0.22, -0.20), (-0.55, 0.13), 0.105, 0.072)):
        d = smin(d, capsule(x, y, a, b, r0, r1), 0.035)
    return d * s


def shade(h, k):
    """Light from the upper left on a height field, and the shade in its hollows."""
    gy, gx = np.gradient(ndi.gaussian_filter(h, 0.8)); lit = np.clip((-gx * -0.62 + gy * 0.62) * k + 0.75, 0.2, 1.5)
    return lit * np.clip(1 - 1.1 * (ndi.gaussian_filter(h, 14) - h), 0.45, 1.15)


def tile():
    n = noise(3, (2, 0.35), (9, 0.6), (40, 1.0)); box = np.maximum(abs(X), abs(Y)) + 0.004 * noise(8, (14, 1.0))
    a, b = hand(0.36, -0.12, 0.62, -0.10, 1), hand(-0.36, -0.08, 0.56, 0.12, -1)
    press = lambda d: 1 - np.clip(d / 0.045 + 0.5, 0, 1) ** 1.0
    p = ndi.gaussian_filter(np.maximum(press(a), press(b)), 2.0); ridge = np.exp(-((np.minimum(a, b) - 0.035) / 0.022) ** 2)      # clay pushed up round them
    h = -0.15 * ndi.gaussian_filter(p, 5) - 0.06 * p + 0.10 * ridge + 0.012 * n - 0.25 * np.clip((box - 0.90) / 0.05, 0, 1)
    groove = np.exp(-((box - 0.80) / 0.012) ** 2); h -= 0.12 * groove
    crack = np.exp(-((Y - 0.55 - 0.16 * X + 0.03 * noise(5, (6, 1.0)) + 0.9 * np.clip(-X - 0.1, 0, 1)) / 0.006) ** 2) * (X > -0.2); h -= 0.2 * crack
    c = rgb("B4714C") * (1 + 0.07 * n[..., None]); c = c * (1 - 0.16 * p[..., None]) * (1 - 0.35 * groove[..., None]) * (1 - 0.6 * crack[..., None])
    dust = np.clip(noise(6, (18, 1.0)) * 0.3 + 0.05, 0, 0.5)[..., None] * (1 - 0.7 * p[..., None]); c = c * (1 - dust) + rgb("B8A78C") * dust
    return np.clip(c * shade(h * 9, 0.55)[..., None], 0, 1), np.zeros((S, S)) + 0.02


def design():
    """What the mosaic shows, before it is broken into stones: (colour, gold): a face that looks up, hair like water, waves round it."""
    r = np.hypot(X, Y); th = np.arctan2(Y, X); c = np.zeros((S, S, 3)); gold = np.zeros((S, S))
    def put(m, col, g=0.0):
        c[m] = rgb(col) if isinstance(col, str) else col; gold[m] = g
    put(r < 2, "D9CBAE"); put(r < 0.99, "24485A"); wave = 0.885 + 0.035 * np.sin(th * 18)
    put((r < 0.965) & (r > wave), "E4D9BF"); put((r < 0.79), "C99A3E", 1.0); put(r < 0.755, "1F5F6B")
    sw = np.sin(th * 7 + r * 16); put((r < 0.755) & (sw > 0.2), "2F8288"); put((r < 0.755) & (sw > 0.80), "8FC3B4")      # hair, all round her like a current
    x, y = X, Y + 0.04; face = np.hypot(x / 0.36, (y + 0.02) / (0.47 - 0.05 * (y < 0)))
    put(face < 1.09, "4A2E28"); put(face < 1.0, "DDB48E"); put((face < 1.0) & (x > 0.16 + 0.10 * y), "BF8E6B"); put((face < 1.0) & (x < -0.17) & (y < 0.1), "EBCBA6")
    band = (face < 1.10) & (y > 0.275 - 0.10 * x * x) & (y < 0.345 - 0.10 * x * x); put(band, "D2A244", 1.0); put(np.hypot(x, y - 0.31) < 0.045, "2F8F98", 0.6)
    put((abs(x) < 0.030 + 0.02 * (y < -0.1)) & (y < 0.10) & (y > -0.155) & (x > -0.01), "B07C5C"); put((np.hypot(x / 0.055, (y + 0.155) / 0.018) < 1), "9A6349")
    for s in (-1, 1):
        ex = x - s * 0.155; ey = y - 0.055
        put((abs(ey - 0.105 + 1.6 * ex * ex) < 0.017) & (abs(ex) < 0.115), "3A2420")
        eye = np.hypot(ex / 0.098, ey / (0.052)); put(eye < 1.22, "3A2420"); put(eye < 1.0, "F4ECDA"); put(np.hypot(ex, ey - 0.004) < 0.046, "2A7F8C", 0.8); put(np.hypot(ex, ey - 0.004) < 0.021, "14181C")
    lip = np.hypot(x / 0.098, (y + 0.255) / 0.036); put(lip < 1, "A4483C"); put((lip < 1.0) & (abs(y + 0.252 + 0.02 * np.cos(x * 28)) < 0.007), "5E2620")
    return c, gold


def mosaic():
    c, gold = design(); r = np.random.default_rng(12); step = 0.036; pts = []
    # rows of stones: rings outside, a jittered grid within the face
    for rad in np.arange(0.52, 1.02, step):
        n = int(2 * np.pi * rad / step); a = (np.arange(n) + r.random()) / n * 2 * np.pi; pts.append(np.stack([np.cos(a), np.sin(a)], -1) * (rad + r.normal(0, 0.002, n))[:, None])
    s2 = step * 0.80; g = np.stack(np.meshgrid(np.arange(-0.53, 0.53, s2), np.arange(-0.53, 0.53, s2)), -1).reshape(-1, 2); g += r.normal(0, s2 * 0.10, g.shape); pts.append(g[np.hypot(*g.T) < 0.505])
    pts = np.concatenate(pts); d, i = cKDTree(pts).query(np.stack([X, Y], -1).reshape(-1, 2), k=2); d, i = d.reshape(S, S, 2), i[:, 0].reshape(S, S)
    joint = np.clip((d[..., 1] - d[..., 0]) / 0.0075, 0, 1)
    px = np.clip(((pts * [1, -1] + 1) / 2 * S).astype(int), 0, S - 1); col = c[px[:, 1], px[:, 0]]; gl = gold[px[:, 1], px[:, 0]]
    fix = [(cx, cy) for cx in (-0.155, 0.155) for cy in (0.019,)]                                     # the pupils keep their form whatever the grid
    tone = 1 + r.normal(0, 0.085, len(pts)); out = np.clip(col * tone[:, None], 0, 1)[i]; near = np.min([np.hypot(X - a, Y - b) for a, b in fix], 0)
    out[near < 0.047] = rgb("2A7F8C"); out[near < 0.022] = rgb("101418"); out[np.hypot(abs(X) - 0.148, Y - 0.030) < 0.008] = rgb("F4ECDA"); joint[near < 0.047] = 1; lost = (r.random(len(pts)) < 0.022) & (np.hypot(*pts.T) > 0.55); out[lost[i]] = rgb("8B8069")
    out = out * joint[..., None] + rgb("6E6552") * (1 - joint[..., None]); return out * (0.94 + 0.04 * noise(4, (30, 1.0)))[..., None], gl[i] * joint * ~lost[i]


def stroke(p, r, x=X, y=Y):
    """Distance to a chain of capsules through the points p."""
    return np.min([capsule(x, y, np.array(a), np.array(b), r, r) for a, b in zip(p[:-1], p[1:]) if a != b], 0)


def figure(kind):
    """One who catches the lightning, flat ochre and white on the stone, half gone: (colour, cover)."""
    u = X * 1.0; y = Y * 1.0; limb = lambda *p, r=0.062: stroke(p, r, u, y)
    if kind == 0:      # both arms up, the bolt between the hands
        d = np.min([limb((0, 0.02), (0, 0.40), r=0.125), limb((-0.11, 0.42), (-0.38, 0.50), (-0.46, 0.78)), limb((0.11, 0.42), (0.38, 0.50), (0.46, 0.78)), limb((-0.05, -0.05), (-0.30, -0.42), (-0.26, -0.86), r=0.078), limb((0.05, -0.05), (0.30, -0.42), (0.26, -0.86), r=0.078)], 0)
        head = np.hypot(u, y - 0.64) - 0.115; bolt = [(-0.42, 0.88), (-0.20, 0.80), (-0.13, 0.93), (0.05, 0.80), (0.13, 0.94), (0.24, 0.81), (0.42, 0.88)]
    else:              # takes it from above with one hand and sends it on with the other
        d = np.min([limb((0.02, 0.0), (-0.03, 0.38), r=0.125), limb((0.08, 0.40), (0.26, 0.60), (0.34, 0.86)), limb((-0.12, 0.38), (-0.42, 0.30), (-0.72, 0.18)), limb((0.0, -0.05), (0.40, -0.40), (0.52, -0.86), r=0.078), limb((0.0, -0.05), (-0.30, -0.40), (-0.42, -0.86), r=0.078)], 0)
        head = np.hypot(u + 0.06, y - 0.61) - 0.115; bolt = [(0.12, 0.99), (0.24, 0.94), (0.24, 0.99), (0.36, 0.90)]
    skirt = np.maximum(np.maximum(abs(u) - 0.15 - 0.42 * np.clip(0.02 - y, 0, 1), y - 0.10), -0.36 - y)
    soft = lambda q, w=0.010: 1 - np.clip(q / w + 0.5, 0, 1); n = noise(20 + kind, (3, 0.5), (12, 0.8), (40, 0.8))
    c = np.zeros((S, S, 3)) + rgb("D8C9A6"); cov = np.zeros((S, S))
    def lay(q, col, a=1.0):
        m = soft(q); c[:] = c * (1 - m[..., None]) + rgb(col) * m[..., None]; cov[:] = np.maximum(cov, m * a)
    halo = np.hypot(u, y - 0.86) - 0.0; lay(np.minimum(np.minimum(d, head), skirt) - 0.028, "E9DDBE", 0.8); lay(d, "8E3B22"); lay(head, "6E2A1A"); lay(skirt, "2B6470"); lay(abs(y + 0.30) - 0.018 + 10 * (skirt > 0), "E1B04A")
    if kind == 0: lay(abs(np.hypot(u, y - 0.64) - 0.20) - 0.012, "E1B04A", 0.9)
    lay(stroke(bolt, 0.030, u, y), "FFF2C0")
    if kind == 1: lay(stroke([(-0.74, 0.18), (-0.80, 0.02), (-0.70, -0.04), (-0.82, -0.24), (-0.72, -0.32), (-0.80, -0.52)], 0.026, u, y), "FFF2C0")
    worn = np.clip(1.15 + 0.42 * n, 0.12, 1); edge = np.clip((0.99 - np.maximum(abs(X), abs(Y))) / 0.04, 0, 1)
    return np.clip(c * (1 + 0.06 * n[..., None]), 0, 1), cov * worn * edge


def words(rows):
    """Letters of light, two squares wide."""
    from PIL import Image, ImageDraw, ImageFont
    im = Image.new("L", (2 * S, S)); d = ImageDraw.Draw(im); font = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets", "fonts", "quarter_bold.ttf")
    fs = 300
    while max(d.textlength(t, font=ImageFont.truetype(font, fs)) for t in rows) > 2 * S * 0.94 or fs * 1.12 * len(rows) > S * 0.94: fs -= 4
    f = ImageFont.truetype(font, fs)
    for i, t in enumerate(rows): d.text((S, S / 2 + (i - (len(rows) - 1) / 2) * fs * 1.12), t, 255, font=f, anchor="mm")
    m = np.asarray(im) / 255; return np.zeros((S, 2 * S, 3)) + rgb("FFF3D2"), np.clip(ndi.gaussian_filter(m, 1.2) + 0.25 * ndi.gaussian_filter(m, 14), 0, 1)


def cast():
    """The first cast: a ring in four quarters, an element in each, iron with worn bronze edges."""
    from metal_cloth_sets import glyph_lines
    r = np.hypot(X, Y); d = np.minimum(abs(r - 0.84) - 0.055, abs(r - 0.20) - 0.035); d = np.minimum(d, np.maximum(np.minimum(abs(X), abs(Y)) - 0.028, np.maximum(r - 0.84, 0.20 - r)))
    for e, (sx, sy) in zip(("air", "water", "earth", "fire"), ((-1, 1), (1, 1), (1, -1), (-1, -1))):
        for ln in glyph_lines(e): d = np.minimum(d, stroke([(sx * 0.40 + a * 0.165, sy * 0.40 - b * 0.165) for a, b in ln[::2] + [ln[-1]]], 0.022))
    h = np.clip(0.5 - d / 0.030, 0, 1); h = ndi.gaussian_filter(h, 1.6); n = noise(31, (1.5, 0.4), (7, 0.6), (30, 0.8)); body = np.clip((0.93 - r) / 0.012, 0, 1)
    c = rgb("3A3430") * (1 - h[..., None]) + rgb("9A7440") * h[..., None]; c = c * (1 + 0.09 * n[..., None]) * shade(h * 7 + 0.05 * n, 0.5)[..., None]; return np.clip(c, 0, 1), body * (0.5 + 0.5 * h)


def crackle():
    """Celadon glaze, broken; the widest cracks, gilded, are three rings and the ways between them. Repeats along x."""
    g = np.random.default_rng(41); p = g.uniform(-1, 1, (90, 2)); q = np.concatenate([p + [dx, 0] for dx in (-2, 0, 2)]); P = np.stack([X, Y], -1) + 0.03 * np.stack([noise(42, (9, 1.0)), noise(43, (9, 1.0))], -1)
    d, _ = cKDTree(q).query(P.reshape(-1, 2), k=2); fine = np.exp(-((d[:, 1] - d[:, 0]).reshape(S, S) / 0.016) ** 2); jx, jy = X + 0.02 * noise(44, (10, 1.0)), Y + 0.02 * noise(45, (10, 1.0))
    A, B, C = (-0.52, 0.34), (0.50, 0.40), (0.02, -0.46); rings = np.min([abs(np.hypot(jx - a, jy - b) - 0.20) for a, b in (A, B, C)], 0)
    way = np.min([np.maximum(stroke([a, b], 0.0, jx, jy), 0) + 9 * ((np.hypot(jx - a[0], jy - a[1]) < 0.20) | (np.hypot(jx - b[0], jy - b[1]) < 0.20)) for a, b in ((A, B), (B, C), (C, A))], 0)
    marks = np.min([np.maximum(np.maximum(abs(jx - A[0]), abs(jy - A[1])) - 0.05, 0), abs(np.hypot(jx - B[0], jy - B[1]) - 0.055), np.maximum(abs(jx - C[0]) * 0.9 + np.maximum(jy - C[1] + 0.06, 0) * 0.8 - 0.06, 0) + 9 * (jy < C[1] - 0.07)], 0)
    gold = np.exp(-(np.minimum(np.minimum(rings, way), marks) / 0.020) ** 2); n = noise(46, (20, 1.0), (60, 1.0)); c = rgb("6FA08C") * (1 + 0.08 * n[..., None]); c = c * (1 - 0.62 * fine[..., None]); c = c * (1 - gold[..., None]) + rgb("F0B548") * gold[..., None]
    return np.clip(c, 0, 1), np.clip(gold + 0.12, 0, 1)


def bird():
    """The bird the smiths blow: a few hundred sparks, two squares wide; covers where it glows."""
    g = np.random.default_rng(51); y, x = np.mgrid[0:S, 0:2 * S]; x = (x + 0.5) / S - 1; y = (1 - (y + 0.5) / S * 2) * 0.5; out = np.zeros((S, 2 * S)); pts = []
    bez = lambda a, b, c, t: (1 - t) ** 2 * np.array(a) + 2 * t * (1 - t) * np.array(b) + t * t * np.array(c)
    for i in range(12):                                    # feathers of the two wings
        k = i / 11
        for s in (-1, 1):
            root = np.array([s * (0.07 + 0.42 * k), 0.02 + 0.22 * math.sin(k * 2.0)]); tip = np.array([s * (0.18 + 0.76 * k), -0.28 + 0.58 * k ** 1.3])
            pts += [np.concatenate([root + (tip - root) * t + g.normal(0, 0.005, 2) + [0, 0.03 * math.sin(t * 3)], [1 - 0.5 * t]]) for t in np.linspace(0, 1, 15)]
    for s in (-1, 1): pts += [np.append(bez((s * 0.05, 0.03), (s * 0.40, 0.36), (s * 0.95, 0.31), t) + g.normal(0, 0.004, 2), 1.2) for t in np.linspace(0, 1, 60)]
    pts += [np.append(bez((0.0, 0.26), (0.05, 0.05), (0.0, -0.18), t) + g.normal(0, 0.022, 2) * math.sin(math.pi * min(t + 0.15, 1)), 1.2) for t in np.linspace(0, 1, 90)]
    for i in range(7): pts += [np.append(bez((0, -0.16), ((i - 3) * 0.03, -0.28), ((i - 3) * 0.085, -0.46 + 0.012 * (i - 3) ** 2), t), 1 - 0.5 * t) for t in np.linspace(0, 1, 13)]
    pts += [np.array([0.012 * k, 0.27 + 0.012 * k, 1.3]) for k in range(4)]
    for px, py, a in pts: out = np.maximum(out, a * np.exp(-((x - px) ** 2 + (y - py) ** 2) / (2 * (0.0052 * g.uniform(0.6, 1.3)) ** 2)))
    out = np.clip(out + 0.30 * ndi.gaussian_filter(out, 7), 0, 1); return np.stack([np.ones_like(out), 0.45 + 0.45 * out, 0.12 + 0.45 * out ** 2], -1), out


if __name__ == "__main__":
    sheets = {"lab": (tile, mosaic), "cistern": (lambda: figure(0), lambda: figure(1), lambda: words(("BE STILL, AND THE SKY", "LIES DOWN BESIDE YOU"))), "kiln": (cast, crackle, bird)}
    for nm in [a for a in sys.argv[1:] if a in sheets] or sheets:
        parts = [np.concatenate([np.clip(c, 0, 1), np.clip(g, 0, 1)[..., None]], -1) for c, g in (f() for f in sheets[nm])]
        top = np.concatenate(parts[:2], 1); save("finds_" + nm, top if len(parts) == 2 else np.concatenate([top, parts[2]], 0), hq=True)
