class_name WhirlFX
extends VfxEffect
## A cyclone that carries fire or water (Whirl): one funnel, one draw, on the way AirPushFX has found for the column of dust (beside the watched
## fighter, not before him). Sparks or drops, a scorched or a wet track, steam at its end and a light come out of the shared fields.
##
##   rise(kind, at, k)                 every frame while the wind is wound up: a low funnel where it will take it up, k 0..1; let_go() ends it
##   play(kind, from, to, floor_y, live, after)     from: where it took it up; to: where it comes to stand; live: s until it falls apart;
##                                     whom: somebody it goes through on its way

const RATE := 9.0                     # as in whirl_path.gdshaderinc
const MEETS := 0.13                   # s after which it goes through whoever it takes
const LIVE := 1.05                    # s until it falls apart ...
const GOES := {"fire": 0.45, "water": 0.35}       # ... and how long that takes
const HIGH := {"fire": 2.45, "water": 2.35}
const WIDE := {"fire": 0.52, "water": 0.50}
const OUT := 0.69                     # share of its range to which it runs (as AirPushFX does)
const LIGHT := Color(1.0, 0.70, 0.21)        # (FireBurstFX: redder turns pink in blue shade)
const TRACK := 0.55                   # m between two marks of its track
const THROWN := {"fire": 60.0, "water": 95.0}     # sparks or drops a second at quality 2

var kind := ""
var _skins := {}                      # kind -> MeshInstance3D; one is seen at a time
var _mats := {}
var _light: VfxLight
var _at := Vector3.ZERO
var _to := Vector3.ZERO
var _through := Vector3.ZERO
var _floor := 0.0
var _age := 0.0
var _live := LIVE
var _owed := 0.0
var _marked := 0.0
var _playing := false
var _rising := false
var _licked := 0.0                    # s since the last ball of gas at its foot
var _smoked := false
var _tall := 0.0                      # m, of the one that is wound up
var _broad := 0.0
var _lit := 0.0                       # what its light had already when it was let go


func _init() -> void:
	top_level = true
	_mats["fire"] = VfxMaterials.make("whirl_fire")
	_mats["water"] = VfxMaterials.make_water("whirl_water")
	_mats["water"].set_shader_parameter("tear_tex", VfxTextures.tex("water_tear"))
	for k: String in _mats:
		_mats[k].set_shader_parameter("noise_tex", VfxTextures.noise_2d())
		_mats[k].render_priority = 3
		var mi := MeshInstance3D.new()
		mi.name = k.capitalize()
		mi.mesh = RideFX.tubes(2, 22, 40) if VfxMaterials.quality > 0 else RideFX.tubes(2, 14, 24)
		mi.material_override = _mats[k]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_skins[k] = mi
	_light = VfxLight.new()
	_light.name = "Glow"
	_light.weight = 1.5
	add_child(_light)
	reset()


func rise(what: String, at: Vector3, k: float) -> void:
	if not _rising or what != kind:
		play(what, at, at, at.y)
		_rising = true
	_at = at
	var m: ShaderMaterial = _mats[kind]
	m.set_shader_parameter("at", at)
	_broad = 0.30 + 0.10 * k
	_tall = 0.35 + 0.70 * k
	m.set_shader_parameter("radius", _broad)
	m.set_shader_parameter("high", _tall)


func let_go() -> void:
	_playing = false
	_rising = false
	_light.off()
	_finish()


