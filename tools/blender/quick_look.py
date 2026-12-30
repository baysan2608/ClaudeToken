"""Film strips of the fighter without a GPU and without the engine: seconds instead of minutes while a clip is being worked on.

    PY=/home/user/tools/bpyenv/bin/python
    $PY tools/blender/quick_look.py OUT.jpg ROW [ROW ...] [options]

ROW   clip[@f0,f1,..]        frames (30 fps) of a clip in the glb, all of them when no frames are given (at most --max, evenly)
      clip/outfit[@..]       the same on another body
      FILE.pose[@i0,i1,..]   what tests/anim/pose_dump.gd wrote: the finished pose of the game, every runtime layer included
      ROW+ROW                several side by side
--glb=PATH (build_fighter.py --clips --out-dir DIR writes one in 5 s)   --yaw=60 figures turned to the camera (0 = facing it,
180 = from behind)   --pitch=8 camera looking down   --black outlines only   --gap=1.0 metres   --h=280 pixels per row   --max=12
--measure prints the width of the outline at shoulder and hip of every figure (front view), --ppm pixels per metre
The surface is drawn as a cloud of points in plain colours: right for poses and outlines, not for materials."""
import json
import math
import os
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BORROWED = {"warden": ["outfit_mason_mantle", "outfit_mason_head", "outfit_mason_hair"]}         # as TAILORED in fighter_post_import.gd
WOMEN = ("tide", "ember", "vane")
TINT = {   # skin, main, accent, wraps, hair
    "player": ((.72, .54, .42), (.17, .22, .42), (.72, .52, .26), (.84, .80, .72), (.22, .16, .13)),
    "mason": ((.5, .36, .27), (.27, .23, .17), (.96, .84, .60), (.66, .58, .42), (.2, .18, .17)),
    "tide": ((.68, .5, .38), (.18, .42, .54), (.76, .91, .93), (.82, .89, .91), (.18, .14, .13)),
    "ember": ((.62, .45, .34), (.68, .25, .16), (.98, .70, .34), (.90, .82, .68), (.22, .09, .06)),
    "vane": ((.78, .6, .48), (.80, .90, .80), (.11, .24, .22), (.88, .87, .78), (.72, .68, .6)),
    "warden": ((.55, .4, .31), (.19, .18, .22), (.92, .91, .88), (.52, .455, .29), (.6, .6, .62)),
    "dummy": ((.6, .5, .4), (.55, .5, .42), (.5, .42, .3), (.7, .66, .56), (.4, .35, .3)),
}
SLOT = {"skin": 0, "cloth_main": 1, "cloth_accent": 2, "wraps": 3, "hair": 4, "eye": 0}
CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        d = open(path, "rb").read()
        n = struct.unpack("<I", d[12:16])[0]
        self.j = json.loads(d[20:20 + n])
        self.bin = d[20 + n + 8:]
        self.nodes = self.j["nodes"]
        sk = self.j["skins"][0]
        self.joints = sk["joints"]
        self.names = [self.nodes[i]["name"] for i in self.joints]
        self.bind = self.acc(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(np.float64)
        self.parent = {c: i for i, nd in enumerate(self.nodes) for c in nd.get("children", [])}
        self.anims = {a["name"]: a for a in self.j["animations"]}
        self.meshes = {nd["name"]: self.j["meshes"][nd["mesh"]] for nd in self.nodes if "mesh" in nd}
        self._body = {}

    def acc(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        t, c = CT[a["componentType"]], NC[a["type"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        st = v.get("byteStride", 0)
        if st and st != t().nbytes * c:
            raw = np.frombuffer(self.bin, np.uint8, st * a["count"], o).reshape(a["count"], st)[:, :t().nbytes * c]
            return raw.copy().view(t).reshape(-1, c)
        return np.frombuffer(self.bin, t, a["count"] * c, o).reshape(-1, c)

    def body(self, outfit, step):
        """Vertices, weights and a fixed cloud of surface points of the base and one outfit."""
        if outfit in self._body:
            return self._body[outfit]
        want = ["WomanMesh" if outfit in WOMEN and "WomanMesh" in self.meshes else "FighterMesh"] + BORROWED.get(outfit, [])
        want += [m for m in self.meshes if m.startswith(f"outfit_{outfit}_")]
        V, J, W, T, C = [], [], [], [], []
        base = 0
        rng = np.random.default_rng(1)
        for m in want:
            for p in self.meshes[m]["primitives"]:
                at = p["attributes"]
                v = self.acc(at["POSITION"])
                w = self.acc(at["WEIGHTS_0"]).astype(np.float64)
                if w.max() > 1.5:
                    w = w / 255.0 if w.max() < 300 else w / 65535.0
                V.append(v)
                J.append(self.acc(at["JOINTS_0"]).astype(int))
                W.append(w)
                t = self.acc(p["indices"]).reshape(-1, 3).astype(int) + base
                T.append(t)
                C.append(np.full(len(t), SLOT[self.j["materials"][p["material"]]["name"].split("@")[0]]))
                base += len(v)
        V, J, W, T, C = (np.concatenate(x) for x in (V, J, W, T, C))
        a, b, c = V[T[:, 0]], V[T[:, 1]], V[T[:, 2]]
        area = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)
        k = np.maximum(1, np.ceil(area / (step * step) * 1.6)).astype(int)
        ti = np.repeat(np.arange(len(T)), k)
        r1, r2 = np.sqrt(rng.random(len(ti))), rng.random(len(ti))
        bary = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1)
        self._body[outfit] = (V, J, W, T, ti, bary, C[ti])
        return self._body[outfit]

    def clip(self, name, frame):
        """Skinning matrix per joint at a frame of a clip."""
        an = self.anims[name]
        loc = {}
        for i, nd in enumerate(self.nodes):
            loc[i] = [np.array(nd.get("translation", (0, 0, 0)), float), np.array(nd.get("rotation", (0, 0, 0, 1)), float)]
        for ch in an["channels"]:
            s = an["samplers"][ch["sampler"]]
            t = self.acc(s["input"])[:, 0]
            v = self.acc(s["output"])
            u = min(max(frame / 30.0, t[0]), t[-1])
            i = int(np.clip(np.searchsorted(t, u) - 1, 0, max(len(t) - 2, 0)))
            k = 0.0 if len(t) < 2 else (u - t[i]) / (t[i + 1] - t[i])
            a, b = v[i].astype(float), v[min(i + 1, len(t) - 1)].astype(float)
            if ch["target"]["path"] == "rotation":
                if a @ b < 0:
                    b = -b
                q = a + (b - a) * k
                loc[ch["target"]["node"]][1] = q / np.linalg.norm(q)
            elif ch["target"]["path"] == "translation":
                loc[ch["target"]["node"]][0] = a + (b - a) * k
        done = {}

        def glob(i):
            if i not in done:
                m = np.eye(4)
                m[:3, :3] = quat(loc[i][1])
                m[:3, 3] = loc[i][0]
                done[i] = glob(self.parent[i]) @ m if i in self.parent else m
            return done[i]
        return np.stack([glob(i) for i in self.joints]) @ self.bind

    def frames(self, name):
        return round(max(self.acc(s["input"]).max() for s in self.anims[name]["samplers"]) * 30)


def quat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def draw(g, outfit, M, o, yaw=None, black=None):
    """One figure -> (image, outline mask).  M: skinning matrices; y up, the character faces +z."""
    ss, h, ppm = 2, o["h"], o["h"] / o["height"]
    W_, H_ = int(o["gap"] * ppm) * ss, h * ss
    pm = ppm * ss
    V, J, W, T, ti, bary, col = g.body(outfit, 1.0 / pm)
    v4 = np.concatenate([V, np.ones((len(V), 1))], 1)
    P = np.zeros((len(V), 3))
    for k in range(4):
        P += W[:, k:k + 1] * np.einsum("nij,nj->ni", M[J[:, k]][:, :3, :], v4)
    a = math.radians(o["yaw"] if yaw is None else yaw)
    ry = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])
    b = math.radians(o["pitch"])
    rx = np.array([[1, 0, 0], [0, math.cos(b), -math.sin(b)], [0, math.sin(b), math.cos(b)]])
    P = P @ (rx @ ry).T
    tri = P[T]
    nrm = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-12)
    pt = np.einsum("nk,nkj->nj", bary, tri[ti])
    n = nrm[ti]
    n = np.where(n[:, 2:3] < 0, -n, n)
    x = (pt[:, 0] * pm + W_ / 2).astype(int)
    y = (H_ - o["floor"] * pm - pt[:, 1] * pm).astype(int)
    ok = (x >= 0) & (x < W_) & (y >= 0) & (y < H_)
    order = np.argsort(pt[ok, 2])
    x, y, n, c = x[ok][order], y[ok][order], n[ok][order], col[ok][order]
    img = np.empty((H_, W_, 3))
    img[:] = (.80, .72, .62)
    fl = int(H_ - o["floor"] * pm)
    img[fl:] = (.60, .54, .47)
    mask = np.zeros((H_, W_), bool)
    mask[y, x] = True
    if o["black"] if black is None else black:
        img[mask] = (.03, .03, .04)
    else:
        lit = np.clip(n @ np.array([-.45, .62, .64]), 0, 1)
        sky = .5 + .5 * n[:, 1]
        rgb = np.array(TINT[outfit])[c] * (lit[:, None] * np.array([1.0, .93, .82]) + (.22 + .20 * sky)[:, None])
        img[y, x] = np.clip(rgb, 0, 1) ** .8
    im = Image.fromarray((img * 255).astype(np.uint8)).resize((W_ // ss, H_ // ss), Image.BOX)
    return im, mask


def widths(g, outfit, M, o):
    """Outline width (m) at the height of the shoulder joints and of the hip joints, seen from the front."""
    q = dict(o, h=900, height=2.4, gap=2.4, pitch=0.0, floor=0.1)
    _, mask = draw(g, outfit, M, q, 0.0, True)
    pm = 900 / 2.4 * 2
    inv = np.linalg.inv(g.bind)
    at = {n: (M[i] @ inv[i])[:3, 3] for i, n in enumerate(g.names)}

    def width(y, half):
        rows = range(int(mask.shape[0] - (0.1 + y + half) * pm), int(mask.shape[0] - (0.1 + y - half) * pm))
        return max((np.flatnonzero(mask[r]).max() - np.flatnonzero(mask[r]).min() + 1) / pm if mask[r].any() else 0 for r in rows)
    ys = 0.5 * (at["upper_arm.L"][1] + at["upper_arm.R"][1])
    yh = 0.5 * (at["thigh.L"][1] + at["thigh.R"][1])
    top = (mask.shape[0] - np.flatnonzero(mask.any(1)).min()) / pm - 0.1
    return width(ys, 0.02), width(yh, 0.02), top


def figures(g, row, o):
    """What a ROW names: [(skinning matrices, label, own yaw, outfit)]"""
    name, _, at = row.partition("@")
    tiles, outfit = [], o["outfit"]
    if name.endswith(".pose"):
        d = json.load(open(name))
        outfit = d["outfit"]
        idx = [int(x) for x in at.split(",")] if at else list(range(len(d["frames"])))
        idx = idx if len(idx) <= o["max"] else [idx[round(i * (len(idx) - 1) / (o["max"] - 1))] for i in range(int(o["max"]))]
        for i in idx:
            f = d["frames"][i]
            order = [d["bones"].index(n) for n in g.names]
            M = np.array(f["m"], float).reshape(-1, 3, 4)[order]
            M = np.concatenate([M, np.tile([[[0, 0, 0, 1.0]]], (len(M), 1, 1))], 1)
            tiles.append((M, f.get("label", str(i)), f.get("yaw"), outfit))
    else:
        name, _, who = name.partition("/")
        outfit = who or outfit
        n = g.frames(name)
        fr = [float(x) for x in at.split(",")] if at else ([i for i in range(n + 1)] if n < o["max"] else [round(i * n / (o["max"] - 1)) for i in range(int(o["max"]))])
        tiles = [(g.clip(name, f), "%g" % f, None, outfit) for f in fr]
    return tiles


def main():
    o = {"glb": os.path.join(REPO, "game/assets/characters/fighter.glb"), "yaw": 60.0, "pitch": 6.0, "gap": 1.0, "h": 280, "height": 2.05,
         "floor": 0.12, "max": 12, "black": False, "outfit": "player", "measure": False}
    rows, out = [], None
    for a in sys.argv[1:]:
        if a.startswith("--"):
            k, _, v = a[2:].partition("=")
            o[k] = True if v == "" else (type(o[k])(float(v)) if isinstance(o[k], (int, float)) and not isinstance(o[k], bool) else v)
        elif out is None:
            out = a
        else:
            rows.append(a)
    g = Glb(o["glb"])
    strips = []
    for row in rows:
        tiles = []
        for one in row.split("+"):
            tiles += figures(g, one, o)
        ims = []
        for M, label, yaw, outfit in tiles:
            im, _ = draw(g, outfit, M, o, None if yaw is None else o["yaw"] + yaw)
            ImageDraw.Draw(im).text((4, 2), label, fill=(20, 20, 20))
            ims.append(im)
            if o["measure"]:
                print("%s %s %s: shoulder %.3f hip %.3f top %.3f" % ((os.path.basename(row), outfit, label) + widths(g, outfit, M, o)))
        s = Image.new("RGB", (sum(i.width for i in ims), ims[0].height))
        x = 0
        for i in ims:
            s.paste(i, (x, 0))
            x += i.width
        ImageDraw.Draw(s).text((4, s.height - 14), " + ".join(r.split("/")[-1] if ".pose" in r else r for r in row.split("+")), fill=(250, 250, 250))
        strips.append(s)
    sheet = Image.new("RGB", (max(s.width for s in strips), sum(s.height for s in strips)))
    y = 0
    for s in strips:
        sheet.paste(s, (0, y))
        y += s.height
    sheet.save(out, quality=88)
    print("saved", out, sheet.size)


if __name__ == "__main__":
    main()
