class_name WildView
extends Node3D
## The open land for the eye (docs/OPEN_LAND.md): ground and water in tiles that get finer towards the lens, made on worker threads as one goes
## along, the trees, stones and ruins on it (WildThings), the grass round the lens (WildGrass), and a picture of the ground near by, from which
## grass and effects know how high it is and what has happened to it.

const SHADERS := "res://presentation/shaders/"
const TEX := "res://assets/textures/"
const GROUND := 256              # samples of the picture of the ground, one a metre (wild_common)
const TIGHT := [2.0, 2.6, 3.2]   # by tier: how many of its own widths away a tile is exchanged for the next coarser one
const VIEW := 2300.0             # m
const CHUNKS := [224.0, 288.0, 352.0]      # m round the lens in which things are there
const STEP := 2.5                # m the lens moves before the tiles are chosen anew
const KEPT := 420                # tiles in memory
const STAIN_WAIT := 1.2          # s a tile that has only been stained waits for more
const SPLASHES := 6
const EMBERS := 4


class Tile:
	extends RefCounted
	var key := Vector3i.ZERO
	var land: MeshInstance3D = null
	var water: MeshInstance3D = null
	var seen := 0
	var busy := false
	var again := false           # the ground has changed since it was asked for
	var old := false             # ... since it was made
	var shown := false


var map: WildMap
var things: WildThings
var grass: WildGrass
var puffs: WildPuffs             # dust, smoke, spray
var bits: WildBits               # clods, stones, drops
var sparks: WildSparks
var fires: WildFires
var greats: GreatFx
var world: CombatWorld = null
var film: FilmCam = null         # is told of great forms and their blows
var env: Environment             # whose exposure follows the day and the flashes (ArenaView)
var eye := Vector3(INF, 0, 0)    # where the lens was when the tiles were chosen
var land_mat: ShaderMaterial
var water_mat: ShaderMaterial
var mats: Array[ShaderMaterial] = []       # all that want to know where the lens is
var _theme := {}
var _sun := Vector3.UP
var _quality := 1
var _tiles := {}                 # Vector3i(level, x, z) -> Tile
var eye_now := Vector3.ZERO      # where the lens is
var _tick := 0
var _queue: Array = []           # [how urgent, Vector3i or Vector2i (a chunk)]
var _jobs := {}                  # task id -> true
var _done: Array = []
var _lock := Mutex.new()
var _bare := DisplayServer.get_name() == "headless"      # see WildTiles.made
var _asked := {}                 # Vector2i: chunks under way
var _stains := {}                # Vector2i -> s until its tiles are made anew
var _ground: Image
var _tones: Image
var _ground_tex: ImageTexture
var _tone_tex: ImageTexture
var _in_picture := {}            # Vector2i -> true: chunks the picture holds
var _repaint := false
var _rings: Array[Vector4] = []
var _embers: Array[Vector4] = []
var _storm := Vector4.ZERO
var _wide := 0.75


func setup(m: WildMap, theme: Dictionary, shared: Dictionary, quality: int) -> void:
	map = m
	_theme = theme
	_quality = quality
	_sun = (theme.sun_dir as Vector3).normalized()
	_ground = Image.create(GROUND, GROUND, false, Image.FORMAT_RF)
	_tones = Image.create(GROUND, GROUND, false, Image.FORMAT_RGBA8)
	_ground_tex = ImageTexture.create_from_image(_ground)
	_tone_tex = ImageTexture.create_from_image(_tones)
	land_mat = material("wild_land", shared, {"meadow_color": tex("meadow_color", "yard_color"), "meadow_detail": tex("meadow_detail", "yard_detail"),
		"soil_color": tex("soil_color", "yard_color"), "soil_detail": tex("soil_detail", "yard_detail"), "strata_color": tex("strata_color", "drywall_color"),
		"strata_detail": tex("strata_detail", "drywall_detail"), "char_color": tex("char_color", "yard_color"), "wetness": theme.wetness})
	water_mat = material("wild_water", shared, {"ripple_tex": tex("water_ripple"), "deep_color": theme.water, "mirror": theme.mirror, "wind": theme.wind})
	water_mat.render_priority = -4
	things = WildThings.new()
	add_child(things)
	things.setup(self, shared)
	grass = WildGrass.new()
	add_child(grass)
	grass.setup(self, shared)
	puffs = WildPuffs.new()
	add_child(puffs)
	puffs.setup(self, shared)
	bits = WildBits.new()
	add_child(bits)
	bits.setup(self, shared)
	sparks = WildSparks.new()
	add_child(sparks)
	sparks.setup(self)
	fires = WildFires.new()
	add_child(fires)
	fires.setup(self, shared)
	greats = GreatFx.new()
	add_child(greats)
	greats.setup(self, shared)
	set_quality(quality)


