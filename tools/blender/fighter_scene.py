"""Scene construction: armature, and the character meshes (one skinned object per node) built from the parts list."""
import os
import pickle
import time

import bpy
import numpy as np

from fighter_skeleton import ALL_BONES, bone_table
from parts import CACHE, _hash_code, _module_key, sides

ARM_NAME = "FighterArmature"
SLOTS = ("skin", "cloth_main", "cloth_accent", "wraps", "hair", "eye")      # the game tints the first five; eyes keep their painted colours
PREVIEW = {"skin": (0.60, 0.40, 0.29), "cloth_main": (0.10, 0.12, 0.19), "cloth_accent": (0.55, 0.40, 0.18), "wraps": (0.70, 0.66, 0.57), "hair": (0.03, 0.025, 0.02), "eye": (0.10, 0.08, 0.07)}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.render.fps_base = 1.0
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.scale_length = 1.0


def make_armature():
    table = bone_table()
    arm = bpy.data.armatures.new(ARM_NAME)
    ob = bpy.data.objects.new(ARM_NAME, arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    ebs = {}
    for name in ALL_BONES:
        d = table[name]
        eb = arm.edit_bones.new(name)
        eb.head = d["head"]
        eb.tail = d["tail"]
        eb.align_roll(d["roll"])
        ebs[name] = eb
    for name in ALL_BONES:
        d = table[name]
        if d["parent"]:
            ebs[name].parent = ebs[d["parent"]]
            ebs[name].use_connect = bool(d["connect"])
    bpy.ops.object.mode_set(mode="OBJECT")
    for b in arm.bones:
        b.use_deform = True
        b.inherit_scale = "FULL"
    arm.display_type = "OCTAHEDRAL"
    for pb in ob.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return ob


# ---------------------------------------------------------------------------------------------------------------------
# parts -> packed low-poly data (cached)
# ---------------------------------------------------------------------------------------------------------------------
_BONE_SEGS = None


def outward(V, Q, work=False):
    """True when the faces point away from the nearest bone (majority vote): fixes hand-built sheets."""
    e = np.sort(np.concatenate([Q[:, [i, (i + 1) % Q.shape[1]]] for i in range(Q.shape[1])]), 1)
    if (np.unique(e, axis=0, return_counts=True)[1] > 1).all():         # closed: the signed volume decides
        X = V - V.mean(0)
        f = lambda a, b, c: (X[Q[:, a]] * np.cross(X[Q[:, b]], X[Q[:, c]])).sum()
        return f(0, 1, 2) + (f(0, 2, 3) if Q.shape[1] == 4 else 0.0) > 0
    global _BONE_SEGS
    if _BONE_SEGS is None:
        t = bone_table()
        fl = np.array([1, -1, 1], np.float32)
        _BONE_SEGS = [(np.array(d["head"], np.float32) * fl, np.array(d["tail"], np.float32) * fl) for b, d in t.items()
                      if b.split(".")[0] in ("hips", "spine", "chest", "neck", "head", "upper_arm", "forearm", "hand", "thigh", "shin", "foot")]
    c = V[Q].mean(1)
    n = np.cross(V[Q[:, 1]] - V[Q[:, 0]], V[Q[:, 2]] - V[Q[:, 0]])
    best, vec = np.full(len(c), 1e9), np.zeros_like(c)
    for a, b in _BONE_SEGS:
        if work and max(abs(a[0]), abs(b[0])) > 0.17:            # arms are lifted in the workshop pose
            import skinning as sk
            m = np.array([np.sign(a[0] + b[0]), 1, 1], np.float32)
            a, b = sk.lift((a * m)[None])[0] * m, sk.lift((b * m)[None])[0] * m
        ab = b - a
        t = np.clip((c - a) @ ab / (ab @ ab), 0, 1)
        d = c - a - t[:, None] * ab
        l = np.linalg.norm(d, axis=1)
        m = l < best
        best[m], vec[m] = l[m], d[m]
    return float((n * vec).sum()) > 0


def high_mesh(part, base_only=False):
    """Rimmed and refined sculpt used for baking."""
    import lowpoly as lp
    V, Q, at = part.V, part.Q, part.attrs
    if not outward(V, Q, part.work):
        Q = Q[:, ::-1]
    base = (V, Q, at)
    if base_only:
        return base, None
    if part.rim:
        V, Q, at = lp.add_rim(V, Q, at, part.rim)
    e = np.linalg.norm(V[Q[:, 0]] - V[Q[:, 1]], axis=1).mean()
    soft = 9 if e > 0.0055 else 2          # simulated cloth is coarse: round its quads off, or they show as scales in the normal map
    lv = 0
    if part.face and part.kind == "skin":            # brows, stubble and lips are painted per vertex
        e, soft = 0.0050, 1
    while e > 0.0034 and len(Q) * 4 ** (lv + 1) < 420000:
        e *= 0.5
        lv += 1
    if lv:
        V, Q, at = lp.subdivide(V, Q, at, lv, soft)
    return base, (V, Q, at)


def _part_key(p, V, Q):
    """Cache key of a decimated + unwrapped part: the sculpt, the budget and the cut / focus functions."""
    h = _module_key(("lowpoly",))
    h.update(np.ascontiguousarray(V).tobytes())
    h.update(np.ascontiguousarray(Q).tobytes())
    h.update(repr((p.tris, p.symmetric, p.magnify, p.rim, p.holes) + (("fit",) if p.node != "body" else ())).encode())
    for f in [p.focus] + (list(p.seams) if not isinstance(p.seams, str) else [p.seams]):
        if callable(f):
            _hash_code(h, f.__code__, f.__globals__, set())
        elif isinstance(f, tuple):
            h.update(repr([np.round(np.asarray(x, float), 6).tolist() for x in f[:2]]).encode())
            _hash_code(h, f[2].__code__, f[2].__globals__, set())
        else:
            h.update(repr(f).encode())
    return h.hexdigest()[:12]


def _dump_low(ob):
    me = ob.data
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    tri = np.empty(len(me.polygons) * 3, np.int32)
    me.loops.foreach_get("vertex_index", tri)
    uv = np.empty(len(tri) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv)
    return co.reshape(-1, 3), tri.reshape(-1, 3), uv


def _load_low(name, co, tri, uv):
    me = bpy.data.meshes.new("low_" + name)
    me.from_pydata(co.tolist(), [], tri.tolist())
    me.update()
    me.shade_smooth()
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv)
    ob = bpy.data.objects.new("low_" + name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def visible_faces(low, d, covers, margin=0.030, own_rim=False, gone=None):
    """Mask of the faces of `d` that no cover hides (hidden = straight above it lies a cover, at least `margin` from its edge)."""
    from mathutils.bvhtree import BVHTree
    from scipy.spatial import cKDTree
    P, T = d["co"], d["tri"][:, ::-1]                    # the A frame flips the winding
    a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
    C, N = (a + b + c) / 3, np.cross(b - a, c - a)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
    keep = np.ones(len(T), bool)
    for nm in covers:
        V, Q = low[nm]["co"], low[nm]["tri"][:, ::-1]
        _, first, inv = np.unique(np.round(V, 5), axis=0, return_index=True, return_inverse=True)          # weld the UV cuts
        e = np.sort(np.ravel(inv)[np.concatenate([Q[:, [0, 1]], Q[:, [1, 2]], Q[:, [2, 0]]])], 1)
        u, k = np.unique(e, axis=0, return_counts=True)
        rim = first[np.unique(u[k == 1])]
        arm = [ALL_BONES.index(f"{b}.{s}") for b in ("upper_arm", "forearm") for s in "LR"]
        rim = V[rim[low[nm]["w"][rim][:, arm].sum(1) < 0.6]]         # the end of a sleeve swings away with the arm; the trunk stays covered
        rim = rim[(rim[:, 2] > 1.09) | (rim[:, 2] < 0.95)]          # hems inside the sash never open
        tree, rt = BVHTree.FromPolygons(V.tolist(), Q.tolist()), cKDTree(rim)
        for i in np.nonzero(keep)[0]:
            h = tree.ray_cast((C[i] - N[i] * 0.004).tolist(), N[i].tolist(), 0.080)[0]
            if h is not None and rt.query(np.array(h))[0] > margin and rt.query(C[i])[0] > margin:
                keep[i] = False
    e = np.sort(np.concatenate([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]), 1)
    if own_rim:
        u, k = np.unique(e, axis=0, return_counts=True)
        r = P[np.unique(u[k == 1])]
        keep |= cKDTree(r[r[:, 2] > 1.10]).query(C)[0] < 0.030
    if gone is not None:
        keep &= ~gone(C)
    # tidy border: close pinholes and notches, then drop specks
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    o = np.lexsort(e.T)
    s = np.nonzero((e[o][1:] == e[o][:-1]).all(1))[0]
    i, j = o[s] % len(T), o[s + 1] % len(T)
    A = coo_matrix((np.ones(2 * len(i)), (np.r_[i, j], np.r_[j, i])), shape=(len(T),) * 2).tocsr()
    deg = np.asarray(A.sum(1)).ravel()
    for _ in range(6):
        keep |= A @ keep.astype(float) >= np.minimum(2, deg)
    for state in (False, True):                          # small islands of either kind join their surroundings
        m = np.nonzero(keep == state)[0]
        _, lab = connected_components(A[m][:, m], directed=False)
        n = np.bincount(lab)
        keep[m[n[lab] < 14]] = not state
    return keep


def build_low(parts, log=print):
    """Decimate, cut, unwrap and pack every part.  Returns {part name: dict(co, tri, uv, uv2, w)} (A frame)."""
    import cloth
    import ease
    import lowpoly as lp
    import deform
    deform.skin_matrices()          # these two build scenes of their own when not cached
    lp.proxy_weights()              # builds its own scene when not cached
    clear_scene()
    obs = {}
    all_parts = parts
    derived = [p for p in parts if p.source]
    parts = [p for p in parts if not p.source]
    for p in parts:
        (V, Q, at), _ = high_mesh(p, base_only=True)
        if p.presmooth:
            V = cloth.smooth(V, Q, p.presmooth, 0.5)
            V = V + lp.normals(V, Q) * 0.0010
        if p.kind == "hair" and p.weights is not None and p.name.endswith("_hair"):
            import sculpt_head as sh
            from sdf import sstep
            stand = np.concatenate([sh.head_only(x) for x in np.array_split(np.asarray(V, np.float32), 1 + len(V) // 200000)])
            V = V + lp.normals(V, Q) * (0.0022 if p.name == "vane_hair" else 0.0003 + 0.0019 * sstep(0.0010, 0.0060, stand)[:, None])      # flat facets must not cut into the scalp; at the hairline they do, that is its edge
        if p.proxy is not None:
            V, Q = p.proxy
            if not outward(V, Q, p.work):
                Q = Q[:, ::-1]
        path = os.path.join(CACHE, f"part_{p.name}_{_part_key(p, V, Q)}.pkl")
        if os.path.exists(path):
            obs[p.name] = _load_low(p.name, *pickle.load(open(path, "rb")))
            continue
        # seams and rims add triangles after decimation: outfit parts aim lower until they meet their budget
        budget, tries = p.tris, 4 if p.node != "body" else 1
        for k in range(tries):
            ob = lp.decimate(p, V, Q, at)
            lp.cut_and_unwrap(ob, p)
            n = len(ob.data.polygons)
            if n <= budget * 1.03 or k == tries - 1:
                break
            p.tris = max(int(p.tris * budget / n * 0.98), 24)
            bpy.data.objects.remove(ob, do_unlink=True)
        p.tris = budget
        obs[p.name] = ob
        pickle.dump(_dump_low(ob), open(path, "wb"), protocol=4)
        log(f"[low] {p.name:16s} {len(Q) * (Q.shape[1] - 2):7d} -> {len(ob.data.polygons):5d} tris")
    out = {}
    for atlas in dict.fromkeys(p.atlas for p in parts):
        its = [p for p in parts if p.atlas == atlas]
        used, dens = lp.pack([(obs[p.name], p.density) for p in its])
        log(f"[pack] {atlas}: {used * 100:.0f} % used, " + ", ".join(f"{p.name} {1000 * d / 1024:.2f}" for p, d in zip(its, dens)) + " mm/texel")
    for p in parts:
        me = obs[p.name].data
        n = len(me.polygons)
        co = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get("co", co)
        tri = np.empty(n * 3, np.int32)
        me.loops.foreach_get("vertex_index", tri)
        uv, uv2 = np.empty(n * 6, np.float32), np.empty(n * 6, np.float32)
        me.uv_layers[0].data.foreach_get("uv", uv)
        me.uv_layers[1].data.foreach_get("uv", uv2)
        P = lp.from_bl(co.reshape(-1, 3))
        T = tri.reshape(-1, 3)
        if p.weights == "body":
            W = lp.body_weights(P, T, p.relax)
        elif p.weights == "hand":
            W = lp.hand_weights(P)
        elif p.weights == "hand_wrap":
            W = lp.hand_weights(P)
            # the palm band never follows the fingers, only the ball of the thumb a little
            B = lp.ALL_BONES
            for i, b in enumerate(B):
                if b.startswith("finger") or b == "thumb_2.L":
                    W[:, B.index("hand.L")] += W[:, i]
                    W[:, i] = 0
        else:
            W = p.weights(P, T)
        W = lp.limit(np.array(W, np.float32))
        d = dict(co=P, tri=T, uv=uv.reshape(-1, 2), uv2=uv2.reshape(-1, 2), w=W)
        if p.work:                      # modelled with the arms lifted: skin it back into the rest pose of the rig
            import skinning as sk
            nw = np.empty(len(P) * 3, np.float32)
            me.vertices.foreach_get("normal", nw)
            A = sk._affine(W)[:, :, :3]
            nr = np.linalg.solve(A, lp.from_bl(nw.reshape(-1, 3))[..., None].astype(float))[..., 0]
            d.update(co=sk.unpose(P, W), work=P, nwork=lp.from_bl(nw.reshape(-1, 3)), nrm=(nr / np.linalg.norm(nr, axis=1, keepdims=True)).astype(np.float32))
        if p.warp:
            d.update(co=p.warp(P), work=P)          # `work` = the shape the maps are baked on
        out[p.name] = d
        ease.ease(p, d, log)
    for p in parts:
        if p.sewn_to:                               # goes wherever the cloth goes that it is sewn to
            c = out[p.sewn_to]
            i, w = lp.nearest(c["co"], out[p.name]["co"], 5)
            out[p.name]["w"] = lp.limit((c["w"][i] * w[..., None]).sum(1).astype(np.float32))
    for p in derived:
        d = out[p.source]
        if not hasattr(p, "hidden_by"):             # the same piece once more
            out[p.name] = dict(d)
            continue
        m = visible_faces(out, d, p.hidden_by, p.margin, p.own_rim, p.gone)
        c = np.repeat(m, 3)
        u, inv = np.unique(d["tri"][m], return_inverse=True)
        out[p.name] = dict(co=d["co"][u], tri=np.reshape(inv, (-1, 3)).astype(np.int32), uv=d["uv"][c], uv2=d["uv2"][c], w=d["w"][u])
        log(f"[low] {p.name:16s} {len(m)} -> {int(m.sum())} faces in sight")
    for p in all_parts:
        if p.sink:
            d = out[p.name]
            d["co"] = (d["co"] - lp.normals(d["co"], d["tri"][:, ::-1]) * p.sink(d["co"])[:, None]).astype(np.float32)
    import sculpt_woman as sw
    for p in all_parts:                             # the second body, last: maps, weights and what hides what are common to both
        if p.figure:
            d, throat = out[p.name], p.figure != "head"
            if "nrm" in d:
                d["nrm"] = sw.figure_normals(d["co"], d["nrm"], d["w"], throat)
            d.update(co=sw.figure(d["co"], d["w"], throat), work=d.get("work", d["co"]))
    return out


def low_object(name, d, slot):
    """Single-part object in the A frame -> Blender, for baking."""
    import clay
    ob = clay.mesh_object(name, d.get("work", d["co"]), d["tri"][:, ::-1])
    # mesh_object flips the winding once more, so loops come out in the stored order
    me = ob.data
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", d["uv"].ravel())
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    me.materials.append(m)
    return ob


def make_materials(tex_dir=None):
    mats = {}

    def get(slot, atlas, two):
        key = (slot, atlas, two)
        if key in mats:
            return mats[key]
        m = bpy.data.materials.new(f"{slot}@{atlas}")
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*PREVIEW[slot], 1)
        b.inputs["Roughness"].default_value = 0.85
        m.diffuse_color = (*PREVIEW[slot], 1)
        m.use_backface_culling = not two
        mats[key] = m
        return m
    return get


def make_node_object(name, items, arm_ob, get_mat):
    """items: [(part, low dict)].  Joins the parts (and mirrored copies) into one skinned object."""
    import lowpoly as lp
    co, tri, uv, uv2, W, mi, nrm = [], [], [], [], [], [], []
    slots = []
    n = 0
    two = {}
    for p, _ in items:
        two[(p.slot, p.atlas)] = two.get((p.slot, p.atlas), False) or p.two_sided
    order = sorted({(p.slot, p.atlas) for p, _ in items}, key=lambda k: (SLOTS.index(k[0]), k[1]))
    for p, d in items:
        for side in sides(p):
            P, T, u, u2, w = d["co"], d["tri"], d["uv"], d["uv2"], d["w"]
            _, one = np.unique(np.sort(T, axis=1), axis=0, return_index=True)          # the odd doubled face left by decimation
            if len(one) < len(T):
                one = np.sort(one)
                T, u, u2 = T[one], u.reshape(-1, 3, 2)[one].reshape(-1, 2), u2.reshape(-1, 3, 2)[one].reshape(-1, 2)
            if side:
                P = P * np.array([-1, 1, 1], np.float32)
                T = T[:, ::-1]
                u, u2 = u.reshape(-1, 3, 2)[:, ::-1].reshape(-1, 2), u2.reshape(-1, 3, 2)[:, ::-1].reshape(-1, 2)
                w = lp.mirror_weights(w)
            nn = d.get("nrm", np.zeros_like(P))
            nrm.append(nn * np.array([-1, 1, 1], np.float32) if side else nn)
            co.append(P)
            tri.append(T + n)
            uv.append(u)
            uv2.append(u2)
            W.append(w)
            mi += [order.index((p.slot, p.atlas))] * len(T)
            n += len(P)
    co, tri = np.concatenate(co), np.concatenate(tri)
    me = bpy.data.meshes.new(name)
    B = co.copy()
    B[:, 1] *= -1
    me.from_pydata(B.tolist(), [], tri.tolist())
    me.update()
    me.shade_smooth()
    for k in order:
        me.materials.append(get_mat(k[0], k[1], two[k]))
    me.polygons.foreach_set("material_index", np.array(mi, np.int32))
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.concatenate(uv).ravel())
    me.uv_layers.new(name="Detail").data.foreach_set("uv", np.concatenate(uv2).ravel())
    N = np.concatenate(nrm)
    if np.abs(N).max() > 0:             # cloth modelled in the workshop pose keeps the normals it was baked with (0 = automatic)
        N[:, 1] *= -1
        auto = np.empty(len(N) * 3, np.float32)
        me.vertices.foreach_get("normal", auto)
        N = np.where(np.linalg.norm(N, axis=1, keepdims=True) > 0.5, N, auto.reshape(-1, 3))
        me.normals_split_custom_set_from_vertices(N.tolist())
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    W = np.concatenate(W)
    for b in ALL_BONES:
        ob.vertex_groups.new(name=b)
    vi, bi = np.nonzero(W > 0)
    for v, b in zip(vi.tolist(), bi.tolist()):
        ob.vertex_groups[b].add([v], float(W[v, b]), "REPLACE")
    ob.parent = arm_ob
    ob.modifiers.new("Armature", "ARMATURE").object = arm_ob
    return ob


def build_scene(parts, low):
    clear_scene()
    arm = make_armature()
    get = make_materials()
    obs = {}
    for node in dict.fromkeys(p.node for p in parts if p.node != "shared"):
        nm = {"body": "FighterMesh", "woman": "WomanMesh"}.get(node, node)
        obs[nm] = make_node_object(nm, [(p, low[p.name]) for p in parts if p.node == node], arm, get)
    return arm, obs
