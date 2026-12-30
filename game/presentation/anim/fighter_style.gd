class_name FighterStyle
extends RefCounted
## How somebody carries himself, as numbers laid over the shared clips (Rivals.DEFS.<id>.style). FighterAnimRig reads it after the
## transition, so nothing of it is ever blended into a strike: `w` fades out as soon as an attack is prepared and wind-ups stay
## what they are for everyone.
##
##   width   m, each foot further out             hips    m, the hips lower (-) or higher
##   lean    rad, the trunk forward (+)           chin    rad, the chin down (+)
##   hands   rad, the upper arms further down (+) spread  rad, the elbows out from the body
##   elbow   rad, the arms more bent (+) or straighter
##   heel    rad, up on the balls of the feet
##   roll    rad, the hips roll and turn          shift   m, ... and travel from foot to foot
##   bounce  m, on the spot                       drift   rad, the hands float
##   pulse   1/s of all of these                  tempo   pace of the stance clips
##   step    length of a stride                   settle  time it takes to be at rest again after a strike
## What a rival adds to the steps of the element, by outfit: rock rad, the trunk leans from foot to foot (weave: twice a round), bob m, up and down
## twice a round, dip m, down with each foot, step: longer or shorter, high: how much of `hips` is left while he walks.
const ACCENT := {"mason": {"rock": 0.075, "dip": 0.022, "step": 1.06}, "tide": {"rock": -0.11, "step": 1.16}, "ember": {"weave": 0.10, "bob": 0.017, "step": 0.88},
	"vane": {"rock": 0.05, "bob": 0.012, "step": 1.06}, "warden": {"step": 1.18, "high": 0.35}}
const FADE_OUT := 0.10                # s
const FADE_IN := 0.35

var w := 0.0
var arm_w := 0.0                     # the same for the hands: they are left alone where they swing
var hands_own := false               # the clip on screen is this rival's own: it says where the hands are
var _hands_w := 1.0
var width := 0.0
var lean := 0.0
var chin := 0.0
var elbow := 0.0
var heel := 0.0
var settle := 1.0
var step := 1.0
var tempo := 1.0
var accent := {}
var rock := 0.0                       # result: rad, the trunk to a side
var shift := Vector3.ZERO            # result: where the pelvis is moved
var roll_q := Quaternion.IDENTITY    # result: how the hips are turned
var rolls := false
var _hips := 0.0
var _hands := 0.0
var _spread := 0.0
var _roll := 0.0
var _shift := 0.0
var _bounce := 0.0
var _drift := 0.0
var _pulse := 1.0
var _t := 0.0


func wear(d: Dictionary) -> void:
	width = d.get("width", 0.0)
	_hips = d.get("hips", 0.0)
	lean = d.get("lean", 0.0)
	chin = d.get("chin", 0.0)
	_hands = d.get("hands", 0.0)
	_spread = d.get("spread", 0.0)
	elbow = d.get("elbow", 0.0)
	heel = d.get("heel", 0.0)
	_roll = d.get("roll", 0.0)
	_shift = d.get("shift", 0.0)
	_bounce = d.get("bounce", 0.0)
	_drift = d.get("drift", 0.0)
	_pulse = d.get("pulse", 1.0)
	tempo = d.get("tempo", 1.0)
	step = d.get("step", 1.0)
	settle = d.get("settle", 1.0)
	rolls = false
	w = 0.0


## gait_w: how much he is walking or running at all, swing: how much of that is a gait in which the arms swing by his sides.
func tick(dt: float, target: float, gait_w: float, swing: float, phase: float) -> void:
	w = move_toward(w, target, dt / (FADE_OUT if target < w else FADE_IN))
	_t += dt * _pulse
	_hands_w = move_toward(_hands_w, 0.0 if hands_own else 1.0, dt / FADE_OUT)
	arm_w = w * (1.0 - clampf(swing, 0.0, 1.0)) * _hands_w
	if w < 0.004:
		shift = Vector3.ZERO
		rolls = false
		rock = 0.0
		return
	var still := w * (1.0 - 0.75 * clampf(gait_w, 0.0, 1.0))
	var a := _t * TAU
	var b := absf(sin(a * 0.5))                 # off the floor softly, down sharply
	shift = Vector3(_shift * sin(a) * still, _hips * w + (_bounce * (b - 0.6) - _shift * 0.30 * cos(2.0 * a)) * still, 0.0)
	rock = 0.0
	if not accent.is_empty() and gait_w > 0.01:
		var g := w * minf(gait_w, 1.0)
		var p := phase * TAU
		rock = (accent.get("rock", 0.0) * sin(p) + accent.get("weave", 0.0) * sin(2.0 * p)) * g
		shift.y += (accent.get("bob", 0.0) * cos(2.0 * p) - accent.get("dip", 0.0) * pow(maxf(cos(2.0 * p), 0.0), 3.0) - _hips * (1.0 - accent.get("high", 1.0))) * g
	rolls = _roll != 0.0
	if rolls:
		roll_q = Quaternion(Vector3.UP, _roll * 1.2 * cos(a) * still) * Quaternion(Vector3(0, 0, 1), -_roll * sin(a) * still)


## Rotation of an upper arm, in skeleton space.
func arm(left: bool) -> Quaternion:
	var side := 1.0 if left else -1.0
	var d := _drift * sin(_t * TAU + (0.0 if left else 2.2))
	return Quaternion(Vector3(0, 0, 1), side * (_spread * lerpf(w, arm_w, 0.5) + 0.5 * d * arm_w)) * Quaternion(Vector3(1, 0, 0), (_hands + d) * arm_w)
