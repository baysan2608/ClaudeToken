"""A puff of steam: small 3D flow in numpy, stored as density and how much sun gets there. -> steam.bin (frames, z, y, x, 2 bytes)"""
import numpy as np, sys, struct
from scipy.ndimage import map_coordinates, gaussian_filter
from scipy.fft import dctn, idctn
X, Y, Z, F = 40, 48, 40, 20; dt = 1 / 30; h = 1.6 / Y     # 1.33 x 1.6 x 1.33 m
idx = np.stack(np.meshgrid(np.arange(Z), np.arange(Y), np.arange(X), indexing='ij')).astype('f4'); u = np.zeros((3, Z, Y, X), 'f4'); d = np.zeros((Z, Y, X), 'f4'); T = d.copy(); rng = np.random.default_rng(2)
lam = sum(2 * np.cos(np.pi * np.arange(n) / n).reshape([-1 if i == a else 1 for i in range(3)]) - 2 for a, n in enumerate((Z, Y, X))); lam[0, 0, 0] = 1
sun = np.array([0.56, 0.62, 0.55]); sun /= np.linalg.norm(sun)                      # z, y, x
adv = lambda q, p: map_coordinates(q, p, order=1, mode='nearest')
fr = []
def curl(u):
    g = [np.gradient(u[a], h) for a in range(3)]
    return np.stack([g[2][1] - g[1][2], g[0][2] - g[2][0], g[1][0] - g[0][1]])       # (z, y, x) up to sign, enough for a push along eddies
for s in range(F * 2):
    p = idx - u * dt / h; u = np.stack([adv(u[a], p) for a in range(3)]); d = adv(d, p); T = adv(T, p)
    r = np.sqrt((idx[0] - Z / 2) ** 2 + ((idx[1] - 5) * 1.3) ** 2 + (idx[2] - X / 2) ** 2)
    if s < 12:
        n = gaussian_filter(rng.standard_normal((Z, Y, X)), 1.6) * 7
        k = np.clip(1.4 - r / 6.5 + n * 0.5, 0, 1); d = np.maximum(d, k); T = np.maximum(T, k * (1.2 - s / 14))
        u[1] += k * 1.0; u[0] += k * n * 0.9; u[2] += k * np.roll(n, 5, 0) * 0.9
    u[1] += T * 5.0 * dt; T *= 0.965; d *= 0.975 if s > 10 else 1
    w = curl(u); m = np.linalg.norm(w, axis=0); g = np.stack(np.gradient(m)); g /= np.linalg.norm(g, axis=0) + 1e-4
    u += np.cross(g, w, axis=0) * h * 0.55 * dt * 6
    dv = sum(np.gradient(u[a], axis=a) for a in range(3)); q = idctn(dctn(dv, type=2) / lam, type=2); u -= np.stack(np.gradient(q)); u[1, :, 0] = np.maximum(u[1, :, 0], 0)
    if s % 2 == 1:
        L = np.zeros_like(d); 
        for i in range(1, 13): L += map_coordinates(d, idx + (sun * i * 1.6)[:, None, None, None], order=1, mode='constant')
        fr.append(np.stack([np.clip(d, 0, 1), np.exp(-L * 0.34)], -1))
a = (np.clip(np.array(fr), 0, 1) * 255).astype('u1'); open(sys.argv[1], 'wb').write(struct.pack('<iiii', F, Z, Y, X) + a.tobytes()); print(a.shape, a.nbytes / 1e6, 'MB', a[..., 0].mean((1, 2, 3)))
