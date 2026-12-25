"""The parts list: which sculpt goes where, with triangle budget, material slot, texture atlas, UV cuts and skin weights."""
import numpy as np

import clay  # noqa: F401  (bpy first)
import cloth
import garments_base as gb
import garments_outfits as go
import lowpoly as lp
import sculpt_body as sb
import sculpt_hair as hr
import sculpt_head as sh
import sculpt_skin as ss
import sdf
import skinning as sk
from fighter_skeleton import HAIR_CHAIN, SASH_L, SASH_R
from garment_util import drop_to, mirror
from hems import fair, grid_low
from parts import Part
from sdf import F, interp, sstep

OUTFITS = ("player", "mason", "tide", "ember", "vane", "dummy")
FWD = np.array([0, 1, 0], F)


def crop(V, Q, keep, attrs=None, fair=False):
    """Keep faces whose centre satisfies keep(C); drop crumbs and unused vertices, optionally fair the cut edge."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    Q = Q[keep(V[Q].mean(1))]
    n = len(V)
    a = np.concatenate([Q[:, i] for i in range(Q.shape[1] - 1)])
    b = np.concatenate([Q[:, i + 1] for i in range(Q.shape[1] - 1)])
    _, lab = connected_components(coo_matrix((np.ones(len(a)), (a, b)), shape=(n, n)), directed=False)
    size = np.bincount(lab[Q[:, 0]], minlength=lab.max() + 1)
    Q = Q[size[lab[Q[:, 0]]] > 0.02 * len(Q)]
    u = np.unique(Q)
    m = np.full(len(V), -1)
    m[u] = np.arange(len(u))
    V, Q = V[u], m[Q]
    if fair:
        V = cloth.clean_rim(V, Q, 40)
    return V, Q, {k: v[u] for k, v in (attrs or {}).items()}


# --- UV cuts --------------------------------------------------------------------------------------------------------
def plane(p, n, f=lambda P: np.ones(len(P), bool)):
    return (p, n, f)


ARM_N = np.cross(sb.FA, sb.HU)
SEAM_HEAD = [plane((0, 0, 0), (1, 0, 0), lambda P: P[:, 1] < 0.030), plane((0, 0, 1.480), (0, 0, 1))]          # the throat has its own island
SEAM_ARM = [plane(sb.EL, np.cross(sb.UA, (1, 0, 0)), lambda P: (P[:, 0] < sb.EL[0] + (sb.EL[2] - P[:, 2]) * 0.36) & (P[:, 2] < 1.36))]
def _palm_side(C):
    """> 0 on the palm side of the hand (fingers and thumb are split along their axes)."""
    L = sb.hand_local(C)
    out = L[:, 2] - interp(L[:, 0], [0.09, 0.13, 0.165], [0.0010, 0.0012, 0.0040])
    T = np.array(sb.THUMB)
    best = np.full(len(L), 1e9)
    for a, b, r in zip(T[:-1], T[1:], (0.0150, 0.0118, 0.0110)):
        t = np.clip((L - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
        d = L - a - t[:, None] * (b - a)
        l = np.linalg.norm(d, axis=1)
        ax = (b - a) / np.linalg.norm(b - a)
        n = np.array([0, 0, 1.0]) - ax[2] * ax
        m = (l < best) & (l < r * 1.35) & (L[:, 1] > 0.036)
        out[m] = (d @ n)[m]
        best[m] = l[m]
    return out


SEAM_HAND = [_palm_side]
SEAM_TROUSERS = [plane((0, 0, 0), (1, 0, 0), lambda P: P[:, 2] > 0.66),
                 plane((0, 0.018, 0), (0, 1, 0), lambda P: (np.abs(P[:, 0]) > 0.095) | (P[:, 2] < 0.80))]
SEAM_TUNIC = [plane((0, -0.004, 0), (0, 1, 0), lambda P: (np.abs(P[:, 0]) > 0.09) | (P[:, 2] > 1.36))]
SEAM_ARMWRAP = [plane(sb.WR, ARM_N, lambda P: (sb.hand_local(P)[:, 0] < 0.004) & (((P - sb.WR) @ sb.HU) < 0.10 * 0 - 0.0)),
                plane(sb.W, sb.HN, lambda P: (sb.hand_local(P)[:, 0] >= 0.0) & (sb.hand_local(P)[:, 1] < 0))]
SEAM_SHIN = [plane((0.090, 0, 0), (1, 0, 0), lambda P: P[:, 1] < 0.0)]
SEAM_SHOE = [plane((0.090, 0, 0), (1, 0, 0), lambda P: P[:, 1] < 0.0)]
SEAM_BACK = [plane((0, 0, 0), (1, 0, 0), lambda P: P[:, 1] < 0.0)]
SEAM_SIDES = [plane((0, -0.004, 0), (0, 1, 0), lambda P: np.abs(P[:, 0]) > 0.06)]


# workshop pose: side seam up to the armpit, then a slit along the underside of the sleeve to the cuff (kimono pattern)
_UNDER = np.cross(sk.UA, (0, -1, 0)).astype(F)


def _under_arm(fore):
    def f(P):
        s, r = sk.along(P)
        M = mirror(P)
        low = (M - sk.SH) @ _UNDER > 0 if not fore else (M - sk.EL) @ np.cross(sk.FA, np.cross(sk.FA, (0, 0, 1))).astype(F) > 0
        return (M[:, 0] > 0.15) & (sk.armness(P) > 0.45) & low & ((s >= 1.0) if fore else (s < 1.0))
    return f


_FN = np.cross(sk.FA, (0, 0, 1))
SEAM_SLEEVE = [plane((0, -0.004, 0), (0, 1, 0), lambda P: (np.abs(P[:, 0]) > 0.06) & (P[:, 2] < 1.36) & (sk.armness(P) < 0.55)),
               plane(sk.SH, np.cross(sk.UA, (0, 0, 1)), _under_arm(False)), plane(sk.EL, _FN, _under_arm(True)),
               plane(sk.SH * (-1, 1, 1), np.cross(sk.UA * (-1, 1, 1), (0, 0, 1)), _under_arm(False)), plane(sk.EL * (-1, 1, 1), _FN * (1, -1, 1), _under_arm(True))]


# --- weights --------------------------------------------------------------------------------------------------------
def w_body(relax=2):
    return lambda P, Q: lp.body_weights(P, Q, relax)


def w_skirt(relax=14, shin_to_thigh=0.55, hips=0.0, legs=False):
    """Loose cloth over the legs: smoothed body weights, knees followed only partly."""
    B = lp.ALL_BONES

    def f(P, Q):
        W = lp.body_weights(P, Q, relax)
        for s in "LR":
            i, j = B.index(f"shin.{s}"), B.index(f"thigh.{s}")
            for k in (f"foot.{s}", f"toe.{s}"):
                W[:, i] += W[:, B.index(k)]
                W[:, B.index(k)] = 0
            m = W[:, i] * shin_to_thigh
            W[:, i] -= m
            W[:, j] += m
        if legs:            # trouser legs only follow their own leg
            t = sstep(0.835, 0.785, P[:, 2])
            for a, b, m in (("R", "L", P[:, 0] > 0), ("L", "R", P[:, 0] <= 0)):
                for k in ("thigh", "shin"):
                    i, j = B.index(f"{k}.{a}"), B.index(f"{k}.{b}")
                    q = W[:, i] * t * m
                    W[:, i] -= q
                    W[:, j] += q
            c = np.exp(-(P[:, 0] / 0.045) ** 2) * sstep(0.62, 0.80, P[:, 2])       # the crotch stays with the pelvis
            W *= (1 - c)[:, None]
            W[:, B.index("hips")] += c
        # arms never pull on a skirt
        for s in "LR":
            for k in ("upper_arm", "forearm", "hand", "shoulder"):
                W[:, B.index("hips")] += W[:, B.index(f"{k}.{s}")]
                W[:, B.index(f"{k}.{s}")] = 0
        if hips:
            W *= 1 - hips
            W[:, B.index("hips")] += hips
        return W / W.sum(1, keepdims=True)
    return f


def w_head(P, Q):
    return lp.rigid(P, head=1.0)


def w_hair_chain(P, Q):
    return lp.chain_weights(P, HAIR_CHAIN, ["hair.001", "hair.002"], "head", 0.016)


def w_sash(chain, side):
    return lambda P, Q: lp.chain_weights(P, chain, [f"sash_tail.{side}.{k:03d}" for k in (1, 2, 3)], "hips", 0.030)


def _body_up(P):
    """Bare trunk and arms in the workshop pose."""
    M = mirror(P)
    return sb.smin(sb.torso(M), sk.arm_field(M), 0.030)


def onto_body(P, reach=0.045):
    """The skin point below a point of any garment layer (workshop pose)."""
    X = np.asarray(P, F).copy()
    for _ in range(4):
        d = _body_up(X)
        g = sdf.gradient(_body_up, X)
        X = X - (np.clip(d, -0.02, 0.02) * 0.9)[:, None] * g / np.maximum(np.linalg.norm(g, axis=1), 0.3)[:, None]
    m = X - P
    l = np.linalg.norm(m, axis=1, keepdims=True)
    return (P + m * np.minimum(1, reach / np.maximum(l, 1e-6))).astype(F)


def armhole(P):
    """Share of the arm in the cloth and skin round the shoulder (workshop pose).  It is read off the skin below, so all layers that
    lie on top of each other move together."""
    return sk.armness(onto_body(P), -0.055, 0.120, 0.075, 0.195)


def trunk_share(a, k):
    """Cloth on the trunk side of the armhole follows the arm only by k; sleeves (a > 0.6) follow it fully."""
    return a * (k + (1 - k) * sstep(0.10, 0.80, a))


def _upper(P, Q, a, relax):
    """Trunk weights blended with upper arm and forearm by a (workshop pose).  The elbow blend widens away from the arm, so hanging
    cloth is fanned out instead of torn."""
    B = lp.ALL_BONES
    W = sk.trunk_weights(onto_body(P), Q, relax) * (1 - a)[:, None]
    M = mirror(P)
    w = 0.036 + 0.75 * np.maximum(sk.along(P)[1] - 0.070, 0)
    f = sstep(-w, w, (M - sk.EL) @ sk.BIS)
    for s, m in (("L", P[:, 0] >= 0), ("R", P[:, 0] < 0)):
        W[m, B.index(f"upper_arm.{s}")] += (a * (1 - f))[m]
        W[m, B.index(f"forearm.{s}")] += (a * f)[m]
    return W


def _raised(P, a, share):
    """Workshop position of a mesh modelled in the rest pose, and its armhole field.  a: first guess of the field."""
    B = lp.ALL_BONES
    for _ in range(10):
        W = np.zeros((len(P), len(B)), F)
        h = share(a)
        W[P[:, 0] >= 0, B.index("upper_arm.L")] = h[P[:, 0] >= 0]
        W[P[:, 0] < 0, B.index("upper_arm.R")] = h[P[:, 0] < 0]
        X = sk.pose_up(P, W)
        a = 0.5 * a + 0.5 * armhole(X)
    return X, a


def _soft(a, Q, n=6):
    return np.clip(cloth.smooth(a[:, None].astype(F), Q, n, 0.6)[:, 0], 0, 1)


TUNIC_ARM = 0.35


_SLEEVE = None


def w_arm(P, Q):
    """Bare arm: takes over the weights of a long sleeve (the coat's) right above it, so it cannot leave a sleeve in any pose.  Its
    root, hidden under the tunic, stays with the trunk, so no gap opens when the arm is raised."""
    global _SLEEVE
    from scipy.spatial import cKDTree
    B = lp.ALL_BONES
    if _SLEEVE is None:
        V, T = go.tide_coat()[:2]
        _SLEEVE = (cKDTree(V), w_sleeved()(V, T))

    def sleeve(X):
        d, i = _SLEEVE[0].query(X, k=16)
        w = 1 / np.maximum(d, 4e-3) ** 2
        return (_SLEEVE[1][i] * (w / w.sum(1, keepdims=True))[..., None]).sum(1)
    a = lp.body_weights(P, Q, 0)[:, sk.ARM_ALL].sum(1)          # tells the inner side of the arm from the ribs next to it
    X, _ = _raised(P, a, lambda a: trunk_share(a, TUNIC_ARM))
    for _ in range(4):
        W = cloth.smooth(sleeve(X).astype(F), Q, 4, 0.6)
        X = 0.5 * X + 0.5 * sk.pose_up(P, W)
    t = 0.9 * sstep(0.010, -0.014, sb.torso(P))[:, None] * (P[:, 2:] > 1.30)
    R = np.zeros_like(W)
    R[:, B.index("chest")] = R[:, B.index("shoulder.L")] = 0.5
    return W * (1 - t) + R * t


def w_trunk(arm=0.25, relax=3, work=False, coat=False):
    """Vests, capes, collars: cloth on the trunk that only leans towards a raised arm.  work: modelled in the workshop pose.
    coat: moves exactly like the trunk side of a sleeved coat above it."""
    def f(P, Q):
        share = (lambda a: trunk_share(a, arm)) if coat else (lambda a: arm * a)
        X, a = (P, armhole(P)) if work else _raised(P, np.zeros(len(P)), share)
        return _upper(X, Q, share(_soft(a, Q)), relax)
    return f


def w_sleeved(relax=3, loose=False, share=TUNIC_ARM):
    """Sleeves.  loose: a separate set-in sleeve, all of which belongs to the arm however far it hangs."""
    def f(P, Q):
        a = armhole(P)
        if loose:
            a = np.maximum(a, sstep(0.0, 0.10, (mirror(P) - sk.SH) @ sk.UA))
        return _upper(P, Q, _soft(trunk_share(_soft(a, Q, 4), share), Q, 5), relax)
    return f


_TROU = None


def w_over_trousers(relax=6, hips=0.0, back=0.0, own=False, knee=1.0):
    """Skirts, aprons and panels carry the weights of the trousers right below them, so a rising knee takes the cloth along instead
    of coming through.  hips: share that stays with the pelvis; back: the same, only behind the legs; own: one panel per leg;
    knee: how far the hem follows the shin."""
    B = lp.ALL_BONES

    def f(P, Q):
        global _TROU
        from scipy.spatial import cKDTree
        if _TROU is None:
            V, T = gb.trousers()[:2]
            _TROU = (cKDTree(V), w_skirt(3, 0.0, legs=True)(V, T))
        S = P
        if own:                                                         # the inner edge follows the front of its own thigh, not the crotch
            S = P.copy()
            S[:, 0] = np.where(P[:, 0].mean() > 0, np.maximum(P[:, 0], 0.045), np.minimum(P[:, 0], -0.045))
        d, i = _TROU[0].query(S, k=12)
        w = 1 / np.maximum(d, 2e-3) ** 2
        W = (_TROU[1][i] * (w / w.sum(1, keepdims=True))[..., None]).sum(1)
        if own:
            for a, b, m in (("R", "L", P[:, 0].mean() > 0), ("L", "R", P[:, 0].mean() <= 0)):
                for k in ("thigh", "shin"):
                    if m:
                        W[:, B.index(f"{k}.{b}")] += W[:, B.index(f"{k}.{a}")]
                        W[:, B.index(f"{k}.{a}")] = 0
        for s in "LR":
            q = W[:, B.index(f"shin.{s}")] * (1 - knee)
            W[:, B.index(f"shin.{s}")] -= q
            W[:, B.index(f"thigh.{s}")] += q
        W = cloth.smooth(W.astype(F), Q, relax, 0.6)
        h = hips + back * sstep(-0.01, -0.08, P[:, 1])
        h = np.clip(h, 0, 0.95)[:, None] if np.ndim(h) else h
        W = W * (1 - h)
        W[:, B.index("hips")] += np.ravel(h)
        return W / W.sum(1, keepdims=True)
    return f


def w_top_and_skirt(arm=0.25, relax=6, back=0.0, coat=False):
    """Trunk weights above the sash, trouser weights below it."""
    def f(P, Q):
        t = sstep(0.955, 1.020, P[:, 2])[:, None]
        return w_trunk(arm, coat=coat)(P, Q) * t + w_over_trousers(relax, back=back)(P, Q) * (1 - t)
    return f


# --- focus functions (1 = keep detail) ------------------------------------------------------------------------------
def f_head(P):
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    face = sstep(0.02, 0.07, y) * sstep(1.505, 1.53, z) * sstep(1.70, 1.665, z)
    eye = np.exp(-(((x - 0.032) / 0.022) ** 2 + ((z - 1.634) / 0.016) ** 2)) * (y > 0.05)
    ear = sstep(0.070, 0.076, x) * 0.55 * (z > 1.575)
    return np.clip(0.14 + 0.62 * face + 0.45 * eye + ear, 0, 1)


def f_hand(P):
    L = sb.hand_local(P)
    return np.clip(0.25 + 0.6 * sstep(0.05, 0.09, L[:, 0]), 0, 1)


def f_elbow(P):
    """Workshop pose: loops round the elbow and, most of all, from the armhole to the middle of the upper arm, where a raised arm
    bends the cloth."""
    s, r = sk.along(P)
    on = (np.abs(P[:, 0]) > 0.12) & (r < 0.13)
    return np.clip(0.30 + on * (0.50 * np.exp(-((s - 1.0) / 0.22) ** 2) + 0.62 * np.exp(-((s - 0.25) / 0.28) ** 2)), 0, 1)


def f_joint(z0, r, lo=0.25):
    return lambda P: np.clip(lo + (1 - lo) * np.exp(-((P[:, 2] - z0) / r) ** 2), 0, 1)


# --- parts ----------------------------------------------------------------------------------------------------------
def base_parts():
    out = []

    def add(name, m, *a, mir=False, **k):
        V, Q = m[0], m[1]
        at = m[2] if len(m) > 2 else {}
        if len(m) > 3:
            k["proxy"] = m[3]
        p = Part(name, V, Q, *a, attrs=at, **k)
        p.mirror = mir
        out.append(p)
        return p

    def keep_head(C):
        x, y, z = np.abs(C[:, 0]), C[:, 1], C[:, 2]
        v = (y > 0.0) & (z > gb.NECK_V - 0.030 + 2.1 * x)
        return (z > 1.418) & (x < 0.118) | v & (x < 0.118)
    add("head", crop(*ss.head_skin(), keep_head, fair=True), "skin", "skin", "skin", 2900, seams=SEAM_HEAD, density=1.45, symmetric=True, focus=f_head,
        magnify=((0.0, 0.095, 1.625), 0.20, 2.2))

    def keep_arm(C):
        s = (C - sb.EL) @ sb.FA
        pit = _pit(C) < 1          # ribs and armpit, seen when the arm is raised
        return ((C[:, 0] > 0.130) & (sb.torso(C) > np.where(C[:, 2] < 1.292, 0.002, -0.016)) | pit) & (s < 0.112)
    V, Q, at = crop(*ss.arm_skin(), keep_arm, fair=True)
    V = _sink_ribs(V, Q)
    add("arm", (V.astype(F), Q, at), "skin", "skin", "skin", 690, mir=True, seams=SEAM_ARM, density=0.85, weights=w_arm, focus=f_joint(1.108, 0.06, 0.35))

    def keep_hand(C):
        L = sb.hand_local(C)
        return (L[:, 0] > 0.050) | ((L[:, 1] > 0.018) & (L[:, 0] > 0.012))
    add("hand", crop(*ss.hand_skin(), keep_hand, fair=True), "skin", "skin", "skin", 960, mir=True, seams=SEAM_HAND, density=1.5, weights="hand", focus=f_hand)

    T = gb.trousers()
    low = cloth.smooth(T[0], T[1], 14, 0.5, sstep(0.44, 0.41, T[0][:, 2]))          # folds come from the normal map
    add("trousers", (tuck(T[0], 0.004),) + T[1:], "cloth_main", "cloth", "cloth", 1800, proxy=(tuck(low, 0.004), T[1]), seams=SEAM_TROUSERS, density=1.0, two_sided=True, shade=0.96,
        weights=w_skirt(3, 0.0, legs=True), focus=f_joint(0.50, 0.10, 0.4))
    T = gb.tunic()
    add("tunic", (clear_skin(tuck(T[0]), T[1]),) + T[1:], "cloth_main", "cloth", "cloth", 1420, seams=SEAM_TUNIC, density=1.15, two_sided=True, weights=w_top_and_skirt(TUNIC_ARM, coat=True), rim=0.0045)
    U, S = gb.shoes()
    add("shoe", crop(U[0], U[1], lambda C: (C[:, 2] > 0.0085) & (C[:, 2] < 0.139), U[2]), "cloth_main", "cloth", "leather", 500, mir=True, seams=SEAM_SHOE,
        density=1.05, two_sided=True, shade=0.90)
    add("sole", S, "wraps", "trim", "sole", 200, mir=True, density=0.75, seams="auto")
    add("collar", gb.collar(), "cloth_accent", "trim", "cloth", 340, density=1.0, seams=[], two_sided=True, weights=w_trunk(0.2))
    V, Q = gb.sash()
    add("sash", crop(V, Q, lambda C: (sb.torso(mirror(C)) > 0.0095)), "cloth_accent", "trim", "cloth", 820, seams=SEAM_BACK, density=1.0, two_sided=True,
        weights=lambda P, Q: _sash_w(P))
    for k, (m, ch, s) in enumerate(zip(gb.sash_tails(), (SASH_L, SASH_R), "LR")):
        m = (m[0] + np.outer(0.010 * sstep(0.985, 0.930, m[0][:, 2]) + TAIL_OUT * sstep(0.96, 0.66, m[0][:, 2]), FWD).astype(F),) + tuple(m[1:])         # clear of side panels
        add(f"tail_{s}", m, "cloth_accent", "trim", "cloth", 150, seams=[], density=0.9, two_sided=True, weights=w_sash(ch, s))
    V, Q, at = gb.arm_wraps()
    add("arm_wrap", crop(V, Q, _wrap_outer, at), "wraps", "trim", "wraps", 460, mir=True, seams=SEAM_ARMWRAP, density=1.05, proxy=smooth_proxy(V, Q, _wrap_outer), weights="hand_wrap")
    V, Q, at = gb.shin_wraps()
    def keep(C):
        return (sb.capsule(C, sb.KN, sb.AN, 0.0585, 0.0375) > 0.0005) & (C[:, 2] > 0.118)

    def extend(V):
        t = sstep(0.365, 0.400, V[:, 2])[:, None]         # the top end runs on, up inside the trouser leg
        ax = np.array([sb.KN[0], sb.KN[1], 0], F)
        return (V + t * (np.array([0, 0.004, 0.055], F) - (V - ax) * np.array([0.22, 0.22, 0], F))).astype(F)
    Vp, Qp = smooth_proxy(V, Q, keep)
    V, Q, at = crop(V, Q, keep, at)
    V = extend(V)
    add("tie", gb.ankle_tie(), "cloth_accent", "trim", "cloth", 110, mir=True, seams=[plane((gb.CUFF[0], 0, 0), (1, 0, 0), lambda P: P[:, 1] < gb.CUFF[1])], density=0.9, two_sided=True, weights=w_shin)
    add("shin_wrap", (V.astype(F), Q, at), "wraps", "trim", "wraps", 390, mir=True, seams=SEAM_SHIN, density=0.95, proxy=(extend(Vp), Qp), weights=w_shin)
    V, Q = gb.eyes()
    add("eye", crop(V, Q, lambda C: C[:, 1] > 0.0765), "wraps", "trim", "eye", 90, mir=True, density=3.2, weights=w_head)
    V, Q, at = gb.brows()
    add("brow", (V, Q, at), "hair", "trim", "brow", 60, mir=True, density=2.0, seams="auto", weights=w_head)
    return out


def _sash_w(P):
    """The sash is a rigid-ish belt between pelvis and waist."""
    t = sstep(0.975, 1.090, P[:, 2]) * 0.55
    W = lp.rigid(P, hips=0.0)
    W[:, lp.ALL_BONES.index("hips")] = 1 - t
    W[:, lp.ALL_BONES.index("spine")] = t
    return W


def w_shin(P, Q):
    W = lp.body_weights(P, Q, 1)
    B = lp.ALL_BONES
    # wraps end above the ankle: let the shoe do the bending
    k = sstep(0.080, 0.125, P[:, 2])
    for s in "LR":
        for f in ("foot", "toe"):
            m = W[:, B.index(f"{f}.{s}")] * k
            W[:, B.index(f"{f}.{s}")] -= m
            W[:, B.index(f"shin.{s}")] += m
    return W


def _wrap_outer(C):
    M = mirror(C)
    t, _ = gb.hand_block(M)
    L = sb.hand_local(M)
    a = sb.arm(M)
    return np.where(L[:, 0] > -0.012, np.minimum(t, np.where(L[:, 0] < 0.002, a, 1.0)) > 0.0008, a > 0.0008)


_SASH_R = None


def tuck(V, depth=0.001):
    """Push cloth that reaches the waist inside the sash, so the sash always ends up on top."""
    global _SASH_R
    if _SASH_R is None:
        S, _ = gb.sash()
        a = np.arctan2(S[:, 0], S[:, 1] + 0.004)
        rad = np.hypot(S[:, 0], S[:, 1] + 0.004)
        n = 72
        _SASH_R = np.full((n, 26), np.nan)
        ia = np.floor((a / (2 * np.pi) % 1) * n).astype(int) % n
        iz = np.floor((S[:, 2] - 0.970) / 0.005).astype(int)
        ok = (iz >= 0) & (iz < 26) & (rad < 0.26)
        for i in range(n):
            for j in range(26):
                m = ok & (iz == j) & (np.minimum((ia - i) % n, (i - ia) % n) <= 1)
                if m.sum() > 3:
                    _SASH_R[i, j] = np.percentile(rad[m], 12)      # its inner face
        for i in range(n):                                # little gaps: neighbouring rows
            v = _SASH_R[i]
            g = np.isfinite(v)
            _SASH_R[i] = np.interp(np.arange(26), np.nonzero(g)[0], v[g], left=np.nan, right=np.nan)
    V = V.copy()
    x, y, z = V[:, 0], V[:, 1] + 0.004, V[:, 2]
    a, rad = np.arctan2(x, y), np.hypot(x, y)
    i = np.floor((a / (2 * np.pi) % 1) * 72).astype(int) % 72
    zi = (z - 0.970) / 0.005 - 0.5
    lim = np.stack([_SASH_R[i, np.clip(np.round(zi + k).astype(int), 0, 25)] for k in (-2, -1, 0, 1, 2)])
    lim = np.where((zi > -3) & (zi < 28), np.where(np.isfinite(lim).any(0), np.nanmin(np.where(np.isfinite(lim), lim, 9), 0), 9), 9) - depth
    k = np.where(rad > lim, lim / np.maximum(rad, 1e-6), 1.0) * 1.0
    m = (rad < 0.26) & ((sb.torso(mirror(V)) < 0.045) | (z < 0.985)) & (np.abs(x) < 0.200)          # cloth around the waist, not a sleeve next to it
    V[m, 0] *= k[m]
    V[m, 1] = y[m] * k[m] - 0.004
    return V.astype(F)


def clear_skin(V, Q, gap=0.0075, z0=1.24, n=3):
    """Lift cloth that lies in or on the shoulder, chest and back muscles clear of them."""
    V = V.copy()
    m = V[:, 2] > z0
    for _ in range(n):
        P = V[m]
        d = ss.torso_arm(P)
        g = np.stack([ss.torso_arm(P + e) - ss.torso_arm(P - e) for e in np.eye(3, dtype=F) * 0.002], 1)
        g /= np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]
        D = np.zeros_like(V)
        D[m] = g * np.maximum(gap - d, 0)[:, None]
        V += D
        V = cloth.smooth(V.astype(F), Q, 6, 0.5, sstep(z0 - 0.04, z0 + 0.02, V[:, 2]).astype(F))
    return V.astype(F)


def remeshed(V, Q, voxel=0.0030, keep=None):
    """Watertight manifold copy of a closed sculpt (surface nets leave pinched edges that block decimation)."""
    import bpy
    ob = clay.mesh_object("remesh", V, Q)
    md = ob.modifiers.new("Remesh", "REMESH")
    md.mode = "VOXEL"
    md.voxel_size = voxel
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    co = np.empty(len(me.vertices) * 3, F)
    me.vertices.foreach_get("co", co)
    f = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", f)
    bpy.data.objects.remove(ob, do_unlink=True)
    V, Q = lp.from_bl(co.reshape(-1, 3)), f.reshape(-1, 4)[:, ::-1]
    return crop(V, Q, keep)[:2] if keep else (V, Q)


def _facing(V, Q, work=False):
    from fighter_scene import outward
    return Q if outward(V, Q, work) else Q[:, ::-1]


def lift_over(V, Q, under, reach=0.028, n=2, work=False):
    """Keep a layer at least `gap` outside the layers below it: under = [(V, Q, gap)]."""
    V = np.asarray(V, F).copy()
    for _ in range(n):
        for Vu, Qu, gap in under:
            c, nn = drop_to(V, Vu, _facing(Vu, Qu, work))
            r = V - c
            d = (r * nn).sum(1)
            side = np.linalg.norm(r - nn * d[:, None], axis=1)
            push = np.where((np.linalg.norm(r, axis=1) < reach) & (side < 0.004) & (d < gap), gap - d, 0.0)
            V = (V + nn * push[:, None]).astype(F)
        V = cloth.smooth(V, Q, 1, 0.4)
    return V


def behind_tails(V, Q, gap=0.007):
    """Push a skirt back where the sash tails hang in front of it."""
    from scipy.spatial import cKDTree
    V = np.asarray(V, F).copy()
    push = np.zeros(len(V), F)
    for t in gb.sash_tails():
        T = t[0]
        d, i = cKDTree(T[:, [0, 2]]).query(V[:, [0, 2]], k=6)
        need = V[:, 1] - (T[i, 1].min(1) - gap)
        push = np.maximum(push, np.where(V[:, 1] > 0.03, np.maximum(need, 0) * sstep(0.022, 0.006, d[:, 0]), 0))
    V[:, 1] -= push
    return cloth.smooth(V, Q, 2, 0.4)


def drop_hidden(V, Q, at, over, margin=0.030):
    """Delete faces that another layer covers completely."""
    Vo, Qo = over
    Qo = _facing(Vo, Qo)
    C = V[Q].mean(1)
    c, nn = drop_to(C, Vo, Qo)
    d = ((C - c) * nn).sum(1)
    e = np.sort(np.concatenate([Qo[:, [i, (i + 1) % Qo.shape[1]]] for i in range(Qo.shape[1])]), 1)
    u, k = np.unique(e, axis=0, return_counts=True)
    from scipy.spatial import cKDTree
    rim = cKDTree(Vo[np.unique(u[k == 1])]).query(c)[0]
    hid = (np.linalg.norm(C - c, axis=1) < 0.03) & (d < 0.004) & (rim > margin)
    return crop_faces(V, Q, ~hid, at)


def raise_low(V, Q, by=0.0030):
    """The coarse strip bridges the bumps of the cloth below it: lift it clear."""
    n = lp.normals(V, Q)
    return (V + n * by).astype(F)


def crop_faces(V, Q, m, at):
    u = np.unique(Q[m])
    k = np.full(len(V), -1)
    k[u] = np.arange(len(u))
    return V[u], k[Q[m]], {a: b[u] for a, b in at.items()}


def _hood_inner(P0):
    P = mirror(P0)
    d = sb.ellipsoid(P, (0, -0.014, 1.655), (0.0935, 0.1160, 0.1090))
    return np.minimum(d, sb.capsule(P, (0, -0.026, 1.560), (0, -0.014, 1.440), 0.083, 0.091))


def _hood_visible(C):
    """Outer cloth and the rolled rim; the inner wall is never seen and only fights with it."""
    e = (np.hypot(C[:, 0] / 0.0740, (C[:, 2] - 1.6200) / 0.1060) - 1) * 0.080
    return (_hood_inner(C) > 0.0035) | (np.abs(e) < 0.013) & (C[:, 1] > 0.010)


def smooth_proxy(V, Q, keep, voxel=0.0040):
    """Bandage without its band steps: those come from the normal map alone."""
    V, Q = remeshed(V, Q, voxel, keep)
    V = cloth.smooth(cloth.clean_rim(V, Q, 20), Q, 22, 0.5)
    return (V + lp.normals(V, Q) * 0.0010).astype(F), Q


def follow(V, V0, V1):
    """Move a trim along with the cloth (V0 -> V1) it is sewn to."""
    from scipy.spatial import cKDTree
    d, i = cKDTree(V0).query(V, k=6)
    w = 1 / np.maximum(d, 1e-5)
    return (V + ((V1 - V0)[i] * (w / w.sum(1, keepdims=True))[..., None]).sum(1)).astype(F)


def _outer_head(margin=-0.0016):
    return lambda C: sh.head_only(C) > margin


_ARM_UP = None


def arms_up():
    """Both bare arms in the workshop pose, for layers that must stay clear of them."""
    global _ARM_UP
    if _ARM_UP is None:
        V, Q = ss.arm_skin()[:2]
        U = sk.pose_up(V, w_arm(V, Q))
        _ARM_UP = [(U, Q), (U * np.array([-1, 1, 1], F), Q[:, ::-1])]
    return _ARM_UP


def _pit(C):
    """< 1 inside the armpit region (left)."""
    return np.linalg.norm((C - np.array([0.150, -0.004, 1.335])) / (0.078, 0.120, 0.180), axis=1)


def _sink_ribs(V, Q):
    """The part of the arm skin that runs over the ribs stays well inside the cloth."""
    return V - lp.normals(V, Q) * (0.0110 * sstep(0.008, -0.004, sb.torso(V)) * sstep(1.39, 1.33, V[:, 2]))[:, None]


def gusset():
    """Cloth lining of the armpit for set-in sleeves (left)."""
    V, Q, _ = crop(*ss.arm_skin(), lambda C: (_pit(C) < 1.10) & (C[:, 2] < 1.385) & (C[:, 2] > 1.232), fair=True)
    V = _sink_ribs(V, Q)
    return (V + lp.normals(V, Q) * 0.0075 * sstep(1.232, 1.262, V[:, 2])[:, None]).astype(F), Q


def outfit_parts(which=OUTFITS):
    out = []

    def add(oid, name, m, *a, mir=False, **k):
        """grid: low-poly function of the finished sheet; over: layers below that must stay covered."""
        V, Q, at = crop(m[0], m[1], lambda C: np.ones(len(C), bool), m[2] if len(m) > 2 else {}, fair=k.pop("fair", False))
        over, grid, post = k.pop("over", None), k.pop("grid", None), k.pop("post", None)
        if over:
            V = lift_over(V, Q, over, work=k.get("work", False))
        if post:
            V = post(V, Q)
        if k.pop("tucked", False):
            V = tuck(V)
        if len(m) > 3:
            k["proxy"] = m[3]
        if grid:
            k["proxy"] = grid(V)
        node = f"outfit_{oid}_{k.pop('piece')}"
        p = Part(f"{oid}_{name}", V, Q, *a, node=node, attrs=at, **k)
        p.mirror = mir
        out.append(p)

    def sewn(m, old, new):
        """A strip that moves along with the sheet it is sewn to (sheet positions old -> new)."""
        return (follow(m[0], old, new), m[1], m[2], (raise_low(follow(m[3][0], old, new), m[3][1]), m[3][1]))

    T = gb.tunic()
    tunic = (clear_skin(tuck(T[0]), T[1]), T[1], 0.005)
    collar = gb.collar()[:2] + (0.004,)
    tr_ = gb.trousers()
    trousers = (tuck(tr_[0], 0.004), tr_[1])
    arms = [a + (0.0190,) for a in arms_up()] if set(which) & {"player", "tide", "vane"} else []
    A = {"player": "outfit_a", "mason": "outfit_a", "tide": "outfit_b", "ember": "outfit_b", "vane": "outfit_c", "dummy": "outfit_c"}
    if "player" in which:
        at = A["player"]
        add("player", "hair", crop(*hr.hair_player(), _outer_head()), "hair", at, "hair", 1230, piece="hair", seams=SEAM_BACK, density=1.0, weights=w_head)
        add("player", "knot", hr.knot_player(), "hair", at, "hair", 400, piece="hair", seams=SEAM_BACK, density=1.0, weights=w_hair_chain)
        jk = go.player_jacket()
        under = [tunic[:2] + (0.0085,), collar] + arms[:1]
        add("player", "jacket", jk, "cloth_main", at, "cloth", 1450, focus=f_elbow, piece="jacket", seams=SEAM_SLEEVE, density=1.0, over=under, tucked=True, two_sided=True, weights=w_sleeved(), work=True, rim=0.005)
        add("player", "panel", go.player_panel(), "cloth_main", at, "cloth", 480, piece="jacket", density=0.95, tucked=True, over=[trousers + (0.012,)], two_sided=True, weights=w_over_trousers(24, knee=0.5), rim=0.0045, seams=[],
            grid=lambda V: grid_low(V, *go.PANEL_GRID))
        lifted = lift_over(jk[0], jk[1], under, work=True)
        for k, m in enumerate(go.player_trim()):
            add("player", f"trim_{k}", sewn(m, jk[0], lifted), "cloth_accent", at, "cloth", 220, piece="jacket", density=0.9, two_sided=True, weights=w_sleeved(), work=True, seams=[])
    if "mason" in which:
        at = A["mason"]
        add("mason", "hair", crop(*hr.hair_mason(), _outer_head(), fair=True), "hair", at, "hair", 900, piece="hair", seams=SEAM_BACK, density=1.0, weights=w_head)
        bib, leg = go.mason_apron()
        add("mason", "bib", bib, "wraps", at, "leather", 230, piece="apron", density=0.95, over=[tunic[:2] + (0.009,), collar[:2] + (0.008,)], two_sided=True, weights=w_trunk(0.1), rim=0.0055, shade=0.80, seams=[],
            grid=lambda V: grid_low(V, 40, 44, 8, 9))
        add("mason", "leg", leg, "wraps", at, "leather", 340, piece="apron", mir=True, density=0.95, over=[trousers + (0.021,)], tucked=True, two_sided=True, weights=w_over_trousers(10, own=True), rim=0.0055, shade=0.80, seams=[],
            grid=lambda V: grid_low(V, *go.LEG_GRID))
        add("mason", "belt", go.mason_straps(), "wraps", at, "leather", 240, piece="apron", shade=0.55, density=0.7, two_sided=True, weights=lambda P, Q: _sash_w(P), seams=[])
        V, Q = go.mason_mantle()
        add("mason", "mantle", crop(V, Q, lambda C: sb.torso(mirror(C)) > 0.010), "cloth_accent", at, "cloth", 1750, piece="mantle", seams=SEAM_BACK + SEAM_SIDES, density=1.0, two_sided=True, weights=w_trunk(0.30, 6), holes=12)
    if "tide" in which:
        at = A["tide"]
        add("tide", "hair", crop(*hr.hair_tide(), _outer_head()), "hair", at, "hair", 830, piece="hair", seams=SEAM_BACK, density=0.95, weights=w_head,
            proxy=remeshed(*hr.hair_tide()[:2], 0.0028, _outer_head()))
        add("tide", "braid", hr.braid_tide(), "hair", at, "hair", 360, piece="hair", seams=[plane((0, -0.14, 0), (1, 0, 0), lambda P: P[:, 1] > -0.14)], density=0.85, weights=w_hair_chain)
        ct = go.tide_coat()
        under = [tunic[:2] + (0.0165,), collar] + arms
        add("tide", "coat", ct, "cloth_main", at, "cloth", 1850, piece="coat", seams=SEAM_SLEEVE, density=0.9, over=under, tucked=True, two_sided=True, weights=w_sleeved(), work=True, rim=0.0045, focus=f_elbow)
        for k, m in enumerate(go.tide_skirt()):
            add("tide", f"skirt_{'LR'[k]}", m, "cloth_main", at, "cloth", 430, piece="coat", density=0.8, tucked=True, over=[trousers + (0.033,)], post=behind_tails, two_sided=True, weights=w_over_trousers(24, own=True, knee=0.6), rim=0.0045, seams=[],
                grid=lambda V: grid_low(V, *go.SKIRT_GRID))
        lifted = lift_over(ct[0], ct[1], under, work=True)
        add("tide", "collar", sewn(go.tide_collar(), ct[0], lifted), "cloth_accent", at, "cloth", 250, piece="coat", density=0.8, two_sided=True, weights=w_sleeved(), work=True, seams=[])
    if "ember" in which:
        at = A["ember"]
        add("ember", "hair", crop(*hr.hair_ember(), _outer_head()), "hair", at, "hair", 1150, piece="hair", seams="auto", density=0.95, weights=w_head)
        add("ember", "band", crop(*hr.headband_ember(), _outer_head(0.001)), "cloth_accent", at, "cloth", 260, piece="hair", seams="auto", density=0.9, two_sided=True, weights=w_head)
        lay = list(go.ember_vest())
        raw = lay[1][0]
        lay[0] = (lift_over(lay[0][0], lay[0][1], [tunic[:2] + (0.010,), collar, trousers + (0.012,)]),) + tuple(lay[0][1:])
        lay[1] = (lift_over(lay[1][0], lay[1][1], [(lay[0][0], lay[0][1], 0.006), tunic[:2] + (0.012,)]),) + tuple(lay[1][1:])
        lay[0] = drop_hidden(lay[0][0], lay[0][1], lay[0][2], lay[1][:2])
        for k, m in enumerate(lay):
            add("ember", f"vest_{k}", m, "cloth_main", at, "cloth", (1080, 680)[k], piece="vest", seams=SEAM_SIDES, density=0.95, tucked=k == 0, two_sided=True,
                weights=(w_top_and_skirt(TUNIC_ARM), w_trunk(TUNIC_ARM))[k], rim=0.005, shade=(0.86, 1.06)[k])
        add("ember", "collar", go.ember_collar(), "cloth_accent", at, "cloth", 420, piece="vest", density=0.9, two_sided=True, seams="auto", weights=lambda P, Q: _collar_w(P))
        for k, m in enumerate(go.ember_trim()):
            add("ember", f"trim_{k}", sewn(m, raw, lay[1][0]), "cloth_accent", at, "cloth", 90, piece="vest", density=0.7, two_sided=True, seams=[], weights=w_trunk(TUNIC_ARM))
    if "vane" in which:
        at = A["vane"]
        add("vane", "hair", crop(*hr.hair_vane(), lambda C: (sh.head_only(C) > -0.0016) & (_hood_inner(C) < -0.0045)), "hair", at, "hair", 390, piece="hood", seams=SEAM_BACK, density=0.8, weights=w_head)
        add("vane", "hood", crop(*go.vane_hood()[:2], _hood_visible), "cloth_main", at, "cloth", 1000, piece="hood", seams=SEAM_BACK, density=0.95, two_sided=True, weights=lambda P, Q: _hood_w(P))
        add("vane", "scarf", go.vane_scarf(), "cloth_accent", at, "cloth", 720, piece="hood", seams=SEAM_BACK, density=0.9, two_sided=True, weights=lambda P, Q: _scarf_w(P, Q))
        sl = go.vane_sleeve()
        sv = lift_over(sl[0], sl[1], [tunic[:2] + (0.006,), arms[0][:2] + (0.016,)], work=True)
        mt = go.vane_mantle()
        mt = drop_hidden(mt[0], mt[1], mt[2] if len(mt) > 2 else {}, go.vane_scarf()[:2], 0.045)
        add("vane", "mantle", mt, "cloth_main", at, "cloth", 620, piece="robe", seams=SEAM_SIDES, density=0.9, over=[tunic, (sv, sl[1], 0.007), (sv * np.array([-1, 1, 1], F), sl[1][:, ::-1], 0.007)], two_sided=True,
            weights=w_trunk(0.30, 6, work=True), work=True, rim=0.0045)
        add("vane", "gusset", gusset(), "wraps", at, "cloth", 128, piece="robe", mir=True, shade=0.86, seams=[], density=0.6, two_sided=True, weights=w_arm)
        add("vane", "sleeve", (sv, sl[1], sl[2]), "wraps", at, "cloth", 520, piece="robe", mir=True, shade=0.86, seams=SEAM_SLEEVE[1:3], density=0.85, two_sided=True,
            weights=w_sleeved(loose=True), work=True, rim=0.004, grid=lambda V: go.tube_low(V, go.SLEEVE_GRID, sl[1]))
    if "dummy" in which:
        at = A["dummy"]
        add("dummy", "vest", go.dummy_vest(), "cloth_main", at, "cloth", 1900, piece="vest", seams=SEAM_SIDES, density=0.85, two_sided=True, weights=w_trunk(TUNIC_ARM, 5))
        add("dummy", "head", go.dummy_head(), "wraps", at, "wraps", 1050, piece="head", seams=SEAM_BACK, density=0.95, proxy=remeshed(*go.dummy_head()[:2]), weights=lambda P, Q: _hood_w(P))
        for k, m in enumerate(go.dummy_belts()):
            add("dummy", f"belt_{k}", m, "cloth_accent", at, "leather", 260, piece="vest", density=0.6, two_sided=True, seams=[], weights=w_trunk(TUNIC_ARM, 5))
    return out


TAIL_OUT = 0.032        # the free ends hang a little clear of the thigh, so a raised knee does not pass through them


def _collar_w(P):
    t = sstep(1.42, 1.52, P[:, 2])
    W = lp.rigid(P, chest=0.0)
    W[:, lp.ALL_BONES.index("chest")] = 1 - 0.75 * t
    W[:, lp.ALL_BONES.index("neck")] = 0.75 * t
    return W


def _scarf_w(P, Q):
    """The scarf lies on the shoulders (weights of the cape under it) and only its upper coil turns with the neck."""
    t = 0.6 * sstep(1.450, 1.530, P[:, 2])[:, None]
    W = w_trunk(0.30, 8)(P, Q) * (1 - t)
    W[:, lp.ALL_BONES.index("neck")] += t[:, 0]
    return W


def _hood_w(P):
    t = sstep(1.450, 1.560, P[:, 2])
    u = sstep(1.450, 1.500, P[:, 2])
    W = lp.rigid(P, chest=0.0)
    W[:, lp.ALL_BONES.index("head")] = t
    W[:, lp.ALL_BONES.index("neck")] = (1 - t) * u
    W[:, lp.ALL_BONES.index("chest")] = (1 - t) * (1 - u)
    return W
