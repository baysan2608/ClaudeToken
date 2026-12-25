class_name HandedCamera
extends CameraRig
## The follow camera on either shoulder. Left-handed touch controls lie over the left half of the picture, which is where
## the rig puts the player; with `side` -1 it stands on their left instead and everything it works out (walls, pillars, the
## turn that keeps the two fighters apart, the intro's last shot) is mirrored. With `side` 1 it is CameraRig itself.

var side := 1.0


func snap_to(player_pos: Vector3, look_at_pos: Vector3) -> void:
	super(player_pos, look_at_pos)
	_dodge = 0 if side > 0.0 else ~0


## The direction the shoulder offset goes.
func _right() -> Vector3:
	return super() * side


## Turns go the other way, and so do the two ways round the player that the index stands for.
func _beside(dodge: int, gap: float) -> float:
	return super(dodge, gap) if side > 0.0 else -super(~dodge, gap)


## The intro ends low behind the shoulder: the one the follow view will be at.
func _stage(eye: Vector3, at: Vector3, fov: float) -> void:
	if side < 0.0 and _shot == "intro" and fov == SHOULDER_FOV:
		var r := _toward(_last_player, _shot_a).cross(Vector3.UP)
		eye = _free(_last_player + Vector3(0, 1.3, 0), eye - r * 2.0 * (eye - _last_player).dot(r))
	super(eye, at, fov)
