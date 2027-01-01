class_name GreatCues
extends RefCounted
## The open land and its great forms, heard (docs/OPEN_LAND.md). The loops are worked out afresh from the world every tick, so whatever is
## gone is silent; the single blows come from the events, and of many at once only the strongest are played. Just before a blow everything
## holds its breath. Read-only: never touches the sim.

const HUSH_S := 0.15             # of near silence before a blow ...
const HUSH_DB := -34.0
const HUSH_MOST := 0.45          # ... and never longer than this, whatever becomes of the blow
const IDLE_S := 0.6              # the sim stands still that long (a result card): nothing goes on sounding
const FIRE_TICKS := 12           # how often the fires are looked over
const ELEMENTS: Array[String] = ["earth", "water", "fire", "air"]
## What drops back when a gathering is broken off.
const LOST := ["stone_tumble", "water_splash", "flame_out", "air_bend"]
## Ticks that pass before the same kind of blow is heard again: teeth, thuds and breakers come in crowds.
const GAP := {"tooth": 4, "thud": 5, "small": 4, "tree": 7, "crack": 6, "splash": 8, "breaks": 24, "ruin": 150, "light": 30}
const SUN_RISE_S := 1.6          # the fall's rush is at its height this far into the file

var audio: AudioDirector
var world: CombatWorld
var player_id := -1
var hush_left := 0.0             # s of the present silence, 0 = none

var _on := {}                    # key -> name of the loop that sounds under it
var _next := {}                  # kind of blow -> first tick it may sound again
var _blocks: Array[int] = []     # ticks at which blocks of a ruin came loose
var _hushed := {}                # what the silence has already been taken for
var _fires: Array = []           # [at, how much] of what burns, as it was last looked over
var _tick := 0
var _idle := 0.0


func _init(director: AudioDirector) -> void:
	audio = director


func bind(w: CombatWorld, pid: int) -> void:
	world = w
	player_id = pid
	forget()


func forget() -> void:
	release()
	_stop_loops()
	_next.clear()
	_blocks.clear()
	_hushed.clear()
	_fires.clear()
	_tick = 0
	_idle = 0.0


## The keys of the loops that sound now (tests and tools).
func sounding() -> Dictionary:
	return _on


## Does a great form still live? The crater of a sun that has fallen long ago does not count.
static func lives(w: CombatWorld) -> bool:
	if w == null or w.wild == null:
		return false
	for g in w.wild.greats:
		if g.element != Sim.Element.FIRE or not g.data.burst or float(g.data.hot) > 0.75:
			return true
	return false


## Once per sim tick, before anything else plays, so that the great blows are first in their stack.
func handle(events: Array[Dictionary]) -> void:
	if world == null or world.wild == null:
		return
	_tick += 1
	_idle = 0.0
	var teeth: Array[Dictionary] = []
	var thuds: Array[Dictionary] = []
	var trees: Array[Dictionary] = []
	var breaks: Array[Dictionary] = []
	for e in events:
		match String(e.get("type", "")):
			"great":
				_great(e)
			"tooth":
				teeth.append(e)
			"thud":
				thuds.append(e)
			"tree_down":
				trees.append(e)
			"wave_breaks":
				breaks.append(e)
			"tree_cracks":
				if _due("crack"):
					audio.play("great_tree_crack", e.at + Vector3(0, 1.5, 0), 0.0, 0.1)
			"splash":
				if _due("splash"):
					var k := float(e.k)
					audio.play("great_big_splash" if k > 0.5 else "water_splash", e.at, lerpf(-6.0, 0.0, clampf(k, 0.0, 1.0)), 0.08)
			"thing_lit":
				if _due("light"):
					audio.play("fire_ignite", e.at + Vector3(0, 2.0, 0), 2.0, 0.08, 0.8)
			"thing_loose":
				if e.thing.kind == WildThing.K.BLOCK:
					_ruin(e.thing.pos)
			"thing_gone":
				var th: WildThing = e.thing
				if e.get("broken", false) and th.kind == WildThing.K.TOOTH:
					thuds.append({"at": e.at, "k": clampf(th.size / 12.0, 0.3, 1.5), "thing": th})
	_strongest(teeth, "tooth", func(e: Dictionary) -> float: return e.thing.size)
	_strongest(thuds, "thud", func(e: Dictionary) -> float: return e.k)
	_strongest(trees, "tree", func(e: Dictionary) -> float: return e.thing.h)
	_strongest(breaks, "breaks", func(e: Dictionary) -> float: return e.k)
	_loops()


## The real clock: the silence ends and a world that stands still falls quiet.
func update(dt: float, paused: bool) -> void:
	if paused:
		release()
		return
	if hush_left > 0.0:
		hush_left -= dt
		if hush_left <= 0.0:
			release()
	if _on.is_empty():
		return
	_idle += dt
	if _idle > IDLE_S:
		_stop_loops()


