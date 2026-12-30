"""What stands beyond the three courts: where every house, terrace, tree and line of washing is. Pieces: town.py (surface "town"), grow.py ("leaf"),
canvas ("sail"). build_far.py turns it into game/assets/environment/far_<id>.glb. The parts that throw a shadow into a court (`casters`) are given to
court_parts.proxies as well, so both files agree.

Rules: calm and pale, two values at most; nothing solid nearer than 20.2 m from the middle (CLEAR) below 5 m, because the lens looks into the court from there when
a player stands with the back to a wall (build_far.py and run_court_tests.gd look for it); nothing taller than it was where a fighter is seen against it; no two houses, no two trees alike."""
import math
import numpy as np
import grow
import town as T
from meshkit import Frame, WORLD
from town import Lean

EYE = (0.0, 2.0, 0.0)
CLEAR = 20.2
NORTH = lambda x, z: ((x, 0, z), (1, 0, 0), (0, 0, -1))      # origin, along, into the wall: a front that looks at the court from its north side ...
SOUTH = lambda x, z: ((x, 0, z), (-1, 0, 0), (0, 0, 1))
WEST = lambda x, z: ((x, 0, z), (0, 0, -1), (-1, 0, 0))
EAST = lambda x, z: ((x, 0, z), (0, 0, 1), (1, 0, 0))


def lean(side, x, z, seed, amp=0.05, batter=0.004, turn=0.0):
    o, u, w = side(x, z); c, s = math.cos(turn), math.sin(turn); u, w = np.array(u, float), np.array(w, float)
    return Lean(o, u * c + w * s, w * c - u * s, amp, batter, seed)


def trees(k, zone, rows, first, fringe=0.4):
    out = []
    k.zone = zone
    for i, (x, y, z, h, s, kind) in enumerate(rows):
        lobes, _ = grow.plant(k, WORLD, (x, y, z), kind, h, s * (0.55 if kind == "column" else 1.0), first + i, EYE, fringe=fringe); out.append(lobes)
    return out


# ------------------------------------------------------------------ the lab: a town climbing the shoulder of the mesa

VANE = (10.5, 13.7, -30.8)      # foot of the great vane on the survey tower; the court file carries it as mark_rotor (its creak is placed there)
LAB_TOWER = (-26.8, 14.3)      # its shadow crosses the south half of the ring at dusk
LAB_WEST_TREES = ((-21.5, 4.9, 9.5, 4.4, 2.2, "umbrella"), (-21.6, 4.9, -14.5, 3.8, 1.6, "round"), (-22.1, 4.9, -10.6, 1.6, 0.95, "bush"), (-22.0, 4.9, 5.6, 1.4, 0.85, "bush"),
                  (-24.6, 7.2, 1.0, 7.2, 1.25, "column"), (-25.0, 7.2, -1.6, 5.8, 1.05, "column"), (-25.0, 7.2, -12.5, 1.8, 1.1, "bush"), (-32.0, 9.8, 8.5, 5.0, 2.9, "umbrella"))


def lab(k, m):
    r = np.random.default_rng(77)
    k.zone = "outside_w"
    T.terrace(k, lean(WEST, -20.95, 0.0, 1, 0.04), -18, 20, 0.1, 4.9, 2.65, 201, [(-7.0, 3.35, "hatch", {"lintel": "trim", "ledge": False}), (4.0, 3.3, "window_bars", {}), (13.4, 3.3, "window_bars", {})], (-10.4, -3.2, 8.4, 17.4), 3, (1, -1), out=(0.35, 0.55))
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
    T.sail(k, W, [(-23.3, 7.4, 1.5), (-23.3, 7.6, -5.5), (-21.15, 6.6, -5.3), (-21.15, 6.5, 1.3)], 1, 0.35)
    for z in (1.4, -5.4):
        T.pole(k, W, (-21.2, 4.9, z), (-21.2, 6.7, z), 0.06)
    T.line_of_washing(k, lean(WEST, -23.4, 0.0, 0, 0.0), (-13.9, 9.1, -0.4), (-9.0, 9.0, -0.4), 217, 5)
    T.pole(k, lean(WEST, -23.4, 0.0, 0, 0.0), (-13.9, 7.2, -0.4), (-13.9, 9.2, -0.4), 0.045); T.pole(k, lean(WEST, -23.4, 0.0, 0, 0.0), (-9.0, 7.2, -0.4), (-9.0, 9.1, -0.4), 0.045)
    trees(k, "outside_w", LAB_WEST_TREES, 300)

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
    top = T.tower(k, F, m, 2.2, 0.4, (2.92, 3.0, 2.74), 226, 0.5, open_h=1.7, windows=2)
    assert abs(top + 1.2 - VANE[1]) < 0.06, top; T.pole(k, F, (0, top - 0.2, 2.2), (0, top + 1.3, 2.2), 0.10, "metal", sides=6)
    T.house(k, lean(NORTH, 17.5, -33.0, 16, turn=-0.1), 3.0, 0.0, (3.2, 2.9), 5.0, 227, m, "flat", skip=(0,), blue=True)
    trees(k, "outside_n", ((-3.8, -1, -23.6, 7.8, 2.0, "round"), (4.2, -1, -22.5, 9.6, 1.35, "column"), (5.8, -1, -24.0, 8.4, 1.2, "column"), (16.5, -1, -22.0, 9.2, 2.8, "umbrella"), (-19.0, -1, -23.0, 10.0, 3.2, "umbrella"), (-16.9, -1, -22.2, 7.4, 1.5, "round")), 320)

    k.zone = "outside_e"      # the aqueduct feeds the fountain in the east wall
    T.arcade(k, Lean((25.5, 0, 8.0), np.array([-0.34, 0, 0.94]), np.array([0.94, 0, 0.34]), 0.04, 0.0, 17), -15, 5, 5.2, 0.0, 4.6, 7.4, 1.5, 231)
    T.house(k, lean(EAST, 36.0, -16.0, 18, turn=0.2), 3.2, 0.0, (3.4, 3.0, 2.6), 5.0, 232, m, "lean", skip=(0,), blue=False)
    trees(k, "outside_e", ((21.4, -1, -10.0, 10.4, 1.4, "column"), (22.0, -1, -7.6, 8.7, 1.2, "column"), (21.0, -1, 8.5, 8.9, 2.7, "umbrella"), (22.0, -1, 12.6, 7.4, 1.6, "round")), 340)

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
    trees(k, "outside_s", ((-12.5, -1, 21.5, 8.8, 2.7, "umbrella"), (12.0, -1, 22.0, 9.8, 1.4, "column"), (13.6, -1, 21.6, 8.2, 1.15, "column"), (0.2, -1, 22.1, 6.6, 1.5, "round"), (-20.9, -1, 24.0, 8.4, 2.2, "round"), (20.0, -1, 21.0, 9.0, 2.8, "umbrella")), 360)
    rotor(k)


