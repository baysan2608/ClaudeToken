#!/usr/bin/env python3
"""Bakes every texture of the VFX layer from noise and small simulations (numpy + scipy + pillow only).

  /home/user/tools/bpyenv/bin/python game/presentation/vfx/bake/bake_textures.py [name ...]

Writes PNGs to game/presentation/vfx/tex/ (deterministic; no downloaded or third-party material).
All maps are linear data. Channel contracts are documented per function and in docs/VFX.md.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tex")


# ---------------------------------------------------------------------------------- helpers
def save(name, *ch):
    a = np.stack([np.clip(c, 0, 1) for c in ch], -1)
    Image.fromarray((a * 255 + 0.5).astype(np.uint8), "RGBA" if len(ch) == 4 else "RGB").save(
        os.path.join(OUT, name + ".png"), optimize=True)
    print("wrote", name, a.shape)


def norm(a, lo=0.0, hi=100.0):
    p, q = np.percentile(a, [lo, hi]) if (lo or hi != 100.0) else (a.min(), a.max())
    return np.clip((a - p) / max(q - p, 1e-9), 0, 1)


def equalise(a):
    r = np.empty(a.size)
    r[np.argsort(a, axis=None)] = np.linspace(0, 1, a.size)
    return r.reshape(a.shape)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def fft_noise(n, seed, beta=2.0, fmin=1.0, fmax=1e9, aniso=(1.0, 1.0)):
    """Tileable 1/f^(beta/2) noise, 0..1."""
    rng = np.random.default_rng(seed)
    fx = np.fft.fftfreq(n)[None, :] * n * aniso[0]
    fy = np.fft.fftfreq(n)[:, None] * n * aniso[1]
    f = np.sqrt(fx * fx + fy * fy)
    amp = np.where((f >= fmin) & (f <= fmax), 1.0 / np.maximum(f, 1e-6) ** (beta * 0.5), 0.0)
    ph = rng.uniform(0, 2 * np.pi, (n, n))
    a = np.fft.ifft2(amp * np.exp(1j * ph)).real
    return norm(a, 0.2, 99.8)


def worley(n, cells, seed, jitter=0.9, warp=None, aniso=(1.0, 1.0)):
    """Tileable Voronoi. Returns (distance to nearest border in cell units, cell id 0..1, F1)."""
    rng = np.random.default_rng(seed)
    cx, cy = int(round(cells * aniso[0])), int(round(cells * aniso[1]))
    gx, gy = np.meshgrid(np.arange(cx), np.arange(cy))
    px = (gx + 0.5 + (rng.random((cy, cx)) - 0.5) * jitter) / cx
    py = (gy + 0.5 + (rng.random((cy, cx)) - 0.5) * jitter) / cy
    ids = rng.random((cy, cx))
    pts = np.stack([px.ravel(), py.ravel()], -1)
    y, x = np.meshgrid((np.arange(n) + 0.5) / n, (np.arange(n) + 0.5) / n, indexing="ij")
    if warp is not None:
        x = x + warp[0]
        y = y + warp[1]
    from scipy.spatial import cKDTree
    sc = np.array([cx, cy], float)
    allp = np.concatenate([pts + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)]) * sc
    allid = np.tile(ids.ravel(), 9)
    q = np.stack([(x % 1.0).ravel(), (y % 1.0).ravel()], -1) * sc
    d, idx = cKDTree(allp).query(q, k=4)
    p0 = allp[idx[:, 0]]
    bd = np.full(len(q), 1e9)
    for k in range(1, 4):   # exact distance to the bisector planes
        pk = allp[idx[:, k]]
        m = (p0 + pk) * 0.5
        nrm = pk - p0
        nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
        bd = np.minimum(bd, np.sum((m - q) * nrm, 1))
    return bd.reshape(n, n), allid[idx[:, 0]].reshape(n, n), d[:, 0].reshape(n, n)


def normal_xy(h, strength):
    """Tangent-space normal (x right, y up in texture v-down space flipped) from a tileable height."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    l = np.sqrt(dx * dx + dy * dy + 1)
    return -dx / l * 0.5 + 0.5, -dy / l * 0.5 + 0.5


