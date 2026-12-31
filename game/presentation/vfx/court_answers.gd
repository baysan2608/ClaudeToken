class_name CourtAnswers
extends RefCounted
## The court answers what is done to it. FxDirector hands on the events (event), one call per drawn frame (advance) and a change of scenario (clear);
## BodyViews asks for the pose of a guard wall (pose_wall) and how a loose stone trembles (stir_of).
##
##   the sent wall      it trembles while Strike would send it, tips into its way, ploughs a furrow (GroundBreak.furrow) and throws dust low to both sides
##   the fires          a flame leans towards the hands that could draw from it, lies over while they do, dims, goes out in steam and catches again
##   the ground         a heavy blow runs out through the paving (WorldForce.shake): dust from the joints, litter and stones hop, the pool gets a ring
##   stone on stone     pale chips, short sparks, two frames of hold
##   the loaded wind    what a cyclone would take trembles while it is wound up; a puddle goes up and turns with it
##
## For the eye only. It reads the simulation and never writes to it; nothing here is a node of its own but the two ropes of heat (VfxPool, "heat_draw").

const TIP := deg_to_rad(4.0)         # into its way
const TIP_S := 0.12
const TREMBLE := 0.007               # m, at the full
const READY_SHARE := 0.35            # of that while it only could be sent
const LOW := 0.55                    # m: no dust of a sliding wall stands higher
const NIGHT_DUST := 1.55             # how much paler dust is drawn in a court lit by fires: it lies before dark paving
const SPOIL := 4.2                   # clods a metre that stay lying along either edge of the furrow
const EVERY_M := 0.24                # m of way between two gusts of dust ...
const SHAKE_S := 0.32                # s between two blows it gives the ground
const JOLT_M := 0.42                 # m from one flagstone it runs up against to the next

const OFFER_EVERY := 6               # ticks between two questions what the player's hands could use
const OFFERED := Vector2(0.24, 0.34) # how much brighter a flame that could be drawn burns, and how far it leans (m at the tip) ...
const DRAWN := Vector2(0.10, 1.25)   # ... one that is
const CATCH_S := 0.5                 # s a fire takes to stand up again
const ROPE_HEADS := [2, 3, 4]        # tongues under way in a rope of flame, by quality
const ROPE_S := 0.62                 # s from the mouth to the hands
const ROPE_EVERY := 0.045            # s between two of a tongue's balls
const LOW_FIRE := Vector2(0.22, 0.10)      # how strongly a fire burns that is nearly drawn empty, and how much light it still gives
const DIES_S := 0.5                  # s its last glow takes when it is drawn empty (water is quicker)

const HOLD := 2                      # frames the player's own throw is held as it meets stone

const RINGS: Array[float] = [1.2, 2.2, 3.2]      # m from the blow at which dust comes out of the joints
const HEAVY := 45.0                  # kg: the floor carries the landing of such a stone
const FALL := 2.5                    # m/s down it has to come with

var fx: FxDirector
var world: CombatWorld
var views: BodyViews

var _rings: Array[Dictionary] = []   # of blows, that are still to come out of the floor
var _walls := {}                     # body id -> what is known of a wall that could be sent or was
var _fires := {}                     # fire id -> how it burns in the picture
var _ropes := {}                     # actor id -> {node, t, spat, from}
var _stir := {}                      # body id -> strength 0..1 with which a wind being wound up shakes it
var _owed_sign := 0.0
var _rises := {}                         # actor id -> WhirlFX that rises while they wind up a whirl
var _falls := {}                     # body id -> m/s a heavy stone in the air comes down with
var _offer := {}                     # Place's answer for the player, OFFER_EVERY ticks old at the most
var _asked := -1000
var _t := 0.0
var _arena: ArenaView = null


func _init(director: FxDirector) -> void:
	fx = director


## Another scenario: nothing of the old one stays.
func bind(w: CombatWorld) -> void:
	clear()
	world = w
	views = fx.views
	if views != null:
		views.answers = self


## A half of a broken shard, which is only seen to fall (BodyViews._slip), is down.
func ice_lands(at: Vector3) -> void:
	if world.arena != null and world.arena.in_pool(at.x, at.z) and not world.arena.iced(at.x, at.z):
		return
	fx.audio.play("ice_crack", at, -12.0, 0.08, 1.45)
	views.pool.fields.chip_burst(VfxFields.ICE, at, Vector3.UP, 5.0, 1.7, 0.035, IceFloorFX.PALE, at.y - 0.05, 1.2)


func clear() -> void:
	for a: int in _ropes:
		var n: Node = _ropes[a].node
		if is_instance_valid(n) and views != null and views.pool != null:
			views.pool.release(n)
	_ropes.clear()
	for id: int in _fires:               # the same court may be used again: its fires burn as they were built
		_tell_fire(id, 1.0, Vector2.ZERO, 1.0, 1.0)
	_fires.clear()
	_walls.clear()
	_stir.clear()
	_falls.clear()
	_rings.clear()
	_offer = {}
	_asked = -1000
	_arena = null
	_t = 0.0


## How many things it is still busy with (tests).
func busy() -> int:
	var n := _ropes.size() + _walls.size() + _stir.size()
	for id: int in _fires:
		n += int(absf(float(_fires[id].power) - 1.0) > 0.02 or (_fires[id].lean as Vector2).length() > 0.02)
	return n


func event(e: Dictionary) -> void:
	var f := fx._fields()
	if f == null or world == null:
		return
	match String(e.type):
		"telegraph":
			if e.get("move", "") == "shove":
				var st := _wall(int(e.get("body", -1)))
				st.wound = maxf(float(e.get("time", 0.24)), 0.05)
				st.t = 0.0
		"shove":
			_sent(e)
		"shove_end":
			var st: Dictionary = _walls.get(int(e.body), {})
			if not st.is_empty():
				st.over = true
				if int(st.get("actor", -1)) == fx.player_id:
					Haptics.play("light")
		"clash":
			_clash(f, e)
		"hearth_out":
			_put_out(f, e)
		"hearth_lit":
			_lit(f, e)
		"spray":
			_spray(f, e)
		"wall":
			_carry(world.get_body(int(e.body)), 0.6)
		"rip":
			var b := world.get_body(int(e.body))
			if b != null:
				_carry(b, 0.5 * clampf((b.mass - 12.0) / 28.0, 0.35, 1.0))
		"impact":
			if float(e.mass) >= HEAVY and (e.get("normal", Vector3.ZERO) as Vector3).y > 0.5 and float(e.get("speed", 0.0)) > FALL:
				_falls.erase(int(e.body))
				shake(e.get("at", Vector3.ZERO), 1.0)
		"slam":
			shake(e.at, 0.7)