def masses(rows, lobes):
    """Crowns of the tall trees as a few ellipsoids (centre, radii) for the shadow mesh."""
    out = []
    for (x, y, z, h, s, kind), q in zip(rows, lobes):
        if h <= 3 or y >= 9:
            continue
        n = 4 if kind == "column" else 1
        for i in range(0, len(q), n):
            c = np.array([e[0] for e in q[i:i + n]]); R = np.array([e[1] for e in q[i:i + n]]); m = c.mean(0); out.append((m, np.maximum(R.mean(0), np.abs(c - m).max(0) + R.mean(0) * [0.6, 0.8, 0.6]) if n > 1 else R[0]))
    return out


def casters(name):
    """The same trees grown once more, only for their shadow: build_court.py."""
    from meshkit import Kit
    rows, make = {"lab": (LAB_WEST_TREES, lab_casters), "cistern": (CISTERN_WEST_TREES, cistern_casters)}[name]
    return make(trees(Kit(1), "none", rows, {"lab": 300, "cistern": 440}[name]))


def lab_casters(lobes):
    """What stands in the evening sun on the west side: boxes (min, max) of the water tower, ellipsoids (centre, radii) of the tall trees below the third terrace."""
    tx, tz = LAB_TOWER
    out = [((tx - 1.25, 4, tz - 1.25), (tx + 1.25, 11.8, tz + 1.25)), ((tx - 1.22, 11.8, tz - 1.22), (tx + 1.22, 16.5, tz + 1.22)), ((tx - 1.5, 17.7, tz - 1.5), (tx + 1.5, 18.0, tz + 1.5))]
    out += [((tx + sx * 1.0 - 0.21, 16.4, tz + sz * 1.0 - 0.21), (tx + sx * 1.0 + 0.21, 17.8, tz + sz * 1.0 + 0.21)) for sx in (-1, 1) for sz in (-1, 1)]
    return out + masses(LAB_WEST_TREES, lobes)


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
        k.part("sail").add(V, N, U, [x for j in range(n) for x in ((2 * j, 2 * j + 1, 2 * j + 3), (2 * j, 2 * j + 3, 2 * j + 2))], 0.6, np.zeros((len(V), 2)))


# ------------------------------------------------------------------ the cistern: waterworks, vaulted halls, what is left of a colonnade

STANDPIPE = (-26.5, 15.6)      # its shadow crosses the court at dusk
NORIA = (8.4, 4.6, -24.6)      # axle of the water wheel, seen over the north wall; the court file carries it as mark_noria (the sound is placed there)
CISTERN_WEST_TREES = ((-21.8, 4.7, -16.4, 4.3, 2.0, "umbrella"), (-21.9, 4.7, 1.0, 1.5, 0.9, "bush"), (-25.0, 6.9, 1.2, 6.8, 1.2, "column"), (-25.4, 6.9, 3.4, 5.4, 1.05, "column"),
                      (-25.0, 6.9, -12.0, 4.6, 2.2, "umbrella"), (-22.6, -1.0, 12.6, 7.6, 1.8, "round"))
COLUMNS = ((-13.5, 3.6), (-10.3, 3.6), (-7.1, 3.6), (-3.9, 2.1), (-0.7, 1.3), (2.5, 2.9))


