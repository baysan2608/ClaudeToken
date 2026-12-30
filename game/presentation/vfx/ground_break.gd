class_name GroundBreak
extends MultiMeshInstance3D
## The paving torn open where a stone or a guard wall comes out of it: a hole with depth, drawn by the floor's own shader
## (env_ground_pits.gdshaderinc), and round it the flagstones that lay there, broken along the rim and turned up about their outer joints
## (ground_slab.gdshader). The rules know a flat floor; this is only drawn.
##
##   rip(at, k)                       a stone of k times the usual size leaves the floor at `at`
##   trench(at, right, width)         a guard wall rises along `right`
##   widen(at)                        a heave gathers more stone out of the floor below the hands: the hole there tears wider, or one opens
##   furrow(at, dir, way)             a sent wall ploughs off from `at`: one opening that grows with it. plough(hole, m) says how far it has come
##   score(at, dir, half)             what the foot of that wall scrapes over the paving, as wide as it is, opening or not. scrape(it, m)
##   bow(at, dir, way, half)          the flagstones before that foot, which buckle up as it comes and go down under it. shove(it, foot)
##
## Owned by VfxFields. All answer false where the paving cannot open (water, metal, a ledge, beside a wall): the caller leaves its flat marks.
## Nothing is made in a fight: every slab is an instance of one prism whose six corners lie in the instance data, so the flagstones that are
## really there can be cut to the rim in a few hundred steps. One draw (and its shadow draws) for all holes together.

const MAX := 6                       # holes at a time, those that are closing included; as PITS in the shader ...
const PIECES := 20                   # ... PIT_BOXES: flagstones and slabs of one opening. A hole takes BOXES at most, only a furrow all of them ...
const BOXES := 12
const THICK := 0.06                  # ... and SLAB: m
const LIFE := 16.0                   # s a hole stays
const SINK := 2.4                    # s it takes to close
const HURRY := 1.0                   # s if its place is needed
const RADIUS := 0.45                 # m, of the hole a shot leaves
const TRENCH := 0.36                 # m, half the width of the one a wall leaves
const STRETCH := 3.6                 # how much longer than wide that is
const WIDER := 1.4                   # a heave gathers more: so much wider the hole tears
const APART := 0.8                   # m: a wall raised again so near to its trench opens that one again
const CLEAR := 0.30                  # m between a hole and anything that stands on the floor
const SPAN := 0.46                   # m beyond the hole up to which flagstones come loose; what lies further cracks off and stays
const HIGH := 0.20                   # m: no corner stands higher, or a slab could hide a stone
const EDGE := 0.12                   # m: no shorter edge, no narrower piece
const TILTS: Array[float] = [5.5, 12.5, 19.5]      # degrees, and up to 2 more; two that lie side by side never get the same, or they read as one plate
const NOTCH := Vector2(0.06, 0.26)   # rad: a crack between two pieces of a flagstone gapes towards the hole by so much on either side
const ROUND := Vector2i(5, 9)        # slabs round a hole, at least and at most
const ALONG := Vector2i(8, 12)       # ... and along a trench
const FURROW := 0.40                 # m, half the width of what a wall ploughs
const FURROW_THIN := 0.25            # ... where there is no room for that
const FURROW_DEEP := 0.13            # m under the paving's bed: ploughed, not dug
const FURROW_MIN := 0.7              # m: with less way than that before it there is none
const BESIDE: Array[float] = [0.0, 0.25, -0.25, 0.5, -0.5, 0.75, -0.75]     # m off the middle of the wall where it may lie: always under its foot
const FURROW_TILTS: Array[float] = [13.0, 19.0, 25.0]      # degrees: what is ploughed out stands steeper than what a stone leaves
const SCORES := 4                    # scraped strips at a time
const BOWS := 2                      # walls that push paving before them at a time ...
const BOW_PIECES := 14               # ... and slabs that stand up before one of them
const BOW_HIGH := 0.38               # m: no higher, he behind it must be seen
const BOW_REACH := Vector2(0.25, 0.95)      # m before the foot within which a slab comes up: there it stands highest, here it begins
const AHEAD := 0.50                  # m before the wall's middle at which a flagstone gives way: just before its foot
const POP := 0.16                    # s in which a slab beside a furrow comes up

## The flagstones of the 4 m tile in quarter metres (x, z, width, depth), as tools/textures laid them out: printed by
## bake/paving_joints.py. The joints on the floor are these lines.
const JOINTS := {
	"flagstone": "0054 5043 9053 e023 5322 7332 a343 e323 0442 4411 4533 7533 0644 a644 e622 4823 6822 8822 e822 0a44 6a54 ba23 da23 fa11 4b23 fb11 fc11 bd33 ed23 0e22 2e22 4e32 7e22 9e22",
	"yard": "0022 2023 4021 6021 8023 a023 c012 d012 e023 4122 6122 0212 1212 c223 2322 4332 7322 9332 e322 0422 2532 5542 9532 c521 e522 0622 c622 2742 6742 a723 e722 0822 c822 2922 4942 8923 e922 0a21 aa32 da12 0b23 2b42 6b22 eb22 8c32 bc22 dc12 2d42 6d22 ed22 0e22 8e22 ae32 de12 2f21 4f21 6f21 ef21"}
const TILE := 4.0
const SHADERS: Array[String] = ["ground_slab_low", "ground_slab_mid", "ground_slab"]


class Hole:
	var at := Vector3.ZERO
	var radius := 0.0                # m
	var half := 0.0                  # m, half the length of the line it lies on
	var yaw := 0.0
	var age := 0.0
	var from := 0.0                  # how far open it was when it was torn (again) ...
	var was := 0.0                   # ... and how wide (m)
	var grow := 0.10                 # s
	var hop := 0.0                   # m the slabs are thrown up
	var sinks := INF                 # the age at which it begins to close ...
	var sink_s := SINK               # ... and how long that takes
	var boxes: Array[Rect2] = []
	var slabs: Array[Dictionary] = []   # {poly, out, off, angle, lean, gap, hop ...} as _add leaves them
	# of a furrow only: `at` and `half` grow with it; its boxes and slabs lie in the order in which they give way
	var start := Vector3.INF
	var dir := Vector3.ZERO
	var way := 0.0                   # m it can grow to
	var gone := 0.0                  # m ploughed
	var due := PackedFloat32Array()  # m at which box k goes ...
	var up := PackedFloat32Array()   # ... slab k, and its age when it did (-1: not yet)
	var born := PackedFloat32Array()
	var open := 0                    # boxes that are off
	var lead := 0.0                  # m the wall goes before it comes to where this begins
	var mate := -1                   # the slot of the trench it comes out of: their bowls are one

	func is_furrow() -> bool:
		return start != Vector3.INF

	func openness() -> float:
		var u := clampf(age / grow, 0.0, 1.0)
		return lerpf(from, 1.0, 1.0 - pow(1.0 - u, 3.0)) * (1.0 - smoothstep(0.0, 1.0, (age - sinks) / sink_s))

	func wide() -> float:
		return lerpf(was, radius, 1.0 - pow(1.0 - clampf(age / grow, 0.0, 1.0), 3.0))

	func closing() -> bool:
		return age >= sinks

	func moving() -> bool:
		return age < 0.8 or closing() or not born.is_empty() and born[-1] < 0.0 and sinks > age + LIFE - 0.5 or _popping()

	func _popping() -> bool:
		for b in born:
			if b >= 0.0 and age - b < POP * 3.0:
				return true
		return false