func _carry(b: MatBody, strength: float) -> void:
	if b != null:
		shake(b.pos, strength)


func advance(dt: float, held: bool) -> void:
	if world == null or fx._fields() == null:
		return
	if held:
		dt = 0.0
	_t += dt
	_ask()
	_rings_on(dt)
	_landings()
	_walls_on(dt)
	_fires_on(dt)
	_ropes_on(dt)
	_winds_on(dt)


## What the button would do for the player now. The same answer the dial and the frame round the target get.
func _ask() -> void:
	if world.tick >= _asked and world.tick - _asked < OFFER_EVERY:
		return
	_asked = world.tick
	_offer = {}
	var me := world.get_actor(fx.player_id)
	if me == null or me.health <= 0.0:
		return
	var s := Place.strike(world, me)
	if not s.is_empty():
		_wall(int(s.body)).ready = world.tick
	if me.element == Sim.Element.FIRE and me.action == null:
		var t := Place.technique(world, me)
		if t.get("verb", "") == "drain" and t.has("fire"):
			_offer = t


# ---------------------------------------------------------------- the ground carries a blow

## Something heavy struck the floor at `p`: a ring runs out through the paving at WorldForce.RUN.
func shake(p: Vector3, strength: float) -> void:
	var f := fx._fields()
	if f == null or world == null or world.arena == null:
		return
	WorldForce.shake(p, strength)
	var y := world.arena.ground_height(p.x, p.z, p.y + 0.3)
	var stone := world.arena.surface_at(p.x, p.z, y) == "stone"
	var tint := f.dust_of(f.ground_at(Vector3(p.x, y, p.z))) if f.ground_at(Vector3(p.x, y, p.z)) != VfxFields.Ground.WATER else VfxFields.DUST_TINT
	tint = tint.lerp(_pale(), 0.5)
	if _pale() == VfxFields.DUST_TINT:
		tint *= 0.70                             # by day the dust of a pale court is lost on its own paving
	if stone:
		for ring in RINGS.size():    # even the first is not there at once (r / RUN): each is made in a frame of its own, none in that of the blow
			_rings.append({"ring": ring, "age": 0.0, "wait": ring + 1, "p": p, "y": y, "strength": strength, "tint": tint})
	# the pool feels it as far as it reaches
	var w := world.arena.nearest_water(p) if world.arena.pool_max.x - world.arena.pool_min.x > 0.1 else Vector3.INF
	if w != Vector3.INF and Vector2(w.x - p.x, w.z - p.z).length() < WorldForce.REACH:
		WorldForce.push(w, 0.0, 0.5 * strength, 5.0)


## Rings of a blow that are still owed (shake).
func _rings_on(dt: float) -> void:
	var busy_frame := not _rings.is_empty() and fx._fields().breaks.broke == Engine.get_process_frames()
	for i in range(_rings.size() - 1, -1, -1):
		var o := _rings[i]
		o.age += dt
		o.wait -= 1
		if o.wait <= 0 and not busy_frame:
			_rings.remove_at(i)
			_ring(o.ring, o.age, o.p, o.y, o.strength, o.tint)
			busy_frame = true                # one of them a frame


## Dust and grit out of the joints that ring `ring` of a blow at `p` meets, `age` s after it.
func _ring(ring: int, age: float, p: Vector3, y: float, strength: float, tint: Color) -> void:
	var f := fx._fields()
	if f == null:
		return
	var r: float = RINGS[ring]
	var k := strength * (1.0 - 0.5 * r / WorldForce.REACH)
	if k < 0.16:
		return
	var late := maxf(r / WorldForce.RUN - age, 0.0)           # all of a ring at once, and the next one after it: that is what makes it a wave
	var turn := f.rng.randf() * TAU
	var many := f.amount((7.0 + 5.0 * r) * (0.5 + 0.5 * strength), VfxFields.PUFF)
	for i in many:
		var a := turn + TAU * (float(i) + 0.35 * f.rng.randf()) / float(many)
		var o := Vector2(cos(a), sin(a))
		var q := Vector2(p.x, p.z) + o * r
		var way := Vector2(-o.y, o.x)
		if absf(y) < 0.02:
			q = f.breaks.joint_near(q)
			if q.distance_to(Vector2(p.x, p.z) + o * r) > 0.22:
				continue                     # in the middle of a stone: nothing comes out there
			way = f.breaks.joint_way(q)
		if not _paved(q, y):
			continue
		# two that run apart along the joint: a line of dust, which stands up and is gone
		for s: float in [-1.0, 1.0]:
			f.puff(VfxFields.DUST, Vector3(q.x + way.x * 0.05 * s, y + 0.02, q.y + way.y * 0.05 * s), Vector3(way.x * 2.1 * s + o.x * 0.12, 0.10 + 0.16 * k, way.y * 2.1 * s + o.y * 0.12), 0.05, 0.13 + 0.09 * k,
				0.34 + 0.20 * f.rng.randf(), tint, 0.34 + 0.34 * k, 3.4, -0.05, y, 0.0, late, 0.98)
		if i % 2 == 0:                       # grit that lay in it hops up to a hand high
			f.chip(VfxFields.STONE if i % 4 == 0 else VfxFields.CLOD, Vector3(q.x, y + 0.02, q.y), Vector3(o.x * 0.35, (1.5 + 1.1 * k) * f.rng.randf_range(0.75, 1.1), o.y * 0.35), f.rng.randf_range(0.013, 0.030), 0.9,
				VfxFields.ROCK_TINT * 1.6, y, 11.0, late)


func _paved(q: Vector2, y: float) -> bool:
	return not world.arena.in_pool(q.x, q.y) and not world.arena.on_metal(q.x, q.y) and absf(world.arena.ground_height(q.x, q.y, y + 0.1) - y) < 0.03


## The simulation tells only of throws that strike the floor. A heavy stone let go of, or dropped by what carried it, is seen here.
func _landings() -> void:
	for b in world.bodies:
		if not b.alive or b.form != Sim.Form.CHUNK or b.mass < HEAVY or not b.is_stone():
			continue
		if not b.on_ground and b.controller < 0:
			_falls[b.id] = maxf(float(_falls.get(b.id, 0.0)) * 0.98, -b.vel.y)
		elif _falls.has(b.id):
			var fast := float(_falls[b.id])
			_falls.erase(b.id)
			if b.on_ground and fast > FALL:
				shake(b.pos, clampf(fast / 6.0, 0.6, 1.0))


# ---------------------------------------------------------------- the sent wall