def cistern(k, m):
    r = np.random.default_rng(78); W = WORLD; ax, ay, az = NORIA
    k.zone = "outside_n"
    for z in (az - 1.5, az + 1.05):      # piers that carry the axle
        F = Lean((ax, 0, z + 0.45), (1, 0, 0), (0, 0, -1), 0.02, 0.012, 31)
        T.front(k, F, -1.0, 1.0, [(-1, 2.4, "rubble", 0.0, 1.0), (2.4, ay + 0.5, "rubble", 1.0, 0.0)], (), r, 0.5)
        for s in (1, -1):
            T.front(k, F.turned(s, 0, s), *((0.0, 0.45) if s > 0 else (-0.45, 0.0)), [(-1, 2.4, "rubble", 0.0, 1.0), (2.4, ay + 0.5, "rubble", 1.0, 0.0)], (), r, 0.45)
        T.box(k, F, (-1.1, ay + 0.48, -0.08), (1.1, ay + 0.72, 0.53), "trim", 0.6)
    T.arcade(k, Lean((0, 0, az + 0.2), (1, 0, 0), (0, 0, -1), 0.03, 0.0, 32), 3, 6, 4.4, 0.0, 5.6, 8.6, 1.4, 401)      # the launder that takes the lifted water away to the east
    T.house(k, lean(NORTH, -9.4, -21.0, 33), 4.2, 2.8, (3.0,), 7.0, 402, m, "flat", foot=0.0, blue=False, ground="render"); T.house(k, lean(NORTH, -18.0, -22.0, 34, turn=0.05), 4.0, 1.4, (3.0,), 6.0, 403, m, "lean", foot=0.0, blue=True, ground="render", smoke=0.6)
    T.house(k, lean(NORTH, -10.6, -23.4, 35), 1.7, 6.1, (3.0,), 3.4, 404, m, "domes", blue=False)
    T.pergola(k, lean(NORTH, -6.8, -21.0, 33), -1.5, 1.4, 6.0, 0.7, 4.3, r, 2.1); T.sail(k, W, [(-8.2, 8.15, -21.8), (-5.5, 8.15, -21.8), (-5.6, 8.2, -25.2), (-8.1, 8.2, -25.2)], 1, 0.28)
    T.house(k, lean(NORTH, -1.4, -36.0, 36, turn=0.06), 3.2, 0.0, (3.2, 3.0, 2.6), 6.0, 405, m, "gable", skip=(0,), blue=True); T.house(k, lean(NORTH, 4.8, -40.0, 37), 2.8, 0.0, (3.2, 3.2, 2.8), 6.0, 406, m, "flat", skip=(0,), blue=False)
    T.line_of_washing(k, W, (-7.3, 8.0, -24.2), (-3.9, 8.6, -36.2), 407, 0); T.line_of_washing(k, lean(NORTH, -18.0, -21.8, 0, 0.0), (-3.4, 4.35, -0.2), (-1.2, 4.3, -0.2), 408, 3, 0.1, 0.35)
    trees(k, "outside_n", ((-2.6, -1, -21.5, 7.8, 1.9, "round"), (1.2, -1, -22.5, 9.4, 1.3, "column"), (15.4, -1, -23.1, 7.8, 1.7, "round"), (-16.8, -1, -21.4, 8.7, 2.6, "umbrella"), (23.0, -1, -20.5, 9.0, 2.6, "umbrella")), 420)

    k.zone = "outside_e"
    F = Lean((23.0, 0, 0), (0, 0, 1), (1, 0, 0), 0.04, 0.0, 38)
    for a, b in ((-3, -2), (-1, 1), (2, 3)):      # an old arcade, whole arches between gaps
        T.arcade(k, F, a, b, 5.0, 0.0, 5.0, 8.0, 1.5, 410 + a)
    G = Lean((22.6, 0, 0), (0, 0, 1), (1, 0, 0), 0.03, 0.008, 39)      # the tank behind the fountain
    for f, a, b in ((G, -2.6, 2.6), (G.turned(2.6, 0, 1), 0.0, 5.0), (G.turned(-2.6, 0, -1), -5.0, 0.0)):
        T.front(k, f, a, b, [(0, 2.4, "rubble", 0, 1), (2.4, 4.8, "rubble", 1, 0), (4.8, 7.0, "rubble", 0, 1), (7.0, 9.6, "render", 0, 0.8)], [((a + b) / 2 + u, 7.6, "window_bars", {}) for u in (-1.2, 0.0, 1.2)], r, 0.5)
        T.box(k, f, (a - 0.12, 6.9, -0.10), (b + 0.12, 7.1, 0.0), "trim", 0.6, "k"); T.coping(k, f, a - 0.1, b + 0.1, 9.6, r, -0.14, 0.4, 0.26, 0.0)
    T.buttress(k, G, -2.15, 0.0, 6.2, r); T.buttress(k, G, 2.2, 0.0, 5.0, r, 0.8); T.flat(k, G, -2.6, 2.6, 9.55, 5.0); T.pipe(k, G, 1.3, 3.0, 9.2)
    T.house(k, lean(EAST, 34.0, 8.5, 40, turn=-0.1), 3.4, 0.0, (3.2, 3.0, 2.6), 5.0, 411, m, "lean", skip=(0,), blue=True); T.house(k, lean(EAST, 36.0, -9.0, 41, turn=0.12), 3.0, 0.0, (3.2, 3.0), 5.0, 412, m, "domes", skip=(0,), blue=False)
    trees(k, "outside_e", ((21.3, -1, -8.8, 9.8, 1.3, "column"), (21.6, -1, -11.2, 8.3, 1.15, "column"), (22.2, -1, 7.4, 7.5, 1.7, "round"), (20.6, -1, 13.6, 9.2, 2.7, "umbrella"), (31.0, -1, 6.0, 10.0, 3.0, "umbrella")), 430)

    k.zone = "outside_w"
    T.terrace(k, lean(WEST, -20.95, 0.0, 42, 0.04), -11, 18, 0.0, 4.7, 3.05, 413, [(-4.0, 3.3, "window_bars", {}), (10.5, 3.3, "window_bars", {})], (-7.6, 5.0, 14.6), 3, (1, -1), out=(0.35, 0.55))
    T.terrace(k, lean(WEST, -24.0, 0.0, 43, 0.04), -14.5, 14, 4.7, 6.9, 9, 414, [(-7.6, 4.75, "arch_shut", {"ledge": False}), (-3.6, 4.75, "arch", {"ledge": False, "lamp": 0.7}), (1.6, 4.75, "door", {"lintel": "trim", "ledge": False}), (8.0, 4.75, "arch_shut", {"ledge": False}), (11.4, 4.75, "arch_shut", {"ledge": False})], (-10.6, 5.0), 3, (1, -1))
    F = lean(WEST, -24.0, 0.0, 43, 0.04); T.front(k, F, -14.5, -10.9, [(-1, 2.0, "rubble", 0, 1), (2.0, 4.72, "rubble", 1, 0)], (), r, 0.45)      # the upper wall goes down to the ground where the lower one has ended
    for i, (z, hh) in enumerate(COLUMNS):      # what is left of a colonnade
        T.box(k, W, (-22.35, 4.7, z - 0.45), (-21.45, 5.1, z + 0.45), "trim", 0.5, "b"); T.revolve(k, W, (-21.9, 5.1, z), [(0.44, 0.0), (0.44, 0.12), (0.36, 0.2), (0.33, hh * 0.5), (0.30, hh)] + ([(0.42, hh + 0.10), (0.42, hh + 0.18)] if hh > 3.5 else [(0.0, hh + 0.22)]), "render", 9, 0.55 + 0.1 * math.sin(i * 2.1), 0.1, v=(0.1, 0.5))
    F = Lean((-21.45, 0, 0), (0, 0, -1), (-1, 0, 0), 0.02, 0.0, 44)
    for a, b in ((6.6, 8.7), (8.72, 10.4), (10.42, 14.1)):
        T.box(k, F, (a, 8.88, 0.0), (b, 9.40, 0.9), "trim", r.uniform(0.4, 0.7)); T.box(k, F, (a, 9.42, -0.10), (b - 0.05, 9.56, 1.0), "trim", r.uniform(0.4, 0.7))
    T.house(k, lean(WEST, -27.4, -4.5, 45), 3.6, 6.9, (3.2,), 4.4, 415, m, "flat", blue=False, doors=((0, 0.4, "door"),)); T.house(k, lean(WEST, -27.0, 6.8, 46, turn=0.05), 2.6, 6.9, (2.6,), 4.0, 416, m, "lean", blue=True)
    T.house(k, lean(WEST, -36.0, -7.4, 47), 3.4, 8.0, (3.0, 2.6), 5.0, 417, m, "gable", ground="render", blue=True, smoke=0.6); T.house(k, lean(WEST, -37.0, 3.4, 48, turn=-0.05), 2.8, 8.0, (3.0, 2.4), 5.0, 418, m, "flat", ground="render", blue=False)
    tx, tz = STANDPIPE; dirty = lambda y: 0.1 + 0.25 * max(0.0, 1 - (y - 2) / 4)
    T.revolve(k, W, (tx, 0, tz), [(1.75, 2.0), (1.70, 5.0), (1.62, 8.0), (1.55, 11.0)], "rubble", 18, 0.5, dirty); T.revolve(k, W, (tx, 0, tz), [(1.55, 11.0), (1.86, 11.35), (1.95, 11.40), (1.95, 11.75), (1.80, 11.80)], "trim", 18, 0.6, v=(0.02, 0.48), row=9)
    T.revolve(k, W, (tx, 0, tz), [(1.80, 11.80), (1.80, 13.2)], "render", 18, 0.6, v=(0.0, 0.5)); T.revolve(k, W, (tx, 0, tz), [(1.80, 13.2), (1.98, 13.28), (1.98, 13.50), (1.70, 13.55)], "trim", 18, 0.5, v=(0.02, 0.48), row=9); T.revolve(k, W, (tx, 0, tz), [(1.78, 13.52), (1.45, 14.05), (0.80, 14.45), (0.20, 14.62), (0.10, 15.4), (0.0, 15.9)], "metal", 18, 0.5, row=9)
    for i in range(6):
        a = math.tau * i / 6 + 0.35; G = Frame((tx + math.cos(a) * 1.83, 0, tz + math.sin(a) * 1.83), (-math.sin(a), 0, math.cos(a)), (-math.cos(a), 0, -math.sin(a))); T.face(k, G, ((-0.22, 12.05, 0), (0.22, 12.05, 0), (0.22, 12.95, 0), (-0.22, 12.95, 0)), T.S.opening("window_small"), 0.5, 0.8 if i % 2 else 0.0)
        T.box(k, G, (-0.30, 11.97, -0.08), (0.30, 12.05, 0.05), "trim", 0.6, "k")
    T.sail(k, W, [(-23.3, 7.0, 7.6), (-23.3, 7.1, 3.6), (-21.15, 6.4, 3.8), (-21.15, 6.3, 7.4)], 0, 0.3)
    for z in (3.8, 7.4):
        T.pole(k, W, (-21.2, 4.7, z), (-21.2, 6.5, z), 0.06)
    F = lean(WEST, -24.2, 0.0, 0, 0.0); T.line_of_washing(k, F, (-11.8, 8.9, 0.6), (-8.2, 8.8, 0.6), 419, 4)
    for u in (-11.8, -8.2):
        T.pole(k, F, (u, 6.9, 0.6), (u, 9.0, 0.6), 0.045)
    trees(k, "outside_w", CISTERN_WEST_TREES, 440)

    k.zone = "outside_s"      # reservoir halls: a row of plastered vaults
    F = lean(SOUTH, 0.0, 21.5, 49, 0.03); T.front(k, F, -14.2, 14.2, [(0, 2.2, "rubble", 0, 1), (2.2, 4.5, "rubble", 1, 0)], [(-8.0, 3.0, "arch_shut", {"ledge": False}), (2.6, 3.2, "window_bars", {}), (8.2, 3.2, "window_bars", {})], r, 0.5); T.coping(k, F, -14.4, 14.4, 4.5, r, -0.14, 0.3, 0.22, 0.03)
    T.vaults(k, F, -13.6, 13.6, 5, 4.72, 8.5, 451); T.flat(k, F, -14.2, 14.2, 4.6, 9.0)
    for u in (-8.2, 2.7):
        T.pipe(k, F, u, 0.5, 4.4)
    T.house(k, lean(SOUTH, -6.0, 36.0, 50, turn=0.05), 3.4, 0.0, (3.2, 3.2, 2.8), 6.0, 452, m, "gable", skip=(0,), blue=False, smoke=0.6); T.house(k, lean(SOUTH, 6.4, 38.0, 51), 3.0, 0.0, (3.2, 3.0, 2.8), 6.0, 453, m, "flat", skip=(0,), blue=True)
    trees(k, "outside_s", ((-17.6, -1, 21.0, 8.8, 2.6, "umbrella"), (17.0, -1, 21.8, 9.8, 1.35, "column"), (18.8, -1, 22.4, 8.3, 1.15, "column"), (23.6, -1, 19.0, 7.7, 2.0, "round")), 460)
    noria(k, m)


