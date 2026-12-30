extends SceneTree
## The court answers (CourtAnswers): a sent wall ploughs one furrow, the fires show who draws on them, a heavy blow runs out through the floor,
## stone meets stone. For the eye only, and nothing of it is left after a change of scenario.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_answer_tests.gd
## Exits with code 0 on success, 1 on failure.

const KIT := {"heat_draw": true, "magma": true}

var _passed := 0
var _fails := 0


## The host asks for its court as Game does.
class Host extends Node3D:
	var arena_view: ArenaView = null


## Remembers every cloud it is asked for.
class Spy extends VfxFields:
	var told: Array[Dictionary] = []

	func _put(f: int, xf: Transform3D, col: Color, birth: float, life: float, kind: float) -> void:
		if f == PUFF:
			told.append({"xf": xf, "birth": birth, "life": life, "kind": kind, "alpha": fposmod(col.a, 1.0)})
		super(f, xf, col, birth, life, kind)


var h: SimHarness
var _host: Host
var _views: BodyViews
var _fx: FxDirector
var _breaks: GroundBreak
var a: ActorState
var b: ActorState


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	AudioDirector.waits_at_exit = false
	_lanes()
	for q: int in [2, 0]:
		VfxMaterials.quality = q
		_wall(q)
		_fires(q)
	VfxMaterials.quality = 2
	_wall_breaks()
	_walls_of("kiln", KILN_WALLS)
	_walls_of("lab", LAB_WALLS)
	_rope()
	_loud()
	_every_event()
	_lands()
	_wades()
	_stage("lab", Vector3(0, 0, 8), Vector3(0, 0, 3), Sim.Element.EARTH)
	_down()
	print("answer: %d passed, %d failed" % [_passed, _fails])
	quit(1 if _fails > 0 else 0)


func _down() -> void:
	if _host != null:
		_host.free()
		_host = null


func _stage(map: String, at: Vector3, foe: Vector3, el: int, with_view := false) -> void:
	_down()
	h = SimHarness.new(3)
	Scenarios.set_arena(h.w, map)
	a = h.actor("A", at, 0, KIT, el)
	b = h.actor("B", foe, 1, KIT, Sim.Element.FIRE)
	b.is_dummy = map == "kiln"
	_host = Host.new()
	root.add_child(_host)
	if with_view:
		_host.arena_view = ArenaView.new()
		_host.add_child(_host.arena_view)
		_host.arena_view.theme = ArenaView.themes_for(map)[0]
		_host.arena_view.build(h.w.arena, VfxMaterials.quality)
	_views = BodyViews.new()
	_host.add_child(_views)
	_views.bind(h.w)
	_fx = FxDirector.new()
	_fx.views = _views
	_fx.audio = AudioDirector.new()
	_fx.add_child(_fx.audio)
	_host.add_child(_fx)
	_fx.player_id = a.id
	_fx.bind(h.w)
	_fx.audio.bind(h.w, a.id)
	_breaks = _views.pool.fields.breaks


## Ticks with everything that Game calls for a drawn one; what happened goes on into the log of the harness.
func _run(n: int, each := Callable()) -> void:
	for i in n:
		var from := h.log.size()
		h.step(1)
		var evs: Array[Dictionary] = []
		evs.assign(h.log.slice(from))
		_views.observe(evs)
		_views.push_state()
		_views.render(1.0)
		_fx.handle(evs)
		_fx.audio.sim_tick(evs)
		_fx.update_continuous(Sim.DT)
		_views.pool.fields._process(Sim.DT)
		if each.is_valid():
			each.call()


func _until(type: String, most: int, each := Callable()) -> bool:
	for i in most:
		_run(1, each)
		if h.has_event(type):
			return true
	return false


# ---------------------------------------------------------------- the lanes of WorldForce

