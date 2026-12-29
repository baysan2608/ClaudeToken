"""How each rival holds a guard: guard_<outfit> replaces `guard` for that outfit (FighterView). Same length, same loop, same hands
between him and the blow; what differs is what a stranger sees from 12 m: where the forearms are, how deep he stands, which way he turns."""
from fighter_clips import BASES, clip
from fighter_dsl import Fd, Hd, merged

SP = "sp"


def add(pose, ch, *d):
    return tuple(a + b for a, b in zip(pose.get(ch, (0.0,) * len(d)), d))


def guard(name, pose, half, notes):
    """A breath of 1.6 s between the pose and `half`."""
    BASES["guard_" + name] = pose
    clip("guard_" + name, 1.6, True, pose, [(0.0, {}, SP), (0.8, half, SP)], notes=notes)


# Mason: a gate. Forearms crossed before the face, feet wide, sunk between his own shoulders.
P = merged(
    dict(hp=(0, 0.0, -0.17), hips=(2, 0, -2), spine=(7, 0, 0), chest=(5, 0, 0), neck=(-3, 0, 1), head=(-2, 0, 1), sl=(9, 5), sr=(9, 5)),
    dict(hl=Hd(p=(-0.27, 0.300, 0.085), f=(-0.75, 0.10, 1.0), m=(0.3, -1.0, 0.2), e=(0.75, 0.25, -0.9)),
         hr=Hd(p=(0.27, 0.375, 0.085), f=(0.75, 0.10, 1.0), m=(-0.3, -1.0, 0.2), e=(-0.75, 0.25, -0.9))),
    dict(fl=Fd(x=0.27, y=0.10, yaw=22), fr=Fd(x=-0.27, y=-0.06, yaw=-26)))
guard("mason", P, dict(hp=(0, 0, -0.178), chest=(6.5, 0, 0), sl=(10.5, 5), sr=(10.5, 5)),
      "Mason's guard: forearms crossed before the face like a barred gate, wide and low. Loops.")

# Tide: gives way. Weight on the rear leg, the lead palm out to meet the blow and turn it, the other waiting at the elbow; both hands circle.
P = merged(
    dict(hp=(-0.02, -0.10, -0.150), hips=(-3, 0, -30), spine=(-1, 0, -4), chest=(1, 0, -4), neck=(1, 0, 14), head=(0, 0, 22), sl=(0, 2), sr=(0, 0)),
    dict(hl=Hd(p=(-0.10, 0.415, 0.02), f=(-0.25, 0.35, 1.0), m=(-0.35, 1.0, -0.1), e=(0.6, -0.1, -1.0)),
         hr=Hd(p=(0.20, 0.30, -0.12), f=(0.75, 0.55, 0.35), m=(0.2, 0.5, -1.0), e=(-0.8, -0.2, -0.8))),
    dict(fl=Fd(x=0.11, y=0.24, yaw=6, pitch=-10, pv=0.13), fr=Fd(x=-0.14, y=-0.19, yaw=-44)))
guard("tide", P, dict(hp=(0.01, -0.085, -0.158), chest=(2, 0, -7), hl=Hd(p=(-0.055, 0.400, 0.055)), hr=Hd(p=(0.17, 0.315, -0.155))),
      "Tide's guard: sits back on the rear leg, the lead palm out to turn the blow aside, the other hand under its elbow. Loops.")

# Ember: a shell. Fists at the temples, elbows on the ribs, folded over them, coming forward behind it.
P = merged(
    dict(hp=(0, 0.045, -0.150), hips=(5, 0, -12), spine=(14, 0, -2), chest=(13, 0, -3), neck=(-2, 0, 7), head=(2, 0, 8), sl=(10, 8), sr=(10, 8)),
    dict(hl=Hd(p=(-0.095, 0.185, 0.115), f=(-0.10, 0.10, 1.0), m=(-1.0, -0.35, 0.0), e=(0.15, 0.55, -1.0)),
         hr=Hd(p=(0.095, 0.165, 0.110), f=(0.10, 0.10, 1.0), m=(1.0, -0.35, 0.0), e=(-0.15, 0.55, -1.0))),
    dict(fl=Fd(x=0.15, y=0.20, yaw=2, pitch=-8, pv=0.13), fr=Fd(x=-0.16, y=-0.22, yaw=-34, pitch=-14, pv=0.13)))
guard("ember", P, dict(hp=(0.018, 0.050, -0.165), spine=(15, 2, -2), chest=(14.5, 2, -4)),
      "Ember's guard: fists at the temples, elbows on the ribs, folded over them. Loops.")

# Vane: edge on. Tall, turned sideways, one arm arched over the brow, the other palm low before the hip.
P = merged(
    dict(hp=(0, -0.03, -0.045), hips=(-2, 0, -34), spine=(-3, 0, -6), chest=(-3, 0, -6), neck=(1, 0, 18), head=(1, 0, 26), sl=(10, -2), sr=(0, 0)),
    dict(hl=Hd(p=(-0.03, 0.320, 0.335), f=(-1.0, 0.25, 0.25), m=(-0.1, 1.0, 0.25), e=(1.0, 0.15, -0.35)),
         hr=Hd(p=(0.10, 0.330, -0.255), f=(0.45, 0.65, -0.55), m=(0.15, 1.0, 0.45), e=(-0.8, -0.5, -0.6))),
    dict(fl=Fd(x=0.08, y=0.16, yaw=4, pitch=-26, pv=0.13), fr=Fd(x=-0.10, y=-0.13, yaw=-52)))
guard("vane", P, dict(hp=(0.008, -0.025, -0.038), hl=Hd(p=(-0.01, 0.330, 0.352)), hr=Hd(p=(0.085, 0.345, -0.235)), chest=(-4, 0, -7)),
      "Vane's guard: turned edge on, one arm arched over the brow, the other palm low before the hip, up on the lead toes. Loops.")

# The Warden: one hand is enough. Upright, the lead palm held out, the other hand behind his back.
P = merged(
    dict(hp=(0, -0.01, -0.030), hips=(0, 0, -16), spine=(-1, 0, -4), chest=(-2, 0, -5), neck=(1, 0, 10), head=(3, 0, 14), sl=(3, 2), sr=(0, -10)),
    dict(hl=Hd(p=(-0.045, 0.465, 0.000), f=(-0.05, 0.15, 1.0), m=(-0.1, 1.0, 0.0), e=(0.55, 0.0, -1.0)),
         hr=Hd(p=(0.105, -0.215, -0.340), f=(1.0, -0.15, -0.30), m=(0.0, -1.0, 0.2), e=(-1.0, -0.55, 0.0))),
    dict(fl=Fd(x=0.09, y=0.15, yaw=6), fr=Fd(x=-0.09, y=-0.13, yaw=-34)))
guard("warden", P, dict(hp=(0, -0.012, -0.034), chest=(-3.2, 0, -5), hl=Hd(p=(-0.045, 0.472, 0.007))),
      "The Warden's guard: upright, the lead palm held out against the blow, the other hand behind his back. Loops.")
