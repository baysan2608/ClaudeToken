class_name CameraRig
extends Node3D
## Third-person combat camera. The player's drags always win; when they rest, the rig turns gently
## so the locked fighter stays in frame past the player's shoulder. Distance and field of view answer
## to how far apart the fighters are and how fast the player moves. Collision uses the analytic
## ArenaMap, so walls and pillars never clip through the lens.
##
## Staged shots (match intro, KO, title orbit) are poses blended over the follow camera; any look
## input drops back to the player's own view. With reduced_motion they become plain cuts or stills.
##
##   play_intro(rival_pos, secs)         rival's portrait, then a dolly back over the player's shoulder
##   play_ko(loser_pos, winner_pos)      slow push-in beside the fallen fighter (until end_shot())
##   orbit(radius, height, deg_per_s)    title / attract mode: circles the fight (until end_shot())
##   end_shot(blend_s)                   back to the follow camera

const YAW_DEAD := 0.12             # rad: the target may drift this far before the camera turns
const TURN_CALM := 1.5             # rad/s top assist speed
const TURN_URGENT := 3.0           # ... when the target or a threat has left the frame
const RADIUS := 0.28               # camera body for collision
const MIN_DIST := 0.85
const FOV_NEAR := 62.0
const FOV_FAR := 47.0

var arena: ArenaMap
var yaw := PI                 # camera looks along (sin(yaw), 0, cos(yaw))
var pitch := 0.3              # radians above horizontal
var distance := 5.4
var height := 1.5
var shoulder := 0.62          # camera sits this far to the player's right
# Not applied by add_input: the input producers already fold them into cam_delta.
var sensitivity := 1.0
var invert_y := false
var shake_scale := 1.0
var reduced_motion := false

var cam: Camera3D
var view := Transform3D.IDENTITY   # this frame's camera pose and lens, before shake (also valid without a scene tree)
var view_fov := FOV_NEAR
var _pivot := Vector3.ZERO
var _cur_dist := 5.4
var _cur_shoulder := 0.6
var _idle := 1.0
var _turn_v := 0.0             # assist turn speed (rad/s), eased so locks never snap
var _speed := 0.0              # smoothed player speed
var _drift := Vector3.ZERO     # smoothed player velocity on the ground
var _side_skip := 0            # pillars are checked every few frames
var _last_player := Vector3(INF, 0, 0)
var _lift := 0.0               # extra elevation when walls pull the camera in
var _avoid := 0.0              # rad: soft-lock offset that keeps pillars out of the shot
var _close := 0.0              # 0..1: fighters nose to nose
var _fov := FOV_NEAR
var _shake := 0.0
var _shake_t := 0.0
# Staged shot
var _shot := ""                # "", "intro", "ko", "orbit"
var _shot_t := 0.0
var _shot_len := 0.0
var _blend := 0.0              # 0 = follow camera, 1 = staged pose
var _blend_to := 0.0
var _blend_rate := 2.0
var _shot_a := Vector3.ZERO    # intro: rival; ko: loser; orbit: centre
var _shot_b := Vector3.ZERO    # ko: winner
var _shot_dir := Vector3.FORWARD
var _orbit := Vector3(9.5, 3.0, 6.0)   # radius, height, deg/s
var _orbit_ang := 0.0
var _orbit_up := 0.0           # 0..1: risen to look over a pillar
var _eye := Vector3(INF, 0, 0)
var _orbit_centre := Vector3.ZERO
var _pose := Transform3D.IDENTITY
var _pose_fov := 50.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = FOV_NEAR
	cam.near = 0.05
	cam.far = 120.0
	add_child(cam)
	cam.current = true


func snap_to(player_pos: Vector3, look_at_pos: Vector3) -> void:
	var d := look_at_pos - player_pos
	d.y = 0.0
	if d.length() > 0.1:
		yaw = atan2(d.x, d.z)
	_pivot = player_pos + Vector3(0, height, 0)
	_last_player = Vector3(INF, 0, 0)
	_turn_v = 0.0
	_speed = 0.0
	_lift = 0.0
	_avoid = 0.0
	_idle = 1.0
	_shot = ""
	_blend = 0.0
	_blend_to = 0.0
	_cur_shoulder = shoulder
	_cur_dist = distance
	_cur_dist = _reach(_offset_dir(), distance)
	_fov = FOV_NEAR
	_apply()


func forward_flat() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