func _lanes() -> void:
	WorldForce.still()
	for i in 6:
		WorldForce.push(Vector3(i, 0, 0), 1.0, 0.0, 8.0)
		WorldForce.shake(Vector3(i, 0, 0), 1.0)
	_check(WorldForce.water.count() == 0, "gusts and blows take no place of the pool's")
	_check(WorldForce.air.count() <= WorldForce.SLOTS and WorldForce.ground.count() == WorldForce.SHAKES, "each lane has its own number of places: %d, %d" % [WorldForce.air.count(), WorldForce.ground.count()])
	WorldForce.still()
	for i in 10:
		WorldForce.wade(Vector3(8, 0, i * 0.3), 0.2)
	_check(WorldForce.water.count() <= WorldForce.SLOTS - 2, "wading leaves two places free: %d" % WorldForce.water.count())
	WorldForce.push(Vector3(9, 0, 0), 0.0, 1.0, 9.0)
	_check(WorldForce.water.power.has(1.0) and WorldForce.water._next_power == 0.0, "what strikes the pool is there at once")
	_check(WorldForce.air.count() == 0 and WorldForce.ground.count() == 0, "and nobody else's place is taken")
	WorldForce.still()
	WorldForce.shake(Vector3.ZERO, 1.0)
	var most := 0.0
	var first := -1.0
	for i in 60:
		WorldForce.advance(1.0 / 60.0)
		var up := WorldForce.hop_at(Vector3(2, 0, 0))
		if up > 0.0 and first < 0.0:
			first = (i + 1) / 60.0
		most = maxf(most, up)
		_check(WorldForce.hop_at(Vector3(4.2, 0, 0)) == 0.0, "nothing hops beyond its reach")
	_check(absf(first - 2.0 / WorldForce.RUN) < 0.03 and most > 0.8 and most <= 1.0, "it gets 2 m far after %.2f s, %.2f" % [first, most])
	_check(WorldForce.count() == 0, "and is over within a second")


# ---------------------------------------------------------------- the sent wall

func _wall(q: int) -> void:
	_stage("lab", Vector3(0, 0, 8), Vector3(0, 0, 3), Sim.Element.EARTH, true)
	_run(40)
	h.press(a, "guard")
	_run(30)
	_check(not Place.strike(h.w, a).is_empty(), "q%d: Strike would send it" % q)
	var id := int(Place.strike(h.w, a).body)
	var before := _breaks.count()
	var st: Dictionary = _fx.court._walls.get(id, {})
	_check(not st.is_empty() and st.shiver > 0.1, "q%d: and it shows" % q)
	var calm := float(st.shiver)
	h.press(a, "attack")
	h.release(a, "guard")
	var shook := [0.0]
	_run(1)
	h.release(a, "attack")
	_until("shove", 60, func() -> void: shook[0] = maxf(shook[0], float(_fx.court._walls[id].shiver)))
	_check(h.has_event("shove") and shook[0] > calm * 1.8, "q%d: wound up it trembles more: %.2f, %.2f" % [q, calm, shook[0]])
	var holes := _breaks._holes.filter(func(x: GroundBreak.Hole) -> bool: return x != null and x.is_furrow())
	_check(_breaks.count() == before + 1 and holes.size() == 1, "q%d: one furrow: %d, %d" % [q, before, _breaks.count()])
	var lean := [0.0]
	var seen := {"most": 0, "wide": 0.0}
	var v := _views.view_of(id) as Node3D
	_until("shove_end", 90, func() -> void:
		seen.most = maxi(seen.most, _breaks._holes.filter(func(x: GroundBreak.Hole) -> bool: return x != null and x.is_furrow()).size())
		if is_instance_valid(v):
			lean[0] = maxf(lean[0], v.global_basis.y.angle_to(Vector3.UP)))
	_check(seen.most == 1 and _breaks.count() == before + 1, "q%d: still one when it stands: %d" % [q, _breaks.count()])
	_check(rad_to_deg(lean[0]) > 2.5 and rad_to_deg(lean[0]) < 7.0, "q%d: it leans into its way: %.1f degrees" % [q, rad_to_deg(lean[0])])
	if holes.size() == 1:
		var f: GroundBreak.Hole = holes[0]
		_check(f.gone > 1.0 and f.gone <= f.way + 0.01, "q%d: %.2f m of %.2f" % [q, f.gone, f.way])
	_until("wall_crumble", 60)
	_run(3)
	_check(not _fx.court._walls.has(id), "q%d: and forgets it when it is gone" % q)
	_fx.bind(h.w)
	_views.bind(h.w)
	_nothing("q%d: a sent wall" % q)


func _nothing(what: String) -> void:
	_check(_fx.court.busy() == 0, "%s: busy with %d things in a new fight" % [what, _fx.court.busy()])
	_check(WorldForce.count() == 0 and WorldForce.ground.count() == 0, "%s: the floor is still" % what)
	_check(_breaks.count() == 0, "%s: and whole" % what)


