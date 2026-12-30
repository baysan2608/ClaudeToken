"""What stands beyond the three courts: where every house, terrace, tree and line of washing is. Pieces: town.py (surface "town"), grow.py ("leaf"),
canvas ("sail"). build_far.py turns it into game/assets/environment/far_<id>.glb. The parts that throw a shadow into a court (`casters`) are given to
court_parts.proxies as well, so both files agree.

Rules: calm and pale, two values at most; nothing taller than it was where a fighter is seen against it; no two houses, no two trees alike."""
import math
import numpy as np
import grow
import town as T
from meshkit import Frame, WORLD
from town import Lean

EYE = (0.0, 2.0, 0.0)
NORTH = lambda x, z: ((x, 0, z), (1, 0, 0), (0, 0, -1))      # origin, along, into the wall: a front that looks at the court from its north side ...
SOUTH = lambda x, z: ((x, 0, z), (-1, 0, 0), (0, 0, 1))
WEST = lambda x, z: ((x, 0, z), (0, 0, -1), (-1, 0, 0))
EAST = lambda x, z: ((x, 0, z), (0, 0, 1), (1, 0, 0))


def lean(side, x, z, seed, amp=0.05, batter=0.004, turn=0.0):
    o, u, w = side(x, z); c, s = math.cos(turn), math.sin(turn); u, w = np.array(u, float), np.array(w, float)
    return Lean(o, u * c + w * s, w * c - u * s, amp, batter, seed)


def trees(k, zone, rows, first):
    out = []
    k.zone = zone
    for i, (x, y, z, h, s, kind) in enumerate(rows):
        lobes, _ = grow.plant(k, WORLD, (x, y, z), kind, h, s * (0.55 if kind == "column" else 1.0), first + i, EYE); out.append(lobes)
    return out


# ------------------------------------------------------------------ the lab: a town climbing the shoulder of the mesa

LAB_TOWER = (-26.8, 14.3)      # its shadow crosses the south half of the ring at dusk
LAB_WEST_TREES = ((-21.5, 4.9, 9.5, 4.4, 2.2, "umbrella"), (-21.6, 4.9, -14.5, 3.8, 1.6, "round"), (-21.0, 4.9, -10.6, 1.6, 0.95, "bush"), (-21.2, 4.9, 5.6, 1.4, 0.85, "bush"),
                  (-24.6, 7.2, 1.0, 7.2, 1.25, "column"), (-25.0, 7.2, -1.6, 5.8, 1.05, "column"), (-25.0, 7.2, -12.5, 1.8, 1.1, "bush"), (-32.0, 9.8, 8.5, 5.0, 2.9, "umbrella"))


