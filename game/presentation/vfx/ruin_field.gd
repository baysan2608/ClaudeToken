class_name RuinField
extends Node3D
## The free-standing cover of a court once it has been hurt (Cover, ArenaMap.cover): cracked, coming down, lying there, a stump. One mesh for the whole
## court (assets/environment/ruins_<court>.res, tools/blender_env/ruins.py) holds every piece in the parts it breaks into, one surface for each material
## as before, and one more of rough hulls for the shadow. The parts stand together until somebody hurts them; shaders/ruin.gdshaderinc puts each where
## this node says. The falls were worked out beforehand, one for each of the four ways a blow can go (Cover.way), and are only played.
##   While everything is whole nothing of it is drawn: ArenaView's own meshes stand there, and follow() compares a few numbers a tick.
##   follow(world)      every tick: the picture is what the rules say, also when nobody told it how that came about
##   told(event)        cover_hit, cover_break
##   show_at(alpha)     every drawn frame
##   keeps(id)          a stone of the simulation that is one of the parts and lies as it fell: drawn here, where the fall left it
##   dress(id)          as soon as somebody takes it up, or it moves, RuinStone moves it. It is still the same part, in the same material and light, drawn here:
##                      carry() tells where it is. Only what grows hot, or is ridden flat, goes over to the shader of stones that melt (let_go).

const SLOTS := 64                    # as in ruin.gdshaderinc
const MARKS := 8
const WAYS: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
const HAIR := 0.16                   # how far the cracks are open just before it counts as cracked,
const CRACKED := 0.55                # ... as soon as it does, and 1 before the last blow
const LANDED := 0.75                 # s after the blow its stones are where the rules have them
const LEG := 0.26                    # m round the middle of a fighter
const HIP := 1.0                     # m: what comes down below it is steered round him
const TALL := 1.7
const ASIDE := 0.7                   # m a stone of the simulation is drawn beside its place at most, where a leg stands in it
const STEP := 0.05                   # m a tick a part is moved out of his way at most
const SINK := 0.5                    # s
const NEAR := 6.0                    # m
const CARRIED := 2.0                 # as in ruin.gdshaderinc
const FAR := AABB(Vector3(-40, -5, -40), Vector3(80, 30, 80))
const OFF := Vector4(32768.0 / 1000.0, 32768.0 / 1000.0, 32768.0 / 1000.0, 0.0)
## A broken face against the old skin of the same stuff; the skin has weathered dark, fired clay is brightest inside.
const CRACKED_IN := {"kiln": 0.80, "cistern": 0.80}      # dark tiles at night have to lean further to be seen leaning; a column is all weathered edges: its cracks gape
const CHIP := {"lab": Color(0.20, 0.18, 0.15), "cistern": Color(0.26, 0.25, 0.215), "kiln": Color(0.26, 0.10, 0.055)}
const FRESH := {"drywall": Vector3(1.40, 1.38, 1.34), "ashlar": Vector3(1.36, 1.35, 1.32), "dressed": Vector3(1.24, 1.22, 1.18), "basalt": Vector3(1.75, 1.75, 1.75),
	"clay": Vector3(3.6, 2.3, 1.65), "glaze": Vector3(4.2, 1.7, 1.2), "wood": Vector3(1.9, 1.75, 1.5), "soot": Vector3(1.3, 1.25, 1.2)}
const DUST := {"lab": Color(0.66, 0.60, 0.51), "cistern": Color(0.60, 0.58, 0.52), "kiln": Color(0.50, 0.37, 0.29)}


## One piece of cover.
class Piece:
	var solid := 0
	var slot := 0
	var falls := 0
	var chips := 0
	var volume := PackedFloat32Array()
	var at := PackedVector3Array()
	var chip_path: Array = []                  # [places, turns], a row of frames for each part
	var paths: Array = []
	var lands: Array = []
	var bounds := PackedVector3Array()         # centre from its middle and half size of each part as it stood
	var reach := PackedFloat32Array()          # m from its middle to its furthest corner
	var low: Array = []                        # for each way: m from the middle of a part down to its lowest corner as it lies
	var stones: Array = []
	var looks := {}
	var box := AABB()
	var stage := 0                             # what is shown
	var wear := 0.0
	var open := 0.0
	var dust := 0.0
	var chip := -1.0                           # s since the chips fell, below 0: they are where they were
	var fall := -1.0                           # ... since it broke
	var way := 0
	var moved := PackedVector3Array()          # what feet have done to its parts since
	var led := PackedVector3Array()            # how far from its baked place it comes to lie, so that nobody stands in it,
	var off := PackedVector3Array()            # ... and, for the two stones, because the rules have them there
	var steer := false                         # it has just broken: the end of its way has to be clear of fighters
	var gone := PackedFloat32Array()           # 0 there .. 1 not drawn
	var told := 0                              # landings that were heard
	var still := true


