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
	said["stump"] = ArenaMap.STUMP
	var j := FileAccess.open(dir.path_join(id + ".json"), FileAccess.WRITE)
	j.store_string(JSON.stringify(said))
	court.free()


static func _three(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _pack(_id: String, _dir: String) -> void:
	pass
