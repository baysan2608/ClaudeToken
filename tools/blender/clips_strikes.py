"""The second and third strike of every element's quick chain (FighterView.CHAINS).  Each has the contact time of the element's first
strike, starts and ends in the same stance, and the third is a leg technique.  The right leg kicks, the left one stands: its foot only
turns on the ball."""
import fighter_clips as C
from fighter_clips import B_AIR, B_EARTH, B_FIRE, B_WATER, F
from fighter_dsl import Fd, Hd, mirror_clipdef


def clip(name, dur, loop, base, keys, **kw):
    """fighter_clips.clip, where a key without an ease eases in and out."""
    return C.clip(name, dur, loop, base, [k if len(k) == 3 else (k[0], k[1], "io") for k in keys], **kw)


# ------------------------------------------------------------------ fire: jab, cross, roundhouse
clip("fire_cross", 0.3, False, B_FIRE, [
    (0.0, {}, "lin"),
    (F(1), dict(hp=(-0.03, -0.075, -0.175), hips=(1, 0, -34), spine=(8, 0, -10), chest=(5, 0, -14), neck=(-5, 0, 24), head=(-5, 0, 28), sr=(3, -10), sl=(1, 6),
                hr=Hd(p=(0.03, 0.08, -0.03), f=(0, 0.8, 0.6), m=(1, 0, 0), e=(-0.8, -0.8, -0.7)), hl=Hd(p=(-0.02, 0.36, 0.02)))),
    (F(3), dict(hp=(0.035, 0.20, -0.185), hips=(5, 2, 34), spine=(12, 0, 12), chest=(9, 3, 20), neck=(-10, -1, -30), head=(-9, -2, -32), sr=(4, 18), sl=(0, -8),
                fl=Fd(pitch=0, pv=0.13), fr=Fd(x=-0.15, y=-0.27, yaw=-8, pitch=-50, pv=0.13),
                hr=Hd(p=(-0.02, 1.04, 1.30), f=(0, 1, 0), m=(0.4, 0, -0.9), e=(-0.7, -0.2, -0.8), sp="rt"),
                hl=Hd(p=(-0.06, 0.13, 0.00), f=(0, 0.5, 0.9), m=(-1, 0, 0), e=(0.6, -0.4, -1.0))), "in3"),
    (F(5), dict(hp=(0.025, 0.135, -0.165), hips=(3, 1, 22), spine=(9, 0, 6), chest=(6, 1, 10), neck=(-7, 0, -16), head=(-6, 0, -18), sr=(2, 8), sl=(0, 0), fr=Fd(yaw=-20, pitch=-34, pv=0.13),
                hr=Hd(p=(-0.02, 0.42, 0.02), f=(-0.1, 1, 0.3), m=(1, 0, -0.3))), "out"),
    (F(9), dict(B_FIRE, _base=True), "io"),
], contact=F(3), notes="Rear cross: the coil goes back over the rear leg, then heel, hip and shoulder turn over the lead foot and the right fist goes straight down the line, "
   "left fist back at the chin. contact = fist extension (0.1 s), as fire_jab.")

