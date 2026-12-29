"""What grows in the joints and lies about where nobody walks: writes game/assets/environment/<court>_scatter.tscn.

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
         "kiln": {"flake": 420, "chip": 420, "shard": 150, "spill": 16}}


def rot(axis, a):
    c, s = np.cos(a), np.sin(a); i, j = [(1, 2), (2, 0), (0, 1)][axis]
    m = np.eye(3); m[i, i] = m[j, j] = c; m[i, j] = -s; m[j, i] = s
    return m


def lay(name, A, light, valid, height, foot, kerb, wear, big, damp, sources=()):
    """light: [H, W, 3] as in the floor map; valid: where floor is seen; foot, kerb: distance (m) to what stands and to the basins."""
    n = foot.shape[0]
    g = (np.arange(n) + 0.5) / n * 2 * EXT - EXT
    Z, X = np.meshgrid(g, g, indexing="ij")
    h = A["half_size"]
    corner = np.exp(-(np.hypot(h - np.abs(X), h - np.abs(Z)) / 3.2) ** 2)
    ring = np.hypot(X, Z) < RING[A["id"]]
    valid = ndi.minimum_filter(valid, 3) & (ndi.maximum_filter(height, 3) - ndi.minimum_filter(height, 3) < 0.01)      # not on an edge
    calm = valid & ~((np.abs(X) < GATE) & (h - np.abs(Z) < 2.5))      # where things may gather
    patch = smooth(0.42, 0.68, big)
    pick = {      # density of each kind; the constants added at the end are the few that lie anywhere
        "tuft": (np.exp(-foot / 0.055) * (0.15 + patch + 2.0 * corner) + 0.30 * np.exp(-kerb / 0.05) * patch) * (1 - 0.9 * wear) * ~ring,
        "weed": np.exp(-foot / 0.060) * (0.05 + patch ** 2 + 2.5 * corner) * (1 - wear) * ~ring,
        "moss": (np.exp(-foot / 0.09) * (0.3 + patch) + 0.9 * np.exp(-kerb / 0.09) * (0.2 + patch) + 1.5 * corner * np.exp(-foot / 0.2)) * (0.15 + damp) * (1 - 0.9 * wear) * ~ring,
        "leaf": np.exp(-foot / 0.45) * (0.3 + 0.7 * patch + 2.0 * corner) + 0.011 * (1 - 0.6 * wear),
        "flake": np.exp(-foot / 0.55) * (0.3 + 0.7 * patch + 1.6 * corner) + 0.020 * (0.4 + patch),
        "chip": np.exp(-foot / 0.24) * (0.3 + patch + 1.2 * corner) + 0.008,
        "shard": np.exp(-foot / 0.30) * (0.05 + 0.5 * corner) * ~ring,
        "spill": np.zeros_like(foot)}
    for x, z, r in sources:      # where pots are stacked and clay is worked
        q = np.exp(-(np.hypot(X - x, Z - z) / r) ** 2) * ~ring
        pick["shard"] = pick["shard"] + 0.35 * q; pick["spill"] = pick["spill"] + q * (foot > 0.25)
    out = []
    for k, (kind, count) in enumerate(KINDS[A["id"]].items()):
        r = np.random.default_rng(4711 + k)
        w = (pick[kind] * (calm if kind != "chip" else valid)).ravel()
        at = r.choice(w.size, count, replace=False, p=w / w.sum())
        x = X.ravel()[at] + r.uniform(-0.5, 0.5, count) * 2 * EXT / n; z = Z.ravel()[at] + r.uniform(-0.5, 0.5, count) * 2 * EXT / n
        f, inside, y = foot.ravel()[at], ring.ravel()[at], height.ravel()[at]
        l = light.reshape(-1, 3)[at]
        for i in range(count):
            b = rot(1, r.uniform(0, 2 * np.pi)); up = 0.0; q = np.ones(3)
            if kind == "tuft":
                s = r.uniform(0.07, 0.19) * (1.0 if r.random() < 0.82 else 1.75); q[1] = r.uniform(0.75, 1.15)
            elif kind == "weed":
                s = r.uniform(0.12, 0.32)
            elif kind == "moss":
                s = 0.028 + 0.075 * r.random() ** 2; up = 0.008; q = np.array([r.uniform(0.7, 1.3), 1.0, r.uniform(0.7, 1.3)])
            elif kind in ("leaf", "flake"):
                s = r.uniform(0.026, 0.052) * (0.75 if kind == "flake" else 1.0); up = 0.006 + 0.3 * s; b = b @ rot(0, r.normal(0, 0.26)) @ rot(2, r.normal(0, 0.16))
            elif kind == "chip":
                s = 0.012 + 0.060 * r.random() ** 3.5 * float(np.exp(-f[i] / 0.35)); s = min(s, CHIP_IN_RING / 1.35) if inside[i] else s
                q = np.array([r.uniform(0.75, 1.35), r.uniform(0.5, 0.9), r.uniform(0.75, 1.25)]); b = b @ rot(0, r.normal(0, 0.35)) @ rot(2, r.normal(0, 0.35)); up = 0.25 * s
            elif kind == "shard":
                s = r.uniform(0.028, 0.085); q[2] = r.uniform(0.7, 1.4); b = b @ rot(0, r.normal(0, 0.3)) @ rot(2, r.normal(0, 0.3)); up = 0.1 * s
            else:
                s = r.uniform(0.22, 0.62); q = np.array([r.uniform(0.7, 1.4), 0.05 / s, r.uniform(0.7, 1.2)]); up = -0.004
            m = b * (s * q)[None, :]
            tone = r.uniform(0.25, 0.85) if kind in ("chip", "shard", "spill") else 1.0      # of leaves it is how open they are to the sky
            out.append((kind, np.concatenate([np.c_[m, [x[i], y[i] + up, z[i]]].ravel(), l[i], [tone]])))
    return write(name, out)


def write(name, items):
    kinds = list(dict.fromkeys(k for k, _ in items))
    t = ["[gd_scene format=3]\n", "; written by tools/blender_env/scatter.py; do not edit\n"]
    for k in kinds:
        a = np.concatenate([v for q, v in items if q == k])
        t.append('[sub_resource type="MultiMesh" id="%s"]\ntransform_format = 1\nuse_colors = true\ninstance_count = %d\nbuffer = PackedFloat32Array(%s)\n' % (
            k, len(a) // 16, ", ".join(("%.4f" % v).rstrip("0").rstrip(".") if abs(v) >= 5e-5 else "0" for v in a)))
    t.append('[node name="Scatter" type="Node3D"]\n')
    for k in kinds:
        t.append('[node name="%s" type="MultiMeshInstance3D" parent="."]\ncast_shadow = 0\nmultimesh = SubResource("%s")\n' % (k, k))
    p = os.path.join(ROOT, "game", "assets", "environment", name + "_scatter.tscn")
    open(p, "w").write("\n".join(t))
    print("  %-28s %s  %d KB" % (os.path.basename(p), {k: sum(q == k for q, _ in items) for k in kinds}, os.path.getsize(p) // 1024))
