class_name LowStep
extends RefCounted
## How each element steps between two blows: low, instead of coming up to the walk everybody shares. Numbers laid over the present gaits and
## stances (FighterAnimRig), so it costs no clips. FighterView holds it for HOLD seconds after a blow or while something is coming.
##
##   hips  m over the floor the hips come up to at most (5 cm above the stance the blows are thrown from)
##   width m, each foot further out (-: they cross)    step  length of a stride    lean  rad forward    heel  rad, up on the balls
##   roll  rad, the chest rolls from foot to foot      yaw   rad, ... and turns     thud  m, the hips give at every step    bob  m, ... or spring

const HOLD := 1.2                     # s
const FADE_IN := 0.16                 # s
const FADE_OUT := 0.7                 # s
const MAX_DROP := 0.30                # m
const WAYS: Array[Dictionary] = [
	{"hips": 0.715, "width": 0.045, "step": 0.86, "lean": 0.05, "heel": 0.0, "roll": 0.035, "yaw": 0.0, "thud": 0.020, "bob": 0.0},     # Earth: heavy flat steps
	{"hips": 0.775, "width": -0.075, "step": 1.0, "lean": 0.02, "heel": 0.0, "roll": 0.085, "yaw": 0.13, "thud": 0.0, "bob": 0.0},      # Water: crossing, the chest rolls
	{"hips": 0.780, "width": -0.01, "step": 0.84, "lean": 0.10, "heel": 0.20, "roll": 0.02, "yaw": 0.04, "thud": 0.0, "bob": 0.016},    # Fire: on the balls of the feet
	{"hips": 0.815, "width": -0.045, "step": 1.0, "lean": -0.02, "heel": 0.24, "roll": 0.045, "yaw": 0.17, "thud": 0.0, "bob": 0.0}]    # Air: circling, the shoulders lead the way round

var w := 0.0
var hips := 0.8
var width := 0.0
var step := 1.0
var lean := 0.0
var heel := 0.0
var roll := 0.0                       # results of the step he is in
var yaw := 0.0
var give := 0.0
var _on := -1
var _roll := 0.0
var _yaw := 0.0
var _thud := 0.0
var _bob := 0.0


func reset() -> void:
	w = 0.0
	_on = -1


## element, target: from FighterView; phase, gait_w: of the LocomotionBlender; side: + when he goes to his right.
func tick(dt: float, element: int, target: float, phase: float, gait_w: float, side: float) -> void:
	w = move_toward(w, target, dt / (FADE_IN if target > w else FADE_OUT))
	if w < 0.004:
		_on = -1
		roll = 0.0
		yaw = 0.0
		give = 0.0
		return
	var d := WAYS[element]
	var k := 1.0 if _on < 0 else 1.0 - exp(-8.0 * dt)          # another element: over into its way
	_on = element
	hips = lerpf(hips, d.hips, k)
	width = lerpf(width, d.width, k)
	step = lerpf(step, d.step, k)
	lean = lerpf(lean, d.lean, k)
	heel = lerpf(heel, d.heel, k)
	_roll = lerpf(_roll, d.roll, k)
	_yaw = lerpf(_yaw, d.yaw, k)
	_thud = lerpf(_thud, d.thud, k)
	_bob = lerpf(_bob, d.bob, k)
	var a := phase * TAU
	var s := w * gait_w
	roll = _roll * sin(a) * s
	yaw = (_yaw * cos(a) * 0.6 - _yaw * clampf(side, -1.0, 1.0) * 0.7) * s
	var down := maxf(cos(2.0 * a), 0.0)                        # both feet meet the floor near phase 0 and 0.5
	give = (_bob * absf(sin(a * 2.0)) - _thud * down * down) * s
