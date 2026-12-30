extends Node3D
## VFX gallery: plays every effect on a small stage lit like the arena and saves one contact sheet per station (time runs left to
## right, top to bottom), so an effect can be judged in motion without the game around it.
##
##   tools/scripts/godot.sh --render --fixed-fps 30 --resolution 640x360 res://tests/vfx/vfx_gallery.tscn -- --out=/abs/dir lava rock
##   options: --q=0|1|2 quality tier   --cols=3   no names = every station
##
## Effects run on the engine clock; --fixed-fps keeps them deterministic however slow the software renderer is.

const FPS: float = 30.0

var _out: String = "/tmp"
var _cols: int = 3
var _only: Array[String] = []
var _cam: Camera3D
var _pool: VfxPool
var _f: VfxFields
var _t: float = 0.0
var _dt: float = 1.0 / FPS
var _n: Dictionary = {}      # nodes of the running station
var _slots: Dictionary = {}

# station -> [duration, capture times, camera position, look-at, fov]
var _stations: Dictionary = {
	"rock": [2.6, [0.0, 0.5, 0.85, 1.1, 1.5, 2.5], Vector3(0.0, 1.5, 4.6), Vector3(0.0, 0.5, 0.0), 40.0],
	"rockclose": [0.2, [0.1], Vector3(0.0, 0.9, 1.9), Vector3(0.0, 0.3, 0.0), 40.0],
	"heat": [3.2, [0.3, 0.9, 1.4, 1.9, 2.4, 3.1], Vector3(0.2, 1.5, 2.2), Vector3(0.0, 1.05, 0.0), 40.0],
	"lava": [7.0, [0.25, 0.7, 1.2, 1.7, 3.2, 6.5], Vector3(2.6, 1.9, 4.6), Vector3(-0.2, 0.1, 0.2), 45.0],
	"lavaclose": [1.4, [0.6, 1.2], Vector3(2.4, 0.9, 2.4), Vector3(0.2, 0.15, 0.2), 42.0],
	"water": [2.0, [0.4, 0.7, 0.85, 1.0, 1.15, 1.9], Vector3(0.0, 1.6, 4.4), Vector3(0.3, 0.8, 0.0), 45.0],
	"globe": [1.0, [0.3, 0.6, 0.9], Vector3(0.0, 1.35, 1.7), Vector3(0.0, 1.1, 0.0), 40.0],
	"shield": [1.2, [0.1, 0.5, 0.8, 1.1], Vector3(0.9, 1.7, 2.8), Vector3(0.0, 1.1, 0.0), 42.0],
	"ice": [2.0, [0.2, 0.5, 0.9, 1.15, 1.35, 1.9], Vector3(0.0, 1.4, 3.2), Vector3(0.0, 0.8, 0.0), 42.0],
	"fire": [1.7, [0.35, 0.72, 0.80, 0.90, 1.05, 1.3], Vector3(0.6, 1.8, 5.0), Vector3(0.6, 1.1, 0.0), 45.0],
	"fireblock": [0.9, [0.08, 0.15, 0.22, 0.32, 0.5, 0.8], Vector3(0.6, 1.8, 4.2), Vector3(0.6, 1.1, 0.0), 45.0],
	"lightning": [0.8, [0.10, 0.17, 0.24, 0.34], Vector3(0.0, 1.8, 5.2), Vector3(0.0, 1.0, 0.0), 45.0],
	"air": [1.0, [0.10, 0.2, 0.3, 0.45, 0.6, 0.9], Vector3(0.4, 1.9, 5.6), Vector3(0.6, 0.8, 0.0), 48.0],
	"wall": [2.4, [0.08, 0.2, 0.45, 1.2, 1.7, 2.0], Vector3(1.2, 1.6, 4.0), Vector3(0.0, 0.5, 0.0), 45.0],
	"contacts": [1.0, [0.07, 0.14, 0.24], Vector3(0.0, 1.5, 4.4), Vector3(0.0, 1.2, 0.0), 45.0],
	"marks": [2.0, [0.4, 1.9], Vector3(0.0, 3.4, 3.4), Vector3(0.0, 0.0, 0.3), 45.0],
	"steam": [2.0, [0.3, 0.8, 1.9], Vector3(0.0, 1.5, 4.4), Vector3(0.0, 0.9, 0.0), 45.0],
}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--q="):
			VfxMaterials.quality = int(a.substr(4))
			VfxMaterials.screen_refraction = VfxMaterials.quality >= 1
		elif a.begins_with("--cols="):
			_cols = int(a.substr(7))
		else:
			_only.append(a)
	DirAccess.make_dir_recursive_absolute(_out)
	var arena := ArenaView.new()
	add_child(arena)
	arena.build(_map(), VfxMaterials.quality)
	_cam = Camera3D.new()
	_cam.near = 0.05
	add_child(_cam)
	_cam.current = true
	_pool = VfxPool.new()
	add_child(_pool)
	_run.call_deferred()