## The one it struck is in sight again in a quarter of a second: no dust of it stands before him.
func _wall_breaks() -> void:
	_stage("lab", Vector3(0, 0, 8), Vector3(0, 0, 3), Sim.Element.EARTH, true)
	_views.pool._fields.free()
	_views.pool._fields = Spy.new()
	_views.pool.add_child(_views.pool._fields)
	_views.pool._fields.map = h.w.arena
	_run(40)
	h.press(a, "guard")
	_run(30)
	h.press(a, "attack")
	h.release(a, "guard")
	_run(1)
	h.release(a, "attack")
	_until("shove", 60)
	_until("wall_crumble", 200)
	_check(h.has_event("wall_crumble"), "it breaks")
	# the dust born from the sending on, where it is a quarter of a second after the wall broke: none of it as high as his belt
	var f: Spy = _views.pool.fields
	var high := 0.0
	var many := 0
	for x: Dictionary in f.told:
		var at := f.now + 0.25 - float(x.birth)
		if x.kind >= VfxFields.STEAM or at < 0.0 or at > float(x.life):
			continue
		var xf: Transform3D = x.xf
		if xf.origin.y > 0.9:                 # of the blow itself, at his chest: as with every other blow
			continue
		var drag := maxf(xf.basis.y.z, 0.01)
		high = maxf(high, xf.origin.y + xf.basis.x.y * (1.0 - exp(-drag * at)) / drag - xf.basis.z.x * at)
		many += 1
	_check(many > 5 and high < 0.7, "%d clouds of dust, the highest %.2f m up" % [many, high])


const KILN_WALLS := [[Vector3(-2.28, 0, 0.12), Vector3(0, 0, 1)], [Vector3(-4.14, 0, 3.40), Vector3(0.2, 0, 1)], [Vector3(-4.14, 0, 3.40), Vector3(1, 0, 0.3)], [Vector3(-2.2, 0, -5.0), Vector3(-0.1, 0, 1)],
	[Vector3(0, 0, 6), Vector3(0, 0, -1)], [Vector3(1.9, 0, -4), Vector3(0.1, 0, 1)], [Vector3(-2.4, 0, -4), Vector3(0, 0, 1)], [Vector3(-3.1, 0, 7), Vector3(0, 0, -1)]]
## Past the dais of the lab on either side, close enough to brush it, and past its cover wall and step.
const LAB_WALLS := [[Vector3(4.6, 0, 13.4), Vector3(0, 0, -1)], [Vector3(-4.7, 0, 13.4), Vector3(0.05, 0, -1)], [Vector3(5.2, 0, 11.6), Vector3(-0.3, 0, -1)], [Vector3(0, 0, 9.4), Vector3(0, 0, -1)],
	[Vector3(-2.2, 0, -5.0), Vector3(0, 0, 1)], [Vector3(8.4, 0, 12.6), Vector3(0, 0, -1)]]


## Where Mason sends his: beside the terrace, over its corner, along the pool and the plate. Wherever half a metre of paving lies bare under its foot it ploughs,
## and what cannot be opened is scraped from end to end.
func _walls_of(arena: String, from: Array) -> void:
	_stage(arena, Vector3(0, 0, 8), Vector3(0, 0, -8), Sim.Element.EARTH, true)
	var ploughed := 0
	for x: Array in from:
		_breaks.clear()
		var at: Vector3 = x[0]
		var dir := (x[1] as Vector3).normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		var name_ := "sent from %s along %s" % [at, dir]
		var s := _breaks.score(at, dir, 1.2)
		var bow := _breaks.bow(at, dir, 6.0, 1.15)
		var h := _breaks.furrow(at, dir, 6.0)
		_check(s != null and bow != null and bow.slabs.size() > 10, name_ + ": it scrapes, and paving lies before it")
		if h == null:
			continue
		ploughed += 1
		var off := (h.start - at).dot(side)
		_check(h.way >= GroundBreak.FURROW_MIN and h.lead >= 0.0 and absf(off) + h.radius < 1.2, "%s: %.2f m, from %.2f on, %.2f beside the middle" % [name_, h.way, h.lead, off])
		_check(_breaks.count() == 1, name_ + ": one opening")
		var was := 0.0
		for i in 61:
			var gone := i * 0.1
			_breaks.plough(h, gone)
			_breaks.scrape(s, gone)
			_breaks.shove(bow, gone + 0.27)
			_breaks.advance(0.016)
			_check(h.gone >= was and h.gone <= maxf(gone - h.lead, 0.0) + 0.001, name_ + ": it never runs ahead of the wall")
			_check(h.open == 0 or gone + GroundBreak.AHEAD >= h.lead, name_ + ": nor opens before it is there")
			_check(bow.on.size() <= GroundBreak.BOW_PIECES, name_ + ": no more slabs than there is room for")
			was = h.gone
		_check(h.gone > h.way - 0.11 and s.long > 5.9, name_ + ": to its end")
		for q: Dictionary in bow.slabs:
			_check(float(q.most) < 0.9 and sin(float(q.most)) * (float(q.off) - _least(q.poly, Vector2.from_angle(q.out))) <= GroundBreak.BOW_HIGH + 0.001, name_ + ": no slab higher than a knee")
		_breaks.shove(bow, 6.27, true)
	_check(ploughed == from.size(), "%d of %d walls plough" % [ploughed, from.size()])
	for i in int((GroundBreak.LIFE + GroundBreak.SINK + 0.5) / 0.05):
		_breaks.advance(0.05)
	_check(_breaks.count() == 0 and _breaks._scores.count(null) == GroundBreak.SCORES and _breaks._bows.count(null) == GroundBreak.BOWS and not _breaks.visible, "and nothing of it stays")
	_breaks.score(Vector3(0, 0, 6), Vector3.FORWARD, 1.2)
	_breaks.bow(Vector3(0, 0, 6), Vector3.FORWARD, 6.0, 1.15)
	_breaks.clear()
	_check(_breaks._scores.count(null) == GroundBreak.SCORES and _breaks._bows.count(null) == GroundBreak.BOWS, "nor in a new fight")


