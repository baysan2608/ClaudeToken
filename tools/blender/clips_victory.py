"""How each of them wins: victory_<outfit> ends in the pose that victory_<outfit>_hold breathes in (FighterView.play_victory).
The game turns the winner to the camera and the result card covers the legs, so the hands, the shoulders and the head do the talking."""
from fighter_clips import B_IDLE, BASES, clip
from fighter_dsl import Fd, Hd, merged

IO, SP = "io", "sp"


def ends_in(name, pose, dur, keys, sway=0.006, breath=2.5, head=1.0, hold=3.4, notes=""):
    """The clip, and a loop of its last pose: breath in the chest and shoulders, weight that is never quite still.  `hold` is the
    length of one breath on screen; the loop is baked at twice that pace (FighterView.HOLD_PACE), half the data."""
    hold *= 0.5
    BASES[name] = pose
    clip("victory_" + name, dur, False, B_IDLE, [(0.0, {}, "lin")] + keys + [(dur, dict(pose), IO)], notes=notes)

    def add(ch, *d):
        return tuple(a + b for a, b in zip(pose.get(ch, (0.0,) * len(d)), d))
    clip(f"victory_{name}_hold", hold, True, pose, [
        (0.0, {}, SP),
        (hold * 0.32, dict(hp=add("hp", sway, 0.0, 0.003), chest=add("chest", -breath, 0.4, 0.0), sl=add("sl", breath * 1.4, 0.0), sr=add("sr", breath * 1.4, 0.0),
                           head=add("head", -head, head, -head * 0.6)), SP),
        (hold * 0.66, dict(hp=add("hp", -sway, 0.0, -0.003), chest=add("chest", breath * 0.4, -0.4, 0.0), sl=add("sl", -breath * 0.4, 0.0), sr=add("sr", -breath * 0.4, 0.0),
                           head=add("head", head, -head * 0.5, head)), SP),
    ], notes=f"What victory_{name} ends in, breathing. Loops; played at half speed.")


# ------------------------------------------------------------------ the player: the closing form, fist in palm, a small bow
PALM_L = Hd(p=(-0.125, 0.335, -0.150), f=(-0.15, 0.30, 1.0), m=(-1, 0.0, 0.0), e=(1.0, -0.2, -0.55), ow=1.0)
FIST_R = Hd(p=(0.090, 0.345, -0.105), f=(1.0, 0.12, 0.05), m=(0.0, -1.0, 0.0), e=(-1.0, -0.2, -0.45), ow=1.0)
P_PLAYER = merged(
    dict(hp=(0.0, 0.0, -0.012), hips=(-1, 0, -2), spine=(-1, 0, 0), chest=(-3, 0, 0), neck=(1, 0, 1), head=(2, 0, 1), sl=(-1, 2), sr=(-1, 2)),
    dict(hl=PALM_L, hr=FIST_R), dict(fl=Fd(x=0.085, y=0.01, yaw=12), fr=Fd(x=-0.085, y=-0.01, yaw=-12)))
ends_in("player", P_PLAYER, 2.6, [
    (0.30, dict(hp=(0.02, -0.02, -0.09), hips=(3, 0, -8), chest=(4, 0, -3), hl=Hd(p=(0.16, 0.24, -0.42), f=(0.4, 0.6, -0.9), m=(-0.4, 0.8, 0.6), e=(0.8, -0.8, -0.4)),
                hr=Hd(p=(-0.16, 0.22, -0.42), f=(-0.4, 0.6, -0.9), m=(0.4, 0.8, 0.6), e=(-0.8, -0.8, -0.4)), fr=Fd(x=-0.12, y=-0.06, lift=0.05, yaw=-18, pitch=-12)), IO),
    (0.50, dict(hp=(-0.01, 0.0, -0.05), fr=Fd(x=-0.085, y=-0.01, lift=0.0, yaw=-12, pitch=0), fl=Fd(x=0.12, y=0.06, lift=0.04, pitch=-10)), IO),
    (0.75, dict(hp=(0.0, 0.0, -0.010), hips=(-2, 0, -2), spine=(-3, 0, 0), chest=(-7, 0, 0), neck=(1, 0, 1), head=(-2, 0, 1), sl=(9, -2), sr=(9, -2), fl=Fd(x=0.085, y=0.01, lift=0.0, yaw=12, pitch=0),
                hl=Hd(p=(0.30, 0.20, 0.20), f=(0.3, 0.3, 1), m=(-0.8, 0.5, 0), e=(0.8, -0.6, -0.5)), hr=Hd(p=(-0.30, 0.20, 0.20), f=(-0.3, 0.3, 1), m=(0.8, 0.5, 0), e=(-0.8, -0.6, -0.5))), IO),
    (1.10, dict(P_PLAYER), IO),
    (1.22, dict(hp=(0.0, 0.0, -0.022), chest=(-1, 0, 0), sl=(-3, 4), sr=(-3, 4)), "out"),
    (1.62, dict(hp=(0.0, -0.045, -0.020), hips=(13, 0, -1), spine=(10, 0, 0), chest=(7, 0, 0), neck=(3, 0, 0), head=(9, 0, 1)), IO),
    (1.90, dict(hp=(0.0, -0.047, -0.020)), "lin"),
    (2.35, dict(P_PLAYER, chest=(-5, 0, 0), head=(0, 0, 1)), IO),
], notes="The player closes the form: the feet come together, the hands go out and up in one round and meet before the chest, fist in palm; a small bow.")

