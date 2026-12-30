class_name LooseField
extends Node3D
## The small things of a dressed court that a fight can upset: jars, pots, tiles, split wood and staves in the niches of its walls, and the lanterns.
## Presentation only: the rules, the collision and the rivals know nothing of it, and nothing of it is saved.
## tools/blender_env/loose.py takes them out of the walls: one mesh a side, every thing where it was baked, moved by the vertex shader (loose.gdshaderinc);
## so whole and at rest they cost neither time nor a draw more than the wall they were part of. FxDirector says what landed where (blow, gust); the
## strength that arrives decides: a thing rocks, tips over and rolls, or bursts. All that moves is worked out in the frame of its wall
## (u along it, y up, w into it; w = 0 is where the court ends) and stops for good after some seconds, and then this node sleeps.
## Shards and stains are a MultiMesh each, drawn from the first broken pot on. Lanterns swing in the shader alone (lantern.gdshaderinc).

enum Kind {POT, BOWLS, TILE, SPLIT, STAVE, JAR}
enum Does {RESTS, ROCKS, TIPS, ROLLS, FALLS, LIES, BROKEN}

const SIDES: Array[String] = ["north", "east", "south", "west", "lights"]       # as ArenaView.SIDE_NAMES; the last: over the court
const SLOTS := 64
const LAMPS := 32
const SHARDS := 180                  # the oldest go first
const STAINS := 40
const ROCK_AT := 0.10                # what a blow has to bring for each answer, times how heavy the thing is
const TIP_AT := 0.42
const BURST_AT := 0.90
const HEAVY := {Kind.POT: 0.8, Kind.BOWLS: 0.9, Kind.TILE: 0.8, Kind.SPLIT: 0.9, Kind.STAVE: 0.6, Kind.JAR: 1.25}
const SPREADS := 9.0                 # m/s at which a blow runs from thing to thing
const G := 9.8
const NEAR := 0.9                    # m before the wall in which shards may fly freely
const SPOTS := 8                     # contact shadows at most: the stones of the fight share the same forty
const FLAT := 0.055                  # m, the arch of a shard on the floor of the court: under 4 cm high as it lies
const FOOT := 0.26                   # m before the wall within which everything comes to lie
const LOW := 0.036                   # m: no shard lies higher
const OUT_S := 4.0                   # s for which a lantern is dark, and in which it glimmers up again (lantern.gdshaderinc)
const BACK_S := 2.5
const LAMP_REACH := 3.6              # m of wall and floor that lose its light
const VOICES := 3                    # sounds of this at a time
const VOICE_S := 0.35
const ASH := 4                       # the fifth skin
const WALL_U: Array[Vector3] = [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)]       # wall_frames in court_parts.py
const WALL_W: Array[Vector3] = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]


class Thing:
	var side := 0
	var index := 0
	var kind := Kind.POT
	var foot := Vector3.ZERO         # u, y, w
	var r := 0.1
	var h := 0.3
	var room := Vector4.ZERO         # u0, u1, w0, w1 of the board it stands on
	var light := Color.WHITE
	var skin := 0
	var fill := 0                    # 1 water, 2 ash
	var does := Does.RESTS
	var wait := 0.0                  # s until it feels the blow
	var due := 0.0                   # ... and how much of it (times its weight), 0: none
	var due_burst := false
	var push := Vector3.ZERO         # which way, in the frame of the wall
	var t := 0.0
	var at := Vector3.ZERO           # its middle
	var turn := Quaternion.IDENTITY
	var vel := Vector3.ZERO
	var axis := Vector3.RIGHT        # it turns about
	var spin := 0.0
	var lean := 0.0
	var rung := false                # its ring in the dust is seen

	func mid() -> Vector3:
		return foot + Vector3(0.0, h * 0.5, 0.0)


class Lamp:
	var side := 0
	var index := 0
	var at := Vector3.ZERO
	var long := 0.6
	var swing := 1.0
	var out_at := -1.0

	func pane() -> Vector3:
		return at + (Vector3.DOWN * (long - 0.3) if swing > 0.0 else Vector3.UP * 0.4)


var things: Array[Thing] = []
var lamps: Array[Lamp] = []
var fields: VfxFields = null
var heard := Callable()              # (name, at, db, pitch): FxDirector plays it
var dimmed := Callable()             # (PackedVector4Array): x, z, how much, -reach of lanterns that are out: ArenaView lays it on the court
var spots: StoneSpots = null
var rolls := true                    # quality 0: they tip and lie
var _map: ArenaMap
var _half := 15.0
var _mats: Array = [[], [], [], []]             # the materials of each side's things ...
var _lamp_mats: Array = [[], [], [], [], []]    # ... and lanterns
var _mid: Array[PackedVector4Array] = []
var _at: Array[PackedVector4Array] = []
var _turn: Array[PackedVector4Array] = []
var _hung: Array[PackedVector4Array] = []
var _told: Array[PackedVector4Array] = []
var _due: Array[bool] = [false, false, false, false]
var _busy: Array[Thing] = []
var _dark: Array[Lamp] = []
var _shards: MultiMeshInstance3D
var _stains: MultiMeshInstance3D
var _next_shard := 0
var _spotted := 0
var _next_stain := 0
var _laid := {}                     # marks up on the boards: instance -> [side, where]
var _struck := false               # a lantern was told of a blow
var _wet: Array[Vector3] = []       # where water has run out
var _flying: Array[int] = []
var _s_at := PackedVector3Array()    # shards, in the world
var _s_vel := PackedVector3Array()
var _s_turn: Array[Quaternion] = []
var _s_axis := PackedVector3Array()
var _s_spin := PackedFloat32Array()
var _s_size := PackedVector3Array()
var _s_wall := PackedInt32Array()    # side, and the board it flew from (index of the thing)
var _s_floor := PackedFloat32Array()
var _runs: Array[Vector4] = []       # stains that still run: instance, age, how fast, how far
var _voices := PackedFloat32Array()
var _clock := 0.0
var _priming := false
var _rng := RandomNumberGenerator.new()


