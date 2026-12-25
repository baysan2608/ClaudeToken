class_name ArenaView
extends Node3D
## The visible court: dressed architecture, water, sky, light and ambient life. ArenaMap stays the single source of truth
## for collision; this node only draws it.
##
## Set `theme` ("dusk" or "storm"), then call build(arena, quality). An arena whose collision signature has a dressed mesh
## in DRESSED uses it (built by tools/blender_env); any other ArenaMap gets clean textured boxes, so a new map is playable
## before it is dressed. Rebuilding the same arena and theme keeps every node, so scenario resets cost well under 1 ms.

const SHADER_DIR := "res://presentation/shaders/"
const TEX_DIR := "res://assets/textures/"
const ENV_DIR := "res://assets/environment/"
## collision signature -> dressed mesh (and its <name>_light / <name>_wear / <name>_inlay floor maps)
const DRESSED := {"9d84c0e2": "court_lab"}

## Look presets. Colours are linear light. The sun direction is shared with the light baked into the meshes.
const THEMES := {
	"dusk": {
		"sun_dir": Vector3(-0.80, 0.52, 0.32), "sun_color": Color(1.0, 0.765, 0.49), "sun_energy": 2.60, "sun_size": 0.6,
		"ambient": 1.12, "exposure": 0.92, "contrast": 1.38, "saturation": 1.07,
		"zenith": Vector3(0.085, 0.140, 0.330), "mid": Vector3(0.40, 0.37, 0.50), "horizon": Vector3(1.02, 0.62, 0.40),
		"glow": Vector3(1.15, 0.60, 0.27), "cloud_lit": Vector3(1.32, 0.80, 0.50), "cloud_shade": Vector3(0.43, 0.34, 0.46),
		"cloud_cover": 1.05, "sun_disc": 1.0, "ground_near": Vector3(0.34, 0.25, 0.17), "ground_far": Vector3(0.40, 0.32, 0.27),
		"bounce": Vector3(1.10, 0.74, 0.46), "lamp": Vector3(1.0, 0.50, 0.18), "lamp_power": 0.9, "lamp_spread": 0.0,
		"fog_color": Color(0.80, 0.62, 0.52), "fog_density": 0.0032, "fog_sun": 0.12,
		"water": Vector3(0.030, 0.105, 0.110), "caustic": Vector3(1.0, 0.74, 0.46), "walls": Vector4(0.62, 1.0, 0.26, 0.26),
		"shadow_fill": Vector3(0.072, 0.070, 0.074), "ambient_tint": Color(0.75, 0.81, 0.94), "sky_share": 0.45, "through": Vector3(0.95, 0.80, 0.30),
		"haze": Vector4(0.27, 0.235, 0.275, 0.56), "wind": 1.0, "wetness": 0.0, "dust": 0.42, "vista": "vista_dusk", "vista_gain": 1.0},
	"storm": {
		"sun_dir": Vector3(-0.80, 0.52, 0.32), "sun_color": Color(0.80, 0.87, 1.0), "sun_energy": 0.85, "sun_size": 3.0,
		"ambient": 1.15, "exposure": 1.32, "contrast": 1.52, "saturation": 0.98,
		"zenith": Vector3(0.080, 0.105, 0.150), "mid": Vector3(0.190, 0.235, 0.290), "horizon": Vector3(0.40, 0.455, 0.50),
		"glow": Vector3(0.66, 0.64, 0.56), "cloud_lit": Vector3(0.44, 0.50, 0.56), "cloud_shade": Vector3(0.125, 0.150, 0.195),
		"cloud_cover": 1.5, "sun_disc": 0.0, "ground_near": Vector3(0.14, 0.145, 0.15), "ground_far": Vector3(0.20, 0.23, 0.26),
		"bounce": Vector3(0.20, 0.22, 0.25), "lamp": Vector3(1.0, 0.50, 0.18), "lamp_power": 4.2, "lamp_spread": 0.55,
		"fog_color": Color(0.40, 0.47, 0.54), "fog_density": 0.006, "fog_sun": 0.0,
		"water": Vector3(0.020, 0.060, 0.075), "caustic": Vector3(0.10, 0.13, 0.15), "walls": Vector4(0.24, 0.30, 0.20, 0.20),
		"shadow_fill": Vector3(0.020, 0.022, 0.025), "ambient_tint": Color(0.60, 0.64, 0.70), "sky_share": 0.75, "through": Vector3(0.04, 0.05, 0.03),
		"haze": Vector4(0.135, 0.165, 0.195, 0.60), "wind": 2.3, "wetness": 0.55, "dust": 0.0, "vista": "vista_storm", "vista_gain": 1.0},
}
## Paving sits a step darker and cooler than the walls, so fighters, effects and HUD text separate from it.
const PAVING_TINT := Color(0.70, 0.735, 0.755)
const PAVING_COOL := 0.80      # 0 warm limestone .. 1 grey
## surface name in the dressed mesh -> [texture set, metres per tile, metallic, shader parameters]
const SURFACES := {
	"drywall": ["drywall", 3.5, 0.0, {"tone_range": 0.10, "moss": 0.55, "streaks": 0.42, "joint_lift": 0.34, "tint": Color(0.91, 0.90, 0.875)}],
	"dressed": ["dressed", 2.0, 0.0, {"tone_range": 0.17, "moss": 0.30, "streaks": 0.32, "tint": Color(0.93, 0.92, 0.895)}],
	"basalt": ["basalt", 2.0, 0.0, {"tone_range": 0.22, "moss": 0.45, "streaks": 0.20, "tint": Color(1.10, 1.09, 1.06)}],
	"paving": ["flagstone", 4.0, 0.0, {"tone_range": 0.12, "streaks": 0.0, "stone_tone": 0.10, "tint": Color(0.685, 0.745, 0.86)}],
	"bronze": ["bronze", 1.0, 1.0, {"tone_range": 0.22, "streaks": 0.25}],
	"plate": ["plate", 2.0, 1.0, {"tone_range": 0.12, "streaks": 0.0, "tint": Color(0.72, 0.76, 0.82)}],
	"wood": ["wood", 1.0, 0.0, {"tone_range": 0.30, "streaks": 0.25}],
	# buildings beyond the walls: larger, flatter and paler than the court, so they stay behind it
	"farwall": ["drywall", 5.4, 0.0, {"tone_range": 0.10, "streaks": 0.12, "stone_tone": 0.09, "joint_lift": 0.40, "contrast": 0.48, "normal_depth": 0.45}],
	"farplain": ["dressed", 4.0, 0.0, {"tint": Color(0.90, 0.90, 0.92), "tone_range": 0.13, "streaks": 0.16, "stone_tone": 0.0, "contrast": 0.55, "normal_depth": 0.4, "mean_color": Vector3(0.50, 0.42, 0.31)}],
	"fartrim": ["dressed", 3.0, 0.0, {"tint": Color(0.93, 0.93, 0.94), "tone_range": 0.12, "streaks": 0.14, "stone_tone": 0.0, "contrast": 0.55, "normal_depth": 0.5, "mean_color": Vector3(0.52, 0.44, 0.33)}],
}
const SHADOW_FAR := [42.0, 42.0, 42.0]      # metres, by quality tier; shorter would unshade the far side of the court
const SHADOW_ATLAS := [2048, 2048, 4096]