## Whose things move here.
func bind(w: CombatWorld) -> void:
	world = w
	things.world = w
	greats.world = w
	greats.clear()
	puffs.clear()
	bits.clear()
	sparks.clear()


## What the simulation has told in this tick.
func handle(evs: Array[Dictionary]) -> void:
	things.handle(evs)
	greats.handle(evs, eye)
	if film == null:
		return
	for e in evs:
		if e.type == "great":
			if e.phase == "loose":
				film.begins(e.great)
			elif e.phase == "hit":
				film.blow(e.element, e.power, e.at, e.great.owner == film.who)
		elif e.type == "tree_down" or e.type == "thud" and e.k > 0.5:
			film.rig.shake(clampf(float(e.get("k", 0.7)) * (1.0 - eye.distance_to(e.at) / 45.0), 0.0, 0.6))


## How much darker the day gets for a great form (FilmCam), and how the picture is flooded by its light, against which the eye then closes.
func dim(k: float) -> void:
	if env == null:
		return
	var calm := VfxMaterials.flash_scale()
	var e := float(_theme.exposure) * (1.0 - 0.62 * k) * (1.0 - 0.42 * greats.glare * (1.0 - k)) * (1.0 + 1.9 * greats.heat * calm)
	if absf(e - env.tonemap_exposure) > 0.002:
		env.tonemap_exposure = e


## Every frame: a storm that bends grass, trees and flames: x, z, how far it reaches, how strong.
func in_storm(s: Vector4) -> void:
	if s == _storm:
		return
	_storm = s
	grass.say("storm", s)
	things.say("storm", s)
	(fires.material_override as ShaderMaterial).set_shader_parameter("storm", s)


static func tex(nm: String, other := "") -> Texture2D:
	var p := TEX + nm + ".png"
	return load(p) if ResourceLoader.exists(p) else (tex(other) if other != "" else null)


func material(shader: String, shared: Dictionary, own := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADERS + shader + ".gdshader")
	for k: String in shared:
		m.set_shader_parameter(k, shared[k])
	m.set_shader_parameter("ground_tex", _ground_tex)
	m.set_shader_parameter("tone_tex", _tone_tex)
	m.set_shader_parameter("grunge_tex", tex("grunge"))
	for k: String in own:
		m.set_shader_parameter(k, own[k])
	mats.append(m)
	return m


func set_quality(q: int) -> void:
	_quality = clampi(q, 0, 2)
	eye = Vector3(INF, 0, 0)
	things.set_quality(_quality)
	grass.set_quality(_quality)
	puffs.set_quality(_quality)
	bits.set_quality(_quality)
	sparks.set_quality(_quality)
	fires.set_quality(_quality)
	greats.set_quality(_quality)


## m from the lens to which tiles of this level are drawn.
func range_of(level: int) -> float:
	return float(TIGHT[_quality]) * WildTiles.span(level)


# ================================================================ every frame

func look(at: Vector3, dt: float) -> void:
	eye_now = at
	for m in mats:
		m.set_shader_parameter("eye", at)
	_collect()
	_changed(dt)
	if Vector2(at.x - eye.x, at.z - eye.z).length() > STEP or eye.x == INF:
		eye = at
		_choose()
	_feed()
	if _repaint:
		_repaint = false
		_ground_tex.update(_ground)
		_tone_tex.update(_tones)
	things.look(at, dt)
	grass.look(at)
	_tread()
	greats.look(at, dt)
	fires.look(world, at, dt)
	puffs.look(at, dt)
	bits.look(at, dt)
	sparks.look(at, dt)
	_age(dt)


