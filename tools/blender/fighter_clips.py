"""Clip catalogue for the fighter.  Pure data/choreography on top of fighter_dsl (see fighter_pose for the
channel semantics).  Time in seconds, 30 fps.  Left hand/foot are authored, the right side is the same
unless stated; `both()` / `both_feet()` mirror a spec onto the other side.

Authoring frame A: x = character left, y = forward, z = up.  Hand positions `p` are wrist positions
relative to the chest-posed rest shoulder joint (m, chest axes); f = finger direction, m = palm normal.
"""
import math

from fighter_dsl import (ClipDef, Hd, Fd, both, both_feet, merged, mirror_clipdef)

CLIPS = {}
ORDER = []


def clip(name, dur, loop, base, keys, contact=None, notes="", lag=None, **extra):
    cd = ClipDef(name, dur, loop, base, keys, contact, notes, lag, None, extra)
    CLIPS[name] = cd
    ORDER.append(name)
    return cd


def mirror(src, name, notes=None):
    cd = mirror_clipdef(CLIPS[src], name)
    if notes is not None:
        cd.notes = notes
    CLIPS[name] = cd
    ORDER.append(name)
    return cd


# ====================================================================================================
# BASE POSES (full specs; rest pose is the default underneath)
# ====================================================================================================
def _relaxed_hands():
    return both(Hd(p=(-0.06, 0.22, -0.40), f=(0.0, 1.0, -0.6), m=(-1, 0, 0.3), e=(0.7, -0.5, -1.0)))


B_IDLE = merged(
    dict(hp=(-0.010, 0, -0.055), hips=(0, 0, -11), spine=(3, 0, -3), chest=(3, 0, -3), neck=(-2, 0, 7), head=(-4, 0, 9),
         sl=(-2, 0), sr=(-2, 0)),
    dict(hl=Hd(p=(-0.03, 0.25, -0.36), f=(-0.25, 1.0, -0.35), m=(-1, -0.1, 0.0), e=(0.8, -0.5, -1.0)),
         hr=Hd(p=(0.03, 0.19, -0.40), f=(0.15, 1.0, -0.60), m=(1, 0, 0.2), e=(-0.8, -0.6, -1.0))),
    dict(fl=Fd(x=0.17, y=0.12, yaw=6), fr=Fd(x=-0.17, y=-0.12, yaw=-24)),
)

B_EARTH = merged(
    dict(hp=(0, 0.0, -0.225), hips=(0, 0, -4), spine=(3, 0, -2), chest=(3, 0, -2), neck=(-3, 0, 4), head=(-5, 0, 4),
         sl=(-2, 0), sr=(-2, 0)),
    dict(hl=Hd(p=(-0.02, 0.35, -0.22), f=(-0.2, 1, 0.25), m=(-0.35, 0, -1), e=(1.0, -0.3, -0.6)),
         hr=Hd(p=(0.03, 0.28, -0.32), f=(0.25, 1, 0.1), m=(0.35, 0, -1), e=(-1.0, -0.3, -0.6))),
    dict(fl=Fd(x=0.36, y=0.05, yaw=32), fr=Fd(x=-0.36, y=0.01, yaw=-34)),
)

B_WATER = merged(
    dict(hp=(0, -0.02, -0.125), hips=(0, 0, -20), spine=(1, 0, -6), chest=(1, 0, -6), neck=(-1, 0, 10), head=(-2, 0, 18),
         sl=(-1, 0), sr=(-1, 0)),
    dict(hl=Hd(p=(0.04, 0.30, -0.06), f=(0.1, 1, 0.1), m=(-0.3, 0, -1), e=(0.9, -0.4, -0.5)),
         hr=Hd(p=(0.04, 0.16, -0.26), f=(0.0, 1, -0.3), m=(0.5, 0, -1), e=(-0.6, -0.5, -1.0))),
    dict(fl=Fd(x=0.18, y=0.25, yaw=8), fr=Fd(x=-0.18, y=-0.23, yaw=-46)),
)

B_FIRE = merged(
    dict(hp=(0, 0.02, -0.125), hips=(0, 0, -17), spine=(7, 0, -5), chest=(4, 0, -5), neck=(-5, 0, 11), head=(-4, 0, 14),
         sl=(0, 2), sr=(0, 2)),
    dict(hl=Hd(p=(0.0, 0.30, 0.00), f=(0, 0.6, 0.8), m=(-1, 0, 0), e=(0.3, 0.0, -1.0)),
         hr=Hd(p=(0.02, 0.20, -0.04), f=(0, 0.6, 0.8), m=(1, 0, 0), e=(-0.3, 0.0, -1.0))),
    dict(fl=Fd(x=0.14, y=0.33, yaw=-3, pitch=-8, pv=0.13), fr=Fd(x=-0.15, y=-0.29, yaw=-40, pitch=-13, pv=0.13)),
)

B_AIR = merged(
    dict(hp=(0, -0.01, -0.035), hips=(0, 0, -16), spine=(-2, 0, -4), chest=(-3, 0, -4), neck=(1, 0, 11), head=(-1, 0, 13),
         sl=(2, 0), sr=(2, 0)),
    dict(hl=Hd(p=(0.03, 0.40, -0.02), f=(0.1, 0.55, 1), m=(-0.35, 1, 0.0), e=(0.5, -0.5, -1.0)),
         hr=Hd(p=(-0.03, 0.20, -0.20), f=(0.1, 0.6, 1), m=(0.6, 1, 0.0), e=(-0.6, -0.5, -1.0))),
    dict(fl=Fd(x=0.13, y=0.15, yaw=2, pitch=-11, pv=0.13), fr=Fd(x=-0.13, y=-0.13, yaw=-30, pitch=-13, pv=0.13)),
)

BASES = {"idle": B_IDLE, "earth": B_EARTH, "water": B_WATER, "fire": B_FIRE, "air": B_AIR}


def F(n):
    """frame number -> seconds (30 fps)."""
    return n / 30.0


H_GUARD_L = Hd(p=(-0.08, 0.26, 0.02), f=(-0.25, 0.25, 1.0), m=(-0.4, -0.9, 0.0), e=(0.3, 0.3, -1.0))

B_GUARD = merged(
    dict(hp=(0, 0.0, -0.09), hips=(0, 0, -6), spine=(5, 0, 0), chest=(4, 0, -2), neck=(-5, 0, 2), head=(-4, 0, 4),
         sl=(3, 1), sr=(3, 1)),
    both(H_GUARD_L),
    dict(fl=Fd(x=0.15, y=0.14, yaw=5), fr=Fd(x=-0.15, y=-0.12, yaw=-12)),
)
BASES["guard"] = B_GUARD