## Holds everything down until the blow (release) or HUSH_MOST. `what` takes it once.
func hush(what: String) -> void:
	if _hushed.has(what):
		return
	_hushed[what] = true
	hush_left = HUSH_MOST
	AudioBuses.set_hush(HUSH_DB)


func release() -> void:
	hush_left = 0.0
	AudioBuses.set_hush(0.0)


func _due(kind: String) -> bool:
	if _tick < int(_next.get(kind, 0)):
		return false
	_next[kind] = _tick + int(GAP[kind])
	return true


func _strongest(list: Array[Dictionary], kind: String, size: Callable) -> void:
	if list.is_empty():
		return
	var best: Dictionary = list[0]
	for e in list:
		if float(size.call(e)) > float(size.call(best)):
			best = e
	var k: float = size.call(best)
	if kind == "thud" and k < 0.2:
		if _due("small"):
			audio.play("stone_impact_small", best.at, -3.0, 0.15)
		return
	if not _due(kind):
		return
	match kind:
		"tooth":
			var x := clampf(k / 14.0, 0.0, 1.0)
			audio.play("great_tooth", best.at, lerpf(-6.0, 0.0, x), 0.1, lerpf(1.25, 0.8, x))
		"thud":
			var x := clampf(k / 1.4, 0.0, 1.0)
			audio.play("great_rock_thud", best.at, lerpf(-11.0, 0.0, x), 0.08, lerpf(1.3, 0.85, x))
		"tree":
			var x := clampf((k - 5.0) / 10.0, 0.0, 1.0)
			audio.play("great_tree_fall", best.from, lerpf(-4.0, 0.0, x), 0.08, lerpf(1.15, 0.88, x))
			if best.get("water", false):
				audio.play("great_big_splash", best.at, -2.0, 0.08)
		"breaks":
			audio.play("great_wave_break", best.at, lerpf(-9.0, 0.0, clampf(k, 0.0, 1.0)), 0.08, lerpf(1.2, 0.9, clampf(k, 0.0, 1.0)))


## Several blocks of a ruin coming loose within half a second are a collapse.
func _ruin(at: Vector3) -> void:
	_blocks.append(_tick)
	while _blocks[0] < _tick - 30:
		_blocks.pop_front()
	if _blocks.size() >= 3 and _due("ruin"):
		audio.play("great_ruin_collapse", at, 0.0, 0.08)


func _great(e: Dictionary) -> void:
	var g: Great = e.get("great", null)
	var el := int(e.get("element", g.element if g != null else 0))
	var p := float(e.get("power", g.power if g != null else 0.0))
	var db := lerpf(-6.0, 0.0, p)
	var pitch := lerpf(1.12, 0.92, p)
	match String(e.phase):
		"gather":
			var a := world.get_actor(int(e.actor))
			if a != null:
				_hushed.erase("loose%d" % a.id)
		"full":
			var a := world.get_actor(int(e.actor))
			if a != null:
				audio.play("great_full", a.chest(), 0.0, 0.0)
		"lost":
			var a := world.get_actor(int(e.actor))
			release()
			if a != null:
				audio.play(LOST[el], a.chest(), db + 2.0, 0.05, 0.8)
		"loose":
			release()
			if el == Sim.Element.FIRE:
				audio.play("great_sun_fall", g.pos, db, 0.02, clampf(SUN_RISE_S / float(g.data.time), 0.8, 1.6))
			else:
				audio.play("great_loose_" + ELEMENTS[el], g.from + Vector3(0, 1.0, 0), db, 0.03, pitch)
		"hit":
			release()
			if el == Sim.Element.EARTH:
				audio.play("great_earth_peak", e.at + Vector3(0, 3.0, 0), db, 0.02, pitch)
			elif el == Sim.Element.FIRE:
				audio.play("great_sun_burst", e.at + Vector3(0, 3.0, 0), db, 0.02, pitch)
				if e.get("water", false):
					audio.play("great_big_splash", e.at, 0.0, 0.05, 0.75)
					audio.play("great_quench", e.at, 0.0, 0.05)
		"quenched":
			audio.play("great_quench", e.at, 0.0, 0.05)
		"end":
			if g == null:
				return
			if g.element == Sim.Element.AIR:
				audio.play("great_storm_end", g.pos + Vector3(0, 4.0, 0), db, 0.03, pitch)
			elif g.element == Sim.Element.WATER:
				audio.play("great_wave_break", g.pos, db - 9.0, 0.05, 0.85)      # what is left of it falls down


# ------------------------------------------------------------ loops