## Grass gives way to whoever stands in it.
func _tread() -> void:
	if world == null:
		return
	var spots := PackedVector4Array()
	for a in world.actors:
		if spots.size() < WildGrass.FEET and a.pos.distance_to(eye) < 30.0:
			var wide := 0.75
			if a.action != null and a.action.id == "great":      # what is gathered presses it down all round them
				wide = lerpf(2.0, 7.5, float(a.action.data.power))
			_wide = lerpf(_wide, wide, 0.06) if a.id == 1 or spots.is_empty() else wide
			spots.append(Vector4(a.pos.x, a.pos.z, _wide if spots.is_empty() else wide, 1.0 if a.grounded else 0.0))
	grass.feet(spots)


## Everything that is to be seen from here is made before this returns (the curtain is still down).
func settle(at: Vector3) -> void:
	look(at, 0.0)
	var t0 := Time.get_ticks_msec()
	while (not _queue.is_empty() or not _jobs.is_empty()) and Time.get_ticks_msec() - t0 < 20000:
		OS.delay_usec(400)
		if _collect():
			_choose()
		_feed()
	_ground_tex.update(_ground)
	_tone_tex.update(_tones)
	things.settle(at)


func _exit_tree() -> void:
	_queue.clear()
	for id: int in _jobs:
		WorkerThreadPool.wait_for_task_completion(id)
	_jobs.clear()
	_done.clear()


# ================================================================ tiles

func _choose() -> void:
	_tick += 1
	_queue.clear()
	var top := WildTiles.LEVELS - 1
	var s := float(WildTiles.span(top))
	for z in range(floori((eye.z - VIEW) / s), floori((eye.z + VIEW) / s) + 1):
		for x in range(floori((eye.x - VIEW) / s), floori((eye.x + VIEW) / s) + 1):
			if _away(top, x, z) < VIEW:
				_visit(_tile(Vector3i(top, x, z)))
	for t: Tile in _tiles.values():
		if t.seen != _tick and t.shown:
			_show(t, false)
	_need_chunks()
	_queue.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])       # the most urgent last
	if _tiles.size() > KEPT:
		for k: Vector3i in _tiles.keys():
			var t: Tile = _tiles[k]
			if t.seen < _tick - 40 and not t.busy:
				_drop(t)
				_tiles.erase(k)


func _away(level: int, x: int, z: int) -> float:
	var s := float(WildTiles.span(level))
	return Vector2(maxf(maxf(x * s - eye.x, eye.x - (x + 1) * s), 0.0), maxf(maxf(z * s - eye.z, eye.z - (z + 1) * s), 0.0)).length()


func _tile(key: Vector3i) -> Tile:
	var t: Tile = _tiles.get(key)
	if t == null:
		t = Tile.new()
		t.key = key
		_tiles[key] = t
	t.seen = _tick
	if (t.land == null or t.old) and not t.busy:
		_queue.append([_away(key.x, key.y, key.z) / WildTiles.span(key.x) - key.x * 4.0 if t.land == null else key.x - 50.0, key])
	return t


func _visit(t: Tile) -> void:
	var l := t.key.x
	if l > 0 and _away(l, t.key.y, t.key.z) < range_of(l - 1):
		var kids: Array[Tile] = []
		var all := true
		for i in 4:
			var k := _tile(Vector3i(l - 1, t.key.y * 2 + (i & 1), t.key.z * 2 + (i >> 1)))
			kids.append(k)
			all = all and k.land != null
		if all:
			_show(t, false)
			for k in kids:
				_visit(k)
			return
		for k in kids:
			_hide_below(k)
	_show(t, true)


func _hide_below(t: Tile) -> void:
	_show(t, false)
	if t.key.x > 0:
		for i in 4:
			var k: Tile = _tiles.get(Vector3i(t.key.x - 1, t.key.y * 2 + (i & 1), t.key.z * 2 + (i >> 1)))
			if k != null and k.shown:
				_hide_below(k)


