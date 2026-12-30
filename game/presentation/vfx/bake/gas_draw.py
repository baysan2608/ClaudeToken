"""Looks at simulated gas the way a camera does (light given off, light swallowed, along every ray) and packs the moments into a book."""
import hashlib
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

GLOW = 5.0      # how steeply light grows with heat: hot folds win over cool ones on the same ray, as in real fire


def rays(vol, axis_angle, us, h, at, depth=None):
    """vol [z, y, x] cut along rays that make `axis_angle` degrees with +x (90 = seen from the side, 0 = from behind the thrower, looking along x).
    Returns [z, ray step, u], front to back; u = metres to the right in the picture, measured from the origin."""
    th = np.radians(axis_angle); ry = np.array([np.sin(th), -np.cos(th)])     # (x, y) of the picture's right hand
    rd = np.array([np.cos(th), np.sin(th)])                                    # (x, y) of the way the eye looks
    nz, ny, nx = vol.shape[:3]
    cx = np.array([at[0], at[0] + nx * h]); cy = np.array([at[1], at[1] + ny * h])
    t = [rd[0] * x + rd[1] * y for x in cx for y in cy]; ds = h * 1.0
    ts = np.arange(min(t), max(t), ds)
    fx = (us[None, :] * ry[0] + ts[:, None] * rd[0] - at[0]) / h; fy = (us[None, :] * ry[1] + ts[:, None] * rd[1] - at[1]) / h
    keep = ((fx > 0) & (fx < nx - 1) & (fy > 0) & (fy < ny - 1)).any(1); fx, fy, ts = fx[keep], fy[keep], ts[keep]
    ok = (fx > 0) & (fx < nx - 1) & (fy > 0) & (fy < ny - 1)
    ix = np.clip(fx.astype(int), 0, nx - 2); iy = np.clip(fy.astype(int), 0, ny - 2); wx = (fx - ix).astype(np.float32); wy = (fy - iy).astype(np.float32)
    i = iy * nx + ix
    def cut(a):
        f = a.reshape(nz, -1).astype(np.float32)
        return ((f[:, i] * (1 - wx) + f[:, i + 1] * wx) * (1 - wy) + (f[:, i + nx] * (1 - wx) + f[:, i + nx + 1] * wx) * wy) * ok
    return cut, ds, ry


def columns(vol_z, zs, h, z0):
    """rows of the picture (zs from top to bottom) out of the first axis"""
    f = (zs - z0) / h; n = vol_z.shape[0]; ok = (f > 0) & (f < n - 1); i = np.clip(f.astype(int), 0, n - 2); w = (f - i).astype(np.float32)
    w = w.reshape((-1,) + (1,) * (vol_z.ndim - 1)); o = ok.reshape(w.shape)
    return (vol_z[i] * (1 - w) + vol_z[i + 1] * w) * o


def _soft(a, sig): return gaussian_filter(a.astype(np.float32), sig) if sig else a.astype(np.float32)


def fire(m, h, at, angle, box, size, up=2, flame=18.0, soot=7.0, cold=0.26, gain=2.2, thin=.03):
    """One cell: heat, cover, how much of it shines (the rest is soot), motion (in cells per moment); all but cover times cover. box = u0, u1, z0, z1 in metres; size = pixels wide, high."""
    W, H = size[0] * up, size[1] * up; u0, u1, z0, z1 = box
    us = u0 + (np.arange(W) + .5) / W * (u1 - u0); zs = z1 - (np.arange(H) + .5) / H * (z1 - z0)
    cut, ds, ry = rays(m['T'], angle, us, h, at)
    c = lambda a, sig=0: columns(cut(_soft(a, sig)), zs, h, at[2])          # the solver leaves a faint weave one cell wide: .6 cells of blur take it out
    t = 1.06 * (1 - np.exp(-gain * c(m['T'], .6))); s = np.clip(c(m['S'], .6) - thin, 0, 1.2)
    f = flame * np.clip((t - cold) / .45, 0, 1) ** 1.3; k = (f + soot * s) * ds; f = f * ds / np.maximum(k, 1e-6)
    A = 1 - np.exp(-k); tr = np.cumprod(np.concatenate([np.ones_like(A[:, :1]), 1 - A[:, :-1]], 1), 1); w = tr * A
    al = w.sum(1); safe = np.maximum(al, 1e-4)
    heat = np.log1p((w * (np.exp(GLOW * t) - 1)).sum(1) / safe) / GLOW
    v = m['V']; ww = w * (0.05 + t); sw = np.maximum(ww.sum(1), 1e-5)
    mu = (ww * (c(v[..., 0]) * ry[0] + c(v[..., 1]) * ry[1])).sum(1) / sw * m['dt'] / (u1 - u0); mv = -(ww * c(v[..., 2])).sum(1) / sw * m['dt'] / (z1 - z0)
    return np.stack([heat * al, al, (w * f).sum(1), mu * al, mv * al], -1).reshape(size[1], up, size[0], up, 5).mean((1, 3)).astype(np.float32)


