@tool
extends EditorScenePostImport
## Import-time fix-up for fighter.glb (written by tools/blender/build_fighter.py, referenced by `import_script/path`):
## - loop modes come from fighter_clips.json, glTF cannot carry them;
## - the body, the outfit's garments, hair and head are merged into one mesh per outfit, `outfit_<id>_body`, with one surface
##   per atlas (glb materials are named `<slot>@<atlas>`): 4 to 6 draw calls for a whole fighter instead of 10. What slot a
##   vertex belongs to is kept in its colour and tinted by fighter_surface.gdshader;
## - what the shader needs to know of a place on the body is written into the vertices: the way hair is combed (COLOR, UV2), where a
##   garment lies in the fold map and how strongly it is creased (CUSTOM0, FOLDS), height, side, sheen and thinness (CUSTOM1);
## - how free the cloth hangs there: COLOR.a 1 (sewn on) down to 0 (a free hem), from the shape of the garment and what it covers (_hems);
##   which way is outwards there is in COLOR.g, b, so that the shader never blows a skirt through the legs, and in CUSTOM1.w how long a panel
##   is, or how much air a trouser leg has;
## - `outfit_<id>_shadow` is one surface of about 3,000 triangles that only casts the shadow; its hems swing too (fighter_shadow.gdshader);
## - only the default outfit is visible.

const Strands := preload("res://assets/characters/fighter_strands.gd")
const TEX := "res://assets/characters/textures/fighter_%s_%s.png"
const SHADER := "res://assets/characters/fighter_surface%s.gdshader"
const DEFAULT_OUTFIT := "player"
const SLOTS: Array[String] = ["skin", "cloth_main", "cloth_accent", "wraps", "hair", "eye"]
## Layers that lift the one under them through themselves when the arms go up: m they are eased out by, per part and slot.
const EASE := {"vane_robe:cloth_main": 0.008}
const EASE_NECK := 0.002                 # ... at the neck, where the scarf lies over it
## What an outfit borrows from the others besides its own garments: part -> m it is moved out along its normals, to lie over the rest.
const TAILORED := {"warden": {"mason_mantle": 0.021, "mason_head": 0.0, "mason_hair": 0.0}}
## ... and whose hair is another colour than the one its roots were painted for: they are tinted like the hair, above and below these heights (m).
const REROOTED: Array[String] = ["warden"]
const ROOTS := Vector2(1.652, 1.606)
## Trousers, shoes, sash, wraps, arms and hands, on the men's body and on the women's (tools/blender/sculpt_woman.py), and who has the second.
const BASES: Array[String] = ["FighterMesh", "WomanMesh"]
const WOMEN: Array[String] = ["tide", "ember", "vane"]
## How strongly the fold map creases a garment: outfit -> part:slot -> 0..1. Everything else stays as it was baked. Jacket, tunic and coat have
## large folds of their own (tools/blender/folds.py); the map only adds a little unrest between them.
const FOLDS := {
	"player": {"player_jacket:cloth_main": 0.22, "player_tunic:cloth_main": 0.22},
	"tide": {"tide_coat:cloth_main": 0.22, "tide_tunic:cloth_main": 0.22},
	"vane": {"vane_robe:cloth_main": 0.40, "vane_robe:wraps": 0.25, "WomanMesh:cloth_main": 0.70},
	"warden": {"warden_coat:cloth_main": 0.30, "warden_tunic:cloth_main": 0.30, "FighterMesh:cloth_main": 0.7}}
## The three bands of the fold map, y from and to (tools/blender/textures.py, FOLD_BANDS), and what they cover, m in the rest pose.
enum Band { TORSO, HANG, SLEEVE }
const BANDS: Array[Vector2] = [Vector2(0.02, 0.46), Vector2(0.50, 0.73), Vector2(0.77, 0.98)]
const SHOULDER_Y := 1.47
const BELT_Y := 1.04
const HEM_Y := 0.44
const LEG_X := 0.09                    # the axis of a trouser leg
## Where the hair is combed from, by the part's first word (as tools/blender/textures.py paints it); none: cropped, no way at all.
const CROWN := {"player": Vector3(0, 1.722, -0.098), "tide": Vector3(0, 1.66, -0.10), "ember": Vector3(0, 1.72, -0.12), "vane": Vector3(0.02, 1.76, -0.02)}
const CROPPED := Vector3(0, 1.70, -0.03)     # cropped hair and beard: strokes of the detail map run away from here, down to the chin
const NAPPED: Array[String] = ["mason"]      # whose hair gets a nap (the Warden wears the Mason's)
const NAP := 0.0042                    # m the longest hairs stand off
const NAP_LAYERS := 4
const NAP_TO := 9.0                    # m from the camera: beyond, nobody sees it
const COMBED_TILES := 3.0              # tiles of the strand layer once round the crown (whole, or a seam shows)
const DETAIL_TILES := 5.0              # tiles per metre, as in the shader
const SHADOW_TRIS := 3000
const SHADOW_INSET := 0.004            # m the stand-in lies inside the visible surface: it never darkens what it stands for
const SHADOW_INSET_THROAT := 0.016
const LID_REACH := 0.0068              # m from the middle of the eye to the edge of its opening, up and down
const FACE_Y := Vector2(1.565, 1.60)     # m: from the first on the skin leaves the neck, above the second it is the head's alone
const EYE := Vector3(0.0318, 1.6335, 0.0735)      # the middle of the left eyeball (tools/blender/sculpt_head.py)
const EYE_BALL := 0.0142
const IRISES: Array[String] = ["player", "mason", "tide", "ember", "vane", "warden"]      # in the order of fighter_eye.gdshaderinc
const LASHES := {"player": 0.0022, "mason": 0.0022, "tide": 0.0040, "ember": 0.0036, "vane": 0.0028}      # m
const EYE_FRONT := 0.55                # share of the eyeball's normals that count as its front, for the map's axes

