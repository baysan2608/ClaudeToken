@tool
extends EditorScenePostImport
## Import-time fix-up for fighter.glb (written by tools/blender/build_fighter.py, referenced by `import_script/path`):
## - loop modes come from fighter_clips.json, glTF cannot carry them;
## - the body, the outfit's garments, hair and head are merged into one mesh per outfit, `outfit_<id>_body`, with one surface
##   per atlas (glb materials are named `<slot>@<atlas>`): 4 to 6 draw calls for a whole fighter instead of 10. What slot a
##   vertex belongs to is kept in its colour and tinted by fighter_surface.gdshader;
## - `outfit_<id>_shadow` is one plain surface of about 3,000 triangles that only casts the shadow;
## - only the default outfit is visible.

const TEX := "res://assets/characters/textures/fighter_%s_%s.png"
const SHADER := "res://assets/characters/fighter_surface%s.gdshader"
const DEFAULT_OUTFIT := "player"
const SLOTS: Array[String] = ["skin", "cloth_main", "cloth_accent", "wraps", "hair", "eye"]
## Layers that lift the one under them through themselves when the arms go up: m they are eased out by, per part and slot.
const EASE := {"vane_robe:cloth_main": 0.008}
## An outfit put together from garments of the others: part -> m it is moved out along its normals, to lie over the rest.
const TAILORED := {"warden": {"tide_tunic": 0.0, "tide_coat": 0.0, "mason_mantle": 0.015, "mason_head": 0.0, "mason_hair": 0.0}}
const SHADOW_TRIS := 3000
const SHADOW_INSET := 0.004            # m the stand-in lies inside the visible surface: it never darkens what it stands for
const LID_REACH := 0.0068              # m from the middle of the eye to the edge of its opening, up and down
const EYE_FRONT := 0.55                # share of the eyeball's normals that count as its front, for the map's axes

var _materials := {}


func _post_import(scene: Node) -> Object:
	_loops(scene)
	var skel := scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var common: Array[MeshInstance3D] = []
	var worn := {}                       # outfit id -> its meshes
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name.begins_with("outfit_"):
			var id := String(mi.name).get_slice("_", 1)
			if not worn.has(id):
				worn[id] = []
			worn[id].append(mi)
		else:
			common.append(mi)
	for id: String in worn:
		_merge(scene, skel, id, common + (worn[id] as Array))
	for id: String in TAILORED:
		var parts: Array = common.duplicate()
		for part: String in TAILORED[id]:
			parts.append(skel.find_child("outfit_" + part, false, false))
		_merge(scene, skel, id, parts, TAILORED[id])
	for id: String in worn:
		for mi: MeshInstance3D in worn[id]:
			mi.free()
	for mi in common:
		mi.free()
	return scene


func _loops(scene: Node) -> void:
	var clips: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/fighter_clips.json"))
	var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if typeof(clips) != TYPE_DICTIONARY or player == null:
		push_warning("fighter_post_import: clip table or AnimationPlayer missing; loop modes not set")
		return
	for clip_name in player.get_animation_list():
		var info: Variant = (clips as Dictionary).get(String(clip_name))
		if info != null and info.get("loop", false):
			player.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR


# ------------------------------------------------------------------ one mesh per outfit

## Everything of one atlas, joined.
class Lump:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var ix := PackedInt32Array()
	var open := false
	var eye_axes := Vector4.ZERO