## A strip of paving scraped by something heavy that was pushed over it.
class Score:
	var at := Vector2.ZERO
	var dir := Vector2.RIGHT
	var half := 1.0                  # m
	var long := 0.0
	var age := 0.0


## The paving before the foot of a wall that slides.
class Bow:
	var start := Vector2.ZERO
	var dir := Vector2.RIGHT
	var foot := 0.0                  # m from there: how far the foot has come
	var slabs: Array[Dictionary] = []   # as those of a hole, with `due`: m from the start to its near edge, `far` to its far one
	var on := {}                     # index of a slab that stands up -> its instance
	var over := -1.0                 # s since it stopped, -1: it goes


var map: ArenaMap = null             # as VfxFields.map
var paving: ShaderMaterial = null    # the floor's material (ArenaView.paving), or null: then there is nothing to open
var _set := "flagstone"
var _mat: ShaderMaterial
var _holes: Array[Hole] = []         # by slot; null: free
var _quality := -1
var _shader_of: Shader = null
var _like := PackedStringArray()     # what the slabs' shader has in common with the floor's
var _stones := {}                    # set -> Array[Rect2] of the tile, m
var broke := -1                      # the drawn frame in which the last hole opened: work enough for that one
var _squares := {}                   # set -> for each square of the tile the flagstones that touch it (_tile_at)
const SQUARES := 8
var _rng := RandomNumberGenerator.new()
var _still := false                  # nothing to tell the shaders
var _pit_at := PackedVector4Array()
var _pit_way := PackedVector4Array()
var _pit_box := PackedVector4Array()
var _pit_boxes := PackedInt32Array()
var _pit_mate := PackedInt32Array()
var _pit_dig := PackedFloat32Array()
var _pit_now := PackedVector4Array()
var _scores: Array[Score] = []       # by slot; null: free
var _score_at := PackedVector4Array()
var _score_how := PackedVector4Array()
var _bows: Array[Bow] = []


func _init() -> void:
	name = "GroundBreak"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	custom_aabb = AABB(Vector3(-20, -1, -20), Vector3(40, 3, 40))
	_holes.resize(MAX)
	_pit_at.resize(MAX)
	_pit_way.resize(MAX)
	_pit_now.resize(MAX + 1)         # the last one is for what stands up before a sliding wall
	_pit_now[MAX] = Vector4(1, 0, 1, 0)
	_scores.resize(SCORES)
	_score_at.resize(SCORES)
	_score_how.resize(SCORES)
	_bows.resize(BOWS)
	_pit_boxes.resize(MAX)
	_pit_mate.resize(MAX)
	_pit_dig.resize(MAX)
	_pit_box.resize(MAX * PIECES)
	for nm: String in JOINTS:
		var all: Array[Rect2] = []
		for s in (JOINTS[nm] as String).split(" "):
			all.append(Rect2(s.substr(0, 1).hex_to_int(), s.substr(1, 1).hex_to_int(), s.substr(2, 1).hex_to_int(), s.substr(3, 1).hex_to_int()))
			all[-1].position *= 0.25
			all[-1].size *= 0.25
		_stones[nm] = all
		_squares[nm] = _sorted(all)          # now, behind the cover: 3 ms at the first blow otherwise
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = _prism()
	multimesh.instance_count = MAX * PIECES + BOWS * BOW_PIECES
	_mat = ShaderMaterial.new()
	_mat.render_priority = 0
	material_override = _mat
	warm()


## One slab under the floor until clear(): its pipelines compile with those of the other effects (VfxPool.prewarm). A change of quality is taken up here,
## behind the cover, and not in the middle of a fight.
func warm() -> void:
	if _quality != VfxMaterials.quality:
		_quality = VfxMaterials.quality
		_mat.shader = VfxMaterials.shader(SHADERS[clampi(_quality, 0, 2)])
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _quality >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shader_of = null
	_follow()
	_put(0, 0, PackedVector2Array([Vector2(0, 0), Vector2(0, 0.2), Vector2(0.2, 0.2), Vector2(0.2, 0)]), 0.0, 0.2, 0.1, -0.5, 0.0, 0.0, 0.0)
	_pit_now[0] = Vector4(1, 0, 1, 0)
	_mat.set_shader_parameter("pit_now", _pit_now)
	multimesh.visible_instance_count = 1
	visible = true


func _process(_dt: float) -> void:
	_follow()


## The floor may be another one since the last picture (a new court, another light, another quality).
func _follow() -> void:
	var now: Dictionary = ArenaView.paving
	if now.is_empty():
		return
	var m := now.material as ShaderMaterial
	if m == paving and m.shader == _shader_of:
		return
	if m != paving:
		clear()
	paving = m
	_shader_of = m.shader
	_set = now.set
	_like = PackedStringArray()
	for u: Dictionary in _mat.shader.get_shader_uniform_list():
		if not String(u.name).begins_with("pit_") and not String(u.name).begins_with("score"):
			_like.append(u.name)
	_same_face()
	_tell()


## The slabs look as the floor does. A court that is built in steps gets its baked maps after its material: asked again with every hole.
func _same_face() -> void:
	for nm in _like:
		var v: Variant = paving.get_shader_parameter(nm)
		if v != _mat.get_shader_parameter(nm):
			_mat.set_shader_parameter(nm, v)


func clear() -> void:
	for i in MAX:
		_holes[i] = null
	_scores.fill(null)
	for k in BOWS:
		_drop_bow(k)
	multimesh.visible_instance_count = 0
	visible = false
	_tell()
	_still = true


func count() -> int:
	return _holes.reduce(func(n: int, h: Hole) -> int: return n + int(h != null), 0)


## The open holes, for tests: slot -> Hole or null.
func holes() -> Array[Hole]:
	return _holes


# ---------------------------------------------------------------- opening

## A stone `k` times the size of a shot's comes out of the floor.
func rip(at: Vector3, k: float = 1.0) -> bool:
	var r := RADIUS * clampf(k, 0.75, WIDER)
	var near := _near(at, r * 0.9)
	if near >= 0:
		_again(near)                 # the same place once more: what lies loose jumps, no second hole
		return true
	return _open(at, r, 0.0, 0.0, 0.10, 0.10) >= 0


## A guard wall of this width (m) rises at `at` along `right`.
func trench(at: Vector3, right: Vector3, width: float) -> bool:
	var yaw := atan2(right.z, right.x)
	var half := maxf(TRENCH * (STRETCH - 1.0), width * 0.5 - TRENCH * 0.7)
	var slot := -1
	for i in MAX:
		var h := _holes[i]
		if h != null and h.half > 0.0 and not h.is_furrow() and Vector2(h.at.x - at.x, h.at.z - at.z).length() < APART:
			slot = i
	if slot >= 0:
		var h := _holes[slot]
		var off := at - h.at
		var across := absf(off.x * -sin(h.yaw) + off.z * cos(h.yaw))
		if absf(angle_difference(h.yaw, yaw)) < 0.35 and across < 0.30 or absf(absf(angle_difference(h.yaw, yaw)) - PI) < 0.35 and across < 0.30:
			_again(slot)
			return true
	return _open(at, TRENCH, half, yaw, 0.16, 0.05, slot) >= 0


