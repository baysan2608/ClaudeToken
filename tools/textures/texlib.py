"""Tileable procedural texture helpers (numpy/scipy): noise, stone layouts, height -> normal/AO, PNG + Godot .import output.

Every array is [row, col] with row 0 = top of the image; heights and distances are in metres so relief stays physical.
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from scipy.spatial import cKDTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX_DIR = os.path.join(ROOT, "game", "assets", "textures")


def rng(seed):
    return np.random.default_rng(seed)


def lerp(a, b, t):
    return a + (b - a) * t


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def norm01(a, lo=1.0, hi=99.0):
    a0, a1 = np.percentile(a, [lo, hi])
    return np.clip((a - a0) / max(a1 - a0, 1e-9), 0.0, 1.0)


def spectral(n, seed, beta=2.0, lo=1.0, hi=None, aniso=(1.0, 1.0)):
    """Periodic Gaussian noise with a 1/f^(beta/2) amplitude spectrum between lo and hi cycles per tile (0..1, mean .5).
    aniso stretches the spectrum: (x, y) frequency multipliers; (1, 8) gives streaks along y."""
    hi = hi or n / 2
    fy = np.fft.fftfreq(n)[:, None] * n * aniso[1]
    fx = np.fft.fftfreq(n)[None, :] * n * aniso[0]
    f = np.hypot(fx, fy)
    amp = np.where((f >= lo * 0.75) & (f <= hi), 1.0 / np.maximum(f, 1e-6) ** (beta / 2.0), 0.0)
    amp = amp * np.exp(-(f / hi) ** 4)
    ph = rng(seed).normal(size=(n, n)) + 1j * rng(seed + 1).normal(size=(n, n))
    a = np.fft.ifft2(ph * amp).real
    a = a / (a.std() + 1e-9)
    return np.clip(0.5 + a * 0.18, 0.0, 1.0)


def worley(n, cells, seed, k=2):
    """Periodic cellular noise: distances (in tile units) to the k nearest points, and the id of the nearest."""
    p = rng(seed).random((cells, 2))
    offs = np.array([(i, j) for i in (-1, 0, 1) for j in (-1, 0, 1)], float)
    pts = (p[None] + offs[:, None]).reshape(-1, 2)
    g = (np.arange(n) + 0.5) / n
    q = np.stack(np.meshgrid(g, g, indexing="ij"), -1).reshape(-1, 2)
    d, i = cKDTree(pts).query(q, k=k, workers=-1)
    return d.reshape(n, n, k), (i[..., 0] % cells).reshape(n, n)


def warp(a, dy, dx):
    n = a.shape[0]
    y, x = np.meshgrid(np.arange(n, dtype=float), np.arange(n, dtype=float), indexing="ij")
    return ndi.map_coordinates(a, [y + dy, x + dx], order=1, mode="grid-wrap")


def gauss(a, s):
    return ndi.gaussian_filter(a, s, mode="wrap")


def normal_from_height(h, metres):
    """Tangent-space normal (OpenGL +Y up, as Godot expects) from a height field in metres covering `metres` of surface."""
    n = h.shape[0]
    px = metres / n
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * px)
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * px)
    v = np.stack([-gx, gy, np.ones_like(h)], -1)
    v /= np.linalg.norm(v, axis=-1, keepdims=True)
    return v * 0.5 + 0.5


def ao_from_height(h, metres, radii=(0.006, 0.02, 0.06), strength=1.0):
    """Cheap multi-scale cavity occlusion: how far a texel lies below its blurred surroundings, relative to the radius."""
    n = h.shape[0]
    occ = np.zeros_like(h)
    for r in radii:
        s = r / metres * n
        occ += np.clip((gauss(h, s) - h) / r, 0.0, 1.0)
    return np.clip(1.0 - occ * strength, 0.0, 1.0)


def pack_rects(cells, sizes, seed):
    """Fill a cells x cells torus with random rectangles (w, h in cells). Returns the id map and rect list (x, y, w, h)."""
    r = rng(seed)
    occ = -np.ones((cells, cells), int)
    rects = []
    for y in range(cells):
        for x in range(cells):
            if occ[y, x] >= 0:
                continue
            opts = list(sizes)
            r.shuffle(opts)
            for w, h in opts + [(1, 1)]:
                ys = (y + np.arange(h)) % cells
                xs = (x + np.arange(w)) % cells
                if (occ[np.ix_(ys, xs)] < 0).all():
                    occ[np.ix_(ys, xs)] = len(rects)
                    rects.append((x, y, w, h))
                    break
    return occ, rects


def courses(rows, metres, wmin, wmax, seed):
    """Running courses: rows = list of heights (sum = metres). Returns rects in metres (x, y, w, h), wrapping in x."""
    r = rng(seed)
    out = []
    y = 0.0
    for h in rows:
        n = max(2, int(round(metres / r.uniform(wmin, wmax))))
        w = r.uniform(wmin, wmax, n)
        w *= metres / w.sum()
        x = r.uniform(0, metres)
        for k in range(n):
            out.append((x % metres, y, w[k], h))
            x += w[k]
        y += h
    return out


def rect_fields(n, metres, rects, seed, wobble=0.006, corner=(0.02, 0.05)):
    """For wrapping rects in metres: per-texel stone id, inside distance to the stone edge (m), local uv (-1..1)."""
    px = metres / n
    w1 = (spectral(n, seed + 1, 2.0, 3, 40) - 0.5) * 2 * wobble * 2
    w2 = (spectral(n, seed + 2, 2.0, 3, 40) - 0.5) * 2 * wobble * 2
    g = (np.arange(n) + 0.5) * px
    Y, X = np.meshgrid(g, g, indexing="ij")
    X = X + w1
    Y = Y + w2
    best = np.full((n, n), -1.0)
    ids = np.zeros((n, n), int)
    U = np.zeros((n, n))
    V = np.zeros((n, n))
    r = rng(seed + 3)
    for i, (x, y, w, h) in enumerate(rects):
        rad = r.uniform(*corner)
        cx, cy = x + w / 2, y + h / 2
        ang = r.normal(0, 0.006)
        # only touch the texels near this stone
        ix = (np.arange(int((x - 0.05) / px), int((x + w + 0.05) / px) + 1)) % n
        iy = (np.arange(int((y - 0.05) / px), int((y + h + 0.05) / px) + 1)) % n
        sub = np.ix_(iy, ix)
        dx = (X[sub] - cx + metres * 1.5) % metres - metres / 2
        dy = (Y[sub] - cy + metres * 1.5) % metres - metres / 2
        rx = dx + dy * ang
        ry = dy - dx * ang
        qx = np.abs(rx) - w / 2 + rad
        qy = np.abs(ry) - h / 2 + rad
        d = -(np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - rad)
        m = d > best[sub]
        b = best[sub]; b[m] = d[m]; best[sub] = b
        t = ids[sub]; t[m] = i; ids[sub] = t
        t = U[sub]; t[m] = (rx / (w / 2))[m]; U[sub] = t
        t = V[sub]; t[m] = (ry / (h / 2))[m]; V[sub] = t
    return ids, np.maximum(best, 0.0), U, V


def srgb(hexs):
    hexs = hexs.lstrip("#")
    return np.array([int(hexs[i:i + 2], 16) for i in (0, 2, 4)], float) / 255.0


def to_lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def down(a, out):
    k = a.shape[0] // out
    if k <= 1:
        return a
    kx = a.shape[1] // k
    return a[:out * k, :kx * k].reshape(out, k, kx, k, *a.shape[2:]).mean((1, 3))


IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="{src}"

[params]

compress/mode={mode}
compress/high_quality={hq}
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map={nrm}
compress/channel_pack=0
mipmaps/generate={mips}
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border={fix}
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def save(name, a, normal=False, hq=False, mips=True, sub="", vram=True, cutout=True):
    """Write a PNG (values 0..1, already display-encoded for albedo) and its Godot import settings if they do not exist.
    cutout=False: a fourth channel is data, not transparency, so the importer must not bleed colour into it."""
    d = os.path.join(TEX_DIR, sub)
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, name + ".png")
    img = np.clip(a * 255.0 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(img).save(p, optimize=True)
    imp = p + ".import"
    if not os.path.exists(imp):
        src = "res://" + os.path.relpath(p, os.path.join(ROOT, "game")).replace(os.sep, "/")
        b = lambda v: "true" if v else "false"
        with open(imp, "w") as f:
            f.write(IMPORT.format(src=src, mode=2 if vram else 0, hq=b(hq), nrm=1 if normal else 2, mips=b(mips),
                                  fix=b(cutout and img.ndim == 3 and img.shape[2] == 4)))
    print("  %-28s %4dx%-4d %5.0f KB" % (os.path.basename(p), img.shape[1], img.shape[0], os.path.getsize(p) / 1024))


def save_set(name, albedo_lin, height, ao, rough, blue, metres, out=1024):
    """Two textures per surface, so a full material costs two reads:
    <name>_color  RGB albedo, A cavity occlusion (1 on the open face, 0 deep in a joint)
    <name>_detail R, G tangent normal x and y (OpenGL, 0.5 = flat), B roughness, A per-stone id (stone) or metallic (metal)."""
    save(name + "_color", np.concatenate([to_srgb(down(albedo_lin, out)), down(ao, out)[..., None]], -1), hq=True, cutout=False)
    nv = normal_from_height(height, metres) * 2 - 1
    nv = down(nv, out)
    nv /= np.linalg.norm(nv, axis=-1, keepdims=True)
    # the id / metal channel must not be averaged across stones
    k = height.shape[0] // out
    save(name + "_detail", np.concatenate([nv[..., :2] * 0.5 + 0.5, down(rough, out)[..., None], blue[k // 2::k, k // 2::k][..., None]], -1), hq=True, cutout=False)
