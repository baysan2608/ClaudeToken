extends SceneTree
## The engine's side of tools/blender_env/ruins.py, which calls it twice (do not run it by hand):
##   -s res://presentation/vfx/bake/ruin_pack.gd -- dump <dir>            the triangles that ArenaView cuts out of every court mesh for its free-standing cover, what of it can
##                                                                        break, and the ground round it: <dir>/<court>.json and .bin
##   -s res://presentation/vfx/bake/ruin_pack.gd -- pack <dir> <court>    <dir>/<court>_ruin.json and .bin -> res://assets/environment/ruins_<court>.res
## .bin: little-endian arrays one behind the other, as the .json says.


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() >= 2 and a[0] == "dump":
		for id in ["lab", "cistern", "kiln"]:
			_dump(id, a[1])
	elif a.size() >= 3 and a[0] == "pack":
		_pack(a[2], a[1])
	quit()


func _dump(id: String, dir: String) -> void:
	var arena := ArenaMap.make(id)
	var boxes: Array[AABB] = []
	for s in arena.solids:
		if CameraRig.is_low_cover(s) and float(s.max.y) > ArenaView.FADE_FROM:
			boxes.append(AABB(s.min, s.max - s.min))
	var out := FileAccess.open(dir.path_join(id + ".bin"), FileAccess.WRITE)
	var court: Node = (load("res://assets/environment/court_%s.glb" % id) as PackedScene).instantiate()
	var said := {"court": id, "surfaces": [], "cover": [], "solids": [], "signature": ArenaView.arena_signature(arena)}
	for mi: Node in court.get_children():
		var part := String(mi.name).split("__")
		if not mi is MeshInstance3D or part.size() < 2 or part[0] != "court" or part[1] == "paving" or not (ArenaView.SURFACES.has(part[1]) or part[1] == "shadow"):
			continue
		var mesh := (mi as MeshInstance3D).mesh as ArrayMesh
		var cut := ArenaView._cut(mesh, boxes)
		if cut.is_empty():
			continue
		var m := mesh if cut[1] == null else cut[1] as ArrayMesh
		var arr := m.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		said.surfaces.append({"name": part[1], "vertices": v.size(), "indices": ix.size()})
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var col: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var nor: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		uv.resize(v.size())
		nor.resize(v.size())
		if col.size() != v.size():
			col.resize(v.size())
			col.fill(Color.WHITE)
		out.store_buffer(v.to_byte_array())
		out.store_buffer(nor.to_byte_array())
		out.store_buffer(uv.to_byte_array())
		out.store_buffer(col.to_byte_array())
		out.store_buffer(ix.to_byte_array())
	for i in arena.solids.size():
		var s := arena.solids[i]
		said.solids.append({"name": s.name, "min": _three(s.min), "max": _three(s.max)})
	for i in arena.cover:
		var s := arena.solids[i]
		# where the simulation puts the two stones that fall out of it, for each of the four ways it can go down
		var stones := []
		for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var w := CombatWorld.new(1)
			w.arena = arena
			var two := []
			for b in Cover._stones(w, s.min, s.max, way):
				two.append(_three(w.get_body(b).pos))
			stones.append(two)
		said.cover.append({"solid": i, "name": s.name, "kind": s.kind, "min": _three(s.min), "max": _three(s.max), "stones": stones})
	said["pool"] = [arena.pool_min.x, arena.pool_min.y, arena.pool_max.x, arena.pool_max.y, arena.pool_floor]
	said["dry"] = arena.dry.map(func(r: Rect2) -> Array: return [r.position.x, r.position.y, r.size.x, r.size.y])
	said["stump"] = ArenaMap.STUMP
	var j := FileAccess.open(dir.path_join(id + ".json"), FileAccess.WRITE)
	j.store_string(JSON.stringify(said))
	court.free()


