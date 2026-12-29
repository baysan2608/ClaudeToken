class_name VfxMesh
extends RefCounted
## Meshes shared by the VFX layer. Sculpted shapes (rocks, wall, chips, ice) come from mesh/vfx_shapes.glb, baked by
## vfx/bake/bake_rocks.py; simple parametric carriers (stream tube, lava grid, shield dome ...) are built here once and
## deformed in their vertex shaders. Nothing in this file runs per frame.

const SHAPES_PATH: String = "res://presentation/vfx/mesh/vfx_shapes.glb"
const ROCK_VARIANTS: int = 4

static var _shapes: Dictionary = {}
static var _built: Dictionary = {}
static var _hulls: Dictionary = {}
static var _pieces: Dictionary = {}
static var _told: Dictionary = {}          # what the bake wrote beside a mesh that comes in pieces


## A sculpted mesh by name: rock_0..3, wall_0, chip_0, ice_spear, ice_chunk, and wall_pieces, rock_pieces, ice_piece.
static func shape(shape_name: String) -> Mesh:
	if _shapes.is_empty():
		var scene: Node = (load(SHAPES_PATH) as PackedScene).instantiate()
		for n in scene.find_children("*", "MeshInstance3D", true, false):
			_shapes[String(n.name)] = (n as MeshInstance3D).mesh
			if n.has_meta("extras"):
				_told[String(n.name)] = n.get_meta("extras")
		_shapes["wall_0"] = _weld_colors(_shapes["wall_0"])
		scene.free()
	return _shapes.get(shape_name)


## The directions in which a piece is asked for a corner to stand on.
const CORNERS: Array[Vector3] = [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1),
	Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(-1, 1, 1), Vector3(1, 1, 1)]


## A shape that comes in pieces (wall_pieces, rock_pieces, ice_piece; bake/break_shapes.py), in the units of the shape:
##   mesh, count
##   centre   PackedVector3Array: the centre of mass of every piece; half: half its size, corners: eight per piece, from its centre
##   late     PackedFloat32Array: how late its slab of the wall rises
##   rest     Array[PackedVector3Array]: the ways that point down when a piece lies on a face it does not tip from, the steadiest first
##   hull     Array[PackedVector3Array]: all corners that can touch a floor, from its centre
static func pieces(shape_name: String) -> Dictionary:
	if _pieces.has(shape_name):
		return _pieces[shape_name]
	var mesh: Mesh = shape(shape_name)
	var told: Dictionary = _told[shape_name]
	var arr: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var of: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var boxes: Array[AABB] = []
	var late := PackedFloat32Array()
	for i in v.size():
		var k: int = roundi(of[i].x)
		if k >= boxes.size():
			boxes.resize(k + 1)
			late.resize(k + 1)
		boxes[k] = AABB(v[i], Vector3.ZERO) if boxes[k] == AABB() else boxes[k].expand(v[i])
		late[k] = col[i].r
	var centre: PackedVector3Array = _vectors(told.at)
	var half := PackedVector3Array()
	for b in boxes:
		half.append(b.size * 0.5)
	var corners := PackedVector3Array()
	corners.resize(boxes.size() * 8)
	var far := PackedFloat32Array()
	far.resize(corners.size())
	far.fill(-INF)
	for i in v.size():
		var k: int = roundi(of[i].x)
		var p: Vector3 = v[i] - centre[k]
		for c in 8:
			var d: float = (p / half[k]).dot(CORNERS[c])
			if d > far[k * 8 + c]:
				far[k * 8 + c] = d
				corners[k * 8 + c] = p
	# The stored colours, normals and maps are kept, the coarser levels are not: pieces are moved one by one, and few vertices are left out.
	var plain := ArrayMesh.new()
	plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var out: Dictionary = {"mesh": plain, "count": boxes.size(), "centre": centre, "half": half, "corners": corners, "late": late,
		"rest": _dealt(told.rest, told.rests), "hull": _dealt(told.hull, told.hulls)}
	_pieces[shape_name] = out
	return out


static func _vectors(flat: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, flat.size(), 3):
		out.append(Vector3(flat[i], flat[i + 1], flat[i + 2]))
	return out


