"""Finger poses.  A grip is (index+middle curl, ring+pinky curl, thumb curl, thumb opposition, spread); 0 = straight, 1 = fist.
Every clip has its own grip track (GRIPS), blended per frame and added to the solved body pose."""
import math

from mathutils import Matrix, Quaternion, Vector

from fighter_skeleton import SIDES, _palm, hand_frame, hand_pts

DEG = math.pi / 180.0

RELAX = (0.30, 0.40, 0.25, 0.25, 0.0)
SOFT = (0.16, 0.26, 0.12, 0.10, 0.3)
HANG = (0.20, 0.27, 0.16, 0.18, 0.15)
FIST = (1.0, 1.0, 1.0, 1.0, 0.0)
LOOSE_FIST = (0.72, 0.80, 0.70, 0.80, 0.0)
OPEN = (0.03, 0.05, 0.03, -0.25, 1.0)
BLADE = (0.05, 0.08, 0.30, 0.35, 0.0)
CUP = (0.40, 0.46, 0.30, 0.15, 0.6)
CLAW = (0.52, 0.60, 0.40, 0.05, 0.8)
SPLAY = (0.12, 0.20, 0.05, -0.35, 1.2)
BOLT = (0.03, 0.98, 1.0, 1.0, 0.0)

# clip -> grip for both hands, or [(frame, left, right), ...]; frames are eased with a smoothstep
GRIPS = {
    "idle": [(0, RELAX, RELAX), (30, (0.26, 0.35, 0.22, 0.25, 0.0), (0.34, 0.45, 0.25, 0.25, 0.0))],
    "rest": [(0, HANG, HANG), (60, SOFT, HANG), (120, HANG, SOFT)], "rest_mason": [(0, HANG, SOFT)], "rest_warden": [(0, SOFT, LOOSE_FIST)],
    "bow": [(0, HANG, HANG), (10, BLADE, BLADE), (52, BLADE, BLADE), (60, HANG, HANG)],
    "stance_earth": [(0, LOOSE_FIST, LOOSE_FIST), (30, FIST, FIST)],
    "stance_water": [(0, SOFT, BLADE), (36, BLADE, SOFT)],
    "stance_fire": FIST,
    "stance_air": [(0, OPEN, OPEN), (30, SOFT, SOFT)],
    "walk": RELAX,
    "run": LOOSE_FIST,
    "strafe_l": [(0, BLADE, LOOSE_FIST)], "strafe_r": [(0, BLADE, LOOSE_FIST)], "walk_back": [(0, BLADE, LOOSE_FIST)],
    "evade_l": [(0, RELAX, RELAX), (4, LOOSE_FIST, LOOSE_FIST), (14, RELAX, RELAX)],
    "evade_r": [(0, RELAX, RELAX), (4, LOOSE_FIST, LOOSE_FIST), (14, RELAX, RELAX)],
    "evade_back": [(0, RELAX, RELAX), (4, SPLAY, SPLAY), (14, RELAX, RELAX)],
    "evade_fwd": [(0, RELAX, RELAX), (4, LOOSE_FIST, LOOSE_FIST), (14, RELAX, RELAX)],
    "jump": [(0, RELAX, RELAX), (3, LOOSE_FIST, LOOSE_FIST), (6, SPLAY, SPLAY)],
    "fall": SPLAY,
    "land": [(0, SPLAY, SPLAY), (4, CLAW, CLAW), (9, RELAX, RELAX)],
    "glide": [(0, OPEN, SPLAY), (24, SPLAY, OPEN)],
    "air_dash": [(0, OPEN, OPEN), (2, BLADE, SOFT), (5, OPEN, OPEN)], "air_dash_l": [(0, OPEN, OPEN), (2, BLADE, SOFT), (5, OPEN, OPEN)],
    "air_dash_r": [(0, OPEN, OPEN), (2, SOFT, BLADE), (5, OPEN, OPEN)], "air_dash_back": [(0, OPEN, OPEN), (2, OPEN, BLADE), (5, OPEN, OPEN)],
    "guard": FIST,
    "deflect": [(0, FIST, FIST), (2, BLADE, FIST), (6, BLADE, FIST), (11, FIST, FIST)],
    "earth_wall": [(0, LOOSE_FIST, LOOSE_FIST), (3, CLAW, CLAW), (6, CLAW, CLAW), (10, OPEN, OPEN), (12, LOOSE_FIST, LOOSE_FIST)],
    "hit_front": [(0, RELAX, RELAX), (2, FIST, FIST), (7, LOOSE_FIST, LOOSE_FIST), (11, RELAX, RELAX)],
    "hit_back": [(0, RELAX, RELAX), (2, FIST, FIST), (7, LOOSE_FIST, LOOSE_FIST), (11, RELAX, RELAX)],
    "hit_heavy": [(0, RELAX, RELAX), (3, FIST, FIST), (8, FIST, LOOSE_FIST), (12, CLAW, CLAW), (18, RELAX, RELAX)],
    "knockdown": [(0, RELAX, RELAX), (3, SPLAY, SPLAY), (15, SPLAY, SPLAY), (21, RELAX, RELAX)],
    "getup": [(0, RELAX, RELAX), (6, OPEN, OPEN), (14, CLAW, CLAW), (24, RELAX, RELAX)],
    "knockdown_fwd": [(0, RELAX, RELAX), (3, SPLAY, SPLAY), (15, OPEN, OPEN), (21, RELAX, RELAX)],
    "getup_fwd": [(0, RELAX, RELAX), (3, OPEN, OPEN), (13, OPEN, OPEN), (17, CLAW, CLAW), (24, RELAX, RELAX)],
    "victory": [(0, RELAX, RELAX), (20, SOFT, CLAW), (34, SOFT, FIST), (42, SOFT, CLAW), (56, LOOSE_FIST, LOOSE_FIST)],
    "victory_hold": LOOSE_FIST,
    "defeat": [(0, RELAX, RELAX), (16, SOFT, OPEN), (36, RELAX, OPEN)],
    "defeat_hold": [(0, RELAX, OPEN)],
    "entrance_mason": [(0, BLADE, BLADE), (8, FIST, FIST), (26, FIST, OPEN), (44, FIST, CUP), (54, BLADE, BLADE)],
    "entrance_tide": [(0, SOFT, BLADE), (20, BLADE, SOFT), (40, SOFT, BLADE), (60, SOFT, BLADE)],
    "entrance_ember": FIST,
    "entrance_vane": [(0, OPEN, OPEN), (18, SPLAY, SPLAY), (54, OPEN, OPEN)],
    "entrance_warden": [(0, SOFT, BLADE), (20, SPLAY, SPLAY), (40, BLADE, BLADE), (60, SOFT, BLADE)],
    "stagger": [(0, RELAX, RELAX), (3, FIST, LOOSE_FIST), (6, LOOSE_FIST, SPLAY), (15, RELAX, RELAX)],
    "earth_lift": [(0, LOOSE_FIST, LOOSE_FIST), (2, SPLAY, SPLAY), (6, CLAW, CLAW), (12, LOOSE_FIST, LOOSE_FIST)],
    "earth_throw": [(0, LOOSE_FIST, LOOSE_FIST), (3, BLADE, FIST), (8, BLADE, FIST), (14, LOOSE_FIST, LOOSE_FIST)],
    "earth_heavy": [(0, LOOSE_FIST, LOOSE_FIST), (5, CUP, CUP), (12, CLAW, CLAW), (14, OPEN, OPEN), (18, OPEN, OPEN), (24, LOOSE_FIST, LOOSE_FIST)],
    "earth_hold": [(0, CUP, CUP), (18, CLAW, CLAW)],
    "water_draw": [(0, SOFT, BLADE), (5, CUP, CUP), (11, BLADE, BLADE), (15, SOFT, BLADE)],
    "water_hold": [(0, CUP, SOFT), (24, SOFT, CUP)],
    "water_whip": [(0, SOFT, BLADE), (4, BLADE, CUP), (7, BLADE, BLADE), (10, SOFT, SPLAY), (15, SOFT, BLADE)],
    "water_freeze": [(0, SOFT, BLADE), (3, SPLAY, SPLAY), (6, CLAW, CLAW), (8, FIST, FIST), (10, FIST, FIST), (12, SOFT, BLADE)],
    "water_shield": [(0, BLADE, SOFT), (24, SOFT, BLADE)],
    "fire_jab": FIST,
    "fire_charge": FIST,
    "fire_release": [(0, FIST, FIST), (2, CLAW, CLAW), (3, OPEN, OPEN), (8, OPEN, OPEN), (12, FIST, FIST)],
    "heat_draw": [(0, OPEN, OPEN), (26, CLAW, CLAW)],
    "magma_hold": CLAW,
    "pour": [(0, CLAW, CLAW), (5, CLAW, CLAW), (8, OPEN, OPEN), (12, OPEN, OPEN), (15, CLAW, CLAW)],
    "lightning_charge": BOLT,
    "lightning_release": [(0, BOLT, BOLT), (2, FIST, BOLT), (8, FIST, BOLT), (11, BOLT, BOLT)],
    "air_push": [(0, OPEN, OPEN), (2, CUP, CUP), (4, OPEN, OPEN), (8, OPEN, OPEN), (11, OPEN, OPEN)],
    "air_gust": [(0, OPEN, OPEN), (6, CUP, CUP), (11, OPEN, OPEN), (18, OPEN, OPEN)],
    "earth_fist": [(0, LOOSE_FIST, LOOSE_FIST), (3, FIST, BLADE), (8, FIST, BLADE), (14, LOOSE_FIST, LOOSE_FIST)],
    "earth_kick": [(0, LOOSE_FIST, LOOSE_FIST), (2, CLAW, CLAW), (6, FIST, FIST), (11, FIST, FIST), (18, LOOSE_FIST, LOOSE_FIST)],
    "water_back": [(0, SOFT, BLADE), (4, BLADE, CUP), (7, BLADE, BLADE), (10, SOFT, SPLAY), (15, SOFT, BLADE)],
    "water_sweep": [(0, SOFT, BLADE), (3, SPLAY, BLADE), (9, SPLAY, BLADE), (12, SOFT, SOFT), (18, SOFT, BLADE)],
    "fire_cross": FIST,
    "fire_kick": FIST,
    "air_palm": [(0, OPEN, OPEN), (2, OPEN, CUP), (4, OPEN, OPEN), (11, OPEN, OPEN)],
    "air_kick": [(0, OPEN, OPEN), (4, SPLAY, SPLAY), (14, OPEN, OPEN)],
    "victory_player": [(0, RELAX, RELAX), (22, OPEN, LOOSE_FIST), (33, BLADE, FIST)],
    "victory_player_hold": [(0, BLADE, FIST)],
    "victory_mason": [(0, RELAX, RELAX), (10, BLADE, BLADE), (34, BLADE, BLADE), (56, LOOSE_FIST, RELAX)],
    "victory_mason_hold": [(0, LOOSE_FIST, RELAX)],
    "victory_tide": [(0, SOFT, SOFT), (22, CUP, OPEN), (46, SOFT, SOFT), (60, SOFT, SOFT)],
    "victory_tide_hold": [(0, SOFT, SOFT)],
    "victory_ember": [(0, RELAX, RELAX), (10, LOOSE_FIST, FIST)],
    "victory_ember_hold": [(0, LOOSE_FIST, FIST)],
    "victory_vane": [(0, SOFT, SOFT), (27, OPEN, OPEN)],
    "victory_vane_hold": [(0, OPEN, OPEN)],
    "victory_warden": [(0, RELAX, RELAX), (12, BLADE, BLADE), (28, RELAX, RELAX), (42, SOFT, LOOSE_FIST)],
    "victory_warden_hold": [(0, SOFT, LOOSE_FIST)],
    "great_earth_hold": CLAW, "great_earth": [(0, CLAW, CLAW), (3, SPLAY, SPLAY), (10, SPLAY, SPLAY), (15, CLAW, CLAW), (24, CLAW, CLAW), (33, LOOSE_FIST, LOOSE_FIST)],
    "great_water_hold": [(0, SOFT, OPEN), (24, OPEN, SOFT)], "great_water": [(0, SOFT, SOFT), (4, CUP, CUP), (7, SPLAY, SPLAY), (22, OPEN, OPEN), (33, SOFT, BLADE)],
    "great_fire_hold": SPLAY, "great_fire": [(0, SPLAY, SPLAY), (4, CLAW, CLAW), (7, SPLAY, SPLAY), (21, OPEN, OPEN), (33, FIST, FIST)],
    "great_air_hold": [(0, BLADE, SPLAY)], "great_air": [(0, BLADE, SPLAY), (4, SOFT, SOFT), (7, SPLAY, SPLAY), (22, OPEN, OPEN), (33, OPEN, OPEN)],
    "earth_stride": [(0, SOFT, SOFT), (2, SOFT, CUP), (5, BLADE, CUP), (7, LOOSE_FIST, OPEN), (18, SOFT, SOFT)],
    "ride_earth": SPLAY, "ride_water": [(0, BLADE, SPLAY)], "ride_fire": OPEN, "ride_air": SPLAY, "wall_send": OPEN, "hearth_draw": [(0, OPEN, CLAW), (24, CLAW, OPEN)],
    "guard_mason": FIST,
    "guard_tide": [(0, BLADE, SOFT), (24, SOFT, BLADE)],
    "guard_ember": FIST,
    "guard_vane": OPEN,
    "guard_warden": [(0, OPEN, LOOSE_FIST)],
}
for _c in ("strafe_l", "strafe_r", "walk", "walk_back", "start", "stop", "cut", "turn_l", "turn_r"):          # how each element walks (clips_ways.py, clips_moves.py)
    GRIPS.update({f"{_c}_earth": OPEN, f"{_c}_water": SOFT, f"{_c}_fire": FIST, f"{_c}_air": OPEN})

