class_name LocomotionBlender
extends RefCounted
## Synced locomotion blend space for the in-place gait clips (docs/ANIMATION.md):
##   stance (idle/element) <- speed -> walk <- speed -> run, and by direction relative to the
##   facing: forward / strafe_l / strafe_r / walk_back.
## All gaits share one normalised phase (the left foot touches down near 0 in every clip), so
## changing gait or direction never restarts a cycle. The phase advances at
## ground speed / blended stride, so the planted foot travels at ground speed (no skating).
## Weights are smoothed, so a sudden change of direction or lock-on cross-fades instead of popping.
## Fixed-size packed arrays only: no allocations while running.

enum C { IDLE, S_EARTH, S_WATER, S_FIRE, S_AIR, WALK, RUN, STRAFE_L, STRAFE_R, BACK, COUNT }
const CLIPS: Array[String] = ["idle", "stance_earth", "stance_water", "stance_fire", "stance_air",
	"walk", "run", "strafe_l", "strafe_r", "walk_back"]
const FIRST_GAIT := C.WALK
## Metres travelled per cycle by each gait clip (0 for stances).
const STRIDE: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 1.26, 3.30, 0.99, 0.99, 0.90]

const WEIGHT_RATE := 13.0       # 1/s, how fast clip weights follow their targets
const MOVE_START := 0.12        # m/s: below this the stance is shown alone
const MOVE_FULL := 0.70         # m/s: above this the gait is fully in
const RUN_FROM := 2.2           # m/s walk -> run blend range (sim: walk <= 1.8, run >= 4.0)
const RUN_TO := 3.8
const DIRECTIONAL_MAX := 3.2    # m/s: faster than this only the forward run is used
const RATE_MIN := 0.55          # cycles/s limits (a creeping step never freezes, a sprint never blurs)
const RATE_MAX := 2.05

var phase := 0.0
var speed := 0.0
var cycle_rate := 0.0
var stride_k := 1.0                     # longer legs, longer steps (FighterBuild), and a longer or shorter way of walking (FighterStyle)
var tempo := 1.0                        # pace of the stances
var gait_w := 0.0                       # total weight of the gait clips
var w := PackedFloat32Array()           # smoothed clip weights
var _tw := PackedFloat32Array()         # targets
var _t := PackedFloat32Array()          # loop clocks of the stances
var _len := PackedFloat32Array()        # clip lengths (0 = clip missing)
var _anims: Array[Animation] = []


func _init() -> void:
	w.resize(C.COUNT)
	_tw.resize(C.COUNT)
	_t.resize(C.COUNT)
	_len.resize(C.COUNT)
	_anims.resize(C.COUNT)
	w[C.IDLE] = 1.0


func bind(ap: AnimationPlayer, sampler: AnimClipSampler) -> void:
	for c in C.COUNT:
		if ap.has_animation(CLIPS[c]):
			_anims[c] = ap.get_animation(CLIPS[c])
			_len[c] = _anims[c].length
			sampler.prepare(_anims[c])


func reset(stance: int = C.IDLE) -> void:
	w.fill(0.0)
	w[stance] = 1.0
	gait_w = 0.0
	speed = 0.0


## Target weights for a ground velocity in the fighter's frame (x = toward the character's right,
## y = forward), written to `out`.
static func target_weights(vel: Vector2, stance: int, out: PackedFloat32Array) -> void:
	out.fill(0.0)
	var spd := vel.length()
	var moving := smoothstep(MOVE_START, MOVE_FULL, spd)
	out[stance] = 1.0 - moving
	if moving <= 0.0:
		return
	var a := absf(atan2(vel.x, vel.y)) / (PI * 0.5)     # 0 forward, 1 sideways, 2 backward
	var fwd := 0.0
	var side := 0.0
	var back := 0.0
	if a <= 1.0:
		side = smoothstep(0.15, 0.85, a)
		fwd = 1.0 - side
	else:
		back = smoothstep(0.15, 0.85, a - 1.0)
		side = 1.0 - back
	# Running is always forward (the sim faces the run direction); fade the directional set out.
	var dir_w := 1.0 - smoothstep(DIRECTIONAL_MAX - 0.6, DIRECTIONAL_MAX + 0.2, spd)
	fwd = lerpf(1.0, fwd, dir_w)
	var run_w := smoothstep(RUN_FROM, RUN_TO, spd)
	out[C.WALK] = moving * fwd * (1.0 - run_w)
	out[C.RUN] = moving * fwd * run_w
	out[C.STRAFE_L if vel.x < 0.0 else C.STRAFE_R] = moving * side * dir_w
	out[C.BACK] = moving * back * dir_w


func update(dt: float, vel: Vector2, stance: int) -> void:
	speed = vel.length()
	# Setting off from rest: start the cycle where the trailing foot is about to swing, so the
	# first visible motion is a step in the travel direction and not half a stance phase.
	if gait_w < 0.04 and speed > MOVE_START:
		phase = 0.56 if vel.x < -absf(vel.y) else 0.06
	target_weights(vel, stance, _tw)
	var k := 1.0 - exp(-WEIGHT_RATE * dt)
	var stride := 0.0
	gait_w = 0.0
	for c in C.COUNT:
		var x := w[c]
		x += (_tw[c] - x) * k
		if x < 0.002:
			x = 0.0
		w[c] = x
		if c >= FIRST_GAIT:
			gait_w += x
			stride += x * STRIDE[c]
		elif _len[c] > 0.0:
			_t[c] = fposmod(_t[c] + dt * tempo, _len[c])
	if gait_w > 1e-3:
		cycle_rate = clampf(speed * gait_w / (stride * stride_k), RATE_MIN, RATE_MAX)
		phase = fposmod(phase + cycle_rate * dt, 1.0)
	else:
		cycle_rate = 0.0


func clip_time(c: int) -> float:
	return phase * _len[c] if c >= FIRST_GAIT else _t[c]


## Feeds the current mix to the sampler. gaits_only: leave the stance out (gait legs under an
## upper-body action). min_w drops small contributions (a higher floor is the reduced detail level).
func sample(sampler: AnimClipSampler, gaits_only: bool, min_w: float, mask_from: int = 0) -> void:
	sampler.begin()
	for c in range(FIRST_GAIT if gaits_only else 0, C.COUNT):
		if w[c] > min_w and _len[c] > 0.0:
			sampler.add(_anims[c], clip_time(c), w[c], mask_from)
	sampler.finish(mask_from)


## The live element stance alone (what a reaction rides on). False when the clip is missing.
func sample_stance(sampler: AnimClipSampler, stance: int) -> bool:
	if _len[stance] <= 0.0:
		return false
	sampler.begin()
	sampler.add(_anims[stance], _t[stance], 1.0)
	sampler.finish()
	return true


func dominant() -> String:
	var best := 0
	for c in C.COUNT:
		if w[c] > w[best]:
			best = c
	return CLIPS[best]
