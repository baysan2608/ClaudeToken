class_name AnimClipSampler
extends RefCounted
## Samples baked fighter clips straight from their Animation resources and blends any number of
## them with their own times and weights (normalised quaternion average). This is what makes the
## synced locomotion blend space possible: every gait is sampled at the same normalised phase, so
## walk/run/strafe/backpedal mix without foot pops and without an AnimationTree.
##
## Works on the rig's compact bone *slots* (FighterAnimRig.SLOTS), not on skeleton bone indices.
## Track maps are cached per Animation (all fighters share the imported resources). Usage:
##   begin(); add(anim, t, w); add(...); finish()  ->  rots[] / hips_pos, valid when total > 0.
## No allocations after the first use of a clip.

const _ROT := Animation.TYPE_ROTATION_3D
const _POS := Animation.TYPE_POSITION_3D

## Animation instance id -> PackedInt32Array of (track, slot) pairs, rotation tracks first in slot order.
static var _rot_maps := {}
## Animation instance id -> position track of the hips (or -1).
static var _pos_maps := {}

var rots: Array[Quaternion] = []
var hips_pos := Vector3.ZERO
var total := 0.0
var _n := 0
var _names := PackedStringArray()


func _init(slot_names: PackedStringArray = PackedStringArray()) -> void:
	_names = slot_names
	_n = slot_names.size()
	rots.resize(_n)


## Resolves and caches the track map of a clip (call at setup so the first use costs nothing).
func prepare(anim: Animation) -> void:
	var key := anim.get_instance_id()
	if _rot_maps.has(key):
		return
	var out := PackedInt32Array()
	var pos := -1
	for t in anim.get_track_count():
		var ty := anim.track_get_type(t)
		if ty != _ROT and ty != _POS:
			continue
		var s := _names.find(String(anim.track_get_path(t).get_concatenated_subnames()))
		if s < 0:
			continue
		if ty == _ROT:
			out.append(t)
			out.append(s)
		elif s == 0:
			pos = t
	_rot_maps[key] = out
	_pos_maps[key] = pos


func begin() -> void:
	total = 0.0
	hips_pos = Vector3.ZERO


## Adds one clip. `mask_from`: only slots >= mask_from plus slot 0 (the hips) are sampled
## (0 = everything); the leg slots are the last ones, so the gait-leg layer skips the arms.
func add(anim: Animation, t: float, w: float, mask_from: int = 0) -> void:
	var m: PackedInt32Array = _rot_maps[anim.get_instance_id()]
	var i := 0
	var n := m.size()
	if total <= 0.0:
		while i < n:
			var s := m[i + 1]
			if s >= mask_from or s == 0:
				rots[s] = anim.rotation_track_interpolate(m[i], t) * w
			i += 2
	else:
		while i < n:
			var s := m[i + 1]
			if s >= mask_from or s == 0:
				var q := anim.rotation_track_interpolate(m[i], t)
				var acc := rots[s]
				rots[s] = acc + q * (w if acc.dot(q) >= 0.0 else -w)
			i += 2
	var p: int = _pos_maps[anim.get_instance_id()]
	if p >= 0:
		hips_pos += anim.position_track_interpolate(p, t) * w
	total += w


func finish(mask_from: int = 0) -> void:
	if total <= 0.0:
		return
	hips_pos /= total
	rots[0] = rots[0].normalized()
	for s in range(maxi(mask_from, 1), _n):
		rots[s] = rots[s].normalized()
