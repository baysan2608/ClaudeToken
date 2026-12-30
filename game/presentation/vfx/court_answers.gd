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
##   wading             legs that move in the pool leave a wake
##
## For the eye only. It reads the simulation and never writes to it; nothing here is a node of its own but the two ropes of heat (VfxPool, "heat_draw").

const TIP := deg_to_rad(4.0)         # into its way
const TIP_S := 0.12
const TREMBLE := 0.007               # m, at the full
const READY_SHARE := 0.35            # of that while it only could be sent
const LOW := 0.55                    # m: no dust of a sliding wall stands higher
const EVERY_M := 0.24                # m of way between two gusts of dust ...
const SHAKE_S := 0.32                # s between two blows it gives the ground
const JOLT_M := 0.42                 # m from one flagstone it runs up against to the next

const OFFER_EVERY := 6               # ticks between two questions what the player's hands could use
const OFFERED := Vector2(0.24, 0.34) # how much brighter a flame that could be drawn burns, and how far it leans (m at the tip) ...
const DRAWN := Vector2(0.10, 1.25)   # ... one that is
const CATCH_S := 0.5                 # s a fire takes to stand up again
const ROPE_HEADS := [2, 3, 4]        # tongues under way in a rope of flame, by quality
const ROPE_S := 0.62                 # s from the mouth to the hands

const HOLD := 2                      # frames the player's own throw is held as it meets stone
const WADE_S := 0.25                 # s between two pushes of a leg ...
const WADE := Vector2(0.35, 0.70)    # ... and how strong they are, walking and running: at half of it nobody sees them by day

const HEAVY := 45.0                  # kg: the floor carries the landing of such a stone
const FALL := 2.5                    # m/s down it has to come with

var fx: FxDirector
var world: CombatWorld
var views: BodyViews

