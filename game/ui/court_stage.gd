class_name CourtStage
extends Node
## The Colours page stands in the court itself: the lens comes round to a low three-quarter place before the player's fighter, who turns to it, shifts his
## weight and now and then tightens a wrap. This is all there is of the way a camera stands behind a page; the page only says enter(), wear(), turn(), leave().
##   - The fight does not move: the menu has paused it, and the title's demonstration is held here by switching the game off; the rival stands as the menu found them. A stand-in for
##     the player's state is drawn, his real one is not touched, and he is back in it before the lens is.
##   - The lens starts where the fight had it and ends there; nothing of CameraRig is changed for good. Sides of the court that had sunk for the old
##     lens stand up again while it is away.

const COME_S := 0.85
const LEAVE_S := 0.45
const FOV := 32.0                 # degrees, up and down
const EYE := 0.86                 # m over the floor: a little below his chest
const AT := 0.93
const SHIN := 0.35                # m: what is lower does not hide him
const TALL := 1.06                # m from the middle of him to the edge of the room he gets, up and down ...
const WIDE := 0.70                # ... and to the side
const QUARTER := 0.55             # rad he stands turned away from the lens
const TURN := 3.6                 # rad/s
const FAR := 4.6                  # m: a tall window gets a wider lens rather than one that stands in the next wall
const AIR := 0.30                 # m between the lens and a wall
const WRAP_AFTER := 2.6           # s until he sees to his wraps, and how long he then stands at ease
const EASE_S := 5.0
const AGAIN_S := 9.0

var g: Game
var on := false
var k := 0.0                      # 0: where the fight had the lens, 1: before him
var over_words := false           # another page lay over the title's words before this one: they do not come back for a blink

var _world: CombatWorld = null
var _fv: FighterView = null
var _stand: ActorState = null
var _room := Rect2(0, 0, 1, 1)    # the part of the screen that is his
var _from := Transform3D.IDENTITY
var _own := Transform3D.IDENTITY   # the camera's place on its rig
var _from_fov := 45.0
var _attributes: CameraAttributes = null
var _angle := 0.0                 # where the lens stands, about him
var _way := 0.0                   # ... and how far round it has to go, signed
var _dist := 3.6
var _fov := FOV
var _want := 0.0                  # the way he shall face
var _held := false                # the game was running (the title's demonstration), and how
var _ran := Node.PROCESS_MODE_INHERIT
var _mode := Node.PROCESS_MODE_INHERIT     # how his view ran before: the test lab may have frozen it
var _saving := false
var _gone := PackedFloat32Array()
var _tick := 0.0
var _t := 0.0
var _act := 0


func _init(game: Game) -> void:
	g = game
	name = "CourtStage"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## Is there a court with the player in it, and nothing else that uses the lens?
func ready_now() -> bool:
	if g.dev != null and g.dev.frozen and not get_tree().paused:
		return false               # the test lab holds the demonstration, him too: the page draws him itself
	return g.launch == null and g.world != null and g.player != null and g.fighters.has(g.player.id) and g.activity.epilogue == null and not g.body_views.pool.warming


## `room`: the part of the screen beside the board, in shares of it.
func enter(room: Rect2) -> void:
	_room = room
	if not on and k <= 0.0:
		_take()
	on = true
	_find_place()
	set_process(true)
	if not MenuWidgets.moves():
		k = 1.0
		_stand.facing = _want
		_fv.snap(_stand)
	_show(0.0)


func leave(at_once: bool = false) -> void:
	if not on and k <= 0.0:
		return
	on = false
	if at_once or not MenuWidgets.moves() or not is_inside_tree():
		_give_back()


func wear(s: Dictionary) -> void:
	if _fv == null or not on:
		return
	Looks.dress(_fv, s, g.progress)
	if _act == 0 and _t < WRAP_AFTER - 0.35:
		_t = WRAP_AFTER - 0.35     # he sees to the new wraps


func turn(by: float) -> void:
	if on and _stand != null:
		_want = wrapf(_want + by, -PI, PI)