static func _dealt(flat: Array, counts: Array) -> Array[PackedVector3Array]:
	var all: PackedVector3Array = _vectors(flat)
	var out: Array[PackedVector3Array] = []
	var from: int = 0
	for n: float in counts:
		out.append(all.slice(from, from + int(n)))
		from += int(n)
	return out


## Per-corner baked colours drive vertex offsets on the guard wall: corners that share a position must agree or the
## surface tears open along UV seams while it rises.
static func _weld_colors(m: Mesh) -> Mesh:
	var arr: Array = m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	if c.size() != v.size():
		return m
	var first: Dictionary = {}
	for i in v.size():
		var key := Vector3i((v[i] * 2048.0).round())
		if first.has(key):
			c[i] = c[first[key]]
		else:
			first[key] = i
	arr[Mesh.ARRAY_COLOR] = c
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## Rock for a seed (mean radius 1, ~420 triangles, baked maps in tex/rock_atlas.png).
static func rock_mesh(seed_value: int) -> Mesh:
	return shape("rock_%d" % rock_variant(seed_value))


static func rock_variant(seed_value: int) -> int:
	return absi(hash(seed_value)) % ROCK_VARIANTS


## A pose counts as rest only if the stone really stands in it: the face on the floor spans at least REST_FACE mean radii every way and
## tipping it by 20 degrees any way lifts its centre by at least REST_RISE of its height.
const REST_FACE: float = 0.8
const REST_RISE: float = 0.08
const REST_MAX: int = 3


## Support data of a rock variant: "pts" = the few extreme points that can touch a floor, "rest" = up to REST_MAX directions (object
## space) that point down when the rock lies on one of its strong faces, steadiest first. Worked out once per sculpt.
static func rock_hull(variant: int) -> Dictionary:
	if _hulls.has(variant):
		return _hulls[variant]
	var corners: Dictionary = {}          # seams and flat faces repeat every corner about six times
	for v in (shape("rock_%d" % variant).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		corners[v] = true
	var verts := PackedVector3Array(corners.keys())
	var dirs: Array[Vector3] = []
	var n: int = 220
	for i in n:       # Fibonacci sphere
		var y: float = 1.0 - 2.0 * (i + 0.5) / n
		var a: float = i * 2.399963
		var r: float = sqrt(maxf(1.0 - y * y, 0.0))
		dirs.append(Vector3(cos(a) * r, y, sin(a) * r))
	var uniq: Dictionary = {}
	var height := PackedFloat32Array()
	for d in dirs:
		var best: float = -INF
		var bp := Vector3.ZERO
		for v in verts:
			var h: float = v.dot(d)
			if h > best:
				best = h
				bp = v
		uniq[bp.snapped(Vector3.ONE * 0.02)] = bp
		height.append(best)
	var pts := PackedVector3Array(uniq.values())
	var found: Array[Dictionary] = []
	for i in n:
		var is_min: bool = true
		for j in n:
			if j != i and height[j] < height[i] and dirs[i].dot(dirs[j]) > 0.96:
				is_min = false
				break
		if not is_min:
			continue
		var d: Vector3 = _roll_down(verts, dirs[i])
		var known: bool = false
		for f in found:
			known = known or (f.dir as Vector3).dot(d) > 0.985
		if known:
			continue
		var pose: Dictionary = rest_quality(verts, d)
		if pose.face >= REST_FACE and pose.rise >= REST_RISE:
			found.append(pose)
	# the pose with the lowest centre on the broadest foot first: that is where a heavy stone ends up, without an undercut that looks tipsy
	found.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return tipsy(p) < tipsy(q))
	var rest := PackedVector3Array()
	for f in found.slice(0, REST_MAX):
		rest.append(f.dir)
	if rest.is_empty():
		rest.append(_roll_down(verts, Vector3.DOWN))
	var out: Dictionary = {"pts": pts, "rest": rest}
	_hulls[variant] = out
	return out


