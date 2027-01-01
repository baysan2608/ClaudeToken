class_name WildTiles
extends RefCounted
## The meshes of the open land: square tiles of N x N cells, 1 m a cell at level 0 and twice as wide at every level above. Every vertex knows where
## it would lie in the next coarser tile (UV.x, UV2), so that the shader slides it there before the tile is exchanged and nobody sees it happen.
## All of it is pure: tiles are made on worker threads from a snapshot of the chunks (WildView).

const N := 32
const LEVELS := 7
const G := N + 5                 # samples a row: two more on either side, for the normals
const C := 9                     # points a row at which the sun and the woods are asked for
const SUN_STEPS := [5.0, 11.0, 21.0, 37.0, 60.0, 95.0, 145.0, 215.0]      # m towards the sun

static var _index := PackedInt32Array()
static var _guard := Mutex.new()


## m from one side of a tile to the other.
static func span(level: int) -> int:
	return N << level


## Triangles of a tile, the skirt included. Cells are cut from 0,0 to 1,1 like WildMap.height.
static func indices() -> PackedInt32Array:
	_guard.lock()
	if _index.is_empty():
		var ix := PackedInt32Array()
		var w := N + 1
		for j in N:
			for i in N:
				var a := j * w + i
				ix.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
		for side in 4:
			for i in N:
				var a := _edge(side, i)
				var b := _edge(side, i + 1)
				var c := w * w + side * w + i
				ix.append_array([a, c, b, b, c, c + 1] if side == 0 or side == 3 else [a, b, c, b, c + 1, c])
		_index = ix
	_guard.unlock()
	return _index


static func _edge(side: int, i: int) -> int:
	var w := N + 1
	match side:
		0: return i                    # z = 0
		1: return N * w + i            # z = N
		2: return i * w                # x = 0
	return i * w + N                   # x = N


## known: Vector2i of a chunk -> [heights, tones] for those that are there (all of them within three levels, only the changed ones above).
## Gives {mesh, water (or null), lo, hi}.
static func build(map: WildMap, level: int, key: Vector2i, known: Dictionary, sun: Vector3, range_m: float, bare := false) -> Dictionary:
	var s := 1 << level
	var x0 := key.x * span(level)
	var z0 := key.y * span(level)
	var h := PackedFloat32Array()
	h.resize(G * G)
	var tones := PackedColorArray()
	var w := N + 1
	tones.resize(w * w + 4 * w)
	tones.fill(Color(0, 0, 0, 0))
	var last := Vector2i(1 << 30, 0)
	var cur: Variant = null
	var stained := false
	for j in G:
		var z := z0 + (j - 2) * s
		for i in G:
			var x := x0 + (i - 2) * s
			var k := Vector2i(x >> 5, z >> 5)
			if k != last:
				last = k
				cur = known.get(k)
			if cur == null:
				h[j * G + i] = map.land(x, z)
				continue
			var at := (z & 31) * 32 + (x & 31)
			h[j * G + i] = cur[0][at]
			if i >= 2 and j >= 2 and i <= N + 2 and j <= N + 2:
				var t: PackedByteArray = cur[1]
				at *= 4
				if t[at] or t[at + 1] or t[at + 2] or t[at + 3]:
					tones[(j - 2) * w + i - 2] = Color8(t[at], t[at + 1], t[at + 2], t[at + 3])
					stained = true
	var far := _far(map, h, s, x0, z0, sun)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var extra := PackedByteArray()
	v.resize(w * w + 4 * w)
	n.resize(v.size())
	uv.resize(v.size())
	uv2.resize(v.size())
	extra.resize(v.size() * 4)
	var lo := INF
	var hi := -INF
	var k2 := 0.5 / s
	for j in w:
		for i in w:
			var g := (j + 2) * G + i + 2
			var y := h[g]
			lo = minf(lo, y)
			hi = maxf(hi, y)
			var coarse := y
			if i & 1:
				coarse = (h[g - G - 1] + h[g + G + 1]) * 0.5 if j & 1 else (h[g - 1] + h[g + 1]) * 0.5
			elif j & 1:
				coarse = (h[g - G] + h[g + G]) * 0.5
			var at := j * w + i
			v[at] = Vector3(i * s, y, j * s)
			n[at] = Vector3((h[g - 1] - h[g + 1]) * k2, 1.0, (h[g - G] - h[g + G]) * k2).normalized()
			uv[at] = Vector2(coarse, range_m)
			uv2[at] = Vector2((h[g - 2] - h[g + 2]) * k2 * 0.5, (h[g - 2 * G] - h[g + 2 * G]) * k2 * 0.5)
			var cx := i * (C - 1) / float(N)
			var cz := j * (C - 1) / float(N)
			var ci := mini(int(cx), C - 2)
			var cj := mini(int(cz), C - 2)
			var a := far[cj * C + ci].lerp(far[cj * C + ci + 1], cx - ci)
			var f := a.lerp(far[(cj + 1) * C + ci].lerp(far[(cj + 1) * C + ci + 1], cx - ci), cz - cj)
			at *= 4
			extra[at] = int(f.x * 255.0)
			extra[at + 1] = int(f.y * 255.0)
			# hollows get less of the sky than ridges
			extra[at + 2] = clampi(int(200.0 - (h[g - 2] + h[g + 2] + h[g - 2 * G] + h[g + 2 * G] - 4.0 * y) * 42.0 / s), 60, 255)
	var skirt := 0.5 + 0.9 * s
	for side in 4:
		for i in w:
			var a := _edge(side, i)
			var at := w * w + side * w + i
			v[at] = v[a] - Vector3(0, skirt, 0)
			n[at] = n[a]
			uv[at] = uv[a] - Vector2(skirt, 0)
			uv2[at] = uv2[a]
			tones[at] = tones[a]
			for q in 4:
				extra[at * 4 + q] = extra[a * 4 + q]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = tones
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = extra
	arr[Mesh.ARRAY_INDEX] = indices()
	var land: Variant = [arr, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT]
	var water: Variant = [_water(h, s), 0] if lo < WildMap.LEVEL else null
	return {"mesh": land if bare else made(land), "water": water if bare else made(water), "lo": lo, "hi": hi, "stained": stained}