PACK = 4.5                                       # degrees that each finger pair leans towards the other in a fist
CURL = {"1": 80.0, "2": 100.0, "3": 58.0}        # degrees per joint at curl 1


_Y = Vector((0, 1, 0))
# thumb joint and tip in hand space (s along the hand, u towards the thumb, n out of the palm), metres
THUMB_FIST = ((0.0480, 0.0400, 0.0350), (0.0800, -0.0060, 0.0480))
THUMB_OPEN = ((0.0500, 0.0560, 0.0080), (0.0900, 0.0960, 0.0060))
THUMB_ROLL = 35.0


def _bl(side, v):
    """Hand-space direction -> Blender axes."""
    _, hd, u, n, _ = hand_frame()
    p = hd * v[0] + u * v[1] + n * v[2]
    return Vector((p.x if side == "L" else -p.x, -p.y, p.z)).normalized()


def _thumb_dirs(side, pose):
    root = (0.0220, 0.0235, 0.0060)
    j, t = pose
    return _bl(side, [a - b for a, b in zip(j, root)]), _bl(side, [a - b for a, b in zip(t, j)])


def _thumb_rest(side):
    """Rest orientation of thumb_1 / thumb_2 (Y along the bone, Z towards the palm normal), Blender axes."""
    pts, z0 = hand_pts(side), _palm(side)
    out = []
    for k in ("thumb_1", "thumb_2"):
        h, t = pts[k]
        y = Vector((t[0] - h[0], h[1] - t[1], t[2] - h[2])).normalized()
        z = (z0 - y * z0.dot(y)).normalized()
        out.append(Matrix((y.cross(z), y, z)).transposed().to_quaternion())
    return out