var heard := Callable()              # (at, volume, speed) when a part comes down hard: FxDirector plays it
var fields: VfxFields = null
var hurt := false                    # something is drawn here

var _map: ArenaMap
var _of: Array[Piece] = []
var _fps := 60.0
var _frames := 0
var _chip_frames := 0
var _mats: Array[ShaderMaterial] = []
var _whole: Array[MeshInstance3D] = []
var _shade: MeshInstance3D           # the court's shadow: with the cover, or without
var _shade_whole: Mesh
var _shade_rest: Mesh
var _pieces: MeshInstance3D
var _shadow: MeshInstance3D
var _priming := false
var _shade_first: MeshInstance3D = null      # only while _priming
var _at := PackedVector4Array()
var _place := PackedVector4Array()
var _turn := PackedVector4Array()
var _state := PackedVector4Array()
var _mark := PackedVector4Array()
var _mark_of := PackedInt32Array()
var _next_mark := 0
var _busy := false
var _due := false
var _moving := false
var _fresh := true                   # nothing has been shown of this round yet
var _kept := {}                      # id of a body -> [piece, part]
var _freed := {}
var _carried := {}                   # id of a body -> [piece, part]: a RuinStone says where the part is
var _near_box := AABB()
var _dust_tint := Color.WHITE
var _plain: Array[MeshInstance3D] = []
var _cracked := CRACKED
var chip_tint: Color = CHIP.lab          # what flies off it: broken stone


## `whole`: the nodes that show the cover of the untouched court; `mats`: a material for each surface of `mesh`, by name.
func lay(mesh: ArrayMesh, map: ArenaMap, whole: Array[MeshInstance3D], mats: Dictionary, shade: MeshInstance3D, shade_rest: Mesh) -> void:
	name = "Ruins"
	_map = map
	_whole = whole
	_shade = shade
	_shade_whole = shade.mesh if shade != null else null
	_shade_rest = shade_rest
	_dust_tint = DUST.get(map.id, DUST.lab)
	_cracked = CRACKED_IN.get(map.id, CRACKED)
	chip_tint = CHIP.get(map.id, CHIP.lab)
	var said: Dictionary = mesh.get_meta("ruin")
	_fps = said.fps
	_frames = said.frames
	_chip_frames = said.chip_frames
	_at.resize(SLOTS)
	_place.resize(SLOTS)
	_turn.resize(SLOTS)
	_state.resize(SLOTS)
	_turn.fill(Vector4(0, 0, 0, 1))
	_state.fill(Vector4(0, 0, 0, 1))
	_mark.resize(MARKS)
	_mark_of.resize(MARKS)
	var all := AABB()
	for c: Dictionary in said.covers:
		var p := Piece.new()
		p.solid = c.solid
		p.slot = c.slot
		p.falls = c.falls
		p.chips = c.chips
		p.volume = c.volume
		p.at = c.at
		p.stones = c.stones
		p.lands = c.lands
		p.low = c.low
		p.bounds = c.box
		for i in p.falls + 1:
			p.reach.append(p.bounds[i * 2].length() + p.bounds[i * 2 + 1].length())
		p.looks = c.stone_mesh
		p.chip_path = poses(c.chip_path)
		for w: Array in c.paths:
			p.paths.append(poses(w))
		var s := map.solids[p.solid]
		p.box = AABB(s.min, s.max - s.min)
		all = p.box if _of.is_empty() else all.merge(p.box)
		p.moved.resize(p.falls + 1)
		p.led.resize(p.falls + 1)
		p.off.resize(p.falls + 1)
		p.gone.resize(p.falls + 1)
		for i in p.at.size():
			_at[p.slot + i] = Vector4(p.at[i].x, p.at[i].y, p.at[i].z, 0.0)
			_place[p.slot + i] = _at[p.slot + i]
		_of.append(p)
	all = all.grow(5.0)
	_near_box = all
	_pieces = MeshInstance3D.new()
	_pieces.name = "Pieces"
	_pieces.mesh = mesh
	_pieces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pieces.custom_aabb = all
	add_child(_pieces)
	var cracks: ImageTexture = null
	if mesh.has_meta("cracks"):
		var im := Image.new()
		im.load_png_from_buffer(mesh.get_meta("cracks"))
		im.generate_mipmaps()
		cracks = ImageTexture.create_from_image(im)
	for i in mesh.get_surface_count():
		var m: ShaderMaterial = mats[mesh.surface_get_name(i)]
		m.set_shader_parameter(&"ruin_fresh", FRESH.get(mesh.surface_get_name(i), Vector3.ONE * 1.4))
		m.set_shader_parameter(&"ruin_dust", _dust_tint)
		m.set_shader_parameter(&"crack_tex", cracks)
		m.set_shader_parameter(&"ruin_bruise", 0.0 if mesh.surface_get_name(i) == "soot" else 0.8)
		_pieces.set_surface_override_material(i, m)
		_mats.append(m)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://presentation/shaders/ruin_shadow.gdshader")
	_mats.append(sm)
	_shadow = MeshInstance3D.new()
	_shadow.name = "Shadow"
	_shadow.mesh = mesh.get_meta("shadow")
	_shadow.material_override = sm
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_shadow.custom_aabb = all
	add_child(_shadow)
	for m in _mats:
		m.set_shader_parameter(&"ruin_at", _at)
	_send()
	_swap(false)