func _wall(id: int) -> Dictionary:
	if not _walls.has(id):
		_walls[id] = {"ready": -1000, "t": 0.0, "wound": 0.0, "sent": false, "over": false, "actor": -1, "dir": Vector3.ZERO, "from": Vector3.ZERO, "hole": null, "score": null, "bow": null, "half": Vector3.ONE,
			"gone": 0.0, "puffed": 0.0, "shook": 0.0, "tip": 0.0, "grain": 0.0, "shiver": 0.0}
	return _walls[id]


## Whether this wall was sent off (its end is another one than that of a wall that is struck).
func was_sent(id: int) -> bool:
	return _walls.has(id) and bool(_walls[id].sent)


func _sent(e: Dictionary) -> void:
	var b := world.get_body(int(e.body))
	if b == null:
		return
	var st := _wall(b.id)
	st.sent = true
	st.wound = 0.0
	st.actor = int(e.get("actor", -1))
	st.dir = (e.get("dir", Vector3.FORWARD) as Vector3).normalized()
	st.from = e.get("at", b.pos)
	var f := fx._fields()
	st.half = b.wall_half
	if absf((st.from as Vector3).y) < 0.02:
		st.score = f.breaks.score(st.from, st.dir, b.wall_half.x)
		st.bow = f.breaks.bow(st.from, st.dir, b.wave_budget, b.wall_half.x * 0.96)      # (before the furrow: they share the flagstones)
		st.hole = f.breaks.furrow(st.from, st.dir, b.wave_budget)
	fx._haptic("block", st.actor)
	WorldForce.shake(st.from, 0.5)
	# the ground behind it, where he pushed: a low burst along the foot
	var side := (st.dir as Vector3).cross(Vector3.UP)
	for i in f.amount(7.0):
		var u := f.rng.randf_range(-1.0, 1.0)
		f.puff(VfxFields.DUST, b.pos + side * b.wall_half.x * u - st.dir * (b.wall_half.z + 0.1) + Vector3(0, 0.05, 0), side * u * 1.2 - st.dir * 0.9, 0.10, 0.26, 0.55, VfxFields.DUST_TINT, 0.34, 3.4, 0.0, b.pos.y)


func _walls_on(dt: float) -> void:
	for id: int in _walls.keys():
		var st: Dictionary = _walls[id]
		var b := world.get_body(id)
		if b == null or not b.alive or b.form != Sim.Form.WALL:
			_stands(st)
			_walls.erase(id)
			continue
		if dt <= 0.0:
			continue
		st.t = float(st.t) + dt
		if not st.sent:
			_waits(b, st, dt)
			continue
		var going := b.vel != Vector3.ZERO
		st.tip = move_toward(float(st.tip), TIP if going else 0.0, dt * TIP / (TIP_S if going else 0.08))
		var was := float(st.gone)
		st.gone = maxf((b.pos - (st.from as Vector3)).dot(st.dir), was)
		if st.gone != was:
			var breaks := fx._fields().breaks
			if st.hole != null:
				breaks.plough(st.hole, st.gone)
			if st.score != null and absf(b.pos.y) < 0.03:
				breaks.scrape(st.score, float(st.gone) + b.wall_half.z)
			if st.bow != null:
				breaks.shove(st.bow, float(st.gone) + b.wall_half.z)
		if going:
			_slides(b, st, dt)
		else:
			_stands(st)


## It has stopped or is gone: what stood up before it sinks back.
func _stands(st: Dictionary) -> void:
	if st.bow != null:
		fx._fields().breaks.shove(st.bow, float(st.gone) + (st.half as Vector3).z, true)
		st.bow = null


## Dust of this court, seen against its paving.
func _pale() -> Color:
	return VfxFields.DUST_TINT * (NIGHT_DUST if (ArenaView.THEMES.get(ArenaView.current_light, {}) as Dictionary).has("fires") else 1.0)


## It stands and could go: a tremble, grit that runs from its foot. Wound up, both grow.
func _waits(b: MatBody, st: Dictionary, dt: float) -> void:
	var on := 0.0
	if float(st.wound) > 0.0 and float(st.t) < float(st.wound) + 0.1:
		on = lerpf(0.55, 1.0, clampf(float(st.t) / float(st.wound), 0.0, 1.0))
	elif world.tick - int(st.ready) <= OFFER_EVERY * 2:
		on = READY_SHARE
	st.shiver = move_toward(float(st.shiver), on, dt * 9.0)
	st.grain = float(st.grain) + dt * (4.0 if on <= READY_SHARE else 26.0) * on
	var f := fx._fields()
	var fwd := Vector3(sin(b.wall_yaw), 0.0, cos(b.wall_yaw))
	var side := fwd.cross(Vector3.UP)
	while float(st.grain) >= 1.0:
		st.grain = float(st.grain) - 1.0
		var u := f.rng.randf_range(-1.0, 1.0)
		var face := 1.0 if f.rng.randf() < 0.5 else -1.0
		var foot := b.pos + side * b.wall_half.x * u + fwd * face * (b.wall_half.z + 0.05)
		f.puff(VfxFields.DUST, foot + Vector3(0, 0.06, 0), (fwd * face * 0.9 + side * u * 0.5) * (0.6 + 0.8 * on), 0.09, 0.20 + 0.12 * on, 0.55 + 0.25 * f.rng.randf(), VfxFields.DUST_TINT, 0.20 + 0.14 * on, 3.0, 0.0, b.pos.y, 0.0, 0.0, 0.25)
		for i in f.amount(2.0):          # out of its cracks
			f.chip(VfxFields.STONE, foot + side * f.rng.randf_range(-0.3, 0.3) + Vector3(0, f.rng.randf_range(0.2, 0.9) * b.wall_half.y * 1.6, 0), fwd * face * 0.35, 0.010 + 0.010 * f.rng.randf(), 0.7,
				VfxFields.ROCK_TINT * 1.4, b.pos.y, 9.0)