# ------------------------------------------------------------------ Mason: dusts his hands, folds his arms
ARMS_L = Hd(p=(-0.245, 0.245, -0.215), f=(-1.0, 0.0, 0.10), m=(0.0, -1.0, 0.1), e=(0.75, 0.15, -1.0), ow=1.0)
ARMS_R = Hd(p=(0.235, 0.300, -0.170), f=(1.0, -0.25, 0.22), m=(0.0, -1.0, 0.0), e=(-0.75, 0.15, -1.0), ow=1.0)
P_MASON = merged(
    dict(hp=(0.0, 0.0, -0.075), hips=(-3, 0, 0), spine=(-2, 0, 0), chest=(-6, 0, -2), neck=(3, 0, 1), head=(0, 3, 1), sl=(1, 4), sr=(1, 4)),
    dict(hl=ARMS_L, hr=ARMS_R), dict(fl=Fd(x=0.24, y=0.03, yaw=24), fr=Fd(x=-0.24, y=-0.02, yaw=-24)))
_D = dict(hp=(0.0, 0.0, -0.085), hips=(2, 0, -2), spine=(5, 0, 0), chest=(6, 0, 0), neck=(4, 0, 0), head=(10, 0, 0))


def _dust(up):
    """The palms brush past each other, one up, one down."""
    s = 0.055 * up
    return dict(hl=Hd(p=(-0.135, 0.33, -0.27 + s), f=(-0.35, 0.8, 0.5 + 0.3 * up), m=(-1, -0.25, 0), e=(0.9, -0.3, -0.7)),
                hr=Hd(p=(0.135, 0.33, -0.27 - s), f=(0.35, 0.8, 0.5 - 0.3 * up), m=(1, -0.25, 0), e=(-0.9, -0.3, -0.7)))


ends_in("mason", P_MASON, 2.5, [
    (0.20, dict(fl=Fd(x=0.21, y=0.08, lift=0.05, yaw=14, pitch=-6), hp=(-0.03, 0.0, -0.075)), IO),
    (0.40, merged(_D, dict(fl=Fd(x=0.24, y=0.03, lift=0.0, yaw=24, pitch=0)), _dust(1)), IO),
    (0.57, merged(_D, _dust(-1), dict(fr=Fd(x=-0.21, y=-0.07, lift=0.05, yaw=-24, pitch=-6), chest=(7, 0, 4))), IO),
    (0.74, merged(_D, _dust(1), dict(fr=Fd(x=-0.24, y=-0.02, lift=0.0, yaw=-24, pitch=0), chest=(6, 0, -3))), IO),
    (0.91, merged(_D, _dust(-1), dict(chest=(7, 0, 3))), IO),
    (1.08, merged(_D, _dust(1)), IO),
    (1.35, dict(hp=(0.0, 0.0, -0.070), chest=(-3, 0, 0), spine=(0, 0, 0), neck=(0, 0, 0), head=(0, 0, 0), sl=(5, -4), sr=(5, -4),
                hl=Hd(p=(0.10, 0.30, -0.22), f=(-0.2, 0.9, 0.2), m=(-0.6, -0.4, -0.6), e=(0.9, -0.4, -0.7)), hr=Hd(p=(-0.10, 0.32, -0.16), f=(0.2, 0.9, 0.2), m=(0.6, -0.4, -0.6), e=(-0.9, -0.4, -0.7))), IO),
    (1.90, dict(P_MASON, chest=(-3, 0, -2), sl=(4, 6), sr=(4, 6)), IO),
    (2.15, dict(P_MASON, hp=(0.0, 0.0, -0.090), chest=(-8, 0, -2), head=(-4, 3, 1)), "out"),
], sway=0.004, breath=3.2, head=0.8, hold=4.0, notes="Mason dusts the stone off his palms, plants himself and folds his arms.")