clip("fire_kick", 0.4, False, B_FIRE, [
    (0.0, {}, "lin"),
    # the knee comes up and out to the side while the weight is already over the lead foot
    (F(1), dict(hp=(0.05, 0.10, -0.115), hips=(-2, 8, 4), spine=(6, 3, 0), chest=(3, 3, -8), neck=(-4, -4, 6), head=(-3, -5, 8), sl=(2, 4), sr=(3, 0),
                fl=Fd(yaw=18, pitch=-10, pv=0.13), fr=Fd(x=-0.36, y=0.02, lift=0.50, yaw=-20, pitch=-40, pv=0.0, kyaw=-35, kup=0.6),
                hl=Hd(p=(-0.03, 0.26, 0.02)), hr=Hd(p=(-0.12, 0.22, -0.06), f=(-0.2, 0.7, 0.7), m=(1, 0, 0), e=(-0.7, -0.4, -0.9)))),
    (F(3), dict(hp=(0.065, 0.13, -0.045), hips=(-16, 20, 52), spine=(-4, 8, 4), chest=(-3, 8, -18), neck=(4, -8, -20), head=(0, -10, -26), sl=(4, 2), sr=(0, -10),
                fl=Fd(yaw=48, pitch=-16, pv=0.13), fr=Fd(x=-0.12, y=0.87, lift=1.13, yaw=12, pitch=10, roll=-55, pv=0.0, kyaw=-20, kup=0.5),
                hl=Hd(p=(-0.04, 0.24, 0.04), f=(-0.1, 0.5, 0.9), m=(-1, 0, 0), e=(0.5, 0, -1)),
                hr=Hd(p=(-0.24, -0.16, -0.34), f=(-0.5, -0.2, -0.9), m=(1, 0, 0), e=(-0.4, -1.0, 0.1))), "in3"),
    (F(5), dict(hp=(0.065, 0.11, -0.055), hips=(-13, 18, 70), spine=(-3, 7, 6), chest=(-2, 7, -14), neck=(3, -8, -24), head=(0, -9, -28),
                fr=Fd(x=0.48, y=0.64, lift=1.04, yaw=52, pitch=6, roll=-50, pv=0.0, kyaw=-10, kup=0.5)), "out"),
    (F(7), dict(hp=(0.05, 0.10, -0.080), hips=(-4, 7, 26), spine=(3, 3, 0), chest=(2, 3, -8), neck=(-2, -4, -4), head=(-2, -4, -4),
                fl=Fd(yaw=26, pitch=-12, pv=0.13), fr=Fd(x=-0.08, y=0.32, lift=0.46, yaw=0, pitch=-30, roll=-10, pv=0.0, kyaw=0, kup=0.4),
                hr=Hd(p=(-0.08, 0.16, -0.16), f=(-0.2, 0.7, 0.4), m=(1, 0, 0), e=(-0.5, -0.8, -0.6))), "io"),
    (F(10), dict(hp=(0.0, 0.03, -0.135), hips=(1, 0, -14), spine=(7, 0, -4), chest=(4, 0, -5), neck=(-5, 0, 10), head=(-4, 0, 12), fl=Fd(yaw=0, pitch=-8, pv=0.13),
                 fr=dict(B_FIRE["fr"], lift=0.0, roll=0.0, kyaw=0.0, kup=0.0), hr=Hd(p=(0.02, 0.19, -0.05), f=(0, 0.6, 0.8), m=(1, 0, 0), e=(-0.3, 0, -1))), "io"),
    (F(12), dict(B_FIRE, _base=True), "io"),
], contact=F(3), notes="Roundhouse off the rear leg: the knee is thrown up and out, the hip turns over the standing foot and the shin whips round into the line at chest height, "
   "the trunk leaning away; snapped back and set down behind. contact = foot arrives (0.1 s). The left foot stands and turns on its ball.")

