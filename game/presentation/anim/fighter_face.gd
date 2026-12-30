class_name FighterFace
extends RefCounted
## What a face does besides blinking: it strains under a weight or a charge, winces when struck, breathes through the mouth when spent, watches the
## rival, and is pleased after a win, everybody in their own way. Eight numbers in 0..1 for fighter_surface.gdshaderinc, which bends the head with
## them; no texture, no blend shapes. Only from what the simulation shows anyway. Off beyond NEAR and on the lowest tier: then nothing is written.
##
##   brow   down and together (+), up in the middle (-)     squint  lower lid and cheek up, upper lid down
##   open   the mouth                                       corner  of the mouth out and up (+), down (-)
##   teeth  the upper lip drawn up beside the nose          skew    more on his left side (+), or on his right

const NEAR := 6.0                     # m from the camera
const PAIN := 0.25                    # s
const RATE := 9.0                     # 1/s, how fast a face changes ...
const RATE_PAIN := 40.0               # ... and how fast when struck
enum F { BROW, SQUINT, OPEN, CORNER, TEETH, SKEW }

const ATTENTION := [0.28, 0.18, 0.0, 0.0, 0.0, 0.0]
const STRAIN := [1.0, 0.75, 0.10, 0.45, 0.85, 0.0]
const HURT := [0.9, 1.0, 0.55, -0.55, 0.65, 0.45]
const SPENT := [-0.45, 0.10, 0.30, -0.15, 0.0, 0.0]
const LOST := [-0.8, 0.25, 0.18, -0.6, 0.0, 0.0]
## Winning: open and glad, content behind a beard, half a smile, all teeth, brows up as if it had been a breeze, hardly anything.
const PLEASED := {"player": [-0.30, 0.14, 0.10, 1.0, 0.0, 0.0], "mason": [0.10, 0.65, 0.0, 0.60, 0.0, 0.0], "tide": [-0.10, 0.30, 0.0, 0.70, 0.0, 0.8],
	"ember": [0.35, 0.60, 0.45, 1.0, 0.70, -0.3], "vane": [-0.9, 0.10, 0.0, 0.70, 0.0, -0.4], "warden": [-0.30, 0.55, 0.0, 0.25, 0.0, 0.0]}

var now := PackedFloat32Array([0, 0, 0, 0, 0, 0])
var on := false
var forced := []                      # a face held for a picture (tests, portraits)
var _want := PackedFloat32Array([0, 0, 0, 0, 0, 0])
var _pain := 0.0


func hurt() -> void:
	_pain = PAIN


func reset() -> void:
	now.fill(0.0)
	_pain = 0.0


## strain, spent 0..1; breath: sine of it, -1 out .. 1 in; mood: "" in a fight, else "won" or "lost".
func tick(dt: float, who: String, watching: bool, strain: float, spent: float, breath: float, mood: String) -> void:
	_pain = maxf(_pain - dt, 0.0)
	_want.fill(0.0)
	if not forced.is_empty():
		_mix(forced, 1.0)
		for i in 6:
			now[i] = _want[i]
		return
	if mood == "won":
		_mix(PLEASED.get(who, PLEASED.player), 1.0)
	elif mood == "lost":
		_mix(LOST, 1.0)
	else:
		if watching:
			_mix(ATTENTION, 1.0)
		if spent > 0.0:
			_mix(SPENT, spent)
			_want[F.OPEN] += 0.22 * spent * breath
		if strain > 0.0:
			_mix(STRAIN, strain)
	if _pain > 0.0:
		_mix(HURT, minf(_pain / PAIN * 2.0, 1.0))
	var k := 1.0 - exp(-(RATE_PAIN if _pain > PAIN * 0.5 else RATE) * dt)
	for i in 6:
		now[i] += (_want[i] - now[i]) * k


func _mix(face: Array, w: float) -> void:
	for i in 6:
		_want[i] = lerpf(_want[i], face[i], w)
