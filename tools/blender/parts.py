"""Part registry: every sculpted piece of the fighter, with everything the low-poly / UV / weight / bake stages need."""
import hashlib
import inspect
import os
import pickle
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
MIGRATE = bool(os.environ.get('MIGRATE'))
CACHE = os.path.abspath(os.path.join(HERE, "..", "..", "build", "fighter_cache"))


class Part:
    """One sculpted piece.

    name    unique name            node    'body' or 'outfit_<id>_<part>' (= MeshInstance3D in the glb)
    slot    material slot          atlas   texture set
    kind    surface look (textures.py)     tris  triangle budget of the low-poly version
    seams   [(point, normal, filter(P) -> bool)] planes along which the UVs are cut (A frame), or 'auto' = sharp edges
    weights 'body' (proxy heat weights), 'hand', {bone: w} or a callable P -> {bone: array}
    density texel density multiplier       two_sided  open cloth seen from both sides
    """

    def __init__(self, name, V, Q, slot, atlas, kind, tris, node="body", seams=(), weights="body", density=1.0,
                 two_sided=False, attrs=None, symmetric=False, relax=0, shade=1.0, rim=0.0, focus=None, magnify=None, presmooth=0, proxy=None, work=False, holes=0, face=None, warp=None, ao_self=False, source=None, figure=None):
        self.name, self.V, self.Q = name, np.asarray(V, np.float32), np.asarray(Q)
        self.slot, self.atlas, self.kind, self.tris, self.node = slot, atlas, kind, tris, node
        self.seams, self.weights, self.density, self.two_sided = seams if isinstance(seams, str) else list(seams), weights, density, two_sided
        self.attrs = attrs or {}
        self.symmetric, self.relax, self.shade, self.rim = symmetric, relax, shade, rim
        self.mirror = False         # also build the right-hand copy (shares the UVs); 'only': the right-hand copy alone
        self.focus = focus          # callable P -> [0..1]: where the low poly keeps more triangles
        self.presmooth = presmooth  # smoothing passes before decimation: bands and pleats then come from the normal map only
        self.proxy = proxy          # (V, Q) manifold stand-in to decimate instead of the sculpt
        self.work = work            # modelled with the arms lifted (skinning.py): weights are evaluated there, then unposed
        self.holes = holes          # close gaps of up to this many edges in the low poly
        self.face = face            # faces.py: whose face this is (painting)
        self.warp = warp            # P -> P, applied to the finished low poly after baking and weighting
        self.ao_self = ao_self      # occlusion only from the piece itself (loose ends that move about)
        self.source = source        # no sculpt of its own: a cut-down copy of that part (same maps, same UVs)
        self.sewn_to = None         # name of the part whose finished weights this one takes over
        self.worn = 1.0             # how strongly folds are bleached and shaded in the dye: white cloth needs it, or the sun leaves nothing of them
        self.sink = None            # P -> m the finished piece lies deeper, where a layer over it needs the room
        self.figure = figure        # whose body it lies on: None the men's, 'woman': bent over sculpt_woman.figure() at the very end
        self.magnify = magnify      # (centre, radius m, factor): extra texel density around a point (the face)


def sides(p):
    """0: as sculpted, 1: mirrored to the right."""
    return (1,) if p.mirror == "only" else (0, 1) if p.mirror else (0,)


def _module_key(mods):
    h = hashlib.sha1()
    for m in mods:
        h.update(open(os.path.join(HERE, m + ".py"), "rb").read())
    return h


def _const(v):
    """Stable text for the module constants a sculpt function uses."""
    if isinstance(v, np.ndarray):
        return repr(np.round(v.astype(float), 7).tolist())
    if isinstance(v, (int, float, str, bool, tuple, list, dict)):
        return repr(v)
    return None


def _hash_code(h, code, scope, seen):
    """Hash a function's byte code plus, recursively, the helpers and constants it uses from its own module."""
    h.update(code.co_code)
    for c in code.co_consts:
        if hasattr(c, "co_code"):
            _hash_code(h, c, scope, seen)
        else:
            h.update(repr(c).encode())
    for n in code.co_names:
        if n in seen or n not in scope:
            continue
        seen.add(n)
        v = scope[n]
        v = getattr(v, "__wrapped__", v)
        if inspect.isfunction(v) and v.__globals__ is scope:
            _hash_code(h, v.__code__, scope, seen)
        elif not inspect.isfunction(v):
            t = _const(v)
            if t:
                h.update((n + t).encode())


def cached(mods=()):
    """Decorator: cache the return value of a sculpt/sim function, keyed by its own code (with the helpers and constants it
    uses from its module) and the source of the listed modules."""
    def deco(fn):
        base = _module_key(mods)            # taken at import time: the key always matches the code that runs
        old = base.copy()
        old.update(inspect.getsource(fn).encode())

        def run(*a):
            h = base.copy()
            _hash_code(h, fn.__code__, fn.__globals__, set())
            h.update(repr(a).encode())
            p = os.path.join(CACHE, f"{fn.__name__}_{h.hexdigest()[:12]}.pkl")
            if MIGRATE and fn.__name__ != "shoes" and not os.path.exists(p):
                o = old.copy()
                o.update(repr(a).encode())
                o = os.path.join(CACHE, f"{fn.__name__}_{o.hexdigest()[:12]}.pkl")
                if os.path.exists(o):
                    os.link(o, p)
            if os.path.exists(p):
                return pickle.load(open(p, "rb"))
            r = fn(*a)
            os.makedirs(CACHE, exist_ok=True)
            pickle.dump(r, open(p + ".tmp", "wb"), protocol=4)
            os.replace(p + ".tmp", p)
            print(f"[sculpt] {fn.__name__}{a}", file=sys.stderr, flush=True)
            return r
        run.__name__ = fn.__name__
        run.__wrapped__ = fn
        return run
    return deco
