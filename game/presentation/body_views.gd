class_name BodyViews
extends Node3D
## Keeps one pooled view per live MatBody and drives it from the body's state each
## frame. A view is chosen by representation (form) but the logical body never
## changes: a stone that heats, melts, pours and cools keeps its id while its
## view crossfades stone -> molten blob -> lava wave -> crusted ridge.

const WATER_LEFT := 2                  # bodies of water that are over in the simulation and still fall
const SLAB_SHAPE := Vector3(1.6, 0.45, 1.6)     # of a stone somebody rides
const WALLS_LYING := 2                 # broken walls that stay: a third one sends the oldest into the ground
const OTHERS_LYING := 2                # ... and of broken corners and splinters of ice
const HEAVY := 32.0                    # kg: a stone from here on loses a corner on a column
const HARD := 7.0                      # m/s
const SLIP_FROM := 0.12                # m in one step beside its own way: from here on a thing was put elsewhere, see _slip
const SLIP_MOST := 3.0                 # m; further off it is a new round
const SLIP_FALLS := 0.15               # m it has to come down: it falls
const SLIP_UP := 1.5                   # m/s with which it comes off what it struck
const SLIP_CALLED := 4.0               # times as fast there once somebody takes it

var pool: VfxPool
var world: CombatWorld
## body id -> {kind: String, node: Node3D, prev: Vector3, curr: Vector3, slot: MatterTrails.Slot}, plus the ridge path/state last built (sig, st: "wave"), the radius the view was sized
## for (r) and the puddle's fitted state (fit, liq).
var _views := {}
var _tmp_w := PackedFloat32Array()
var _tmp_p := PackedVector3Array()
## Broken things that lie about (WallDebris), oldest first, and the blow each wall took last: wall id -> [where, velocity].
var _debris: Array[WallDebris] = []
var _blows := {}
var _loose: Array[WaterBody] = []      # water that has no body in the simulation (any more): bursts, lashes; oldest first
var _gathers: Array[Dictionary] = []      # ridges that are being lifted: node, the body's id, t s
var _spent := {}                       # bodies the simulation has just done with: why
const SPENT: Array[String] = ["lifetime", "cap", "remnant_cap"]
var _leaves: Array[Dictionary] = []       # their views, on their way into the floor
const GOES_S := 1.1                    # s that takes
var _ruins: RuinField = null
var _broken := {}                      # walls that broke in this step: the stones they leave are to be found
var _place: NearLight = null           # fires and lamps of this court, for what lies about in it
var _turn := 0
const LIGHT_EVERY := 10                # pictures between two questions to it, item by item in turn
const LIGHT_EASE := 0.35               # s
var answers: CourtAnswers = null       # FxDirector's: how a wall that can be sent stands, and what makes a loose stone tremble
var _relight := 0        # frames until newly added meshes get their diffuse mode set (0 = nothing to do)


func _init() -> void:
	pool = VfxPool.new()
	pool.name = "VfxPool"


func _ready() -> void:
	add_child(pool)
	pool.host = get_parent()
	get_tree().node_added.connect(_on_node_added)
	if get_parent().has_signal(&"stepped"):
		get_parent().connect(&"stepped", observe)


## Fighters, outfits and arena parts are built by other scripts with the engine's default diffuse model, which drops the sun when an
## effect light appears or goes. Whenever such a mesh enters the tree the materials are set right two frames later (after its owner is done).
func _on_node_added(n: Node) -> void:
	if n is GeometryInstance3D and _relight == 0 and not pool.is_ancestor_of(n):
		_relight = 2


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func bind(w: CombatWorld) -> void:
	clear()
	world = w
	_relight = 2
	_sync_quality()
	pool.clear_fields()
	pool.fields.map = w.arena if w != null else null


func clear() -> void:
	for id in _views.keys():
		_release(id)
	_views.clear()
	for d in _debris:
		pool.release(d)
	_debris.clear()
	for w in _loose:
		pool.release(w)
	_loose.clear()
	for g in _gathers + _leaves:
		(g.node as Node3D).scale = Vector3.ONE
		pool.release(g.node)
	_gathers.clear()
	_leaves.clear()
	_spent.clear()
	_blows.clear()
	_broken.clear()
	if _ruins != null and is_instance_valid(_ruins):
		_ruins.renew()


