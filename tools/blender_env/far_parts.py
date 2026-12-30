"""trial"""
import court_parts as cp
import grow
from meshkit import WORLD
EYE = (0.0, 2.0, 0.0)
def build(name, k, m):
    n = [100]
    def tree(k, F, u, y, w, h, s, kind="umbrella"):
        n[0] += 1
        s *= 0.55 if kind == 'column' else 1.0
        lobes, tri = grow.plant(k, F, (u, y, w), kind, h, s, n[0], EYE)
        print(kind, h, s, "triangles", tri)
        return lobes
    cp.tree = tree
    cp.outside(k, m)
    cp.rotor(k)
