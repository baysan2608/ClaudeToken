extends SceneTree
## Headless checks of fire, lava and steam: a flame that stops at a guard throws nothing past it whichever way it is seen, everything that burns covers what is
## behind it, the lamp goes out with the flame, steam comes off the whole front of a flow, and no gas is left over when a fight ends.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_fire_tests.gd
## Exits with code 0 on success, 1 on failure.

var _fails: int = 0
var _checks: int = 0
var _born: Array[Array] = []         # [transform, what] of the gas since the last _fresh()


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.global_position = Vector3(0.0, 1.6, 6.0)
	cam.look_at(Vector3(0.0, 1.2, 0.0))
	cam.make_current()
	var pool := VfxPool.new()
	world.add_child(pool)
	_books()
	_blends()
	_stops(pool)
	_whole(pool, cam)
	_lamp(pool)
	_held(pool)
	_steam(pool)
	_aim(pool)
	_cleared(pool)
	print("fire: %d passed, %d failed" % [_checks - _fails, _fails])
	quit(1 if _fails > 0 else 0)


func _books() -> void:
	for b: String in ["jet", "ball", "wisp", "wisp_motion"]:
		var t: Texture2D = GasBooks.texture(b)
		_check(t != null and t.get_width() > 0, "the book %s loads" % b)
		var cfg := ConfigFile.new()
		_check(cfg.load("res://presentation/vfx/tex/gas_%s.png.import" % b) == OK and int(cfg.get_value("params", "compress/mode", 0)) == 2, "the book %s is compressed for the GPU" % b)


func _blends() -> void:
	for sh: String in ["fire_jet", "gas_field", "charge_aim", "heat_draw"]:
		var code: String = (load("res://presentation/shaders/%s.gdshader" % sh) as Shader).code
		_check(code.contains("blend_premul_alpha") and not code.contains("blend_add"), "%s covers what is behind it" % sh)
	var lava: String = (load("res://presentation/shaders/lava_flow.gdshader") as Shader).code
	_check(not lava.contains("blend_") and lava.contains("diffuse_lambert"), "lava is solid")


func _fresh(g: GasField) -> void:
	g.clear()
	_born.clear()
	g.witness = func(t: Transform3D, _c: Color, delay: float, life: float, what: float) -> void: _born.append([t, what, delay, life])


## The balls of fire born since: [birthplace, resting place, radius at the end].
func _balls() -> Array[Array]:
	var out: Array[Array] = []
	for b in _born:
		if float(b[1]) < GasField.STEAM:
			var t: Transform3D = b[0]
			out.append([t.origin, t.origin + t.basis.x / maxf(t.basis.y.z, 0.01), t.basis.y.y * GasField.BALL_R])
	return out


## Eight directions round the player, so both the card and the string of balls come up.
func _stops(pool: VfxPool) -> void:
	var g := GasField.of(pool.fields)
	var o := Vector3(0.0, 1.2, 0.0)
	var cards: int = 0
	for heavy: float in [1.0, 0.6]:
		for k in 8:
			var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0)
			_fresh(g)
			var fb: FireBurstFX = pool.get_fx("fire_burst")
			fb.manual_time = true
			fb.play(o, d, 1.6, heavy, 0.0, -d)
			var far: float = 0.0
			var balls := _balls()
			for b in balls:
				far = maxf(far, (b[1] as Vector3 - o).dot(d) + float(b[2]))
				_check((b[1] as Vector3).y - float(b[2]) > -0.35, "no fire under the floor")
			_check(balls.size() >= 3, "a stopped flame has fire to throw (%d balls)" % balls.size())
			_check(far <= 1.6 + 0.02 and fb.farthest <= 1.6 + 0.001, "direction %d: nothing behind the guard (%.2f of 1.60 m, says %.2f)" % [k, far, fb.farthest])
			var body := fb.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
			cards += 1 if body.visible else 0
			while body.visible and fb.is_playing():
				_check(float((body.material_override as ShaderMaterial).get_shader_parameter("head")) <= 1.6, "nor does the card reach through it")
				fb.advance(0.1)
			pool.release(fb)
	_check(cards > 0 and cards < 16, "from the side a card, end-on balls (%d of 16 cards)" % cards)