def plain(im):
    """The other channels were summed with the cover as weight, so that shrinking a cell keeps them right; this takes the weight out again."""
    im = im.copy(); a = np.maximum(im[..., 1:2], 1e-4); im[..., [0, 2, 3, 4]] /= a; return im


def grade(im, top, contrast=.9, sig=5.0, peak=None):
    """A ray adds folds up and washes them out. This gives them back: heat is stretched so that its hottest part reaches `top`, and local differences grow."""
    im = im.copy(); h, a = im[..., 0], im[..., 1]
    if peak is None: peak = hottest(im)
    h = h * (top / max(peak, .05))
    lift = .58 * top * im[..., 2] * (1 - np.clip((a - .30) / .60, 0, 1)); h = np.maximum(h, lift)          # a thin edge that burns is orange and clear, not a dark line
    near = gaussian_filter(h * a, sig) / np.maximum(gaussian_filter(a, sig), .02)
    d = (h - near) * contrast * np.clip(a * 1.5, 0, 1)
    h = h + np.where(d < 0, .55 * d, d); im[..., 0] = np.clip(np.where(h > .86, .86 + .14 * (1 - np.exp((.86 - h) / .22)), h), 0, 1); return im


def hottest(im):
    h, a = im[..., 0].ravel(), im[..., 1].ravel(); o = np.argsort(h); c = np.cumsum(a[o]); return float(h[o][np.searchsorted(c, .965 * c[-1])]) if c[-1] > 1 else 1.0


def steam(m, h, at, angle, box, size, up=2, thick=9.0, thin=.012, shade=5.0):
    """One cell: opacity, light from the right, light from above, light from the left (each 0 to 1, times opacity), and the motion apart."""
    W, H = size[0] * up, size[1] * up; u0, u1, z0, z1 = box
    us = u0 + (np.arange(W) + .5) / W * (u1 - u0); zs = z1 - (np.arange(H) + .5) / H * (z1 - z0)
    cut, ds, ry = rays(m['S'], angle, us, h, at); c = lambda a: columns(cut(a), zs, h, at[2])
    s = np.clip(c(_soft(m['S'], .55)) - thin, 0, 2); k = s * thick * ds
    A = 1 - np.exp(-k); tr = np.cumprod(np.concatenate([np.ones_like(A[:, :1]), 1 - A[:, :-1]], 1), 1); w = tr * A; al = w.sum(1); safe = np.maximum(al, 1e-4)
    du = (u1 - u0) / W; dz = (z1 - z0) / H
    def lit(axis, step, flip):                                   # what is left of a light after the cloud before it; part of it scatters round corners
        q = np.flip(s, axis) if flip else s; d = np.cumsum(q, axis) * step * shade; d = np.flip(d, axis) if flip else d
        d2 = np.stack([gaussian_filter(d[:, i], (H / 40, W / 40)) for i in range(0, d.shape[1])], 1)
        return .62 * np.exp(-d) + .38 * np.exp(-.35 * d2)
    right, above, left = lit(2, du, True), lit(0, dz, False), lit(2, du, False)
    g = lambda a: (w * a).sum(1)
    v = m['V']; mu = g(c(v[..., 0]) * ry[0] + c(v[..., 1]) * ry[1]) * m['dt'] / (u1 - u0); mv = -g(c(v[..., 2])) * m['dt'] / (z1 - z0)
    return np.stack([al, g(right), g(above), g(left), mu, mv], -1).reshape(size[1], up, size[0], up, 6).mean((1, 3)).astype(np.float32)