func _take() -> void:
	_world = g.world
	_fv = g.fighters[g.player.id]
	var real := g.player
	_stand = ActorState.new()
	_stand.id = real.id
	_stand.element = real.element
	_stand.facing = real.facing
	_stand.grounded = true
	_stand.pos = Vector3(real.pos.x, _world.arena.ground_height(real.pos.x, real.pos.z, real.pos.y + 0.1), real.pos.z)
	var c := g.cam.cam
	_own = c.transform
	_from = c.global_transform
	_from_fov = c.fov
	_attributes = c.attributes
	c.attributes = null
	_gone = g.cam.side_gone.duplicate()
	_held = not get_tree().paused
	if _held:
		_ran = g.process_mode
		g.process_mode = Node.PROCESS_MODE_DISABLED      # the tree itself runs on under a title
	_saving = OS.low_processor_usage_mode
	OS.low_processor_usage_mode = false
	_mode = _fv.process_mode
	_fv.process_mode = Node.PROCESS_MODE_ALWAYS
	g.arena_view.process_mode = Node.PROCESS_MODE_ALWAYS      # its rain and flames are no part of the fight
	g.hub.target_marker.visible = false
	_tick = 0.0
	_t = 0.0
	_act = 0


## Everything as it was found. The fight goes on from here, or another court has come.
func _give_back() -> void:
	set_process(false)
	k = 0.0
	on = false
	if _held:
		g.process_mode = _ran
	if get_tree() != null:
		OS.low_processor_usage_mode = _saving
	_held = false
	if g.arena_view != null:
		g.arena_view.process_mode = Node.PROCESS_MODE_INHERIT
	var c := g.cam.cam
	c.transform = _own
	c.fov = _from_fov
	c.attributes = _attributes
	if g.title != null:
		g.title.modulate.a = 1.0
	if g.world == _world and is_instance_valid(_fv):
		_fv.process_mode = _mode
		_fv.snap(g.player)
		_fv.render(g.player, 1.0, Sim.DT)
		g.cam.side_gone = _gone
		g._wear_look()
	if g.dev != null and g.dev.frozen:
		g.dev._apply_freeze()         # it may have stopped on its next step only while the page was open
	_world = null
	_fv = null
	_stand = null


## Where there is most room for the lens, best before him as he stands, with light on his face and the rival out of its way.
func _find_place() -> void:
	var vs := get_viewport().get_visible_rect().size
	var tall := tan(deg_to_rad(FOV) * 0.5)
	var want := maxf(TALL / (_room.size.y * tall), WIDE / (_room.size.x * tall * vs.x / maxf(vs.y, 1.0)))
	var far := minf(want, FAR)
	var mid := _stand.pos + Vector3(0, AT, 0)
	var sun := g.arena_view.get("sun") as DirectionalLight3D
	var light := sun.global_basis.z if sun != null else Vector3.ZERO
	var best := INF
	for i in 24:
		var a := TAU * i / 24.0
		var dir := Vector3(sin(a), 0, cos(a))
		var free := _reach(mid, dir, far + AIR) - AIR
		var cost := maxf(0.0, far - free) * 1.6 + absf(wrapf(a - g.player.facing, -PI, PI)) * 0.22 - dir.dot(light) * 0.45
		if _reach(_stand.pos + Vector3(0, SHIN, 0), dir, free) < free - 0.05:
			cost += 3.0            # something low stands before his feet
		if k > 0.0:
			cost += absf(wrapf(a - _angle, -PI, PI)) * 3.0      # the window has changed: it stays where it is if it can
		for other in _world.actors:
			if other.id == _stand.id:
				continue
			var to := Vector3(other.pos.x - mid.x, 0, other.pos.z - mid.z)
			var ahead := to.dot(dir)
			var beside := absf(to.cross(dir).y)
			if ahead > -0.5 and ahead < far + 1.0 and beside < 1.6:
				cost += 4.0 * (1.6 - beside)
		if cost < best:
			best = cost
			_angle = a
			_dist = clampf(free, 1.6, far)
	_fov = rad_to_deg(2.0 * atan(tall * want / _dist))
	_want = _angle + QUARTER
	var from := _from.origin - _stand.pos
	_way = wrapf(_angle - atan2(from.x, from.z), -PI, PI)
	# Round by the side on which the rival is not.
	for other in _world.actors:
		var to := other.pos - _stand.pos
		if other.id != _stand.id and to.length() < maxf(_dist, 4.5) and absf(_way) > 1.2:
			var past := wrapf(atan2(to.x, to.z) - atan2(from.x, from.z), -PI, PI)
			if signf(past) == signf(_way) and absf(past) < absf(_way):
				_way -= signf(_way) * TAU