## A court without a mesh of its own: its breakable boxes, which are as high as the rules say.
func lay_plain(map: ArenaMap, boxes: Array[MeshInstance3D]) -> void:
	name = "Ruins"
	_map = map
	for i in map.cover.size():
		var p := Piece.new()
		p.solid = map.cover[i]
		_of.append(p)
	_plain = boxes


static func poses(raw: Array) -> Array:
	var out := []
	for b: PackedByteArray in raw:
		if b.is_empty():
			out.append(PackedVector4Array())
			continue
		var im := Image.create_from_data(b.size() / 8, 1, false, Image.FORMAT_RGBA16, b)
		im.convert(Image.FORMAT_RGBAF)
		out.append(im.get_data().to_vector4_array())
	return out


## Behind the cover of the warm-up everything that may come is drawn once.
func prime(on: bool) -> void:
	if _pieces == null:
		return
	_priming = on
	var all := AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	_bound(all if on else _near_box)
	_swap(hurt)
	if on and _shade_first == null and _shade != null and _shade_rest != null:      # the court's shadow without its cover, too: another mesh
		_shade_first = _shade.duplicate(0) as MeshInstance3D
		_shade_first.mesh = _shade_rest
		_shade.get_parent().add_child(_shade_first)
	elif not on and _shade_first != null:
		_shade_first.queue_free()
		_shade_first = null


## Where something of it can be. A stone that is thrown goes anywhere.
func _bound(box: AABB) -> void:
	if _pieces.custom_aabb != box:
		_pieces.custom_aabb = box
		_shadow.custom_aabb = box


func _swap(on: bool) -> void:
	hurt = on
	if _pieces == null:
		return
	_pieces.visible = on or _priming
	_shadow.visible = on or _priming
	for n in _whole:
		if String(n.name).begins_with("cover__"):
			n.visible = not on
		else:
			n.layers = 0 if on else 1        # a node of the court itself has others below it
	if _shade != null and _shade_rest != null:
		_shade.mesh = _shade_rest if on else _shade_whole


## Every tick.
func follow(w: CombatWorld) -> void:
	if w.arena == null or w.arena.solids.size() != _map.solids.size():
		return
	for p in _of:
		var s: Dictionary = w.arena.solids[p.solid]
		if s.stage != p.stage or s.wear != p.wear:
			_changed(p, int(s.stage), float(s.wear))
	_fresh = false
	for id: int in _carried.keys():
		var b := w.get_body(id)
		if b == null or not b.alive:
			let_go(id)
	if _busy:
		_step(w)