func _merge(scene: Node, skel: Skeleton3D, id: String, parts: Array, ease_out: Dictionary = {}) -> void:
	var lumps := {}
	for mi: MeshInstance3D in parts:
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			var slot := SLOTS.find(src.resource_name.get_slice("@", 0))
			var atlas := src.resource_name.get_slice("@", 1).get_slice(".", 0)     # Blender may append .001
			if not lumps.has(atlas):
				lumps[atlas] = Lump.new()
			var l: Lump = lumps[atlas]
			l.open = l.open or src.cull_mode == BaseMaterial3D.CULL_DISABLED
			var part := String(mi.name).trim_prefix("outfit_")
			_add(l, mi.mesh.surface_get_arrays(s), slot, float(ease_out.get(part, 0.0)) + float(EASE.get("%s:%s" % [part, SLOTS[slot]], 0.0)))
	var im := ImporterMesh.new()
	var atlases := lumps.keys()
	atlases.sort()
	for atlas: String in atlases:
		var l: Lump = lumps[atlas]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = l.v
		a[Mesh.ARRAY_NORMAL] = l.n
		a[Mesh.ARRAY_TANGENT] = l.t
		a[Mesh.ARRAY_COLOR] = l.c
		a[Mesh.ARRAY_TEX_UV] = l.uv
		a[Mesh.ARRAY_TEX_UV2] = l.uv2
		a[Mesh.ARRAY_BONES] = l.b
		a[Mesh.ARRAY_WEIGHTS] = l.w
		a[Mesh.ARRAY_INDEX] = l.ix
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, _material(atlas, l), atlas)       # compressed attributes do not survive skinning
	im.generate_lods(35.0, 60.0, [])
	var body := _node(scene, skel, parts[0], "outfit_%s_body" % id, im.get_mesh())
	body.visible = id == DEFAULT_OUTFIT
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var caster := _node(scene, skel, parts[0], "outfit_%s_shadow" % id, _shadow_mesh(lumps))
	caster.visible = body.visible
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _node(scene: Node, skel: Skeleton3D, like: MeshInstance3D, nm: String, mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.skin = like.skin
	skel.add_child(mi)
	mi.owner = scene
	mi.skeleton = NodePath("..")
	return mi


func _add(l: Lump, a: Array, slot: int, out: float) -> void:
	var from := l.v.size()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	if out != 0.0:
		for i in v.size():
			v[i] += n[i] * out
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2] if a[Mesh.ARRAY_TEX_UV2] != null else uv
	var c := PackedColorArray()
	c.resize(v.size())
	c.fill(Color(slot / 8.0, 0.0, 0.0))
	if SLOTS[slot] == "eye":
		_eyes(l, v, n, uv, c, slot)
	l.v.append_array(v)
	l.n.append_array(n)
	l.t.append_array(a[Mesh.ARRAY_TANGENT])
	l.c.append_array(c)
	l.uv.append_array(uv)
	l.uv2.append_array(uv2)
	var b: Variant = a[Mesh.ARRAY_BONES]
	l.b.append_array(b)
	l.w.append_array(a[Mesh.ARRAY_WEIGHTS])
	for i: int in a[Mesh.ARRAY_INDEX]:
		l.ix.append(from + i)


## Lid height and side per vertex, and how the eye's map runs across it (so the shader can move the iris).
func _eyes(l: Lump, v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, c: PackedColorArray, slot: int) -> void:
	for side in 2:
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for i in v.size():
			if (v[i].x > 0.0) == (side == 1):
				lo = lo.min(v[i])
				hi = hi.max(v[i])
		var mid := (lo + hi) * 0.5
		var r := (hi.y - lo.y) * 0.5
		var xx := 0.0
		var yy := 0.0
		var gx := Vector2.ZERO
		var gy := Vector2.ZERO
		var uv0 := Vector2.ZERO
		var k := 0
		for i in v.size():
			if (v[i].x > 0.0) != (side == 1):
				continue
			c[i] = Color(slot / 8.0, clampf(0.5 + (v[i].y - mid.y) / (2.0 * minf(LID_REACH, r)), 0.0, 1.0), float(side))
			if n[i].z > EYE_FRONT:
				uv0 += uv[i]
				k += 1
		uv0 /= maxi(k, 1)
		var o := Vector2.ZERO
		for i in v.size():
			if (v[i].x > 0.0) == (side == 1) and n[i].z > EYE_FRONT:
				o += Vector2(v[i].x, v[i].y) / k
		for i in v.size():
			if (v[i].x > 0.0) == (side == 1) and n[i].z > EYE_FRONT:
				var d := Vector2(v[i].x, v[i].y) - o
				xx += d.x * d.x
				yy += d.y * d.y
				gx += (uv[i] - uv0) * d.x
				gy += (uv[i] - uv0) * d.y
		if side == 1 and xx > 0.0 and yy > 0.0:      # the other eye mirrors the map
			gx /= xx
			gy /= yy
			l.eye_axes = Vector4(gx.x, gx.y, gy.x, gy.y)


