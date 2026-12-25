class_name StanceReaction
extends RefCounted
## Plays a full-body clip as a *difference* on top of the element stance the fighter is standing in.
##
## Hit, stagger, evade and fall clips are authored from the tall idle pose. Shown as they are, a
## fighter in a low stance first springs up to a full stand and only then recoils. Here the clip is
## measured against its own neutral frame (first, or last for getting up) and that difference is laid
## over the live stance: hips, spine and head as skeleton-space rotations, arms as local rotations,
## legs solved so the feet move only as far as the clip moves them.
##
## Because the difference is in skeleton space it can also be turned about the vertical axis, so one
## authored recoil works for a blow from any side (`yaw`).

const S := FighterAnimRig.S
## Clip -> neutral frame at its end instead of its start.
const CLIPS := {"hit_front": false, "hit_back": false, "hit_heavy": false, "stagger": false,
	"evade_l": false, "evade_r": false, "evade_back": false, "evade_fwd": false,
	"knockdown": false, "knockdown_fwd": false, "getup": true, "getup_fwd": true}
const MAX_RISE := 0.05               # m the hips may go above the stance (a hop, never standing up)

## The neutral frame of one clip, shared by every fighter.
class Neutral extends RefCounted:
	var loc: Array[Quaternion] = []          # local rotations
	var spine: Array[Quaternion] = []        # skeleton-space rotations of hips..head
	var foot: Array[Quaternion] = []         # skeleton-space rotations of the feet [L, R]
	var hips := Vector3.ZERO
	var ankle := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])

static var _cache := {}                      # Animation instance id -> Neutral

var neutral: Neutral = null
var yaw := 0.0
var rise := MAX_RISE
var _leg := LegIK.new()


## Builds the neutral frames of every clip in CLIPS the model has (at setup, so no hit ever pays for it).
static func prepare(ap: AnimationPlayer, sampler: AnimClipSampler, off: PackedVector3Array, root_q: Quaternion, root_p: Vector3) -> void:
	for c: String in CLIPS:
		if not ap.has_animation(c):
			continue
		var an := ap.get_animation(c)
		var key := an.get_instance_id()
		if _cache.has(key):
			continue
		sampler.prepare(an)
		sampler.begin()
		sampler.add(an, an.length if CLIPS[c] else 0.0, 1.0)
		sampler.finish()
		var n := Neutral.new()
		n.loc = sampler.rots.duplicate()
		n.hips = root_p + root_q * sampler.hips_pos
		var g := root_q * n.loc[S.HIPS]
		n.spine.append(g)
		for s in range(S.SPINE, S.HEAD + 1):
			g = g * n.loc[s]
			n.spine.append(g)
		for i in 2:
			var b := FighterAnimRig.LEGS_FROM + i * 4
			var gt := n.spine[0] * n.loc[b]
			var gs := gt * n.loc[b + 1]
			n.ankle[i] = n.hips + n.spine[0] * off[b] + gt * off[b + 1] + gs * off[b + 2]
			n.foot.append(gs * n.loc[b + 2])
		_cache[key] = n


static func neutral_of(an: Animation) -> Neutral:
	return _cache.get(an.get_instance_id())


## l: in = the clip's local rotations, out = the reaction over the stance. st, st_hips: the stance.
## Returns the hips position. w fades from the stance version (1) to the plain clip (0).
func apply(l: Array[Quaternion], hips: Vector3, st: Array[Quaternion], st_hips: Vector3, off: PackedVector3Array,
		root_q: Quaternion, root_p: Vector3, w: float) -> Vector3:
	var n := neutral
	var turn := Quaternion(Vector3.UP, yaw)
	var back := turn.inverse()
	# ---- clip legs first: they need the clip's own hips
	var c_hips := root_p + root_q * hips
	var c0 := root_q * l[S.HIPS]
	# ---- hips, spine, chest, neck, head
	var move := turn * (c_hips - n.hips)
	move.y = minf(move.y, rise)
	var g_hips := root_p + root_q * st_hips + move
	var gc := root_q                                # clip chain, stance chain, result chain (parents)
	var gs := root_q
	var gr := root_q
	var r0 := Quaternion.IDENTITY
	var s0 := Quaternion.IDENTITY
	for s in range(S.HIPS, S.HEAD + 1):
		var c := gc * l[s]
		var q := gs * st[s]
		var r := turn * (c * n.spine[s].inverse()) * back * q
		l[s] = _mix(l[s], gr.inverse() * r, w)
		gc = c
		gs = q
		gr = r
		if s == S.HIPS:
			r0 = r
			s0 = q
	# ---- arms: the clip's own flail, in each joint's parent space
	for s in range(S.SHO_L, S.HAND_R + 1):
		l[s] = _mix(l[s], l[s] * n.loc[s].inverse() * st[s], w)
	# ---- legs
	var st_h := root_p + root_q * st_hips
	for i in 2:
		var b := FighterAnimRig.LEGS_FROM + i * 4
		var ct := c0 * l[b]
		var cs := ct * l[b + 1]
		var cf := cs * l[b + 2]
		var c_ankle := c_hips + c0 * off[b] + ct * off[b + 1] + cs * off[b + 2]
		var qt := s0 * st[b]
		var qs := qt * st[b + 1]
		var ankle := st_h + s0 * off[b] + qt * off[b + 1] + qs * off[b + 2]
		var hip := g_hips + r0 * off[b]
		var knee := hip + qt * off[b + 1]
		_leg.solve(hip, knee, knee + qs * off[b + 2], qt, qs, ankle + turn * (c_ankle - n.ankle[i]))
		var foot := turn * (cf * n.foot[i].inverse()) * back * (qs * st[b + 2])
		l[b] = _mix(l[b], r0.inverse() * _leg.thigh_q, w)
		l[b + 1] = _mix(l[b + 1], _leg.thigh_q.inverse() * _leg.shin_q, w)
		l[b + 2] = _mix(l[b + 2], _leg.shin_q.inverse() * foot, w)
		l[b + 3] = _mix(l[b + 3], l[b + 3] * n.loc[b + 3].inverse() * st[b + 3], w)
	return hips.lerp(root_q.inverse() * (g_hips - root_p), w)


static func _mix(plain: Quaternion, over: Quaternion, w: float) -> Quaternion:
	return over.normalized() if w > 0.999 else plain.slerp(over.normalized(), w)