# ------------------------------------------------------------------ water: whip, returning backhand, low sweep
clip("water_back", 0.5, False, B_WATER, [
    (0.0, {}, "sp"),
    (F(3), dict(hp=(0.075, 0.085, -0.165), hips=(4, 5, 22), spine=(4, 5, 10), chest=(4, 6, 16), neck=(-2, -4, -18), head=(-2, -4, -22), sr=(3, 14), sl=(4, -8), fr=Fd(pitch=-28, pv=0.13),
                hr=Hd(p=(0.40, 0.22, 0.02), f=(0.9, -0.1, 0.4), m=(0, -0.9, -0.3), e=(-0.3, 0.2, -1)),
                hl=Hd(p=(0.32, -0.12, -0.16), f=(0.8, -0.6, 0.1), m=(0, 0, -1), e=(0.4, -1, -0.2))), "sp"),
    (F(5), dict(hp=(0.035, 0.05, -0.205), hips=(5, 1, 2), spine=(8, 1, 0), chest=(8, 0, 2), neck=(-6, 0, -2), head=(-5, 0, -4), sr=(2, 10), fr=Fd(pitch=-14, pv=0.13),
                hr=Hd(p=(0.22, 0.44, -0.06), f=(0.5, 1, 0.1), m=(0.9, -0.5, -0.1), e=(-0.8, 0, -0.8))), "sp"),
    (F(7), dict(hp=(-0.03, 0.075, -0.180), hips=(4, -3, -30), spine=(6, -4, -10), chest=(4, -5, -16), neck=(-4, 3, 26), head=(-4, 3, 30), sr=(6, 4), sl=(2, 10), fr=Fd(pitch=0, pv=0.13),
                hr=Hd(p=(-0.12, 0.545, 0.04), f=(-0.2, 1, 0.1), m=(0.9, 0.2, -0.3), e=(-0.8, -0.3, -0.6)),
                hl=Hd(p=(0.10, 0.18, -0.14), f=(0, 1, 0.3), m=(-0.6, 0.3, -0.7), e=(0.9, -0.5, -0.4))), "sp"),
    (F(10), dict(hp=(-0.075, -0.03, -0.150), hips=(1, -5, -44), spine=(1, -6, -12), chest=(-2, -8, -16), neck=(1, 4, 32), head=(0, 5, 34), sr=(10, -6),
                 hr=Hd(p=(-0.46, 0.14, 0.20), f=(-0.9, 0.3, 0.5), m=(0.2, 0.6, -0.7), e=(-0.3, -1, -0.2)),
                 hl=Hd(p=(-0.02, 0.36, -0.08), f=(-0.2, 1, 0.3), m=(-0.4, 0.4, -0.8))), "sp"),
    (F(15), {"_base": True}, "sp"),
], contact=F(7), lag={"hips": -0.8, "chest": 0.4, "neck": 1.0, "head": 1.6}, notes="The same arm on its way back: gathered at the far shoulder over the lead leg, "
   "the hips unroll onto the rear leg and draw a long backhand across the front; opens wide behind. contact = arm sweeps through the front (0.23 s).")