## Another round, another fight: what lay about is gone, and the next follow() shows the court as it is, without how it came to that.
func renew() -> void:
	for p in _of:
		_mend(p)
	_fresh = true
	_kept.clear()
	_freed.clear()
	_carried.clear()
	if _pieces != null:
		_bound(_near_box)
	if hurt:
		_send()
		_swap(false)


func _changed(p: Piece, stage: int, wear: float) -> void:
	if stage < p.stage or wear < p.wear:
		_mend(p)
	p.wear = wear
	p.stage = stage
	if not _plain.is_empty():
		var i := _of.find(p)
		var s := _map.solids[p.solid]
		_plain[i].scale.y = ArenaMap.STUMP / (s.max.y - s.min.y) if stage == 2 else 1.0
		return
	if stage >= 1 and p.chip < 0.0:
		p.chip = 100.0 if _fresh else 0.0
	if stage == 2 and p.fall < 0.0:            # nobody said how
		p.fall = 100.0
		p.told = 1000
		p.open = 1.0
		p.dust = 1.0
		p.way = p.solid % 4
		for k: int in p.stones[p.way]:         # its stones are somewhere, or used up
			p.gone[k] = 1.0
	if _fresh:
		p.open = _open_to(p)
		p.dust = _dust_to(p)
	p.still = false
	_busy = true
	var any := false
	for q in _of:
		any = any or q.wear > 0.0
	if any != hurt:
		_swap(any)
	_due = true


func _mend(p: Piece) -> void:
	p.stage = 0
	p.wear = 0.0
	p.open = 0.0
	p.dust = 0.0
	p.chip = -1.0
	p.fall = -1.0
	p.told = 0
	p.moved.fill(Vector3.ZERO)
	p.led.fill(Vector3.ZERO)
	p.off.fill(Vector3.ZERO)
	p.steer = false
	p.gone.fill(0.0)
	p.still = true
	for i in MARKS:
		if _mark_of[i] == p.solid + 1:
			_mark_of[i] = 0
			_mark[i] = Vector4.ZERO
	for id: int in _kept.keys():
		if _kept[id][0] == p:
			_kept.erase(id)
	for id: int in _carried.keys():
		if _carried[id][0] == p:
			_carried.erase(id)
	for i in p.at.size():
		_place[p.slot + i] = _at[p.slot + i]
		_turn[p.slot + i] = Vector4(0, 0, 0, 1)
		_state[p.slot + i] = Vector4(0, 0, 0, 1)
	_due = true


func _open_to(p: Piece) -> float:
	if p.stage == 2:
		return 1.0
	return lerpf(_cracked, 1.0, inverse_lerp(Cover.CRACKED, 1.0, p.wear)) if p.stage == 1 else HAIR * p.wear / Cover.CRACKED


func _dust_to(p: Piece) -> float:
	return [0.25 * p.wear, 0.55, 1.0][p.stage]


func _of_solid(i: int) -> Piece:
	for p in _of:
		if p.solid == i:
			return p
	return null


func told(e: Dictionary) -> void:
	var p := _of_solid(int(e.solid))
	if p == null or _pieces == null:
		return
	if String(e.type) == "cover_hit":
		_struck(p, e)
		return
	var dir: Vector3 = e.dir
	p.way = maxi(WAYS.find(dir.round()), 0)
	p.fall = 0.0
	p.told = 0
	p.steer = true
	_changed(p, 2, 1.0)
	_fresh = false
	var ids: Array = e.bodies
	for k in mini(ids.size(), 2):
		_kept[int(ids[k])] = [p, int(p.stones[p.way][k])]


## A blow leaves a bruise where it landed; lava that goes on eating makes one bruise larger.
func _struck(p: Piece, e: Dictionary) -> void:
	var at: Vector3 = e.at
	var k: float = e.k
	var r := clampf(0.15 + 0.55 * k, 0.15, 0.42)
	for i in MARKS:
		if _mark_of[i] == p.solid + 1 and Vector3(_mark[i].x, _mark[i].y, _mark[i].z).distance_to(at) < 0.28:
			_mark[i].w = minf(_mark[i].w + 0.25 * k + 0.004, 0.46)
			_due = true
			return
	_mark[_next_mark] = Vector4(at.x, at.y, at.z, r)
	_mark_of[_next_mark] = p.solid + 1
	_next_mark = (_next_mark + 1) % MARKS
	_due = true