static func _least(poly: PackedVector2Array, way: Vector2) -> float:
	var out := INF
	for q in poly:
		out = minf(out, q.dot(way))
	return out


# ---------------------------------------------------------------- the fires

## A rope of flame: every ball and every spark of it has burnt out before it gets past the hand, and together they leave no gap.
func _rope() -> void:
	_stage("kiln", Vector3(7.33, 0, 0), Vector3(11.3, 0, 1.2), Sim.Element.FIRE, true)
	var f := _views.pool.fields
	var from := Vector3(13.2, 0.9, 0)
	for hand: Vector3 in [Vector3(7.9, 1.2, 0.2), Vector3(11.0, 1.3, -1.0), Vector3(12.0, 0.8, 0.3)]:
		var born: Array[Dictionary] = []
		GasField.of(f).witness = func(xf: Transform3D, _c: Color, delay: float, life: float, _w: float) -> void:
			born.append({"at": xf.origin, "v": xf.basis.x, "size": xf.basis.y.y, "drag": xf.basis.y.z, "from": f.now + delay, "life": life})
		var r := {"spat": 0.0, "t": 0.0}
		var ahead := (hand - from).normalized()
		var bare := 0
		var seen := 0
		for i in 90:
			f.now += 1.0 / 60.0
			r.t = float(r.t) + 1.0 / 60.0
			_fx.court._flows(r, from, hand, 1.0, 1.0 / 60.0)
			if i < 45:
				continue
			for k in 20:                     # what of the way holds fire now
				var u := (k + 0.5) / 20.0
				var at := (from.lerp(hand, u) - from).dot(ahead)
				seen += 1
				bare += int(not born.any(func(b: Dictionary) -> bool:
					var age: float = f.now - float(b.from)
					return age >= -0.001 and age < float(b.life) and absf((_flown(b, age) - from).dot(ahead) - at) < float(b.size) * GasField.BALL_R))
		GasField.of(f).witness = Callable()
		_check(born.size() > 40, "a rope of %d balls" % born.size())
		for b in born:
			_check((_flown(b, b.life) - hand).dot(ahead) <= 0.0, "a ball ends %.2f m past the hand" % (_flown(b, b.life) - hand).dot(ahead))
		_check(float(bare) / seen < 0.20, "%.0f %% of the way to %s is bare" % [100.0 * bare / seen, hand])


func _flown(b: Dictionary, age: float) -> Vector3:
	return (b.at as Vector3) + (b.v as Vector3) * (1.0 - exp(-float(b.drag) * age)) / float(b.drag)


