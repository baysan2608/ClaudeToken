class_name IceFloorFX
extends VfxEffect
## The ice one can walk on: all of ArenaMap.sheets as one surface (shaders/ice_floor.gdshader), and the small ice that belongs to it, the crowns round
## feet that are held and the scratches of whoever slides (shaders/ice_bits.gdshader). Two draws, however many sheets there are. The meshes are cut
## once, while loading; during play only numbers change. It reads the rules and never tells them anything.
##
##   show_sheets(sheets, dt)       every drawn frame: ArenaMap.sheets as they are
##   told(event)                   freeze, ice_crack, ice_gone, feet_frozen
##   hold(feet)                    every drawn frame before it: where the held feet are, {actor id: [left, right]}
##   slide(who, at, vel, dt)       somebody moves on it

const MOST := 10                     # 6 whole ones (the rules) and those that are still breaking
const BITS := 28                     # crowns first, then scratches
const CROWNS := 4
const LIFT := 0.016                  # m over the water, where the soles are: more, and they sink in ...
const ON_STONE := 0.012              # ... and over the paving
const BREAK_S := 2.2                 # s until the last plate has thawed
const THAW_S := 0.55
const CROWN_S := 0.14
const HITS := 4                      # places where weight came down that are drawn at once
const CRACK_S := 0.05                # s in which a crack runs all its way
const SCRATCH_S := 5.0
const SCRATCH_M := 0.45
const PALE := Color(0.80, 0.92, 0.97)

var _ice: Array[Dictionary] = []     # {id, pos, r, on_pool, age, crack, melt, gone (0..1, < 0 whole), broken, y (where it is drawn)}
var _held := {}                      # actor id -> {left, t}
var _feet := {}                      # actor id -> [left foot, right foot]
var _last := {}                      # actor id -> where the next scratch begins
var _scratches: Array[Dictionary] = []
var _hits: Array[Dictionary] = []    # {id of the sheet, at, run 0..1}
var _hit := PackedVector4Array()
var _mm: MultiMesh
var _mat: ShaderMaterial
var _bits: MultiMesh
var _bits_mat: ShaderMaterial
var _floor: MultiMeshInstance3D
var _small: MultiMeshInstance3D
var _where := PackedVector4Array()


func _init() -> void:
	top_level = true
	_mat = VfxMaterials.make("ice_floor")
	_mat.set_shader_parameter("ice_tex", VfxTextures.tex("ice_detail"))
	_mat.render_priority = -8                 # over the water of the pool and the films on the floor, under everything that flies
	_bits_mat = VfxMaterials.make("ice_bits")
	_bits_mat.set_shader_parameter("ice_tex", VfxTextures.tex("ice_detail"))
	_bits_mat.render_priority = -7
	_floor = _many("Sheets", plates(), _mat, MOST)
	_mm = _floor.multimesh
	_small = _many("Bits", bits(), _bits_mat, BITS)
	_bits = _small.multimesh
	_where.resize(MOST)
	_hit.resize(HITS)
	reset()