func keeps(id: int) -> bool:
	return _kept.has(id)


## What the stone `id` looks like that one of the parts has become: {mesh, pts, rest, tint} (ruin_pack.gd), "turn": as it lies now, "at": where, "field": this,
## "id". {}: a stone like any other.
func dress(id: int) -> Dictionary:
	return _freed.get(id, {})


## Every frame: the stone `id` is there now, as large as `to`'s scale. threat: see StoneView.track.
func carry(id: int, to: Transform3D, threat: float) -> void:
	if not _carried.has(id):
		return
	var s: int = _carried[id][0].slot + _carried[id][1]
	var size := to.basis.x.length()
	var q := Quaternion(to.basis.orthonormalized())
	_place[s] = Vector4(to.origin.x, to.origin.y, to.origin.z, 1.0)
	_turn[s] = Vector4(q.x, q.y, q.z, q.w)
	_state[s] = Vector4(1.0, _state[s].y, CARRIED + threat, size)
	_bound(FAR)
	_due = true


## The stone `id` is no longer drawn here.
func let_go(id: int) -> void:
	if not _carried.has(id):
		return
	var p: Piece = _carried[id][0]
	var k: int = _carried[id][1]
	_carried.erase(id)
	p.gone[k] = 1.0
	_state[p.slot + k] = Vector4.ZERO
	_due = true


func carries(id: int) -> bool:
	return _carried.has(id)


func _is_carried(p: Piece, part: int) -> bool:
	for q: Array in _carried.values():
		if q[0] == p and q[1] == part:
			return true
	return false


func dust_tint() -> Color:
	return _dust_tint


func _step(w: CombatWorld) -> void:
	_busy = false
	_moving = false
	for id: int in _kept.keys():
		_busy = true
		_mind(w, id)
	for p in _of:
		if p.still and p.fall < 0.0:
			continue
		var open := move_toward(p.open, _open_to(p), Sim.DT * (14.0 if p.fall >= 0.0 else 5.0))
		var dust := move_toward(p.dust, _dust_to(p), Sim.DT * 1.6)
		var moving := open != p.open or dust != p.dust
		p.open = open
		p.dust = dust
		if p.chip >= 0.0 and p.chip * _fps < _chip_frames + 1:
			p.chip += Sim.DT
			moving = true
		if p.fall >= 0.0:
			if p.fall * _fps < _frames + 1:
				p.fall += Sim.DT
				moving = true
				if not _land(p):                 # (a tick has the one or the other)
					_smoke(p)
			if p.steer:
				p.steer = false
				_steer(p, w)
			if p.fall > 0.12:
				moving = _feet(p, w) or moving
			for i in p.gone.size():
				if p.gone[i] > 0.0 and p.gone[i] < 1.0:
					p.gone[i] = minf(p.gone[i] + Sim.DT / SINK, 1.0)
					moving = true
			_busy = true                         # feet may come by
		if moving:
			_busy = true
			_due = true
			_moving = true
		elif not p.still:
			_pose(p, 0.0)
			_due = true
		p.still = not moving


## The body `id` as it lies, and whether it still does.
func _mind(w: CombatWorld, id: int) -> void:
	var p: Piece = _kept[id][0]
	var k: int = _kept[id][1]
	var b := w.get_body(id)
	if b == null or not b.alive:
		_kept.erase(id)
		p.gone[k] = 0.01
		p.still = false
		return
	var end: Vector4 = _end(p, k)
	var off := Vector3(b.pos.x - end.x, 0.0, b.pos.z - end.z)
	var here := off.distance_squared_to(p.off[k])
	if b.controller >= 0 or b.liquid > 0.0 or Thermal.heat01(b) > 0.02 or b.is_projectile() or b.form != Sim.Form.CHUNK or p.fall > LANDED and here > 0.0064:
		_kept.erase(id)
		_carried[id] = [p, k]
		for m in _mats:
			m.set_shader_parameter(&"ruin_expo", VfxMaterials._expo)
		p.still = false
		var i := p.slot + k
		var look: Dictionary = p.looks[k].duplicate()
		var q := _turn[i]
		look["turn"] = Quaternion(q.x, q.y, q.z, q.w).normalized()
		look["at"] = Vector3(_place[i].x, _place[i].y, _place[i].z)
		look["field"] = self
		look["id"] = id
		_freed[id] = look
	elif p.fall <= LANDED:
		p.off[k] = off
		p.still = false