## The events of a step, before anything is drawn from it: what broke leaves its pieces lying. The world's own two stones of a wall are bodies
## and come by themselves.
func observe(evs: Array[Dictionary]) -> void:
	for e in evs:
		match String(e.type):
			"cover_hit", "cover_break":
				if ruins() != null:
					_ruins.told(e)
			"hit":
				_water_met(e)
			"perfect_deflect", "deflect":
				var wb := view_of(int(e.get("body", -1))) as WaterBody
				var by := world.get_actor(int(e.get("actor", -1)))
				if wb != null and by != null:
					wb.turned(by.pos + by.forward() * 0.45, by.forward())
			"draw_water":
				var wb := view_of(int(e.body)) as WaterBody
				if wb != null:
					wb.draws(e.at)
			"block":
				_water_met(e)
				if e.has("wall"):
					var b := world.get_body(int(e.get("body", -1)))
					if b != null:                      # (it has already been thrown back, at 0.12 of its speed)
						_blows[int(e.wall)] = [b.pos, Vector3(-b.vel.x, 0.0, -b.vel.z) / 0.12]
			"wall_crumble":
				var wall := view_of(int(e.body)) as EarthWallView
				if wall != null:
					var blow: Array = _blows.get(int(e.body), [wall.global_position + Vector3.UP * 0.8, Vector3.ZERO])
					var d := _new_debris("wall", WALLS_LYING)
					if d != null:
						d.take_wall(wall, blow[0], blow[1])
				_blows.erase(int(e.body))
				_broken[int(e.body)] = true
			"impact":
				var n: Vector3 = e.normal
				var b := world.get_body(int(e.body))
				var wb := view_of(int(e.body)) as WaterBody
				if wb != null:
					wb.strike(e.at, n if n != Vector3.ZERO else -(e.dir as Vector3))
				if float(e.mass) >= HEAVY and float(e.speed) >= HARD and absf(n.y) < 0.5 and n != Vector3.ZERO and b != null and b.is_stone() and b.liquid <= 0.0:
					var d := _new_debris("rock", OTHERS_LYING)
					if d != null:
						d.take_rock(e.at, b.radius, n + 0.5 * (e.dir as Vector3).bounce(n), b.id * 7919 + 13)
			"despawn":
				_spent[int(e.body)] = String(e.reason)
			"shatter":
				var b := world.get_body(int(e.body))
				var d := _new_debris("ice", OTHERS_LYING) if b != null else null
				if d != null:
					d.take_ice(b.pos + Vector3.UP * 0.05, clampf(b.radius * 2.0, 0.16, 0.36), b.vel, b.id)


## Flying water that a fighter took (`hit`: it goes round them) or a guard stopped (it stays before the guard). The event does not name the body:
## it is the one that has just stopped being an attack beside them.
func _water_met(e: Dictionary) -> void:
	var on := world.get_actor(int(e.get("actor", -1)))
	var wall := world.get_body(int(e.get("wall", -1)))
	for id: int in _views:
		var wb := _views[id].node as WaterBody
		if wb == null or wb.state != WaterBody.S.FLY:
			continue
		var b := world.get_body(id)
		if b != null and b.is_projectile():
			continue
		var at: Vector3 = _views[id].curr
		if wall != null:
			if int(e.get("body", -1)) == id:
				var n := Vector3(sin(wall.wall_yaw), 0.0, cos(wall.wall_yaw))
				n *= signf(n.dot(at - wall.pos))
				wb.strike(wall.pos + n * wall.wall_half.z, n)
		elif on != null and String(e.get("kind", "")) == "water" and Vector2(at.x - on.pos.x, at.z - on.pos.z).length() < 1.4:
			if String(e.type) == "block":
				wb.strike(on.pos + on.forward() * 0.45, on.forward())
			else:
				wb.strike(at, Vector3(at.x - on.pos.x, 0.0, at.z - on.pos.z).normalized(), on)


## A body of water of its own: `water()` for a lash, or for a body of the simulation (_make). Two that live and WATER_LEFT that fall, no more.
func water() -> WaterBody:
	if _loose.size() > WATER_LEFT:
		pool.release(_loose.pop_front())
	var w := acquire("water_body") as WaterBody
	if w != null:
		w.arena = world.arena if world != null else null
	return w


## This water is over in the simulation, or never was in it: it is looked after until the last of it lies on the floor.
func leave(w: WaterBody) -> void:
	if not _loose.has(w):
		_loose.append(w)


func _new_debris(kind: String, stay: int) -> WallDebris:
	var same: Array[WallDebris] = []
	for d in _debris:
		if (d.kind == "wall") == (kind == "wall") and not d.is_sinking():
			same.append(d)
	if same.size() >= stay:
		same[0].sink()
	var out := pool.get_fx("debris") as WallDebris       # at the cap the oldest one is taken
	_debris.erase(out)
	if out != null:
		_debris.append(out)
	return out