func play(what: String, from: Vector3, to: Vector3, floor_y: float, live := LIVE, after := 0.0, whom := Vector3.INF) -> void:
	# one that is wound up is let go as it stands, and does not begin again
	var m: ShaderMaterial = _mats[what]
	var on := _rising and what == kind and _age > 0.0
	m.set_shader_parameter("before", _age if on else 0.0)
	m.set_shader_parameter("had", _tall * (1.0 - exp(-_age * 6.0)) / float(HIGH[what]) if on else 0.0)
	m.set_shader_parameter("was", _broad * smoothstep(-0.05, 0.20, _age) / float(WIDE[what]) if on else 0.0)
	_lit = 1.6 * smoothstep(0.0, 0.12, _age) if on else 0.0
	kind = what
	_at = Vector3(from.x, floor_y, from.z)
	_to = AirPushFX.run(self, _at, Vector3(to.x - from.x, 0.0, to.z - from.z))
	_floor = floor_y
	_through = Vector3.ZERO
	if whom != Vector3.INF:
		var d := whom - (_at + _to * (1.0 - exp(-MEETS * RATE)))
		_through = Vector3(d.x, 0.0, d.z).limit_length(3.0)
	_age = -after
	_live = live
	_owed = 0.0
	_marked = 0.0
	_licked = 0.0
	_smoked = false
	_playing = true
	_rising = false
	visible = true
	set_process(true)
	for k: String in _skins:
		_skins[k].visible = k == kind and after <= 0.0
	_skins[kind].custom_aabb = AABB(_at, Vector3.ZERO).expand(_at + _to).expand(_at + _to * 0.7 + _through).grow(1.3).expand(_at + Vector3.UP * 3.0)
	m.set_shader_parameter("at", _at)
	m.set_shader_parameter("to", _to)
	m.set_shader_parameter("whirl_meets", _through)
	m.set_shader_parameter("radius", WIDE[kind])
	m.set_shader_parameter("high", HIGH[kind])
	if not on:
		m.set_shader_parameter("seed", fields().rng.randf())
	if kind == "water":
		var s := fields()
		m.set_shader_parameter("sunlit", s.in_sun(_at + _to + Vector3.UP))
	_apply()


## Where its axis stands at the height h, `ago` s ago (whirl_path.gdshaderinc).
func axis(h: float, t: float) -> Vector3:
	var lag := exp(-t * RATE)
	var b := t / MEETS
	return _at + _to * (1.0 - lag - lag * h * 0.22) + _through * b * b * exp(1.0 - b * b) + Vector3(sin(t * 4.3 + h * 1.3) * 0.07 * h, h, cos(t * 3.7 + h * 1.6) * 0.07 * h)


func is_playing() -> bool:
	return _playing


func reset() -> void:
	_playing = false
	_rising = false
	visible = false
	_light.off()
	set_process(false)


func advance(dt: float) -> void:
	if not _playing:
		return
	_age += dt
	if _age < 0.0:
		return
	_skins[kind].visible = true
	if _rising:
		_apply()
		return
	if _age >= _live + float(GOES[kind]):
		_playing = false
		_light.off()
		_finish()
		return
	_throw_off(dt)
	_apply()


func _apply() -> void:
	var m: ShaderMaterial = _mats[kind]
	var gone := clampf((_age - _live) / float(GOES[kind]), 0.0, 1.0) if not _rising else 0.0
	m.set_shader_parameter("age", _age)
	m.set_shader_parameter("gone", gone)
	if kind == "fire":
		_light.position = axis(1.0, _age)
		var flick := 0.88 + 0.12 * sin(_age * 31.0) * sin(_age * 17.0)
		_light.flame(lerpf(_lit, 1.6 if _rising else 3.4, smoothstep(0.0, 0.12, _age)) * (1.0 - gone) * flick, 5.0, LIGHT)


