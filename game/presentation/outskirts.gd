class_name Outskirts
## What lies beyond the walls of a dressed court when one of them has sunk: the ground everything out there stands on, and which of the
## things out there are in the way of the lens. ArenaView draws both ("the sides of the court"); nothing here is seen while all four sides stand.
##
## GROUND is the height the buildings, trunks and piers of the court meshes (outside_<side>__*) have to reach down to: a foot that ends above
## it hangs in the air (run_camera_wall_tests.gd looks at every one). FAR out it has gone over into the painted backdrop (env_beyond).

const GROUND := -0.85              # m, give or take ROLL
const ROLL := 0.05
const FAR := 88.0                  # m from the middle of the court: the ground ends there, long after it has gone over into the backdrop
const FEET := -0.90                # what reaches down to here stands on it
const EDGE := 17.0                 # m from the middle: under the outer face of the walls
const RINGS: Array[float] = [EDGE, 18.3, 19.6, 21.0, 22.6, 24.4, 26.6, 29.4, 33.0, 38.0, 46.0, 60.0, FAR]
const INNER := 14                  # squares along a wall
const FOOT_SHADE := 2.4            # m round a foot in which the ground gets less light


## The ground as one mesh: a square with a hole where the court is. `feet`: points where something stands (feet_of). `mounds`: places where the
## ground is higher (x, height, z), for what does not reach down to it. Vertex colour as in the court meshes: r open sky, a tone.
static func ground(feet: Dictionary, mounds: Array) -> ArrayMesh:
	var lines: Array[float] = []
	for i in range(RINGS.size() - 1, 0, -1):
		lines.append(-RINGS[i])
	for i in INNER + 1:
		lines.append(lerpf(-EDGE, EDGE, float(i) / INNER))
	for i in range(1, RINGS.size()):
		lines.append(RINGS[i])
	var n := lines.size()
	var v := PackedVector3Array()
	var sky := PackedFloat32Array()
	for z in lines:
		for x in lines:
			v.append(Vector3(x, height(x, z, mounds), z))
			sky.append(1.0)
	for f: Vector2i in feet:      # half metres
		var at := Vector2(f) * 0.5
		for j in range(lines.bsearch(at.y - FOOT_SHADE), lines.bsearch(at.y + FOOT_SHADE)):
			for i in range(lines.bsearch(at.x - FOOT_SHADE), lines.bsearch(at.x + FOOT_SHADE)):
				var k := j * n + i
				sky[k] = minf(sky[k], lerpf(0.45, 1.0, smoothstep(0.3, FOOT_SHADE, Vector2(lines[i], lines[j]).distance_to(at))))
	var color := PackedColorArray()
	for k in v.size():
		color.append(Color(sky[k], 0.12, 0.0, 0.5 + 0.35 * sin(v[k].x * 1.7 + v[k].z * 0.9) * sin(v[k].z * 1.3)))
	var ix := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			if maxf(absf(lines[i] + lines[i + 1]), absf(lines[j] + lines[j + 1])) * 0.5 < EDGE:
				continue
			var a := j * n + i
			ix.append_array(PackedInt32Array([a, a + 1, a + n + 1, a, a + n + 1, a + n]))
	var normal := PackedVector3Array()
	normal.resize(v.size())
	normal.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = normal
	arr[Mesh.ARRAY_COLOR] = color
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func height(x: float, z: float, mounds: Array) -> float:
	var y := GROUND + ROLL * sin(x * 0.31 + 1.0) * cos(z * 0.27)
	for m: Vector3 in mounds:
		y = maxf(y, lerpf(m.y, GROUND - 0.2, smoothstep(1.8, 5.5, Vector2(x - m.x, z - m.z).length())))
	return y


## Adds to `feet` where a mesh reaches the ground, in half metres (Vector2i(x, z) -> true): its low corners, and its low edges every metre.
static func feet_of(mesh: Mesh, feet: Dictionary) -> void:
	if mesh.get_aabb().position.y > FEET:
		return
	var arr := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for t in range(0, ix.size(), 3):
		for e in 3:
			var a := v[ix[t + e]]
			if a.y > FEET:
				continue
			var b := v[ix[t + (e + 1) % 3]]
			if b.y > FEET:
				feet[Vector2i(roundi(a.x * 2.0), roundi(a.z * 2.0))] = true
				continue
			var steps := maxi(1, ceili(a.distance_to(b)))
			for s in steps:
				var p := a.lerp(b, float(s) / steps)
				feet[Vector2i(roundi(p.x * 2.0), roundi(p.z * 2.0))] = true


## One connected piece of a mesh.
class Piece:
	var box: AABB
	var hit := false            # reaches into the strip
	var tree := -1
	var out := false            # goes with the side