## The cover of this court once it is hurt (RuinField), or null.
func ruins() -> RuinField:
	var place: Variant = get_parent().get("arena_view") if get_parent() != null else null
	var now: RuinField = (place as ArenaView).ruins if place is ArenaView else null
	if now != _ruins:
		_ruins = now
		if now != null:
			now.fields = pool.fields
	return _ruins


func push_state() -> void:
	## Once per sim tick: record positions for interpolation, create/remove views.
	if ruins() != null:
		_ruins.follow(world)
	var alive := {}
	for b in world.bodies:
		if not b.alive or b.form == Sim.Form.POOL:
			continue
		alive[b.id] = true
		var kind := _kind_for(b)
		var v: Dictionary = _views.get(b.id, {})
		if v.is_empty() or v.kind != kind:
			var was := v.get("node") as WaterBody
			if was != null and (kind == "shield" or kind == "ice"):
				was.pour_to(b.pos)
			var way := was.way() if was != null else Vector3.INF
			var keep_prev: Vector3 = v.get("curr", b.pos)
			var melt := v.get("node") as StoneView if kind == "wave" and b.form == Sim.Form.WAVE else null
			var hung := melt.position if melt != null else keep_prev
			var big := float(v.get("r", b.radius))
			if kind == "stone" and v.get("node") is LavaWaveView:
				_gathers.append({"node": v.node, "id": b.id, "t": 0.0})
				v.node = null
			if not v.is_empty():
				_release(b.id)
			var fresh := v.is_empty() and world.tick - b.born_tick < 3
			v = _make(b, kind)
			if kind == "puddle" and way != Vector3.INF and v.node != null:
				(v.node as ScorchDecal).spread(way)
			if melt != null and v.node is LavaWaveView:
				(v.node as LavaWaveView).pour_from(hung, big)
			v.prev = keep_prev
			v.curr = b.pos
			_views[b.id] = v
			if fresh and (kind == "ice" or kind == "stone"):
				_out_of(b, v)
		v.prev = v.curr
		v.curr = b.pos
		if kind == "ice" or kind == "stone":
			_slip(v, b)
		if kind == "water" and v.node != null:
			var by := world.get_actor(b.controller)
			if by != null:
				(v.node as WaterBody).foot = by.pos
			(v.node as WaterBody).tick(b.pos, b.vel, b.mass, by != null, by.forward() if by != null else Vector3.FORWARD)
	_broken.clear()
	for id in _views.keys():
		if not alive.has(id):
			_goes(_views[id], _spent.get(id, ""))
			_release(id)
			_views.erase(id)
			_blows.erase(id)
	_spent.clear()
	for i in range(_loose.size() - 1, -1, -1):
		if not _loose[i].run():
			pool.release(_loose[i])
			_loose.remove_at(i)
	for i in range(_debris.size() - 1, -1, -1):
		if not _debris[i].tick(world):
			pool.release(_debris[i])
			_debris.remove_at(i)


## The simulation puts a thing elsewhere within one step now and then: a shard that broke on somebody lies on the floor, a stone that lay where a wall
## comes up lies beside it. For the eye it gets there: it falls as far as it has to, or is shouldered aside.
func _slip(v: Dictionary, b: MatBody) -> void:
	var by: float = b.pos.distance_to(v.get("at", b.pos))
	var own: float = maxf(b.vel.length(), float(v.get("vel", 0.0))) * Sim.DT * 1.5
	v.at = b.pos
	v.vel = b.vel.length()
	if by > own + SLIP_FROM and by < SLIP_MOST and b.controller < 0:
		_slips(v, v.prev)
	if not v.has("slip"):
		return
	if world.tick != int(v.slip_at):
		v.slip_at = world.tick
		v.slip_u += Sim.DT / float(v.slip_s) * (SLIP_CALLED if b.controller >= 0 or b.attack_id != 0 else 1.0)
	var u: float = v.slip_u
	var off: Vector3 = v.slip
	if u >= 1.0:
		v.erase("slip")
		if off.y > SLIP_FALLS and v.kind == "ice" and b.on_ground and answers != null:
			answers.ice_lands(b.pos)
		return
	if off.y > SLIP_FALLS:
		var s: float = v.slip_s
		v.curr += Vector3(off.x, 0.0, off.z) * (1.0 - u) + Vector3.UP * (off.y + s * u * (SLIP_UP - 0.5 * Sim.GRAVITY * s * u))
	else:
		v.curr += off * (1.0 - u) * (1.0 - u) + Vector3.UP * (off.length() * 0.6 * u * (1.0 - u))


