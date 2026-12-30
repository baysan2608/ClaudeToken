class_name Weather
extends Node3D
## The rain of a court, made by ArenaView where the light is a storm: one wind for the streaks (shaders/env_rain), the sheets far away (env_sheets),
## the leaves and, through WorldForce, the cloth; gusts that come when they are heard (AmbienceBed) or by themselves; hollows of the paving that
## fill; small crowns on whatever moves (heads, shoulders, loose stones, cover); drops that fall off people. Presentation only.
## The shaders hear of it through the global `weather`: how far the sheets have drifted, how thick they are, the gust, how full the hollows are.

const CALM := Vector3(1.1, -8.0, -0.5)       # m/s
const BLOWN := Vector3(4.4, -7.7, -1.9)      # ... at the height of a gust
const RISE_S := 0.7
const FALL_S := 2.6
const FILL_S := 80.0                         # until the hollows are full
const SPOTS := 44                            # drops on people, stones and cover at once
const SPOT_S := 0.13                         # as env_splash
const COVER_NEAR := 9.0                      # m
const STEAMS_C := 160.0                      # a stone this hot steams in the rain

static var _here: Weather

var _arena: ArenaMap
var _rain: ShaderMaterial
var _on: ShaderMaterial
var _mm: MultiMesh
var _mi: MultiMeshInstance3D
var _rng := RandomNumberGenerator.new()
var _run := Vector3.ZERO
var _drift := 0.0
var _gust := 0.0
var _blow := 0.0                             # s the gust still blows
var _next := 6.0
var _fill := 0.0
var _clock := 0.0
var _due := 0.0
var _born := 0                               # drops that landed on something so far
var _at := 0                                 # the next spot
var _tops: Array[int] = []                   # solids that are cover
var _was := {}                               # actor id -> [stunned, on the ground, fall]
var _steam := 0.0


func setup(a: ArenaMap, rain: ShaderMaterial, on: ShaderMaterial) -> void:
	_arena = a
	_rain = rain
	_on = on
	for i in a.solids.size():
		if CameraRig.is_low_cover(a.solids[i]):
			_tops.append(i)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	_mm.mesh = qm
	_mm.instance_count = SPOTS
	for i in SPOTS:
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(-9.0, 1.0, 1.0)), Vector3.ZERO))
		_mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), 1.0, 1.0))
	_mi = MultiMeshInstance3D.new()
	_mi.name = "SplashesOn"
	_mi.multimesh = _mm
	_mi.material_override = on
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mi.custom_aabb = AABB(Vector3(-17, -0.5, -17), Vector3(34, 6, 34))
	add_child(_mi)


func _enter_tree() -> void:
	_here = self
	process_mode = Node.PROCESS_MODE_ALWAYS      # rain does not stop for a menu


func _exit_tree() -> void:
	if _here == self:
		_here = null
		RenderingServer.global_shader_parameter_set(&"weather", Vector4.ZERO)


## A gust goes over the court.
static func gust() -> void:
	if _here != null:
		_here._begin()


func _begin() -> void:
	_blow = _rng.randf_range(1.2, 2.4)
	_next = _rng.randf_range(12.0, 24.0)
	if WorldForce.air.count() == 0 and is_inside_tree() and not get_tree().paused:
		WorldForce.push(Vector3(-15.0, 2.5, _rng.randf_range(-6.0, 6.0)), 0.45, 0.0, 34.0)


func _process(dt: float) -> void:
	_next -= dt
	if _next <= 0.0:
		_begin()
	_blow = maxf(_blow - dt, 0.0)
	_gust = move_toward(_gust, 1.0, dt / RISE_S) if _blow > 0.0 else move_toward(_gust, 0.0, dt / FALL_S)
	var g := smoothstep(0.0, 1.0, _gust)
	var wind := CALM.lerp(BLOWN, g)
	_run += wind * dt
	_drift = fmod(_drift + dt * (0.34 + 0.75 * g), TAU * 100.0)        # (a hundred turns: 1.37 of it comes round there as well)
	_fill = minf(_fill + dt / FILL_S, 1.0)
	_rain.set_shader_parameter("run", _run)
	_rain.set_shader_parameter("velocity", wind)
	RenderingServer.global_shader_parameter_set(&"weather", Vector4(_drift, 0.42 + 0.30 * g, g, _fill))


## Once per drawn frame of a fight, from FxDirector, which knows the people (dt 0 while a contact is held).
static func serve(fx: FxDirector, dt: float) -> void:
	if _here != null and dt > 0.0:
		_here._serve(fx, dt)