## Look preset; set before build().
var theme := "dusk"
var arena: ArenaMap
var sun: DirectionalLight3D
var env: WorldEnvironment

var _quality := 1
var _key := ""
var _mats := {}                 # this view's materials by surface name
var _rotor: Node3D
var _drift: Array[MultiMeshInstance3D] = []
var _flames: MultiMeshInstance3D
var _lamps := PackedVector4Array()      # lamp positions, wet themes only
static var _veiled := false


## Short fade-in over the very first court of a session: hides shaders still being compiled in the first frames. Covers the HUD as
## well, takes no input, and does not delay the game. (Cloud captures without GALLIVM_PERF=nopt also open sunless: docs/ENVIRONMENT.md.)
class Veil extends CanvasLayer:
	const HOLD_FRAMES := 6
	const HOLD := 0.45
	const FADE := 0.45
	var _t := 0.0
	var _f := 0.0
	var _n := 0
	var _r := ColorRect.new()

	func _init() -> void:
		name = "Veil"
		layer = 100      # over HUD and touch controls (70, 80), under the settings panel (120)
		process_mode = Node.PROCESS_MODE_ALWAYS
		_r.color = Color(0.115, 0.105, 0.115)
		_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_r.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_r)

	func _process(dt: float) -> void:
		_n += 1
		dt = minf(dt, 0.1)       # a long first frame must not use up the hold or the fade
		if _n <= HOLD_FRAMES or _t < HOLD:
			_t += dt
			return
		_f += dt / FADE
		_r.color.a = 1.0 - smoothstep(0.0, 1.0, _f)
		if _f >= 1.0:
			queue_free()