## It is still seen at `from` and has to get to where it is.
func _slips(v: Dictionary, from: Vector3) -> void:
	var off: Vector3 = from - (v.curr as Vector3)
	v.slip = off
	v.slip_u = 0.0
	v.slip_at = world.tick - 1
	v.slip_s = (SLIP_UP + sqrt(SLIP_UP * SLIP_UP + 2.0 * Sim.GRAVITY * off.y)) / Sim.GRAVITY if off.y > SLIP_FALLS else clampf(off.length() * 0.3, 0.08, 0.25)


## What broke off another comes out of that one, wherever it lies.
func _out_of(b: MatBody, v: Dictionary) -> void:
	var from: Dictionary = _views.get(b.parent_id, {})
	if from.is_empty() or from.kind != v.kind or b.controller >= 0 or (from.curr as Vector3).distance_to(b.pos) > SLIP_MOST:
		return
	var seen: Vector3 = from.prev if from.has("slip") else from.curr
	v.at = b.pos
	_slips(v, seen)
	v.curr = seen


func render(alpha: float) -> void:
	if _relight > 0:
		_relight -= 1
		if _relight == 0:
			VfxMaterials.steady_sunlight(get_parent())
	_sync_quality()
	# The world may be stepped slower than real time (slow-motion assist, pause): get_process_delta_time is scaled too.
	var dt := minf(get_process_delta_time(), 0.1) if is_inside_tree() else 1.0 / 60.0
	_turn += 1
	var arena_view: Variant = get_parent().get("arena_view") if get_parent() != null else null
	if arena_view is ArenaView and (arena_view as ArenaView).arena != null:
		if _place == null or not _place.still_of(arena_view):
			_place = NearLight.of(arena_view)
	else:
		_place = null
	for d in _debris:
		d.show_at(alpha)
		if _place != null:
			_shine(d.glow, d.global_position + Vector3.UP * 0.3, d.get_instance_id(), dt, d.light)
	for w in _loose:
		w.show_at(alpha)
	for id in _views:
		var b := world.get_body(id)
		if b == null:
			continue
		var v: Dictionary = _views[id]
		var p: Vector3 = (v.prev as Vector3).lerp(v.curr, alpha)
		var kind := String(v.kind)
		if kind == "steam":
			MatterTrails.steam(v.slot, b, p, _floor_at(p), dt, pool.fields)
			continue
		var n: Node3D = v.node
		if n == null:
			continue
		match kind:
			"stone":
				var sv := n as StoneView
				var heat := Thermal.heat01(b)
				if b.radius != float(v.get("r", 0.0)):
					v.r = b.radius
					sv.set_radius(b.radius)
				sv.set_thermal(heat, b.liquid)
				sv.set_crust(_crust(b))
				var threat := _threat(b)
				var floor_y := _floor_at(p)
				var slips: bool = v.has("slip")
				sv.track(p, b.vel if not slips else ((v.curr as Vector3) - v.prev) / Sim.DT, b.on_ground and (not slips or p.y < b.pos.y + 0.03), b.controller >= 0, dt, _heat_hands(b), threat, floor_y if b.form != Sim.Form.BLOB else INF)
				_flatten(b, sv, p, v, dt)
				if answers != null:
					var hop := 0.010 * WorldForce.hop_at(p) if WorldForce.ground.count() > 0 and b.on_ground and b.controller < 0 else 0.0
					sv.stir(answers.stir_of(id) + Vector3(0, hop, 0))
				if _place != null:
					_shine(sv.glow, p, id, dt, sv.light)
				MatterTrails.stone(v.slot, b, p, floor_y, heat, threat > 0.0, dt, pool.fields, world.arena != null and world.arena.surface_at(p.x, p.z, floor_y) == "water")
			"wave":
				_update_wave(b, n, p, v)
			"wall":
				n.global_position = b.pos
				n.basis = Basis(Vector3.UP, b.wall_yaw)
				(n as EarthWallView).wet = world.arena != null and world.arena.in_pool(b.pos.x, b.pos.z)
				if answers != null:
					answers.pose_wall(b, n, p)
				n.call("set_rise", b.wall_rise)
				n.call("set_damage", b.wall_damage)
			"water":
				(n as WaterBody).set_frozen(1.0 - b.liquid)
				(n as WaterBody).show_at(alpha)
			"shield":
				n.global_position = p
				if b.radius != float(v.get("r", 0.0)):
					v.r = b.radius
					n.call("setup", b.radius)
				var holder := world.get_actor(b.controller)
				if holder != null:
					n.call("face", holder.forward())
			"ice":
				var iv := n as IceView
				if b.radius != float(v.get("r", 0.0)):
					v.r = b.radius
					iv.setup(b.radius, b.form == Sim.Form.SHARD, id)
				iv.set_melt(b.liquid)
				var who := world.get_actor(b.controller)
				iv.track(p, b.vel, b.on_ground and p.y < b.pos.y + 0.03, b.controller >= 0, who.forward() if who != null else Vector3.FORWARD, dt)
				MatterTrails.ice(v.slot, b, p, _floor_at(p), dt, pool.fields)
			"puddle":
				# what runs into it or is drawn out of it widens and shrinks it, it does not jump
				var fit := Vector4(b.pos.x, b.pos.y, b.pos.z, b.radius)
				if fit != v.fit:
					v.fit = (v.fit as Vector4).lerp(fit, 1.0 - exp(-dt * 9.0))
					if fit.distance_squared_to(v.fit) < 1e-4:
						v.fit = fit
					_fit_puddle(n, v)
				var liquid := 1.0 if _under_ice(id) else b.liquid
				if liquid != float(v.get("liq", -1.0)):
					v.liq = liquid
					n.call("set_state", 1.0 - liquid)
	_gather(alpha, dt)
	_go_down(dt)
	if _ruins != null and is_instance_valid(_ruins):
		_ruins.show_at(alpha)                      # last: the stones that are parts of it have said where they are


