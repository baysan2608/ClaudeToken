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

const LANCE := 0.8                    # m, an ice lance as it is drawn out before the hand
const LANCE_KG := 3.0
const LANCE_FREEZE := 0.2             # s in which it freezes
const RING_KG := 2.4                  # water in the ring round the fist that announces a lash
## The stance that announces a quick strike (AiBrain.quick_strike), by move.
const READY := {"flare": "fire_charge", "lash": "water_hold", "gust": "air_gust"}
## ... and how the body gathers itself meanwhile, on top of the clip: hips down and back (m), let go with the blow.
const READY_CROUCH := 0.15
const READY_BACK := 0.10
const COIL_BY := 0.55                 # share of the announcement after which the coil of a one-off clip is complete, and held
const SWIRL_TINT := Vector3(0.93, 0.98, 0.97)       # air gathered around a body is pale against the paving

var _charge_fx := {}         # actor id -> Node (FireChargeFX / ChargeAimFX)
var _lances := {}            # actor id -> WaterBody that is being drawn out and frozen
var _draws := {}             # actor id -> {last, push}: ticks of the last report of drawn water and of the last push it gave the pool
## Short-lived driven views: the water of a lash ("lash"), what went past somebody ("pass").
var _transient: Array[Dictionary] = []
var _readied := {}           # actor id -> {move, t, secs, node, emit} while the stance before a quick strike is shown
var _loop_bodies := {}       # stone body id -> last position (its heat/lava/draw loops may be on)
var _loop_keys := {}         # stone body id -> its three loop keys, made once instead of every frame
var _actor_keys := {}
var _step_t := {}
const CHARGE_LOOP := {"earth_attack": "earth_charge_loop", "water_attack": "water_charge_loop", "fire_attack": "fire_charge_loop",
	"air_attack": "air_charge_loop"}
const NEAR_GAP := 24                      # ticks: one evade tells of one attack going past, however many drops it had
const NEAR_BEAT := 0.08                  # s of slow beat with it
const NEAR_S := 0.18                     # s in which what went past is gone again
const NEAR_LONG := 2.3                   # m of torn air drawn at a time ...
const NEAR_WIDE := 0.52                  # ... and its width in the middle: it is seen from behind, five metres off
## What a thing that goes past drags along, by its element (earth, water, fire, air): [tint, opacity].
const NEAR_LOOK := [[Vector3(0.62, 0.50, 0.36), 0.85], [Vector3(0.30, 0.64, 0.82), 0.90], [Vector3(0.95, 0.27, 0.04), 1.0], [Vector3(0.93, 0.98, 0.97), 0.80]]
const FALL_TICKS := 33                    # from the knockdown to the back on the floor (the fall clip, FighterView)
const MARK_MIN := 0.12                   # m: a smaller mark is not worth drawing
const WALL_MARK_S := 6.0                 # s a mark on a wall or column stays: at eye level it would pile up
const PERFECT_BEAT := 0.12               # s of slow beat after your perfect guard (settings.slowmo_assist: 0.22)
## A striker thrown off by a perfect guard: the part of the stagger clip in which he is out of balance (s from its start; it is stretched over
## the opening), the time he needs to find his feet again at the end, and how he hangs there meanwhile: knees giving, folded, guard down.
const REEL_OUT := Vector2(0.19, 0.27)
const REEL_BACK := 0.16
const REEL_SINK := 0.17                  # m
const REEL_FOLD := 0.30                  # rad
const REEL_ARMS := 0.35                  # rad
var _slowmo := 0.0
var _spun := {}                          # whirl -> s until the pool heaves under it again
var _near := {}                          # actor id -> tick of the last attack that went past them
var _falls := {}                         # actor id -> tick at which the falling body meets the floor
var hit_stop: HitStop = null             # GameActivity's: a slow beat begins when its hold is over
var _reeling := {}                       # actor id -> s of the opening after a perfect guard, while it lasts
var _batch: Array[Dictionary] = []      # events of the tick being handled (a flare is drawn knowing who blocked it)
var _rides := {}             # actor id -> RideFX that carries them now
const GLIDE_WAKE_M := 2.5      # m over the floor below which a glide stirs it
var _glides := {}            # actor id -> what their glide still owes the floor under it (m)
var _wakes := {}             # actor id -> tick of the last push their ride gave the pool ...
const WAKE_TICKS := 15                    # ... and how long that is enough for
const TRACKS := 3                         # of rides that are over: one more, and the oldest goes
var _wade: WadeFX = null       # the pool round whoever stands or falls in it, while anybody does
var _drip: Dictionary = {}     # actor id -> s that water still runs off him
var _sunk: Dictionary = {}     # stones and walls that are in the pool: id -> seconds water still runs off them
const RUN_DOWN_S := 1.4        # so long water runs off a wall that has come up out of the pool
const RUN_OFF_S := 1.5          # s that water runs off somebody it went over
const RUNS_OFF := {"upper_arm.L": 0.10, "upper_arm.R": 0.10, "forearm.L": 0.07, "forearm.R": 0.07, "hand.L": 0.05, "hand.R": 0.05, "chest": 0.15,
		"shin.L": 0.12, "shin.R": 0.12}       # bone -> m round it where it leaves them: sleeves, hands and hem
var _late: Array[Dictionary] = []       # {in, at, kg}: rubble that is still falling towards the pool
var _ice: IceFloorFX = null    # the frozen places on the floor, while there are any
var _heat_fx := {}           # stone body id -> HeatDrawFX (heat streaming between matter and hands)
var court := CourtAnswers.new(self)      # how the place answers: sent walls, fires, the ground, stone on stone, loaded wind
var beats := {}              # actor id -> s from the crackle of a charged bolt to the bolt, for rivals who keep one (set by Game)


func bind(w: CombatWorld) -> void:
	world = w
	if views and views.pool:
		for n in _lances.values():
			if is_instance_valid(n):
				views.pool.release(n)
		for n in _charge_fx.values():
			if is_instance_valid(n):
				views.pool.release(n)
		for tr in _transient:
			if is_instance_valid(tr.node) and String(tr.kind) != "lash":
				views.pool.release(tr.node)
		for n in _heat_fx.values():
			if is_instance_valid(n):
				views.pool.release(n)
		for n: Node in _rides_of(false):
			views.pool.release(n)
		if _ice != null and is_instance_valid(_ice):
			views.pool.release(_ice)
		if _wade != null and is_instance_valid(_wade):
			views.pool.release(_wade)
	_ice = null
	_wade = null
	_drip.clear()
	_sunk.clear()
	_late.clear()
	_rides.clear()
	_wakes.clear()
	_glides.clear()
	_heat_fx.clear()
	for id: int in _readied:
		_drop_cue(_readied[id])
	_charge_fx.clear()
	_lances.clear()
	_transient.clear()
	_readied.clear()
	_loop_bodies.clear()
	_loop_keys.clear()
	_step_t.clear()
	_falls.clear()
	_near.clear()
	_draws.clear()
	_reeling.clear()
	WorldForce.still()
	court.bind(w)
	if _slowmo > 0.0:
		_slowmo = 0.0
		FightSpeed.set_beat(1.0)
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


## Water has struck somebody: the sheet that bursts off them is the sign of the hit, with only a spark of the star other blows show, and what runs
## down springs up again from the floor. A lash goes round them.
func _water_hit(e: Dictionary, at: Vector3, dir: Vector3) -> void:
	var k := clampf(float(e.get("damage", 6.0)) / 12.0, 0.45, 1.0)
	var o := at - Vector3(dir.x, 0.0, dir.z) * 0.36
	_call(_fx("splash"), "burst", [o, dir, k, _floor(at)])
	var f := _fields()
	if f != null:
		f.flash(ImpactFX.HIT, o, dir, 0.17 + 0.08 * k, 0.07, Color(0.82, 0.94, 1.0), 1.0)
		var foot := Vector3(at.x, _floor(at) + 0.04, at.z)
		for i in 3:
			f.droplet_burst(foot + f.in_disc(Vector3.UP) * 0.35, Vector3.UP, 4.0 + 5.0 * k, 1.5 + 0.9 * k, foot.y, 0.9, 0.018)
	for tr in _transient:
		if String(tr.kind) == "lash" and int(tr.actor) == int(e.get("attacker", -2)) and is_instance_valid(tr.node):
			(tr.node as WaterBody).meets(world.get_actor(int(e.get("actor", -1))))


## From the hand, which is beside the body, to where the body is aiming: `dir` runs from its middle.
func _lash_way(a: int, dir: Vector3) -> Vector3:
	var way := _apos(a) + Vector3(dir.x, 0.0, dir.z).normalized() * 3.0 - _hand(a)
	return Vector3(way.x, 0.0, way.z).normalized()


## The blow of a lash counts: the water that was in the hand is the whip.
func _whip(a: int, e: Dictionary) -> void:
	var whip := _lances.get(a) as WaterBody if _lances.has(a) else (views.water() if views else null)
	_lances.erase(a)
	if whip:
		whip.lash(_hand(a), _lash_way(a, e.dir), float(e.range))
		views.leave(whip)
		_transient.append({"node": whip, "t": 0.0, "dur": WaterBody.WHIP_S, "actor": a, "kind": "lash"})