func build(a: ArenaMap, quality: int = 1) -> void:
	arena = a
	var key := "%s/%s" % [arena_signature(a), theme]
	if key != _key:
		_key = key
		_clear()
		_build_light()
		_build_sky()
		var nm: String = DRESSED.get(arena_signature(a), "")
		if nm != "" and ResourceLoader.exists(ENV_DIR + nm + ".glb"):
			_build_dressed(nm)
		else:
			_build_plain()
		_build_water()
		_build_life()
		if not _veiled and DisplayServer.get_name() != "headless" and not VfxPool.is_scripted():
			_veiled = true
			add_child(Veil.new())
	set_quality(quality)


## 0 low, 1 medium, 2 high. Never touches geometry a player reads (walls, cover, telegraph surfaces).
func set_quality(q: int) -> void:
	_quality = clampi(q, 0, 2)
	if sun == null:
		return
	# Shadows stay on at every tier (they ground the fighters); only reach, splits and filtering change.
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = SHADOW_FAR[_quality]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if _quality == 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_ATLAS[_quality], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD,
		RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW][_quality])
	for d in _drift:
		d.visible = _quality == 2 or (_quality == 1 and d.name == "Leaves")
	var move := 1.0 if _quality >= 1 else 0.0
	_param("cloth", "sway", move)
	_param("foliage", "sway", move)
	_param("basin", "motion", move)
	_param("flame", "motion", move)
	_param("floor", "lamp_count", _lamps.size() if _quality >= 1 else 0)
	_param("water", "motion", 1.0 if _quality == 2 else 0.5 * _quality)
	set_process(_quality >= 1 and _rotor != null)


func _process(dt: float) -> void:
	if _rotor == null or _quality == 0:      # the engine switches processing back on when the node becomes ready
		return
	_rotor.rotate_y(dt * 0.55 * float(THEMES[theme].wind))


## Hash of everything the dressed mesh depends on; a changed ArenaMap falls back to plain boxes instead of lying about cover.
static func arena_signature(a: ArenaMap) -> String:
	var s := "%.2f|%s|%s|%.2f|%.2f|%s|%s|%.2f" % [a.half_size, a.pool_min, a.pool_max, a.pool_floor, a.pool_level, a.metal_min, a.metal_max, a.metal_top]
	for b in a.solids:
		s += "|%s:%s:%s:%s" % [b.name, b.kind, b.min, b.max]
	return s.md5_text().substr(0, 8)


# ---------------------------------------------------------------- resources

static func _tex(nm: String) -> Texture2D:
	return load(TEX_DIR + nm + ".png") as Texture2D


## A shader material with the theme's shared light terms already set.
func _shader_mat(key: String, shader: String, params: Dictionary = {}) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	var t: Dictionary = THEMES[theme]
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_DIR + shader + ".gdshader")
	m.set_shader_parameter("bounce_color", t.bounce)
	m.set_shader_parameter("shadow_fill", t.shadow_fill)
	m.set_shader_parameter("haze", t.haze)
	m.set_shader_parameter("lamp_spread", t.lamp_spread)
	m.set_shader_parameter("lamp_color", (t.lamp as Vector3) * float(t.lamp_power))
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	_mats[key] = m
	return m


func _sky_params() -> Dictionary:
	var t: Dictionary = THEMES[theme]
	return {"sky_zenith": t.zenith, "sky_mid": t.mid, "sky_horizon": t.horizon, "sun_glow": t.glow, "sun_dir": (t.sun_dir as Vector3).normalized(),
		"cloud_lit": t.cloud_lit, "cloud_shade": t.cloud_shade, "cloud_cover": t.cloud_cover, "sun_disc": t.sun_disc, "cloud_tex": _tex("clouds")}


func _param(key: String, nm: String, v: Variant) -> void:
	if _mats.has(key):
		(_mats[key] as ShaderMaterial).set_shader_parameter(nm, v)


