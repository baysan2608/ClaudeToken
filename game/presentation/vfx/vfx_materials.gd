class_name VfxMaterials
extends RefCounted
## Shader / material cache for the VFX layer. Shaders are loaded once; materials that carry only
## per-instance uniforms (stone family) are shared, everything else is created per effect so that
## pooled effects can animate their own uniforms.

const SHADER_DIR: String = "res://presentation/shaders/"

## Global quality switch. False drops every screen-texture read (water refraction, air-push
## distortion), so the engine skips the per-frame opaque-framebuffer copy. Set it BEFORE creating
## the water / air effects (e.g. from the graphics options); it only affects newly made materials.
static var screen_refraction: bool = true
## Graphics tier 0..2 (set by BodyViews.bind from Game.quality). Scales particle counts and secondary
## layers only; telegraphs, projectiles, hazards and contact flashes never depend on it.
static var quality: int = 2
static var _sun_users: Array[WeakRef] = []
static var _sun_dir := Vector3(0.62, 0.62, 0.48)
static var _sun_col := Vector3(1.6, 1.38, 1.12)

static var _shaders: Dictionary = {}
static var _shared: Dictionary = {}


static func shader(shader_name: String) -> Shader:
	var s: Shader = _shaders.get(shader_name)
	if s == null:
		s = load(SHADER_DIR + shader_name + ".gdshader") as Shader
		_shaders[shader_name] = s
	return s


## New, unshared ShaderMaterial for a shader file (without the .gdshader extension).
static func make(shader_name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(shader_name)
	return m


## New ShaderMaterial for the stone family (StoneView, EarthWallView). One per view: the stone
## shader keeps its state in plain uniforms (instance uniforms were unreliable on Mobile).
## atlas = "rock_atlas" (loose stones) or "wall_atlas" (guard wall): baked normal / AO / edge maps.
static func make_stone(atlas: String = "rock_atlas") -> ShaderMaterial:
	var m: ShaderMaterial = make("stone")
	m.set_shader_parameter("atlas_tex", VfxTextures.tex(atlas))
	m.set_shader_parameter("detail_tex", VfxTextures.tex("rock_detail"))
	m.set_shader_parameter("crust_tex", VfxTextures.tex("lava_crust"))
	return m


## Materials with `sun_dir` / `sun_color` uniforms (water glints) follow the scene's sun.
static func _follow_sun(m: ShaderMaterial) -> void:
	m.set_shader_parameter("sun_dir", _sun_dir)
	m.set_shader_parameter("sun_color", _sun_col)
	_sun_users.append(weakref(m))


static func set_sun(dir: Vector3, col: Vector3) -> void:
	if dir.is_equal_approx(_sun_dir) and col.is_equal_approx(_sun_col):
		return
	_sun_dir = dir
	_sun_col = col
	for i in range(_sun_users.size() - 1, -1, -1):
		var m: ShaderMaterial = _sun_users[i].get_ref()
		if m == null:
			_sun_users.remove_at(i)
		else:
			m.set_shader_parameter("sun_dir", dir)
			m.set_shader_parameter("sun_color", col)


## Shared material for an additive/unshaded shader that has no per-instance state.
static func shared(shader_name: String) -> ShaderMaterial:
	var m: ShaderMaterial = _shared.get(shader_name)
	if m == null:
		m = make(shader_name)
		_shared[shader_name] = m
	return m


## Give every StandardMaterial3D below `root` Lambert diffuse. The engine's default (Burley) loses the sunlight in some of the Mobile
## renderer's pipeline variants, so a fighter would flip between lit and dark whenever an effect light turns on or off
## (docs/VFX.md, "Light variants"). Mesh materials are changed at the source, so later duplicates (outfit colours) inherit it. Returns the
## number of materials changed.
static func steady_sunlight(root: Node) -> int:
	var n: int = 0
	if root == null:       # views driven without a scene around them (soak tests)
		return n
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		n += _to_lambert((node as GeometryInstance3D).material_override)
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			for i in mi.mesh.get_surface_count():
				n += _to_lambert(mi.mesh.surface_get_material(i))
				n += _to_lambert(mi.get_surface_override_material(i))
		elif node is MultiMeshInstance3D:
			var mm: MultiMesh = (node as MultiMeshInstance3D).multimesh
			if mm != null and mm.mesh != null:
				for i in mm.mesh.get_surface_count():
					n += _to_lambert(mm.mesh.surface_get_material(i))
	return n


static func _to_lambert(m: Material) -> int:
	var changed: int = 0
	while m != null:
		if m is BaseMaterial3D and (m as BaseMaterial3D).diffuse_mode == BaseMaterial3D.DIFFUSE_BURLEY:
			(m as BaseMaterial3D).diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
			changed += 1
		m = m.next_pass
	return changed


const ARENA_SHADERS: Array[String] = ["arena_ground", "metal_plate", "ledge_stone", "pool_water"]


## Shared arena material (arena_ground / metal_plate / ledge_stone / pool_water). One instance per
## shader so wetness can be driven globally; duplicate() it for a local variation.
static func arena(shader_name: String) -> ShaderMaterial:
	return shared(shader_name)


## "Global" wetness 0..1 for every shared arena surface (flagstones, metal, ledge stone).
static func set_arena_wetness(w: float) -> void:
	for n in ["arena_ground", "metal_plate", "ledge_stone"]:
		shared(n).set_shader_parameter("wetness", clampf(w, 0.0, 1.0))


## Water material: water_globe / water_tube / water_shield / water_crown, or its "_lite" variant without the screen read
## (see screen_refraction).
static func make_water(kind: String) -> ShaderMaterial:
	var m: ShaderMaterial = make(kind if screen_refraction else kind + "_lite")
	m.set_shader_parameter("flow_tex", VfxTextures.tex("water_flow"))
	_follow_sun(m)
	return m


static func make_ice() -> ShaderMaterial:
	var m: ShaderMaterial = make("ice")
	m.set_shader_parameter("ice_tex", VfxTextures.tex("ice_detail"))
	_follow_sun(m)
	return m


## Air-push cone material (screen distortion or the "lite" tinted band, see screen_refraction).
static func make_air_push() -> ShaderMaterial:
	var m: ShaderMaterial = make("air_push" if screen_refraction else "air_push_lite")
	m.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	return m