## A ridge of set lava that somebody lifts draws itself together into the stone they hold; that one comes out of the middle of it.
func _gather(alpha: float, dt: float) -> void:
	for i in range(_gathers.size() - 1, -1, -1):
		var g: Dictionary = _gathers[i]
		g.t += dt
		var k := minf(float(g.t) / LavaWaveView.GATHERS, 1.0)
		var v: Dictionary = _views.get(g.id, {})
		var sv := v.get("node") as StoneView
		if sv != null and k < 1.0:
			sv.scale = Vector3.ONE * lerpf(0.2, 0.97, k * k)
			(g.node as LavaWaveView).gather((v.prev as Vector3).lerp(v.curr, alpha), float(v.get("r", 0.3)), k)
			continue
		if sv != null:
			sv.scale = Vector3.ONE
		pool.release(g.node)
		_gathers.remove_at(i)


## What the simulation clears away because it has lain there long enough is not gone from one picture to the next: the floor takes stone back, ice melts,
## a puddle dries.
func _goes(v: Dictionary, why: String) -> void:
	var n: Node3D = v.node
	if n is ScorchDecal:
		(n as ScorchDecal).dry(0.9 if why in SPENT or why == "evaporated" else 0.4)
		v.node = null
		return
	if not why in SPENT or not (n is StoneView or n is LavaWaveView or n is IceView):
		return
	var at: Vector3 = v.curr
	var l := {"node": n, "at": at, "r": float(v.get("r", 0.3)), "t": 0.0, "floor": _floor_at(at), "dust": 0.0}
	_leaves.append(l)
	v.node = null
	if n is IceView:
		pool.fields.mark("wet", Vector3(at.x, l.floor, at.z), float(l.r) * 1.4, 9.0, Vector3.UP, Color.WHITE, 0.8)


func _go_down(dt: float) -> void:
	for i in range(_leaves.size() - 1, -1, -1):
		var l: Dictionary = _leaves[i]
		l.t += dt
		var k := minf(float(l.t) / GOES_S, 1.0)
		var n: Node3D = l.node
		if k >= 1.0:
			if n is IceView:
				n.scale = Vector3.ONE
			pool.release(n)
			_leaves.remove_at(i)
			continue
		if n is StoneView:
			(n as StoneView).go_down(k, l.floor)
		elif n is LavaWaveView:
			(n as LavaWaveView).go_down(k)
		else:
			n.scale = Vector3.ONE * (1.0 - smoothstep(0.0, 1.0, k))
			continue
		l.dust += dt * 22.0 * (1.0 - k)
		var f := pool.fields
		while float(l.dust) >= 1.0:
			l.dust -= 1.0
			var o := f.in_disc(Vector3.UP).normalized()
			var p := Vector3(l.at.x, l.floor, l.at.z) + o * float(l.r) * f.rng.randf_range(0.8, 1.1)
			if f.ground_at(p) != VfxFields.Ground.WATER:
				f.puff(VfxFields.DUST, p + Vector3(0, 0.03, 0), o * 0.5 + Vector3(0, 0.3, 0), 0.05, 0.20, 0.7, VfxFields.DUST_TINT, 0.28, 2.4, -0.05, l.floor)


