"""Clips that run into each other: the stone taken in stride, the four rides, the wall sent off, the fire drawn from a kiln.
In a ride and in a strike on the run the runtime moves the legs (docs/ANIMATION_RUNTIME.md); what is drawn here is the pose they start from."""
import math

from fighter_clips import (B_EARTH, B_GUARD, BASES, CLIPS, F, H, PALM_DOWN, PALM_FWD, PALM_UPIN, both, clip, merged, palms_out)
from fighter_dsl import Fd, Hd

SP = "sp"

# ------------------------------------------------------------------ a stone taken in stride
B_STRIDE = merged(
    dict(hp=(0, 0.04, -0.13), hips=(6, 0, 4), spine=(8, 0, -2), chest=(7, 0, -2), neck=(-9, 0, 0), head=(-8, 0, 0), sl=(0, 2), sr=(0, 2)),
    dict(hl=Hd(p=(0.00, 0.26, -0.18), f=(-0.2, 1, 0.5), m=(-0.9, 0, -0.4), e=(0.8, -0.6, -0.8)),
         hr=Hd(p=(-0.04, 0.10, -0.34), f=(0.2, 1, 0.2), m=(0.9, 0, -0.4), e=(-0.7, -0.8, -0.7))),
    dict(fl=Fd(x=0.12, y=0.32, yaw=4), fr=Fd(x=-0.12, y=-0.30, yaw=-14, pitch=-24, pv=0.13)),
)
BASES["stride"] = B_STRIDE
clip("earth_stride", 0.6, False, B_STRIDE, [
    (0.0, {}, SP),
    (F(2), dict(hp=(-0.05, 0.02, -0.215), hips=(10, -4, -16), spine=(17, -5, -10), chest=(13, -6, -12), neck=(-15, 3, 17), head=(-12, 3, 18), sr=(-6, -4), sl=(2, 6),
                hr=Hd(p=(-0.30, -0.06, 0.40), f=(0.1, 0.7, -0.6), m=(0.5, 0.4, 0.8), e=(-0.7, -1.0, 0.1), sp="rt"),
                hl=Hd(p=(-0.02, 0.36, -0.12), f=(-0.3, 1, 0.4), m=(-0.5, 0.6, -0.5), e=(0.9, -0.3, -0.7))), SP),
    (F(4), dict(hp=(-0.02, 0.06, -0.185), hips=(9, -2, -6), spine=(13, -2, -3), chest=(10, -2, -5), neck=(-12, 0, 6), head=(-10, 0, 7),
                hr=Hd(p=(-0.22, 0.34, 0.74), f=(0.1, 1, 0.3), m=(0.3, 0, 1), e=(-0.8, -0.8, -0.5), sp="rt")), SP),
    (F(7), dict(hp=(0.03, 0.14, -0.170), hips=(6, 2, 17), spine=(10, 2, 9), chest=(9, 2, 13), neck=(-10, 0, -18), head=(-8, 0, -20), sr=(2, 14), sl=(0, -8),
                hr=Hd(p=(-0.05, 0.94, 1.27), f=(0, 0.5, 1), m=(0.1, 1, -0.4), e=(-0.6, -0.4, -0.8), sp="rt"),
                hl=Hd(p=(0.12, -0.06, -0.34), f=(0, 1, 0), m=(-0.4, 0, 1), e=(0.6, -1.0, -0.1))), SP),
    (F(9), dict(hp=(0.03, 0.15, -0.165), hips=(5, 2, 20), chest=(8, 2, 15), hr=Hd(p=(0.00, 0.96, 1.24), sp="rt")), "out"),
    (F(13), dict(hips=(6, 0, 8), spine=(9, 0, 3), chest=(7, 0, 4), neck=(-9, 0, -6), head=(-8, 0, -7), sr=(0, 4), sl=(0, 0),
                 hr=Hd(p=(0.04, 0.40, -0.14), f=(0.1, 1, 0.3), m=(0.8, 0, -0.6), e=(-0.8, -0.5, -0.8)),
                 hl=Hd(p=(0.03, 0.12, -0.32), f=(-0.1, 1, 0.2), m=(-0.9, 0, -0.4))), SP),
    (F(18), {"_base": True}, SP),
], contact=F(7), notes="On the run: the hand scoops down past the hip as the leading heel strikes, takes the stone up with it and palms it away in one arc; "
     "contact = the stone leaves (0.23 s). The legs are the run's own at runtime.")

# ------------------------------------------------------------------ rides (loops; feet stand on what carries them)
RIDE_T = 1.0


def _loop(n, fn):
    return [(F(round(30 * RIDE_T * k / n)), fn(math.sin(2 * math.pi * k / n), math.cos(2 * math.pi * k / n)), SP) for k in range(n)]