# ====================================================================================================
# GAIT GENERATOR  (feet planted on the ground while stance, body moves; foot positions are in the root frame)
# ====================================================================================================
def _ss(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def gait(name, T, v, d, s, hip_z, lift, hs_pitch, to_pitch, lane=(0.13, 0.0, 0.0), lean=3.0, bob=0.02, sway=0.02,
         yaw_amp=5.0, arms="swing", foot_yaw=7.0, bob_phase=None, notes="", pv_heel=-0.075, pv_ball=0.135,
         arm_amp=0.13, lift_peak=0.5, stance_pitch_hold=(0.12, 0.45), retract=0.04, guard=(0.26, 0.02), tip=0.0, drive=0.0):
    """Procedural in-place gait.  T cycle time (s), v ground speed (m/s), d travel direction (A-frame unit vector),
    s stance fraction.  Stance footprints move backwards at exactly v (no skating).
    tip: degrees the whole body falls forward from the ankles; drive: metres the hips rise and reach ahead off the pushing leg."""
    N = int(round(T * 30))
    a = v * T * s / 2.0
    lane_x, ly_l, ly_r = lane
    keys = []
    bphi = (s / 2.0) if bob_phase is None else bob_phase
    for f in range(N):
        ph = f / N
        spec = {}
        for side in "LR":
            phi = ph if side == "L" else (ph + 0.5) % 1.0
            sx = 1 if side == "L" else -1
            yaw = foot_yaw * sx
            if phi < s:
                u = phi / s
                o = a * (1 - 2 * u)
                z = 0.0
                h0, h1 = stance_pitch_hold
                if u < h0:
                    pitch = hs_pitch * (1 - _ss(u / h0))
                elif u < h1:
                    pitch = 0.0
                else:
                    pitch = to_pitch * _ss((u - h1) / (1 - h1))
                if u < h0:
                    pv = pv_heel
                elif u < h1:
                    pv = pv_heel + (pv_ball - pv_heel) * _ss((u - h0) / (h1 - h0))
                else:
                    pv = pv_ball
            else:
                u = (phi - s) / (1 - s)
                # near the ground the foot keeps travelling with the ground, so it neither slides off nor slides in
                ts, w = (1 - s) * T, _ss((u - 0.07) / 0.86)
                o = (-a - v * retract * math.tanh(u * ts / retract)) * (1 - w) + (a + v * retract * math.tanh((1 - u) * ts / retract)) * w
                z = lift * math.sin(math.pi * min(max(u, 0.0), 1.0) ** (1.0 + (0.5 - lift_peak)))
                if u < 0.45:
                    pitch = to_pitch * (1 - _ss(u / 0.45))
                else:
                    pitch = hs_pitch * _ss((u - 0.45) / 0.55)
                pv = pv_ball + (pv_heel - pv_ball) * _ss((u - 0.3) / 0.5)
            lx = sx * lane_x
            ly = ly_l if side == "L" else ly_r
            fx, fy = lx + d[0] * o, ly + d[1] * o
            ya = math.radians(yaw)
            px, py = fx + pv * math.sin(ya), fy + pv * math.cos(ya)
            spec["f" + side.lower()] = Fd(x=px, y=py, lift=z, yaw=yaw, pitch=pitch, pv=pv)
        c = math.cos(2 * math.pi * ph)
        cs = math.cos(2 * math.pi * (ph - s / 2.0))
        perp = (d[1], -d[0])
        bz = hip_z + bob * math.cos(4 * math.pi * (ph - bphi))
        off = max(0.0, math.cos(4 * math.pi * (ph - s))) ** 2                 # each foot leaves the floor at phase s, s + 0.5
        fall = 0.85 * math.sin(math.radians(tip))                            # how far ahead of the ankles that puts the hips
        spec["hp"] = (sway * cs * perp[0] + d[0] * fall, sway * cs * perp[1] + d[1] * (fall + 0.6 * drive * off), bz + drive * off)
        sh_yaw = 0.8 * yaw_amp * c
        hips_yaw = -yaw_amp * c
        spec["hips"] = (tip, -2.5 * cs, hips_yaw)
        spec["spine"] = (lean * 0.5, 1.5 * cs, (sh_yaw - hips_yaw) * 0.5)
        spec["chest"] = (lean * 0.5, 1.5 * cs, (sh_yaw - hips_yaw) * 0.5)
        spec["neck"] = (-lean * 0.6 - tip * 0.5, 0, -sh_yaw * 0.4)
        spec["head"] = (-lean * 0.4 - tip * 0.4, 0, -sh_yaw * 0.5)
        if arms == "swing":
            hl = Hd(p=(0.10, 0.08 + arm_amp * math.cos(2 * math.pi * (ph - 0.5)), -0.46 + 0.035 * abs(math.cos(2 * math.pi * (ph - 0.5)))),
                    f=(0.05, 0.4, -1.0), m=(-1, 0, 0), e=(0.6, -0.6, -1.0))
            hr = Hd(p=(0.10, 0.08 + arm_amp * math.cos(2 * math.pi * ph), -0.46 + 0.035 * abs(math.cos(2 * math.pi * ph))),
                    f=(-0.05, 0.4, -1.0), m=(1, 0, 0), e=(-0.6, -0.6, -1.0))
            spec["hl"], spec["hr"] = hl, hr
        elif arms == "run":
            def rh(sgn, phase):
                # from beside the hip, the elbow driven back, up to the height of the breastbone in front
                c1 = math.cos(2 * math.pi * (ph - phase))
                u = 0.5 + 0.5 * c1
                return Hd(p=(sgn * (0.05 - 0.13 * u), -0.13 + 0.43 * u, -0.42 + 0.33 * u ** 1.4),
                          f=(-0.25 * sgn * u, 1.0, -0.55 + 1.25 * u), m=(-sgn, 0, 0.1), e=(sgn * 0.55, -1.0, -0.35))
            spec["hl"], spec["hr"] = rh(1, 0.5), rh(-1, 0.0)
        elif arms == "guard":
            g = 0.012 * math.sin(4 * math.pi * ph)
            hl = Hd(p=(-0.08, guard[0] + g, guard[1] - g), f=(-0.25, 0.25, 1.0), m=(-0.4, -0.9, 0.0), e=(0.3, 0.3, -1.0))
            hr = Hd(p=(-0.08, guard[0] - g, guard[1] + g), f=(0.25, 0.25, 1.0), m=(0.4, -0.9, 0.0), e=(-0.3, 0.3, -1.0))
            spec["hl"], spec["hr"] = hl, hr
        elif arms == "reach":
            g, g2 = math.sin(2 * math.pi * ph), math.cos(2 * math.pi * ph)
            spec["hl"] = Hd(p=(-0.02 + 0.015 * g2, 0.38 + 0.035 * g, -0.10 + 0.02 * g2), f=(-0.15, 0.7, 0.7), m=(-0.6, 0.6, -0.3), e=(0.8, -0.3, -0.9))
            spec["hr"] = Hd(p=(0.05 + 0.015 * g2, 0.22 - 0.035 * g, -0.16 - 0.02 * g2), f=(0.2, 0.6, 0.7), m=(1, 0.2, 0), e=(-0.8, -0.5, -1.0))
        keys.append((f / 30.0, spec, "lin"))
    base = dict(keys[0][1])
    notes = (notes + " " if notes else "") + (
        f"In-place loop for ground speed {v:.1f} m/s: stride {v * T:.2f} m per cycle (two steps of {v * T / 2:.2f} m); "
        f"stance footprints move backwards at exactly {v:.1f} m/s, so feet do not skate when the root moves at that speed "
        f"(scale playback by actual_speed / {v:.1f}). Hips are lowered automatically wherever a planted leg would overstretch.")
    cd = ClipDef(name, T, True, {}, keys, None, notes, lag={"neck": 1.0, "head": 2.0}, extra=dict(auto_hips=True))
    cd.extra["stride"] = v * T
    cd.extra["speed"] = v
    cd.extra["dir"] = d
    return cd


def _reg(cd):
    CLIPS[cd.name] = cd
    ORDER.append(cd.name)
    return cd


# ====================================================================================================
# LOCOMOTION
# ====================================================================================================
clip("idle", 2.0, True, B_IDLE, [
    (0.0, {}, "sp"),
    (0.45, dict(hp=(0.008, 0.004, -0.050), hips=(0, 1.4, -10), chest=(1.2, -1.2, -3.5), spine=(2.4, -0.8, -3), neck=(-0.6, 0.4, 7), head=(-3.4, 0.6, 9.5), sl=(3.5, 0), sr=(3.0, 0),
               hl=Hd(p=(-0.034, 0.258, -0.340)), hr=Hd(p=(0.034, 0.194, -0.388))), "sp"),
    (0.95, dict(hp=(0.022, 0.004, -0.054), hips=(0, 2.4, -9.5), chest=(3.0, -2.2, -2.4), spine=(3.2, -1.6, -2.6), neck=(-2.2, 0.6, 7), head=(-4.4, 1.0, 9.6), sl=(1.0, 0), sr=(1.0, 0),
               hl=Hd(p=(-0.036, 0.252, -0.352)), hr=Hd(p=(0.036, 0.192, -0.394))), "sp"),
    (1.45, dict(hp=(0.004, -0.002, -0.058), hips=(0, 0.4, -11), chest=(4.2, 0, -3), spine=(3.6, 0, -3), neck=(-3.0, 0, 7), head=(-4.8, 0, 8.8), sl=(-3.0, 0), sr=(-2.6, 0),
               hl=Hd(p=(-0.030, 0.246, -0.370)), hr=Hd(p=(0.030, 0.186, -0.408))), "sp"),
], notes="Relaxed bladed ready stance: the ribs open and the shoulders ride up on the breath, sink on the way out; the weight drifts onto the lead leg and back. Feet planted.")

clip("stance_earth", 2.0, True, B_EARTH, [
    (0.0, {}, "sp"),
    (0.6, dict(hp=(0.012, 0.002, -0.216), chest=(0.5, 0, -2), spine=(1.5, 0, -2), sl=(3.0, 0), sr=(3.0, 0), hl=Hd(p=(-0.02, 0.345, -0.205)), hr=Hd(p=(0.03, 0.275, -0.305))), "sp"),
    (1.3, dict(hp=(-0.006, 0.004, -0.246), chest=(5.0, 0, -2), spine=(4.0, 0, -2), sl=(-3.0, 0), sr=(-3.0, 0), hl=Hd(p=(-0.02, 0.355, -0.245)), hr=Hd(p=(0.03, 0.285, -0.345))), "sp"),
], notes="Wide low square stance; one slow heavy breath, the palms press down as it goes out. Feet planted.")

clip("stance_water", 2.4, True, B_WATER, [
    (0.0, {}, "sp"),
    (0.6, dict(hp=(0.06, 0.03, -0.12), chest=(1, 3, -9), hips=(0, 3, -21)), "sp"),
    (1.2, dict(hp=(0.0, -0.03, -0.10), chest=(1, 0, -3), hips=(0, 0, -15)), "sp"),
    (1.8, dict(hp=(-0.06, 0.03, -0.12), chest=(1, -3, -6), hips=(0, -3, -18)), "sp"),
], notes="Fluid weight shift; feet planted.")

clip("stance_fire", 1.2, True, B_FIRE, [
    (0.0, {}, "sp"),
    (0.3, dict(hp=(0, 0.022, -0.148), spine=(8, 0, -5.5), sl=(1.5, 2), sr=(1.5, 2)), "sp"),
    (0.6, dict(), "sp"),
    (0.9, dict(hp=(0, 0.022, -0.148), spine=(8, 0, -5.5), sl=(1.5, 2), sr=(1.5, 2)), "sp"),
], notes="Forward pressure stance with light bounce.")

clip("stance_air", 2.0, True, B_AIR, [
    (0.0, {}, "sp"),
    (0.5, dict(hp=(0.018, 0.004, -0.044), hips=(0, 1.5, -17), hl=Hd(p=(0.045, 0.395, 0.005)), hr=Hd(p=(-0.02, 0.215, -0.215))), "sp"),
    (1.0, dict(hp=(0.006, 0.012, -0.030), hips=(0, 0, -15), hl=Hd(p=(0.030, 0.410, 0.010)), hr=Hd(p=(-0.045, 0.21, -0.19)), sl=(4, 0), sr=(4, 0)), "sp"),
    (1.5, dict(hp=(-0.012, 0.004, -0.044), hips=(0, -1.5, -16), hl=Hd(p=(0.010, 0.400, -0.025)), hr=Hd(p=(-0.05, 0.19, -0.185))), "sp"),
], notes="Light on the balls of the feet, open palms.")

_reg(gait("walk", 0.9, 1.4, (0, 1), 0.62, -0.05, 0.07, 20, -28, lean=3.0, bob=0.018, sway=0.022, yaw_amp=5.0,
          arms="swing", foot_yaw=6.0, arm_amp=0.13, notes="Natural forward walk, relaxed opposite arm swing."))
_reg(gait("run", 0.6, 5.5, (0, 1), 0.22, -0.10, 0.30, 5, -58, lean=11.0, tip=9.0, drive=0.045, bob=0.035, sway=0.015, yaw_amp=14.0,
          arms="run", foot_yaw=4.0, bob_phase=0.38, lane=(0.11, 0.13, 0.13), pv_heel=0.04, pv_ball=0.135,
          stance_pitch_hold=(0.15, 0.5), lift_peak=0.35, retract=0.02, notes="Forward run, forefoot-ish contacts, the whole body falls 9 deg forward from the ankles, the trunk 11 deg more; fists drive from the hip to the breastbone against the hips' turn."))
_reg(gait("strafe_l", 0.9, 1.1, (1, 0), 0.52, -0.09, 0.07, 0, -12, lane=(0.15, 0.10, -0.10), lean=5.0, bob=0.012,
          sway=0.012, yaw_amp=2.5, arms="guard", foot_yaw=5.0, notes="Combat strafe to the character's left, guard up, facing forward."))
_reg(gait("strafe_r", 0.9, 1.1, (-1, 0), 0.52, -0.09, 0.07, 0, -12, lane=(0.15, 0.10, -0.10), lean=5.0, bob=0.012,
          sway=0.012, yaw_amp=2.5, arms="guard", foot_yaw=5.0, notes="Combat strafe to the character's right, guard up, facing forward."))
_reg(gait("walk_back", 0.9, 1.0, (0, -1), 0.60, -0.125, 0.07, -16, -6, lane=(0.175, 0.17, -0.12), lean=9.0, bob=0.018,
          sway=0.034, yaw_amp=6.0, arms="reach", foot_yaw=12.0, pv_heel=0.135, pv_ball=0.02, notes="Backpedal: low, the trunk kept forward over the hips, wide feet that reach back toe first; the lead hand measures the distance."))


# ====================================================================================================
# helpers for hand orientation presets (finger direction f, palm normal m), left-hand / chest axes
# ====================================================================================================
def H(p, o=None, e=None, sp="sh"):
    f, m = o if o else (None, None)
    return Hd(p=p, f=f, m=m, e=e, sp=sp)


PALM_FWD = ((0.0, 0.3, 1.0), (0.0, 1.0, -0.2))      # fingers up, palm facing forward
FIST_FWD = ((0.0, 1.0, 0.0), (-1.0, 0.0, 0.0))      # vertical fist, knuckles forward
PALM_UP = ((0.0, 1.0, 0.3), (0.0, 0.0, 1.0))
PALM_UPIN = ((0.0, 1.0, 0.3), (-0.8, 0.0, 0.6))      # palm up and turned in (halfway between palm-down and palm-up)
PALM_DOWN = ((0.0, 1.0, 0.0), (0.0, 0.0, -1.0))
def palms_out(l, r, lift=0.3):
    """Both open palms driven out along the line of attack: wrist targets in root space, so a turned or leaning chest does not
    carry them off the target."""
    return dict(hl=Hd(p=l, f=(0.05, lift, 1), m=(0, 1, -lift), e=(0.6, 0.0, -1), sp="rt"),
                hr=Hd(p=r, f=(-0.05, lift, 1), m=(0, 1, -lift), e=(-0.6, 0.0, -1), sp="rt"))


PALM_IN = ((0.0, 1.0, 0.1), (-1.0, 0.0, 0.0))        # palm facing the body midline (left hand)


def mo(o):
    """mirror an orientation preset for the right hand."""
    f, m = o
    return ((-f[0], f[1], f[2]), (-m[0], m[1], m[2]))


# ====================================================================================================
# MOVEMENT ACTIONS (base: idle ready pose)
# ====================================================================================================
# The simulation carries a dodge 2.8 m in 0.3 s, most of it at once; FighterView draws the first 0.13 s of it with a start (LAG_S there), so what
# is seen travels 0.21 0.67 1.23 1.71 2.02 2.26 2.44 2.56 2.63 m by frame 1..9 (played in the 0.42 s of the move, a frame is 0.03 s).  Feet that stand are drawn back by just that much: the foot that
# pushes stays where it was for 0.05 s, the foot that lands stays where it lands, and that is the place it has in the stance afterwards.
_TRAVEL = (0.0, 0.21, 0.673, 1.228, 1.711, 2.022, 2.258, 2.436, 2.561, 2.630)


def _stand(f, rest):
    """Root-relative place at frame f, along the way he goes, of a foot that stands where the stance will have it (`rest`) when he stops."""
    return rest + _TRAVEL[-1] - _TRAVEL[min(f, 9)]


def _push(f, rest):
    """The same for the foot he pushes off with: it still stands where it stood before."""
    return rest - _TRAVEL[f]


def evade_side(name, s, notes):
    """s = +1 to the character's left.  Off the far leg, which then crosses in front and lands; the near leg comes out from behind."""
    far, near = ("fr", "fl") if s > 0 else ("fl", "fr")
    h_far, h_near = ("hr", "hl") if s > 0 else ("hl", "hr")
    y_far, y_near = (-0.12, 0.12) if s > 0 else (0.12, -0.12)
    yaw_far, yaw_near = (-24, 6) if s > 0 else (6, -24)

    def H_(p, f, m, e, sp="sh"):
        return Hd(p=(p[0] * s, p[1], p[2]), f=(f[0] * s, f[1], f[2]), m=(m[0] * s, m[1], m[2]), e=(e[0] * s, e[1], e[2]), sp=sp)

    def F_(x, y, **kw):
        for k in ("yaw", "roll", "kyaw"):
            if k in kw and k != "yaw":
                kw[k] *= s
        return Fd(x=x * s, y=y, **kw)

    def body(hx, hy, hz, side, pitch, yaw, head):
        """`side` degrees towards the way he goes, shared by hips, spine and chest; the head stays nearly level."""
        return dict(hp=(hx * s, hy, hz), hips=(pitch * 0.4, 0.30 * side * s, yaw * 0.5 * s), spine=(pitch * 0.3, 0.36 * side * s, yaw * 0.25 * s),
                    chest=(pitch * 0.3, 0.34 * side * s, yaw * 0.25 * s), neck=(-pitch * 0.35, -0.30 * side * s, -yaw * 0.4 * s),
                    head=(-pitch * 0.30, -0.30 * side * s, -yaw * 0.4 * s + head * s))
    near_low = H_((0.56, 0.22, 0.30), (0.75, 0.3, -0.6), (0, 0, -1), (0.7, -0.7, 0.2), "rt")
    cover = H_((0.12, 0.26, 0.08), (0.7, 0.3, 0.7), (0.3, -0.9, 0), (-0.6, 0.0, -1.0))
    F1, N1 = -0.17, 0.17                                        # where the feet stand before and after, along the way
    return clip(name, 0.45, False, B_IDLE, [
        (0.0, {}, "lin"),
        # push: the far foot stands, the near one is gone
        (F(1), merged(body(0.07, 0.02, -0.17, 28, 14, 4, 0), {far: F_(_push(1, F1), y_far, lift=0.0, yaw=yaw_far * 0.5, pitch=-40, pv=0.13),
                      near: F_(0.24, y_near, lift=0.07, yaw=yaw_near, pitch=-10, pv=0.0), h_near: near_low, h_far: cover}), "out"),
        (F(2), merged(body(0.05, 0.03, -0.21, 40, 18, 6, 0), {far: F_(-0.60, y_far + 0.02, lift=0.10, yaw=yaw_far * 0.3, pitch=-54, pv=0.13),
                      near: F_(0.32, y_near - 0.02, lift=0.15, pitch=-4, pv=0.0, yaw=yaw_near)}), "lin"),
        # flight: both feet off the ground, knees up, the legs overtake the trunk
        (F(3), merged(body(0.01, 0.04, -0.21, 36, 20, 4, 0), {far: F_(-0.52, y_far + 0.03, lift=0.19, yaw=yaw_far * 0.3, pitch=-46, pv=0.10),
                      near: F_(0.41, y_near - 0.03, lift=0.20, pitch=6, pv=0.0)}), "lin"),
        (F(4), merged(body(-0.04, 0.04, -0.20, 24, 20, 2, 0), {far: F_(-0.40, y_far + 0.04, lift=0.23, yaw=yaw_far * 0.4, pitch=-34, pv=0.06),
                      near: F_(0.47, y_near - 0.03, lift=0.19, pitch=10, pv=0.0)}), "lin"),
        (F(5), merged(body(-0.07, 0.03, -0.21, 10, 20, 0, 0), {far: F_(-0.33, y_far + 0.04, lift=0.21, yaw=yaw_far * 0.6, pitch=-26, pv=0.05),
                      near: F_(0.46, y_near - 0.02, lift=0.13, pitch=9, pv=-0.05)}), "lin"),
        # catch: the near foot lands at 0.23 s and stays, the trunk comes after it and goes down over it
        (F(6), merged(body(-0.08, 0.02, -0.23, -2, 19, -2, 0), {far: F_(-0.30, y_far + 0.03, lift=0.17, yaw=yaw_far * 0.8, pitch=-20, pv=0.05),
                      near: F_(0.40, y_near - 0.01, lift=0.055, pitch=7, pv=-0.05)}), "lin"),
        (F(7), merged(body(-0.05, 0.01, -0.27, -3, 18, -3, 0), {far: F_(-0.28, y_far + 0.02, lift=0.14, yaw=yaw_far, pitch=-16, pv=0.05),
                      near: F_(_stand(7, N1), y_near, lift=0.0, pitch=0, pv=0.0, yaw=yaw_near)}), "lin"),
        (F(8), merged(body(0.01, 0.0, -0.30, 9, 17, -2, 0), {far: F_(-0.24, y_far + 0.01, lift=0.09, pitch=-10, pv=0.05), near: F_(_stand(8, N1), y_near),
                      h_near: H_((0.20, 0.26, -0.22), (0.4, 1, 0.1), (-0.8, 0, -0.5), (0.9, -0.4, -0.8)), h_far: H_((0.02, 0.27, -0.10), (0.2, 0.8, 0.6), (0.8, 0, -0.2), (-0.7, -0.4, -1.0))}), "lin"),
        (F(9), merged(body(0.05, 0.0, -0.28, 17, 14, -2, 0), {far: F_(F1, y_far, lift=0.0, pitch=0, pv=0.0, yaw=yaw_far), near: F_(N1, y_near)}), "lin"),
        (F(10), body(0.04, 0.0, -0.22, 13, 11, -5, 2), "lin"),
        (F(12), body(0.0, 0.0, -0.11, 2, 8, -8, 4), "io"),
        (F(14), {"_base": True}, "io"),
    ], contact=F(7), lag={}, notes=notes)


evade_side("evade_l", 1, "Under the line to the character's left: the far foot pushes, both are off the ground with the shoulder dipping and one hand low, the near foot "
           "lands and stays, the trunk catches up and sinks over it. contact = the near foot lands.")
evade_side("evade_r", -1, "The same to the character's right. contact = the near foot lands.")

clip("evade_back", 0.45, False, B_IDLE, [
    (0.0, {}, "lin"),
    # the front foot pushes and stays behind as long as it can, the hips go first
    (F(1), dict(hp=(0.0, -0.10, -0.15), hips=(10, 0, -14), spine=(12, 0, -4), chest=(12, 0, -4), neck=(-14, 0, 8), head=(-10, 0, 12), sl=(2, 14), sr=(2, 14),
                fl=Fd(x=0.16, y=-_push(1, -0.12), lift=0.0, yaw=4, pitch=0, pv=0.0), fr=Fd(x=-0.17, y=-0.24, lift=0.08, pitch=-16, pv=0.0),
                hl=Hd(p=(-0.02, 0.44, 0.02), f=(0, 0.6, 1), m=(0, 1, -0.4), e=(0.7, -0.2, -0.9)), hr=Hd(p=(0.0, 0.36, -0.12), f=(0, 0.6, 1), m=(0, 1, -0.4), e=(-0.7, -0.2, -0.9))), "out"),
    (F(2), dict(hp=(0.0, -0.11, -0.17), hips=(-2, 0, -18), spine=(4, 0, -4), chest=(6, 0, -4), neck=(-4, 0, 9), head=(-4, 0, 14),
                fl=Fd(x=0.14, y=0.60, lift=0.12, yaw=2, pitch=22, pv=-0.05), fr=Fd(x=-0.17, y=-0.36, lift=0.14, pitch=-30, pv=0.10)), "lin"),
    (F(3), dict(hp=(0.0, -0.10, -0.18), hips=(-10, 0, -20), spine=(-2, 0, -4), chest=(1, 0, -5), neck=(4, 0, 10), head=(1, 0, 16),
                fl=Fd(x=0.12, y=0.58, lift=0.20, yaw=1, pitch=28, pv=-0.05), fr=Fd(x=-0.17, y=-0.45, lift=0.17, pitch=-32, pv=0.12)), "lin"),
    (F(4), dict(hp=(0.0, -0.08, -0.19), hips=(-14, 0, -22), spine=(-6, 0, -4), chest=(-3, 0, -5), neck=(8, 0, 10), head=(5, 0, 17), sl=(4, 8), sr=(4, 8),
                fl=Fd(x=0.10, y=0.53, lift=0.24, yaw=0, pitch=30, pv=-0.05), fr=Fd(x=-0.17, y=-0.49, lift=0.15, pitch=-30, pv=0.13),
                hl=Hd(p=(0.06, 0.46, 0.06), f=(0.1, 0.5, 1), m=(-0.1, 1, -0.3)), hr=Hd(p=(-0.12, 0.38, -0.02), f=(-0.1, 0.5, 1), m=(0.1, 1, -0.3))), "lin"),
    (F(5), dict(hp=(0.0, -0.06, -0.21), hips=(-10, 0, -22), spine=(-2, 0, -4), chest=(0, 0, -5), neck=(3, 0, 10), head=(2, 0, 17),
                fl=Fd(x=0.11, y=0.48, lift=0.22, pitch=26, pv=-0.05), fr=Fd(x=-0.17, y=-0.46, lift=0.085, yaw=-28, pitch=-24, pv=0.13)), "lin"),
    # the rear foot lands and stays
    (F(6), dict(hp=(0.0, -0.05, -0.25), hips=(-4, 0, -22), spine=(3, 0, -4), chest=(4, 0, -5), neck=(-2, 0, 10), head=(-2, 0, 17),
                fl=Fd(x=0.13, y=0.44, lift=0.17, pitch=20, pv=-0.05), fr=Fd(x=-0.17, y=-_stand(6, 0.12), lift=0.0, yaw=-24, pitch=-12, pv=0.13)), "lin"),
    (F(7), dict(hp=(0.0, -0.05, -0.27), hips=(4, 0, -20), spine=(8, 0, -4), chest=(8, 0, -4), neck=(-9, 0, 9), head=(-8, 0, 14),
                fl=Fd(x=0.15, y=0.37, lift=0.13, pitch=12, pv=-0.05), fr=Fd(x=-0.17, y=-_stand(7, 0.12), pitch=-5, pv=0.13)), "lin"),
    (F(8), dict(hp=(0.0, -0.05, -0.26), fl=Fd(x=0.17, y=0.25, lift=0.09, yaw=6, pitch=6, pv=-0.05), fr=Fd(x=-0.17, y=-_stand(8, 0.12), pitch=0, pv=0.0)), "lin"),
    (F(9), dict(hp=(0.0, -0.04, -0.22), hips=(6, 0, -16), fl=Fd(x=0.17, y=0.12, lift=0.0, pitch=0, pv=0.0), fr=Fd(x=-0.17, y=-0.12, yaw=-24, pitch=0, pv=0.0),
                hl=Hd(p=(-0.03, 0.32, -0.16), f=(-0.1, 0.8, 0.6), m=(-0.8, 0.5, -0.2)), hr=Hd(p=(0.02, 0.26, -0.22), f=(0.1, 0.8, 0.5), m=(0.8, 0.5, 0.0))), "lin"),
    (F(12), dict(hp=(-0.005, -0.01, -0.10), hips=(2, 0, -12), spine=(4, 0, -3), chest=(4, 0, -3), neck=(-4, 0, 7), head=(-5, 0, 9), sl=(0, 2), sr=(0, 2)), "io"),
    (F(14), {"_base": True}, "io"),
], contact=F(6), lag={}, notes="A skip back: off the front foot, the hips first, both feet off the ground, hands between him and the blow; the rear foot lands and stays, the front "
   "one comes in last. contact = the rear foot lands.")

clip("evade_fwd", 0.45, False, B_IDLE, [
    (0.0, {}, "lin"),
    (F(1), dict(hp=(0.02, 0.10, -0.20), hips=(26, 0, -10), spine=(20, 2, -2), chest=(15, 2, 0), neck=(-20, 0, 5), head=(-16, 0, 7), sl=(0, 8), sr=(0, 10),
                fl=Fd(x=0.16, y=0.30, lift=0.09, yaw=4, pitch=6, pv=0.0), fr=Fd(x=-0.17, y=_push(1, -0.12), lift=0.0, yaw=-14, pitch=-44, pv=0.13),
                hl=Hd(p=(0.10, 0.10, -0.20), f=(0.3, 0.6, -0.4), m=(-1, 0, 0), e=(0.8, -0.9, 0.0)), hr=Hd(p=(-0.12, 0.66, 0.30), f=(0.1, 0.8, -0.7), m=(0, -0.4, -1), e=(-0.8, -0.4, 0.2), sp="rt")), "out"),
    (F(2), dict(hp=(0.03, 0.13, -0.30), hips=(38, 0, -8), spine=(24, 3, 0), chest=(16, 3, 4), neck=(-26, -1, 2), head=(-20, -1, 2),
                fl=Fd(x=0.18, y=0.45, lift=0.16, yaw=2, pitch=8, pv=0.0), fr=Fd(x=-0.17, y=-0.60, lift=0.10, yaw=-10, pitch=-58, pv=0.13),
                hl=Hd(p=(0.20, -0.20, -0.36), f=(0.3, -0.4, -1), m=(-0.6, 0.6, 0), e=(0.7, -1.0, 0.0)), hr=Hd(p=(-0.08, 0.74, 0.16), f=(0.0, 0.9, -0.5), m=(0, -0.3, -1), sp="rt")), "lin"),
    (F(3), dict(hp=(0.04, 0.14, -0.33), hips=(41, 0, -7), spine=(24, 3, 1), chest=(16, 3, 6), neck=(-27, -1, 0), head=(-20, -1, -1),
                fl=Fd(x=0.19, y=0.54, lift=0.18, yaw=2, pitch=12, pv=-0.05), fr=Fd(x=-0.18, y=-0.62, lift=0.17, yaw=-9, pitch=-62, pv=0.13)), "lin"),
    (F(4), dict(hp=(0.04, 0.13, -0.35), hips=(40, 0, -6), spine=(24, 3, 2), chest=(16, 3, 8), neck=(-27, -1, -2), head=(-20, -1, -4),
                fl=Fd(x=0.20, y=0.56, lift=0.15, yaw=2, pitch=12, pv=-0.05), fr=Fd(x=-0.18, y=-0.58, lift=0.19, yaw=-8, pitch=-60, pv=0.13),
                hl=Hd(p=(0.24, -0.26, -0.34), f=(0.3, -0.5, -1), m=(-0.6, 0.6, 0)), hr=Hd(p=(-0.06, 0.72, 0.09), f=(0.0, 0.9, -0.2), m=(0, 0, -1), sp="rt")), "lin"),
    (F(5), dict(hp=(0.04, 0.12, -0.38), hips=(38, 0, -6), spine=(22, 3, 2), chest=(15, 3, 7), neck=(-25, -1, -1), head=(-19, -1, -3),
                fl=Fd(x=0.18, y=0.49, lift=0.075, yaw=3, pitch=8, pv=-0.05), fr=Fd(x=-0.18, y=-0.54, lift=0.18, yaw=-9, pitch=-55, pv=0.13)), "lin"),
    # the front foot lands and stays, he goes down over it and up again
    (F(6), dict(hp=(0.04, 0.12, -0.40), hips=(34, 0, -6), spine=(20, 3, 2), chest=(14, 3, 6), neck=(-22, -1, 0), head=(-17, -1, -2),
                fl=Fd(x=0.17, y=_stand(6, 0.12), lift=0.0, yaw=5, pitch=0, pv=0.0), fr=Fd(x=-0.18, y=-0.50, lift=0.16, yaw=-10, pitch=-48, pv=0.13),
                hr=Hd(p=(-0.08, 0.60, 0.10), f=(0.0, 0.9, -0.3), m=(0, 0, -1), sp="rt")), "lin"),
    (F(7), dict(hp=(0.03, 0.11, -0.37), hips=(26, 0, -8), spine=(17, 2, 0), chest=(12, 2, 2), neck=(-18, 0, 4), head=(-14, 0, 4),
                fl=Fd(x=0.17, y=_stand(7, 0.12), yaw=6), fr=Fd(x=-0.18, y=-0.41, lift=0.13, yaw=-14, pitch=-34, pv=0.10),
                hr=Hd(p=(-0.12, 0.42, 0.26), f=(0.0, 0.9, -0.3), m=(0.3, 0, -1), sp="rt")), "lin"),
    (F(8), dict(hp=(0.02, 0.07, -0.30), hips=(18, 0, -10), spine=(13, 0, -2), chest=(10, 0, -1), neck=(-13, 0, 6), head=(-10, 0, 7),
                fl=Fd(x=0.17, y=_stand(8, 0.12)), fr=Fd(x=-0.17, y=-0.27, lift=0.09, yaw=-20, pitch=-18, pv=0.05),
                hl=Hd(p=(0.06, 0.20, -0.24), f=(-0.1, 1, -0.1), m=(-1, -0.1, 0), e=(0.8, -0.5, -1.0)), hr=Hd(p=(0.0, 0.30, -0.24), f=(0.1, 1, 0), m=(1, 0, -0.2), e=(-0.8, -0.6, -1.0))), "lin"),
    (F(9), dict(hp=(0.01, 0.04, -0.24), hips=(12, 0, -11), fl=Fd(x=0.17, y=0.12), fr=Fd(x=-0.17, y=-0.12, lift=0.0, yaw=-24, pitch=0, pv=0.0)), "lin"),
    (F(12), dict(hp=(-0.005, 0.0, -0.10), hips=(3, 0, -11), spine=(5, 0, -3), chest=(4, 0, -3), neck=(-4, 0, 7), head=(-5, 0, 9), sl=(-2, 2), sr=(-2, 2)), "io"),
    (F(14), {"_base": True}, "io"),
], contact=F(6), lag={}, notes="Under the attack: a long low leap off the rear foot, chest over the thigh, the right hand skimming the floor ahead, the left arm streaming back; the front "
   "foot lands and stays. contact = the front foot lands.")


JUMP_ARMS_BACK = both(H((0.12, -0.22, -0.40), ((0, -0.3, -1.0), (-1, 0, 0)), (0.5, -1.0, -0.4)))
clip("jump", 0.3, False, B_IDLE, [
    (0.0, {}, "lin"),
    (F(3), merged(dict(hp=(0, 0, -0.21), hips=(10, 0, 0), spine=(14, 0, 0), chest=(10, 0, 0), neck=(-14, 0, 0), head=(-8, 0, 0)),
                  JUMP_ARMS_BACK), "out"),
    (F(4), dict(hp=(0, 0, -0.07), hips=(4, 0, 0), spine=(4, 0, 0), chest=(2, 0, 0), fl=Fd(pitch=-30, pv=0.135), fr=Fd(pitch=-30, pv=0.135)), "lin"),
    (F(5), merged(dict(hp=(0, 0.0, 0.06), hips=(-2, 0, 0), spine=(-5, 0, 0), chest=(-4, 0, 0), neck=(2, 0, 0), head=(4, 0, 0),
                       fl=Fd(pitch=-55, pv=0.135), fr=Fd(pitch=-55, pv=0.135)),
                  both(H((0.16, 0.24, 0.10), ((0, 1, 0.6), (-1, 0, 0)), (0.7, -0.4, -0.2)))), "in"),
    (F(9), dict(hp=(0, 0.0, 0.10), hips=(0, 0, 0), spine=(-3, 0, 0), chest=(-3, 0, 0), neck=(4, 0, 0), head=(4, 0, 0),
                fl=Fd(x=0.12, y=0.10, lift=0.20, pitch=-40, pv=0.135), fr=Fd(x=-0.12, y=-0.04, lift=0.16, pitch=-45, pv=0.135)), "out"),
], contact=F(5), notes="Crouch, explosive extension, feet leave ground at contact (0.17 s). Ends in rising pose; blend to fall/glide.")

FALL_POSE = merged(
    dict(hp=(0, 0, 0.05), hips=(6, 0, 0), spine=(4, 0, 0), chest=(2, 0, 0), neck=(-6, 0, 0), head=(-6, 0, 0), sl=(6, 0), sr=(6, 0)),
    both(H((0.30, 0.10, 0.10), ((0.5, 0.4, 0.8), (0, 1, 0.2)), (0.6, -0.5, -0.4))),
    dict(fl=Fd(x=0.13, y=0.20, lift=0.22, pitch=-30, pv=0.0, yaw=4), fr=Fd(x=-0.13, y=-0.14, lift=0.14, pitch=-35, pv=0.0, yaw=-4)),
)
BASES["fall"] = FALL_POSE
clip("fall", 0.8, True, FALL_POSE, [
    (0.0, {}, "sp"),
    (0.4, dict(hp=(0, 0, 0.065), chest=(4, 0, 0), sl=(8, 0), sr=(8, 0),
               hl=Hd(p=(0.30, 0.10, 0.17)), hr=Hd(p=(-0.30, 0.10, 0.17)),
               fl=Fd(lift=0.15, y=0.12), fr=Fd(lift=0.21, y=-0.06)), "sp"),
], notes="Airborne descent: arms up/out for balance, legs staggered and trailing. Loops.")

clip("land", 0.3, False, FALL_POSE, [
    (0.0, {}, "lin"),
    (F(2), dict(hp=(0, 0, 0.0), hips=(8, 0, 0), spine=(8, 0, 0), chest=(6, 0, 0),
                fl=Fd(x=0.17, y=0.12, lift=0, pitch=0, pv=0, yaw=7), fr=Fd(x=-0.17, y=-0.12, lift=0, pitch=0, pv=0, yaw=-24),
                hl=H((0.12, 0.26, -0.18), PALM_IN, (0.8, -0.3, -0.8)), hr=Hd(p=(-0.12, 0.26, -0.18), f=(0, 1, 0.1), m=(1, 0, 0), e=(-0.8, -0.3, -0.8))), "in"),
    (F(4), dict(hp=(0, 0.02, -0.25), hips=(12, 0, 0), spine=(20, 0, 0), chest=(10, 0, 0), neck=(-18, 0, 0), head=(-10, 0, 0)), "out"),
    (F(9), dict(B_IDLE), "io"),
], contact=F(2), notes="Touchdown at contact (0.07 s), knees absorb, rise to ready. Feet planted from contact on.")

GLIDE = merged(
    dict(hp=(0, -0.02, 0.14), hips=(18, 0, 0), spine=(12, 0, 0), chest=(8, 0, 0), neck=(-26, 0, 0), head=(-16, 0, 0), sl=(6, 0), sr=(6, 0)),
    both(H((0.52, 0.02, 0.04), ((1, 0, 0.05), (0, 0, -1)), (0.2, -1.0, -0.3))),
    dict(fl=Fd(x=0.10, y=-0.52, lift=0.64, pitch=-55, pv=0.0, yaw=0, kup=-0.6), fr=Fd(x=-0.10, y=-0.56, lift=0.60, pitch=-60, pv=0.0, yaw=0, kup=-0.6)),
)
BASES["glide"] = GLIDE
clip("glide", 1.6, True, GLIDE, [
    (0.0, {}, "sp"),
    (0.4, dict(hl=Hd(p=(0.52, 0.02, 0.09)), hr=Hd(p=(-0.52, 0.02, 0.02)), hips=(19, 3, 0), chest=(9, 0, 0)), "sp"),
    (0.8, dict(hp=(0, -0.02, 0.15)), "sp"),
    (1.2, dict(hl=Hd(p=(0.52, 0.02, 0.02)), hr=Hd(p=(-0.52, 0.02, 0.09)), hips=(19, -3, 0), chest=(9, 0, 0)), "sp"),
], notes="Arms spread, body pitched ~35 deg forward, legs trailing; gentle wing flutter. Loops.")

# The air dash: the wind takes him 4.3 m in 0.25 s, most of it at once; drawn with a start (LAG_S, as above) he is 0.46 1.46 2.57 3.36 3.82 4.13 4.29 4.31 m on
# by frame 1..8.  Four fifths of the way are over by frame 4: until then he flies, after it he lands.  One foot pushes for a frame and is thrown out long, the
# other knee comes up and that foot takes the floor at frame 6; shoulder and arm on that side go first, the other hand trails, and hips and chest unwind on the way.
_DASH = (0.0, 0.46, 1.46, 2.57, 3.36, 3.82, 4.13, 4.29, 4.31)


def _down(f, rest, s=1.0):
    """Root-relative place at frame f of a foot that stands where the stance will have it (`rest`) when he stops; s: the way he goes, + or -."""
    return rest + s * (_DASH[-1] - _DASH[min(f, 8)])


def _trunk(pitch, side, yaw, look, nod=0.72):
    """The whole trunk by these degrees, shared by hips, spine and chest; neck and head bring the face back to `look` (yaw) and `nod` of the way up."""
    return dict(hips=(pitch * 0.52, side * 0.40, yaw * 0.60), spine=(pitch * 0.26, side * 0.32, yaw * 0.18), chest=(pitch * 0.22, side * 0.28, yaw * 0.22),
                neck=(-pitch * nod * 0.53, -side * 0.36, (look - yaw) * 0.45), head=(-pitch * nod * 0.47, -side * 0.36, (look - yaw) * 0.45))


def _to(p, f, m, e, s=1.0):
    """A hand in the fighter's own room; s = -1 mirrors it."""
    return Hd(p=(p[0] * s, p[1], p[2]), f=(f[0] * s, f[1], f[2]), m=(m[0] * s, m[1], m[2]), e=(e[0] * s, e[1], e[2]), sp="rt")


clip("air_dash", 0.333, False, B_AIR, [
    (0.0, {}, "lin"),
    # gather and push: low over the front knee, the rear foot still stands where it stood
    (F(1), merged(_trunk(26, -4, -42, 0), dict(hp=(0.0, 0.07, -0.205), sl=(0, 12), sr=(0, -8),
                  fl=Fd(x=0.11, y=0.20, lift=0.16, yaw=0, pitch=-10, pv=0.0), fr=Fd(x=-0.13, y=-0.13 - _DASH[1], lift=0.0, yaw=-16, pitch=-50, pv=0.13),
                  hl=_to((0.11, 0.66, 1.24), (0, 1, 0.3), (-0.5, 0, -1), (0.8, -0.2, -0.6)),
                  hr=_to((-0.34, -0.24, 0.88), (-0.2, -0.7, -0.7), (0.6, 0.8, -0.8), (-0.1, -1.0, -0.3)))), "lin"),
    # thrown: one line from the hand ahead to the foot behind, the other knee drawn up
    (F(2), merged(_trunk(40, -12, -58, 0), dict(hp=(0.0, 0.10, -0.01), sl=(8, 16), sr=(2, -10),
                  fl=Fd(x=0.10, y=0.22, lift=0.45, yaw=0, pitch=-30, pv=0.0), fr=Fd(x=-0.09, y=-0.64, lift=0.31, yaw=-10, pitch=-62, pv=0.0),
                  hl=_to((0.15, 0.85, 1.51), (0.05, 1, 0.35), (-0.4, 0.1, -1), (0.8, -0.6, -0.2)),
                  hr=_to((-0.46, -0.22, 0.97), (-0.5, -0.8, -0.35), (0.3, 0.2, -1), (-0.1, -1.0, -0.4)))), "lin"),
    (F(3), merged(_trunk(42, -10, -50, 0), dict(hp=(0.0, 0.10, 0.06),
                  fl=Fd(x=0.10, y=0.17, lift=0.58, pitch=-44, pv=0.0), fr=Fd(x=-0.09, y=-0.70, lift=0.48, yaw=-8, pitch=-72, pv=0.0),
                  hl=_to((0.17, 0.87, 1.54), (0.08, 1, 0.25), (-0.3, 0.1, -1), (0.8, -0.6, -0.2)),
                  hr=_to((-0.51, -0.13, 1.03), (-0.7, -0.7, -0.2), (0.2, 0.0, -1), (-0.1, -1.0, -0.3)))), "lin"),
    (F(4), merged(_trunk(34, -4, -38, 0), dict(hp=(0.0, 0.07, 0.07), sl=(6, 10), sr=(4, -4),
                  fl=Fd(x=0.11, y=0.36, lift=0.45, pitch=-28, pv=0.0), fr=Fd(x=-0.10, y=-0.70, lift=0.45, yaw=-10, pitch=-70, pv=0.0),
                  hl=_to((0.26, 0.80, 1.46), (0.25, 1, 0.1), (-0.2, 0.1, -1), (0.8, -0.6, -0.3)),
                  hr=_to((-0.55, -0.02, 1.11), (-0.9, -0.4, 0.0), (0.0, 0.0, -1), (-0.1, -1.0, -0.3)))), "lin"),
    # the front leg reaches for the floor, the arms open against the wind
    (F(5), merged(_trunk(22, 2, -28, 0), dict(hp=(0.0, 0.04, 0.0), sl=(5, 4), sr=(5, 0),
                  fl=Fd(x=0.13, y=0.45, lift=0.15, yaw=2, pitch=-16, pv=0.0), fr=Fd(x=-0.12, y=-0.68, lift=0.32, yaw=-14, pitch=-64, pv=0.0),
                  hl=_to((0.40, 0.62, 1.38), (0.6, 0.9, 0.1), (-0.1, 0.1, -1), (0.8, -0.4, -0.4)),
                  hr=_to((-0.54, 0.12, 1.20), (-1.0, 0.1, 0.1), (0.0, 0.4, -1), (-0.1, -1.0, -0.3)))), "lin"),
    # it stands, the body goes down over it, and the leg that was behind swings in at once
    (F(6), merged(_trunk(15, 2, -26, 0), dict(hp=(0.0, 0.04, -0.10), sl=(4, 2), sr=(4, 2),
                  fl=Fd(x=0.13, y=_down(6, 0.15), lift=0.0, yaw=2, pitch=-16, pv=0.13), fr=Fd(x=-0.13, y=-0.57, lift=0.27, yaw=-18, pitch=-58, pv=0.0),
                  hl=_to((0.42, 0.50, 1.26), (0.6, 0.9, 0.2), (-0.1, 0.3, -1), (0.8, -0.4, -0.5)),
                  hr=_to((-0.48, 0.24, 1.16), (-0.8, 0.6, 0.1), (0.2, 0.6, -1), (-0.2, -1.0, -0.4)))), "lin"),
    (F(7), merged(_trunk(18, 0, -25, 0), dict(hp=(0.0, 0.03, -0.18), sl=(2, 0), sr=(2, 0),
                  fl=Fd(x=0.13, y=_down(7, 0.15), pitch=-13), fr=Fd(x=-0.13, y=-0.42, lift=0.20, yaw=-22, pitch=-42, pv=0.0),
                  hl=Hd(p=(0.18, 0.38, -0.12), f=(0.35, 0.8, 0.6), m=(-0.3, 0.8, -0.5), e=(0.6, -0.5, -0.9)),
                  hr=Hd(p=(-0.18, 0.26, -0.18), f=(-0.3, 0.9, 0.5), m=(0.4, 0.8, -0.5), e=(-0.6, -0.5, -0.9)))), "lin"),
    (F(8), merged(_trunk(12, 0, -24, 0), dict(hp=(0.0, 0.01, -0.165),
                  fl=Fd(x=0.13, y=0.15, pitch=-11), fr=Fd(x=-0.13, y=-0.27, lift=0.10, yaw=-27, pitch=-22, pv=0.0))), "lin"),
    (F(10), {"_base": True, "hp": (0, 0.0, -0.09)}, "lin"),
], contact=F(6), lag={}, notes="Thrown by the wind: one push off the rear foot, then a long low flight with the lead arm and shoulder ahead, one knee drawn up "
   "and the other leg streaming behind, hips and chest unwinding on the way; the front foot lands and stays, he sinks over it into the stance. "
   "contact = the front foot lands.")


def dash_side(name, s, notes):
    """s = +1 to the character's left.  The far leg pushes and streams behind, near arm, shoulder and knee go first; the chest stays open to the rival."""
    far, near = ("fr", "fl") if s > 0 else ("fl", "fr")
    h_far, h_near = ("hr", "hl") if s > 0 else ("hl", "hr")
    s_far, s_near = ("sr", "sl") if s > 0 else ("sl", "sr")
    y_far, y_near = (-0.13, 0.15) if s > 0 else (0.15, -0.13)
    yaw_far, yaw_near = (-30, 2) if s > 0 else (2, -30)

    def F_(x, y, **kw):
        return Fd(x=x * s, y=y, **kw)

    def body(hx, hy, hz, side, pitch, yaw):
        return merged(_trunk(pitch, side * s, yaw * s, 0), dict(hp=(hx * s, hy, hz)))

    def arms(near_, far_, up):
        return {h_near: _to(*near_, s=s), h_far: _to(*far_, s=s), s_near: (up, 4), s_far: (up * 0.5, -2)}
    return clip(name, 0.333, False, B_AIR, [
        (0.0, {}, "lin"),
        (F(1), merged(body(0.07, 0.01, -0.205, 24, 10, 14),
                      arms(((0.56, 0.24, 1.17), (1, 0.2, 0.3), (-0.4, 1, 0.1), (0.0, -0.6, -1.0)),
                           ((-0.28, -0.04, 0.90), (-0.7, -0.1, -0.7), (0.8, -0.2, -0.9), (-0.2, -1.0, 0.3)), 2),
                      {far: F_(-0.13 - _DASH[1], y_far, lift=0.0, yaw=yaw_far * 0.5 + 24 * s, pitch=-46, pv=0.13),
                       near: F_(0.22, y_near * 0.8, lift=0.16, yaw=yaw_near + 20 * s, pitch=-10, pv=0.0)}), "lin"),
        (F(2), merged(body(0.09, 0.02, -0.01, 37, 12, 30),
                      arms(((0.80, 0.24, 1.50), (1, 0.1, 0.35), (-0.2, 1, -0.4), (0.5, -0.2, -1.0)),
                           ((-0.14, -0.26, 1.06), (-0.9, -0.4, -0.35), (0.5, -0.4, -1), (-0.1, -1.0, 0.3)), 8),
                      {far: F_(-0.64, y_far * 0.8, lift=0.31, yaw=yaw_far * 0.4 + 40 * s, pitch=-60, pv=0.0),
                       near: F_(0.24, y_near * 0.6 + 0.06, lift=0.45, yaw=yaw_near * 0.6 + 40 * s, pitch=-30, pv=0.0)}), "lin"),
        (F(3), merged(body(0.09, 0.02, 0.06, 39, 12, 24),
                      arms(((0.83, 0.20, 1.54), (1, 0.0, 0.25), (0.0, 1, -0.5), (0.2, -0.3, -1.0)),
                           ((-0.17, -0.27, 1.14), (-1, -0.35, -0.2), (0.3, -0.5, -1), (-0.1, -1.0, 0.1)), 8),
                      {far: F_(-0.68, y_far * 0.7, lift=0.48, yaw=yaw_far * 0.4 + 40 * s, pitch=-68, pv=0.0),
                       near: F_(0.21, y_near * 0.6 + 0.06, lift=0.57, yaw=yaw_near * 0.5 + 40 * s, pitch=-42, pv=0.0)}), "lin"),
        (F(4), merged(body(0.06, 0.02, 0.07, 31, 11, 13),
                      arms(((0.78, 0.24, 1.48), (1, 0.2, 0.1), (-0.1, 1, -0.6), (0.0, -0.7, -1.0)),
                           ((-0.31, -0.17, 1.22), (-1, -0.1, 0.0), (0.0, -0.5, -1), (-0.1, -1.0, 0.1)), 6),
                      {far: F_(-0.68, y_far * 0.8, lift=0.45, yaw=yaw_far * 0.5 + 30 * s, pitch=-66, pv=0.0),
                       near: F_(0.36, y_near * 0.7 + 0.04, lift=0.44, yaw=yaw_near * 0.6 + 30 * s, pitch=-28, pv=0.0)}), "lin"),
        (F(5), merged(body(0.03, 0.01, 0.0, 18, 11, 0),
                      arms(((0.66, 0.36, 1.38), (0.9, 0.5, 0.1), (-0.3, 0.7, -1), (0.3, -0.8, -0.8)),
                           ((-0.50, 0.04, 1.22), (-1, 0.2, 0.1), (0.0, -0.1, -1), (-0.2, -1.0, -0.1)), 5),
                      {far: F_(-0.66, y_far * 0.9, lift=0.32, yaw=yaw_far * 0.7 + 16 * s, pitch=-60, pv=0.0),
                       near: F_(0.43, y_near * 0.9, lift=0.15, yaw=yaw_near * 0.8 + 14 * s, pitch=-16, pv=0.0)}), "lin"),
        (F(6), merged(body(0.03, 0.01, -0.10, 10, 12, -8 * s),
                      arms(((0.56, 0.44, 1.24), (0.7, 0.8, 0.2), (-0.4, 0.8, -1), (0.7, -0.7, -0.8)),
                           ((-0.48, 0.24, 1.14), (-0.8, 0.6, 0.1), (0.0, 0.3, -1), (-0.5, -1.0, -0.5)), 4),
                      {far: F_(-0.56, y_far, lift=0.27, yaw=yaw_far * 0.8 + 8 * s, pitch=-54, pv=0.0),
                       near: F_(_down(6, 0.13), y_near, lift=0.0, yaw=yaw_near, pitch=-16, pv=0.13)}), "lin"),
        (F(7), merged(body(0.03, 0.01, -0.18, 13, 13, -18 * s), {far: F_(-0.41, y_far, lift=0.20, yaw=yaw_far, pitch=-40, pv=0.0),
                       near: F_(_down(7, 0.13), y_near, pitch=-13),
                      "hl": Hd(p=(0.18, 0.38, -0.12), f=(0.35, 0.8, 0.6), m=(-0.3, 0.8, -0.5), e=(0.6, -0.5, -0.9)),
                      "hr": Hd(p=(-0.18, 0.26, -0.18), f=(-0.3, 0.9, 0.5), m=(0.4, 0.8, -0.5), e=(-0.6, -0.5, -0.9))}), "lin"),
        (F(8), merged(body(0.015, 0.0, -0.165, 6, 9, -23 * s), {far: F_(-0.26, y_far, lift=0.10, yaw=yaw_far, pitch=-22, pv=0.0),
                       near: F_(0.13, y_near, pitch=-12)}), "lin"),
        (F(10), {"_base": True, "hp": (0, 0.0, -0.09)}, "lin"),
    ], contact=F(6), lag={}, notes=notes)


dash_side("air_dash_l", 1, "The same flight to the character's left: the far foot pushes and streams behind, near shoulder, arm and knee "
          "go first, the chest stays open to the rival and turns back to him; the near foot lands. contact = the near foot lands.")
dash_side("air_dash_r", -1, "The same to the character's right. contact = the near foot lands.")

clip("air_dash_back", 0.333, False, B_AIR, [
    (0.0, {}, "lin"),
    # the front foot shoves him off, the hips go first and the trunk is still over it
    (F(1), merged(_trunk(12, 0, -36, 0), dict(hp=(0.0, 0.01, -0.195), sl=(0, 10), sr=(0, -4),
                  fl=Fd(x=0.13, y=0.15 + _DASH[1], lift=0.0, yaw=0, pitch=-4, pv=0.0), fr=Fd(x=-0.13, y=-0.24, lift=0.14, yaw=-26, pitch=-14, pv=0.0),
                  hl=_to((0.14, 0.60, 1.20), (0.0, 0.7, 0.7), (-0.2, 1, -0.4), (0.7, -0.4, -0.8)),
                  hr=_to((-0.38, -0.20, 1.06), (-0.6, -0.4, -0.5), (-0.6, 1, -0.2), (-0.7, -0.9, -0.8)))), "lin"),
    # blown away: the trunk lies back along the way, one arm and shoulder reach behind, the leg that shoved is long in front
    (F(2), merged(_trunk(-22, 0, -54, 0, 0.5), dict(hp=(0.0, -0.07, -0.01), sl=(2, 10), sr=(8, -14),
                  fl=Fd(x=0.10, y=0.59, lift=0.23, yaw=0, pitch=-34, pv=0.0), fr=Fd(x=-0.11, y=-0.10, lift=0.42, yaw=-24, pitch=-30, pv=0.0),
                  hl=_to((0.16, 0.44, 1.34), (0.1, 0.8, 0.6), (-0.1, 0.8, -0.6), (0.6, -0.2, -0.8)),
                  hr=_to((-0.30, -0.70, 1.32), (-0.3, -1, 0.1), (1, 0.0, -0.3), (-1.0, -0.9, -0.3)))), "lin"),
    (F(3), merged(_trunk(-38, 0, -60, 0, 0.5), dict(hp=(0.0, -0.07, 0.06),
                  fl=Fd(x=0.09, y=0.61, lift=0.42, pitch=-42, pv=0.0), fr=Fd(x=-0.11, y=-0.04, lift=0.54, pitch=-42, pv=0.0),
                  hl=_to((0.20, 0.36, 1.32), (0.2, 0.9, 0.4), (-0.1, 0.6, -0.8), (0.6, -0.2, -0.8)),
                  hr=_to((-0.27, -0.84, 1.30), (-0.2, -1, 0.0), (1, 0.0, -0.6), (-1.0, -0.9, -0.4)))), "lin"),
    (F(4), merged(_trunk(-34, 0, -48, 0, 0.5), dict(hp=(0.0, -0.06, 0.07), sl=(4, 6), sr=(6, -10),
                  fl=Fd(x=0.10, y=0.62, lift=0.44, pitch=-44, pv=0.0), fr=Fd(x=-0.12, y=-0.24, lift=0.42, yaw=-26, pitch=-38, pv=0.0),
                  hl=_to((0.28, 0.40, 1.30), (0.4, 0.9, 0.2), (-0.1, 0.4, -1), (0.7, -0.2, -0.7)),
                  hr=_to((-0.42, -0.74, 1.30), (-0.5, -0.9, 0.0), (0.6, -0.1, -1), (-1.0, -0.7, -0.6)))), "lin"),
    # the rear leg reaches down behind him, the trunk comes up over it
    (F(5), merged(_trunk(-18, 0, -38, 0, 0.5), dict(hp=(0.0, -0.05, 0.0), sl=(4, 4), sr=(4, -4),
                  fl=Fd(x=0.11, y=0.61, lift=0.33, pitch=-38, pv=0.0), fr=Fd(x=-0.13, y=-0.44, lift=0.15, yaw=-28, pitch=-34, pv=0.0),
                  hl=_to((0.36, 0.46, 1.26), (0.5, 0.9, 0.2), (-0.1, 0.4, -1), (0.7, -0.3, -0.6)),
                  hr=_to((-0.54, -0.48, 1.28), (-0.8, -0.6, 0.0), (0.3, -0.2, -1), (-1.0, -0.6, -0.7)))), "lin"),
    (F(6), merged(_trunk(-5, 0, -32, 0), dict(hp=(0.0, -0.05, -0.10),
                  fl=Fd(x=0.12, y=0.53, lift=0.27, yaw=1, pitch=-32, pv=0.0), fr=Fd(x=-0.13, y=_down(6, -0.13, -1), lift=0.0, yaw=-30, pitch=-26, pv=0.13),
                  hl=_to((0.36, 0.50, 1.18), (0.5, 0.9, 0.3), (-0.1, 0.5, -1), (0.8, -0.3, -0.6)),
                  hr=_to((-0.54, -0.20, 1.14), (-0.9, 0.0, 0.0), (0.0, 0.0, -1), (-1.0, -0.7, -0.7)))), "lin"),
    (F(7), merged(_trunk(-6, 0, -28, 0), dict(hp=(0.0, -0.06, -0.18), sl=(2, 2), sr=(2, 0),
                  fl=Fd(x=0.13, y=0.41, lift=0.18, yaw=2, pitch=-24, pv=0.0), fr=Fd(x=-0.13, y=_down(7, -0.13, -1), pitch=-18),
                  hl=Hd(p=(0.16, 0.38, -0.12), f=(0.3, 0.8, 0.6), m=(-0.3, 0.8, -0.5), e=(0.6, -0.5, -0.9)),
                  hr=Hd(p=(-0.22, 0.20, -0.20), f=(-0.4, 0.9, 0.4), m=(0.4, 0.8, -0.5), e=(-0.6, -0.5, -0.9)))), "lin"),
    (F(8), merged(_trunk(3, 0, -25, 0), dict(hp=(0.0, -0.03, -0.17),
                  fl=Fd(x=0.13, y=0.29, lift=0.08, pitch=-15, pv=0.0), fr=Fd(x=-0.13, y=-0.13, pitch=-14))), "lin"),
    (F(10), {"_base": True, "hp": (0, 0.0, -0.09)}, "lin"),
], contact=F(6), lag={}, notes="Blown away from the rival: the front foot shoves, the hips go first, then he lies back along the way with one arm "
   "reaching behind him and the front leg long towards the rival; the rear foot lands and stays, the trunk comes up over it. contact = the rear foot lands.")

# ====================================================================================================
# DEFENSE
# ====================================================================================================
clip("guard", 1.6, True, B_GUARD, [
    (0.0, {}, "sp"),
    (0.8, dict(hp=(0, 0, -0.095), chest=(5.0, 0, -2), spine=(5.5, 0, 0),
               hl=Hd(p=(-0.075, 0.268, 0.028)), hr=Hd(p=(0.075, 0.268, 0.028))), "sp"),
], notes="Held block: forearms up in front of face/chest, knees bent; slight tension breathing.")

clip("deflect", 0.35, False, B_GUARD, [
    (0.0, {}, "lin"),
    (F(1), dict(hp=(0.02, -0.02, -0.10), hips=(0, 0, 8), chest=(4, 0, 12), hl=Hd(p=(0.04, 0.20, 0.00))), "out"),
    (F(2), dict(hp=(-0.06, 0.05, -0.14), hips=(2, 0, -26), spine=(5, 0, -8), chest=(4, -4, -16), neck=(-5, 0, 28), head=(-4, 0, 20), sl=(2, 10), sr=(0, -6), fr=Fd(pitch=-16, pv=0.135),
                hl=H((-0.26, 0.40, -0.02), ((0, 0.6, 1.0), (-1, 0.3, 0)), (0.4, 0.2, -1)),
                hr=H((0.06, 0.16, -0.14), ((0, 0.5, 1.0), (0.5, -0.8, 0)), (-0.6, -0.4, -1))), "in3"),
    (F(4), dict(hips=(2, 0, -34), chest=(4, -4, -20), hl=Hd(p=(-0.36, 0.36, -0.08))), "out"),
    (F(7), dict(hp=(-0.02, 0.02, -0.11), hips=(0, 0, -16), chest=(4, 0, -7), neck=(-5, 0, 14), head=(-4, 0, 12), hl=Hd(p=(-0.18, 0.30, 0.0)), fr=Fd(pitch=-6, pv=0.135)), "io"),
    (F(11), {"_base": True}, "io"),
], contact=F(2), notes="Sharp cross-body parry thrown by the hip; contact = hand meets the strike.")

clip("earth_wall", 0.4, False, B_EARTH, [
    (0.0, {}, "lin"),
    (F(2), dict(hp=(0, 0, -0.215), spine=(5, 0, 0), chest=(6, 0, 0),
                fr=Fd(lift=0.10, pitch=-8, pv=0.0),
                hl=H((0.08, 0.20, -0.42), PALM_UPIN, (0.9, -0.2, -0.8)), hr=Hd(p=(-0.08, 0.20, -0.42), f=(0, 1, 0.3), m=(0.8, 0, 0.6), e=(-0.9, -0.2, -0.8))), "out"),
    (F(4), dict(fr=Fd(lift=0.20, pitch=-14), hp=(0.0, 0, -0.18)), "io"),
    (F(5), dict(hp=(0, 0.02, -0.26), fr=Fd(lift=0.0, pitch=0, pv=0.0, x=-0.36, y=0.01), spine=(8, 0, 0), chest=(8, 0, 0)), "in3"),
    (F(8), dict(hp=(0, 0.0, -0.20), spine=(-2, 0, 0), chest=(-2, 0, 0),
                hl=H((0.06, 0.34, -0.10), PALM_UP, (0.9, -0.2, -0.8)), hr=Hd(p=(-0.06, 0.34, -0.10), f=(0, 1, 0.3), m=(0, 0, 1), e=(-0.9, -0.2, -0.8))), "out"),
    (F(10), dict(hp=(0, 0.0, -0.16), spine=(-5, 0, 0), chest=(-6, 0, 0), neck=(2, 0, 0),
                 hl=H((0.12, 0.30, 0.34), PALM_FWD, (0.9, 0.0, -0.8)), hr=Hd(p=(-0.12, 0.30, 0.34), f=(0, 0.3, 1), m=(0, 1, -0.2), e=(-0.9, 0.0, -0.8))), "ovs"),
    (F(12), {"_base": True}, "io"),
], contact=F(5), notes="Stomp (contact 0.17 s) then both palms rise to push up the wall. Starts/ends in earth stance.")

# ====================================================================================================
# REACTIONS (base: idle ready pose)
# ====================================================================================================
# Reactions carry weight: the hips give way first, the trunk folds or whips over them, the head arrives last, the feet take the load.
clip("hit_front", 0.35, False, B_IDLE, [
    (0.0, {}, "lin"),
    (F(2), dict(hp=(0.01, -0.08, -0.085), hips=(5, -2, 2), spine=(9, -2, 9), chest=(7, -4, 17), neck=(8, 0, -12), head=(8, 2, -10),
                sl=(5, -6), sr=(3, 6), fl=Fd(pitch=0, pv=-0.075),
                hl=H((0.20, 0.06, -0.30), ((0.2, 0.9, -0.5), (-1, 0, 0)), (0.6, -0.8, -0.5)),
                hr=Hd(p=(0.06, 0.30, -0.22), f=(0.2, 1, -0.1), m=(1, 0, 0.3), e=(-0.8, -0.4, -0.8))), "in3"),
    (F(4), dict(hp=(0.015, -0.125, -0.115), hips=(-5, -2, 8), spine=(-3, -3, 9), chest=(-9, -5, 19), neck=(-12, 2, -12), head=(-14, 3, -9),
                sl=(7, -8), sr=(6, 2), fl=Fd(pitch=13, pv=-0.075),
                hl=H((0.28, -0.10, -0.24), ((0.4, 0.5, -0.9), (-1, 0, 0)), (0.5, -1.0, -0.2)),
                hr=Hd(p=(-0.06, 0.24, -0.16), f=(-0.2, 1, 0.1), m=(1, 0, 0), e=(-0.9, -0.4, -0.5))), "out"),
    (F(7), dict(hp=(0.0, -0.035, -0.095), hips=(2, 0, -4), spine=(7, 0, 0), chest=(7, 0, 3), neck=(-3, 0, 2), head=(-2, 0, 3),
                sl=(2, 0), sr=(2, 0), fl=Fd(pitch=0),
                hl=H((0.05, 0.22, -0.32), PALM_IN, (0.8, -0.5, -0.9)),
                hr=Hd(p=(-0.02, 0.20, -0.34), f=(0, 1, -0.3), m=(1, 0, 0.2), e=(-0.8, -0.6, -1.0))), "io"),
    (F(11), {"_base": True}, "io"),
], contact=F(2), lag={"hips": -0.6, "neck": 0.6, "head": 1.2}, notes="Hit from the front: the hips are knocked back under a folding trunk, the lead shoulder is driven round, "
   "then the head whips back. Feet planted, weight on the heels. contact = impact frame.")

clip("hit_back", 0.35, False, B_IDLE, [
    (0.0, {}, "lin"),
    (F(2), dict(hp=(0, 0.09, -0.085), hips=(12, 0, -5), spine=(-8, 0, -3), chest=(-13, 2, -7), neck=(-16, 0, 4), head=(-16, 0, 4),
                sl=(6, -6), sr=(6, -6), fr=Fd(pitch=-16, pv=0.135),
                hl=H((0.24, -0.22, -0.14), ((0.2, -0.5, -1), (-1, 0, 0)), (0.6, -1, -0.2)),
                hr=Hd(p=(-0.20, -0.28, -0.22), f=(-0.2, -0.5, -1), m=(1, 0, 0), e=(-0.6, -1, -0.2))), "in3"),
    (F(4), dict(hp=(0, 0.14, -0.13), hips=(17, 0, -6), spine=(2, 0, -3), chest=(-4, 2, -8), neck=(-4, 0, 5), head=(0, 0, 5), fr=Fd(pitch=-26, pv=0.135),
                hl=H((0.26, 0.02, -0.20), ((0.2, 0.6, -1), (-1, 0, 0)), (0.8, -0.8, -0.2)),
                hr=Hd(p=(-0.26, -0.06, -0.20), f=(-0.2, 0.4, -1), m=(1, 0, 0), e=(-0.8, -0.8, -0.2))), "out"),
    (F(7), dict(hp=(0, 0.06, -0.10), hips=(8, 0, -8), spine=(9, 0, -2), chest=(7, 0, -4), neck=(-8, 0, 6), head=(-8, 0, 7), sl=(2, 1), sr=(2, 1), fr=Fd(pitch=-8, pv=0.135),
                hl=H((0.06, 0.30, -0.28), PALM_IN, (0.8, -0.5, -0.9)),
                hr=Hd(p=(-0.04, 0.24, -0.32), f=(0, 1, -0.3), m=(1, 0, 0.2), e=(-0.8, -0.6, -1.0))), "io"),
    (F(11), {"_base": True}, "io"),
], contact=F(2), notes="Hit from behind: the hips are pushed out in front, the back arches, then the trunk tips over the lead leg and is caught.")

clip("hit_heavy", 0.6, False, B_IDLE, [
    (0.0, {}, "lin"),
    (F(3), dict(hp=(0.0, -0.15, -0.13), hips=(10, 0, 2), spine=(17, 0, 8), chest=(16, -3, 14), neck=(12, 0, -6), head=(12, 0, -6),
                sl=(4, 10), sr=(4, 14), fl=Fd(pitch=10, pv=-0.075),
                hl=H((0.04, 0.42, -0.16), ((0.1, 1, -0.4), (-1, 0, 0)), (0.8, -0.2, -0.8)),
                hr=Hd(p=(0.0, 0.42, -0.20), f=(0, 1, -0.4), m=(1, 0, 0), e=(-0.8, -0.2, -0.8))), "in3"),
    (F(6), dict(hp=(0.02, -0.27, -0.13), hips=(-13, -3, 10), spine=(-6, -3, 9), chest=(-14, -7, 20), neck=(-12, 3, -12), head=(-14, 4, -10),
                sl=(3, -8), sr=(9, 0), fl=Fd(lift=0.07, pitch=24, pv=0.0, y=0.10), fr=Fd(x=-0.20, y=-0.30, lift=0.03, pitch=-14, pv=0.10),
                hl=H((0.43, 0.04, -0.12), ((1, 0.4, -0.1), (0, 0.2, -1)), (0.5, -1.0, -0.3)),
                hr=Hd(p=(-0.26, 0.20, -0.04), f=(-0.4, 1, 0.4), m=(0.6, 0.4, -0.4), e=(-0.8, -0.6, -0.2))), "out"),
    (F(8), dict(hp=(0.0, -0.27, -0.20), hips=(-5, -1, 6), spine=(4, -2, 6), chest=(-2, -4, 12), neck=(-6, 2, -6), head=(-8, 3, -4),
                fl=Fd(lift=0.02, pitch=8, pv=0.0, y=0.10), fr=Fd(x=-0.25, y=-0.28, lift=0.0, pitch=-20, pv=0.135)), "io"),
    (F(11), dict(hp=(0, -0.15, -0.26), hips=(12, 0, -6), spine=(18, 0, 0), chest=(14, 0, 0), neck=(-12, 0, 4), head=(-12, 0, 5), sl=(2, 6), sr=(2, 6),
                 fl=Fd(lift=0.0, pitch=0, pv=0.0, y=0.12), fr=Fd(x=-0.25, y=-0.28, lift=0.0, pitch=-16, pv=0.135),
                 hl=H((0.10, 0.34, -0.28), PALM_DOWN, (0.9, -0.3, -0.7)),
                 hr=Hd(p=(-0.12, 0.28, -0.32), f=(0, 1, 0), m=(0, 0, -1), e=(-0.9, -0.3, -0.7))), "io"),
    (F(14), dict(hp=(0, -0.05, -0.17), hips=(6, 0, -9), spine=(9, 0, -2), chest=(7, 0, -2), neck=(-6, 0, 6), head=(-7, 0, 8),
                 fr=Fd(x=-0.18, y=-0.26, lift=0.045, pitch=-10, pv=0.0),
                 hl=H((0.04, 0.27, -0.34), PALM_IN, (0.8, -0.4, -1)),
                 hr=Hd(p=(-0.03, 0.22, -0.38), f=(0, 1, -0.2), m=(1, 0, 0), e=(-0.8, -0.4, -1))), "io"),
    (F(16), dict(hp=(-0.005, -0.01, -0.085), hips=(2, 0, -10), spine=(5, 0, -3), chest=(4, 0, -3), neck=(-3, 0, 7), head=(-5, 0, 9),
                 fr=Fd(x=-0.17, y=-0.12, lift=0.0, pitch=0, pv=0.0)), "io"),
    (F(18), {"_base": True}, "out"),
], contact=F(3), notes="Big balance loss: folded over the blow and shoved back, the rear foot has to step to catch the weight, the trunk whips open "
   "over it with one arm flung wide, sinks into the step and pushes back up.")

clip("stagger", 0.5, False, B_IDLE, [
    (0.0, {}, "lin"),
    (F(3), dict(hp=(0.08, -0.08, -0.12), hips=(-6, 7, 10), spine=(2, -10, -4), chest=(-6, -8, -4), neck=(-4, 6, 8), head=(-8, 6, 8), sl=(10, 0), sr=(8, 0),
                hl=H((0.38, 0.12, 0.10), ((1, 0.3, 0.3), (0, 0.5, -1)), (0.6, -0.4, -0.5)),
                hr=Hd(p=(-0.28, 0.16, -0.10), f=(-0.8, 0.6, 0.2), m=(0, 0.5, -1), e=(-0.7, -0.6, -0.6)),
                fr=Fd(lift=0.08, pitch=-14, pv=0.0, x=-0.13)), "out"),
    (F(6), dict(hp=(-0.07, -0.05, -0.19), hips=(4, -7, -8), spine=(14, 9, 4), chest=(10, 9, 4), neck=(-6, -6, -8), head=(2, -8, -8), sl=(4, 0), sr=(4, 0),
                fr=Fd(lift=0.0, pitch=0, pv=0.0, x=-0.21),
                hr=Hd(p=(-0.36, 0.10, -0.12), f=(-1, 0.3, -0.2), m=(0, 0, -1), e=(-0.6, -0.4, -0.5)),
                hl=Hd(p=(0.10, 0.28, -0.26), f=(0, 1, -0.3), m=(-1, 0, 0), e=(0.8, -0.5, -0.8))), "io"),
    (F(10), dict(hp=(0.06, -0.10, -0.17), hips=(-4, 8, 6), spine=(3, 11, 5), chest=(2, 12, 5), neck=(2, -8, -4), head=(4, -9, -6), sl=(6, 0), sr=(6, 0),
                 fr=Fd(lift=0.05, pitch=-8, pv=0.0, x=-0.165),
                 hr=Hd(p=(-0.34, 0.14, 0.06), f=(-1, 0.4, 0.3), m=(0, 0.4, -1), e=(-0.6, -0.5, -0.7)),
                 hl=Hd(p=(0.30, 0.02, -0.40), f=(0.6, 0.4, -0.8), m=(-0.3, 1, 0), e=(0.7, -0.6, -0.3))), "io"),
    (F(13), dict(fr=dict(B_IDLE["fr"])), "io"),
    (F(15), {"_base": True}, "io"),
], contact=F(3), notes="Guard broken: rocked back and sideways, one foot re-plants, the knees give, the arms swing out for balance and only then is the weight found again.")

# Lying on the back, limbs as they fell: one knee up, one arm on the ribs, the head rolled aside.
LYING = merged(
    dict(hp=(0, -0.30, -0.766), hips=(-90, 0, 0), spine=(0, 0, 0), chest=(0, 0, 0), neck=(4, 0, -10), head=(4, 0, -16), sl=(0, 0), sr=(0, 0)),
    dict(hl=H((0.34, 0.0, -0.34), ((0.4, 0.4, -1), (0, -1, 0)), (0.9, 0.2, -0.2)),
         hr=Hd(p=(0.12, 0.13, -0.32), f=(1, 0.0, -0.3), m=(0, -1, 0), e=(-1.0, 0.15, -0.3))),
    dict(fl=Fd(x=0.19, y=0.50, lift=0.0, yaw=24, pitch=66, pv=-0.075, kup=1.5),
         fr=Fd(x=-0.16, y=0.24, lift=0.0, yaw=-10, pitch=0, pv=0.0, kup=1.5)),
)
BASES["lying"] = LYING

clip("knockdown", 0.7, False, B_IDLE, [
    (0.0, {}, "lin"),
    (F(2), dict(hp=(0, -0.12, -0.07), hips=(4, 0, 2), spine=(12, 0, 4), chest=(12, 0, 6), neck=(10, 0, -3), head=(10, 0, -3), sl=(4, 10), sr=(4, 12), fr=Fd(pv=0.135),
                hl=H((0.06, 0.40, -0.14), ((0, 1, -0.3), (-1, 0, 0)), (0.8, -0.3, -0.7)),
                hr=Hd(p=(-0.02, 0.42, -0.18), f=(0, 1, -0.3), m=(1, 0, 0), e=(-0.8, -0.3, -0.7))), "in3"),
    (F(5), dict(hp=(0, -0.26, -0.13), hips=(-24, 0, 3), spine=(12, 0, 2), chest=(8, 0, 4), neck=(8, 0, 0), head=(6, 0, 0), sl=(8, 6), sr=(8, 6),
                fl=Fd(lift=0.16, y=0.36, pitch=6, pv=0.0, kup=0.4), fr=Fd(lift=0.02, y=-0.02, pitch=-26, pv=0.135, kup=0.4),
                hl=H((0.22, 0.42, 0.06), ((0.4, 1, 0.3), (-0.6, 0, -1)), (0.8, -0.3, -0.4)),
                hr=Hd(p=(-0.20, 0.38, 0.10), f=(-0.4, 1, 0.4), m=(0.6, 0, -1), e=(-0.8, -0.3, -0.4))), "lin"),
    (F(9), dict(hp=(0, -0.31, -0.34), hips=(-56, 0, 0), spine=(14, 0, 0), chest=(10, 0, 0), neck=(14, 0, 0), head=(10, 0, 0),
                fl=Fd(lift=0.52, y=0.54, pitch=14, pv=0.0, kup=1.0), fr=Fd(lift=0.34, y=0.42, pitch=-6, pv=0.0, kup=1.0),
                hl=H((0.34, 0.26, 0.10), ((0.8, 0.8, 0.3), (0, 0, -1)), (0.8, -0.5, 0)),
                hr=Hd(p=(-0.36, 0.18, 0.08), f=(-0.8, 0.8, 0.3), m=(0, 0, -1), e=(-0.8, -0.5, 0))), "lin"),
    (F(14), dict(hp=(0, -0.31, -0.700), hips=(-86, 0, 0), spine=(12, 0, 0), chest=(8, 0, 0), neck=(18, 0, 0), head=(14, 0, 0),
                 fl=Fd(lift=0.62, y=0.30, pitch=18, pv=0.0, kup=1.2), fr=Fd(lift=0.42, y=0.26, pitch=0, pv=0.0, kup=1.4),
                 hl=H((0.44, 0.02, -0.12), ((1, 0, -0.3), (0, -1, 0)), (0.6, 0.6, 0.3)),
                 hr=Hd(p=(-0.44, 0.02, -0.12), f=(-1, 0, -0.3), m=(0, -1, 0), e=(-0.6, 0.6, 0.3))), "in"),
    (F(17), dict(hp=(0, -0.31, -0.770), hips=(-90, 0, 0), spine=(0, 0, 0), chest=(-2, 0, 0), neck=(-6, 0, 0), head=(-8, 0, -4),
                 fl=Fd(lift=0.34, y=0.48, pitch=30, pv=0.0, kup=1.4), fr=Fd(lift=0.12, y=0.26, pitch=4, pv=0.0, kup=1.5),
                 hl=H((0.42, -0.01, -0.22), ((0.8, 0, -0.8), (0, -1, 0)), (0.8, 0.4, 0.1)),
                 hr=Hd(p=(-0.38, 0.0, -0.20), f=(-0.8, 0, -0.8), m=(0, -1, 0), e=(-0.8, 0.4, 0.1))), "in"),
    (F(19), dict(hp=(0, -0.305, -0.758), chest=(2, 0, 0), neck=(6, 0, -5), head=(6, 0, -10), fl=Fd(lift=0.0, y=0.50, pitch=60, pv=-0.075, yaw=16, kup=1.5), fr=Fd(lift=0.0, y=0.24)), "in"),
    (F(21), {**{"_base": True}, **LYING}, "out"),
], contact=F(2), notes="Folded over the blow, swept off both feet, legs whip up as the back comes down with the chin tucked, arms slap the ground (0.57 s), "
   "heel drops last. Ends lying on the back. contact = first impact. Body extends ~0.9 m behind and ~0.7 m ahead of root.")

clip("getup", 0.8, False, LYING, [
    (0.0, {}, "lin"),
    # legs tucked clear of the floor: the game swings the body back towards the fight during these frames
    (F(3), dict(hp=(0.01, -0.29, -0.752), hips=(-84, 5, 0), spine=(12, 0, 0), chest=(12, 0, 0), neck=(18, 0, 0), head=(14, 0, 0),
                fl=Fd(x=0.15, y=0.22, lift=0.24, yaw=8, pitch=0, pv=0.0, kup=1.5), fr=Fd(x=-0.15, y=0.12, lift=0.22, yaw=-8, pitch=0, pv=0.0, kup=1.5),
                hl=H((0.36, -0.10, -0.26), ((1, 0, -0.3), (0, -1, 0)), (0.7, 0.4, 0.5)),
                hr=Hd(p=(-0.04, 0.30, -0.28), f=(0, 1, -0.2), m=(1, 0, 0), e=(-1.0, 0.0, -0.3))), "io"),
    (F(7), dict(hp=(0.02, -0.27, -0.69), hips=(-58, 12, 8), spine=(24, 2, 0), chest=(20, 0, -4), neck=(-2, 0, 0), head=(-6, 0, 0),
                fl=Fd(x=0.18, y=0.14, lift=0.05, yaw=7, kup=1.1), fr=Fd(x=-0.17, y=-0.08, lift=0.05, yaw=-22, kup=1.0),
                hl=Hd(p=(0.40, -0.46, 0.09), f=(0.8, -0.5, 0.0), m=(0, 0, -1), e=(0.7, -0.6, 0.3), sp="rt"),
                hr=Hd(p=(-0.02, 0.36, -0.20), f=(0, 1, 0), m=(1, 0, 0), e=(-0.9, 0.0, -0.5))), "io"),
    (F(9), dict(hp=(0.02, -0.24, -0.63), hips=(-44, 12, 6), spine=(28, 2, 0), chest=(20, 0, -4), neck=(-8, 0, 0), head=(-10, 0, 0),
                fl=Fd(x=0.17, y=0.12, lift=0.0, yaw=6, kup=0.9), fr=Fd(x=-0.17, y=-0.12, lift=0.0, yaw=-24, kup=0.8),
                hl=Hd(p=(0.40, -0.44, 0.09), sp="rt")), "io"),
    (F(13), dict(hp=(0.02, -0.08, -0.46), hips=(2, 8, 0), spine=(26, 0, -4), chest=(16, 0, -4), neck=(-20, 0, 4), head=(-14, 0, 5),
                 fl=Fd(kup=0.1), fr=Fd(kup=0.1, pitch=-12, pv=0.135),
                 hl=H((0.20, -0.02, -0.42), ((0.4, 0.4, -1), (-0.6, -0.4, 0)), (0.8, -0.7, 0.0)),
                 hr=Hd(p=(-0.06, 0.34, -0.30), f=(0, 1, -0.4), m=(0.5, 0, -1), e=(-0.9, -0.1, -0.6))), "io"),
    (F(17), dict(hp=(0.01, 0.01, -0.27), hips=(12, 3, -6), spine=(17, 0, -4), chest=(10, 0, -3), neck=(-18, 0, 6), head=(-12, 0, 7),
                 fl=Fd(kup=0.0), fr=Fd(kup=0.0, pitch=-6, pv=0.135),
                 hl=H((0.04, 0.24, -0.38), PALM_IN, (0.8, -0.5, -0.9)),
                 hr=Hd(p=(-0.04, 0.26, -0.36), f=(0, 1, -0.4), m=(1, 0, -0.2), e=(-0.8, -0.4, -0.9))), "lin"),
    (F(21), dict(hp=(-0.008, 0.012, -0.070), hips=(1, 0, -10), spine=(4, 0, -3), chest=(1, 0, -3), neck=(-3, 0, 7), head=(-4, 0, 8), sl=(2, 0), sr=(2, 0),
                 fr=Fd(pitch=0), hl=H((-0.02, 0.27, -0.33), ((-0.25, 1.0, -0.2), (-1, -0.1, 0)), (0.8, -0.5, -1.0)),
                 hr=Hd(p=(0.02, 0.21, -0.37), f=(0.15, 1, -0.4), m=(1, 0, 0.2), e=(-0.8, -0.6, -1.0))), "out"),
    (F(24), {"_base": True, **B_IDLE}, "io"),
], contact=None, notes="On the back: knees tucked clear of the floor (the game turns the body in these frames), up over the left hand, weight rolled onto the feet, "
   "driven up from a low crouch and settled into the ready pose. Feet planted on the idle spots from 0.3 s. contact = null.")

# Face down, struck from behind.
PRONE = merged(
    dict(hp=(0, 0.12, -0.772), hips=(90, 0, 0), spine=(-2, 0, 0), chest=(-3, 0, 0), neck=(-8, 0, 20), head=(-4, 0, 34), sl=(0, 0), sr=(0, 0)),
    dict(hl=H((0.22, 0.04, 0.10), ((-0.2, 0.0, 1), (0, 1, 0)), (1.0, 0.0, -0.4)),
         hr=Hd(p=(-0.16, 0.02, -0.38), f=(0.0, 0.2, -1), m=(0, 1, 0), e=(-1.0, 0.1, -0.2))),
    dict(fl=Fd(x=0.13, y=-0.655, lift=0.055, yaw=10, pitch=-88, pv=0.0, kup=-1.5), fr=Fd(x=-0.15, y=-0.650, lift=0.055, yaw=-16, pitch=-88, pv=0.0, kup=-1.5)),
)
BASES["prone"] = PRONE
clip("knockdown_fwd", 0.7, False, B_IDLE, [
    (0.0, {}, "lin"),
    (F(2), dict(hp=(0, 0.11, -0.07), hips=(12, 0, -5), spine=(-10, 0, -2), chest=(-14, 0, -4), neck=(-16, 0, 3), head=(-16, 0, 3), sl=(6, -6), sr=(6, -6), fr=Fd(pitch=-22, pv=0.135),
                hl=H((0.24, -0.22, -0.10), ((0.3, -0.5, -1), (-1, 0, 0)), (0.6, -1, -0.2)),
                hr=Hd(p=(-0.24, -0.24, -0.14), f=(-0.3, -0.5, -1), m=(1, 0, 0), e=(-0.6, -1, -0.2))), "in3"),
    (F(6), dict(hp=(0, 0.24, -0.27), hips=(34, 0, -4), spine=(6, 0, -2), chest=(-2, 0, -2), neck=(-14, 0, 2), head=(-10, 0, 2), sl=(6, 4), sr=(6, 4),
                fl=Fd(pitch=-20, pv=0.135), fr=Fd(y=-0.16, lift=0.10, pitch=-50, pv=0.0),
                hl=H((0.26, 0.24, 0.06), ((0.4, 0.8, 0.4), (0, 0, -1)), (0.9, -0.4, -0.2)),
                hr=Hd(p=(-0.24, 0.30, 0.10), f=(-0.4, 0.8, 0.4), m=(0, 0, -1), e=(-0.9, -0.4, -0.2))), "lin"),
    (F(10), dict(hp=(0, 0.23, -0.50), hips=(60, 0, 0), spine=(4, 0, 0), chest=(0, 0, 0), neck=(-20, 0, 0), head=(-14, 0, 0),
                 fl=Fd(y=-0.20, lift=0.04, pitch=-62, pv=0.06, kup=-0.6), fr=Fd(y=-0.40, lift=0.20, pitch=-80, pv=0.0, kup=-0.8),
                 hl=Hd(p=(0.27, 0.80, 0.16), f=(0.2, 0.8, 0.5), m=(0, 0.4, -1), e=(1.0, 0.2, 0.3), sp="rt"),
                 hr=Hd(p=(-0.27, 0.78, 0.18), f=(-0.2, 0.8, 0.5), m=(0, 0.4, -1), e=(-1.0, 0.2, 0.3), sp="rt")), "lin"),
    (F(14), dict(hp=(0, 0.16, -0.70), hips=(80, 0, 0), spine=(-2, 0, 0), chest=(-8, 0, 0), neck=(-24, 0, 6), head=(-18, 0, 8),
                 fl=Fd(y=-0.58, lift=0.10, pitch=-88, pv=0.0, kup=-1.3), fr=Fd(y=-0.55, lift=0.34, pitch=-110, pv=0.0, kup=-1.4),
                 hl=Hd(p=(0.30, 0.76, 0.05), f=(0.1, 1, 0.0), m=(0, 0, -1), e=(1.0, 0.0, 0.6), sp="rt"),
                 hr=Hd(p=(-0.30, 0.74, 0.05), f=(-0.1, 1, 0.0), m=(0, 0, -1), e=(-1.0, 0.0, 0.6), sp="rt")), "lin"),
    (F(17), dict(hp=(0, 0.13, -0.776), hips=(92, 0, 0), spine=(-2, 0, 0), chest=(-2, 0, 0), neck=(-10, 0, 14), head=(-6, 0, 22),
                 fl=Fd(y=-0.62, lift=0.20, pitch=-100, kup=-1.5), fr=Fd(y=-0.54, lift=0.40, pitch=-118, kup=-1.5),
                 hl=H((0.24, 0.05, 0.12), ((0, 0.0, 1), (0, 1, 0)), (1.0, 0.0, -0.3)),
                 hr=Hd(p=(-0.26, 0.05, 0.06), f=(0, 0.0, 1), m=(0, 1, 0), e=(-1.0, 0.0, -0.3))), "in"),
    (F(19), dict(hp=(0, 0.125, -0.766), chest=(-5, 0, 0), fl=Fd(y=-0.65, lift=0.06, pitch=-90), fr=Fd(y=-0.63, lift=0.14, pitch=-98)), "io"),
    (F(21), {**{"_base": True}, **PRONE}, "out"),
], contact=F(2), notes="Struck from behind: the back arches, the feet cannot keep up, he pitches forward, breaks the fall with both forearms and lands on the chest (0.57 s); "
   "the heels kick up and drop last. Ends face down. Body extends ~1.0 m ahead of and ~0.7 m behind root.")

clip("getup_fwd", 0.8, False, PRONE, [
    (0.0, {}, "lin"),
    (F(3), dict(hp=(0, 0.11, -0.745), hips=(86, 0, 0), spine=(-6, 0, 0), chest=(-12, 0, 0), neck=(-14, 0, 6), head=(-12, 0, 8),
                fl=Fd(x=0.13, y=-0.56, lift=0.075, pitch=-70, pv=0.10, yaw=4), fr=Fd(x=-0.13, y=-0.56, lift=0.075, pitch=-70, pv=0.10, yaw=-4),
                hl=Hd(p=(0.25, 0.44, 0.07), f=(0.1, 1, 0.0), m=(0, 0, -1), e=(0.8, -0.6, 0.6), sp="rt"),
                hr=Hd(p=(-0.25, 0.44, 0.07), f=(-0.1, 1, 0.0), m=(0, 0, -1), e=(-0.8, -0.6, 0.6), sp="rt")), "io"),
    (F(7), dict(hp=(0, -0.02, -0.50), hips=(76, 0, 0), spine=(4, 0, 0), chest=(-4, 0, 0), neck=(-22, 0, 2), head=(-18, 0, 2),
                fl=Fd(x=0.14, y=-0.34, lift=0.06, pitch=-52, pv=0.10, kup=-0.6), fr=Fd(x=-0.14, y=-0.50, lift=0.02, pitch=-50, pv=0.12, kup=-0.6),
                hl=Hd(p=(0.22, 0.42, 0.07), sp="rt"), hr=Hd(p=(-0.22, 0.42, 0.07), sp="rt")), "io"),
    (F(11), dict(hp=(0, -0.08, -0.42), hips=(50, 0, -4), spine=(20, 0, 0), chest=(8, 0, 0), neck=(-28, 0, 3), head=(-20, 0, 4),
                 fl=Fd(x=0.17, y=0.12, lift=0.0, pitch=0, pv=0.0, yaw=6, kup=0.0), fr=Fd(x=-0.16, y=-0.24, lift=0.05, pitch=-30, pv=0.10, yaw=-14, kup=0.0),
                 hl=Hd(p=(0.16, 0.38, 0.08), f=(0.1, 0.9, -0.5), sp="rt"), hr=Hd(p=(-0.18, 0.38, 0.08), f=(-0.1, 0.9, -0.5), sp="rt")), "io"),
    (F(14), dict(hp=(0, -0.05, -0.37), hips=(30, 0, -7), spine=(24, 0, -2), chest=(12, 0, -2), neck=(-26, 0, 5), head=(-18, 0, 6),
                 fr=Fd(x=-0.17, y=-0.12, lift=0.0, pitch=-10, pv=0.135, yaw=-24),
                 hl=H((0.06, 0.22, -0.46), ((0, 0.6, -1), (-0.6, 0, -0.4)), (0.9, -0.5, -0.4)),
                 hr=Hd(p=(-0.06, 0.24, -0.46), f=(0, 0.6, -1), m=(0.6, 0, -0.4), e=(-0.9, -0.5, -0.4))), "io"),
    (F(18), dict(hp=(0.0, 0.0, -0.20), hips=(10, 0, -9), spine=(14, 0, -3), chest=(8, 0, -3), neck=(-14, 0, 6), head=(-10, 0, 8), fr=Fd(pitch=-4, pv=0.135),
                 hl=H((0.02, 0.25, -0.38), PALM_IN, (0.8, -0.5, -0.9)),
                 hr=Hd(p=(-0.02, 0.24, -0.38), f=(0, 1, -0.4), m=(1, 0, 0), e=(-0.8, -0.4, -0.9))), "lin"),
    (F(21), dict(hp=(-0.008, 0.01, -0.066), hips=(0, 0, -11), spine=(3, 0, -3), chest=(1, 0, -3), neck=(-2, 0, 7), head=(-4, 0, 9), sl=(2, 0), sr=(2, 0), fr=Fd(pitch=0),
                 hl=H((-0.02, 0.26, -0.34), ((-0.25, 1.0, -0.2), (-1, -0.1, 0)), (0.8, -0.5, -1.0)),
                 hr=Hd(p=(0.02, 0.20, -0.38), f=(0.15, 1, -0.4), m=(1, 0, 0.2), e=(-0.8, -0.6, -1.0))), "out"),
    (F(24), {"_base": True, **B_IDLE}, "io"),
], contact=None, notes="Face down: hands under the shoulders, pushed up, one foot drawn under, then the other, up out of a crouch into the ready pose. contact = null.")

# ====================================================================================================
# EARTH  (grounded, low, heavy)  base: wide earth stance
# ====================================================================================================
EH_HOLD = ((0.0, 1.0, 0.1), (-1.0, 0.0, 0.0))

clip("earth_lift", 0.4, False, B_EARTH, [
    (0.0, {}, "lin"),
    (F(2), merged(dict(hp=(0, 0, -0.23), spine=(8, 0, 0), chest=(6, 0, 0), fr=Fd(lift=0.09, pitch=-6, pv=0.0)),
                  both(H((0.06, 0.16, -0.50), PALM_UPIN, (0.9, -0.3, -0.8)))), "out"),
    (F(3), dict(hp=(0, 0, -0.25), spine=(10, 0, 0), chest=(8, 0, 0), fr=Fd(lift=0.0, pitch=0, pv=0.0)), "in3"),
    (F(6), merged(dict(hp=(0, 0.01, -0.17), spine=(0, 0, 0), chest=(-2, 0, 0), neck=(0, 0, 0), head=(-4, 0, 0)),
                  both(H((0.04, 0.34, -0.12), PALM_UP, (0.9, -0.3, -0.8)))), "out"),
    (F(8), merged(dict(hp=(0, 0.01, -0.14), spine=(-3, 0, 0), chest=(-6, 0, 0)), both(H((0.04, 0.38, 0.02), PALM_UP, (0.9, -0.3, -0.8)))), "ovs"),
    (F(12), {"_base": True}, "io"),
], contact=F(6), notes="Stomp (0.1 s), hands drive up pulling a stone: contact = stone pops (0.2 s). Starts/ends in earth stance.")

clip("earth_throw", 0.45, False, B_EARTH, [
    (0.0, {}, "lin"),
    (F(3), dict(hp=(-0.07, -0.05, -0.265), hips=(2, -3, -30), spine=(4, 0, -12), chest=(5, -3, -16), neck=(-4, 0, 27), head=(-4, 2, 28), fr=Fd(pv=0.135), sr=(2, -10), sl=(0, 6),
                hr=Hd(p=(-0.02, -0.06, -0.38), f=(0, 1, 0), m=(0.4, 0, 1), e=(-0.6, -1.0, -0.1)),
                hl=Hd(p=(-0.06, 0.40, -0.10), f=(-0.3, 0.8, 0.7), m=(-0.4, 1, -0.2), e=(0.8, -0.3, -0.6))), "out"),
    (F(5), dict(hp=(0.05, 0.14, -0.275), hips=(4, 0, 24), spine=(9, 0, 9), chest=(11, 2, 14), neck=(-9, 0, -22), head=(-8, 0, -22),
                sr=(0, 14), sl=(0, -10), fr=Fd(pitch=-28, pv=0.135), hr=Hd(p=(-0.04, 0.92, 1.10), f=(0, 1, 0), m=(0.6, 0, -0.8), e=(-0.5, -0.6, -0.6), sp="rt"),
                hl=Hd(p=(0.10, -0.04, -0.38), f=(0, 1, 0), m=(-0.4, 0, 1), e=(0.6, -1.0, -0.1))), "in3"),
    (F(7), dict(hp=(0.05, 0.16, -0.285), hips=(4, 0, 27), chest=(12, 2, 16), hr=Hd(p=(-0.04, 0.95, 1.08), f=(0, 1, 0), m=(0.6, 0, -0.8), sp="rt")), "out"),
    (F(10), dict(hp=(0.01, 0.06, -0.245), hips=(1, 0, 6), spine=(4, 0, 2), chest=(6, 0, 3), sr=(0, 2), sl=(0, 0), fr=Fd(pitch=-6),
                 hr=Hd(p=(-0.02, 0.38, -0.12), f=(-0.1, 1, 0), m=(0.6, 0, -0.8)), hl=Hd(p=(0.02, 0.18, -0.30), f=(0, 1, 0.1), m=(-0.4, 0, -0.6)), neck=(-4, 0, -4), head=(-5, 0, -4)), "io"),
    (F(14), {"_base": True}, "io"),
], contact=F(5), notes="Straight fist from the hip: the wide base sinks onto the rear leg, then hips and shoulders turn square through it while the other fist is pulled back; feet planted. contact = fist lands (0.17 s).")

clip("earth_heavy", 0.8, False, B_EARTH, [
    (0.0, {}, "lin"),
    (F(5), merged(dict(hp=(0, -0.02, -0.33), hips=(14, 0, 0), spine=(18, 0, 0), chest=(14, 0, 0), neck=(-16, 0, 0), head=(-8, 0, 0), sl=(-4, 8), sr=(-4, 8)),
                  both(H((0.06, 0.18, -0.55), PALM_UPIN, (0.9, -0.3, -0.6)))), "io"),
    (F(10), merged(dict(hp=(0, -0.05, -0.075), hips=(-5, 0, 0), spine=(-10, 0, 0), chest=(-15, 0, 0), neck=(8, 0, 0), head=(4, 0, 0), sl=(12, 0), sr=(12, 0)),
                   both(H((0.05, 0.14, 0.44), ((0, 0.1, 1), (0, 1, -0.3)), (0.9, 0.1, -0.4)))), "io"),
    (F(11), dict(chest=(-18, 0, 0), hp=(0, -0.07, -0.065), sl=(14, 0), sr=(14, 0)), "out"),
    (F(14), merged(dict(hp=(0, 0.14, -0.340), hips=(12, 0, 0), spine=(20, 0, 0), chest=(20, 0, 0), neck=(-22, 0, 0), head=(-14, 0, 0), sl=(0, 10), sr=(0, 10)),
                   both(H((0.04, 0.53, 0.06), PALM_FWD, (0.9, -0.2, -0.8)))), "in"),
    (F(17), merged(dict(hp=(0, 0.15, -0.355), chest=(24, 0, 0)), both(H((0.04, 0.53, -0.12), PALM_FWD, (0.9, -0.2, -0.8)))), "out"),
    (F(20), merged(dict(hp=(0, 0.08, -0.29), hips=(6, 0, -2), spine=(11, 0, -1), chest=(13, 0, -1), neck=(-14, 0, 2), head=(-10, 0, 2)), both(H((0.02, 0.44, -0.20), PALM_DOWN, (0.9, -0.2, -0.8)))), "io"),
    (F(24), {"_base": True}, "io"),
], contact=F(14), notes="Scoop from the ground, heave overhead with the whole back open, drop the hips and drive it forward-down; contact at the end of the heave (0.47 s). Starts/ends in earth stance.")

EARTH_HOLD = merged(
    B_EARTH,
    dict(hp=(0, 0.0, -0.22), spine=(4, 0, 0), chest=(4, 0, 0), neck=(-4, 0, 0), head=(-6, 0, 0), sl=(5, 0), sr=(5, 0)),
    both(H((-0.04, 0.30, -0.02), EH_HOLD, (0.9, -0.1, -0.8))),
)
BASES["earth_hold"] = EARTH_HOLD
clip("earth_hold", 1.2, True, EARTH_HOLD, [
    (0.0, {}, "sp"),
    (F(9), dict(hp=(0, 0.0, -0.228), chest=(5.5, 0, 0), hl=Hd(p=(-0.044, 0.304, -0.016)), hr=Hd(p=(0.036, 0.296, -0.024)), sl=(6, 0), sr=(6, 0)), "sp"),
    (F(18), dict(hp=(0, 0.0, -0.215), chest=(4, 0, 0), hl=Hd(p=(-0.036, 0.296, -0.024)), hr=Hd(p=(0.044, 0.304, -0.016))), "sp"),
    (F(27), dict(hp=(0, 0.0, -0.228), chest=(5.5, 0, 0), hl=Hd(p=(-0.044, 0.304, -0.016)), hr=Hd(p=(0.036, 0.296, -0.024)), sl=(6, 0), sr=(6, 0)), "sp"),
], notes="Both hands cupped around an invisible mass at chest height (mass centre ~ (0, 0.30 fwd, 1.2 m)); strained tremble. Loops.")

# ====================================================================================================
# WATER  (continuous arcs)  base: water stance
# ====================================================================================================
WL = ((0.2, 1.0, 0.2), (-0.3, 0.2, -1.0))

clip("water_draw", 0.5, False, B_WATER, [
    (0.0, {}, "sp"),
    (F(3), dict(hp=(-0.03, -0.06, -0.25), hips=(12, -3, -30), spine=(12, -3, -10), chest=(10, -3, -10), neck=(-10, 2, 14), head=(-8, 2, 16),
                hl=H((0.10, 0.20, -0.54), ((0.1, 1, 0.0), (-0.4, 0.2, 0.9)), (0.9, -0.5, -0.4)),
                hr=Hd(p=(-0.16, 0.02, -0.52), f=(-0.2, 0.9, 0.0), m=(0.3, 0.2, 0.9), e=(-0.8, -0.8, -0.4))), "sp"),
    (F(7), dict(hp=(0.02, 0.05, -0.17), hips=(4, 0, -16), spine=(4, 0, -6), chest=(3, 0, -6), neck=(-4, 0, 10), head=(-4, 0, 12),
                hl=Hd(p=(0.12, 0.42, -0.22), f=(0.1, 1, 0.4), m=(-0.2, 0.2, 1)),
                hr=Hd(p=(0.04, 0.32, -0.26), f=(0, 1, 0.4), m=(0.2, 0.2, 1))), "sp"),
    (F(11), dict(hp=(0.04, 0.12, -0.055), hips=(-5, 2, -10), spine=(-8, 2, -4), chest=(-12, 2, -4), neck=(-2, 0, 10), head=(-6, 0, 10), sl=(10, 0), sr=(10, 0), fr=Fd(pitch=-26, pv=0.13),
                 hl=Hd(p=(0.02, 0.44, 0.24), f=(0.2, 0.8, 1), m=(-0.4, 1, -0.2)),
                 hr=Hd(p=(0.06, 0.42, 0.14), f=(-0.1, 0.8, 1), m=(0.4, 1, -0.2))), "sp"),
    (F(13), dict(hp=(0.03, 0.09, -0.07), spine=(-5, 1, -4), chest=(-8, 0, -4), fr=Fd(pitch=-16, pv=0.13),
                 hl=Hd(p=(0.12, 0.40, 0.18)), hr=Hd(p=(-0.02, 0.38, 0.08))), "sp"),
    (F(15), {"_base": True}, "sp"),
], contact=F(11), notes="A wave through the body: sunk low over the rear leg with both palms under the water, rolled up through hips, back and shoulders until the arms carry it high in front; contact = water released at the top (0.37 s).")


def _water_hold_keys():
    keys = []
    for k in range(8):
        th = 2 * math.pi * k / 8
        c, sn = math.cos(th), math.sin(th)
        # left hand circle in the chest x-z plane; right hand the mirror image half a turn later
        c2, s2 = math.cos(th + math.pi), math.sin(th + math.pi)
        hl = Hd(p=(0.02 + 0.11 * c, 0.34 + 0.04 * sn, -0.02 + 0.11 * sn), f=(0.15, 1, 0.2 * c2), m=(-1, 0, 0.3 * sn), e=(0.9, -0.3, -0.5))
        hr = Hd(p=(-(0.02 + 0.11 * c2), 0.34 + 0.04 * s2, -0.02 + 0.11 * s2), f=(-0.15, 1, 0.2 * c), m=(1, 0, 0.3 * s2), e=(-0.9, -0.3, -0.5))
        keys.append((F(6 * k), dict(hl=hl, hr=hr, hp=(0.03 * math.sin(th), 0.0, -0.11 - 0.012 * math.cos(2 * th)),
                                    hips=(0, 2.0 * math.sin(th), -18 + 4 * math.sin(th)), chest=(1, 2.5 * math.sin(th - 0.6), -6 + 3 * math.sin(th)),
                                    head=(-2, 0, 18 - 3 * math.sin(th))), "sp"))
    return keys


clip("water_hold", 1.6, True, B_WATER, _water_hold_keys(),
     notes="Both hands circling a sphere of water in front of the chest (opposite phase), weight swaying; planted feet. Loops.")

clip("water_whip", 0.5, False, B_WATER, [
    (0.0, {}, "sp"),
    (F(3), dict(hp=(-0.075, -0.12, -0.165), hips=(3, -4, -40), spine=(3, -5, -10), chest=(1, -7, -14), neck=(0, 3, 24), head=(0, 4, 28), sr=(8, -8), sl=(0, 6),
                hr=Hd(p=(-0.42, -0.24, 0.02), f=(-0.8, -0.7, 0.3), m=(0, 0.2, -1), e=(-0.3, -1, -0.1)),
                hl=Hd(p=(0.00, 0.38, -0.10), f=(-0.2, 1, 0.2), m=(-0.3, 0, -1), e=(0.9, -0.3, -0.5))), "sp"),
    (F(5), dict(hp=(-0.01, 0.04, -0.215), hips=(4, 0, -10), spine=(8, 0, 2), chest=(8, 2, -2), neck=(-6, 0, 6), head=(-5, 0, 8), sr=(2, 4),
                hr=Hd(p=(-0.40, 0.34, -0.14), f=(-0.7, 1, -0.1), m=(0, 0, -1), e=(-0.6, -0.8, -0.3))), "sp"),
    (F(7), dict(hp=(0.05, 0.13, -0.185), hips=(4, 3, 16), spine=(7, 3, 8), chest=(7, 5, 12), neck=(-6, -2, -12), head=(-5, -3, -14), sr=(2, 14), sl=(0, -8), fr=Fd(pitch=-30, pv=0.13),
                hr=Hd(p=(0.16, 0.555, -0.02), f=(0.35, 1, 0.05), m=(0, 0, -1), e=(-0.4, -0.5, -1)),
                hl=Hd(p=(0.30, 0.00, -0.10), f=(0.9, -0.3, -0.2), m=(0, 0, -1), e=(0.4, -1, -0.3))), "sp"),
    (F(10), dict(hp=(0.07, 0.10, -0.150), hips=(2, 5, 28), spine=(2, 5, 10), chest=(-1, 7, 14), neck=(0, -4, -18), head=(0, -5, -20), sr=(6, 10), sl=(4, -8), fr=Fd(pitch=-34, pv=0.13),
                 hr=Hd(p=(0.40, 0.34, 0.20), f=(0.9, 0.4, 0.6), m=(0.2, 0.2, -1)), hl=Hd(p=(0.40, -0.22, 0.00), f=(0.7, -0.8, 0.2), m=(0, 0, -1))), "sp"),
    (F(15), {"_base": True}, "sp"),
], contact=F(7), lag={"hips": -0.8, "chest": 0.4, "neck": 1.0, "head": 1.6}, notes="A whole circle: weight rolls back over the rear hip with the arm trailing behind, sinks through and swings up over the lead hip, "
   "the other arm opening behind as counterweight; contact = arm sweeps through the front (0.23 s).")

clip("water_freeze", 0.4, False, B_WATER, [
    (0.0, {}, "sp"),
    (F(4), dict(palms_out((0.17, 0.79, 1.18), (-0.13, 0.76, 1.12), 0.6), hp=(0.03, 0.13, -0.120), hips=(5, 2, -8), spine=(8, 0, 0), chest=(5, 0, 2), neck=(-8, 0, 2), head=(-7, 0, 4),
                sl=(0, 12), sr=(0, 12), fr=Fd(pitch=-24, pv=0.13)), "sp"),
    (F(6), dict(palms_out((0.19, 0.81, 1.22), (-0.15, 0.78, 1.16), 0.6), hp=(0.03, 0.14, -0.110)), "out"),
    (F(8), dict(hp=(-0.035, -0.055, -0.205), hips=(4, -2, -24), spine=(11, 0, -4), chest=(11, 0, -4), neck=(-9, 0, 14), head=(-6, 0, 16), sl=(9, -6), sr=(9, -6), fr=Fd(pitch=0, pv=0.13),
                hl=Hd(p=(0.02, 0.26, -0.10), f=(-0.5, 1, 0.5), m=(-0.7, -0.6, 0.3), e=(1.0, -0.5, -0.4)),
                hr=Hd(p=(-0.02, 0.24, -0.14), f=(0.5, 1, 0.5), m=(0.7, -0.6, 0.3), e=(-1.0, -0.5, -0.4))), "in3"),
    (F(10), dict(hp=(-0.035, -0.065, -0.215), hl=Hd(p=(0.01, 0.245, -0.12)), hr=Hd(p=(-0.01, 0.225, -0.16))), "out"),
    (F(12), {"_base": True}, "io"),
], contact=F(8), notes="Reaches out over the lead leg with both palms open, takes hold of the water, then drops back onto the rear leg and wrenches both fists in; contact = clench (0.27 s).")

WATER_SHIELD = merged(B_WATER, dict(hp=(0, 0, -0.14), spine=(-1, 0, 0), chest=(-2, 0, -4)))


def _shield_keys():
    keys = []
    for k in range(8):
        th = 2 * math.pi * k / 8
        c, sn = math.cos(th), math.sin(th)
        c2, s2 = math.cos(th + math.pi / 2), math.sin(th + math.pi / 2)
        hl = Hd(p=(0.0 + 0.06 * c, 0.38, 0.06 + 0.06 * sn), f=(0.4, 1, 0.2), m=(-1, 0.3, 0.2), e=(1.0, 0.0, 0.4))
        hr = Hd(p=(0.0 - 0.06 * c2, 0.38, 0.06 + 0.06 * s2), f=(-0.4, 1, 0.2), m=(1, 0.3, 0.2), e=(-1.0, 0.0, 0.4))
        keys.append((F(6 * k), dict(hl=hl, hr=hr, hp=(0, 0, -0.14 + 0.006 * math.sin(th))), "sp"))
    return keys


clip("water_shield", 1.6, True, WATER_SHIELD, _shield_keys(),
     notes="Arms rounded in front like a ring/shield, hands slowly orbiting; low planted stance. Loops.")

# ====================================================================================================
# FIRE  (sharp, forward)  base: fire stance
# ====================================================================================================
clip("fire_jab", 0.3, False, B_FIRE, [
    (0.0, {}, "lin"),
    (F(1), dict(hp=(-0.012, -0.070, -0.175), hips=(1, 0, -8), spine=(9, 0, 4), chest=(6, 0, 12), neck=(-6, 0, -4), head=(-5, 0, -2), sl=(3, -8), sr=(2, 4), fl=Fd(pitch=-3, pv=0.13),
                hl=Hd(p=(-0.03, 0.17, -0.02), f=(0, 0.8, 0.6), m=(-1, 0, 0), e=(0.7, -0.6, -0.9))), "out"),
    (F(3), dict(hp=(0.02, 0.185, -0.190), hips=(4, 0, -32), spine=(12, 0, -12), chest=(8, 2, -18), neck=(-10, 0, 28), head=(-9, 0, 32), sl=(4, 16), sr=(0, -8),
                fl=Fd(pitch=0, pv=0.13), fr=Fd(pitch=-42, pv=0.13),
                hl=Hd(p=(0.01, 1.00, 1.27), f=(0, 1, 0), m=(-0.5, 0, -0.9), e=(0.7, -0.2, -0.8), sp="rt"),
                hr=Hd(p=(0.05, 0.14, -0.02), f=(0, 0.5, 0.9), m=(1, 0, 0), e=(-0.6, -0.4, -1.0))), "in3"),
    (F(5), dict(hp=(0.01, 0.120, -0.165), hips=(2, 0, -24), spine=(9, 0, -8), chest=(6, 0, -10), neck=(-7, 0, 18), head=(-6, 0, 22), sl=(2, 6), sr=(0, -2), fr=Fd(pitch=-28, pv=0.13),
                hl=Hd(p=(0.06, 0.40, 0.02), f=(0.1, 1, 0.3), m=(-1, 0, -0.3))), "out"),
    (F(9), dict(B_FIRE, _base=True), "io"),
], contact=F(3), notes="Lead-hand jab thrown by the whole body: the weight drops onto the rear leg with the fist at the chin, then hip, shoulder and fist shoot down one line "
   "with the rear heel driven up. contact = fist extension (0.1 s).")

B_CHARGE = merged(
    B_FIRE,
    dict(hp=(0, 0.0, -0.14), spine=(11, 0, -5), chest=(7, 0, -5), neck=(-9, 0, 11), head=(-6, 0, 14), sl=(3, 0), sr=(3, 0)),
    both(H((0.02, 0.14, -0.46), ((0, 1, 0.1), (-1, 0, 0)), (0.6, -0.5, -1))),
)
BASES["charge"] = B_CHARGE
clip("fire_charge", 0.8, True, B_CHARGE, [
    (0.0, {}, "sp"),
    (F(4), dict(hp=(0, 0.0, -0.152), spine=(12, 0, -5), hl=Hd(p=(0.03, 0.13, -0.46)), hr=Hd(p=(0.01, 0.15, -0.46)), sl=(5, 0), sr=(4, 0)), "sp"),
    (F(8), dict(hp=(0, 0.0, -0.136), spine=(10.5, 0, -5), hl=Hd(p=(0.01, 0.15, -0.45)), hr=Hd(p=(0.03, 0.13, -0.45)), sl=(3, 0), sr=(5, 0)), "sp"),
    (F(12), dict(hp=(0, 0.0, -0.152), spine=(12, 0, -5), hl=Hd(p=(0.03, 0.13, -0.46)), hr=Hd(p=(0.01, 0.15, -0.46)), sl=(5, 0), sr=(4, 0)), "sp"),
    (F(16), dict(hp=(0, 0.0, -0.136), spine=(10.5, 0, -5), hl=Hd(p=(0.01, 0.15, -0.45)), hr=Hd(p=(0.03, 0.13, -0.45)), sl=(3, 0), sr=(5, 0)), "sp"),
    (F(20), dict(hp=(0, 0.0, -0.148), spine=(11.5, 0, -5), hl=Hd(p=(0.025, 0.135, -0.46)), hr=Hd(p=(0.015, 0.145, -0.46)), sl=(4, 0), sr=(4, 0)), "sp"),
], notes="Both fists chambered at the hips, torso coiled forward, tense vibration. Loops.")

clip("fire_release", 0.4, False, B_CHARGE, [
    (0.0, {}, "lin"),
    (F(1), dict(hp=(0, -0.10, -0.205), hips=(3, 0, -17), spine=(16, 0, -6), chest=(10, 0, -4), neck=(-14, 0, 11), hl=Hd(p=(0.05, 0.00, -0.47)), hr=Hd(p=(0.05, 0.00, -0.47))), "out"),
    (F(3), dict(palms_out((0.075, 0.96, 1.20), (-0.075, 0.96, 1.20)), hp=(0.01, 0.22, -0.185), hips=(6, 0, -6), spine=(12, 0, -1), chest=(8, 0, -1), neck=(-15, 0, 4),
                head=(-10, 0, 4), sl=(2, 14), sr=(2, 14), fl=Fd(pitch=0, pv=0.13), fr=Fd(pitch=-40, pv=0.13)), "in3"),
    (F(5), dict(palms_out((0.070, 0.99, 1.22), (-0.080, 0.99, 1.22)), hp=(0.01, 0.240, -0.185)), "out"),
    (F(8), dict(hp=(0, 0.13, -0.155), hips=(3, 0, -12), spine=(9, 0, -4), chest=(6, 0, -4), neck=(-10, 0, 9), head=(-7, 0, 10), fr=Fd(pitch=-24),
                hl=Hd(p=(-0.08, 0.44, 0.00)), hr=Hd(p=(0.08, 0.44, 0.00))), "io"),
    (F(12), dict(B_FIRE, _base=True), "io"),
], contact=F(3), notes="Double palm strike from the chambered pose, the whole body behind it in one straight line from the rear heel; contact = palms land (0.1 s). Ends in fire stance.")

B_HEAT = merged(
    dict(hp=(0, 0.0, -0.15), hips=(0, 0, 0), spine=(2, 0, 0), chest=(2, 0, 0), neck=(-2, 0, 0), head=(-4, 0, 0), sl=(1, 0), sr=(1, 0)),
    both(H((0.12, 0.44, -0.04), PALM_FWD, (0.9, -0.2, -0.8))),
    dict(fl=Fd(x=0.24, y=0.06, yaw=18), fr=Fd(x=-0.24, y=0.0, yaw=-18)),
)
BASES["heat"] = B_HEAT
clip("heat_draw", 1.6, True, B_HEAT, [
    (0.0, {}, "sp"),
    (F(26), merged(dict(hp=(0, 0.0, -0.172), spine=(6, 0, 0), chest=(8, 0, 0), neck=(-5, 0, 0), head=(-6, 0, 0), sl=(6, 0), sr=(6, 0)),
                   both(H((0.0, 0.20, 0.04), ((0, 0.2, 1), (0, -1, 0.2)), (0.9, 0.0, -0.8)))), "sp"),
], notes="Rooted stance; open palms slowly pull toward the chest (extracting heat) then push out. Loops.")

B_MAGMA = merged(
    B_EARTH,
    dict(hp=(0, 0.02, -0.22), spine=(12, 0, 0), chest=(8, 0, 0), neck=(-10, 0, 0), head=(-8, 0, 0), sl=(6, 0), sr=(6, 0)),
    both(H((-0.02, 0.26, -0.14), ((0.1, 1, 0.3), (-1, 0, 0.5)), (0.9, -0.1, -0.8))),
)
BASES["magma"] = B_MAGMA


def _magma_keys():
    keys = []
    for k in range(6):
        sg = 1 if k % 2 == 0 else -1
        keys.append((F(4 * k), dict(hp=(0.004 * sg, 0.02, -0.22 + 0.007 * sg), chest=(8 + 1.0 * sg, 0, 0), sl=(6 + sg, 0), sr=(6 - sg, 0),
                                    hl=Hd(p=(-0.02 + 0.007 * sg, 0.26, -0.14 + 0.009 * sg)), hr=Hd(p=(0.02 - 0.007 * sg, 0.26, -0.14 - 0.009 * sg))), "sp"))
    return keys


clip("magma_hold", 0.8, True, B_MAGMA, _magma_keys(),
     notes="Cupped hands around a glowing mass (centre ~ (0, 0.26 fwd, 1.0 m)), hunched, intense fast tremble. Loops.")

clip("pour", 0.5, False, B_MAGMA, [
    (0.0, {}, "lin"),
    (F(3), dict(hp=(0, 0.0, -0.17), hips=(0, 0, -6), spine=(4, 0, 0), chest=(2, 0, 0), neck=(-4, 0, 0),
                hl=Hd(p=(-0.02, 0.30, 0.08)), hr=Hd(p=(0.02, 0.30, 0.08))), "out"),
    (F(8), dict(hp=(0, 0.18, -0.40), hips=(14, 0, -10), spine=(22, 0, 0), chest=(18, 0, -2), neck=(-28, 0, 8), head=(-14, 0, 8), sl=(0, 10), sr=(0, 10),
                hl=Hd(p=(0.16, 0.60, 0.42), f=(0, 1, 0), m=(0, 0, -1), e=(0.9, -0.2, -0.3), sp="rt"),
                hr=Hd(p=(-0.16, 0.60, 0.42), f=(0, 1, 0), m=(0, 0, -1), e=(-0.9, -0.2, -0.3), sp="rt")), "in3"),
    (F(11), dict(hp=(0, 0.24, -0.40), hl=Hd(p=(0.16, 0.80, 0.36), sp="rt"), hr=Hd(p=(-0.16, 0.80, 0.36), sp="rt")), "out"),
    (F(15), {"_base": True}, "io"),
], contact=F(8), notes="Raise, then push the mass down and sweep it forward along the ground; contact = mass hits the floor (0.27 s). Feet stay planted in the wide stance; starts/ends in the magma_hold stance.")

B_LIGHT = merged(
    B_FIRE,
    dict(hp=(0, 0.0, -0.09), spine=(4, 0, -5), chest=(0, 0, -5), neck=(-2, 0, 11), head=(-6, 0, 14), sl=(8, 0), sr=(8, 0)),
)


def _lightning_keys():
    keys = []
    n = 12
    r, cz = 0.25, 0.10
    for k in range(n):
        th = 2 * math.pi * k / n
        def hand(phi, side):
            cph, sph = math.cos(phi), math.sin(phi)
            wx = r * cph                         # world-x relative to the body centre line (left +)
            pz = cz + r * sph
            tan = (-sph, 0.35, cph)               # fingers follow the circle tangent
            inn = (-cph, 0.0, -sph)              # palm faces the circle centre
            if side == "L":
                return Hd(p=(wx - 0.175, 0.32, pz), f=tan, m=inn, e=(0.8, 0.0, -0.6))
            return Hd(p=(wx + 0.175, 0.32, pz), f=tan, m=inn, e=(-0.8, 0.0, -0.6))
        keys.append((F(3 * k), dict(hl=hand(th, "L"), hr=hand(th + math.pi, "R"),
                                    hp=(0.0, 0.0, -0.09 + 0.01 * math.sin(th * 2)), head=(-8, 0, 14)), "sp"))
    return keys


clip("lightning_charge", 1.2, True, B_LIGHT, _lightning_keys(),
     notes="Both arms trace a vertical ring (r=0.25 m) in front of the chest with extended fingers; hands half a turn apart. Loops.")

clip("lightning_release", 0.35, False, B_LIGHT, [
    (0.0, {}, "lin"),
    (F(1), dict(hp=(-0.02, -0.07, -0.115), hips=(0, 0, -26), spine=(3, 0, -12), chest=(-2, 0, -10), neck=(0, 0, 22), head=(-4, 0, 26),
                hr=Hd(p=(0.02, 0.10, 0.14), f=(0, 1, 0.3), m=(1, 0, 0), e=(-0.5, -1.0, 0.1)),
                hl=Hd(p=(-0.06, 0.34, 0.02), f=(0, 1, 0.2), m=(-1, 0, 0))), "out"),
    (F(2), dict(hp=(0.02, 0.19, -0.165), hips=(3, 0, 16), spine=(9, 0, 8), chest=(6, 0, 12), neck=(-8, 0, -18), head=(-8, 0, -18), sr=(0, 14), sl=(0, -8),
                fl=Fd(pitch=0, pv=0.13), fr=Fd(pitch=-38, pv=0.13),
                hr=Hd(p=(0.16, 0.57, 0.05), f=(0, 1, 0.0), m=(1, 0, 0), e=(-0.4, -0.8, -0.5)),
                hl=Hd(p=(0.10, -0.02, -0.40), f=(0, 1, -0.2), m=(-1, 0, 0), e=(0.4, -1, -0.4))), "in3"),
    (F(4), dict(hp=(0.02, 0.20, -0.165), hr=Hd(p=(0.16, 0.575, 0.06))), "out"),
    (F(7), dict(hp=(0.01, 0.12, -0.14), hips=(2, 0, 6), spine=(6, 0, 2), chest=(3, 0, 4), neck=(-5, 0, -6), head=(-7, 0, -4), fr=Fd(pitch=-24), hr=Hd(p=(0.13, 0.47, 0.04))), "io"),
    (F(11), dict(B_LIGHT, _base=True), "io"),
], contact=F(2), notes="Right-hand two-finger thrust: the ring collapses behind the ear, the other fist is pulled to the hip as the arm shoots out; contact = fingertips land (0.07 s).")

# ====================================================================================================
# AIR  (light, pivoting)  base: air stance
# ====================================================================================================
clip("air_push", 0.35, False, B_AIR, [
    (0.0, {}, "lin"),
    (F(2), dict(hp=(-0.03, -0.09, -0.075), hips=(2, -3, 20), spine=(-2, -2, 12), chest=(-3, -3, 16), neck=(0, 2, -18), head=(0, 2, -18), sl=(4, -6), sr=(4, 0),
                fl=Fd(pitch=-20, pv=0.13),
                hl=Hd(p=(0.10, 0.12, -0.04), f=(0.5, 0.5, 0.7), m=(-0.2, 1, -0.3), e=(0.8, -0.8, -0.4)), hr=Hd(p=(0.06, 0.22, -0.10), f=(0, 0.5, 1), m=(0.4, 1, 0))), "out"),
    (F(4), dict(hp=(0.03, 0.13, -0.030), hips=(3, 2, -18), spine=(4, 0, -5), chest=(5, 2, -7), neck=(-6, -1, 13), head=(-5, -2, 15), sl=(2, 13), sr=(2, 13),
                fl=Fd(pitch=-16, pv=0.13), fr=Fd(pitch=-40, pv=0.13), **palms_out((0.085, 0.86, 1.37), (-0.055, 0.70, 1.24))), "in3"),
    (F(6), dict(palms_out((0.100, 0.88, 1.40), (-0.085, 0.72, 1.27)), hp=(0.035, 0.15, -0.018), hips=(3, 2, -22)), "out"),
    (F(8), dict(hp=(0.02, 0.07, -0.028), hips=(1, 0, -20), spine=(0, 0, -5), chest=(0, 0, -6), neck=(-1, 0, 13), head=(-2, 0, 16), sl=(4, 4), sr=(4, 2), fr=Fd(pitch=-26, pv=0.13),
                hl=Hd(p=(-0.02, 0.48, 0.06)), hr=Hd(p=(0.06, 0.36, -0.08))), "io"),
    (F(11), dict(B_AIR, _base=True), "io"),
], contact=F(4), notes="A turn that becomes a push: the hips wind away on the ball of the rear foot, spin back and carry both open palms out, rising onto the toes; contact = palms release (0.13 s).")


def _gust():
    """Big readable push: coil the torso ~105 deg to the left (hips 30, spine/chest 75; feet stay planted on the balls
    of the feet), unwind through the front into a two-palm drive, settle back to the air stance.  Total body yaw
    change is 105 -> -10 degrees (never more than ~30 deg per frame)."""
    coil = dict(
        hp=(-0.02, -0.10, -0.150), hips=(3, -3, 30), spine=(4, -3, 35), chest=(1, -4, 40), neck=(0, 2, -40), head=(-2, 2, -35),
        sl=(2, -4), sr=(2, 6),
        hl=Hd(p=(0.42, -0.16, 0.08), f=(1, -0.2, 0.2), m=(0, 0, -1), e=(0.4, -1, -0.3)),
        hr=Hd(p=(0.12, 0.20, 0.0), f=(0, 1, 0.5), m=(1, 0, 0.2), e=(-0.6, -0.5, -0.8)),
    )
    drive = dict(
        hp=(0.02, 0.19, -0.075), hips=(4, 0, -14), spine=(7, 0, -6), chest=(7, 0, -8), neck=(-8, 0, 13), head=(-7, 0, 14), sl=(2, 14), sr=(2, 14),
        fl=Fd(pitch=-8, pv=0.13), fr=Fd(pitch=-44, pv=0.13), **palms_out((0.12, 0.89, 1.31), (-0.11, 0.82, 1.29)),
    )
    return [
        (0.0, {}, "lin"),
        (F(2), dict(hp=(0, 0, -0.05), hips=(0, 0, 8), chest=(0, 0, 8), neck=(0, 0, -8), head=(0, 0, -6),
                    hl=Hd(p=(0.16, 0.12, -0.04)), hr=Hd(p=(0.0, 0.14, -0.02))), "out"),
        (F(7), coil, "io"),
        (F(11), drive, "in3"),
        (F(14), dict(hp=(0.02, 0.20, -0.050), hips=(4, 0, -16), chest=(5, 0, -8), **palms_out((0.17, 0.90, 1.37), (-0.16, 0.83, 1.35))), "out"),
        (F(18), dict(B_AIR, _base=True), "io"),
    ]


clip("air_gust", 0.6, False, B_AIR, _gust(), contact=F(11),
     notes="Big push: coil the torso ~105 deg to the left (hips 30 + spine/chest 75, feet planted), unwind through the front "
           "into a two-palm drive; contact = palms drive forward (0.37 s). Total yaw change 105 to -10 deg, ends in air stance.")


# ====================================================================================================
# PRESENTATION  (nothing in the simulation depends on these; FighterView plays them when asked and falls back to the stance)
# ====================================================================================================
B_PROUD = merged(
    dict(hp=(0.012, 0.0, -0.020), hips=(-2, 2, -6), spine=(-2, -2, -2), chest=(-5, -1, -2), neck=(2, 0, 4), head=(1, 1, 4), sl=(-1, -5), sr=(-1, -5)),
    dict(hl=Hd(p=(0.08, 0.02, -0.52), f=(0.05, 0.3, -1.0), m=(-1, 0, 0.0), e=(0.8, -0.8, -0.6)),
         hr=Hd(p=(-0.08, 0.02, -0.52), f=(-0.05, 0.3, -1.0), m=(1, 0, 0.0), e=(-0.8, -0.8, -0.6))),
    dict(fl=Fd(x=0.15, y=0.07, yaw=16), fr=Fd(x=-0.14, y=-0.06, yaw=-20)),
)
BASES["proud"] = B_PROUD
H_WRIST_L = Hd(p=(-0.13, 0.27, -0.24), f=(-0.8, 0.8, 0.5), m=(-0.5, -0.2, -1), e=(0.9, -0.2, -0.8))
H_WRIST_R = Hd(p=(0.06, 0.25, -0.22), f=(0.9, 0.5, 0.0), m=(0.2, -0.2, -1), e=(-0.9, -0.3, -0.6))
clip("victory", 2.4, False, B_IDLE, [
    (0.0, {}, "lin"),
    (0.35, dict(hp=(0.0, 0.0, -0.075), chest=(6, 0, -3), sl=(2, 0), sr=(2, 0), neck=(-2, 0, 6), head=(4, 0, 6)), "io"),
    (0.80, merged(B_PROUD, dict(hp=(0.012, 0.0, -0.012), chest=(-7, -1, -2), sl=(4, -4), sr=(4, -4), neck=(1, 0, 4), head=(-3, 1, 4), hl=H_WRIST_L, hr=H_WRIST_R)), "io"),
    (1.10, dict(hl=Hd(p=(-0.15, 0.27, -0.23)), hr=Hd(p=(0.02, 0.25, -0.25), f=(0.9, 0.5, -0.3)), head=(3, 1, 4), chest=(-4, -1, -2)), "io"),
    (1.35, dict(hl=Hd(p=(-0.12, 0.28, -0.25)), hr=Hd(p=(0.07, 0.26, -0.21), f=(0.9, 0.5, 0.2)), head=(2, 1, 4), sl=(0, -4), sr=(0, -4)), "io"),
    (1.80, merged(B_PROUD, dict(chest=(-7, -1, -2), sl=(3, -6), sr=(3, -6), head=(-3, 1, 4))), "io"),
    (2.10, merged(B_PROUD, dict(hp=(0.016, 0.0, -0.024))), "io"),
    (2.40, dict(B_PROUD), "io"),
], notes="Win: lets the breath go, tightens a wrist wrap, squares up and lifts the chin. The game turns the fighter to the camera. Ends in the pose victory_hold loops.")
clip("victory_hold", 3.0, True, B_PROUD, [
    (0.0, {}, "sp"),
    (0.9, dict(hp=(0.018, 0.0, -0.016), chest=(-7.5, -1.5, -2), sl=(2.5, -5), sr=(2.5, -5), head=(0, 1.5, 3)), "sp"),
    (1.8, dict(hp=(0.006, 0.0, -0.024), chest=(-4, -0.5, -2), sl=(-2, -5), sr=(-2, -5), head=(2, 0.5, 5)), "sp"),
], notes="Stands at ease, chest open, breathing. Loops.")

B_SPENT = merged(
    dict(hp=(0.0, -0.16, -0.455), hips=(14, 0, -8), spine=(18, 0, -2), chest=(14, 0, 0), neck=(14, 0, 4), head=(14, 0, 4), sl=(4, 6), sr=(-4, 6)),
    dict(hl=Hd(p=(0.06, 0.32, 0.565), f=(-0.3, 0.8, -0.5), m=(0, 0, -1), e=(1.0, -0.4, -0.2), sp="rt"),
         hr=Hd(p=(-0.24, 0.20, 0.10), f=(-0.1, 0.9, -0.4), m=(0.2, 0, -1), e=(-0.8, -0.8, 0.2), sp="rt")),
    dict(fl=Fd(x=0.15, y=0.20, yaw=8), fr=Fd(x=-0.15, y=-0.44, lift=0.0, yaw=-8, pitch=-58, pv=0.135, kup=-0.6)),
)
BASES["spent"] = B_SPENT
clip("defeat", 1.2, False, B_IDLE, [
    (0.0, {}, "lin"),
    (0.25, dict(hp=(0.03, -0.03, -0.12), hips=(4, 4, -6), spine=(10, 3, -2), chest=(10, 2, 0), neck=(4, -2, 4), head=(8, -2, 4), fr=Fd(y=-0.14, pitch=-10, pv=0.0, lift=0.02),
                hl=Hd(p=(0.04, 0.22, -0.46), f=(0, 0.5, -1), m=(-1, 0, 0)), hr=Hd(p=(-0.06, 0.12, -0.50), f=(0, 0.4, -1), m=(1, 0, 0))), "io"),
    (0.60, merged(B_SPENT, dict(hp=(0.0, -0.15, -0.468), chest=(20, 0, 0), neck=(18, 0, 4), head=(18, 0, 4))), "in"),
    (0.80, merged(B_SPENT, dict(hp=(0.0, -0.16, -0.447), chest=(12, 0, 0))), "out"),
    (1.20, dict(B_SPENT), "io"),
], notes="Beaten: the legs give, down on one knee with a forearm on the other and one hand on the ground, head hanging. Ends in the pose defeat_hold loops.")
clip("defeat_hold", 2.0, True, B_SPENT, [
    (0.0, {}, "sp"),
    (0.7, dict(hp=(0.0, -0.155, -0.444), spine=(14, 0, -2), chest=(8, 0, 0), neck=(12, 0, 4), head=(8, 0, 4), sl=(9, 6), sr=(1, 6)), "sp"),
    (1.3, dict(hp=(0.0, -0.160, -0.459), spine=(19, 0, -2), chest=(16, 0, 0), neck=(15, 0, 4), head=(16, 0, 4), sl=(1, 6), sr=(-6, 6)), "sp"),
], notes="On one knee, getting the breath back. Loops.")

# One short flourish per rival for the introduction. Each starts and ends in the stance the rival fights from.
clip("entrance_mason", 1.8, False, B_EARTH, [
    (0.0, {}, "lin"),
    (0.40, merged(dict(hp=(-0.10, 0.0, -0.19), hips=(0, -5, -4), spine=(4, 4, -2), chest=(3, 4, -2), fl=Fd(x=0.36, y=0.05, lift=0.22, pitch=-6, pv=0.0)),
                  both(H((0.14, 0.12, -0.44), FIST_FWD, (0.8, -0.8, -0.6)))), "io"),
    (0.53, dict(hp=(0.03, 0.02, -0.30), hips=(3, 2, -4), spine=(7, 0, -2), chest=(7, 0, -2), fl=Fd(lift=0.0, pitch=0)), "in3"),
    (0.80, dict(hp=(0.0, 0.0, -0.26), spine=(3, 0, -2), chest=(3, 0, -2)), "out"),
    (1.10, merged(dict(hp=(0.0, 0.0, -0.20), spine=(-2, 0, 0), chest=(-6, 0, 0), sl=(8, -10), sr=(8, -10), neck=(-2, 0, 2), head=(-4, 0, 2)),
                  both(H((0.30, 0.16, -0.06), ((-0.4, 0.6, 0.8), (-1, 0, 0)), (1.0, -0.3, -0.3)))), "io"),
    (1.27, merged(dict(hp=(0.0, 0.02, -0.25), spine=(5, 0, 0), chest=(6, 0, 0), sl=(0, 10), sr=(0, 10)),
                  dict(hl=Hd(p=(-0.13, 0.36, -0.12), f=(-1, 0.4, 0.2), m=(-0.2, -1, 0), e=(1.0, 0, -0.3)), hr=Hd(p=(0.10, 0.34, -0.13), f=(0.9, 0.5, 0.3), m=(0.4, -0.6, 0), e=(-1.0, 0, -0.3)))), "in3"),
    (1.48, dict(hp=(0.0, 0.02, -0.255)), "out"),
    (1.80, {"_base": True}, "io"),
], contact=0.53, notes="Mason: stamps his ground, opens the shoulders and drives fist into palm.")
clip("entrance_tide", 2.0, False, B_WATER, [
    (0.0, {}, "sp"),
    (0.40, dict(hp=(-0.10, -0.08, -0.19), hips=(3, -5, -32), spine=(3, -5, -8), chest=(2, -7, -10), neck=(0, 3, 18), head=(0, 4, 24),
                hl=Hd(p=(-0.10, 0.34, -0.30), f=(-0.6, 1, -0.2), m=(0, 0, -1), e=(0.9, -0.2, -0.4)),
                hr=Hd(p=(-0.34, -0.06, 0.12), f=(-0.8, 0, 0.6), m=(0, 0.3, -1), e=(-0.4, -1, 0))), "sp"),
    (0.80, dict(hp=(0.04, 0.02, -0.25), hips=(5, 2, -12), spine=(7, 3, -2), chest=(5, 5, 0), neck=(-6, -2, 8), head=(-5, -2, 12),
                hl=Hd(p=(0.30, 0.20, -0.20), f=(0.8, 0.7, 0.1), m=(0, 0, -1)),
                hr=Hd(p=(-0.22, 0.34, -0.20), f=(-0.2, 1, 0), m=(0, 0, -1), e=(-0.8, -0.4, -0.5))), "sp"),
    (1.20, dict(hp=(0.10, 0.06, -0.15), hips=(0, 6, -6), spine=(-2, 5, 0), chest=(-5, 7, 2), neck=(0, -4, 4), head=(-2, -5, 10), sl=(8, -4), sr=(4, 6), fr=Fd(pitch=-18, pv=0.13),
                hl=Hd(p=(0.32, 0.08, 0.26), f=(0.7, 0.2, 0.9), m=(0, 0.4, -1), e=(0.4, -1, -0.2)),
                hr=Hd(p=(0.10, 0.46, 0.02), f=(0.2, 1, 0.3), m=(0, 0, -1))), "sp"),
    (1.60, dict(hp=(0.0, 0.02, -0.14), hips=(0, 0, -18), spine=(1, 0, -5), chest=(1, 0, -5), neck=(-1, 0, 10), head=(-2, 0, 17), sl=(1, 0), sr=(1, 0), fr=Fd(pitch=0),
                hl=Hd(p=(0.10, 0.34, 0.08), f=(0.1, 1, 0.3), m=(-0.3, 0, -1)), hr=Hd(p=(0.06, 0.24, -0.20), f=(0.0, 1, -0.2), m=(0.3, 0, -1))), "sp"),
    (2.00, {"_base": True}, "sp"),
], notes="Tide: one long unbroken figure of eight that rolls from hip to hip and pours down into her stance.")
clip("entrance_ember", 1.5, False, B_FIRE, [
    (0.0, {}, "lin"),
    (0.17, dict(hp=(-0.02, -0.08, -0.17), hips=(0, 0, -30), chest=(4, 0, -14), neck=(-5, 0, 22), head=(-4, 0, 24), hr=Hd(p=(0.04, 0.06, -0.06)), hl=Hd(p=(-0.02, 0.34, 0.02))), "out"),
    (0.30, dict(hp=(0.02, 0.16, -0.17), hips=(3, 0, 14), spine=(9, 0, 6), chest=(7, 0, 12), neck=(-8, 0, -14), head=(-7, 0, -16), sr=(0, 14), fl=Fd(pitch=0, pv=0.13), fr=Fd(pitch=-36, pv=0.13),
                hr=Hd(p=(0.12, 0.56, 0.02), f=(0, 1, 0), m=(0.4, 0, -1), e=(-0.6, -0.4, -0.8)), hl=Hd(p=(-0.02, 0.14, -0.02), f=(0, 0.6, 0.8), m=(-1, 0, 0))), "in3"),
    (0.43, dict(hp=(0.0, 0.06, -0.16), hips=(1, 0, -6), chest=(5, 0, 0), neck=(-6, 0, 2), head=(-5, 0, 4), hr=Hd(p=(0.04, 0.22, 0.0), f=(0, 0.6, 0.8), m=(1, 0, 0))), "io"),
    (0.57, dict(hp=(0.02, 0.19, -0.18), hips=(3, 0, -32), spine=(10, 0, -10), chest=(8, 0, -16), neck=(-9, 0, 26), head=(-8, 0, 30), sr=(0, -4), sl=(2, 14), fr=Fd(pitch=-42, pv=0.13),
                hl=Hd(p=(-0.10, 0.56, 0.04), f=(0, 1, 0), m=(-0.4, 0, -1), e=(0.6, -0.4, -0.8))), "in3"),
    (0.67, dict(), "lin"),
    (0.90, dict(B_FIRE, _base=True, hp=(0, -0.02, -0.10), chest=(-2, 0, -5), sl=(6, -4), sr=(6, -4), head=(-8, 0, 14), fr=Fd(pitch=-13, pv=0.13)), "io"),
    (1.10, dict(hp=(0, 0.03, -0.165), spine=(10, 0, -5), chest=(8, 0, -5), neck=(-9, 0, 11), head=(-6, 0, 14), sl=(-2, 6), sr=(-2, 6)), "in3"),
    (1.50, dict(B_FIRE, _base=True), "io"),
], contact=0.30, notes="Ember: right, left, back into the guard with a snap of the shoulders; cannot wait.")
clip("entrance_vane", 1.8, False, B_AIR, [
    (0.0, {}, "lin"),
    (0.27, dict(hp=(-0.03, -0.05, -0.10), hips=(2, -2, 26), spine=(0, -2, 16), chest=(-1, -3, 20), neck=(0, 2, -22), head=(0, 2, -28), fl=Fd(pitch=-22, pv=0.13),
                hl=Hd(p=(0.40, -0.04, 0.02), f=(1, 0, 0.2), m=(0, 0, -1), e=(0.4, -1, -0.2)), hr=Hd(p=(0.10, 0.24, -0.06), f=(0.5, 0.8, 0.4), m=(0.8, 0, -0.3))), "io"),
    (0.60, dict(hp=(0.02, 0.06, 0.015), hips=(0, 3, -36), spine=(-3, 2, -14), chest=(-6, 3, -18), neck=(0, -2, 28), head=(-2, -3, 34), sl=(10, 0), sr=(10, 0),
                fl=Fd(pitch=-34, pv=0.13), fr=Fd(x=-0.12, y=-0.02, lift=0.24, pitch=-30, pv=0.0, yaw=-24),
                hl=Hd(p=(0.30, 0.30, 0.20), f=(0.7, 0.7, 0.5), m=(0, 0.4, -1), e=(0.6, -0.8, -0.3)), hr=Hd(p=(-0.42, 0.02, 0.10), f=(-1, 0.1, 0.4), m=(0, 0.3, -1), e=(-0.4, -1, -0.2))), "io"),
    (0.95, dict(hp=(0.02, 0.05, 0.010), hips=(0, 2, -30), hl=Hd(p=(0.22, 0.38, 0.14)), hr=Hd(p=(-0.40, 0.06, 0.02))), "io"),
    (1.27, dict(hp=(0.0, -0.01, -0.10), hips=(2, 0, -18), spine=(1, 0, -4), chest=(1, 0, -4), neck=(-2, 0, 11), head=(-3, 0, 14), sl=(0, 0), sr=(0, 0), fl=Fd(pitch=-11, pv=0.13),
                fr=Fd(x=-0.13, y=-0.13, lift=0.0, yaw=-30, pitch=-13, pv=0.13),
                hl=Hd(p=(0.04, 0.40, -0.06), f=(0.1, 0.55, 1), m=(-0.35, 1, 0.0)), hr=Hd(p=(-0.04, 0.22, -0.24), f=(0.1, 0.6, 1), m=(0.6, 1, 0.0), e=(-0.6, -0.5, -1.0))), "in"),
    (1.80, {"_base": True}, "io"),
], notes="Vane: winds up, turns onto one foot with the arms out like a weathercock finding the wind, and lets himself down again.")
clip("entrance_warden", 2.0, False, B_WATER, [
    (0.0, {}, "lin"),
    (0.40, dict(hp=(0.0, -0.04, -0.06), hips=(0, 0, -16), spine=(-2, 0, -4), chest=(-5, 0, -4), neck=(2, 0, 8), head=(3, 0, 12), sl=(6, -8), sr=(6, -8),
                hl=Hd(p=(0.18, 0.04, -0.46), f=(0.3, 0.6, -0.9), m=(-0.4, 1, 0), e=(0.8, -0.8, -0.3)), hr=Hd(p=(-0.18, 0.02, -0.46), f=(-0.3, 0.6, -0.9), m=(0.4, 1, 0), e=(-0.8, -0.8, -0.3))), "io"),
    (0.95, dict(hp=(0.0, 0.0, -0.075), chest=(-9, 0, -4), sl=(12, -4), sr=(12, -4), neck=(-2, 0, 8), head=(-6, 0, 12),
                hl=Hd(p=(0.34, 0.14, 0.18), f=(0.4, 0.3, 1), m=(-0.6, 0.6, 0.3), e=(0.8, -0.8, -0.4)), hr=Hd(p=(-0.34, 0.12, 0.18), f=(-0.4, 0.3, 1), m=(0.6, 0.6, 0.3), e=(-0.8, -0.8, -0.4))), "io"),
    (1.20, dict(hp=(0.0, 0.0, -0.070), hl=Hd(p=(0.32, 0.16, 0.22)), hr=Hd(p=(-0.32, 0.14, 0.22))), "io"),
    (1.40, dict(hp=(0.0, 0.05, -0.22), hips=(5, 0, -18), spine=(9, 0, -5), chest=(8, 0, -5), neck=(-9, 0, 10), head=(-8, 0, 16), sl=(-2, 8), sr=(-2, 8),
                hl=Hd(p=(-0.06, 0.40, -0.26), f=(-0.1, 1, 0.1), m=(0, 0, -1), e=(1.0, -0.2, -0.3)), hr=Hd(p=(0.08, 0.36, -0.30), f=(0.1, 1, 0.1), m=(0, 0, -1), e=(-1.0, -0.2, -0.3))), "in3"),
    (1.62, dict(hp=(0.0, 0.05, -0.225)), "out"),
    (2.00, {"_base": True}, "io"),
], contact=1.40, notes="Warden: gathers both open hands slowly to the sky, then presses it all down in one stroke.")

import clips_strikes  # noqa: E402,F401  (registers itself in CLIPS: the second and third strikes of the quick chains)
import clips_victory  # noqa: E402,F401  (one win per outfit)
import clips_guards  # noqa: E402,F401  (one guard per rival)
import clips_flow  # noqa: E402,F401  (strike on the run, rides, small acts)
import clips_ways  # noqa: E402,F401  (how each element walks at fighting distance)
import clips_moves  # noqa: E402,F401  (setting off, stopping, turning)
import clips_rest  # noqa: E402,F401  (standing without a guard)
import clips_great  # noqa: E402,F401  (the great forms of the open land)