## More stone comes up to the hands above `at` (a point of the floor): the hole there tears wider, however long ago it was torn. Where there is none,
## because the stone in the hands had lain loose, one opens.
func widen(at: Vector3) -> bool:
	var i := _near(at, RADIUS * WIDER)
	if i < 0:
		return _open(at, RADIUS, 0.0, 0.0, 0.10, 0.10) >= 0
	var h := _holes[i]
	if h.half > 0.0 or h.radius >= RADIUS * WIDER - 0.01 or _open(h.at, minf(h.radius * WIDER, RADIUS * WIDER), 0.0, 0.0, 0.14, 0.09, i) < 0:
		_again(i)                    # a trench, or as wide as it gets, or no room for more
	return true


## Where along the way of a sent wall the paving can be ploughed: the longest free stretch, in the middle of the wall if it may be, or else beside it
## and still under its foot, or narrower. {long, lead: m the wall goes before it, off: m to its right, half}. {} if there is none.
func _stretch(at: Vector3, dir: Vector3, way: float) -> Dictionary:
	var side := Vector3(-dir.z, 0.0, dir.x)
	var best := {}
	for r: float in [FURROW, FURROW_THIN]:
		for off: float in BESIDE if r == FURROW else BESIDE.slice(0, 5):
			var from := 0.0
			var s := 0.0
			while true:
				var ok := s <= way + 0.001 and has_room(at + side * off + dir * s, r)
				if not ok or s + 0.25 > way + 0.001:
					var long := (s if ok else s - 0.25) - from
					var worth := long * (1.0 if r == FURROW else 0.75) - 0.5 * from - 0.5 * absf(off)
					if long >= FURROW_MIN and (best.is_empty() or worth > float(best.worth)):
						best = {"long": long, "lead": from, "off": off, "half": r, "worth": worth}
					if s + 0.25 > way + 0.001:
						break
					from = s + 0.25
				s += 0.25
			if r == FURROW and off == 0.0 and not best.is_empty() and float(best.long) > way - 0.3:
				return best              # nothing in the way: as nearly always
	return best


## A guard wall is sent off from `at` along `dir` and has `way` metres before it. What it will tear up is laid out now, as far as the paving goes and
## nothing stands in the way, and given over by plough(). null: there is no paving to open.
func furrow(at: Vector3, dir: Vector3, way: float) -> Hole:
	if paving == null:
		return null
	dir = Vector3(dir.x, 0.0, dir.z).normalized()
	var yaw := atan2(dir.z, dir.x)
	var where := _stretch(at, dir, way)
	if where.is_empty():
		return null
	var long: float = where.long
	var wide: float = where.half
	var lead: float = where.lead
	at += dir * lead + Vector3(-dir.z, 0.0, dir.x) * float(where.off)
	_same_face()
	_rng.seed = hash(Vector3i((at * 50.0).round())) ^ int(yaw * 100.0)
	var c := Vector2(at.x, at.z)
	var d := Vector2(dir.x, dir.z)
	var laid := _loose_stones(c + d * long * 0.5, wide, long * 0.5, yaw, -1, 64)
	var boxes: Array[Rect2] = laid[0]
	var from: Array[Vector2] = laid[1]
	var order := range(boxes.size())
	var due := func(i: int) -> float: return maxf((from[i] - c).dot(d) - AHEAD, -lead)
	order.sort_custom(func(a: int, b: int) -> bool: return due.call(a) < due.call(b))
	order.resize(mini(order.size(), PIECES))
	if order.is_empty():
		return null
	var h := Hole.new()
	h.start = Vector3(at.x, 0.0, at.z)
	h.dir = dir
	h.way = long if order.size() == boxes.size() else minf(long, float(due.call(order[-1])) + AHEAD)
	h.at = h.start
	h.lead = lead
	h.radius = wide
	h.was = wide * 0.6
	h.half = 0.01
	h.yaw = yaw
	h.grow = 0.12
	h.sinks = LIFE
	var slabs: Array[Dictionary] = []
	for i: int in order:
		h.boxes.append(boxes[i])
		h.due.append(due.call(i))
		var was := slabs.size()
		for p in _pieces(boxes[i], from[i], c + d * long * 0.5, wide, long * 0.5, d, d.orthogonal()):
			_add(slabs, boxes[i], p[0], p[1])
		for k in range(was, slabs.size()):
			slabs[k]["due"] = due.call(i)
	slabs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.area > b.area)
	slabs.resize(mini(slabs.size(), PIECES))
	slabs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.due < b.due)
	# pushed out and on: no two that follow each other the same, and none higher than the slabs of a hole
	var last := {}
	for s in slabs:
		var side := (_mid(s.poly) - c).dot(d.orthogonal()) > 0.0
		var step := (int(last.get(side, _rng.randi() % 3)) + 1 + _rng.randi() % 2) % 3
		last[side] = step
		s.angle = minf(deg_to_rad(FURROW_TILTS[step] + _rng.randf_range(0.0, 2.0)), s.most)
		var p := _kinked(s.poly, s.dir)
		if p.size() > s.poly.size() and not slabs.any(func(o: Dictionary) -> bool: return o != s and not Geometry2D.intersect_polygons(p, o.poly).is_empty()):
			s.poly = p
		h.up.append(s.due)
		h.born.append(-1.0)
	h.slabs = slabs
	var slot := _free_slot()
	_holes[slot] = h
	for i in MAX:                    # out of its own trench: the two bowls run into one another, and what stood up before it is run over
		var t := _holes[i]
		if t != null and t != h and t.half > 0.0 and not t.closing() and Vector2(t.at.x - at.x, t.at.z - at.z).length() < APART:
			h.mate = i
			t.mate = slot
			for k in t.slabs.size():
				var m := _mid(t.slabs[k].poly) - c
				if m.dot(d) > 0.0 and absf(m.dot(d.orthogonal())) < wide + 0.35:
					_nothing(i, k)
	for k in PIECES:
		_nothing(slot, k)
	visible = true
	plough(h, 0.0)
	return h


## The wall has come `gone` metres.
func plough(h: Hole, gone: float) -> void:
	if not _holes.has(h):
		return                       # (its place was needed)
	gone -= h.lead                   # (less than 0: it is not there yet, and only what its foot reaches by now has given way)
	h.gone = clampf(gone, h.gone, h.way)
	h.half = maxf(h.gone * 0.5, 0.01)
	h.at = h.start + h.dir * h.gone * 0.5
	while h.open < h.boxes.size() and h.due[h.open] <= gone:
		h.open += 1
	for k in h.slabs.size():
		if h.born[k] < 0.0 and h.up[k] <= gone:
			h.born[k] = h.age
	h.sinks = h.age + LIFE
	_still = false
	_tell()


## Something heavy, `half` m to each side, is pushed off over the paving from `at`: what it leaves is drawn by the floor's shader, so that it is one strip
## without a gap however fast it goes, and costs no draw.
func score(at: Vector3, dir: Vector3, half: float) -> Score:
	if paving == null or absf(at.y) > 0.02:
		return null
	var s := Score.new()
	s.at = Vector2(at.x, at.z)
	s.dir = Vector2(dir.x, dir.z).normalized()
	s.half = half
	var slot := _scores.find(null)
	if slot < 0:
		slot = 0
		for i in SCORES:
			if _scores[i].age > _scores[slot].age:
				slot = i
	_scores[slot] = s
	visible = true
	scrape(s, 0.0)
	return s