func _slides(b: MatBody, st: Dictionary, dt: float) -> void:
	var f := fx._fields()
	var dir: Vector3 = st.dir
	var side := dir.cross(Vector3.UP)
	var fast := clampf(b.vel.length() / 10.0, 0.35, 1.0)
	var pale := _pale()
	st.shook = float(st.shook) + dt
	if float(st.shook) >= SHAKE_S:
		st.shook = 0.0
		WorldForce.shake(b.pos, 0.5)
	while float(st.gone) - float(st.puffed) >= EVERY_M:
		st.puffed = float(st.puffed) + EVERY_M
		var p: Vector3 = (st.from as Vector3) + dir * float(st.puffed)
		p.y = b.pos.y
		if st.score == null and fposmod(float(st.puffed), EVERY_M * 3.0) < EVERY_M:      # what is raised is not the floor's shader: marks have to do
			fx._floor_mark("crack", p, 0.7, 14.0, VfxFields.DUST_TINT, 0.95)
		for s: float in [-1.0, 1.0]:
			# before each corner of the foot, out to the side: low, and thrown the way it goes
			var at := p + side * s * b.wall_half.x * f.rng.randf_range(0.75, 1.02) + dir * (b.wall_half.z + 0.10) + Vector3(0, 0.05, 0)
			var s1 := f.rng.randf_range(0.24, 0.36) * (0.8 + 0.2 * fast)
			f.puff(VfxFields.DUST, at, (side * s * f.rng.randf_range(1.5, 2.8) + dir * 1.6) * fast + Vector3(0, 0.10, 0), 0.12, s1, 0.60 + 0.35 * f.rng.randf(), pale, 0.42, 3.2, -0.05, p.y,
				f.rng.randf_range(-0.7, 0.7), 0.0, 0.10)
			f.puff(VfxFields.DUST, at + side * s * 0.12 - dir * f.rng.randf_range(0.0, 0.5), side * s * f.rng.randf_range(0.5, 1.3) * fast + dir * 0.7 + Vector3(0, 0.06, 0), 0.16, s1 * 1.15, 0.95 + 0.3 * f.rng.randf(),
				pale, 0.26, 2.4, -0.04, p.y, f.rng.randf_range(-0.4, 0.4), 0.0, 0.16)
			# and out from under the middle of it, over what it pushes
			f.puff(VfxFields.DUST, p + side * s * b.wall_half.x * f.rng.randf_range(0.1, 0.7) + dir * (b.wall_half.z + 0.30) + Vector3(0, 0.06, 0), (dir * 2.6 + side * s * 0.6) * fast + Vector3(0, 0.15, 0), 0.10, s1 * 0.9,
				0.45 + 0.25 * f.rng.randf(), pale, 0.30, 3.4, -0.05, p.y, f.rng.randf_range(-0.7, 0.7), 0.0, 0.10)
			for i in f.amount(1.4):
				var from := p + side * s * b.wall_half.x * f.rng.randf_range(0.2, 1.0) + dir * (b.wall_half.z + 0.06) + Vector3(0, 0.05, 0)
				f.chip(VfxFields.CLOD if f.rng.randf() < 0.6 else VfxFields.STONE, from, (dir * f.rng.randf_range(2.0, 4.4) + side * s * f.rng.randf_range(0.4, 2.2)) * fast + Vector3(0, f.rng.randf_range(0.8, 2.0), 0),
					f.rng.randf_range(0.020, 0.058), 1.0, VfxFields.ROCK_TINT * 1.3, p.y, 12.0)
			# lumps that ride before it for a moment, as earth does before a blade
			if f.rng.randf() < 0.55:
				f.chip(VfxFields.CLOD, p + side * s * b.wall_half.x * f.rng.randf_range(0.0, 0.85) + dir * (b.wall_half.z + 0.22) + Vector3(0, 0.10, 0), dir * b.vel.length() * f.rng.randf_range(0.9, 1.15) + side * s * 0.5 + Vector3(0, f.rng.randf_range(0.9, 1.7), 0),
					f.rng.randf_range(0.055, 0.095), 1.0, VfxFields.ROCK_TINT * 1.5, p.y, 9.0)
		_spoil(f, st, p, side)
		# what it leaves behind settles over the furrow
		f.puff(VfxFields.DUST, p + side * b.wall_half.x * f.rng.randf_range(-0.8, 0.8) - dir * (b.wall_half.z + 0.1) + Vector3(0, 0.05, 0), dir * 1.2 * fast + Vector3(0, 0.05, 0), 0.14, 0.32, 0.8, pale, 0.24, 2.6, -0.05, p.y)


## What was ploughed out lies along both edges, some of it large, until the furrow closes.
func _spoil(f: VfxFields, st: Dictionary, p: Vector3, side: Vector3) -> void:
	var h: GroundBreak.Hole = st.hole
	if h == null or h.gone <= 0.02:
		return
	var along := (p - h.start).dot(h.dir)
	if along < 0.0 or along > h.way:
		return
	var mid := h.start + h.dir * along
	for s: float in [-1.0, 1.0]:
		var n: float = SPOIL * EVERY_M * [0.5, 0.8, 1.0][clampi(VfxMaterials.quality, 0, 2)]
		for i in int(n + f.rng.randf()):
			var big := f.rng.randf() < 0.35
			var at := mid + side * s * (h.radius + f.rng.randf_range(0.03, 0.34)) + h.dir * f.rng.randf_range(-0.15, 0.15) + Vector3(0, 0.12, 0)
			f._chip(VfxFields.CLOD if f.rng.randf() < 0.7 else VfxFields.STONE, at, side * s * f.rng.randf_range(0.1, 0.5) + Vector3(0, 0.5, 0), f.rng.randf_range(0.075, 0.125) if big else f.rng.randf_range(0.030, 0.060),
				1.0, VfxFields.ROCK_TINT * f.rng.randf_range(1.5, 2.2), p.y, 6.0, 0.0, 13.0, GroundBreak.LIFE - 2.0 - f.rng.randf() * 3.0, false)


## BodyViews has put the wall where it stands; here is how it leans, trembles and jolts. `p`: its place between two ticks.
func pose_wall(b: MatBody, n: Node3D, p: Vector3) -> void:
	if not _walls.has(b.id):
		return
	var st: Dictionary = _walls[b.id]
	if st.sent:
		var dir: Vector3 = st.dir
		# it runs up against one flagstone after the other: up and back, then down again. A matter of the way, so it stands still when he is held.
		var u := fposmod((p - (st.from as Vector3)).dot(dir), JOLT_M) / JOLT_M
		var jolt := (1.0 - u) * (1.0 - u) * sin(minf(u * 9.0, PI)) * float(st.tip) / TIP
		var way := int((p - (st.from as Vector3)).dot(dir) / JOLT_M)
		var skew := (0.5 if way % 2 == 0 else -0.5) * jolt
		n.global_position = p + Vector3(0, 0.030 * jolt, 0)
		n.basis = Basis(Vector3.UP.cross(dir), float(st.tip) - deg_to_rad(2.6) * jolt) * Basis(dir, deg_to_rad(1.6) * skew) * Basis(Vector3.UP, b.wall_yaw)
	elif float(st.shiver) > 0.001:
		var k := TREMBLE * float(st.shiver)
		n.global_position = b.pos + Vector3(sin(_t * 97.0), 0.35 * absf(sin(_t * 131.0)), cos(_t * 113.0)) * k
		n.basis = Basis(Vector3.UP, b.wall_yaw + 0.6 * k * sin(_t * 89.0))


# ---------------------------------------------------------------- the fires of the court

func _view() -> ArenaView:
	if _arena == null or not is_instance_valid(_arena):
		var host := views.get_parent() if views != null else null
		_arena = host.get("arena_view") as ArenaView if host != null and host.get("arena_view") is ArenaView else null
	return _arena