func _map() -> ArenaMap:
	var r := Scenarios.build("spar", Progression.new(), 1)
	return r.world.arena


const STAGE := Vector3(-3.0, 0.0, 6.0)      # an open patch of the arena floor


func _run() -> void:
	await get_tree().process_frame
	_f = _pool.fields
	for i in 4:
		await get_tree().process_frame
	await _pool.prewarm(STAGE + Vector3(0, 0.5, 0), 20)
	for key in _stations:
		if not _only.is_empty() and not _only.has(key):
			continue
		await _play(key)
	get_tree().quit()


func _play(key: String) -> void:
	var st: Array = _stations[key]
	_t = 0.0
	_n.clear()
	_slots.clear()
	_f.clear()
	_cam.position = STAGE + st[2]
	_cam.look_at(STAGE + st[3])
	_cam.fov = st[4]
	call("_st_" + key, true)
	for i in 25:          # first use of a pipeline draws through the fallback shader: let it settle, then restart
		await get_tree().process_frame
	_pool.release_all()
	for c in _n.values():
		if c is Node and is_instance_valid(c) and c.get_parent() == self:
			c.queue_free()
	_n.clear()
	_slots.clear()
	_f.clear()
	_t = 0.0
	call("_st_" + key, true)
	var shots: Array[Image] = []
	var times: Array = st[1]
	while _t <= float(st[0]) and shots.size() < times.size():
		await get_tree().process_frame
		_t += _dt
		call("_st_" + key, false)
		if _t >= float(times[shots.size()]):
			await RenderingServer.frame_post_draw
			shots.append(get_viewport().get_texture().get_image())
	var cols: int = mini(_cols, shots.size())
	var rows: int = ceili(float(shots.size()) / cols)
	var sz: Vector2i = shots[0].get_size()
	var sheet := Image.create(sz.x * cols, sz.y * rows, false, Image.FORMAT_RGB8)
	for i in shots.size():
		shots[i].convert(Image.FORMAT_RGB8)
		sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, sz), Vector2i(i % cols, i / cols) * sz)
	sheet.save_jpg("%s/%s.jpg" % [_out, key], 0.9)
	print("saved %s/%s.jpg  draws %d" % [_out, key, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))])
	_pool.release_all()
	for c in _n.values():
		if c is Node and is_instance_valid(c) and c.get_parent() == self:
			c.queue_free()


func _once(k: String, at: float) -> bool:
	if _t >= at and not _n.has(k):
		_n[k] = true
		return true
	return false


func _body(k: String, mat: int, form: int, mass: float, p: Vector3) -> MatBody:
	var b := MatBody.new()
	b.mat = mat
	b.form = form
	b.mass = mass
	b.pos = p
	b.update_radius()
	_n[k] = b
	_slots[k] = MatterTrails.Slot.new()
	return b


func _post(p: Vector3) -> void:       # a fighter-sized stand-in for scale
	var mi := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = 0.24
	c.height = 1.75
	mi.mesh = c
	mi.position = STAGE + p + Vector3(0, 0.875, 0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.20, 0.22, 0.28)
	mi.material_override = m
	add_child(mi)
	_n["post%d" % _n.size()] = mi


# ------------------------------------------------------------------------------------------- stations