## `laid`: <court>_loose.tres; mats, lamp_mats: for each side the materials that need to be told.
func lay(laid: Resource, map: ArenaMap, mats: Array, lamp_mats: Array, shard: Mesh, shard_mat: Material, grunge: Texture2D) -> void:
	name = "Loose"
	_map = map
	_half = map.half_size
	_mats = mats
	_lamp_mats = lamp_mats
	_rng.seed = 5
	for i in 4:
		for list: Array in [_mid, _at, _turn]:
			var a := PackedVector4Array()
			a.resize(SLOTS)
			list.append(a)
		_turn[i].fill(Vector4(0, 0, 0, 1))
	for i in 5:
		for list: Array in [_hung, _told]:
			var a := PackedVector4Array()
			a.resize(LAMPS)
			list.append(a)
	var v: PackedFloat32Array = laid.get_meta("things")
	for i in range(0, v.size(), 18):
		var t := Thing.new()
		t.side = int(v[i])
		t.index = int(v[i + 1])
		t.kind = int(v[i + 2]) as Kind
		t.foot = Vector3(v[i + 3], v[i + 4], v[i + 5])
		t.r = v[i + 6]
		t.h = v[i + 7]
		t.room = Vector4(v[i + 8], v[i + 9], v[i + 10], v[i + 11])
		t.light = Color(v[i + 12], v[i + 13], v[i + 14], v[i + 15])
		t.skin = int(v[i + 16])
		t.fill = int(v[i + 17])
		var m := world_of(t.side, t.mid())
		_mid[t.side][t.index] = Vector4(m.x, m.y, m.z, floorf(minf(v[i + 13] * 1.3, 1.0) * 63.0) + minf(v[i + 14] * 1.3, 0.99))      # w: bounce and lamplight, for faces that come to light
		things.append(t)
	v = laid.get_meta("lanterns")
	for i in range(0, v.size(), 7):
		var l := Lamp.new()
		l.side = int(v[i])
		l.index = int(v[i + 1])
		l.at = Vector3(v[i + 2], v[i + 3], v[i + 4])
		l.long = v[i + 5]
		l.swing = v[i + 6]
		_hung[l.side][l.index] = Vector4(l.at.x, l.at.y, l.at.z, l.swing)
		lamps.append(l)
	_shards = _many("Shards", SHARDS, shard, shard_mat)
	var quad := PlaneMesh.new()
	quad.size = Vector2(2, 2)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://presentation/shaders/loose_stain.gdshader")
	sm.set_shader_parameter(&"grunge_tex", grunge)
	sm.render_priority = -21          # under the marks of the fight
	_stains = _many("Stains", STAINS, quad, sm)
	_s_at.resize(SHARDS)
	_s_vel.resize(SHARDS)
	_s_axis.resize(SHARDS)
	_s_size.resize(SHARDS)
	_s_turn.resize(SHARDS)
	_s_spin.resize(SHARDS)
	_s_wall.resize(SHARDS)
	_s_floor.resize(SHARDS)
	_voices.resize(VOICES)
	for i in 4:
		_tell(i, &"loose_mid", _mid[i])
		_tell(i, &"loose_at", _at[i])
		_tell(i, &"loose_turn", _turn[i])
	for i in 5:
		for m: ShaderMaterial in _lamp_mats[i]:
			m.set_shader_parameter(&"lamp_at", _hung[i])
			m.set_shader_parameter(&"lamp_told", _told[i])
	set_process(false)


func _many(nm: String, n: int, mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = MultiMesh.new()
	mi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	mi.multimesh.use_colors = nm == "Shards"
	mi.multimesh.use_custom_data = true
	mi.multimesh.mesh = mesh
	mi.multimesh.instance_count = n
	mi.multimesh.visible_instance_count = 0
	mi.material_override = mat
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-_half - 1.5, -1.0, -_half - 1.5), Vector3(_half * 2.0 + 3.0, 6.0, _half * 2.0 + 3.0))
	mi.visible = false
	add_child(mi)
	return mi


## Behind the cover of the first frames one shard and one stain are drawn, so nothing of this is compiled in a fight.
func prime(on: bool) -> void:
	if on == _priming:
		return
	_priming = on
	for mi: MultiMeshInstance3D in [_shards, _stains]:
		if on:
			mi.multimesh.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -0.5, 0)))
			mi.multimesh.visible_instance_count = 1
		else:
			mi.multimesh.visible_instance_count = _count(mi)
		mi.visible = mi.multimesh.visible_instance_count > 0


func _count(mi: MultiMeshInstance3D) -> int:
	return mini(_next_shard, SHARDS) if mi == _shards else mini(_next_stain, STAINS)