## Whether the ice one can walk on lies over this puddle: then IceFloorFX draws the ice, and the film under it stays what it was.
func _under_ice(id: int) -> bool:
	if world.arena != null:
		for s in world.arena.sheets:
			if int(s.get("body", -1)) == id:
				return true
	return false


## One colour and one direction of the flames near a thing (NearLight), asked for in turn, eased, and told only when it can be seen.
func _shine(g: NearGlow, at: Vector3, who: int, dt: float, tell: Callable) -> void:
	if (_turn + who) % LIGHT_EVERY == 0 or g.fresh:
		_place.at(at)
		g.color_to = _place.color
		g.dir_to = _place.dir
		if g.fresh:
			g.color = g.color_to
			g.dir = g.dir_to
			g.fresh = false
			tell.call(g.color, g.dir)
			return
	elif g.color == g.color_to:
		return
	var k := 1.0 - exp(-dt / LIGHT_EASE)
	g.color = g.color.lerp(g.color_to, k)
	g.dir = g.dir.lerp(g.dir_to, k)
	if g.color.distance_squared_to(g.color_to) < 1e-6 and g.dir.distance_squared_to(g.dir_to) < 1e-4:
		g.color = g.color_to
		g.dir = g.dir_to
	if g.color.distance_squared_to(g.told) > 4e-6 or g.color == g.color_to:
		g.told = g.color
		tell.call(g.color, g.dir)


## Game.quality can step down mid-session; density follows at once, caps at the next load.
func _sync_quality() -> void:
	var g := get_parent()
	if g != null:
		var q: Variant = g.get("quality")
		if q is int:
			VfxMaterials.quality = clampi(q, 0, 2)


func _floor_at(p: Vector3) -> float:
	if world.arena == null:
		return 0.0
	return world.arena.ground_height(p.x, p.z, p.y + 0.2)


## How much of a danger to the player a stone is, 0..1: 1 thrown by the other side, about half while the rival only holds it, swelling to 1
## through the wind-up of the throw.
func _threat(b: MatBody) -> float:
	if b.is_projectile():
		var o := world.get_actor(b.attack_owner)
		return 1.0 if o != null and o.team != 0 else 0.0
	var by := world.get_actor(b.controller) if b.controller >= 0 else null
	if by == null or by.team == 0:
		return 0.0
	var act := by.action
	if act == null or act.id != "earth_attack":
		return 0.5
	match act.phase:
		ActionInst.P.STARTUP:
			return lerpf(0.5, 1.0, clampf(act.t / maxf(float(act.def.startup), 0.01), 0.0, 1.0))
		ActionInst.P.CHARGE, ActionInst.P.ACTIVE:
			return 1.0
	return 0.5


## Where heat enters or leaves the body right now (the hands of whoever heats or draws it), or INF.
func _heat_hands(b: MatBody) -> Vector3:
	if world.tick - b.last_tick > 6 or not (b.last_verb == "heat" or b.last_verb == "draw"):
		return Vector3.INF
	var a := world.get_actor(b.last_actor)
	return a.hand_point() if a != null else Vector3.INF


func _crust(b: MatBody) -> float:
	if not b.is_stone():
		return 0.0
	if b.liquid > 0.0:
		return clampf(1.0 - b.liquid, 0.0, 1.0) * 0.8
	return 1.0 if b.temp > 200.0 else 0.0


func _kind_for(b: MatBody) -> String:
	if b.is_stone():
		match b.form:
			Sim.Form.WALL:
				return "wall"
			Sim.Form.WAVE:
				return "wave"
			_:
				if _ruins != null and _ruins.keeps(b.id):
					return "ruin"                      # a part of the cover it came out of, drawn there
				# A settled/cooled wave keeps its ridge shape until someone lifts it.
				if b.wave_path.size() >= 2 and b.controller < 0:
					return "wave"
				return "stone"
	if b.is_water():
		match b.form:
			Sim.Form.PUDDLE:
				return "puddle"
			Sim.Form.SHARD:
				return "ice"
			Sim.Form.STREAM:
				return "water"
			_:
				if b.phase == Sim.Phase.FROZEN:
					return "ice"
				return "shield" if b.controller >= 0 and b.last_verb == "shield" else "water"
	return "steam" if b.form == Sim.Form.CLOUD else "none"