## A throw: held and shaking, launched, bouncing, rolling, settling. Row of resting stones behind.
func _st_rock(init: bool) -> void:
	if init:
		_post(Vector3(-2.2, 0, -0.6))
		for i in 4:
			var s: StoneView = _pool.get_fx("stone")
			var r: float = [0.2, 0.227, 0.30, 0.49][i]
			s.setup(11 + i * 5, r)
			s.position = STAGE + Vector3(-1.2 + i * 1.1, r * 0.8 + s._rest_lift(), -1.4)
		var b := _body("b", Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, STAGE + Vector3(-1.9, 1.2, 0.3))
		b.controller = 1
		var v: StoneView = _pool.get_fx("stone")
		v.setup(3, b.radius)
		_n["v"] = v
		return
	var b: MatBody = _n["b"]
	if _t > 0.5:
		if _once("go", 0.5):
			b.controller = -1
			b.vel = Vector3(6.0, 2.2, 0.0)
		_fly(b)
	(_n["v"] as StoneView).track(b.pos, b.vel, b.on_ground, b.controller >= 0, _dt)
	MatterTrails.stone(_slots["b"], b, b.pos, STAGE.y, 0.0, false, _dt, _f)


func _fly(b: MatBody) -> void:
	var fl: float = STAGE.y + b.radius * 0.8
	b.vel.y -= 18.0 * _dt
	b.pos += b.vel * _dt
	b.on_ground = false
	if b.pos.y <= fl:
		b.pos.y = fl
		if b.vel.y < -2.0:
			b.vel.y *= -0.3
		else:
			b.vel.y = 0.0
			b.vel *= 0.93
			b.on_ground = true
			if b.vel.length() < 0.4:
				b.vel = Vector3.ZERO


func _st_rockclose(init: bool) -> void:
	if init:
		for i in 3:
			var s: StoneView = _pool.get_fx("stone")
			s.setup(2 + i * 3, 0.27)
			s.position = STAGE + Vector3(-0.75 + i * 0.75, 0.216 + s._rest_lift(), 0.0)


## Stone in the hands being heated until it sags, then half its heat drawn out again.
func _st_heat(init: bool) -> void:
	if init:
		_post(Vector3(-0.75, 0, 0.0))
		var b := _body("b", Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, STAGE + Vector3(0.1, 1.1, 0.0))
		b.controller = 1
		var v: StoneView = _pool.get_fx("stone")
		v.setup(3, b.radius)
		_n["v"] = v
		_n["h"] = _pool.get_fx("heat_draw")
		return
	var b: MatBody = _n["b"]
	var hand: Vector3 = STAGE + Vector3(-0.42, 1.25, 0.12)
	var heat: float = clampf(_t / 1.2, 0.0, 1.0)
	b.liquid = clampf((_t - 1.1) / 0.8, 0.0, 1.0) * (1.0 - clampf((_t - 2.3) / 1.4, 0.0, 1.0))
	if _t > 2.3:
		heat = 1.0 - 0.6 * clampf((_t - 2.3) / 1.2, 0.0, 1.0)
	var v: StoneView = _n["v"]
	v.set_thermal(heat, b.liquid)
	v.set_crust(clampf((_t - 2.3) / 1.4, 0.0, 1.0) * 0.8)
	v.track(b.pos + Vector3(sin(_t * 3.0) * 0.1, 0, 0), Vector3(cos(_t * 3.0) * 0.3, 0, 0), false, true, _dt, hand)
	MatterTrails.stone(_slots["b"], b, b.pos, STAGE.y, heat, false, _dt, _f)
	(_n["h"] as HeatDrawFX).connect_points(b.pos, hand, b.radius, _t > 2.3, 0.8)


