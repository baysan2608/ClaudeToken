extends SceneTree
## Renders the models of the open land (build_wild.py) in the light of dusk on a plain meadow, near and far, and prints what each of them costs.
##   tools/scripts/godot.sh --render --resolution 1280x720 -s $PWD/tools/blender_env/preview_wild.gd -- <outdir> [view,view..|all|group..] [quality]
## The ground and the stones have small shaders of their own here (below); the trees use env_foliage as it is.
const KIT := "res://assets/wild/wild_kit.glb"
const TREES := 5
const TREE_H: Array[float] = [12.5, 14.5, 9.5, 11.0, 5.0]
const GAP := 30.0                # m between two trees of the row
const WOOD := Vector3(0, 0, -600)      # a wood, drawn as the game would: level a near, b, c beyond
const LEVELS := Vector3(0, 0, 300)     # the same tree in two levels side by side
const DOWN := Vector3(0, 0, 600)       # torn out, and bare of leaves
const ROCKS := Vector3(0, 0, 900)
const GRASS := Vector3(0, 0, 1200)
var _view := ArenaView.new()
var _cam := Camera3D.new()
var _meshes := {}
var _mats := {}
var _views := {}                 # name -> [from, to, fov, level of the kit it shows]
var _names: Array = []
var _i := -1
var _wait := 14
var _out := ""

const GROUND := """
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;
#include "res://presentation/shaders/env_common.gdshaderinc"
#include "res://presentation/shaders/env_light.gdshaderinc"
uniform sampler2D color_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_tex : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 v_w;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 c = texture(color_tex, v_w.xz / 4.0);
	vec4 d = texture(detail_tex, v_w.xz / 4.0);
	vec2 q = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * v_w.xz / 11.0;
	c.rgb *= mix(1.0, texture(color_tex, q).g * 6.0, 0.45);      // a second look at the same tile, larger and turned: no repeat shows
	vec3 n = normalize(vec3(d.r * 2.0 - 1.0, sqrt(max(1.0 - dot(d.rg * 2.0 - 1.0, d.rg * 2.0 - 1.0), 0.05)), -(d.g * 2.0 - 1.0)));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec4 f = env_fog(v_w, INV_VIEW_MATRIX[3].xyz);
	ALBEDO = c.rgb * f.a;
	ROUGHNESS = 1.0;
	EMISSION = c.rgb * (env_ambient(n) * c.a + shadow_fill) * f.a + f.rgb;
}
"""
# beds lie across the long axis of the thing, in metres of the world however large it is; the baked openness and wear come from the mesh
const STONE := """
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;
#include "res://presentation/shaders/env_common.gdshaderinc"
#include "res://presentation/shaders/env_light.gdshaderinc"
uniform sampler2D color_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 beds = vec3(0.0, 1.0, 0.0);
uniform float tile = 4.0;
uniform float bare = 0.0;
varying vec3 v_p;
varying vec3 v_n;
varying vec3 v_w;
varying vec3 v_b;
varying flat float v_s;
void vertex() {
	v_s = length(MODEL_MATRIX[0].xyz);
	v_p = VERTEX * v_s + MODEL_MATRIX[3].xyz * 0.37;
	v_n = NORMAL;
	v_b = normalize(beds);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(v_n);
	vec3 s = normalize(cross(v_b, abs(v_b.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 t = cross(v_b, s);
	vec3 q = vec3(dot(v_p, s), dot(v_p, t), dot(v_p, v_b));
	vec3 m = vec3(dot(n, s), dot(n, t), dot(n, v_b));
	vec3 w = pow(abs(m), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec2 ua = vec2(q.y, -q.z) / tile;
	vec2 ub = vec2(q.x, -q.z) / tile + 0.37;
	vec2 uc = vec2(q.x, q.y * 0.35) / tile + vec2(0.0, 0.11) + floor(q.z * 2.0) * 0.29;
	vec4 ca = texture(color_tex, ua), cb = texture(color_tex, ub), cc = texture(color_tex, uc);
	vec4 da = texture(detail_tex, ua), db = texture(detail_tex, ub), dc = texture(detail_tex, uc);
	vec4 c = ca * w.x + cb * w.y + cc * w.z;
	vec2 pa = da.rg * 2.0 - 1.0, pb = db.rg * 2.0 - 1.0, pc = (dc.rg * 2.0 - 1.0) * 0.5;
	vec3 k = m + (vec3(0.0, pa.x, pa.y) * w.x + vec3(pb.x, 0.0, pb.y) * w.y + vec3(pc.x, pc.y, 0.0) * w.z) * 0.9;
	vec3 ln = normalize(s * k.x + t * k.y + v_b * k.z);
	c.rgb = mix(c.rgb, c.rgb * 1.25 + vec3(0.05, 0.04, 0.03), COLOR.g * 0.6);
	c.rgb = mix(c.rgb, vec3(0.5), bare);
	vec3 wn = normalize((MODEL_MATRIX * vec4(mix(ln, n, bare), 0.0)).xyz);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float ao = mix(c.a, 1.0, bare) * COLOR.r;
	vec4 f = env_fog(v_w, INV_VIEW_MATRIX[3].xyz);
	ALBEDO = c.rgb * mix(1.0, COLOR.r, 0.4) * f.a;
	ROUGHNESS = 0.9;
	EMISSION = c.rgb * (env_ambient(wn) * ao + bounce_color * 0.10 * max(-wn.y * 0.5 + 0.5, 0.0) * COLOR.r + shadow_fill * COLOR.r) * f.a + f.rgb;
}
"""
const BLADES := """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled, specular_disabled;
#include "res://presentation/shaders/env_common.gdshaderinc"
uniform vec3 through = vec3(0.95, 0.84, 0.34);
varying vec3 v_w;
varying vec3 v_c;
void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float r = fract(COLOR.r + MODEL_MATRIX[3].x * 3.7 + MODEL_MATRIX[3].z * 5.3);
	vec3 root = vec3(0.055, 0.062, 0.018), tip = mix(vec3(0.20, 0.24, 0.07), vec3(0.42, 0.34, 0.14), r * r);
	v_c = mix(mix(root, tip, UV.y), mix(vec3(0.85, 0.52, 0.10), vec3(0.80, 0.78, 0.70), step(0.5, COLOR.b)), COLOR.g);
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.6));
}
void fragment() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec4 f = env_fog(v_w, cam);
	float behind = pow(clamp(dot(normalize(v_w - cam), sun_dir) * 0.5 + 0.5, 0.0, 1.0), 3.0);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	float ao = 0.35 + 0.65 * UV.y;
	ALBEDO = v_c * ao * f.a;
	ROUGHNESS = 1.0;
	EMISSION = v_c * (env_ambient(vec3(0.0, 1.0, 0.0)) * ao + through * behind * UV.y * 0.8) * f.a + f.rgb;
}
void light() { DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * 0.31831 * clamp(dot(NORMAL, LIGHT) * 0.75 + 0.25, 0.0, 1.0)); }
"""


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_cam.near = 0.05
	_cam.far = 3000.0
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(_view)
	root.add_child(_cam)
	_view.build(WildMap.make_wild(), int(a[2]) if a.size() > 2 else 2)
	_view.sun.directional_shadow_max_distance = 90.0
	_load()
	_ground()
	_trees()
	_rocks()
	_grass()
	var want: PackedStringArray = (a[1] if a.size() > 1 else "all").split(",")
	for k: String in _views:
		for w in want:
			if w == "all" or k.begins_with(w):
				_names.append(k)
				break
	_next()


