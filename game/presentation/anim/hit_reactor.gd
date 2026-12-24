class_name HitReactor
extends RefCounted
## Physical hit reactions as additive spring-dampers (presentation only: the sim already moved the
## fighter and chose the stun). Torso, head and arms are axis-angle Vector3 springs in the fighter's
## skeleton space (+Z forward, +Y up, +X the character's left); the pelvis is a positional spring in
## metres. A hit kicks the springs' velocity, so the pelvis is shoved along the blow over planted
## feet, the torso tips with it, the head whips a beat later and the arms trail; everything rings out
## in about half a second. Blocks give a short, stiff recoil. Springs are semi-implicit with a hard
## clamp, so the energy is bounded whatever happens.

const W_TORSO := TAU * 2.6            # rad/s spring frequencies and damping ratios
const Z_TORSO := 0.45
const W_HEAD := TAU * 2.1
const Z_HEAD := 0.38
const W_ARM := TAU * 2.3
const Z_ARM := 0.42
const W_PELVIS := TAU * 2.4
const Z_PELVIS := 0.55
const W_FOLD := TAU * 1.9             # elbows giving way under a blocked blow
const Z_FOLD := 0.60
const MAX_ANGLE := 0.60               # rad, hard clamp per rotational spring
const MAX_PELVIS := 0.13              # m
const HEAD_DELAY := 0.045             # s, the head lags the torso (whiplash)
const SUBSTEP := 1.0 / 60.0

var torso := Vector3.ZERO
var torso_v := Vector3.ZERO
var head := Vector3.ZERO
var head_v := Vector3.ZERO
var arm_l := Vector3.ZERO
var arm_l_v := Vector3.ZERO
var arm_r := Vector3.ZERO
var arm_r_v := Vector3.ZERO
var pelvis := Vector3.ZERO
var pelvis_v := Vector3.ZERO
var fold := 0.0                       # rad the elbows close (both arms)
var fold_v := 0.0
var awake := false
var last_kind := ""
var _pending_head := Vector3.ZERO
var _pending_t := -1.0


## Axis that tips the +Y "up" of a bone toward `dir` (horizontal, skeleton space).
static func tip_axis(dir: Vector3) -> Vector3:
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length_squared() < 1e-6:
		d = Vector3(0, 0, -1)
	return Vector3.UP.cross(d.normalized())


## dir: direction the blow travels (attacker -> victim), skeleton space. strength about 0.3..1.2.
func hit(dir: Vector3, strength: float) -> void:
	var s := clampf(strength, 0.0, 1.4)
	var ax := tip_axis(dir)
	var lateral := clampf(dir.x, -1.0, 1.0)   # +: the blow travels toward the character's left
	torso_v += ax * (5.2 * s) + Vector3.UP * (lateral * 2.4 * s)
	_pending_head += ax * (4.6 * s) + Vector3.UP * (lateral * 3.4 * s)
	_pending_t = HEAD_DELAY
	# The arms lag behind the torso (thrown the other way) and flare outward a little.
	arm_l_v += -ax * (5.5 * s) + Vector3(0, 0, 1) * (2.6 * s)
	arm_r_v += -ax * (5.5 * s) + Vector3(0, 0, -1) * (2.6 * s)
	pelvis_v += Vector3(dir.x, 0.0, dir.z) * (1.35 * s) + Vector3(0, -0.5 * s, 0)
	last_kind = "hit"
	awake = true


## A guarded blow: a shove back into the stance, both forearms absorb it, no head whip. `heavy`
## (0..1, from the balance lost) turns the short tap of a light block into a real one: the body is
## driven back a hand's width, the torso tips and the forearms are pushed in to the chest.
func block(dir: Vector3, strength: float, heavy: float = 0.0) -> void:
	var s := clampf(strength, 0.0, 1.0)
	var h := clampf(heavy, 0.0, 1.0)
	var ax := tip_axis(dir)
	torso_v += ax * (2.8 * s + 3.4 * h)
	head_v += -ax * (1.4 * s + 1.6 * h)        # the chin tucks
	arm_l_v += ax * (4.2 * s + 2.4 * h)
	arm_r_v += ax * (4.2 * s + 2.4 * h)
	fold_v += 2.4 * s + 10.5 * h
	pelvis_v += Vector3(dir.x, 0.0, dir.z) * (1.15 * s + 1.0 * h) + Vector3(0, -0.55 * s, 0)
	last_kind = "block"
	awake = true


