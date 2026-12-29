"""What grows in the joints and lies about where nobody walks: writes game/assets/environment/<court>_scatter.tres, a MultiMesh for each kind as its metadata.

Called by build_court.py from floor_maps(), so `--maps-only` lays it out again from the last bake. Every kind is one MultiMesh (one draw): positions
come from density maps over the floor, light from the floor's own bake, as instance colours. ArenaView._build_scatter gives each kind its mesh and
material. The instances are in random order, so the lowest quality simply draws the first half.
Inside the ring (RING, m) lie only single leaves and chips no larger than 4 cm: litter must never look like a stone that can be thrown.
"""
import os
import numpy as np
from scipy import ndimage as ndi
from texlib import ROOT, smooth

EXT = 17.0                           # the floor maps cover +-17 m
RING = {"lab": 8.0, "cistern": 7.0, "kiln": 7.5}
CHIP_IN_RING = 0.019                 # half the size of the largest chip there
GATE = 2.0                           # half the width of the ways through the north and south gate
# court -> kind -> how many
KINDS = {"lab": {"tuft": 340, "weed": 80, "leaf": 260, "chip": 520},
         "cistern": {"tuft": 190, "moss": 460, "leaf": 170, "chip": 340},
         "kiln": {"flake": 420, "chip": 380, "shard": 150, "spill": 28}}
# kind -> (how many heaps or cushions, share of all pieces in them): moss grows together out of a joint, sweepings lie where the broom left them
HEAPS = {"moss": (92, 1.0), "flake": (26, 0.88), "shard": (15, 0.85), "chip": (22, 0.40)}


def rot(axis, a):
    c, s = np.cos(a), np.sin(a); i, j = [(1, 2), (2, 0), (0, 1)][axis]
    m = np.eye(3); m[i, i] = m[j, j] = c; m[i, j] = -s; m[j, i] = s
    return m


def heaps(r, kind, count, w, X, Z, touch, ok, first=()):
    """Pieces that lie together: (x, z, 0 rim .. 1 middle of the heap) of each; some lie alone. Moss grows along what it touches, sweepings lie round.
    first: places of the first heaps, the largest ones."""
    n = X.shape[0]; cell = 2 * EXT / n
    many, share = HEAPS[kind]
    at = r.choice(w.size, int(min((w > 0).sum(), 60 * many)), replace=False, p=(w / w.sum()).ravel())
    mid = [np.array(q) for q in first]
    for i in at:      # apart from each other
        p = np.array([X.ravel()[i], Z.ravel()[i]])
        if all(np.hypot(*(p - q)) > (0.45 if kind == "moss" else 0.9) for q in mid):
            mid.append(p)
        if len(mid) == many:
            break
    gz, gx = np.gradient(ndi.gaussian_filter(touch, 1.5))
    part = r.dirichlet(np.full(len(mid), 2.5)) if kind != "moss" else np.full(len(mid), 1 / len(mid))
    if len(first):
        part = np.sort(part)[::-1]
    size = np.maximum(1, np.round(part * count * share)).astype(int)
    out = []
    for p, m in zip(mid, size):
        ix = lambda q: tuple(np.clip(((q[::-1] + EXT) / cell).astype(int), 0, n - 1))
        away = np.array([gx[ix(p)], gz[ix(p)]]); away /= max(np.hypot(*away), 1e-9)
        wide = r.uniform(0.07, 0.13) if kind == "moss" else r.uniform(0.11, 0.17) * (1 + m / 40)
        for j in range(m):
            for _ in range(12):
                if kind == "moss":
                    a, b = r.normal(0, wide * 1.5) * (j > 0), abs(r.normal(0, wide * 0.5)) * (j > 0)
                    q = p + np.array([-away[1], away[0]]) * a + away * b; k = float(np.exp(-(a / wide / 1.8) ** 2 - (b / wide) ** 2))
                else:
                    o = r.normal(0, wide, 2); q = p + o; k = float(np.exp(-(o @ o) / (2 * wide * wide)))
                if ok[ix(q)]:
                    break
            else:
                q, k = p, 1.0
            out.append((q[0], q[1], k))
    out = out[:count]
    alone = r.choice(w.size, count - len(out), replace=False, p=(w / w.sum()).ravel()) if len(out) < count else []
    out += [(X.ravel()[i], Z.ravel()[i], 0.0) for i in alone]
    return np.array(out)[r.permutation(count)]


