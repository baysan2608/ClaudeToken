class_name FxDirector
extends Node
## Turns simulation events into effects, sound, haptics and camera feedback, and
## keeps state-driven loops (heating crackle, flowing lava, heat draw, charges)
## running only while their state holds. Feedback is distinct per outcome:
## block (thud, light haptic), deflect (bright ring), perfect (ring + shimmer +
## strong haptic), lost control (strained descending tone), transformation (swell).
## Contacts are drawn by ImpactFX (three clearly different shapes for block / deflect / perfect, a burst
## scaled by damage for hits); everything granular goes to the shared VfxFields. Rules: docs/VFX.md.

var world: CombatWorld
var views: BodyViews
var fighters := {}           # actor id -> FighterView
var audio: AudioDirector
var cam: CameraRig
var player_id := 1
var settings: GameSettings
var hud: Node = null         # receives toast(text) / flash(kind)

## Seconds a water-draw stream outlives the latest "draw_water" report (reported every 8 ticks).
const DRAW_HOLD := 0.2
## The stance that announces a quick strike (AiBrain.quick_strike), by move.
const READY := {"flare": "fire_charge", "lash": "water_hold", "gust": "air_gust"}
const GUARD_BREAK_DAMAGE := 18.0      # the burst of a broken guard is drawn like a hit this hard

var _charge_fx := {}         # actor id -> Node (FireChargeFX / ChargeAimFX)
## Short-lived driven views: water lash arcs, water-draw streams (kind "draw"), dash trails ("dash").
var _transient: Array[Dictionary] = []
var _readied := {}           # actor id -> true while the stance before a quick strike is shown
var _loop_bodies := {}       # stone body id -> last position (its heat/lava/draw loops may be on)
var _loop_keys := {}         # stone body id -> its three loop keys, made once instead of every frame
var _actor_keys := {}
var _step_t := {}
var _slowmo := 0.0
var _batch: Array[Dictionary] = []      # events of the tick being handled (a flare is drawn knowing who blocked it)
var _heat_fx := {}           # stone body id -> HeatDrawFX (heat streaming between matter and hands)


func bind(w: CombatWorld) -> void:
	world = w
	if views and views.pool:
		for n in _charge_fx.values():
			if is_instance_valid(n):
				views.pool.release(n)
		for tr in _transient:
			if is_instance_valid(tr.node):
				views.pool.release(tr.node)
		for n in _heat_fx.values():
			if is_instance_valid(n):
				views.pool.release(n)
	_heat_fx.clear()
	_charge_fx.clear()
	_transient.clear()
	_readied.clear()
	_loop_bodies.clear()
	_loop_keys.clear()
	_step_t.clear()
	if _slowmo > 0.0:
		_slowmo = 0.0
		Engine.time_scale = 1.0
	if audio:
		audio.stop_all_loops()


func _fx(key: String) -> Node:
	return views.pool.get_fx(key) if views and views.pool else null


## A node kept across frames (released by this director): never recycled out from under its owner.
func _hold(key: String) -> Node:
	return views.acquire(key) if views and views.pool else null


func _fields() -> VfxFields:
	return views.pool.fields if views and views.pool else null


func _floor(p: Vector3) -> float:
	return world.arena.ground_height(p.x, p.z, p.y + 0.3) if world and world.arena else 0.0


## Direction a blow travels, from its source (attacker or body) into `victim`.
func _blow_dir(e: Dictionary, victim: Vector3) -> Vector3:
	var b := world.get_body(int(e.get("body", -1)))
	if b != null and b.vel.length() > 1.0 and e.type != "perfect_deflect" and e.type != "deflect":
		return b.vel.normalized()
	var src := world.get_actor(int(e.get("attacker", -1)))
	if src == null and b != null:
		src = world.get_actor(b.attack_owner)
		if src == null or src.id == int(e.get("actor", -1)):
			var d := victim - b.pos
			return d.normalized() if d.length_squared() > 1e-4 else Vector3.FORWARD
	if src == null:
		return Vector3.FORWARD
	var v := victim - src.chest()
	return v.normalized() if v.length_squared() > 1e-4 else Vector3.FORWARD


func _hit_element(e: Dictionary) -> int:
	match String(e.get("kind", "")):
		"stone", "hot_stone", "wall":
			return Sim.Element.EARTH
		"stream", "water", "ice":
			return Sim.Element.WATER
		"fire", "lava":
			return Sim.Element.FIRE
	var b := world.get_body(int(e.get("body", -1)))
	if b != null:
		return Sim.Element.EARTH if b.is_stone() else Sim.Element.WATER
	return -1


## Block / deflect / perfect at the guard, in front of the defender's chest.
func _contact(e: Dictionary, a: int) -> void:
	var im := _fx("impact") as ImpactFX
	var ac := world.get_actor(a)
	if im == null:
		return
	var b := world.get_body(int(e.get("body", -1)))
	var w := world.get_body(int(e.get("wall", -1)))
	var at := ac.chest() if ac else _bpos(int(e.get("body", -1)))
	var dir := _blow_dir(e, at)
	if w != null and b != null:
		at = b.pos                     # stopped by a raised wall, not by the arms
	elif ac:
		at -= Vector3(dir.x, dir.y * 0.4, dir.z) * 0.50
	var fy := _floor(at)
	match String(e.type):
		"perfect_deflect":
			im.perfect(at, b.vel if b != null and b.vel.length() > 1.0 else -dir, fy)
		"deflect":
			var out := b.vel if b != null and b.vel.length() > 0.5 else dir.cross(Vector3.UP)
			im.deflect(at, dir, out, 1.0, fy)
		_:
			var kind := String(e.get("kind", ""))
			var shield := views.view_of(_held_shield(ac)) as WaterShieldView if ac != null and views else null
			var guard := ImpactFX.ARMS
			if kind == "fire_water" or shield != null:
				guard = ImpactFX.WATER_GUARD
			elif w != null or (ac != null and ac.wall_body >= 0):
				guard = ImpactFX.STONE_GUARD
			if shield != null:
				at = shield.global_position - dir * 0.05
				shield.impact(at)
			im.block(at, dir, clampf(b.mass / 24.0, 0.4, 1.3) if b != null else 0.6, fy, _hit_element(e), guard)