## How free the edges of the garments are (1: hangs like a flag). Skirts, coat tails and aprons hang from the belt; the others move a little.
const FREE_CUFF := 0.34                # wide sleeves, over CUFF m up from their end
const CUFF := 0.17
const FREE_MANTLE := 0.36              # what lies over the shoulders, over its lowest DRAPE m
const DRAPE := 0.13
const FREE_END := 0.75                 # the end of the shawl, below its knot
const FREE_LEG := 0.42                 # the trousers where they are widest, from the thigh to where they are tied below the knee
const LEG_R := Vector2(0.060, 0.098)   # m from the axis of the leg: cloth that lies on it .. cloth that hangs well clear of it
const PANEL := 0.26                    # m, the shortest a skirt counts as: below, CUSTOM1.w tells of trousers (fighter_swing.gdshaderinc)
const WIDE_SLEEVE := 0.052             # m from the axis of the arm to the edge of a sleeve that is wide

var _materials := {}


func _post_import(scene: Node) -> Object:
	_loops(scene)
	var skel := scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var base := {}                       # name -> mesh
	var worn := {}                       # outfit id -> its meshes
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name.begins_with("outfit_"):
			var id := String(mi.name).get_slice("_", 1)
			if not worn.has(id):
				worn[id] = []
			worn[id].append(mi)
		else:
			base[String(mi.name)] = mi
	for id: String in worn:
		var parts: Array = [base[BASES[int(id in WOMEN)]]] + (worn[id] as Array)
		var borrowed: Dictionary = TAILORED.get(id, {})
		for part: String in borrowed:
			parts.append(skel.find_child("outfit_" + part, false, false))
		_merge(scene, skel, id, parts, borrowed)
	for id: String in worn:
		for mi: MeshInstance3D in worn[id]:
			mi.free()
	for mi: MeshInstance3D in base.values():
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
	var fold := PackedByteArray()        # CUSTOM0, four half floats
	var own := PackedByteArray()         # CUSTOM1, four bytes
	var open := false
	var hem := false
	var face := false
	var folds := false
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
			var key := "%s:%s" % [part, SLOTS[slot]]
			_add(l, mi, s, slot, float(ease_out.get(part, 0.0)) + float(EASE.get(key, 0.0)), part, float((FOLDS.get(id, {}) as Dictionary).get(key, 0.0)))
			if id in REROOTED and slot == 0:
				_reroot(l)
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
		a[Mesh.ARRAY_CUSTOM0] = l.fold
		a[Mesh.ARRAY_CUSTOM1] = l.own
		a[Mesh.ARRAY_INDEX] = l.ix
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, _material(atlas, l), atlas,       # compressed attributes do not survive skinning
			(Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	im.generate_lods(35.0, 60.0, [])
	var body := _node(scene, skel, parts[0], "outfit_%s_body" % id, im.get_mesh())
	body.visible = id == DEFAULT_OUTFIT
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var caster := _node(scene, skel, parts[0], "outfit_%s_shadow" % id, _shadow_mesh(lumps))
	caster.visible = body.visible
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_nap(scene, skel, id, parts, ease_out, lumps)


## How much higher than in the common sculpt the edge of the upper lid lies on this head, as a + b * t (t: -1 inner corner .. 1 outer): faces.py bends it.
static func _rim(v: PackedVector3Array) -> Vector2:
	var sums := [0.0, 0.0, 0.0, 0.0, 0.0]
	for p in v:
		var t := (absf(p.x) - EYE.x) / EYE_BALL
		var off := Vector3(absf(p.x), p.y, p.z) - EYE
		if absf(t) > 0.75 or off.z < 0.004 or off.y < 0.001 or off.y > 0.0075 or absf(off.length() - EYE_BALL - 0.0012) > 0.0016:
			continue
		var up := 0.0038 * sqrt(maxf(1.0 - pow(absf(t + 0.10), 2.3), 0.0)) + 0.0016 * t
		if absf(off.y - up) > 0.0022:
			continue
		sums[0] += 1.0
		sums[1] += t
		sums[2] += t * t
		sums[3] += off.y - up
		sums[4] += (off.y - up) * t
	var det: float = sums[0] * sums[2] - sums[1] * sums[1]
	if sums[0] < 6.0 or absf(det) < 1e-6:
		return Vector2.ZERO
	return Vector2((sums[3] * sums[2] - sums[4] * sums[1]) / det, (sums[0] * sums[4] - sums[1] * sums[3]) / det)


## CUSTOM0 of an eye: where it is from the middle of the ball, how much its lids are bent, and 1 on his left, -1 on his right (lashes: 2). UV2.x: whose it is.
static func _eye_bytes(v: PackedVector3Array, uv2: PackedVector2Array, who: String, rim: Vector2) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(v.size() * 8)
	for i in v.size():
		var s := 1.0 if v[i].x > 0.0 else -1.0
		uv2[i] = Vector2(maxi(IRISES.find(who), 0) / DETAIL_TILES, 0.0)
		out.encode_half(i * 8, v[i].x - s * EYE.x)
		out.encode_half(i * 8 + 2, v[i].y - EYE.y)
		out.encode_half(i * 8 + 4, rim.x + rim.y * clampf((v[i].x * s - EYE.x) / EYE_BALL, -1.0, 1.0))
		out.encode_half(i * 8 + 6, s)
	return out


## One dark strip of lashes along each upper lid: widest beyond the middle, gone at the inner corner, a little up at the outer one. Seen from both sides.
static func _lashes(l: Lump, who: String, rim: Vector2, bone: PackedInt32Array, weight: PackedFloat32Array) -> void:
	var long: float = LASHES.get(who, 0.0022)
	var steps := 9
	for side: float in [-1.0, 1.0]:
		for face in 2:
			var from := l.v.size()
			for k in steps + 1:
				var t := lerpf(-0.80, 1.0, float(k) / steps)
				var y := 0.0040 * sqrt(maxf(1.0 - pow(absf(t + 0.10), 2.3), 0.0)) + 0.0016 * t + 0.0004 + rim.x + rim.y * t
				var x := t * EYE_BALL
				var z := sqrt(maxf(EYE_BALL * EYE_BALL - x * x - y * y, 0.0))
				var root := Vector3(x, y, z) * (1.0 + 0.0010 / EYE_BALL)
				var tip := root + (Vector3(0.45 * smoothstep(-0.2, 1.0, t), 0.62, 1.0)).normalized() * long * smoothstep(-0.95, 0.35, t) * (1.0 - 0.35 * smoothstep(0.75, 1.0, t))
				for row in 2:
					var at := root if row == 0 else tip
					l.v.append(Vector3(side * (EYE.x + at.x), EYE.y + at.y, EYE.z + at.z))
					l.n.append(Vector3(side * at.x, 0.012, at.z).normalized())
					l.t.append_array(PackedFloat32Array([1, 0, 0, 1]))
					l.c.append(Color(5.0 / 8.0, row * smoothstep(-0.95, 0.35, t) * (1.0 - 0.6 * smoothstep(0.7, 1.0, t)), side * 0.5 + 0.5))
					l.uv.append(Vector2.ZERO)
					l.uv2.append(Vector2.ZERO)
					l.b.append_array(bone)
					l.w.append_array(weight)
					var b := PackedByteArray()
					b.resize(8)
					b.encode_half(0, side * x)
					b.encode_half(2, y)
					b.encode_half(4, 0.0)
					b.encode_half(6, side * 2.0)
					l.fold.append_array(b)
					l.own.append_array(PackedByteArray([roundi(EYE.y * 0.5 * 255.0), 255, 128, 0]))
			for k in steps:
				var q := [0, 1, 3, 0, 3, 2] if (face == 0) == (side > 0.0) else [0, 3, 1, 0, 2, 3]
				for j: int in q:
					l.ix.append(from + k * 2 + j)


## Marks the skin where hair grows: scalp and temples, cheeks, lip and jaw; not the brows and the eyes.
static func _reroot(l: Lump) -> void:
	for i in l.v.size():
		var p := l.v[i]
		if roundi(l.c[i].r * 8.0) != 0 or p.y < 1.45:
			continue
		var scalp := maxf(smoothstep(ROOTS.x + 0.018, ROOTS.x + 0.028, p.y), smoothstep(0.050, 0.058, absf(p.x)))
		l.c[i].g = maxf(scalp, smoothstep(ROOTS.y + 0.006, ROOTS.y - 0.004, p.y))


## Cropped hair and beards stand off the skin: thin copies of the cap, each cut down by fighter_hair.gdshader to the hairs that reach that
## far, so its edge is one of hairs. One draw call more, for whoever has such hair, and only close up.
func _nap(scene: Node, skel: Skeleton3D, id: String, parts: Array, ease_out: Dictionary, lumps: Dictionary) -> void:
	var l := Lump.new()
	var atlas := ""
	for mi: MeshInstance3D in parts:
		var part := String(mi.name).trim_prefix("outfit_")
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if not src.resource_name.begins_with("hair@"):
				continue
			atlas = src.resource_name.get_slice("@", 1).get_slice(".", 0)
			if not part.get_slice("_", 0) in NAPPED:
				continue
			for k in range(1, NAP_LAYERS + 1):
				var from := l.v.size()
				_add(l, mi, s, SLOTS.find("hair"), float(ease_out.get(part, 0.0)), part, 0.0)
				var far := NAP * k / NAP_LAYERS
				for i in range(from, l.v.size()):
					var lean := (l.v[i] - CROPPED).slide(l.n[i]).normalized()         # it lies away from the crown, and a beard points down
					l.v[i] += (l.n[i] + lean * 0.8) * far
					l.c[i].a = 1.0 - float(k) / NAP_LAYERS
	if atlas == "":
		return
	_strands(l, id, lumps)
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
	a[Mesh.ARRAY_CUSTOM0] = l.fold
	a[Mesh.ARRAY_CUSTOM1] = l.own
	a[Mesh.ARRAY_INDEX] = l.ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
		(Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	var key := atlas + "#nap"
	if not _materials.has(key):
		var m := _material(atlas, l).duplicate() as ShaderMaterial
		m.shader = load(SHADER.replace("surface%s", "hair"))
		m.resource_name = "nap"
		_materials[key] = m
	mesh.surface_set_material(0, _materials[key])
	var hair := _node(scene, skel, parts[0], "outfit_%s_nap" % id, mesh)
	hair.visible = id == DEFAULT_OUTFIT
	hair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hair.visibility_range_end = NAP_TO


## Single strands over the sculpted hair and out of the skin round it (fighter_strands.gd). They hang on the head alone.
func _strands(l: Lump, id: String, lumps: Dictionary) -> void:
	var faces := PackedVector3Array()
	var bone := PackedInt32Array()
	var weight := PackedFloat32Array()
	for from: Lump in lumps.values():
		for i in range(0, from.ix.size(), 3):
			var use := true
			for j in 3:
				var at := from.ix[i + j]
				use = use and from.v[at].y > 1.48 and roundi(from.c[at].r * 8.0) in [0, 4]
			if use:
				for j in 3:
					faces.append(from.v[from.ix[i + j]])
		if bone.is_empty():
			for i in from.v.size():
				if roundi(from.c[i].r * 8.0) == 5:           # an eye: all head
					bone = from.b.slice(i * 4, i * 4 + 4)
					weight = from.w.slice(i * 4, i * 4 + 4)
					break
	if bone.is_empty():
		return
	var s := Strands.new()
	s.grow(id, faces)
	var first := l.v.size()
	l.v.append_array(s.v)
	l.n.append_array(s.n)
	l.t.append_array(s.t)
	l.c.append_array(s.c)
	l.uv2.append_array(s.uv2)
	l.fold.append_array(s.place)
	l.own.append_array(s.own)
	for i in s.v.size():
		l.uv.append(Vector2(1.0 if id in ["mason", "warden"] else 0.0, 0.0))
		l.b.append_array(bone)
		l.w.append_array(weight)
	for i in s.ix:
		l.ix.append(first + i)


func _node(scene: Node, skel: Skeleton3D, like: MeshInstance3D, nm: String, mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.skin = like.skin
	skel.add_child(mi)
	mi.owner = scene
	mi.skeleton = NodePath("..")
	return mi


func _add(l: Lump, mi: MeshInstance3D, surface: int, slot: int, out: float, part: String, fold: float) -> void:
	var a := mi.mesh.surface_get_arrays(surface)
	var from := l.v.size()
	if SLOTS[slot] == "skin":
		_firm_face(mi, a)
	var limbs := _limbs(mi, a)
	var where := PackedVector2Array()        # place in the fold map, or combed UV2
	if fold > 0.0:
		where = _split(a, limbs, _fold_place.bind(part))
	elif SLOTS[slot] == "hair":
		var crown: Vector3 = CROWN.get(part.get_slice("_", 0), CROPPED)
		where = _split(a, limbs, func(p: Vector3, _limb: Vector4, _band: int) -> Vector2: return _combed_place(p - crown))
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2] if a[Mesh.ARRAY_TEX_UV2] != null else uv
	var c := PackedColorArray()
	c.resize(v.size())
	c.fill(Color(slot / 8.0, 0.0, 0.0))
	var kind := PackedFloat32Array()         # of free edge
	kind.resize(v.size())
	if SLOTS[slot] == "eye":
		_eyes(l, v, n, uv, c, slot)

	elif SLOTS[slot] == "hair":
		_comb(v, n, t, c, slot, part)
		if not where.is_empty():
			for i in v.size():
				uv2[i] = Vector2(where[i].x * COMBED_TILES / DETAIL_TILES, where[i].y)
	if SLOTS[slot] in ["cloth_main", "cloth_accent", "wraps"]:
		if _hems(v, n, t, a[Mesh.ARRAY_INDEX], limbs, c, kind, slot, part):
			l.hem = true
	var bytes := _fold_bytes(v, n, t, where, limbs, fold)
	var rims := Vector2.ZERO
	if SLOTS[slot] == "eye":
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name.begins_with("skin@"):
				
				rims = _rim(mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
		bytes = _eye_bytes(v, uv2, part.get_slice("_", 0), rims)
	if SLOTS[slot] == "skin" or SLOTS[slot] == "hair" and part.get_slice("_", 0) in NAPPED:
		l.face = _face_bytes(bytes, v) or l.face
	l.folds = l.folds or fold > 0.0
	l.fold.append_array(bytes)
	l.own.append_array(_own_bytes(v, n, limbs, kind, SLOTS[slot] == "skin"))
	if out != 0.0:
		var eased: float = maxf(float(EASE.get("%s:%s" % [part, SLOTS[slot]], 0.0)) - EASE_NECK, 0.0)          # less of it towards the neck
		var way := {}                      # one way for all copies of a place, or the cloth opens along its seams and creases
		for i in v.size():
			var at := v[i].snappedf(0.0002)
			way[at] = (way.get(at, Vector3.ZERO) as Vector3) + n[i]
		for i in v.size():
			var on: Vector3 = (way[v[i].snappedf(0.0002)] as Vector3).normalized()
			v[i] += on * (out - eased * smoothstep(1.33, 1.40, v[i].y))
	l.v.append_array(v)
	l.n.append_array(n)
	l.t.append_array(t)
	l.c.append_array(c)
	l.uv.append_array(uv)
	l.uv2.append_array(uv2)
	var b: Variant = a[Mesh.ARRAY_BONES]
	l.b.append_array(b)
	l.w.append_array(a[Mesh.ARRAY_WEIGHTS])
	for i: int in a[Mesh.ARRAY_INDEX]:
		l.ix.append(from + i)
	if SLOTS[slot] == "eye":
		_lashes(l, part.get_slice("_", 0), rims, (b as PackedInt32Array).slice(0, 4), (a[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).slice(0, 4))


# ------------------------------------------------------------------ what a vertex knows

## The face goes with the head alone. A few percent of the neck in it slide the lids off the eyeballs, which hang on the head only, as soon
## as the head turns: dark holes at the corners of the eyes.
func _firm_face(mi: MeshInstance3D, a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var head := -1
	for k in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(k))
		if nm == "head" or nm == "" and (mi.get_parent() as Skeleton3D).get_bone_name(mi.skin.get_bind_bone(k)) == "head":
			head = k
	for i in v.size():
		var k := smoothstep(FACE_Y.x, FACE_Y.y, v[i].y)
		if k == 0.0:
			continue
		var to := bones.slice(i * 4, i * 4 + 4).find(head)
		if to < 0:
			continue
		for j in 4:
			if bones[i * 4 + j] != head:
				w[i * 4 + to] += w[i * 4 + j] * k
				w[i * 4 + j] *= 1.0 - k
	a[Mesh.ARRAY_WEIGHTS] = w


## Per vertex: weight on the arm (from the upper arm on), on the fingers, m along the arm from the shoulder, its side (-1 or 1).
func _limbs(mi: MeshInstance3D, a: Array) -> PackedVector4Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var skel := mi.get_parent() as Skeleton3D
	var arm := {}
	var finger := {}
	for k in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(k))
		if nm == "":
			nm = skel.get_bone_name(mi.skin.get_bind_bone(k))
		if nm.begins_with("finger") or nm.begins_with("thumb"):
			finger[k] = true
		if nm.begins_with("upper_arm") or nm.begins_with("forearm") or nm.begins_with("hand") or finger.has(k):
			arm[k] = true
	var out := PackedVector4Array()
	out.resize(v.size())
	for i in v.size():
		var x := Vector4(0.0, 0.0, 0.0, 1.0 if v[i].x > 0.0 else -1.0)
		for k in 4:
			if arm.has(bones[i * 4 + k]):
				x.x += w[i * 4 + k]
			if finger.has(bones[i * 4 + k]):
				x.y += w[i * 4 + k]
		x.z = _along_arm(v[i] * Vector3(x.w, 1.0, 1.0)).x
		out[i] = x
	return out


const ARM: Array[Vector3] = [Vector3(0.18, 1.39, 0.0), Vector3(0.28, 1.11, 0.01), Vector3(0.33, 0.87, 0.09)]     # shoulder, elbow, wrist at rest

## (m from the shoulder along the arm, how much of it is the lower half) for a place on the left side.
static func _along_arm(p: Vector3) -> Vector2:
	var up := ARM[1] - ARM[0]
	var low := ARM[2] - ARM[1]
	var s := (p - ARM[0]).dot(up.normalized())
	if s < up.length():
		return Vector2(s, 0.0)
	return Vector2(up.length() + maxf((p - ARM[1]).dot(low.normalized()), 0.0), 1.0)


## Deals the triangles of `a` into the bands of a map that runs round the body, and doubles the vertices on the borders and where the turn is
## complete. Returns the place of each vertex; `a` is rewritten.
func _split(a: Array, limbs: PackedVector4Array, place: Callable) -> PackedVector2Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var seen := {}
	var from := PackedInt32Array()
	var at := PackedVector2Array()
	var out := PackedInt32Array()
	out.resize(ix.size())
	for t in range(0, ix.size(), 3):
		var arm := 0.0
		var y := 0.0
		for k in 3:
			arm += limbs[ix[t + k]].x / 3.0
			y += v[ix[t + k]].y / 3.0
		var band := Band.SLEEVE if arm > 0.5 else (Band.TORSO if y > BELT_Y else Band.HANG)
		var p: Array[Vector2] = []
		for k in 3:
			p.append(place.call(v[ix[t + k]], limbs[ix[t + k]], band))
		for k in 3:
			var turn := roundi(p[0].x - p[k].x)         # the shorter way round
			var key := Vector3i(ix[t + k], band, turn)
			if not seen.has(key):
				seen[key] = from.size()
				from.append(ix[t + k])
				at.append(p[k] + Vector2(turn, 0.0))
			out[t + k] = seen[key]
	for i in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		if a[i] == null:
			continue
		var was: Variant = a[i]
		var wide: int = was.size() / v.size()
		var now: Variant = was.duplicate()
		now.resize(from.size() * wide)
		for k in from.size():
			for j in wide:
				now[k * wide + j] = was[from[k] * wide + j]
		a[i] = now
	a[Mesh.ARRAY_INDEX] = out
	var own := limbs.duplicate()
	limbs.resize(from.size())
	for k in from.size():
		limbs[k] = own[from[k]]
	return at


## Round the trunk, a leg or an arm (0.5: the middle of the back) and down it, in the fold map.
static func _fold_place(p: Vector3, limb: Vector4, band: int, part: String) -> Vector2:
	var axis := Vector3.ZERO
	var down := 0.0
	match band:
		Band.TORSO:
			down = (SHOULDER_Y - p.y) / (SHOULDER_Y - BELT_Y)
		Band.HANG:
			down = (BELT_Y - p.y) / (BELT_Y - HEM_Y)
			if part in BASES:                        # trousers: each leg by itself
				axis = Vector3(LEG_X * limb.w, 0.0, 0.02)
		Band.SLEEVE:
			var s := limb.z
			var up := (ARM[1] - ARM[0]).length()
			axis = ARM[0].lerp(ARM[1], s / up) if s < up else ARM[1].lerp(ARM[2], (s - up) / (ARM[2] - ARM[1]).length())
			axis.x *= limb.w
			down = s / 0.50
	var round_ := atan2(p.x - axis.x, -(p.z - axis.z)) / TAU + 0.5
	return Vector2(round_, lerpf(BANDS[band].x, BANDS[band].y, clampf(down, -0.05, 1.05)))


static func _combed_place(d: Vector3) -> Vector2:
	return Vector2(atan2(d.x, d.z) / TAU, d.length())        # x in turns: _split doubles the vertices where the turn is complete


## The garments are separate pieces of a mesh. Each is judged by where it hangs: COLOR.a = 1 - how free it is, COLOR.g, b = the way outwards in
## the vertex' tangent frame (along the normal: what is missing; a quarter step in COLOR.r when that is negative, on linings).
func _hems(v: PackedVector3Array, n: PackedVector3Array, t: PackedFloat32Array, ix: PackedInt32Array, limbs: PackedVector4Array, c: PackedColorArray,
		kind: PackedFloat32Array, slot: int, part: String) -> bool:
	var of := _pieces(v, ix)
	var box := {}
	var arm := {}                         # piece -> (how much of it is sleeve, m along the arm where it ends)
	for i in v.size():
		var k := of[i]
		box[k] = (box[k] as AABB).expand(v[i]) if box.has(k) else AABB(v[i], Vector3.ZERO)
		if limbs[i].x > 0.5:
			arm[k] = maxf(arm.get(k, 0.0), limbs[i].z)
	var wide := {}                        # piece -> m from the arm's axis to its edge, at the end of the sleeve
	for i in v.size():
		if limbs[i].x > 0.5 and limbs[i].z > float(arm[of[i]]) - 0.05:
			wide[of[i]] = maxf(wide.get(of[i], 0.0), _off_arm(v[i], limbs[i]).length())
	var axis := _leg_axes(v) if part in BASES else {}
	var any := false
	for i in v.size():
		var b: AABB = box[of[i]]
		var low := b.position.y
		var top := b.end.y
		var free := 0.0
		var out := Vector3(v[i].x, 0.0, v[i].z)
		if limbs[i].x > 0.5:
			if float(wide.get(of[i], 0.0)) > WIDE_SLEEVE and float(arm[of[i]]) > 0.38:
				free = FREE_CUFF * smoothstep(float(arm[of[i]]) - CUFF, float(arm[of[i]]), limbs[i].z)
				out = _off_arm(v[i], limbs[i])
		elif part in BASES:
			if SLOTS[slot] == "cloth_main" and low > 0.3 and top > BELT_Y - 0.1:      # trousers; shoes, sash and its tails are here too
				var on: Vector2 = axis.get(_leg_slab(v[i]), Vector2(LEG_X * signf(v[i].x), 0.0))
				out -= Vector3(on.x, 0.0, on.y)
				var r := out.length()
				free = FREE_LEG * smoothstep(low + 0.02, low + 0.09, v[i].y) * smoothstep(0.80, 0.60, v[i].y) * smoothstep(LEG_R.x, LEG_R.y, r)
				kind[i] = clampf((r - LEG_R.x) * 2.5, 0.01, 0.20)
		elif low < BELT_Y - 0.12 and top > BELT_Y - 0.10 and top < BELT_Y + 0.20:
			var from := minf(top, BELT_Y)                                         # skirts, coat tails, aprons
			free = clampf(((from - v[i].y) / (from - low) - 0.03) / 0.97, 0.0, 1.0) * smoothstep(0.10, 0.34, from - low)
			kind[i] = clampf(from - low, PANEL, 1.0)
		elif top > 1.45 and low > 1.12 and b.size.x > 0.45:
			free = FREE_MANTLE * smoothstep(low + DRAPE, low, v[i].y) * smoothstep(0.10, 0.18, out.length())
		elif part == "mason_mantle" and top < 1.40 and b.size.x < 0.30:
			free = FREE_END * smoothstep(top - 0.03, low, v[i].y)                 # the end that hangs out of the knot
		if free < 0.02 or out.length() < 0.01:
			continue
		any = true
		out = out.normalized()
		var tang := Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2])
		var bin := n[i].cross(tang) * t[i * 4 + 3]
		c[i] = Color(slot / 8.0 + (1.0 / 32.0 if out.dot(n[i]) < 0.0 else 0.0), out.dot(tang) * 0.5 + 0.5, out.dot(bin) * 0.5 + 0.5, 1.0 - free)
	return any


## The middle of each trouser leg, in slabs of LEG_SLAB: a knee stands before a shin.
const LEG_SLAB := 0.04

static func _leg_slab(p: Vector3) -> Vector2i:
	return Vector2i(1 if p.x > 0.0 else -1, floori(p.y / LEG_SLAB))


static func _leg_axes(v: PackedVector3Array) -> Dictionary:
	var box := {}
	for p in v:
		if p.y < 0.30 or p.y > 0.85:
			continue
		var k := _leg_slab(p)
		box[k] = (box[k] as Rect2).expand(Vector2(p.x, p.z)) if box.has(k) else Rect2(Vector2(p.x, p.z), Vector2.ZERO)
	for k: Vector2i in box:
		box[k] = (box[k] as Rect2).get_center()
	return box


## From the axis of the arm to a place on the sleeve, square to it.
static func _off_arm(p: Vector3, limb: Vector4) -> Vector3:
	var up := (ARM[1] - ARM[0]).length()
	var on := ARM[0].lerp(ARM[1], limb.z / up) if limb.z < up else ARM[1].lerp(ARM[2], (limb.z - up) / (ARM[2] - ARM[1]).length())
	return p - Vector3(on.x * limb.w, on.y, on.z)


## Which piece of the mesh every vertex belongs to (corners at the same place are one).
static func _pieces(v: PackedVector3Array, ix: PackedInt32Array) -> PackedInt32Array:
	var ids := {}
	var up := PackedInt32Array()
	var of := PackedInt32Array()
	of.resize(v.size())
	for i in v.size():
		var key := Vector3i((v[i] * 5000.0).round())
		if not ids.has(key):
			ids[key] = up.size()
			up.append(up.size())
		of[i] = ids[key]
	for t in range(0, ix.size(), 3):
		for k in 2:
			var a := of[ix[t + k]]
			var b := of[ix[t + k + 1]]
			while up[a] != a:
				up[a] = up[up[a]]
				a = up[a]
			while up[b] != b:
				up[b] = up[up[b]]
				b = up[b]
			up[a] = b
	for i in v.size():
		var a := of[i]
		while up[a] != a:
			a = up[a]
		of[i] = a
	return of


## CUSTOM0: place in the fold map, and the way round the body in the vertex' tangent frame, as long as the folds are strong.
func _fold_bytes(v: PackedVector3Array, n: PackedVector3Array, t: PackedFloat32Array, at: PackedVector2Array, limbs: PackedVector4Array, fold: float) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(v.size() * 8)
	if fold <= 0.0:
		return out
	for i in v.size():
		var tang := Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2])
		var bin := n[i].cross(tang) * t[i * 4 + 3]
		var way := Vector3.UP.cross(n[i])                    # round the body, the way the map's x grows
		var k := fold
		k *= smoothstep(1.50, 1.45, v[i].y)                    # not on the collar
		k *= 1.0 - 0.6 * (1.0 - absf(limbs[i].x * 2.0 - 1.0))  # nor right across the seam of the sleeve
		k *= smoothstep(0.30, 0.42, v[i].y)                    # nor on shoes
		var f := Vector2(way.dot(tang), way.dot(bin))
		f = f.normalized() * k * clampf(way.length() * 2.0, 0.0, 1.0) if f.length() > 0.001 else Vector2.ZERO
		out.encode_half(i * 8, at[i].x)
		out.encode_half(i * 8 + 2, at[i].y)
		out.encode_half(i * 8 + 4, f.x)
		out.encode_half(i * 8 + 6, f.y)
	return out