# ---------------------------------------------------------------------------------- lava crust
def lava_crust():
    """R = crust relief, G = cover order (0 skins over first .. 1 stays molten longest, equalised so a
    threshold c leaves a fraction 1-c molten), B = per-plate tone, A = molten skin streaks (flow along +x)."""
    n = 512
    w1 = [(fft_noise(n, 1 + i, 3.0, 1, 12) - 0.5) * 0.10 for i in range(2)]
    w2 = [(fft_noise(n, 5 + i, 2.6, 3, 40) - 0.5) * 0.035 for i in range(2)]
    d1, id1, _ = worley(n, 4, 11, 0.95, [w1[0] + w2[0], w1[1] + w2[1]], (0.8, 1.25))
    d2, id2, _ = worley(n, 9, 12, 0.95, [w1[0] + w2[1], w1[1] - w2[0]], (0.8, 1.2))
    d3, id3, _ = worley(n, 22, 13, 0.95, [w1[0] - w2[0] * 0.7, w1[1] + w2[1] * 0.7])
    patch = fft_noise(n, 21, 3.0, 1, 6)
    # wide main rifts whose width varies along their length, thinner secondary cracks, crazing
    v1 = 0.6 + 0.9 * fft_noise(n, 22, 2.4, 2, 16)
    v2 = 0.4 + 1.1 * fft_noise(n, 23, 2.4, 3, 24)
    f1 = np.exp(-(np.maximum(d1, 0) / (0.115 * v1)) ** 0.9)
    f2 = np.exp(-(np.maximum(d2, 0) / (0.12 * v2)) ** 0.95) * (0.45 + 0.42 * smooth(0.25, 0.8, id1))
    f3 = np.exp(-(np.maximum(d3, 0) / 0.16) ** 1.0) * (0.10 + 0.42 * smooth(0.55, 0.95, id2))
    order = np.maximum(np.maximum(f1, f2), f3) + 0.10 * patch + 0.035 * fft_noise(n, 24, 1.8, 8, 128)
    order = equalise(ndi.gaussian_filter(order, 0.7, mode="wrap"))
    # relief: solid slabs with a raised, rolled lip along every rift, tilted a little against each other, clinkery grain on
    # top. Nothing directional: long folds read as wood grain once the rock is cold.
    y, x = np.meshgrid(np.arange(n) / n, np.arange(n) / n, indexing="ij")
    lip = np.exp(-((d1 - 0.15) / 0.07) ** 2) * 0.16 + np.exp(-((d2 - 0.17) / 0.08) ** 2) * 0.11
    knob = np.maximum(fft_noise(n, 31, 2.0, 8, 60) - 0.45, 0) ** 0.8
    rough = fft_noise(n, 32, 1.5, 10, 230)
    slab = smooth(0.0, 0.11, d1) * 0.36 + smooth(0.0, 0.13, d2) * 0.24 + smooth(0, 0.22, d3) * 0.10
    h = slab + lip + (id2 - 0.5) * 0.20 + (id1 - 0.5) * 0.12 + knob * 0.16 + rough * 0.15
    tone = 0.55 * id2 + 0.45 * fft_noise(n, 33, 2.0, 2, 60)
    sw = (fft_noise(n, 41, 3.0, 1, 8) - 0.5)
    streak = fft_noise(n, 42, 2.2, 2, 90, (0.35, 1.7))
    streak = ndi.map_coordinates(streak, [(y * n + sw * 60) % n, (x * n + sw * 30) % n], order=1, mode="grid-wrap")
    save("lava_crust", norm(h, 0.5, 99.5), order, tone, norm(streak, 1, 99))


# ---------------------------------------------------------------------------------- rock detail
def rock_detail():
    """RG = tangent normal xy, B = cavity-aware height, A = grain. Tileable."""
    n = 512
    w = [(fft_noise(n, 101 + i, 2.8, 2, 30) - 0.5) * 0.06 for i in range(2)]
    d, cid, _ = worley(n, 9, 111, 0.95, w)
    d2, cid2, _ = worley(n, 26, 112, 0.95, w)
    chips = smooth(0.0, 0.28, d) * 0.30 + (cid - 0.5) * 0.28 + smooth(0, 0.3, d2) * 0.08 * smooth(0.5, 0.9, cid)
    pits = smooth(0.70, 0.86, fft_noise(n, 113, 1.4, 14, 120))
    h = 0.42 * fft_noise(n, 114, 2.1, 2, 256) + chips + 0.13 * fft_noise(n, 115, 1.0, 20, 256) - 0.16 * pits
    h = norm(h, 0.3, 99.7)
    nx, ny = normal_xy(h, 13.0)
    grain = norm(0.5 * fft_noise(n, 116, 0.6, 20, 256) + 0.5 * fft_noise(n, 117, 2.2, 2, 40) - 0.35 * pits, 0.5, 99.5)
    save("rock_detail", nx, ny, h, grain)