func _many(nm: String, mesh: Mesh, m: ShaderMaterial, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func reset() -> void:
	_ice.clear()
	_held.clear()
	_feet.clear()
	_last.clear()
	_scratches.clear()
	_hits.clear()
	_mm.visible_instance_count = 0
	_bits.visible_instance_count = 0
	visible = false
	set_process(false)                        # (whoever holds it moves it on)


## The stone round the pool, where the ice has to end.
func court(a: ArenaMap) -> void:
	WadeFX.outline(_mat, a)


func is_playing() -> bool:
	return not (_ice.is_empty() and _held.is_empty() and _scratches.is_empty())


func _of(id: int) -> Dictionary:
	for s in _ice:
		if s.id == id and s.gone < 0.0:
			return s
	return {}


## Whether somebody at `p` stands on ice.
func under(p: Vector3) -> bool:
	for s in _ice:
		if s.gone < 0.0 and Vector2(p.x - s.pos.x, p.z - s.pos.z).length() < s.r:
			return true
	return false


func told(e: Dictionary) -> void:
	match String(e.type):
		"ice_crack":
			var s := _of(int(e.id))
			if not s.is_empty():
				_struck(int(e.id), e.at)
				_splinters(e.at, 3.0 + 4.0 * float(e.get("k", 0.5)), 2.0, 0.030)
		"ice_gone":
			_break_up(e)
		"feet_frozen":
			_held[int(e.actor)] = {"left": float(e.secs), "t": 0.0}


func show_sheets(sheets: Array, dt: float) -> void:
	var alive := {}
	for q: Dictionary in sheets:
		alive[int(q.id)] = true
		var s := _of(int(q.id))
		if s.is_empty():
			s = {"id": int(q.id), "pos": q.pos, "r": float(q.r), "on_pool": bool(q.on_pool), "age": 0.0, "crack": 0.0, "melt": 0.0, "gone": -1.0, "broken": false}
			_room()
			_ice.append(s)
			_mist(s)
		var crack := float(q.get("crack", 0.0))            # the part of `hurt` that is cracks; the rest is melted
		s.crack = move_toward(s.crack, crack, dt * 6.0)
		s.melt = move_toward(s.melt, maxf(float(q.get("hurt", 0.0)) - crack, 0.0), dt * 6.0)
		s.r = float(q.r)
	for s in _ice:
		if s.gone < 0.0 and not alive.has(s.id):        # nobody told how it went: it thaws
			s.gone = 0.0
	_step(dt)
	_draw()


## More than fit: the one that is furthest gone makes room.
func _room() -> void:
	while _ice.size() >= MOST:
		var worst := 0
		for i in _ice.size():
			if _ice[i].gone > _ice[worst].gone:
				worst = i
		_ice.remove_at(worst)


func _step(dt: float) -> void:
	for i in range(_ice.size() - 1, -1, -1):
		var s := _ice[i]
		s.age += dt
		if s.gone >= 0.0:
			s.gone += dt / (BREAK_S if s.broken else THAW_S)
			if s.gone >= 1.0:
				_ice.remove_at(i)
	for i in range(_scratches.size() - 1, -1, -1):
		_scratches[i].left -= dt / SCRATCH_S
		if _scratches[i].left <= 0.0 or not under(_scratches[i].at):
			_scratches.remove_at(i)
	for i in range(_hits.size() - 1, -1, -1):
		_hits[i].run = minf(_hits[i].run + dt / CRACK_S, 1.0)
		var s := _of(_hits[i].id)
		if s.is_empty() or (s.crack < 0.01 and _hits[i].run >= 1.0):       # broken, or frozen over
			_hits.remove_at(i)
	for a: int in _held.keys():
		var h: Dictionary = _held[a]
		h.t += dt
		h.left -= dt
		if h.left <= 0.0:
			for foot: Transform3D in _feet.get(a, []):
				var p := foot.origin
				p.y = _top_at(p)
				_splinters(p + Vector3(0, 0.08, 0), 5.0, 1.7, 0.075)          # a few chunks
			_held.erase(a)


## Each foot is a Transform3D: the ankle on the floor, its -z the way the toes point.
func hold(feet: Dictionary) -> void:
	_feet = feet


## Whose feet are held.
func holds() -> Array:
	return _held.keys()


## Whoever wades as the water turns hard still has his soles under it: the ice clasps him where it lies.
func _top_at(p: Vector3) -> float:
	for s in _ice:
		if s.gone < 0.0 and absf(s.pos.y - p.y) < 0.6 and Vector2(s.pos.x - p.x, s.pos.z - p.z).length() < s.r:
			return maxf(p.y, s.pos.y + LIFT)
	return p.y


## A new blow opens its own star; one beside an old star only makes that one longer.
func _struck(id: int, at: Vector3) -> void:
	for h in _hits:
		if h.id == id and (h.at as Vector3).distance_to(at) < 0.25:
			h.run = 0.4
			return
	if _hits.size() >= HITS:
		_hits.pop_front()
	_hits.append({"id": id, "at": at, "run": 0.0})


## Scratches lie end to end behind whoever slides.
func slide(who: int, at: Vector3, vel: Vector3, dt: float) -> void:
	var go := Vector3(vel.x, 0.0, vel.z)
	if go.length() < 1.6 or not under(at):
		_last.erase(who)
		return
	if not _last.has(who):
		_last[who] = at
		return
	var from: Vector3 = _last[who]
	var way := Vector3(at.x - from.x, 0.0, at.z - from.z)
	if way.length() < SCRATCH_M:
		return
	_last[who] = at
	if way.length() > 2.0 * SCRATCH_M + go.length() * dt:
		return                                      # (he was put there)
	if _scratches.size() >= BITS - CROWNS:
		_scratches.pop_front()
	_scratches.append({"at": from + way * 0.5, "dir": way.normalized(), "long": way.length(), "left": 1.0})
	var f := fields()
	for i in f.amount(2.0):
		f.puff(VfxFields.STEAM, at + f.in_disc(Vector3.UP) * 0.08 + Vector3(0, 0.03, 0), go * 0.25 + Vector3(0, 0.25, 0), 0.03, 0.13, 0.35, Color(0.86, 0.94, 1.0), 0.30, 3.0, 0.0)


func _draw() -> void:
	visible = is_playing()
	if not visible:
		_mm.visible_instance_count = 0
		_bits.visible_instance_count = 0
		return
	var c := VfxMaterials._court
	for k: String in ["sky_top", "sky_mid", "sky_low", "wall_c", "fill", "mirror"]:
		_mat.set_shader_parameter(k, c[k])
	var night := ArenaView.current_light == "night"          # not brighter than the paving in the light of the lamps
	if night:
		_mat.set_shader_parameter("mirror", float(c.mirror) * 0.28)
	_mat.set_shader_parameter("pale", 0.62 if night else 1.0)
	_bits_mat.set_shader_parameter("pale", 0.62 if night else 1.0)
	for i in _hits.size():
		var h := _hits[i]
		var s := _of(h.id)
		_hit[i] = Vector4(h.at.x, h.at.z, h.run, s.crack if not s.is_empty() else 0.0)
	_mat.set_shader_parameter("hit", _hit)
	_mat.set_shader_parameter("hits", _hits.size())
	_bits_mat.set_shader_parameter("fill", c.fill)
	var box := AABB()
	var whole := 0
	for s in _ice:
		whole += int(s.gone < 0.0 or s.broken)
	var above := 0
	var below := whole               # what thaws lies under what is new in the same place, or it hides that until it is gone
	for i in _ice.size():
		var s := _ice[i]
		var nth := above if s.gone < 0.0 or s.broken else below
		if s.gone < 0.0 or s.broken:
			above += 1
		else:
			below += 1
		var p: Vector3 = s.pos + Vector3(0.0, (LIFT if s.on_pool else ON_STONE) - 0.0010 * nth, 0.0)        # (of two that overlap the first one is drawn, not both)
		s.y = p.y
		_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(s.id) * 2.399), p))
		var gone: float = maxf(s.gone, 0.0) * (1.0 if s.broken else -1.0)
		_mm.set_instance_custom_data(i, Color(-s.melt if s.melt > 0.01 else s.age, maxf(s.crack, 0.5) if s.broken else s.crack, gone, s.r if s.on_pool else -s.r))
		_where[i] = Vector4(s.pos.x, s.pos.z, s.r * minf(s.age / 0.12, 1.0) - 0.30 * s.melt - (0.0 if s.broken else (s.r + 0.3) * maxf(s.gone, 0.0)), (-1.0 if float(s.gone) < 0.8 else 0.0) if s.broken else 1.0)
		var b := _around(p, float(s.r) * 1.3 + 0.3)
		box = b if i == 0 else box.merge(b)
	_mm.visible_instance_count = _ice.size()
	_mat.set_shader_parameter("sheet", _where)
	_mat.set_shader_parameter("sheets", _ice.size())
	_floor.custom_aabb = box
	_floor.visible = not _ice.is_empty()
	var n := 0
	for a: int in _held:
		for foot: Transform3D in _feet.get(a, []):
			if n >= CROWNS:
				break
			foot.origin.y = _top_at(foot.origin)
			# long as the boot is, thick where the freezing came from
			_bits.set_instance_transform(n, Transform3D(foot.basis.scaled_local(Vector3(0.80, 0.92 + 0.12 * (n % 2), 1.22)) * Basis(Vector3.UP, 0.5 + 2.6 * (n % 2)), foot.origin - foot.basis.z * 0.055))
			_bits.set_instance_custom_data(n, Color(1.0, minf(_held[a].t / CROWN_S, 1.0), 1.0, 0.13 * n))
			box = box.merge(_around(foot.origin, 0.5)) if box.has_volume() else _around(foot.origin, 0.5)
			n += 1
	for s in _scratches:
		var side: Vector3 = (s.dir as Vector3).cross(Vector3.UP)
		_bits.set_instance_transform(n, Transform3D(Basis(side * 0.30, Vector3.UP, -(s.dir as Vector3) * (s.long * 1.25)), s.at + Vector3(0.0, 0.004, 0.0)))
		_bits.set_instance_custom_data(n, Color(0.0, 1.0, s.left, float(n) * 0.17))
		n += 1
	_bits.visible_instance_count = n
	_small.visible = n > 0
	_small.custom_aabb = box