## How this fire burns in the picture: {power, lean, rise, light} (tests).
func fire_now(id: int) -> Dictionary:
	return _fires.get(id, {"power": 1.0, "lean": Vector2.ZERO, "rise": 1.0, "light": 1.0})


func _drawing(id: int) -> ActorState:
	for a in world.actors:
		if a.action != null and a.action.id == "fire_tech" and a.action.phase == ActionInst.P.CHANNEL and a.action.data.get("mode", "") == "DRAW" and int(a.action.data.get("fire", -1)) == id:
			return a
	return null


## Reaching for it already, or it could be reached for.
func _reaching(id: int) -> ActorState:
	for a in world.actors:
		if a.action != null and a.action.id == "fire_tech" and a.action.phase == ActionInst.P.STARTUP and int(a.action.data.get("fire", -1)) == id:
			return a
	return world.get_actor(fx.player_id) if not _offer.is_empty() and int(_offer.fire) == id else null


func _fires_on(dt: float) -> void:
	for f in world.fires:
		var id := int(f.id)
		var st: Dictionary = _fires.get(id, {})
		if st.is_empty():
			st = {"power": 1.0 if f.lit else 0.0, "lean": Vector2.ZERO, "rise": 1.0 if f.lit else 0.0, "light": 1.0 if f.lit else 0.0, "told": Vector4(-1, 0, 0, 0), "spat": 0.0, "wet": false, "out": -10.0, "lit": bool(f.lit)}
			_fires[id] = st
		var left := clampf((float(f.heat) - Hearth.OUT) / (Hearth.HEAT - Hearth.OUT), 0.0, 1.0)
		var to_power := lerpf(LOW_FIRE.x, 1.0, pow(left, 0.75)) if f.lit else 0.0
		if bool(st.lit) and not f.lit:
			st.wet = float(f.heat) <= 0.0          # (water takes all of it at once, hands leave a rest)
			st.out = _t
		st.lit = bool(f.lit)
		var lean := Vector2.ZERO
		var by := _drawing(id) if f.lit else null
		var how := DRAWN
		if by == null and f.lit:
			by = _reaching(id)
			how = OFFERED
		var mouth: Vector3 = f.mouths[0]
		if by != null:
			mouth = by.action.data.at if by.action != null and by.action.data.has("at") else _offer.get("at", mouth)
			var to := Vector2(by.pos.x - mouth.x, by.pos.z - mouth.z).normalized()
			lean = to * how.y * (1.0 + 0.16 * sin(_t * 9.0))
			to_power += how.x
			_tongues(st, mouth, to, Vector2(by.pos.x - mouth.x, by.pos.z - mouth.z).length() - 0.5, how == DRAWN, dt)
		var quick := 4.0 if f.lit else 9.0 if st.wet else LOW_FIRE.x / DIES_S * 1.5
		st.power = move_toward(float(st.power), to_power, dt * quick)
		st.lean = (st.lean as Vector2).lerp(lean, 1.0 - exp(-dt * 7.0))
		st.rise = move_toward(float(st.rise), 1.0 if f.lit else 0.0, dt / (CATCH_S if f.lit else 0.12 if st.wet else DIES_S))
		# what it gives sinks with what is left in it, and not only with how high it stands
		st.light = move_toward(float(st.light), lerpf(LOW_FIRE.y, 1.0, left) * float(st.rise) if f.lit else 0.0, dt * (3.0 if f.lit else 9.0 if st.wet else maxf(LOW_FIRE.y / DIES_S, float(st.light) * 3.0)))
		var now := Vector4(st.power, st.rise, (st.lean as Vector2).length(), st.light)
		if now.distance_to(st.told) > 0.008:
			st.told = now
			_tell_fire(id, st.power, st.lean, st.rise, st.light)


func _tell_fire(id: int, power: float, lean: Vector2, rise: float, light: float) -> void:
	var v := _view()
	if v == null or world == null or world.arena == null or v.arena != world.arena:
		return
	v.burn(id, power, lean, rise, light)
	var near := NearLight.of(v)
	for m: Vector3 in world.arena.fires[id].mouths:
		near.burn(m, light)


## Out of the mouth towards the hands: what is seen of it from far away. Few and small while it only could be, a lick after the other while it is.
func _tongues(st: Dictionary, mouth: Vector3, to: Vector2, room: float, drawn: bool, dt: float) -> void:
	st.spat = float(st.spat) + dt
	var every: float = (0.085 if drawn else 0.19) / [0.6, 0.8, 1.0][clampi(VfxMaterials.quality, 0, 2)]
	if float(st.spat) < every:
		return
	st.spat = 0.0
	var f := fx._fields()
	var dir := Vector3(to.x, 0.0, to.y)
	var side := dir.cross(Vector3.UP)
	var k := 1.0 if drawn else 0.62
	GasField.of(f).ball(mouth + side * f.rng.randf_range(-0.16, 0.16) + dir * 0.10 + Vector3(0, f.rng.randf_range(-0.05, 0.12), 0), dir * (2.3 if drawn else 1.5) * f.rng.randf_range(0.8, 1.2) + Vector3(0, 0.5, 0),
		0.12 * k, 0.40 * k, 0.40 if drawn else 0.48, 0.10, 0.92, 2.2, 1.4, mouth.y - 0.6, 0.0, 1.0, 0.85)
	if f.rng.randf() < 0.5:
		var fast := f.rng.randf_range(1.5, 3.4)
		f.spark(VfxFields.EMBER, mouth + dir * 0.15, dir * fast + Vector3(0, f.rng.randf_range(0.3, 1.2), 0) + side * f.rng.randfn() * 0.3, f.rng.randf_range(0.010, 0.020), minf(f.rng.randf_range(0.6, 1.1), maxf(room, 0.3) / fast),
			VfxFields.EMBER_TINT, 2.4, 1.0, 0.5, -1000.0, 0.2)


func _ropes_on(dt: float) -> void:
	for a in world.actors:
		var inst := a.action
		var on: bool = inst != null and inst.id == "fire_tech" and inst.phase == ActionInst.P.CHANNEL and inst.data.get("mode", "") == "DRAW" and inst.data.has("fire") \
			and bool(Hearth.get_fire(world, int(inst.data.fire)).get("lit", false)) and inst.data.has("at") and not inst.data.has("full")
		var r: Dictionary = _ropes.get(a.id, {})
		if on:
			if r.is_empty():
				r = {"node": fx._hold("heat_draw"), "t": 0.0, "spat": 0.0}
				if r.node != null:
					(r.node as HeatDrawFX).burn(true)
				_ropes[a.id] = r
			r.t = float(r.t) + dt
			var mouth: Vector3 = inst.data.at
			var hand := fx._hand(a.id)
			var from := mouth + (hand - mouth).normalized() * 0.12
			var left := clampf(float(Hearth.get_fire(world, int(inst.data.fire)).heat) / Hearth.HEAT, 0.0, 1.0)
			if r.node != null:
				(r.node as HeatDrawFX).connect_points(from, hand, 0.30, true, lerpf(0.55, 1.0, left))
			_flows(r, from, hand, left, dt)
		elif not r.is_empty():
			var n: HeatDrawFX = r.node
			if n != null and is_instance_valid(n):
				n.let_go()
				if n.is_playing():
					continue
				views.pool.release(n)
			_ropes.erase(a.id)


