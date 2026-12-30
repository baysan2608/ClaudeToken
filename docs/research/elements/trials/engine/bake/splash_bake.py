"""10 litres of water thrown at 7 m/s against somebody's chest. Our own particle water (pbf.c), then one small mesh per frame that also
carries the velocity of the water at each vertex, so the vertex shader moves it between two baked frames.
python splash_bake.py <workdir>  -> splash.res source data splash.npz"""
import ctypes, subprocess, sys, os, time, math
import numpy as np
from scipy.spatial import cKDTree
import bpy
here = os.path.dirname(os.path.abspath(__file__)); W = sys.argv[-1]
subprocess.check_call(['gcc', '-O3', '-march=native', '-ffast-math', '-shared', '-fPIC', here + '/pbf.c', '-o', W + '/pbf.so', '-lm'])
L = ctypes.CDLL(W + '/pbf.so'); fp = np.ctypeslib.ndpointer('f4', flags='C'); I, F = ctypes.c_int, ctypes.c_float
L.run.argtypes = [I, fp, fp, F, I, F, F, F, F, F, F]
FPS, FR = 20, 24; dx = 0.016; sp = dx / 2; rng = np.random.default_rng(4)
R = 0.077; half = 0.27; tilt = math.radians(-6)
g = np.stack(np.meshgrid(*[np.arange(-0.5, 0.5, sp)] * 3, indexing='ij'), -1).reshape(-1, 3) + rng.uniform(-.3, .3, (1, 3)) * sp
ax = np.clip(g[:, 0], -half, half); prof = R * np.sqrt(np.clip(1 - (g[:, 0] / (half + R)) ** 2, 0, 1)) * (1.0 + 0.14 * np.sin(g[:, 0] * 23 + 1) + 0.10 * np.sin(np.arctan2(g[:, 1], g[:, 2]) * 3 + g[:, 0] * 17))
g = g[(np.hypot(g[:, 1], g[:, 2]) < prof) & (np.abs(g[:, 0]) < half + R)]
g += rng.uniform(-.25, .25, g.shape) * sp
c, s = math.cos(tilt), math.sin(tilt)
x = np.stack([g[:, 0] * c + g[:, 2] * s, g[:, 1], -g[:, 0] * s + g[:, 2] * c], 1)
x[:, 2] += 1.15; x[:, 0] -= 0.12
v = np.zeros_like(x); v[:] = [7 * c, 0, -7 * s]
# not a rigid rod: it twists a little and carries small eddies, or the crown comes out like a machined ring
v[:, 1] += 1.1 * np.sin(g[:, 0] * 12 + 0.5) + 6 * g[:, 2]; v[:, 2] += 0.8 * np.cos(g[:, 0] * 15) - 6 * g[:, 1]
x, v = x.astype('f4'), v.astype('f4'); n = len(x)
print(n, 'particles', n * sp ** 3 * 1000, 'litres', flush=True)
dt = 1 / 240; sub = round(1 / FPS / dt); dt = 1 / FPS / sub; out = {}; vol = sp ** 3
ng = bpy.data.node_groups.new('surf', 'GeometryNodeTree')
ng.interface.new_socket('G', in_out='INPUT', socket_type='NodeSocketGeometry'); ng.interface.new_socket('G', in_out='OUTPUT', socket_type='NodeSocketGeometry')
N = ng.nodes; a = N.new('NodeGroupInput'); z = N.new('NodeGroupOutput'); mp = N.new('GeometryNodeMeshToPoints'); pv = N.new('GeometryNodePointsToVolume'); vm = N.new('GeometryNodeVolumeToMesh')
RAD = sp * 2.0; VOX = 0.013
pv.resolution_mode = 'VOXEL_SIZE'; pv.inputs['Voxel Size'].default_value = VOX; pv.inputs['Radius'].default_value = RAD * 1.25
vm.resolution_mode = 'VOXEL_SIZE'; vm.inputs['Voxel Size'].default_value = VOX * 1.25; vm.inputs['Threshold'].default_value = 0.12; vm.inputs['Adaptivity'].default_value = 0.35
for p, q in ((a.outputs[0], mp.inputs['Mesh']), (mp.outputs['Points'], pv.inputs['Points']), (pv.outputs['Volume'], vm.inputs['Volume']), (vm.outputs['Mesh'], z.inputs[0])): ng.links.new(p, q)
me = bpy.data.meshes.new('p'); ob = bpy.data.objects.new('p', me); bpy.context.collection.objects.link(ob); md = ob.modifiers.new('s', 'NODES'); md.node_group = ng
sm = ob.modifiers.new('sm', 'SMOOTH'); sm.factor = 0.5; sm.iterations = 4
de = ob.modifiers.new('d', 'DECIMATE')
t = time.time()
for f in range(FR):
    me.clear_geometry(); near = np.array([len(q) for q in cKDTree(x).query_ball_point(x, sp * 2.2)]); core = near > 9; me.from_pydata(x[core].tolist(), [], [])
    out[f's{f}'] = np.concatenate([x[~core][::9], v[~core][::9]], 1); de.ratio = 1.0
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); m = ev.to_mesh(); nt = sum(len(p.vertices) - 2 for p in m.polygons); ev.to_mesh_clear()
    de.ratio = min(1.0, 4200 / max(nt, 1)); 
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); m = ev.to_mesh(); m.calc_loop_triangles()
    V = np.zeros(len(m.vertices) * 3, 'f4'); m.vertices.foreach_get('co', V); V = V.reshape(-1, 3)
    Nn = np.zeros(len(m.vertices) * 3, 'f4'); m.vertices.foreach_get('normal', Nn)
    T = np.zeros(len(m.loop_triangles) * 3, 'i4'); m.loop_triangles.foreach_get('vertices', T); ev.to_mesh_clear()
    tr = cKDTree(x); d, i = tr.query(V, 12); vel = v[i].mean(1); 
    # thin = few neighbours: foam and lightness of colour
    dens = np.array([len(q) for q in tr.query_ball_point(V, 0.032)], 'f4')
    out[f'v{f}'] = V; out[f'n{f}'] = Nn.reshape(-1, 3); out[f't{f}'] = T; out[f'u{f}'] = vel; out[f'd{f}'] = dens
    print(f, len(V), len(T) // 3, 'of', nt, 'top %.2f reach %.2f..%.2f wide %.2f' % (V[:, 2].max(), V[:, 0].min(), V[:, 0].max(), np.ptp(V[:, 1])), '%.0fs' % (time.time() - t), flush=True)
    L.run(n, x, v, dt, sub, sp * 2.2, 4.6, 0.45, 0.0, 0.17, 0.10)
np.savez_compressed(W + '/splash.npz', **out)