var _walls := {}                     # body id -> what is known of a wall that could be sent or was
var _fires := {}                     # fire id -> how it burns in the picture
var _ropes := {}                     # actor id -> {node, t, spat, from}
var _stir := {}                      # body id -> strength 0..1 with which a wind being wound up shakes it
var _wade := {}                      # actor id -> s since the last push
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
	_wade.clear()
	_falls.clear()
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
	_landings()
	_walls_on(dt)
	_fires_on(dt)
	_ropes_on(dt)
	_winds_on(dt)
	_wading_on(dt)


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
	var many := f.amount(17.0 * (0.55 + 0.45 * strength)) if world.arena.surface_at(p.x, p.z, y) == "stone" else 0
	var turn := f.rng.randf() * TAU
	var tint := f.dust_of(f.ground_at(Vector3(p.x, y, p.z))) if f.ground_at(Vector3(p.x, y, p.z)) != VfxFields.Ground.WATER else VfxFields.DUST_TINT
	for i in many:
		var a := turn + TAU * (float(i) + 0.7 * f.rng.randf()) / float(many)
		var o := Vector2(cos(a), sin(a))
		var r := lerpf(0.9, 3.7, fposmod(float(i) * 0.618 + 0.3 * f.rng.randf(), 1.0))
		var q := Vector2(p.x, p.z) + o * r
		if absf(y) < 0.02:
			q = f.breaks.joint_near(q)
		var at := Vector3(q.x, y, q.y)
		if not _paved(q, y):
			continue
		var k := strength * (1.0 - 0.55 * r / WorldForce.REACH)
		f.puff(VfxFields.DUST, at + Vector3(0, 0.02, 0), Vector3(o.x * 0.25, 0.55 + 0.75 * k, o.y * 0.25), 0.06, 0.17 + 0.17 * k, 0.55 + 0.35 * f.rng.randf(), tint, 0.24 + 0.34 * k,
			3.6, -0.15, y, f.rng.randf_range(-0.6, 0.6), r / WorldForce.RUN, 0.30)
		# along the joint, thin and flat: it is the crack that breathes, not a dot in it
		var along := f.breaks.joint_near(q + Vector2(o.y, -o.x) * f.rng.randf_range(0.10, 0.22))
		if _paved(along, y):
			f.puff(VfxFields.DUST, Vector3(along.x, y + 0.02, along.y), Vector3(o.x * 0.28, 0.30 + 0.40 * k, o.y * 0.28), 0.10, 0.22 + 0.16 * k, 0.7 + 0.35 * f.rng.randf(), tint, 0.12 + 0.18 * k,
				3.0, -0.10, y, f.rng.randf_range(-0.4, 0.4), r / WorldForce.RUN + 0.02, 0.25)
		if i % 2 == 0:
			f.chip(VfxFields.STONE, at + Vector3(0, 0.02, 0), Vector3(o.x * 0.2, 1.0 + 0.7 * k, o.y * 0.2), 0.010 + 0.010 * f.rng.randf(), 0.8, VfxFields.ROCK_TINT * 1.5, y, 9.0, r / WorldForce.RUN)
	# the pool feels it as far as it reaches
	var w := world.arena.nearest_water(p) if world.arena.pool_max.x - world.arena.pool_min.x > 0.1 else Vector3.INF
	if w != Vector3.INF and Vector2(w.x - p.x, w.z - p.z).length() < WorldForce.REACH:
		WorldForce.push(w, 0.0, 0.5 * strength, 5.0)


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
		_walls[id] = {"ready": -1000, "t": 0.0, "wound": 0.0, "sent": false, "over": false, "actor": -1, "dir": Vector3.ZERO, "from": Vector3.ZERO, "hole": null,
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
	if absf((st.from as Vector3).y) < 0.02:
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
		if st.hole != null and st.gone != was:
			fx._fields().breaks.plough(st.hole, st.gone)
		if going:
			_slides(b, st, dt)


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
	st.shook = float(st.shook) + dt
	if float(st.shook) >= SHAKE_S:
		st.shook = 0.0
		WorldForce.shake(b.pos, 0.5)
	while float(st.gone) - float(st.puffed) >= EVERY_M:
		st.puffed = float(st.puffed) + EVERY_M
		var p: Vector3 = (st.from as Vector3) + dir * float(st.puffed)
		p.y = b.pos.y
		if st.hole == null and fposmod(float(st.puffed), EVERY_M * 3.0) < EVERY_M:      # paving that cannot open is scored
			fx._floor_mark("crack", p, 0.7, 14.0, VfxFields.DUST_TINT, 0.95)
		for s: float in [-1.0, 1.0]:
			# before each corner of the foot, out to the side: low, and thrown the way it goes
			var at := p + side * s * b.wall_half.x * f.rng.randf_range(0.75, 1.02) + dir * (b.wall_half.z + 0.10) + Vector3(0, 0.05, 0)
			var s1 := f.rng.randf_range(0.24, 0.36) * (0.8 + 0.2 * fast)
			f.puff(VfxFields.DUST, at, (side * s * f.rng.randf_range(1.5, 2.8) + dir * 1.6) * fast + Vector3(0, 0.10, 0), 0.12, s1, 0.60 + 0.35 * f.rng.randf(), VfxFields.DUST_TINT, 0.34, 3.2, -0.05, p.y,
				f.rng.randf_range(-0.7, 0.7), 0.0, 0.10)
			f.puff(VfxFields.DUST, at + side * s * 0.12 - dir * f.rng.randf_range(0.0, 0.5), side * s * f.rng.randf_range(0.5, 1.3) * fast + dir * 0.7 + Vector3(0, 0.06, 0), 0.16, s1 * 1.15, 0.95 + 0.3 * f.rng.randf(),
				VfxFields.DUST_TINT, 0.20, 2.4, -0.04, p.y, f.rng.randf_range(-0.4, 0.4), 0.0, 0.16)
			for i in f.amount(1.4):
				var from := p + side * s * b.wall_half.x * f.rng.randf_range(0.2, 1.0) + dir * (b.wall_half.z + 0.06) + Vector3(0, 0.05, 0)
				f.chip(VfxFields.CLOD if f.rng.randf() < 0.6 else VfxFields.STONE, from, (dir * f.rng.randf_range(2.0, 4.4) + side * s * f.rng.randf_range(0.4, 2.2)) * fast + Vector3(0, f.rng.randf_range(0.8, 2.0), 0),
					f.rng.randf_range(0.020, 0.058), 1.0, VfxFields.ROCK_TINT * 1.3, p.y, 12.0)
		# what it leaves behind settles over the furrow
		f.puff(VfxFields.DUST, p + side * b.wall_half.x * f.rng.randf_range(-0.8, 0.8) - dir * (b.wall_half.z + 0.1) + Vector3(0, 0.05, 0), dir * 1.2 * fast + Vector3(0, 0.05, 0), 0.14, 0.32, 0.8, VfxFields.DUST_TINT, 0.24, 2.6, -0.05, p.y)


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
			st = {"power": 1.0 if f.lit else 0.0, "lean": Vector2.ZERO, "rise": 1.0 if f.lit else 0.0, "light": 1.0 if f.lit else 0.0, "told": Vector3(-1, 0, 0), "spat": 0.0}
			_fires[id] = st
		var left := clampf(float(f.heat) / Hearth.HEAT, 0.0, 1.0)
		var to_power := lerpf(0.42, 1.0, left) if f.lit else 0.0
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
			_tongues(st, mouth, to, how == DRAWN, dt)
		var quick := 9.0 if not f.lit else 4.0
		st.power = move_toward(float(st.power), to_power, dt * quick)
		st.lean = (st.lean as Vector2).lerp(lean, 1.0 - exp(-dt * 7.0))
		st.rise = move_toward(float(st.rise), 1.0 if f.lit else 0.0, dt / (CATCH_S if f.lit else 0.12))
		st.light = clampf(float(st.power), 0.0, 1.0) * float(st.rise)
		var now := Vector3(st.power, st.rise, (st.lean as Vector2).length())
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
func _tongues(st: Dictionary, mouth: Vector3, to: Vector2, drawn: bool, dt: float) -> void:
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
		f.spark(VfxFields.EMBER, mouth + dir * 0.15, dir * f.rng.randf_range(1.5, 3.4) + Vector3(0, f.rng.randf_range(0.3, 1.2), 0) + side * f.rng.randfn() * 0.3, f.rng.randf_range(0.010, 0.020), f.rng.randf_range(0.6, 1.1),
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


## Fire on its way along the curve of HeatDrawFX: a few tongues that run from the mouth to the hands, one behind the other.
func _flows(r: Dictionary, from: Vector3, hand: Vector3, left: float, dt: float) -> void:
	r.spat = float(r.spat) + dt
	while float(r.spat) >= 0.040:
		r.spat = float(r.spat) - 0.040
		_flow_at(from, hand, left, float(r.t) - float(r.spat), float(r.spat))


## `t`: s since the rope began, `late`: s this one should have been born ago.
func _flow_at(from: Vector3, hand: Vector3, left: float, t: float, late: float) -> void:
	var f := fx._fields()
	var g := GasField.of(f)
	var d := hand - from
	var mid := from + d * 0.45 + Vector3.UP * (0.22 + 0.16 * d.length())
	var heads: int = ROPE_HEADS[clampi(VfxMaterials.quality, 0, 2)]
	for i in heads:
		var u := t / ROPE_S - float(i) / heads
		if u < 0.0:
			continue                       # it has not left the mouth yet
		u = fposmod(u, 1.0)
		u = u * (0.55 + 0.45 * u)           # faster towards the hands
		var p := from.lerp(mid, u).lerp(mid.lerp(hand, u), u)
		var way := (mid.lerp(hand, u) - from.lerp(mid, u)) * 2.0 / ROPE_S * (0.55 + 0.9 * u)
		var size := lerpf(0.40, 0.17, u) * lerpf(0.70, 1.0, left)
		g.ball(p + f.in_disc(d.normalized()) * 0.05 + way * 0.75 * late, way * 0.75, size * 0.60, size, maxf(0.26 - late, 0.10), 0.12, 0.80, 1.0, 0.6, -1000.0, 0.0, 1.0, 0.9)
		if i % 2 == 0:
			f.spark(VfxFields.EMBER, p, way * 0.9 + f.in_disc(d.normalized()) * 0.5, 0.009 + 0.010 * f.rng.randf(), 0.35, VfxFields.EMBER_TINT, 2.4, 0.6, 0.0, -1000.0, 0.15)


## Dark: by water in one cloud of steam, drawn empty with a last thread of soot.
func _put_out(f: VfxFields, e: Dictionary) -> void:
	var at: Vector3 = e.get("at", Vector3.ZERO)
	var out := _into_court(at)
	var fire := Hearth.get_fire(world, int(e.get("fire", -1)))
	var g := GasField.of(f)
	if float(fire.get("heat", 0.0)) <= 0.0:
		# one cloud: it wells out of the mouth, climbs its brick and is gone in two seconds
		g.wisp(GasField.STEAM, at + out * 0.85 + Vector3(0, 0.0, 0), out * 0.6 + Vector3(0, 0.40, 0), 0.85, 1.90, 1.9, 0.85, 0.05, 0.95, false, -1000.0, 0.0, 1.4, 0.35, 0.95)
		g.wisp(GasField.STEAM, at + out * 0.70 + Vector3(0, 0.15, 0), out * 0.4 + Vector3(0, 0.75, 0), 0.60, 1.55, 2.4, 0.62, 0.05, 0.95, false, -1000.0, 0.10, 1.2, 0.45, 0.85)
		g.wisp(GasField.STEAM, at + out * 1.0 + Vector3(0, 0.1, 0), out * 0.5 + Vector3(0, 0.5, 0), 0.55, 1.45, 2.1, 0.48, 0.05, 0.95, false, -1000.0, 0.22, 1.2, 0.40, 0.8)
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
		var pd := Gale.puddle(world, a, dir)
		if pd != null and dt > 0.0 and fx._fields().rng.randf() < dt * 14.0 * k:
			var f := fx._fields()
			var o := f.in_disc(Vector3.UP) * pd.radius * sqrt(f.rng.randf()) * 0.8
			f.drop(VfxFields.WATER, pd.pos + o + Vector3(0, 0.02, 0), dir * 0.6 + Vector3(0, 1.2 + 0.9 * f.rng.randf(), 0), 0.012 + 0.012 * f.rng.randf(), 0.6, VfxFields.SPRAY_TINT, 0.85, pd.pos.y)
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


# ---------------------------------------------------------------- wading

func _wading_on(dt: float) -> void:
	for a in world.actors:
		var fast := Vector2(a.vel.x, a.vel.z).length()
		if not a.in_water or not a.grounded or fast < 0.7:
			_wade.erase(a.id)
			continue
		_wade[a.id] = float(_wade.get(a.id, WADE_S)) + dt
		if float(_wade[a.id]) >= WADE_S:
			_wade[a.id] = 0.0
			WorldForce.wade(Vector3(a.pos.x, world.arena.pool_level, a.pos.z), lerpf(WADE.x, WADE.y, clampf(fast / 5.0, 0.0, 1.0)))