static func _around(p: Vector3, r: float) -> AABB:
	return AABB(p - Vector3(r, 0.5, r), Vector3(2.0 * r, 1.0, 2.0 * r))


# ---------------------------------------------------------------- what comes off it

func _splinters(at: Vector3, count: float, speed: float, size: float) -> void:
	fields().chip_burst(VfxFields.ICE, at + Vector3(0, 0.05, 0), Vector3.UP, count, speed, size, PALE, at.y, 1.1)


func _mist(s: Dictionary) -> void:
	var f := fields()
	for i in f.amount(7.0):
		var o := f.in_disc(Vector3.UP)
		f.puff(VfxFields.STEAM, s.pos + o * float(s.r) * 0.75 + Vector3(0, 0.06, 0), o * 0.9 + Vector3(0, 0.12, 0), 0.20, 0.65, 0.9, Color(0.84, 0.93, 1.0), 0.11, 2.2, -0.05)
	for i in f.amount(6.0):
		f.spark(VfxFields.MOTE, s.pos + f.in_disc(Vector3.UP) * float(s.r) + Vector3(0, 0.05, 0), Vector3(0, 0.8 + 0.6 * f.rng.randf(), 0), 0.011, 0.5 + 0.3 * f.rng.randf(), Color(0.80, 0.93, 1.0), 1.2, 2.0, 0.8)