## Everything whole and in its place again: the court is entered anew.
func renew() -> void:
	_busy.clear()
	_flying.clear()
	_runs.clear()
	_wet.clear()
	_laid.clear()
	_spotted = 0
	for t in things:
		if spots != null and t.does != Does.RESTS:
			spots.drop(_spot_of(t))
		t.does = Does.RESTS
		t.due = 0.0
		t.rung = false
		_at[t.side][t.index] = Vector4.ZERO
	for i in 4:
		_tell(i, &"loose_at", _at[i])
	_struck = true
	_forget()
	_next_shard = 0
	_next_stain = 0
	for mi: MultiMeshInstance3D in [_shards, _stains]:
		mi.multimesh.visible_instance_count = 0
		mi.visible = false
	set_process(false)


## The clock begins again from 0: what was told by the old one must not come true a second time.
func _forget() -> void:
	if not _struck:
		return
	_struck = false
	for l in lamps:
		l.out_at = -1.0
		_told[l.side][l.index] = Vector4.ZERO
	for i in 5:
		for m: ShaderMaterial in _lamp_mats[i]:
			m.set_shader_parameter(&"lamp_told", _told[i])
	if not _dark.is_empty():
		_dark.clear()
		_dim()


## The wall of a side has gone out of the picture, or comes back: what lies on its boards goes with it.
func sunk(side: int, on: bool) -> void:
	for i in mini(_next_shard, SHARDS):
		if things[_s_wall[i]].side == side and _s_at[i].z >= 0.0:
			if on:
				_shards.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 1e-4), Vector3(0, -50, 0)))
			else:
				_place_shard(i)
	for i in _laid:
		var at: Transform3D = _laid[i][1]
		if _laid[i][0] == side:
			_stains.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 1e-4), Vector3(0, -50, 0)) if on else at)


func is_whole() -> bool:
	return things.all(func(t: Thing) -> bool: return t.does == Does.RESTS and t.due == 0.0)


# ---------------------------------------------------------------- the frame of a wall

func world_of(side: int, p: Vector3) -> Vector3:
	return WALL_W[side] * (_half + p.z) + WALL_U[side] * p.x + Vector3(0.0, p.y, 0.0)


func wall_of(side: int, p: Vector3) -> Vector3:
	return Vector3(p.dot(WALL_U[side]), p.y, p.dot(WALL_W[side]) - _half)


func _dir_of(side: int, d: Vector3) -> Vector3:
	return Vector3(d.dot(WALL_U[side]), d.y, d.dot(WALL_W[side]))


func _turn_of(side: int, q: Quaternion) -> Quaternion:
	var b := Basis(WALL_U[side], Vector3.UP, WALL_W[side])      # (a left-handed frame: the product is a turn all the same)
	return (b * Basis(q) * b.transposed()).get_rotation_quaternion()


# ---------------------------------------------------------------- what reaches them

## Something struck at `at`: `power` about 1 for a full stone, felt by things up to `reach` metres away, thrown along `dir` or else away from the blow.
func blow(at: Vector3, power: float, reach: float, dir: Vector3 = Vector3.ZERO) -> void:
	if power <= 0.0 or minf(absf(absf(at.x) - _half), absf(absf(at.z) - _half)) > reach + 0.7 and not _near_a_lamp(at, reach):
		return
	var by_side: Array[Vector3] = []
	for i in 4:
		by_side.append(wall_of(i, at))
	for t in things:
		var p := by_side[t.side]
		if p.z < -reach - 0.7 or t.does == Does.BROKEN:
			continue
		var m := t.at if t.does != Does.RESTS else t.mid()
		if absf(p.z - m.z) > reach + 0.6:
			continue
		var d := m - p
		var near := maxf(absf(d.y) - t.h * 0.5, 0.0)
		var far := maxf(Vector2(d.x, near).length(), absf(d.z) - 0.6)      # a niche is no further away than its mouth
		if far >= reach:
			continue
		var k := power * pow(1.0 - far / reach, 1.3)
		var way := _dir_of(t.side, dir) if dir != Vector3.ZERO else Vector3.ZERO
		_feel(t, k, Vector3(signf(d.x) * 0.7 + way.x, 0.0, way.z * 0.4 - 0.35).normalized(), far / SPREADS, true)
	for l in lamps:
		var d := l.pane() - at
		var k := power * (1.0 - Vector3(d.x, d.y * (0.5 if d.y > 0.0 else 1.0), d.z).length() / (reach + 0.3))      # stones strike a wall at the height of the chest
		if k > 0.06:
			strike_lamp(l, Vector2(d.x, d.z).normalized() * minf(k, 1.0) * 0.75, k > 0.42)


func _near_a_lamp(at: Vector3, reach: float) -> bool:
	return lamps.any(func(l: Lamp) -> bool: return l.pane().distance_to(at) < reach + 0.3)


## Air runs from `at` along `dir` (or, without one, to all sides): what is light tips over, what is heavy rocks, nothing breaks before it falls.
## The lanterns feel it by themselves (WorldForce).
func gust(at: Vector3, dir: Vector3, power: float, reach: float) -> void:
	for t in things:
		if t.does != Does.RESTS:
			continue
		var d := world_of(t.side, t.mid()) - at
		var far := Vector2(d.x, d.z).length()
		if far > reach or dir != Vector3.ZERO and Vector2(d.x, d.z).normalized().dot(Vector2(dir.x, dir.z).normalized()) < 0.55:
			continue
		var light := clampf(1.35 - t.h * t.r * 9.0, 0.35, 1.2)
		var k := minf(power * light * (1.0 - 0.75 * far / reach), BURST_AT * 0.9)
		var way := _dir_of(t.side, dir if dir != Vector3.ZERO else d.normalized())
		_feel(t, k * float(HEAVY[t.kind]), Vector3(way.x + _rng.randf_range(-0.3, 0.3), 0.0, minf(way.z, 0.2) * 0.4 - 0.15).normalized(), far / 14.0, false)