## What it cannot carry flies off its skirt the way it turns; the track it leaves on the floor.
func _throw_off(dt: float) -> void:
	var f := fields()
	var r := f.rng
	var here := axis(0.0, _age)
	var go := _to.length() * (1.0 - exp(-_age * RATE))
	while _marked <= go and _to.length() > 0.1:
		var p := _at + _to.normalized() * _marked
		p.y = _floor
		if f.ground_at(p) != VfxFields.Ground.WATER and f.ground_at(p + _to.normalized() * 0.45) != VfxFields.Ground.WATER and f.ground_at(p - _to.normalized() * 0.45) != VfxFields.Ground.WATER:
			f.mark("scorch" if kind == "fire" else "wet", p, 0.42 + 0.10 * r.randf(), 12.0 if kind == "fire" else 9.0, Vector3.UP, Color.WHITE, 0.9,
				0.8 if kind == "fire" else 0.0)
		_marked += TRACK
	if kind == "fire":
		_burn(dt, f, here)
	if _age > _live:
		return
	_owed += f.amount(100.0) * 0.01 * float(THROWN[kind]) * dt
	while _owed >= 1.0:
		_owed -= 1.0
		var a := r.randf() * TAU
		var u := r.randf()
		var o := Vector3(cos(a), 0.0, sin(a))
		var tang := o.cross(Vector3.UP)
		var rad := float(WIDE[kind]) * (0.35 + 0.65 * u)
		if kind == "fire":
			f.spark(VfxFields.EMBER, axis(u * 2.0, _age) + o * rad, tang * r.randf_range(2.0, 4.2) + o * r.randf_range(0.8, 1.8) + Vector3.UP * r.randf_range(0.6, 2.6),
				r.randf_range(0.020, 0.042), r.randf_range(0.5, 1.1), VfxFields.EMBER_TINT, 2.6, 1.4, 0.8, _floor, 0.12)
			if r.randf() < 0.30:
				f.flame(here + o * 0.24 + Vector3.UP * 0.05, tang * 1.6 + Vector3.UP * r.randf_range(1.6, 3.0), 0.10, 0.30, r.randf_range(0.28, 0.48), 1.0, 2.0, 1.6, 0.10, 0.35)
		else:
			if r.randf() < 0.36:                  # where it stands the water is torn white
				f.puff(VfxFields.STEAM, here + o * r.randf_range(0.15, 0.42) + Vector3.UP * 0.05, tang * 1.8 + o * 0.7 + Vector3.UP * r.randf_range(0.3, 1.0), 0.10, 0.34, r.randf_range(0.28, 0.5),
					Color(0.90, 0.95, 0.98), 0.17, 3.0, 0.8, _floor, 0.0, 0.0, 0.10)
				f.drop(VfxFields.WATER, here + o * 0.30 + Vector3.UP * 0.05, tang * 1.5 + o * r.randf_range(0.8, 1.8) + Vector3.UP * r.randf_range(1.0, 2.6), r.randf_range(0.024, 0.050), 0.8,
					VfxFields.SPRAY_TINT, 0.95, _floor)
			f.drop(VfxFields.WATER, axis(0.2 + u * 2.0, _age) + o * rad, tang * r.randf_range(2.2, 4.6) + o * r.randf_range(0.6, 1.6) + Vector3.UP * r.randf_range(0.2, 2.2),
				r.randf_range(0.020, 0.048), 1.0, VfxFields.SPRAY_TINT, 0.9, _floor)


## Gas of the book: balls of fire that roll over the paving round its foot, and the soot that leaves its head when it goes out.
func _burn(dt: float, f: VfxFields, here: Vector3) -> void:
	var g := GasField.of(f)
	_licked += dt
	if _licked > 0.15 and _age < _live - 0.15:
		_licked = 0.0
		var a := f.rng.randf() * TAU
		var o := Vector3(cos(a), 0.0, sin(a))
		g.ball(here + o * 0.20 + Vector3.UP * 0.10, o.cross(Vector3.UP) * 1.8 + o * 0.9, 0.20, 0.42, 0.42, 0.10, 0.95, 3.0, 1.2, _floor, 0.0, 1.0, 0.9)
	if not _smoked and _age > _live:
		_smoked = true
		for i in 3:
			var o := f.in_disc(Vector3.UP) * 0.14
			g.wisp(GasField.SOOT, axis(1.0 + 0.55 * i, _age) + o, o * 1.5 + Vector3.UP * (0.5 + 0.2 * i), 0.30 + 0.06 * i, 0.75 + 0.12 * i, 1.4, 0.55, 0.08, 0.92, false, _floor, 0.05 + 0.06 * i, 1.2, 0.35)


## Both skins in one picture (VfxPool warms the pipelines).
func warm(at: Vector3) -> void:
	for k: String in ["water", "fire"]:
		play(k, at, at + Vector3(0.05, 0, 0), at.y)
		_age = 0.4
		_apply()
	_skins["water"].visible = true


## Where a spout stands in the pool and how fast, for the water under it (FxDirector._update_wade). Vector3.INF: nowhere.
func foot() -> Vector3:
	return axis(0.0, _age) if kind == "water" and _playing and (_rising or _age > 0.18) and _age < _live + 0.2 else Vector3.INF