func _reach(from: Vector3, dir: Vector3, far: float) -> float:
	var t := _world.arena.segment_hit(from, from + dir * far, 0.1)
	return far if t < 0.0 else far * t


func _process(dt: float) -> void:
	if g.world != _world or not is_instance_valid(_fv) or g.can_process() or (_held and (g.title == null or g.title.is_leaving())):
		_give_back()               # the fight goes on, or it is another one: the lens is where it belongs
		return
	var real := minf(dt / maxf(Engine.time_scale, 0.01), 0.1)
	k = clampf(k + real / (COME_S if on else -LEAVE_S), 0.0, 1.0)
	if k <= 0.0:
		_give_back()
		return
	g.activity.lift(real)
	_act_out(real)
	_show(real)


## What he does meanwhile, all of it clips he has.
func _act_out(dt: float) -> void:
	var to := _want if on else g.player.facing
	_t += dt
	if on and _act == 0 and _t > WRAP_AFTER and k >= 1.0:
		_act = 1
		_t = 0.0
		_fv.play_one_shot("victory", _fv._clip_len("victory"))
	elif _act == 1 and _t > _fv._clip_len("victory") - 0.02:
		_act = 2
		_t = 0.0
		_fv.play_one_shot("victory_hold", EASE_S)
	elif _act == 2 and _t > EASE_S:
		_act = 0
		_t = WRAP_AFTER - AGAIN_S
	if not on and _act > 0:
		_act = 0
		_fv.play_one_shot("", 0.0)
	_tick += dt
	while _tick >= Sim.DT:
		_tick -= Sim.DT
		var off := wrapf(to - _stand.facing, -PI, PI)
		var step := minf(TURN * (1.0 if on else 3.0) * Sim.DT, absf(off) * 0.16 + 0.001)
		_stand.facing = wrapf(_stand.facing + clampf(off, -step, step), -PI, PI)
		_fv.push_state(_stand)
	_fv.render(_stand, _tick / Sim.DT, dt)


func _show(_dt: float) -> void:
	var s := smoothstep(0.0, 1.0, k)
	var foot := _stand.pos
	var was := _from.origin - foot
	var r := lerpf(Vector2(was.x, was.z).length(), _dist, s)
	var a := atan2(was.x, was.z) + _way * s
	var mid := foot + Vector3(0, AT, 0)
	var eye := foot + Vector3(sin(a) * r, lerpf(was.y, EYE, s), cos(a) * r)
	if k < 1.0 and k > 0.0:
		var t := _world.arena.segment_hit(mid, eye, 0.15)
		if t >= 0.0:
			eye = mid.lerp(eye, maxf(t, 0.25))
	if _world.arena.open:          # he may stand on a slope
		eye.y = maxf(eye.y, _world.arena.base_floor(eye.x, eye.z) + 0.45)
	# He stands in the middle of his room, not of the screen.
	var vs := get_viewport().get_visible_rect().size
	var fov := lerpf(_from_fov, _fov, s)
	var tall := tan(deg_to_rad(_fov) * 0.5)
	var c := _room.get_center() * 2.0 - Vector2.ONE
	var ahead := eye - _from.basis.z * maxf(was.length(), 1.0)
	var pose := Transform3D(Basis(), eye).looking_at(ahead.lerp(mid, smoothstep(0.0, 0.75, s)), Vector3.UP)
	pose.basis = pose.basis * Basis(Vector3.UP, atan(c.x * tall * vs.x / maxf(vs.y, 1.0)) * s) * Basis(Vector3.RIGHT, atan(c.y * tall) * s)
	if s <= 0.0:
		pose = _from
	var lens := g.cam.cam
	lens.global_transform = pose
	lens.fov = fov
	for i in 4:
		g.cam.side_gone[i] = _gone[i] * (1.0 - smoothstep(0.1, 0.6, s))
	if g.title != null:
		g.title.modulate.a = 0.0 if on and over_words else 1.0 - smoothstep(0.0, 0.5, s)
