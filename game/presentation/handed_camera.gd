class_name HandedCamera
extends CameraRig
## The follow camera on either shoulder. Left-handed touch controls lie over the left half of the picture, which is where
## the rig puts the player; with `side` -1 it stands on their left instead and everything it works out (walls, pillars, the
## turn that keeps the two fighters apart, the intro's last shot) is mirrored.
##
## On either hand, `room` is where the buttons begin: with a rival locked the lens turns the little it takes to keep them on
## the free side of it (a small phone; elsewhere they stand clear anyway). With `side` 1 and `room` 1 it is CameraRig itself.

const RIVAL_HALF := 0.55         # m: half a stance and a hand's width of air
const GIVE_MAX := 0.30           # rad

var side := 1.0
var room := 1.0                  # share of the half picture on the buttons' side

var _give := 0.0                 # the part of _frame that is due to `room`


func snap_to(player_pos: Vector3, look_at_pos: Vector3) -> void:
	super(player_pos, look_at_pos)
	_dodge = 0 if side > 0.0 else ~0
	_give = 0.0


## The direction the shoulder offset goes.
func _right() -> Vector3:
	return super() * side


## Turns go the other way, and so do the two ways round the player that the index stands for.
func _beside(dodge: int, gap: float) -> float:
	return super(dodge, gap) if side > 0.0 else -super(~dodge, gap)


## Rests, like the rig's own part, while the player drags.
func _balance(dt: float, player_pos: Vector3, target_pos: Variant) -> void:
	_frame -= _give
	super(dt, player_pos, target_pos)
	if target_pos == null or _idle >= 0.35:
		var want := _excess(target_pos) if target_pos != null else 0.0
		_give = lerpf(_give, -side * want, 1.0 - exp(-3.5 * dt))
	_frame += _give


## How far (rad) the target reaches in under the buttons.
func _excess(at: Vector3) -> float:
	var eye := _pivot + _right() * _cur_shoulder + _offset_dir() * _cur_dist
	var off := -side * wrapf(_angle_to(eye, at) - _frame, -PI, PI)
	if absf(off) > 0.8:
		return 0.0               # out of the picture: that is the assist's business
	var edge := off + atan(RIVAL_HALF / maxf(Vector2(at.x - eye.x, at.z - eye.z).length(), 1.0))
	return clampf(edge - atan(room * tan(deg_to_rad(_fov) * 0.5) * _aspect()), 0.0, GIVE_MAX)


## The intro ends low behind the shoulder: the one the follow view will be at.
func _stage(eye: Vector3, at: Vector3, fov: float) -> void:
	if side < 0.0 and _shot == "intro" and fov == SHOULDER_FOV:
		var r := _toward(_last_player, _shot_a).cross(Vector3.UP)
		eye = _free(_last_player + Vector3(0, 1.3, 0), eye - r * 2.0 * (eye - _last_player).dot(r))
	super(eye, at, fov)