func _st_lava(init: bool) -> void:
	if init:
		_post(Vector3(-2.6, 0, -1.3))
		_n["v"] = _pool.get_fx("lava_wave")
		_n["pts"] = PackedVector3Array([STAGE + Vector3(-2.6, 0, 0.0)])
		_n["p"] = STAGE + Vector3(-2.6, 0, 0.0)
		return
	var p: Vector3 = _n["p"]
	var sp: float = 3.4 * (1.0 - smoothstep(0.9, 1.6, _t))
	var d := Vector3(1.0, 0.0, 0.25 * sin(_t * 2.0)).normalized()
	p += d * sp * _dt
	_n["p"] = p
	var pts: PackedVector3Array = _n["pts"]
	if pts[pts.size() - 1].distance_to(p) > 0.35:
		pts.append(p)
		_n["pts"] = pts
	var use := pts.duplicate()
	if use[use.size() - 1].distance_to(p) > 0.05 or use.size() < 2:
		use.append(p + Vector3(0.01, 0, 0))
	var w := PackedFloat32Array()
	for k in use.size():
		w.append(1.6 * lerpf(0.55, 1.0, float(k) / maxf(1.0, use.size() - 1)))
	var v: LavaWaveView = _n["v"]
	v.set_path(use, w)
	var liq: float = 1.0 - smoothstep(1.6, 6.0, _t)
	v.set_state(liq, clampf(1.0 - liq / 0.85, 0.0, 1.0), sp, 1.0 - smoothstep(5.0, 11.0, _t))


func _st_lavaclose(init: bool) -> void:
	_st_lava(init)


## A bucketful of water held before the hands, then thrown at the floor 3 m away.
func _st_water(init: bool) -> void:
	if init:
		_post(Vector3(-2.0, 0, -0.3))
		_n["pos"] = STAGE + Vector3(-1.5, 1.2, 0.0)
		_n["vel"] = Vector3.ZERO
		_n["g"] = _water(_n["pos"], 12.0)
		return
	if not _n.has("g"):
		return
	var g: WaterBody = _n["g"]
	if _t >= 0.9 and _once("go", 0.9):
		_n["vel"] = Vector3(7.5, 1.8, 0.0)
	var flies := _t >= 0.9
	if flies and g.state != WaterBody.S.FREE:
		_n["vel"] += Vector3(0.0, -9.0 * _dt, 0.0)
		_n["pos"] += _n["vel"] * _dt
		if (_n["pos"] as Vector3).y < 0.10:
			var p := Vector3(_n["pos"].x, 0.0, _n["pos"].z)
			g.strike(p, Vector3.UP)
			(_pool.get_fx("splash") as SplashFX).play(p, Vector3.UP, 0.9, 0.0)
			(_pool.get_fx("scorch_decal") as ScorchDecal).place(p, 0.8, "wet", 99.0)
	_flow(g, _n["pos"], _n["vel"], 12.0, not flies)
	if not g.is_playing():
		_pool.release(g)
		_n.erase("g")


func _water(at: Vector3, kg: float) -> WaterBody:
	var g: WaterBody = _pool.get_fx("water_body")
	g.begin(kg, at, at + Vector3(0.3, -1.0, 0.4), Vector3.RIGHT, Vector3.BACK)
	return g


## As many ticks of the fight as this picture is long.
func _flow(g: WaterBody, at: Vector3, vel: Vector3, kg: float, held: bool) -> void:
	_n["ticks"] = float(_n.get("ticks", 0.0)) + _dt * 60.0
	while float(_n["ticks"]) >= 1.0:
		_n["ticks"] = float(_n["ticks"]) - 1.0
		g.tick(at, vel, kg, held, Vector3.RIGHT)
	g.show_at(1.0)


func _st_globe(init: bool) -> void:
	if init:
		_post(Vector3(0.15, 0, -1.1))
		_n["g"] = _water(STAGE + Vector3(0, 1.15, 0.0), 12.0)
		return
	_flow(_n["g"], STAGE + Vector3(sin(_t * 4.0) * 0.12, 1.15, 0.0), Vector3(cos(_t * 4.0) * 0.5, 0, 0), 12.0, true)


func _st_shield(init: bool) -> void:
	if init:
		_post(Vector3(0.0, 0, 0.0))
		_post(Vector3(-0.6, 0, -3.2))
		var s: WaterShieldView = _pool.get_fx("water_shield")
		s.setup(0.17)
		s.position = STAGE + Vector3(0, 1.25, -0.75)
		s.face(Vector3(0, 0, -1))
		_n["s"] = s
		return
	if _once("hit", 0.7):
		(_n["s"] as WaterShieldView).impact(STAGE + Vector3(0.15, 1.3, -0.9))


