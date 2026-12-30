"""The small things of a court that can fall, break and swing (game/presentation/vfx/loose_field.gd): jars, pots, tiles, splits, staves, hanging lanterns.

They are built and baked where they stand like everything else. While `thing(...)` or `hanging(...)` is open the kit notes which pieces belong to one of them;
after the bake split() takes these out of the wall meshes and makes two meshes a side of them, with every vertex and its light as it was:

  <side>__loose     clay, glaze, wood in one surface.  UV2.x: which of the four skins (SKINS), UV2.y: number of the thing, STATIC: never moves
  <side>__lantern   bronze and panes in one surface.   UV2.x: 1 on a pane, UV2.y: number of the lantern, STATIC: fittings that do not swing

and what the game has to know of them: game/assets/environment/<court>_loose.tres (metadata `things`, `lanterns`: numbers as in THING and LANTERN).
Because the kit builds the same vertices in the same order, --keep-light works after changes here.
"""
import contextlib
import math
import os
import numpy as np
from texlib import ROOT

SIDES = ("north", "east", "south", "west")      # as ArenaView.SIDE_NAMES
SKINS = {"clay": 0, "glaze": 1, "wood": 2, "oak": 3}
STATIC = 63                 # shader arrays: 63 things and 31 lanterns a side at most
STATIC_LANTERN = 31
THING = ("side", "index", "kind", "u", "y", "w", "r", "h", "u0", "u1", "w0", "w1", "sky", "bounce", "lamp", "tone", "skin", "fill")
LANTERN = ("side", "index", "x", "y", "z", "long", "swing")      # side 4: over the court
KINDS = {"pot": 0, "bowls": 1, "tile": 2, "split": 3, "stave": 4, "jar": 5}
FILLS = {"": 0, "water": 1, "ash": 2}
# small rests of a material that nothing else on that side uses: they go into the loose or the lantern mesh too, and a draw is saved
REST = {"lab": ("wood",), "cistern": ("clay",), "kiln": ("glaze",)}


def _mark(k):
    return {q: len(p.v) for q, p in k.parts.items()}


@contextlib.contextmanager
def _note(k, what):
    before = _mark(k)
    yield what
    what["pieces"] = {q: range(before.get(q, 0), len(p.v)) for q, p in k.parts.items() if len(p.v) > before.get(q, 0)}


@contextlib.contextmanager
def thing(k, F, kind, u, y, w, r, h, room, fill="", skin=None):
    """What is built inside is one loose thing whose foot stands at (u, y, w): r half its width, h its height. room: (u0, u1, w0, w1), the board or
    floor it stands on, w0 its front edge."""
    with _note(k, dict(zone=k.zone, F=F, kind=kind, u=u, y=y, w=w, r=r, h=h, room=room, fill=fill, skin=skin)) as t:
        yield t
    k.__dict__.setdefault("things", []).append(t)


@contextlib.contextmanager
def hanging(k, F, u, y, w, long, swing=1.0):
    """What is built inside hangs from (u, y, w); swing 0: it stands, and can only go out."""
    if k.__dict__.get("_hung"):
        yield None
        return
    k._hung = True
    with _note(k, dict(zone=k.zone, at=F.p(u, y, w), long=long, swing=swing)) as t:
        yield t
    k._hung = False
    k.__dict__.setdefault("hung", []).append(t)


def _fan(ring, n, c, uv):
    """A disc over a ring of points (first = last), facing n."""
    m = ring.mean(0)
    v = np.vstack([ring, m]); f = [(i, i + 1, len(ring)) for i in range(len(ring) - 1)]
    if np.dot(np.cross(v[1] - v[0], m - v[0]), n) < 0:
        f = [(a, c_, b) for a, b, c_ in f]
    return v, np.broadcast_to(n, v.shape), v[:, [0, 2]] * uv, np.broadcast_to(c, (len(v), 4)), np.array(f)


