"""High-poly sculpt -> game mesh: rims, decimation, UV seams, unwrap, atlas packing, skin weights."""
import math

import bmesh
import bpy
import numpy as np

import clay
import sculpt_body as sb
import sculpt_head as sh
import sdf
from cloth import smooth
from garment_util import mirror
from fighter_skeleton import ALL_BONES, BONE_ORDER, HAIR_CHAIN, SASH_L, SASH_R, hand_pts
from parts import cached
from sdf import F, smin, sstep


# --- mesh helpers ---------------------------------------------------------------------------------------------------
def normals(V, Q):
    """Smooth vertex normals (area weighted)."""
    if Q.shape[1] == 4:
        n = np.cross(V[Q[:, 2]] - V[Q[:, 0]], V[Q[:, 3]] - V[Q[:, 1]])
    else:
        n = np.cross(V[Q[:, 1]] - V[Q[:, 0]], V[Q[:, 2]] - V[Q[:, 0]])
    N = np.zeros_like(V)
    for k in range(Q.shape[1]):
        np.add.at(N, Q[:, k], n)
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


def boundary_edges(Q):
    k = Q.shape[1]
    e = np.concatenate([Q[:, [i, (i + 1) % k]] for i in range(k)])
    s = np.sort(e, axis=1)
    u, inv, c = np.unique(s, axis=0, return_inverse=True, return_counts=True)
    return e[c[inv.ravel()] == 1]


def add_rim(V, Q, attrs, depth):
    """Turn the hem of an open sheet inwards (two strips), so that cloth has visible thickness."""
    N = normals(V, Q)
    e = boundary_edges(Q)
    if not len(e):
        return V, Q, attrs
    b = np.unique(e)
    m = {int(v): i for i, v in enumerate(b)}
    # direction pointing back into the sheet at the boundary
    from collections import defaultdict
    inw = np.zeros((len(b), 3))
    nb = defaultdict(list)
    for i, j in e:
        nb[int(i)].append(int(j))
        nb[int(j)].append(int(i))
    onb = np.zeros(len(V), bool)
    onb[b] = True
    cen = V[Q].mean(1)
    cnt = np.zeros(len(b))
    for k in range(Q.shape[1]):
        msk = onb[Q[:, k]]
        idx = np.array([m[int(v)] for v in Q[msk, k]], int)
        np.add.at(inw, idx, cen[msk] - V[Q[msk, k]])
        np.add.at(cnt, idx, 1)
    inw /= np.maximum(cnt, 1)[:, None]
    inw /= np.maximum(np.linalg.norm(inw, axis=1, keepdims=True), 1e-9)
    n = N[b]
    r1 = V[b] - n * depth
    r2 = V[b] - n * depth + inw * depth * 2.2
    n0 = len(V)
    V2 = np.concatenate([V, r1, r2]).astype(F)
    a = np.array([m[int(i)] for i in e[:, 0]])
    c = np.array([m[int(i)] for i in e[:, 1]])
    q1 = np.stack([e[:, 1], e[:, 0], n0 + a, n0 + c], 1)
    k = len(b)
    q2 = np.stack([n0 + c, n0 + a, n0 + k + a, n0 + k + c], 1)
    at = {}
    for nm, v in attrs.items():
        at[nm] = np.concatenate([v, v[b], v[b]])
    at["rim"] = np.concatenate([np.zeros(n0), np.ones(k), np.ones(k)]).astype(F)
    if Q.shape[1] == 3:
        q1 = np.concatenate([q1[:, [0, 1, 2]], q1[:, [0, 2, 3]]])
        q2 = np.concatenate([q2[:, [0, 1, 2]], q2[:, [0, 2, 3]]])
    return V2, np.concatenate([Q, q1, q2]), at


def low_rim(ob, depth, name):
    """The turned-in hem of the game mesh: one clean strip along the open edges of the decimated sheet."""
    me = ob.data
    co = np.empty(len(me.vertices) * 3, F)
    me.vertices.foreach_get("co", co)
    T = np.empty(len(me.polygons) * 3, np.int32)
    me.loops.foreach_get("vertex_index", T)
    V, T = from_bl(co.reshape(-1, 3)), T.reshape(-1, 3)[:, ::-1]
    n0 = len(V)
    V2, T2, at = add_rim(V, T, {}, depth)
    k = (len(V2) - n0) // 2
    if k <= 0:
        return ob
    V2[n0:n0 + k] = V2[n0:n0 + k] * 0.55 + V2[n0 + k:] * 0.45        # one slanted strip instead of two
    T2 = T2[(T2 < n0 + k).all(1)]
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me)
    return clay.mesh_object("low_" + name, V2[:n0 + k], T2)