func _feel(t: Thing, k: float, way: Vector3, wait: float, burst: bool) -> void:
	k /= float(HEAVY[t.kind])
	if k < ROCK_AT or t.due > k:
		return
	if t.due == 0.0 and t.does in [Does.RESTS, Does.LIES]:
		_busy.append(t)
	if t.due == 0.0:
		t.wait = wait + _rng.randf() * 0.05
	t.due = k
	t.due_burst = burst
	t.push = way
	_wake()


## The lantern gets a blow of its own (rad, x and z of the world); `out`: it goes out.
func strike_lamp(l: Lamp, lean: Vector2, out: bool) -> void:
	var clock := WorldForce.clock()
	_struck = true
	_wake()
	var was := _told[l.side][l.index]
	if l.swing > 0.0 and (was.z > clock or Vector2(was.x, was.y).length() * exp(-0.9 * (clock - was.z)) < lean.length()):
		WorldForce.run(5.0)
		was = Vector4(lean.x, lean.y, clock, was.w)
		_say(&"lantern_chain", l.at, -4.0 + 6.0 * minf(lean.length(), 1.0))
	if out and l.out_at < 0.0:
		WorldForce.run(OUT_S + BACK_S + 0.5)
		l.out_at = maxf(clock, 0.001)
		was.w = l.out_at
		if not _dark.has(l):
			_dark.append(l)
		if fields != null:
			fields.puff(0.0, l.pane(), Vector3(0.0, 0.35, 0.0), 0.05, 0.22, 1.3, Color(0.55, 0.53, 0.50), 0.30, 0.6)
		_wake()
	_told[l.side][l.index] = was
	for m: ShaderMaterial in _lamp_mats[l.side]:
		m.set_shader_parameter(&"lamp_told", _told[l.side])


## How far a lantern leans (rad, x and z) after its own last blow: the same as in the shader, for tests.
static func lean(told: Vector4, now: float) -> Vector2:
	var age := maxf(now - told.z, 0.0)
	return Vector2(told.x, told.y) * exp(-0.9 * age) * sin(4.6 * age)


## How brightly it burns (0..1), as in the shader but for its flicker.
static func lit(out_at: float, now: float) -> float:
	var age := now - out_at
	if out_at <= 0.0 or age < 0.0:
		return 1.0
	var back := clampf((age - OUT_S) / BACK_S, 0.0, 1.0)
	return maxf(1.0 - smoothstep(0.0, 0.18, age), back * back)


# ---------------------------------------------------------------- how they move

func _ready() -> void:
	set_process(false)
	WorldForce.restarted = _forget


func _process(dt: float) -> void:
	WorldForce.run(0.5)
	var now := WorldForce.clock()      # it stands still while a contact is held, and slows down with the fight
	step(clampf(now - _clock, 0.0, minf(dt * 1.5, 0.05)))
	_clock = now


func step(dt: float) -> void:
	if dt <= 0.0:
		return
	for i in VOICES:
		_voices[i] = maxf(_voices[i] - dt, 0.0)
	var i := 0
	while i < _busy.size():
		var t := _busy[i]
		if t.due > 0.0:
			t.wait -= dt
			if t.wait <= 0.0:
				_answer(t)
		_move(t, dt)
		if t.due == 0.0 and t.does in [Does.RESTS, Does.LIES, Does.BROKEN]:
			_busy.remove_at(i)
		else:
			i += 1
	for s in 4:
		if _due[s]:
			_due[s] = false
			_tell(s, &"loose_at", _at[s])
			_tell(s, &"loose_turn", _turn[s])
	_fly(dt)
	_run(dt)
	if not _dark.is_empty():
		_dim()
	var quiet := true
	for s in _voices:
		quiet = quiet and s <= 0.0
	if quiet and _busy.is_empty() and _flying.is_empty() and _runs.is_empty() and _dark.is_empty():
		set_process(false)


func _wake() -> void:
	if not is_processing():
		WorldForce.run(0.5)
		_clock = WorldForce.clock()
		set_process(true)


func _ground(side: int, p: Vector3) -> float:
	var w := world_of(side, Vector3(p.x, p.y, minf(p.z, -0.03)))
	return _map.ground_height(w.x, w.z, maxf(p.y, 0.3), 0.05)


func _tell(side: int, nm: StringName, v: PackedVector4Array) -> void:
	for m: ShaderMaterial in _mats[side]:
		m.set_shader_parameter(nm, v)


func _answer(t: Thing) -> void:
	var k := t.due
	t.due = 0.0
	if t.does == Does.BROKEN:
		return
	var breaks := t.kind not in [Kind.SPLIT, Kind.STAVE]
	if t.due_burst and breaks and k >= BURST_AT:
		_burst(t, t.push * (0.8 + 1.4 * minf(k, 1.6)), k)
		return
	if t.does == Does.RESTS or t.does == Does.ROCKS:
		if k >= TIP_AT and (t.kind != Kind.BOWLS or k > 0.65):
			_tip(t, k)
		else:
			t.does = Does.ROCKS
			t.t = 0.0
			t.lean = clampf(k * 0.45, 0.03, 0.20) * (0.5 if t.kind == Kind.SPLIT else 1.0)
			t.axis = Vector3.UP.cross(Vector3(t.push.x, 0.0, t.push.z * 0.4)).normalized()
			_say(&"wood_clatter" if not breaks else &"clay_knock", world_of(t.side, t.mid()), linear_to_db(clampf(k * 1.6, 0.25, 0.9)), _pitch(t))
	elif t.does == Does.LIES and k >= TIP_AT:
		t.vel = Vector3(t.push.x * k * 1.6, 0.6 * k, minf(t.push.z, 0.0) * k)
		t.spin = 3.0
		t.does = Does.FALLS