def cistern_casters(lobes):
    tx, tz = STANDPIPE
    out = [((-22.2, 5.0, z - 0.3), (-21.6, 5.2 + hh, z + 0.3)) for z, hh in COLUMNS] + [((-22.3, 8.8, -14.1), (-21.5, 9.45, -6.6))]
    out += [((tx - 1.45, 4.5, tz - 1.45), (tx + 1.45, 11.3, tz + 1.45)), ((tx - 1.7, 11.3, tz - 1.7), (tx + 1.7, 13.6, tz + 1.7)), ((tx - 1.0, 13.6, tz - 1.0), (tx + 1.0, 14.3, tz + 1.0))]
    return out + masses(CISTERN_WEST_TREES, lobes)


def noria(k, m):
    """Water-lifting wheel round its own axle (z); the node "Rotor" turns slowly."""
    k.zone = "rotor"; W = WORLD; R1, R0 = 4.5, 3.7; P = lambda a, r, z: (math.cos(a) * r, math.sin(a) * r, z)
    T.pole(k, W, (0, 0, -1.5), (0, 0, 1.5), 0.20, tone=0.4, sides=7)
    for z in (-0.55, 0.55):
        for rr, th in ((R1, 0.11), (R0, 0.07)):
            for i in range(28):      # rims of short pieces
                a, b = math.tau * i / 28, math.tau * (i + 1) / 28
                for s in (-1, 1):
                    T.face(k, W, (P(a, rr - th, z + s * 0.06), P(a, rr + th, z + s * 0.06), P(b, rr + th, z + s * 0.06), P(b, rr - th, z + s * 0.06)), T.run("timber", i * 0.9, 0.2), 0.4 + 0.2 * (i % 3 == 0), n=(0, 0, s))
                T.face(k, W, (P(a, rr + th, z - 0.06), P(a, rr + th, z + 0.06), P(b, rr + th, z + 0.06), P(b, rr + th, z - 0.06)), T.run("timber", i, 0.2), 0.5, n=P(a, 1, 0)); T.face(k, W, (P(a, rr - th, z - 0.06), P(a, rr - th, z + 0.06), P(b, rr - th, z + 0.06), P(b, rr - th, z - 0.06)), T.run("timber", i, 0.2), 0.3, n=P(a, -1, 0))
        for i in range(8):
            a = math.tau * i / 8; b = a + math.tau / 16; T.pole(k, W, P(a, 0.15, z), P(a, R1, z), 0.065, tone=0.3 + 0.05 * i, sides=4); T.pole(k, W, P(a, 1.9, z), P(b, R0, z), 0.040, tone=0.5, sides=3)
    for i in range(16):      # buckets of wood
        a = math.tau * (i + 0.5) / 16; e = 0.05
        for s in (1, -1):
            T.face(k, W, (P(a + s * 0.007, R0, -0.5), P(a + s * 0.007, R0, 0.5), P(a + s * 0.007, R1, 0.5), P(a + s * 0.007, R1, -0.5)), T.run("timber", i, 1.0), 0.6, n=(-math.sin(a) * s, math.cos(a) * s, 0))
        T.face(k, W, (P(a - e, R1 + 0.02, -0.5), P(a - e, R1 + 0.02, 0.5), P(a + e, R1 + 0.02, 0.5), P(a + e, R1 + 0.02, -0.5)), T.S.stuff("clay"), 0.4, n=P(a, 1, 0))