# ------------------------------------------------------------------ Tide: lets the water run off her sleeve
SLEEVE = Hd(p=(-0.34, 0.30, -0.02), f=(-0.75, 0.55, -0.75), m=(0.2, -0.3, -1.0), e=(-0.5, -0.4, -1.0), ow=1.0)
P_TIDE = merged(
    dict(hp=(-0.045, 0.0, -0.030), hips=(-2, -5, 8), spine=(0, 5, 2), chest=(-3, 5, 2), neck=(4, -3, -8), head=(5, -6, -14), sl=(-2, 0), sr=(4, 2)),
    dict(hl=Hd(p=(-0.26, 0.29, -0.20), f=(-1.0, 0.3, 0.15), m=(0.0, -0.3, 1.0), e=(0.8, -0.2, -0.9), ow=1.0), hr=SLEEVE),
    dict(fl=Fd(x=0.13, y=0.14, yaw=24, pitch=-14, pv=0.13), fr=Fd(x=-0.12, y=-0.05, yaw=-14)))
ends_in("tide", P_TIDE, 2.7, [
    (0.30, dict(hp=(0.02, 0.0, -0.10), hips=(3, 2, -8), chest=(5, 2, -2), hr=Hd(p=(0.04, 0.26, -0.36), f=(0.4, 0.8, -0.5), m=(0.6, 0, -1), e=(-0.7, -0.6, -0.9)),
                hl=Hd(p=(-0.02, 0.26, -0.26), f=(-0.4, 0.9, 0), m=(-0.4, 0, -1), e=(0.8, -0.4, -0.8))), SP),
    (0.75, dict(hp=(-0.03, 0.0, -0.045), hips=(-2, -4, 2), spine=(-1, 3, 2), chest=(-4, 4, 4), neck=(1, -2, -6), head=(0, -4, -10), sr=(10, 0),
                hr=Hd(p=(-0.32, 0.30, 0.16), f=(-0.6, 0.6, 0.7), m=(0.3, -0.2, -1), e=(-0.6, -0.5, -0.9)), hl=Hd(p=(-0.20, 0.28, -0.08), f=(-0.9, 0.6, 0.3), m=(0, -0.3, -1), e=(0.9, -0.2, -0.7)),
                fl=Fd(x=0.14, y=0.13, lift=0.03, yaw=20, pitch=-14, pv=0.13)), SP),
    # the left hand strokes the water down the forearm and off the fingers
    (1.25, dict(hp=(-0.05, 0.0, -0.035), hips=(-2, -5, 6), fl=Fd(x=0.13, y=0.14, lift=0.0, yaw=24, pitch=-14, pv=0.13),
                hr=Hd(p=(-0.36, 0.28, 0.10), f=(-0.9, 0.5, 0.0), m=(0.2, -0.2, -1), e=(-0.5, -0.4, -1.0)), hl=Hd(p=(-0.40, 0.33, 0.08), f=(-1, 0.3, 0.1), m=(0, -0.2, -1), e=(0.8, 0.0, -0.8))), SP),
    (1.55, dict(hr=Hd(p=(-0.36, 0.28, 0.02), f=(-0.8, 0.5, -0.6)), hl=Hd(p=(-0.34, 0.34, -0.02), f=(-0.9, 0.5, -0.4)), head=(6, -6, -16)), SP),
    (2.00, dict(P_TIDE, hp=(-0.05, 0.0, -0.040)), SP),
], sway=0.012, breath=2.2, head=1.6, hold=4.4, notes="Tide lifts her sleeve, strokes the water down it with the other hand and lets it run off her fingers, watching it go.")

# ------------------------------------------------------------------ Ember: blows out her fist
HIP_L = Hd(p=(0.060, 0.045, -0.395), f=(-0.55, 0.65, -0.55), m=(-0.9, -0.3, 0.2), e=(1.0, -0.55, 0.05), ow=1.0)
P_EMBER = merged(
    dict(hp=(0.050, 0.0, -0.035), hips=(-1, 6, 10), spine=(-1, -5, 4), chest=(-4, -6, 8), neck=(1, 1, -8), head=(0, 6, -12), sl=(4, 0), sr=(2, 2)),
    dict(hl=HIP_L, hr=Hd(p=(-0.10, 0.27, 0.12), f=(-0.05, 0.1, 1.0), m=(0.8, -0.6, 0.0), e=(-0.6, -0.1, -1.0), ow=1.0)),
    dict(fl=Fd(x=0.13, y=0.03, yaw=16), fr=Fd(x=-0.19, y=0.09, yaw=-30, pitch=0)))
