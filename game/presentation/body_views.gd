class_name BodyViews
extends Node3D
## Keeps one pooled view per live MatBody and drives it from the body's state each
## frame. A view is chosen by representation (form) but the logical body never
## changes: a stone that heats, melts, pours and cools keeps its id while its
## view crossfades stone -> molten blob -> lava wave -> crusted ridge.

## The Mobile renderer specialises every lit surface's pipeline by how many omni lights touch it (none / one / several). Until a
## variant has compiled, the surface is drawn by a fallback pipeline that leaves the sun out. For plain StandardMaterial3D surfaces
## (fighters, start circles) the "none" variant never took over in our captures: fighters stood in full sun without any sunlight and
## flashed bright whenever a flame lit up near them. So one imperceptible arena-wide light is always on ("none" is never used), and
## after each scenario load a second one touches everything for a few frames to get the "several" variant compiled.
const WARM_LIGHT_FRAMES := 4
## Sim ticks of history a flying stream shows behind its body (0.23 s).
const STREAM_TICKS := 14

var pool: VfxPool
var world: CombatWorld
## body id -> {kind: String, node: Node3D, prev: Vector3, curr: Vector3, trail: PackedVector3Array,
## slot: MatterTrails.Slot}, plus the ridge path/state last built (sig, st: "wave"), the radius the view was sized
## for (r) and the puddle's fitted state (fit, liq).
var _views := {}
var _tmp_w := PackedFloat32Array()
var _tmp_p := PackedVector3Array()
var _keep_lights: Array[OmniLight3D] = []
var _warm := 0


func _init() -> void:
	pool = VfxPool.new()
	pool.name = "VfxPool"


func _ready() -> void:
	add_child(pool)
	_add_keep_lights()


func bind(w: CombatWorld) -> void:
	clear()
	world = w
	_warm = WARM_LIGHT_FRAMES
	_sync_quality()
	pool.clear_fields()


func clear() -> void:
	for id in _views.keys():
		_release(id)
	_views.clear()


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
	for id in _views.keys():
		if not alive.has(id):
			_release(id)
			_views.erase(id)


func render(alpha: float) -> void:
	if _warm > 0 and not _keep_lights.is_empty():
		_warm -= 1
		_keep_lights[1].visible = _warm > 0
	_sync_quality()
	# The world may be stepped slower than real time (slow-motion assist, pause): get_process_delta_time is scaled too.
	var dt := minf(get_process_delta_time(), 0.1) if is_inside_tree() else 1.0 / 60.0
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
				var hostile := _hostile(b)
				sv.track(p, b.vel, b.on_ground, b.controller >= 0, dt, _heat_hands(b), hostile, _floor_at(p) if b.form != Sim.Form.BLOB else INF)
				MatterTrails.stone(v.slot, b, p, _floor_at(p), heat, hostile, dt, pool.fields)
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


## An armed projectile thrown by the other side.
func _hostile(b: MatBody) -> bool:
	if not b.is_projectile():
		return false
	var o := world.get_actor(b.attack_owner)
	return o != null and o.team != 0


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


func _add_keep_lights() -> void:
	for i in 2:
		var l := OmniLight3D.new()
		l.name = "KeepLight%d" % i
		l.shadow_enabled = false
		l.light_energy = 0.0005
		l.light_specular = 0.0
		l.light_cull_mask = 0xFFFFF & ~VfxLight.FIELD_LAYER
		l.omni_range = 40.0       # the whole 32 x 32 m arena from above its centre
		l.position = Vector3(0.0, 6.0, 0.0)
		l.visible = i == 0
		add_child(l)
		_keep_lights.append(l)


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
	var st := Vector3(b.liquid, crust, b.vel.length())
	if st != v.get("st", -Vector3.ONE):
		v.st = st
		n.call("set_state", b.liquid, crust, st.z)


func view_of(id: int) -> Node3D:
	var v: Dictionary = _views.get(id, {})
	return v.get("node", null)
