class_name WildThings
extends Node3D
## Trees, boulders, blocks and teeth of rock of the open land (WildThing), each kind and level of detail one MultiMesh for every eighth of the
## horizon. What stands still is kept chunk by chunk as plain numbers and dealt out anew on a worker thread when the lens has moved or something
## has changed; what falls, flies and whirls is written down every frame.

const KIT := "res://assets/wild/wild_kit.glb"
const STRIDE := 16
const MOVE := 4.0                # m of the lens until it is dealt out anew
const SECTORS := 8
const RISE := 26                 # ticks a tooth takes to come out of the ground
const FADE := 3.0                # m over which one level of detail goes over into the next
## By tier: m to which the finest model is drawn, then the middle one.
const TREES := [Vector2(7, 32), Vector2(12, 56), Vector2(18, 84)]
const ROCKS := [Vector2(14, 110), Vector2(22, 170), Vector2(32, 240)]
const TEETH := [Vector2(34, 900), Vector2(55, 900), Vector2(85, 900)]
## Trees throw the shadow of a plainer model: m to which it is the middle one, then the plainest, as far as there are shadows.
const SHADES := [Vector2(0, 64), Vector2(12, 110), Vector2(22, 170)]
const SHADE := 16                # sector of what is there for its shadow only
const NAMES: Array[String] = ["tree", "boulder", "block", "tooth"]
const KINDS := [WildSeeds.TREES, WildSeeds.BOULDERS, WildSeeds.BLOCKS, Wild.TOOTH_KINDS]

var world: CombatWorld = null    # whose moving things are shown; null: only what stands
var _view: WildView
var _quality := 1
var _meshes := {}                # kind * 100 + variant * 10 + level -> Mesh
var _mats := {}                  # kind * 10 + level -> ShaderMaterial
var _shade: ShaderMaterial       # trees that are only there for their shadow
var _packs := {}                 # Vector2i -> PackedFloat32Array
var _dirty := {}                 # Vector2i -> true
var _at := Vector3(INF, 0, 0)
var _stale := true
var _job := -1
var _dealt := {}                 # what the worker gives back: Vector2i(mesh, sector) -> [buffer, AABB]
var _nodes := {}                 # the same keys -> MultiMeshInstance3D
var _live := {}                  # mesh -> MultiMeshInstance3D of what moves
var _rising: Array[WildThing] = []
var _cost := 0


func setup(view: WildView, shared: Dictionary) -> void:
	_view = view
	_load()
	for kind in 4:
		for level in 3 if kind == 0 else 2:
			var m: ShaderMaterial
			if kind == 0:
				m = view.material("wild_leaf", shared, {"albedo_tex": WildView.tex("foliage"), "through": view._theme.through, "wind": view._theme.wind})
			else:
				var set_name: String = ["", "strata", "dressed", "strata"][kind]
				m = view.material("wild_rock", shared, {"stone_color": WildView.tex(set_name + "_color", "drywall_color"),
					"stone_detail": WildView.tex(set_name + "_detail", "drywall_detail"), "soil_color": WildView.tex("soil_color", "yard_color"),
					"beds": 0.0 if kind == 2 else 1.0, "raw": 1.0 if kind == 3 else 0.0})
			_mats[kind * 10 + level] = m
	_shade = view.material("wild_leaf", shared, {"albedo_tex": WildView.tex("foliage"), "through": Vector3.ZERO, "wind": view._theme.wind})


func _load() -> void:
	var found := {}
	if ResourceLoader.exists(KIT):
		var kit := (load(KIT) as PackedScene).instantiate()
		for n: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
			found[String(n.name)] = n.mesh
		kit.free()
	for kind in 4:
		for v: int in KINDS[kind]:
			for level in 3 if kind == 0 else 2:
				var m: Mesh = found.get("%s_%d_%s" % [NAMES[kind], v, "abc"[level]])
				_meshes[kind * 100 + v * 10 + level] = m if m != null else _plain(kind, v, level)


## A stand-in when the kit has not been built.
static func _plain(kind: int, v: int, level: int) -> Mesh:
	var m: PrimitiveMesh
	match kind:
		0:
			var c := CylinderMesh.new()
			c.height = WildSeeds.TREE_H[v]
			c.top_radius = 0.1
			c.bottom_radius = c.height * 0.18
			c.radial_segments = 8
			c.rings = 1
			m = c
		2:
			var b := BoxMesh.new()
			b.size = Vector3(1.28, 0.86, 0.8)
			m = b
		_:
			var s := CylinderMesh.new()
			s.height = 1.45 if kind == 1 else 1.0
			s.bottom_radius = 0.92 if kind == 1 else 0.18
			s.top_radius = 0.5 if kind == 1 else 0.02
			s.radial_segments = 7
			s.rings = 1
			m = s
	var st := SurfaceTool.new()
	st.create_from(m, 0)
	var arr := st.commit_to_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var col := PackedColorArray()
	var uv2 := PackedVector2Array()
	for i in vs.size():
		vs[i].y += (m as Variant).height * 0.5 if kind != 2 else 0.43
		col.append(Color(1, 0, 0, 1))
		uv2.append(Vector2(0, -1))
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