func _break_up(e: Dictionary) -> void:
	var s := _of(int(e.id))
	if s.is_empty():
		return
	s.broken = String(e.get("why", "")) == "weight"
	s.gone = 0.0
	if not s.broken:
		return
	var f := fields()
	var at: Vector3 = s.pos
	_splinters(at, 16.0, 3.2, 0.055)
	if s.on_pool:
		f.droplet_burst(at + Vector3(0, 0.05, 0), Vector3.UP, 22.0, 3.4, at.y, 0.8, 0.026)
	for i in f.amount(9.0):
		var o := f.in_disc(Vector3.UP)
		f.puff(VfxFields.STEAM, at + o * float(s.r) * 0.7 + Vector3(0, 0.08, 0), o * 0.5 + Vector3(0, 0.18, 0), 0.26, 0.80, 0.8 + 0.4 * f.rng.randf(), Color(0.86, 0.94, 1.0), 0.13, 2.0, 0.0)


## Everything it can show at once, for one picture while loading.
func warm(at: Vector3) -> void:
	_ice.append({"id": 1, "pos": at, "r": 0.05, "on_pool": true, "age": 9.0, "crack": 0.0, "melt": 0.0, "gone": -1.0, "broken": false})
	_held[0] = {"left": 1.0, "t": 0.0}
	_feet = {0: [Transform3D(Basis(), at)]}
	_scratches.append({"at": at, "dir": Vector3.FORWARD, "long": 0.05, "left": 1.0})
	_draw()