func _load() -> void:
	var scene := (load(KIT) as PackedScene).instantiate()
	for c in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[String(c.name)] = (c as MeshInstance3D).mesh
	scene.free()
	var names := _meshes.keys()
	names.sort()
	for k: String in names:
		var m: Mesh = _meshes[k]
		var tri := 0
		for s in m.get_surface_count():
			tri += m.surface_get_array_index_len(s) / 3
		var b := m.get_aabb()
		print("[kit] %-12s %5d triangles  %5d corners  from %s to %s" % [k, tri, (m.surface_get_arrays(0)[0] as PackedVector3Array).size(), b.position.snappedf(0.01), b.end.snappedf(0.01)])
	var leaf := _view.material_for("leaf", "foliage", {"albedo_tex": load("res://assets/textures/foliage.png"), "packed": 1.0, "far": 1.0, "wind": 1.0, "through": ArenaView.THEMES.dusk.through, "tint": Color(1.10, 1.06, 1.0)})
	_mats["leaf"] = leaf
	_mats["ground"] = _own(GROUND, leaf, "meadow")
	_mats["soil"] = _own(GROUND, leaf, "soil")
	_mats["char"] = _own(GROUND, leaf, "char")
	_mats["stone"] = _own(STONE, leaf, "strata")
	_mats["clay"] = _own(STONE, leaf, "strata", {"bare": 1.0})
	_mats["block"] = _own(STONE, leaf, "dressed", {"tile": 2.0})
	_mats["grass"] = _own(BLADES, leaf, "")