def finger_pose(side, g):
    """{bone: Quaternion} for one hand.  Local axes: Y along the finger, Z out of the palm, +X rotation curls."""
    im, rp, th, opp, spr = g
    sx = 1.0 if side == "L" else -1.0
    out = {}
    for grp, c, fan in (("im", im, -3.5), ("rp", rp, 4.5)):
        for k in "123":
            # the knuckle leads when closing, the finger tips lead when relaxing
            a = CURL[k] * (c if k != "1" else c ** 1.15)
            m = Matrix.Rotation(a * DEG, 3, "X")
            if k == "1":
                m = Matrix.Rotation(sx * fan * spr * DEG, 3, "Z") @ m
                # a closing hand packs the two finger pairs side by side
                m = Matrix.Rotation(sx * (PACK if grp == "im" else -PACK) * min(c, 1.0) ** 2 * DEG, 3, "Y") @ m
            out[f"finger_{grp}_{k}.{side}"] = m.to_quaternion()
    # thumb: aimed at hand-space targets (joint, tip), closing over the curled fingers or opening away from the palm
    r1, r2 = _thumb_rest(side)
    d1, d2 = r1 @ _Y, r2 @ _Y
    shut, open_ = 0.5 * (th + max(opp, 0.0)), max(-opp, 0.0) / 0.35
    f1, f2 = _thumb_dirs(side, THUMB_FIST)
    o1, o2 = _thumb_dirs(side, THUMB_OPEN)
    one = Quaternion()
    s1 = one.slerp(d1.rotation_difference(f1), shut) @ one.slerp(d1.rotation_difference(o1), open_)
    s2 = one.slerp(d2.rotation_difference(f2), shut) @ one.slerp(d2.rotation_difference(o2), open_)
    # the metacarpal rolls inwards as it closes, so the thumb pad (not its side) lands on the fingers
    s1 = Quaternion((s1 @ d1).normalized(), (1.0 if side == "L" else -1.0) * THUMB_ROLL * DEG * shut) @ s1
    s2 = Quaternion((s2 @ d2).normalized(), (1.0 if side == "L" else -1.0) * THUMB_ROLL * DEG * shut) @ s2
    out[f"thumb_1.{side}"] = r1.inverted() @ s1 @ r1
    out[f"thumb_2.{side}"] = r2.inverted() @ s1.inverted() @ s2 @ r2
    return out


def grip_at(clip, f, n, loop):
    """(left grip, right grip) at frame f of a clip with n frames."""
    track = GRIPS[clip]
    if isinstance(track, tuple):
        return track, track
    keys = list(track)
    if loop and keys[-1][0] != n:
        keys.append((n, keys[0][1], keys[0][2]))
    if f <= keys[0][0]:
        return keys[0][1], keys[0][2]
    for (f0, l0, r0), (f1, l1, r1) in zip(keys, keys[1:]):
        if f <= f1:
            u = (f - f0) / (f1 - f0)
            u = u * u * (3 - 2 * u)
            return tuple(a + (b - a) * u for a, b in zip(l0, l1)), tuple(a + (b - a) * u for a, b in zip(r0, r1))
    return keys[-1][1], keys[-1][2]


def add_fingers(ql, clip, f, n, loop):
    for side, g in zip(SIDES, grip_at(clip, f, n, loop)):
        ql.update(finger_pose(side, g))
    return ql