## The stone somebody rides is a slab: wide, flat, close over the floor, still under his feet.
func _flatten(b: MatBody, sv: StoneView, p: Vector3, v: Dictionary, dt: float) -> void:
	var a := world.get_actor(b.controller) if b.controller >= 0 else null
	var under := a != null and a.action != null and a.action.phase == ActionInst.P.CHANNEL and int(a.action.data.get("slab", -1)) == b.id
	var was := float(v.get("flat", 0.0))
	if not under and was == 0.0:
		return
	var k := move_toward(was, 1.0 if under else 0.0, dt / 0.08)
	v.flat = k
	if sv is RuinStone:
		(sv as RuinStone).flat()
	sv.scale = Vector3.ONE.lerp(SLAB_SHAPE, k)
	sv.position = sv.position.lerp(Vector3(p.x, _floor_at(p) + b.radius * SLAB_SHAPE.y + 0.01, p.z), k)


func _make(b: MatBody, kind: String) -> Dictionary:
	var v := {"kind": kind, "node": null, "prev": b.pos, "curr": b.pos, "slot": MatterTrails.Slot.new()}
	var n: Node3D = null
	match kind:
		"stone":
			var look := _ruins.dress(b.id) if _ruins != null else {}
			n = acquire("stone" if look.is_empty() else "ruin_stone")
			if n is RuinStone:
				(n as RuinStone).dress(look, b.id * 7919 + 13, b.radius, b.pos)
				v.r = b.radius
			elif n:
				n.call("setup", b.id * 7919 + 13, b.radius)
				v.r = b.radius
				(n as Node3D).position = b.pos
				if _broken.has(b.parent_id):
					(n as StoneView).set_find(1.0)
		"wave":
			n = acquire("lava_wave")
		"wall":
			n = acquire("earth_wall")
			if n and n.has_method("setup"):
				n.call("setup", b.id, b.wall_half.x * 2.0, b.wall_half.y * 2.0, b.wall_half.z * 2.0)
		"water":
			var wb := water()
			n = wb
			if wb:
				var by := world.get_actor(b.controller)
				var fwd := by.forward() if by != null else Vector3.FORWARD
				# out of the pool or a puddle right here, or out of the waterskin on the hip
				var from := b.pos - Vector3(0.0, 0.2, 0.0)
				if by != null and b.origin.begins_with("waterskin"):
					from = by.pos + Vector3(0.0, 0.95, 0.0) - fwd * 0.12
				if by != null:
					wb.foot = by.pos
				wb.begin(b.mass, b.hold_point if by != null else b.pos, from, fwd, fwd.cross(Vector3.UP))
				if b.origin.begins_with("draw"):
					wb.draws(from)
		"shield":
			n = acquire("water_shield")
			if n:
				n.call("setup", b.radius)
				v.r = b.radius
		"ice":
			n = acquire("ice")
			if n:
				n.call("setup", b.radius, b.form == Sim.Form.SHARD, b.id)
				v.r = b.radius
		"puddle":
			n = acquire("scorch_decal")
			if n and n.has_method("place"):
				n.call("place", b.pos, b.radius, "wet", 9999.0)
				v.r = b.radius
			if n:
				v.fit = Vector4(b.pos.x, b.pos.y, b.pos.z, b.radius)
				_fit_puddle(n, v)
	if n != null and kind != "water":
		n.visible = true
	v.node = n
	return v


## Acquire a pooled node the caller keeps across frames. At its cap VfxPool recycles the oldest
## active node, which would leave two owners driving (and later releasing) one node, so a kept
## kind grows its cap instead: the sim already bounds how many bodies can be alive.
func acquire(key: String) -> Node3D:
	var st: Array = pool.get_stats().get(key, [])
	if st.size() == 3 and int(st[1]) == 0 and int(st[0]) >= int(st[2]):
		pool.set_cap(key, int(st[0]) + 1)
	return pool.get_fx(key) as Node3D


func _release(id: int) -> void:
	var v: Dictionary = _views.get(id, {})
	if v.is_empty() or v.node == null:
		return
	if v.node is StoneView:
		(v.node as Node3D).scale = Vector3.ONE             # (ridden flat, or not yet gathered)
	var wb := v.node as WaterBody
	if wb != null and wb.is_playing():
		wb.let_go()
		leave(wb)                       # (and it takes its next step with the others, in this same tick)
	elif v.node is WaterShieldView:
		(v.node as WaterShieldView).let_go(_floor_at(v.curr))      # goes back to the pool by itself
	else:
		pool.release(v.node)
	v.node = null