## Material for a surface of the dressed mesh (or of the plain boxes).
func _surface(nm: String) -> Material:
	var t: Dictionary = THEMES[theme]
	match nm:
		"floor":
			return _shader_mat("floor", "env_ground", {"albedo_tex": _tex("flagstone_albedo"), "normal_tex": _tex("flagstone_normal"),
				"orm_tex": _tex("flagstone_orm"), "grunge_tex": _tex("grunge"), "baked": 0.0, "wetness": t.wetness, "tint": PAVING_TINT, "cool": PAVING_COOL})
		"basin":
			return _shader_mat("basin", "env_basin", {"albedo_tex": _tex("basin_albedo"), "normal_tex": _tex("basin_normal"), "orm_tex": _tex("basin_orm"),
				"ripple_tex": _tex("water_ripple"), "water_level": arena.pool_level, "caustic_color": t.caustic})
		"flow":
			return _shader_mat("flow", "env_flow", {"ripple_tex": _tex("water_ripple"), "grunge_tex": _tex("grunge"), "light": (t.cloud_lit as Vector3) * 0.75, "deep": (t.water as Vector3) * 1.4})
		"cloth":
			return _shader_mat("cloth", "env_cloth", {"albedo_tex": _tex("cloth_albedo"), "wind": t.wind})
		"foliage":
			return _shader_mat("foliage", "env_foliage", {"albedo_tex": _tex("foliage"), "wind": t.wind, "through": t.through,
				"sun_dir": (t.sun_dir as Vector3).normalized()})
		"lamp":
			return _shader_mat("lamp", "env_glow", {"power": sqrt(float(t.lamp_power))})
	var s: Array = SURFACES.get(nm, SURFACES["dressed"])
	var p := {"albedo_tex": _tex(s[0] + "_albedo"), "normal_tex": _tex(s[0] + "_normal"), "orm_tex": _tex(s[0] + "_orm"),
		"grunge_tex": _tex("grunge"), "tile_m": s[1], "metal": s[2], "wetness": t.wetness}
	p.merge(s[3])
	return _shader_mat(nm, "env_surface", p)


# ---------------------------------------------------------------- light and sky

func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_mats.clear()
	_drift.clear()
	_rotor = null
	_flames = null
	_lamps.clear()


func _build_light() -> void:
	var t: Dictionary = THEMES[theme]
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.basis = Basis.looking_at(-(t.sun_dir as Vector3).normalized(), Vector3.UP)
	sun.light_color = t.sun_color
	sun.light_energy = t.sun_energy
	sun.light_angular_distance = 0.0
	sun.light_specular = 0.7
	sun.shadow_blur = 1.0 + 0.5 * float(t.sun_size)
	sun.shadow_bias = 0.035
	sun.shadow_normal_bias = 1.2
	sun.shadow_opacity = 1.0 if theme == "dusk" else 0.68
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.86
	sun.directional_shadow_pancake_size = 12.0
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)


func _build_sky() -> void:
	var t: Dictionary = THEMES[theme]
	env = WorldEnvironment.new()
	env.name = "WorldEnv"
	var e := Environment.new()
	# The sky resource only feeds ambient light and reflections (baked once); the dome below is what the camera sees.
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load(SHADER_DIR + "env_sky.gdshader")
	var sp := _sky_params()
	for k: String in sp:
		sm.set_shader_parameter(k, sp[k])
	sm.set_shader_parameter("ground_near", t.ground_near)
	sm.set_shader_parameter("ground_far", t.ground_far)
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME   # fast filter, runs once: the shader has no TIME
	e.sky = sky
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color((t.horizon as Vector3).x, (t.horizon as Vector3).y, (t.horizon as Vector3).z).linear_to_srgb()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = t.ambient
	# part of the fill is one neutral colour, so shaded walls and shaded floor share a hue
	e.ambient_light_color = t.ambient_tint
	e.ambient_light_sky_contribution = t.sky_share
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = t.exposure
	e.tonemap_agx_contrast = t.contrast
	e.glow_enabled = _quality >= 1
	e.glow_intensity = 0.4
	e.glow_bloom = 0.03
	e.glow_hdr_threshold = 1.15
	e.fog_enabled = true
	e.fog_light_color = t.fog_color
	e.fog_light_energy = 1.0
	e.fog_sun_scatter = t.fog_sun
	e.fog_density = t.fog_density
	e.fog_sky_affect = 0.0
	e.adjustment_enabled = true
	e.adjustment_saturation = t.saturation
	env.environment = e
	add_child(env)

	var dome := MeshInstance3D.new()
	dome.name = "SkyDome"
	dome.mesh = _dome_mesh()
	sp["vista_tex"] = _tex(t.vista)
	sp["vista_tint"] = Vector3.ONE * float(t.vista_gain)
	dome.material_override = _shader_mat("sky", "env_sky_dome", sp)
	dome.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)