# ------------------------------------------------------------------ the kiln yard: kilns, sheds and a smithy at night

def kiln(k, m):
    r = np.random.default_rng(79); W = WORLD; glow = {"lamp": 1.0, "ledge": True}; dark = {"lamp": 0.0}
    k.zone = "outside_n"
    T.bottle(k, W, m, -9.5, -24.0, 3.3, 12.2, seed=1); T.bottle(k, W, m, 13.5, -27.0, 3.8, 14.6, seed=2); T.bottle(k, W, m, -21.5, -33.0, 3.2, 12.0, seed=3, holes=4); T.beehive(k, W, m, 3.6, -22.9, 2.6, 5.6)
    F = lean(NORTH, -0.6, -25.5, 61); T.shed(k, F, 3.2, 0.0, 4.7, 6.4, 5.0, 501, [(-2.1, 3.45, "window_small", dark), (0.0, 3.45, "window_small", glow), (2.1, 3.45, "window_small", {"lamp": 0.6})])
    T.house(k, lean(NORTH, 4.6, -38.0, 62, turn=0.05), 3.2, 0.0, (3.2, 3.0, 2.6), 6.0, 502, m, "gable", skip=(0,), blue=False, lit=0.5); T.house(k, lean(NORTH, -4.8, -41.0, 63, turn=-0.05), 3.0, 0.0, (3.2, 3.2, 2.8), 6.0, 503, m, "lean", skip=(0,), blue=True, lit=0.4)
    for a, b, rad in (((8.0, -1, -20.5), (8.0, 7.6, -20.5), 0.13), ((8.0, 5.2, -20.5), (5.0, 8.4, -20.9), 0.08), ((8.0, 7.4, -20.5), (5.0, 8.4, -20.9), 0.05), ((5.0, 8.4, -20.9), (5.0, 6.0, -20.9), 0.02)):      # a crane over the yard behind the gate, a crate of pots on its rope
        T.pole(k, W, a, b, rad, tone=0.25, sides=5)
    T.box(k, W, (4.5, 5.2, -21.4), (5.5, 6.0, -20.4), "timber", 0.3); T.box(k, W, (4.42, 5.55, -21.48), (5.58, 5.65, -20.32), "timber", 0.6)

    k.zone = "outside_w"
    climbing_kiln(k, m, -20.5, -1.5)
    F = lean(WEST, -20.9, 9.5, 64); T.shed(k, F, 3.6, 0.0, 4.8, 6.6, 4.6, 504, [(-2.4, 3.5, "window_small", {"lamp": 0.6}), (0.0, 3.5, "window_small", glow), (2.4, 3.5, "window_small", dark)])
    T.house(k, lean(WEST, -34.0, 9.0, 65, turn=0.1), 3.2, 1.0, (3.2, 3.2, 2.6), 5.0, 505, m, "gable", skip=(0,), blue=False, lit=0.5)
    trees(k, "outside_w", ((-22.0, 0.0, -11.5, 8.4, 1.3, "column"), (-23.6, 0.0, -13.4, 7.2, 1.15, "column"), (-28.5, 2.0, 14.0, 9.5, 3.0, "umbrella")), 520, 1.6)

    k.zone = "outside_e"      # the smithy behind the forge: a tall stack through a wide roof, its open side glowing
    F = lean(EAST, 20.85, 0.0, 66); T.shed(k, F, 5.6, 0.0, 4.8, 7.0, 6.0, 506, [(-3.6, 3.35, "window_lattice", {"lamp": 0.8, "size": 0.85}), (-1.6, 3.35, "window", dict(glow, size=0.85)), (1.6, 3.35, "window", dict(glow, size=0.85)), (3.6, 3.35, "window_lattice", {"lamp": 0.6, "size": 0.85})])
    m.add("kiln", (20.0, 3.7, -2.4), 0.11); m.add("kiln", (20.0, 3.7, 2.4), 0.11)      # under the eave: the stack stays dark
    stack(k, 23.3, 0.0, 0.95, 4.4, 10.6, dirt=0.80); m.add("smoke", (23.3, 10.9, 0.0), 0.85)
    T.bottle(k, W, m, 25.0, -15.0, 3.2, 11.6, seed=4); T.beehive(k, W, m, 23.4, 11.5, 3.0, 5.9); T.house(k, lean(EAST, 33.0, 6.0, 67, turn=-0.1), 3.2, 0.0, (3.2, 3.0, 2.6), 5.0, 507, m, "lean", skip=(0,), blue=True, lit=0.4)
    trees(k, "outside_e", ((21.6, -1, -8.6, 8.9, 1.2, "column"), (27.5, -1, 5.0, 10.4, 3.0, "umbrella"), (21.7, -1, 16.5, 8.5, 1.2, "column")), 530, 1.6)

    k.zone = "outside_s"      # drying sheds: racks under a long roof
    F = lean(SOUTH, -1.0, 21.0, 68); hs = [(float(u), 3.5, "window_small" if i % 3 else "hatch", glow if i in (4, 5) else {"lamp": 0.6} if i in (1, 7) else dark) for i, u in enumerate(np.arange(-7.4, 7.5, 1.85))]
    T.shed(k, F, 8.5, 0.0, 5.0, 7.1, 5.4, 508, hs)
    T.bottle(k, W, m, 14.5, 24.5, 3.3, 12.4, seed=5); T.beehive(k, W, m, -13.5, 23.1, 2.7, 5.7); T.house(k, lean(SOUTH, 3.4, 37.0, 69), 3.2, 0.0, (3.2, 3.2, 2.8), 6.0, 509, m, "flat", skip=(0,), blue=False, lit=0.5)
    trees(k, "outside_s", ((-18.5, -1, 24.0, 10.0, 2.8, "umbrella"), (9.6, -1, 21.5, 8.0, 1.1, "column")), 540, 1.6)


