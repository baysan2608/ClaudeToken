extends RefCounted
## What the rule showcases share (showcase_ram, showcase_ride, showcase_hearth; see Autoplay): cues, buttons, steering towards a point of the
## court and a camera that is turned like a player's drag. Everything goes through InputFrame -> PlayerController, so the pictures show the real
## game. SHOW_TRACE=1 prints the events of the rule as they come.

var _done := {}
var _ends := {}               # button -> time its hold ends
var _shot := ""
var _cam_yaw: Variant = null  # null = the game's own camera
var _jit := 1.0
var _trace := OS.has_environment("SHOW_TRACE")
var _seen := {}               # what the rule did, by event: the test looks here


func wants_shot() -> String:
	var s := _shot
	_shot = ""
	return s


## The rival stands there and does nothing but what a cue asks of it.
func _still(g: Game) -> void:
	if g.ai == null:
		return
	g.ai.cfg["drill"] = "passive"
	g.ai.cfg["interval"] = 999.0
	g.ai.cfg["reaction"] = 9.0
	g.ai.cfg.erase("plays")
	g.ai._next_attack = 999.0


func _put(g: Game, a: ActorState, at: Vector3, face: Vector3) -> void:
	var far := a.pos.distance_to(at) > 1.5
	a.pos = Vector3(at.x, g.world.arena.ground_height(at.x, at.z, 0.5), at.z)
	a.ground_y = a.pos.y
	a.vel = Vector3.ZERO
	a.facing = atan2(face.x - at.x, face.z - at.z)
	g.fighters[a.id].snap(a)
	if far and a == g.player and g.cam != null and g.cam._shot == "":
		g.cam.snap_to(a.pos, face)             # somewhere else: a cut, not a flight through the court


func _listen(g: Game, kinds: Array) -> void:
	g.stepped.connect(func(evs: Array[Dictionary]) -> void:
		for e in evs:
			if e.type in kinds:
				_seen[e.type] = int(_seen.get(e.type, 0)) + 1
				if _trace:
					print("tick %d %s" % [g.world.tick, e]))


func _cue(name: String, cond: bool) -> bool:
	if cond and not _done.has(name):
		_done[name] = true
		print("[show] %s at %.2f" % [name, CaptureTools.now])       # for the cut: what begins when
		return true
	return false


func _press(f: InputFrame, what: String, t: float, hold: float) -> void:
	f.set(what + "_pressed", true)
	f.set(what + "_held", true)
	_ends[what] = t + hold


func _release_due(f: InputFrame, t: float) -> void:
	for what: String in _ends.keys():
		if t >= float(_ends[what]):
			_ends.erase(what)
			f.set(what + "_held", false)
			if what != "evade":
				f.set(what + "_released", true)


## A direction of the court as the thumb would give it, in the frame of the camera (x right, y forward).
func _thumb(g: Game, f: InputFrame, dir: Vector3) -> Vector2:
	dir.y = 0.0
	if dir.length() < 0.01:
		return Vector2.ZERO
	dir = dir.normalized()
	var yaw := g.cam.yaw - f.cam_delta.x
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	return Vector2(dir.dot(fwd.cross(Vector3.UP)), dir.dot(fwd)).limit_length(1.0)


func _steer(g: Game, f: InputFrame, dir: Vector3) -> void:
	f.move = _thumb(g, f, dir)


func _aim_at(g: Game, f: InputFrame, dir: Vector3) -> void:
	f.tech_aim = _thumb(g, f, dir)
	f.tech_aim_active = f.tech_aim != Vector2.ZERO


func _camera(g: Game, f: InputFrame, rate := 0.02) -> void:
	if _cam_yaw == null or f.cam_delta != Vector2.ZERO:
		return
	var d := clampf(wrapf(float(_cam_yaw) - g.cam.yaw, -PI, PI) * 0.05, -rate, rate)
	if absf(d) < 0.0002:
		_jit = -_jit
		d = 0.0002 * _jit   # net zero, but keeps the assist from taking over
	f.cam_delta.x = -d


## One cut at the start, before anything happens.
func _cut(g: Game, f: InputFrame, yaw: float) -> void:
	_cam_yaw = yaw
	f.cam_delta.x = -wrapf(yaw - g.cam.yaw, -PI, PI)