clip("water_sweep", 0.6, False, B_WATER, [
    (0.0, {}, "sp"),
    (F(3), dict(hp=(0.10, 0.09, -0.36), hips=(18, 6, -30), spine=(16, 4, -4), chest=(12, 4, 4), neck=(-22, -3, 14), head=(-14, -3, 16), sl=(0, 6), sr=(4, 0),
                fl=Fd(yaw=14, pitch=-14, pv=0.13), fr=Fd(x=-0.50, y=-0.24, lift=0.09, yaw=-60, pitch=-6, pv=0.0, kyaw=20, kup=0.4),
                hl=Hd(p=(0.40, 0.38, 0.16), f=(0.3, 0.9, -0.5), m=(0, 0, -1), e=(0.8, -0.6, 0.2), sp="rt"),
                hr=Hd(p=(-0.30, 0.16, -0.16), f=(-0.8, 0.5, 0.2), m=(0, 0, -1), e=(-0.6, -0.9, -0.1))), "sp"),
    (F(5), dict(hp=(0.12, 0.07, -0.44), hips=(12, 10, 0), spine=(14, 8, 6), chest=(10, 8, 12), neck=(-18, -8, -8), head=(-12, -8, -8),
                fl=Fd(yaw=34, pitch=-22, pv=0.13), fr=Fd(x=-0.62, y=0.40, lift=0.09, yaw=-20, pitch=6, roll=-24, pv=0.0, kyaw=10, kup=0.8),
                hl=Hd(p=(0.44, 0.24, 0.10), f=(0.7, 0.5, -0.4), m=(0, 0, -1), e=(0.7, -0.8, 0.3), sp="rt"),
                hr=Hd(p=(-0.40, 0.06, -0.06), f=(-1, 0.2, 0.2), m=(0, 0, -1), e=(-0.5, -1, 0))), "sp"),
    (F(7), dict(hp=(0.13, 0.03, -0.46), hips=(2, 14, 34), spine=(10, 10, 12), chest=(8, 8, 14), neck=(-14, -10, -26), head=(-10, -10, -28),
                fl=Fd(yaw=58, pitch=-26, pv=0.13), fr=Fd(x=-0.02, y=0.80, lift=0.10, yaw=8, pitch=14, roll=-38, pv=0.0, kyaw=0, kup=1.0),
                hl=Hd(p=(0.52, 0.02, 0.08), f=(0.9, 0.0, -0.3), m=(0, 0, -1), e=(0.6, -0.9, 0.4), sp="rt"),
                hr=Hd(p=(-0.44, -0.10, 0.02), f=(-1, -0.2, 0.3), m=(0, 0, -1), e=(-0.4, -1, 0.1))), "sp"),
    (F(9), dict(hp=(0.12, 0.02, -0.43), hips=(0, 14, 60), spine=(10, 8, 14), chest=(8, 6, 10), neck=(-14, -8, -38), head=(-10, -8, -38),
                fl=Fd(yaw=72, pitch=-22, pv=0.13), fr=Fd(x=0.56, y=0.62, lift=0.12, yaw=40, pitch=10, roll=-34, pv=0.0, kyaw=10, kup=0.9),
                hr=Hd(p=(-0.36, 0.06, -0.04), f=(-1, 0.4, 0.2), m=(0, 0, -1), e=(-0.5, -1, 0))), "sp"),
    (F(12), dict(hp=(0.08, 0.0, -0.30), hips=(6, 6, 14), spine=(8, 3, 4), chest=(6, 3, 2), neck=(-9, -3, -8), head=(-7, -3, -6),
                 fl=Fd(yaw=36, pitch=-10, pv=0.13), fr=Fd(x=0.02, y=0.10, lift=0.13, yaw=-14, pitch=-20, roll=0, pv=0.0, kyaw=0, kup=0.2),
                 hl=Hd(p=(0.14, 0.28, -0.20), f=(0.2, 1, -0.1), m=(-0.3, 0, -1), e=(0.9, -0.5, -0.4)),
                 hr=Hd(p=(-0.10, 0.22, -0.24), f=(-0.1, 1, -0.2), m=(0.5, 0, -1), e=(-0.6, -0.6, -0.9))), "sp"),
    (F(15), dict(hp=(0.0, -0.02, -0.17), hips=(1, 0, -17), spine=(3, 0, -5), chest=(2, 0, -5), neck=(-3, 0, 9), head=(-3, 0, 16), fl=Fd(yaw=8, pitch=0, pv=0.13),
                 fr=dict(B_WATER["fr"], lift=0.0, roll=0.0, kyaw=0.0, kup=0.0, pitch=0, pv=0.0)), "sp"),
    (F(18), {"_base": True}, "sp"),
], contact=F(7), notes="Low sweep: sinks onto the lead leg with one hand to the floor, the straight right leg draws a wide arc over the ground from behind to the far side, and the "
   "turn carries the body up again. contact = the leg passes in front (0.23 s). The left foot stands and turns on its ball.")