def stack(k, x, z, s, y0, y1, taper=0.10, dirt=0.35):
    """A square chimney of blackened slabs."""
    ys = T.cuts(y0, y1, 0.8)
    for j, (a, b) in enumerate(zip(ys[:-1], ys[1:])):
        sa, sb = (s * (1.22 - (0.22 + taper) * (y - y0) / (y1 - y0)) for y in (a, b)); d = min(0.95, dirt + 0.6 * (b - y0) / (y1 - y0))
        for u, w in (((1, 0, 0), (0, 0, 1)), ((0, 0, 1), (-1, 0, 0)), ((-1, 0, 0), (0, 0, -1)), ((0, 0, -1), (1, 0, 0))):
            F = Frame((x, 0, z), u, w); T.face(k, F, ((-sa, a, -sa), (sa, a, -sa), (sb, b, -sb), (-sb, b, -sb)), T.run("brick", x + j * 1.7, 2 * sa), 0.4 + 0.08 * (j % 2), 0, d)
    T.box(k, WORLD, (x - s - 0.05, y1, z - s - 0.05), (x + s + 0.05, y1 + 0.25, z + s + 0.05), "trim", 0.3, "b", 0.8)


def climbing_kiln(k, m, x0, z0, n=7, run=2.7, rise=1.15, half=3.5, spring=0.55, crown=1.55, base=3.2, foot=0.0):
    """One brick vault going up the hillside in steps; every chamber begins with a rib a hand's breadth proud, a spy hole over the crown of the one before."""
    F = Frame((x0, 0, z0), (0, 0, 1), (-1, 0, 0)); t = np.linspace(math.pi, 0, 13)

    def ring(i, off):
        y = base + i * rise + spring; return [(math.cos(a) * (half + off), y + math.sin(a) * (crown + off)) for a in t]

    def shell(o, w0, w1, tone, dirt):
        ws = T.cuts(w0, w1, 0.8); d = 0.86
        for a, b in zip(ws[:-1], ws[1:]):
            for j, ((x, y), (p, q)) in enumerate(zip(o[:-1], o[1:])):
                m_ = ((x + p) / 2, (y + q) / 2 - o[0][1]); T.face(k, F, ((x, y, a), (p, q, a), (p, q, b), (x, y, b)), (T.bricks(j, d) / T.S.LONG, T.run("brick", 0, 0)[1], T.bricks(j + 1, d) / T.S.LONG, T.run("brick", 0, 0, 0.0, min(1.0, (b - a) / 0.8))[3]), tone, 0, dirt, n=(m_[0] / half, m_[1] / crown + 0.05, 0))
            for s, (x, y) in ((-1, o[0]), (1, o[-1])):
                T.face(k, F, ((x, foot, a), (x, foot, b), (x, y, b), (x, y, a)), T.run("rubble", a, b - a), tone, 0, dirt, n=(s, 0, 0))
    was = None
    for i in range(n):
        w = i * run; o, q = ring(i, 0.16), ring(i, 0.0); y = o[0][1]
        for (a, b), (c, d) in zip(o[:-1], o[1:]):      # the upright end above the chamber before
            lo = [(a, foot if was is None else was[0][1] - 0.3), (c, foot if was is None else was[0][1] - 0.3)]
            rows = [lo[0][1], *([1.6, 3.2] if was is None else []), None]
            for r0, r1 in zip(rows[:-1], rows[1:]):
                T.face(k, F, ((a, r0, w), (c, r0, w), (c, d if r1 is None else r1, w), (a, b if r1 is None else r1, w)), T.run("brick" if r1 is None else "rubble", a, max(c - a, 0.05)), 0.36, 0, 0.5)
        shell(o, w, w + 0.46, 0.55, 0.35); shell(q, w + 0.46, w + run, 0.42, 0.45)
        for (a, b), (c, d), (e, f), (g, h) in zip(o[:-1], o[1:], q[1:], q[:-1]):
            T.face(k, F, ((a, b, w + 0.46), (c, d, w + 0.46), (e, f, w + 0.46), (g, h, w + 0.46)), T.run("trim", a, 0.3), 0.3, 0, 0.6, n=(0, 0, 1))
        if i:
            T.spy(k, Frame(F.p(0, base + (i - 1) * rise + spring + crown + 0.30, w), F.u, F.w), 0, 0, 0.17, 0.9 - 0.08 * i, 0.36, 0.5)
        was = q
    for u in (-2.0, 0.0, 2.0):
        T.spy(k, Frame(F.p(u, base + 0.50, 0), F.u, F.w), 0, 0, 0.24 if u else 0.33, 1.0, 0.36, 0.5)
    x, y = x0 - n * run - 1.0, base + n * rise; stack(k, x, z0, 1.0, y - 4.0, y + 7.5, 0.2); m.add("smoke", (x, y + 7.9, z0), 1.0)


