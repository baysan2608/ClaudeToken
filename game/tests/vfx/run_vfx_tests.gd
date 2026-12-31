extends SceneTree
## Headless checks of the VFX layer: public API, pooling, field caps, and the motion rules a still cannot show
## (stones roll without slipping and come to rest on a face). Picked up by tools/scripts/test_all.sh.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_vfx_tests.gd
## Exits with code 0 on success, 1 on failure.

var _fails: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	await _run()


func _run() -> void:
	# (async: prewarm awaits frames)
	var root_node := Node3D.new()
	root.add_child(root_node)
	var pool := VfxPool.new()
	root_node.add_child(pool)

	# --- stone continuum (same instance, continuous parameters)
	var st: StoneView = pool.get_fx("stone")
	st.setup(7, 0.4)
	for i in 11:
		var t: float = float(i) / 10.0
		st.set_thermal(minf(t * 2.0, 1.0), clampf(t * 2.0 - 0.6, 0.0, 1.0))
		st.set_crust(clampf(t * 2.0 - 1.0, 0.0, 1.0))
	_check(is_equal_approx(st.get_crust(), 1.0), "stone crust reached 1")
	st.reset()
	_check(st.get_heat() == 0.0 and st.get_melt() == 0.0, "stone reset")
	var mesh: ArrayMesh = VfxMesh.rock_mesh(7)
	var tris: int = mesh.surface_get_array_index_len(0) / 3
	_check(tris >= 200 and tris <= 500, "rock triangle count in 200..500 (got %d)" % tris)
	_check(VfxMesh.rock_mesh(7) == mesh, "rock mesh cached per seed")

	# --- lava wave
	var lw: LavaWaveView = pool.get_fx("lava_wave")
	var pts := PackedVector3Array([Vector3(0, 0.5, 0), Vector3(1, 0.5, 0), Vector3(1.1, 0.0, 0), Vector3(2, 0.0, 0.2)])
	var wd := PackedFloat32Array([1.0, 1.1, 1.2, 1.3])
	lw.set_path(pts, wd)
	lw.set_state(1.0, 0.2, 1.0)
	lw.advance(0.1)
	_check(lw.get_child_count() > 0, "lava built")

	# --- water
	# (the body of water itself: run_water_tests.gd)
	var ws: WaterShieldView = pool.get_fx("water_shield")
	ws.setup(0.16)
	ws.face(Vector3.RIGHT)
	ws.impact(Vector3(0.4, 1, 0))
	ws.advance(0.2)
	ws.let_go(0.0)
	_check(ws.visible, "a guard of water does not vanish: it tears")
	for i in 20:
		ws.advance(0.02)
	_check(not ws.visible, "and then it is gone")
	var ice: IceView = pool.get_fx("ice")
	ice.setup(0.2, true, 4)
	ice.set_melt(0.4)
	ice.track(Vector3.UP, Vector3(9, 0, 0), false, false, Vector3.RIGHT, 0.016)

	# --- stones: roll without slipping, then settle on a stable face
	var rs: StoneView = pool.get_fx("stone")
	for sd_ in [3, 8, 21, 50]:
		rs.reset()
		rs.setup(sd_, 0.25)
		var p := Vector3(0, 0.2, 0)
		var v := Vector3(3.0, 0, 1.0)
		for i in 40:
			p += v / 60.0
			rs.track(p, v, true, false, 1.0 / 60.0)
		var w: Vector3 = rs.angular_velocity()
		_check(absf(w.length() * 0.25 - v.length()) < 0.75, "rolling speed matches ground speed (%.2f vs %.2f)" % [w.length() * 0.25, v.length()])
		_check(w.normalized().dot(Vector3.UP.cross(v).normalized()) > 0.98, "rolls about the axis across its path")
		for i in 180:
			rs.track(p, Vector3.ZERO, true, false, 1.0 / 60.0)
		_check(rs.angular_velocity().length() < 0.05, "stone %d settles (%.3f rad/s)" % [sd_, rs.angular_velocity().length()])
		_check(absf(rs.position.y - 0.2) < 0.25 * 0.6, "resting stone sits near its body (%.3f)" % rs.position.y)
		_check(rs.is_asleep(), "a settled stone stops being worked out")
		rs.track(p, Vector3(2, 0, 0), true, false, 1.0 / 60.0)
		_check(not rs.is_asleep() and rs.angular_velocity().length() > 0.5, "a push wakes it")
	_rest_poses()

	# --- particle fields: hard caps, quality scaling, marks fade
	var f: VfxFields = pool.fields
	_check(f == pool.fields, "one field set per pool")
	f.clear()
	for i in 1500:
		f.puff(VfxFields.DUST, Vector3.ZERO, Vector3.UP, 0.1, 0.2, 1.0, Color.WHITE, 0.4)
		f.mark("crack", Vector3(i, 0, 0), 0.5, 12.0)
	_check(f.alive_count(VfxFields.PUFF) <= f.cap(VfxFields.PUFF), "puff cap respected (%d)" % f.alive_count(VfxFields.PUFF))
	_check(f.alive_count(VfxFields.MARK) <= f.cap(VfxFields.MARK), "mark cap respected (%d)" % f.alive_count(VfxFields.MARK))
	f.clear()
	_check(f.alive_count(VfxFields.PUFF) == 0, "clear empties the fields")
	_crowds(f)
	var im: ImpactFX = pool.get_fx("impact")
	im.block(Vector3.UP, Vector3.FORWARD, 1.0, 0.0)
	im.deflect(Vector3.UP, Vector3.FORWARD, Vector3.RIGHT, 1.0, 0.0)
	im.perfect(Vector3.UP, Vector3.BACK, 0.0)
	im.hit(Vector3.UP, Vector3.FORWARD, 12.0, 2, 0.0)
	_check(f.alive_count(VfxFields.FLASH) >= 4, "contacts draw flashes")
	var hd: HeatDrawFX = pool.get_fx("heat_draw")
	hd.connect_points(Vector3.ZERO, Vector3.ONE, 0.2, true, 1.0)
	hd.advance(0.1)
	_check(hd.is_playing(), "heat stream runs while connected")
	hd.let_go()
	for i in 60:
		hd.advance(0.05)
	_check(not hd.is_playing(), "heat stream fades after let_go")

	# --- one-shots
	var fb: FireBurstFX = pool.get_fx("fire_burst")
	fb.play(Vector3.ZERO, Vector3.FORWARD, 3.0, 1.0)
	_check(fb.is_playing(), "fire burst playing")
	for i in 40:
		fb.advance(0.02)
	_check(not fb.is_playing(), "fire burst finished")
	# a stopped jet: no flame may come to rest behind the plane that stopped it, whatever the size of the sprite
	for q in 3:
		VfxMaterials.quality = q
		for len_ in [0.4, 1.2, 2.6]:
			fb.play(Vector3(1, 1, 1), Vector3(1, 0, 0.3), len_, 1.0, 0.0, Vector3(-1, 0, 0))
			_check(fb.farthest <= len_ + 0.001, "flames end at the guard (%.2f of %.2f m)" % [fb.farthest, len_])
	VfxMaterials.quality = 2
	fb.play(Vector3.ZERO, Vector3.FORWARD, 3.0, 1.0)
	_check(fb.farthest > 2.4, "an open jet uses its range (%.2f of 3 m)" % fb.farthest)
	_flame_stops(root_node)
	# Burley + GGX drops the sunlight in some pipeline variants (docs/VFX.md, "Light variants")
	for sh in ["stone", "lava_flow", "ice", "field_chip", "field_mark"]:
		var code: String = (load("res://presentation/shaders/%s.gdshader" % sh) as Shader).code
		_check(code.contains("diffuse_lambert") and not code.contains("diffuse_burley"), "%s is lit with lambert" % sh)
	var fc: FireChargeFX = pool.get_fx("fire_charge")
	fc.set_charge(0.5)
	fc.advance(0.1)
	var la: LightningArcFX = pool.get_fx("lightning_arc")
	la.strike(PackedVector3Array([Vector3.ZERO, Vector3(2, 1, 0), Vector3(4, 0, 1)]), 99)
	_check(la.is_playing(), "lightning playing")
	for i in 20:
		la.advance(0.02)
	_check(not la.is_playing(), "lightning finished")
	var ca: ChargeAimFX = pool.get_fx("charge_aim")
	ca.set_aim(Vector3.ZERO, Vector3(3, 0, 0), 0.4)
	var ap: AirPushFX = pool.get_fx("air_push")
	ap.play(Vector3.ZERO, Vector3.FORWARD, 1.5, 6.0)
	ap.advance(0.2)
	var gt: GlideTrailFX = pool.get_fx("glide_trail")
	gt.begin(null)
	for i in 10:
		gt.push(Vector3(i * 0.3, 1, 0))
		gt.advance(0.03)
	gt.end()
	var dp: DustPuffFX = pool.get_fx("dust_puff")
	dp.play(Vector3.ZERO, Vector3.UP, 1.0)
	var sf: SteamFX = pool.get_fx("steam")
	sf.play(Vector3.ZERO, 0.8)
	var sp: SplashFX = pool.get_fx("splash")
	sp.play(Vector3.ZERO, Vector3.UP, 1.0)
	var em: EmberFX = pool.get_fx("ember")
	em.play(Vector3.ZERO, Vector3.UP, 1.0)
	var sd: ScorchDecal = pool.get_fx("scorch_decal")
	sd.place(Vector3.ZERO, 1.0, "scorch", 3.0)
	var ew: EarthWallView = pool.get_fx("earth_wall")
	ew.setup(3)
	ew.set_rise(0.5)
	ew.set_damage(0.5)
	# up it shoots, down it is taken back: slowly at first and slowly at the end, and in one piece where it turns round
	var went: Array[float] = []
	var place := PackedVector4Array()
	var turn := PackedVector4Array()
	for up in [1.0, 1.0, 0.85, 0.7, 0.55, 0.4, 0.25, 0.1, 0.0]:
		ew.set_rise(up)
		ew.pose_pieces(place, turn)
		went.append(place[0].y)
	var most := 0.0
	for i in range(2, went.size()):
		most = maxf(most, went[i - 1] - went[i])
	_check(went[1] - went[2] < most * 0.6 and went[7] - went[8] < most * 0.6 and most < (went[0] - went[8]) * 0.36,
		"a wall sinks slowly, fast, slowly %s" % [went])
	ew.set_rise(0.3)
	ew.pose_pieces(place, turn)
	var on_its_way: float = place[0].y
	ew.set_rise(0.28)
	ew.pose_pieces(place, turn)
	_check(on_its_way - place[0].y < (went[0] - went[8]) * 0.12, "let go on its way up it turns round without a jump")

	# --- pool caps / recycling / release
	var stones: Array = []
	for i in 30:
		var s: Node = pool.get_fx("stone")
		_check(s != null, "recycling pool never returns null at cap")
		stones.append(s)
	var stats: Dictionary = pool.get_stats()
	_check(stats["stone"][0] <= 24, "stone cap 24 respected (active %d)" % stats["stone"][0])
	pool.recycle_oldest = false
	pool.release_all()
	for i in 24:
		pool.get_fx("stone")
	_check(pool.get_fx("stone") == null, "returns null at cap when recycle_oldest = false")
	pool.release_all()
	_check(pool.get_stats()["stone"][0] == 0, "release_all frees everything")
	var a: Node = pool.get_fx("dust_puff")
	pool.release(a)
	pool.release(a)  # double release is safe
	_check(pool.get_stats()["dust_puff"][0] == 0, "double release safe")

	# --- prewarm cycles every built-in type through the pool and releases them
	var heard: Array[bool] = [false]
	pool.warmed.connect(func() -> void: heard[0] = true, CONNECT_ONE_SHOT)
	await pool.prewarm(Vector3(0, -50, 0), 2)
	_check(heard[0] and not pool.warming, "prewarm says when it is over")
	var total_active: int = 0
	for key in pool.get_stats():
		total_active += int(pool.get_stats()[key][0])
	_check(total_active == 0, "prewarm releases everything (active %d)" % total_active)

	# --- nobody's material may keep the diffuse model that loses the sun
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	(mi.mesh as BoxMesh).material = StandardMaterial3D.new()
	mi.material_override = StandardMaterial3D.new()
	root_node.add_child(mi)
	VfxMaterials.steady_sunlight(root_node)
	_check((mi.material_override as StandardMaterial3D).diffuse_mode == BaseMaterial3D.DIFFUSE_LAMBERT, "override material uses lambert")
	_check((mi.mesh.surface_get_material(0) as StandardMaterial3D).diffuse_mode == BaseMaterial3D.DIFFUSE_LAMBERT, "mesh material uses lambert")
	_check(VfxMaterials.steady_sunlight(root_node) == 0, "a second pass has nothing left to do")

	for t in VfxTextures.BAKED:
		_check(VfxTextures.tex(t) != null, "baked texture %s loads" % t)

	_heat_and_light(pool)

	pool.queue_free()
	await process_frame
	print("vfx: %d passed, %d failed" % [_checks - _fails, _fails])
	quit(0 if _fails == 0 else 1)