func _end(p: Piece, part: int) -> Vector4:
	return p.paths[p.way][0][part * _frames - 1] * 65.535 - OFF


## How far a part with its middle at `at`, turned by `q`, has to go over the floor so that nobody whose feet are at `feet` stands in it.
func _out_of(p: Piece, i: int, at: Vector3, q: Quaternion, feet: Vector3, hip: float) -> Vector2:
	var far := LEG + p.reach[i]
	if (at.x - feet.x) * (at.x - feet.x) + (at.z - feet.z) * (at.z - feet.z) >= far * far or at.y - p.reach[i] > feet.y + hip or at.y + p.reach[i] < feet.y:
		return Vector2.ZERO
	var b := Basis(q)
	var c := at + b * p.bounds[i * 2]
	var e := p.bounds[i * 2 + 1]
	b.x *= e.x
	b.y *= e.y
	b.z *= e.z
	var up := absf(b.x.y) + absf(b.y.y) + absf(b.z.y)
	if c.y - up > feet.y + hip or c.y + up < feet.y + 0.03:
		return Vector2.ZERO
	var d := Vector2(c.x - feet.x, c.z - feet.z)
	var best := Vector2.ZERO
	var least := INF
	for k in 4:                                      # apart along one of these: apart
		var u := d if k == 3 else Vector2(b[k].x, b[k].z)
		var l := u.length()
		if l < 0.04:
			continue
		u /= l
		var s := d.dot(u)
		if s < 0.0:
			u = -u
			s = -s
		var need := absf(b.x.x * u.x + b.x.z * u.y) + absf(b.y.x * u.x + b.y.z * u.y) + absf(b.z.x * u.x + b.z.z * u.y) + LEG - s
		if need <= 0.0:
			return Vector2.ZERO
		if need < least:
			least = need
			best = u * need
	return best


func _inside(at: Vector2, w: CombatWorld) -> Vector2:
	var lim := w.arena.half_size - 0.35
	return at.clamp(Vector2(-lim, -lim), Vector2(lim, lim))


## Before anything falls: what would come to lie where somebody stands goes past him.
func _steer(p: Piece, w: CombatWorld) -> void:
	var mid := p.box.get_center()
	for turn in 3:
		for a in w.actors:
			if Vector2(a.pos.x - mid.x, a.pos.z - mid.z).length_squared() > NEAR * NEAR:
				continue
			for i in range(1, p.falls + 1):
				var e := _end(p, i)
				var q: Vector4 = p.paths[p.way][1][i * _frames - 1] * 2.0 - Vector4.ONE
				var at := Vector3(e.x, e.y, e.z) + p.off[i] + p.led[i]
				var go := _out_of(p, i, at, Quaternion(q.x, q.y, q.z, q.w).normalized(), a.pos, TALL)
				if go == Vector2.ZERO:
					continue
				var to := _inside(Vector2(at.x, at.z) + go * 1.02, w)
				p.led[i] += Vector3(to.x - at.x, 0.0, to.y - at.z)
				if _is_kept(p, i):
					p.led[i] = p.led[i].limit_length(ASIDE)


## Whoever walks among the parts shoves them aside, and what leaned on them comes down.
func _feet(p: Piece, w: CombatWorld) -> bool:
	var any := false
	var mid := p.box.get_center()
	for a in w.actors:
		if Vector2(a.pos.x - mid.x, a.pos.z - mid.z).length_squared() > NEAR * NEAR:
			continue
		var falling := p.fall < 1.2
		for i in range(1, p.falls + 1):
			if p.gone[i] > 0.0:
				continue
			var s := p.slot + i
			var c := _place[s]
			var far := LEG + p.reach[i]
			if (c.x - a.pos.x) * (c.x - a.pos.x) + (c.z - a.pos.z) * (c.z - a.pos.z) >= far * far or _is_carried(p, i):
				continue
			var at := Vector3(c.x, c.y, c.z)
			var q := Quaternion(_turn[s].x, _turn[s].y, _turn[s].z, _turn[s].w).normalized()
			var go := _out_of(p, i, at, q, a.pos, HIP if falling else TALL)
			if go == Vector2.ZERO:
				continue
			go = _inside(Vector2(at.x, at.z) + go.limit_length(STEP * (2.0 if falling else 1.0)), w) - Vector2(at.x, at.z)
			if _is_kept(p, i):
				p.moved[i] = (p.moved[i] + Vector3(go.x, 0.0, go.y)).limit_length(ASIDE)
			else:
				p.moved[i] += Vector3(go.x, 0.0, go.y)
				if p.fall > 0.9:
					_undermine(p, w, i)
			_place[s].x += go.x
			_place[s].z += go.y
			any = true
	return any