## A shader of this file with the light of the place.
func _own(code: String, like: ShaderMaterial, tex: String, more: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	for k: String in ["bounce_color", "shadow_fill", "haze", "lamp_color", "amb_c", "amb_x", "amb_y", "amb_z", "fog", "fog_glow", "sun_dir"]:
		m.set_shader_parameter(k, like.get_shader_parameter(k))
	if tex != "":
		m.set_shader_parameter("color_tex", load("res://assets/textures/%s_color.png" % tex))
		m.set_shader_parameter("detail_tex", load("res://assets/textures/%s_detail.png" % tex))
	for k: String in more:
		m.set_shader_parameter(k, more[k])
	return m


func _put(nm: String, at: Vector3, yaw := 0.0, size := 1.0, mat := "", tip := Basis.IDENTITY) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = _meshes.get(nm)
	if i.mesh == null:
		return i
	i.material_override = _mats[mat if mat != "" else ("leaf" if nm.begins_with("tree") else "stone" if not nm.begins_with("tuft") else "grass")]
	i.transform = Transform3D(tip * Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), at)
	root.add_child(i)
	return i


func _many(nm: String, at: Array[Transform3D], mat := "") -> void:
	if at.is_empty() or not _meshes.has(nm):
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _meshes[nm]
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = _mats[mat if mat != "" else ("leaf" if nm.begins_with("tree") else "stone" if not nm.begins_with("tuft") else "grass")]
	root.add_child(n)


func _ground() -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(3000, 4000)
	p.subdivide_width = 60      # the fog lies on the corners
	p.subdivide_depth = 80
	var g := MeshInstance3D.new()
	g.mesh = p
	g.material_override = _mats.ground
	root.add_child(g)
	for q: Array in [["soil", Vector3(12, 0.01, 0)], ["char", Vector3(-12, 0.01, 0)]]:
		var s := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(16, 16)
		s.mesh = pm
		s.material_override = _mats[q[0]]
		s.position = GRASS + Vector3(0, 0, 60) + q[1]
		root.add_child(s)
		_views["ground_" + String(q[0])] = [s.position + Vector3(1.0, 1.7, 5.0), s.position + Vector3(0, 0, 0.5), 62.0]


## Only the wood of a tree, as the fire leaves it.
func _bare(nm: String) -> ArrayMesh:
	var a: Array = (_meshes[nm] as Mesh).surface_get_arrays(0)
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	for i in range(0, ix.size(), 3):
		if uv2[ix[i]].y < 0.0:
			keep.append_array([ix[i], ix[i + 1], ix[i + 2]])
	a[Mesh.ARRAY_INDEX] = keep
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _trees() -> void:
	for i in TREES:
		if not _meshes.has("tree_%d_a" % i):
			continue
		var at := Vector3((i - 2) * GAP, -0.1, 0)
		var h := TREE_H[i]
		_put("tree_%d_a" % i, at, 0.7 * i)
		_views["tree%d_whole" % i] = [at + Vector3(-0.35 * h, 1.7, 1.45 * h), at + Vector3(0, 0.50 * h, 0), 50.0]
		_views["tree%d_back" % i] = [at + Vector3(0.9 * h, 1.7, -0.9 * h), at + Vector3(0, 0.52 * h, 0), 52.0]
		_views["tree%d_foot" % i] = [at + Vector3(0.6, 1.6, 3.2), at + Vector3(0, 0.9, 0), 55.0]
		_views["tree%d_under" % i] = [at + Vector3(1.6, 1.5, 2.2), at + Vector3(-0.3, h * 0.72, -0.8), 75.0]
		_views["tree%d_above" % i] = [at + Vector3(0.9 * h, 1.9 * h, 0.9 * h), at + Vector3(0, 0.6 * h, 0), 45.0]
		var l := LEVELS + Vector3((i - 2) * 60.0, -0.1, 0)
		for k in 3:
			_put("tree_%d_%s" % [i, "abc"[k]], l + Vector3((k - 1) * maxf(h, 8.0) * 1.05, 0, 0), 0.9)
		_views["level%d_25" % i] = [l + Vector3(0, 2.5, 25.0 + 8.0), l + Vector3(0, h * 0.5, 0), 62.0]
		_views["level%d_80" % i] = [l + Vector3(0, 2.5, 80.0), l + Vector3(0, h * 0.5, 0), 22.0]
		var d := DOWN + Vector3((i - 2) * 40.0, 0, 0)
		var lean := Basis(Vector3(0, 0, 1), -PI / 2 + 0.05)
		_put("tree_%d_a" % i, d + Vector3(-h * 0.4, 0.55, 0), 1.1, 1.0, "", lean)
		_views["fallen%d" % i] = [d + Vector3(-h * 0.4 - 4.2, 1.7, 4.2), d + Vector3(-h * 0.4 + 1.0, 0.6, 0), 62.0]
		var b := _put("tree_%d_a" % i, d + Vector3(0, -0.1, -40.0), 0.4)
		b.mesh = _bare("tree_%d_a" % i)
		_views["bare%d" % i] = [d + Vector3(-0.3 * h, 1.7, -40.0 + 1.4 * h), d + Vector3(0, 0.5 * h, -40.0), 50.0]
	if not _meshes.has("tree_0_c"):
		return
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var all := {}
	var eye := WOOD
	for n in 900:
		var p := Vector3(r.randf_range(-170, 170), -0.1, r.randf_range(-330, -9))
		var kind: int = [0, 0, 0, 1, 1, 2, 2, 3, 4, 4][r.randi() % 10]
		if absf(p.x) < 9.0 + 0.05 * -p.z or sin(p.x * 0.045 + 1.0) + cos(p.z * 0.038 + p.x * 0.02) < -0.1:
			continue
		var d2 := p.length()
		var key := "tree_%d_%s" % [kind, "a" if d2 < 25.0 else "b" if d2 < 80.0 else "c"]
		if not all.has(key):
			all[key] = [] as Array[Transform3D]
		(all[key] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.78, 1.22)), eye + p))
	for k: String in all:
		_many(k, all[k])
	_views["wood"] = [eye + Vector3(0, 1.8, 0), eye + Vector3(-4, 5.0, -40), 62.0]
	_views["wood_sun"] = [eye + Vector3(0, 1.8, -60), eye + Vector3(-60, 16.0, -72), 62.0]
	_views["wood_high"] = [eye + Vector3(0, 22, 10), eye + Vector3(20, 0, -90), 62.0]