static func _three(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


const ROW := 20                  # floats a corner: place 3, normal 3, uv 2, colour 4, broken face, dust, open 3, part, place in the picture of the cracks 2


func _pack(id: String, dir: String) -> void:
	var said: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(id + "_ruin.json")))
	var bin := FileAccess.open(dir.path_join(id + "_ruin.bin"), FileAccess.READ)
	var out := ArrayMesh.new()
	var rows := {}
	for s: Dictionary in said.surfaces:
		var v := bin.get_buffer(int(s.vertices) * ROW * 4).to_float32_array()
		var ix := bin.get_buffer(int(s.indices) * 4).to_int32_array()
		rows[s.name] = [v, ix]
		_surface(out, String(s.name), v, ix)
	var sv := bin.get_buffer(int(said.shadow.vertices) * 4 * 4).to_float32_array()
	var si := bin.get_buffer(int(said.shadow.indices) * 4).to_int32_array()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var p := PackedVector3Array()
	var part := PackedByteArray()
	part.resize(sv.size() * 2)
	for i in sv.size() / 4:
		p.append(Vector3(sv[i * 4], sv[i * 4 + 1], sv[i * 4 + 2]))
		part.encode_half(i * 8 + 6, sv[i * 4 + 3])
	arr[Mesh.ARRAY_VERTEX] = p
	arr[Mesh.ARRAY_CUSTOM0] = part
	arr[Mesh.ARRAY_INDEX] = si
	var shade := ArrayMesh.new()
	shade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	out.set_meta("shadow", shade)
	var deep := _lowest(rows, int(said.slots))
	var covers := []
	for c: Dictionary in said.covers:
		var chips := int(c.chips)
		var falls := int(c.falls)
		var one := {"solid": int(c.solid), "slot": int(c.slot), "falls": falls, "chips": chips, "at": _threes(c.at), "volume": PackedFloat32Array(c.volume),
			"chip_path": _path(bin.get_buffer(chips * int(said.chip_frames) * 14)), "paths": [], "stones": [], "lands": [], "low": [], "box": _boxes(deep, int(c.slot), falls, _threes(c.at))}
		for w in 4:
			var raw := bin.get_buffer(falls * int(said.frames) * 14)
			(one.paths as Array).append(_path(raw))
			(one.low as Array).append(_low(raw, falls, int(said.frames), int(c.slot), deep, one.at))
			(one.lands as Array).append(_lands(raw, falls, int(said.frames), one.volume))
		var of := {}
		for w in 4:
			(one.stones as Array).append(PackedInt32Array(c.stones[w]))
			for k in 2:
				of[int(c.stones[w][k])] = true
		one["stone_mesh"] = {}
		for k: int in of:
			one.stone_mesh[k] = _stone(id, rows, int(c.slot) + k, (one.at as PackedVector3Array)[k])
			one.stone_mesh[k]["rest"] = _threes(c.lies[str(k)])
		covers.append(one)
	out.set_meta("ruin", {"signature": said.signature, "of": FileAccess.get_md5(ArenaView.ENV_DIR + "court_%s.glb" % id), "slots": int(said.slots), "fps": int(said.fps), "frames": int(said.frames), "chip_frames": int(said.chip_frames),
		"breath": float(said.breath), "lean": float(said.lean), "covers": covers})
	if said.has("cracks"):
		out.set_meta("cracks", FileAccess.get_file_as_bytes(dir.path_join(said.cracks)))
	var to := "res://assets/environment/ruins_%s.res" % id
	var err := ResourceSaver.save(out, to, ResourceSaver.FLAG_COMPRESS)
	assert(err == OK)
	print("ruins_%s.res  %d kB, %d parts" % [id, FileAccess.get_file_as_bytes(to).size() / 1024, int(said.slots) - 1])


## Poses as RuinField wants them: [places, turns], each a row of RGBA16 texels that the engine turns into vectors in one go (RuinField.poses).
static func _path(raw: PackedByteArray) -> Array:
	var n := raw.size() / 14
	var place := PackedByteArray()
	var turn := PackedByteArray()
	place.resize(n * 8)
	turn.resize(n * 8)
	for i in n:
		for k in 3:
			place.encode_u16(i * 8 + k * 2, raw.decode_s16(i * 14 + k * 2) + 32768)
		for k in 4:      # there w comes first
			turn.encode_u16(i * 8 + k * 2, raw.decode_s16(i * 14 + 6 + ((k + 1) % 4) * 2) + 32768)
	return [place, turn]


## [frame, part, speed (m/s) x 10] of each part that comes down hard on something for the first time, in the order of time.
static func _lands(raw: PackedByteArray, parts: int, frames: int, volume: PackedFloat32Array) -> PackedInt32Array:
	var all: Array[Vector3i] = []
	for p in parts:
		var fast := 0.0
		for f in range(1, frames):
			var y := raw.decode_s16((p * frames + f) * 14 + 2)
			if y < -2000:
				break
			var v := (raw.decode_s16((p * frames + f - 1) * 14 + 2) - y) * 0.06
			if fast > 1.4 and v < fast * 0.55:
				if volume[p + 1] > 0.02:
					all.append(Vector3i(f, p, int(fast * 10.0)))
				break
			fast = maxf(fast, v)
	all.sort()
	var out := PackedInt32Array()
	for l in all:
		out.append_array([l.x, l.y, l.z])
	return out