def subdivide(V, Q, attrs, levels=1, soft=2):
    """Quad midpoint subdivision followed by light smoothing (attributes are interpolated)."""
    for _ in range(levels):
        e = np.concatenate([Q[:, [i, (i + 1) % 4]] for i in range(4)])
        s = np.sort(e, axis=1)
        u, inv = np.unique(s, axis=0, return_inverse=True)
        inv = inv.ravel().reshape(4, -1).T
        n, ne = len(V), len(u)
        Vn = np.concatenate([V, V[u].mean(1), V[Q].mean(1)])
        attrs = {k: np.concatenate([a, a[u].mean(1), a[Q].mean(1)]) for k, a in attrs.items()}
        c = n + ne + np.arange(len(Q))
        E = n + inv
        Q = np.concatenate([np.stack([Q[:, i], E[:, i], c, E[:, i - 1]], 1) for i in range(4)])
        V = Vn.astype(F)
        if soft:
            fix = np.ones(len(V), F)
            fix[np.unique(boundary_edges(Q))] = 0.0
            V = smooth(V, Q, soft, 0.5, fix)
    return V, Q, attrs


def curvature(V, Q, it=3):
    """Signed relative convexity per vertex (> 0 on ridges), scale free."""
    N = normals(V, Q)
    S = smooth(V, Q, it, 0.5)
    e = np.linalg.norm(V[Q[:, 0]] - V[Q[:, 1]], axis=1).mean()
    return ((V - S) * N).sum(1) / e


# --- low poly -------------------------------------------------------------------------------------------------------
def from_bl(co):
    co = np.array(co, F)
    co[:, 1] *= -1
    return co


def decimate(part, V, Q, attrs):
    """Returns a bpy object (triangles) of roughly part.tris triangles."""
    ob = clay.mesh_object("low_" + part.name, V, Q)
    me = ob.data
    ratio = part.tris / (len(Q) * (Q.shape[1] - 2))
    if ratio < 1.0:
        md = ob.modifiers.new("Decimate", "DECIMATE")
        md.ratio = ratio
        md.use_collapse_triangulate = True
        if part.symmetric:
            md.use_symmetry = True
            md.symmetry_axis = "X"
        if part.focus is not None:
            w = np.clip(1.0 - part.focus(V), 0.02, 1.0)
            vg = ob.vertex_groups.new(name="dens")
            q = np.round(w, 2)
            for x in np.unique(q):
                vg.add(np.nonzero(q == x)[0].tolist(), float(x), "REPLACE")
            md.vertex_group = "dens"
            md.vertex_group_factor = 1.0
        dg = bpy.context.evaluated_depsgraph_get()
        me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        ob.vertex_groups.clear()
        ob.data = me2
        bpy.data.meshes.remove(me)
    elif Q.shape[1] == 4:
        md = ob.modifiers.new("Tri", "TRIANGULATE")
        me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        ob.modifiers.clear()
        ob.data = me2
        bpy.data.meshes.remove(me)
    return low_rim(ob, part.rim, part.name) if part.rim else ob


def _stretch(me):
    """(spread of the texel density over the surface: 95th / 5th percentile by area, the UVs)."""
    n = len(me.loops)
    uv = np.empty(n * 2, F)
    me.uv_layers[0].data.foreach_get("uv", uv)
    t = uv.reshape(-1, 3, 2)
    a, b = t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]
    A = np.array([p.area for p in me.polygons])
    r = np.sqrt(np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]) / 2 / np.maximum(A, 1e-12))
    o = np.argsort(r)
    c = np.cumsum(A[o]) / A.sum()
    lo, hi = r[o[np.searchsorted(c, 0.05)]], r[o[min(np.searchsorted(c, 0.95), len(o) - 1)]]
    return float(hi / max(lo, 1e-9)), uv