func set_quality(q: int) -> void:
	_quality = q
	_stale = true
	for kind in 4:
		var r: Vector2 = [TREES, ROCKS, ROCKS, TEETH][kind][q]
		var far: float = WildView.CHUNKS[q]
		for level in 3 if kind == 0 else 2:
			var near0 := 0.0 if level == 0 else (r.x if level == 1 else r.y)
			var out1 := r.x if level == 0 else (r.y if level == 1 else far - 8.0)
			(_mats[kind * 10 + level] as ShaderMaterial).set_shader_parameter("fades", Vector2(near0, out1))


# ================================================================ what stands still

## The numbers of everything still in this list: 12 of its transform, then how burnt it is, its mesh, a tone of its own, whether it burns. Pure.
static func pack(list: Array[WildThing], tick := 1 << 30) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for t in list:
		if t.still() and not (t.kind == WildThing.K.TOOTH and tick - t.born < RISE):
			_write(out, t, t.xform())
	return out


static func _write(out: PackedFloat32Array, t: WildThing, x: Transform3D) -> void:
	var b := x.basis
	var o := x.origin
	out.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
		t.burnt, t.kind * 100 + t.variant * 10, fposmod(t.id * 0.6180339, 1.0), 1.0 if t.fire > 0.0 else 0.0])


func chunk_in(key: Vector2i, numbers: PackedFloat32Array) -> void:
	_packs[key] = numbers
	_stale = true


func chunk_dirty(key: Vector2i) -> void:
	_dirty[key] = true


## The events of a tick (WildView).
func handle(evs: Array[Dictionary]) -> void:
	for e in evs:
		if not e.has("thing"):
			continue
		var t: WildThing = e.thing
		match e.type:
			"thing_loose", "thing_rest", "thing_gone", "thing_out", "thing_lit":
				_dirty[t.chunk] = true
			"tooth":
				_rising.append(t)


func look(eye: Vector3, _dt: float) -> void:
	var tick := world.tick if world != null else 1 << 30
	for i in range(_rising.size() - 1, -1, -1):
		if tick - _rising[i].born >= RISE or _rising[i].state == WildThing.S.GONE:
			_dirty[_rising[i].chunk] = true
			_rising.remove_at(i)
	if world != null and world.wild != null and world.tick % 20 == 0:
		for t in world.wild.burning:            # leaves go while it burns
			_dirty[t.chunk] = true
	if not _dirty.is_empty():
		for k: Vector2i in _dirty:
			var c: WildMap.Chunk = _view.map.chunks.get(k)
			if c != null:
				_packs[k] = pack(c.things, tick)
		_dirty.clear()
		_stale = true
	if _job >= 0 and WorkerThreadPool.is_task_completed(_job):
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		_take()
	if _job < 0 and (_stale or _at.x == INF or _at.distance_to(eye) > MOVE):
		_begin(eye)
	_show_live(eye, tick)


func say(nm: String, v: Variant) -> void:
	for m: ShaderMaterial in _mats.values():
		m.set_shader_parameter(nm, v)
	_shade.set_shader_parameter(nm, v)
	for mi: MultiMeshInstance3D in _live.values():
		(mi.material_override as ShaderMaterial).set_shader_parameter(nm, v)


func settle(eye: Vector3) -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
	_begin(eye)
	WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	_take()


func _exit_tree() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


func _begin(eye: Vector3) -> void:
	_stale = false
	_at = eye
	var far: float = WildView.CHUNKS[_quality]
	var list: Array[PackedFloat32Array] = []
	for k: Vector2i in _packs:
		var d := Vector2(maxf(maxf(k.x * 32.0 - eye.x, eye.x - k.x * 32.0 - 32.0), 0.0), maxf(maxf(k.y * 32.0 - eye.z, eye.z - k.y * 32.0 - 32.0), 0.0)).length()
		if d < far:
			list.append(_packs[k])
		elif d > far + 200.0:
			_packs.erase(k)                     # the chunk stays in the map, its numbers are quickly made again
	_job = WorkerThreadPool.add_task(_deal.bind(list, eye, _quality), true, "open land: things")