func _st_ice(init: bool) -> void:
	if init:
		_n["g"] = _water(STAGE + Vector3(-1.4, 1.2, 0.0), 6.0)
		var c: IceView = _pool.get_fx("ice")
		c.setup(0.2, false, 5)
		c.position = STAGE + Vector3(1.6, 0.14, -0.5)
		return
	(_n["g"] as WaterBody).set_frozen(clampf((_t - 0.1) / 0.45, 0.0, 1.0))
	_flow(_n["g"], STAGE + Vector3(-1.4, 1.2, 0.0), Vector3.ZERO, 6.0, true)
	if _once("spear", 0.7):
		var v: IceView = _pool.get_fx("ice")
		v.setup(0.17, true, 3)
		_n["v"] = v
		_n["b"] = _body("b", Sim.Mat.WATER, Sim.Form.SHARD, 4.0, STAGE + Vector3(-1.4, 0.9, 0.5))
		(_n["b"] as MatBody).vel = Vector3(5.0, 0.6, 0)
	if _n.has("v") and not _n.has("shatter"):
		var b: MatBody = _n["b"]
		b.vel.y -= 6.0 * _dt
		b.pos += b.vel * _dt
		(_n["v"] as IceView).track(b.pos, b.vel, false, false, Vector3.RIGHT, _dt)
		MatterTrails.ice(_slots["b"], b, b.pos, 0.0, _dt, _f)
		if b.pos.y < 0.15:
			_n["shatter"] = true
			_pool.release(_n["v"])
			var p := b.pos
			_f.chip_burst(VfxFields.ICE, p, Vector3.UP, 18.0, 3.6, 0.052, Color(0.62, 0.82, 0.90), 0.0, 1.5)
			_f.mark("frost", Vector3(p.x, 0, p.z), 0.6, 12.0, Vector3.UP, Color(0.70, 0.82, 0.88), 0.85, 0.0, 0.25)


func _st_fire(init: bool) -> void:
	if init:
		_post(Vector3(-1.2, 0, 0.0))
		_post(Vector3(2.0, 0, -0.4))
		_n["c"] = _pool.get_fx("fire_charge")
		return
	if _t < 0.65:
		(_n["c"] as FireChargeFX).position = STAGE + Vector3(-0.7, 1.3, 0.1)
		(_n["c"] as FireChargeFX).set_charge(_t / 0.6)
	if _once("go", 0.65):
		_pool.release(_n["c"])
		(_pool.get_fx("fire_burst") as FireBurstFX).play(STAGE + Vector3(-0.7, 1.3, 0.1), Vector3(1, 0, 0), 3.2, 1.0, 0.0)


## The same jet stopped by a water guard: nothing passes the sheet.
func _st_fireblock(init: bool) -> void:
	if init:
		_post(Vector3(-1.2, 0, 0.0))
		_post(Vector3(2.0, 0, 0.0))
		var s: WaterShieldView = _pool.get_fx("water_shield")
		s.setup(0.17)
		s.position = STAGE + Vector3(1.25, 1.2, 0)
		s.face(Vector3(-1, 0, 0))
		_n["s"] = s
		return
	if _once("go", 0.03):
		(_pool.get_fx("fire_burst") as FireBurstFX).play(STAGE + Vector3(-0.7, 1.3, 0.1), Vector3(1, 0, 0), 1.75, 1.0, 0.0, Vector3(-1, 0, 0))
		(_pool.get_fx("impact") as ImpactFX).block(STAGE + Vector3(1.1, 1.3, 0), Vector3(1, 0, 0), 0.6, 0.0, Sim.Element.FIRE, ImpactFX.WATER_GUARD)
		(_n["s"] as WaterShieldView).impact(STAGE + Vector3(1.1, 1.3, 0))