## The guard gives way: the block's own sparks are drawn already (same tick), this is what goes through. CombatCues has the
## sound, Impact the camera's knock and the hand for the player's own contacts.
func _guard_broken(e: Dictionary, a: int) -> void:
	var ac := world.get_actor(a)
	if ac == null:
		return
	var at := ac.chest()
	var dir := _blow_dir(e, at)
	dir = Vector3(dir.x, 0.0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.05 else -ac.forward()
	var im := _fx("impact") as ImpactFX
	if im:
		im.hit(at - dir * 0.34, dir, GUARD_BREAK_DAMAGE, -1, _floor(at))
	if ac.grounded:
		_call(_fx("dust_puff"), "play", [ac.pos, dir, 0.9])
	_shake(0.45)


func _held_shield(ac: ActorState) -> int:
	for b in world.bodies:
		if b.alive and b.controller == ac.id and b.last_verb == "shield":
			return b.id
	return -1


func _hand(actor_id: int) -> Vector3:
	var fv: FighterView = fighters.get(actor_id, null)
	if fv:
		return fv.hand_position(true)
	var a := world.get_actor(actor_id)
	return a.hand_point() if a else Vector3.ZERO


func _apos(id: int) -> Vector3:
	var a := world.get_actor(id)
	return a.chest() if a else Vector3.ZERO


func _bpos(id: int) -> Vector3:
	var b := world.get_body(id)
	return b.pos if b else Vector3.ZERO


func _haptic(kind: String, actor_id: int) -> void:
	if actor_id == player_id:
		Haptics.play(kind)


func _shake(amount: float) -> void:
	if cam:
		cam.shake(amount)


func _toast(text: String) -> void:
	if hud and hud.has_method("toast"):
		hud.call("toast", text)


## A quick strike announced: the body gathers itself and a little of the element stirs where it will come from. The sound
## is CombatCues'. Let go the moment the fighter does anything else.
func _announce(a: int, move: String, secs: float) -> void:
	var fv: FighterView = fighters.get(a, null)
	if fv == null:
		return
	fv.play_one_shot(READY[move], secs + 0.1)
	_readied[a] = true
	match move:
		"flare":
			_call(_fx("ember"), "play", [_hand(a), Vector3.UP, 0.35, _floor(_apos(a))])
		"lash":
			_call(_fx("splash"), "play", [_hand(a), Vector3.UP, 0.25, _floor(_apos(a)), false])
		"gust":
			_call(_fx("dust_puff"), "play", [world.get_actor(a).pos, Vector3.UP, 0.5])


## A little of their element at a fighter's hands (a rival's entrance). For the eye only.
func flourish(a: int, element: int) -> void:
	if world == null or world.get_actor(a) == null:
		return
	match element:
		Sim.Element.FIRE:
			_call(_fx("ember"), "play", [_hand(a), Vector3.UP, 0.6, _floor(_apos(a))])
		Sim.Element.WATER:
			_call(_fx("splash"), "play", [_hand(a), Vector3.UP, 0.4, _floor(_apos(a)), false])
		_:
			_call(_fx("dust_puff"), "play", [world.get_actor(a).pos, Vector3.UP, 0.9 if element == Sim.Element.EARTH else 0.6])


func _let_go_ready() -> void:
	for id: int in _readied.keys():
		var a := world.get_actor(id)
		var fv: FighterView = fighters.get(id, null)
		if a == null or fv == null:
			_readied.erase(id)
		elif a.action != null or a.stun > 0.0:
			_readied.erase(id)
			if fv._one_shot in READY.values():
				fv.play_one_shot("", 0.0)


func handle(events: Array[Dictionary]) -> void:
	_batch = events
	if not _readied.is_empty():
		_let_go_ready()
	for e in events:
		_event(e)


func _event(e: Dictionary) -> void:
	var a: int = e.get("actor", -1)
	match String(e.type):
		"hit":
			var big: bool = e.get("result", "") == "knockdown" or float(e.get("damage", 0.0)) >= 15.0
			audio.play("hit_heavy" if big else "hit_light", _apos(a))
			if e.get("kind", "") == "lava":
				audio.play("lava_splat", _apos(a))
				_call(_fx("ember"), "play", [_apos(a), Vector3.UP, 1.0, _floor(_apos(a))])
			var im := _fx("impact") as ImpactFX
			if im:
				var at := _apos(a)
				var hd := _blow_dir(e, at)
				im.hit(at - Vector3(hd.x, 0.0, hd.z) * 0.22, hd, float(e.get("damage", 6.0)), _hit_element(e), _floor(at))
			if big and world.get_actor(a) and world.get_actor(a).grounded:
				_call(_fx("dust_puff"), "play", [world.get_actor(a).pos, Vector3.UP, 0.7])
			_shake(0.6 if big else 0.25)
			if e.get("result", "") == "knockdown":
				audio.play("knockdown", _apos(a))
		"block":
			audio.play("block", _apos(a) if a >= 0 else _bpos(e.get("body", -1)))
			_shake(0.15)
			_contact(e, a)
			if e.get("kind", "") == "fire_water":
				audio.play("steam_hiss", _apos(a))
		"deflect":
			audio.play("deflect", _apos(a))
			_haptic("deflect", a)
			_contact(e, a)
		"perfect_deflect":
			audio.play("perfect_deflect", _apos(a))
			_shake(0.2)
			_contact(e, a)
			if hud and a == player_id:
				hud.call("flash", "perfect")
			if a == player_id and settings and settings.slowmo_assist:
				_slowmo = 0.22
			var fv: FighterView = fighters.get(a, null)
			if fv and world.get_actor(a) and world.get_actor(a).action != null and world.get_actor(a).action.id == "guard" and world.get_actor(a).wall_body < 0:
				fv.play_one_shot("deflect", 0.3)
		"evaded":
			if a == player_id and hud:
				hud.call("flash", "evade")
		"intercept":
			audio.play("block", _bpos(e.body), -4.0)
			_haptic("light", a)
		"control_won":
			if e.get("verb", "") in ["seize", "magma_grip", "acquire"]:
				audio.play("stone_rip", _bpos(e.body), -6.0)
		"control_fail":
			if e.get("reason", "") == "mass":
				audio.play("control_lost", _apos(a))
				_haptic("lost_control", a)
				if a == player_id:
					_toast("Too heavy to control")
		"control_lost":
			audio.play("control_lost", _bpos(e.body))
			_haptic("lost_control", a)
			if a == player_id:
				_toast("Lost control (%s)" % e.get("reason", ""))
		"insufficient":
			if a == player_id:
				audio.ui("challenge_fail", -8.0)
				var what := String(e.get("what", ""))
				var msg := {"focus": "Not enough Focus", "water": "No water nearby", "target": "Nothing to work",
					"technique": "Technique not learned", "sight": "No line of sight", "mass": "Too heavy"}
				_toast(msg.get(what, what))
		"rip":
			audio.play("stone_rip", _bpos(e.body))
			_rip_out(int(e.body))
		"telegraph":
			if READY.has(e.get("move", "")):
				_announce(a, String(e.move), float(e.get("time", 0.3)))
		"launch":
			var kind := String(e.get("kind", ""))
			if kind == "stream":
				audio.play("water_whip", _bpos(e.body))
			elif kind == "ice":
				audio.play("freeze", _bpos(e.body))
			else:
				audio.play("stone_launch", _bpos(e.body))
				audio.play("whoosh_heavy" if e.get("heavy", false) else "whoosh_light", _bpos(e.body), -3.0)
				_push_off(int(e.body))
		"impact":
			if float(e.get("speed", 0.0)) > 3.0:
				audio.play("stone_impact_%d" % (1 + randi() % 2), _bpos(e.body))
				_impact(e)
				_shake(clampf(float(e.mass) / 120.0, 0.0, 0.3))
		"wall":
			audio.play("wall_raise", _bpos(e.body))
			_haptic("light", a)      # EarthWallView breaks the ground itself as it rises
		"wall_crumble":
			audio.play("wall_crumble", _bpos(e.body))
			var wv: Node = views.view_of(int(e.body)) if views else null
			if wv is EarthWallView:
				(wv as EarthWallView).burst()
		"transform":
			var to := String(e.get("to", ""))
			var p: Vector3 = e.get("at", _bpos(e.body))   # the body may already be merged away
			match to:
				"molten":
					audio.play("melt_rise", p)
					_haptic("transform", world.get_body(e.body).controller if world.get_body(e.body) else -1)
				"wave":
					audio.play("lava_splat", p)
					_call(_fx("ember"), "play", [p + Vector3(0, 0.2, 0), Vector3.UP, 1.1, _floor(p)])
				"rock":
					audio.play("crust_hiss", p)
					audio.play("cool_crack", p, -3.0)
					if _fields():
						_fields().chip_burst(VfxFields.STONE, p + Vector3(0, 0.2, 0), Vector3.UP, 5.0, 1.4, 0.02, Color(0.09, 0.08, 0.075), _floor(p), 1.2)
				"ice":
					audio.play("freeze", p)
					_frost(p)
				"water":
					audio.play("ice_melt_drip", p)
					# The melted ice slumps into a puddle (often merging into one nearby).
					_call(_fx("splash"), "play", [p, Vector3.UP, 0.35, _floor(p), false])
				"puddle":
					audio.play("water_splash", p, -4.0)
					_call(_fx("splash"), "play", [p, Vector3.UP, 0.85, _floor(p), false])
		"shatter":
			audio.play("ice_shatter", _bpos(e.body))
			_shatter(_bpos(e.body), float(e.get("mass", 2.0)))
		"phase":
			pass
		"wave_blocked", "wave_drop":
			audio.play("lava_splat", _bpos(e.body))
			_call(_fx("ember"), "play", [_bpos(e.body) + Vector3(0, 0.25, 0), Vector3.UP, 1.0, _floor(_bpos(e.body))])
		"steam", "steam_block":
			audio.play("steam_hiss", _bpos(e.get("body", -1)), -3.0)
			# The vapour itself is a body and draws its own puffs (MatterTrails.steam). Never both: they stacked into a wall of white.
			if not _cloud_near(_bpos(e.get("body", -1)), 2.2):
				_call(_fx("steam"), "play", [_bpos(e.get("body", -1)) + Vector3(0, 0.1, 0), 0.35])
		"flare":
			var dir: Vector3 = e.dir
			var o := _hand(a)
			var stop := flame_stop(a, o, dir, float(e.range), _batch)
			_call(_fx("fire_burst"), "play", [o, dir, float(stop.length), 1.0 if e.get("heavy", false) else 0.6, _floor(o), stop.normal])
			if stop.guard == "water":
				_contact_steam(o + dir * float(stop.length), stop.normal)
			_scorch_floor(o, dir, float(stop.length), e.get("heavy", false))
			audio.play("fire_release" if e.get("heavy", false) else "fire_jab", o)
		"vent":
			var o2 := _apos(a)
			_call(_fx("fire_burst"), "play", [o2, Vector3.UP, 2.5, 0.8, _floor(o2)])
			audio.play("vent_heat", o2)
		"lightning":
			var pts: PackedVector3Array = e.path
			var last := pts[pts.size() - 1]
			_call(_fx("lightning_arc"), "strike", [pts, world.tick, 1.0, _floor(last)])
			var nth := 0
			for arc: PackedVector3Array in e.get("arcs", []):
				nth += 1
				# conduction: every hop crawls over the wet floor / metal it used
				_call(_fx("lightning_arc"), "strike", [arc, world.tick + 7 * nth, 0.5, _floor(arc[arc.size() - 1])])
				_conduct_mark(arc[0])
				_conduct_mark(arc[arc.size() - 1])
			if e.get("blocked", false) or (e.get("hits", []) as Array).is_empty():
				if _fields():
					_fields().mark("scorch", Vector3(last.x, _floor(last), last.z), 0.40, 12.0, Vector3.UP, Color.WHITE, 0.9, 0.6)
			audio.play("lightning_strike", pts[pts.size() - 1])
			_shake(0.35)
			if hud:
				hud.call("flash", "lightning")
		"lightning_redirect":
			audio.play("lightning_redirect", _apos(a))
		"conduct":
			audio.play("conduct_buzz", _apos(a))
		"grounded":
			_call(_fx("dust_puff"), "play", [world.get_actor(a).pos, Vector3.UP, 0.6])
			if _fields():
				_fields().mark("web", world.get_actor(a).pos, 0.9, 0.5, Vector3.UP, Color.WHITE, 0.8, 0.0, 0.12)
		"gust":
			# Tap: a narrow palm push. Hold (cyclone): a wide, long blast with dust torn up in front of the feet, so it reads as
			# clearly the bigger move. No drawn rings: air shows through dust, leaves and one torn refraction front.
			var heavy: bool = e.get("heavy", false)
			var o3 := _apos(a)
			var gd: Vector3 = e.dir
			var rng := float(e.range)
			var gf := _floor(o3)
			if heavy:
				_call(_fx("air_push"), "play", [o3, gd, 2.2, rng * 1.15, gf])
				var ga := world.get_actor(a)
				if ga and ga.grounded:
					_call(_fx("dust_puff"), "play", [ga.pos + gd * 0.6, (gd + Vector3.UP).normalized(), 1.2])
			else:
				_call(_fx("air_push"), "play", [o3, gd, 0.85, rng * 0.85, gf])
			audio.play("air_gust" if heavy else "air_push", o3)
		"disperse":
			pass
		"lash":
			audio.play("water_whip", _apos(a))
			var rib := _hold("water_ribbon")
			if rib:
				_transient.append({"node": rib, "t": 0.0, "dur": 0.28, "actor": a, "dir": e.dir, "range": float(e.range)})
				rib.call("set_sheet", 1.0)
			var lp := _apos(a) + (e.dir as Vector3) * float(e.range) * 0.8
			_call(_fx("splash"), "play", [Vector3(lp.x, _floor(lp), lp.z), Vector3.UP, 0.5])
		"shield":
			audio.play("water_splash", _apos(a), -6.0)
		"draw_water":
			_draw_stream(a, e.get("at", _apos(a)), int(e.get("body", -1)))
		"evade":
			audio.play("dash_air" if e.get("dash", false) else "evade_whoosh", _apos(a))
			if e.get("dash", false):
				_dash_trail(a, e.get("dir", Vector3.ZERO))
		"updraft":
			audio.play("air_gust", _apos(a), -4.0)
			_updraft(world.get_actor(a).pos)
		"land":
			if float(e.get("speed", 0.0)) > 3.0:
				audio.play("land", world.get_actor(a).pos)
				_call(_fx("dust_puff"), "play", [world.get_actor(a).pos, Vector3.UP, clampf(float(e.speed) / 11.0, 0.35, 1.2)])
		"element":
			if a == player_id:
				audio.ui("element_" + ["earth", "water", "fire", "air"][int(e.element)])
		"reform":
			_call(_fx("dust_puff"), "play", [_bpos(e.body), Vector3.UP, 0.6])
		"stagger":
			if e.get("kind", "") == "guard_break":
				_guard_broken(e, a)
		"burn":
			audio.play("fire_ignite", _apos(a), -6.0)
		"conversion_interrupted":
			audio.play("control_lost", _bpos(e.body), -4.0)
		"reserve_full":
			if a == player_id:
				_toast("Heat reserve full: vent it")


## Where a flame thrown from `o` ends: at a held water shield, at whoever blocked it this tick, at a raised wall or at the
## arena, whichever comes first. Presentation only: the simulation has already decided who was hit.
## Returns {length, normal (ZERO = nothing in the way), guard: "" | "water" | "body" | "wall"}.
func flame_stop(a: int, o: Vector3, dir: Vector3, reach: float, batch: Array[Dictionary] = []) -> Dictionary:
	var out := {"length": reach, "normal": Vector3.ZERO, "guard": ""}
	for ac in world.actors:
		if ac.id == a:
			continue
		var b := world.get_body(_held_shield(ac))
		if b == null:
			continue
		var n := -ac.forward()
		n = n if n.dot(dir) < -0.5 else -dir       # raised toward the attacker
		var t := (b.pos - o).dot(n) / dir.dot(n)
		if t > -0.4 and t < float(out.length) and (o + dir * t - b.pos).length() < 1.2:
			out = {"length": maxf(t - 0.05, 0.25), "normal": n, "guard": "water"}
	for e in batch:
		if not (e.type in ["block", "deflect", "perfect_deflect"]) or int(e.get("attacker", -1)) != a or not String(e.get("kind", "")).begins_with("fire"):
			continue
		var t := (_apos(int(e.actor)) - o).dot(dir) - 0.55       # just in front of the arms (a shield may have boiled away)
		if t < float(out.length) - 0.3 or out.guard == "":
			out = {"length": clampf(t, 0.25, reach), "normal": -dir, "guard": "water" if e.kind == "fire_water" else "body"}
	var far := o + dir * reach
	for t: float in [world.arena.segment_hit(o, far) if world.arena else -1.0, world.wall_hit(o, far)]:
		if t >= 0.0 and t * reach < float(out.length):
			out = {"length": maxf(t * reach, 0.25), "normal": -dir, "guard": "wall"}
	return out


## Loose dust, steam and smoke in front of the opponent the player is locked to is drawn thin.
func _focus_target() -> void:
	var f := _fields()
	var me := world.get_actor(player_id)
	if f == null or me == null:
		return
	var t := world.get_actor(me.lock_target)
	if t == null and world.actors.size() == 2:
		t = world.actors[0] if world.actors[1] == me else world.actors[1]
	f.set_focus(t.chest() if t != null and t != me else Vector3.INF)


func _cloud_near(p: Vector3, r: float) -> bool:
	for b in world.bodies:
		if b.alive and b.form == Sim.Form.CLOUD and b.pos.distance_to(p) < r:
			return true
	return false


## Flame on a water guard: a flat burst of vapour running off the face of the sheet, gone before the next move.
func _contact_steam(p: Vector3, n: Vector3) -> void:
	var f := _fields()
	if f == null:
		return
	for i in f.amount(5.0):
		var o := f.in_disc(n)
		f.puff(VfxFields.STEAM, p + o * 0.2 + n * 0.10, o * 1.7 + n * 0.5, 0.07, 0.30, 0.45 + 0.25 * f.rng.randf(), Color(0.92, 0.95, 0.98), 0.26, 4.0, 0.2, _floor(p), f.rng.randf_range(-0.4, 0.4), 0.05 * f.rng.randf())


## Stone torn out of the floor: paving broken into a bowl, a few fractures around it, rubble thrown up and out, dust.
func _rip_out(id: int) -> void:
	var f := _fields()
	var b := world.get_body(id)
	if f == null or b == null:
		return
	var at := Vector3(b.pos.x, _floor(b.pos + Vector3(0, 0.4, 0)), b.pos.z)
	var k := clampf(b.radius / 0.25, 0.7, 1.8)
	f.mark("crack", at, b.radius * 3.6, 18.0, Vector3.UP, VfxFields.DUST_TINT, 0.95, 0.0, 0.10)
	f.mark("crater", at, b.radius * 2.3, 18.0, Vector3.UP, Color(0.27, 0.24, 0.20), 1.0)
	f.chip_burst(VfxFields.CLOD, at, Vector3.UP, 15.0 * k, 3.3, 0.050 * k, Color(0.25, 0.215, 0.17), at.y, 0.75)
	f.chip_burst(VfxFields.STONE, at, Vector3.UP, 7.0 * k, 3.0, 0.040 * k, VfxFields.ROCK_TINT * 1.5, at.y, 0.95)
	f.dust_burst(at, Vector3.UP, 0.95 * k)
	for i in f.amount(5.0):     # a column pulled up after the stone
		f.puff(VfxFields.DUST, at + f.in_disc(Vector3.UP) * b.radius * 0.6, Vector3(0.0, 1.6 + 1.6 * f.rng.randf(), 0.0), 0.10, 0.36 * k, 0.8, VfxFields.DUST_TINT, 0.36, 2.6, -0.5, at.y)


## The shove that sends a stone off: a burst of its own dust left behind in the air.
func _push_off(id: int) -> void:
	var f := _fields()
	var b := world.get_body(id)
	if f == null or b == null or not b.is_stone():
		return
	var d := b.vel.normalized() if b.vel.length() > 1.0 else Vector3.FORWARD
	for i in f.amount(8.0):
		var o := f.in_disc(d)
		f.puff(VfxFields.DUST, b.pos - d * b.radius * 0.8 + o * b.radius * 0.5, o * 1.6 - d * 0.8, b.radius * 0.35, b.radius * (1.2 + 0.7 * f.rng.randf()), 0.5 + 0.3 * f.rng.randf(),
			VfxFields.DUST_TINT, 0.38, 3.4, 0.05)
	f.chip_burst(VfxFields.STONE, b.pos - d * b.radius * 0.7, (Vector3.UP * 0.6 - d).normalized(), 6.0, 2.0, 0.024, VfxFields.ROCK_TINT * 1.5, _floor(b.pos), 1.0)


## A projectile striking the arena. `on` tells floor from wall / pillar.
func _impact(e: Dictionary) -> void:
	var f := _fields()
	var b := world.get_body(int(e.body))
	if f == null or b == null:
		return
	var fy := _floor(b.pos)
	var d := b.vel.normalized() if b.vel.length() > 0.5 else Vector3.DOWN
	var k := clampf(float(e.mass) / 30.0, 0.35, 1.5) * clampf(float(e.speed) / 12.0, 0.5, 1.2)
	if not b.is_stone():
		return
	var ground := b.pos.y - fy < b.radius * 1.4
	var n := Vector3.UP if ground else -Vector3(d.x, 0.0, d.z).normalized()
	var at := Vector3(b.pos.x, fy, b.pos.z) if ground else b.pos - n * b.radius
	var hot := Thermal.heat01(b) > 0.4
	f.dust_burst(at, n, 0.5 + 0.8 * k)
	f.chip_burst(VfxFields.HOT if hot else VfxFields.STONE, at + n * 0.04, n, 9.0 + 9.0 * k, 3.0 + 1.6 * k, 0.040 + 0.016 * k, VfxFields.ROCK_TINT * 1.45, fy, 1.1)
	f.hard_sparks(at, n, 5.0 * k, 5.0, Color(1.0, 0.76, 0.42), fy, 1.1, 2.2)
	f.mark("crack", at, b.radius * (2.2 + k), 17.0, n, VfxFields.DUST_TINT, 0.95)
	f.mark("dust", at, b.radius * (3.0 + k), 12.0, n, Color(0.58, 0.51, 0.41), 0.6, 0.0, 0.3)
	if b.liquid > 0.3:
		_call(_fx("ember"), "play", [at + n * 0.1, n, 1.2, fy])


func _shatter(p: Vector3, mass: float) -> void:
	var f := _fields()
	if f == null:
		return
	var fy := _floor(p)
	var k := clampf(mass / 3.0, 0.6, 1.6)
	f.chip_burst(VfxFields.ICE, p, Vector3.UP, 16.0 * k, 3.6, 0.052 * k, Color(0.62, 0.82, 0.90), fy, 1.5)
	f.droplet_burst(p, Vector3.UP, 8.0 * k, 2.6, fy, 1.4, 0.014)
	for i in f.amount(5.0 * k):
		f.puff(VfxFields.STEAM, p, Vector3(f.rng.randfn(), 0.4, f.rng.randfn()) * 0.9, 0.12, 0.45, 0.8, Color(0.86, 0.94, 1.0), 0.26, 2.4, -0.15, fy)
	f.mark("frost", Vector3(p.x, fy, p.z), 0.55 * k, 12.0, Vector3.UP, Color(0.70, 0.82, 0.88), 0.85, 0.0, 0.25)


func _frost(p: Vector3) -> void:
	var f := _fields()
	if f == null:
		return
	for i in f.amount(7.0):
		var o := f.in_disc(Vector3.UP)
		f.puff(VfxFields.STEAM, p + o * 0.12, o * 0.8 + Vector3(0, -0.35, 0), 0.08, 0.34, 0.8, Color(0.84, 0.93, 1.0), 0.22, 2.4, -0.3)
	for i in f.amount(8.0):
		f.spark(VfxFields.MOTE, p + f.in_disc(Vector3.UP) * 0.2, f.in_disc(Vector3.FORWARD) * 0.7, 0.012, 0.6 + 0.4 * f.rng.randf(), Color(0.78, 0.92, 1.0), 1.2, 2.0, 0.8)


## Fire that reaches the floor leaves soot; only the heavy release burns a readable patch.
func _scorch_floor(o: Vector3, dir: Vector3, rng_m: float, heavy: bool) -> void:
	var f := _fields()
	if f == null or not heavy:
		return
	var end := o + dir * rng_m * 0.75
	f.mark("scorch", Vector3(end.x, _floor(end), end.z), 0.85, 14.0, Vector3.UP, Color.WHITE, 0.75, 0.7, 0.0, INF, 0.12)


## Current crawling over a puddle or metal plate.
func _conduct_mark(p: Vector3) -> void:
	var f := _fields()
	if f == null:
		return
	var at := Vector3(p.x, _floor(p), p.z)
	f.mark("web", at, 1.15, 0.55, Vector3.UP, Color.WHITE, 1.0, 0.0, 0.10)
	f.hard_sparks(at + Vector3(0, 0.03, 0), Vector3.UP, 7.0, 2.6, Color(0.70, 0.83, 1.0), at.y, 1.2, 2.8)


## Air column lifting the fighter: dust and leaves wound into a rising helix two to three metres high.
func _updraft(p: Vector3) -> void:
	var f := _fields()
	if f == null:
		return
	_call(_fx("air_push"), "play", [p + Vector3(0, 0.05, 0), Vector3.UP, 1.05, 3.6, p.y])          # tall enough to pass the fighter it throws
	for i in f.amount(20.0):
		var o := f.in_disc(Vector3.UP)
		var spin := o.cross(Vector3.UP)
		var hgt := f.rng.randf()
		f.puff(VfxFields.DUST, p + o * (0.55 - 0.15 * hgt), spin * 2.8 + Vector3(0, 1.6 + 6.4 * hgt, 0) + o * 0.3, 0.09, 0.26 + 0.16 * f.rng.randf(), 0.75 + 0.45 * f.rng.randf(),
			VfxFields.DUST_TINT, 0.30, 1.9, 0.4, p.y, 1.0, f.rng.randf() * 0.28, 0.10)
	for i in f.amount(16.0):
		var o := f.in_disc(Vector3.UP)
		f.chip(VfxFields.LEAF, p + o * 0.5 + Vector3(0, 0.1, 0), o.cross(Vector3.UP) * 1.6 + Vector3(0, 5.5 * f.rng.randf() + 3.6, 0), f.rng.randf_range(0.060, 0.080), 2.2,
			f.leaf_tint(), p.y, 9.0, f.rng.randf() * 0.22, 5.0)
	f.dust_burst(p, Vector3.UP, 0.8)


func _call(n: Node, m: String, args: Array) -> void:
	if n != null and n.has_method(m):
		n.callv(m, args)


func _update_transient(dt: float) -> void:
	for k in range(_transient.size() - 1, -1, -1):
		var tr: Dictionary = _transient[k]
		tr.t = float(tr.t) + dt
		var n: Node = tr.node
		var kind := String(tr.get("kind", "lash"))
		if float(tr.t) >= float(tr.dur) or not is_instance_valid(n):
			if is_instance_valid(n):
				if kind == "dash":
					n.call("end")   # the trail fades out, then returns itself to the pool
				else:
					views.pool.release(n)
			_transient.remove_at(k)
			continue
		if kind == "draw":
			_draw_ribbon(tr, n)
			continue
		if kind == "dash":
			var fv: FighterView = fighters.get(tr.actor, null)
			n.call("push", fv.global_position + Vector3(0, 0.95, 0) if fv else _apos(tr.actor))
			continue
		# Water lash: an arc sweeping from the off side across the front.
		var x := float(tr.t) / float(tr.dur)
		var o := _hand(tr.actor)
		var d: Vector3 = tr.dir
		var side := d.cross(Vector3.UP)
		var pts := PackedVector3Array()
		var rad := PackedFloat32Array()
		var reach := float(tr.range) * (0.4 + 0.6 * sin(x * PI))
		for i in 8:
			var u := float(i) / 7.0
			var ang := lerpf(-1.1, 1.1, clampf(x * 1.6 - (1.0 - u) * 0.6, 0.0, 1.0))
			var p := o + (d * cos(ang) + side * sin(ang)) * reach * u + Vector3(0, -0.4 * u, 0)
			pts.append(p)
			rad.append(lerpf(0.05, 0.13, sin(minf(u * 1.25, 1.0) * PI * 0.5)) * (1.0 - x * 0.5))
		n.call("set_points", pts, rad)
		n.call("set_state", 0.0)


## Drawing water: a thin stream arcs from the source (pool / puddle surface) up into the held orb.
## The sim reports the draw every 8 ticks; each report keeps the actor's one stream alive a bit
## longer, so it lasts exactly as long as water is flowing and then thins away.
func _draw_stream(a: int, at: Vector3, body: int) -> void:
	for tr in _transient:
		if String(tr.get("kind", "")) == "draw" and int(tr.actor) == a:
			tr.dur = float(tr.t) + DRAW_HOLD
			tr.at = at
			tr.body = body
			if float(tr.t) - float(tr.splash) > 0.45:
				tr.splash = tr.t
				_call(_fx("splash"), "play", [at, Vector3.UP, 0.25])
			return
	var rib := _hold("water_ribbon")
	if rib == null:
		return
	_transient.append({"node": rib, "t": 0.0, "dur": DRAW_HOLD, "actor": a, "kind": "draw", "at": at,
		"body": body, "splash": 0.0})
	_call(_fx("splash"), "play", [at, Vector3.UP, 0.3])


func _draw_ribbon(tr: Dictionary, n: Node) -> void:
	var t := float(tr.t)
	var b := world.get_body(int(tr.body))
	var held := b != null and b.alive and b.controller == int(tr.actor)
	if not held:
		# Released (or dropped): the stream lets go at once instead of chasing the thrown water.
		tr.dur = minf(float(tr.dur), t + 0.06)
	var end := _hand(tr.actor)
	if held:
		var vn: Node3D = views.view_of(b.id) if views else null
		end = vn.global_position if vn != null and vn.is_inside_tree() else b.pos
	var start: Vector3 = tr.at
	var d := end - start
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-6 else Vector3.RIGHT
	var lift := 0.25 + 0.12 * d.length()
	var r_end := clampf(b.radius * 0.5, 0.04, 0.12) if held else 0.04
	var env := clampf(t / 0.1, 0.0, 1.0) * clampf((float(tr.dur) - t) / 0.06, 0.0, 1.0)
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	for i in 10:
		var u := float(i) / 9.0
		var arc := sin(u * PI)
		pts.append(start.lerp(end, u) + Vector3.UP * arc * lift + side * sin(u * 6.0 - t * 9.0) * 0.05 * arc)
		# Wide where it leaves the surface, thin in flight, swelling into the orb; pulses run upward.
		var r := 0.035 + 0.04 * (1.0 - smoothstep(0.0, 0.25, u)) + (r_end - 0.035) * u * u
		rad.append(r * env * (1.0 + 0.3 * sin(u * 14.0 - t * 22.0)))
	n.call("set_points", pts, rad)
	n.call("set_state", 0.0)


## Air dash: a faint wind streak along the dash path plus a puff where it pushed off the ground.
func _dash_trail(a: int, dir: Vector3) -> void:
	var ac := world.get_actor(a)
	if ac and ac.grounded:
		_call(_fx("dust_puff"), "play", [ac.pos, (Vector3.UP - dir * 0.8).normalized(), 0.35])
	var tr := _hold("glide_trail")
	if tr == null:
		return
	tr.call("set_width", 0.18)
	tr.call("begin", null)
	_transient.append({"node": tr, "t": 0.0, "dur": 0.28, "actor": a, "kind": "dash"})


func update_continuous(dt: float) -> void:
	## Per frame: loops and held effects driven by current state.
	_update_transient(dt)
	_focus_target()
	if _slowmo > 0.0:
		_slowmo -= dt / maxf(Engine.time_scale, 0.1)
		if Engine.time_scale != GameActivity.KO_SCALE:      # a knockout has its own, slower beat
			Engine.time_scale = 0.55 if _slowmo > 0.0 else 1.0
	var live := {}
	for b in world.bodies:
		if not b.alive or not b.is_stone():
			continue
		live[b.id] = b.pos
		if not _loop_keys.has(b.id):
			_loop_keys[b.id] = PackedStringArray(["b%dheat" % b.id, "b%dlava" % b.id, "b%ddraw" % b.id])
		var keys: PackedStringArray = _loop_keys[b.id]
		var heating := b.controller >= 0 and b.last_verb == "heat" and world.tick - b.last_tick < 4
		audio.loop(keys[0], "heat_crackle_loop", heating, b.pos)
		audio.loop(keys[1], "lava_wave_loop" if b.form == Sim.Form.WAVE else "lava_bubble_loop",
			(b.form == Sim.Form.WAVE and b.vel.length() > 0.3) or (b.form == Sim.Form.BLOB and b.liquid > 0.3), b.pos)
		var drawn := b.last_verb == "draw" and world.tick - b.last_tick < 4
		audio.loop(keys[2], "heat_draw_loop", drawn, b.pos)
		if heating or drawn:
			_heat_stream(b, drawn)
	# A body that died (decay, remnant trim, merge) is never updated again: fade its loops out
	# where it was, or a looping stream would play on forever.
	for id in _loop_bodies:
		if not live.has(id):
			for k: String in _loop_keys[id]:
				audio.loop(k, "", false, _loop_bodies[id])
			_loop_keys.erase(id)
	_loop_bodies = live
	_release_heat_streams()
	for a in world.actors:
		if not _actor_keys.has(a.id):
			_actor_keys[a.id] = PackedStringArray(["a%dcharge" % a.id, "a%dglide" % a.id, "a%dwater" % a.id])
		var akeys: PackedStringArray = _actor_keys[a.id]
		var inst := a.action
		var charging := inst != null and inst.phase == ActionInst.P.CHARGE and inst.id == "fire_attack"
		var bolt: bool = charging and inst.data.get("bolt_ready", false)
		audio.loop(akeys[0], "lightning_charge_loop" if bolt else "fire_charge_loop", charging, a.chest(), -4.0)
		audio.loop(akeys[1], "glide_loop", a.gliding, a.chest())
		var drawing_water := inst != null and inst.id == "water_tech" and inst.phase == ActionInst.P.CHANNEL
		audio.loop(akeys[2], "water_draw_loop", drawing_water, a.chest(), -6.0)
		_charge_visual(a, charging, bolt)
		# Footsteps from ground speed (cadence follows speed).
		var spd := Vector2(a.vel.x, a.vel.z).length()
		if a.grounded and spd > 0.8 and a.stun <= 0.0:
			_step_t[a.id] = float(_step_t.get(a.id, 0.0)) + dt * (1.2 + spd * 0.45)
			if _step_t[a.id] >= 1.0:
				_step_t[a.id] = 0.0
				audio.step(a.pos)


## Heat streaming between matter and hands while a body is heated (toward it) or drawn from (toward the hands).
func _heat_stream(b: MatBody, drawn: bool) -> void:
	if views == null:
		return
	var n: HeatDrawFX = _heat_fx.get(b.id, null)
	if n == null:
		n = _hold("heat_draw") as HeatDrawFX
		if n == null:
			return
		_heat_fx[b.id] = n
	n.set_meta("tick", world.tick)
	var k := clampf(0.45 + 0.55 * maxf(b.liquid, Thermal.heat01(b)), 0.0, 1.0)
	n.connect_points(b.pos, _hand(b.last_actor), b.radius * 0.9, drawn, k if drawn else 0.55 + 0.3 * k)


func _release_heat_streams() -> void:
	for id in _heat_fx.keys():
		var n: HeatDrawFX = _heat_fx[id]
		if world.tick - int(n.get_meta("tick", 0)) > 4 or not _loop_bodies.has(id):
			n.let_go()
			if not n.is_playing():
				views.pool.release(n)
				_heat_fx.erase(id)


func _charge_visual(a: ActorState, charging: bool, bolt: bool) -> void:
	var n: Node = _charge_fx.get(a.id, null)
	if charging:
		# The flame shows the fire charge; once the bolt is ready the telegraph becomes the aim line.
		if n != null and bolt != n.has_method("set_aim"):
			views.pool.release(n)
			n = null
		if n == null:
			n = _hold("charge_aim" if bolt else "fire_charge")
			_charge_fx[a.id] = n
		if n != null:
			var t := clampf(a.action.total / 0.65, 0.0, 1.0)
			if n.has_method("set_aim"):
				var tgt := world.get_actor(a.lock_target)
				n.call("set_aim", _hand(a.id), tgt.chest() if tgt else a.chest() + a.forward() * 10.0, t)
			elif n.has_method("set_charge"):
				(n as Node3D).global_position = _hand(a.id)
				n.call("set_charge", t)
	elif n != null:
		views.pool.release(n)
		_charge_fx.erase(a.id)