func scrape(s: Score, gone: float) -> void:
	s.long = maxf(s.long, gone)
	s.age = 0.0
	_still = false
	_tell()


## What lies before the foot of a wall sent off from `at` along `dir`, broken into slabs. To be called before furrow(): it takes the same flagstones.
func bow(at: Vector3, dir: Vector3, way: float, half: float) -> Bow:
	if paving == null or absf(at.y) > 0.02:
		return null
	_same_face()
	_rng.seed = hash(Vector3i((at * 50.0).round())) ^ 77
	var w := Bow.new()
	w.start = Vector2(at.x, at.z)
	w.dir = Vector2(dir.x, dir.z).normalized()
	var c := w.start + w.dir * (way * 0.5 + 0.6)
	var side := w.dir.orthogonal()
	var stones: Array[Rect2] = _loose_stones(c, half * 0.9, way * 0.5, w.dir.angle(), -1, 96)[0]
	for f in stones:
		var all: Array[PackedVector2Array] = [PackedVector2Array([f.position, Vector2(f.end.x, f.position.y), f.end, Vector2(f.position.x, f.end.y)])]
		all[0] = _cut(_cut(all[0], side, c.dot(side) - half), -side, -c.dot(side) - half)
		for t: Vector2 in [side, w.dir]:           # no wider and no longer than a man can lift
			var some: Array[PackedVector2Array] = []
			for p in all:
				if p.size() < 3:
					continue
				var lo := INF
				var hi := -INF
				for q in p:
					lo = minf(lo, q.dot(t))
					hi = maxf(hi, q.dot(t))
				var n := ceili((hi - lo) / (0.72 if t == side else 0.52))
				var left := p
				var mid := _mid(p)
				for k in range(1, n):
					var line := t.rotated(_rng.randf_range(-0.16, 0.16))
					var at_line := line.dot(mid + t * (lerpf(lo, hi, float(k) / n) + _rng.randf_range(-0.07, 0.07) - mid.dot(t)))
					some.append(_cut(left, -line, -at_line))
					left = _cut(left, line, at_line)
				some.append(left)
			all = some
		for p in all:
			var up := w.dir if _rng.randf() < 0.55 else -w.dir      # the edge at the foot is lifted, or the one away from it: two of them make a ridge
			var was := w.slabs.size()
			_add(w.slabs, f, p, up)
			if w.slabs.size() == was:
				continue
			var s: Dictionary = w.slabs[-1]
			s.out = up.angle()
			s.off = -INF
			s.due = INF
			s.far = -INF
			var near := INF
			for q: Vector2 in s.poly:
				s.off = maxf(s.off, q.dot(up))
				near = minf(near, q.dot(up))
				s.due = minf(s.due, (q - w.start).dot(w.dir))
				s.far = maxf(s.far, (q - w.start).dot(w.dir))
			s.most = asin(minf(BOW_HIGH * _rng.randf_range(0.70, 1.0) / maxf(float(s.off) - near, 0.1), 0.72))
			s.lean = _rng.randf_range(-0.16, 0.16)
			s.late = _rng.randf_range(-0.14, 0.14)
	w.slabs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.due < b.due)
	var slot := _bows.find(null)
	if slot < 0:
		slot = 0 if _bows[0].over > _bows[1].over else 1
	_drop_bow(slot)
	_bows[slot] = w
	visible = true
	_still = false
	return w


## The foot of the wall stands `foot` m from where it set off, or it has stopped there.
func shove(w: Bow, foot: float, stopped := false) -> void:
	var slot := _bows.find(w)
	if slot < 0:
		return
	w.foot = maxf(foot, w.foot)
	if stopped and w.over < 0.0:
		w.over = 0.0
	_still = false
	_pose_bow(slot)


func _drop_bow(slot: int) -> void:
	_bows[slot] = null
	for k in BOW_PIECES:
		_nothing(MAX, slot * BOW_PIECES + k)


func _pose_bow(slot: int) -> void:
	var w := _bows[slot]
	var rest := 1.0 if w.over < 0.0 else lerpf(1.0, 0.55, smoothstep(0.0, 0.25, w.over)) * (1.0 - smoothstep(0.0, 1.0, (w.over - LIFE * 0.7) / SINK))
	for i in w.slabs.size():
		var s := w.slabs[i]
		if s.due > w.foot + BOW_REACH.y + 0.2:
			break
		var before: float = float(s.due) - w.foot + float(s.late)
		var up := (1.0 - smoothstep(BOW_REACH.x, BOW_REACH.y, before)) * smoothstep(-0.30, 0.0, float(s.far) - 0.18 - w.foot)
		if up <= 0.0 or float(s.far) < w.foot:
			if w.on.has(i):
				_nothing(MAX, slot * BOW_PIECES + int(w.on[i]))
				w.on.erase(i)
			continue
		if not w.on.has(i):
			var free := -1
			var used := w.on.values()
			for k in BOW_PIECES:
				if not used.has(k):
					free = k
					break
			if free < 0:
				continue
			w.on[i] = free
		# it is not pushed evenly: it grinds and jumps
		var jolt := 1.0 + 0.14 * sin(w.foot * 21.0 + float(i) * 2.4) if w.over < 0.0 else 1.0
		_put(MAX, slot * BOW_PIECES + int(w.on[i]), s.poly, s.out, s.off, float(s.most) * up * rest * jolt, 0.03 * up * rest * absf(sin(w.foot * 13.0 + float(i))), s.lean * up * rest, s.gap, 0.0)


func _nothing(slot: int, k: int) -> void:
	_put(slot, k, PackedVector2Array([Vector2.ZERO]), 0.0, 0.0, 0.0, -60.0, 0.0, 0.0, 0.0)


## Slabs beside a furrow come up one after the other: each has its own beginning, so it is this that turns them and not the shader.
func _raise(slot: int, h: Hole) -> void:
	for k in h.slabs.size():
		if h.born[k] < 0.0 or h.age - h.born[k] > POP * 3.5:
			continue
		var t := h.age - h.born[k]
		var u := 1.0 - pow(1.0 - clampf(t / POP, 0.0, 1.0), 2.0)
		u *= 1.0 + 0.45 * exp(-t * 9.0) * sin(minf(t * 14.0, PI))
		var s := h.slabs[k]
		_put(slot, k, s.poly, s.out, s.off, s.angle * u, 0.07 * float(s.hop) * sin(minf(t / 0.22, 1.0) * PI), s.lean * u, s.gap * u, 0.0)


## The hole whose middle (or line) is nearest to `at`, if it is within `reach`.
func _near(at: Vector3, reach: float) -> int:
	var best := -1
	for i in MAX:
		var h := _holes[i]
		if h == null or absf(h.at.y - at.y) > 0.05:
			continue
		var d := _on_line(Vector2(at.x, at.z), Vector2(h.at.x, h.at.z), h.half, h.yaw).distance_to(Vector2(at.x, at.z))
		if d < reach and not h.is_furrow():
			reach = d
			best = i
	return best


