"""Burning and steaming gas on a regular grid. Mantaflow carries the fields along (advection), driven straight from Python;
the pressure is solved here with sine and cosine transforms, which is exact, forty times faster than Mantaflow's own solver and gives the same
numbers on every run. Units: metres and seconds outside, cells and steps inside the solver. Arrays are [z, y, x], z is up."""
import ctypes, os, tempfile
import numpy as np
import bpy, manta_fix            # noqa: F401  (manta_fix hangs the solver's base classes back in; it has to come before the first bake)
import manta as M
from scipy import fft
from scipy.ndimage import gaussian_filter

THREADS = int(os.environ.get("OMP_NUM_THREADS", os.cpu_count() or 4))
_awake = False
_kept = []          # the solver complains when a grid outlives it: nothing is freed before the process ends


def wake():
    """The solver's plugins accept grids made from Python only after one bake through Blender: a tiny one, 0.1 s."""
    global _awake
    if _awake: return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.frame_end = 1
    bpy.ops.mesh.primitive_cube_add(size=2); d = bpy.context.object
    m = d.modifiers.new('F', 'FLUID'); m.fluid_type = 'DOMAIN'; s = m.domain_settings
    s.resolution_max = 16; s.cache_type = 'ALL'; s.cache_directory = tempfile.mkdtemp(); s.cache_frame_end = 1
    bpy.ops.mesh.primitive_uv_sphere_add(radius=.3); f = bpy.context.object
    f.modifiers.new('F', 'FLUID').fluid_type = 'FLOW'
    bpy.context.view_layer.objects.active = d
    bpy.ops.fluid.bake_all()
    M.setDebugLevel(0)
    _awake = True