func _rocks() -> void:
	var x := -40.0
	for i in 4:
		for k in 2:
			_put("boulder_%d_%s" % [i, "ab"[k]], ROCKS + Vector3(x + k * 3.4, -0.25, 0), 0.8 * i)
		_put("boulder_%d_a" % i, ROCKS + Vector3(x + 1.7, -0.25, 6.0), 2.0 + i, 1.0, "clay")
		_views["boulder%d" % i] = [ROCKS + Vector3(x + 1.7, 1.7, 4.6), ROCKS + Vector3(x + 1.7, 0.4, 0), 55.0]
		_views["boulder%d_clay" % i] = [ROCKS + Vector3(x + 1.7, 1.5, 9.0), ROCKS + Vector3(x + 1.7, 0.45, 6.0), 50.0]
		x += 10.0
	var r := RandomNumberGenerator.new()
	r.seed = 9
	if _meshes.has("block_0_a"):      # a tower as WildSeeds stacks it: rings of nine, each turned by half a block
		for lv in 2:
			var c := ROCKS + Vector3(20.0 + lv * 8.0, 0, -4)
			for j in 7:
				for q in 9:
					if j > 3 and r.randf() < (j - 3) * 0.3:
						continue
					var a := TAU * (q + 0.5 * (j % 2)) / 9.0
					_put("block_%d_%s" % [r.randi() % 3, "ab"[lv]], c + Vector3(cos(a) * 1.89, j * 0.86, sin(a) * 1.89), PI / 2 - a, 1.0, "block")
		_put("block_0_a", ROCKS + Vector3(21.5, 0, 1.0), 0.5, 1.0, "block", Basis(Vector3(1, 0, 0), 0.3))
		_put("block_1_a", ROCKS + Vector3(23.4, 0, 0.6), 1.9, 1.0, "block")
		_views["tower"] = [ROCKS + Vector3(20, 1.7, 5.4), ROCKS + Vector3(21.0, 2.3, -4), 62.0]
		_views["tower_far"] = [ROCKS + Vector3(24, 2.2, 22), ROCKS + Vector3(24, 2.6, -4), 40.0]
		_views["blocks"] = [ROCKS + Vector3(22.6, 1.5, 3.4), ROCKS + Vector3(22.4, 0.4, 0.6), 50.0]
	if _meshes.has("tooth_0_a"):
		var t := ROCKS + Vector3(-200, 0, 0)
		for i in 3:
			for k in 2:
				_put("tooth_%d_%s" % [i, "ab"[k]], t + Vector3(i * 9.0 + k * 4.0, 0, 0), 0.4 + i, 5.0)
			_put("tooth_%d_a" % i, t + Vector3(i * 9.0, 0, 24.0), 2.4 + i, 5.0, "clay")
			_views["tooth%d" % i] = [t + Vector3(i * 9.0 + 0.5, 1.7, 7.5), t + Vector3(i * 9.0 + 1.6, 2.4, 0), 62.0]
			_views["tooth%d_clay" % i] = [t + Vector3(i * 9.0 - 1.5, 1.7, 31.5), t + Vector3(i * 9.0, 2.4, 24.0), 55.0]
		# the great form itself: rows of teeth, and the peak with its ring
		var p := ROCKS + Vector3(-420, 0, 0)
		for n in 30:
			var s := 3.0 + n * 0.22
			for side in [-1, 0, 1]:
				_put("tooth_%d_%s" % [(n + side + 3) % 3, "a" if n > 8 else "b"], p + Vector3(side * s * 0.30 + r.randf_range(-0.4, 0.4), -0.08 * s, 60.0 - n * 2.2), r.randf() * TAU, s * (1.0 if side == 0 else r.randf_range(0.6, 0.85)), "", Basis(Vector3(1, 0, 0), -0.42 + r.randf_range(-0.1, 0.1)))
		_put("tooth_1_a", p + Vector3(0, -2.4, -14), 0.6, 30.0, "", Basis(Vector3(1, 0, 0), -0.12))
		for q in 14:
			var a := TAU * q / 14.0 + r.randf() * 0.3
			var s := r.randf_range(7.0, 14.0)
			var out := Vector3(cos(a), 0, sin(a))
			_put("tooth_%d_a" % (q % 3), p + Vector3(0, -0.08 * s, -14) + out * r.randf_range(5.0, 8.0), r.randf() * TAU, s, "", Basis(Vector3(out.z, 0, -out.x), 0.35))
		_views["peak"] = [p + Vector3(13, 1.8, 24), p + Vector3(0, 12.5, -14), 62.0]
		_views["peak_side"] = [p + Vector3(-48, 3.0, 20), p + Vector3(0, 11, 2), 55.0]
		_views["peak_foot"] = [p + Vector3(6, 1.7, 0), p + Vector3(0, 9, -14), 75.0]