static func _pitch(t: Thing) -> float:
	return clampf(1.55 - t.h * 0.85, 0.75, 1.4)


## Over its edge, along the wall or out of the niche; not where another one stands in the way.
func _tip(t: Thing, k: float) -> void:
	var d := Vector3(signf(t.push.x) if t.push.x != 0.0 else 1.0, 0.0, 0.0)
	if t.kind == Kind.STAVE:
		pass
	elif t.kind == Kind.SPLIT:
		t.does = Does.FALLS
		t.at = t.mid()
		t.turn = Quaternion.IDENTITY
		t.vel = Vector3(t.push.x * k * 0.7, 0.9 * k, -1.0 - 0.8 * k)
		t.axis = Vector3(1.0, 0.15, 0.1).normalized()
		t.spin = -2.2
		_ring(t)
		return
	elif t.kind != Kind.TILE:
		var side_free := _free(t, d.x)
		if not side_free and _free(t, -d.x) and _rng.randf() < 0.4:
			d.x = -d.x
			side_free = true
		if not side_free or t.push.z < -0.55 and _rng.randf() < 0.5:
			d = Vector3(0.0, 0.0, -1.0)
	elif not _free(t, d.x):
		d.x = -d.x
	t.does = Does.TIPS
	t.t = 0.0
	t.lean = 0.02
	t.spin = 0.8 + 2.4 * minf(k, 1.0)
	t.axis = Vector3.UP.cross(d)
	t.vel = d
	t.at = t.mid()
	_ring(t)
	_say(&"wood_clatter" if t.kind == Kind.STAVE else &"clay_knock", world_of(t.side, t.at), -5.0, _pitch(t))


func _free(t: Thing, way: float) -> bool:
	var u := t.foot.x + way * (t.r + t.h * 0.75)
	if u < t.room.x or u > t.room.y:
		return false
	for o in things:
		if o != t and o.side == t.side and absf(o.foot.y - t.foot.y) < 0.1 and o.does in [Does.RESTS, Does.ROCKS] \
				and (o.foot.x - t.foot.x) * way > 0.0 and absf(o.foot.x - t.foot.x) < t.r + o.r * 0.5 + t.h * 0.6 and t.kind != Kind.TILE:
			return false
	return true


func _move(t: Thing, dt: float) -> void:
	match t.does:
		Does.ROCKS:
			t.t += dt
			var fast := 9.0 / sqrt(maxf(t.h, 0.15)) * 0.62
			var a := t.lean * exp(-3.2 * t.t) * sin(fast * t.t)
			if t.t > 1.4:
				t.does = Does.RESTS
				_at[t.side][t.index] = Vector4.ZERO
				_due[t.side] = true
				return
			_stand(t, a)
			_show(t, 0.0)
		Does.TIPS:
			var long := maxf(t.h, 0.2)
			t.spin += G * 1.3 / long * sin(t.lean) * dt
			t.lean += t.spin * dt
			var flat := PI * 0.5
			if t.kind == Kind.STAVE:      # it slides down against the end of the niche, or to the floor of it
				flat = PI * 0.5 - 0.02
			if t.lean >= flat:
				t.lean = flat
				_stand(t, flat)
				_lands(t)
			else:
				_stand(t, t.lean)
			_show(t, 0.4 * minf(t.lean, 1.0))
		Does.ROLLS:
			_roll(t, dt)
		Does.FALLS:
			_drop(t, dt)


## Its place while it leans by `a` over the edge of its foot.
func _stand(t: Thing, a: float) -> void:
	var d := t.axis.cross(Vector3.UP) * signf(a if a != 0.0 else 1.0)
	var half := Vector3(t.r, 0.0, 0.19 if t.kind == Kind.TILE else t.r)
	var edge := t.foot + Vector3(d.x * half.x, 0.0, d.z * half.z) * (0.75 if t.kind in [Kind.POT, Kind.JAR, Kind.BOWLS] else 1.0)
	t.turn = Quaternion(t.axis, a)
	t.at = edge + t.turn * (t.mid() - edge)
	if t.does == Does.TIPS and t.kind != Kind.TILE:      # its belly is wider than its foot
		t.at.y = maxf(t.at.y, t.foot.y + lerpf(t.h * 0.5, t.r, smoothstep(0.5, PI * 0.5, a)))


func _lands(t: Thing) -> void:
	var at := world_of(t.side, t.at)
	var wood := t.kind == Kind.STAVE
	_say(&"wood_clatter" if wood else &"clay_knock", at, 0.0, _pitch(t) * 0.92)
	if fields != null:
		fields.dust_burst(at, Vector3.UP, 0.10)
	var d := t.vel
	if d.z < -0.5 and t.at.z < t.room.z + 0.05:      # more than half of it hangs over the edge
		t.vel = Vector3(_rng.randf_range(-0.2, 0.2), 0.0, -0.7)
		t.spin = 2.0
		t.does = Does.FALLS
		return
	if t.kind in [Kind.TILE, Kind.BOWLS] or not rolls:
		_rest(t)
		return
	# it lies along d and rolls across it
	var v := _rng.randf_range(0.25, 0.7) * minf(t.spin * 0.25, 1.2)
	t.vel = Vector3(0.0, 0.0, -v if _rng.randf() < 0.7 else v * 0.6) if absf(d.x) > 0.5 else Vector3(v * signf(t.push.x + 0.01), 0.0, 0.0)
	t.does = Does.ROLLS