# ---------------------------------------------------------------------------------- water
def water_flow():
    """RG = ripple normal, B = foam web, A = caustic lines. Tileable, slightly stretched along x."""
    n = 256
    h = 0.6 * fft_noise(n, 201, 3.2, 1, 18, (0.7, 1.2)) + 0.4 * fft_noise(n, 202, 2.6, 5, 50, (0.7, 1.25))
    nx, ny = normal_xy(norm(h), 20.0)
    w = [(fft_noise(n, 205 + i, 2.6, 2, 14) - 0.5) * 0.14 for i in range(2)]
    d, _, _ = worley(n, 8, 211, 0.95, w)
    d2, _, _ = worley(n, 19, 212, 0.95, w)
    foam = np.maximum(1 - smooth(0.0, 0.16, d), 0.75 * (1 - smooth(0.0, 0.2, d2))) * (0.45 + 0.75 * fft_noise(n, 213, 2, 2, 30))
    c1, _, _ = worley(n, 6, 214, 0.95, [w[1] * 1.6, w[0] * 1.6])
    ca = np.exp(-(c1 / 0.06)) + 0.5 * np.exp(-(d / 0.08))
    save("water_flow", nx, ny, norm(foam, 1, 99), norm(ndi.gaussian_filter(ca, 0.7, mode="wrap"), 1, 99.5))


def ice_detail():
    """R = internal fracture veils, G = frost crystals, B = clouding, A = hairline cracks. Tileable."""
    n = 512
    y, x = np.meshgrid(np.arange(n) / n, np.arange(n) / n, indexing="ij")
    rng = np.random.default_rng(300)
    w = [(fft_noise(n, 301 + i, 2.8, 1, 10) - 0.5) * 0.10 for i in range(2)]
    veil = np.zeros((n, n))
    d, i1, _ = worley(n, 5, 311, 1.0, w, (1.5, 0.7))
    d2, i2, _ = worley(n, 11, 312, 1.0, w)
    side = smooth(0.0, 0.35, d)
    veil = (1 - side) ** 2.2 * (0.35 + 0.65 * i1) + 0.55 * (1 - smooth(0.0, 0.3, d2)) ** 3 * smooth(0.4, 0.8, i2)
    veil *= 0.55 + 0.75 * fft_noise(n, 313, 2.0, 2, 80)
    hair = np.exp(-d / 0.012) + 0.7 * np.exp(-d2 / 0.02) * smooth(0.3, 0.7, i2)
    # frost: needle crystals = thin elongated cells of random brightness at three orientations
    frost = 0.45 * fft_noise(n, 322, 1.6, 6, 256)
    for k, an in enumerate([(2.6, 0.45), (0.45, 2.6), (1.3, 1.3)]):
        dn, i_n, _ = worley(n, 34, 324 + k, 1.0, [w[0] * 2.2, w[1] * 2.2], an)
        frost = np.maximum(frost, (0.25 + 0.75 * i_n ** 2) * (1 - smooth(0.0, 0.42, np.abs(dn - 0.12))) * (0.7 + 0.5 * fft_noise(n, 328 + k, 2.0, 2, 30)))
    cloud = fft_noise(n, 323, 2.8, 1, 40)
    save("ice_detail", norm(veil, 1, 99.7), norm(frost, 2, 99), cloud, norm(hair, 1, 99.5))


