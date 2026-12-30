"""Blender's fluid bake inside the headless `bpy` module (4.5.14, Python 3.11): its solver classes come up without their base classes
(LevelsetGrid.__mro__ == (LevelsetGrid, object)), so every bake dies at `setConst`. This hangs the bases back in. Import before baking."""
import bpy, manta, ctypes
BASE, BASES, MRO = 256, 336, 344          # PyTypeObject, CPython 3.11, 64 bit
P = ctypes.c_void_p
_keep = []
def _ptr(t, off): return P.from_address(id(t) + off)
def rebase(t, chain):
    assert _ptr(t, BASE).value == id(object) or _ptr(t, BASE).value == id(chain[0]), t
    mro = (t, *chain, object); bases = (chain[0],)
    _keep.extend([mro, bases])
    for x in (chain[0], mro, bases): ctypes.pythonapi.Py_IncRef(ctypes.py_object(x))
    _ptr(t, BASE).value = id(chain[0]); _ptr(t, BASES).value = id(bases); _ptr(t, MRO).value = id(mro)
    ctypes.pythonapi.PyType_Modified(ctypes.py_object(t))
g = lambda n: getattr(manta, n, None)
TREE = {'GridBase':'PbClass','Grid_Real':'GridBase','Grid_Vec3':'GridBase','Grid_int':'GridBase','LevelsetGrid':'Grid_Real','MACGrid':'Grid_Vec3',
 'FlagGrid':'Grid_int','ParticleBase':'PbClass','ParticleDataBase':'PbClass','ParticleDataImpl_Real':'ParticleDataBase','ParticleDataImpl_Vec3':'ParticleDataBase',
 'ParticleDataImpl_int':'ParticleDataBase','ParticleSystem_BasicParticleData':'ParticleBase','BasicParticleSystem':'ParticleSystem_BasicParticleData',
 'ParticleSystem_ParticleIndexData':'ParticleBase','ParticleIndexSystem':'ParticleSystem_ParticleIndexData','Mesh':'PbClass','MeshDataBase':'PbClass',
 'MeshDataImpl_Real':'MeshDataBase','MeshDataImpl_Vec3':'MeshDataBase','MeshDataImpl_int':'MeshDataBase','NoiseField':'PbClass','Shape':'PbClass','NullShape':'Shape','Box':'Shape',
 'Sphere':'Shape','Cylinder':'Shape','Slope':'Shape','Solver':'PbClass'}
def chain(n):
    out = []
    while n in TREE: n = TREE[n]; out.append(g(n))
    return out
for n in TREE:
    if g(n) is not None and None not in chain(n): rebase(g(n), chain(n))