## [arrays, format flags] as a mesh. Workers do this too; only the engine's server without a picture (tests) cannot take meshes from several
## threads at once: there the main thread does it (`bare`).
static func made(of: Variant) -> ArrayMesh:
	if not of is Array:
		return of
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, of[0], [], {}, of[1])
	return m


## At C x C points: x how much of the sun comes over the hills, y how thick the woods are.
static func _far(map: WildMap, h: PackedFloat32Array, s: int, x0: int, z0: int, sun: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(C * C)
	var flat := Vector2(sun.x, sun.z)
	var climb := sun.y / flat.length()
	flat = flat.normalized()
	var gap := N / (C - 1)
	for j in C:
		for i in C:
			var x := float(x0 + i * gap * s)
			var z := float(z0 + j * gap * s)
			var y := h[(j * gap + 2) * G + i * gap + 2]
			var lit := 1.0
			for d: float in SUN_STEPS:
				if d < s * 1.5:
					continue
				var over := y + 0.6 + d * climb
				if over > 84.0:
					break
				lit = minf(lit, 1.0 - smoothstep(-0.06 * d - 0.3, 0.06 * d + 0.3, map.land(x + flat.x * d, z + flat.y * d) - over))
				if lit <= 0.0:
					break
			out[j * C + i] = Vector2(lit, map.woods(x, z) if y > 0.6 else 0.0)
	return out


## The water of a tile: its wet cells at LEVEL, UV.x how deep it is there.
static func _water(h: PackedFloat32Array, s: int) -> Array:
	var w := N + 1
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	v.resize(w * w)
	uv.resize(w * w)
	for j in w:
		for i in w:
			v[j * w + i] = Vector3(i * s, WildMap.LEVEL, j * s)
			uv[j * w + i] = Vector2(WildMap.LEVEL - h[(j + 2) * G + i + 2], 0.0)
	for j in N:
		for i in N:
			var a := j * w + i
			if maxf(maxf(uv[a].x, uv[a + 1].x), maxf(uv[a + w].x, uv[a + w + 1].x)) > -0.25:
				ix.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	return arr
