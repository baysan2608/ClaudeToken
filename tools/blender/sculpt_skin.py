"""Exposed skin: head, neck, upper chest, shoulders and arms as one continuous surface, plus the hands."""
import numpy as np

import clay  # noqa: F401
from garment_util import mirror
import sculpt_body as sb
import sculpt_head as sh
import sdf
from parts import cached
from sdf import F, smin, sstep

MODS = ("sdf", "sculpt_body", "sculpt_head")


def torso_arm(P0):
    P = mirror(P0)
    d = sb.torso(P)
    d = smin(d, sb.armpit(P), 0.030)
    d = smin(d, sb.arm(P), 0.022)
    return smin(d, sh.neck(P), 0.030)


@cached(MODS)
def head_skin():
    """Head + neck down to the collar bones."""
    def f(P):
        return smin(sh.head(P), torso_arm(P), 0.018)
    V, Q = sdf.surface_nets(f, (-0.13, -0.15, 1.20), (0.13, 0.15, 1.77), 0.0014)
    return V, Q


@cached(MODS)
def arm_skin():
    """Left shoulder and arm down to the forearm wrap."""
    return sdf.surface_nets(torso_arm, (0.02, -0.15, 0.93), (0.36, 0.15, 1.52), 0.0026)


@cached(MODS)
def hand_skin():
    return sdf.surface_nets(sb.hand, (0.28, 0.03, 0.66), (0.42, 0.21, 0.90), 0.0013)