## The body slamming down at the end of a knockdown: a small bounce of pelvis, chest, head, arms.
func slam(strength: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	pelvis_v += Vector3(0, 0.75 * s, 0)
	torso_v += Vector3(2.4 * s, 0, 0)
	_pending_head += Vector3(3.4 * s, 0, 0)
	_pending_t = 0.03
	arm_l_v += Vector3(-2.6 * s, 0, 2.0 * s)
	arm_r_v += Vector3(-2.6 * s, 0, -2.0 * s)
	last_kind = "slam"
	awake = true


## The fighter's model was turned by `yaw` under the reaction: keeps the springs' direction in the world.
func turn(yaw: float) -> void:
	if not awake or absf(yaw) < 1e-5:
		return
	torso = torso.rotated(Vector3.UP, yaw)
	torso_v = torso_v.rotated(Vector3.UP, yaw)
	head = head.rotated(Vector3.UP, yaw)
	head_v = head_v.rotated(Vector3.UP, yaw)
	pelvis = pelvis.rotated(Vector3.UP, yaw)
	pelvis_v = pelvis_v.rotated(Vector3.UP, yaw)
	_pending_head = _pending_head.rotated(Vector3.UP, yaw)


func reset() -> void:
	torso = Vector3.ZERO
	torso_v = Vector3.ZERO
	head = Vector3.ZERO
	head_v = Vector3.ZERO
	arm_l = Vector3.ZERO
	arm_l_v = Vector3.ZERO
	arm_r = Vector3.ZERO
	arm_r_v = Vector3.ZERO
	pelvis = Vector3.ZERO
	pelvis_v = Vector3.ZERO
	fold = 0.0
	fold_v = 0.0
	_pending_head = Vector3.ZERO
	_pending_t = -1.0
	awake = false


## Potential + kinetic measure (rad^2 scale); used to put the reactor to sleep and by the tests.
func energy() -> float:
	return (torso.length_squared() + head.length_squared() + arm_l.length_squared() + arm_r.length_squared()
		+ pelvis.length_squared() * 10.0 + fold * fold + fold_v * fold_v * 0.004
		+ (torso_v.length_squared() + head_v.length_squared() + arm_l_v.length_squared() + arm_r_v.length_squared()
		+ pelvis_v.length_squared() * 10.0) * 0.004)


func step(dt: float) -> void:
	if not awake:
		return
	var left := clampf(dt, 0.0, 0.1)
	if _pending_t >= 0.0:
		_pending_t -= left
		if _pending_t < 0.0:
			head_v += _pending_head
			_pending_head = Vector3.ZERO
	while left > 1e-6:
		var h := minf(left, SUBSTEP)
		left -= h
		torso_v += (torso * (-W_TORSO * W_TORSO) - torso_v * (2.0 * Z_TORSO * W_TORSO)) * h
		torso += torso_v * h
		head_v += (head * (-W_HEAD * W_HEAD) - head_v * (2.0 * Z_HEAD * W_HEAD)) * h
		head += head_v * h
		arm_l_v += (arm_l * (-W_ARM * W_ARM) - arm_l_v * (2.0 * Z_ARM * W_ARM)) * h
		arm_l += arm_l_v * h
		arm_r_v += (arm_r * (-W_ARM * W_ARM) - arm_r_v * (2.0 * Z_ARM * W_ARM)) * h
		arm_r += arm_r_v * h
		pelvis_v += (pelvis * (-W_PELVIS * W_PELVIS) - pelvis_v * (2.0 * Z_PELVIS * W_PELVIS)) * h
		pelvis += pelvis_v * h
		fold_v += (fold * (-W_FOLD * W_FOLD) - fold_v * (2.0 * Z_FOLD * W_FOLD)) * h
		fold += fold_v * h
	torso = torso.limit_length(MAX_ANGLE)
	head = head.limit_length(MAX_ANGLE)
	arm_l = arm_l.limit_length(MAX_ANGLE)
	arm_r = arm_r.limit_length(MAX_ANGLE)
	pelvis = pelvis.limit_length(MAX_PELVIS)
	fold = clampf(fold, -0.15, MAX_ANGLE)
	fold_v = clampf(fold_v, -14.0, 14.0)
	torso_v = torso_v.limit_length(12.0)
	head_v = head_v.limit_length(12.0)
	arm_l_v = arm_l_v.limit_length(12.0)
	arm_r_v = arm_r_v.limit_length(12.0)
	pelvis_v = pelvis_v.limit_length(3.0)
	if _pending_t < 0.0 and energy() < 2e-6:
		reset()


static func quat(v: Vector3, frac: float = 1.0) -> Quaternion:
	var a := v.length()
	if a < 1e-5:
		return Quaternion.IDENTITY
	return Quaternion(v / a, a * frac)