func _grass() -> void:
	if not _meshes.has("tuft_a"):
		return
	var r := RandomNumberGenerator.new()
	r.seed = 3
	var at := {"tuft_a": [] as Array[Transform3D], "tuft_b": [] as Array[Transform3D], "tuft_c": [] as Array[Transform3D]}
	for n in 26000:
		var p := Vector3(r.randf_range(-22, 22), 0, r.randf_range(-44, 8))
		var d := p.length()
		if r.randf() > clampf(1.25 - d / 46.0, 0.25, 1.0):
			continue
		var k := "tuft_c" if r.randf() < 0.05 else "tuft_a" if d < 11.0 else "tuft_b"
		(at[k] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.7, 1.25)), GRASS + p))
	for k: String in at:
		_many(k, at[k])
	for k in 3:
		_put("tuft_%s" % "abc"[k], GRASS + Vector3((k - 1) * 1.0, 0, 24), 0.4)
	_views["tufts"] = [GRASS + Vector3(0, 0.75, 26.0), GRASS + Vector3(0, 0.22, 24), 55.0]
	_views["meadow"] = [GRASS + Vector3(0, 1.7, 7), GRASS + Vector3(-3, 0.6, -6), 62.0]
	_views["meadow_low"] = [GRASS + Vector3(2, 0.9, 5), GRASS + Vector3(-9, 1.6, -2), 55.0]


func _next() -> void:
	_i += 1
	if _i < _names.size():
		var v: Array = _views[_names[_i]]
		_cam.fov = v[2]
		_cam.look_at_from_position(v[0], v[1], Vector3.UP)
		_cam.current = true


func _process(_dt: float) -> bool:
	_wait -= 1
	RenderingServer.render_loop_enabled = _wait <= 2 or _wait > 12      # the software renderer is slow: only the frames that count
	if _wait > 0:
		return false
	var nm: String = _names[_i]
	root.get_texture().get_image().save_jpg(_out.path_join(nm + ".jpg"), 0.92)
	print("[view] %-14s draws %4d  prims %7d" % [nm, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	_next()
	_wait = 3
	return _i >= _names.size()