# ---------------------------------------------------------------- from one moment to the next
def shift(im, m, k):
    """im read at c - m * k; m in pixels [y, x, (u, v)]"""
    H, W = im.shape[:2]; y, x = np.mgrid[0:H, 0:W].astype(np.float32); p = [y - m[..., 1] * k, x - m[..., 0] * k]
    if im.ndim == 2: return map_coordinates(im, p, order=1, mode='constant')
    return np.stack([map_coordinates(im[..., c], p, order=1, mode='constant') for c in range(im.shape[-1])], -1)


def follow(a, b, m, rounds=(12, 8, 5, 3.5), most=6.0):
    """The motion (pixels) that carries picture a onto picture b, both half way: the simulated speed m, corrected until the two agree."""
    m0 = m; m = m.copy()
    for sig in rounds:
        for _ in range(3):
            p, q = gaussian_filter(shift(a, m, .5), sig * .25), gaussian_filter(shift(b, m, -.5), sig * .25)
            g = (p + q) * .5; gy, gx = np.gradient(g); d = p - q
            G = lambda f: gaussian_filter(f, sig)
            xx, yy, xy, dx, dy = G(gx * gx) + 2e-5, G(gy * gy) + 2e-5, G(gx * gy), G(gx * d), G(gy * d); det = xx * yy - xy * xy
            m[..., 0] += np.clip((yy * dx - xy * dy) / det, -1.5, 1.5); m[..., 1] += np.clip((xx * dy - xy * dx) / det, -1.5, 1.5)
            m = m0 + np.clip(m - m0, -most, most); m = np.stack([gaussian_filter(m[..., c], sig * .3) for c in (0, 1)], -1)
    return m


def motions(cells, show, weigh, loop=False):
    """cells: list of [H, W, C] whose last two channels are the motion (cells per moment, times weight); show(cell) = the picture to follow,
    weigh(cell) = its weight. Returns one field per moment: the way from it to the next one, in cells."""
    n = len(cells); H, W = cells[0].shape[:2]; out = []; px = np.array([W, H], np.float32)
    for i in range(n):
        j = (i + 1) % n if loop else min(i + 1, n - 1); a, b = cells[i], cells[j]
        w = weigh(a) + weigh(b); m = np.zeros((H, W, 2), np.float32); have = np.zeros((H, W), np.float32)
        for sig in (1.2, 3, 8, 24):
            ww = gaussian_filter(w, sig); v = np.stack([gaussian_filter(a[..., c] + b[..., c], sig) for c in (-2, -1)], -1) / np.maximum(ww, 1e-4)[..., None]
            k = np.clip(ww * 3, 0, 1) * (1 - have); m += v * k[..., None]; have += k
        out.append(follow(show(a), show(b), m * px) / px if i != j else m * 0)
    return out


def close(cells, n, contrast=None):
    """More moments than a loop holds: the surplus is what would come after its end; it is blended into the beginning, so the end runs on into it."""
    more = len(cells) - n; out = [c.copy() for c in cells[:n]]
    for i in range(more):
        w = (i + 1) / (more + 1); w = w * w * (3 - 2 * w); out[i] = cells[n + i] * (1 - w) + cells[i] * w
    return out


def fill(im, w):
    """What means nothing where there is no gas takes the value of the nearest gas, so filtering at an edge reads no false numbers."""
    acc = np.zeros_like(im); have = np.zeros_like(w); w = np.clip(w * 8, 0, 1)
    for sig in (0.0, 1.0, 2.5, 6.0, 16.0, 40.0):
        g = (lambda f: gaussian_filter(f, sig)) if sig else (lambda f: f)
        ww = g(w); v = np.stack([g(im[..., c] * w) for c in range(im.shape[-1])], -1) / np.maximum(ww, 1e-6)[..., None]
        k = np.clip(ww * 4, 0, 1) * (1 - have) if sig < 40 else 1 - have; acc += v * k[..., None]; have = have + k
    return acc