## Unit sphere whose U runs with the azimuth (north in the middle, east at 0.75), matching the rendered backdrop.
static func _dome_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var lats := [-90.0, -30.0, -8.0, 0.0, 6.0, 14.0, 26.0, 42.0, 62.0, 90.0]
	var n := 48
	for la: float in lats:
		for i in n + 1:
			var u := float(i) / n
			var az := (u - 0.5) * TAU
			var y := deg_to_rad(la)
			v.append(Vector3(sin(az) * cos(y), sin(y), -cos(az) * cos(y)))
			uv.append(Vector2(u, 0.0))
	for j in lats.size() - 1:
		for i in n:
			var a := j * (n + 1) + i
			ix.append_array(PackedInt32Array([a, a + 1, a + n + 2, a, a + n + 2, a + n + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# ---------------------------------------------------------------- court

func _build_dressed(nm: String) -> void:
	var court: Node3D = (load(ENV_DIR + nm + ".glb") as PackedScene).instantiate()
	court.name = "Court"
	add_child(court)
	var spots: Array[Node3D] = []
	for c in court.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var part := String(mi.name).split("__")
			var surf := part[1] if part.size() > 1 else "dressed"
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if surf == "shadow":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				continue
			mi.material_override = _surface(surf)
			if surf == "cloth" or surf == "foliage":
				mi.extra_cull_margin = 0.5
		elif String(c.name).begins_with("mark_"):
			spots.append(c)
	_param("floor", "light_tex", _tex(nm + "_light"))
	_param("floor", "wear_tex", _tex(nm + "_wear"))
	_param("floor", "inlay_tex", _tex(nm + "_inlay"))
	_param("floor", "baked", 1.0)
	_param("floor", "star", 1.0)
	if float(THEMES[theme].wetness) > 0.0:
		for s in spots:
			var kind := 1.6 if String(s.name).contains("flame") else (1.0 if String(s.name).contains("lamp") else 0.0)
			if kind > 0.0 and _lamps.size() < 20:      # array size in env_ground
				_lamps.append(Vector4(s.position.x, s.position.y + 0.1, s.position.z, kind))
		_param("floor", "lamps", _lamps)
	var fires: Array[Node3D] = []
	for s in spots:
		if String(s.name).contains("flame"):
			fires.append(s)
		elif String(s.name).contains("rotor"):
			_rotor = Node3D.new()
			_rotor.name = "Rotor"
			_rotor.position = s.position
			court.add_child(_rotor)
	if _rotor:
		for c in court.get_children():
			if String(c.name).begins_with("rotor__"):
				court.remove_child(c)
				c.owner = null
				_rotor.add_child(c)
	_build_flames(fires)


## Undressed arenas: the collision boxes themselves, bevel-free, with metre-scaled UVs and the same materials.
func _build_plain() -> void:
	var st := {}
	var h := arena.half_size
	var p0 := arena.pool_min
	var p1 := arena.pool_max
	for r: Rect2 in [Rect2(-h, -h, 2 * h, p0.y + h), Rect2(-h, p1.y, 2 * h, h - p1.y), Rect2(-h, p0.y, p0.x + h, p1.y - p0.y), Rect2(p1.x, p0.y, h - p1.x, p1.y - p0.y)]:
		if r.size.x > 0.01 and r.size.y > 0.01:
			_add_box(st, "floor", Vector3(r.position.x, -0.5, r.position.y), Vector3(r.end.x, 0.0, r.end.y))
	for s in arena.solids:
		var k: String = {"wall": "drywall", "pillar": "dressed", "ledge": "dressed"}.get(s.kind, "dressed")
		_add_box(st, k if s.name != "cover_wall" else "basalt", s.min, s.max)
	if p1.x > p0.x and p1.y > p0.y:
		_add_box(st, "basin", Vector3(p0.x, arena.pool_floor - 0.3, p0.y), Vector3(p1.x, arena.pool_floor, p1.y))
	if arena.metal_max.x > arena.metal_min.x:
		_add_box(st, "plate", Vector3(arena.metal_min.x, -0.02, arena.metal_min.y), Vector3(arena.metal_max.x, arena.metal_top, arena.metal_max.y))
	for k: String in st:
		var mi := MeshInstance3D.new()
		mi.name = "plain__" + k
		(st[k] as SurfaceTool).generate_tangents()
		mi.mesh = (st[k] as SurfaceTool).commit()
		mi.material_override = _surface(k)
		add_child(mi)


static func _add_box(st: Dictionary, surf: String, mn: Vector3, mx: Vector3) -> void:
	if not st.has(surf):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		st[surf] = s
	var t: SurfaceTool = st[surf]
	for ax in 3:
		for sgn: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sgn
			var u := Vector3.UP.cross(n) if ax != 1 else Vector3.RIGHT
			var v := Vector3.UP if ax != 1 else Vector3(0, 0, -sgn)
			var c := (mn + mx) * 0.5
			var e := (mx - mn) * 0.5
			var q: Array[Vector3] = []
			for k: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1)]:
				q.append(c + (n + u * k.x + v * k.y) * e)
			for p in q:
				t.set_normal(n)
				t.set_color(Color(1.0, 0.12, 0.0, 0.5))
				t.set_uv(Vector2(p.x, p.z) if ax == 1 else Vector2(p.dot(u), -p.y))
				t.set_uv2(Vector2.ZERO)
				t.add_vertex(p)


func _build_water() -> void:
	var p0 := arena.pool_min
	var p1 := arena.pool_max
	if p1.x - p0.x < 0.1 or p1.y - p0.y < 0.1:
		return
	var t: Dictionary = THEMES[theme]
	var w := MeshInstance3D.new()
	w.name = "PoolWater"
	var pm := PlaneMesh.new()
	pm.size = p1 - p0
	w.mesh = pm
	w.position = Vector3((p0.x + p1.x) * 0.5, arena.pool_level, (p0.y + p1.y) * 0.5)
	var sp := _sky_params()
	sp.merge({"ripple_tex": _tex("water_ripple"), "vista_tex": _tex(t.vista), "pool_rect": Vector4(p0.x, p0.y, p1.x, p1.y), "inlet": Vector2(p1.x, 0.0),
		"wall_dist": arena.half_size, "wall_light": t.walls, "water_color": t.water, "water_depth": arena.pool_level - arena.pool_floor,
		"ripple": 0.075 + 0.035 * float(t.wind)})
	w.material_override = _shader_mat("water", "env_water", sp)
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Under every VFX layer: splashes, steam and ground marks draw over the surface.
	(w.material_override as ShaderMaterial).render_priority = -8
	add_child(w)


# ---------------------------------------------------------------- ambient life

func _build_flames(spots: Array[Node3D]) -> void:
	if spots.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var qm := QuadMesh.new()
	qm.size = Vector2(1.10, 1.70)      # the shader's card space: 0.55 m to each side, from 0.10 m below the embers upwards
	qm.center_offset = Vector3(0, 0.75, 0)
	mm.mesh = qm
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(spots[i].scale), spots[i].position))
	_flames = MultiMeshInstance3D.new()
	_flames.name = "Flames"
	_flames.multimesh = mm
	_flames.material_override = _shader_mat("flame", "env_flame", {"grunge_tex": _tex("grunge"), "power": 1.0})
	_flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flames.custom_aabb = AABB(Vector3(-20, 0, -20), Vector3(40, 6, 40))
	add_child(_flames)


func _build_life() -> void:
	var t: Dictionary = THEMES[theme]
	var w := float(t.wind)
	if float(t.dust) > 0.0:
		_add_drift("Motes", 110, {"size": 0.016, "leaf": 0.0, "tint": Color(1.0, 0.84, 0.62, t.dust), "velocity": Vector3(0.22, -0.02, -0.09) * w})
	_add_drift("Leaves", 16, {"size": 0.055, "leaf": 1.0, "tint": Color(0.60, 0.42, 0.20, 1.0), "velocity": Vector3(0.75, -0.16, -0.32) * w,
		"light": 0.9 if theme == "dusk" else 0.35})


func _add_drift(nm: String, count: int, params: Dictionary) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	mm.mesh = qm
	mm.instance_count = count
	var r := RandomNumberGenerator.new()
	r.seed = hash(nm)
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), r.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	params["box"] = Vector3(arena.half_size * 1.9, 5.5, arena.half_size * 1.9)
	mi.material_override = _shader_mat("drift_" + nm, "env_drift", params)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-20, -1, -20), Vector3(40, 8, 40))
	add_child(mi)
	_drift.append(mi)