_LIPS = Hd(p=(0.110, 0.315, 0.085), f=(0.2, 0.15, 1.0), m=(0.5, -0.8, 0.0), e=(-0.8, 0.0, -0.9), ow=1.0)
ends_in("ember", P_EMBER, 2.3, [
    (0.18, dict(hp=(0.0, 0.02, -0.12), hips=(4, 0, -12), chest=(7, 0, -6), hr=Hd(p=(0.0, 0.20, -0.20), f=(0, 0.6, 0.8), m=(1, 0, 0), e=(-0.6, -0.6, -1))), IO),
    (0.42, dict(hp=(0.03, 0.0, -0.045), hips=(0, 4, 4), spine=(2, -3, 4), chest=(2, -3, 6), neck=(6, 0, -4), head=(12, 2, -6), sr=(4, 6), sl=(3, 0), hl=HIP_L, hr=_LIPS,
                fr=Fd(x=-0.18, y=0.02, lift=0.05, yaw=-26, pitch=-10)), "out"),
    (0.62, dict(chest=(-5, -3, 6), sl=(7, 0), sr=(8, 5), neck=(2, 0, -4), head=(4, 2, -6), fr=Fd(x=-0.19, y=0.09, lift=0.0, yaw=-30, pitch=0)), IO),      # breath in
    (0.80, dict(chest=(8, -3, 6), sl=(0, 2), sr=(1, 8), neck=(8, 0, -4), head=(14, 2, -6), hr=Hd(p=(0.105, 0.325, 0.075))), "in"),                             # and out
    (1.20, dict(chest=(9, -3, 6), head=(15, 2, -6)), "lin"),
    (1.50, dict(chest=(2, -4, 7), head=(5, 5, -10), hr=Hd(p=(0.02, 0.36, 0.14), f=(0.1, 0.4, 1.0), m=(0.8, -0.6, 0), e=(-0.8, -0.1, -0.9))), IO),
    (1.72, dict(P_EMBER, chest=(-7, -6, 8), hr=Hd(p=(-0.13, 0.25, 0.15), f=(-0.15, -0.05, 1.0), m=(0.8, -0.6, 0.0), e=(-0.6, -0.1, -1.0))), "out"),
], sway=0.010, breath=2.6, head=2.0, hold=2.4, notes="Ember lifts her fist to her lips, blows it out like a lamp and tosses it up beside her shoulder, the other hand on her hip.")

# ------------------------------------------------------------------ Vane: turns into the wind
P_VANE = merged(
    dict(hp=(0.02, 0.02, -0.010), hips=(-3, 3, 26), spine=(-4, 3, 6), chest=(-9, 3, 6), neck=(-3, 0, 8), head=(-11, -3, 16), sl=(4, -10), sr=(4, -10)),
    dict(hl=Hd(p=(0.34, -0.10, -0.24), f=(0.8, -0.35, -0.35), m=(-0.2, 0.8, -0.6), e=(0.4, -1.0, 0.0), ow=1.0),
         hr=Hd(p=(-0.36, -0.06, -0.16), f=(-0.9, -0.25, -0.1), m=(0.2, 0.8, -0.6), e=(-0.4, -1.0, 0.0), ow=1.0)),
    dict(fl=Fd(x=0.07, y=0.06, yaw=26, pitch=-10, pv=0.13), fr=Fd(x=-0.10, y=-0.10, yaw=2, pitch=-34, pv=0.13)))