## `delta` is InputFrame.cam_delta: radians, x = look right +, y = look up +, with
## camera_sensitivity and invert_y already applied by the producer (applied once).
func add_input(delta: Vector2) -> void:
	if delta.length_squared() > 1e-8:
		_idle = 0.0
		_turn_v = 0.0
		if _shot != "" and _shot != "orbit":
			end_shot(0.3)          # the player is looking around: their view now
	yaw -= delta.x
	# pitch is the camera's elevation: looking up lowers the camera.
	pitch = clampf(pitch - delta.y, -0.12, 0.95)


func shake(amount: float) -> void:
	if reduced_motion:
		return
	_shake = maxf(_shake, amount * shake_scale)


# ------------------------------------------------------------------ staged shots

## Match intro: the rival's portrait for the first half, then a dolly back to the player's shoulder.
func play_intro(rival_pos: Vector3, secs: float) -> void:
	if reduced_motion:
		return
	_start_shot("intro", secs)
	_shot_a = rival_pos
	_blend = 1.0
	_blend_to = 1.0


## KO beat: settle beside the fallen fighter with the winner in the frame. Held until end_shot().
func play_ko(loser_pos: Vector3, winner_pos: Vector3) -> void:
	if reduced_motion:
		return
	_start_shot("ko", 0.0)
	_shot_a = loser_pos
	_shot_b = winner_pos
	_shot_dir = forward_flat()
	_blend_to = 1.0
	_blend_rate = 1.0 / clampf(view.origin.distance_to(loser_pos) / 14.0, 0.75, 1.6)     # far away: take longer


## Keeps a running KO shot on the fighters while the fall plays out.
func follow_ko(loser_pos: Vector3, winner_pos: Vector3) -> void:
	if _shot == "ko":
		_shot_a = _shot_a.lerp(loser_pos, 0.08)
		_shot_b = _shot_b.lerp(winner_pos, 0.08)


## Title / attract mode: a slow circle around the fight. Held until end_shot().
func orbit(radius: float = 9.5, height_m: float = 3.0, deg_per_s: float = 6.0) -> void:
	_start_shot("orbit", 0.0)
	_orbit = Vector3(radius, height_m, deg_per_s * (0.0 if reduced_motion else 1.0))
	_orbit_ang = yaw + 0.6
	_orbit_centre = _pivot
	_orbit_up = 0.0
	# Start where the view is clear.
	if arena != null:
		for k in 12:
			var from := _orbit_centre + Vector3(sin(_orbit_ang) * radius, height_m - 1.1, cos(_orbit_ang) * radius)
			if arena.has_los(from, _orbit_centre):
				break
			_orbit_ang += PI / 6.0
	_blend = 1.0
	_blend_to = 1.0


func end_shot(blend_s: float = 0.7) -> void:
	_blend_to = 0.0
	_blend_rate = 1.0 / maxf(blend_s, 0.05)
	if reduced_motion:
		_blend = 0.0
	if _blend <= 0.0:
		_shot = ""


func in_shot() -> bool:
	return _shot != ""


func _start_shot(nm: String, secs: float) -> void:
	_shot = nm
	_shot_t = 0.0
	_shot_len = secs
	_eye = Vector3(INF, 0, 0)


# ------------------------------------------------------------------ per frame

func update_rig(dt: float, player_pos: Vector3, target_pos: Variant, threat_pos: Variant) -> void:
	dt = minf(dt, 0.05)
	_idle += dt
	if _last_player.x != INF and dt > 0.0:
		var v := (player_pos - _last_player) / dt
		_drift = _drift.lerp(Vector3(v.x, 0, v.z).limit_length(8.0), 1.0 - exp(-6.0 * dt))
		_speed = lerpf(_speed, minf(Vector2(v.x, v.z).length(), 16.0), 1.0 - exp(-6.0 * dt))
	_last_player = player_pos
	# Follow: tight on the ground plane, softer in height so steps and jumps don't bounce the frame.
	var want_pivot := player_pos + Vector3(0, height, 0)
	var kh := 1.0 - exp(-13.0 * dt)
	_pivot.x = lerpf(_pivot.x, want_pivot.x, kh)
	_pivot.z = lerpf(_pivot.z, want_pivot.z, kh)
	_pivot.y = lerpf(_pivot.y, want_pivot.y, 1.0 - exp(-8.0 * dt))
	if arena != null:
		_pivot = arena.push_out(_pivot, RADIUS + 0.04)     # the lag must not cut through a corner
	_assist(dt, player_pos, target_pos, threat_pos)
	var sep := 6.0
	if target_pos != null:
		sep = Vector2((target_pos as Vector3).x - player_pos.x, (target_pos as Vector3).z - player_pos.z).length()
	_close = lerpf(_close, clampf((4.5 - sep) / 2.5, 0.0, 1.0) if target_pos != null else 0.0, 1.0 - exp(-3.0 * dt))
	# Further apart: step back a little and narrow the lens, so the far fighter keeps their size.
	var want_dist := distance + clampf((sep - 7.0) * 0.14, -0.35, 1.2) + (0.5 if threat_pos != null and sep > 5.0 else 0.0)
	var want_fov := lerpf(FOV_NEAR, FOV_FAR, smoothstep(5.0, 17.0, sep))
	if not reduced_motion:
		want_fov += clampf((_speed - 5.0) * 0.9, 0.0, 6.0)      # dashes open the view
	_fov = lerpf(_fov, want_fov, 1.0 - exp(-4.0 * dt))
	_collide(dt, want_dist)
	if _shake > 0.001:
		_shake_t += dt
		_shake = maxf(0.0, _shake - dt * 3.2)
	_update_shot(dt, player_pos, target_pos)
	_apply()