## Whether slabs stand up at `p`, or the hole they came from is there.
func loose_at(p: Vector3) -> bool:
	for h in _holes:
		if h != null and not h.closing() and _on_line(Vector2(p.x, p.z), Vector2(h.at.x, h.at.z), h.half, h.yaw).distance_to(Vector2(p.x, p.z)) < h.radius + SPAN * 0.8:
			return true
	return false


## Whether there is nothing but the bowl at `p` (x, z).
func is_open(p: Vector2) -> bool:
	for h in _holes:
		if h != null and not h.closing() and _on_line(p, Vector2(h.at.x, h.at.z), h.half, h.yaw).distance_to(p) < h.radius * 0.95 \
				and h.boxes.any(func(b: Rect2) -> bool: return b.has_point(p)):
			return true
	return false


## How high the drawn ground is at `p` (x, z), m over the floor: 0 where the paving is whole, less in a hole (pit_height of the shader without its
## lumps), more on a slab that has been turned up. For the feet of people (FootPlanter); the rules know a flat floor.
func height_at(p: Vector2) -> float:
	var least := 0.0
	for i in _holes.size():
		var h := _holes[i]
		if h == null or _on_line(p, Vector2(h.at.x, h.at.z), h.half, h.yaw).distance_squared_to(p) > pow(h.radius + SPAN + 0.35, 2.0):
			continue
		var open := h.openness()
		for k in h.slabs.size():
			var s := h.slabs[k]
			if h.is_furrow() and h.born[k] < 0.0 or not Geometry2D.is_point_in_polygon(p, s.poly):
				continue
			return (float(s.off) - p.dot(Vector2.from_angle(s.out))) * tan(float(s.angle)) * open
		for k in h.open if h.is_furrow() else h.boxes.size():
			if h.boxes[k].has_point(p):
				var dug := _bowl(h, p)
				if h.mate >= 0 and _holes[h.mate] != null:
					dug = maxf(dug, _bowl(_holes[h.mate], p))
				least = minf(least, -(THICK + dug) * open)
				break
	return maxf(least, -0.16) if VfxMaterials.quality == 0 else least       # (drawn flatter there)


static func _bowl(h: Hole, p: Vector2) -> float:
	var off := _on_line(p, Vector2(h.at.x, h.at.z), h.half, h.yaw).distance_to(p) / maxf(h.wide(), 0.01)
	return _deep(h) * (1.0 - smoothstep(0.30, 1.0, off))


static func _deep(h: Hole) -> float:
	return FURROW_DEEP if h.is_furrow() else minf(h.wide() * 0.62, 0.34)


## The joint of the paving next to `p` (x, z).
func joint_near(p: Vector2) -> Vector2:
	var q := Vector2(fposmod(p.x, TILE), fposmod(p.y, TILE))
	for r: Rect2 in _tile_at(q):
		if r.has_point(q):
			var d := [q.x - r.position.x, r.end.x - q.x, q.y - r.position.y, r.end.y - q.y]
			match d.find(d.min()):
				0: q.x = r.position.x
				1: q.x = r.end.x
				2: q.y = r.position.y
				3: q.y = r.end.y
			return p - Vector2(fposmod(p.x, TILE), fposmod(p.y, TILE)) + q
	return p


## Which way the joint next to `p` runs.
func joint_way(p: Vector2) -> Vector2:
	var q := Vector2(fposmod(p.x, TILE), fposmod(p.y, TILE))
	for s: Rect2 in _tile_at(q):
		var r := s.grow(0.001)
		if r.has_point(q):
			return Vector2(0, 1) if minf(q.x - r.position.x, r.end.x - q.x) < minf(q.y - r.position.y, r.end.y - q.y) else Vector2(1, 0)
	return Vector2(1, 0)


## `stones` of a tile by the squares they touch.
static func _sorted(stones: Array[Rect2]) -> Array:
	var all := []
	all.resize(SQUARES * SQUARES)
	var d := TILE / SQUARES
	for i in all.size():
		all[i] = []
		var here := Rect2((i % SQUARES) * d, (i / SQUARES) * d, d, d).grow(0.002)
		for s in stones:
			for by: Vector2 in [Vector2.ZERO, Vector2(TILE, 0), Vector2(0, TILE), Vector2(TILE, TILE)]:
				var r := Rect2(s.position - by, s.size)
				if r.grow(0.001).intersects(here):
					all[i].append(r)
	return all


## The flagstones (those of the next tiles that reach into this one too) near the point `q` of a tile, in the order of the set.
func _tile_at(q: Vector2) -> Array:
	return _squares[_set][mini(int(q.x / TILE * SQUARES), SQUARES - 1) + SQUARES * mini(int(q.y / TILE * SQUARES), SQUARES - 1)]


func _again(i: int) -> void:
	var h := _holes[i]
	if h.is_furrow():
		h.sinks = h.age + LIFE       # it only stays longer
		return
	h.from = h.openness()
	h.was = h.wide()
	h.age = 0.0
	h.grow = 0.10
	h.hop = 0.06
	h.sinks = LIFE
	h.sink_s = SINK
	_still = false
	_tell()


static func _on_line(p: Vector2, c: Vector2, half: float, yaw: float) -> Vector2:
	var way := Vector2(cos(yaw), sin(yaw))
	return c + way * clampf((p - c).dot(way), -half, half)


## Whether the paving can open here: the court's own floor all round, and nothing standing within CLEAR of the hole.
func has_room(at: Vector3, r: float, half: float = 0.0, yaw: float = 0.0) -> bool:
	if map == null:
		return true
	if absf(at.y) > 0.02:
		return false                 # what is raised is not laid with these flagstones
	var way := Vector3(cos(yaw), 0.0, sin(yaw)) * half
	for s in map.solids:             # nothing that stands on the floor near by
		var mn: Vector3 = s.min
		var mx: Vector3 = s.max
		for k in 9 if half > 0.0 else 1:
			var p := at + way * (k / 4.0 - 1.0 if half > 0.0 else 0.0)
			if Vector2(p.x - clampf(p.x, mn.x, mx.x), p.z - clampf(p.z, mn.z, mx.z)).length() < r + CLEAR:
				return false
	for k in 5 if half > 0.0 else 1:
		var p := at + way * (k / 2.0 - 1.0 if half > 0.0 else 0.0)
		if not _paved(p.x, p.z):
			return false
		for i in 16:
			if not _paved(p.x + cos(TAU * i / 16.0) * (r + 0.06), p.z + sin(TAU * i / 16.0) * (r + 0.06)):
				return false
	return true


func _paved(x: float, z: float) -> bool:
	return map == null or absf(map.base_floor(x, z)) < 0.001 and not map.on_metal(x, z)