func _fires(q: int) -> void:
	_stage("kiln", Vector3(7.33, 0, 0), Vector3(11.3, 0, 1.2), Sim.Element.FIRE, true)
	h.aim(a, Vector3(1, 0, 0))
	a.facing = PI * 0.5
	_run(50)
	var id := int(h.w.fires[-1].id)
	var c := _fx.court
	_check(c._offer.get("fire", -1) == id, "q%d: the forge could be drawn from" % q)
	var offered := c.fire_now(id).duplicate()
	_check(offered.power > 1.1 and (offered.lean as Vector2).x < -0.2, "q%d: it burns up and leans to the hands: %s" % [q, offered])
	for o in h.w.fires:
		_check(int(o.id) == id or (c.fire_now(o.id).lean as Vector2).length() < 0.01, "q%d: no other does" % q)
	h.press(a, "tech")
	_run(60)
	var drawn := c.fire_now(id).duplicate()
	_check(c._ropes.size() == 1 and (drawn.lean as Vector2).x < -0.8, "q%d: it lies over while it is drawn: %s" % [q, drawn])
	_check(drawn.light < 1.0 and drawn.power < offered.power, "q%d: and sinks: %s" % [q, drawn])
	var was := [float(drawn.light), 0.0]
	_run(20, func() -> void:
		if h.w.fires[id].lit:
			was[1] = maxf(was[1], float(c.fire_now(id).light) - was[0])
			was[0] = float(c.fire_now(id).light))
	_check(was[1] <= 0.001 and was[0] < float(drawn.light), "q%d: its light sinks all the while: %s, from %.2f" % [q, was, drawn.light])
	_check(not h.w.fires[id].lit or _until("hearth_out", 200), "q%d: out" % q)
	h.release(a, "tech")
	var glow := [0]
	_check(float(c.fire_now(id).light) < 0.35, "q%d: hardly any of it was left: %.2f" % [q, c.fire_now(id).light])
	_run(45, func() -> void: glow[0] += int(float(c.fire_now(id).light) > 0.0 or float(c.fire_now(id).power) > 0.0))
	_check(glow[0] >= 18 and glow[0] <= 36, "q%d: the rest of it dies in half a second, not at once: %d ticks" % [q, glow[0]])
	var out := c.fire_now(id).duplicate()
	var near := NearLight.of(_host.arena_view)
	var at: Vector3 = h.w.fires[id].mouths[0]
	near.at(at + Vector3(-1, 0.5, 0))
	var dark := near.color.length()
	_check(out.power == 0.0 and out.light == 0.0, "q%d: dark: %s" % [q, out])
	_check(c._ropes.is_empty(), "q%d: the rope is gone with it" % q)
	_check(_until("hearth_lit", 60 * 8), "q%d: it burns again" % q)
	_run(6)
	_check(c.fire_now(id).rise < 0.5, "q%d: from below" % q)
	_run(40)
	_check(c.fire_now(id).rise == 1.0 and c.fire_now(id).light > 0.4, "q%d: %s" % [q, c.fire_now(id)])
	near.at(at + Vector3(-1, 0.5, 0))
	_check(near.color.length() > dark, "q%d: and lights who stands before it: %.2f, %.2f" % [q, dark, near.color.length()])
	h.aim(a, Vector3(1, 0, 0))
	h.press(a, "tech")
	_run(40)
	_fx.bind(h.w)
	_views.bind(h.w)
	_nothing("q%d: a fire" % q)
	_check(near._share.count(1.0) == near._share.size(), "q%d: every flame lights as it was built" % q)
	h.release(a, "tech")


# ---------------------------------------------------------------- sounds

## A loop ends when what makes it is gone, whether or not anybody says so.
func _loud() -> void:
	_stage("lab", Vector3(0, 0, 8), Vector3(0, 0, -6), Sim.Element.EARTH)
	_run(40)
	h.press(a, "guard")
	_run(30)
	h.press(a, "attack")
	h.release(a, "guard")
	_run(1)
	h.release(a, "attack")
	_until("shove", 60)
	_run(2)
	var cues := _fx.audio.cues
	_check(cues._moving.size() == 1, "it grinds: %s" % [cues._moving.keys()])
	var w := h.w.get_body(int(h.last_event("shove").body))
	h.w.remove_body(w, "test")
	_run(4)
	_fx.audio._process(0.02)
	cues._update_moving()
	_check(cues._moving.is_empty(), "and stops with the wall")


# ---------------------------------------------------------------- what is heavy

func _lands() -> void:
	for kg: float in [60.0, 20.0]:
		_stage("lab", Vector3(0, 0, 8), Vector3(0, 0, 3), Sim.Element.EARTH)
		h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, kg, Vector3(3, 1.8, 5), "test")
		var most := [0, 0]
		_run(90, func() -> void:
			most[0] = maxi(most[0], WorldForce.ground.count())
			most[1] += int(WorldForce.ground.count() > 0))
		_check(most[0] == int(kg > 45.0), "%d kg let go of from 1.8 m: the floor feels it %d times" % [kg, most[0]])
		_check(_fx.court._falls.is_empty(), "%d kg: and that is that" % kg)


