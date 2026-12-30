extends SceneTree
## Second half of build_valley.py: its points as two 2D meshes the game can draw in one call each. `--from=` the file it wrote.


func _initialize() -> void:
	var from := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--from="):
			from = a.substr(7)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(from))
	for part: String in ["far", "near"]:
		var at := PackedVector2Array()
		for p: Array in d[part].at:
			at.append(Vector2(p[0], p[1]))
		var col := PackedColorArray()
		for c: Array in d[part].col:
			col.append(Color(c[0], c[1], c[2], c[3]))
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = at
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_INDEX] = PackedInt32Array(d[part].idx)
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
		if part == "near":
			var i: Dictionary = d.info
			m.set_meta("route", _points(i.route))
			m.set_meta("marks", _points(i.marks))
			m.set_meta("chapters", _points(i.chapters))
			m.set_meta("steps", PackedInt32Array(i.steps))
			m.set_meta("slow", float(i.slow))
			m.set_meta("size", Vector2(i.size[0], i.size[1]))
		var to := "res://assets/ui/places/valley_%s.res" % part
		var err := ResourceSaver.save(m, to, ResourceSaver.FLAG_COMPRESS)
		print("%s: %d points, %d bytes, %s" % [to, at.size(), FileAccess.get_file_as_bytes(to).size(), error_string(err)])
	quit()


func _points(list: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in list:
		out.append(Vector2(p[0], p[1]))
	return out
