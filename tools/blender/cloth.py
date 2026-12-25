"""Garment shells and Blender cloth simulation (deterministic, headless)."""
import bpy
import numpy as np

import clay
import sdf


def shell(field, lo, hi, vox, keep):
    """Iso-surface of a field, keeping faces whose centre satisfies keep(points)."""
    V, Q = sdf.surface_nets(field, lo, hi, vox)
    Q = Q[keep(V[Q].mean(1))]
    used = np.unique(Q)
    m = np.full(len(V), -1)
    m[used] = np.arange(len(used))
    V, Q = V[used], m[Q]
    return clean_rim(V, Q), Q


def clean_rim(V, Q, it=14):
    """Fair the stair-stepped cut edges of a voxel shell into smooth hem lines."""
    e = np.concatenate([Q[:, [i, (i + 1) % 4]] for i in range(4)])
    s = np.sort(e, axis=1)
    u, c = np.unique(s, axis=0, return_counts=True)
    b = u[c == 1]
    n = len(V)
    from scipy.sparse import coo_matrix
    A = coo_matrix((np.ones(2 * len(b)), (np.r_[b[:, 0], b[:, 1]], np.r_[b[:, 1], b[:, 0]])), shape=(n, n)).tocsr()
    deg = np.asarray(A.sum(1)).ravel()
    on = deg == 2
    V = V.astype(np.float64)
    for k in range(it):
        for lam in (0.55, -0.45):
            d = np.zeros_like(V)
            d[on] = (A @ V)[on] / 2 - V[on]
            V = V + lam * d
    w = np.where(deg > 0, 0.0, 1.0)
    return smooth(V.astype(np.float32), Q, 3, 0.5, w)


def smooth(V, Q, it=2, lam=0.5, w=None):
    """Umbrella smoothing; w = per-vertex weight."""
    from scipy.sparse import coo_matrix
    n = len(V)
    a = np.concatenate([Q[:, i] for i in range(Q.shape[1])])
    b = np.concatenate([Q[:, (i + 1) % Q.shape[1]] for i in range(Q.shape[1])])
    A = coo_matrix((np.ones(2 * len(a)), (np.r_[a, b], np.r_[b, a])), shape=(n, n)).tocsr()
    A.data[:] = 1.0
    deg = np.maximum(np.asarray(A.sum(1)).ravel(), 1)
    for _ in range(it):
        d = (A @ V) / deg[:, None] - V
        V = V + (lam * d if w is None else lam * w[:, None] * d)
    return V.astype(np.float32)


def simulate(V, Q, collider, pin, frames=40, target=None, mass=0.25, stiff=12.0, bend=0.4, shrink=0.0, pressure=0.0,
             self_col=False, dist=0.004, quality=8, damping=6.0, gravity=1.0, move_frames=None):
    """V, Q in the A frame.  pin: (N,) weights (1 = follows `target`, which the garment reaches after move_frames).
    collider: (V, Q).  Returns the draped vertices (A frame)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, frames
    sc.gravity = (0, 0, -9.81 * gravity)
    col = clay.mesh_object("collider", *collider)
    m = col.modifiers.new("Collision", "COLLISION")
    col.collision.thickness_outer = 0.003
    col.collision.thickness_inner = 0.05
    col.collision.cloth_friction = 8.0
    col.collision.use_culling = False
    ob = clay.mesh_object("cloth", V, Q)
    vg = ob.vertex_groups.new(name="pin")
    pin = np.asarray(pin, float)
    for w in np.unique(np.round(pin, 2)):
        if w > 0:
            vg.add(np.nonzero(np.round(pin, 2) == w)[0].tolist(), float(w), "REPLACE")
    if target is not None:
        ob.shape_key_add(name="Basis")
        k = ob.shape_key_add(name="target")
        k.data.foreach_set("co", clay.to_bl(target).ravel())
        k.value = 0.0
        k.keyframe_insert("value", frame=1)
        k.value = 1.0
        k.keyframe_insert("value", frame=move_frames or int(frames * 0.6))
    md = ob.modifiers.new("Cloth", "CLOTH")
    s = md.settings
    s.quality = quality
    s.mass = mass
    s.tension_stiffness = s.compression_stiffness = stiff
    s.shear_stiffness = stiff * 0.6
    s.bending_stiffness = bend
    s.tension_damping = s.compression_damping = s.shear_damping = damping
    s.air_damping = 2.0
    s.vertex_group_mass = "pin"
    s.pin_stiffness = 1.0
    s.shrink_min = s.shrink_max = shrink
    if pressure:
        s.use_pressure = True
        s.uniform_pressure_force = pressure
    c = md.collision_settings
    c.collision_quality = 3
    c.distance_min = dist
    c.use_self_collision = self_col
    c.self_distance_min = dist
    md.point_cache.frame_start, md.point_cache.frame_end = 1, frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    me = ob.evaluated_get(dg).to_mesh()
    out = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", out)
    out = out.reshape(-1, 3)
    out[:, 1] *= -1
    return out