def lab(k, m):
    r = np.random.default_rng(77)
    k.zone = "outside_w"
    T.terrace(k, lean(WEST, -20.0, 0.0, 1, 0.04), -18, 20, 0.1, 4.9, 3.6, 201, [(-7.0, 3.35, "hatch", {"lintel": "trim", "ledge": False}), (4.0, 3.3, "window_bars", {}), (13.4, 3.3, "window_bars", {})], (-10.4, -3.2, 8.4, 17.4), 3, (1, -1))
    T.terrace(k, lean(WEST, -23.5, 0.0, 2, 0.04), -17, 15, 4.9, 7.2, 6.6, 202,
              [(-8.4, 4.95, "arch_shut", {"ledge": False}), (-4.6, 4.95, "door_blue", {"lintel": "trim", "ledge": False}), (3.0, 4.95, "arch", {"ledge": False, "lamp": 0.7}), (7.0, 4.95, "arch_shut", {"ledge": False}), (12.2, 4.95, "hatch", {"lintel": "timber", "ledge": False})], (-12.0, 0.3, 9.6), 3, (1, -1))
    T.terrace(k, lean(WEST, -30.0, 0.0, 3, 0.04), -12, 9, 7.2, 9.8, 8, 203, [(-9.0, 7.25, "door", {"lintel": "trim", "ledge": False}), (2.4, 7.3, "arch_shut", {"ledge": False})], (-6.0, 5.8), 2, (1, -1))
    T.stairs(k, lean(WEST, -23.5, 0.0, 2, 0.0), -1.3, 4.9, 11, r, -1)
    T.house(k, lean(WEST, -26.0, -8.2, 4, turn=0.04), 2.5, 7.2, (3.1,), 4.2, 211, m, "lean", blue=True, doors=((0, -1.2, "door_blue"),))
    T.house(k, lean(WEST, -25.6, 7.0, 5, turn=-0.03), 3.1, 7.2, (2.9,), 4.2, 212, m, "flat", blue=False, doors=((0, 1.5, "door"),))
    T.house(k, lean(WEST, -32.6, -1.8, 6), 3.4, 9.8, (2.7, 2.5), 5.0, 213, m, "flat", blue=False, smoke=0.8)
    T.house(k, lean(WEST, -33.4, -7.4, 7, turn=0.08), 1.9, 9.8, (2.7,), 4.0, 214, m, "domes", blue=True)
    T.house(k, lean(WEST, -43.0, 3.5, 8), 3.6, 11.0, (2.6, 2.3), 5.0, 215, m, "gable", ground="render", sides=(1,))
    tx, tz = LAB_TOWER; F = Lean(np.array((tx + 1.25, 0, tz)), (0, 0, -1), (-1, 0, 0), 0.02, 0.008, 9)
    top = T.tower(k, F, m, 1.25, 7.0, (4.6, 4.2), 216, 0.5, open_h=1.7)
    T.pole(k, F, (0, top - 0.1, 1.25), (0, top + 1.3, 1.25), 0.035, "metal")
    W = WORLD
    T.sail(k, W, [(-23.3, 7.4, 1.5), (-23.3, 7.6, -5.5), (-20.0, 6.4, -5.3), (-20.0, 6.3, 1.3)], 1, 0.35)
    for z in (1.4, -5.4):
        T.pole(k, W, (-20.05, 4.9, z), (-20.05, 6.5, z), 0.06)
    T.line_of_washing(k, lean(WEST, -23.4, 0.0, 0, 0.0), (-13.9, 9.1, -0.4), (-9.0, 9.0, -0.4), 217, 5)
    T.pole(k, lean(WEST, -23.4, 0.0, 0, 0.0), (-13.9, 7.2, -0.4), (-13.9, 9.2, -0.4), 0.045); T.pole(k, lean(WEST, -23.4, 0.0, 0, 0.0), (-9.0, 7.2, -0.4), (-9.0, 9.1, -0.4), 0.045)
    lobes = trees(k, "outside_w", LAB_WEST_TREES, 300)
    k.casters = lab_casters(lobes)

    k.zone = "outside_n"
    F = lean(NORTH, -10.75, -23.0, 11)
    T.house(k, F, 4.25, 2.6, (2.8,), 6.0, 221, m, "flat", foot=0.0, blue=False, ground="render")
    T.pergola(k, F, -3.0, 2.6, 5.4, 0.8, 4.6, r, 2.4)
    T.sail(k, W, [(-13.8, 7.75, -23.7), (-10.6, 7.8, -23.7), (-10.7, 7.9, -27.5), (-13.6, 7.85, -27.5)], 0, 0.3)
    T.house(k, lean(NORTH, -3.4, -35.0, 12, turn=0.05), 3.6, 0.0, (3.0, 3.0, 2.8), 6.0, 222, m, "lean", blue=True, skip=(0,), smoke=0.7)
    T.house(k, lean(NORTH, 3.6, -37.0, 13, turn=-0.04), 2.7, 0.0, (3.2, 3.0), 6.0, 223, m, "flat", skip=(0,), blue=False)
    T.house(k, lean(NORTH, -12.6, -40.0, 14), 3.6, 1.0, (3.2, 3.2, 2.6), 6.0, 224, m, "gable", skip=(0,), blue=False)
    T.line_of_washing(k, W, (0.4, 8.0, -35.6), (1.4, 7.4, -37.0), 225, 3)
    F = Lean((10.5, 0, -28.6), (1, 0, 0), (0, 0, -1), 0.03, 0.010, 15)
    top = T.tower(k, F, m, 2.2, 0.4, (3.4, 3.5, 3.2), 226, 0.5, open_h=1.7, windows=2)
    m.add("rotor", (10.5, top + 1.2, -30.8)); T.pole(k, F, (0, top - 0.2, 2.2), (0, top + 1.3, 2.2), 0.10, "metal", sides=6)
    T.house(k, lean(NORTH, 17.5, -33.0, 16, turn=-0.1), 3.0, 0.0, (3.2, 2.9), 5.0, 227, m, "flat", skip=(0,), blue=True)
    trees(k, "outside_n", ((-3.8, -1, -21.5, 7.6, 2.0, "round"), (4.2, -1, -22.5, 9.6, 1.35, "column"), (5.8, -1, -24.0, 8.4, 1.2, "column"), (16.5, -1, -22.0, 9.2, 2.8, "umbrella"), (-19.0, -1, -22.5, 10.0, 3.2, "umbrella"), (-16.9, -1, -20.5, 7.2, 1.5, "round")), 320)

    k.zone = "outside_e"      # the aqueduct feeds the fountain in the east wall
    T.arcade(k, Lean((25.5, 0, 8.0), np.array([-0.34, 0, 0.94]), np.array([0.94, 0, 0.34]), 0.04, 0.0, 17), -15, 5, 5.2, 0.0, 4.6, 7.4, 1.5, 231)
    T.house(k, lean(EAST, 36.0, -16.0, 18, turn=0.2), 3.2, 0.0, (3.4, 3.0, 2.6), 5.0, 232, m, "lean", skip=(0,), blue=False)
    trees(k, "outside_e", ((20.5, -1, -10.0, 10.2, 1.4, "column"), (21.4, -1, -7.6, 8.6, 1.2, "column"), (21.0, -1, 8.5, 8.9, 2.7, "umbrella"), (20.0, -1, 14.0, 7.4, 1.9, "round")), 340)

    k.zone = "outside_s"
    F = lean(SOUTH, 5.2, 23.0, 19)
    T.house(k, F, 4.2, 2.0, (3.0,), 7.0, 241, m, "flat", foot=0.0, blue=True, ground="render", sides=(1, -1)); T.pergola(k, F, -3.2, 2.2, 5.0, 0.6, 4.4, r, 2.3)
    T.sail(k, W, [(3.2, 7.25, 23.4), (6.6, 7.3, 23.4), (6.5, 7.4, 27.4), (3.3, 7.35, 27.4)], 0, 0.3)
    F = lean(SOUTH, -5.0, 24.0, 20, turn=0.03)
    T.house(k, F, 3.6, 2.0, (2.8,), 6.0, 242, m, "lean", foot=0.0, blue=False, ground="render", smoke=0.6)
    T.house(k, lean(SOUTH, -1.6, 35.0, 21, turn=-0.05), 3.2, 0.0, (3.0, 3.0, 2.6), 6.0, 243, m, "flat", skip=(0,), blue=False)
    T.house(k, lean(SOUTH, 8.0, 38.0, 22), 3.8, 0.0, (3.2, 3.2, 2.6), 6.0, 244, m, "domes", skip=(0,), blue=False)
    T.house(k, lean(SOUTH, -9.4, 37.0, 23, turn=0.1), 2.9, 0.0, (3.2, 3.1), 6.0, 245, m, "gable", skip=(0,), blue=True)
    T.line_of_washing(k, W, (0.9, 6.9, 24.2), (-1.4, 6.7, 24.6), 246, 3)
    trees(k, "outside_s", ((-12.5, -1, 21.5, 8.8, 2.7, "umbrella"), (12.0, -1, 22.0, 9.8, 1.4, "column"), (13.6, -1, 21.0, 8.2, 1.15, "column"), (0.2, -1, 21.8, 6.6, 1.5, "round"), (-19.5, -1, 20.5, 7.8, 2.2, "round"), (20.0, -1, 21.0, 9.0, 2.8, "umbrella")), 360)
    rotor(k)