func _roll(t: Thing, dt: float) -> void:
	var s := t.vel.length()
	var go := t.vel / maxf(s, 1e-4)
	s = maxf(s - 0.42 * dt, 0.0)
	t.vel = go * s
	t.at += t.vel * dt
	t.turn = Quaternion(Vector3.UP.cross(go), s * dt / maxf(t.r * 0.85, 0.02)) * t.turn
	if t.at.z < t.room.z:
		t.does = Does.FALLS
		t.axis = Vector3.UP.cross(go)
		t.spin = s / t.r
	elif t.at.z + t.r > t.room.w or t.at.x < t.room.x + t.r or t.at.x > t.room.y - t.r or _bumps(t):
		t.vel = -t.vel * 0.3
		t.at += t.vel * dt * 2.0
		if s > 0.12:
			_say(&"wood_clatter" if t.kind == Kind.STAVE else &"clay_knock", world_of(t.side, t.at), -8.0, _pitch(t))
	if t.does == Does.ROLLS and s < 0.02:
		_rest(t)
	_show(t, 0.5)


func _bumps(t: Thing) -> bool:
	for o in things:
		if o != t and o.side == t.side and o.does in [Does.RESTS, Does.ROCKS] and absf(o.foot.y - (t.at.y - t.r)) < 0.12 \
				and absf(o.foot.x - t.at.x) < o.r * 0.7 + (t.h * 0.42 if absf(t.vel.z) > absf(t.vel.x) else t.r) \
				and absf(o.foot.z - t.at.z) < o.r * 0.7 + (t.r if absf(t.vel.z) > absf(t.vel.x) else t.h * 0.42):
			if o.does == Does.RESTS and t.vel.length() > 0.1:
				_feel(o, 0.2 * float(HEAVY[o.kind]), t.vel.normalized(), 0.0, false)
			return true
	return false


func _drop(t: Thing, dt: float) -> void:
	t.vel.y -= G * dt
	t.at += t.vel * dt
	t.turn = Quaternion(t.axis, t.spin * dt) * t.turn
	var over := t.at.z > t.room.z and t.at.y > t.foot.y - 0.1
	t.at.z = clampf(t.at.z, -FOOT + minf(t.r, 0.1), t.room.w - t.r) if over or t.at.y < t.foot.y - 0.1 else clampf(t.at.z, -FOOT + 0.1, t.room.w)
	if not over and t.at.y < t.foot.y:
		t.at.z = minf(t.at.z, -minf(t.r, 0.09) - 0.02)      # before the wall, not in it
	t.at.x = clampf(t.at.x, t.room.x - 0.3, t.room.y + 0.3)
	var ground := t.foot.y if over else _ground(t.side, t.at)
	var thick := minf(t.r, 0.09)
	if t.vel.y < 0.0 and t.at.y - thick <= ground:
		var hard := -t.vel.y
		t.at.y = ground + thick
		if t.kind not in [Kind.SPLIT, Kind.STAVE] and hard > 1.6:
			_burst(t, Vector3(t.vel.x * 0.4, 0.0, -0.35), 0.5 + 0.12 * hard)
			return
		_say(&"wood_clatter" if t.kind in [Kind.SPLIT, Kind.STAVE] else &"clay_knock", world_of(t.side, t.at), linear_to_db(clampf(hard * 0.25, 0.2, 1.0)), _pitch(t))
		t.vel = Vector3(t.vel.x * 0.55, hard * 0.28, t.vel.z * 0.4)
		t.spin *= 0.4
		if hard < 1.3:
			_flat(t, ground)
			_rest(t)
	_show(t, 0.9 if not over else 0.5)


## The way it comes to lie: whatever was its length is level.
func _flat(t: Thing, ground: float) -> void:
	var long := t.turn * (Vector3.UP if t.kind != Kind.SPLIT else Vector3.BACK)
	var level := Vector3(long.x if t.kind != Kind.SPLIT or absf(long.x) > 0.3 else 1.0, 0.0, long.z * 0.25).normalized()
	if absf(long.dot(level)) < 0.999:
		t.turn = Quaternion(long, level) * t.turn
	t.at.y = ground + minf(t.r, 0.09)


func _rest(t: Thing) -> void:
	t.does = Does.LIES
	t.vel = Vector3.ZERO
	_show(t, 0.9 if t.at.z < t.room.z else 0.5)
	if spots != null and t.at.z < t.room.z and _spotted < SPOTS:
		_spotted += 1
		var p := world_of(t.side, t.at)
		spots.put(_spot_of(t), Vector3(p.x, p.y - minf(t.r, 0.09), p.z), 0.10, 0.0)


static func _spot_of(t: Thing) -> int:
	return -1000 - t.side * 100 - t.index


func _show(t: Thing, out: float) -> void:
	var p := world_of(t.side, t.at)
	var q := _turn_of(t.side, t.turn)
	_at[t.side][t.index] = Vector4(p.x, p.y, p.z, maxf(out, 0.001))
	_turn[t.side][t.index] = Vector4(q.x, q.y, q.z, q.w)
	_due[t.side] = true