## Puddles grow as water merges in (melted ice, landed streams) and shrink as they are drawn or boiled: keep the
## water film on the live radius and position. The placed film is scaled rather than re-placed (re-placing restarts
## its spreading). Runs only when the puddle changes.
func _fit_puddle(n: Node3D, v: Dictionary) -> void:
	var fit: Vector4 = v.fit
	var at := Vector3(fit.x, fit.y, fit.z)
	var k := maxf(fit.w, 0.05) / maxf(float(v.get("r", fit.w)), 0.05)
	n.scale = Vector3(k, 1.0, k)
	# Pooled nodes live under the pool (a plain Node): their local transform is their world one.
	n.position = at + Vector3(0.0, ScorchDecal.LIFT, 0.0)
	(n as ScorchDecal).set_shore(_shore(at, fit.w))


## The part of the floor a puddle may cover, as (min x, min z, max x, max z): it ends at the edge of the ledge it lies on, at the foot of
## anything that stands on that floor, and at the rim of the pool.
func _shore(at: Vector3, r: float) -> Vector4:
	var s := Vector4(at.x - r, at.z - r, at.x + r, at.z + r)
	var a := world.arena
	if a == null:
		return s
	var on := false
	for i in a.solids.size():
		var mn: Vector3 = a.solids[i].min
		var mx: Vector3 = a.solids[i].max
		mx.y = a.top(i)              # (cover that broke is a stump)
		if absf(mx.y - at.y) < 0.05:
			if at.x >= mn.x and at.x <= mx.x and at.z >= mn.z and at.z <= mx.z:
				s = Vector4(maxf(s.x, mn.x), maxf(s.y, mn.z), minf(s.z, mx.x), minf(s.w, mx.z))
				on = true
		elif mx.y > at.y and mn.y < at.y + 0.3:
			s = _cut(s, at, Rect2(mn.x, mn.z, mx.x - mn.x, mx.z - mn.z))
	if not on:
		# along the pool's edge: the nearest stone side that keeps the most
		var pool_rect := Rect2(a.pool_min, a.pool_max - a.pool_min)
		if not a.in_pool(at.x, at.z) and not pool_rect.has_point(Vector2(at.x, at.z)):
			s = _cut(s, at, pool_rect)
	return s


## Shorten the rectangle on the one side where it loses least, so that it no longer reaches into `r`.
static func _cut(s: Vector4, at: Vector3, r: Rect2) -> Vector4:
	if s.x >= r.end.x or s.z <= r.position.x or s.y >= r.end.y or s.w <= r.position.y:
		return s
	var gaps := [at.x - r.end.x, r.position.x - at.x, at.z - r.end.y, r.position.y - at.z]
	match gaps.find(gaps.max()):
		0: s.x = maxf(s.x, r.end.x)
		1: s.z = minf(s.z, r.position.x)
		2: s.y = maxf(s.y, r.end.y)
		3: s.w = minf(s.w, r.position.y)
	return s


func _update_wave(b: MatBody, n: Node3D, p: Vector3, v: Dictionary) -> void:
	# A moving wave's front is interpolated every frame; a settled ridge's path only changes when
	# the sim changes it, so its mesh is rebuilt only then (set_path re-uploads the whole strip).
	var path := b.wave_path
	var sig: Array = []
	if b.form != Sim.Form.WAVE and path.size() >= 2:
		sig = [path.size(), path[0], path[path.size() - 1], b.wave_width]
	if sig.is_empty() or sig != v.get("sig", []):
		v.sig = sig
		var pts := path.duplicate()
		if b.form == Sim.Form.WAVE:
			if pts.is_empty() or pts[pts.size() - 1].distance_to(p) > 0.05:
				pts.append(p)
		if pts.size() < 2:
			pts.insert(0, p - b.wave_dir * 0.4)
		_tmp_w.resize(pts.size())
		for k in pts.size():
			var t := float(k) / maxf(1.0, pts.size() - 1)
			_tmp_w[k] = b.wave_width * lerpf(0.55, 1.0, t)
		n.position = Vector3.ZERO
		n.call("set_path", pts, _tmp_w)
	var crust := clampf(1.0 - b.liquid / 0.85, 0.0, 1.0)
	if b.liquid <= 0.0:
		crust = 1.0
	var heat := Thermal.heat01(b)
	var st := Vector4(b.liquid, crust, b.vel.length(), snappedf(heat, 0.004))
	if st != v.get("st", -Vector4.ONE):
		v.st = st
		(n as LavaWaveView).set_state(b.liquid, crust, st.z, heat)


func view_of(id: int) -> Node3D:
	var v: Dictionary = _views.get(id, {})
	return v.get("node", null)
