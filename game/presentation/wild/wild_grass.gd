class_name WildGrass
extends Node3D
## Grass round the lens: patches of the meadow that are laid anew ahead of it as it goes. All patches of a kind share one MultiMesh; where a blade
## stands, how high the ground is there, whether anything grows on it and how it is bent is worked out in the shader (wild_grass) from the picture
## of the ground, so the processor only moves patches.

const KIT := "res://assets/wild/wild_kit.glb"
## name of the tuft, m a patch, tufts on it, m from the lens to which it is laid, tier from which it is there, how big
const LAYERS := [
	["tuft_a", 6.0, [64, 96, 150], [15.0, 20.0, 26.0], 0, 1.0],
	["tuft_b", 16.0, [70, 130, 220], [44.0, 66.0, 96.0], 0, 1.6],
	["tuft_c", 12.0, [0, 10, 18], [0.0, 30.0, 42.0], 1, 1.0]]
const FEET := 4

var _view: WildView
var _quality := 1
var _mats: Array[ShaderMaterial] = []
var _mms: Array[MultiMesh] = []
var _patches: Array = []         # by layer: Array[MultiMeshInstance3D]
var _at: Array[Vector2i] = []


func setup(view: WildView, shared: Dictionary) -> void:
	_view = view
	var found := {}
	if ResourceLoader.exists(KIT):
		var kit := (load(KIT) as PackedScene).instantiate()
		for n: MeshInstance3D in kit.find_children("tuft_*", "MeshInstance3D", true, false):
			found[String(n.name)] = n.mesh
		kit.free()
	for l: Array in LAYERS:
		var m := view.material("wild_grass", shared, {"through": view._theme.through, "wind": view._theme.wind, "patch_m": l[1], "flower": 1.0 if l[0] == "tuft_c" else 0.0})
		_mats.append(m)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = found.get(l[0], _plain())
		_mms.append(mm)
		_patches.append([])
		_at.append(Vector2i(1 << 30, 0))


## A stand-in tuft when the kit has not been built: five blades of three pieces.
static func _plain() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for b in 7:
		var at := Vector3(rng.randf_range(-0.16, 0.16), 0, rng.randf_range(-0.16, 0.16))
		var yaw := rng.randf() * TAU
		var side := Vector3(cos(yaw), 0, sin(yaw)) * 0.011
		var lean := Vector3(-sin(yaw), 0, cos(yaw)) * rng.randf_range(0.05, 0.22)
		var tall := rng.randf_range(0.28, 0.5)
		var own := rng.randf()
		for s in 3:
			var a := s / 3.0
			var c := (s + 1) / 3.0
			var pa := at + lean * a * a + Vector3.UP * tall * a
			var pc := at + lean * c * c + Vector3.UP * tall * c
			var wa := side * (1.0 - a * a)
			var wc := side * (1.0 - c * c)
			for p: Array in [[pa - wa, a], [pa + wa, a], [pc + wc, c], [pa - wa, a], [pc + wc, c], [pc - wc, c]]:
				st.set_color(Color(own, 0, 0))
				st.set_uv(Vector2(0.5, p[1]))
				st.set_normal(Vector3.UP)
				st.add_vertex(p[0])
	return st.commit()


func set_quality(q: int) -> void:
	_quality = q
	var rng := RandomNumberGenerator.new()
	for i in LAYERS.size():
		var l: Array = LAYERS[i]
		var n: int = l[2][q]
		for p: MultiMeshInstance3D in _patches[i]:
			p.queue_free()
		_patches[i] = []
		_at[i] = Vector2i(1 << 30, 0)
		_mms[i].instance_count = 0
		if n == 0:
			continue
		rng.seed = 40 + i
		var side: float = l[1]
		var numbers := PackedFloat32Array()
		for k in n:
			var yaw := rng.randf() * TAU
			var s: float = float(l[5]) * rng.randf_range(0.75, 1.3)
			var c := cos(yaw) * s
			var d := sin(yaw) * s
			numbers.append_array([c, 0.0, d, rng.randf_range(0.01, 0.99) * side, 0.0, s, 0.0, 0.0, -d, 0.0, c, rng.randf_range(0.01, 0.99) * side, rng.randf(), rng.randf(), rng.randf(), rng.randf()])
		_mms[i].instance_count = n
		_mms[i].buffer = numbers
		var reach: float = l[3][q]
		_mats[i].set_shader_parameter("reach", reach)
		var w := ceili(reach / side)
		for z in range(-w, w + 1):
			for x in range(-w, w + 1):
				if Vector2(maxf(absf(x) - 1.0, 0.0), maxf(absf(z) - 1.0, 0.0)).length() * side < reach:
					var p := MultiMeshInstance3D.new()
					p.multimesh = _mms[i]
					p.material_override = _mats[i]
					p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					p.set_meta("o", Vector2i(x, z))
					p.visible = false
					add_child(p)
					_patches[i].append(p)


func look(eye: Vector3) -> void:
	for i in LAYERS.size():
		if _patches[i].is_empty():
			continue
		var side: float = LAYERS[i][1]
		var at := Vector2i(floori(eye.x / side), floori(eye.z / side))
		if at == _at[i]:
			continue
		_at[i] = at
		for p: MultiMeshInstance3D in _patches[i]:
			var c: Vector2i = at + (p.get_meta("o") as Vector2i)
			var m := Vector2((c.x + 0.5) * side, (c.y + 0.5) * side)
			var h := _view.map.height(m.x, m.y) if _view.map.chunks.has(Vector2i(floori(m.x / 32.0), floori(m.y / 32.0))) else _view.map.land(m.x, m.y)
			p.position = Vector3(c.x * side, 0, c.y * side)
			p.custom_aabb = AABB(Vector3(-1, h - side * 1.1 - 1.0, -1), Vector3(side + 2.0, side * 2.2 + 4.0, side + 2.0))
			p.visible = h > -1.5


## Who stands in it: x, z, radius, how hard it is trodden down.
func feet(spots: PackedVector4Array) -> void:
	spots.resize(FEET)
	for m in _mats:
		m.set_shader_parameter("feet", spots)


func say(nm: String, v: Variant) -> void:
	for m in _mats:
		m.set_shader_parameter(nm, v)