RIDE_WATER = merged(
    dict(hp=(0.02, -0.02, -0.300), hips=(4, 0, -64), spine=(9, 0, 15), chest=(7, 0, 16), neck=(-6, 0, 14), head=(-8, 0, 17), sl=(4, 4), sr=(0, -4)),
    dict(hl=Hd(p=(0.16, 0.50, 1.03), f=(0.1, 1, 0.1), m=(-0.2, 0.1, -1), e=(0.8, -0.3, -0.8), sp="rt"),
         hr=Hd(p=(-0.30, -0.36, 0.60), f=(-0.2, -0.8, -0.6), m=(0.2, -0.5, 0.8), e=(-0.8, 0.0, 0.3), sp="rt")),
    dict(fl=Fd(x=0.04, y=0.35, yaw=-42), fr=Fd(x=-0.04, y=-0.33, yaw=-86)),
)
BASES["ride_water"] = RIDE_WATER
clip("ride_water", RIDE_T, True, RIDE_WATER, _loop(4, lambda s, c: dict(
    hp=(0.02 + 0.012 * s, -0.02, -0.300 + 0.018 * s), hips=(4, 1.5 * c, -64 + 2 * s), chest=(7 - 2 * s, 0, 16 + 2 * c),
    hl=Hd(p=(0.16 + 0.02 * c, 0.50, 1.03 + 0.03 * c), sp="rt"), hr=Hd(p=(-0.30 - 0.02 * s, -0.36 + 0.03 * c, 0.60 + 0.025 * s), sp="rt"))),
    notes="Rides a wave sideways as on a board: knees deep, the rear hand trails in the water, the front one feels ahead. Loops.")

RIDE_EARTH = merged(
    B_EARTH,
    dict(hp=(0, 0.0, -0.300), hips=(1, 0, 0), spine=(3, 0, 0), chest=(2, 0, 0), neck=(-2, 0, 0), head=(-3, 0, 0), sl=(-4, 6), sr=(-4, 6)),
    both(H((0.21, 0.20, -0.42), ((0.45, 1, 0.55), (0, 0.25, -1)), (1.0, -0.5, 0.1))),
    dict(fl=Fd(x=0.33, y=0.10, yaw=26), fr=Fd(x=-0.33, y=-0.06, yaw=-34)),
)
BASES["ride_earth"] = RIDE_EARTH
clip("ride_earth", RIDE_T, True, RIDE_EARTH, _loop(4, lambda s, c: merged(dict(
    hp=(0.006 * c, 0.0, -0.300 + 0.012 * s), chest=(2 - 2.0 * s, 0, 0), sl=(-4 + 2 * s, 6), sr=(-4 + 2 * s, 6)),
    both(Hd(p=(0.21, 0.20, -0.42 - 0.022 * s))))),
    notes="Square and heavy on a sliding slab, both palms pressing it down. Loops.")

RIDE_FIRE = merged(
    dict(hp=(0, 0.10, -0.185), hips=(20, 0, -8), spine=(15, 0, -3), chest=(9, 0, -3), neck=(-20, 0, 6), head=(-17, 0, 8), sl=(2, -10), sr=(2, -10)),
    both(Hd(p=(0.33, -0.27, 0.80), f=(0.9, 0.1, -0.25), m=(0.05, -0.75, -0.65), e=(0.7, -0.2, 0.7), sp="rt")),
    dict(fl=Fd(x=0.11, y=0.24, yaw=0), fr=Fd(x=-0.12, y=-0.34, yaw=-14, pitch=-32, pv=0.13)),
)
BASES["ride_fire"] = RIDE_FIRE
clip("ride_fire", 0.8, True, RIDE_FIRE, [(F(6 * k), merged(dict(
    hp=(0.004 * (-1) ** k, 0.10, -0.185 + 0.010 * math.sin(math.pi * k / 2)), chest=(9 + 1.5 * math.sin(math.pi * k / 2), 0, -3)),
    both(Hd(p=(0.33 + 0.008 * (-1) ** k, -0.27, 0.80 - 0.014 * math.sin(math.pi * k / 2)), sp="rt"))), SP) for k in range(4)],
    notes="Thrown forward by the jets: one line from the rear foot to the head, both palms driven back and down. Loops.")

RIDE_AIR = merged(
    dict(hp=(0.03, 0.03, -0.075), hips=(5, 0, -12), spine=(3, 0, -2), chest=(-1, 0, -2), neck=(-3, 0, 8), head=(-3, 0, 8), sl=(4, 0), sr=(4, 0)),
    dict(hl=Hd(p=(0.40, 0.16, -0.06), f=(0.8, 0.5, 0.3), m=(0.1, 0.3, -1), e=(0.4, -0.7, -0.8)),
         hr=Hd(p=(-0.42, -0.08, -0.16), f=(-0.8, 0.2, 0.3), m=(-0.1, 0.3, -1), e=(-0.4, -0.7, -0.8))),
    dict(fl=Fd(x=0.03, y=0.12, yaw=4, pitch=-12, pv=0.13), fr=Fd(x=-0.09, y=-0.34, yaw=-22, lift=0.20, pitch=-48, pv=0.13)),
)
BASES["ride_air"] = RIDE_AIR
clip("ride_air", RIDE_T, True, RIDE_AIR, _loop(4, lambda s, c: dict(
    hp=(0.03 + 0.012 * s, 0.03, -0.075 + 0.012 * c), hips=(5, 2.0 * s, -12), chest=(-1, -3.0 * s, -2),
    hl=Hd(p=(0.40, 0.16, -0.06 + 0.07 * s)), hr=Hd(p=(-0.42, -0.08, -0.16 - 0.07 * s)), fr=Fd(x=-0.09, y=-0.34 + 0.02 * c, yaw=-22, lift=0.20 + 0.03 * c, pitch=-48, pv=0.13))),
    notes="Nearly upright over the leading foot, the other leg let go behind, the arms trimming. Loops.")