## CUSTOM0 of a head: where it is in the rest pose, for the face to move (fighter_face.gdshaderinc). True if there is any of it.
static func _face_bytes(out: PackedByteArray, v: PackedVector3Array) -> bool:
	var any := false
	for i in v.size():
		if v[i].y < 1.485 or v[i].z < -0.01 or v[i].y > 1.72:
			continue
		out.encode_half(i * 8, v[i].x)
		out.encode_half(i * 8 + 2, v[i].y - 1.6)
		out.encode_half(i * 8 + 4, v[i].z)
		out.encode_half(i * 8 + 6, 1.0)
		any = true
	return any


## CUSTOM1: height / 2, way it faces (0 back .. 1 front), then of skin its sheen and thinness, of all else how far to the side it lies and `kind` of free edge.
func _own_bytes(v: PackedVector3Array, n: PackedVector3Array, limbs: PackedVector4Array, kind: PackedFloat32Array, skin: bool) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(v.size() * 4)
	for i in v.size():
		var sheen := Vector2(v[i].x + 0.5, kind[i])
		if skin:
			sheen = _skin(v[i], n[i], limbs[i])
		out[i * 4] = roundi(clampf(v[i].y * 0.5, 0.0, 1.0) * 255.0)
		out[i * 4 + 1] = roundi((n[i].z * 0.5 + 0.5) * 255.0)
		out[i * 4 + 2] = roundi(clampf(sheen.x, 0.0, 1.0) * 255.0)
		out[i * 4 + 3] = roundi(clampf(sheen.y, 0.0, 1.0) * 255.0)
	return out