# ---------------------------------------------------------------- shards, what was in it, and what it leaves

func _burst(t: Thing, way: Vector3, k: float) -> void:
	if t.does == Does.RESTS or t.does == Does.ROCKS:
		t.at = t.mid()
		t.turn = Quaternion.IDENTITY
		_ring(t)
	var big := t.kind == Kind.JAR or t.h > 0.6
	var where := world_of(t.side, t.at)
	t.does = Does.BROKEN
	if spots != null:
		spots.drop(_spot_of(t))
	_at[t.side][t.index] = Vector4(0, 0, 0, -1)
	_due[t.side] = true
	_say(&"clay_burst_large" if big else &"clay_burst_small", where, linear_to_db(clampf(0.6 + 0.3 * k, 0.5, 1.0)), _pitch(t) if not big else 1.0)
	var n := clampi(roundi(5.0 + t.h * 9.0), 6, 12)
	var below := _ground(t.side, t.at)
	var floor_y := below if t.at.z < t.room.z else t.foot.y
	for i in n:
		var a := TAU * (i + _rng.randf()) / n
		var out := Vector3(cos(a), 0.0, sin(a))
		var up := _rng.randf_range(-0.42, 0.42)
		var size := clampf(t.r * _rng.randf_range(0.36, 0.62) * (1.25 - absf(up)), 0.028, 0.095)
		var p := t.at + t.turn * (out * t.r * 0.8 + Vector3(0.0, up * t.h, 0.0))
		var v := (t.turn * out) * _rng.randf_range(0.5, 1.6) * (0.6 + 0.5 * k) + way * _rng.randf_range(0.5, 1.1) + Vector3(0.0, _rng.randf_range(0.4, 1.9), 0.0)
		_shard(t, p, v, Vector3(size, size * 0.8, size * _rng.randf_range(0.7, 1.2)), t.skin, floor_y)
	if fields != null:
		fields.dust_burst(where, (_out(t.side) + Vector3.UP).normalized(), 0.16 + 0.10 * t.h, Color(0.60, 0.47, 0.38))
	if t.fill == 1:
		if fields != null:
			fields.droplet_burst(where, (_out(t.side) + Vector3.UP * 0.6).normalized(), 12.0, 2.0, below, 0.8, 0.022)
		_stain(t.side, Vector3(t.at.x, t.foot.y if t.at.z >= t.room.z else floor_y, minf(t.at.z, t.room.w - 0.25)), 0.34 + 0.2 * t.h, 1, 1.4)
		if t.at.z >= t.room.z:      # over the edge and out along the foot of the wall
			_stain(t.side, Vector3(t.at.x + _rng.randf_range(-0.1, 0.1), below, -0.18), 0.40 + 0.25 * t.h, 1, 3.0)
	elif t.fill == 2:
		if fields != null:
			fields.dust_burst(where, (_out(t.side) + Vector3.UP * 0.4).normalized(), 0.45, Color(0.72, 0.69, 0.65))
		for i in 3:
			_shard(t, t.at + Vector3(_rng.randf_range(-0.06, 0.06), -t.h * 0.3, _rng.randf_range(-0.05, 0.05)), way * 0.15, Vector3(0.11, 0.045, 0.09) * (1.0 - 0.2 * i), ASH, floor_y)


func _out(side: int) -> Vector3:
	return -WALL_W[side]


func _shard(t: Thing, p: Vector3, v: Vector3, size: Vector3, skin: int, floor_y: float) -> void:
	var i := _next_shard % SHARDS
	_next_shard += 1
	_s_at[i] = p
	_s_vel[i] = v
	_s_size[i] = size
	_s_turn[i] = Quaternion(Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn() + 0.01).normalized(), _rng.randf() * TAU) if skin != ASH else Quaternion(Vector3.UP, _rng.randf() * TAU)
	_s_axis[i] = Vector3(_rng.randfn(), _rng.randfn() * 0.4, _rng.randfn() + 0.01).normalized()
	_s_spin[i] = _rng.randf_range(4.0, 16.0) if skin != ASH else 0.0
	_s_wall[i] = things.find(t)
	_s_floor[i] = floor_y
	var l := t.light
	_shards.multimesh.set_instance_color(i, Color(maxf(l.r, 0.45), minf(l.g * 1.5 + 0.06, 1.0), minf(l.b * 1.5 + 0.05, 1.0), clampf(l.a + _rng.randf_range(-0.15, 0.15), 0.0, 1.0) if skin != ASH else 0.8))
	_shards.multimesh.set_instance_custom_data(i, Color(skin, 0.0, 0.0, 1.0))
	_place_shard(i)
	if not _flying.has(i):
		_flying.append(i)
	if not _priming:
		_shards.multimesh.visible_instance_count = mini(_next_shard, SHARDS)
		_shards.visible = true
	_wake()


func _place_shard(i: int) -> void:
	var side := things[_s_wall[i]].side
	_shards.multimesh.set_instance_transform(i, Transform3D(Basis(_turn_of(side, _s_turn[i])) * Basis.from_scale(_s_size[i]), world_of(side, _s_at[i])))


