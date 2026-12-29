class_name ClothSwing
extends RefCounted
## What moves the free edges of a fighter's clothes: two damped springs, one for the left half of the body and one for the right, that lean
## against the air (the court's wind less the speed of that hip) and swing on when the body stops. World space, metres at a hem that hangs free.
## The vertex shader (fighter_surface.gdshaderinc) does the rest: how free each vertex is lies in COLOR.a (fighter_post_import.gd).
##   step(hip_l, hip_r, dt)   once per picture with the clock of the fight: not at all while the world is held
##   blow(dir, k)             a gust, a hit: k = 1 throws every hem up
##   left, right              what to tell the shader; wind_now: the same air for the sash (FighterSecondaryMotion)

const STIFF := 130.0
const DAMP := 9.0
const LIMIT := 0.42                       # m
const PER_MS := 0.052                     # m of lean per m/s of air
const LEAN_MAX := 0.32                    # m the air alone can do; the spring may overshoot it
const TELEPORT := 1.2                     # m in one picture
const WAY := Vector3(0.914, 0.0, -0.406)  # the court's wind, as the banners have it (env_cloth.gdshader)
const BREEZE := 0.9                       # m/s of it for a court's `wind` of 1
const H := 1.0 / 58.0

var wind := 1.0                           # ArenaView.THEMES[..].wind
var wet := 0.0                            # soaked cloth is heavy and clings
var left := Vector3.ZERO
var right := Vector3.ZERO
var wind_now := Vector3.ZERO
var flutter := 0.0                        # m, the small wave that runs down a hem
var time := 0.0
var _v_l := Vector3.ZERO
var _v_r := Vector3.ZERO
var _at_l := Vector3.INF
var _at_r := Vector3.INF
var _air := Vector3.ZERO                  # a gust that is still blowing, m/s


func reset() -> void:
	left = Vector3.ZERO
	right = Vector3.ZERO
	_v_l = Vector3.ZERO
	_v_r = Vector3.ZERO
	_at_l = Vector3.INF
	_at_r = Vector3.INF
	_air = Vector3.ZERO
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
	var gale := maxf((wind_now - vel_l).length(), (wind_now - vel_r).length())
	flutter = lerpf(flutter, clampf(gale * 0.0028, 0.0, 0.016) * heavy, 1.0 - exp(-10.0 * dt))


static func _lean(air: Vector3) -> Vector3:
	var want := (air * PER_MS).limit_length(LEAN_MAX)
	want.y *= 0.45                            # falling lifts a skirt, rising only presses it down
	return want
