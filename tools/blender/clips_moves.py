"""Setting off, stopping, turning round and turning back in a run, once for each element. The rules are at full speed after 0.16 s and at rest sooner than
that; these clips lie over the gaits (LocomotionBlender.act) and say what the weight does meanwhile. Time 0 is the first picture after the stick has moved.

  start      the weight falls forward first, then the right foot goes (the gait begins with the same one) and the left leg pushes
  stop, cut  the same to 0.13 s: the left foot is set down far in front, the hips stay behind it and sink. Then stop: the trunk swings after, past the
             upright, and back into the stance; cut: he pushes off that foot, low, the other way
  turn_l, r  head and shoulders are there before the hips, he sinks while the feet step round (FootPlanter), and comes up again"""
from fighter_clips import B_AIR, B_EARTH, B_FIRE, B_WATER, clip, merged
from fighter_dsl import Fd, Hd


def _arms(el, how):
    """Both hands of an element, in a fall forward ("go"), against a stop ("brake"), when the trunk has swung after ("after"), or thrown round ("round")."""
    def both(p, f, m, e, back=0.0):
        return dict(hl=Hd(p=p, f=f, m=m, e=e), hr=Hd(p=(-p[0], p[1] - back, p[2]), f=(-f[0], f[1], f[2]), m=(-m[0], m[1], m[2]), e=(-e[0], e[1], e[2])))
    return {
        "earth": {"go": both((0.12, 0.02, -0.42), (0.1, 1, -0.4), (-0.6, 0, -0.8), (0.9, -0.8, -0.4), 0.16), "brake": both((0.20, 0.34, -0.20), (0.3, 1, 0.5), (0, 0.6, -1), (1.0, -0.3, -0.4)),
                  "after": both((0.06, 0.30, -0.46), (0.0, 1, -0.3), (-0.2, 0, -1), (1.0, -0.2, -0.4)), "round": both((0.22, 0.22, -0.30), (0.3, 1, 0), (0, 0.2, -1), (1.0, -0.4, -0.4))},
        "water": {"go": both((0.10, -0.10, -0.34), (0.5, 0.2, -1), (0, 1, -0.3), (0.7, -1, -0.2), 0.10), "brake": both((0.30, 0.26, 0.02), (0.6, 0.8, 0.4), (0, 0.5, -1), (0.8, -0.6, -0.6)),
                  "after": both((0.02, 0.44, -0.16), (0.1, 1, -0.2), (-0.2, 0, -1), (0.9, -0.3, -0.6)), "round": both((0.26, 0.24, -0.12), (0.8, 0.7, 0), (0, 0.2, -1), (0.8, -0.6, -0.5))},
        "fire": {"go": both((-0.02, 0.10, -0.12), (0, 0.8, 0.7), (-1, 0, 0), (0.4, -0.6, -1), 0.20), "brake": both((0.04, 0.32, -0.04), (0, 0.6, 0.8), (-1, 0, 0), (0.5, -0.1, -1)),
                 "after": both((-0.04, 0.24, -0.04), (0, 0.5, 0.9), (-1, 0, 0), (0.4, 0.0, -1)), "round": both((0.02, 0.22, -0.02), (0, 0.6, 0.8), (-1, 0, 0), (0.5, -0.2, -1))},
        "air": {"go": both((0.24, -0.26, -0.16), (0.6, -0.8, -0.2), (0, 0.3, -1), (0.5, -1, -0.1)), "brake": both((0.40, 0.10, 0.14), (1, 0.2, 0.4), (0, 0.5, -1), (0.5, -0.8, -0.5)),
                "after": both((0.24, 0.34, 0.0), (0.6, 0.9, 0.2), (0, 0.3, -1), (0.6, -0.6, -0.7)), "round": both((0.42, 0.04, 0.0), (1, 0.1, 0.1), (0, 0.3, -1), (0.4, -0.9, -0.4))},
    }[el][how]


# base, how long all takes, how deep he sinks (m), how far the trunk goes (degrees), how far it swings after, turn of the trunk, how high the first knee comes (m)
WAYS = {"earth": (B_EARTH, 1.20, 0.075, 0.75, 0.70, 0.6, 0.07), "water": (B_WATER, 1.10, 0.050, 0.95, 1.10, 1.4, 0.10),
        "fire": (B_FIRE, 0.80, 0.045, 1.20, 1.00, 1.0, 0.21), "air": (B_AIR, 0.95, 0.025, 0.70, 0.80, 1.2, 0.16)}

