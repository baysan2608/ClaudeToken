class_name FilmCam
extends RefCounted
## The lens in the open land. There it follows loosely, as from a crane: further back the faster the player goes, always over the ground. A great form
## is filmed: while it is gathered the lens goes back and down and looks up at what grows, when it is let loose it rises over the player's shoulder and
## goes along with it, and the moments before and after the blow run slowly. Every drag of the player takes the view back at once.
## CameraRig asks for `pose` and `fov`, Game for `bars` (the picture is a film just now) and `pace` (how fast time runs).

const FOV := 50.0
const BACK := 5.2                # m
const UP := 1.55
const SHOULDER := 0.62
const CLEAR := 0.55              # m the lens keeps over the ground
const TAKEN_BACK := 2.2          # s a drag keeps the view with the player
const AFTER := [2.6, 2.4, 4.2, 2.2]      # s the picture stays a film after the form has come to its blow, by element

var rig: CameraRig
var pose := Transform3D.IDENTITY
var fov := FOV
var bars := false
var pace := 1.0
var far := 2800.0
var dim := 0.0                   # 0 to 1: how much darker the day is for a great form

var world: CombatWorld = null
var who := 0                     # the player's actor id
var _hand := 1.0                 # on which side of the player it stands (HandedCamera)
var _pivot := Vector3.ZERO
var _vel := Vector3.ZERO
var _last := Vector3.INF
var _speed := 0.0
var _hands_off := 9.0            # s since the last drag
var _yaw_was := 0.0
var _pitch_was := 0.0
var _back := BACK
var _lift := 0.0                 # m the ground pushes the lens up
var _film := 0.0                 # 0 the player's view, 1 the film's
var _eye := Vector3.ZERO
var _at := Vector3.ZERO
var _eye_v := Vector3.ZERO
var _at_v := Vector3.ZERO
var _lens := FOV
var _great: Great = null         # the player's last one
var _since := 99.0               # s since its blow
var _tell := 0.0
var _clock := 0.0
var _real := 0.0
var _slow := 0.0                 # s of slow motion left ...
var _slow_k := 1.0               # ... and how slow


func _init(r: CameraRig) -> void:
	rig = r


func snap(player_pos: Vector3) -> void:
	_pivot = player_pos + Vector3(0, UP, 0)
	_last = Vector3.INF
	_vel = Vector3.ZERO
	_speed = 0.0
	_back = BACK
	_lift = 0.0
	_film = 0.0
	_great = null
	_since = 99.0
	_slow = 0.0
	pace = 1.0
	bars = false
	_yaw_was = rig.yaw
	_pitch_was = rig.pitch
	_lens = FOV
	_follow(0.0)
	_eye = pose.origin
	_at = pose.origin - pose.basis.z * 8.0
	_eye_v = Vector3.ZERO
	_at_v = Vector3.ZERO


## The blow of a great form: `k` how hard, `near` whether it was the player's own.
func blow(element: int, k: float, at: Vector3, own: bool) -> void:
	var d := at.distance_to(_pivot)
	rig.shake((1.1 + 1.5 * k) * clampf(1.4 - d / 130.0, 0.15, 1.0))
	rig.impulse((_pivot - at).normalized(), clampf(1.5 * k - d / 120.0, 0.2, 1.0))
	if own and not rig.reduced_motion:
		_slow = [0.55, 0.35, 0.95, 0.30][element] * (0.5 + 0.5 * k)
		_slow_k = [0.32, 0.45, 0.20, 0.50][element]


func begins(g: Great) -> void:
	if g.owner == who:
		_great = g
		_since = 99.0