# ------------------------------------------------------------------ air: two palms, one palm off a turn, crescent kick
clip("air_palm", 0.35, False, B_AIR, [
    (0.0, {}, "lin"),
    (F(2), dict(hp=(-0.02, -0.07, -0.085), hips=(1, -3, -48), spine=(-1, -2, -16), chest=(-2, -3, -20), neck=(0, 2, 34), head=(0, 2, 40), sr=(4, -10), sl=(4, 8),
                fl=Fd(pitch=-16, pv=0.13), fr=Fd(yaw=-50, pitch=-14, pv=0.13),
                hr=Hd(p=(-0.10, -0.02, -0.16), f=(-0.2, 0.7, 0.8), m=(0.2, 1, -0.2), e=(-0.6, -1, -0.2)),
                hl=Hd(p=(-0.06, 0.44, 0.02), f=(-0.2, 0.7, 0.9), m=(-0.4, 0.9, 0.0), e=(0.8, -0.3, -0.8))), "out"),
    (F(4), dict(hp=(0.045, 0.15, -0.020), hips=(3, 3, 32), spine=(4, 2, 14), chest=(5, 4, 22), neck=(-6, -2, -32), head=(-5, -3, -34), sr=(4, 18), sl=(6, -10),
                fl=Fd(pitch=-14, pv=0.13), fr=Fd(yaw=-6, pitch=-54, pv=0.13),
                hr=Hd(p=(0.02, 0.97, 1.38), f=(-0.05, 0.25, 1), m=(0, 1, -0.25), e=(-0.7, 0, -0.9), sp="rt"),
                hl=Hd(p=(0.30, -0.22, -0.10), f=(0.7, -0.7, 0.3), m=(0.2, -0.4, -1), e=(0.4, -1, 0))), "in3"),
    (F(6), dict(hp=(0.050, 0.17, -0.008), hips=(3, 3, 38), chest=(4, 4, 26), hr=Hd(p=(0.05, 0.98, 1.42), f=(-0.05, 0.25, 1), m=(0, 1, -0.25), sp="rt"), hl=Hd(p=(0.36, -0.24, -0.02))), "out"),
    (F(8), dict(hp=(0.025, 0.08, -0.030), hips=(1, 0, 6), spine=(0, 0, 3), chest=(0, 0, 4), neck=(-1, 0, -6), head=(-2, 0, -4), sr=(3, 6), sl=(3, 0), fr=Fd(yaw=-20, pitch=-30, pv=0.13),
                hr=Hd(p=(-0.02, 0.40, 0.02), f=(0, 0.5, 1), m=(0.3, 1, 0)), hl=Hd(p=(0.18, 0.12, -0.08), f=(0.4, 0.5, 0.8), m=(-0.2, 0.8, -0.3))), "io"),
    (F(11), dict(B_AIR, _base=True), "io"),
], contact=F(4), notes="One palm off a turn: the body winds away to the right, spins over the lead foot up onto the toes and the right palm goes out at arm's length, the left arm "
   "streaming behind like a vane. contact = palm lands (0.13 s), as air_push.")