## Through the pool of the lab: legs draw a wake without a gap, on dry stone they do not.
func _wades() -> void:
	for x: float in [10.0, 3.0]:
		_stage("lab", Vector3(x, 0, 2.4), Vector3(0, 0, -9), Sim.Element.AIR)
		h.it(a).move = Vector3(0, 0, -1)
		var most := [0]
		var gaps := [0]
		var off := [0.0]
		_run(60, func() -> void:
			most[0] = maxi(most[0], WorldForce.water.count())
			var st: Dictionary = _fx.court._wade.get(a.id, {})
			if st.is_empty():
				return
			var i := int(st.col)
			if i < 0 or WorldForce.water.power[i] <= 0.0:
				gaps[0] += 1
				return
			var q := WorldForce.water.at[i]      # what the shader reads out of it: where he is now
			var told := -q.z - 1.0
			var to := Vector2(q.x, q.y) + Vector2.from_angle(floorf(told) / 128.0 * TAU) * (told - floorf(told)) * WorldForce.STRIDE
			off[0] = maxf(off[0], to.distance_to(Vector2(a.pos.x, a.pos.z))))
		_check((most[0] > 0) == (x > 7.0) and most[0] <= 2, "at x %d: %d wakes" % [x, most[0]])
		_check(gaps[0] == 0 and off[0] < 0.25, "at x %d: his wake is always there and ends at his legs (%d gaps, %.2f m)" % [x, gaps[0], off[0]])


# ---------------------------------------------------------------- all of them

func _every_event() -> void:
	for q: int in [0, 2]:
		VfxMaterials.quality = q
		_stage("lab", Vector3(0, 0, 8), Vector3(0, 0, 3), Sim.Element.AIR)
		var s1 := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(1, 0.3, 5), "test")
		var s2 := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 60.0, Vector3(1.6, 0.3, 5), "test")
		var pd := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, 6.0, Vector3(0.2, 0.0, 6), "test")
		pd.update_radius_puddle()
		_run(2)
		h.press(a, "attack")
		_run(36)
		_check(_fx.court._stir.size() >= 1, "q%d: what the wind would take trembles: %s" % [q, _fx.court._stir])
		var all: Array[Dictionary] = [
			{"type": "clash", "body": s1.id, "other": s2.id, "at": Vector3(1.3, 0.3, 5), "speed": 14.0, "both": false, "actor": a.id},
			{"type": "clash", "body": s1.id, "other": s2.id, "at": Vector3(1.3, 1.3, 5), "speed": 30.0, "both": true, "actor": a.id},
			{"type": "clash", "body": 999, "other": 998, "at": Vector3(1.3, 1.3, 5), "speed": 30.0, "both": true, "actor": -1},
			{"type": "carried", "actor": a.id, "body": s1.id}, {"type": "spray", "actor": a.id, "body": pd.id, "at": pd.pos}, {"type": "spray", "actor": 77, "body": 998, "at": pd.pos},
			{"type": "impact", "body": s2.id, "on": "ground", "speed": 7.0, "mass": 60.0, "dir": Vector3.DOWN, "at": Vector3(1.6, 0, 5), "normal": Vector3.UP, "room": 0.0},
			{"type": "slam", "actor": b.id, "attacker": a.id, "damage": 6.0, "speed": 9.0, "at": Vector3(4, 0, 0), "dir": Vector3.RIGHT},
			{"type": "shove", "actor": a.id, "body": 998, "dir": Vector3.FORWARD, "at": Vector3.ZERO}, {"type": "shove_end", "actor": a.id, "body": 998},
			{"type": "telegraph", "actor": a.id, "body": 998, "move": "shove", "time": 0.24}]
		for e in all:
			_fx.handle([e] as Array[Dictionary])
			_run(3)
		_check(WorldForce.ground.count() > 0, "q%d: the floor felt it" % q)
		h.release(a, "attack")
		_run(200)
		_check(_fx.court.busy() == 0, "q%d: three seconds later all is as before: %s %s %s" % [q, _fx.court._walls.keys(), _fx.court._stir, _fx.court._ropes])
		a.pos = Vector3(9, h.w.arena.ground_height(9, 0), 0)
		a.vel = Vector3(3, 0, 0)
		_fx.bind(h.w)
		_views.bind(h.w)
		_nothing("q%d: all of them" % q)
	VfxMaterials.quality = 2