## Heat is told by hue at any scene exposure, covers what is behind it, stops at a guard; sudden light obeys the comfort settings.
func _heat_and_light(pool: VfxPool) -> void:
	# additive fire bleaches to cream on a sunlit court: everything burning must be able to cover its background
	for sh in ["fire_jet", "field_flame", "field_spark", "heat_draw", "lightning", "charge_aim"]:
		var code: String = (load("res://presentation/shaders/%s.gdshader" % sh) as Shader).code
		_check(code.contains("blend_premul_alpha"), "%s covers its background" % sh)
		_check(code.contains("expo") or code.contains("vfx_blackbody"), "%s follows the scene exposure" % sh)
	var m: ShaderMaterial = VfxMaterials.make("fire_jet")
	VfxMaterials.set_exposure(1.32)
	_check(absf(float(m.get_shader_parameter("expo")) - 0.92 / 1.32) < 1e-3, "a brighter exposure dims self-lit effects by as much")
	_check(absf(float(VfxMaterials.make("fire_jet").get_shader_parameter("expo")) - 0.92 / 1.32) < 1e-3, "materials made later get it too")
	VfxMaterials.set_exposure(0.92)
	_check(absf(float(m.get_shader_parameter("expo")) - 1.0) < 1e-3, "and it comes back")
	# the body of a stopped jet ends in front of the guard at every moment of its life
	var fb: FireBurstFX = pool.get_fx("fire_burst")
	fb.play(Vector3.ZERO, Vector3.FORWARD, 1.4, 1.0, 0.0, Vector3.BACK)
	var body: ShaderMaterial = (fb.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_override
	var worst: float = 0.0
	var was_root: float = 0.0
	while fb.is_playing():
		worst = maxf(worst, body.get_shader_parameter("head"))
		_check(float(body.get_shader_parameter("root")) >= was_root - 1e-4, "the flame lets go of the hand and never returns")
		was_root = body.get_shader_parameter("root")
		fb.advance(1.0 / 30.0)
	_check(worst > 1.0 and worst <= 1.4, "the body of a stopped jet reaches the guard but not through it (%.2f of 1.4 m)" % worst)
	# comfort: less glare, no flicker, yet the bolt is still drawn
	var cfg: GameSettings = GameSettings.current()
	var before: bool = cfg.reduced_motion
	cfg.reduced_motion = false
	var la: LightningArcFX = pool.get_fx("lightning_arc")
	var path := PackedVector3Array([Vector3.ZERO, Vector3(4, 0, 1)])
	la.strike(path, 5)
	var bolt: ShaderMaterial = (la.get_node("Bolt") as MeshInstance3D).material_override
	var full: float = bolt.get_shader_parameter("intensity")
	_check(float(bolt.get_shader_parameter("steady")) == 0.0, "lightning flickers by default")
	cfg.reduced_motion = true
	la.strike(path, 5)
	_check(VfxMaterials.flash_scale() < 1.0, "comfort setting lowers sudden light")
	_check(float(bolt.get_shader_parameter("steady")) == 1.0, "no flicker with the comfort setting")
	var calm: float = bolt.get_shader_parameter("intensity")
	_check(calm < full and calm > 0.4 * full, "the calm bolt is dimmer but readable")
	cfg.reduced_motion = before
	# the trunk is the widest line of a bolt: width sits in the red vertex channel, order in green
	var cols: PackedColorArray = (la.get_node("Bolt") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var trunk: float = 0.0
	var fork: float = 0.0
	for c in cols:
		if c.g < 0.1:
			trunk = maxf(trunk, c.r)
		else:
			fork = maxf(fork, c.r)
	_check(fork > 0.0 and fork < 0.5 * trunk, "forks stay thinner than half the trunk (%.2f / %.2f)" % [fork, trunk])


## Every pose a stone may come to rest in stands on a broad face that holds it, and a heavy stone picks the steadiest.
## A full field: what is over makes room, bursts get thinner, and the floor takes back what has lain longest. Nothing that is to be seen has to go.
func _crowds(f: VfxFields) -> void:
	var by_hand := f.manual_time
	f.manual_time = true
	var most := f.cap(VfxFields.PUFF)
	_check(f.thin(VfxFields.PUFF) == 1.0, "a burst is whole where there is room")
	for i in most:
		f.puff(VfxFields.DUST, Vector3.ZERO, Vector3.UP, 0.1, 0.2, 3.0 if i % 2 == 0 else 0.3, Color.WHITE, 0.4)
	f.advance(0.4)
	f.robbed.fill(0)
	for i in most / 2:
		f.puff(VfxFields.DUST, Vector3.ZERO, Vector3.UP, 0.1, 0.2, 1.0, Color.WHITE, 0.4)
	_check(f.robbed[VfxFields.PUFF] == 0 and f.living(VfxFields.PUFF) == most, "what is over makes room, the clouds that hang there stay (%d)" % f.robbed[VfxFields.PUFF])
	f.advance(0.2)
	_check(f.amount(20.0, VfxFields.PUFF) < f.amount(20.0) / 2, "a burst into a crowd is thinner (%d of %d)" % [f.amount(20.0, VfxFields.PUFF), f.amount(20.0)])
	f.clear()
	for kind: int in [VfxFields.CHIP, VfxFields.MARK]:
		f.robbed.fill(0)
		for i in f.cap(kind) * 3:
			if kind == VfxFields.CHIP:
				f._chip(VfxFields.STONE, Vector3(0, 0.3, 0), Vector3.UP, 0.05, 1.0, VfxFields.ROCK_TINT, 0.0, 8.0, 0.0, 13.0, 30.0, false)
			else:
				f.mark("crack", Vector3.ZERO, 0.5, 30.0)
			f.advance(20.0 / f.cap(kind))
		_check(f.robbed[kind] == 0, "%s are taken back, not taken away (%d)" % [VfxFields.NAMES[kind], f.robbed[kind]])
	f.clear()
	f.drop(VfxFields.WATER, Vector3(0, 0.5, 0), Vector3.ZERO, 0.02, 2.0, Color.WHITE, 0.9, 0.0)
	f.advance(0.45)
	_check(f.living(VfxFields.DROP) == 0, "a drop is over when it is through the floor")
	f.clear()
	f.manual_time = by_hand


func _rest_poses() -> void:
	for v in VfxMesh.ROCK_VARIANTS:
		var verts: PackedVector3Array = VfxMesh.shape("rock_%d" % v).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var rest: PackedVector3Array = VfxMesh.rock_hull(v).rest
		_check(rest.size() >= 1 and rest.size() <= VfxMesh.REST_MAX, "rock %d has 1..3 rest poses (%d)" % [v, rest.size()])
		var last: float = -INF
		for d in rest:
			var q: Dictionary = VfxMesh.rest_quality(verts, d)
			_check(q.face >= VfxMesh.REST_FACE and q.rise >= VfxMesh.REST_RISE, "rock %d stands firmly (face %.2f, rise %.2f)" % [v, q.face, q.rise])
			_check(VfxMesh.tipsy(q) >= last - 1e-5, "steadiest pose first")
			last = VfxMesh.tipsy(q)


## FxDirector must end a flare at whatever the simulation says stopped it.
func _flame_stops(parent: Node) -> void:
	var w := CombatWorld.new(1)
	var kit: Dictionary = ActorState.new().techniques if "techniques" in ActorState.new() else {}
	var atk := w.add_actor("a", Vector3(0, 0, 0), 0, kit, Sim.Element.FIRE)
	var def := w.add_actor("d", Vector3(0, 0, -3), 1, kit, Sim.Element.WATER)
	def.facing = 0.0
	var fx := FxDirector.new()
	parent.add_child(fx)
	fx.world = w
	var dir := (def.pos - atk.pos).normalized()
	def.facing = atan2(dir.x, dir.z) if ActorState.new().forward().z > 0.0 else atan2(dir.x, dir.z) + PI
	var o := atk.chest()
	var open := fx.flame_stop(atk.id, o, dir, 4.5)
	_check(open.guard == "" and is_equal_approx(open.length, 4.5), "nothing in the way: full range (%s)" % open)
	var hit := fx.flame_stop(atk.id, o, dir, 4.5, [{"type": "hit", "actor": def.id, "attacker": atk.id, "kind": "fire"}] as Array[Dictionary])
	_check(hit.guard == "", "a flare that hits is not cut")
	var blk := fx.flame_stop(atk.id, o, dir, 4.5, [{"type": "block", "actor": def.id, "attacker": atk.id, "kind": "fire_water"}] as Array[Dictionary])
	_check(blk.guard == "water" and blk.length < 2.7, "a blocked flare ends before the defender (%s)" % blk)
	var sh := w.spawn_body(Sim.Mat.WATER, Sim.Form.BLOB, 3.0, def.chest() - dir * 0.8, "test")
	sh.controller = def.id
	sh.last_verb = "shield"
	var s := fx.flame_stop(atk.id, o, dir, 4.5)
	_check(s.guard == "water" and s.length <= 2.2 and s.length > 1.8, "a held shield stops the flame at its sheet (%s)" % s)
	_check((s.normal as Vector3).dot(dir) < -0.5, "the stop faces the flame")
	var cover := fx.flame_stop(atk.id, Vector3(-3.7, 1.0, 1.5), Vector3(0, 0, -1), 4.5)
	_check(cover.guard == "wall" and cover.length < 2.4, "arena cover stops the flame (%s)" % cover)
	fx.queue_free()