## Which triangles go when the lens has to have `strip` for itself: whole things only, a tree with its crown, a chimney with its cap. Returns for
## every mesh its indices, split in two: [what stays, what goes].
static func in_the_way(meshes: Array[Mesh], leaves: Array[bool], strip: AABB) -> Array:
	var arrs := []
	var pieces: Array = []          # by mesh: Array[Piece]
	var piece_of: Array = []        # by mesh: which piece a triangle belongs to
	var any := false
	for m in meshes.size():
		var arr := meshes[m].surface_get_arrays(0)
		arrs.append(arr)
		var of := PackedInt32Array()
		var made := _pieces(arr, strip, of)
		pieces.append(made)
		piece_of.append(of)
		for p: Piece in made:
			any = any or p.hit
	if any:
		_whole_things(pieces, leaves)
	var out := []
	for m in meshes.size():
		var ix: PackedInt32Array = arrs[m][Mesh.ARRAY_INDEX]
		var stay := PackedInt32Array()
		var go := PackedInt32Array()
		var of: PackedInt32Array = piece_of[m]
		for t in of.size():
			(go if (pieces[m][of[t]] as Piece).out else stay).append_array(ix.slice(t * 3, t * 3 + 3))
		out.append([stay, go])
	return out


static func _whole_things(pieces: Array, leaves: Array[bool]) -> void:
	# a trunk is thin and stands on the ground; what touches it, or touches that, is its branches
	var trees: Array[AABB] = []
	var felled: Array[bool] = []
	for m in pieces.size():
		if leaves[m]:
			continue
		for p: Piece in pieces[m]:
			if p.tree >= 0 or p.box.position.y > FEET or maxf(p.box.size.x, p.box.size.z) > 1.8 or p.box.size.y < 2.5:
				continue
			var id := trees.size()
			var limbs: Array[Piece] = [p]
			p.tree = id
			var k := 0
			while k < limbs.size():
				var near := limbs[k].box.grow(0.03)
				for q: Piece in pieces[m]:
					if q.tree < 0 and q.box.position.y > 0.5 and q.box.size.length() < 4.5 and near.intersects(q.box):
						q.tree = id
						limbs.append(q)
				k += 1
			var all := p.box
			var cut := false
			for q in limbs:
				all = all.merge(q.box)
				cut = cut or q.hit
			trees.append(all)
			felled.append(cut)
	for m in pieces.size():
		if not leaves[m]:
			continue
		for p: Piece in pieces[m]:
			var c := p.box.get_center()
			var best := 2.5      # further from every tree: ivy on a wall, each leaf for itself
			for i in trees.size():
				var b := trees[i]
				var away := Vector3(c.x - clampf(c.x, b.position.x, b.end.x), 0.0, c.z - clampf(c.z, b.position.z, b.end.z)).length() \
					+ 0.05 * Vector2(c.x - b.get_center().x, c.z - b.get_center().z).length()
				if away < best:
					best = away
					p.tree = i
			if p.tree >= 0 and p.hit:
				felled[p.tree] = true
	var gone: Array[AABB] = []
	for m in pieces.size():
		for p: Piece in pieces[m]:
			p.out = p.hit if p.tree < 0 else felled[p.tree]
			if p.out and p.tree < 0 and not leaves[m]:
				gone.append(p.box.grow(0.4))
	for m in pieces.size():
		for p: Piece in pieces[m]:
			if not p.out and p.tree < 0 and not leaves[m]:
				p.out = gone.any(func(b: AABB) -> bool: return b.encloses(p.box))      # a chimney's cap, a kiln's bands


## The connected pieces of a mesh; corners at the same place count as one. `of` gets the number of the piece of every triangle.
static func _pieces(arr: Array, strip: AABB, of: PackedInt32Array) -> Array[Piece]:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var up := PackedInt32Array()
	up.resize(v.size())
	var first := {}
	for i in v.size():
		var key := Vector3i(v[i] * 500.0)
		up[i] = first.get(key, i)
		if up[i] == i:
			first[key] = i
	for t in range(0, ix.size(), 3):
		var a := _top(up, ix[t])
		for e in [1, 2]:
			var b := _top(up, ix[t + e])
			if b < a:
				up[a] = b
				a = b
			else:
				up[b] = a
	var made: Array[Piece] = []
	var at := {}
	for t in range(0, ix.size(), 3):
		var r := _top(up, ix[t])
		var box := AABB(v[ix[t]], Vector3.ZERO).expand(v[ix[t + 1]]).expand(v[ix[t + 2]])
		if not at.has(r):
			at[r] = made.size()
			made.append(Piece.new())
			made[-1].box = box
		var p := made[at[r]]
		p.box = p.box.merge(box)
		of.append(at[r])
		if not p.hit and strip.intersects(box):
			p.hit = _reaches(v[ix[t]], v[ix[t + 1]], v[ix[t + 2]], strip)
	return made


static func _top(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i


## Does a triangle reach into the box? By its edges, every eighth of them.
static func _reaches(a: Vector3, b: Vector3, c: Vector3, box: AABB) -> bool:
	for k in 8:
		var s := k / 8.0
		if box.has_point(a.lerp(b, s)) or box.has_point(b.lerp(c, s)) or box.has_point(c.lerp(a, s)):
			return true
	return false