func _serve(fx: FxDirector, dt: float) -> void:
	_mi.visible = VfxMaterials.quality >= 1
	var f := fx._fields()
	if not _mi.visible or f == null:
		return
	_clock += dt
	_on.set_shader_parameter("clock", _clock)
	_due += dt * SPOTS / (SPOT_S * 1.6)
	var n := mini(int(_due), 6)
	_due = fmod(_due, 1.0)
	for i in n:
		_spot(fx)
	for a: int in fx.fighters:
		var ac := fx.world.get_actor(a)
		var fv: FighterView = fx.fighters[a]
		if ac != null and fv != null and fv.skel != null:
			_person(f, a, ac, fv, dt)
	_steam -= dt
	if _steam <= 0.0:
		_steam = 0.16
		for b: MatBody in fx.world.bodies:
			if b.alive and b.is_stone() and b.temp > STEAMS_C and b.liquid < 0.5:
				var o := f.in_disc(Vector3.UP)
				f.puff(VfxFields.STEAM, b.pos + o * b.radius * 0.5 + Vector3(0, b.radius * 0.8, 0), Vector3(0.5 + 1.2 * _gust, 0.5, -0.2), 0.10, 0.42, 1.1,
					Color(0.80, 0.85, 0.90), 0.13, 1.0, 0.25)


func _bone(fv: FighterView, nm: String) -> Vector3:
	var i := fv.skel.find_bone(nm)
	return fv.skel.global_transform * fv.skel.get_bone_global_pose(i).origin if i >= 0 else Vector3.INF


## One drop lands: two of three on people, else on a loose stone or on cover.
func _spot(fx: FxDirector) -> void:
	var p := Vector3.INF
	var big := 0.42
	var pick := _rng.randf()
	if pick < 0.62 and not fx.fighters.is_empty():
		var fv: FighterView = fx.fighters.values()[_rng.randi() % fx.fighters.size()]
		if fv == null or fv.skel == null:
			return
		var where := _rng.randi() % 4
		if where == 0:
			p = _bone(fv, "head") + Vector3(_rng.randf_range(-0.07, 0.07), 0.20, _rng.randf_range(-0.07, 0.07))
		else:
			var side := ".L" if where % 2 == 0 else ".R"
			var s := _bone(fv, "upper_arm" + side)
			p = s.lerp(_bone(fv, "forearm" + side), _rng.randf() * _rng.randf()) + Vector3(_rng.randf_range(-0.03, 0.03), 0.055, _rng.randf_range(-0.03, 0.03))
	elif pick < 0.82:
		var b: MatBody = fx.world.bodies[_rng.randi() % fx.world.bodies.size()] if not fx.world.bodies.is_empty() else null
		if b != null and b.alive and b.is_stone() and b.form == Sim.Form.CHUNK:
			var o := _rng.randf() * TAU
			var r := b.radius * 0.6 * sqrt(_rng.randf())
			p = b.pos + Vector3(cos(o) * r, sqrt(maxf(b.radius * b.radius - r * r, 0.0)) * 0.92, sin(o) * r)
			big = 0.6
	elif not _tops.is_empty():
		var i := _tops[_rng.randi() % _tops.size()]
		var s: Dictionary = _arena.solids[i]
		p = Vector3(_rng.randf_range(s.min.x, s.max.x), _arena.top(i) + 0.01, _rng.randf_range(s.min.z, s.max.z))
		big = 0.8
	if not p.is_finite():
		return
	_mm.set_instance_transform(_at, Transform3D(Basis.from_scale(Vector3(_clock, big, 1.0)), p))
	_at = (_at + 1) % SPOTS
	_born += 1


## Drops off elbows, hands and hems; a shake of water when somebody is struck or comes down.
func _person(f: VfxFields, id: int, ac: ActorState, fv: FighterView, dt: float) -> void:
	var was: Array = _was.get(id, [0.0, true, 0.0])
	var struck := ac.stun > float(was[0]) + 0.08
	var down := ac.grounded and not bool(was[1]) and float(was[2]) < -2.5
	_was[id] = [ac.stun, ac.grounded, ac.vel.y]
	var fy := ac.ground_y
	if (struck or down) and not ac.in_water:
		for nm: String in ["head", "upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R"]:
			var p := _bone(fv, nm)
			if not p.is_finite():
				continue
			for i in f.amount(4.0):
				var o := f.in_disc(Vector3.UP)
				f.drop(VfxFields.WATER, p + o * 0.08, ac.vel * 0.35 + o * _rng.randf_range(0.6, 2.2) + Vector3(0, _rng.randf_range(0.2, 1.9), 0), _rng.randf_range(0.006, 0.016),
					0.7, Color(0.80, 0.90, 0.98), 0.8, fy)
	if _rng.randf() > dt * 9.0:
		return
	var nm: String = ["forearm.L", "forearm.R", "hand.L", "hand.R", "shin.L", "shin.R"][_rng.randi() % 6]
	var q := _bone(fv, nm)
	if q.is_finite():
		var o := f.in_disc(Vector3.UP)
		f.drop(VfxFields.WATER, q + o * (0.09 if nm.begins_with("shin") else 0.03) - Vector3(0, 0.04, 0), ac.vel * 0.5, _rng.randf_range(0.007, 0.011), 0.6, Color(0.80, 0.90, 0.98), 0.8, fy)
