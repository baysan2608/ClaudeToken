"""What grows in the joints and lies about in the courts, as one 512 px cut-out sheet (game/assets/textures/scatter.png).

Cells in UV: two grass tufts (0, 0) and (0.5, 0), a weed (0, 0.5), each 0.5 wide and rooted at the lower edge; from (0.5, 0.5) four dry leaves,
from (0.5, 0.625) four bits of the kiln yard (straw, char, ash), each 0.125 wide; from (0.5, 0.75) two cushions of moss, 0.25 wide.
Read by env_foliage.gdshader on the meshes of ArenaView._scatter_mesh; where they lie is decided in tools/blender_env/scatter.py.
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
from texlib import down, lerp, rng, save, smooth, spectral

K = 6                                # drawn at six times the size
W = 512 * K
H = W // 2


class Sheet:
    def __init__(self, ground):
        self.col, self.al = Image.new("RGB", (W, W), ground), Image.new("L", (W, W), 0)
        self.c, self.a = ImageDraw.Draw(self.col), ImageDraw.Draw(self.al)

    def poly(self, pts, colour):
        self.c.polygon(pts, fill=tuple(int(np.clip(v, 0, 255)) for v in colour)); self.a.polygon(pts, fill=255)

    def blade(self, x, y, a, length, w, c0, c1, bend):
        """A blade of grass: dark at the root, one half in its own shade."""
        t = np.linspace(0, 1, 16); ang = a + bend * t ** 1.5
        px = x + np.cumsum(np.cos(ang)) * length / 16; py = y + np.cumsum(np.sin(ang)) * length / 16
        wd = w * (1 - t ** 1.7) + 0.8
        nx, ny = -np.sin(ang) * wd, np.cos(ang) * wd
        for i in range(15):
            c = lerp(np.array(c0, float), np.array(c1, float), t[i])
            j = i + 1
            self.poly([(px[i] + nx[i], py[i] + ny[i]), (px[j] + nx[j], py[j] + ny[j]), (px[j] - nx[j], py[j] - ny[j]), (px[i] - nx[i], py[i] - ny[i])], c)
            self.poly([(px[i], py[i]), (px[j], py[j]), (px[j] - nx[j], py[j] - ny[j]), (px[i] - nx[i], py[i] - ny[i])], c * 0.76)

    def leaf(self, x, y, a, length, w, c, curl=0.0):
        t = np.linspace(0, 1, 14); p = np.sin(np.pi * t ** 0.75) * w
        A = np.array([np.cos(a), np.sin(a)]); B = np.array([-A[1], A[0]])
        mid = [np.array([x, y]) + A * length * i + B * curl * w * np.sin(np.pi * i) for i in t]
        up = [tuple(m + B * q) for m, q in zip(mid, p)]; dn = [tuple(m - B * q * 0.92) for m, q in zip(mid, p)]
        c = np.array(c, float)
        self.poly(up + dn[::-1], c); self.poly(dn + [tuple(m) for m in mid[::-1]], c * 0.76)
        self.c.line([tuple(m) for m in mid], fill=tuple(int(min(255, v * 1.25)) for v in c), width=max(1, int(w * 0.10)))


GREENS = [((40, 50, 27), (104, 120, 66)), ((48, 56, 30), (122, 130, 78)), ((74, 70, 44), (160, 150, 104)), ((38, 50, 28), (86, 108, 60))]


def scatter():
    r = rng(77)
    s = Sheet((92, 98, 60))
    for q, (n, mix) in enumerate(((96, [.38, .24, .12, .26]), (62, [.22, .28, .36, .14]))):
        ox, oy = q * H + H / 2, H - 5 * K
        for i in range(n):
            c = GREENS[r.choice(4, p=mix)]
            f = r.uniform(0.72, 1.12)
            off = float(np.clip(r.normal(0, 25), -62, 62)); lean = off / 62      # the more it leans, the shorter and the less it bends: nothing leaves its cell
            s.blade(ox + float(np.clip(r.normal(0, 15), -28, 28)) * K, oy, np.radians(-90 + off), H * r.uniform(0.30, 0.90) * (1 if i % 3 else 0.6) * (1 - 0.52 * abs(lean)), r.uniform(1.6, 3.3) * K,
                    np.array(c[0]) * f, np.array(c[1]) * f, float(np.clip(r.normal(0, 0.7), -1.1, 1.1)) * (1 - 0.4 * abs(lean)))
    ox, oy = H / 2, W - 5 * K                      # a weed: thin stems with small leaves in pairs, one gone to seed
    for i in range(17):
        a = np.radians(r.uniform(-168, -12)); L = H * r.uniform(0.35, 0.86); bend = r.normal(0, 0.35)
        pts = [(ox + np.cos(a + bend * t) * L * t * 0.62, oy + np.sin(a + bend * t) * L * t) for t in np.linspace(0, 1, 15)]
        s.c.line(pts, fill=(84, 72, 48), width=2 * K); s.a.line(pts, fill=255, width=2 * K)
        for t in range(3, 15):
            for sd in (-1, 1):
                s.leaf(*pts[t], a + sd * r.uniform(0.5, 1.2), K * r.uniform(11, 22), K * r.uniform(3, 5.4), np.array([84, 100, 56]) * r.uniform(0.68, 1.12))
    e = W // 8
    for i, c in enumerate(((122, 92, 60), (92, 68, 46), (140, 118, 82), (88, 80, 56))):      # dry leaves: brown more than orange
        x, y = H + (i + 0.5) * e, H + 0.5 * e
        a = r.normal(0, .35)
        s.leaf(x - np.cos(a) * e * 0.43, y - np.sin(a) * e * 0.43, a, e * 0.86, e * (0.20 + 0.05 * (i % 2)), c, r.uniform(-0.7, 0.7))
    for i in range(4):      # the kiln yard: a wisp of straw, two flakes of char, a crust of ash
        x, y = H + (i + 0.5) * e, H + 1.5 * e
        if i == 0:
            for j in range(7):
                a = r.uniform(0, np.pi); s.blade(x - np.cos(a) * e * 0.4, y - np.sin(a) * e * 0.4, a, e * 0.78, 1.3 * K, (134, 116, 78), (164, 146, 104), r.normal(0, 0.3))
        else:
            n = r.integers(6, 9); t = np.sort(r.uniform(0, 2 * np.pi, n)); q = e * r.uniform(0.24, 0.42, n)
            pts = np.stack([x + np.cos(t) * q, y + np.sin(t) * q * 0.8], -1)
            c = np.array([(104, 96, 90), (138, 118, 102), (188, 181, 170)][i - 1], float)
            s.poly([tuple(p) for p in pts], c)
            s.poly([tuple(p) for p in pts[:4]] + [(x, y)], c * 1.35)
    c, a = np.asarray(s.col, float) / 255, np.asarray(s.al, float) / 255
    c, a = down(c, 512), down(a, 512)
    # moss: cushions of many small heads, thinning out into single ones
    n = 128
    for i in range(2):
        yy, xx = np.mgrid[0:n, 0:n] / n * 2 - 1
        big, fine = spectral(n, 60 + i, 1.6, 2, 9), spectral(n, 70 + i, 0.6, 10, 34)
        body = np.clip(1.08 - np.hypot(xx, yy) + (big - 0.5) * 0.7, 0, 1)
        m = smooth(0.16, 0.62, body + (fine - 0.5) * 0.75) * smooth(1.0, 0.86, np.maximum(abs(xx), abs(yy)))
        tone = 0.50 + 0.95 * fine + 0.20 * body
        green = lerp(np.array([70, 80, 38.0]), np.array([118, 122, 58.0]), smooth(0.30, 0.72, 0.6 * big + 0.4 * fine)[..., None])
        y0, x0 = 384, 256 + 128 * i
        c[y0:y0 + n, x0:x0 + n] = np.clip(green / 255 * tone[..., None], 0, 1); a[y0:y0 + n, x0:x0 + n] = m
    idx = ndi.distance_transform_edt(a < 0.6, return_distances=False, return_indices=True)
    save("scatter", np.concatenate([c[idx[0], idx[1]], a[..., None]], -1), hq=True)