clip("air_kick", 0.45, False, B_AIR, [
    (0.0, {}, "lin"),
    (F(2), dict(hp=(0.05, 0.02, -0.075), hips=(-2, 8, -34), spine=(0, 3, -6), chest=(-1, 3, -6), neck=(0, -5, 20), head=(0, -6, 24), sl=(6, 0), sr=(6, 0),
                fl=Fd(yaw=6, pitch=-14, pv=0.13), fr=Fd(x=-0.52, y=0.02, lift=0.42, yaw=-34, pitch=0, pv=0.0, kyaw=10, kup=0.0),
                hl=Hd(p=(0.16, 0.36, 0.04), f=(0.4, 0.7, 0.7), m=(-0.3, 0.8, -0.5), e=(0.8, -0.6, -0.3)),
                hr=Hd(p=(-0.26, 0.20, 0.02), f=(-0.7, 0.6, 0.5), m=(0, 0.6, -0.8), e=(-0.6, -0.9, -0.2)))),
    (F(4), dict(hp=(0.06, 0.07, -0.010), hips=(-20, 12, 26), spine=(-2, 5, 6), chest=(2, 4, 0), neck=(6, -8, -14), head=(4, -9, -18), sl=(12, -4), sr=(12, -8),
                fl=Fd(yaw=34, pitch=-24, pv=0.13), fr=Fd(x=-0.04, y=0.74, lift=1.30, yaw=-6, pitch=72, pv=0.0, kyaw=0, kup=0.6),
                hl=Hd(p=(0.42, 0.10, 0.10), f=(1, 0.1, 0.3), m=(0, 0.3, -1), e=(0.4, -1, -0.1)),
                hr=Hd(p=(-0.42, -0.10, 0.04), f=(-1, -0.2, 0.2), m=(0, 0.3, -1), e=(-0.4, -1, -0.1))), "in"),
    (F(6), dict(hp=(0.065, 0.06, -0.012), hips=(-16, 12, 60), spine=(-1, 5, 10), chest=(2, 4, 4), neck=(4, -8, -34), head=(3, -9, -36),
                fl=Fd(yaw=52, pitch=-24, pv=0.13), fr=Fd(x=0.52, y=0.50, lift=1.02, yaw=30, pitch=56, pv=0.0, kyaw=0, kup=0.6),
                hl=Hd(p=(0.40, -0.10, 0.06), f=(0.9, -0.4, 0.3)), hr=Hd(p=(-0.36, 0.18, 0.08), f=(-0.9, 0.5, 0.3))), "out"),
    (F(9), dict(hp=(0.04, 0.02, -0.060), hips=(-3, 5, 18), spine=(0, 2, 2), chest=(0, 2, 0), neck=(0, -3, -6), head=(0, -4, -4), sl=(5, 0), sr=(5, 0),
                fl=Fd(yaw=24, pitch=-16, pv=0.13), fr=Fd(x=0.10, y=0.24, lift=0.36, yaw=-6, pitch=-16, pv=0.0, kup=0.2),
                hl=Hd(p=(0.14, 0.32, 0.02), f=(0.3, 0.6, 0.8), m=(-0.3, 0.9, -0.2), e=(0.6, -0.6, -0.8)), hr=Hd(p=(-0.16, 0.24, -0.08), f=(-0.3, 0.6, 0.8), m=(0.3, 0.9, -0.2), e=(-0.6, -0.6, -0.8))), "io"),
    (F(11), dict(hp=(0.005, 0.0, -0.060), hips=(0, 0, -12), spine=(-1, 0, -3), chest=(-2, 0, -4), neck=(0, 0, 9), head=(-1, 0, 11), fl=dict(B_AIR["fl"]),
                 fr=dict(B_AIR["fr"], lift=0.0, roll=0.0, kyaw=0.0, kup=0.0)), "io"),
    (F(14), dict(B_AIR, _base=True), "io"),
], contact=F(4), notes="Crescent kick: the straight right leg swings up from outside, crosses the front at head height with the sole turned in and falls away to the other side; "
   "arms spread like wings, up on the ball of the left foot. contact = the foot crosses the line (0.13 s).")

# ------------------------------------------------------------------ earth: right fist, left fist, the stone kicked away
cd = mirror_clipdef(C.CLIPS["earth_throw"], "earth_fist")
cd.base = B_EARTH                       # the mirrored clip's own last key ("_base") then lands in the stance as it is
cd.notes = ("The other hand: earth_throw with left and right exchanged, for the second stone of a chain; ends in the same stance. contact = fist lands (0.17 s).")
C._reg(cd)