func _show(t: Tile, on: bool) -> void:
	t.shown = on
	if t.land != null:
		t.land.visible = on
	if t.water != null:
		t.water.visible = on


func _drop(t: Tile) -> void:
	if t.land != null:
		t.land.queue_free()
	if t.water != null:
		t.water.queue_free()
	t.land = null
	t.water = null


## The things within sight need their chunks.
func _need_chunks() -> void:
	var far: float = CHUNKS[_quality]
	var n := ceili(far / WildMap.CHUNK)
	var mid := Vector2i(floori(eye.x / WildMap.CHUNK), floori(eye.z / WildMap.CHUNK))
	for z in range(-n, n + 1):
		for x in range(-n, n + 1):
			var k := mid + Vector2i(x, z)
			var d := _away(0, k.x, k.y)
			if d > far:
				continue
			if not map.chunks.has(k):
				if not _asked.has(k):
					_queue.append([d / 32.0 - 6.0 + (12.0 if d > 130.0 else 0.0), k])
			elif d < GROUND * 0.5 - 8.0 and not _in_picture.has(k):
				_paint(k)


func _feed() -> void:
	var most := clampi(OS.get_processor_count() - 1, 1, 4)
	while _jobs.size() < most and not _queue.is_empty():
		var what: Variant = _queue.pop_back()[1]
		if what is Vector2i:
			if not map.chunks.has(what) and not _asked.has(what):
				_asked[what] = true
				_start(_make_chunk.bind(what))
			continue
		var t: Tile = _tiles.get(what)
		if t == null or t.busy or t.land != null and not t.old:
			continue
		t.busy = true
		t.again = false
		t.old = false
		_start(_make_tile.bind(what, _known(what), range_of((what as Vector3i).x)))


func _start(job: Callable) -> void:
	_jobs[WorkerThreadPool.add_task(job, true, "open land")] = true


## The chunks under a tile as they are now, with a margin for its normals. Arrays are copied only when somebody writes to them.
func _known(key: Vector3i) -> Dictionary:
	var out := {}
	var s := WildTiles.span(key.x)
	var m := 2 << key.x
	for z in range((key.z * s - m) >> 5, (((key.z + 1) * s + m) >> 5) + 1):
		for x in range((key.y * s - m) >> 5, (((key.y + 1) * s + m) >> 5) + 1):
			var c: WildMap.Chunk = map.chunks.get(Vector2i(x, z))
			if c != null and (c.edited or key.x < 3):
				out[Vector2i(x, z)] = [c.h, c.tone]
	return out


func _make_tile(key: Vector3i, known: Dictionary, range_m: float) -> void:
	var r := WildTiles.build(map, key.x, Vector2i(key.y, key.z), known, _sun, range_m, _bare)
	r["key"] = key
	_lock.lock()
	_done.append(r)
	_lock.unlock()


func _make_chunk(key: Vector2i) -> void:
	var c := map.make_chunk(key)
	var r := {"chunk": c, "pack": WildThings.pack(c.things)}
	_lock.lock()
	_done.append(r)
	_lock.unlock()


## Takes in what the workers have finished. True when there was something.
func _collect() -> bool:
	for id: int in _jobs.keys():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_jobs.erase(id)
	_lock.lock()
	var got := _done
	_done = []
	_lock.unlock()
	var anew := false
	for r: Dictionary in got:
		if r.has("chunk"):
			var c: WildMap.Chunk = r.chunk
			_asked.erase(c.key)
			if not map.chunks.has(c.key):
				map.adopt(c)
				things.chunk_in(c.key, r.pack)
			else:
				things.chunk_in(c.key, WildThings.pack((map.chunks[c.key] as WildMap.Chunk).things))
			if _away(0, c.key.x, c.key.y) < GROUND * 0.5 - 8.0:
				_paint(c.key)
			continue
		var t: Tile = _tiles.get(r.key)
		if t == null:
			continue
		t.busy = false
		if t.land == null:
			t.land = _instance(land_mat, t.key)
			t.land.visible = t.shown
			anew = true
		t.land.mesh = WildTiles.made(r.mesh)
		if r.water != null:
			if t.water == null:
				t.water = _instance(water_mat, t.key)
				t.water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			t.water.mesh = WildTiles.made(r.water)
			t.water.visible = t.shown
		elif t.water != null:
			t.water.queue_free()
			t.water = null
		if t.again:
			t.old = true
			_queue.append([-50.0, t.key])
	if anew and eye.x != INF:
		_choose()
	return not got.is_empty()