func _st_lightning(init: bool) -> void:
	if init:
		_post(Vector3(-2.2, 0, 0.0))
		_post(Vector3(1.6, 0, -0.4))
		return
	if _once("go", 0.06):
		(_pool.get_fx("lightning_arc") as LightningArcFX).strike(PackedVector3Array([STAGE + Vector3(-1.8, 1.3, 0.1), STAGE + Vector3(1.5, 1.25, -0.3)]), 5)
		(_pool.get_fx("lightning_arc") as LightningArcFX).strike(PackedVector3Array([STAGE + Vector3(1.6, 0.05, -0.3), STAGE + Vector3(2.8, 0.05, 0.8)]), 9, 0.5)
		_f.mark("web", STAGE + Vector3(1.6, 0, -0.2), 1.15, 0.55, Vector3.UP, Color.WHITE, 1.0, 0.0, 0.1)


func _st_air(init: bool) -> void:
	if init:
		_post(Vector3(-1.6, 0, 0.0))
		_post(Vector3(2.4, 0, -0.4))
		return
	if _once("go", 0.05):
		(_pool.get_fx("air_push") as AirPushFX).play(STAGE + Vector3(-1.3, 1.25, 0.0), Vector3(1, 0, 0), 2.0, 5.5, 0.0)
		(_pool.get_fx("air_push") as AirPushFX).play(STAGE + Vector3(3.4, 0.05, 0.6), Vector3.UP, 1.05, 3.0, 0.0)


func _st_wall(init: bool) -> void:
	if init:
		var w: EarthWallView = _pool.get_fx("earth_wall")
		w.position = STAGE
		w.setup(3, 2.2, 1.5, 0.56)
		_n["w"] = w
		return
	var w: EarthWallView = _n["w"]
	w.set_rise(clampf((_t - 0.03) / 0.3, 0.0, 1.0))
	if _once("d1", 1.1):
		w.set_damage(0.55)
	if _once("d2", 1.6):
		w.burst()
		_pool.release(w)


func _st_contacts(init: bool) -> void:
	if init:
		return
	if _once("go", 0.03):
		var y := Vector3(0, 1.2, 0)
		(_pool.get_fx("impact") as ImpactFX).block(STAGE + y + Vector3(-2.4, 0, 0), Vector3(1, 0, 0.6), 1.0, 0.0)
		(_pool.get_fx("impact") as ImpactFX).deflect(STAGE + y + Vector3(-0.9, 0, 0), Vector3(0, 0, 1), Vector3(1, 0.5, 0), 1.0, 0.0)
		(_pool.get_fx("impact") as ImpactFX).perfect(STAGE + y + Vector3(0.7, 0, 0), Vector3(0.3, 0, -1), 0.0)
		(_pool.get_fx("impact") as ImpactFX).hit(STAGE + y + Vector3(2.2, 0, 0), Vector3(1, 0, -0.3), 16.0, 0, 0.0)


func _st_marks(init: bool) -> void:
	if init:
		var k: Array = VfxFields.TILE.keys()
		for i in k.size():
			var tint: Color = {"crater": Color(0.30, 0.235, 0.165), "frost": Color(0.7, 0.82, 0.88), "dust": Color(0.55, 0.48, 0.38)}.get(k[i], VfxFields.DUST_TINT)
			_f.mark(k[i], STAGE + Vector3(-2.1 + (i % 4) * 1.4, 0, -0.8 + (i / 4) * 1.5), 0.62, 20.0, Vector3.UP, tint, 1.0, 1.2 if k[i] in ["scorch", "splat"] else 0.0)


func _st_steam(init: bool) -> void:
	if init:
		var b := _body("b", Sim.Mat.STEAM, Sim.Form.CLOUD, 0.6, STAGE + Vector3(-1.0, 0.3, 0.0))
		b.age = 0.0
		_f.dust_burst(STAGE + Vector3(1.4, 0, 0), Vector3.UP, 1.2)
		return
	var b: MatBody = _n["b"]
	b.age += _dt
	MatterTrails.steam(_slots["b"], b, b.pos, 0.0, _dt, _f)
	if _once("again", 0.7):
		_f.dust_burst(STAGE + Vector3(1.4, 0, 0), Vector3.UP, 1.2)