func _want(want: Dictionary, key: String, nm: String, at: Vector3, db: float, pitch: float = 1.0) -> void:
	want[key] = nm
	audio.keyed_loop(key, nm, true, at, db, pitch)


func _loops() -> void:
	var want := {}
	for a in world.actors:
		var act := a.action
		if act == null or act.id != "great":
			continue
		if act.phase == ActionInst.P.ACTIVE:
			if not act.data.has("great") and float(act.def.contact) - act.t <= HUSH_S:
				hush("loose%d" % a.id)
		elif act.phase != ActionInst.P.RECOVERY:
			var p := float(act.data.get("power", 0.0))
			var at := Great.sun_over(a, p) if act.element == Sim.Element.FIRE else a.chest()
			_want(want, "great:gather%d" % a.id, "great_gather_%s_loop" % ELEMENTS[act.element], at, lerpf(-13.0, 0.0, p), lerpf(0.82, 1.12, p))
	for g in world.wild.greats:
		_form(want, g)
	_fire_loops(want)
	for key: String in _on.keys():
		if not want.has(key):
			audio.keyed_loop(key, "", false, Vector3.ZERO)
	_on = want


func _form(want: Dictionary, g: Great) -> void:
	var key := "great:%d" % g.id
	var db := lerpf(-6.0, 0.0, g.power)
	match g.element:
		Sim.Element.EARTH:
			if g.data.peak != null:
				return
			if (float(g.data.long) - float(g.data.at)) / Great.TEETH_SPEED <= HUSH_S:
				hush("hit%d" % g.id)
			_want(want, key, "great_earth_run_loop", g.pos + Vector3(0, 1.0, 0), db, lerpf(1.1, 0.95, g.power))
		Sim.Element.WATER:
			# the front is wide: it sounds from where it is nearest
			var x := clampf((audio.listener.position - g.pos).dot(g.side), -g.size, g.size)
			var at := g.pos + g.side * x - g.dir * (x * x) * 0.16 / g.size + Vector3(0, float(g.data.high) * 0.5, 0)
			var grown := clampf(float(g.data.high) / g.height, 0.1, 1.0)
			_want(want, key, "great_wave_loop", at, db + linear_to_db(grown), lerpf(1.12, 0.9, g.power))
		Sim.Element.FIRE:
			if not g.data.burst:
				if (1.0 - float(g.data.way)) * float(g.data.time) <= HUSH_S:
					hush("hit%d" % g.id)
				_want(want, key, "great_gather_fire_loop", g.pos, db, lerpf(1.12, 0.95, g.power))
			elif not g.data.water and float(g.data.hot) > 0.1:
				_want(want, key, "lava_bubble_loop", g.at, lerpf(-6.0, 4.0, float(g.data.hot)), 0.75)
		Sim.Element.AIR:
			var strong := maxf(float(g.data.strong), 0.05)
			var fade := db + linear_to_db(strong)
			_want(want, key + "low", "great_storm_low_loop", g.pos + Vector3(0, 2.0, 0), fade, lerpf(1.1, 0.9, g.power))
			_want(want, key + "high", "great_storm_high_loop", g.pos + Vector3(0, g.height * 0.35, 0), fade, lerpf(0.85, 1.1, strong))


## One fire where the nearest flame is, a second in the middle of the rest when that is somewhere else.
func _fire_loops(want: Dictionary) -> void:
	var wild := world.wild
	if wild.burning.is_empty() and wild.grass.is_empty():
		_fires.clear()
		return
	if _tick % FIRE_TICKS == 0 or _fires.is_empty():
		var ear := audio.listener.position
		var near := Vector3.ZERO
		var best := INF
		var middle := Vector3.ZERO
		var n := 0
		for t in wild.burning:
			middle += t.pos
			n += 1
			if t.pos.distance_squared_to(ear) < best:
				best = t.pos.distance_squared_to(ear)
				near = t.pos
		for k: Vector2i in wild.grass:
			var q := Wild.cell_at(k)
			var at := Vector3(q.x, ear.y - 2.0, q.y)
			middle += at
			n += 1
			if at.distance_squared_to(ear) < best:
				best = at.distance_squared_to(ear)
				near = at
		middle /= n
		var much := clampf((wild.burning.size() * 3.0 + wild.grass.size()) / 120.0, 0.0, 1.0)
		_fires = [[near + Vector3(0, 1.0, 0), much]]
		if middle.distance_to(near) > 8.0:
			_fires.append([middle, much])
	for i in _fires.size():
		_want(want, "great:fire%d" % i, "great_wildfire_loop", _fires[i][0], lerpf(-8.0, 3.0, float(_fires[i][1])), 1.0 - 0.08 * i)


func _stop_loops() -> void:
	for key: String in _on.keys():
		audio.keyed_loop(key, "", false, Vector3.ZERO)
	_on = {}