def lab_casters(lobes):
    """What stands in the evening sun on the west side: boxes (min, max) of the water tower, ellipsoids (centre, radii) of the tall trees below the third terrace."""
    tx, tz = LAB_TOWER
    out = [((tx - 1.25, 4, tz - 1.25), (tx + 1.25, 11.8, tz + 1.25)), ((tx - 1.22, 11.8, tz - 1.22), (tx + 1.22, 16.5, tz + 1.22)), ((tx - 1.5, 17.7, tz - 1.5), (tx + 1.5, 18.0, tz + 1.5))]
    out += [((tx + sx * 1.0 - 0.21, 16.4, tz + sz * 1.0 - 0.21), (tx + sx * 1.0 + 0.21, 17.8, tz + sz * 1.0 + 0.21)) for sx in (-1, 1) for sz in (-1, 1)]
    for (x, y, z, h, s, kind), q in zip(LAB_WEST_TREES, lobes):
        if h > 3 and y < 9:
            out += [tuple(e) for e in q]
    return out


def rotor(k):
    """The great vane of the survey tower, around its own axis (ArenaView turns the node "Rotor")."""
    k.zone = "rotor"; W = WORLD
    T.pole(k, W, (0, -0.3, 0), (0, 2.5, 0), 0.07, "metal", sides=6)
    for i in range(4):
        a = math.tau * i / 4; c, s = math.cos(a), math.sin(a); F = Frame((c * 2.0, 0.95, s * 2.0), (c, 0, s), (-s, 0, c))
        for y in (0.35, 1.55):
            T.pole(k, W, (0, y, 0), (c * 2.0, y, s * 2.0), 0.035, "metal")
        for q in (-1, 1):
            T.pole(k, F, (q * 0.5, -0.66, 0), (q * 0.5, 0.66, 0), 0.022, "metal", sides=3)
        n = 6; V, N, U = [], [], []
        for j in range(n + 1):      # half a cylinder of canvas
            t = -0.5 + j / n
            for y in (-0.62, 0.62):
                V.append(F.p(math.sin(t * math.pi) * 0.5, y, math.cos(t * math.pi) * 0.42)); N.append(F.d((math.sin(t * math.pi), 0, math.cos(t * math.pi)))); U.append((0.02 + (t + 0.5) * 0.1, 0.80 + (y + 0.62) * 0.12))
        k.part("sail").add(V, N, U, [x for j in range(n) for x in ((2 * j, 2 * j + 1, 2 * j + 3), (2 * j, 2 * j + 3, 2 * j + 2))], 0.8, np.zeros((len(V), 2)))


def build(name, k, m):
    {"lab": lab}[name](k, m)
