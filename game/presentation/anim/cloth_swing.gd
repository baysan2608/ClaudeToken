class_name ClothSwing
extends RefCounted
## What moves the free edges of a fighter's clothes: two damped springs, one for the left half of the body and one for the right, that lean
## against the air (the court's wind less the speed of that hip) and swing on when the body stops. World space, metres at a hem that hangs free.
## Two more, stiffer, for the wide cloth round the shins, which goes through the air by itself in every step.
## The vertex shader (fighter_swing.gdshaderinc) does the rest: how free each vertex is lies in COLOR.a (fighter_post_import.gd).
##   step(hip_l, hip_r, dt)   once per picture with the clock of the fight: not at all while the world is held
##   step_legs(shin_l, shin_r, dt)   after it
##   blow(dir, k)             a gust, a hit: k = 1 throws every hem up
##   left, right, leg_l, leg_r, tip()   what to tell the shader; wind_now: the same air for the sash (FighterSecondaryMotion)

const STIFF := 130.0
const DAMP := 9.0
const LIMIT := 0.42                       # m
const PER_MS := 0.055                     # m of lean per m/s of air, while there is little of it
const LEAN_MAX := 0.36                    # m that no air reaches: the more it leans, the more of the wind goes by. The spring may overshoot it
const LEG_STIFF := 260.0
const LEG_DAMP := 15.0
const TIP_LAG := 0.07                     # s by which the end of a panel is late
const TELEPORT := 1.2                     # m in one picture
const WAY := Vector3(0.914, 0.0, -0.406)  # the court's wind, as the banners have it (env_cloth.gdshader)
const BREEZE := 0.9                       # m/s of it for a court's `wind` of 1
const H := 1.0 / 58.0

var wind := 1.0                           # ArenaView.THEMES[..].wind
var wet := 0.0                            # soaked cloth is heavy and clings
var left := Vector3.ZERO
var right := Vector3.ZERO
var leg_l := Vector3.ZERO
var leg_r := Vector3.ZERO
var updraft := 0.0                        # m/s from below: the air a glider lies on
var _up := 0.0
var wind_now := Vector3.ZERO
var flutter := 0.0                        # m, the small wave that runs down a hem
var time := 0.0
var _v_l := Vector3.ZERO
var _v_r := Vector3.ZERO
var _at_l := Vector3.INF
var _at_r := Vector3.INF
var _v_leg_l := Vector3.ZERO
var _v_leg_r := Vector3.ZERO
var _shin_l := Vector3.INF
var _shin_r := Vector3.INF
var _late := Vector3.ZERO                 # where the ends of the panels are
var _air := Vector3.ZERO                  # a gust that is still blowing, m/s


func reset() -> void:
	left = Vector3.ZERO
	right = Vector3.ZERO
	_v_l = Vector3.ZERO
	_v_r = Vector3.ZERO
	_at_l = Vector3.INF
	_at_r = Vector3.INF
	leg_l = Vector3.ZERO
	leg_r = Vector3.ZERO
	_v_leg_l = Vector3.ZERO
	_v_leg_r = Vector3.ZERO
	_shin_l = Vector3.INF
	_shin_r = Vector3.INF
	_late = Vector3.ZERO
	_air = Vector3.ZERO
	_up = 0.0
	updraft = 0.0
	flutter = 0.0


func blow(dir: Vector3, k: float) -> void:
	_v_l += dir * 3.2 * k
	_v_r += dir * 3.2 * k
	_air = (_air + dir * 5.0 * k).limit_length(9.0)


func step(hip_l: Vector3, hip_r: Vector3, dt: float) -> void:
	if dt <= 1e-5:
		return
	time += dt
	var vel_l := Vector3.ZERO
	var vel_r := Vector3.ZERO
	if _at_l != Vector3.INF and hip_l.distance_squared_to(_at_l) < TELEPORT * TELEPORT:
		vel_l = (hip_l - _at_l) / dt
		vel_r = (hip_r - _at_r) / dt
	_at_l = hip_l
	_at_r = hip_r
	_air *= exp(-5.0 * dt)
	wind_now = WAY * BREEZE * wind * (0.85 + 0.55 * sin(time * 1.3) * sin(time * 0.53 + 1.0) + 0.15 * sin(time * 3.1)) + _air
	_up = lerpf(_up, updraft, 1.0 - exp(-7.0 * dt))
	if _up > 0.05:
		wind_now.y += _up * (0.85 + 0.15 * sin(time * 9.0))
	var heavy := 1.0 - 0.62 * wet
	var steps := clampi(ceili(dt / H), 1, 4)
	var h := dt / steps
	var want_l := _lean(wind_now - vel_l) * heavy
	var want_r := _lean(wind_now - vel_r) * heavy
	for i in steps:
		_v_l += ((want_l - left) * STIFF - _v_l * DAMP) * h
		left = (left + _v_l * h).limit_length(LIMIT)
		_v_r += ((want_r - right) * STIFF - _v_r * DAMP) * h
		right = (right + _v_r * h).limit_length(LIMIT)
	_late = _late.lerp((left + right) * 0.5, 1.0 - exp(-dt / TIP_LAG))
	var gale := maxf((wind_now - vel_l).length(), (wind_now - vel_r).length())
	flutter = lerpf(flutter, clampf(gale * 0.0028, 0.0, 0.016) * heavy, 1.0 - exp(-10.0 * dt))


func step_legs(shin_l: Vector3, shin_r: Vector3, dt: float) -> void:
	if dt <= 1e-5:
		return
	var vel_l := Vector3.ZERO
	var vel_r := Vector3.ZERO
	if _shin_l != Vector3.INF and shin_l.distance_squared_to(_shin_l) < TELEPORT * TELEPORT:
		vel_l = (shin_l - _shin_l) / dt
		vel_r = (shin_r - _shin_r) / dt
	_shin_l = shin_l
	_shin_r = shin_r
	var heavy := 1.0 - 0.75 * wet
	var steps := clampi(ceili(dt / H), 1, 4)
	var h := dt / steps
	var want_l := _lean(wind_now - vel_l) * heavy
	var want_r := _lean(wind_now - vel_r) * heavy
	for i in steps:
		_v_leg_l += ((want_l - leg_l) * LEG_STIFF - _v_leg_l * LEG_DAMP) * h
		leg_l = (leg_l + _v_leg_l * h).limit_length(LIMIT)
		_v_leg_r += ((want_r - leg_r) * LEG_STIFF - _v_leg_r * LEG_DAMP) * h
		leg_r = (leg_r + _v_leg_r * h).limit_length(LIMIT)


## How far the end of a panel is behind what it hangs from, m.
func tip() -> Vector3:
	return (_late - (left + right) * 0.5).limit_length(0.2)


static func _lean(air: Vector3) -> Vector3:
	var pace := air.length()
	var want := air * (LEAN_MAX * (1.0 - exp(-pace * PER_MS / LEAN_MAX)) / maxf(pace, 1e-4))
	want.y *= 0.45                            # falling lifts a skirt, rising only presses it down
	return want