## Fire on its way along the curve of HeatDrawFX, which draws the body of the rope: large balls that run from the mouth to the hands, smaller ones between.
func _flows(r: Dictionary, from: Vector3, hand: Vector3, left: float, dt: float) -> void:
	r.spat = float(r.spat) + dt
	while float(r.spat) >= ROPE_EVERY:
		r.spat = float(r.spat) - ROPE_EVERY
		r.n = int(r.get("n", 0)) + 1
		_flow_at(from, hand, left, float(r.t) - float(r.spat), float(r.spat), int(r.n))


## `t`: s since the rope began, `late`: s these should have been born ago.
func _flow_at(from: Vector3, hand: Vector3, left: float, t: float, late: float, n: int) -> void:
	var heads: int = ROPE_HEADS[clampi(VfxMaterials.quality, 0, 2)]
	for i in heads * 2:
		var between := i % 2 == 1
		if between and n % 2 == 0:
			continue                       # they live longer, half as many will do
		var v := t / ROPE_S - 0.5 * float(i) / heads
		if v < 0.0:
			continue                       # it has not left the mouth yet
		_tongue_at(from, hand, fposmod(v, 1.0), (0.55 if between else 1.0) * lerpf(0.70, 1.0, left), late, not between and (i + n) % 4 == 0)


## One ball at the share `v` of its time under way. It burns out before it reaches the hand, wherever it is born: what is drawn never flies past him.
func _tongue_at(from: Vector3, hand: Vector3, v: float, k: float, late: float, sparks: bool) -> void:
	var f := fx._fields()
	var d := hand - from
	var ahead := d.normalized()
	var mid := from + d * 0.45 + Vector3.UP * (0.22 + 0.16 * d.length())
	var u := v * (0.55 + 0.45 * v)             # faster towards the hands
	var p := from.lerp(mid, u).lerp(mid.lerp(hand, u), u)
	var vel := (mid.lerp(hand, u) - from.lerp(mid, u)) * 2.0 / ROPE_S * (0.55 + 0.9 * v) * 0.75
	var room := (hand - p).dot(ahead) - 0.06
	var most := room / maxf(vel.dot(ahead), 0.1)
	var life := minf(0.27, most)
	if life - late < 0.07:
		return
	var size := lerpf(0.40, 0.15, u) * k
	var thin := clampf(room / 0.8, 0.25, 1.0)
	GasField.of(f).ball(p + f.in_disc(ahead) * 0.05 * k + vel * late, vel, size * 0.70, size * thin, life - late, 0.12, 0.72, 0.6, 0.3, -1000.0, 0.0, 1.0, 0.9)
	if sparks:
		var fast := vel * 1.15 + f.in_disc(ahead) * 0.4
		f.spark(VfxFields.EMBER, p, fast, 0.009 + 0.010 * f.rng.randf(), minf(0.35, room / maxf(fast.dot(ahead), 0.1)), VfxFields.EMBER_TINT, 2.4, 0.6, 0.0, -1000.0, 0.10)


## Dark: by water in one cloud of steam, drawn empty with a last thread of soot.
func _put_out(f: VfxFields, e: Dictionary) -> void:
	var at: Vector3 = e.get("at", Vector3.ZERO)
	var out := _into_court(at)
	var fire := Hearth.get_fire(world, int(e.get("fire", -1)))
	var g := GasField.of(f)
	if float(fire.get("heat", 0.0)) <= 0.0:
		# one cloud: it wells out of the mouth, climbs its brick over the roof and has thinned away after two seconds. (Steam is gone 1.7 m over the floor it
		# is told of: here that is the mouth, or all of it would have been left out.)
		var sill := at.y + 0.05
		# Unlike in size and way, or their square pages lie on one another and the cloud has corners.
		var side := out.cross(Vector3.UP)
		g.wisp(GasField.STEAM, at + out * 0.30 + Vector3(0, -0.20, 0), out * 0.8 + Vector3(0, 0.50, 0), 0.60, 1.75, 1.9, 0.80, 0.05, 0.95, false, sill, 0.0, 1.5, 0.30, 0.95)
		g.wisp(GasField.STEAM, at + out * 0.25 + side * 0.20, out * 0.35 + side * 0.40 + Vector3(0, 1.25, 0), 0.42, 1.25, 2.2, 0.75, 0.05, 0.95, false, sill, 0.10, 1.3, 0.35, 0.90)
		g.wisp(GasField.STEAM, at + out * 0.28 - side * 0.22, out * 0.5 - side * 0.55 + Vector3(0, 0.85, 0), 0.38, 1.10, 2.0, 0.65, 0.05, 0.95, false, sill, 0.22, 1.3, 0.35, 0.90)
		g.wisp(GasField.STEAM, at + out * 0.25 + Vector3(0, 0.05, 0), out * 0.3 - side * 0.10 + Vector3(0, 1.70, 0), 0.30, 0.90, 2.1, 0.60, 0.05, 0.95, false, sill, 0.40, 1.3, 0.40, 0.95)
		f.droplet_burst(at + out * 0.2, (out + Vector3.UP * 0.6).normalized(), 9.0, 2.2, world.arena.ground_height(at.x + out.x * 0.5, at.z + out.z * 0.5, at.y), 0.9, 0.013)
	else:
		g.wisp(GasField.SOOT, at + out * 0.15, out * 0.25 + Vector3(0, 0.6, 0), 0.25, 0.55, 1.6, 0.35, 0.05, 0.95, false, -1000.0, 0.0, 1.2, 0.4)
	for i in f.amount(5.0):
		f.spark(VfxFields.EMBER, at + out * 0.1, out * f.rng.randf_range(0.3, 1.2) + Vector3(0, f.rng.randf_range(0.4, 1.4), 0), 0.012, 0.7, VfxFields.EMBER_TINT, 1.8, 1.2, 1.0)