## One closed-looking, welded, thinned-out stand-in for the shadow passes.
func _shadow_mesh(lumps: Dictionary) -> ArrayMesh:
	var at := {}
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var ix := PackedInt32Array()
	for atlas: String in lumps:
		var l: Lump = lumps[atlas]
		var to := PackedInt32Array()
		to.resize(l.v.size())
		for i in l.v.size():
			var key := Vector3i((l.v[i] * 4000.0).round())
			if at.has(key):
				to[i] = at[key]
				n[to[i]] += l.n[i]
				continue
			at[key] = v.size()
			to[i] = v.size()
			v.append(l.v[i])
			n.append(l.n[i])
			for k in 4:
				b.append(l.b[i * 4 + k])
				w.append(l.w[i * 4 + k])
		for t in range(0, l.ix.size(), 3):
			if roundi(l.c[l.ix[t]].r * 8.0) == SLOTS.find("eye"):
				continue
			var p := [to[l.ix[t]], to[l.ix[t + 1]], to[l.ix[t + 2]]]
			if p[0] != p[1] and p[1] != p[2] and p[0] != p[2]:
				ix.append_array(PackedInt32Array(p))
	for i in v.size():
		n[i] = n[i].normalized()
		v[i] -= n[i] * SHADOW_INSET
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_BONES] = b
	a[Mesh.ARRAY_WEIGHTS] = w
	a[Mesh.ARRAY_INDEX] = ix
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(60.0, 60.0, [])
	var pick := ix
	for k in im.get_surface_lod_count(0):
		var lod := im.get_surface_lod_indices(0, k)
		if absi(lod.size() - SHADOW_TRIS * 3) < absi(pick.size() - SHADOW_TRIS * 3):
			pick = lod
	# only the vertices that are left
	var nu := {}
	var v2 := PackedVector3Array()
	var b2 := PackedInt32Array()
	var w2 := PackedFloat32Array()
	var ix2 := PackedInt32Array()
	for i in pick:
		if not nu.has(i):
			nu[i] = v2.size()
			v2.append(v[i])
			for k in 4:
				b2.append(b[i * 4 + k])
				w2.append(w[i * 4 + k])
		ix2.append(nu[i])
	var f := []
	f.resize(Mesh.ARRAY_MAX)
	f[Mesh.ARRAY_VERTEX] = v2
	f[Mesh.ARRAY_BONES] = b2
	f[Mesh.ARRAY_WEIGHTS] = w2
	f[Mesh.ARRAY_INDEX] = ix2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f)
	var m := StandardMaterial3D.new()
	m.resource_name = "shadow"
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, m)
	return mesh


# ------------------------------------------------------------------ materials

func _material(atlas: String, l: Lump) -> ShaderMaterial:
	var key := "%s#%s" % [atlas, l.open]
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.resource_name = atlas
	m.shader = load(SHADER % ("_open" if l.open else ""))
	m.set_shader_parameter("albedo_tex", _tex(atlas, "albedo"))
	m.set_shader_parameter("normal_tex", _tex(atlas, "normal"))
	m.set_shader_parameter("orm_tex", _tex(atlas, "orm"))
	m.set_shader_parameter("weave_normal", _tex("weave", "normal"))
	m.set_shader_parameter("tint", PackedColorArray([Color(0.78, 0.6, 0.48), Color(0.3, 0.34, 0.46), Color(0.62, 0.5, 0.32),
		Color(0.86, 0.83, 0.77), Color(0.2, 0.16, 0.14), Color.WHITE]))
	if l.eye_axes != Vector4.ZERO:
		m.set_shader_parameter("eye_axes", l.eye_axes)
	_materials[key] = m
	return m


func _tex(atlas: String, map: String) -> Texture2D:
	var path := TEX % [atlas, map]
	if not ResourceLoader.exists(path):
		push_warning("fighter_post_import: missing " + path)
		return null
	return load(path)