static func _bump(d: float, wide: float) -> float:
	return exp(-(d / wide) * (d / wide))


## (sheen, thinness) of skin: oily brow, nose and lips, bright shoulders, dull cheeks and neck; light comes through ears and fingers.
static func _skin(p: Vector3, n: Vector3, limb: Vector4) -> Vector2:
	var x := absf(p.x)
	if limb.y > 0.0:
		return Vector2(0.30, 0.85 * limb.y)
	if limb.x > 0.3:
		return Vector2(0.55 - 0.25 * smoothstep(0.10, 0.45, limb.z), 0.0)
	if p.y < 1.50:                                           # neck, shoulders
		return Vector2(lerpf(0.16, 0.42, smoothstep(0.08, 0.16, x)) + 0.35 * _bump(p.y - 1.428, 0.012) * smoothstep(0.03, 0.05, p.z), 0.0)
	var front := smoothstep(0.02, 0.07, p.z)
	var s := 0.22
	s += 0.55 * _bump(x, 0.040) * _bump(p.y - 1.690, 0.020) * front             # brow
	s += 0.75 * _bump(x, 0.008) * _bump(p.y - 1.620, 0.026) * smoothstep(0.085, 0.10, p.z)      # bridge of the nose
	s += 0.80 * _bump(x, 0.011) * _bump(p.y - 1.598, 0.010) * smoothstep(0.09, 0.105, p.z)      # ... its tip
	s += 0.75 * _bump(x, 0.021) * _bump(p.y - 1.564, 0.009) * front              # lips
	s += 0.40 * _bump(x - 0.046, 0.014) * _bump(p.y - 1.626, 0.009) * front      # cheekbone
	s += 0.25 * _bump(x, 0.013) * _bump(p.y - 1.527, 0.011) * front              # chin
	s -= 0.16 * _bump(x - 0.042, 0.020) * _bump(p.y - 1.588, 0.020)              # cheek
	var ear := smoothstep(0.070, 0.079, x) * smoothstep(0.035, 0.015, p.z) * smoothstep(1.585, 1.600, p.y) * smoothstep(1.690, 1.665, p.y)
	return Vector2(s, ear * (0.7 + 0.3 * absf(n.x)))


