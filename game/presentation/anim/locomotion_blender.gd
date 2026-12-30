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

enum C { IDLE, S_EARTH, S_WATER, S_FIRE, S_AIR, REST, WALK, RUN, STRAFE_L, STRAFE_R, BACK, COUNT }
const CLIPS: Array[String] = ["idle", "stance_earth", "stance_water", "stance_fire", "stance_air", "rest",
	"walk", "run", "strafe_l", "strafe_r", "walk_back"]
const FIRST_GAIT := C.WALK
## Metres travelled per cycle by each gait clip (0 for stances).
const STRIDE: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.26, 3.30, 0.99, 0.99, 0.90]

## How each element walks at fighting distance (tools/blender/clips_ways.py), in place of walk, strafe_l, strafe_r, walk_back. Running is everybody's own.
const WAYS: Array[String] = ["earth", "water", "fire", "air"]
const WAY_STRIDE: Array[Array] = [[0.96, 0.60, 0.60, 0.86], [1.24, 1.24, 1.24, 1.06], [0.66, 0.62, 0.62, 0.60], [1.24, 1.20, 1.20, 1.08]]
const WAY_RATE: Array[float] = [3.0, 2.05, 3.3, 2.05]     # cycles/s at most: two short hops of Fire are over sooner than a crossing step
const WAY_START: Array[Array] = [[0.68, 0.18], [0.60, 0.10], [0.58, 0.58], [0.56, 0.06]]      # the foot on the side he goes to is about to leave the floor (left, right)
const WAY_FADE := 0.25          # s from one way into the next

## What the weight does when the speed changes faster than legs can (tools/blender/clips_moves.py); lies over the gaits for a moment.
enum A { START, STOP, CUT, TURN_L, TURN_R, COUNT }
const ACTS: Array[String] = ["start", "stop", "cut", "turn_l", "turn_r"]
const ACT_SWAP := 0.12          # s from one of them into the next
const ACT_DROP := 0.14          # s until one that is broken off is gone
const PLANTED := 0.13           # s into stop and cut: the foot stands, he is at his lowest; the same picture in both
const ACT_IN: Array[float] = [0.075, 0.10, 0.10, 0.07, 0.07]      # s
const ACT_OUT: Array[float] = [0.22, 0.24, 0.18, 0.16, 0.16]
const ACT_W: Array[float] = [0.95, 0.90, 0.90, 0.75, 0.75]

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
var way := -1                           # an element, or -1: the steps everybody shares
var _way_w := PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0])      # the shared steps, then one for each element; together 1
var _way_anims: Array[Animation] = []   # [element * 4 + gait]

var act := -1                           # ACTS, or -1
var act_t := 0.0
var act_k := 1.0                        # how much of it: a short walk needs less than a run
var act_w := 0.0                        # its share of the pose now
var _act_anims: Array[Animation] = []   # [element * A.COUNT + act]
var _act_anim: Animation = null
var _act_off := false
var _act_was: Animation = null          # the one before ...
var _act_was_t := 0.0
var _act_swap := 1.0                    # ... and how far he is out of it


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
	_way_anims.resize(16)
	for i in 16:
		var id := "%s_%s" % [CLIPS[_gait_of(i % 4)], WAYS[i >> 2]]
		_way_anims[i] = ap.get_animation(id) if ap.has_animation(id) else null
		if _way_anims[i] != null:
			sampler.prepare(_way_anims[i])

	_act_anims.resize(4 * A.COUNT)
	for i in _act_anims.size():
		var id := "%s_%s" % [ACTS[i % A.COUNT], WAYS[i / A.COUNT]]
		_act_anims[i] = ap.get_animation(id) if ap.has_animation(id) else null
		if _act_anims[i] != null:
			sampler.prepare(_act_anims[i])


## Some keep their hands elsewhere while they stand among people: rest_<outfit> in the place of rest.
func rest_as(ap: AnimationPlayer, sampler: AnimClipSampler, outfit: String) -> void:
	var id := "rest_" + outfit
	if not ap.has_animation(id):
		id = CLIPS[C.REST]
	if ap.has_animation(id):
		_anims[C.REST] = ap.get_animation(id)
		_len[C.REST] = _anims[C.REST].length
		sampler.prepare(_anims[C.REST])


## Begins one of ACTS in the manner of an element. What was under way goes over into it; a stop that becomes a turn goes on from the same picture.
func play_act(a: int, element: int, k: float = 1.0) -> void:
	var an := _act_anims[element * A.COUNT + a] if element * A.COUNT + a < _act_anims.size() else null
	if an == null:
		return
	_act_was = null
	_act_swap = 1.0
	if act >= 0 and act_w > 0.05:
		_act_was = _act_anim
		_act_was_t = act_t
		_act_swap = 0.0
	if act == A.STOP and a == A.CUT:
		act_t = minf(act_t, PLANTED)
		if act_w > 0.6:
			phase = 0.06                    # the right foot is the next to go, in the clip and in the run after it
	else:
		act_t = 0.0
	act = a
	act_k = k
	_act_off = false
	_act_anim = an