class Gas:
    """n = cells (x, y, z), h = metres per cell, at = metres of the middle of cell (0, 0, 0). walls: names of closed sides, e.g. 'z-'."""
    def __init__(self, n, h, at, seed, walls=(), scalars=('T', 'S')):
        wake()
        self.n, self.h, self.at, self.walls = n, h, at, walls
        self.rng = np.random.default_rng(seed)
        self.s = M.Solver(name='g', gridSize=M.vec3(*n), dim=3); self.s.timestep = 1.0
        _kept.append(self)
        self.flags = self.s.create(M.FlagGrid)
        self.flags.initDomain(boundaryWidth=1); self.flags.fillGrid()
        M.setOpenBound(self.flags, 1, 'xXyYzZ', M.CellType_TypeOutflow | M.CellType_TypeEmpty)
        self.blow = None          # gas let in through the closed side 'x-': cells per step on its face [z, y]
        self._v = self.s.create(M.MACGrid); self.v = self._np(self._v, 3); self.v[:] = 0
        self._g = {}; self.t = 0.0; self.dt = 0.0
        for k in scalars:
            g = self.s.create(M.RealGrid); self._g[k] = g; a = self._np(g); a[:] = 0; setattr(self, k, a)
        ax = [((np.arange(n[i]) + 0.0) * h + at[i]).astype(np.float32) for i in range(3)]
        self.x, self.y, self.z = ax[0][None, None, :], ax[1][None, :, None], ax[2][:, None, None]
        self._plan()

    def _np(self, g, c=1):
        p = g.getDataPointer(); p = int(p, 16) if isinstance(p, str) else int(p)
        nx, ny, nz = self.n
        a = np.ctypeslib.as_array(ctypes.cast(p, ctypes.POINTER(ctypes.c_float)), (nx * ny * nz * c,))
        return a.reshape((nz, ny, nx) + ((c,) if c > 1 else ()))

    def noise(self, metres, n=None, wrap=True):
        """Smooth noise, mean 0, spread 1, features of about `metres`."""
        nz, ny, nx = self.v.shape[:3] if n is None else n
        a = gaussian_filter(self.rng.standard_normal((nz, ny, nx)).astype(np.float32), metres / self.h * 0.4, mode='wrap')
        return a / a.std()

    # -- pressure: open sides hold p = 0 on the face, closed sides let nothing through
    def _plan(self):
        lam = 0; self._ax = []
        for c, name in enumerate('xyz'):
            m = self.n[c] - 2; k = np.arange(m); a = 2 - c        # array axis
            lo, hi = name + '-' in self.walls, name + '+' in self.walls
            if lo and hi: kind, w = ('c', 2), k
            elif lo: kind, w = ('c', 4), k + .5
            elif hi: kind, w = ('s', 4), k + .5
            else: kind, w = ('s', 2), k + 1
            e = 2 - 2 * np.cos(np.pi * w / m); sh = [1, 1, 1]; sh[a] = m
            lam = lam + e.reshape(sh); self._ax.append((a, kind, lo, hi))
        self._lam = np.maximum(lam, 1e-9).astype(np.float32)

    def project(self, source=None):
        v = self.v; I = slice(1, -1)
        for c, (a, _, lo, hi) in enumerate(self._ax):             # closed faces
            for on, at in ((lo, 1), (hi, -1)):
                if on:
                    ix = [slice(None)] * 3; ix[a] = at; v[tuple(ix) + (c,)] = self.blow if self.blow is not None and c == 0 and at == 1 else 0
        d = (v[I, I, 2:, 0] - v[I, I, I, 0]) + (v[I, 2:, I, 1] - v[I, I, I, 1]) + (v[2:, I, I, 2] - v[I, I, I, 2])
        if source is not None: d = d - source[I, I, I]
        p = -d
        for a, (k, ty), _, _ in self._ax: p = (fft.dct if k == 'c' else fft.dst)(p, type=ty, axis=a, workers=THREADS, overwrite_x=True)
        p /= self._lam
        for a, (k, ty), _, _ in self._ax: p = (fft.idct if k == 'c' else fft.idst)(p, type=ty, axis=a, workers=THREADS, overwrite_x=True)
        for c, (a, _, lo, hi) in enumerate(self._ax):             # faces 1 .. n-1 take the gradient
            m = p.shape[a]; q = np.moveaxis(p, a, 0); f = np.moveaxis(v[..., c], a, 0)
            f[(slice(2, m + 1), I, I)] -= q[1:] - q[:-1]
            if not lo: f[(1, I, I)] -= 2 * q[0]
            if not hi: f[(m + 1, I, I)] += 2 * q[-1]
        for a in range(3):                                        # what lies outside moves like the last cell inside
            f = np.moveaxis(v, a, 0); f[0] = f[1]
            for c in range(3):
                if c != 2 - a: f[-1][..., c] = f[-2][..., c]      # the last face along its own axis was solved

    def curl_noise(self, metres):
        """A gust field without sources (cells per step per unit), to be rolled along and scaled by the caller."""
        a = [self.noise(metres) for _ in range(3)]
        d = lambda f, x: np.roll(f, -1, x) - np.roll(f, 1, x)
        w = np.stack([d(a[2], 1) - d(a[1], 0), d(a[0], 0) - d(a[2], 2), d(a[1], 2) - d(a[0], 1)], -1)
        return w / w.std()

    def pace(self, dt):
        """Another length of step; speeds are kept in cells per step, so they change with it."""
        if self.dt and dt != self.dt: self.v *= dt / self.dt
        self.dt = dt

    def moment(self, span):
        """What the book keeps of this instant; span = seconds from one moment to the next, for the motion."""
        out = {k: getattr(self, k).astype(np.float16) for k in self._g if k != 'Y'}
        out.update(V=(self.v * self.h / self.dt).astype(np.float16), t=self.t, dt=span); return out

    def comb(self, k=.25):
        """The sharp way of carrying speeds along leaves a weave one cell wide; a fourth difference takes it out and spares everything wider."""
        v = self.v
        for a in range(3):
            f = np.moveaxis(v, a, 0); d = f[2:] - 2 * f[1:-1] + f[:-2]; f[2:-2] -= (k / 16) * (d[2:] - 2 * d[1:-1] + d[:-2])

    def advance(self, dt, source=None):
        for k, g in self._g.items():
            a = getattr(self, k)
            for x in range(3): f = np.moveaxis(a, x, 0); f[0] = f[-1] = 0
            M.advectSemiLagrange(flags=self.flags, vel=self._v, grid=g, order=2, clampMode=2)
            np.maximum(a, 0, out=a)
        M.advectSemiLagrange(flags=self.flags, vel=self._v, grid=self._v, order=2)
        self.comb()
        self.project(source)
        self.t += dt