for _el, (_b, _k, _low, _lean, _after, _turn, _knee) in WAYS.items():
    _z = _b["hp"][2]
    _go, _br, _af, _ro = (_arms(_el, h) for h in ("go", "brake", "after", "round"))

    def _trunk(p, yaw=0.0, roll=0.0):
        """Pitch over hips, spine and chest; the head stays up and looks where it is going."""
        return dict(hips=(p * 0.35, roll, yaw * 0.4), spine=(p * 0.35, 0, yaw * 0.3), chest=(p * 0.30, 0, yaw * 0.3), neck=(-p * 0.35, 0, -yaw * 0.4), head=(-p * 0.40, 0, -yaw * 0.5))

    clip(f"start_{_el}", 0.36, False, _b, [
        (0.0, {}, "lin"),
        (0.05, merged(dict(hp=(0.0, 0.09, _z - _low * 0.7), fl=Fd(x=0.12, y=0.14, yaw=4), fr=Fd(x=-0.13, y=-0.16, yaw=-14, pitch=-24, pv=0.135)), _trunk(17 * _lean + 5), _go), "out"),
        (0.17, merged(dict(hp=(0.0, 0.10, _z - _low), fl=Fd(x=0.10, y=-0.16, yaw=4, pitch=-32, pv=0.135), fr=Fd(x=-0.11, y=0.14, yaw=-4, lift=_knee, pitch=6, pv=0.0)), _trunk(26 * _lean + 5, 14 * _turn)), "io"),
        (0.36, merged(dict(hp=(0.0, 0.04, -0.07), fl=Fd(x=0.10, y=-0.34, yaw=4, lift=0.05, pitch=-55, pv=0.135), fr=Fd(x=-0.11, y=0.20, yaw=-4, lift=0.0, pitch=4, pv=0.0)), _trunk(18)), "io"),
    ], notes=f"{_el.capitalize()} sets off: the weight goes first, the foot after it.")

    _plant = [
        (0.0, merged(dict(hp=(0.0, 0.0, -0.09)), _trunk(10)), "lin"),
        (0.05, merged(dict(hp=(0.0, -0.10, _z - _low * 0.5), fl=Fd(x=0.15, y=0.40, yaw=8, pitch=16, pv=-0.075), fr=Fd(x=-0.17, y=-0.18, yaw=-30, pitch=-18, pv=0.135)), _trunk(-9 * _lean), _br), "out"),
        (0.13, merged(dict(hp=(0.0, -0.08, _z - _low * 1.6), fl=Fd(x=0.15, y=0.40, yaw=8, pitch=0, pv=0.0), fr=Fd(x=-0.18, y=-0.16, yaw=-34, pitch=-12, pv=0.135)), _trunk(-4 * _lean)), "io"),
    ]
    clip(f"stop_{_el}", round(0.13 + 0.50 * _k, 2), False, _b, _plant + [
        (round(0.13 + 0.15 * _k, 2), merged(dict(hp=(0.0, 0.05, _z - _low * 1.1), fr=Fd(x=-0.18, y=-0.16, yaw=-34, pitch=-10, pv=0.135)), _trunk(34 * _after + 8, -10 * _turn), _af), "io"),
        (round(0.13 + 0.30 * _k, 2), merged(dict(hp=(0.0, 0.0, _z + 0.010)), _trunk(1, 4 * _turn)), "io"),
        (round(0.13 + 0.50 * _k, 2), {"_base": True}, "io"),
    ], contact=0.05, notes=f"{_el.capitalize()} stops: one braking step, the trunk swings after.")
    clip(f"cut_{_el}", 0.42, False, _b, _plant + [
        (0.22, merged(dict(hp=(0.0, 0.10, _z - _low * 1.5), fl=Fd(x=0.12, y=-0.20, yaw=6, pitch=-26, pv=0.135), fr=Fd(x=-0.12, y=0.16, yaw=-6, lift=_knee * 0.8, pitch=4, pv=0.0)), _trunk(30 * _lean + 5, 10 * _turn), _go), "io"),
        (0.42, merged(dict(hp=(0.0, 0.05, -0.08), fl=Fd(x=0.10, y=-0.34, yaw=4, lift=0.05, pitch=-55, pv=0.135), fr=Fd(x=-0.11, y=0.20, yaw=-4, lift=0.0, pitch=4, pv=0.0)), _trunk(19)), "io"),
    ], contact=0.05, notes=f"{_el.capitalize()} turns back in a run: plant, sink, push off.")

    for _s, _nm in ((1, "l"), (-1, "r")):
        _t = 0.42 * _k
        clip(f"turn_{_nm}_{_el}", round(_t, 2), False, _b, [
            (0.0, {}, "lin"),
            (round(0.18 * _t, 3), merged(dict(hp=(0.02 * _s, 0.0, _z - _low * 0.8)), dict(_trunk(5, 0, 3 * _s), hips=(2, 3 * _s, (-10 if _el == "earth" else -20) * _s), spine=(2, 0, 4 * _s), chest=(2, 0, 12 * _s * _turn), neck=(-2, 0, 12 * _s), head=(-2, 0, 14 * _s)), _ro), "out"),
            (round(0.50 * _t, 3), merged(dict(hp=(0.03 * _s, 0.02, _z - _low)), dict(_trunk(6, 0, -3 * _s), hips=(2, -2 * _s, -6 * _s), spine=(2, 0, 6 * _s), chest=(2, 0, 10 * _s * _turn), neck=(-2, 0, 0), head=(-2, 0, 0))), "io"),
            (round(_t, 2), {"_base": True}, "io"),
        ], notes=f"{_el.capitalize()} turns on the spot: head and shoulders first, the hips and the feet come round after them.")