# ---------------------------------------------------------------- the two meshes

static var _plates: ArrayMesh = null
static var _bits_mesh: ArrayMesh = null


## A disc of the size 1 broken into twelve plates; its rim is made of the straight breaks between eleven corners.
static func plates() -> ArrayMesh:
	if _plates != null:
		return _plates
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var rims: Array[Vector3] = []                 # half planes: normal x, z and distance
	for i in 11:
		var a := TAU * (i + rng.randf_range(-0.30, 0.30)) / 11.0
		rims.append(Vector3(cos(a), sin(a), rng.randf_range(0.88, 0.99)))
	var seeds: Array[Vector2] = []
	for i in 4:
		var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / 4.0
		seeds.append(Vector2(cos(a), sin(a)) * rng.randf_range(0.20, 0.42))
	for i in 8:
		var a := TAU * (i + 0.4 + rng.randf_range(-0.28, 0.28)) / 8.0
		seeds.append(Vector2(cos(a), sin(a)) * rng.randf_range(0.70, 0.95))
	var m := {"v": PackedVector3Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "col": PackedColorArray()}
	var tops := PackedInt32Array()
	var sides := PackedInt32Array()
	for i in seeds.size():
		var cell := PackedVector2Array([Vector2(-1.2, -1.2), Vector2(1.2, -1.2), Vector2(1.2, 1.2), Vector2(-1.2, 1.2)])
		for j in seeds.size():
			if j != i:
				var way := (seeds[j] - seeds[i]).normalized()
				cell = _clip(cell, way, way.dot((seeds[i] + seeds[j]) * 0.5))
		for q in rims:
			cell = _clip(cell, Vector2(q.x, q.y), q.z)
		if cell.size() < 3:
			continue
		var mid := Vector2.ZERO
		for p in cell:
			mid += p / cell.size()
		var by := Color(rng.randf(), rng.randf(), 0.0)
		var centre := _corner(m, rims, mid, mid, 0.0, 1.0, by)
		for k in cell.size():
			var p := cell[k]
			var q := cell[(k + 1) % cell.size()]
			if p.distance_to(q) < 1e-4:
				continue
			var half := (p + q) * 0.5
			by.b = 0.0
			for w in rims:
				if absf(Vector2(w.x, w.y).dot(half) - w.z) < 1e-3:
					by.b = 1.0
			var seam := 0.35 if by.b > 0.5 else 0.0            # cracks only between plates; along the rim it is the frost that shows the edge
			var out := Vector3(half.x - mid.x, 0.0, half.y - mid.y)
			var parts := maxi(1, ceili(p.distance_to(q) / 0.22))
			for z in parts:
				var a := p.lerp(q, float(z) / parts)
				var b := p.lerp(q, float(z + 1) / parts)
				_tri(tops, m.v, centre, _corner(m, rims, a, mid, 0.0, seam, by), _corner(m, rims, b, mid, 0.0, seam, by), Vector3.UP)
				var ta := _corner(m, rims, a, mid, 0.0, 1.0, by)
				var tb := _corner(m, rims, b, mid, 0.0, 1.0, by)
				var ba := _corner(m, rims, a, mid, -1.0, 1.0, by)
				var bb := _corner(m, rims, b, mid, -1.0, 1.0, by)
				_tri(sides, m.v, ta, ba, tb, out)
				_tri(sides, m.v, tb, ba, bb, out)
	tops.append_array(sides)                      # tops first: what lies behind them is not drawn
	_plates = _mesh(m.v, PackedVector3Array(), m.uv, m.uv2, m.col, tops)
	return _plates


