"""The great forms of the open land, two clips for each element. great_<element>_hold: it is gathered (loops; the rules let it take up to 2.6 s and as
long after that as they like); great_<element>: it is let loose, contact = it leaves (ActGreat: 0.24 s). Made to be read from behind and from far
away, as the lens of the open land sees them: whole arms, a whole back."""
import math

from fighter_clips import B_AIR, B_EARTH, B_FIRE, B_WATER, BASES, F, H, PALM_DOWN, PALM_FWD, PALM_UP, clip, merged, palms_out
from fighter_dsl import Fd, Hd, both

LIFTING = ((0.25, 0.9, 0.35), (-0.15, -0.25, 1.0))      # palm up under something heavy, fingers out
TO_THE_SKY = ((0.55, -0.45, 0.55), (-0.15, 0.20, 1.0))  # bent back, the palm flat under what hangs over them
LOOP = 48                                               # frames


def _round(n, at):
    """Keys of a loop of LOOP frames: at(angle) n times round."""
    return [(F(LOOP * k // n), at(2 * math.pi * k / n), "sp") for k in range(n)]


# ------------------------------------------------------------------ earth: the ground comes up with the hands
G_EARTH = merged(
    B_EARTH,
    dict(hp=(0, -0.03, -0.300), hips=(6, 0, 0), spine=(8, 0, 0), chest=(-2, 0, 0), neck=(-6, 0, 0), head=(-8, 0, 0), sl=(8, 2), sr=(8, 2)),
    both(H((0.20, 0.28, -0.14), LIFTING, (1.0, -0.5, -0.8))),
)
BASES["great_earth"] = G_EARTH


def _earth(a):
    lift, shake = 0.5 - 0.5 * math.cos(a), 0.006 * math.sin(a * 5)
    return merged(dict(hp=(shake, -0.03, -0.300 + 0.030 * lift), spine=(8 - 5 * lift, 0, 0), chest=(-2 - 5 * lift, 0, 0), sl=(8 + 4 * lift, 2), sr=(8 + 4 * lift, 2)),
                  both(H((0.20 + 0.02 * lift, 0.28 + 0.03 * lift, -0.14 + 0.13 * lift + shake), LIFTING, (1.0, -0.5, -0.8))))


clip("great_earth_hold", LOOP / 30, True, G_EARTH, _round(8, _earth), notes="As if under the whole ground: knees and back carry it, the hands come up inch by inch and sink again.")

clip("great_earth", 1.1, False, G_EARTH, [
    (0.0, {}, "lin"),
    (F(3), merged(dict(hp=(0.05, -0.05, -0.085), hips=(-4, -3, 0), spine=(-6, 0, 0), chest=(-10, 0, 0), neck=(4, 0, 0), head=(2, 0, 0), sl=(14, 0), sr=(14, 0),
                       fr=Fd(x=-0.20, y=0.22, lift=0.36, pitch=8)), both(H((0.14, 0.14, 0.42), PALM_FWD, (0.9, 0.0, -0.4)))), "io"),
    (F(7), merged(dict(hp=(0, 0.13, -0.370), hips=(14, 0, 0), spine=(20, 0, 0), chest=(16, 0, 0), neck=(-22, 0, 0), head=(-16, 0, 0), sl=(-4, 10), sr=(-4, 10),
                       fr=Fd(x=-0.27, y=0.34, lift=0.0, pitch=0, yaw=-14)), both(H((0.16, 0.34, -0.40), PALM_DOWN, (1.0, -0.3, -0.5)))), "in3"),
    (F(10), merged(dict(hp=(0, 0.14, -0.385), fr=Fd(x=-0.27, y=0.34, yaw=-14)), both(H((0.17, 0.34, -0.42), PALM_DOWN, (1.0, -0.3, -0.5)))), "out"),
    (F(15), merged(dict(hp=(0, 0.06, -0.250), hips=(2, 0, 0), spine=(-2, 0, 0), chest=(-8, 0, 0), neck=(2, 0, 0), head=(-2, 0, 0), sl=(12, 6), sr=(12, 6), fr=Fd(x=-0.27, y=0.34, yaw=-14)),
                   both(H((0.16, 0.46, 0.20), LIFTING, (1.0, -0.3, -0.7)))), "io"),
    (F(24), merged(dict(hp=(0, 0.05, -0.240), fr=Fd(x=-0.27, y=0.34, yaw=-14)), both(H((0.17, 0.43, 0.24), LIFTING, (1.0, -0.3, -0.7)))), "sp"),
    (F(33), dict(B_EARTH, _base=True), "io"),
], contact=F(7), notes="One foot comes up high and stamps, both palms with it; then the hands tear upwards what runs away under the ground. Contact = the foot (0.23 s).")


# ------------------------------------------------------------------ water: both arms round and round, and the back with them
G_WATER = merged(B_WATER, dict(hp=(0, -0.01, -0.170), hips=(2, 0, -10), spine=(2, 0, -2), chest=(-2, 0, -2), neck=(0, 0, 6), head=(-2, 0, 8)),
                 both(H((0.26, 0.24, 0.02), PALM_FWD, (1.0, -0.4, -0.5))))
BASES["great_water"] = G_WATER


def _water(a):
    hands = {}
    for ch, sg, th in (("hl", 1, a), ("hr", -1, a + math.pi)):
        up = math.sin(th)
        hands[ch] = Hd(p=(sg * (0.24 - 0.10 * math.cos(th)), 0.22 + 0.16 * math.cos(th), 0.04 + 0.38 * up), f=(sg * 0.35, 0.75, 0.55 * up + 0.25), m=(-sg * 0.1, 0.35, -1.0 if up < 0.3 else -0.5), e=(sg * 1.0, -0.4, -0.5))
    return dict(hands, hp=(0.035 * math.sin(a), -0.01, -0.170 - 0.020 * math.cos(2 * a)), hips=(2, 3 * math.sin(a), -10 + 9 * math.sin(a)), spine=(2, 3 * math.sin(a), -2 + 7 * math.sin(a)),
                chest=(-3, 4 * math.sin(a), -2 + 7 * math.sin(a)), neck=(0, -3 * math.sin(a), 6 - 10 * math.sin(a)), head=(-3, -3 * math.sin(a), 8 - 10 * math.sin(a)))


clip("great_water_hold", LOOP / 30, True, G_WATER, _round(8, _water), notes="One arm draws up what the other presses down, a whole circle each, the back swings between them.")

clip("great_water", 1.1, False, G_WATER, [
    (0.0, {}, "lin"),
    (F(4), merged(dict(hp=(0, -0.13, -0.300), hips=(10, 0, -6), spine=(16, 0, 0), chest=(12, 0, 0), neck=(-16, 0, 4), head=(-10, 0, 4), sl=(-4, -8), sr=(-4, -8), fl=Fd(pitch=10, pv=-0.07)),
                  both(H((0.20, -0.20, -0.42), ((0.2, 0.2, -1.0), (0.0, 1.0, 0.1)), (0.9, -1.0, -0.2)))), "io"),
    (F(7), merged(dict(hp=(0, 0.20, -0.160), hips=(2, 0, -2), spine=(0, 0, 0), chest=(-4, 0, 0), neck=(-4, 0, 2), head=(-4, 0, 2), sl=(6, 12), sr=(6, 12), fr=Fd(pitch=-32, pv=0.13)),
                  both(H((0.13, 0.50, 0.06), PALM_FWD, (0.9, -0.3, -0.8)))), "in"),
    (F(11), merged(dict(hp=(0, 0.23, -0.120), spine=(-5, 0, 0), chest=(-10, 0, 0), neck=(-2, 0, 2), head=(-6, 0, 2), sl=(14, 6), sr=(14, 6), fr=Fd(pitch=-36, pv=0.13)),
                   both(H((0.17, 0.36, 0.40), PALM_FWD, (1.0, 0.0, -0.5)))), "out"),
    (F(22), merged(dict(hp=(0, 0.20, -0.125), chest=(-8, 0, 0), fr=Fd(pitch=-30, pv=0.13)), both(H((0.20, 0.36, 0.36), PALM_FWD, (1.0, 0.0, -0.5)))), "sp"),
    (F(33), dict(B_WATER, _base=True), "io"),
], contact=F(7), notes="Down behind them with both arms, then the whole body rises and throws it forward and up, as one throws open a gate. Contact = the palms go through the front (0.23 s).")


# ------------------------------------------------------------------ fire: a sun over both hands
G_FIRE = merged(B_FIRE, dict(hp=(0, 0.0, -0.095), hips=(-2, 0, -8), spine=(-5, 0, 0), chest=(-10, 0, 0), neck=(-9, 0, 4), head=(-14, 0, 4), sl=(16, 0), sr=(16, 0)),
                both(H((0.20, 0.07, 0.46), TO_THE_SKY, (1.0, 0.2, -0.4))))
BASES["great_fire"] = G_FIRE


def _fire(a):
    k, shake = math.sin(a), 0.005 * math.sin(a * 6)
    return merged(dict(hp=(shake, 0.0, -0.095 - 0.020 * k), hips=(-2, 0, -8 + 2 * math.cos(a)), spine=(-5 + 2 * k, 0, 0), chest=(-10 + 2 * k, 1.5 * math.cos(a), 0)),
                  both(H((0.20 + 0.025 * k, 0.07, 0.46 - 0.030 * k + shake), TO_THE_SKY, (1.0, 0.2, -0.4))))


clip("great_fire_hold", LOOP / 30, True, G_FIRE, _round(8, _fire), notes="Upright, the back bent open, both arms straight up under the heat and the face turned to it; the weight of it makes them sink and rise.")

clip("great_fire", 1.1, False, G_FIRE, [
    (0.0, {}, "lin"),
    (F(4), merged(dict(hp=(0, -0.10, -0.120), hips=(-6, 0, -8), spine=(-12, 0, 0), chest=(-18, 0, 0), neck=(4, 0, 4), head=(0, 0, 4), sl=(18, -6), sr=(18, -6)),
                  both(H((0.16, -0.10, 0.47), TO_THE_SKY, (1.0, 0.5, -0.1)))), "io"),
    (F(7), merged(dict(hp=(0, 0.24, -0.235), hips=(12, 0, -4), spine=(18, 0, 0), chest=(18, 0, 0), neck=(-24, 0, 2), head=(-16, 0, 2), sl=(2, 16), sr=(2, 16), fl=Fd(pitch=0, pv=0.13), fr=Fd(pitch=-42, pv=0.13)),
                  both(H((0.08, 0.52, 0.10), PALM_FWD, (0.9, -0.2, -0.6)))), "in3"),
    (F(10), merged(dict(hp=(0, 0.26, -0.250), fl=Fd(pitch=0, pv=0.13), fr=Fd(pitch=-42, pv=0.13)), both(H((0.09, 0.52, -0.06), PALM_FWD, (0.9, -0.2, -0.6)))), "out"),
    (F(21), merged(dict(hp=(0, 0.20, -0.215), hips=(8, 0, -6), spine=(12, 0, 0), chest=(10, 0, 0), neck=(-20, 0, 4), head=(-14, 0, 4), fl=Fd(pitch=0, pv=0.13), fr=Fd(pitch=-36, pv=0.13)),
                   both(H((0.14, 0.44, -0.14), PALM_FWD, (0.9, -0.3, -0.7)))), "sp"),
    (F(33), dict(B_FIRE, _base=True), "io"),
], contact=F(7), notes="It is swung back over the head once more and then hurled down with everything from the rear heel up. Contact = it leaves the hands (0.23 s).")


# ------------------------------------------------------------------ air: the sky is stirred
G_AIR = merged(B_AIR, dict(hp=(0, 0.0, -0.045), hips=(-1, 0, -4), spine=(-4, 0, 0), chest=(-7, 0, 0), neck=(-7, 0, 2), head=(-10, 0, 2), sl=(14, 0), sr=(4, 0)),
               dict(hl=Hd(p=(0.10, 0.10, 0.48), f=(0, 0.2, 1), m=(-0.3, 1, 0), e=(1.0, 0.0, -0.4)), hr=Hd(p=(-0.34, 0.14, -0.22), f=(-0.7, 0.7, -0.1), m=(0, 0, -1), e=(-0.9, -0.7, -0.3))))
BASES["great_air"] = G_AIR


def _air(a):
    c, s = math.cos(a), math.sin(a)
    return dict(hl=Hd(p=(0.08 + 0.20 * c, 0.08 + 0.20 * s, 0.46), f=(0.5 * c, 0.5 * s, 1), m=(-0.6 * s, 0.6 * c, -0.3), e=(1.0, 0.0, -0.4)),
                hr=Hd(p=(-0.34 + 0.08 * c, 0.14 + 0.10 * s, -0.20 + 0.05 * s), f=(-0.7, 0.7, -0.1), m=(0, 0, -1), e=(-0.9, -0.7, -0.3)),
                hp=(0.030 * c, 0.030 * s, -0.045), hips=(-1 + 4 * s, -4 * c, -4), spine=(-4 + 4 * s, -4 * c, 0), chest=(-7 + 4 * s, -4 * c, 5 * c), neck=(-7 - 3 * s, 3 * c, 2), head=(-10 - 3 * s, 3 * c, 2))


clip("great_air_hold", LOOP / 30, True, G_AIR, _round(8, _air), notes="One arm stirs the sky over the head in a wide circle, the other lies out on the wind, and the whole body goes round after them on the toes.")

clip("great_air", 1.1, False, G_AIR, [
    (0.0, {}, "lin"),
    (F(4), dict(hp=(-0.02, -0.06, -0.140), hips=(2, 0, 26), spine=(2, 0, 20), chest=(-4, 0, 22), neck=(0, 0, -30), head=(-2, 0, -26), sl=(14, 0), sr=(14, 0),
                hl=Hd(p=(0.30, -0.06, 0.36), f=(0.6, -0.2, 0.8), m=(0, 1, 0.3), e=(1.0, -0.4, 0.0)), hr=Hd(p=(0.06, 0.22, 0.40), f=(0.4, 0.2, 1), m=(0.3, 1, 0), e=(-1.0, 0.1, -0.2))), "io"),
    (F(7), dict(palms_out((0.36, 0.72, 1.28), (-0.34, 0.76, 1.24)), hp=(0.02, 0.17, -0.120), hips=(5, 0, -12), spine=(8, 0, -8), chest=(6, 0, -10), neck=(-10, 0, 14), head=(-8, 0, 14), sl=(4, 10), sr=(4, 10),
                fl=Fd(pitch=-6, pv=0.13), fr=Fd(pitch=-40, pv=0.13)), "in3"),
    (F(11), dict(palms_out((0.50, 0.62, 1.36), (-0.48, 0.66, 1.32)), hp=(0.02, 0.19, -0.085), hips=(2, 0, -14), spine=(0, 0, -8), chest=(-4, 0, -8), neck=(-6, 0, 14), head=(-8, 0, 14), fr=Fd(pitch=-38, pv=0.13)), "out"),
    (F(22), dict(palms_out((0.54, 0.54, 1.40), (-0.52, 0.58, 1.36)), hp=(0.01, 0.15, -0.070), hips=(0, 0, -14), fr=Fd(pitch=-30, pv=0.13)), "sp"),
    (F(33), dict(B_AIR, _base=True), "io"),
], contact=F(7), notes="A last half turn winds it up, then both arms fly open and it is free. Contact = the palms part (0.23 s).")
