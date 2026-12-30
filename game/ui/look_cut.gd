class_name LookCut
extends RefCounted
## How a set of the Look page is worn, made out of the clothes that are in the game's model: a sash tied short, wraps in the colour of the element, a shoulder
## cloth. Only the player's own mesh is rebuilt (once per cut, then kept), with the surfaces and materials it had, so nobody draws more for it.
##
##   short      the two ends of the sash are tucked in
##   bound      the forearms are wrapped in the cloth of the sash, which has the colour of the element; the shins keep the colour of the wraps
##   shoulders  a shoulder cloth in the colour of the wraps, cut like the Warden's
##   mantle     a wide mantle over both shoulders and two panels at the hips, cut like the Mason's, in the colour of the wraps
##   legs       trousers, the cloth at the side and shoes in the colour of the wraps

const BODY := "outfit_player_body"
const CLOTH_FROM := "outfit_warden_body"
const MANTLE_FROM := "outfit_mason_body"
const PLAIN := &"look_plain"            # meta of the mesh instance: the mesh it came with
const SLOT := {"accent": 63.0 / 255.0, "wraps": 95.0 / 255.0}      # COLOR.r of a vertex names its tint (FighterView.SLOTS)
const CUSTOM := (7 << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (7 << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (7 << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT) | (7 << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)

static var _made := {}                  # "short,bound" -> ArrayMesh


static func wear(f: FighterView, cut: Array) -> void:
	var body := _mesh(f, BODY)
	if body == null:
		return
	if not body.has_meta(PLAIN):
		if cut.is_empty():
			return
		body.set_meta(PLAIN, body.mesh)
	var want: Mesh = body.get_meta(PLAIN)
	if not cut.is_empty():
		var key := ",".join(cut)
		if not _made.has(key):
			_made[key] = make(body, _mesh(f, MANTLE_FROM if "mantle" in cut else CLOTH_FROM), cut)
		want = _made[key]
	if body.mesh != want:
		body.mesh = want


static func _mesh(f: FighterView, called: String) -> MeshInstance3D:
	for m in f._outfit_meshes:
		if String(m.name) == called:
			return m
	return null


static func make(body: MeshInstance3D, other: MeshInstance3D, cut: Array) -> ArrayMesh:
	var from: ArrayMesh = body.get_meta(PLAIN) if body.has_meta(PLAIN) else body.mesh
	var out := ArrayMesh.new()
	for i in from.get_surface_count():
		var called := from.surface_get_material(i).resource_name
		var a := from.surface_get_arrays(i)
		var lods := _lods(from, i)
		if called == "trim":
			var parts := _parts(a, body.skin)
			if "bound" in cut:
				_dye(a, parts, ["forearm.L", "forearm.R"], SLOT.accent)
			if "short" in cut:
				var tails := {}
				for p: Dictionary in parts:
					if p.bones.keys().any(func(b: String) -> bool: return b.begins_with("sash_tail")):
						tails.merge(p.at)
				a[Mesh.ARRAY_INDEX] = _without(a[Mesh.ARRAY_INDEX], tails)
				for k: float in lods:
					lods[k] = _without(lods[k], tails)
		elif called == "cloth" and "legs" in cut:
			_dye(a, _parts(a, body.skin), ["thigh.L", "thigh.R", "foot.L", "foot.R"], SLOT.wraps)
		elif called == "outfit_a":
			if "legs" in cut:              # the cloth that hangs at the side, not the jacket, which reaches as far down
				_dye(a, _parts(a, body.skin).filter(func(p: Dictionary) -> bool: return not p.bones.has("spine")), ["thigh.L", "thigh.R"], SLOT.wraps)
			if "shoulders" in cut and other != null:
				_add_cloth(a, lods, other)
			if "mantle" in cut and other != null:
				_add_cloth(a, lods, other, ["thigh.L", "thigh.R"])
		var fmt := from.surface_get_format(i) & CUSTOM
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods, fmt)
		out.surface_set_material(i, from.surface_get_material(i))
		out.surface_set_name(i, from.surface_get_name(i))
	return out


## The coarser meshes that came with the model: {edge length: indices}.
static func _lods(m: ArrayMesh, i: int) -> Dictionary:
	var out := {}
	for l: Dictionary in RenderingServer.mesh_get_surface(m.get_rid(), i).get("lods", []):
		var raw: PackedByteArray = l.index_data
		var idx := PackedInt32Array()
		if m.surface_get_array_len(i) <= 65536:
			idx.resize(raw.size() / 2)
			for k in idx.size():
				idx[k] = raw.decode_u16(k * 2)
		else:
			idx = raw.to_int32_array()
		out[float(l.edge_length)] = idx
	return out


## The pieces of cloth of a surface, welded where their seams meet: [{at: {vertex: true}, bones: {name: true}}].
static func _parts(a: Array, skin: Skin) -> Array[Dictionary]:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var up := PackedInt32Array()
	up.resize(v.size())
	var seen := {}
	for i in v.size():
		up[i] = seen.get_or_add(Vector3i((v[i] * 20000.0).round()), i)
	for t in range(0, idx.size(), 3):
		var r := _root(up, idx[t])
		for k in [1, 2]:
			up[_root(up, idx[t + k])] = r
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var each := bones.size() / v.size()
	var by := {}
	for i in v.size():
		var p: Dictionary = by.get_or_add(_root(up, i), {"at": {}, "bones": {}})
		p.at[i] = true
		for k in each:
			if weights[i * each + k] > 0.3:
				p.bones[String(skin.get_bind_name(bones[i * each + k]))] = true
	var out: Array[Dictionary] = []
	out.assign(by.values())
	return out


static func _root(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i


## What is wrapped round these bones takes another tint. The thin cords below the knee and the soles stay as they are.
static func _dye(a: Array, parts: Array[Dictionary], bones: Array, slot: float) -> void:
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	for p in parts:
		if (p.at as Dictionary).size() < 250 or not (p.bones as Dictionary).keys().any(func(b: String) -> bool: return b in bones):
			continue
		for i: int in p.at:
			c[i].r = slot
	a[Mesh.ARRAY_COLOR] = c


static func _without(idx: PackedInt32Array, gone: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if not gone.has(idx[t]):
			out.append_array(idx.slice(t, t + 3))
	return out


## The largest piece of the other's surface of the same material, put on over the jacket.
## `with`: and every piece that hangs on one of these bones.
static func _add_cloth(a: Array, lods: Dictionary, other: MeshInstance3D, with: Array = []) -> void:
	for i in other.mesh.get_surface_count():
		if other.mesh.surface_get_material(i).resource_name != "outfit_a":
			continue
		var b := other.mesh.surface_get_arrays(i)
		var big := {}
		for p in _parts(b, other.skin):
			if (p.at as Dictionary).size() > big.size():
				big = p.at
		if not with.is_empty():
			big = big.duplicate()
			for p in _parts(b, other.skin):
				if (p.bones as Dictionary).keys().any(func(n: String) -> bool: return n in with):
					big.merge(p.at)
		var base := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var n := (b[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var put := {}                    # vertex there -> vertex here
		for k: int in big:
			put[k] = base + put.size()
		for ch in Mesh.ARRAY_MAX:
			if ch == Mesh.ARRAY_INDEX or a[ch] == null or b[ch] == null:
				continue
			var mine: Variant = a[ch]
			var each: int = b[ch].size() / n
			for k: int in big:
				mine.append_array(b[ch].slice(k * each, (k + 1) * each))
			a[ch] = mine
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for k in range(base, c.size()):
			c[k].r = SLOT.wraps
		a[Mesh.ARRAY_COLOR] = c
		var theirs := _lods(other.mesh, i)
		var steps := theirs.keys()
		steps.sort()
		var at := 0
		a[Mesh.ARRAY_INDEX] = _with(a[Mesh.ARRAY_INDEX], b[Mesh.ARRAY_INDEX], put)
		var mine_steps := lods.keys()
		mine_steps.sort()
		for k: float in mine_steps:
			lods[k] = _with(lods[k], theirs[steps[mini(at, steps.size() - 1)]] if not steps.is_empty() else b[Mesh.ARRAY_INDEX], put)
			at += 1
		return


static func _with(idx: PackedInt32Array, more: PackedInt32Array, put: Dictionary) -> PackedInt32Array:
	var out := idx.duplicate()
	for t in range(0, more.size(), 3):
		if put.has(more[t]):
			for k in 3:
				out.append(put[more[t + k]])
	return out
