class_name DrawnKinds
extends RefCounted
## What asks the renderer for a pipeline of its own, as far as it can be told without a graphics card: node class, shader, vertex format, shadow.
## dev/pipelines.gd counts the real pipelines; tests/vfx/run_pipeline_tests.gd holds the warm-up to this.


## The kinds under `root` that are visible and not yet in `known`; they are added to it.
static func news(root: Node, known: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for n: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if not n.is_visible_in_tree():
			continue
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = n.mesh
		elif n is MultiMeshInstance3D and n.multimesh != null:
			mesh = n.multimesh.mesh
		elif n is GPUParticles3D:
			mesh = n.draw_pass_1
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var m: Material = n.material_override
			if m == null and n is MeshInstance3D:
				m = n.get_active_material(s)
			if m == null:
				m = mesh.surface_get_material(s)
			for part: Material in [m, m.next_pass if m != null else null, n.material_overlay]:
				if part == null:
					continue
				var what := part.get_class()
				if part is ShaderMaterial and part.shader != null:
					what = part.shader.resource_path.get_file() if part.shader.resource_path != "" else "shader %d" % part.shader.get_instance_id()
				var fmt: int = (mesh as ArrayMesh).surface_get_format(s) if mesh is ArrayMesh else 0
				var key := "%s|%s|%x|%d" % [n.get_class(), what, fmt, n.cast_shadow]
				if not known.has(key) and not (n.cast_shadow == 0 and known.has(key.trim_suffix("0") + "1")):      # without its shadow it needs less, nothing else
					known[key] = true
					out.append("%s (%s, format %x)" % [n.get_path().get_concatenated_names().right(70), what, fmt])
	return out