## A flame is one flame from the hand to its head, from every side: a card, or a string whose balls overlap on the screen, at any moment while it burns.
func _whole(pool: VfxPool, cam: Camera3D) -> void:
	var g := GasField.of(pool.fields)
	var worst: float = 0.0
	var strings: int = 0
	for heavy: float in [1.0, 0.6]:
		for length: float in [2.0, 3.4, 5.5]:
			for deg: float in [3.0, 8.0, 13.0, 17.0, 21.0, 25.0, 30.0, 40.0, 60.0, 90.0, 140.0, 165.0, 177.0]:
				_fresh(g)
				var o := Vector3(0.0, 1.6, 0.0)
				var d := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(deg))
				var fb: FireBurstFX = pool.get_fx("fire_burst")
				fb.manual_time = true
				fb.play(o, d, length, heavy, 0.0)
				var body := fb.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
				if body.visible:
					pool.release(fb)
					continue
				strings += 1
				for t: float in [0.05, 0.10, 0.20, 0.35]:
					# where each ball is now and how large (as gas_field.gdshader works it out), sorted from the hand outwards
					var now: Array[Vector2] = []
					for b in _born:
						if float(b[1]) >= GasField.STEAM:
							continue
						var xf: Transform3D = b[0]
						var age: float = maxf(t - float(b[2]), 0.0)
						var k: float = clampf(age / float(b[3]), 0.0, 1.0)
						var at: Vector3 = xf.origin + xf.basis.x * (1.0 - exp(-xf.basis.y.z * age)) / xf.basis.y.z
						now.append(Vector2((at - o).dot(d), lerpf(xf.basis.y.x, xf.basis.y.y, 1.0 - pow(1.0 - k, 3.0)) * GasField.BALL_R * 2.0))
					now.sort()
					var sine: float = d.cross((o + d * length * 0.5 - cam.global_position).normalized()).length()
					_check(now[0].x * sine < now[0].y * 0.9 + 0.1, "the flame hangs on the hand (%.2f m off, %d degrees)" % [now[0].x * sine, int(deg)])
					for i in range(1, now.size()):
						worst = maxf(worst, (now[i].x - now[i - 1].x) * sine / (0.5 * (now[i].y + now[i - 1].y)))
				pool.release(fb)
	_check(strings >= 12, "flames thrown along the line of sight are strings of balls (%d)" % strings)
	_check(worst <= 0.60, "neighbouring balls overlap by at least 40 %% of a ball (at worst %.2f of one apart)" % worst)


func _lamp(pool: VfxPool) -> void:
	var cfg: GameSettings = GameSettings.current()
	var was: bool = cfg.reduced_motion
	for heavy: float in [1.0, 0.6]:
		cfg.reduced_motion = false
		var fb: FireBurstFX = pool.get_fx("fire_burst")
		fb.manual_time = true
		fb.play(Vector3(0, 1.2, 0), Vector3.RIGHT, 3.0, heavy, 0.0)
		var life: float = fb._life
		_check(fb.shine(0.05) > 0.4 and fb.shine(life * 0.5) > 0.25, "the lamp burns as long as the flame (%.2f, %.2f)" % [fb.shine(0.05), fb.shine(life * 0.5)])
		_check(fb.shine(life * 0.99) < 0.05 and fb.shine(life) == 0.0, "and goes out with it")
		pool.release(fb)
		# calm: one slow curve, no flicker
		cfg.reduced_motion = true
		fb = pool.get_fx("fire_burst")
		fb.manual_time = true
		fb.play(Vector3(0, 1.2, 0), Vector3.RIGHT, 3.0, heavy, 0.0)
		var turns: int = 0
		var last: float = 0.0
		var up := true
		for i in 60:
			var e: float = fb.shine(life * float(i) / 60.0)
			if absf(e - last) > 1e-3 and (e > last) != up:
				up = not up
				turns += 1
			last = e
		_check(turns <= 3, "no flicker with reduced motion (%d turns)" % turns)
		pool.release(fb)
	cfg.reduced_motion = was
	_check(FireBurstFX.LIGHT_COLOR.g > 0.6 and LavaWaveView.LIGHT_COLOR.g > 0.5, "the light of fire is orange, not red")


func _held(pool: VfxPool) -> void:
	var g := GasField.of(pool.fields)
	var size: Array[float] = []
	for charge: float in [0.05, 1.0]:
		_fresh(g)
		var fc: FireChargeFX = pool.get_fx("fire_charge")
		fc.manual_time = true
		fc.set_charge(charge)
		for i in 12:
			fc.advance(0.02)
		var big: float = 0.0
		for b in _balls():
			big = maxf(big, float(b[2]) * 2.0)
		_check(big > 0.0, "a flame is held at charge %.2f" % charge)
		size.append(big)
		pool.release(fc)
	# the hand tears it along: nothing stays behind in the air
	_fresh(g)
	var fc: FireChargeFX = pool.get_fx("fire_charge")
	fc.manual_time = true
	fc.position = Vector3(0, 1, 0)
	fc.set_charge(1.0)
	var far: float = 0.0
	for i in 40:
		pool.fields.manual_time = true
		pool.fields.now += 1.0 / 60.0
		g.tick()
		if i > 15:
			fc.position += Vector3(6.0 / 60.0, 0, 0)               # 6 m/s
		fc.advance(1.0 / 60.0)
		for b in fc._lit:
			if g.burns(b.id):
				far = maxf(far, absf(g._put_at[int(b.id) % GasField.CAP].origin.x - fc.position.x))
	_check(far > 0.03 and far <= FireChargeFX.HIGH * 0.5, "the flame stays on a hand that moves at 6 m/s (at most %.2f m behind)" % far)
	var lit: Array[Dictionary] = fc._lit.duplicate()
	pool.release(fc)
	pool.fields.now += FireChargeFX.GONE + 0.01
	g.tick()
	_check(lit.size() > 2 and not lit.any(func(b: Dictionary) -> bool: return g.burns(b.id)), "let go, it goes out")
	pool.fields.manual_time = false
	_check(size[1] > size[0] * 2.0, "it grows with the charge (%.2f to %.2f m)" % [size[0], size[1]])