# ---------------------------------------------------------------------------------- puffs (volumetric)
def puff_atlas():
    """2 x 2 atlas of raymarched smoke/dust/steam volumes. R/G/B = light received from right / left / top
    (self-shadowed), A = opacity. Lets one billboard be lit by the real sun direction."""
    m, tile = 112, 256
    big = [np.zeros((tile * 2, tile * 2)) for _ in range(4)]
    ax = (np.arange(m) + 0.5) / m * 2 - 1
    Z, Y, X = np.meshgrid(ax, ax, ax, indexing="ij")
    for v in range(4):
        rng = np.random.default_rng(400 + v)

        def n3(seed, beta, fmin, fmax):
            r = np.random.default_rng(seed)
            f = np.fft.fftfreq(m) * m
            F = np.sqrt(f[:, None, None] ** 2 + f[None, :, None] ** 2 + f[None, None, :] ** 2)
            amp = np.where((F >= fmin) & (F <= fmax), 1 / np.maximum(F, 1e-6) ** (beta * 0.5 + 0.5), 0)
            return norm(np.fft.ifftn(amp * np.exp(1j * r.uniform(0, 6.283, F.shape))).real, 0.5, 99.5)

        dens = np.full((m, m, m), 9.0)
        for k in range(11):   # cluster of lobes = cauliflower silhouette
            c = rng.normal(0, 0.27, 3)
            if k == 0:
                c[:] = 0
            r = rng.uniform(0.24, 0.42) if k else 0.5
            dens = np.minimum(dens, np.sqrt((X - c[0]) ** 2 + (Y - c[1]) ** 2 + (Z - c[2]) ** 2) / r)
        big_n, fine = n3(410 + v, 2.6, 2, 14), n3(420 + v, 2.0, 7, 48)
        s = 1.0 - dens + (big_n - 0.5) * 0.85 + (fine - 0.5) * 0.55
        edge = smooth(0.96, 0.62, np.sqrt(X * X + Y * Y + Z * Z))
        rho = np.clip(s * 1.5, 0, 1) ** 1.2 * edge
        k_abs = 7.5 * 2 / m
        tr = np.exp(-np.cumsum(rho, 0) * k_abs)
        tr0 = np.concatenate([np.ones((1, m, m)), tr[:-1]])
        wgt = tr0 * (1 - np.exp(-rho * k_abs))
        alpha = wgt.sum(0)
        ks = k_abs * 0.8

        def shade(a, axis, rev):
            q = np.flip(rho, axis) if rev else rho
            t = np.exp(-(np.cumsum(q, axis) - q * 0.5) * ks)
            t = np.flip(t, axis) if rev else t
            return (t * wgt).sum(0) / np.maximum(alpha, 1e-4)

        maps = [shade(rho, 2, True), shade(rho, 2, False), shade(rho, 1, False), alpha]
        oy, ox = (v // 2) * tile, (v % 2) * tile
        for i, a in enumerate(maps):
            b = np.clip(ndi.zoom(a, tile / m, order=3), 0, 1)
            if i < 3:
                b = np.clip(b * 1.05, 0, 1)
            big[i][oy:oy + tile, ox:ox + tile] = b
    # bleed light into empty texels so filtering never pulls in black
    mask = big[3] > 0.02
    idx = ndi.distance_transform_edt(~mask, return_distances=False, return_indices=True)
    for i in range(3):
        big[i] = big[i][idx[0], idx[1]]
    save("puff", *big)


# ---------------------------------------------------------------------------------- flame flipbook
def flame_book():
    """8 x 8 flipbook of a 2D buoyant fluid simulation (a fuel puff that ignites, rolls and burns out).
    R = heat, G = density (flame + soot opacity), B/A = same for a second, mirrored-seed simulation."""
    n, frames, tile = 192, 64, 128
    chans = []
    for v in range(2):
        rng = np.random.default_rng(500 + v)
        yy, xx = np.meshgrid(np.arange(n), np.arange(n), indexing="ij")
        u = np.zeros((n, n)); w = np.zeros((n, n)); T = np.zeros((n, n)); D = np.zeros((n, n)); F = np.zeros((n, n))
        kx = np.fft.fftfreq(n)[None, :]; ky = np.fft.fftfreq(n)[:, None]
        k2 = kx * kx + ky * ky; k2[0, 0] = 1
        turb = [fft_noise(n, 510 + v * 10 + i, 2.6, 3, 24) - 0.5 for i in range(2)]
        for k in range(9):
            cx, cy = n * 0.5 + rng.normal(0, 13), n * 0.5 + rng.normal(0, 13)
            F += np.exp(-((xx - cx) ** 2 + (yy - cy) ** 2) / (2 * rng.uniform(7, 14) ** 2))
        F = np.clip(F, 0, 1.4) * (0.6 + 0.8 * fft_noise(n, 540 + v, 2.0, 4, 40))
        hs, ds = [], []
        sub = 6
        for step in range(frames * sub):
            t = step / (frames * sub)
            burn = np.minimum(F, 0.011 * (F > 0.02) * (0.4 + F))
            F -= burn; T += burn * 7.5; D += burn * 6.0
            curl = np.gradient(w, axis=1) - np.gradient(u, axis=0)
            gy, gx = np.gradient(np.abs(curl))
            l = np.sqrt(gx * gx + gy * gy) + 1e-5
            u += 0.42 * gy / l * curl; w += -0.42 * gx / l * curl
            w -= 0.034 * T - 0.002 * D
            u += turb[0] * 0.045 * T; w += turb[1] * 0.045 * T
            div_boost = burn * 1.6   # expansion of the ignited gas
            U, W = np.fft.fft2(u), np.fft.fft2(w)
            dv = 1j * 2 * np.pi * (kx * U + ky * W) - np.fft.fft2(div_boost)
            U += 1j * kx * dv / (2 * np.pi * k2); W += 1j * ky * dv / (2 * np.pi * k2)
            u, w = np.fft.ifft2(U).real * 0.992, np.fft.ifft2(W).real * 0.992
            m = np.maximum(T, 0) + 0.3 * D + 1e-6   # follow the puff: advect in the frame of the hot gas
            co = [yy - (w - (w * m).sum() / m.sum()), xx - (u - (u * m).sum() / m.sum())]
            u, w, T, D, F = [ndi.map_coordinates(q, co, order=1, mode="constant") for q in (u, w, T, D, F)]
            T = np.maximum(T - 0.0016 - 0.0075 * T, 0); D *= 0.9965
            if step % sub == sub - 1:
                hs.append(T.copy()); ds.append(D.copy())
        hs, ds = np.array(hs), np.array(ds)
        hs /= np.percentile(hs[hs > 0.05], 97); ds /= np.percentile(ds[ds > 0.05], 90)
        rr = np.sqrt(((xx / n - 0.5) / 0.47) ** 2 + ((yy / n - 0.5) / 0.47) ** 2)
        win = smooth(1.0, 0.8, rr)
        for arr in (hs, ds):
            book = np.zeros((tile * 8, tile * 8))
            for f in range(frames):
                im = np.clip(ndi.zoom(np.clip(arr[f], 0, 1.2) * win, tile / n, order=1), 0, 1)
                book[(f // 8) * tile:(f // 8 + 1) * tile, (f % 8) * tile:(f % 8 + 1) * tile] = im
            chans.append(book)
    save("flame_book", *chans)


# ---------------------------------------------------------------------------------- ground marks
MARKS = ["crack_a", "crack_b", "crater_a", "crater_b", "scorch_a", "scorch_b", "wet_a", "wet_b",
         "frost_a", "frost_b", "dust_a", "dust_b", "web_a", "web_b", "splat_a", "splat_b"]


def _radial_cracks(n, seed, arms, reach, width, rough=0.35, branch=True):
    """Distance-field drawing of fracture lines that wander outward from the impact point."""
    rng = np.random.default_rng(seed)
    img = np.zeros((n, n))
    y, x = np.meshgrid((np.arange(n) + 0.5) / n * 2 - 1, (np.arange(n) + 0.5) / n * 2 - 1, indexing="ij")

    def line(p, a, length, w0, depth):
        nonlocal img
        steps = max(3, int(length / 0.075))
        for s in range(steps):
            a += rng.normal(0, rough)
            q = p + np.array([np.cos(a), np.sin(a)]) * (length / steps)
            k = s / steps
            w = w0 * (1 - k) ** 0.8 + 0.0015
            d = q - p
            t = np.clip(((x - p[0]) * d[0] + (y - p[1]) * d[1]) / (d @ d), 0, 1)
            dist = np.hypot(x - p[0] - d[0] * t, y - p[1] - d[1] * t)
            img = np.maximum(img, np.exp(-(dist / w) ** 2))
            if branch and depth < 2 and rng.random() < 0.30:
                line(q, a + rng.choice([-1, 1]) * rng.uniform(0.5, 1.1), length * (1 - k) * 0.55, w * 0.75, depth + 1)
            p = q
    for i in range(arms):
        a = (i + rng.uniform(-0.3, 0.3)) / arms * 2 * np.pi
        line(np.array([np.cos(a), np.sin(a)]) * rng.uniform(0, 0.08), a, reach * rng.uniform(0.6, 1.0), width, 0)
    return img, x, y


def _fractures(n, seed, arms, r0, reach, width):
    """Cracks in dry stone: a few straight runs with sharp kinks, widest at the impact (`width`, half width in tile units) and running
    out to nothing; one short splinter per arm at most. Returns 0..1, 1 = in the crack."""
    rng = np.random.default_rng(seed)
    img = np.zeros((n, n))
    y, x = np.meshgrid((np.arange(n) + 0.5) / n * 2 - 1, (np.arange(n) + 0.5) / n * 2 - 1, indexing="ij")
    px = 2.0 / n

    def run(p, a, length, w0, forks):
        nonlocal img
        done, first = 0.0, True
        while done < length:
            step = min(rng.uniform(0.10, 0.24), length - done)
            if not first:
                a += rng.choice([-1, 1]) * rng.uniform(0.12, 0.62)
            first = False
            q = p + np.array([np.cos(a), np.sin(a)]) * step
            d = q - p
            t = np.clip(((x - p[0]) * d[0] + (y - p[1]) * d[1]) / max(d @ d, 1e-9), 0, 1)
            dist = np.hypot(x - p[0] - d[0] * t, y - p[1] - d[1] * t)
            w = w0 * (1 - (done + t * step) / length) ** 0.75
            img = np.maximum(img, np.clip((w - dist) / px + 0.5, 0, 1) * smooth(0.0, 0.6 * px, w))
            if forks and 0.15 < done / length < 0.7 and rng.random() < 0.6:
                forks -= 1
                run(q, a + rng.choice([-1, 1]) * rng.uniform(0.6, 1.0), length * rng.uniform(0.22, 0.4), w0 * 0.55, 0)
            p, done = q, done + step
    for i in range(arms):
        a = (i + rng.uniform(-0.28, 0.28)) / arms * 2 * np.pi
        run(np.array([np.cos(a), np.sin(a)]) * r0, a, (reach - r0) * rng.uniform(0.35, 1.0), width * rng.uniform(0.6, 1.0), 1)
    return img


def _shards(n, seed, count, r_in, r_out):
    """Ring of angular slab pieces around a bowl. Returns (distance to the nearest gap, piece id, distance inside the broken outline,
    0..1 way from the bowl to the outline)."""
    rng = np.random.default_rng(seed)
    y, x = np.meshgrid((np.arange(n) + 0.5) / n * 2 - 1, (np.arange(n) + 0.5) / n * 2 - 1, indexing="ij")
    # outline: an irregular polygon of straight breaks
    edge = np.full((n, n), 1e9)
    k = count + 1
    for i in range(k):
        a = (i + rng.uniform(-0.3, 0.3)) / k * 2 * np.pi
        edge = np.minimum(edge, r_out * rng.uniform(0.70, 1.10) - (x * np.cos(a) + y * np.sin(a)))
    a0 = rng.uniform(0, 6.283)
    pts = []
    for i in range(count):
        a, q = a0 + (i + rng.uniform(-0.40, 0.40)) / count * 2 * np.pi, (r_in + r_out) * 0.5 * rng.uniform(0.70, 1.25)
        pts.append((np.cos(a) * q, np.sin(a) * q))
    pts = np.array(pts)
    d = np.stack([np.hypot(x - q[0], y - q[1]) for q in pts])
    order = np.argsort(d, 0)
    i0, i1 = order[0], order[1]
    gap = np.abs((d[0] * 0 + np.take_along_axis(d, order[1:2], 0)[0] ** 2 - np.take_along_axis(d, order[0:1], 0)[0] ** 2)
                 / (2 * np.hypot(pts[i1, 0] - pts[i0, 0], pts[i1, 1] - pts[i0, 1])))
    return gap, i0, edge, pts, x, y


def marks():
    """4 x 4 atlas. R = coverage, G = aux (depth / glow / sheen), BA = normal xy."""
    t = 256
    big = [np.zeros((t * 4, t * 4)) for _ in range(4)]
    big[2][:] = 0.5; big[3][:] = 0.5
    for i, name in enumerate(MARKS):
        kind, var = name.split("_"); v = 0 if var == "a" else 1
        y, x = np.meshgrid((np.arange(t) + 0.5) / t * 2 - 1, (np.arange(t) + 0.5) / t * 2 - 1, indexing="ij")
        r = np.hypot(x, y); th = np.arctan2(y, x)
        lo, mid, hi = fft_noise(t, 600 + i, 3.0, 1, 7), fft_noise(t, 640 + i, 2.2, 3, 40), fft_noise(t, 680 + i, 1.0, 12, 128)
        fade = smooth(0.98, 0.80, r)
        h = np.zeros((t, t)); st = 8.0
        if kind == "crack":
            # crushed stone where it struck, a few dry fractures running out of it. G = 1 inside a fracture, 0 on crushed dust
            c = _fractures(t, 700 + v, 5, 0.04, 0.92, 0.021)
            c = np.maximum(c, 0.7 * _fractures(t, 720 + v, 3, 0.02, 0.50, 0.012))
            wc = [(fft_noise(t, 710 + v * 4 + k, 2.4, 3, 40) - 0.5) * 0.03 for k in range(2)]
            g, gi, _ = worley(t, 11, 716 + v, 0.95, wc)
            crush = smooth(0.30, 0.20, r + (mid - 0.5) * 0.40 + (gi - 0.5) * 0.22)
            c = np.maximum(c * smooth(0.05, 0.16, r), 0.6 * crush * smooth(0.10, 0.03, g))       # crushed to bits where it struck
            cov = np.maximum(c, crush * (0.25 + 0.55 * hi)) * fade
            aux = np.where(c > 0.02, 1.0, 0.0)
            aux = np.maximum(ndi.maximum_filter(aux, 3), 0.0) * smooth(0.0, 0.25, c + 0.2)
            sect = np.floor((th + np.pi) / (2 * np.pi) * 7 + lo * 1.2)
            tilt = np.sin(sect * 12.9) * 0.10 * smooth(0.55, 0.15, r)
            h = -0.9 * ndi.gaussian_filter(c, 0.6) + tilt * r - 0.25 * crush * mid
        elif kind == "crater":
            # paving broken into slab pieces that have tipped into a dark bowl of gravel. G = how dark (0 slab face, 1 open gap)
            r_in, r_out, cnt = 0.25, 0.68, 8 + v
            gap, pid, edge, pts, X, Y = _shards(t, 740 + v, cnt, r_in, r_out)
            rng = np.random.default_rng(745 + v)
            tone, lean, drop = rng.uniform(0.0, 0.34, cnt), rng.uniform(0.35, 1.5, cnt), rng.uniform(0.0, 0.16, cnt)
            ang = np.arctan2(pts[:, 1], pts[:, 0]) + rng.uniform(-0.75, 0.75, cnt)
            inner = r_in * (0.65 + 1.15 * rng.random(cnt) ** 1.5)[pid]            # each piece ends in its own straight break above the bowl
            along = X * np.cos(ang)[pid] + Y * np.sin(ang)[pid]
            piece = np.minimum(np.minimum(gap - 0.010, edge - 0.012), along - inner)
            on = smooth(0.0, 0.018, piece)
            # gravel: isotropic, three sizes
            w = [(fft_noise(t, 750 + v * 4 + k, 2.4, 3, 40) - 0.5) * 0.03 for k in range(2)]
            g1, i1, _ = worley(t, 9, 760 + v, 0.95, w)
            g2, i2, _ = worley(t, 20, 765 + v, 0.95, w)
            big_g = smooth(0.35, 0.6, i1)
            stone_h = np.where(big_g > 0.5, smooth(0.0, 0.17, g1), 0.5 * smooth(0.0, 0.17, g2))
            stone_t = np.where(big_g > 0.5, i1, i2)
            bowl = smooth(-0.01, 0.02, edge)
            depth = smooth(r_out, 0.05, r)
            dark = np.clip(0.42 + 0.34 * depth - 0.34 * (stone_t - 0.25) * stone_h + 0.24 * (1 - stone_h), 0, 1)
            face = tone[pid] + 0.20 * (1 - smooth(0.0, 0.05, piece)) + 0.12 * (mid - 0.5) + 0.10 * (hi - 0.5) + 0.25 * drop[pid]
            aux = np.clip(dark * (1 - on) + face * on, 0, 1)
            c = 0.6 * _fractures(t, 780 + v, 3, 0.52, 0.86, 0.016) * smooth(0.02, -0.02, edge)
            # crumbs thrown over the rim
            crumbs = smooth(0.62, 0.70, i2) * smooth(0.10, 0.20, g2) * smooth(0.90, 0.62, r + (mid - 0.5) * 0.3) * smooth(0.02, -0.03, edge)
            cov = np.clip(np.maximum(np.maximum(bowl, c), crumbs * 0.9), 0, 1) * fade
            aux = np.where(edge < 0, np.where(c > 0.05, 0.8, 0.25 + 0.4 * i2), aux)
            h_piece = (along - r_out) * lean[pid] * 0.9 - drop[pid] + 0.05 * mid + 0.03 * hi
            h_gravel = -0.62 - 0.30 * depth + 0.16 * stone_h
            h = np.where(edge < 0, 0.10 * crumbs - 0.5 * c, h_gravel * (1 - on) + h_piece * on)
            st = 11.0
        elif kind == "scorch":
            ray = fft_noise(t, 760 + v, 2.0, 2, 40)
            pol = ndi.map_coordinates(ray, [((th + np.pi) / (2 * np.pi) * t) % t, r * 26], order=1, mode="grid-wrap")
            rr = r + (lo - 0.5) * 0.35 + (pol - 0.5) * 0.42 * smooth(0.1, 0.6, r)
            # burnt patches break up into crumbs of soot toward the edge instead of blurring out
            crumb = fft_noise(t, 770 + v, 1.7, 5, 110)
            heart = smooth(0.95, 0.15, rr)
            cov = smooth(0.20, 0.50, heart * 0.95 + (crumb - 0.5) * 0.85) * (0.45 + 0.55 * heart) * (0.62 + 0.5 * mid) * fade
            aux = np.clip(smooth(0.62, 0.30, rr + (hi - 0.5) * 0.3) * smooth(0.35, 0.75, mid), 0, 1)
            h = 0.25 * hi + 0.2 * mid
        elif kind == "wet":
            blobs = (lo - 0.5) * 0.62
            rr = r + blobs + (mid - 0.5) * 0.10
            cov = smooth(0.66, 0.58, rr)
            rng = np.random.default_rng(780 + v)
            for _ in range(26):
                a, q = rng.uniform(0, 6.283), rng.uniform(0.5, 0.88)
                s = rng.uniform(0.012, 0.05)
                cov = np.maximum(cov, smooth(s, s * 0.7, np.hypot(x - np.cos(a) * q, y - np.sin(a) * q)))
            cov *= fade
            aux = smooth(0.70, 0.30, rr)
            h = ndi.gaussian_filter(cov, 5) * 0.5; st = 5.0
        elif kind == "frost":
            a = _radial_cracks(t, 800 + v, 15, 0.95, 0.012, 0.16)[0]
            rr = r + (lo - 0.5) * 0.35 + (mid - 0.5) * 0.25
            body = smooth(0.80, 0.25, rr)
            cov = np.clip(body * (0.35 + 0.55 * hi) + a * 0.8 * smooth(0.95, 0.6, rr), 0, 1) * fade
            aux = np.clip(a, 0, 1)
            h = 0.5 * a + 0.35 * hi * body
        elif kind == "dust":
            rr = r + (lo - 0.5) * 0.30
            ring = np.exp(-((rr - 0.52) / 0.20) ** 2)
            cov = np.clip(ring * (0.30 + 0.9 * mid) + 0.35 * smooth(0.5, 0.0, rr) * mid, 0, 1) * fade
            aux = hi
            h = 0.2 * mid + 0.12 * hi
        elif kind == "web":
            c = _radial_cracks(t, 820 + v, 6, 0.95, 0.010, 0.55)[0]
            c2 = _radial_cracks(t, 830 + v, 5, 0.8, 0.006, 0.7)[0]
            cov = np.clip(np.maximum(c, c2 * 0.7), 0, 1) * fade
            aux = np.clip(ndi.gaussian_filter(cov, 5) * 2.4, 0, 1) * fade
        else:   # splat: thick droplets thrown outward (molten or mud)
            rng = np.random.default_rng(850 + v)
            f = smooth(0.40, 0.22, r + (mid - 0.5) * 0.22)
            for _ in range(20):
                a, q = rng.uniform(0, 6.283), rng.uniform(0.30, 0.86) ** 1.0
                s, e = rng.uniform(0.02, 0.075) * (1.1 - q * 0.6), rng.uniform(1.0, 2.6)
                dx, dy = x - np.cos(a) * q, y - np.sin(a) * q
                al, ac = dx * np.cos(a) + dy * np.sin(a), -dx * np.sin(a) + dy * np.cos(a)
                f = np.maximum(f, smooth(1.15, 0.75, np.hypot(al / e, ac) / s))
            cov = f * fade
            h = np.sqrt(np.clip(ndi.gaussian_filter(cov, 2.2), 0, 1)) + 0.1 * hi
            aux = np.clip(ndi.gaussian_filter(cov, 4) * 1.2, 0, 1)
        nx, ny = normal_xy(ndi.gaussian_filter(h, 0.8), st)
        k = smooth(1.0, 0.9, r)
        oy, ox = (i // 4) * t, (i % 4) * t
        for c, a in enumerate([cov, aux, 0.5 + (nx - 0.5) * k, 0.5 + (ny - 0.5) * k]):
            big[c][oy:oy + t, ox:ox + t] = a
    save("marks", *big)


ALL = {f.__name__: f for f in (lava_crust, rock_detail, water_flow, ice_detail, puff_atlas, flame_book, marks)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for nm in (sys.argv[1:] or ALL):
        ALL[nm]()