## Let a pose roll the last degrees downhill until its centre is as low as it gets nearby (the direction of the face itself).
static func _roll_down(verts: PackedVector3Array, d: Vector3) -> Vector3:
	var h: float = _height(verts, d)
	var step: float = 0.12
	while step > 0.004:
		var better: bool = false
		var t: Vector3 = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var u: Vector3 = d.cross(t)
		for k in 8:
			var c: Vector3 = (d + (t * cos(k * PI / 4.0) + u * sin(k * PI / 4.0)) * step).normalized()
			var hc: float = _height(verts, c)
			if hc < h - 1e-6:
				h = hc
				d = c
				better = true
				break
		if not better:
			step *= 0.5
	return d


static func _height(verts: PackedVector3Array, d: Vector3) -> float:
	var best: float = -INF
	for v in verts:
		best = maxf(best, v.dot(d))
	return best


## Rank of a pose from rest_quality(): the lower, the steadier it looks.
static func tipsy(pose: Dictionary) -> float:
	return pose.height - 0.45 * pose.face


## How well a rock stands with `d` pointing down: {dir, height, face: smallest width of the contact face, rise: least relative lift of the
## centre when tipped by 20 degrees}, in mean radii.
static func rest_quality(verts: PackedVector3Array, d: Vector3) -> Dictionary:
	var h: float = _height(verts, d)
	var t: Vector3 = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var u: Vector3 = d.cross(t)
	var rise: float = INF
	var face: float = INF
	for k in 12:
		var a: float = k * TAU / 12.0
		var side: Vector3 = t * cos(a) + u * sin(a)
		rise = minf(rise, _height(verts, d * cos(deg_to_rad(20.0)) + side * sin(deg_to_rad(20.0))) / h - 1.0)
		if k < 6:
			var lo: float = INF
			var hi: float = -INF
			for v in verts:
				if v.dot(d) > h * 0.98:
					lo = minf(lo, v.dot(side))
					hi = maxf(hi, v.dot(side))
			face = minf(face, hi - lo)
	return {"dir": d, "height": h, "face": face, "rise": rise}


## Distance from the centre to the lowest point when `down` (object space; times the stone's proportions if it is stretched) points at
## the floor.
static func support(variant: int, down: Vector3) -> float:
	var best: float = 0.0
	for p in (rock_hull(variant).pts as PackedVector3Array):
		best = maxf(best, p.dot(down))
	return best


static func _commit(key: String, verts: PackedVector3Array, idx: PackedInt32Array, uv: PackedVector2Array,
		norms: PackedVector3Array = PackedVector3Array(), cols: PackedColorArray = PackedColorArray()) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	if not norms.is_empty():
		arrays[Mesh.ARRAY_NORMAL] = norms
	if not cols.is_empty():
		arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_built[key] = mesh
	return mesh


## Parametric grid: UV = (0..1 along, 0..1 across), vertices at the origin (placed by the vertex shader).
static func grid(key: String, along: int, across: int) -> ArrayMesh:
	if _built.has(key):
		return _built[key]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in along + 1:
		for k in across + 1:
			verts.append(Vector3(float(k) / across, 0.0, float(i) / along))
			norms.append(Vector3.UP)
			uv.append(Vector2(float(i) / along, float(k) / across))
	for i in along:
		for k in across:
			var a: int = i * (across + 1) + k
			var b: int = a + across + 1
			idx.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
	return _commit(key, verts, idx, uv, norms)


## Stream tube for water_tube.gdshader: 44 x 12 segments (1056 triangles).
static func tube() -> ArrayMesh:
	return grid("tube", 44, 12)


## Closed tube of burning gas for fire_jet.gdshader: 26 x 18 segments (936 triangles).
static func fire_tube() -> ArrayMesh:
	return grid("fire", 26, 18)


## Lava sheet for lava_flow.gdshader: 60 x 18 quads (2160 triangles).
static func lava_grid() -> ArrayMesh:
	return grid("lava", 60, 18)