def fence(a, dense, wide=.16, free=2, floor=False, soft=False):
    """Cover near the border of a cell: gas that comes close to it frays from its thin places inward and is gone `free` pixels before it, so a cell has no
    straight edge and never shows in its neighbour. dense 0..1 = what holds out longest; floor = the gas may stand on the lower side;
    soft = steam: it thins out instead, along a line that winds, for a thin even cloud would show where a straight one begins."""
    H, W = a.shape; m = max(W, H) if max(W, H) < 2 * min(W, H) else min(W, H)
    x = np.minimum(np.arange(W) + .5, W - np.arange(W) - .5); y = np.minimum(np.arange(H) + .5, H - np.arange(H) - .5)
    if floor: y[H // 2:] = np.maximum(y[H // 2:] * 5, 0)
    if soft:
        if floor: y[H // 2:] *= .5          # it stands on the floor without a line
        n = gaussian_filter(np.random.default_rng(7).standard_normal((H, W)), m * .075, mode='wrap'); n = n / n.std() * m * .055; wide = .30
        q = lambda d: 1 - np.clip((np.minimum(d + n, d * 1.6) - free) / (wide * m), 0, 1)
        e = np.clip(np.sqrt(q(np.tile(x[None, :], (H, 1))) ** 2 + q(np.tile(y[:, None], (1, W))) ** 2), 0, 1); return (a * (1 - e * e * (3 - 2 * e)) ** 1.5).astype(np.float32)
    q = lambda d: 1 - np.clip((d - free) / (wide * m), 0, 1)
    e = np.clip(np.sqrt(q(x)[None, :] ** 2 + q(y)[:, None] ** 2), 0, 1); e = e * e * (3 - 2 * e)               # 0 inside, 1 at the border, round corners
    return np.clip(a - e * (1.35 - .35 * a * dense), 0, 1).astype(np.float32) * (1 - e ** 3)


def pack(cells, cols, rows, empty):
    H, W, C = cells[0].shape; A = np.tile(np.array(empty, np.float32), (rows * H, cols * W, 1))
    for i, c in enumerate(cells): r, k = divmod(i, cols); A[r * H:(r + 1) * H, k * W:(k + 1) * W] = c
    return A


def save(a, path):
    b = (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)
    Image.fromarray(b, {3: 'RGB', 4: 'RGBA'}[b.shape[2]]).save(path, optimize=True)
    print('%-22s %4dx%-4d %5.2f MB on the phone  sha256 %s' % (path.split('/')[-1], b.shape[1], b.shape[0], b.shape[0] * b.shape[1] * 4 / 3 / 1e6,
          hashlib.sha256(b.tobytes()).hexdigest()[:16]), flush=True)


# -- pictures to look at, close to what the game's shader does
def blackbody(t):
    t = np.clip(t, 0, 1)[..., None]
    sm = lambda a, b: (lambda x: x * x * (3 - 2 * x))(np.clip((t - a) / (b - a), 0, 1))
    c = np.array([.045, .0015, 0]) * sm(0, .15)
    for col, a, b in (((.22, .008, 0), .12, .30), ((.52, .024, 0), .28, .45), ((.88, .08, 0), .42, .62), ((1.12, .215, .004), .60, .80),
                      ((1.25, .52, .03), .78, .91), ((1.7, 1.1, .2), .90, 1.0)):
        m = sm(a, b); c = c * (1 - m) + np.array(col) * m
    return c


def srgb(c): return np.clip(np.where(c < .0031308, c * 12.92, 1.055 * np.clip(c, 0, None) ** (1 / 2.4) - .055), 0, 1)


def look(im, back=(.27, .23, .18)):
    al = im[..., 1:2]; col = blackbody(im[..., 0]) * .62; soot = np.array([.018, .014, .012]); k = np.clip((im[..., 0:1] - .05) / .25, 0, 1)
    return srgb(np.array(back) * (1 - al) + (soot * (1 - k) + col * k) * al)


def look_steam(im, back=(.10, .11, .13), sun=(1.0, .80, .60), sky=(.34, .42, .55), side=1):
    """im as steam() gives it (weighted); sun from the right (side 1) or left, sky from above"""
    a = im[..., :1]; q = im[..., 1:4] / np.maximum(a, 1e-4); l = q[..., [0 if side == 1 else 2]] * np.array(sun) * .75 + q[..., [1]] * np.array(sky) * .7 + .05
    return srgb(np.array(back) * (1 - a) + l * .8 * a)
