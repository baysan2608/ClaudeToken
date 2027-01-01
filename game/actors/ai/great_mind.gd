class_name GreatMind
extends RefCounted
## Who waits in the open land (OpenLand.RIVAL_AT): at rest until somebody strikes at them, then they answer from afar with the great forms and close by
## with the blows of the courts. No search for ways as in AiBrain: the land is open, and what stands about in it stops nobody for long. Once a form is
## let loose at full strength it is too late to run: they see the other gather, and either ride off sideways or gather against it.

const KEEP := Vector2(24.0, 44.0)        # m they like to be away
const CLOSE := 13.0                      # m: nearer than this they strike as in the courts
const REACT := Vector2(0.35, 0.80)       # s
const PAUSE := Vector2(2.6, 5.0)         # s between two of their forms
const GATHER := Vector2(1.2, 2.6)        # s
const FIRST := 1.6                       # s from being woken to their first
const BLOWS := Vector2(0.8, 1.7)

var w: CombatWorld
var me: ActorState
var asleep := true
var intent := ActorIntent.new()
var rng := RandomNumberGenerator.new()
var dodges := 0.6                        # of the times the other gathers; else they gather too
var loosed := 0                          # forms so far (tests)
var _t := 0.0
var _next := 0.0
var _until := -1.0                       # they gather until then
var _begun := 0.0
var _element := 0
var _side := 1.0
var _turn := 0.0
var _blow := 0.0
var _evade := 0.0
var _guard := -1.0
var _watch := INF                        # the other gathers: when they act on it; INF: nobody does
var _off := false                        # ... by riding away
var _seen := {}                          # Great.id -> when they see it
var _was := Vector3.ZERO


func _init(world: CombatWorld, actor: ActorState, seed_value: int = 3) -> void:
	w = world
	me = actor
	rng.seed = seed_value
	_element = me.element


func wake() -> void:
	if asleep:
		asleep = false
		_next = _t + FIRST
		_blow = _t + 0.8
		_until = -1.0


func think(dt: float) -> ActorIntent:
	intent.clear()
	_t += dt
	var foe := w.get_actor(me.lock_target)
	if asleep or me.health <= 0.0 or me.stun > 0.0 or foe == null or foe.health <= 0.0:
		_until = -1.0
		_next = maxf(_next, _t + 0.9)
		return intent
	me.focus = maxf(me.focus, 40.0)      # out here nobody runs dry
	var to := foe.pos - me.pos
	to.y = 0.0
	var far := to.length()
	var dir := to / maxf(far, 0.01)
	var out := _way_out()
	if foe.action == null or foe.action.id != "great" or foe.action.data.has("great"):
		_watch = INF
	elif _watch == INF:
		_watch = _t + rng.randf_range(REACT.x, REACT.y)
		_off = rng.randf() < dodges
		if not _off:
			_next = minf(_next, _watch)
	elif _off and _t >= _watch and out == Vector3.ZERO and _until < 0.0:
		out = Vector3(-dir.z, 0, dir.x) * _side
	if out != Vector3.ZERO:
		if _until >= 0.0:
			intent.tech_cancel = true
			_until = -1.0
			_next = _t + 0.8
		_go(out, true)
	elif _until >= 0.0:
		_gathers()
	elif far < CLOSE:
		_close(dir, far)
	elif _t >= _next and me.grounded and me.action == null:
		if me.element != _element:
			intent.element_select = _element
		else:
			intent.great_pressed = true
			intent.great_held = true
			_begun = _t
			_until = _t + rng.randf_range(GATHER.x, GATHER.y)
	else:
		_walk(dir, far)
	return intent


func _gathers() -> void:
	var at_it := me.action != null and me.action.id == "great"
	intent.great_held = _t < _until
	if _t >= _until or not at_it and _t > _begun + 0.25:
		loosed += int(at_it)
		_until = -1.0
		_next = _t + rng.randf_range(PAUSE.x, PAUSE.y)
		_element = _other()


## Another element than the last, out of those they have; no sun on somebody who stands right before them.
func _other() -> int:
	var can: Array[int] = []
	for e in 4:
		if me.elements[e] and e != _element:
			can.append(e)
	return can[rng.randi() % can.size()] if not can.is_empty() else _element