func _instance(mat: ShaderMaterial, key: Vector3i) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.material_override = mat
	var s := float(WildTiles.span(key.x))
	add_child(mi)
	mi.position = Vector3(key.y * s, 0, key.z * s)
	return mi


# ================================================================ the ground changes

func _changed(dt: float) -> void:
	if not map.dirty.is_empty():
		for k: Vector2i in map.dirty:
			things.chunk_dirty(k)
			if _in_picture.has(k) or _away(0, k.x, k.y) < GROUND * 0.5 - 8.0:
				_paint(k)
			if map.dirty[k] >= 2:
				_stains.erase(k)
				_anew(k, -80.0)
			elif not _stains.has(k):
				_stains[k] = STAIN_WAIT
		map.dirty.clear()
	for k: Vector2i in _stains.keys():
		_stains[k] -= dt
		if _stains[k] <= 0.0:
			_stains.erase(k)
			_anew(k, 0.0)


## The tiles over this chunk are made again, the finest first.
func _anew(k: Vector2i, urgent: float) -> void:
	for l in WildTiles.LEVELS:
		for o: Vector2i in ([Vector2i.ZERO, Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)] if l == 0 else [Vector2i.ZERO]):
			var t: Tile = _tiles.get(Vector3i(l, (k.x + o.x) >> l, (k.y + o.y) >> l))
			if t == null or t.land == null:
				continue
			if t.busy:
				t.again = true
			else:
				t.old = true
				_queue.append([urgent + l, t.key])


func _paint(k: Vector2i) -> void:
	var c: WildMap.Chunk = map.chunks.get(k)
	if c == null:
		return
	var at := Vector2i(posmod(k.x, GROUND / 32), posmod(k.y, GROUND / 32)) * 32
	var all := Rect2i(0, 0, 32, 32)
	_ground.blit_rect(Image.create_from_data(32, 32, false, Image.FORMAT_RF, c.h.to_byte_array()), all, at)
	_tones.blit_rect(Image.create_from_data(32, 32, false, Image.FORMAT_RGBA8, c.tone), all, at)
	_in_picture[k] = true
	_repaint = true
	for o: Vector2i in [Vector2i(8, 0), Vector2i(-8, 0), Vector2i(0, 8), Vector2i(0, -8), Vector2i(8, 8), Vector2i(-8, 8), Vector2i(8, -8), Vector2i(-8, -8)]:
		_in_picture.erase(k + o)


# ================================================================ rings and embers

## Something fell into the water here.
func ring(at: Vector3, how: float) -> void:
	_rings.append(Vector4(at.x, at.z, 0.0, minf(1.2, how)))
	if _rings.size() > SPLASHES:
		_rings.pop_front()


## Glowing ground: x, z, radius, how much (GreatFx says it anew every frame).
func glow(spots: Array[Vector4]) -> void:
	_embers = spots.slice(0, EMBERS)


func _age(dt: float) -> void:
	for i in range(_rings.size() - 1, -1, -1):
		_rings[i].z += dt
		if _rings[i].z > 5.0:
			_rings.remove_at(i)
	water_mat.set_shader_parameter("ring_n", _rings.size())
	if not _rings.is_empty():
		var all := PackedVector4Array(_rings)
		all.resize(SPLASHES)
		water_mat.set_shader_parameter("rings", all)
	land_mat.set_shader_parameter("ember_n", _embers.size())
	if not _embers.is_empty():
		var all := PackedVector4Array(_embers)
		all.resize(EMBERS)
		land_mat.set_shader_parameter("embers", all)
