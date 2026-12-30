"""Nobody to stand on guard for: how people stand while they talk (FighterView.at_ease, LocomotionBlender.C.REST), and how they bow.
The weight is on one straight leg, the pelvis hangs to the other side and the shoulders level out over it; the arms hang.
rest_<outfit> is the same body with the hands where that rival keeps them."""
from fighter_clips import BASES, F, clip
from fighter_dsl import Fd, Hd, merged

SP = "sp"
STAND = merged(
    dict(hp=(0.030, 0.0, -0.008), hips=(0, -5.4, -5), spine=(1, 3.0, 0), chest=(-2, 2.6, 2), neck=(2, 0.4, 1), head=(-1, -1.4, 2), sl=(-1, 0), sr=(-1, 0)),
    dict(fl=Fd(x=0.095, y=-0.015, yaw=8), fr=Fd(x=-0.118, y=0.066, yaw=-25)))
HANG = dict(hl=Hd(p=(0.080, 0.040, -0.543), f=(0.03, 0.20, -0.98), m=(-0.95, -0.30, 0.0), e=(0.55, -0.83, 0.0)),
            hr=Hd(p=(-0.080, 0.046, -0.540), f=(-0.03, 0.22, -0.98), m=(0.95, -0.30, 0.0), e=(-0.55, -0.83, 0.0)))
# Mason: one hand laid over the other before the belt.  The Warden: a fist in the other hand, behind the back.
FOLDED = dict(hl=Hd(p=(-0.150, 0.215, -0.455), f=(-0.90, 0.10, -0.42), m=(0.05, -1.0, -0.15), e=(1.0, -0.35, -0.25), ow=1.0),
              hr=Hd(p=(0.115, 0.262, -0.440), f=(0.92, 0.0, -0.38), m=(0.0, -1.0, -0.10), e=(-1.0, -0.35, -0.25), ow=1.0))
BEHIND = dict(hl=Hd(p=(-0.115, -0.215, -0.385), f=(-1.0, -0.15, -0.35), m=(0, -1, 0.2), e=(1, -0.55, 0), ow=1.0),
              hr=Hd(p=(0.105, -0.245, -0.345), f=(1, -0.15, -0.30), m=(0, -1, 0.2), e=(-1, -0.55, 0), ow=1.0))


def rest(name, hands, notes, **own):
    """Six seconds: a breath on the one leg; then he takes the weight off it, breathes on the other, and sinks back."""
    base = merged(STAND, hands, own)
    BASES[name] = base

    def add(**d):
        return {k: tuple(a + b for a, b in zip(base[k], v)) for k, v in d.items()}
    clip(name, 6.0, True, base, [
        (0.0, {}, SP),
        (1.2, add(hp=(0.001, 0.002, 0.0), spine=(-0.4, 0, 0), chest=(-2.0, 0.2, 0), sl=(2.4, 0), sr=(2.1, 0), head=(0.8, 0, 0.6)), SP),
        (2.5, add(hp=(-0.001, -0.001, 0.0), spine=(0.5, 0, 0), chest=(0.9, 0, 0), sl=(-0.8, 0), sr=(-0.8, 0), head=(-0.4, 0.3, -0.4)), SP),
        (3.0, add(hp=(-0.008, 0.004, 0.0), hips=(0, 1.0, 0.6), spine=(0.2, -0.5, 0), chest=(0.4, -0.5, 0), sl=(0.0, 0), sr=(-0.4, 0), head=(-0.2, 0.8, -0.8)), SP),
        (3.8, add(hp=(-0.052, 0.018, 0.0), hips=(0, 8.6, 4.0), spine=(-0.4, -4.8, -1.0), chest=(-1.6, -4.0, -1.6), sl=(1.6, 0), sr=(2.2, 0), head=(0.6, 1.6, -1.8)), SP),
        (4.6, add(hp=(-0.050, 0.016, 0.0), hips=(0, 8.2, 3.6), spine=(0.4, -4.6, -0.8), chest=(0.7, -3.8, -1.2), sl=(-0.6, 0), sr=(-0.8, 0), head=(-0.3, 1.2, -1.0)), SP),
        (5.4, add(hp=(-0.012, 0.004, 0.0), hips=(0, 1.7, 0.9), spine=(0.2, -1.0, -0.2), chest=(0.3, -0.8, -0.3), sl=(-0.4, 0), sr=(-0.6, 0), head=(-0.1, 0.0, 0.0)), SP),
    ], lag={"chest": 0.8, "neck": 1.6, "head": 2.4}, notes=notes)


rest("rest", HANG, "Standing, nobody to fight: the weight on the left leg, the pelvis dropped to the other side, arms hanging with open hands; one slow breath, then "
     "the weight goes over to the right leg for another and back. Feet planted, knees nearly straight.")
