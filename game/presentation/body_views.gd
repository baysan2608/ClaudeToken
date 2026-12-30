class_name BodyViews
extends Node3D
## Keeps one pooled view per live MatBody and drives it from the body's state each
## frame. A view is chosen by representation (form) but the logical body never
## changes: a stone that heats, melts, pours and cools keeps its id while its
## view crossfades stone -> molten blob -> lava wave -> crusted ridge.

## Sim ticks of history a flying stream shows behind its body (0.23 s).
const SLAB_SHAPE := Vector3(1.6, 0.45, 1.6)     # of a stone somebody rides
const STREAM_TICKS := 14
const WALLS_LYING := 2                 # broken walls that stay: a third one sends the oldest into the ground
const OTHERS_LYING := 2                # ... and of broken corners and splinters of ice
const HEAVY := 32.0                    # kg: a stone from here on loses a corner on a column
const HARD := 7.0                      # m/s

var pool: VfxPool
var world: CombatWorld
## body id -> {kind: String, node: Node3D, prev: Vector3, curr: Vector3, trail: PackedVector3Array,
## slot: MatterTrails.Slot}, plus the ridge path/state last built (sig, st: "wave"), the radius the view was sized
## for (r) and the puddle's fitted state (fit, liq).
var _views := {}
var _tmp_w := PackedFloat32Array()
var _tmp_p := PackedVector3Array()
## Broken things that lie about (WallDebris), oldest first, and the blow each wall took last: wall id -> [where, velocity].
var _debris: Array[WallDebris] = []
var _blows := {}
var _broken := {}                      # walls that broke in this step: the stones they leave are to be found
var _place: NearLight = null           # fires and lamps of this court, for what lies about in it
var _turn := 0
const LIGHT_EVERY := 10                # pictures between two questions to it, item by item in turn
const LIGHT_EASE := 0.35               # s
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
	_blows.clear()
	_broken.clear()


## The events of a step, before anything is drawn from it: what broke leaves its pieces lying. The world's own two stones of a wall are bodies
## and come by themselves.
func observe(evs: Array[Dictionary]) -> void:
	for e in evs:
		match String(e.type):
			"block":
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
				if float(e.mass) >= HEAVY and float(e.speed) >= HARD and absf(n.y) < 0.5 and n != Vector3.ZERO and b != null and b.is_stone() and b.liquid <= 0.0:
					var d := _new_debris("rock", OTHERS_LYING)
					if d != null:
						d.take_rock(e.at, b.radius, n + 0.5 * (e.dir as Vector3).bounce(n), b.id * 7919 + 13)
			"shatter":
				var b := world.get_body(int(e.body))
				var d := _new_debris("ice", OTHERS_LYING) if b != null else null
				if d != null:
					d.take_ice(b.pos + Vector3.UP * 0.05, clampf(b.radius * 2.0, 0.16, 0.36), b.vel, b.id)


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