def _closed(t, pieces):
    """What nobody could see while it stood: the underside of a pot, the dark in its neck, the back of a split."""
    out = []
    for skin, v, n, uv, c, f in pieces:
        seg = 13 if t["kind"] == "jar" else 10
        if t["kind"] in ("pot", "jar", "bowls") and len(v) % seg == 0:
            rings = v.reshape(-1, seg, 3); col = c.reshape(-1, seg, 4)
            if np.ptp(rings[0], 0).max() > 0.02:
                out.append((skin, *_fan(rings[0], np.array([0, -1.0, 0]), col[0].mean(0) * [0.8, 0.8, 0.8, 1], 1.0)))
            if t["kind"] != "bowls":
                out.append((skin, *_fan(rings[-1] - [0, 0.012, 0], np.array([0, 1.0, 0]), col[-1].mean(0) * [0.10, 0.10, 0.10, 0.0], 1.0)))
        elif t["kind"] == "tile":
            F = t["F"]; q = np.stack([(v - F.o) @ F.u, v[:, 1], (v - F.o) @ F.w], -1); a, b = q.min(0), q.max(0)
            for face, nn in (([(a[0], a[1], b[2]), (b[0], a[1], b[2]), (b[0], b[1], b[2]), (a[0], b[1], b[2])], F.w), ([(a[0], a[1], a[2]), (b[0], a[1], a[2]), (b[0], a[1], b[2]), (a[0], a[1], b[2])], np.array([0, -1.0, 0]))):
                p = np.array([F.p(*x) for x in face]); ff = np.array([(0, 1, 2), (0, 2, 3)])
                ff = ff if np.cross(p[1] - p[0], p[2] - p[0]) @ nn > 0 else ff[:, ::-1]
                out.append((skin, p, np.broadcast_to(nn, (4, 3)), np.array(face)[:, :2], np.broadcast_to(c.mean(0) * [0.5, 0.5, 0.5, 1], (4, 4)), ff))
        elif t["kind"] == "split" and skin == SKINS["oak"]:
            back = v + t["F"].w * t["deep"]
            out.append((skin, back, -n, uv, c * [0.5, 0.5, 0.5, 1], f[:, ::-1]))
            low = np.argsort(v[:, 1])[:2]
            a, b = v[low[0]], v[low[1]]
            q = np.array([a, b, b + t["F"].w * t["deep"], a + t["F"].w * t["deep"]])
            ff = np.array([(0, 1, 2), (0, 2, 3)])
            if np.cross(q[1] - q[0], q[2] - q[0])[1] > 0:
                ff = ff[:, ::-1]
            out.append((SKINS["wood"], q, np.broadcast_to([0, -1.0, 0], (4, 3)), np.array([(0, 0), (0.15, 0), (0.15, 0.4), (0, 0.4)]), np.broadcast_to(c.mean(0) * [0.5, 0.5, 0.5, 1], (4, 4)), ff))
    return out


def _piece(part, light, i, starts):
    s, n = starts[i], len(part.v[i])
    c = np.stack([np.clip(light["sky"][s:s + n], 0, 1), np.clip(light["bounce"][s:s + n] * 2, 0, 1), np.clip(light["lamp"][s:s + n], 0, 1), np.clip(part.t[i], 0, 1)], -1)
    return part.v[i], part.n[i], part.uv[i], c, part.f[i] - s