func _lit(f: VfxFields, e: Dictionary) -> void:
	var fire := Hearth.get_fire(world, int(e.get("fire", -1)))
	for at: Vector3 in fire.get("mouths", [e.get("at", Vector3.ZERO)]):
		var out := _into_court(at)
		for i in f.amount(3.0):
			GasField.of(f).ball(at + out * 0.08 + Vector3(0, -0.15, 0), out * 0.5 + Vector3(0, 0.9 + 0.5 * f.rng.randf(), 0), 0.12, 0.42, 0.42, 0.05, 0.95, 2.0, 1.6, -1000.0, 0.07 * i, 1.0, 0.9)
		f.ember_burst(at + out * 0.1, (out * 0.6 + Vector3.UP).normalized(), 8.0, 2.0, at.y - 0.6)


## From a mouth in the wall towards the middle of the court.
func _into_court(at: Vector3) -> Vector3:
	return Vector3(-signf(at.x), 0, 0) if absf(at.x) > absf(at.z) else Vector3(0, 0, -signf(at.z))


# ---------------------------------------------------------------- stone on stone

func _clash(f: VfxFields, e: Dictionary) -> void:
	var at: Vector3 = e.at
	var b := world.get_body(int(e.get("body", -1)))
	var o := world.get_body(int(e.get("other", -1)))
	var both := bool(e.get("both", false))
	var n := (o.pos - b.pos).normalized() if b != null and o != null and o.pos != b.pos else Vector3.UP
	var k := clampf(float(e.get("speed", 8.0)) / 16.0, 0.35, 1.15)
	var fy := world.arena.ground_height(at.x, at.z, at.y + 0.1)
	var pale := VfxFields.ROCK_TINT * 2.6            # a face that was never in the weather
	# out of the seam between them, all round, a little back along the blow
	for i in f.amount((17.0 if both else 11.0) + 9.0 * k):
		var out := (f.in_disc(n) + n * f.rng.randf_range(-0.45, 0.25)).normalized()
		f.chip(VfxFields.STONE, at + out * 0.05, out * f.rng.randf_range(1.6, 5.6) * (0.6 + 0.5 * k) + Vector3(0, f.rng.randf_range(0.3, 1.8), 0), f.rng.randf_range(0.016, 0.052), 1.2, pale * f.rng.randf_range(0.8, 1.1), fy, 16.0)
	for i in f.amount(8.0 + 8.0 * k):
		var out := (f.in_disc(n) + n * f.rng.randf_range(-0.3, 0.3)).normalized()
		f.spark(VfxFields.HARD_SPARK, at, out * f.rng.randf_range(3.0, 7.5), 0.007 + 0.006 * f.rng.randf(), 0.10 + 0.14 * f.rng.randf(), Color(1.0, 0.82, 0.52), 3.4, 0.0, 12.0, fy)
	f.flash(ImpactFX.HIT, at, n, 0.13 + 0.07 * k, 0.05, Color(1.0, 0.90, 0.72), 1.2)
	for i in f.amount(5.0 if not both else 9.0):
		var out := f.in_disc(n)
		f.puff(VfxFields.DUST, at + out * 0.08, out * f.rng.randf_range(1.4, 3.0), 0.06, 0.20 + 0.12 * k, 0.32 + 0.22 * f.rng.randf(), VfxFields.DUST_TINT * 1.15, 0.36, 4.2, -0.9 if both else -0.2, fy, 0.0, 0.0, 0.08)
	if both:                              # both are spent: what they were comes down as grit
		for i in f.amount(26.0):
			var out := Vector3(f.rng.randfn(), 0.4 * f.rng.randfn() + 0.4, f.rng.randfn())
			f.chip(VfxFields.STONE if i % 3 != 0 else VfxFields.CLOD, at + out * 0.10, out * f.rng.randf_range(0.5, 1.6), f.rng.randf_range(0.012, 0.040), 1.3, VfxFields.ROCK_TINT * f.rng.randf_range(1.3, 2.4), fy, 10.0, 0.02 * f.rng.randf())
		for i in f.amount(5.0):
			f.puff(VfxFields.DUST, at + Vector3(0, -0.1, 0), Vector3(f.rng.randfn() * 0.3, -0.8 - 0.8 * f.rng.randf(), f.rng.randfn() * 0.3), 0.08, 0.26, 0.6, VfxFields.DUST_TINT, 0.26, 1.6, -1.2, fy)
	elif o != null and at.y - fy < 0.7 and not world.arena.in_pool(at.x, at.z):
		f.dust_burst(Vector3(at.x, fy, at.z), Vector3.UP, 0.45 * k)
	var mine := int(e.get("actor", -1)) == fx.player_id
	for x: MatBody in [b, o]:
		mine = mine or both and x != null and x.attack_owner == fx.player_id
	if mine:
		Haptics.play("light")
		if fx.hit_stop != null and fx.hit_stop.strength > 0.0 and k > 0.5:
			fx.hit_stop._freeze = maxi(fx.hit_stop._freeze, roundi(HOLD * fx.hit_stop.strength))


# ---------------------------------------------------------------- the loaded wind

## Whether and how hard a stone trembles in a wind that is being wound up, m off its place (BodyViews).
func stir_of(id: int) -> Vector3:
	var k := float(_stir.get(id, 0.0))
	return Vector3(sin(_t * 71.0 + id), 0.6 + 0.6 * sin(_t * 83.0 + id * 2.0), cos(_t * 67.0 + id)) * 0.011 * k if k > 0.0 else Vector3.ZERO