## Which way the hair is combed at each vertex, in its tangent frame.
func _comb(v: PackedVector3Array, n: PackedVector3Array, t: PackedFloat32Array, c: PackedColorArray, slot: int, part: String) -> void:
	var who := part.get_slice("_", 0)
	for i in v.size():
		var f := Vector2.ZERO
		if CROWN.has(who):
			var tang := Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2])
			var d: Vector3 = v[i] - CROWN[who]
			f = Vector2(d.dot(tang), d.dot(n[i].cross(tang) * t[i * 4 + 3])).normalized()
		c[i] = Color(slot / 8.0, f.x * 0.5 + 0.5, f.y * 0.5 + 0.5)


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
	var c := PackedColorArray()          # what fighter_shadow.gdshader reads
	var away := PackedVector3Array()     # the way outwards, where it is free
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var ix := PackedInt32Array()
	for atlas: String in lumps:
		var l: Lump = lumps[atlas]
		var to := PackedInt32Array()
		to.resize(l.v.size())
		for i in l.v.size():
			var key := Vector3i((l.v[i] * 4000.0).round())
			var own := Color(l.own[i * 4 + 2] / 255.0, l.own[i * 4 + 3] / 255.0, l.own[i * 4] / 255.0, l.c[i].a)
			if not roundi(l.c[i].r * 8.0) in [1, 2, 3]:
				own.a = 1.0
			if at.has(key):
				to[i] = at[key]
				n[to[i]] += l.n[i]
				if own.a < c[to[i]].a:
					c[to[i]] = own
					away[to[i]] = _outwards(l, i)
				continue
			at[key] = v.size()
			to[i] = v.size()
			v.append(l.v[i])
			n.append(l.n[i])
			c.append(own)
			away.append(_outwards(l, i) if own.a < 1.0 else l.n[i])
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
		# round the throat the thinned-out mesh would span the hollow between jaw and collar bones and draw its own edge on the skin
		var throat := smoothstep(1.425, 1.46, v[i].y) * smoothstep(1.585, 1.55, v[i].y) * smoothstep(0.100, 0.085, Vector2(v[i].x, v[i].z).length())
		v[i] -= n[i] * lerpf(SHADOW_INSET, SHADOW_INSET_THROAT, throat)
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
	var n2 := PackedVector3Array()
	var c2 := PackedColorArray()
	var b2 := PackedInt32Array()
	var w2 := PackedFloat32Array()
	var ix2 := PackedInt32Array()
	for i in pick:
		if not nu.has(i):
			nu[i] = v2.size()
			v2.append(v[i])
			n2.append(away[i])
			c2.append(c[i])
			for k in 4:
				b2.append(b[i * 4 + k])
				w2.append(w[i * 4 + k])
		ix2.append(nu[i])
	var f := []
	f.resize(Mesh.ARRAY_MAX)
	f[Mesh.ARRAY_VERTEX] = v2
	f[Mesh.ARRAY_NORMAL] = n2
	f[Mesh.ARRAY_COLOR] = c2
	f[Mesh.ARRAY_BONES] = b2
	f[Mesh.ARRAY_WEIGHTS] = w2
	f[Mesh.ARRAY_INDEX] = ix2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f)
	var m: ShaderMaterial = _materials.get("shadow")
	if m == null:
		m = ShaderMaterial.new()
		m.resource_name = "shadow"
		m.shader = load(SHADER.replace("surface%s", "shadow"))
		m.set_meta("hem", true)
		_materials["shadow"] = m
	mesh.surface_set_material(0, m)
	return mesh