def split(k, name, light):
    """-> meshes [(node name, v, n, uv, uv2, col, f)]; the kit's own parts lose what is in them, their light with it. Writes <name>_loose.tres."""
    court = name.replace("court_", "")
    things, hung = k.__dict__.get("things", []), k.__dict__.get("hung", [])
    taken, meshes, rows, lamps = {}, {}, [], []
    full = lambda key: light.get(key) or {c: np.full(k.parts[key].count, d) for c, d in (("sky", 1.0), ("bounce", 0.0), ("lamp", 0.0))}
    starts = {q: np.concatenate([[0], np.cumsum([len(v) for v in p.v])]) for q, p in k.parts.items()}

    def put(node, first, index, v, n, uv, c, f):
        meshes.setdefault(node, []).append((v, n, uv, np.stack([np.broadcast_to(np.asarray(first, float), len(v)), np.full(len(v), float(index))], -1), c, f))
    count = {}
    for t in things:
        side = SIDES.index(t["zone"]); i = count.get(side, 0); count[side] = i + 1
        assert i < STATIC, "too many loose things on one side"
        got = []
        for q, rng in t["pieces"].items():
            taken.setdefault(q, set()).update(rng)
            got += [(SKINS[q[1]], *_piece(k.parts[q], full(q), j, starts[q])) for j in rng]
        for skin, v, n, uv, c, f in got + _closed(t, got):
            put(t["zone"] + "__loose", skin, i, v, n, uv, c, f)
        mean = np.concatenate([g[4] for g in got]).mean(0)
        rows.append([side, i, KINDS[t["kind"]], t["u"], t["y"], t["w"], t["r"], t["h"], *t["room"], *mean, got[0][0], FILLS[t["fill"]]])
    count = {}
    for t in hung:
        z = t["zone"]; i = count.get(z, 0); count[z] = i + 1
        assert i < STATIC_LANTERN, "too many lanterns on one side"
        for q, rng in t["pieces"].items():
            taken.setdefault(q, set()).update(rng)
            for j in rng:
                v, n, uv, c, f = _piece(k.parts[q], full(q), j, starts[q])
                if q[1] == "iron":
                    c = c * [1, 1, 1, 0]
                put(z + "__lantern", float(q[1] == "lamp"), i, v, n, uv, c, f)
        lamps.append([SIDES.index(z) if z in SIDES else 4, i, *t["at"], t["long"], t["swing"]])
    for (z, mat), p in list(k.parts.items()):
        gone = taken.get((z, mat), set())
        rest = [j for j in range(len(p.v)) if j not in gone]
        node = z + "__loose" if z + "__loose" in meshes and mat in REST[court] else z + "__lantern" if z + "__lantern" in meshes and mat in ("bronze", "lamp") else None
        if not gone and node is None:
            continue
        l = full((z, mat))
        if node is not None:
            for j in rest:
                v, n, uv, c, f = _piece(p, l, j, starts[(z, mat)])
                put(node, SKINS[mat] if mat in SKINS else float(mat == "lamp"), STATIC if node.endswith("loose") else STATIC_LANTERN, v, n, uv, c, f)
            rest = []
        if not rest:
            del k.parts[(z, mat)]; light.pop((z, mat), None)
            continue
        at = np.concatenate([np.arange(starts[(z, mat)][j], starts[(z, mat)][j + 1]) for j in rest])
        if (z, mat) in light:
            light[(z, mat)] = {c: a[at] for c, a in l.items()}
        old, st = (p.v, p.n, p.uv, p.t, p.x, p.f), starts[(z, mat)]
        p.v, p.n, p.uv, p.t, p.x, p.f, p.count = [], [], [], [], [], [], 0
        for j in rest:
            for a, b in zip((p.v, p.n, p.uv, p.t, p.x), old):
                a.append(b[j])
            p.f.append(old[5][j] - st[j] + p.count); p.count += len(old[0][j])
    out = []
    for node, ps in meshes.items():
        off = np.concatenate([[0], np.cumsum([len(q[0]) for q in ps])])
        v, n, uv, uv2, c = (np.concatenate([np.asarray(q[i], float) for q in ps]) for i in range(5))
        out.append((node, v, n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-9), uv, uv2, c, np.concatenate([q[5] + o for q, o in zip(ps, off)])))
    num = lambda rows: ", ".join(("%.4f" % x).rstrip("0").rstrip(".") if abs(x) >= 5e-5 else "0" for r in rows for x in r)
    path = os.path.join(ROOT, "game", "assets", "environment", name + "_loose.tres")
    open(path, "w").write('[gd_resource type="Resource" format=3]\n\n; written by tools/blender_env/loose.py; do not edit\n\n[resource]\nmetadata/things = PackedFloat32Array(%s)\nmetadata/lanterns = PackedFloat32Array(%s)\n' % (num(rows), num(lamps)))
    print("loose things", len(rows), "lanterns", len(lamps), {q[0]: len(q[6]) for q in out}, flush=True)
    return out