# ------------------------------------------------------------------ what moves: doves, and the water that runs off everything in the storm

def perches(m, name):
    """Where doves sit (env_birds.gdshader brings them there and away again): copings well above the court's own wall."""
    r = np.random.default_rng(91)
    if name == "lab":      # along the aqueduct
        F = Frame((25.5, 0, 8.0), np.array([-0.34, 0, 0.94]), np.array([0.94, 0, 0.34])); rows = [F.p(u, 8.06, 0.15) for u in (-24.1, -23.4, -21.9, -16.6, -15.8, -15.3, -9.0, -8.2, -6.1, 1.2, 1.9, 3.3, 9.6)]
    else:                  # on what is left of the colonnade, and along the launder
        rows = [(-21.75, 9.56, z + r.uniform(-0.1, 0.1)) for z in (-13.2, -12.7, -11.1, -9.6, -9.0, -7.4)] + [(u, 9.26, NORIA[2] + 0.05) for u in (12.2, 13.0, 14.6, 15.1, 18.8, 22.0)]
    for q in rows:
        m.add("perch", q)


def strand(k, F, u, y0, y1, w, wide, foam=0.25):
    """Water falling free from an edge: a narrow sheet for env_flow (UV in metres down the fall, UV2.y across it)."""
    k.part("flow").add([F.p(u - wide / 2, y1, w), F.p(u + wide / 2, y1, w), F.p(u + wide * 0.62, y0, w - 0.02), F.p(u - wide * 0.62, y0, w - 0.02)], -F.w, [(u, 0), (u + wide, 0), (u + wide, y1 - y0), (u, y1 - y0)], [(0, 2, 1), (0, 3, 2)], 0.5, [[foam, -1], [foam, 1], [foam + 0.3, 1], [foam + 0.3, -1]])