rest("rest_mason", FOLDED, "The same for Mason: one hand laid over the other before the belt.", chest=(-3, 1.6, 1))
rest("rest_warden", BEHIND, "The same for the Warden: hands behind the back, chest open.", chest=(-6, 1.4, 1), neck=(4, 0.2, 1), sl=(1, -13), sr=(1, -13))


# ------------------------------------------------------------------ the bow before a duel
_MID = 0.029            # m: the free foot comes to the one he stands on, so the middle between them is a little to his left


def _on(x, y, z, turn):
    """Both hands on the thighs: the wrists at (x, y, z) from the middle between the feet; turn: 0 = palms from the side .. 1 = from the front."""
    f, m = (-0.10 * turn, 0.10, -0.99), (-1.0 + 0.85 * turn, -0.25 - 0.75 * turn, -0.06)
    return dict(hl=Hd(p=(_MID + x, y, z), f=f, m=m, e=(0.75, -0.65, 0.0), sp="rt", ow=1.0),
                hr=Hd(p=(_MID - x, y, z), f=(-f[0], f[1], f[2]), m=(-m[0], m[1], m[2]), e=(-0.75, -0.65, 0.0), sp="rt", ow=1.0))


def _bend(deg, back, z, look=0.0):
    """`deg` of the chest from upright, out of the hips first, then spine and chest; neck and head go on with the line. `back`: how far the hips go back."""
    return dict(hp=(_MID, -back, z), hips=(deg * 0.56, 0, 0), spine=(deg * 0.26, 0, 0), chest=(deg * 0.18 - 1.5, 0, 0),
                neck=(deg * 0.15 + 1.0, 0, 0), head=(deg * 0.12 + look, 0, 0), sl=(-1, deg * 0.10), sr=(-1, deg * 0.10))


_TOGETHER = dict(fr=Fd(x=_MID * 2 - 0.095, y=-0.013, lift=0.0, yaw=-8, pitch=0.0))         # (the left foot stays where it stands in rest)
clip("bow", 2.0, False, BASES["rest"], [
    (0.0, {}, "lin"),
    # the free foot is lifted in beside the other, the hands come to the thighs, he straightens
    (F(2), dict(hp=(0.034, -0.002, -0.008), fr=Fd(x=-0.116, y=0.063, lift=0.012, yaw=-24, pitch=-14, pv=0.13)), "io"),
    (F(5), dict(hp=(0.036, -0.004, -0.007), fr=Fd(x=-0.080, y=0.028, lift=0.045, yaw=-16, pitch=-9, pv=0.13)), "lin"),
    (F(8), dict(fr=Fd(x=_MID * 2 - 0.097, y=-0.011, lift=0.012, yaw=-9, pitch=-2)), "lin"),
    (F(10), merged(_bend(0, 0.0, -0.009, -1.0), _TOGETHER, _on(0.205, 0.075, 0.862, 0.35), dict(chest=(-3.5, 0, 0), sl=(1, -2), sr=(1, -2))), "io"),
    (0.42, merged(_bend(0, 0.0, -0.009, -1.0), _TOGETHER, _on(0.200, 0.080, 0.860, 0.45), dict(chest=(-3.5, 0, 0), sl=(1, -2), sr=(1, -2))), "lin"),
    # down out of the hips, the hands go down the thighs
    (0.68, merged(_bend(26, 0.058, -0.010), _TOGETHER, _on(0.150, 0.078, 0.825, 0.80)), "in"),
    (0.96, merged(_bend(47, 0.100, -0.016), _TOGETHER, _on(0.118, 0.052, 0.770, 1.0)), "out"),
    (1.22, merged(_bend(48.5, 0.102, -0.017), _TOGETHER, _on(0.117, 0.052, 0.766, 1.0)), "lin"),
    # and up, the head last
    (1.55, merged(_bend(22, 0.048, -0.009, 5.0), _TOGETHER, _on(0.152, 0.078, 0.830, 0.75)), "io"),
    (1.84, merged(_bend(0, 0.0, -0.009, 1.0), _TOGETHER, _on(0.205, 0.070, 0.860, 0.35), dict(chest=(-2.5, 0, 0))), "out"),
    (2.0, merged(_bend(0, 0.0, -0.009), _TOGETHER, HANG), "io"),
], lag={"neck": 1.0, "head": 2.0}, notes="Two who are about to fight greet each other: the free foot is lifted in beside the other, the trunk goes down out of the hips, "
   "the hands slide down the thighs, the look goes to the floor; up again, the head last. Starts in rest, ends upright with the feet together.")