def close_gaps(bm):
    """Tidying slivers away can open a garment again by a triangle or two: close every open ring of three or four edges."""
    open_at = {}
    for e in bm.edges:
        if len(e.link_faces) == 1:
            for v in e.verts:
                open_at.setdefault(v, set()).add(e.other_vert(v))
    for a in list(open_at):
        for b in list(open_at[a]):
            for c in open_at[b] - {a}:
                for ring in ([(a, b, c)] if c in open_at[a] else [(a, b, c, d) for d in (open_at[c] & open_at[a]) - {b}]):
                    es = [bm.edges.get((ring[i], ring[(i + 1) % len(ring)])) for i in range(len(ring))]
                    if any(e is None or len(e.link_faces) != 1 for e in es):
                        continue
                    l = es[0].link_loops[0]          # wind it like its neighbour
                    f = bm.faces.new(ring[::-1] if l.vert is ring[0] else ring)
                    f.normal_update()
                    if len(ring) == 4:
                        bmesh.ops.triangulate(bm, faces=[f])


def cut_and_unwrap(ob, part):
    """Insert the garment seams as edge loops, mark them, unwrap."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    seen, dup = set(), []                       # collapse decimation can leave doubled or folded faces behind
    for f in bm.faces:
        k = frozenset(f.verts)
        if k in seen or len(k) < 3:
            dup.append(f)
        seen.add(k)
    bmesh.ops.delete(bm, geom=dup, context="FACES")
    drop_crumbs(bm)
    if part.holes:
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if len(e.link_faces) == 1], sides=part.holes)
    if part.kind == "hair":
        bmesh.ops.split_edges(bm, edges=[e for e in bm.edges if len(e.link_faces) > 2])          # pinched sheets cannot be unrolled
    A = lambda v: np.array([v.x, -v.y, v.z], F)
    marked = []
    auto = isinstance(part.seams, str)
    side = [] if auto else [x for x in part.seams if callable(x)]
    for (p, n, flt) in ([] if auto else [x for x in part.seams if not callable(x)]):
        p, n = np.array(p, float), np.array(n, float) / np.linalg.norm(n)
        faces = [f for f in bm.faces if flt(A(f.calc_center_median())[None])[0]]
        geom = list({v for f in faces for v in f.verts}) + list({e for f in faces for e in f.edges}) + faces
        bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0016, plane_co=(p[0], -p[1], p[2]), plane_no=(n[0], -n[1], n[2]))
        marked.append((p, n, flt))
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    for e in bm.edges:
        e.seam = False
    for (p, n, flt) in marked:
        for e in bm.edges:
            a, b = A(e.verts[0].co), A(e.verts[1].co)
            if abs((a - p) @ n) < 0.0017 and abs((b - p) @ n) < 0.0017 and flt(((a + b) / 2)[None])[0]:
                e.seam = True
    for fn in side:
        # cut along the border between two labelled sides (palm / back of the hand)
        bm.faces.ensure_lookup_table()
        bm.faces.index_update()
        v = fn(np.array([A(f.calc_center_median()) for f in bm.faces]))
        for _ in range(2):
            v = np.array([v[f.index] + 0.34 * sum(np.sign(v[g.index]) * 0.004 for e in f.edges for g in e.link_faces if g is not f) for f in bm.faces])
        for e in bm.edges:
            if len(e.link_faces) == 2 and (v[e.link_faces[0].index] > 0) != (v[e.link_faces[1].index] > 0):
                e.seam = True
    if auto:
        lim = math.radians(62 if part.seams == "auto" else 75)
        for e in bm.edges:
            if len(e.link_faces) == 2 and e.link_faces[0].normal.angle(e.link_faces[1].normal, 0.0) > lim:
                e.seam = True
    open_tubes(bm)
    merge_slivers(bm)
    open_tubes(bm)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if 2 * f.calc_area() < 6e-5 * max(e.calc_length() for e in f.edges)], context="FACES_ONLY")          # no unwrap for a line
    if part.holes:
        close_gaps(bm)
    for f in bm.faces:
        f.smooth = True
        f.select = True
    bm.to_mesh(me)
    bm.free()
    for l in list(me.uv_layers):
        me.uv_layers.remove(l)
    me.uv_layers.new(name="UVMap")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    try:
        best = None
        for m in ("ANGLE_BASED", "CONFORMAL"):          # angle based is the usual winner, but now and then it blows up
            bpy.ops.uv.unwrap(method=m, margin=0.002)
            bpy.ops.uv.average_islands_scale()
            bpy.ops.object.mode_set(mode="OBJECT")
            q, uv = _stretch(me)
            bpy.ops.object.mode_set(mode="EDIT")
            if best is None or q < best[0] * 0.75:
                best = (q, uv)
            if best[0] < 4.0:
                break
    finally:
        bpy.ops.object.mode_set(mode="OBJECT")
    me.uv_layers[0].data.foreach_set("uv", best[1])
    if part.magnify:
        magnify(me, *part.magnify)


def drop_crumbs(bm, area=3e-5):
    """Loose scraps left by the decimation (under 0.3 cm2) would only waste texture space."""
    seen, bad = set(), []
    for f0 in bm.faces:
        if f0 in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0)
        while stack:
            f = stack.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g)
                        stack.append(g)
        if sum(f.calc_area() for f in isl) < area:
            bad += isl
    if len(bad) < len(bm.faces):
        bmesh.ops.delete(bm, geom=bad, context="FACES")


def open_tubes(bm):
    """Every island must unroll: while one has several borders (a sleeve), cut the shortest way between them, along the underside if it can."""
    import heapq
    for _ in range(12):
        seen, cut = set(), False
        for f0 in list(bm.faces):
            if f0 in seen:
                continue
            isl, stack = [], [f0]
            seen.add(f0)
            while stack:
                f = stack.pop()
                isl.append(f)
                for e in f.edges:
                    if not e.seam:
                        for g in e.link_faces:
                            if g not in seen:
                                seen.add(g)
                                stack.append(g)
            inside = set(isl)
            edges = {e for f in isl for e in f.edges}
            border = {e for e in edges if e.seam or len(e.link_faces) == 1}
            comp, n = {}, 0
            adj = {}
            for e in border:
                for v in e.verts:
                    adj.setdefault(v, []).append(e.other_vert(v))
            for v in adj:
                if v not in comp:
                    st = [v]
                    comp[v] = n
                    while st:
                        for w in adj[st.pop()]:
                            if w not in comp:
                                comp[w] = n
                                st.append(w)
                    n += 1
            if n < 2:
                continue
            size = [0] * n
            for v in comp:
                size[comp[v]] += 1
            k = min(range(n), key=lambda i: size[i])
            dist, prev, tick = {v: 0.0 for v in comp if comp[v] == k}, {}, 0
            heap = [(0.0, i, v) for i, v in enumerate(dist)]
            heapq.heapify(heap)
            tick = len(heap)
            goal = None
            while heap:
                d, _i, v = heapq.heappop(heap)
                if d > dist[v]:
                    continue
                if v in comp and comp[v] != k:
                    goal = v
                    break
                for e in v.link_edges:
                    if e in edges and e not in border:
                        up = sum(f.normal.z for f in e.link_faces if f in inside) / 2
                        w, nd = e.other_vert(v), d + e.calc_length() * (1.25 + up)
                        if nd < dist.get(w, 1e9):
                            dist[w], prev[w] = nd, (v, e)
                            tick += 1
                            heapq.heappush(heap, (nd, tick, w))
            while goal in prev:
                goal, e = prev[goal]
                e.seam = True
                cut = True
        if not cut:
            return


def merge_slivers(bm, small=0.012):
    """Seams cut by planes can leave tiny islands: join each to the neighbour it shares the longest border with."""
    total = sum(f.calc_area() for f in bm.faces)
    for _ in range(400):
        isl, seen = [], {}
        for f0 in bm.faces:
            if f0 in seen:
                continue
            k, stack = len(isl), [f0]
            seen[f0] = k
            isl.append([])
            while stack:
                f = stack.pop()
                isl[k].append(f)
                for e in f.edges:
                    if not e.seam:
                        for g in e.link_faces:
                            if g not in seen:
                                seen[g] = k
                                stack.append(g)
        for k in sorted(range(len(isl)), key=lambda i: len(isl[i])):
            if len(isl) == 1 or (len(isl[k]) > 14 and sum(f.calc_area() for f in isl[k]) > small * total):
                continue
            share = {}
            for f in isl[k]:
                for e in f.edges:
                    for g in e.link_faces:
                        if seen[g] != k:
                            share.setdefault(seen[g], []).append(e)
            if share:
                best = max(share, key=lambda j: sum(e.calc_length() for e in share[j]))
                for e in share[best]:
                    e.seam = False
                break
        else:
            return


def magnify(me, center, radius, factor):
    """Smoothly give more texels to a detailed area (the face): radial stretch of the unwrap around the point `center`
    (A frame), `factor` times the density in the middle, fading to the identity at `radius` metres."""
    n = len(me.loops)
    uv = np.empty(n * 2, F)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    vi = np.empty(n, np.int32)
    me.loops.foreach_get("vertex_index", vi)
    co = np.array([v.co for v in me.vertices], F) * np.array([1, -1, 1], F)
    c = uv[np.argmin(np.linalg.norm(co[vi] - np.array(center, F), axis=1))]
    R = radius * math.sqrt(uv_area(me) / sum(p.area for p in me.polygons))
    d = uv - c
    t = np.linalg.norm(d, axis=1) / R
    a, b = factor - 1.0, 2.0 - 2.0 * factor
    s = np.where(t < 1, a * t * t + b * t + factor, 1.0)          # r'/r of the cubic  a t^3 + b t^2 + factor t
    me.uv_layers[0].data.foreach_set("uv", (c + d * s[:, None]).astype(F).ravel())


def uv_area(me):
    uv = np.empty(len(me.loops) * 2, F)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)
    a, b = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    return np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]).sum() / 2


def pack(items, margin=0.004):
    """items: [(object, density)].  Scales every part to metric texel density * density, packs them into one 0..1 square
    and writes a second UV layer 'Detail' (metres) for tiling weave detail."""
    copies = []
    for ob, dens in items:
        c = ob.copy()
        c.data = ob.data.copy()
        bpy.context.scene.collection.objects.link(c)
        copies.append(c)
    bpy.ops.object.select_all(action="DESELECT")
    for c in copies:
        c.select_set(True)
        bpy.context.view_layer.objects.active = c
    # one metric scale for every island of every object
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    for c, (ob, dens) in zip(copies, items):
        me = c.data
        area = sum(p.area for p in me.polygons)
        k = math.sqrt(area / max(uv_area(me), 1e-12)) * dens
        uv = np.empty(len(me.loops) * 2, F)
        me.uv_layers[0].data.foreach_get("uv", uv)
        me.uv_layers[0].data.foreach_set("uv", uv * k)
    bpy.ops.object.select_all(action="DESELECT")
    for c in copies:
        c.select_set(True)
        bpy.context.view_layer.objects.active = c
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(udim_source="CLOSEST_UDIM", rotate=True, rotate_method="ANY", scale=True, margin_method="FRACTION",
                            margin=margin, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    used = 0.0
    dens_out = []
    for c, (ob, dens) in zip(copies, items):
        uv = np.empty(len(c.data.loops) * 2, F)
        c.data.uv_layers[0].data.foreach_get("uv", uv)
        ob.data.uv_layers[0].data.foreach_set("uv", uv)
        a = uv_area(ob.data)
        used += a
        k = math.sqrt(sum(p.area for p in ob.data.polygons) / max(a, 1e-12))       # metres per UV unit
        dens_out.append(k)
        l2 = ob.data.uv_layers.new(name="Detail")
        l2.data.foreach_set("uv", uv * k)
        d = c.data
        bpy.data.objects.remove(c)
        bpy.data.meshes.remove(d)
    return used, dens_out


# --- skin weights ---------------------------------------------------------------------------------------------------
BODY_BONES = [b for b in BONE_ORDER if b != "root"]


@cached(("sdf", "sculpt_body", "sculpt_head", "fighter_skeleton"))
def proxy_weights():
    """Heat-diffusion weights on a clean, closed body volume (mitten hands, simple shoes)."""
    import fighter_scene as fsc

    def f(P0):
        P = mirror(P0)
        d = sb.body_proxy(P0)
        d = smin(d, sh.skull(P), 0.03)
        d = smin(d, sh.neck(P), 0.03)
        ft = smin(sdf.capsule(P, sb.AN, (0.090, 0.130, 0.040), 0.040, 0.034), sdf.capsule(P, (0.090, 0.130, 0.040), (0.090, 0.215, 0.030), 0.034, 0.026), 0.03)
        ft = smin(ft, sdf.sphere(P, (0.090, -0.035, 0.040), 0.038), 0.03)
        return smin(d, ft, 0.03)
    V, Q = sdf.surface_nets(f, (-0.45, -0.22, -0.02), (0.45, 0.27, 1.78), 0.0085)
    fsc.clear_scene()
    arm = fsc.make_armature()
    for b in arm.data.bones:
        b.use_deform = b.name in BODY_BONES
    ob = clay.mesh_object("proxy", V, Q)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    W = np.zeros((len(V), len(BODY_BONES)), F)
    gi = {g.index: BODY_BONES.index(g.name) for g in ob.vertex_groups if g.name in BODY_BONES}
    for v in ob.data.vertices:
        for g in v.groups:
            if g.group in gi:
                W[v.index, gi[g.group]] = g.weight
    s = W.sum(1)
    print(f"[weights] proxy {len(V)} verts, unweighted {(s < 1e-3).sum()}", flush=True)
    bad = s < 1e-3
    if bad.any():
        from scipy.spatial import cKDTree
        i = cKDTree(V[~bad]).query(V[bad])[1]
        W[bad] = W[~bad][i]
    W /= W.sum(1, keepdims=True)
    for _ in range(3):
        W = smooth(W, Q, 1, 0.5)
    W /= W.sum(1, keepdims=True)
    return V, Q, W


_KD = None


def body_weights(P, Q=None, relax=0, k=6):
    """Nearest-surface transfer (inverse distance over k proxy vertices) with optional relaxation along the garment."""
    global _KD
    from scipy.spatial import cKDTree
    V, _, W = proxy_weights()
    if _KD is None:
        _KD = cKDTree(V)
    d, i = _KD.query(P, k=k)
    w = 1.0 / np.maximum(d, 1e-4) ** 2
    w /= w.sum(1, keepdims=True)
    out = (W[i] * w[..., None]).sum(1)
    if relax and Q is not None:
        out = smooth(out, Q, relax, 0.6)
    full = np.zeros((len(P), len(ALL_BONES)), F)
    for j, b in enumerate(BODY_BONES):
        full[:, ALL_BONES.index(b)] = out[:, j]
    return full


def hand_weights(P, side="L"):
    """Analytic weights for the articulated hand (left side coordinates)."""
    full = body_weights(P)
    B = {b: ALL_BONES.index(b) for b in ALL_BONES}
    q = sb.hand_local(P)
    s = q[:, 0]
    # wrist: forearm -> hand over 3 cm
    h = sstep(-0.016, 0.014, s)
    full[:] = 0
    full[:, B["forearm.L"]] = 1 - h
    full[:, B["hand.L"]] = h
    Q = q
    best = np.full(len(P), 1e9)
    who = np.zeros(len(P), int)
    t_on = np.zeros(len(P))
    for fi, nm in enumerate(sb.FINGERS):
        d = sb.finger_sdf(Q.astype(F), nm)
        m = d < best
        best[m] = d[m]
        who[m] = fi
    pts = {k: (sb.hand_local(np.array([a], F))[0], sb.hand_local(np.array([b], F))[0]) for k, (a, b) in hand_pts("L").items()}
    thumb_axis = [np.array(t, F) for t in sb.THUMB]
    dth = np.minimum(_seg(Q, thumb_axis[0], thumb_axis[1])[0], np.minimum(_seg(Q, thumb_axis[1], thumb_axis[2])[0], _seg(Q, thumb_axis[2], thumb_axis[3])[0]))
    is_thumb = (dth < 0.0165) & (dth < best + 0.0090) & ((Q[:, 1] > 0.030) | (s < 0.075))
    for g, names in (("im", (0, 1)), ("rp", (2, 3))):
        a1 = pts[f"finger_{g}_1"][0]
        for fi in names:
            uu, s0, ln, r0, r1 = list(sb.FINGERS.values())[fi]
            msk = (who == fi) & ~is_thumb
            j2, j3 = s0 + ln * 0.46, s0 + ln * 0.76
            w1 = sstep(s0 - 0.013, s0 + 0.007, s) * sstep(0.010, 0.003, best)
            w2 = sstep(j2 - 0.0055, j2 + 0.0055, s)
            w3 = sstep(j3 - 0.0045, j3 + 0.0045, s)
            for nm, w in ((f"finger_{g}_1.L", w1 * (1 - w2)), (f"finger_{g}_2.L", w1 * w2 * (1 - w3)), (f"finger_{g}_3.L", w1 * w2 * w3)):
                full[msk, B[nm]] = w[msk]
            full[msk, B["hand.L"]] *= (1 - w1[msk])
    # thumb: metacarpal mass follows thumb_1 softly, the free part follows thumb_1 / thumb_2 fully
    d1, t1 = _seg(Q, thumb_axis[0], thumb_axis[1])
    wt = sstep(0.027, 0.012, d1) * sstep(-0.1, 0.55, t1) * sstep(-0.004, 0.012, Q[:, 1])
    wt = np.maximum(wt * 0.85, np.where(is_thumb & (t1 > 0.35), 1.0 * sstep(0.35, 0.75, t1), 0.0))
    wt = np.where((who <= 0) & (best < 0.0035) & ~is_thumb, 0.0, wt)
    ax = thumb_axis[1] - thumb_axis[0]
    along = (Q - thumb_axis[1]) @ (ax / np.linalg.norm(ax))
    w2 = sstep(-0.006, 0.007, along)
    rest = full.copy() * (1 - wt[:, None])
    rest[:, B["thumb_1.L"]] += wt * (1 - w2)
    rest[:, B["thumb_2.L"]] += wt * w2
    return rest


def _seg(P, a, b):
    ab = b - a
    t = (P - a) @ ab / (ab @ ab)
    tc = np.clip(t, 0, 1)
    return np.linalg.norm(P - a - tc[:, None] * ab, axis=1), t


def chain_weights(P, chain, names, root, soft=0.02):
    """Weights along a hanging chain; `root` = bone that holds the first joint."""
    chain = [np.array(c, F) for c in chain]
    seg = [np.linalg.norm(chain[i + 1] - chain[i]) for i in range(len(chain) - 1)]
    cum = np.r_[0, np.cumsum(seg)]
    best = np.full(len(P), 1e9)
    s = np.zeros(len(P))
    for i in range(len(seg)):
        d, t = _seg(P, chain[i], chain[i + 1])
        if i == 0:
            t = np.maximum(t, -1.0)
        else:
            t = np.maximum(t, 0)
        if i < len(seg) - 1:
            t = np.minimum(t, 1)
        m = d < best
        best[m] = d[m]
        s[m] = (cum[i] + t * seg[i])[m]
    full = np.zeros((len(P), len(ALL_BONES)), F)
    prev = np.ones(len(P))
    full[:, ALL_BONES.index(root)] = 1
    for i, nm in enumerate(names):
        w = sstep(cum[i] - soft * (0.3 if i == 0 else 1), cum[i] + soft, s)
        full *= (1 - w)[:, None]
        full[:, ALL_BONES.index(nm)] += w
    return full


def rigid(P, **w):
    full = np.zeros((len(P), len(ALL_BONES)), F)
    for b, x in w.items():
        full[:, ALL_BONES.index(b)] = x
    return full


def nearest(V, P, k):
    """The k vertices of V next to each point of P, and their shares."""
    from scipy.spatial import cKDTree
    d, i = cKDTree(V).query(P, k=k)
    w = 1 / np.maximum(d, 1e-3) ** 2
    return i, w / w.sum(1, keepdims=True)


def limit(W, n=4, eps=0.01):
    W = np.where(W < eps, 0, W)
    idx = np.argsort(-W, axis=1)[:, n:]
    np.put_along_axis(W, idx, 0, axis=1)
    return W / W.sum(1, keepdims=True)


_MIRROR = [ALL_BONES.index(b.replace(".L", ".#").replace(".R", ".L").replace(".#", ".R")) for b in ALL_BONES]


def mirror_weights(W):
    return W[:, _MIRROR]