func _fly(dt: float) -> void:
	var j := 0
	while j < _flying.size():
		var i := _flying[j]
		var t := things[_s_wall[i]]
		var v := _s_vel[i]
		var p := _s_at[i]
		v.y -= G * dt
		p += v * dt
		var inside := p.z > 0.0
		var floor_y := _s_floor[i]
		if inside:
			if p.y > t.foot.y - 0.06 and p.z >= t.room.z:
				floor_y = t.foot.y
			if p.z > t.room.w - 0.02:
				p.z = t.room.w - 0.02
				v.z *= -0.3
			if p.x < t.room.x or p.x > t.room.y:
				p.x = clampf(p.x, t.room.x, t.room.y)
				v.x *= -0.3
			if p.y < t.foot.y - 0.06:      # it slipped off the board: down before the wall
				p.z = -0.03
				v.z = minf(v.z, -0.1)
		if not inside or p.z <= 0.0:
			floor_y = _ground(t.side, p)
			if p.z > -0.03:
				p.z = -0.03
			if p.z < -NEAR:      # nothing rolls out to the people
				v.z *= maxf(1.0 - 9.0 * dt, 0.0)
		var lies := floor_y + _s_size[i].y * 0.22
		var done := false
		if p.y <= lies:
			p.y = lies
			var hard := -v.y
			if hard > 1.0 and _s_spin[i] > 6.0:
				_say(&"clay_knock", world_of(t.side, p), -12.0, 1.7)
			v = Vector3(v.x * 0.55, hard * 0.30 if hard > 0.7 else 0.0, v.z * 0.55)
			_s_spin[i] *= 0.5
			if v.y == 0.0:      # it slides, hollow side down, and stays
				var up := _s_turn[i] * Vector3.UP
				var level := Vector3.UP if up.y > 0.0 else Vector3.DOWN
				if up.dot(level) < 0.9995:
					_s_turn[i] = Quaternion(up, level).slerp(Quaternion.IDENTITY, 0.55) * _s_turn[i]
				var s := maxf(Vector2(v.x, v.z).length() - 3.0 * dt, 0.0)
				var g := Vector3(v.x, 0.0, v.z).normalized()
				v = g * s
				done = s < 0.03 and up.dot(level) > 0.998
				if not inside:      # out here nothing is higher than 4 cm
					_s_size[i].y = maxf(minf(_s_size[i].y, FLAT), _s_size[i].y - 0.2 * dt)
					done = done and _s_size[i].y <= FLAT
		else:
			_s_turn[i] = Quaternion(_s_axis[i], _s_spin[i] * dt) * _s_turn[i]
		_s_at[i] = p
		_s_vel[i] = v
		_place_shard(i)
		if done:
			_flying.remove_at(j)
		else:
			j += 1


## The clean ring in the dust where it stood.
func _ring(t: Thing) -> void:
	if t.rung or t.kind in [Kind.TILE, Kind.SPLIT, Kind.STAVE]:
		return
	t.rung = true
	_stain(t.side, t.foot, t.r * 0.95, 0, 0.0)


func _stain(side: int, p: Vector3, r: float, kind: int, runs: float) -> void:
	if kind == 1:      # what is wet already gets no darker
		for q in _wet:
			if q.distance_to(world_of(side, p)) < 0.42:
				return
		_wet.append(world_of(side, p))
	var i := _next_stain % STAINS
	_next_stain += 1
	for k in range(_runs.size() - 1, -1, -1):
		if int(_runs[k].x) == i:
			_runs.remove_at(k)
	var flat := Vector3(r * (1.0 if kind == 0 else 1.25), 1.0, r * (1.0 if kind == 0 else 0.62))
	var where := Transform3D(Basis(WALL_U[side] * flat.x, Vector3.UP, WALL_U[side].cross(Vector3.UP) * flat.z), world_of(side, p) + Vector3(0.0, 0.006 + 0.001 * (i % 4), 0.0))
	_stains.multimesh.set_instance_transform(i, where)
	_laid.erase(i)
	if p.z >= 0.0:
		_laid[i] = [side, where]
	var seed_ := _rng.randf()
	_stains.multimesh.set_instance_custom_data(i, Color(kind, 0.0 if kind == 1 else 1.0, seed_, 0.0))
	if kind == 1:
		_runs.append(Vector4(i, 0.0, runs, seed_))
	if not _priming:
		_stains.multimesh.visible_instance_count = mini(_next_stain, STAINS)
		_stains.visible = true
	_wake()


func _run(dt: float) -> void:
	for k in range(_runs.size() - 1, -1, -1):
		var s := _runs[k]
		s.y += dt
		var u := minf(s.y / s.z, 1.0)
		_stains.multimesh.set_instance_custom_data(int(s.x), Color(1.0, 1.0 - (1.0 - u) * (1.0 - u), s.w, 0.0))
		_runs[k] = s
		if u >= 1.0:
			_runs.remove_at(k)


func _dim() -> void:
	var told := PackedVector4Array()
	var now := WorldForce.clock()
	for k in range(_dark.size() - 1, -1, -1):
		var l := _dark[k]
		var gone := 1.0 - lit(l.out_at, now)
		if now - l.out_at > OUT_S + BACK_S or now < l.out_at:
			_dark.remove_at(k)
			l.out_at = -1.0
		else:
			var p := l.pane()
			told.append(Vector4(p.x, p.z, 0.97 * gone, -LAMP_REACH))
	if dimmed.is_valid():
		dimmed.call(told)


func _say(nm: StringName, at: Vector3, db: float, pitch: float = 1.0) -> void:
	if not heard.is_valid():
		return
	for i in VOICES:
		if _voices[i] <= 0.0:
			_voices[i] = VOICE_S
			heard.call(String(nm), at, db, pitch)
			return