## Round the other at the distance they like; on a ride when it is far.
func _walk(dir: Vector3, far: float) -> void:
	if _t >= _turn:
		_turn = _t + rng.randf_range(1.6, 3.6)
		_side = -_side if rng.randf() < 0.7 or me.pos.distance_to(_was) < 1.0 else _side
		_was = me.pos
	var along := 1.0 if far > KEEP.y else (-1.0 if far < KEEP.x else 0.0)
	var m := (dir * along * 1.4 + Vector3(-dir.z, 0, dir.x) * _side * 0.8).normalized()
	if me.element != Sim.Element.WATER and w.arena.in_pool(me.pos.x + m.x * 3.0, me.pos.z + m.z * 3.0):
		m = (dir + Vector3(-dir.z, 0, dir.x) * -_side * 0.5).normalized()
	_go(m, far > KEEP.y + 10.0)


func _go(way: Vector3, fast: bool) -> void:
	intent.move = way
	if not fast:
		return
	intent.evade_held = true
	if _t >= _evade and (me.action == null or not me.action.data.has("ride")):
		intent.evade_pressed = true
		_evade = _t + 0.45


## Blow against blow, and back to where there is room for more.
func _close(dir: Vector3, far: float) -> void:
	intent.move = (Vector3(-dir.z, 0, dir.x) * _side - dir * (0.9 if far < 8.0 else 0.5)).normalized()
	for b in w.bodies:
		if b.alive and b.attack_id != 0 and b.attack_owner != me.id:
			var gap := me.chest() - b.pos
			if gap.length() < 9.0 and b.vel.dot(gap) > gap.length_squared() * 2.2 and _guard < _t - 0.6 and rng.randf() < 0.10:
				_guard = _t + 0.45
	if _t < _guard:
		intent.guard_held = true
		intent.guard_pressed = me.action == null
	elif _t >= _blow:
		intent.attack_pressed = true
		_blow = _t + rng.randf_range(BLOWS.x, BLOWS.y)
		_side = -_side if rng.randf() < 0.4 else _side


# ------------------------------------------------------------------ out of the way

func _way_out() -> Vector3:
	var sum := Vector3.ZERO
	for g: Great in w.wild.greats:
		if g.owner == me.id:
			continue
		if not _seen.has(g.id):
			_seen[g.id] = _t + rng.randf_range(REACT.x, REACT.y)
		if _t >= float(_seen[g.id]):
			sum += away(g, me.pos)
	return sum.normalized() if sum.length() > 0.1 else Vector3.ZERO


## Which way to run from this form at p, ZERO where it does nothing. Pure.
static func away(g: Great, p: Vector3) -> Vector3:
	var off := Vector3(p.x - g.pos.x, 0, p.z - g.pos.z)
	var aim := Vector3(p.x - g.at.x, 0, p.z - g.at.z)
	match g.element:
		Sim.Element.EARTH:
			if g.data.peak != null:
				return Vector3.ZERO
			if aim.length() < lerpf(Great.PEAK_REACH.x, Great.PEAK_REACH.y, g.power) + 4.0:
				return aim.normalized() if aim.length() > 0.5 else g.side
			var r := p - g.from
			var along := r.dot(g.dir)
			if along > float(g.data.at) - 3.0 and along < float(g.data.long) + 4.0 and absf(r.dot(g.side)) < 7.0:
				return g.side * (1.0 if r.dot(g.side) >= 0.0 else -1.0)
		Sim.Element.WATER:
			var ahead := off.dot(g.dir)
			var aside := off.dot(g.side)
			if ahead > -4.0 and ahead < 75.0 and absf(aside) < g.size + 5.0:      # round its end when that is near, else before it
				return (g.side * (1.0 if aside >= 0.0 else -1.0) + g.dir * (0.3 if g.size + 5.0 - absf(aside) < 14.0 else 1.8)).normalized()
		Sim.Element.FIRE:
			if not g.data.burst and aim.length() < lerpf(Great.BURST.x, Great.BURST.y, g.power) + 5.0:
				return aim.normalized() if aim.length() > 0.5 else g.dir
		Sim.Element.AIR:
			if off.length() < g.size * 1.7 + 8.0:
				return off.normalized() if off.length() > 0.5 else g.side
	return Vector3.ZERO