func push_state() -> void:
	## Once per sim tick: record positions for interpolation, create/remove views.
	var alive := {}
	for b in world.bodies:
		if not b.alive or b.form == Sim.Form.POOL:
			continue
		alive[b.id] = true
		var kind := _kind_for(b)
		var v: Dictionary = _views.get(b.id, {})
		if v.is_empty() or v.kind != kind:
			var keep_prev: Vector3 = v.get("curr", b.pos)
			if not v.is_empty():
				_release(b.id)
			v = _make(b, kind)
			v.prev = keep_prev
			v.curr = b.pos
			_views[b.id] = v
		v.prev = v.curr
		v.curr = b.pos
		if kind == "ribbon":
			var tr: PackedVector3Array = v.trail
			tr.append(b.pos)
			if tr.size() > STREAM_TICKS:
				tr.remove_at(0)
			v.trail = tr
	_broken.clear()
	for id in _views.keys():
		if not alive.has(id):
			_release(id)
			_views.erase(id)
			_blows.erase(id)
	for i in range(_debris.size() - 1, -1, -1):
		if not _debris[i].tick(world):
			pool.release(_debris[i])
			_debris.remove_at(i)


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
				sv.track(p, b.vel, b.on_ground, b.controller >= 0, dt, _heat_hands(b), threat, _floor_at(p) if b.form != Sim.Form.BLOB else INF)
				_flatten(b, sv, p, v, dt)
				if _place != null:
					_shine(sv.glow, p, id, dt, sv.light)
				MatterTrails.stone(v.slot, b, p, _floor_at(p), heat, threat > 0.0, dt, pool.fields, world.arena != null and world.arena.surface_at(p.x, p.z, _floor_at(p)) == "water")
			"wave":
				_update_wave(b, n, p, v)
			"wall":
				n.global_position = b.pos
				n.rotation.y = b.wall_yaw
				n.call("set_rise", b.wall_rise)
				n.call("set_damage", b.wall_damage)
			"blob":
				n.global_position = p
				# Drawn water grows from a first sip to 12 kg (and a shield shrinks as it boils off).
				if b.radius != float(v.get("r", 0.0)):
					v.r = b.radius
					n.call("setup", b.radius)
				n.call("set_state", 1.0 - b.liquid)
				n.call("set_motion", b.vel, dt)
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
				iv.track(p, b.vel, b.on_ground, b.controller >= 0, who.forward() if who != null else Vector3.FORWARD, dt)
				MatterTrails.ice(v.slot, b, p, _floor_at(p), dt, pool.fields)
			"ribbon":
				var tr: PackedVector3Array = v.trail
				var cnt := tr.size()
				_tmp_p.resize(cnt + 1)
				_tmp_w.resize(cnt + 1)
				for k in cnt + 1:
					var u := float(k) / maxf(1.0, cnt)
					# the tail lags, sags and thins out; the head is a heavy lump of water
					_tmp_p[k] = (tr[k] if k < cnt else p) - Vector3(0.0, 0.16 * (1.0 - u) * (1.0 - u), 0.0)
					_tmp_w[k] = b.radius * lerpf(0.34, 1.10, pow(u, 1.25))
				var wr := n as WaterRibbonView
				wr.set_points(_tmp_p, _tmp_w)
				wr.set_motion(b.vel, _floor_at(p))
			"puddle":
				var fit := Vector4(b.pos.x, b.pos.y, b.pos.z, b.radius)
				if fit != v.get("fit", Vector4.INF):
					v.fit = fit
					_fit_puddle(b, n, v)
				if b.liquid != float(v.get("liq", -1.0)):
					v.liq = b.liquid
					n.call("set_state", 1.0 - b.liquid)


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
				return "ribbon" if b.controller < 0 else "blob"
			_:
				if b.phase == Sim.Phase.FROZEN:
					return "ice"
				return "shield" if b.controller >= 0 and b.last_verb == "shield" else "blob"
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
	sv.scale = Vector3.ONE.lerp(SLAB_SHAPE, k)
	sv.position = sv.position.lerp(Vector3(p.x, _floor_at(p) + b.radius * SLAB_SHAPE.y + 0.01, p.z), k)


func _make(b: MatBody, kind: String) -> Dictionary:
	var v := {"kind": kind, "node": null, "prev": b.pos, "curr": b.pos, "trail": PackedVector3Array(), "slot": MatterTrails.Slot.new()}
	var n: Node3D = null
	match kind:
		"stone":
			n = acquire("stone")
			if n:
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
		"blob":
			n = acquire("water_blob")
			if n:
				n.call("setup", b.radius)
				v.r = b.radius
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
		"ribbon":
			n = acquire("water_ribbon")
		"puddle":
			n = acquire("scorch_decal")
			if n and n.has_method("place"):
				n.call("place", b.pos, b.radius, "wet", 9999.0)
				v.r = b.radius
			if n:
				v.fit = Vector4(b.pos.x, b.pos.y, b.pos.z, b.radius)
				_fit_puddle(b, n, v)
	if n != null:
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
	if v.get("flat", 0.0) > 0.0:
		(v.node as Node3D).scale = Vector3.ONE
	pool.release(v.node)
	v.node = null


## Puddles grow as water merges in (melted ice, landed streams) and shrink as they are drawn or boiled: keep the
## water film on the live radius and position. The placed film is scaled rather than re-placed (re-placing restarts
## its spreading). Runs only when the puddle changes.
func _fit_puddle(b: MatBody, n: Node3D, v: Dictionary) -> void:
	var k := maxf(b.radius, 0.05) / maxf(float(v.get("r", b.radius)), 0.05)
	n.scale = Vector3(k, 1.0, k)
	# Pooled nodes live under the pool (a plain Node): their local transform is their world one.
	n.position = b.pos + Vector3(0.0, ScorchDecal.LIFT, 0.0)
	(n as ScorchDecal).set_shore(_shore(b.pos, b.radius))


## The part of the floor a puddle may cover, as (min x, min z, max x, max z): it ends at the edge of the ledge it lies on, at the foot of
## anything that stands on that floor, and at the rim of the pool.
func _shore(at: Vector3, r: float) -> Vector4:
	var s := Vector4(at.x - r, at.z - r, at.x + r, at.z + r)
	var a := world.arena
	if a == null:
		return s
	var on := false
	for box: Dictionary in a.solids:
		var mn: Vector3 = box.min
		var mx: Vector3 = box.max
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
		n.global_position = Vector3.ZERO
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