## Opens a hole in `slot` (-1: a free one, or that of the oldest). Returns the slot, -1 if there is no room.
func _open(at: Vector3, r: float, half: float, yaw: float, grow: float, hop: float, slot: int = -1) -> int:
	if paving == null or not has_room(at, r, half, yaw):
		return -1
	at.y = 0.0
	_same_face()
	_rng.seed = hash(Vector3i((at * 50.0).round())) ^ int(yaw * 100.0)
	var laid := _lay(Vector2(at.x, at.z), r, half, yaw, slot)
	if laid.is_empty():
		return -1
	if laid.has("beside"):
		_again(laid.beside)
		return laid.beside
	var again := slot >= 0
	if slot < 0:
		slot = _free_slot()
	var h := Hole.new()
	h.from = _holes[slot].openness() if again else 0.0
	h.was = _holes[slot].wide() if again else r
	h.at = at
	h.radius = r
	h.half = half
	h.yaw = yaw
	h.grow = grow
	h.hop = hop
	h.sinks = LIFE
	h.boxes.assign(laid.boxes)
	h.slabs.assign(laid.slabs)
	_holes[slot] = h
	broke = Engine.get_process_frames()
	for k in PIECES:
		if k < h.slabs.size():
			var s := h.slabs[k]
			_put(slot, k, s.poly, s.out, s.off, s.angle, at.y, s.lean, s.gap, s.hop)
		else:
			_put(slot, k, PackedVector2Array([Vector2.ZERO]), 0.0, 0.0, 0.0, -60.0, 0.0, 0.0, 0.0)
	visible = true
	_still = false
	_tell()
	return slot


## With one more there would be six open: the oldest begins to close in good time, so that nothing has to vanish at once.
func _free_slot() -> int:
	var free := -1
	var oldest := -1
	var gone := -1                   # the one that is furthest on its way out
	var open := 0
	for i in MAX:
		var h := _holes[i]
		if h == null:
			free = i if free < 0 else free
		elif h.closing():
			gone = i if gone < 0 or h.openness() < _holes[gone].openness() else gone
		else:
			open += 1
			oldest = i if oldest < 0 or h.age > _holes[oldest].age else oldest
	if open >= MAX - 1:
		_holes[oldest].sinks = _holes[oldest].age
		_holes[oldest].sink_s = HURRY
	if free >= 0:
		return free
	return gone if gone >= 0 else oldest


func advance(dt: float) -> void:
	if _still:
		return
	var any := false
	var moved := false
	for i in MAX:
		var h := _holes[i]
		if h == null:
			continue
		any = true
		moved = moved or h.moving()
		h.age += dt
		if h.age >= h.sinks + h.sink_s:
			_holes[i] = null
			for o in _holes:
				if o != null and o.mate == i:
					o.mate = -1
			moved = true
	for i in SCORES:
		if _scores[i] != null:
			any = true
			var s := _scores[i]
			s.age += dt
			moved = moved or s.age > LIFE
			if s.age > LIFE + SINK:
				_scores[i] = null
	for i in BOWS:
		var w := _bows[i]
		if w != null:
			any = true
			if w.over >= 0.0:
				w.over += dt
				if w.over < 0.3 or w.over > LIFE * 0.7:
					_pose_bow(i)
				if w.over > LIFE * 0.7 + SINK:
					_drop_bow(i)
	if moved:
		_tell()
	if not any:
		clear()


## What moves goes to the floor's shader and to that of the slabs.
func _tell() -> void:
	var used := 0
	for i in MAX:
		var h := _holes[i]
		if h == null:
			_pit_at[i] = Vector4.ZERO
			_pit_now[i] = Vector4.ZERO
			_pit_boxes[i] = 0
			_pit_mate[i] = -1
			continue
		used = i + 1
		var o := h.openness()
		_pit_at[i] = Vector4(h.at.x, h.at.z, h.wide(), o)
		var reach := h.radius + h.half + 1.6
		_pit_way[i] = Vector4(cos(h.yaw), sin(h.yaw), h.half, reach * reach)
		_pit_boxes[i] = h.boxes.size() if not h.is_furrow() else h.open
		_pit_dig[i] = _deep(h)
		_pit_mate[i] = h.mate if h.mate >= 0 and _holes[h.mate] != null else -1
		for k in h.boxes.size():
			_pit_box[i * PIECES + k] = Vector4(h.boxes[k].position.x, h.boxes[k].position.y, h.boxes[k].end.x, h.boxes[k].end.y)
		# thrown up past where they come to rest, back, and a last small settling
		var kick := 1.0 + 0.75 * exp(-h.age * 8.0) * sin(minf(h.age * 13.0, PI)) + 0.10 * exp(-h.age * 9.0) * sin(h.age * 38.0)
		var hop := h.hop * sin(clampf(h.age / 0.26, 0.0, 1.0) * PI)
		_pit_now[i] = Vector4(o * kick, hop, o, 0.0) if not h.is_furrow() else Vector4(o, 0.0, o, 0.0)
		if h.is_furrow() and not h.closing():
			_pit_now[i].x = 1.0
			_raise(i, h)
	var bows := _bows.any(func(w: Bow) -> bool: return w != null)
	multimesh.visible_instance_count = multimesh.instance_count if bows else used * PIECES
	var scored := 0
	for i in SCORES:
		var s := _scores[i]
		_score_at[i] = Vector4(s.at.x, s.at.y, s.dir.x, s.dir.y) if s != null else Vector4.ZERO
		_score_how[i] = Vector4(s.long, s.half, 1.0 - smoothstep(LIFE, LIFE + SINK, s.age), fposmod(s.at.x * 3.7 + s.at.y * 5.3, 50.0)) if s != null else Vector4.ZERO
		scored = i + 1 if s != null else scored
	for m: ShaderMaterial in [paving, _mat]:
		if m != null:
			m.set_shader_parameter("scores", scored)
			if scored > 0:
				m.set_shader_parameter("score_at", _score_at)
				m.set_shader_parameter("score_how", _score_how)
	_mat.set_shader_parameter("pit_now", _pit_now)
	if paving != null:
		paving.set_shader_parameter("pits", used)
		if used > 0:
			paving.set_shader_parameter("pit_at", _pit_at)
			paving.set_shader_parameter("pit_way", _pit_way)
			paving.set_shader_parameter("pit_box", _pit_box)
			paving.set_shader_parameter("pit_boxes", _pit_boxes)
			paving.set_shader_parameter("pit_mate", _pit_mate)
			paving.set_shader_parameter("pit_dig", _pit_dig)


# ---------------------------------------------------------------- the pieces

## The flagstones that lie over a hole, each cracked off where it reaches too far, and the point of its line that each is nearest to.
func _loose_stones(c: Vector2, r: float, half: float, yaw: float, slot: int, most: int) -> Array:
	var way := Vector2(cos(yaw), sin(yaw))
	var ext := Vector2(absf(way.x), absf(way.y)) * half + Vector2.ONE * r
	var all := Rect2(c - ext, ext * 2.0)
	var boxes: Array[Rect2] = []
	var from: Array[Vector2] = []
	for tz in range(floori(all.position.y / TILE) - 1, floori(all.end.y / TILE) + 1):
		for tx in range(floori(all.position.x / TILE) - 1, floori(all.end.x / TILE) + 1):
			for s: Rect2 in _stones[_set]:
				var f := Rect2(s.position + Vector2(tx, tz) * TILE, s.size)
				if not f.intersects(all):
					continue
				var q := _on_line(f.get_center(), c, half, yaw)
				q = _on_line(q.clamp(f.position, f.end), c, half, yaw)
				if q.distance_to(q.clamp(f.position, f.end)) > r * 0.86:
					continue
				f = _crack_off(f, q, r + SPAN)
				if boxes.size() < most and _is_free(f, slot):
					boxes.append(f)
					from.append(q)
	return [boxes, from]