def lay(name, A, light, valid, height, foot, kerb, wear, big, damp, stand, sources=()):
    """light: [H, W, 3] as in the floor map; valid: where floor is seen; foot, kerb: distance (m) to what stands and to the basins; stand: how deep rain stands."""
    n = foot.shape[0]
    g = (np.arange(n) + 0.5) / n * 2 * EXT - EXT
    Z, X = np.meshgrid(g, g, indexing="ij")
    h = A["half_size"]
    corner = np.exp(-(np.hypot(h - np.abs(X), h - np.abs(Z)) / 3.2) ** 2)
    ring = np.hypot(X, Z) < RING[A["id"]]
    touch = ndi.distance_transform_edt(valid) * 2 * EXT / n      # to the nearest thing on the floor, plinths and kerbs included
    valid = ndi.minimum_filter(valid, 3) & (ndi.maximum_filter(height, 3) - ndi.minimum_filter(height, 3) < 0.01)      # not on an edge
    calm = valid & ~((np.abs(X) < GATE) & (h - np.abs(Z) < 2.5))      # where things may gather
    patch = smooth(0.42, 0.68, big)
    pick = {      # density of each kind; the constants added at the end are the few that lie anywhere
        "tuft": (np.exp(-foot / 0.055) * (0.15 + patch + 2.0 * corner) + 0.30 * np.exp(-kerb / 0.05) * patch) * (1 - 0.9 * wear) * ~ring,
        "weed": np.exp(-foot / 0.060) * (0.05 + patch ** 2 + 2.5 * corner) * (1 - wear) * ~ring,
        "moss": (0.3 + patch + 1.5 * corner) * (0.15 + damp) * (1 - 0.9 * wear) * ~ring * (touch < 0.075) * (stand < 0.55),
        "leaf": np.exp(-foot / 0.45) * (0.3 + 0.7 * patch + 2.0 * corner) + 0.011 * (1 - 0.6 * wear),
        "flake": np.exp(-((foot - 0.16) / 0.13) ** 2) * (0.10 + 0.25 * patch + 2.2 * corner) + 0.0012,
        "chip": np.exp(-foot / 0.24) * (0.3 + patch + 1.2 * corner) + 0.008,
        "shard": np.exp(-foot / 0.30) * (0.05 + 0.5 * corner) * ~ring,
        "spill": np.zeros_like(foot)}
    for x, z, r in sources:      # where pots are stacked and clay is worked
        q = np.exp(-(np.hypot(X - x, Z - z) / r) ** 2) * ~ring
        pick["shard"] = pick["shard"] + 1.2 * q * np.exp(-((foot - 0.20) / 0.20) ** 2); pick["spill"] = pick["spill"] + q * (foot > 0.25)
        pick["flake"] = pick["flake"] + 0.9 * q * np.exp(-((foot - 0.16) / 0.13) ** 2)
    ash, nooks = [], []
    if A["id"] == "kiln":      # a broom ends in the corners
        q = np.random.default_rng(5)
        for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            nooks += [(sx * (h - 0.30 - 0.15 * q.random()), sz * (h - 0.75 - 0.5 * q.random())), (sx * (h - 1.9 - 1.0 * q.random()), sz * (h - 0.30 - 0.15 * q.random()))]
    out = []
    for k, (kind, count) in enumerate(KINDS[A["id"]].items()):
        r = np.random.default_rng(4711 + k)
        w = (pick[kind] * (calm if kind != "chip" else valid)).ravel()
        if kind in HEAPS and (kind != "chip" or A["id"] == "kiln"):
            x, z, mid = heaps(r, kind, count, w.reshape(X.shape), X, Z, touch, calm, nooks if kind in ("flake", "shard") else ()).T
            at = np.clip(((z + EXT) / (2 * EXT) * n).astype(int), 0, n - 1) * n + np.clip(((x + EXT) / (2 * EXT) * n).astype(int), 0, n - 1)
            if kind == "flake":      # a drift of ash under the largest heaps
                big_ones = [int(np.argmin(np.hypot(x - q[0], z - q[1]))) for q in nooks] + [i for i in np.argsort(-mid) if foot.ravel()[at[i]] < 0.35]
                for i in big_ones:
                    if len(ash) < 12 and all(np.hypot(x[i] - q[0], z[i] - q[1]) > 0.8 for q in ash):
                        ash.append((x[i], z[i]))
        else:
            at = r.choice(w.size, count, replace=False, p=w / w.sum()); mid = np.zeros(count)
            x = X.ravel()[at] + r.uniform(-0.5, 0.5, count) * 2 * EXT / n; z = Z.ravel()[at] + r.uniform(-0.5, 0.5, count) * 2 * EXT / n
        if kind == "spill":
            for i, q in enumerate(ash):
                x[i], z[i] = q; at[i] = int((z[i] + EXT) / (2 * EXT) * n) * n + int((x[i] + EXT) / (2 * EXT) * n)
        f, inside, y = foot.ravel()[at], ring.ravel()[at], height.ravel()[at]
        l = light.reshape(-1, 3)[at]
        for i in range(count):
            b = rot(1, r.uniform(0, 2 * np.pi)); up = 0.0; q = np.ones(3)
            if kind == "tuft":
                s = r.uniform(0.07, 0.19) * (1.0 if r.random() < 0.82 else 1.75); q[1] = r.uniform(0.75, 1.15)
            elif kind == "weed":
                s = r.uniform(0.12, 0.32)
            elif kind == "moss":
                s = 0.026 + 0.034 * r.random() + 0.060 * mid[i] ** 1.5; up = 0.004; q = np.array([r.uniform(0.75, 1.25), r.uniform(0.8, 1.3), r.uniform(0.75, 1.25)])
            elif kind in ("leaf", "flake"):
                s = r.uniform(0.026, 0.052) * (r.uniform(0.7, 1.35) if kind == "flake" and mid[i] > 0 else 0.75 if kind == "flake" else 1.0); up = 0.006 + 0.3 * s + 0.022 * mid[i] * (kind == "flake") * r.random(); up += 0.050 * float(np.exp(-min([(x[i] - q_[0]) ** 2 + (z[i] - q_[1]) ** 2 for q_ in ash], default=9) / 0.05)) if kind == "flake" else 0.0; b = b @ rot(0, r.normal(0, 0.26)) @ rot(2, r.normal(0, 0.16))
            elif kind == "chip":
                s = 0.012 + 0.060 * r.random() ** 3.5 * float(np.exp(-f[i] / 0.35)); s = s * (1 + 0.5 * mid[i]); s = min(s, CHIP_IN_RING / 1.35) if inside[i] else s
                q = np.array([r.uniform(0.75, 1.35), r.uniform(0.5, 0.9), r.uniform(0.75, 1.25)]); b = b @ rot(0, r.normal(0, 0.35)) @ rot(2, r.normal(0, 0.35)); up = 0.25 * s
            elif kind == "shard":
                s = r.uniform(0.028, 0.085); q[2] = r.uniform(0.7, 1.4); b = b @ rot(0, r.normal(0, 0.3)) @ rot(2, r.normal(0, 0.3)); up = 0.1 * s + 0.02 * mid[i] * r.random()
            elif i < len(ash):
                s = r.uniform(0.26, 0.46); q = np.array([r.uniform(0.8, 1.3), 0.26 / s, r.uniform(0.7, 1.1)]); up = -0.004
            else:
                s = r.uniform(0.22, 0.62); q = np.array([r.uniform(0.7, 1.4), 0.05 / s, r.uniform(0.7, 1.2)]); up = -0.004
            m = b * (s * q)[None, :]
            tone = 0.95 if kind == "spill" and i < len(ash) else r.uniform(0.0, 0.2) if kind == "spill" else r.uniform(0.25, 0.85) if kind in ("chip", "shard", "spill") else 1.0      # of leaves it is how open they are to the sky
            out.append((kind, np.concatenate([np.c_[m, [x[i], y[i] + up, z[i]]].ravel(), l[i], [tone]])))
    return write(name, out)


def write(name, items):
    kinds = list(dict.fromkeys(k for k, _ in items))
    t = ["[gd_resource type=\"Resource\" format=3]\n", "; written by tools/blender_env/scatter.py; do not edit\n"]
    for k in kinds:
        a = np.concatenate([v for q, v in items if q == k])
        t.append('[sub_resource type="MultiMesh" id="%s"]\ntransform_format = 1\nuse_colors = true\ninstance_count = %d\nbuffer = PackedFloat32Array(%s)\n' % (
            k, len(a) // 16, ", ".join(("%.4f" % v).rstrip("0").rstrip(".") if abs(v) >= 5e-5 else "0" for v in a)))
    t.append("[resource]\n" + "\n".join('metadata/%s = SubResource("%s")' % (k, k) for k in kinds) + "\n")
    p = os.path.join(ROOT, "game", "assets", "environment", name + "_scatter.tres")
    open(p, "w").write("\n".join(t))
    print("  %-28s %s  %d KB" % (os.path.basename(p), {k: sum(q == k for q, _ in items) for k in kinds}, os.path.getsize(p) // 1024))