## Something else takes the body, or he runs on after all.
func drop_act() -> void:
	_act_off = true


func _tick_act(dt: float) -> void:
	if act < 0:
		return
	act_t += dt
	_act_was_t += dt
	_act_swap = minf(_act_swap + dt / ACT_SWAP, 1.0)
	var want := 0.0 if _act_off else ACT_W[act] * act_k * smoothstep(0.0, ACT_OUT[act], _act_anim.length - act_t)
	act_w = minf(act_w + dt / ACT_IN[act] * (0.6 if act_t < 0.04 and act != A.START else 1.0), want) if want > act_w else maxf(want, act_w - dt / ACT_DROP)
	if act_t >= _act_anim.length and act_w <= 0.0 or _act_off and act_w <= 0.0:
		act = -1
		act_w = 0.0


static func _gait_of(i: int) -> int:
	return C.WALK if i == 0 else C.STRAFE_L + i - 1


## 0 walk, 1 and 2 strafe, 3 back; -1: nothing an element has a way of its own for.
static func _way_slot(c: int) -> int:
	return 0 if c == C.WALK else (c - C.STRAFE_L + 1 if c >= C.STRAFE_L else -1)


func reset(stance: int = C.IDLE) -> void:
	w.fill(0.0)
	w[stance] = 1.0
	_way_w.fill(0.0)
	_way_w[way + 1] = 1.0
	gait_w = 0.0
	speed = 0.0
	act = -1
	act_w = 0.0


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
	_tick_act(dt)
	if _way_w[way + 1] < 1.0:
		if gait_w < 0.04:
			_way_w.fill(0.0)
			_way_w[way + 1] = 1.0
		else:
			var left := 1.0 - _way_w[way + 1]
			var keep := maxf(left - dt / WAY_FADE, 0.0) / left
			for i in 5:
				_way_w[i] = _way_w[i] * keep if i != way + 1 else 1.0 - left * keep
	# Setting off from rest: start the cycle where the trailing foot is about to swing, so the
	# first visible motion is a step in the travel direction and not half a stance phase.
	if gait_w < 0.04 and speed > MOVE_START:
		phase = (0.56 if vel.x < -absf(vel.y) else 0.06) if way < 0 else WAY_START[way][0 if vel.x <= 0.0 else 1]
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
			stride += x * _stride(c)
		elif _len[c] > 0.0:
			_t[c] = fposmod(_t[c] + dt * tempo, _len[c])
	if gait_w > 1e-3:
		var rate_max := lerpf(RATE_MAX, WAY_RATE[way], _way_w[way + 1]) if way >= 0 else RATE_MAX
		cycle_rate = clampf(speed * gait_w / (stride * stride_k), RATE_MIN, rate_max)
		phase = fposmod(phase + cycle_rate * dt * (1.0 - act_w if act == A.STOP or act == A.CUT and act_t < PLANTED else 1.0), 1.0)      # (the legs under a braking step wait)
	else:
		cycle_rate = 0.0


func _stride(c: int) -> float:
	var k := _way_slot(c)
	if k < 0:
		return STRIDE[c]
	var m := STRIDE[c] * _way_w[0]
	for e in 4:
		if _way_w[e + 1] > 0.0:
			m += WAY_STRIDE[e][k] * _way_w[e + 1]
	return m


func clip_time(c: int) -> float:
	return phase * _len[c] if c >= FIRST_GAIT else _t[c]


## Feeds the current mix to the sampler. gaits_only: leave the stance out (gait legs under an
## upper-body action). min_w drops small contributions (a higher floor is the reduced detail level).
func sample(sampler: AnimClipSampler, gaits_only: bool, min_w: float, mask_from: int = 0) -> void:
	sampler.begin()
	var over := 0.0 if gaits_only else act_w
	for c in range(FIRST_GAIT if gaits_only else 0, C.COUNT):
		if w[c] > min_w and _len[c] > 0.0:
			var k := _way_slot(c)
			if k < 0 or _way_w[0] >= 1.0:
				sampler.add(_anims[c], clip_time(c), w[c] * (1.0 - over), mask_from)
				continue
			for i in 5:
				var x := w[c] * _way_w[i]
				if x <= min_w and _way_w[i] < 1.0:
					continue
				var an := _anims[c] if i == 0 or _way_anims[i * 4 - 4 + k] == null else _way_anims[i * 4 - 4 + k]
				sampler.add(an, phase * an.length, x * (1.0 - over), mask_from)
	if over > 0.0 and sampler.total > 0.0:
		var share := over * sampler.total / (1.0 - over)
		sampler.add(_act_anim, minf(act_t, _act_anim.length), share * _act_swap, mask_from)
		if _act_swap < 1.0:
			sampler.add(_act_was, minf(_act_was_t, _act_was.length), share * (1.0 - _act_swap), mask_from)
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