func _winds_on(dt: float) -> void:
	var want := {}
	for a in world.actors:
		var inst := a.action
		if inst == null or inst.id != "air_attack" or not inst.phase in [ActionInst.P.CHARGE, ActionInst.P.STARTUP] or inst.data.get("fizzle", false):
			continue
		var k := clampf((inst.total - 0.12) / maxf(float(inst.def.heavy_min) - 0.12, 0.05), 0.0, 1.0)
		if k <= 0.0:
			continue
		var dir: Vector3 = inst.data.get("face", a.forward())
		for b in Gale.stones(world, a, dir):
			want[b.id] = maxf(float(want.get(b.id, 0.0)), k)
		_sign(a, k, dt)
		var pd := Gale.puddle(world, a, dir)
		if pd != null and dt > 0.0 and fx._fields().rng.randf() < dt * 14.0 * k:
			var f := fx._fields()
			var o := f.in_disc(Vector3.UP) * pd.radius * sqrt(f.rng.randf()) * 0.8
			f.drop(VfxFields.WATER, pd.pos + o + Vector3(0, 0.02, 0), dir * 0.6 + Vector3(0, 1.2 + 0.9 * f.rng.randf(), 0), 0.012 + 0.012 * f.rng.randf(), 0.6, VfxFields.SPRAY_TINT, 0.85, pd.pos.y)
	for id: int in _rises.keys():
		if Whirl.coming(world.get_actor(id)) == "" or world.get_actor(id).action.phase == ActionInst.P.ACTIVE:
			if _rises[id] != null and is_instance_valid(_rises[id]):
				(_rises[id] as WhirlFX).let_go()
			_rises.erase(id)
	var f := fx._fields()
	for id: int in want.keys() + _stir.keys():
		var k := move_toward(float(_stir.get(id, 0.0)), float(want.get(id, 0.0)), dt * 6.0)
		if k <= 0.0:
			_stir.erase(id)
			continue
		_stir[id] = k
		var b := world.get_body(id)
		if b != null and dt > 0.0 and f.rng.randf() < dt * 22.0 * k:
			var o := f.in_disc(Vector3.UP)
			f.puff(VfxFields.DUST, b.pos + o * b.radius * 0.9 + Vector3(0, -b.radius * 0.6, 0), o * 0.9 + Vector3(0, 0.5, 0), 0.05, 0.17, 0.5, VfxFields.DUST_TINT, 0.36, 2.4, -0.1, b.pos.y - b.radius)
			f.chip(VfxFields.STONE, b.pos + o * b.radius * 0.8, o * 0.8 + Vector3(0, 0.7, 0), 0.010 + 0.008 * f.rng.randf(), 0.6, VfxFields.ROCK_TINT * 1.5, b.pos.y - b.radius, 10.0)
	for b in world.bodies:                # in the whirl it sheds what it lay in
		if b.alive and not b.wind.is_empty() and dt > 0.0 and f.rng.randf() < dt * 70.0:
			f.puff(VfxFields.DUST, b.pos, b.vel * 0.25, 0.07, 0.22, 0.45, VfxFields.DUST_TINT, 0.38, 2.6, -0.3, -1000.0, 0.0, 0.0, 0.10)


## The whirl somebody has wound up, now that it flies off: whoever asks for it has it from here on. null: there is none.
func risen(id: int, kind: String) -> WhirlFX:
	var w: Variant = _rises.get(id)
	if not is_instance_valid(w) or not (w as WhirlFX).is_playing() or (w as WhirlFX).kind != kind:
		return null
	_rises.erase(id)
	return w


## What the wind is going to take up already goes round and up where it lies, and round the hands of whoever calls it: fire or water, nobody may
## have to guess which.
func _sign(a: ActorState, k: float, dt: float) -> void:
	var kind := Whirl.coming(a)
	if kind == "" or dt <= 0.0:
		return
	var f := fx._fields()
	var r := f.rng
	var at := Whirl.source(a)
	var y := world.arena.ground_height(at.x, at.z, at.y + 0.3)
	var fx_: WhirlFX = _rises.get(a.id)
	if fx_ == null:
		fx_ = fx._fx("whirl") as WhirlFX
		_rises[a.id] = fx_
	if kind == Whirl.WATER:
		y = maxf(y, world.arena.pool_level) if world.arena.in_pool(at.x, at.z) else y
	if fx_ != null:
		fx_.rise(kind, Vector3(at.x, y, at.z), k)
	_owed_sign += f.amount(100.0) * 0.01 * (55.0 if kind == Whirl.FIRE else 100.0) * (0.4 + 0.6 * k) * dt
	while _owed_sign >= 1.0:
		_owed_sign -= 1.0
		var hands := r.randf() < 0.35
		var th := r.randf() * TAU
		var o := Vector3(cos(th), 0.0, sin(th))
		var tang := o.cross(Vector3.UP)
		var p := (a.chest() + a.forward() * 0.35 + o * 0.42) if hands else Vector3(at.x, y + 0.05, at.z) + o * r.randf_range(0.15, 0.42)
		var v := tang * (1.6 if hands else 2.4) + Vector3.UP * (0.4 if hands else r.randf_range(1.6, 3.4) * (0.5 + 0.5 * k)) - o * 0.8
		if kind == Whirl.FIRE:
			f.spark(VfxFields.EMBER, p, v, r.randf_range(0.018, 0.032), r.randf_range(0.35, 0.7), VfxFields.EMBER_TINT, 2.8, 1.0, 0.0, y, 0.10)
			if r.randf() < (0.18 if hands else 0.55):
				f.flame(p, v * 0.8, 0.07, (0.13 if hands else 0.28) * (0.6 + 0.4 * k), r.randf_range(0.22, 0.40), 1.0, 1.5, 1.4, 0.14, 0.3)
		else:
			f.drop(VfxFields.WATER, p, v, r.randf_range(0.026, 0.056) * (0.7 if hands else 1.0), 0.8, VfxFields.SPRAY_TINT, 0.92, y, 0.0, 5.0)


## A puddle torn up: it goes up all over its face and turns with the wind that took it.
func _spray(f: VfxFields, e: Dictionary) -> void:
	var at: Vector3 = e.at
	var a := world.get_actor(int(e.get("actor", -1)))
	var dir := a.forward() if a != null else Vector3.FORWARD
	var axis := (a.chest() if a != null else at + Vector3.UP) + dir * maxf((at - (a.pos if a != null else at)).dot(dir), 0.4)
	var side := dir.cross(Vector3.UP)
	var b := world.get_body(int(e.get("body", -1)))
	var r := clampf(b.radius if b != null else 0.7, 0.35, 1.1)
	fx._call(fx._fx("splash"), "play", [at + Vector3(0, 0.02, 0), (Vector3.UP + dir * 0.5).normalized(), 0.95, at.y, false])      # its body, as one sheet
	for i in f.amount(60.0):
		var o := f.in_disc(Vector3.UP) * r * sqrt(f.rng.randf())
		var p := at + o + Vector3(0, 0.03, 0)
		var u := (p - axis).dot(side)
		# tangent to the turn as seen along the wind, and carried on by it
		var v := Vector3.UP * f.rng.randf_range(2.2, 4.6) - side * (signf(u) if absf(u) > 0.05 else 1.0) * f.rng.randf_range(0.4, 2.2) + dir * f.rng.randf_range(1.0, 4.5)
		f.drop(VfxFields.WATER, p, v, f.rng.randf_range(0.014, 0.046), 1.0, VfxFields.SPRAY_TINT, 0.9, at.y, 0.10 * f.rng.randf(), 8.0)
	f.whirl(at, dir * 1.6, r * 0.75, 1.5, 0.45)
	for i in f.amount(6.0):
		var o := f.in_disc(Vector3.UP)
		f.puff(VfxFields.STEAM, at + o * r * 0.6 + Vector3(0, 0.05, 0), o * 0.8 + dir * 1.4 + Vector3(0, 1.0, 0), 0.10, 0.34, 0.6, VfxFields.SPRAY_TINT, 0.30, 2.2, 0.0, at.y)
