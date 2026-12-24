class_name AnimTestRig
extends RefCounted
## Test helper: adds temporary sash and hair bones (same names, parents and rest positions as the
## character build script uses) to a fighter skeleton that lacks them, optionally with visible strips.

## [name, parent, head, tail] in character space: x left, y up, z forward (metres).
const CHAINS := [
	["sash_tail.L.001", "hips", Vector3(0.030, 1.040, -0.135), Vector3(0.040, 0.925, -0.140)],
	["sash_tail.L.002", "sash_tail.L.001", Vector3(0.040, 0.925, -0.140), Vector3(0.047, 0.810, -0.143)],
	["sash_tail.L.003", "sash_tail.L.002", Vector3(0.047, 0.810, -0.143), Vector3(0.051, 0.700, -0.143)],
	["sash_tail.R.001", "hips", Vector3(-0.030, 1.040, -0.135), Vector3(-0.036, 0.950, -0.139)],
	["sash_tail.R.002", "sash_tail.R.001", Vector3(-0.036, 0.950, -0.139), Vector3(-0.041, 0.865, -0.141)],
	["sash_tail.R.003", "sash_tail.R.002", Vector3(-0.041, 0.865, -0.141), Vector3(-0.044, 0.785, -0.141)],
	["hair.001", "head", Vector3(0, 1.736, -0.032), Vector3(0, 1.778, -0.040)],
	["hair.002", "hair.001", Vector3(0, 1.778, -0.040), Vector3(0, 1.797, -0.072)],
]


static func add_chains(sk: Skeleton3D, visible_strips: bool = false) -> void:
	for c: Array in CHAINS:
		var nm: String = c[0]
		if sk.find_bone(nm) >= 0:
			continue
		var head: Vector3 = c[2]
		var tail: Vector3 = c[3]
		var y := (tail - head).normalized()
		var x := y.cross(Vector3(0, 0, 1)).normalized()
		var g := Transform3D(Basis(x, y, x.cross(y)), head)
		var par := sk.find_bone(c[1])
		var b := sk.add_bone(nm)
		sk.set_bone_parent(b, par)
		var rest := sk.get_bone_global_rest(par).affine_inverse() * g
		sk.set_bone_rest(b, rest)
		sk.set_bone_pose(b, rest)
		if visible_strips:
			var at := BoneAttachment3D.new()
			sk.add_child(at)
			at.bone_name = nm
			var mi := MeshInstance3D.new()
			var m := BoxMesh.new()
			m.size = Vector3(0.055 if nm.begins_with("sash") else 0.03, head.distance_to(tail) * 1.04, 0.012)
			mi.mesh = m
			mi.position = Vector3(0, head.distance_to(tail) * 0.5, 0)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.85, 0.35, 0.12) if nm.begins_with("sash") else Color(0.1, 0.08, 0.07)
			mi.material_override = mat
			at.add_child(mi)