func update(dt: float, player_pos: Vector3, target_pos: Variant) -> void:
	if &"side" in rig:
		_hand = rig.get(&"side")
	_real = dt / maxf(Engine.time_scale, 0.05)
	_clock += _real
	_hands_off += _real
	if absf(wrapf(rig.yaw - _yaw_was, -PI, PI)) > 0.0015 or absf(rig.pitch - _pitch_was) > 0.0015:
		_hands_off = 0.0
	if _last.x != INF and dt > 0.0:
		var v := (player_pos - _last) / dt
		if v.length() < 90.0:
			_vel = _vel.lerp(v, 1.0 - exp(-7.0 * dt))
	_last = player_pos
	_speed = lerpf(_speed, minf(Vector2(_vel.x, _vel.z).length(), 30.0), 1.0 - exp(-3.0 * dt))
	_turn(dt, player_pos, target_pos)
	_yaw_was = rig.yaw
	_pitch_was = rig.pitch
	var goal := player_pos + Vector3(0, UP - 0.25 * clampf(_speed / 20.0, 0.0, 1.0), 0)
	_pivot.x = lerpf(_pivot.x, goal.x, 1.0 - exp(-14.0 * dt))
	_pivot.z = lerpf(_pivot.z, goal.z, 1.0 - exp(-14.0 * dt))
	_pivot.y = lerpf(_pivot.y, goal.y, 1.0 - exp(-7.0 * dt))
	_follow(dt)
	_staged(dt, player_pos)


## Nobody touches the view: it comes round behind a running player, or to the one they have locked on to.
func _turn(dt: float, player_pos: Vector3, target_pos: Variant) -> void:
	if _hands_off < 0.7:
		return
	var want := rig.yaw
	var rate := 0.0
	if target_pos != null:
		var d := (target_pos as Vector3) - player_pos
		want = atan2(d.x, d.z)
		rate = 2.0
	elif _speed > 2.5:
		var to := atan2(_vel.x, _vel.z)
		if absf(wrapf(to - rig.yaw, -PI, PI)) < 2.3:       # running at the lens is not turning round
			want = to
			rate = clampf((_speed - 2.0) * 0.14, 0.0, 1.5)
	rig.yaw += wrapf(want - rig.yaw, -PI, PI) * (1.0 - exp(-rate * dt))


func _dir(pitch: float) -> Vector3:      # from the player to the lens
	return Vector3(-sin(rig.yaw) * cos(pitch), sin(pitch), -cos(rig.yaw) * cos(pitch))


func _follow(dt: float) -> void:
	var fast := clampf((_speed - 6.0) / 16.0, 0.0, 1.0)
	_back = lerpf(_back, BACK + 2.6 * fast, 1.0 - exp(-2.5 * dt))
	_lens = lerpf(_lens, FOV + (14.0 * fast if not rig.reduced_motion else 0.0), 1.0 - exp(-3.0 * dt))
	var right := Vector3(-cos(rig.yaw), 0, sin(rig.yaw)) * SHOULDER * _hand
	var eye := _pivot + _dir(rig.pitch) * _back + right
	var need := 0.0
	if rig.arena != null:
		for i in 5:        # nothing of the boom may run through a slope
			var p := (_pivot + right).lerp(eye, 0.35 + 0.1625 * i)
			need = maxf(need, (_ground(p) + CLEAR - p.y) / (0.35 + 0.1625 * i))
	_lift = lerpf(_lift, need, 1.0 - exp(-(16.0 if need > _lift else 4.0) * dt)) if dt > 0.0 else need
	eye.y += maxf(0.0, _lift)
	var at := _pivot + right * 0.7 - _dir(rig.pitch) * 6.0 * Vector3(1, 0, 1) + Vector3(0, 0.25 - 6.0 * sin(rig.pitch), 0)
	pose = Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
	fov = _lens


func _ground(p: Vector3) -> float:
	return maxf((rig.arena as WildMap).height(p.x, p.z) if (rig.arena as WildMap).chunks.has(Vector2i(floori(p.x / 32.0), floori(p.z / 32.0))) else (rig.arena as WildMap).land(p.x, p.z), WildMap.LEVEL)


# ------------------------------------------------------------------ the film