## Which flagstones come loose round a hole and into what they break: {boxes: Array[Rect2], slabs: [{poly, out, off, angle, lean, gap, hop}]}.
func _lay(c: Vector2, r: float, half: float, yaw: float, slot: int) -> Dictionary:
	var way := Vector2(cos(yaw), sin(yaw))
	var side := Vector2(-way.y, way.x)
	var laid_out := _loose_stones(c, r, half, yaw, slot, BOXES)
	var boxes: Array[Rect2] = laid_out[0]
	var from: Array[Vector2] = laid_out[1]
	# most of the bowl must lie under stones that are really gone, or it would be a hole with an island in it
	var bare := 0
	var beside := -1
	for i in 9:
		var u := way * half * (i / 4.0 - 1.0) if half > 0.0 else (Vector2.from_angle(TAU * i / 8.0) * r * 0.6 if i < 8 else Vector2.ZERO)
		if boxes.any(func(b: Rect2) -> bool: return b.has_point(c + u)):
			bare += 1
			continue
		for k in MAX:                # or are gone already: one hole runs into the other
			if _holes[k] != null and k != slot and _holes[k].boxes.any(func(b: Rect2) -> bool: return b.has_point(c + u)):
				bare += 1
				beside = k
				break
	if bare < 7:
		return {}
	var slabs: Array[Dictionary] = []
	for i in boxes.size():
		for p in _pieces(boxes[i], from[i], c, r, half, way, side):
			_add(slabs, boxes[i], p[0], p[1])
	var want := ALONG if half > 0.0 else ROUND
	slabs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.area > b.area)
	while slabs.size() < want.x and not slabs.is_empty() and slabs[0].area > 0.20:      # few and large: the largest breaks across
		var big: Dictionary = slabs.pop_front()
		var t := Vector2.from_angle(big.out).orthogonal()
		var mid: float = _mid(big.poly).dot(t) + _rng.randf_range(-0.06, 0.06)
		var was := slabs.size()
		for k: float in [-1.0, 1.0]:
			_add(slabs, big.box, _cut(big.poly, t * k, mid * k), big.dir)
		if slabs.size() < was + 2:
			slabs.resize(was)
			big.area = 0.0
			slabs.append(big)
		slabs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.area > b.area)
	if slabs.size() > want.y:
		slabs.resize(want.y)
	if slabs.size() < (want.x - 1 if beside < 0 else 3):    # squeezed in between ledges and joints, or most of it lies loose already
		return {"beside": beside} if beside >= 0 else {}
	_tilt(slabs, c)
	for s in slabs:                  # stone does not break in a straight line, unless its neighbour is in the way
		var p := _kinked(s.poly, s.dir)
		if p.size() > s.poly.size() and not slabs.any(func(o: Dictionary) -> bool: return o != s and not Geometry2D.intersect_polygons(p, o.poly).is_empty()):
			s.poly = p
	return {"boxes": boxes, "slabs": slabs}


## A flagstone that reaches further than `reach` from the hole cracks there, unless what would stay is too narrow for a stone.
func _crack_off(f: Rect2, q: Vector2, reach: float) -> Rect2:
	var a := f.position
	var b := f.end
	for x in 2:
		var lo := q[x] - reach + _rng.randf_range(-0.05, 0.05)
		var hi := q[x] + reach + _rng.randf_range(-0.05, 0.05)
		if lo - a[x] > 0.2:
			a[x] = lo
		if b[x] - hi > 0.2:
			b[x] = hi
	return Rect2(a, b - a)


## No other hole's, not under anything, paving all over.
func _is_free(f: Rect2, slot: int) -> bool:
	for i in MAX:
		if _holes[i] != null and i != slot:
			for b in _holes[i].boxes:
				if b.grow(-0.01).intersects(f):
					return false
	if map == null:
		return true
	for s in map.solids:
		if f.grow(0.02).intersects(Rect2(s.min.x, s.min.z, s.max.x - s.min.x, s.max.z - s.min.z)):
			return false
	for i in 9:
		if not _paved(lerpf(f.position.x, f.end.x, (i % 3) * 0.5), lerpf(f.position.y, f.end.y, (i / 3) * 0.5)):
			return false
	return true


## What is left of a flagstone outside the hole, as [polygon, the way it leans back]. q: the point of the hole's line next to it.
func _pieces(f: Rect2, q: Vector2, c: Vector2, r: float, half: float, way: Vector2, side: Vector2) -> Array:
	var poly := PackedVector2Array([f.position, Vector2(f.end.x, f.position.y), f.end, Vector2(f.position.x, f.end.y)])
	var out := []
	if half > 0.0:
		var lo := INF
		var hi := -INF
		var past := INF              # how far beyond the end of the line it begins
		for p in poly:
			lo = minf(lo, (p - c).dot(side))
			hi = maxf(hi, (p - c).dot(side))
			past = minf(past, absf((p - c).dot(way)) - half)
		if past < 0.0:
			for k: float in [-1.0, 1.0]:
				if (hi if k > 0.0 else -lo) > r * 0.8 + EDGE:
					out.append([_cut(poly, side * k, c.dot(side * k) + r * _rng.randf_range(0.84, 1.0)), side * k])
			return out
	if f.grow(-0.10).has_point(q):    # broken right through: a piece to each of its sides, cracks from the hole to near its corners
		var corners := PackedFloat32Array()
		for p in poly:
			corners.append((p - q).angle() + _rng.randf_range(-0.16, 0.16))
		for i in 4:
			var n := Vector2.from_angle([-PI / 2.0, 0.0, PI / 2.0, PI][i])
			var p := _cut(poly, n, q.dot(n) + r * _rng.randf_range(0.78, 0.94))
			var a := Vector2.from_angle(corners[i])
			var b := Vector2.from_angle(corners[(i + 1) % 4])
			p = _notched(p, q + a * (poly[i] - q).length(), a, Vector2(-a.y, a.x))
			p = _notched(p, q + b * (poly[(i + 1) % 4] - q).length(), b, Vector2(b.y, -b.x))
			out.append([p, n])
		return out
	var d := f.get_center() - q
	var wide := 0.0
	var t := d.normalized().orthogonal()
	for p in poly:
		wide = maxf(wide, absf((p - q).dot(t)))
	if wide > 0.62 and minf(f.size.x, f.size.y) > 0.3:       # it reaches round the hole: cracked beside the middle, and not straight at it
		var away := d.normalized()
		var far := 0.0
		for p in poly:
			far = maxf(far, (p - q).dot(away))
		var at := q + away * far + t * _rng.randf_range(0.05, 0.13) * (1.0 if _rng.randf() < 0.5 else -1.0)
		for k: float in [-1.0, 1.0]:
			var p := _notched(poly, at, away, t * k)
			var n := (_mid(p) - q).normalized() if p.size() > 2 else d.normalized()
			out.append([_cut(p, n, q.dot(n) + r * _rng.randf_range(0.80, 0.98)), n])
		return out
	d = d.normalized()
	return [[_cut(poly, d, q.dot(d) + r * _rng.randf_range(0.80, 0.98)), d]]


## The part of a flagstone on the side `n` of a crack that comes in at `at` and runs against `away` to the hole, where it gapes.
func _notched(poly: PackedVector2Array, at: Vector2, away: Vector2, n: Vector2) -> PackedVector2Array:
	var e := _rng.randf_range(NOTCH.x, NOTCH.y)
	n = n * cos(e) + away * sin(e)
	return _cut(poly, n, at.dot(n))