func _is_kept(p: Piece, part: int) -> bool:
	for q: Array in _kept.values():
		if q[0] == p and q[1] == part:
			return true
	return false


## Part `i` was moved: it and what lay on it come to lie on the floor.
func _undermine(p: Piece, w: CombatWorld, i: int) -> void:
	var at := _place[p.slot + i]
	for j in range(1, p.falls + 1):
		var q := _place[p.slot + j]
		if p.gone[j] > 0.0 or absf(q.x - at.x) > 0.7 or absf(q.z - at.z) > 0.7 or j != i and _is_kept(p, j):
			continue
		var floor_y := w.arena.ground_height(q.x, q.z, 0.3) + float(p.low[p.way][j - 1])
		if q.y > floor_y + 0.004:
			p.moved[j].y -= minf(q.y - floor_y, STEP)


## Dust: a breath of it out of the joints, then a bank that rolls away from the foot, and a puff wherever a large part comes down.
func _smoke(p: Piece) -> void:
	if fields == null:
		return
	var c := p.box.get_center()
	var dir := WAYS[p.way]
	var side := dir.cross(Vector3.UP)
	var wide := absf(side.dot(p.box.size)) * 0.5
	var deep := absf(dir.dot(p.box.size)) * 0.5
	var thick := clampf(0.40 + wide * 0.5, 0.6, 1.0)      # a column has the same number of puffs in less room
	var r := fields.rng
	var tick := int(p.fall * 60.0 + 0.5)
	var few := VfxMaterials.quality == 0
	var floor_y := _map.ground_height(c.x + dir.x * (deep + 0.5), c.z + dir.z * (deep + 0.5), 0.6)
	if tick <= 6 and (tick % 2 == 0 or not few):
		for i in 2:                                 # squirts
			var out := dir * (1.0 if i == 0 else -1.0)
			var at := Vector3(c.x, floor_y + r.randf_range(0.5, 1.3), c.z) + side * r.randf_range(-wide, wide) + out * deep
			fields.puff(VfxFields.DUST, at, out * r.randf_range(1.6, 2.8) + side * r.randf_range(-0.5, 0.5), 0.05, r.randf_range(0.22, 0.36), 0.45, _dust_tint, 0.55, 5.0, 0.0, floor_y)
	elif tick >= 12 and tick < 50 and (tick % 2 == 0 or not few):
		var ahead := (tick / 2) % 2 == 0            # on both sides: out of the foot, and where the wall goes
		var out := (dir if ahead else -dir) * r.randf_range(1.2, 3.1) + side * r.randf_range(-1.3, 1.3)
		var at := Vector3(c.x, floor_y + 0.10, c.z) + side * r.randf_range(-wide, wide) + dir * ((deep + r.randf_range(0.1, 0.7)) if ahead else -deep)
		var big := r.randf_range(0.8, 1.55) * thick
		fields.puff(VfxFields.DUST, at, out + Vector3.UP * 0.12, big * 0.35, big, r.randf_range(0.85, 1.20), _dust_tint, 0.80 * thick, 2.4, 0.02, floor_y)
		if not few and tick % 4 == 0:
			var up := Vector3(c.x, floor_y + r.randf_range(0.3, 0.9), c.z) + side * r.randf_range(-wide, wide)
			fields.puff(VfxFields.DUST, up, dir * 0.7 + Vector3.UP * 0.35, 0.25, 0.70, 0.75, _dust_tint, 0.26, 2.0, 0.05, floor_y)