clip("earth_kick", 0.6, False, B_EARTH, [
    (0.0, {}, "lin"),
    (F(2), dict(hp=(0.10, -0.01, -0.215), hips=(2, 6, -8), spine=(6, 2, -2), chest=(5, 2, -2), neck=(-6, -3, 5), head=(-6, -4, 6),
                fr=Fd(x=-0.30, y=0.04, lift=0.16, pitch=-6, pv=0.0, yaw=-24),
                hl=Hd(p=(0.10, 0.22, -0.40), f=(0, 1, 0.3), m=(-0.8, 0, 0.6), e=(0.9, -0.3, -0.7)), hr=Hd(p=(-0.10, 0.20, -0.42), f=(0, 1, 0.3), m=(0.8, 0, 0.6), e=(-0.9, -0.3, -0.7))), "out"),
    # the stomp that brings the stone up, and the same leg off the floor again
    (F(3), dict(hp=(0.11, 0.0, -0.250), spine=(9, 2, -2), chest=(7, 2, -2), fr=Fd(lift=0.0, pitch=0)), "in3"),
    (F(5), dict(hp=(0.20, 0.05, -0.185), hips=(-4, 10, 10), spine=(6, 3, 2), chest=(4, 3, 0), neck=(-4, -6, -4), head=(-4, -7, -4), sl=(4, 0), sr=(4, 0),
                fl=Fd(yaw=44, pitch=0, pv=0.13), fr=Fd(x=-0.16, y=0.30, lift=0.48, yaw=-10, pitch=-12, pv=0.0, kyaw=-8, kup=0.8),
                hl=Hd(p=(0.16, 0.30, -0.18), f=(0.2, 0.9, 0.6), m=(-0.4, 0, 1), e=(0.9, -0.3, -0.7)), hr=Hd(p=(-0.16, 0.24, -0.20), f=(-0.2, 0.9, 0.6), m=(0.4, 0, 1), e=(-0.9, -0.3, -0.7))), "out"),
    (F(7), dict(hp=(0.235, 0.14, -0.105), hips=(-20, 10, 30), spine=(-2, 5, 6), chest=(2, 4, 2), neck=(4, -8, -18), head=(2, -9, -20), sl=(0, -4), sr=(0, -12),
                fl=Fd(yaw=62, pitch=0, pv=0.13), fr=Fd(x=0.0, y=0.85, lift=1.17, yaw=2, pitch=62, pv=0.0, kyaw=0, kup=0.8),
                hl=Hd(p=(0.22, 0.08, -0.36), f=(0.3, 0.7, -0.5), m=(-1, 0, 0.2), e=(0.7, -1, -0.2)), hr=Hd(p=(-0.24, -0.10, -0.36), f=(-0.4, 0.5, -0.7), m=(1, 0, 0), e=(-0.5, -1, 0))), "in3"),
    (F(9), dict(hp=(0.235, 0.15, -0.110), hips=(-18, 10, 32), fr=Fd(x=0.02, y=0.87, lift=1.13, pitch=56)), "out"),
    (F(11), dict(hp=(0.20, 0.08, -0.170), hips=(-4, 8, 12), spine=(5, 3, 2), chest=(5, 2, 0), neck=(-4, -5, -6), head=(-4, -6, -6),
                 fl=Fd(yaw=48, pitch=0, pv=0.13), fr=Fd(x=-0.14, y=0.36, lift=0.42, yaw=-14, pitch=0, pv=0.0, kup=0.6),
                 hl=Hd(p=(0.10, 0.28, -0.26), f=(0, 1, 0.1), m=(-0.4, 0, -0.6), e=(1, -0.3, -0.6)), hr=Hd(p=(-0.12, 0.22, -0.30), f=(0, 1, 0.1), m=(0.4, 0, -0.6), e=(-1, -0.3, -0.6))), "io"),
    (F(14), dict(hp=(0.02, 0.02, -0.285), hips=(4, 0, -4), spine=(7, 0, -2), chest=(7, 0, -2), neck=(-7, 0, 4), head=(-7, 0, 4), fl=Fd(yaw=32, pitch=0, pv=0.0),
                 fr=dict(B_EARTH["fr"], lift=0.0, pitch=0.0, kup=0.0, kyaw=0.0)), "in"),
    (F(18), {"_base": True}, "io"),
], contact=F(7), notes="A stamp brings the stone up, the same leg leaves the floor and drives it off with the sole, straight ahead at chest height; comes down heavily into the horse stance. "
   "contact = foot meets the stone (0.23 s, the end of the start-up). The left foot stands and turns on its ball.")