## On a worker: every thing into the heap of its mesh and its eighth of the horizon.
func _deal(list: Array[PackedFloat32Array], eye: Vector3, q: int) -> void:
	var heaps := {}
	var reach := [TREES[q], ROCKS[q], ROCKS[q], TEETH[q]]
	var far: float = WildView.CHUNKS[q]
	var shade: Vector2 = SHADES[q]
	const M := FADE + MOVE + 1.0
	for p in list:
		for i in range(0, p.size(), STRIDE):
			var dx := p[i + 3] - eye.x
			var dz := p[i + 11] - eye.z
			var d := sqrt(dx * dx + dz * dz)
			if d > far:
				continue
			var mesh := int(p[i + 13])
			var kind := mesh / 100
			var r: Vector2 = reach[kind]
			if kind != 0:
				var big := maxf(0.6, absf(p[i + 5]) + absf(p[i + 1]))          # what is bigger is seen from farther away
				r *= big if kind == 1 else 1.0
			var one := p.slice(i, i + STRIDE)
			var sector := (1 if dx > 0.0 else 0) + (2 if dz > 0.0 else 0) + (4 if absf(dx) > absf(dz) else 0)
			if d < r.x + M:
				_heap(heaps, Vector2i(mesh, 0), one)
			if d > r.x - M and d < r.y + M:
				_heap(heaps, Vector2i(mesh + 1, sector), one)
			if kind == 0:
				if d > r.y - M:
					_heap(heaps, Vector2i(mesh + 2, sector), one)
				if d < shade.y:
					_heap(heaps, Vector2i(mesh + (1 if d < shade.x else 2), SHADE if d < 30.0 else SHADE + 1 + sector), one)
	var out := {}
	for k: Vector2i in heaps:
		var h: Array = heaps[k]
		out[k] = [h[0], AABB(h[1] - Vector3(16, 12, 16), h[2] - h[1] + Vector3(32, 44, 32))]
	_dealt = out


static func _heap(heaps: Dictionary, k: Vector2i, one: PackedFloat32Array) -> void:
	var at := Vector3(one[3], one[7], one[11])
	var h: Array = heaps.get(k, [])
	if h.is_empty():
		heaps[k] = [one.duplicate(), at, at]      # (packed arrays are shared: two heaps with the same first tree would grow as one)
		return
	var all: PackedFloat32Array = h[0]      # (`as` would make a copy)
	all.append_array(one)
	h[1] = (h[1] as Vector3).min(at)
	h[2] = (h[2] as Vector3).max(at)


func _take() -> void:
	_cost = 0
	for k: Vector2i in _nodes:
		if not _dealt.has(k):
			(_nodes[k] as MultiMeshInstance3D).visible = false
	for k: Vector2i in _dealt:
		var mi: MultiMeshInstance3D = _nodes.get(k)
		if mi == null:
			mi = _node(k.x, k.y >= SHADE)
			_nodes[k] = mi
		_fill(mi, _dealt[k][0])
		mi.custom_aabb = _dealt[k][1]
		mi.visible = true
	_dealt = {}


func _node(mesh: int, shade := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _meshes[mesh]
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _shade if shade else _mats[mesh / 100 * 10 + mesh % 10]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shade else (GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mesh < 100 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	add_child(mi)
	return mi


static func _fill(mi: MultiMeshInstance3D, numbers: PackedFloat32Array) -> void:
	var n := numbers.size() / STRIDE
	var mm := mi.multimesh
	if mm.instance_count < n or mm.instance_count > n * 3 + 64:
		mm.instance_count = (n / 32 + 1) * 32
	numbers.resize(mm.instance_count * STRIDE)
	mm.buffer = numbers
	mm.visible_instance_count = n


# ================================================================ what moves

func _show_live(eye: Vector3, tick: int) -> void:
	var heaps := {}
	if world != null and world.wild != null:
		var late := Engine.get_physics_interpolation_fraction() - 1.0
		for t in world.wild.moving:
			var x := t.xform()
			if t.state != WildThing.S.TIPS:
				x.origin += t.vel * late * Sim.DT
			_live_one(heaps, t, x, eye)
		for t in _rising:
			var k := clampf((tick - t.born + late) / float(RISE), 0.0, 1.0)
			k = 1.0 - pow(1.0 - k, 3.0)
			k += sin(k * PI) * 0.05          # a little too far, and back
			var x := t.xform()
			x.origin -= t.turn.y * t.h * 1.1 * (1.0 - k)
			_live_one(heaps, t, x, eye)
	for m: int in _live:
		if not heaps.has(m):
			(_live[m] as MultiMeshInstance3D).visible = false
	for m: int in heaps:
		var mi: MultiMeshInstance3D = _live.get(m)
		if mi == null:
			mi = _node(m)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mi.material_override = (_mats[m / 100 * 10 + m % 10] as ShaderMaterial).duplicate()
			(mi.material_override as ShaderMaterial).set_shader_parameter("fades", Vector2(0, 9000))
			_view.mats.append(mi.material_override)
			_live[m] = mi
		_fill(mi, heaps[m])
		mi.custom_aabb = AABB(eye - Vector3(400, 200, 400), Vector3(800, 400, 800))
		mi.visible = true


func _live_one(heaps: Dictionary, t: WildThing, x: Transform3D, eye: Vector3) -> void:
	var m := t.kind * 100 + t.variant * 10 + int(x.origin.distance_to(eye) > ([13.0, 30.0, 20.0, 70.0][t.kind] as float))
	if not heaps.has(m):
		heaps[m] = PackedFloat32Array()
	_write(heaps[m], t, x)