## Soft lock: turn toward the target (or a threat nobody is looking at) with an eased speed that is
## zero inside a small dead zone, so orbiting feels continuous and never snaps or hunts.
func _assist(dt: float, player_pos: Vector3, target_pos: Variant, threat_pos: Variant) -> void:
	var focus: Variant = target_pos
	if focus == null:
		focus = threat_pos
	var want_v := 0.0
	var hand_over := smoothstep(0.35, 1.1, _idle)      # fades in after the player stops dragging
	if focus != null and hand_over > 0.0:
		_side_skip -= 1
		if _side_skip <= 0:
			_side_skip = 4
			_choose_side(player_pos, focus)
		var diff := wrapf(_bearing(player_pos, focus) + _avoid, -PI, PI)
		var top := TURN_CALM
		if threat_pos != null and target_pos != null:
			# Something dangerous outside the frame pulls the view part of the way toward it.
			var td := _bearing(player_pos, threat_pos)
			if absf(td) > 0.75:
				diff = lerpf(diff, td, 0.45)
		if absf(diff) > 0.7:
			top = TURN_URGENT
		var over := absf(diff) - (YAW_DEAD if _avoid == 0.0 else 0.0)    # a dodge round a pillar goes all the way
		if over > 0.0:
			want_v = signf(diff) * minf(top, over * 3.2) * hand_over
	var ease_rate := 7.0 if absf(want_v) > absf(_turn_v) else 10.0
	_turn_v = lerpf(_turn_v, want_v, 1.0 - exp(-ease_rate * dt))
	yaw += _turn_v * dt
	if absf(yaw) > TAU:
		yaw = wrapf(yaw, -PI, PI)


## A pillar behind the player or in front of the rival: look for the smallest turn that clears the
## shot (off the exact line to the rival, who stays well inside the frame). The current choice gets
## a bonus so the view doesn't waver between two sides.
func _choose_side(player_pos: Vector3, focus: Vector3) -> void:
	if arena == null:
		return
	var d := focus - player_pos
	var gap := Vector2(d.x, d.z).length()
	if gap < 0.8:
		return
	var base := atan2(d.x, d.z)
	var saved := yaw
	var saved_side := _cur_shoulder
	var best := 0.0
	var best_cost := INF
	for k: float in [0.0, 0.26, -0.26, 0.52, -0.52, 0.8, -0.8, 1.1, -1.1]:
		yaw = base + k
		var dir := _offset_dir()
		_cur_shoulder = minf(saved_side, _free_side(shoulder))
		var got := _reach(dir, distance)
		var eye := _pivot + _right() * _cur_shoulder + dir * got
		# Where the player will be in a moment: turn before the pillar arrives, not after.
		var next := eye + _drift * 0.45
		var th := _hit(_pivot + _drift * 0.45, next)
		if th >= 0.0:
			got = minf(got, lerpf(distance * th, got, 0.35))
		var cost := absf(k) + 2.2 * (1.0 - got / distance)
		var off := atan2(gap * sin(absf(k)), got + gap * cos(k))     # where the rival lands in the frame
		cost += maxf(0.0, off - 0.6) * 5.0
		if not arena.has_los(eye, focus + Vector3(0, 1.3, 0)):
			cost += 0.9
		if is_equal_approx(k, _avoid):
			cost -= 0.25
		if cost < best_cost:
			best_cost = cost
			best = k
	yaw = saved
	_cur_shoulder = saved_side
	_avoid = best