## What _hems wrote into COLOR of a vertex, as a direction again.
static func _outwards(l: Lump, i: int) -> Vector3:
	var tang := Vector3(l.t[i * 4], l.t[i * 4 + 1], l.t[i * 4 + 2])
	var tb := Vector2(l.c[i].g, l.c[i].b) * 2.0 - Vector2.ONE
	return tang * tb.x + l.n[i].cross(tang) * l.t[i * 4 + 3] * tb.y \
		+ l.n[i] * sqrt(maxf(1.0 - tb.length_squared(), 0.0)) * (-1.0 if fposmod(l.c[i].r * 8.0 + 0.08, 1.0) > 0.2 else 1.0)


# ------------------------------------------------------------------ materials

func _material(atlas: String, l: Lump) -> ShaderMaterial:
	var key := "%s#%s" % [atlas, l.open]
	if _materials.has(key):
		if l.hem:
			(_materials[key] as ShaderMaterial).set_meta("hem", true)
		if l.face:
			(_materials[key] as ShaderMaterial).set_meta("face", true)
		if l.folds:
			(_materials[key] as ShaderMaterial).set_meta("folds", true)
		return _materials[key]
	var m := ShaderMaterial.new()
	m.resource_name = atlas
	m.shader = load(SHADER % ("_open" if l.open else ""))
	m.set_shader_parameter("albedo_tex", _tex(atlas, "albedo"))
	m.set_shader_parameter("normal_tex", _tex(atlas, "normal"))
	m.set_shader_parameter("orm_tex", _tex(atlas, "orm"))
	m.set_shader_parameter("detail_tex", load("res://assets/characters/textures/fighter_detail.png"))
	m.set_shader_parameter("fold_tex", load("res://assets/characters/textures/fighter_folds.png"))
	m.set_shader_parameter("tint", PackedColorArray([Color(0.78, 0.6, 0.48), Color(0.3, 0.34, 0.46), Color(0.62, 0.5, 0.32),
		Color(0.86, 0.83, 0.77), Color(0.2, 0.16, 0.14), Color.WHITE]))
	if l.hem:
		m.set_meta("hem", true)
	if l.face:
		m.set_meta("face", true)
	if l.folds:
		m.set_meta("folds", true)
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