func _staged(dt: float, player_pos: Vector3) -> void:
	var me: ActorState = world.get_actor(who) if world != null else null
	var eye := Vector3.ZERO
	var at := Vector3.ZERO
	var lens := FOV
	var on := 0.0                    # how much of a film this moment is
	var quick := 0.55                # s the lens takes to where it should be
	dim = move_toward(dim, 0.0, _real * 0.5)
	var right := Vector3(-cos(rig.yaw), 0, sin(rig.yaw)) * _hand
	if me != null and me.action != null and me.action.id == "great" and not me.action.data.has("great"):
		var power: float = me.action.data.power
		var way := (me.action.data.at as Vector3) - me.pos
		way.y = 0.0
		way = way.normalized() if way.length() > 0.5 else me.forward()
		var k := 0.35 + 0.65 * power
		on = 1.0
		_great = null
		dim = maxf(dim, minf(dim + _real * 0.9, [0.30, 0.35, 0.85, 0.75][me.action.element] * k))
		match me.action.element:
			Sim.Element.EARTH:       # low, close to the trembling ground, the stones between lens and player
				eye = me.pos - way * lerpf(6.0, 9.5, k) + right * 1.9 + Vector3(0, 0.9 + 0.3 * k, 0)
				at = me.pos + way * 7.0 + Vector3(0, 2.0 + 1.6 * k, 0)
				lens = lerpf(52.0, 62.0, k)
			Sim.Element.WATER:
				eye = me.pos - way * lerpf(7.0, 12.0, k) + right * 2.6 + Vector3(0, 1.5 + 2.2 * k, 0)
				at = me.pos + way * 8.0 + Vector3(0, 2.2 + 0.6 * k, 0)
				lens = lerpf(52.0, 64.0, k)
			Sim.Element.FIRE:        # from the grass up at the sun over their hands
				eye = me.pos - way * lerpf(8.0, 17.5, k) + right * 2.4 + Vector3(0, 1.15, 0)
				at = me.pos + Vector3(0, lerpf(4.5, 8.9, k), 0) + way * 2.0
				lens = lerpf(56.0, 68.0, k)
			Sim.Element.AIR:
				eye = me.pos - way * lerpf(7.5, 12.5, k) + right * 2.2 + Vector3(0, 0.9, 0)
				at = me.pos + way * 14.0 + Vector3(0, lerpf(5.0, 13.0, k), 0)
				lens = lerpf(56.0, 70.0, k)
		quick = 0.60
	elif _great != null:
		var g := _great
		var p := 0.5 + 0.5 * g.power
		var struck := _since < 90.0
		if struck:
			_since += _real
		var left := AFTER[g.element] as float
		match g.element:
			Sim.Element.EARTH:       # up, and down the line of teeth to where the peak comes
				struck = struck or g.data.peak != null
				var go := clampf(float(g.data.at) / float(g.data.long), 0.0, 1.0)
				eye = g.from - g.dir * (8.5 + 4.5 * p) + right * 3.2 + Vector3(0, 1.9 + 1.5 * go * p, 0)
				at = g.from + g.dir * lerpf(10.0, float(g.data.long), go) + Vector3(0, 1.2 + (g.height * 0.40 if struck else 1.0), 0)
				lens = 58.0 if not struck else 62.0
				if struck and _since > 90.0:
					_since = 0.0
			Sim.Element.WATER:
				if g.t > 1.05 and _since > 90.0:
					_since = 0.0
					_slow_down(0.8, 0.42)
				eye = g.from - g.dir * (12.0 + 4.0 * p) + right * 5.0 + Vector3(0, 4.0 + 4.5 * p + minf(g.t, 2.5) * 1.2, 0)
				at = g.pos.lerp(g.from, 0.35) + g.dir * 6.0 + Vector3(0, float(g.data.high) * 0.45, 0)
				lens = 60.0
				left = 3.2
			Sim.Element.FIRE:
				if not g.data.burst:
					_since = 99.0
					var k: float = g.data.way
					eye = player_pos - g.dir * (11.0 + 4.0 * p) + right * (2.4 + 3.0 * k) + Vector3(0, 1.0 + 2.6 * k, 0)
					at = g.pos.lerp(g.at, 0.25 + 0.5 * k)
					lens = lerpf(66.0, 54.0, k)
					quick = 0.32
					if k > 0.55 and not rig.reduced_motion:        # the breath before it
						_slow_down(0.12, lerpf(0.75, 0.28, smoothstep(0.55, 0.92, k)))
				else:
					if _since > 90.0:
						_since = 0.0
					eye = player_pos - g.dir * (14.0 + 5.0 * p + 1.2 * minf(_since, 4.0)) + right * 6.0 + Vector3(0, 3.8 + 0.9 * minf(_since, 4.0), 0)
					at = g.at + Vector3(0, lerpf(4.0, 13.0, smoothstep(0.2, 3.5, _since)) * p, 0)
					lens = lerpf(56.0, 60.0, smoothstep(0.0, 2.0, _since))
			Sim.Element.AIR:
				if g.t > 0.55 and _since > 90.0:
					_since = 0.0
				eye = player_pos - g.dir * (11.0 + 3.0 * p) + right * 4.0 + Vector3(0, 1.6 + 0.6 * minf(g.t, 3.0), 0)
				at = g.pos + Vector3(0, g.height * 0.30, 0)
				lens = 66.0
				left = 3.0
		on = 1.0 - smoothstep(left - 0.9, left, _since) if _since < 90.0 else 1.0
		if _since < 90.0 and _since > left or g.t > 14.0:
			_great = null
			on = 0.0
	# the view belongs to the player as soon as they ask for it
	on *= smoothstep(0.0, 0.6, _hands_off) if _hands_off < TAKEN_BACK else 1.0
	if rig.reduced_motion:
		on = 0.0
	bars = on > 0.5 or _film > 0.6 and on > 0.05
	if on > 0.01 and eye != Vector3.ZERO:
		if _film < 0.02:                 # from where the lens is now
			_eye = pose.origin
			_at = pose.origin - pose.basis.z * 10.0
			_eye_v = Vector3.ZERO
			_at_v = Vector3.ZERO
		if rig.arena != null:
			eye.y = maxf(eye.y, _ground(eye) + CLEAR)
			for i in 4:                  # it looks over a rise, not into it
				var q := eye.lerp(player_pos + Vector3(0, 1.2, 0), 0.2 + 0.18 * i)
				eye.y += maxf(0.0, (_ground(q) + 0.35 - q.y) / (0.8 - 0.18 * i)) * 0.8
		_eye_v = _spring(_eye, eye, _eye_v, quick)
		_eye += _eye_v * _real
		_at_v = _spring(_at, at, _at_v, quick * 0.62)
		_at += _at_v * _real
		_eye.y = maxf(_eye.y, _ground(_eye) + CLEAR * 0.8 if rig.arena != null else _eye.y)
	_film = move_toward(_film, 1.0 if on > 0.5 else 0.0, _real / (0.55 if on > 0.5 else 0.9)) if _hands_off > 0.25 else move_toward(_film, 0.0, _real / 0.35)
	if _film > 0.0:
		var k := smoothstep(0.0, 1.0, _film)
		var breath := Vector3(sin(_clock * 0.9) + 0.5 * sin(_clock * 2.1), sin(_clock * 1.1 + 2.0) + 0.5 * sin(_clock * 1.7), 0.0) * 0.045      # held by hand
		var e := pose.origin.lerp(_eye, k)
		var a := (pose.origin - pose.basis.z * 10.0).lerp(_at + breath, k)
		pose = Transform3D(Basis.looking_at(a - e, Vector3.UP), e)
		fov = lerpf(fov, lens, k) if on > 0.01 else lerpf(fov, _lens, 1.0 - k * 0.5)
	_slow = maxf(0.0, _slow - _real)
	pace = lerpf(pace, _slow_k if _slow > 0.0 else 1.0, 1.0 - exp(-(22.0 if _slow > 0.0 else 3.4) * _real))
	if pace > 0.985:
		pace = 1.0


func _slow_down(secs: float, k: float) -> void:
	if rig.reduced_motion:
		return
	_slow = maxf(_slow, secs)
	_slow_k = k


## The speed of something drawn to `want` within about `secs`, without swinging past.
func _spring(now: Vector3, want: Vector3, v: Vector3, secs: float) -> Vector3:
	var w := 2.0 / maxf(secs, 0.01)
	var dt := minf(_real, 0.05)
	var x := now - want
	var e := 1.0 / (1.0 + w * dt + 0.48 * w * w * dt * dt + 0.235 * pow(w * dt, 3.0))
	var t := (v + x * w) * dt
	return (v - t * w) * e if dt > 0.0 else v