func _bearing(from: Vector3, to: Vector3) -> float:
	var d := to - from
	if Vector2(d.x, d.z).length() < 0.8:
		return 0.0
	return wrapf(atan2(d.x, d.z) - yaw, -PI, PI)


func _right() -> Vector3:
	return forward_flat().cross(Vector3.UP)


func _offset_dir() -> Vector3:
	var f := forward_flat()
	# Nose to nose the camera looks down a little more, so the player's back doesn't hide the rival.
	var p := minf(pitch + _lift + _close * 0.12, 1.25)
	return (-f * cos(p) + Vector3.UP * sin(p)).normalized()


func _hit(a: Vector3, b: Vector3) -> float:
	return arena.segment_hit(a, b, RADIUS) if arena != null else -1.0


## How far the camera can step to the player's right, up to want.
func _free_side(want: float) -> float:
	var st := _hit(_pivot, _pivot + _right() * (want + 0.05))
	return want if st < 0.0 else maxf(0.0, (want + 0.05) * st - 0.05)


## Free distance from the shoulder point along dir, up to want.
func _reach(dir: Vector3, want: float) -> float:
	var o := _pivot + _right() * _cur_shoulder
	var t := _hit(o, o + dir * want)
	return want if t < 0.0 else maxf(MIN_DIST, want * t - 0.12)


## Walls pull the camera in at once (never clip) and let it out slowly; when pulled in it rises and
## looks down over the fighter instead of filling the screen with their back.
func _collide(dt: float, want_dist: float) -> void:
	var want_side := shoulder * lerpf(1.0, 1.25, _close)
	_cur_shoulder = minf(_free_side(want_side), lerpf(_cur_shoulder, want_side, 1.0 - exp(-4.0 * dt)))
	# Measured along the un-lifted direction (stable: lifting doesn't change its own input).
	var saved := _lift
	_lift = 0.0
	var limit := _reach(_offset_dir(), want_dist)
	_lift = saved
	var want_lift := clampf(1.0 - limit / want_dist, 0.0, 1.0) * 0.6
	_lift = lerpf(_lift, want_lift, 1.0 - exp(-(9.0 if want_lift > _lift else 2.5) * dt))
	if _lift > 0.01:
		limit = _reach(_offset_dir(), want_dist)
	if limit < _cur_dist:
		# Ease the comfortable part of the move, but never leave the camera behind the obstacle.
		_cur_dist = limit if limit < want_dist - 0.05 else lerpf(_cur_dist, limit, 1.0 - exp(-5.0 * dt))
	else:
		_cur_dist = lerpf(_cur_dist, limit, 1.0 - exp(-3.0 * dt))


func _update_shot(dt: float, player_pos: Vector3, target_pos: Variant) -> void:
	if _shot == "":
		return
	_shot_t += dt
	match _shot:
		"intro":
			# From just in front of the rival, looking where the follow camera looks: the way back to
			# the player is then a straight dolly with no turn.
			var f := _shot_a - player_pos
			f.y = 0.0
			f = f.normalized() if f.length() > 0.1 else forward_flat()
			var r := f.cross(Vector3.UP)
			var k := clampf(_shot_t / maxf(_shot_len, 0.1), 0.0, 1.0)
			var eye := _shot_a - f * lerpf(3.1, 2.55, k) + r * 0.95 + Vector3(0, 1.32, 0)
			_pose = _look(eye, _shot_a + Vector3(0, 1.22, 0) + r * 0.42)
			_pose_fov = 42.0
			if k >= 0.42 and _blend_to > 0.0:
				_blend_to = 0.0
				_blend_rate = 1.0 / maxf(_shot_len * 0.5, 0.2)
		"ko":
			var to := _shot_b - _shot_a
			to.y = 0.0
			var gap := to.length()
			# Low and close beside the fallen fighter, looking past them at the winner.
			var dir := to / gap if gap > 0.5 else -_shot_dir
			var turn := 0.62 + _shot_t * 0.05
			var side := 1.0 if _shot_dir.cross(Vector3.UP).dot(dir) <= 0.0 else -1.0
			var back := (-dir).rotated(Vector3.UP, side * turn)
			var at := _shot_a + dir * minf(gap * 0.16, 1.0) + Vector3(0, 0.5, 0)
			var eye := _shot_a + back * (3.5 - minf(_shot_t * 0.16, 0.4)) + Vector3(0, 1.25, 0)
			_pose = _look(_glide(_free(_shot_a + Vector3(0, 0.9, 0), eye), dt), at)
			_pose_fov = 48.0
		"orbit":
			var c := player_pos
			if target_pos != null:
				c = (player_pos + (target_pos as Vector3)) * 0.5
			_orbit_centre = _orbit_centre.lerp(c + Vector3(0, 1.1, 0), 1.0 - exp(-1.2 * dt))
			# Something solid in front of the lens: rise over it and hurry past.
			var blocked := arena != null and not arena.has_los(_eye if _eye.x != INF else _orbit_centre, _orbit_centre)
			_orbit_up = lerpf(_orbit_up, 1.0 if blocked else 0.0, 1.0 - exp(-(2.5 if blocked else 0.7) * dt))
			_orbit_ang += deg_to_rad(_orbit.z) * dt * (1.0 + 2.5 * _orbit_up)
			var e := _orbit_centre + Vector3(sin(_orbit_ang) * _orbit.x, _orbit.y - 1.1 + 2.6 * _orbit_up, cos(_orbit_ang) * _orbit.x)
			var lim := (arena.half_size if arena != null else 16.0) - 0.4
			e = Vector3(clampf(e.x, -lim, lim), e.y, clampf(e.z, -lim, lim))
			_pose = _look(_glide(arena.push_out(e, 0.5) if arena != null else e, dt), _orbit_centre)
			_pose_fov = 46.0
	_blend = move_toward(_blend, _blend_to, _blend_rate * dt)
	if _blend <= 0.0 and _blend_to <= 0.0:
		_shot = ""