## Curved guard sheet, unit radius, bulging toward -Z; UV = (-1..1, -1..1). ~420 triangles.
static func dome() -> ArrayMesh:
	if _built.has("dome"):
		return _built["dome"]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var rings: int = 9
	var sides: int = 28
	for r in rings + 1:
		var rr: float = pow(float(r) / rings, 0.85) * 1.12
		for k in sides:
			var a: float = float(k) / sides * TAU
			var p := Vector2(cos(a), sin(a)) * rr
			var v := Vector3(p.x, p.y, 0.42 * (rr * rr) - 0.42)
			verts.append(v)
			norms.append(Vector3(p.x * 0.84, p.y * 0.84, -1.0).normalized())
			uv.append(p)
	for r in rings:
		for k in sides:
			var a: int = r * sides + k
			var b: int = r * sides + (k + 1) % sides
			idx.append_array(PackedInt32Array([a, b, a + sides, b, b + sides, a + sides]))
	return _commit("dome", verts, idx, uv, norms)


static func sphere() -> Mesh:
	if not _built.has("sphere"):
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = 32
		s.rings = 16
		_built["sphere"] = s
	return _built["sphere"]


## Splash crown wall: UV = (angle 0..1, height 0..1). 40 x 6 quads.
static func crown() -> ArrayMesh:
	return grid("crown", 40, 6)


## Filaments (5 lanes x 22 segments) and ember quads (34) for heat_draw.gdshader.
static func heat_lanes() -> ArrayMesh:
	if _built.has("heat"):
		return _built["heat"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4411
	var verts := PackedVector3Array()
	var uv := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for l in 5:
		var c := Color((l + rng.randf() * 0.6) / 5.0, rng.randf(), 0.0, rng.randf())
		var base: int = verts.size()
		for i in 23:
			for s in 2:
				verts.append(Vector3.ZERO)
				uv.append(Vector2(i / 22.0, s))
				cols.append(c)
		for i in 22:
			var q: int = base + i * 2
			idx.append_array(PackedInt32Array([q, q + 1, q + 2, q + 1, q + 3, q + 2]))
	for e in 34:
		var c := Color(rng.randf(), rng.randf(), 1.0, rng.randf())
		_quad(verts, uv, cols, idx, c)
	return _commit("heat", verts, idx, uv, PackedVector3Array(), cols)


## Wind ribbons for air_streak.gdshader: `count` bent strips of 14 segments (30 vertices each, the shader counts them).
## COLOR = lane (evenly spread) and per-ribbon randoms.
static func wind_ribbons(count: int = 16) -> ArrayMesh:
	var key: String = "wind%d" % count
	if _built.has(key):
		return _built[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var verts := PackedVector3Array()
	var uv := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for r in count:
		var c := Color((r + 0.35 * rng.randf()) / count, rng.randf(), rng.randf(), rng.randf())
		var base: int = verts.size()
		for i in 15:
			for s in 2:
				verts.append(Vector3.ZERO)
				uv.append(Vector2(s, i / 14.0))
				cols.append(c)
		for i in 14:
			var q: int = base + i * 2
			idx.append_array(PackedInt32Array([q, q + 1, q + 2, q + 1, q + 3, q + 2]))
	return _commit(key, verts, idx, uv, PackedVector3Array(), cols)


static func _quad(verts: PackedVector3Array, uv: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array, c: Color) -> void:
	var b: int = verts.size()
	for k in 4:
		verts.append(Vector3.ZERO)
		uv.append(Vector2(k % 2, k / 2))
		cols.append(c)
	idx.append_array(PackedInt32Array([b, b + 1, b + 2, b + 1, b + 3, b + 2]))


## Open cone surface for the air push: apex at y = 0, unit end radius at y = 1, 28 sides x 10 rings.
static func cone_mesh() -> ArrayMesh:
	if _built.has("cone"):
		return _built["cone"]
	var sides: int = 28
	var rings: int = 10
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for r in rings:
		var y: float = float(r) / float(rings - 1)
		var rad: float = 0.06 + 0.94 * y
		for k in sides + 1:
			var a: float = float(k) / float(sides) * TAU
			verts.append(Vector3(cos(a) * rad, y, sin(a) * rad))
			norms.append(Vector3(cos(a), -0.3, sin(a)).normalized())
			uvs.append(Vector2(float(k) / float(sides), y))
	for r in rings - 1:
		for k in sides:
			var a: int = r * (sides + 1) + k
			var b: int = a + sides + 1
			idx.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	return _commit("cone", verts, idx, uvs, norms)