def runoff(k, name, half=16.0):
    """Storm only (zone "storm"): the copings of the court shed the rain in thin strands at their joints, down the wall into the edge of the floor;
    behind them the cornices and waterspouts of the houses. One draw for all of it."""
    r = np.random.default_rng(92); k.zone = "storm"
    for side in (NORTH, SOUTH, EAST, WEST):
        o = {NORTH: (0, -half), SOUTH: (0, half), EAST: (half, 0), WEST: (-half, 0)}[side]; F = Frame(*side(*o)); u = -half + r.uniform(1.0, 2.2)
        while u < half - 1.0:
            for i in range(int(r.integers(1, 4))):
                strand(k, F, u + i * r.uniform(0.09, 0.2), 0.02, 3.20, -0.035 - 0.006 * i, r.choice([0.03, 0.04, 0.05, 0.08]), 0.0)
            if r.random() < 0.75:      # where it lands
                k.part("flow").add([F.p(a, b, -0.05) for a, b in ((u - 0.28, 0.0), (u + 0.36, 0.0), (u + 0.36, 0.30), (u - 0.28, 0.30))], -F.w, [(0, 0), (1, 0), (1, 1), (0, 1)], [(0, 1, 2), (0, 2, 3)], 0.5, [[2.0, 0.0]] * 4)
            u += r.uniform(1.8, 4.6)
    far = {"lab": [(NORTH, -10.75, -23.0, (-3.4, 1.7, 3.9), 5.2, 3.2), (SOUTH, 5.2, 23.0, (-3.8, 0.6, 3.6), 4.9, 3.0), (SOUTH, -5.0, 24.0, (-2.6, 2.9), 4.8, 3.0), (WEST, -23.5, 0.0, (-14.0, 1.6, 10.4), 7.0, 4.9), (WEST, -20.95, 0.0, (-13.5, -1.2, 6.2), 4.7, 2.8)],
           "cistern": [(NORTH, -9.4, -21.0, (-3.6, 0.8, 3.7), 5.7, 3.4), (SOUTH, 0.0, 21.5, (-11.0, -5.4, 0.2, 5.6, 11.1), 4.4, 2.8), (WEST, -24.0, 0.0, (-12.0, -1.0, 9.8), 6.7, 4.8), (WEST, -20.95, 0.0, (-9.4, 2.0, 8.0), 4.5, 2.8)]}[name]
    for side, x, z, us, y1, y0 in far:
        F = Frame(*side(x, z))
        for u in us:
            k.zone = "storm"; strand(k, F, u, y0, y1, -0.42, 0.16, 0.5); k.zone = {NORTH: "outside_n", SOUTH: "outside_s", WEST: "outside_w"}[side]; T.box(k, F, (u - 0.09, y1 - 0.02, -0.46), (u + 0.09, y1 + 0.10, 0.2), "trim", 0.4)


def apron(k):
    """Trodden ground from the outer face of the court's wall to what stands behind it: the lens looks over it when it stands outside."""
    for zone, side, o in (("outside_n", NORTH, (0, -17.0)), ("outside_s", SOUTH, (0, 17.0)), ("outside_e", EAST, (17.0, 0)), ("outside_w", WEST, (-17.0, 0))):
        k.zone = zone; F = Frame(*side(*o)); e = 5.0 if zone[-1] in "ns" else 0.0      # the corners belong to north and south
        us = T.cuts(-17.0 - e, 17.0 + e, 6.0)
        for a, b in zip(us[:-1], us[1:]):
            T.face(k, F, ((a, -0.35, 0.0), (b, -0.35, 0.0), (b, -0.5, 5.0), (a, -0.5, 5.0)), T.run("render", a, b - a, 0.72, 0.98), 0.35, 0, 0.55, n=(0, 1, 0))


def build(name, k, m):
    apron(k)
    {"lab": lab, "cistern": cistern, "kiln": kiln}[name](k, m)
    if name != "kiln":      # the kiln yard is only seen on a clear night
        perches(m, name)
        runoff(k, name)