## Eases the staged eye so going round an obstacle never jumps, and keeps it out of solids.
func _glide(eye: Vector3, dt: float) -> Vector3:
	_eye = eye if _eye.x == INF else _eye.lerp(eye, 1.0 - exp(-4.0 * dt))
	if arena != null:
		_eye = arena.push_out(_eye, 0.16)
	return _eye


## The staged eye point, pulled in front of anything solid between it and what it looks at.
func _free(from: Vector3, eye: Vector3) -> Vector3:
	var lim := (arena.half_size if arena != null else 16.0) - 0.4
	eye.x = clampf(eye.x, -lim, lim)
	eye.z = clampf(eye.z, -lim, lim)
	var t := _hit(from, eye)
	return eye if t < 0.0 else from.lerp(eye, maxf(0.15, t - 0.03))


static func _look(eye: Vector3, at: Vector3) -> Transform3D:
	if eye.distance_squared_to(at) < 1e-4:
		at = eye + Vector3.FORWARD
	return Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP)


func _follow_pose() -> Transform3D:
	var o := _pivot + _right() * _cur_shoulder
	var dir := _offset_dir()
	var p := o + dir * _cur_dist
	if arena != null:
		p = arena.push_out(p, 0.14)
		p.y = maxf(p.y, arena.ground_height(p.x, p.z, p.y) + 0.35)
	# Look along the boom, aimed a touch above the shoulder so the far fighter sits near the middle.
	# A boom lifted by walls keeps looking out at the court, not down at the player's feet.
	var ahead := _lift * 3.2
	return _look(p, o + Vector3(0, 0.22, 0) + forward_flat() * ahead)


func _apply() -> void:
	var pose := _follow_pose()
	var fov := _fov
	if _blend > 0.0:
		var k := smoothstep(0.0, 1.0, _blend)
		pose = Transform3D(Basis(Quaternion(pose.basis).slerp(Quaternion(_pose.basis), k)), pose.origin.lerp(_pose.origin, k))
		fov = lerpf(fov, _pose_fov, k)
	view = pose
	view_fov = fov
	if cam == null:
		return
	global_transform = pose
	cam.fov = fov
	if _shake > 0.001:
		var a := _shake * _shake * 0.5 + _shake * 0.5     # small knocks stay small
		cam.position = Vector3(sin(_shake_t * 47.0) + 0.5 * sin(_shake_t * 83.0 + 1.0), sin(_shake_t * 61.0 + 2.0), 0.0) * a * 0.05
		cam.rotation.z = sin(_shake_t * 39.0) * a * 0.006
	else:
		cam.position = Vector3.ZERO
		cam.rotation.z = 0.0


func world_to_screen(p: Vector3) -> Variant:
	if cam == null or cam.is_position_behind(p):
		return null
	return cam.unproject_position(p)