## The guard gives way: a plate in the colour of what they guarded with stands where the arms were and flies to pieces, the
## arms are thrown open, and the player is told in words. No star: that is a hit, and this is the other thing. CombatCues has
## the sound, Impact the camera's knock and the hand for the player's own contacts.
func _guard_broken(e: Dictionary, a: int) -> void:
	var ac := world.get_actor(a)
	if ac == null:
		return
	var at := ac.chest()
	var dir := _blow_dir(e, at)
	dir = Vector3(dir.x, 0.0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.05 else -ac.forward()
	_shatter_guard(at - dir * 0.42 + Vector3(0, 0.08, 0), dir, ac.element, _floor(at))
	if ac.grounded:
		_floor_dust(ac.pos, dir, 0.9)
	var fv: FighterView = fighters.get(a, null)
	if fv != null and fv.rig != null:
		var hits := fv.rig.hits
		hits.hit(Basis(Vector3.UP, -ac.facing) * dir, 0.7)
		hits.arm_l_v += Vector3(0, 0, 11.0)
		hits.arm_r_v += Vector3(0, 0, -11.0)
	if hud and a == player_id:
		hud.call("feedback", "GUARD BROKEN", UiStyle.DANGER.lightened(0.45))
	_shake(0.45)


## A strike that met a perfect guard throws its striker off: he is knocked back, his arms fly open, and he looks as open as he is until
## just before he may act again. FighterView has no picture of its own for this stun, so the stagger clip is played from here.
func _thrown_off(a: int) -> void:
	var ac := world.get_actor(a)
	var fv: FighterView = fighters.get(a, null)
	if ac == null or fv == null:
		return
	_reeling[a] = maxf(ac.stun, 0.05)
	fv.play_one_shot("stagger", ac.stun + 0.5)                 # ends with the stun (_let_go_reels), not by itself
	fv._play("stagger", FighterView.K.ONE_SHOT, 1.0, 0.04)     # at once: this is a blow, not a gesture
	if ac.grounded:
		_floor_dust(ac.pos, (ac.last_hit_dir + Vector3.UP * 0.5).normalized(), 0.35)
	if fv.rig != null:
		var hits := fv.rig.hits
		hits.hit(Basis(Vector3.UP, -ac.facing) * ac.last_hit_dir, 1.0)
		hits.arm_l_v += Vector3(0, 0, 9.0)
		hits.arm_r_v += Vector3(0, 0, -9.0)


## The clip is half a second long, the opening seven tenths: thrown back at its own pace, out of balance for as long as it takes,
## and on his feet just as he is free.
func _update_reels(dt: float) -> void:
	for a: int in _reeling:
		var ac := world.get_actor(a)
		var fv: FighterView = fighters.get(a, null)
		if ac == null or fv == null or fv.ap == null or fv._cur != "stagger" or ac.stun_kind != "rebuff":
			continue
		var at := fv.ap.current_animation_position if fv.ap.is_playing() else fv._clip_len("stagger")
		if at < REEL_OUT.x:
			fv.ap.speed_scale = 1.0
		elif at < REEL_OUT.y:
			fv.ap.speed_scale = clampf((REEL_OUT.y - at) / maxf(ac.stun - REEL_BACK, Sim.DT), 0.05, 2.0)
		else:
			fv.ap.speed_scale = clampf((fv._clip_len("stagger") - at) / maxf(ac.stun, Sim.DT), 0.5, 2.0)
		if dt > 0.0 and at > REEL_OUT.x * 0.5 and fv.rig != null and fv.rig.active and not (hit_stop != null and hit_stop.held):
			var on := clampf(ac.stun / REEL_BACK - 1.0, 0.0, 1.0) * dt
			var hits := fv.rig.hits
			fv.rig.land_v -= REEL_SINK * FighterAnimRig.LAND_W * FighterAnimRig.LAND_W * on
			hits.torso_v += HitReactor.tip_axis(Vector3(0, 0, 1)) * REEL_FOLD * HitReactor.W_TORSO * HitReactor.W_TORSO * on
			hits.arm_l_v += Vector3(0, 0, REEL_ARMS * HitReactor.W_ARM * HitReactor.W_ARM * on)
			hits.arm_r_v -= Vector3(0, 0, REEL_ARMS * HitReactor.W_ARM * HitReactor.W_ARM * on)
			hits.awake = true


## Free again, or struck while he stood open: the body belongs to FighterView again.
func _let_go_reels() -> void:
	for id: int in _reeling.keys():
		var a := world.get_actor(id)
		if a != null and a.stun > 0.0 and a.stun_kind == "rebuff":
			continue
		_reeling.erase(id)
		var fv: FighterView = fighters.get(id, null)
		if fv != null and fv._one_shot == "stagger":
			fv.play_one_shot("", 0.0)


## Shards standing in a disc across the blow, driven out and through.
func _shatter_guard(at: Vector3, dir: Vector3, element: int, floor_y: float) -> void:
	var f := _fields()
	if f == null:
		return
	var c := UiStyle.element_color(element)
	var tint := Color(c.r * c.r, c.g * c.g, c.b * c.b) * 1.25        # deeper than on the interface: it stands against pale stone
	f.flash(ImpactFX.BLOCK, at, dir, 0.95, 0.26, tint, 2.2)
	var kind := VfxFields.HOT if element == Sim.Element.FIRE else VfxFields.ICE      # splinters with a light of their own
	for ring: Vector3 in [Vector3(0.14, 5.0, 0.085), Vector3(0.36, 11.0, 0.070), Vector3(0.54, 12.0, 0.052)]:    # radius, how many, size
		var n := f.amount(ring.y)
		var turn := f.rng.randf() * TAU
		for i in n:
			var o := dir.cross(Vector3.UP).normalized().rotated(dir, turn + TAU * i / n)
			f.chip(kind, at + o * ring.x, o * (1.6 + 3.4 * ring.x + 1.2 * f.rng.randf()) + dir * (1.4 * f.rng.randf()) + Vector3(0, 1.1, 0),
				ring.z * f.rng.randf_range(0.8, 1.25), 0.85 + 0.5 * f.rng.randf(), tint * f.rng.randf_range(0.85, 1.2), floor_y, 9.0 + 8.0 * f.rng.randf())
	f.hard_sparks(at, (dir + Vector3.UP * 0.4).normalized(), 10.0, 5.0, tint.lightened(0.35), floor_y, 1.2, 2.4)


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
	if text != "" and hud and hud.has_method("toast"):
		hud.call("toast", text)


## A quick strike announced: the body gathers itself, and their element grows where it will come from until the blow falls:
## a flame in the hand, a ring of water round it, pale air wound round the body. The sound is CombatCues'. Let go the moment
## the fighter does anything else.
func _announce(a: int, move: String, secs: float) -> void:
	var fv: FighterView = fighters.get(a, null)
	if fv == null:
		return
	if _readied.has(a):
		_drop_cue(_readied[a])
	fv.play_one_shot(READY[move], secs + 0.1)
	var q := {"move": move, "t": 0.0, "secs": maxf(secs, 0.05), "node": null, "emit": 0.0}
	match move:
		"flare":
			q.node = _hold("fire_charge")
			_call(_fx("ember"), "play", [_hand(a), Vector3.UP, 0.35, _floor(_apos(a)), false])
		"lash":
			q.node = views.water() if views else null
			_call(_fx("splash"), "play", [_hand(a), Vector3.UP, 0.25, _floor(_apos(a)), false])
		"gust":
			q.node = _wind_trail(0.42, SWIRL_TINT, 0.85)
			_floor_dust(world.get_actor(a).pos, Vector3.UP, 0.5)
	_readied[a] = q


func _wind_trail(width: float, tint: Vector3, opacity: float) -> Node:
	var tr := _hold("glide_trail") as GlideTrailFX
	if tr != null:
		tr.set_width(width)
		tr._mat.set_shader_parameter("tint", tint)
		tr._mat.set_shader_parameter("opacity", opacity)
		tr.begin(null)
	return tr


## Every frame of the announcement.
func _update_cues(dt: float) -> void:
	for a: int in _readied:
		var q: Dictionary = _readied[a]
		var ac := world.get_actor(a)
		var fv: FighterView = fighters.get(a, null)
		if ac == null or fv == null:
			continue
		q.t = float(q.t) + dt
		var t := float(q.t)
		var secs := float(q.secs)
		var k := clampf(t / secs, 0.0, 1.0)
		if t > secs + 0.1:
			_drop_cue(q)                    # they kept the blow back
			continue
		if fv.ap != null and fv._cur == READY.gust and fv._one_shot_t > 0.0 and dt > 0.0:
			# This clip is the strike itself: only its coil belongs here, wound up and held until the button goes down.
			var left := FighterView.GUST_WINDUP - fv.ap.current_animation_position
			fv.ap.speed_scale = clampf(left / maxf(secs * COIL_BY - t, dt), 0.0, 2.0)
		if fv.rig != null and fv.rig.active:
			var on := smoothstep(0.0, 0.4, k)
			fv.rig.land_v -= READY_CROUCH * FighterAnimRig.LAND_W * FighterAnimRig.LAND_W * on * dt
			fv.rig.hits.pelvis_v.z -= READY_BACK * HitReactor.W_PELVIS * HitReactor.W_PELVIS * on * dt
			fv.rig.hits.awake = true
		var n: Node = q.node
		if n == null or not is_instance_valid(n):
			continue
		match String(q.move):
			"flare":
				(n as Node3D).global_position = _hand(a)
				n.call("set_charge", lerpf(0.25, 1.0, k))
			"lash":
				_water_ring(n, _hand(a), ac.forward(), t, k)
			"gust":
				_air_swirl(n as GlideTrailFX, ac.pos, t, k)


## Water running round the fist in a widening loop, on edge toward whoever it is meant for.
func _water_ring(n: Node, at: Vector3, fwd: Vector3, t: float, k: float) -> void:
	var side := fwd.cross(Vector3.UP)
	var pts := PackedVector3Array()
	var r := lerpf(0.20, 0.50, k)
	for i in WaterBody.N:
		var u := float(i) / (WaterBody.N - 1)
		var ang := u * TAU * lerpf(0.5, 0.94, k) - t * 13.0
		pts.append(at + (side * cos(ang) + Vector3.UP * sin(ang)) * r + fwd * 0.12 * sin(ang * 2.0))
	(n as WaterBody).pose(pts, RING_KG * lerpf(0.5, 2.6, k), lerpf(0.10, 0.20, k), fwd)
	(n as WaterBody).show_at(1.0)


## Pale air wound round the body from the feet up, faster and tighter as it goes.
func _air_swirl(n: GlideTrailFX, feet: Vector3, t: float, k: float) -> void:
	var f := _fields()
	for i in 3:
		var s := t - 0.005 * (2 - i)
		var ang := s * 17.0
		var r := lerpf(0.80, 0.50, k)
		n.push(feet + Vector3(cos(ang) * r, lerpf(0.25, 1.45, k) + 0.12 * sin(ang * 0.5), sin(ang) * r))
	if f != null:
		for i in f.amount(2.0):
			var ang := f.rng.randf() * TAU
			var o := Vector3(cos(ang), 0.0, sin(ang))
			f.puff(VfxFields.STEAM, feet + o * lerpf(0.85, 0.55, k) + Vector3(0, 0.15 + 1.3 * f.rng.randf(), 0), o.cross(Vector3.UP) * -3.2 - o * 1.0 + Vector3(0, 0.6, 0), 0.06, 0.20, 0.24,
				Color(SWIRL_TINT.x, SWIRL_TINT.y, SWIRL_TINT.z), 0.30, 2.0, 0.1, feet.y, 0.0, 0.0, 0.16)


func _drop_cue(q: Dictionary) -> void:
	var n: Node = q.node
	q.node = null
	if n == null or not is_instance_valid(n):
		return
	if n is GlideTrailFX:
		(n as GlideTrailFX).end()           # thins out, then goes back by itself
	elif views and views.pool:
		views.pool.release(n)


## A little of their element at a fighter's hands (a rival's entrance). For the eye only.
func flourish(a: int, element: int) -> void:
	if world == null or world.get_actor(a) == null:
		return
	match element:
		Sim.Element.FIRE:
			_call(_fx("fire_burst"), "play", [_hand(a), Vector3.UP, 0.7, 0.5, _floor(_apos(a))])
			_call(_fx("ember"), "play", [_hand(a), Vector3.UP, 0.8, _floor(_apos(a)), false])
		Sim.Element.WATER:
			_call(_fx("splash"), "play", [_hand(a), Vector3.UP, 0.4, _floor(_apos(a)), false])
		_:
			_floor_dust(world.get_actor(a).pos, Vector3.UP, 0.9 if element == Sim.Element.EARTH else 0.6)


func _let_go_ready() -> void:
	for id: int in _readied.keys():
		var a := world.get_actor(id)
		var fv: FighterView = fighters.get(id, null)
		if a == null or fv == null:
			_drop_cue(_readied[id])
			_readied.erase(id)
		elif a.action != null or a.stun > 0.0:
			var q: Dictionary = _readied[id]
			if q.node is WaterBody and a.action != null and a.action.id == "water_attack" and not _lances.has(id):
				_lances[id] = q.node                 # the ring round the fist is the water of the blow
				q.node = null
			_drop_cue(q)
			_readied.erase(id)
			if fv._one_shot in READY.values():
				fv.play_one_shot("", 0.0)


func handle(events: Array[Dictionary]) -> void:
	_batch = events
	if not _readied.is_empty():
		_let_go_ready()
	if not _reeling.is_empty():
		_let_go_reels()
	for e in events:
		_event(e)
		court.event(e)
		_small_things(e)


func _event(e: Dictionary) -> void:
	var a: int = e.get("actor", -1)
	match String(e.type):
		"hit":
			var big := Impact.big(e)
			audio.play("hit_heavy" if big else "hit_light", _apos(a))
			if e.get("kind", "") == "lava":
				audio.play("lava_splat", _apos(a))
				_call(_fx("ember"), "play", [_apos(a), Vector3.UP, 1.0, _floor(_apos(a))])
			var im := _fx("impact") as ImpactFX
			if im:
				var at := _apos(a)
				var hd := _blow_dir(e, at)
				if e.get("kind", "") == "water":
					_drip[a] = maxf(_drip.get(a, 0.0), RUN_OFF_S * 0.8)
					_water_hit(e, at, hd)
				else:
					im.hit(at - Vector3(hd.x, 0.0, hd.z) * 0.22, hd, float(e.get("damage", 6.0)), _hit_element(e), _floor(at))
			if e.get("kind", "") == "water":
				big = false                                    # wet stone gives no dust
			if big and world.get_actor(a) and world.get_actor(a).grounded:
				_floor_dust(world.get_actor(a).pos, Vector3.UP, 0.7)
			_shake(0.6 if big else 0.25)
			if e.get("result", "") == "knockdown":
				audio.play("knockdown", _apos(a))
		"block":
			var full := Impact.full(e)                       # a guard under a heavy blow: louder and lower than under a tap
			audio.play("block", _apos(a) if a >= 0 else _bpos(e.get("body", -1)), lerpf(-1.5, 3.0, full), 0.04, lerpf(1.10, 0.84, full))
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
			if e.get("kind", "") == "fire_water":
				audio.play("steam_hiss", _apos(a))
			if a == player_id and settings and (settings.slowmo_assist or not settings.reduced_motion):
				# A beat to see it land: it begins when the hold (HitStop) lets go. The setting makes it longer.
				_slowmo = 0.22 if settings.slowmo_assist else PERFECT_BEAT
			var fv: FighterView = fighters.get(a, null)
			if fv and world.get_actor(a) and world.get_actor(a).action != null and world.get_actor(a).action.id == "guard" and world.get_actor(a).wall_body < 0:
				fv.play_one_shot("deflect", 0.3)
		"evaded":
			_gone_past(e, a)
			if a == player_id and hud:
				hud.call("flash", "evade")
		"slam":
			audio.play("body_slam", e.at + Vector3(0, 1.0, 0), lerpf(-4.0, 1.5, Impact.power(e)))
			_wall_dust(e)
		"charge_full":
			_haptic("ready", a)
		"intercept":
			audio.play("block", _bpos(e.body), -4.0)
			_haptic("light", a)
		"control_won":
			if e.get("verb", "") in ["seize", "magma_grip", "acquire"]:
				audio.play("stone_rip", _bpos(e.body), -6.0)
			elif e.get("verb", "") == "seize_ice":
				audio.play("freeze", _bpos(e.body), -4.0)
		"turned":
			# Their matter is mine now. Sending it back has its own sound and flash (perfect_deflect, deflect); a catch has these.
			if e.get("verb", "") == "catch":
				audio.play("deflect", _apos(a), -2.0)
				_haptic("deflect", a)
				var got := world.get_body(int(e.get("body", -1)))
				if got != null and got.is_water():
					_frost(got.pos)
		"control_fail":
			if e.get("reason", "") == "mass":
				audio.play("control_lost", _apos(a))
				_haptic("lost_control", a)
				if a == player_id:
					_toast(UiText.TOO_HEAVY)
		"control_lost":
			audio.play("control_lost", _bpos(e.body))
			_haptic("lost_control", a)
			if a == player_id:
				_toast(UiText.lost_hold(e))
		"insufficient":
			if a == player_id:
				audio.ui("challenge_fail", -8.0)
				_toast(UiText.refused(e))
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
				audio.play("whoosh_heavy", _bpos(e.body), -2.0)        # and it cracks loose (CombatCues); it froze while it was held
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
			var wv: Node = views.view_of(int(e.body)) if views else null
			var p: Vector3 = (wv as Node3D).global_position if wv is Node3D else _bpos(e.body)      # (the body is gone by now)
			audio.play("wall_crumble", p)
			if wv is EarthWallView:
				(wv as EarthWallView).burst(court.was_sent(int(e.body)))
				_over_the_kerb(p, (wv as Node3D).global_basis.x)
			WorldForce.push(p, 0.9, 0.3, 6.0)
		"cover_hit", "cover_break":
			_cover_told(e)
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
					if not _batch.any(func(x: Dictionary) -> bool: return x.type == "launch" and x.get("kind", "") == "ice"):
						audio.play("freeze", p)
					_frost(p)
				"water":
					audio.play("ice_melt_drip", p)
					# The melted ice slumps into a puddle (often merging into one nearby).
					_call(_fx("splash"), "play", [p, Vector3.UP, 0.35, _floor(p), false])
				"puddle":
					if _from_a_ride(world.get_body(e.body)):
						return                             # it ran out from under the feet of a rider: his wave shows that, and has its own sound
					audio.play("water_splash", p, -4.0)
					# (broken on somebody it runs down them and on along the floor: WaterBody)
					var broke := _batch.any(func(x: Dictionary) -> bool: return x.type in ["hit", "block"] and x.get("kind", "") == "water")
					if not broke:
						_call(_fx("splash"), "play", [p, Vector3.UP, 0.75, _floor(p), false])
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
			var who: FighterView = fighters.get(a, null)
			var o := who.release_point("fire_release") if who != null and e.get("heavy", false) else _hand(a)
			var stop := flame_stop(a, o, dir, float(e.range), _batch)
			_call(_fx("fire_burst"), "play", [o, dir, float(stop.length), 1.0 if e.get("heavy", false) else 0.6, _floor(o), stop.normal])
			if stop.guard == "water":
				_contact_steam(o + dir * float(stop.length), stop.normal)
			_scorch_floor(o, dir, float(stop.length), e.get("heavy", false))
			WorldForce.push(o + dir * float(stop.length) * 0.6, 0.8 if e.get("heavy", false) else 0.4, 0.0, 5.0 if e.get("heavy", false) else 3.5)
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
				if last.y - _floor(last) < 0.6:          # one that ends in a wall or in the air leaves the floor alone
					_floor_mark("scorch", Vector3(last.x, _floor(last), last.z), 0.40, 12.0, Color.WHITE, 0.9, 0.6)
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
			if e.has("whirl"):
				_whirl(e, o3, gf)
			elif heavy:
				_call(_fx("air_push"), "play", [o3, gd, 2.2, rng * 1.15, gf])
				var ga := world.get_actor(a)
				if ga and ga.grounded:
					_floor_dust(ga.pos + gd * 0.6, (gd + Vector3.UP).normalized(), 1.2)
			else:
				_call(_fx("air_push"), "play", [o3, gd, 0.85, rng * 0.85, gf])
			audio.play("air_gust" if heavy else "air_push", o3)
			WorldForce.push(o3 + gd * 0.3, 1.5 if heavy else 0.9, 0.5 if heavy else 0.25, 10.0 if heavy else 6.5)
		"whirl_out":
			var wp := _ground(e.at)
			audio.play("steam_hiss", e.at, 2.0)
			_call(_fx("steam"), "play", [Vector3(e.at.x, maxf(e.at.y, wp.at.y + 0.1), e.at.z), 0.75 if e.why == "met" else 0.45])
		"disperse":
			pass
		"lash":
			audio.play("water_whip", _apos(a))
			_whip(a, e)
			# it wets the floor where it comes down; if it strikes somebody it comes down off them (WaterBody), and nothing springs up between their feet
			if not _batch.any(func(x: Dictionary) -> bool: return x.type in ["hit", "block"] and x.get("kind", "") == "water" and int(x.get("attacker", -1)) == a):
				var wet := _ground(_apos(a) + (e.dir as Vector3) * float(e.range) * 0.8)
				_call(_fx("splash"), "play", [wet.at, Vector3.UP, 0.5, wet.at.y, wet.on == "stone"])
		"shield":
			audio.play("water_splash", _apos(a), -6.0)
		"draw_water":
			_draw_stream(a, e.get("at", _apos(a)))
		"evade":
			audio.play("dash_air" if e.get("dash", false) else "evade_whoosh", _apos(a))
			_push_off_feet(a, e.get("dir", Vector3.ZERO), 0.35 if e.get("dash", false) else 0.22)
			if e.get("dash", false) and world.get_actor(a) != null and world.get_actor(a).grounded:
				_ride_starts(a, Sim.Element.AIR, e.get("dir", Vector3.ZERO))       # the air that throws him is the air that carries a rider
		"ride":
			_ride_starts(a, int(e.element), e.dir)
		"ride_end":
			_ride_ends(a)
		"freeze", "ice_crack", "ice_gone", "feet_frozen":
			_ice_told(e)
		"updraft":
			audio.play("air_gust", _apos(a), -4.0)
			_updraft(world.get_actor(a).pos)
			WorldForce.push(_apos(a), 0.7, 0.2, 5.0)
		"land":
			if float(e.get("speed", 0.0)) > 3.0:
				var down: Vector3 = world.get_actor(a).pos
				if _ground(down).on != "water":             # there the splash is all there is to hear (CombatCues)
					audio.play("land", down)
				if _ground(down).on == "water":
					_plunge(down, BODY_KG, float(e.speed) * 0.8)
				else:
					_floor_dust(down, Vector3.UP, clampf(float(e.speed) / 11.0, 0.35, 1.2))
		"element":
			if a == player_id:
				audio.ui("element_" + ["earth", "water", "fire", "air"][int(e.element)])
		"reform":
			_floor_dust(_bpos(e.body), Vector3.UP, 0.6)
		"stagger":
			if e.get("kind", "") == "knockdown":
				falling(world.get_actor(a))
			if e.get("kind", "") == "guard_break":
				_guard_broken(e, a)
			if e.get("kind", "") == "rebuff":
				_thrown_off(a)
		"burn":
			audio.play("fire_ignite", _apos(a), -6.0)
		"conversion_interrupted":
			audio.play("control_lost", _bpos(e.body), -4.0)
		"reserve_full":
			if a == player_id:
				_toast(UiText.RESERVE_FULL)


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
## A cyclone that carries fire or water: from where it took it up to where the blow ends. One that comes back begins at the guard.
func _whirl(e: Dictionary, o: Vector3, floor_y: float) -> void:
	var fire: bool = e.whirl == "fire"
	var gd: Vector3 = e.dir
	var from: Vector3 = o + gd * 0.5 if e.get("returned", false) else e.from
	var end := o + gd * float(e.range) * (1.0 if e.get("broken", false) else WhirlFX.OUT)
	var there := _ground(from)
	var whom := Vector3.INF
	for x: Dictionary in _batch:
		if x.type in ["hit", "block"] and int(x.get("attacker", -1)) == int(e.actor) and x.get("kind", "") == e.whirl and world.get_actor(int(x.actor)) != null:
			whom = world.get_actor(int(x.actor)).pos
	var up: WhirlFX = court.risen(int(e.actor), e.whirl) if not e.get("returned", false) else null
	_call(up if up != null else _fx("whirl"), "play", [e.whirl, from, end, _floor(end), 0.20 if e.get("broken", false) else WhirlFX.LIVE, 0.12 if e.get("returned", false) else 0.0, whom])
	if fire:
		_call(_fx("ember"), "play", [Vector3(from.x, from.y + 0.15, from.z), Vector3.UP, 1.2, there.at.y])
	else:
		_call(_fx("splash"), "play", [Vector3(from.x, there.at.y + 0.03, from.z), Vector3.UP, 1.0, there.at.y, false])
	audio.play("fire_release" if fire else "water_splash_big", from.lerp(end, 0.5), -1.0)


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
	if not _on_stone(at, 0.8 * k):
		return
	_floor_mark("crack", at, b.radius * 3.6, 18.0, VfxFields.DUST_TINT, 0.95, 0.0, 0.10)
	_floor_mark("crater", at, b.radius * 2.3, 18.0, Color(0.27, 0.24, 0.20), 1.0)
	f.chip_burst(VfxFields.CLOD, at, Vector3.UP, 15.0 * k, 3.3, 0.050 * k, Color(0.25, 0.215, 0.17), at.y, 0.75)
	f.chip_burst(VfxFields.STONE, at, Vector3.UP, 7.0 * k, 3.0, 0.040 * k, VfxFields.ROCK_TINT * 1.5, at.y, 0.95)
	f.dust_burst(at, Vector3.UP, 0.95 * k)
	for i in f.amount(5.0):     # pulled up after the stone: drawn out, gone before it could hang at the height of a head
		var o := f.in_disc(Vector3.UP)
		f.puff(VfxFields.DUST, at + o * b.radius * 0.8, o * 0.5 + Vector3(0.0, 1.0 + 1.1 * f.rng.randf(), 0.0), 0.08, 0.34 * k, 0.60, VfxFields.DUST_TINT, 0.24, 2.8, -0.7, at.y, f.rng.randf_range(-0.8, 0.8), 0.0, 0.30)


## The shove that sends a stone off: a burst of its own dust left behind in the air.
func _push_off(id: int) -> void:
	var f := _fields()
	var b := world.get_body(id)
	if f == null or b == null or not b.is_stone():
		return
	var d := b.vel.normalized() if b.vel.length() > 1.0 else Vector3.FORWARD
	# a ring of thin streamers that opens as wide as it is far behind him, not a ball in the air where the hand was: small at birth, thin, soon over, sinking
	var many := f.amount(9.0)
	var turn := f.rng.randf() * TAU
	var u := d.cross(Vector3.UP).normalized() if absf(d.y) < 0.95 else Vector3.RIGHT
	var v := u.cross(d)
	for i in many:
		var a := turn + TAU * (i + 0.6 * f.rng.randf()) / many
		var o := u * cos(a) + v * sin(a)
		var far := f.rng.randf()
		f.puff(VfxFields.DUST, b.pos - d * b.radius * (0.5 + 0.6 * far) + o * b.radius * 0.75, o * f.rng.randf_range(1.8, 3.4) + d * lerpf(3.2, 0.4, far), b.radius * 0.22, b.radius * f.rng.randf_range(0.9, 1.5), 0.34 + 0.24 * f.rng.randf(),
			VfxFields.DUST_TINT, 0.20, 3.8, -0.35, -1000.0, f.rng.randf_range(-0.8, 0.8), 0.0, 0.35)
	f.chip_burst(VfxFields.STONE, b.pos - d * b.radius * 0.7, (Vector3.UP * 0.6 - d).normalized(), 6.0, 2.0, 0.024, VfxFields.ROCK_TINT * 1.5, _floor(b.pos), 1.0)


## What the ground under `p` is made of ("stone", "metal", "water") and how high its surface lies there, the water's included.
func _ground(p: Vector3) -> Dictionary:
	var y := _floor(p)
	var on := world.arena.surface_at(p.x, p.z, y) if world and world.arena else "stone"
	return {"on": on, "at": Vector3(p.x, world.arena.pool_level if on == "water" else y, p.z)}


## Something strikes the ground at `p` with strength 0..2. On water it throws up a crown and a ring, on metal sparks: that is all
## there is to see, and the answer is false. True on stone: dust, chips and marks are the caller's.
func _on_stone(p: Vector3, strength: float) -> bool:
	var g := _ground(p)
	var f := _fields()
	if g.on == "stone" or f == null:
		return g.on == "stone"
	var at: Vector3 = g.at
	if g.on == "water":
		_splash(at, strength)
	else:
		f.hard_sparks(at + Vector3(0, 0.02, 0), Vector3.UP, 4.0 + 8.0 * strength, 3.4 + 1.6 * strength, Color(1.0, 0.80, 0.50), at.y, 1.5, 2.4)
		f.chip_burst(VfxFields.STONE, at, Vector3.UP, 2.0 + 5.0 * strength, 2.4, 0.026, VfxFields.ROCK_TINT * 1.5, at.y, 1.1)
	return false


## The surface of the pool broken at `at`: a crown, and a low ring of water running out over the surface from it.
func _splash(at: Vector3, strength: float) -> void:
	var f := _fields()
	if f == null:
		return
	WorldForce.push(at, 0.0, clampf(strength * 0.9, 0.18, 1.5), 6.0)
	_call(_fx("splash"), "play", [at, Vector3.UP, clampf(strength, 0.12, 1.5), at.y, false])
	var turn := f.rng.randf() * TAU
	var many := f.amount(9.0 + 12.0 * strength)
	for i in many:
		var a := turn + TAU * (float(i) + 0.5 * f.rng.randf()) / many
		var o := Vector3(cos(a), 0.0, sin(a))
		f.drop(VfxFields.WATER, at + o * (0.10 + 0.10 * strength), o * (1.1 + 1.0 * strength) + Vector3(0, 0.55 + 0.5 * strength * f.rng.randf(), 0),
			0.012 + 0.014 * strength * f.rng.randf(), 0.7, Color(0.80, 0.92, 0.98), 0.9, at.y)
		if i % 3 == 0:
			f.puff(VfxFields.STEAM, at + o * 0.16 + Vector3(0, 0.02, 0), o * (0.9 + 1.1 * strength), 0.05, 0.16 + 0.16 * strength, 0.45, Color(0.90, 0.95, 0.98), 0.11, 2.6, 0.0, at.y)


## A mark on the floor, no larger than the piece of floor it lies on; none on water or metal.
func _floor_mark(kind: String, at: Vector3, radius: float, life: float, tint: Color, alpha: float = 1.0, glow_life: float = 0.0, grow: float = 0.0,
		yaw: float = INF, delay: float = 0.0) -> void:
	var f := _fields()
	if f == null or _ground(at).on != "stone":
		return
	var r := world.arena.floor_room(at, radius)
	if r >= MARK_MIN:
		f.mark(kind, at, r, life, Vector3.UP, tint, alpha, glow_life, grow, yaw, delay)


## Dust kicked up by a body: feet, a fall, a wind along the floor. Off stone it is a splash or a few sparks.
func _floor_dust(p: Vector3, n: Vector3, strength: float) -> void:
	if _on_stone(p, strength * 0.7):
		_call(_fx("dust_puff"), "play", [p, n, strength])


## A projectile striking the arena: the simulation says where, on which face, and which way it came.
func _impact(e: Dictionary) -> void:
	var f := _fields()
	var b := world.get_body(int(e.body))
	if f == null or b == null:
		return
	var k := clampf(float(e.mass) / 30.0, 0.35, 1.5) * clampf(float(e.speed) / 12.0, 0.5, 1.2)
	if not b.is_stone():
		return
	var at: Vector3 = e.get("at", b.pos)
	var n: Vector3 = e.get("normal", Vector3.ZERO)
	var came: Vector3 = e.get("dir", Vector3.DOWN)
	var ground := n.y > 0.5
	var fy := at.y if ground else _floor(at + n * 0.1)
	if ground and _ground(at).on == "water":
		if not _sunk.has(b.id):                    # else it went in a moment ago (_update_wade)
			_sunk[b.id] = 0.0
			_plunge(at, float(e.mass), float(e.speed))
		return
	if ground and not _on_stone(at, 0.45 + 0.8 * k):
		return
	var marked := n != Vector3.ZERO
	if not marked:
		n = -Vector3(came.x, 0.0, came.z).normalized() if absf(came.y) < 0.99 else Vector3.UP       # only which way it flies back
	# Chips and dust leave on the free side, a little the way the stone was going.
	var off := (n + 0.45 * came.bounce(n)).normalized()
	var hot := Thermal.heat01(b) > 0.4
	f.dust_burst(at + n * 0.03, n, 0.5 + 0.8 * k)
	if k > 0.6:
		WorldForce.push(at, 0.55 * k, 0.0, 4.5)
	f.chip_burst(VfxFields.HOT if hot else VfxFields.STONE, at + n * 0.04, off, 9.0 + 9.0 * k, 3.0 + 1.6 * k, 0.040 + 0.016 * k, VfxFields.ROCK_TINT * 1.45, fy, 1.1)
	f.hard_sparks(at + n * 0.03, off, 5.0 * k, 5.0, Color(1.0, 0.76, 0.42), fy, 1.1, 2.2)
	if ground:
		_floor_mark("crack", at, b.radius * (2.2 + k), 17.0, VfxFields.DUST_TINT, 0.95)
		_floor_mark("dust", at, b.radius * (3.0 + k), 8.0, Color(0.58, 0.51, 0.41), 0.5, 0.0, 0.3)
	elif marked:
		var room := float(e.get("room", 0.0))
		if room >= MARK_MIN:
			f.mark("crack", at + n * 0.01, minf(b.radius * (2.2 + k), room), WALL_MARK_S, n, VfxFields.DUST_TINT, 0.95)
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
	var g := _ground(p)
	if g.on == "water" and p.y - float(g.at.y) < 0.5:
		_splash(g.at, 0.35 * k)
	elif g.on == "stone":
		_floor_mark("frost", Vector3(p.x, fy, p.z), 0.55 * k, 12.0, Color(0.70, 0.82, 0.88), 0.85, 0.0, 0.25)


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
	_floor_mark("scorch", Vector3(end.x, _floor(end), end.z), 0.85, 14.0, Color.WHITE, 0.75, 0.7, 0.0, INF, 0.12)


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
		var kind := String(tr.kind)
		if float(tr.t) >= float(tr.dur) or not is_instance_valid(n):
			if is_instance_valid(n):
				if kind != "lash":      # (BodyViews looks after the water of a lash until it has fallen)
					views.pool.release(n)
			_transient.remove_at(k)
			continue
		if kind == "lash":
			(n as WaterBody).hand_at = _hand(tr.actor)
			continue
		if kind == "pass":
			_draw_pass(n as GlideTrailFX, tr)
			continue


## Drawing water: BodyViews shows it climb; here is what the surface it leaves does. Reported every 8 ticks while water flows.
func _draw_stream(a: int, at: Vector3) -> void:
	var tr: Dictionary = _draws.get(a, {"last": -100})
	var fresh := world.tick - int(tr.last) > 20
	if fresh or world.tick - int(tr.push) >= 24:
		tr.push = world.tick
		if _ground(at).on == "water":
			WorldForce.push(at, 0.0, 0.6 if fresh else 0.3, 5.0)
		if fresh:
			_call(_fx("splash"), "play", [at, Vector3.UP, 0.22, at.y, false])
	tr.last = world.tick
	_draws[a] = tr


## The foot that shoves the body aside or forward leaves a small puff behind it; in the pool it throws water.
func _push_off_feet(a: int, dir: Vector3, strength: float) -> void:
	var ac := world.get_actor(a)
	if ac == null:
		return
	var at := ac.pos
	if not ac.grounded:                              # thrown by the wind close over the floor: the push reaches what lies there
		at.y = world.arena.ground_height(at.x, at.z, at.y)
		strength *= 1.0 - (ac.pos.y - at.y) / GLIDE_WAKE_M
	if strength > 0.02:
		_floor_dust(at, (Vector3.UP - dir * 0.8).normalized(), strength)


## This body goes down now: what it does to the floor comes when it arrives there.
func falling(a: ActorState) -> void:
	if a != null and not _falls.has(a.id):
		_falls[a.id] = world.tick + FALL_TICKS


## A thrown body meets the floor (FighterView's fall clip): dust or water under it.
func _body_down(a: ActorState) -> void:
	if a.health <= 0.0:
		Haptics.play("body_down")          # the end of a round is felt twice, whoever lies there
	if _ground(a.pos).on == "water":
		audio.play("water_splash", a.pos)
		_plunge(a.pos, BODY_KG * 1.3, 5.5)              # flat, with all of him
	else:
		_floor_dust(a.pos, Vector3.UP, 0.8)


## An attack goes past a body that is not there any more: the rush of it by the ear, a hair of torn air along its way, and for the
## player a tick in the hand and the shortest of beats. One evade, one of each.
func _gone_past(e: Dictionary, a: int) -> void:
	var ac := world.get_actor(a)
	if ac == null or world.tick - int(_near.get(a, -NEAR_GAP)) < NEAR_GAP:
		return
	_near[a] = world.tick
	var ear := ac.chest() + Vector3(0, 0.35, 0)
	audio.play("near_miss", ear, 0.0 if a == player_id else -6.0)
	_haptic("near", a)
	if a == player_id and settings and not settings.reduced_motion and _slowmo <= 0.0:
		_slowmo = NEAR_BEAT
	var dir := _blow_dir(e, ear)
	dir = Vector3(dir.x, 0.0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.05 else ac.forward()
	var side := dir.cross(Vector3.UP)
	if Vector2(ac.vel.x, ac.vel.z).dot(Vector2(side.x, side.z)) > 0.0:
		side = -side                     # it goes by on the side he has just left
	var el := _hit_element(e)
	if el < 0:
		el = Sim.Element.AIR
	var look: Array = NEAR_LOOK[el]
	var tr := _wind_trail(NEAR_WIDE, look[0], look[1]) if el != Sim.Element.AIR else null       # (of wind one sees only what it carries)
	if tr != null:
		var q := {"node": tr, "t": 0.0, "dur": NEAR_S, "kind": "pass", "actor": a, "dir": dir, "side": side, "at": ear}
		_transient.append(q)
		_draw_pass(tr, q)
	_dragged_along(el, ear, dir, side)


## Where something that goes past `ear` is after `s` metres (0 = beside it): straight at the head, round it, and on behind it.
static func _past(ear: Vector3, dir: Vector3, side: Vector3, s: float) -> Vector3:
	var near := exp(-s * s / 0.45)
	return ear + dir * s + side * (0.10 + 0.40 * near) + Vector3(0, 0.10 * near - 0.05 * s, 0)


## The torn air itself: a stretch of that way, widest in its middle and nothing at both ends, that runs along it and thins out as it goes.
## A trail's points narrow and fade with their age, so each is given the age its place asks for.
func _draw_pass(n: GlideTrailFX, tr: Dictionary) -> void:
	var x := clampf(float(tr.t) / float(tr.dur), 0.0, 1.0)
	var mid := lerpf(-0.8, 1.5, x)
	n._count = GlideTrailFX.POINTS
	n._clock = maxf(n._clock, 1.0)
	for i in GlideTrailFX.POINTS:
		var u := 2.0 * i / (GlideTrailFX.POINTS - 1.0) - 1.0
		var full := (1.0 - u * u) * (1.0 - 0.75 * x * x)
		n._pos[i] = _past(tr.at, tr.dir, tr.side, mid + 0.5 * NEAR_LONG * u)
		n._stamp[i] = n._clock - n.max_age * clampf(1.0 - full, 0.0, 0.94)


## What comes with it, along the same way: drops, embers and flame, grit and dust, or rags of air and a leaf.
func _dragged_along(el: int, ear: Vector3, dir: Vector3, side: Vector3) -> void:
	var f := _fields()
	if f == null:
		return
	var fy := _floor(ear)
	for i in f.amount(12.0):
		var s := lerpf(-1.0, 0.9, f.rng.randf())
		var p := _past(ear, dir, side, s) + Vector3(f.rng.randfn(), f.rng.randfn(), f.rng.randfn()) * 0.07
		var v := (_past(ear, dir, side, s + 0.1) - _past(ear, dir, side, s)) * 10.0 * f.rng.randf_range(4.0, 8.0) + side * 0.6
		var late := maxf(0.0, s + 0.9) / 1.9 * NEAR_S * 0.7
		match el:
			Sim.Element.FIRE:
				f.spark(VfxFields.EMBER, p, v, 0.016 + 0.014 * f.rng.randf(), 0.30 + 0.25 * f.rng.randf(), VfxFields.EMBER_TINT, 2.6, 3.0, 1.0, fy, 0.2, late)
				if i % 2 == 0:
					f.flame(p, v * 0.9, 0.07, 0.15, 0.20, 1.0, 2.0, 0.2, 0.30, 0.2, late)
			Sim.Element.WATER:
				f.drop(VfxFields.WATER, p, v, 0.018 + 0.022 * f.rng.randf(), 0.5, Color(0.80, 0.92, 0.98), 0.95, fy, late)
			Sim.Element.EARTH:
				f.chip(VfxFields.STONE, p, v, 0.018 + 0.022 * f.rng.randf(), 0.8, VfxFields.ROCK_TINT * 1.5, fy, 14.0, late)
				if i % 2 == 0:
					f.puff(VfxFields.DUST, p, v * 0.6, 0.08, 0.24, 0.34, VfxFields.DUST_TINT, 0.34, 4.0, 0.0, fy, 0.0, late, 0.25)
			_:
				# torn rags of dust, two to a place, long in the way they fly: the only thing one sees of the wind
				for j in 2:
					f.puff(VfxFields.DUST, p + side * 0.05 * j, v * (1.0 - 0.35 * j), 0.10, 0.27, 0.40 + 0.14 * f.rng.randf(), f.dust_of(f.ground_at(ear)) * 1.25, 0.52, 3.2, 0.0, fy, 0.0, late * 0.6, 0.9)
				if i % 3 == 0:
					f.chip(VfxFields.LEAF, p, v * 0.7, 0.06, 0.9, f.leaf_tint(), fy, 9.0, late, 3.0)


## A body thrown against a wall. The blow is there on the tick of the contact: a hard flash where the back meets the stone, and chips off it to
## both sides. The dust comes out from behind the body, along the wall and down, below the shoulders: it never hides who was hit.
func _wall_dust(e: Dictionary) -> void:
	var f := _fields()
	if f == null:
		return
	var n := -(e.dir as Vector3).normalized()
	var foot: Vector3 = e.at
	var fy := _floor(foot + n * 0.2)
	var at := foot + Vector3(0, 0.95, 0) + n * 0.04
	var k := Impact.power(e)
	var along := n.cross(Vector3.UP).normalized()
	f.flash(ImpactFX.HIT, at + Vector3(0, -0.1, 0), n, 0.42 + 0.16 * k, 0.10, Color(1.0, 0.88, 0.68), 1.6)
	for side: float in [-1.0, 1.0]:
		var out := along * side
		var edge := at + out * 0.32                       # beside the body, not behind it: seen from the first frame
		f.chip_burst(VfxFields.STONE, edge, (out + n * 0.45 + Vector3.UP * 0.35).normalized(), 5.0 + 5.0 * k, 3.4 + 1.6 * k, 0.050, VfxFields.ROCK_TINT * 1.6, fy, 0.7)
		f.hard_sparks(edge, (out + n * 0.3).normalized(), 3.0 + 4.0 * k, 5.0, Color(1.0, 0.80, 0.50), fy, 0.8, 2.4)
		for i in f.amount(5.0 + 4.0 * k):
			var u := f.rng.randf()
			var p := foot + out * (0.16 + 0.12 * u) + n * 0.03 + Vector3(0, 0.35 + 0.65 * u, 0)
			f.puff(VfxFields.DUST, p, out * f.rng.randf_range(1.4, 3.2) + Vector3(0, -0.3 - 0.9 * f.rng.randf(), 0) + n * 0.25, 0.14, 0.34 + 0.14 * k, 0.45 + 0.30 * f.rng.randf(),
				VfxFields.DUST_TINT, lerpf(0.55, 0.30, u), 4.0, 0.0, fy)
	for i in f.amount(5.0):                          # grit running down the wall afterwards
		f.chip(VfxFields.STONE, foot + along * f.rng.randf_range(-0.5, 0.5) + n * 0.04 + Vector3(0, 0.5 + 0.6 * f.rng.randf(), 0), n * 0.3, 0.016 + 0.012 * f.rng.randf(), 1.0,
			VfxFields.ROCK_TINT * 1.5, fy, 10.0, 0.05 + 0.25 * f.rng.randf())


# ---------------------------------------------------------------- what carries a rider (RideFX)

func _ride_starts(a: int, element: int, dir: Vector3) -> void:
	var ac := world.get_actor(a)
	if ac == null or views == null or views.pool == null or dir.length() < 0.5:
		return
	var now := _rides.get(a, null) as RideFX
	if now != null and is_instance_valid(now) and now.riding and now.element == element:       # a dash goes on as a ride: the same whirl
		return
	_ride_ends(a)
	var old := _rides_of(true)
	for i in old.size() - TRACKS + 1:
		(old[i] as RideFX).hurry()
	var n := views.pool.get_fx("ride") as RideFX
	if n == null:
		return
	_rides[a] = n
	var fv: FighterView = fighters.get(a, null)
	n.begin(element, ac.pos if fv == null else fv.global_position, dir, world.arena, _fields().ground_at(ac.pos))
	if fv != null:
		n.wear(fv.skel)
	n._sunlit = _in_sun(ac.pos)
	n.sun(n._sunlit)
	if world.arena.in_pool(ac.pos.x, ac.pos.z):
		WorldForce.push(ac.pos, 0.0, 0.3, 4.0)


func _ride_ends(a: int) -> void:
	var n := _rides.get(a, null) as RideFX
	if n != null and is_instance_valid(n):
		n.end()
	_rides.erase(a)


func _from_a_ride(b: MatBody) -> bool:
	return b != null and b.origin.begins_with("waterskin:") and _rides.has(b.origin.get_slice(":", 1).to_int())


## Rides that are drawn, the oldest first; `over`: only those whose rider is off.
func _rides_of(over: bool) -> Array[Node]:
	var out: Array[Node] = []
	for n in views.pool.playing("ride"):
		if not (over and (n as RideFX).riding):
			out.append(n)
	return out


## On a ride, or thrown by the wind in a dash.
func _carried(ac: ActorState) -> bool:
	return Ride.on(ac) or (ac.action != null and ac.action.id == "air_dash" and ac.action.phase < ActionInst.P.RECOVERY)


func _update_rides(dt: float) -> void:
	for a: int in _rides.keys():
		var ac := world.get_actor(a)
		var n := _rides[a] as RideFX
		var fv: FighterView = fighters.get(a, null)
		if ac == null or n == null or not is_instance_valid(n) or not _carried(ac):       # (the rules tell the end of a ride, not that of a dash)
			_ride_ends(a)
			continue
		var at := fv.global_position if fv != null else ac.pos
		n.move(at, ac.action.data.dir, Vector2(ac.vel.x, ac.vel.z).length(), dt)
		if (world.tick + a) % 4 == 0:
			n.sun(_in_sun(ac.pos))
			n.over(_fields().ground_at(ac.pos))
		if n.element != Sim.Element.EARTH and world.arena.in_pool(ac.pos.x, ac.pos.z) and world.tick - int(_wakes.get(a, -99)) >= WAKE_TICKS:
			_wakes[a] = world.tick
			WorldForce.push(ac.pos, 0.0, 0.32, 3.5)


## Low over the floor a glide ploughs what lies on it: two lobes roll out to either side behind him, denser the lower he is; over the pool rings.
func _update_glides(dt: float) -> void:
	for a: int in fighters:
		var ac := world.get_actor(a)
		if ac == null or not ac.gliding:
			if _glides.has(a):
				_glides.erase(a)
				if ac != null and ac.grounded:
					_out_of_the_air(ac.pos)
			continue
		var floor_y := world.arena.ground_height(ac.pos.x, ac.pos.z, ac.pos.y)
		var low := 1.0 - (ac.pos.y - floor_y) / GLIDE_WAKE_M
		var go := Vector3(ac.vel.x, 0.0, ac.vel.z)
		var owed: float = _glides.get(a, 0.0)
		if low <= 0.0:
			_glides[a] = 0.0
			continue
		low = sqrt(low)
		var f := _fields()
		owed += (go.length() + 1.5) * dt * VfxFields.DENSITY[VfxMaterials.quality]
		var at := Vector3(ac.pos.x, floor_y, ac.pos.z)
		var dir := go.normalized()
		var side := dir.cross(Vector3.UP) if dir != Vector3.ZERO else Vector3.RIGHT
		if world.arena.in_pool(at.x, at.z):            # no dust there: the air presses rings into it, left and right in turn, and tears a fine spray off them
			at.y = world.arena.pool_level
			if world.tick - int(_wakes.get(a, -99)) >= WAKE_TICKS:
				_wakes[a] = world.tick
				WorldForce.push(at + side * (0.45 if world.tick / WAKE_TICKS % 2 == 0 else -0.45), 0.0, 1.15 * low, 3.6)
			while owed > 0.0:
				owed -= 0.12
				var s := 1.0 if f.rng.randf() < 0.5 else -1.0
				f.drop(VfxFields.WATER, at + side * (s * f.rng.randf_range(0.35, 0.75)) - dir * (0.5 * f.rng.randf()) + Vector3(0.0, 0.03, 0.0),
					side * (s * f.rng.randf_range(1.2, 2.6)) + go * 0.25 + Vector3(0.0, f.rng.randf_range(0.5, 1.5) * low, 0.0), 0.008 + 0.012 * f.rng.randf(), 0.6, Color(0.86, 0.94, 0.98), 0.9 * low, at.y)
			_glides[a] = owed
			continue
		var ground := f.ground_at(at)
		while owed > 0.0:
			owed -= 0.10
			var s := 1.0 if f.rng.randf() < 0.5 else -1.0
			var far := f.rng.randf()
			f.puff(VfxFields.DUST, at + dir * (0.45 - 0.7 * f.rng.randf()) + side * (s * (0.22 + 0.25 * far)) + Vector3(0.0, 0.05, 0.0),
				side * (s * (1.5 + 1.3 * far)) + go * 0.16 + Vector3(0.0, 0.45, 0.0), 0.17, 0.46 + 0.30 * f.rng.randf(), 1.0 + 0.7 * f.rng.randf(), f.dust_of(ground),
				(0.56 if ground != VfxFields.Ground.WET else 0.34) * low, 2.6, 0.06, floor_y, s * 1.6, 0.0, 0.08)
			if far > 0.88 and ground != VfxFields.Ground.WATER:
				f.chip(VfxFields.LEAF, at + side * (s * 0.4) + Vector3(0.0, 0.05, 0.0), side * (s * 1.4) + go * 0.3 + Vector3(0.0, 1.4 * low, 0.0), 0.05 + 0.03 * f.rng.randf(), 2.0, f.leaf_tint(), floor_y)
		_glides[a] = owed


## A glide sets him down: the air that carried him goes out over the floor, turning, and takes the dust along.
func _out_of_the_air(at: Vector3) -> void:
	var f := _fields()
	if world.arena.in_pool(at.x, at.z):
		WorldForce.push(at, 0.0, 0.6, 4.0)
		return
	var ground := f.ground_at(at)
	var n := f.amount(26.0)
	for i in n:
		var ang := TAU * float(i) / n * 2.0 + 0.35 * f.rng.randf()
		var out := Vector3(cos(ang), 0.0, sin(ang))
		var arm := 0.62 + 0.38 * sin(ang * 3.0)                       # (three arms, no ring)
		f.puff(VfxFields.DUST, at + out * (0.22 + 0.30 * float(i) / n) + Vector3(0.0, 0.06, 0.0), out * (2.1 * arm + 0.5) + Vector3(-out.z, 0.0, out.x) * 2.2 + Vector3(0.0, 0.3, 0.0),
			0.15, 0.40 + 0.26 * f.rng.randf(), 0.8 + 0.6 * f.rng.randf(), f.dust_of(ground), (0.58 if ground != VfxFields.Ground.WET else 0.34) * arm, 2.8, 0.06, at.y, -1.8, 0.05 * f.rng.randf(), 0.12)
	for i in f.amount(3.0):
		var out := f.in_disc(Vector3.UP)
		f.chip(VfxFields.LEAF, at + out * 0.3 + Vector3(0.0, 0.06, 0.0), out * 2.0 + Vector3(0.0, 1.3, 0.0), 0.05 + 0.03 * f.rng.randf(), 2.0, f.leaf_tint(), at.y)


# ---------------------------------------------------------------- ice one can walk on (IceFloorFX)

## The cover of the court is struck, cracks, breaks. The parts themselves, and the dust they raise, are RuinField's.
func _cover_told(e: Dictionary) -> void:
	var at: Vector3 = e.at
	var r := views.ruins() if views else null
	var me := world.get_actor(player_id)
	var near := clampf(1.3 - at.distance_to(me.pos) / 9.0, 0.0, 1.0) if me != null else 0.0
	if String(e.type) == "cover_hit":
		var k: float = e.k
		var cracks := int(e.stage) == 1 and float(e.wear) - k < Cover.CRACKED
		if views and views.pool and (k > 0.05 or world.tick % 45 == 0):
			var f := views.pool.fields
			var n: Vector3 = e.normal
			var dust := r.dust_tint() if r != null else VfxFields.DUST_TINT
			f.chip_burst(VfxFields.STONE, at + n * 0.05, (n + Vector3.UP * 0.35).normalized(), 4.0 + 26.0 * minf(k, 0.5), 2.4 + 2.0 * k, 0.045, r.chip_tint if r != null else RuinField.CHIP.lab, _floor(at), 0.8, -1.0, true)
			f.dust_burst(at + n * 0.06, n, 0.15 + 0.9 * minf(k, 0.6), dust)
		if k > 0.05 and int(e.stage) < 2:
			audio.play("stone_impact_small", at, -3.0 + 5.0 * minf(k, 0.5), 0.05, 0.88)
		if cracks:
			audio.play("cool_crack", at, 7.0, 0.04, 0.62)
			audio.play("stone_tumble", at, 1.0, 0.05, 0.95)
			if near > 0.3:
				_haptic("light", player_id)
		return
	audio.play("cool_crack", at, 9.0, 0.03, 0.55)
	audio.play("wall_crumble", at, 2.0, 0.03, 0.80)
	if r != null:
		r.heard = _cover_lands
	if near > 0.0:
		_haptic("heavy" if near > 0.45 else "block", player_id)
	_shake(0.20 + 0.25 * near)
	WorldForce.push(at, 1.3, 0.35, 7.0)


## A part of it comes down: a heavy one is a blow on the floor, the others tumble.
func _cover_lands(at: Vector3, volume: float, speed: float) -> void:
	var weight := clampf(volume * speed * 1.6, 0.0, 1.0)
	if weight > 0.45:
		audio.play("stone_impact_heavy", at, -6.0 + 6.0 * weight, 0.06, 1.1 - 0.2 * weight)
		_shake(0.16 * weight)
	else:
		audio.play("stone_impact_small", at, -5.0 + 6.0 * weight, 0.08, 0.9)


## What the walls of the court have standing in their niches, and its lanterns, feel what the fight throws at them (LooseField).
func _small_things(e: Dictionary) -> void:
	var l := _loose_field()
	if l == null:
		return
	var by := world.get_actor(int(e.get("actor", -1)))
	match String(e.type):
		"impact":
			var k := clampf(float(e.get("mass", 0.0)) / 40.0, 0.12, 1.5) * clampf(float(e.get("speed", 0.0)) / 11.0, 0.0, 1.4)
			l.blow(e.get("at", _bpos(e.body)), minf(k * 1.3, 1.9), 0.9 + 0.6 * minf(k, 1.3), e.get("dir", Vector3.ZERO))
		"shatter":
			l.blow(_bpos(e.body), clampf(float(e.get("mass", 2.0)) / 9.0, 0.4, 1.3), 1.2)
		"wave_blocked", "wave_drop":
			l.blow(_bpos(e.body), 0.8, 1.2)
		"wall_crumble":
			var v: Node = views.view_of(int(e.body)) if views else null
			l.blow((v as Node3D).global_position if v is Node3D else _bpos(e.body), 0.75, 2.2)
		"cover_break":
			l.blow(e.at, 0.7, 3.4)
		"slam":
			l.blow(e.at + Vector3(0.0, 0.9, 0.0), 0.35 + 0.5 * Impact.power(e), 1.7)
		"lightning":
			var pts: PackedVector3Array = e.path
			if e.get("blocked", false) or (e.get("hits", []) as Array).is_empty():
				l.blow(pts[pts.size() - 1], 1.15, 1.1)
		"flare":
			if by != null:
				l.gust(_hand(by.id), e.dir, 0.45 if e.get("heavy", false) else 0.2, float(e.range) + 0.8)
		"gust":
			if by != null:
				l.gust(by.pos + Vector3.UP, e.dir, 1.0 if e.get("heavy", false) else 0.6, float(e.range) + 1.2)
		"updraft":
			if by != null:
				l.gust(by.pos + Vector3.UP, Vector3.ZERO, 0.35, 3.0)


func _loose_field() -> LooseField:
	var place: Variant = views.get_parent().get("arena_view") if views != null and views.get_parent() != null else null
	var l: LooseField = (place as ArenaView).loose if place is ArenaView else null
	if l != null and not l.heard.is_valid():
		l.fields = views.pool.fields if views.pool else null
		l.spots = l.fields.spots if l.fields != null else null
		l.heard = func(nm: String, at: Vector3, db: float, pitch: float) -> void: audio.play(nm, at, db, 0.06, pitch)
	return l


func _the_ice() -> IceFloorFX:
	if _ice == null or not is_instance_valid(_ice):
		_ice = _hold("ice_floor") as IceFloorFX
		if _ice != null and world.arena != null:
			_ice.court(world.arena)
	return _ice


func _ice_told(e: Dictionary) -> void:
	var n := _the_ice()
	if n == null:
		return
	n.told(e)
	var why := String(e.get("why", ""))
	var at: Vector3 = e.at
	match String(e.type):
		"freeze":
			audio.play("freeze", at, -4.0)
		"ice_crack":
			audio.play("ice_crack", at, -5.0 + 5.0 * float(e.get("k", 0.5)))
		"feet_frozen":
			audio.play("freeze", at, 0.0, 0.04, 1.25)
		"ice_gone":
			if why == "weight":
				audio.play("ice_shatter", at)
				if world.arena.in_pool(at.x, at.z):
					audio.play("water_splash", at, -5.0)
					WorldForce.push(at, 0.0, 0.5, 5.0)
			elif why == "fire":
				audio.play("steam_hiss", at, -6.0)
				_contact_steam(at, Vector3.UP)


## Where the ice has to clasp whoever is held.
func _hold_feet(n: IceFloorFX) -> void:
	var feet := {}
	for a: int in n.holds():
		var fv: FighterView = fighters.get(a, null)
		var ac := world.get_actor(a)
		if fv == null or fv.rig == null or ac == null:
			continue
		var two: Array[Transform3D] = []
		for i in 2:                    # as the rig has set them down, not as the clip has them
			var at := fv.rig._ankles[i]
			var way := fv.rig._toes[i] * Vector3(1, 0, 1)
			way = way.normalized() if way.length() > 0.1 else ac.forward()
			two.append(Transform3D(Basis(way.cross(Vector3.UP), Vector3.UP, -way), Vector3(at.x, ac.pos.y, at.z)))
		feet[a] = two
	n.hold(feet)


func _update_ice(dt: float) -> void:
	if world.arena == null or (_ice == null and world.arena.sheets.is_empty()):
		return
	var n := _the_ice()
	if n == null:
		return
	_hold_feet(n)
	for a: int in fighters:
		var ac := world.get_actor(a)
		if ac != null and ac.grounded and not _rides.has(a):
			n.slide(a, ac.pos, ac.vel, dt)
	n.show_sheets(world.arena.sheets, dt)
	if not n.is_playing():
		views.pool.release(n)
		_ice = null


# ---------------------------------------------------------------- people in the pool, and what falls into it (WadeFX)

const BODY_KG := 72.0

func _the_wade() -> WadeFX:
	if _wade == null or not is_instance_valid(_wade):
		_wade = _hold("wade") as WadeFX
		if _wade != null:
			_wade.court(world.arena)
	return _wade


func _update_wade(dt: float) -> void:
	var ar := world.arena
	if ar == null:
		return
	if dt > 0.0:
		var torn := _fields()
		for fv: FighterView in fighters.values():                 # their feet stand on the ground one sees
			if fv != null and fv.rig != null and torn != null and not fv.rig.torn.is_valid():
				fv.rig.torn = torn.breaks.height_at
		for a: int in _drip.keys():
			var who := world.get_actor(a)
			if who != null and fighters.get(a) != null:
				_run_off(a, who, fighters[a], dt)
	if ar.pool_max.x <= ar.pool_min.x:
		return
	for i in range(_late.size() - 1, -1, -1):
		_late[i]["in"] -= dt
		if _late[i]["in"] <= 0.0:
			_plunge(_late[i].at, _late[i].kg, 4.5)
			_late.remove_at(i)
	for a: int in fighters:
		var ac := world.get_actor(a)
		var fv: FighterView = fighters[a]
		if ac == null or fv == null:
			continue
		var over := ar.in_pool(ac.pos.x, ac.pos.z) and ac.pos.y < ar.pool_level + 0.6
		fv._tell("water_y", ar.pool_level if over and not (ac.surface == "ice" and ac.grounded) else -100.0)
		if ac.in_water and not _rides.has(a):
			var n := _the_wade()
			if n != null:
				n.wade(a, fv.skel, ac.pos, ac.vel)
			if ac.stun_kind == "knockdown" and ac.stun > 0.0:
				_drip[a] = RUN_OFF_S
	for b: MatBody in world.bodies:
		if not b.alive or b.form != Sim.Form.CHUNK and b.form != Sim.Form.WALL:
			continue
		var r := clampf(b.radius, 0.10, 0.8)
		if not ar.in_pool(b.pos.x, b.pos.z) or b.pos.y - r > ar.pool_level or b.controller >= 0:
			_sunk.erase(b.id)
			continue
		var speed := b.vel.length()
		if not _sunk.has(b.id):
			_sunk[b.id] = 0.0
			if b.form == Sim.Form.WALL and speed > 1.0:
				_plunge(b.pos, b.mass, speed * 0.6)
			elif b.form == Sim.Form.WALL and b.wall_rise < 0.9 and not ar.iced(b.pos.x, b.pos.z):
				_shoulder_up(b)
			elif speed > 1.5:
				_plunge(b.pos, b.mass, speed)
		if float(_sunk[b.id]) > 0.0 and dt > 0.0:
			_sunk[b.id] = float(_sunk[b.id]) - dt
			_run_down(b, float(_sunk[b.id]) / RUN_DOWN_S)
		if speed > 0.4 and b.on_ground:
			var n := _the_wade()
			if n != null:
				n.push_through("b%d" % b.id, b.pos, r, b.vel)
	for w: WhirlFX in views.pool.playing("whirl") if views != null else []:       # a spout draws the pool up round its foot
		var at := w.foot()
		if at == Vector3.INF or not ar.in_pool(at.x, at.z):
			continue
		var n := _the_wade()
		if n == null:
			break
		var key := "w%d" % w.get_instance_id()
		n.push_through(key, at, 0.40, Vector3(cos(world.tick * -0.18), 0.0, sin(world.tick * -0.18)) * 2.4)
		_spun[key] = float(_spun.get(key, 0.0)) - dt
		if _spun[key] <= 0.0:
			_spun[key] = 0.30
			n.plunge(at, 0.45 if w._rising else 0.85, 0.40 if w._rising else 0.62)
			WorldForce.push(at, 0.0, 0.25 if w._rising else 0.6, 4.0)
	if _wade != null and is_instance_valid(_wade):
		_wade.step(dt)
		if not _wade.is_playing():
			views.pool.release(_wade)
			_wade = null


## Something of `kg` goes into the pool with `speed` m/s: a crown by its weight and speed, what the closing hollow throws up after it, foam and bubbles.
## A wall that breaks beside the pool (a sent one always does: the kerb stops it): some of it goes over the edge.
func _over_the_kerb(p: Vector3, along: Vector3) -> void:
	var ar := world.arena
	if ar == null or ar.pool_max.x <= ar.pool_min.x:
		return
	var i := 0
	for bit: Vector2 in [Vector2(-0.55, 26.0), Vector2(0.1, 40.0), Vector2(0.7, 14.0)]:
		var q := p + along * bit.x
		var into := Vector3(clampf(q.x, ar.pool_min.x + 0.45, ar.pool_max.x - 0.45), 0.0, clampf(q.z, ar.pool_min.y + 0.45, ar.pool_max.y - 0.45))
		if ar.in_pool(into.x, into.z) and IceFloor.flat(into, q) < 1.4 and not ar.iced(into.x, into.z):
			_late.append({"in": 0.30 + 0.11 * i, "at": into, "kg": bit.y})
		i += 1


func _plunge(p: Vector3, kg: float, speed: float) -> void:
	var at := Vector3(p.x, world.arena.pool_level, p.z)
	var k := clampf(sqrt(kg / BODY_KG) * speed / 5.5, 0.12, 1.6)
	var wide := 0.12 + 0.16 * minf(sqrt(kg / BODY_KG), 1.6)
	if k <= 0.45:
		_splash(at, k)
	else:
		WorldForce.push(at, 0.0, minf(k, 1.5), 6.0)
		_call(_fx("splash"), "crown", [at, k, wide])
		_call(_fx("splash"), "crown", [at, 0.45 * k, wide * 0.4, 0.26])
		var f := _fields()
		for i in f.amount(46.0 * k):                 # threads torn off the crown, up to the shoulder
			var o := f.in_disc(Vector3.UP)
			f.drop(VfxFields.WATER, at + o * 0.22, o * (1.0 + 1.5 * k) + Vector3(0, (2.2 + 2.8 * f.rng.randf()) * minf(k, 1.2), 0), 0.012 + 0.026 * f.rng.randf() * f.rng.randf(), 1.1,
				Color(0.80, 0.92, 0.98), 0.9, at.y)
	var n := _the_wade()
	if n != null:
		n.plunge(at, k, 0.28 + 0.24 * minf(sqrt(kg / BODY_KG), 1.6))


## A wall that comes up out of the pool heaves the water up before both its faces, and it runs off them.
func _shoulder_up(b: MatBody) -> void:
	var turned := Basis(Vector3.UP, b.wall_yaw)
	_sunk[b.id] = RUN_DOWN_S
	for i in 4:
		var side := 1.0 if i % 2 == 0 else -1.0
		var at := b.pos + turned * Vector3(b.wall_half.x * [-0.40, 0.45, 0.60, -0.62][i], 0.0, side * (b.wall_half.z + 0.24))
		if world.arena.in_pool(at.x, at.z):
			_late.append({"in": 0.02 + 0.035 * i, "at": at, "kg": 30.0})


func _run_down(b: MatBody, much: float) -> void:
	var f := _fields()
	if f == null:
		return
	var turned := Basis(Vector3.UP, b.wall_yaw)
	var top := 2.0 * b.wall_half.y * b.wall_rise
	for i in f.amount(5.0 * much):
		var side := 1.0 if f.rng.randf() < 0.5 else -1.0
		var at := b.pos + turned * Vector3(b.wall_half.x * (f.rng.randf() * 1.9 - 0.95), top * (0.35 + 0.6 * f.rng.randf()), side * (b.wall_half.z + 0.05))
		if at.y > world.arena.pool_level + 0.1:
			f.drop(VfxFields.WATER, at, turned.z * side * (0.2 + 0.7 * f.rng.randf()), 0.010 + 0.022 * much * f.rng.randf(), 0.7, Color(0.80, 0.92, 0.98), 0.9, world.arena.pool_level)


## Water that runs off whoever gets up out of it: in sheets off the shoulders and the arms at first, then in drops.
func _run_off(a: int, ac: ActorState, fv: FighterView, dt: float) -> void:
	var before := float(_drip[a])
	if ac.stun <= 0.0 or not ac.in_water:
		_drip[a] = before - dt
		if _drip[a] <= 0.0:
			_drip.erase(a)
			fv._tell("pour", 0.0)
			return
	var f := _fields()
	if f == null or fv.skel == null:
		return
	var much := float(_drip[a]) / RUN_OFF_S
	fv._tell("pour", much)
	var fy := _floor(ac.pos)
	for bone: String in RUNS_OFF:
		var i := fv.skel.find_bone(bone)
		if i < 0 or f.rng.randf() > dt * 60.0 * 0.95 * much:
			continue
		var p := fv.skel.global_transform * fv.skel.get_bone_global_pose(i).origin
		var o := f.in_disc(Vector3.UP)
		var at := p + o * float(RUNS_OFF[bone])
		var string := f.rng.randf() < much * 0.8                    # at first it leaves them in strings
		f.drop(VfxFields.STRING if string else VfxFields.WATER, at, ac.vel * 0.6 + o * (0.25 if string else 0.6) + Vector3(0.0, -0.6 * f.rng.randf(), 0.0),
				(0.008 if string else 0.006) + 0.008 * f.rng.randf(), 0.8, Color(0.80, 0.92, 0.98), 0.95, fy, 0.03 * f.rng.randf())
	# the stone below them goes dark, a little later than they do
	for due: float in [0.70, 0.40]:
		if before > RUN_OFF_S * due and float(_drip[a]) <= RUN_OFF_S * due and ac.grounded and not world.arena.in_pool(ac.pos.x, ac.pos.z):
			f.mark("wet", Vector3(ac.pos.x, fy, ac.pos.z) + f.in_disc(Vector3.UP) * 0.12, 0.34 + 0.10 * f.rng.randf(), 10.0, Vector3.UP, Color.WHITE, 0.9, 0.0, 0.3)


func _in_sun(p: Vector3) -> float:
	return views._place.in_sun(p + Vector3(0.0, 0.25, 0.0)) if views._place != null else 1.0


func update_continuous(dt: float) -> void:
	## Per frame: loops and held effects driven by current state.
	WorldForce.advance(0.0 if hit_stop != null and hit_stop.held else dt)
	court.advance(dt, hit_stop != null and hit_stop.held)
	_update_transient(dt)
	if not _rides.is_empty():
		_update_rides(dt)
	_update_glides(dt)
	_update_ice(dt)
	Weather.serve(self, 0.0 if hit_stop != null and hit_stop.held else dt)
	WeatherMist.serve(self, 0.0 if hit_stop != null and hit_stop.held else dt)
	_update_wade(0.0 if hit_stop != null and hit_stop.held else dt)
	_update_cues(dt)
	_update_reels(dt)
	_focus_target()
	if _slowmo > 0.0 and not (hit_stop != null and hit_stop.busy()):       # first the hold, then the beat
		_slowmo -= dt / maxf(Engine.time_scale, 0.1)
		FightSpeed.set_beat(0.55 if _slowmo > 0.0 and FightSpeed.pace() >= 1.0 else 1.0)       # (a knockout has its own, slower pace)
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
		var in_hand := views.view_of(a.held_body) as WaterBody if a.held_body >= 0 and views else null
		if in_hand != null and fighters.has(a.id):
			var fv: FighterView = fighters[a.id]
			in_hand.hands_at(fv.hand_position(true), fv.hand_position(false))
		var inst := a.action
		var winding := inst != null and inst.phase == ActionInst.P.CHARGE and CHARGE_LOOP.has(inst.id)
		var charging := winding and inst.id == "fire_attack"
		var bolt: bool = charging and inst.data.get("bolt_ready", false)
		audio.loop(akeys[0], "lightning_charge_loop" if bolt else CHARGE_LOOP[inst.id] if winding else "", winding, a.chest(), -4.0)
		audio.loop(akeys[1], "glide_loop", a.gliding, a.chest())
		var drawing_water := inst != null and inst.id == "water_tech" and inst.phase == ActionInst.P.CHANNEL
		audio.loop(akeys[2], "water_draw_loop", drawing_water, a.chest(), -6.0)
		_charge_visual(a, charging, bolt)
		_lance_visual(a, inst, dt)
		# Footsteps from ground speed (cadence follows speed).
		var spd := Vector2(a.vel.x, a.vel.z).length()
		if a.grounded and spd > 0.8 and a.stun <= 0.0:
			_step_t[a.id] = float(_step_t.get(a.id, 0.0)) + dt * (1.2 + spd * 0.45)
			if _step_t[a.id] >= 1.0:
				_step_t[a.id] = 0.0
				audio.step(a.pos)
				if a.in_water:
					_splash(Vector3(a.pos.x, world.arena.pool_level, a.pos.z) + Vector3(a.vel.x, 0.0, a.vel.z) * 0.06, clampf(0.10 + 0.05 * spd, 0.12, 0.38))
		if _falls.has(a.id) and world.tick >= int(_falls[a.id]) and a.grounded:
			_falls.erase(a.id)
			if a.stun_kind == "knockdown":
				_body_down(a)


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


## The water of an attack before it leaves: it runs from the skin on the hip into the hand and swings out behind it. Then comes the lash ("lash" takes
## this same water); or, if the attack is held, it is drawn out before the hand to LANCE m and freezes from its tip back in the last LANCE_FREEZE s
## before it can fly. After that it waits, frozen.
func _lance_visual(a: ActorState, inst: ActionInst, dt: float) -> void:
	var n := _lances.get(a.id, null) as WaterBody
	var on: bool = inst != null and inst.id == "water_attack" and inst.phase in [ActionInst.P.STARTUP, ActionInst.P.CHARGE] and not inst.data.get("fizzle", false)
	if not on:
		if n != null:
			_lances.erase(a.id)
			if inst != null and inst.id == "water_attack" and inst.heavy:
				views.pool.release(n)            # the lance itself is in the air
			else:
				n.let_go()
				views.leave(n)
		return
	if n == null:
		n = views.water() if views else null
		if n == null:
			return
		_lances[a.id] = n
	var full := maxf(float(inst.def.heavy_min), 0.3)
	var start := float(inst.def.startup)
	var k := clampf((inst.total - start) / maxf(full - LANCE_FREEZE - start, 0.05), 0.0, 1.0)       # 0 .. 1 drawn out
	var hand := _hand(a.id)
	var fwd := a.forward()
	var side := fwd.cross(Vector3.UP)
	var hip := a.pos + Vector3(0.0, 0.95, 0.0) - fwd * 0.10 + side * 0.18
	var swing := clampf(inst.total / maxf(start, 0.05), 0.0, 1.0)
	var tip := lerpf(lerpf(-0.45, 0.85, swing * swing), LANCE * 0.72, minf(k * 2.0, 1.0))      # m past the hand; the rest is behind it by the length of the water
	var long := lerpf(lerpf(0.25, 0.95, swing), LANCE, k)
	# where it leaves the hand: out to the side the lash comes from, clear of the body, hanging; for the lance it comes forward
	var ahead := smoothstep(0.0, 0.45, k)
	var out := (fwd * lerpf(0.40, 1.0, ahead) - side * (0.85 * (1.0 - ahead))).normalized()
	var tail := maxf(tip - long, -hand.distance_to(hip))                  # (it does not go further back than the skin it comes from)
	var pts := PackedVector3Array()
	for i in WaterBody.N:
		var s := lerpf(tail, maxf(tip, tail + 0.12), i / (WaterBody.N - 1.0))
		if s >= 0.0:
			pts.append(hand + out * s + Vector3(0.0, 0.012 * (1.0 - k) * sin(s * 14.0 + inst.total * 20.0) + (1.0 - ahead) * (0.45 * s - 0.75 * s * s), 0.0))
		else:
			var u := clampf(-s / maxf(hand.distance_to(hip), 0.1), 0.0, 1.0)
			pts.append(hand.lerp(hip, u) - Vector3(0.0, 0.10 * sin(u * PI), 0.0) if k < 0.98 else hand + fwd * s)
	var left := start - inst.total
	if left < WaterBody.WHIP_LEAD and k <= 0.0 and inst.data.get("released", false) and n.count == WaterBody.N and n.state == WaterBody.S.POSE:
		# let go already: this will be a lash. The water sets out before the blow counts, so that it is there when it does.
		n.swing(hand, _lash_way(a.id, inst.data.get("face", fwd)), float(inst.def.range), maxf(left, 0.0), dt)
		n.hand_at = hand
		n.show_at(1.0)
		return
	n.pose(pts, LANCE_KG * lerpf(0.4 + 0.6 * swing, 1.0, k), lerpf(0.09, 0.10, k), Vector3.DOWN, 1.0 - exp(-28.0 * dt), (hand - n.hand_at) * 0.85 if n.hand_at != Vector3.INF else Vector3.ZERO)
	n.hand_at = hand
	n.ice_from_tip(LANCE * 1.1 * clampf((inst.total - (full - LANCE_FREEZE)) / LANCE_FREEZE, 0.0, 1.0))
	n.show_at(1.0)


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
				n.call("set_aim", _hand(a.id), tgt.chest() if tgt else a.chest() + a.forward() * 10.0, t, beats.get(a.id, ChargeAimFX.BEAT))
			elif n.has_method("set_charge"):
				(n as Node3D).global_position = _hand(a.id)
				n.call("set_charge", t)
	elif n != null:
		views.pool.release(n)
		_charge_fx.erase(a.id)