## The corners of every part, cracks open.
static func _lowest(rows: Dictionary, slots: int) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	out.resize(slots)
	for nm: String in rows:
		var v: PackedFloat32Array = rows[nm][0]
		for o in range(0, v.size(), ROW):
			out[int(round(v[o + 17]))].append(Vector3(v[o] + v[o + 14], v[o + 1] + v[o + 15], v[o + 2] + v[o + 16]))
	return out


## The box round each part as it stood, from its middle: [centre, half its size] in a row, the stump first.
static func _boxes(corners: Array[PackedVector3Array], slot: int, parts: int, at: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in parts + 1:
		var box := AABB(corners[slot + p][0] - at[p], Vector3.ZERO)
		for v in corners[slot + p]:
			box = box.expand(v - at[p])
		out.append(box.get_center())
		out.append(box.size * 0.5)
	return out


## How far below its middle each part reaches as it lies at the end.
static func _low(raw: PackedByteArray, parts: int, frames: int, slot: int, corners: Array[PackedVector3Array], at: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p in parts:
		var o := ((p + 1) * frames - 1) * 14 + 6
		var q := Quaternion(raw.decode_s16(o + 2), raw.decode_s16(o + 4), raw.decode_s16(o + 6), raw.decode_s16(o)).normalized()
		var least := 0.0
		for v in corners[slot + p + 1]:
			least = minf(least, (q * (v - at[p + 1])).y)
		out.append(-least)
	return out


static func _threes(a: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for q: Array in a:
		out.append(Vector3(q[0], q[1], q[2]))
	return out


static func _surface(out: ArrayMesh, nm: String, v: PackedFloat32Array, ix: PackedInt32Array) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var n := v.size() / ROW
	var p := PackedVector3Array()
	var nor := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var open := PackedByteArray()
	open.resize(n * 8)
	var map := PackedByteArray()
	map.resize(n * 4)
	for i in n:
		var o := i * ROW
		p.append(Vector3(v[o], v[o + 1], v[o + 2]))
		nor.append(Vector3(v[o + 3], v[o + 4], v[o + 5]))
		uv.append(Vector2(v[o + 6], v[o + 7]))
		col.append(Color(v[o + 8], v[o + 9], v[o + 10], v[o + 11]))
		uv2.append(Vector2(v[o + 12], v[o + 13]))
		for k in 4:
			open.encode_half(i * 8 + k * 2, v[o + 14 + k])
		for k in 2:
			map.encode_half(i * 4 + k * 2, v[o + 18 + k])
	arr[Mesh.ARRAY_VERTEX] = p
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_CUSTOM0] = open
	arr[Mesh.ARRAY_CUSTOM1] = map
	arr[Mesh.ARRAY_INDEX] = ix
	arr[Mesh.ARRAY_TANGENT] = _tangents(p, nor, uv, ix)
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
		(Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RG_HALF << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	out.surface_set_name(out.get_surface_count() - 1, nm)


static func _tangents(p: PackedVector3Array, nor: PackedVector3Array, uv: PackedVector2Array, ix: PackedInt32Array) -> PackedFloat32Array:
	var plain := []
	plain.resize(Mesh.ARRAY_MAX)
	plain[Mesh.ARRAY_VERTEX] = p
	plain[Mesh.ARRAY_NORMAL] = nor
	plain[Mesh.ARRAY_TEX_UV] = uv
	plain[Mesh.ARRAY_INDEX] = ix
	var st := SurfaceTool.new()
	st.create_from_arrays(plain)
	st.generate_tangents()
	var got := st.commit_to_arrays()
	assert((got[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == p.size())
	return got[Mesh.ARRAY_TANGENT]


## The mean colour of a surface of a court as its shader has it, linear; of a broken face of it.
static func _albedo(id: String, nm: String, broken: bool) -> Vector3:
	var look: Dictionary = ArenaView.LOOKS.get("court_" + id, {})
	var s: Array = ArenaView.SURFACES.get(nm, ArenaView.SURFACES["dressed"])
	var tint: Color = (s[3] as Dictionary).get("tint", Color.WHITE)
	tint = (look.get("@" + nm, {}) as Dictionary).get("tint", tint)
	var im := Image.load_from_file(ProjectSettings.globalize_path(ArenaView.TEX_DIR + "%s_color.png" % s[1]))
	assert(im != null)
	im.resize(64, 64, Image.INTERPOLATE_LANCZOS)
	var sum := Vector3.ZERO
	for y in 64:
		for x in 64:
			var c := im.get_pixel(x, y).srgb_to_linear()
			sum += Vector3(c.r, c.g, c.b)
	tint = tint.srgb_to_linear()
	sum *= Vector3(tint.r, tint.g, tint.b) / 4096.0
	if broken:      # as ruin_skin has it
		sum = sum.lerp(Vector3.ONE * sum.dot(Vector3(0.30, 0.50, 0.20)), 0.35) * (RuinField.FRESH.get(nm, Vector3.ONE * 1.4) as Vector3)
	return sum


## Part `slot` by itself, round its centre of mass and upright as it stood, with the ways it can lie: what the simulation's stone looks like from then on.
## It has one tint and a picture of 2 x 2 texels for the tones of its materials (RuinStone.skin): how bright each is against the brightest.
static func _stone(id: String, rows: Dictionary, slot: int, centre: Vector3) -> Dictionary:
	var p := PackedVector3Array()
	var nor := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	var kinds := {}                      # [surface, broken] -> [its number, square metres]
	for nm: String in rows:
		var v: PackedFloat32Array = rows[nm][0]
		var tri: PackedInt32Array = rows[nm][1]
		var of := {}
		for t in range(0, tri.size(), 3):
			if int(round(v[tri[t] * ROW + 17])) != slot:
				continue
			var at: Array[Vector3] = []
			var kind := [nm, v[tri[t] * ROW + 12] > 0.1]
			if not kinds.has(kind):
				kinds[kind] = [kinds.size(), 0.0]
			for i: int in [tri[t], tri[t + 1], tri[t + 2]]:
				var o := i * ROW
				if not of.has(i):
					of[i] = p.size()
					p.append(Vector3(v[o] + v[o + 14], v[o + 1] + v[o + 15], v[o + 2] + v[o + 16]) - centre)
					nor.append(Vector3(v[o + 3], v[o + 4], v[o + 5]))
					uv.append(Vector2(v[o + 6], v[o + 7]) * 0.4)
					col.append(Color(float(kinds[kind][0]), 0, 0))
				ix.append(of[i])
				at.append(p[of[i]])
			kinds[kind][1] += (at[1] - at[0]).cross(at[2] - at[0]).length() * 0.5
	var most := 0.0
	var mean := Vector3.ZERO
	var light: Array[float] = []
	for k: Array in kinds:
		var c := _albedo(id, k[0], k[1])
		light.append(c.dot(Vector3(0.30, 0.50, 0.20)))
		most = maxf(most, light[-1])
		mean += c * float(kinds[k][1])
	mean *= most / mean.dot(Vector3(0.30, 0.50, 0.20))
	# four texels, so four tones at most: the two nearest to each other become one until it fits
	var tone: Array[int] = []
	var tones: Array[float] = []
	for l in light:
		tone.append(tones.size())
		tones.append(l / most)
	while tones.size() > 4:
		var by_light := range(tones.size())
		by_light.sort_custom(func(x: int, y: int) -> bool: return tones[x] < tones[y])
		var near := 0
		for k in tones.size() - 1:
			if tones[by_light[k + 1]] - tones[by_light[k]] < tones[by_light[near + 1]] - tones[by_light[near]]:
				near = k
		var keep: int = mini(by_light[near], by_light[near + 1])
		var drop: int = maxi(by_light[near], by_light[near + 1])
		tones.remove_at(drop)
		for k in tone.size():
			tone[k] = keep if tone[k] == drop else tone[k] - int(tone[k] > drop)
	var shades := PackedFloat32Array(tones)
	for i in p.size():      # the picture ends where its last texels do: far to the left of it lies the first, far to the right the second, and so on
		var k: int = tone[int(col[i].r + 0.5)]
		uv[i] += Vector2(20.0 if k % 2 == 1 else -20.0, 20.0 if k > 1 else -20.0)
		col[i] = Color.WHITE
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = p
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TANGENT] = _tangents(p, nor, uv, ix)
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var tint := Color(mean.x, mean.y, mean.z).linear_to_srgb()
	return {"mesh": m, "pts": _corners(p), "shades": shades, "tint": tint}


## The corners that can touch a floor.
static func _corners(p: PackedVector3Array) -> PackedVector3Array:
	var found := {}
	for i in 300:
		var y := 1.0 - 2.0 * (i + 0.5) / 300.0
		var a := i * 2.399963
		var r := sqrt(maxf(1.0 - y * y, 0.0))
		var d := Vector3(cos(a) * r, y, sin(a) * r)
		var best := -INF
		var at := Vector3.ZERO
		for v in p:
			if v.dot(d) > best:
				best = v.dot(d)
				at = v
		found[at.snapped(Vector3.ONE * 0.01)] = at
	return PackedVector3Array(found.values())