static func _corner(m: Dictionary, rims: Array[Vector3], p: Vector2, mid: Vector2, y: float, seam: float, by: Color) -> int:
	var rim := 9.0
	for q in rims:
		rim = minf(rim, q.z - Vector2(q.x, q.y).dot(p))
	m.v.append(Vector3(p.x, y, p.y))
	m.uv.append(mid)
	m.uv2.append(Vector2(seam, maxf(rim, 0.0)))
	m.col.append(by)
	return m.v.size() - 1


static func _tri(to: PackedInt32Array, v: PackedVector3Array, a: int, b: int, c: int, out: Vector3) -> void:
	var front := (v[c] - v[a]).cross(v[b] - v[a]).dot(out) > 0.0
	to.append(a)
	to.append(b if front else c)
	to.append(c if front else b)


static func _clip(poly: PackedVector2Array, nrm: Vector2, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := nrm.dot(a) - d
		var db := nrm.dot(b) - d
		if da <= 0.0:
			out.append(a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out


## A rough collar round a boot, thicker on one side, and a flat strip, in one mesh: the shader folds away the one that is not wanted.
static func bits() -> ArrayMesh:
	if _bits_mesh != null:
		return _bits_mesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	const N := 13
	var ring: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in N:
		var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / N
		var o := Vector3(cos(a), 0.0, sin(a))
		var more := 0.5 + 0.5 * cos(a)                 # 1 on the side the freezing came from
		var tall := rng.randf_range(0.105, 0.145) + 0.045 * more
		ring[0].append(o * (rng.randf_range(0.165, 0.215) + 0.055 * more) + Vector3(0, 0.002, 0))          # runs out into the frozen floor
		ring[1].append(o * (rng.randf_range(0.118, 0.140) + 0.030 * more) + Vector3(0, tall * rng.randf_range(0.30, 0.45), 0))
		ring[2].append(o * (rng.randf_range(0.095, 0.115) + 0.018 * more) + Vector3(0, tall, 0))
		ring[3].append(o * 0.030 + Vector3(0, tall * 0.55 + 0.075, 0))
	for i in N:
		var k := (i + 1) % N
		for h in 3:
			for t: Array in [[ring[h][i], ring[h][k], ring[h + 1][i]], [ring[h][k], ring[h + 1][k], ring[h + 1][i]]]:
				var nn := ((t[1] - t[0]) as Vector3).cross(t[2] - t[0]).normalized()
				if nn.dot((t[0] as Vector3) * Vector3(1, 0, 1) + Vector3(0, 0.05, 0)) < 0.0:
					nn = -nn
				for p: Vector3 in t:
					idx.append(v.size())
					v.append(p)
					n.append(nn)
					uv.append(Vector2(0.0, clampf(p.y / 0.17, 0.0, 1.0)))
					col.append(Color(1, 0, 0))
	var at := v.size()
	for z: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		v.append(Vector3(z.x - 0.5, 0.0, z.y - 0.5))
		n.append(Vector3.UP)
		uv.append(z)
		col.append(Color(0, 0, 0))
	idx.append_array(PackedInt32Array([at, at + 1, at + 2, at + 1, at + 3, at + 2]))
	_bits_mesh = _mesh(v, n, uv, PackedVector2Array(), col, idx)
	return _bits_mesh


static func _mesh(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, uv2: PackedVector2Array, col: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	if n.is_empty():
		n.resize(v.size())
		n.fill(Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	if not uv2.is_empty():
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