func _steam(pool: VfxPool) -> void:
	var g := GasField.of(pool.fields)
	g.clear()
	SteamFX.burst(pool.fields, Vector3(0, 0.4, 0), 1.0, 0.0)
	_check(g.alive_count() >= 1 and g.alive_count() <= 2, "one or two clouds, not a heap (%d)" % g.alive_count())
	_fresh(g)
	var lw: LavaWaveView = pool.get_fx("lava_wave")
	lw.manual_time = true
	lw.set_path(PackedVector3Array([Vector3(0, 0, 3), Vector3(0, 0, 0)]), PackedFloat32Array([1.6, 1.6]))
	lw.set_state(1.0, 0.0, 2.0, 1.0)
	SteamFX.burst(pool.fields, Vector3(0.2, 0.3, -0.5), 1.0, 0.0)
	var lo: float = INF
	var hi: float = -INF
	for b in _born:
		var t: Transform3D = b[0]
		lo = minf(lo, t.origin.x - 0.4 * t.basis.y.y)
		hi = maxf(hi, t.origin.x + 0.4 * t.basis.y.y)
	_check(hi - lo > 1.0, "where lava meets water it steams along the front (%.2f of 1.6 m)" % (hi - lo))
	_check(LavaWaveView.nearest(Vector3.ZERO, 1.0) == lw, "hot lava steams")
	lw.set_state(0.05, 1.0, 0.0, 0.3)
	_check(LavaWaveView.nearest(Vector3.ZERO, 1.0) == lw, "so does rock that has just set")
	lw.set_state(0.0, 1.0, 0.0, 0.0)
	_check(LavaWaveView.nearest(Vector3.ZERO, 1.0) == null, "cold rock does not")
	pool.release(lw)
	_check(LavaWaveView.nearest(Vector3.ZERO, 5.0) == null, "a flow that is gone no longer steams")
	# a cloud of the simulation hisses once, and again only for what boils later
	g.clear()
	var cloud := MatBody.new()
	cloud.mass = 0.2
	var s := MatterTrails.Slot.new()
	for i in 60:
		MatterTrails.steam(s, cloud, Vector3(0, 0.6, 0), 0.0, 1.0 / 60.0, pool.fields)
	var once: int = g.alive_count()
	cloud.mass = 0.5
	MatterTrails.steam(s, cloud, Vector3(0, 0.6, 0), 0.0, 1.0 / 60.0, pool.fields)
	_check(once >= 1 and once <= 2 and g.alive_count() > once, "steam comes with the boiling (%d, then %d)" % [once, g.alive_count()])


func _aim(pool: VfxPool) -> void:
	var ca: ChargeAimFX = pool.get_fx("charge_aim")
	ca.manual_time = true
	var m := (ca.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_override as ShaderMaterial
	ca.set_aim(Vector3.ZERO, Vector3(0, 0, -5), 1.0)
	ca.advance(0.16)
	_check(float(m.get_shader_parameter("closing")) == 1.0, "without a beat the line closes at once: the bolt may fly any moment")
	pool.release(ca)
	ca = pool.get_fx("charge_aim")
	ca.manual_time = true
	ca.set_aim(Vector3.ZERO, Vector3(0, 0, -5), 1.0, 0.28)
	ca.advance(0.28 - ChargeAimFX.CLOSES - 0.01)
	_check(float(m.get_shader_parameter("closing")) == 0.0, "the feelers search until 0.15 s before the bolt")
	ca.advance(ChargeAimFX.CLOSES + 0.02)
	_check(float(m.get_shader_parameter("closing")) == 1.0, "then they are one line")
	pool.release(ca)
	ca = pool.get_fx("charge_aim")
	ca.set_aim(Vector3.ZERO, Vector3(0, 0, -5), 1.0)
	_check(float(m.get_shader_parameter("closing")) == 0.0, "the next aim searches anew")
	pool.release(ca)


func _cleared(pool: VfxPool) -> void:
	var g := GasField.of(pool.fields)
	g.ball(Vector3.UP, Vector3.ZERO, 0.2, 0.5, 5.0)
	g.wisp(GasField.SOOT, Vector3.UP, Vector3.ZERO, 0.2, 0.5, 5.0, 0.3)
	_check(g.visible and g.alive_count() >= 2, "gas is drawn while it burns")
	for i in g.cap() + 5:
		g.ball(Vector3.UP, Vector3.ZERO, 0.2, 0.5, 5.0)
	_check(g.alive_count() <= g.cap(), "never more than the field holds")
	pool.clear_fields()
	_check(not g.visible and g.alive_count() == 0, "another scenario starts without gas")
	# and it stops being drawn by itself
	g.ball(Vector3.UP, Vector3.ZERO, 0.2, 0.5, 0.2)
	pool.fields.manual_time = true
	pool.fields.now += 0.5
	g.tick()
	_check(not g.visible, "burnt out, it costs no draw")