## Whether something came down hard in this tick.
func _land(p: Piece) -> bool:
	var l: PackedInt32Array = p.lands[p.way]
	var f := int(p.fall * _fps)
	if p.told * 3 + 2 < l.size() and l[p.told * 3] <= f:       # one a tick: a stack of tiles comes down as a clatter, not as one bang
		var i := l[p.told * 3 + 1] + 1
		var speed := l[p.told * 3 + 2] * 0.1
		p.told += 1
		var at := _place[p.slot + i]
		var hit := Vector3(at.x, _map.ground_height(at.x, at.z, 0.6), at.z)
		var hard := clampf(p.volume[i] * speed * 1.8, 0.1, 1.0)
		if fields != null and p.told <= 7:
			fields.dust_burst(hit, Vector3.UP, 0.25 + 0.55 * hard, _dust_tint)
			fields.chip_burst(VfxFields.STONE, hit, Vector3.UP, 2.0 + 3.0 * hard, 2.0, 0.044, chip_tint, hit.y, 0.9, -1.0, true)
		if heard.is_valid():
			heard.call(hit, p.volume[i], speed)
		return true
	return false


## Every drawn frame, and only while something moves.
func show_at(alpha: float) -> void:
	if not _due:
		return
	_due = _moving
	var back := (alpha - 1.0) * Sim.DT
	for p in _of:
		if not p.still:
			_pose(p, back)
	_send()


func _pose(p: Piece, back: float) -> void:
	var foot := p.slot
	var t := p.fall + back
	var bare := smoothstep(0.10, 0.45, t) if p.fall >= 0.0 else 0.0
	_state[foot] = Vector4(p.open, p.dust, bare, 1.0)
	if p.fall >= 0.0:
		var f := clampf(t * _fps, 0.0, _frames - 1.001)
		var n := int(f)
		f -= n
		var place: PackedVector4Array = p.paths[p.way][0]
		var turn: PackedVector4Array = p.paths[p.way][1]
		var toward := smoothstep(0.25, LANDED, t)
		var state := Vector4(1.0 if t > 0.06 else p.open, p.dust * bare, 0.0, 1.0)
		for i in range(1, p.falls + 1):
			var s := foot + i
			if p.gone[i] >= 1.0:
				_state[s] = Vector4.ZERO
				continue
			if not _carried.is_empty() and _is_carried(p, i):
				continue
			var a := (i - 1) * _frames + n
			var q := place[a].lerp(place[a + 1], f) * 65.535 - OFF
			var m := (p.off[i] + p.led[i]) * (toward if t < LANDED else 1.0) + p.moved[i]
			_place[s] = Vector4(q.x + m.x, q.y + m.y - p.gone[i] * 0.7, q.z + m.z, bare)
			_turn[s] = turn[a].lerp(turn[a + 1], f) * 2.0 - Vector4.ONE
			_state[s] = state
	else:
		for i in range(1, p.falls + 1):
			_state[foot + i] = Vector4(p.open, p.dust, 0.0, 1.0)
	var first := foot + p.falls + 1
	if p.chip < 0.0:
		for i in p.chips:
			_state[first + i] = Vector4(p.open, p.dust, 0.0, 1.0)
		return
	var g := clampf((p.chip + back) * _fps, 0.0, _chip_frames - 1.001)
	var k := int(g)
	g -= k
	var lies := smoothstep(0.05, 0.4, p.chip)
	for i in p.chips:
		var a := i * _chip_frames + k
		var q: Vector4 = p.chip_path[0][a].lerp(p.chip_path[0][a + 1], g) * 65.535 - OFF
		_place[first + i] = Vector4(q.x, q.y, q.z, lies)
		_turn[first + i] = p.chip_path[1][a].lerp(p.chip_path[1][a + 1], g) * 2.0 - Vector4.ONE
		_state[first + i] = Vector4(1.0, p.dust * lies, 0.0, 1.0)


func _send() -> void:
	for m in _mats:
		m.set_shader_parameter(&"ruin_place", _place)
		m.set_shader_parameter(&"ruin_turn", _turn)
		m.set_shader_parameter(&"ruin_state", _state)
	for i in _mats.size() - 1:
		_mats[i].set_shader_parameter(&"ruin_mark", _mark)