# ------------------------------------------------------------------ small acts
clip("wall_send", 0.6, False, B_GUARD, [
    (0.0, {}, SP),
    (F(3), merged(dict(hp=(0, -0.09, -0.190), hips=(3, 0, -6), spine=(8, 0, 0), chest=(6, 0, 0), neck=(-8, 0, 3), head=(-6, 0, 3), sl=(4, -10), sr=(4, -10),
                       fl=Fd(lift=0.07, pitch=8, pv=-0.07)),
                  both(H((0.03, 0.15, -0.10), PALM_FWD, (0.9, -0.6, -0.7)))), SP),
    (F(7), merged(palms_out((0.13, 0.95, 1.14), (-0.13, 0.93, 1.12)),
                  dict(hp=(0, 0.25, -0.225), hips=(9, 0, 0), spine=(13, 0, 0), chest=(9, 0, 0), neck=(-15, 0, 0), head=(-12, 0, 0), sl=(0, 14), sr=(0, 14),
                       fl=Fd(x=0.19, y=0.44, lift=0.0, pitch=0, pv=0.0, yaw=8), fr=Fd(pitch=-30, pv=0.13))), SP),
    (F(10), merged(palms_out((0.13, 0.99, 1.10), (-0.13, 0.97, 1.08)), dict(hp=(0, 0.27, -0.235))), "out"),
    (F(14), merged({k: v for k, v in B_EARTH.items() if k != "fr"}, dict(hp=(0, 0.13, -0.215), fl=Fd(x=0.17, y=0.27, lift=0.07, pitch=6, pv=0.0), fr=Fd(pitch=-14, pv=0.13))), "io"),
    (F(18), merged(B_EARTH, dict(fl=dict(B_GUARD["fl"], lift=0.0, pitch=0), fr=dict(B_GUARD["fr"], pitch=0, pv=0.0))), "io"),      # (the feet go back as in the guard; the game steps them wider)
], contact=F(7), notes="Out of the raised guard: draws both palms in, steps in behind the wall and drives them forward; contact = the wall goes (0.23 s). The hands sink straight into the stance.")

B_HEARTH = merged(
    dict(hp=(0, 0.0, -0.17), hips=(2, 0, 0), spine=(3, 0, 0), chest=(2, 0, 0), neck=(-3, 0, 0), head=(-4, 0, 0), sl=(1, 0), sr=(1, 0)),
    dict(fl=Fd(x=0.24, y=0.10, yaw=16), fr=Fd(x=-0.24, y=-0.06, yaw=-24)),
)
BASES["hearth"] = B_HEARTH


def _hearth():
    keys = []
    for k in range(8):
        spec = {}
        turn = math.sin(2 * math.pi * k / 8)
        for ch, sg, th in (("hl", 1, 2 * math.pi * k / 8), ("hr", -1, 2 * math.pi * (k + 4) / 8)):
            # out to the fire at shoulder height, in across the breast, round and down past the other hip's side, out again
            c, s = math.cos(th), math.sin(th)
            spec[ch] = Hd(p=(sg * (0.12 + 0.17 * -s), 0.40 + 0.38 * c, 1.08 + 0.13 * c + 0.05 * s), f=(-0.4 * sg * s, 1, 0.45), m=(-0.8 * sg, 0.45 * c, 0.4), e=(0.9 * sg, -0.4, -0.7), sp="rt")
        reach = math.cos(4 * math.pi * k / 8)              # 1: a hand is out at the fire, -1: it has pulled, the weight went back with it
        spec.update(hp=(0.05 * turn, 0.01 + 0.065 * reach, -0.18 + 0.02 * reach), hips=(2, 0, -12 * math.cos(2 * math.pi * k / 8)), spine=(3, 0, -6 * math.cos(2 * math.pi * k / 8)),
                    chest=(2, 2 * turn, -9 * math.cos(2 * math.pi * k / 8)), neck=(-3, 0, 12 * math.cos(2 * math.pi * k / 8)), head=(-4, 0, 13 * math.cos(2 * math.pi * k / 8)))
        keys.append((F(6 * k), spec, SP))
    return keys


clip("hearth_draw", 1.6, True, B_HEARTH, _hearth(),
     notes="Hand over hand, out of the hips: they go to the fire with the hand that reaches and 13 cm back with every pull. Loops.")