## The part of a convex polygon with p.n >= d.
static func _cut(poly: PackedVector2Array, n: Vector2, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := a.dot(n) - d
		var db := b.dot(n) - d
		if da >= 0.0:
			out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out


static func _mid(poly: PackedVector2Array) -> Vector2:
	var m := Vector2.ZERO
	for p in poly:
		m += p
	return m / maxf(poly.size(), 1.0)


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return a * 0.5


## Without corners that would leave an edge shorter than EDGE; empty if nothing of use is left.
static func _tidy(poly: PackedVector2Array) -> PackedVector2Array:
	while poly.size() > 2:
		var short := -1
		var least := EDGE if poly.size() <= 6 else INF
		for i in poly.size():
			var l := poly[i].distance_to(poly[(i + 1) % poly.size()])
			if l < least:
				least = l
				short = i
		if short < 0:
			break
		var next := (short + 1) % poly.size()
		# the one of the two that takes less of the stone with it goes
		var a := poly.duplicate()
		a.remove_at(short)
		var b := poly.duplicate()
		b.remove_at(next)
		poly = a if absf(_area(a)) > absf(_area(b)) else b
	if poly.size() < 3:
		return PackedVector2Array()
	for i in poly.size():            # as wide as thick is no slab
		var a := poly[i]
		var n := (poly[(i + 1) % poly.size()] - a).orthogonal().normalized()
		var w := 0.0
		for p in poly:
			w = maxf(w, absf((p - a).dot(n)))
		if w < EDGE * 1.15:
			return PackedVector2Array()
	return poly


func _add(slabs: Array[Dictionary], box: Rect2, poly: PackedVector2Array, dir: Vector2) -> void:
	poly = _tidy(poly)
	if poly.is_empty():
		return
	var area := absf(_area(poly))
	if area < 0.022:
		return
	# it turns about the joint of its flagstone that looks away from the hole; a piece without one, about its far corner
	var out := Vector2.ZERO
	var best := 0.45
	for i in 4:
		var n := Vector2.from_angle(i * PI / 2.0)
		var border: float = [box.end.x, box.end.y, -box.position.x, -box.position.y][i]
		var on := 0
		for p in poly:
			on += int(p.dot(n) > border - 0.01)
		if on >= 2 and n.dot(dir) > best:
			best = n.dot(dir)
			out = n
	if out == Vector2.ZERO:
		out = dir
	var off := -INF
	var near := INF
	for p in poly:
		off = maxf(off, p.dot(out))
		near = minf(near, p.dot(out))
	var deep := off - near
	slabs.append({"poly": poly, "box": box, "dir": dir, "area": area, "out": out.angle(), "off": off, "angle": 0.0, "lean": _rng.randf_range(-0.05, 0.05),
		"most": asin(minf(HIGH * _rng.randf_range(0.80, 0.94) / deep, 0.9)),
		"gap": _rng.randf_range(0.0, 0.010), "hop": _rng.randf_range(0.3, 1.0)})


## How far each is turned up: round the hole (of a trench up one side and down the other) no two neighbours alike. The one on the side of the camera
## lies lowest and its neighbours not much higher, so that they do not hide the hole from who is looking.
func _tilt(slabs: Array[Dictionary], c: Vector2) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var front: float = (Vector2(cam.global_position.x, cam.global_position.z) - c).angle() if cam != null else _rng.randf() * TAU
	var order := slabs.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (_mid(a.poly) - c).angle() < (_mid(b.poly) - c).angle())
	var first := 0
	for i in order.size():
		if absf(angle_difference((_mid(order[i].poly) - c).angle(), front)) < absf(angle_difference((_mid(order[first].poly) - c).angle(), front)):
			first = i
	order = order.slice(first) + order.slice(0, first)
	for i in order.size():
		var s: Dictionary = order[i]
		var best := -1.0
		for tilt in TILTS:           # those that lie well apart from both neighbours are as good as one another
			var angle := minf(deg_to_rad(tilt + _rng.randf_range(0.0, 2.0)), s.most)
			var apart := INF if i == 0 else absf(angle - order[i - 1].angle)
			if i == order.size() - 1 and i > 0:
				apart = minf(apart, absf(angle - order[0].angle))
			var good := minf(apart, deg_to_rad(5.0))
			if i > 1 and i < order.size() - 1:
				good += _rng.randf() * 0.001
			if good > best + 1e-6:
				best = good
				s.angle = angle


## The edge towards the hole gets a corner.
func _kinked(poly: PackedVector2Array, dir: Vector2) -> PackedVector2Array:
	if poly.size() > 5:
		return poly
	var edge := -1
	var best := 0.80
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var n := (b - a).orthogonal().normalized()
		if n.dot(a - _mid(poly)) < 0.0:
			n = -n
		if a.distance_to(b) > EDGE * 2.6 and -n.dot(dir) > best:
			best = -n.dot(dir)
			edge = i
	if edge < 0:
		return poly
	var a := poly[edge]
	var b := poly[(edge + 1) % poly.size()]
	var p := a.lerp(b, _rng.randf_range(0.40, 0.60)) - dir * _rng.randf_range(0.03, 0.07)
	poly = poly.duplicate()
	poly.insert(edge + 1, p)
	return poly


## One slab into its instance (see ground_slab_shape.gdshaderinc).
func _put(slot: int, k: int, poly: PackedVector2Array, out: float, off: float, angle: float, y: float, lean: float, gap: float, hop: float) -> void:
	var c := PackedVector2Array(poly)
	if _area(c) > 0.0:               # from above, with z towards the viewer, this is clockwise
		c.reverse()
	while c.size() < 6:
		c.append(c[c.size() - 1])
	var i := slot * PIECES + k
	multimesh.set_instance_transform(i, Transform3D(Vector3(c[0].x, c[0].y, c[1].x), Vector3(c[1].y, c[2].x, c[2].y), Vector3(c[3].x, c[3].y, c[4].x), Vector3(c[4].y, c[5].x, c[5].y)))
	multimesh.set_instance_color(i, Color(angle, out, off, y))
	multimesh.set_instance_custom_data(i, Color(slot, lean, gap, hop))


## Six-sided prism with a worn upper edge: 4 triangles above, 12 for the edge, 12 for the sides, 4 below.
static func _prism() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var quad := func(a: Vector2, b: Vector2, c: Vector2, d: Vector2, side: int, part: int) -> void:
		var n := v.size()
		for p: Vector2 in [a, b, c, d]:
			v.append(Vector3(p.x, p.y, 0.0))
			uv.append(Vector2(side, part))
		ix.append_array(PackedInt32Array([n, n + 1, n + 2, n, n + 2, n + 3]))
	for part: int in [0, 3]:
		var n := v.size()
		for i in 6:
			v.append(Vector3(i, 0.0 if part == 0 else 2.0, 0.0))
			uv.append(Vector2(i, part))
		for i in range(1, 5):
			ix.append_array(PackedInt32Array([n, n + i + 1, n + i] if part == 0 else [n, n + i, n + i + 1]))
	for i in 6:
		var j := (i + 1) % 6
		quad.call(Vector2(i, 0), Vector2(j, 0), Vector2(j, 1), Vector2(i, 1), i, 1)
		quad.call(Vector2(i, 1), Vector2(j, 1), Vector2(j, 2), Vector2(i, 2), i, 2)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