ends_in("vane", P_VANE, 2.6, [
    (0.35, dict(hp=(-0.02, -0.02, -0.075), hips=(3, -2, -22), spine=(3, -1, -8), chest=(4, -2, -10), neck=(0, 0, 14), head=(4, 0, 16),
                hl=Hd(p=(-0.12, 0.30, -0.20), f=(-0.6, 0.9, 0), m=(-0.2, 0, -1), e=(0.8, -0.3, -0.8)), hr=Hd(p=(-0.02, 0.16, -0.36), f=(0.2, 0.9, -0.5), m=(0.6, 0, -1), e=(-0.6, -0.8, -0.8))), SP),
    (0.90, dict(hp=(0.01, 0.01, 0.0), hips=(-2, 3, 10), spine=(-3, 2, 4), chest=(-6, 3, 6), neck=(-2, 0, 0), head=(-5, 0, 4), sl=(9, -4), sr=(9, -4),
                hl=Hd(p=(0.34, 0.18, 0.06), f=(0.8, 0.5, 0.4), m=(0, 0.4, -1), e=(0.6, -0.8, -0.3)), hr=Hd(p=(-0.34, 0.16, 0.10), f=(-0.8, 0.4, 0.4), m=(0, 0.4, -1), e=(-0.6, -0.8, -0.3)),
                fl=Fd(x=0.09, y=0.10, yaw=16, pitch=-16, pv=0.13), fr=Fd(x=-0.11, y=-0.10, lift=0.03, yaw=-10, pitch=-30, pv=0.13)), SP),
    (1.40, dict(P_VANE, sl=(8, -8), sr=(8, -8), hl=Hd(p=(0.40, 0.02, -0.02), f=(0.95, 0.0, 0.1), m=(0.0, 0.5, -0.9)), hr=Hd(p=(-0.42, 0.04, 0.04), f=(-0.95, 0.1, 0.2), m=(0.0, 0.5, -0.9))), SP),
    (2.00, dict(P_VANE, hp=(0.02, 0.02, 0.002), head=(-13, -3, 18)), SP),
], sway=0.012, breath=3.0, head=2.0, hold=4.6, notes="Vane opens her arms, turns until the wind is in her face and lets it take her sleeves.")

# ------------------------------------------------------------------ the Warden: hands behind the back
P_WARDEN = merged(
    dict(hp=(0.0, 0.0, 0.0), hips=(-1, 0, 0), spine=(-2, 0, 0), chest=(-7, 0, 0), neck=(4, 0, 0), head=(-2, 0, 0), sl=(1, -14), sr=(1, -14)),
    dict(hl=Hd(p=(-0.115, -0.215, -0.385), f=(-1.0, -0.15, -0.35), m=(0.0, -1.0, 0.2), e=(1.0, -0.55, 0.0), ow=1.0),
         hr=Hd(p=(0.105, -0.245, -0.345), f=(1.0, -0.15, -0.30), m=(0.0, -1.0, 0.2), e=(-1.0, -0.55, 0.0), ow=1.0)),
    dict(fl=Fd(x=0.085, y=0.0, yaw=14), fr=Fd(x=-0.085, y=0.0, yaw=-14)))
ends_in("warden", P_WARDEN, 2.6, [
    (0.40, dict(hp=(0.0, 0.0, -0.05), chest=(2, 0, -2), hl=Hd(p=(0.02, 0.32, -0.26), f=(0, 1, 0), m=(0, 0, -1), e=(0.9, -0.3, -0.7)), hr=Hd(p=(-0.02, 0.32, -0.26), f=(0, 1, 0), m=(0, 0, -1), e=(-0.9, -0.3, -0.7)),
                fr=Fd(x=-0.11, y=-0.05, lift=0.04, yaw=-18, pitch=-10)), IO),
    (0.65, dict(hp=(0.0, 0.0, -0.03), chest=(3, 0, -1), hl=Hd(p=(0.03, 0.25, -0.44)), hr=Hd(p=(-0.03, 0.25, -0.44)), fr=Fd(x=-0.085, y=0.0, lift=0.0, yaw=-14, pitch=0), fl=Fd(x=0.12, y=0.05, lift=0.04, yaw=10, pitch=-10)), IO),
    (0.95, dict(hp=(0.0, 0.0, -0.01), hips=(-1, 0, 0), spine=(-1, 0, 0), chest=(-3, 0, 0), neck=(2, 0, 0), head=(0, 0, 0), sl=(2, -8), sr=(2, -8), fl=Fd(x=0.085, y=0.0, lift=0.0, yaw=14, pitch=0),
                hl=Hd(p=(0.20, 0.02, -0.46), f=(0.2, -0.2, -1), m=(-0.4, -1, 0), e=(0.9, -0.7, 0)), hr=Hd(p=(-0.20, 0.02, -0.46), f=(-0.2, -0.2, -1), m=(0.4, -1, 0), e=(-0.9, -0.7, 0))), IO),
    (1.40, dict(P_WARDEN), IO),
    (1.85, dict(P_WARDEN, chest=(-5, 0, 0), neck=(8, 0, 0), head=(9, 0, 0)), IO),                      # the smallest of nods
], sway=0.002, breath=1.8, head=0.5, hold=5.0, notes="The Warden presses the last of it down, puts his hands behind his back and nods, once.")
