class_name CombatWorld
extends RefCounted
## Authoritative, fixed-step combat simulation (60 Hz). Owns actors, material
## bodies, contests, hits and the energy/mass ledgers. No scene-tree access:
## the game, the AI, the tests and recorded-input replays all drive step().
##
## Order of one tick (stable, documented in docs/COMBAT_SPEC.md):
##  1 timers  2 intents -> action starts  3 action ticks  4 actor movement
##  5 grip contests (sorted body id, strength desc, actor id)  6 bodies
##  7 body/actor contacts (sorted)  8 regen  9 cleanup.

const HOLD_PULL := 11.0          # 1/s: a held body goes to its point at so many times the distance per second
const GRIP_MARGIN := 0.12        # challenger must beat the holder by this much
const RESIDUAL_START := 0.6      # thrower's leftover authority on release
const RESIDUAL_DECAY := 1.7      # per second
const TURN_RATE := 14.0          # rad/s free
static var RUN_SPEED := 5.5
const RUN_MIN := 4.0
static var WALK_MAX := 1.8
const RUN_STICK := 0.62
static var ACCEL := 34.0
static var DECEL := 42.0
const GUARD_REST := 0.35         # s after a guard comes down before balance recovers (if nothing hit in the last second)
const GUARD_FRESH := 3.0         # s a guard can be held for nothing ...
const GUARD_TIRE := 12.0         # ... then Focus per s; without any it comes down
const GUARD_STIFF := 1.5         # s of holding still in the arms: a guard raised again now can't be a perfect one
const GUARD_REFRESH := 3.0       # s of holding the arms forget per s without a guard: blocking blows as they come never tires
const BRACE_AFTER := 2           # light staggers in a row; the next light hits hurt but no longer interrupt
const BRACE_FORGET := 1.2        # s without a light hit until that count starts again
const BALANCE_RISEN := 70.0       # what a knockdown leaves: up again, not two taps from the next fall
const DOWNED := 0.5             # share of the harm a fallen fighter takes
const CHARGED := {"water_attack": "ice_lance", "fire_attack": "blaze", "air_attack": "cyclone"}      # what an attack held down becomes
const RECOIL := 0.14             # s added to the recovery of a close strike that met a guard
const REBUFF := 28.0             # Balance a close strike costs its striker when it meets a perfect guard, at any range
const REBUFF_MORE := 0.17        # s the striker stands open longer than after an ordinary block: ten ticks to answer in
const REBUFF_SHOVE := 1.6        # m/s he is pushed back with: half a foot (0.14 m), so that the answer still reaches him
const SLAM_SPEED := 4.5          # m/s: thrown against something solid faster than this hurts
const SLAM_DAMAGE := 1.6         # per m/s above it
const SLAM_MAX := 7.0
const DEW_RATE := 0.7            # kg/s
const DEW_MAX := 4.0             # kg: one ice lance
const CHAIN_MAX := 34.0          # health a row of blows can take before its victim could answer; one blow alone never takes as much
const REELING := 0.7             # share of the harm of a blow on somebody still reeling from the last one
const REEL_GRACE := 0.15         # s after a light or heavy stagger that still count as reeling: too short to answer in
const STUN_BUFFER := 0.35        # s: a press this long before a stagger ends is kept for its end
const RISE_FREE := 0.40          # s: evade and guard are free again this long before one stands up
const TURN_FOCUS := 10.0          # Focus for turning the other's matter: sent back, or caught out of the air ...
const TURN_POISE := 15.0          # ... and balance
const SLIDE_DECEL := 9.0         # m/s2 under a blow: thrown back, one slides out
const CARRY_SPEED := 2.0         # m/s: a light strike begun faster than this is a strike on the run: the fighter goes on into it ...
const CARRY_DECEL := 13.0        # m/s2 ... losing his speed over the blow instead of at its start (DECEL) ...
const CARRY_OUT := 0.7           # ... and runs on out of it, and out of an evade, at this share of what the stick asks (planted: 0.25)
const ROLL_DRAG := 9.0           # m/s2 a cold stone loses rolling over the paving, whatever it weighs
const LANDS_HARD := 3.0          # m/s: a throw that comes down faster than this bites into the paving ...
const LAND_KEEP := 0.6           # ... and rolls on with this share of its speed
const LIES_FREE := 0.8           # of the two radii: nearer than this two stones on the floor lie in each other, not side by side ...
const PARTS := 0.9               # m/s: ... and one rolls off
const SHOVES := 24               # so many tries (about 0.1 m each); then it stays, wedged
const KERB := 1.0                # m: a stone that has rolled further than this is stopped by the kerb of the pool
const GLANCE_BACK := 0.105       # share of its speed a stone keeps on its way back from a fighter ...
const GLANCE_SIDE := Vector2(1.5, 2.5)   # ... m/s it goes off to the side it struck, from the middle to the edge
const GLANCE_WAY := 2.0          # m such a stone goes, about
const WAVE_TURN_RATE := 32.0     # deg/s a fluid wave bends toward its owner's target

var arena: ArenaMap:
	set(v):
		arena = v
		fires = Hearth.of(v)
		wild = Wild.new(v) if v is WildMap else null
## What goes on in the open land, null in a court.
var wild: Wild
## The fires of this court as they are now (Hearth).
var fires: Array[Dictionary] = []
var actors: Array[ActorState] = []
var bodies: Array[MatBody] = []
var tick := 0
var rng := RandomNumberGenerator.new()
var events: Array[Dictionary] = []
var pool: MatBody

var ledger := {
	"generated": 0.0,          # HU created from Focus
	"ambient": 0.0,            # HU exchanged with air (negative = lost)
	"vapor": 0.0,              # HU carried away by steam
	"reserve_dissipated": 0.0,
	"vented": 0.0,
	"spent": 0.0,              # attack heat that went into actors / air
	"freeze_dump": 0.0,        # HU dumped to the environment by freezing techniques (negative)
	"removed": 0.0,            # thermal energy of bodies that left the sim (decay)
	"court": 0.0,              # HU taken out of the fires of the court
}
var mass_ledger := {
	"ground_taken": 0.0,       # stone mass pulled out of the ground
	"ground_returned": 0.0,    # stone mass returned (walls sinking, remnant decay)
	"vapor": 0.0,              # water mass lost as steam that dissipated
	"evaporated": 0.0,         # puddles evaporated at the cap
}

var _next_body := 1
var _next_attack := 1
var _grips: Array[Dictionary] = []
var _intents := {}
var _body_by_id := {}
var _actor_by_id := {}
var _null_intent := ActorIntent.new()
var _record_events := true


func _init(seed_value: int = 1) -> void:
	arena = ArenaMap.make_lab()
	rng.seed = seed_value
	pool = spawn_body(Sim.Mat.WATER, Sim.Form.POOL, 2000.0, Vector3(10.0, arena.pool_level, -1.0), "pool")
	pool.static_body = true
	pool.phase = Sim.Phase.LIQUID
	pool.liquid = 1.0


# ============================================================== registry

func add_actor(nm: String, p: Vector3, team: int, kit: Dictionary = {}, element: int = Sim.Element.EARTH) -> ActorState:
	var a := ActorState.new()
	a.id = actors.size() + 1
	a.name = nm
	a.team = team
	a.pos = p
	a.kit = kit.duplicate()
	a.element = element
	a.ground_y = arena.ground_height(p.x, p.z, p.y)
	a.pos.y = a.ground_y
	actors.append(a)
	_actor_by_id[a.id] = a
	return a


func get_actor(id: int) -> ActorState:
	return _actor_by_id.get(id, null)


func get_body(id: int) -> MatBody:
	return _body_by_id.get(id, null)


func spawn_body(mat: int, form: int, mass: float, p: Vector3, origin: String, temp: float = Sim.AMBIENT_C) -> MatBody:
	_enforce_cap()
	var b := MatBody.new()
	b.id = _next_body
	_next_body += 1
	b.mat = mat
	b.form = form
	b.mass = mass
	b.pos = p
	b.temp = temp
	b.origin = origin
	b.born_tick = tick
	if mat == Sim.Mat.WATER:
		b.phase = Sim.Phase.LIQUID
		b.liquid = 1.0
	b.update_radius()
	bodies.append(b)
	_body_by_id[b.id] = b
	if _record_events:
		emit("spawn", {"body": b.id, "origin": origin})
	return b


## Explicit split: the child takes `mass` from the parent with the same intensive
## state (temperature, liquid fraction). Provenance is recorded on the child.
func split_body(parent: MatBody, mass: float, p: Vector3) -> MatBody:
	mass = minf(mass, parent.mass)
	var c := spawn_body(parent.mat, parent.form, mass, p, "split:%d" % parent.id, parent.temp)
	c.parent_id = parent.id
	c.lineage = parent.lineage.duplicate()
	c.lineage.append(parent.id)
	c.liquid = parent.liquid
	c.phase = parent.phase
	parent.mass -= mass
	parent.update_radius()
	c.update_radius()
	emit("split", {"parent": parent.id, "child": c.id, "mass": mass})
	return c


## Merge: `into` absorbs `other`, conserving mass, heat and momentum.
func merge_bodies(into: MatBody, other: MatBody) -> void:
	var e := into.thermal_energy() + other.thermal_energy()
	var m := into.mass + other.mass
	into.vel = (into.vel * into.mass + other.vel * other.mass) / m
	into.liquid = (into.liquid * into.mass + other.liquid * other.mass) / m
	into.mass = m
	into.absorbed.append(other.id)
	into.update_radius()
	# Re-derive temperature so the merged thermal energy is exact.
	_set_energy(into, e)
	other.mass = 0.0
	other.alive = false
	emit("merge", {"into": into.id, "absorbed": other.id})


func _set_energy(b: MatBody, e: float) -> void:
	if b.mat == Sim.Mat.STONE:
		if b.liquid > 0.0:
			b.temp = Sim.STONE_MELT_C
			var latent := b.mass * Sim.STONE_LATENT
			b.liquid = clampf((e - b.mass * Sim.STONE_C * (Sim.STONE_MELT_C - Sim.AMBIENT_C)) / latent, 0.0, 1.0)
			var rest := e - b.mass * Sim.STONE_C * (Sim.STONE_MELT_C - Sim.AMBIENT_C) - b.liquid * latent
			b.temp += rest / (b.mass * Sim.STONE_C)
		else:
			b.temp = Sim.AMBIENT_C + e / (b.mass * Sim.STONE_C)
	elif b.mat == Sim.Mat.WATER:
		# e = m c (T - amb) - Lf m (1 - liquid)
		b.temp = Sim.AMBIENT_C + (e + Sim.WATER_LATENT_FUSION * b.mass * (1.0 - b.liquid)) / (b.mass * Sim.WATER_C)


func remove_body(b: MatBody, reason: String) -> void:
	if not b.alive:
		return
	b.alive = false
	if b.controller >= 0:
		var h := get_actor(b.controller)
		if h and h.held_body == b.id:
			h.held_body = -1
	emit("despawn", {"body": b.id, "reason": reason})


func new_attack_id() -> int:
	_next_attack += 1
	return _next_attack


func emit(type: String, d: Dictionary = {}) -> void:
	if not _record_events:
		return
	d["type"] = type
	d["tick"] = tick
	events.append(d)


func take_events() -> Array[Dictionary]:
	var e := events
	events = []
	return e


# ============================================================== step

func step(intents: Dictionary) -> void:
	_intents = intents
	for a in actors:
		_timers(a)
	for a in actors:
		_process_intent(a, _intent_for(a))
	for a in actors:
		_tick_action(a, _intent_for(a))
	for a in actors:
		_move_actor(a, _intent_for(a))
	_separate_actors()
	_resolve_grips()
	_update_bodies()
	_contacts()
	Hearth.step(self)
	if not arena.sheets.is_empty():
		IceFloor.step(self)
	Cover.step(self)
	if wild != null:
		wild.step(self)
	for a in actors:
		_regen(a)
	_cleanup()
	tick += 1


func _intent_for(a: ActorState) -> ActorIntent:
	if a.is_dummy:
		return _null_intent
	return _intents.get(a.id, _null_intent)


func _timers(a: ActorState) -> void:
	a.iframes = maxf(0.0, a.iframes - Sim.DT)
	a.burn_cd = maxf(0.0, a.burn_cd - Sim.DT)
	a.wetness = maxf(0.0, a.wetness - 0.05 * Sim.DT)
	if a.ride_legs > 0.0 and not Ride.on(a):
		a.ride_legs = maxf(0.0, a.ride_legs - float(Moves.DEFS.ride.forget) * Sim.DT)
	if a.stun > 0.0 and (wild == null or a.grounded or a.stun_kind != "knockdown"):       # thrown high up, nobody gets up in the air
		a.stun -= Sim.DT
		if a.stun <= 0.0:
			a.stun = 0.0
			if a.stun_kind == "knockdown":
				a.stun = 0.75
				a.stun_kind = "getup"
				a.iframes = 0.75
				emit("getup", {"actor": a.id})
			else:
				a.stun_kind = ""
	# prune dedup table
	if tick % 120 == 0:
		for k in a.hits_taken.keys():
			if tick - int(a.hits_taken[k]) > 600:
				a.hits_taken.erase(k)


# ============================================================== intents & actions

func _process_intent(a: ActorState, it: ActorIntent) -> void:
	if a.is_dummy:
		return
	if it.element_select >= 0 and it.element_select < 4 and a.elements[it.element_select] and a.element != it.element_select:
		# Switching only affects the NEXT action; running actions keep their element.
		a.element = it.element_select
		emit("element", {"actor": a.id, "element": a.element})
	if it.target_cycle:
		_cycle_target(a, it.look)
	if a.lock_target < 0 or not _valid_target(a, a.lock_target, it.look):
		a.lock_target = _auto_target(a, it.look)
	# A technique cancel is an abort, never a commit: it drops a buffered technique press, and a
	# press that arrives with it (focus loss right after touch-down) never starts one.
	if it.tech_cancel and a.buffered == "tech":
		a.buffered = ""
	var press := ""
	var second := ""           # two thumbs, one tick: defence first, the other button right after it
	for p: Array in [["evade", it.evade_pressed], ["guard", it.guard_pressed], ["great", it.great_pressed and wild != null], ["tech", it.tech_pressed and not it.tech_cancel], ["attack", it.attack_pressed]]:
		if not p[1]:
			continue
		if press == "":
			press = p[0]
		elif second == "":
			second = p[0]
		else:
			_refuse(a, p[0], "replaced")
	if press != "":
		if _try_start(a, press, it):
			if a.buffered != "" and a.buffered != press:
				_refuse(a, a.buffered, "replaced")
			a.buffered = ""   # the newest explicit press supersedes an older buffered one
		elif press == "guard" and a.action != null and a.action.id == "guard" and a.action.phase == ActionInst.P.CHANNEL:
			pass              # already up
		elif a.stun > STUN_BUFFER and a.stun_kind != "getup":
			_refuse(a, press, "stunned")
		else:
			if a.buffered != "" and a.buffered != press:
				_refuse(a, a.buffered, "replaced")
			a.buffered = press
			a.buffered_element = a.element
			a.buffered_tick = tick
		if second != "" and a.buffered == "" and (a.stun <= STUN_BUFFER or a.stun_kind == "getup"):
			a.buffered = second
			a.buffered_element = a.element
			a.buffered_tick = tick
		elif second != "":
			_refuse(a, second, "stunned" if a.stun > STUN_BUFFER else "replaced")
	elif a.buffered != "":
		if _try_start(a, a.buffered, it, a.buffered_element):
			a.buffered = ""
		elif a.stun > 0.0:
			a.buffered_tick = tick    # it waits for the end of the stagger, then the clock runs
		elif a.buffered == "evade" and a.action != null and a.action.id in ["evade", "air_dash"]:
			pass                      # a double tap is two evades
		elif tick - a.buffered_tick > int(Moves.BUFFER_TIME * Sim.HZ):
			_refuse(a, a.buffered, "busy")
			a.buffered = ""
	# Guard held without an action (e.g. pressed during an uncancelable recovery and still held)
	if it.guard_held and a.action == null and a.stun <= 0.0:
		_try_start(a, "guard", it)


## A press that comes to nothing says so (the interface answers with a dull tick), so no button is ever silent.
func _refuse(a: ActorState, press: String, why: String) -> void:
	emit("refused", {"actor": a.id, "press": press, "why": why})


## May `into` ("evade", "guard", "attack", "tech") start now?
##   wind-up            evade and guard break it off until the strike: what was in hand drops, what was paid stays paid
##   charge, channel    evade and guard
##   recovery           evade and guard from the move's cancel point (heavy moves: later); from the same point an attack or
##                      technique of ANOTHER element flows out of it. The same element waits for the end
##   evade's recovery   everything but another evade; a guard being lowered likewise; a ride (Ride) at any moment
##   getting up         evade and guard in the last part of the rise
func can_cancel(a: ActorState, into: String, element: int = -1) -> bool:
	var away := into == "guard" or into == "evade"
	if into == "evade" and tick < a.feet_until:
		return false
	if a.stun > 0.0:
		return away and a.stun_kind == "getup" and a.stun <= RISE_FREE
	if into == "great" and tick - a.great_tick < int(float(Moves.DEFS.great.pause) * Sim.HZ):
		return false
	if a.action == null:
		return true
	var inst := a.action
	var d := inst.def
	if inst.id == "guard":
		return into != "guard"
	match inst.phase:
		ActionInst.P.STARTUP, ActionInst.P.CHANNEL, ActionInst.P.CHARGE:
			return into != "evade" if inst.data.has("ride") else away
		ActionInst.P.RECOVERY:
			if inst.id == "evade" or inst.id == "air_dash":
				return into != "evade"
			if d.has("cancel") and inst.t >= _recovery_of(inst) * cancel_point(inst) - 1e-6:
				return away or (element if element >= 0 else a.element) != inst.element
	return false


## Share of the recovery that has to pass before anything can follow.
static func cancel_point(inst: ActionInst) -> float:
	return float(inst.def.get("cancel_heavy", inst.def.cancel)) if inst.heavy else float(inst.def.cancel)


## `element`: the one in hand when the button went down (a press that waited keeps it, whatever was picked since).
func _try_start(a: ActorState, press: String, it: ActorIntent, element: int = -1) -> bool:
	var el := element if element >= 0 else a.element
	if not can_cancel(a, press, el):
		return false
	if a.stun > 0.0:
		a.stun = 0.0              # up from the ground a moment early
		a.stun_kind = ""
	var wall := Ram.ready_wall(self, a) if press == "attack" and el == Sim.Element.EARTH else null
	if a.action != null:
		if a.action.phase == ActionInst.P.RECOVERY and (press == "attack" or press == "tech") and a.action.def.has("cancel"):
			emit("flow", {"actor": a.id, "from": a.action.id, "element": el})
		interrupt_action(a, "cancel:" + press)
	match press:
		"evade":
			var id := "air_dash" if el == Sim.Element.AIR else "evade"
			if a.focus < float(Moves.DEFS[id].cost) * 0.5:
				emit("insufficient", {"actor": a.id, "what": "focus"})
				id = "evade"
			start_action(a, id, it)
		"guard":
			start_action(a, "guard", it)
		"tech":
			var tid: String = ["earth_tech", "water_tech", "fire_tech", "air_tech"][el]
			start_action(a, tid, it)
		"great":
			start_action(a, "great", it)
		"attack":
			var aid: String = ["earth_attack", "water_attack", "fire_attack", "air_attack"][el]
			start_action(a, aid, it, {"shove": wall.id} if wall != null else ({"run": true} if _on_the_run(a, it) else {}))
	return true


## Running, by one's own will: along the stick, or, with the stick just let go, the way one faces. A shove that is still sliding out is no run.
func _on_the_run(a: ActorState, it: ActorIntent) -> bool:
	var hv := Vector3(a.vel.x, 0.0, a.vel.z)
	if not a.grounded or hv.length() <= CARRY_SPEED:
		return false
	var way := Vector3(it.move.x, 0.0, it.move.z)
	if way.length() < 0.2:
		return hv.normalized().dot(a.forward()) > 0.7
	return hv.normalized().dot(way.normalized()) > 0.0


## m/s the stick asks for. Two clear gaits (they match the authored walk and run strides, no slow-motion runs): below RUN_STICK
## it walks, up to WALK_MAX; beyond it runs, from RUN_MIN to RUN_SPEED.
static func gait_speed(m: float) -> float:
	if m <= 0.05:
		return 0.0
	return lerpf(0.0, WALK_MAX, m / RUN_STICK) if m < RUN_STICK else lerpf(RUN_MIN, RUN_SPEED, (minf(m, 1.0) - RUN_STICK) / (1.0 - RUN_STICK))


func start_action(a: ActorState, id: String, it: ActorIntent, pre: Dictionary = {}) -> ActionInst:
	var inst := ActionInst.new()
	inst.id = id
	inst.def = Moves.DEFS[id]
	inst.element = int(inst.def.get("element", a.element))
	inst.attack_id = new_attack_id()
	inst.data.merge(pre, true)
	a.action = inst
	a.attack_hold = 0.0
	emit("action", {"actor": a.id, "move": id, "phase": "startup"})
	_dispatch_start(a, inst, it)
	if a.action == inst and inst.phase == ActionInst.P.STARTUP and float(inst.def.startup) <= 0.0:
		_enter_after_startup(a, inst, it)
	return inst


func set_phase(a: ActorState, inst: ActionInst, p: int) -> void:
	inst.phase = p
	inst.t = 0.0
	if p == ActionInst.P.ACTIVE:
		_untell(a, inst)
	emit("action", {"actor": a.id, "move": inst.id, "phase": inst.phase_name(), "heavy": inst.heavy})
	if p == ActionInst.P.DONE:
		if a.action == inst:
			a.action = null
		return
	_dispatch_phase(a, inst, p)


func finish_action(a: ActorState, inst: ActionInst) -> void:
	set_phase(a, inst, ActionInst.P.DONE)


func interrupt_action(a: ActorState, reason: String) -> void:
	var inst := a.action
	if inst == null:
		return
	inst.interrupted = true
	_dispatch_interrupt(a, inst, reason)
	a.guarding = false
	a.gliding = false
	emit("interrupt", {"actor": a.id, "move": inst.id, "reason": reason})
	a.action = null


func _enter_after_startup(a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	var nxt: int = _dispatch_after_startup(a, inst, it)
	if a.action == inst and nxt != ActionInst.P.STARTUP:
		set_phase(a, inst, nxt)


func _tick_action(a: ActorState, it: ActorIntent) -> void:
	var inst := a.action
	if inst == null:
		return
	inst.t += Sim.DT
	inst.total += Sim.DT
	if it.attack_held:
		a.attack_hold += Sim.DT
	var d := inst.def
	match inst.phase:
		ActionInst.P.STARTUP:
			_dispatch_tick(a, inst, it)
			if a.action == inst and inst.phase == ActionInst.P.STARTUP and inst.total >= _startup_of(a, inst) - 1e-6:
				_enter_after_startup(a, inst, it)
		ActionInst.P.CHARGE, ActionInst.P.CHANNEL:
			if inst.phase == ActionInst.P.CHARGE and inst.heavy and not inst.data.has("full") and inst.total >= float(d.get("heavy_min", INF)) - 1e-6:
				inst.data["full"] = true
				if inst.data.has("told") or not CHARGED.has(inst.id):       # there is Focus for it
					emit("charge_full", {"actor": a.id, "move": CHARGED.get(inst.id, "heave")})
			_dispatch_tick(a, inst, it)
		ActionInst.P.ACTIVE:
			_dispatch_tick(a, inst, it)
			if a.action == inst and inst.phase == ActionInst.P.ACTIVE and inst.t >= _active_of(inst):
				set_phase(a, inst, ActionInst.P.RECOVERY)
		ActionInst.P.RECOVERY:
			_dispatch_tick(a, inst, it)
			if a.action == inst and inst.phase == ActionInst.P.RECOVERY and inst.t >= _recovery_of(inst):
				finish_action(a, inst)


func _startup_of(_a: ActorState, inst: ActionInst) -> float:
	return float(inst.data.get("startup", inst.def.startup))


func _recovery_of(inst: ActionInst) -> float:
	return float(inst.def.recovery) + float(inst.data.get("recoil", 0.0))


func _active_of(inst: ActionInst) -> float:
	return float(inst.data.get("active", inst.def.active))


# ---- module dispatch (explicit, no reflection) -------------------------------

func _dispatch_start(a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	match inst.def.module:
		"common": ActCommon.on_start(self, a, inst, it)
		"earth": ActEarth.on_start(self, a, inst, it)
		"water": ActWater.on_start(self, a, inst, it)
		"fire": ActFire.on_start(self, a, inst, it)
		"air": ActAir.on_start(self, a, inst, it)
		"great": ActGreat.on_start(self, a, inst, it)


func _dispatch_after_startup(a: ActorState, inst: ActionInst, it: ActorIntent) -> int:
	match inst.def.module:
		"common": return ActCommon.after_startup(self, a, inst, it)
		"earth": return ActEarth.after_startup(self, a, inst, it)
		"water": return ActWater.after_startup(self, a, inst, it)
		"fire": return ActFire.after_startup(self, a, inst, it)
		"air": return ActAir.after_startup(self, a, inst, it)
		"great": return ActGreat.after_startup(self, a, inst, it)
	return ActionInst.P.ACTIVE


func _dispatch_phase(a: ActorState, inst: ActionInst, p: int) -> void:
	match inst.def.module:
		"common": ActCommon.on_phase(self, a, inst, p)
		"earth": ActEarth.on_phase(self, a, inst, p)
		"water": ActWater.on_phase(self, a, inst, p)
		"fire": ActFire.on_phase(self, a, inst, p)
		"air": ActAir.on_phase(self, a, inst, p)
		"great": ActGreat.on_phase(self, a, inst, p)


func _dispatch_tick(a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	match inst.def.module:
		"common": ActCommon.on_tick(self, a, inst, it)
		"earth": ActEarth.on_tick(self, a, inst, it)
		"water": ActWater.on_tick(self, a, inst, it)
		"fire": ActFire.on_tick(self, a, inst, it)
		"air": ActAir.on_tick(self, a, inst, it)
		"great": ActGreat.on_tick(self, a, inst, it)


func _dispatch_interrupt(a: ActorState, inst: ActionInst, reason: String) -> void:
	match inst.def.module:
		"common": ActCommon.on_interrupt(self, a, inst, reason)
		"earth": ActEarth.on_interrupt(self, a, inst, reason)
		"water": ActWater.on_interrupt(self, a, inst, reason)
		"fire": ActFire.on_interrupt(self, a, inst, reason)
		"air": ActAir.on_interrupt(self, a, inst, reason)
		"great": ActGreat.on_interrupt(self, a, inst, reason)


## Shared tap/hold resolution for attack buttons. Returns the phase that follows startup.
func attack_after_startup(a: ActorState, inst: ActionInst, it: ActorIntent) -> int:
	var decided_light: bool = not it.attack_held or inst.data.get("released", false)
	if decided_light:
		inst.heavy = false
		return ActionInst.P.ACTIVE
	if inst.total < Moves.HOLD_THRESHOLD - 1e-6:
		# Not decided yet: stay in startup until release or the hold threshold.
		inst.data["startup"] = Moves.HOLD_THRESHOLD
		_tell_charge(a, inst)
		return ActionInst.P.STARTUP
	inst.heavy = true
	_tell_charge(a, inst)
	return ActionInst.P.CHARGE


## The warning that a charged move is coming, named by what it will be. It is given as soon as the time of a tap is over and the
## button is still down, a moment before the charge itself begins, so that even one let go at the first chance was announced 0.3 s
## before. Not given when there is no Focus for it: then a tap is what comes. (Stone tells of its heave as it is torn up: ActEarth.)
func _tell_charge(a: ActorState, inst: ActionInst) -> void:
	if inst.data.has("told") or not CHARGED.has(inst.id) or a.focus < float(inst.def.get("heavy_cost", 0.0)) - float(inst.def.get("cost", 0.0)):
		return
	inst.data["told"] = true
	var what: String = Whirl.sign_of(self, a, inst) if inst.id == "air_attack" else CHARGED[inst.id]
	emit("telegraph", {"actor": a.id, "move": what, "time": maxf(0.0, float(inst.def.heavy_min) - inst.total)})


## What was announced does not come after all: the button was let go a moment after the time of a tap, or the blaze before it could be a bolt.
func _untell(a: ActorState, inst: ActionInst) -> void:
	if inst.data.has("told") and not inst.heavy:
		emit("telegraph_off", {"actor": a.id, "move": Whirl.SIGN[inst.data.whirl] if inst.data.has("whirl") else CHARGED[inst.id]})
	if inst.data.has("bolt_told") and inst.id == "fire_attack":
		emit("telegraph_off", {"actor": a.id, "move": "lightning"})


# ============================================================== actor movement

func _move_actor(a: ActorState, it: ActorIntent) -> void:
	var dt := Sim.DT
	var inst := a.action
	var want := Vector3.ZERO
	var speed_scale := 1.0
	var turn_scale := 1.0
	var controlled_motion := false
	var on_the_run := false
	if a.stun > 0.0:
		speed_scale = 0.0
		turn_scale = 0.0
	elif inst != null:
		match inst.phase:
			ActionInst.P.STARTUP:
				speed_scale = float(inst.def.get("move_startup", 0.25))
				turn_scale = 0.6
			ActionInst.P.CHARGE, ActionInst.P.CHANNEL:
				speed_scale = float(inst.def.get("move_channel", 0.45))
				turn_scale = 0.8
			ActionInst.P.ACTIVE:
				speed_scale = 0.0
				turn_scale = 0.0
			ActionInst.P.RECOVERY:
				speed_scale = 0.25
				turn_scale = 0.3
		if inst.id == "guard":
			speed_scale = 0.35
			turn_scale = 1.0
		on_the_run = inst.data.has("run") and not inst.heavy and inst.phase != ActionInst.P.CHARGE and a.grounded
		if inst.phase == ActionInst.P.RECOVERY and (on_the_run or inst.id == "evade" or inst.id == "air_dash"):
			speed_scale = CARRY_OUT
		if inst.data.get("controls_motion", false):
			controlled_motion = true
	if a.in_water:
		speed_scale *= 0.7
	var mv := it.move
	mv.y = 0.0
	if mv.length() > 1.0:
		mv = mv.normalized()
	var m := mv.length()
	var running := m >= RUN_STICK and inst == null and a.stun <= 0.0
	want = (mv / maxf(m, 1e-4)) * gait_speed(m) * speed_scale
	if a.gliding:
		want = mv * float(Moves.DEFS.air_tech.glide_speed)
	var hv := Vector3(a.vel.x, 0.0, a.vel.z)
	if not controlled_motion:
		var air_ctl := 1.0 if a.grounded else 0.35
		if a.gliding:
			air_ctl = 0.8
		var rate := (ACCEL if want.length() > hv.length() else DECEL) * air_ctl
		if on_the_run and want.length() <= hv.length():
			rate = CARRY_DECEL
		if a.stun > 0.0:
			rate = SLIDE_DECEL
		if a.surface == "ice" and a.grounded:
			var grip := IceFloor.grip(self, a)
			rate = SLIDE_DECEL / IceFloor.FAR if a.stun > 0.0 else minf(rate, grip.x if want.length() > hv.length() else grip.y)
		elif a.surface == "puddle" and a.grounded and a.stun <= 0.0 and Whirl.slips(self, a):
			rate = minf(rate, Whirl.SLICK.x if want.length() > hv.length() else Whirl.SLICK.y)
		hv = hv.move_toward(want, rate * dt)
		a.vel.x = hv.x
		a.vel.z = hv.z
	# Facing: lock target while fighting, else movement direction.
	# Facing: actions face their aim; running faces the run direction; otherwise
	# (walking, guarding) face the locked target and strafe.
	var face_dir := Vector3.ZERO
	var tgt := get_actor(a.lock_target)
	if running:
		face_dir = mv
	elif tgt != null and a.pos.distance_to(tgt.pos) < 22.0:
		face_dir = tgt.pos - a.pos
	elif mv.length() > 0.1:
		face_dir = mv
	if inst != null and inst.data.has("face"):
		face_dir = inst.data.face
		if inst.phase == ActionInst.P.STARTUP:
			turn_scale = maxf(turn_scale, 1.4)   # commit toward the aim during anticipation
	face_dir.y = 0.0
	if face_dir.length() > 0.01 and turn_scale > 0.0:
		var target_yaw := atan2(face_dir.x, face_dir.z)
		var diff := wrapf(target_yaw - a.facing, -PI, PI)
		var max_turn := TURN_RATE * turn_scale * dt
		a.facing = wrapf(a.facing + clampf(diff, -max_turn, max_turn), -PI, PI)
	var held_fast := tick < a.feet_until
	if held_fast:
		a.vel.x = 0.0
		a.vel.z = 0.0
		if a.vel.y > 0.0 or not a.grounded:
			held_fast = false
			IceFloor.tear_loose(self, a)
	# Vertical
	if not a.grounded:
		a.vel.y -= Sim.GRAVITY * dt
		if a.gliding:
			a.vel.y = maxf(a.vel.y, -float(Moves.DEFS.air_tech.glide_fall))
	var np := a.pos + a.vel * dt
	var free := np
	np = arena.push_out(np, Sim.ACTOR_RADIUS)
	np = _push_out_walls(np, Sim.ACTOR_RADIUS)
	if a.stun > 0.0:
		_slam(a, np - free)
	var g := Ride.height(self, a, np, arena.ground_height(np.x, np.z, a.pos.y) if not held_fast else a.ground_y)
	if np.y <= g + 0.001 and a.vel.y <= 0.0:
		if not a.grounded:
			a.grounded = true
			a.gliding = false
			emit("land", {"actor": a.id, "speed": -a.vel.y})
		np.y = g
		a.vel.y = 0.0
	elif np.y > g + (0.05 if not Ride.on(a) else 0.0):
		if a.grounded and a.vel.y <= 0.0 and np.y - g < Sim.STEP_HEIGHT + 0.05 and g >= a.ground_y - Sim.STEP_HEIGHT:
			np.y = g  # step down small drops while walking
		else:
			a.grounded = false
	a.ground_y = g
	var lim := arena.half_size - 0.5
	np.x = clampf(np.x, -lim, lim)
	np.z = clampf(np.z, -lim, lim)
	a.pos = np
	_update_surface(a)


## Knocked into something solid: the part of the speed that went into it hurts and shakes the balance.
func _slam(a: ActorState, out: Vector3) -> void:
	out.y = 0.0
	if out.length() < 0.01 or a.health <= 0.0:
		return
	var n := out.normalized()
	var into := -(a.vel.x * n.x + a.vel.z * n.z)
	if into < SLAM_SPEED:
		return
	var dmg := minf(SLAM_MAX, (into - SLAM_SPEED) * SLAM_DAMAGE + 2.0)
	a.vel += n * into * 1.15                      # comes off it a little
	dmg = harm(a, dmg)
	a.balance = maxf(1.0, a.balance - dmg * 2.0)
	a.balance_idle = 0.0
	a.stun = maxf(a.stun, 0.3)
	_mark_chain(a)
	emit("slam", {"actor": a.id, "attacker": a.last_attacker, "damage": dmg, "speed": into, "at": a.pos - n * Sim.ACTOR_RADIUS, "dir": -n})


func _update_surface(a: ActorState) -> void:
	a.in_water = arena.in_pool(a.pos.x, a.pos.z) and a.pos.y < arena.pool_level - 0.001 and a.grounded
	if a.in_water:
		a.wetness = 1.0
		var take := minf(a.skin_max - a.water_carried, pool.mass)
		if take > 0.0:
			# The waterskin holds water at ambient: the heat the drawn kg carried leaves the ledger.
			ledger.removed += take * (Sim.WATER_C * (pool.temp - Sim.AMBIENT_C) - Sim.WATER_LATENT_FUSION * (1.0 - pool.liquid))
			a.water_carried += take
			pool.mass -= take
	else:
		_gather_dew(a)
	if Ride.skims(a):
		a.surface = "stone"
		return
	a.surface = arena.surface_at(a.pos.x, a.pos.z, a.pos.y)
	if a.surface == "stone" and a.grounded:
		var pd := puddle_at(a.pos)
		if pd != null and pd.phase == Sim.Phase.FROZEN:
			a.surface = "ice"
		elif pd != null:
			a.surface = "puddle"
			a.wetness = maxf(a.wetness, 0.5)


## Water as the chosen element, with nothing in the hands, draws the damp out of the air: a dry skin never leaves a water fighter without a blow. The air keeps the
## books (mass_ledger.evaporated falls); the skin holds its water at ambient, so no heat moves.
func _gather_dew(a: ActorState) -> void:
	if a.element != Sim.Element.WATER or a.water_carried >= DEW_MAX or a.held_body >= 0 or a.health <= 0.0 or Ride.on(a):
		return
	var m := minf(DEW_RATE * Sim.DT, DEW_MAX - a.water_carried)
	a.water_carried += m
	mass_ledger.evaporated -= m


func _separate_actors() -> void:
	for i in actors.size():
		for j in range(i + 1, actors.size()):
			var a := actors[i]
			var b := actors[j]
			var d := Vector3(b.pos.x - a.pos.x, 0, b.pos.z - a.pos.z)
			var l := d.length()
			var minl := Sim.ACTOR_RADIUS * 2.0
			if l < minl and absf(a.pos.y - b.pos.y) < 1.5:
				var n := d / l if l > 1e-4 else Vector3(1, 0, 0)
				var push := (minl - l) * 0.5
				a.pos -= n * push
				b.pos += n * push


func _push_out_walls(p: Vector3, r: float) -> Vector3:
	for b in bodies:
		if b.alive and b.form == Sim.Form.WALL and b.wall_rise > 0.3:
			p = _push_out_obb(p, r, b)
	return p


func _push_out_obb(p: Vector3, r: float, w: MatBody) -> Vector3:
	var c := cos(w.wall_yaw)
	var s := sin(w.wall_yaw)
	var rel := p - w.pos
	# local: x along wall, z through wall
	var lx := rel.x * c - rel.z * s
	var lz := rel.x * s + rel.z * c
	var hx := w.wall_half.x
	var hz := w.wall_half.z
	var cx := clampf(lx, -hx, hx)
	var cz := clampf(lz, -hz, hz)
	var dx := lx - cx
	var dz := lz - cz
	var d2 := dx * dx + dz * dz
	if d2 >= r * r:
		return p
	if d2 > 1e-8:
		var d := sqrt(d2)
		lx = cx + dx / d * r
		lz = cz + dz / d * r
	else:
		lz = (hz + r) * (1.0 if lz >= 0.0 else -1.0)
	return w.pos + Vector3(lx * c + lz * s, rel.y, -lx * s + lz * c)


func point_in_wall(p: Vector3, w: MatBody, pad: float = 0.0) -> bool:
	var c := cos(w.wall_yaw)
	var s := sin(w.wall_yaw)
	var rel := p - w.pos
	var lx := rel.x * c - rel.z * s
	var lz := rel.x * s + rel.z * c
	return absf(lx) <= w.wall_half.x + pad and absf(lz) <= w.wall_half.z + pad and rel.y >= -0.2 and rel.y <= w.wall_half.y * 2.0 * w.wall_rise + pad


# ============================================================== targeting

func _valid_target(a: ActorState, id: int, look := Vector3.ZERO) -> bool:
	var t := get_actor(id)
	return t != null and t.team != a.team and t.health > 0.0 and _in_sight(a, t, look, true)


## In the open land nobody is aimed at from its other end, and whoever does not fight (straw, the Warden before they are woken) only near by and while
## one looks that way. x: m within which somebody is found, y: beyond which they are lost again.
const OPEN_CALM := Vector2(16.0, 24.0)
const OPEN_FOE := Vector2(90.0, 120.0)

func _in_sight(a: ActorState, t: ActorState, look: Vector3, held: bool) -> bool:
	if not arena.open:
		return true
	var to := Vector3(t.pos.x - a.pos.x, 0.0, t.pos.z - a.pos.z)
	var calm := t.is_dummy or t.calm
	var r := OPEN_CALM if calm else OPEN_FOE
	if to.length() > (r.y if held else r.x):
		return false
	return not calm or look == Vector3.ZERO or to.length() < 3.0 or look.dot(to.normalized()) > (0.25 if held else 0.7)


func _auto_target(a: ActorState, look := Vector3.ZERO) -> int:
	var best := -1
	var bd := INF
	for t in actors:
		if t.team == a.team or t.health <= 0.0 or not _in_sight(a, t, look, false):
			continue
		var d := a.pos.distance_to(t.pos)
		if d < bd:
			bd = d
			best = t.id
	return best


func _cycle_target(a: ActorState, look := Vector3.ZERO) -> void:
	var ids: Array[int] = []
	for t in actors:
		if t.team != a.team and t.health > 0.0 and _in_sight(a, t, look, true):
			ids.append(t.id)
	if ids.is_empty():
		return
	var i := ids.find(a.lock_target)
	a.lock_target = ids[(i + 1) % ids.size()]
	emit("target", {"actor": a.id, "target": a.lock_target})


## World-space aim direction for an action: explicit drag aim, else lock target, else (in the open land) where the stick or the view goes, else facing.
func aim_dir(a: ActorState, it: ActorIntent) -> Vector3:
	if it.aim_active and it.aim_dir.length() > 0.1:
		return Vector3(it.aim_dir.x, 0, it.aim_dir.z).normalized()
	var t := get_actor(a.lock_target)
	if t != null:
		var d := t.pos - a.pos
		d.y = 0
		if d.length() > 0.1:
			return d.normalized()
	elif arena.open and it.look != Vector3.ZERO:
		return it.move.normalized() if it.move.length() > 0.3 else it.look
	return a.forward()


func aim_point(a: ActorState, it: ActorIntent) -> Vector3:
	var t := get_actor(a.lock_target)
	if t != null and not it.aim_active:
		return t.chest()
	return a.chest() + aim_dir(a, it) * 12.0


## Best body for a verb inside a cone in front of the actor. Incoming projectiles
## are preferred, then the closest. Deterministic tie-break by id.
func find_body(a: ActorState, dir: Vector3, reach: float, cone_deg: float, filter: Callable) -> MatBody:
	var best: MatBody = null
	var best_score := INF
	var cos_lim := cos(deg_to_rad(cone_deg))
	for b in bodies:
		if not b.alive or not filter.call(b):
			continue
		var to := b.pos - a.chest()
		var flat := Vector3(to.x, 0, to.z)
		var d := flat.length()
		if d > reach:
			continue
		if d > 0.6 and flat.normalized().dot(dir) < cos_lim:
			continue
		var score := d
		if b.is_projectile() and b.attack_owner != a.id and b.vel.dot(-to) > 0.0:
			score -= 6.0
		if score < best_score - 1e-6 or (absf(score - best_score) <= 1e-6 and best != null and b.id < best.id):
			best = b
			best_score = score
	return best


func puddle_at(p: Vector3) -> MatBody:
	for b in bodies:
		if b.alive and b.form == Sim.Form.PUDDLE:
			if Vector2(p.x - b.pos.x, p.z - b.pos.z).length() < b.radius and absf(p.y - b.pos.y) < 0.3:
				return b
	return null


# ============================================================== resources

## Pays heat for an action: reserve first, then Focus at `per_focus` HU. Returns HU paid.
func pay_heat(a: ActorState, hu: float, allow_partial: bool = true, per_focus: float = Sim.HU_PER_FOCUS) -> float:
	var from_res := minf(a.heat_reserve, hu)
	var rest := hu - from_res
	var focus_need := rest / per_focus
	if focus_need > a.focus + 1e-6:
		if not allow_partial:
			return 0.0
		focus_need = a.focus
		rest = focus_need * per_focus
	a.heat_reserve -= from_res
	spend_focus(a, focus_need)
	ledger.generated += rest
	return from_res + rest


func can_pay_heat(a: ActorState, hu: float) -> bool:
	return a.heat_reserve + a.focus * Sim.HU_PER_FOCUS >= hu - 1e-6


func spend_focus(a: ActorState, f: float) -> bool:
	if f <= 0.0:
		return true
	if a.focus + 1e-6 < f:
		return false
	a.focus = maxf(0.0, a.focus - f)
	a.focus_spent += f
	a.focus_idle = 0.0
	return true


func _regen(a: ActorState) -> void:
	a.focus_idle += Sim.DT
	a.balance_idle += Sim.DT
	# A held guard is a stance, not a rest: neither breath nor balance comes back behind it.
	if a.guarding:
		a.balance_idle = minf(a.balance_idle, Sim.BALANCE_REGEN_DELAY - GUARD_REST)
		a.guard_time += Sim.DT
		if a.guard_time > GUARD_FRESH and a.action != null and a.action.id == "guard":
			spend_focus(a, minf(a.focus, GUARD_TIRE * Sim.DT))
			if a.focus <= 0.0 and a.action.phase == ActionInst.P.CHANNEL:
				emit("insufficient", {"actor": a.id, "what": "focus"})
				set_phase(a, a.action, ActionInst.P.RECOVERY)
	elif a.focus_idle > Sim.FOCUS_REGEN_DELAY and a.action == null:
		a.focus = minf(Sim.FOCUS_MAX, a.focus + Sim.FOCUS_REGEN * Sim.DT)
	elif a.focus_idle > Sim.FOCUS_REGEN_DELAY:
		a.focus = minf(Sim.FOCUS_MAX, a.focus + Sim.FOCUS_REGEN * Sim.FOCUS_REGEN_BUSY * Sim.DT)
	if not a.guarding:
		a.guard_time = maxf(0.0, a.guard_time - GUARD_REFRESH * Sim.DT)
	if a.balance_idle > Sim.BALANCE_REGEN_DELAY:
		a.balance = minf(Sim.BALANCE_MAX, a.balance + Sim.BALANCE_REGEN * Sim.DT)
	if a.heat_reserve > 0.0:
		var d := minf(a.heat_reserve, Sim.RESERVE_DISSIPATE * Sim.DT) if not a.boons.has("banked_fire") else 0.0
		a.heat_reserve -= d
		ledger.reserve_dissipated += d


## The other's matter is theirs no longer (sent back, caught, blown home): breath and footing for whoever did it.
func reward_turn(a: ActorState, verb: String, body_id: int = -1) -> void:
	var f := minf(TURN_FOCUS, Sim.FOCUS_MAX - a.focus)
	a.focus += f
	a.balance = minf(Sim.BALANCE_MAX, a.balance + TURN_POISE)
	emit("turned", {"actor": a.id, "verb": verb, "body": body_id, "focus": f})


# ============================================================== hits

## Applies a hit to an actor. info: attacker, attack_id, damage, balance, knock (Vector3),
## kind, from (Vector3). Returns "dup", "evaded", "perfect", "block", "hit", "knockdown".
func hit_actor(t: ActorState, info: Dictionary) -> String:
	var aid: int = info.attack_id
	if t.hits_taken.has(aid):
		return "dup"
	t.hits_taken[aid] = tick
	var from: Vector3 = info.get("from", t.pos + t.forward())
	var to_src := from - t.pos
	to_src.y = 0
	var facing_ok := to_src.length() < 0.01 or t.forward().dot(to_src.normalized()) > -0.15
	var dmg: float = info.damage
	var bal: float = info.balance
	var kind: String = info.get("kind", "")
	if t.iframes > 0.0:
		emit("evaded", {"actor": t.id, "attacker": info.get("attacker", -1), "attack": aid, "kind": kind})
		t.last_result = "evaded"
		return "evaded"
	if t.guarding and facing_ok and not info.get("unblockable", false):
		if perfect_guard(t):
			emit("perfect_deflect", {"actor": t.id, "attacker": info.get("attacker", -1), "attack": aid, "kind": kind})
			t.last_result = "perfect"
			t.blocked_tick = tick
			var att := get_actor(info.get("attacker", -1))
			if strikes_now(att, aid):
				rebuff(att, t, open_after(att.action))
			elif att != null and att.pos.distance_to(t.pos) < 3.0:
				unbalance(att, 18.0, info)
			return "perfect"
		t.health = maxf(0.0, t.health - dmg * 0.12)
		t.balance -= bal * 0.55
		t.balance_idle = 0.0
		var kb: Vector3 = info.get("knock", Vector3.ZERO)
		t.vel += kb * 0.35
		emit("block", {"actor": t.id, "attacker": info.get("attacker", -1), "attack": aid, "damage": dmg * 0.12, "kind": kind,
			"full_damage": dmg, "full_balance": bal})      # full_*: what it would have been without the guard
		t.last_result = "block"
		t.blocked_tick = tick
		_recoil(info)
		if t.balance <= 0.0:
			_stagger(t, "guard_break", 0.7, info)
			t.balance = 35.0
			return "guard_break"
		return "block"
	if kind == "lightning" and t.wetness > 0.3:
		dmg *= Conduction.WET_FACTOR
	var downed := t.stun_kind == "knockdown" and t.stun > 0.0
	if downed:
		# Already on the floor: half the harm, and they get up as they would have.
		dmg *= DOWNED
		bal = 0.0
	elif tick <= t.reel_until:
		dmg *= REELING
	if Ride.on(t):
		bal *= float(Moves.DEFS.ride.shaken)
	dmg = harm(t, dmg)
	t.balance -= bal
	t.balance_idle = 0.0
	t.last_attacker = int(info.get("attacker", -1))
	var knock: Vector3 = info.get("knock", Vector3.ZERO)
	t.vel += knock
	if knock.y > 0.0:
		t.grounded = false
	t.last_hit_dir = -to_src.normalized() if to_src.length() > 0.01 else -t.forward()
	var res := "hit"
	if downed:
		pass
	elif t.balance <= 0.0:
		_stagger(t, "knockdown", 1.1, info)
		t.balance = BALANCE_RISEN
		res = "knockdown"
	elif bal >= 25.0:
		_stagger(t, "heavy", 0.5, info)
		t.light_run = 0
	else:
		t.light_run = t.light_run + 1 if tick - t.light_tick < int(BRACE_FORGET * Sim.HZ) else 1
		t.light_tick = tick
		if t.light_run > BRACE_AFTER:
			res = "braced"            # a flurry can't hold anybody for ever: they stand it and may strike back
			if Ride.on(t):
				interrupt_action(t, "hit")
		else:
			_stagger(t, "light", 0.26, info)
	emit("hit", {"actor": t.id, "attacker": info.get("attacker", -1), "damage": dmg, "kind": kind,
		"result": res, "body": info.get("body", -1), "attack": aid, "balance": bal})
	t.last_result = res
	return res


## A close strike that is caught on a guard bounces: the striker is open a moment longer.
func _recoil(info: Dictionary) -> void:
	var att := get_actor(info.get("attacker", -1))
	if strikes_now(att, int(info.attack_id)):
		att.action.data["recoil"] = RECOIL


## True while `a` stands in the very strike `attack_id` (a close one: what flies has left its thrower's hands).
func strikes_now(a: ActorState, attack_id: int) -> bool:
	return a != null and a.action != null and a.action.attack_id == attack_id and a.action.phase == ActionInst.P.ACTIVE


## How long a striker stands open after a perfect guard: the rest of the strike as after a block, and REBUFF_MORE.
func open_after(inst: ActionInst) -> float:
	return maxf(0.0, _active_of(inst) - inst.t) + float(inst.def.recovery) + RECOIL + REBUFF_MORE


## A close strike met a perfect guard of `by`: the striker is thrown off balance and stands open for `secs`. `cost`: what is
## still to pay when the same guard has already hurt him with his own blow.
func rebuff(att: ActorState, by: ActorState, secs: float, cost: float = REBUFF) -> void:
	if att.health <= 0.0 or att.stun_kind == "knockdown" and att.stun > 0.0:
		return
	var away := Vector3(att.pos.x - by.pos.x, 0.0, att.pos.z - by.pos.z)
	att.last_hit_dir = away.normalized() if away.length() > 0.01 else -att.forward()
	att.vel += att.last_hit_dir * maxf(0.0, REBUFF_SHOVE - att.vel.dot(att.last_hit_dir))
	var info := {"attacker": by.id}
	if not unbalance(att, cost, info):
		_stagger(att, "rebuff", secs, info)


## Takes Balance outside a hit. Balance 0 is a knockdown here too: true when it came to that.
func unbalance(a: ActorState, cost: float, info: Dictionary) -> bool:
	a.balance -= cost
	a.balance_idle = 0.0
	if a.balance > 0.0:
		return false
	_stagger(a, "knockdown", 1.1, info)
	a.balance = BALANCE_RISEN
	return true


## Takes health, whatever the cause. While the victim has not had the time to answer since the last blow, everything counts
## towards one chain, and a chain ends at CHAIN_MAX. Returns what was really taken.
func harm(t: ActorState, dmg: float) -> float:
	if tick > t.chain_until:
		t.chain_harm = 0.0
	else:
		dmg = clampf(dmg, 0.0, maxf(0.0, CHAIN_MAX - t.chain_harm))
	t.chain_until = maxi(t.chain_until, tick)
	t.chain_harm += dmg
	t.health = maxf(0.0, t.health - dmg)
	return dmg


func _mark_chain(t: ActorState) -> void:
	if tick > t.chain_until:
		t.chain_harm = 0.0
	t.chain_until = tick + ceili((t.stun + REEL_GRACE) * Sim.HZ)


func _stagger(t: ActorState, kind: String, dur: float, info: Dictionary) -> void:
	if t.action != null:
		interrupt_action(t, "hit")
	t.guarding = false
	t.gliding = false
	t.stun = maxf(t.stun, dur)
	t.stun_kind = kind
	if kind == "light" or kind == "heavy":
		t.reel_until = tick + ceili((t.stun + REEL_GRACE) * Sim.HZ)
	_mark_chain(t)
	# A press that was waiting its turn outlives a light stagger; a longer one swallows it, and says so.
	if t.buffered != "" and dur > STUN_BUFFER:
		_refuse(t, t.buffered, "stunned")
		t.buffered = ""
	# Who did it; -1 when nobody did, or when their own blow came back at them.
	var by := int(info.get("attacker", -1))
	emit("stagger", {"actor": t.id, "kind": kind, "attacker": by if by != t.id else -1})


func perfect_guard(t: ActorState) -> bool:
	if not t.guarding or t.guard_tick < 0:
		return false
	if t.action != null and t.action.data.get("mashed", false):
		return false
	return float(tick - t.guard_tick) * Sim.DT <= Moves.PERFECT_WINDOW


## Element whose guard rules apply: a running guard keeps the element it started with
## (switching mid-guard only affects the next action).
func guard_element(a: ActorState) -> int:
	if a.action != null and a.action.id == "guard":
		return a.action.element
	return a.element


## Cone query helper for melee-range elemental strikes.
func actors_in_cone(a: ActorState, dir: Vector3, rng_m: float, cone_deg: float) -> Array[ActorState]:
	var out: Array[ActorState] = []
	var cos_lim := cos(deg_to_rad(cone_deg))
	for t in actors:
		if t == a or t.team == a.team or t.health <= 0.0:
			continue
		var to := t.pos - a.pos
		to.y = 0
		var d := to.length()
		if d > rng_m + Sim.ACTOR_RADIUS:
			continue
		if d > 0.5 and to.normalized().dot(dir) < cos_lim:
			continue
		if not arena.has_los(a.chest(), t.chest()):
			continue
		if _wall_between(a.chest(), t.chest()):
			continue
		out.append(t)
	return out


func _wall_between(p0: Vector3, p1: Vector3) -> bool:
	return wall_hit(p0, p1) >= 0.0


## Exact segment test against raised earth walls (oriented boxes). Returns t in 0..1 or -1.
func wall_hit(p0: Vector3, p1: Vector3) -> float:
	var best := -1.0
	for b in bodies:
		if not b.alive or b.form != Sim.Form.WALL or b.wall_rise <= 0.5:
			continue
		var c := cos(b.wall_yaw)
		var s := sin(b.wall_yaw)
		var r0 := p0 - b.pos
		var r1 := p1 - b.pos
		var l0 := Vector3(r0.x * c - r0.z * s, r0.y, r0.x * s + r0.z * c)
		var l1 := Vector3(r1.x * c - r1.z * s, r1.y, r1.x * s + r1.z * c)
		var mn := Vector3(-b.wall_half.x, -0.2, -b.wall_half.z)
		var mx := Vector3(b.wall_half.x, b.wall_half.y * 2.0 * b.wall_rise, b.wall_half.z)
		var t := ArenaMap._slab(l0, l1 - l0, mn, mx)
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
	return best


func los(p0: Vector3, p1: Vector3) -> bool:
	return arena.has_los(p0, p1) and not _wall_between(p0, p1)


# ============================================================== grips / control

## Queue a control attempt; resolved after all actors acted this tick.
func request_grip(a: ActorState, b: MatBody, strength: float, verb: String) -> void:
	if b.mass > a.max_control_mass:
		emit("control_fail", {"actor": a.id, "body": b.id, "reason": "mass", "mass": b.mass})
		return
	_grips.append({"actor": a.id, "body": b.id, "strength": strength, "verb": verb, "inst": a.action})


func grip_strength(a: ActorState, b: MatBody, base: float, reach: float) -> float:
	var d := a.chest().distance_to(b.pos)
	var falloff := 1.0 - 0.45 * clampf((d - 2.0) / maxf(reach - 2.0, 0.1), 0.0, 1.0)
	var mass_pen := 0.35 * clampf(b.mass / a.max_control_mass, 0.0, 1.0)
	var focus_pen := 0.0 if a.focus > 5.0 else 0.3
	return maxf(0.0, base * falloff - mass_pen - focus_pen)


func _resolve_grips() -> void:
	if _grips.is_empty():
		return
	_grips.sort_custom(func(x, y):
		if x.body != y.body:
			return x.body < y.body
		if not is_equal_approx(x.strength, y.strength):
			return x.strength > y.strength
		return x.actor < y.actor)
	var done := {}
	for g in _grips:
		var b := get_body(g.body)
		var a := get_actor(g.actor)
		if b == null or not b.alive or a == null:
			continue
		# The request is withdrawn unless the action that reached is still channelling: a whiff,
		# release or cancel later in the tick, or a hit from a later actor, never leaves an orphan hold.
		if a.stun > 0.0 or a.action == null or a.action != g.inst or a.action.phase != ActionInst.P.CHANNEL:
			continue
		if done.has(b.id):
			if b.controller != a.id:
				emit("control_fail", {"actor": a.id, "body": b.id, "reason": "contest"})
			continue
		done[b.id] = true
		if b.controller == a.id:
			b.authority = g.strength
			continue
		var holder := 0.0
		if b.controller >= 0:
			holder = b.authority
		elif b.residual_owner >= 0 and b.residual_owner != a.id:
			holder = b.residual_authority
		if g.strength > holder + (GRIP_MARGIN if holder > 0.0 else 0.0) and g.strength > 0.05:
			var prev := b.controller
			if prev >= 0:
				var pa := get_actor(prev)
				if pa != null:
					pa.held_body = -1
					emit("control_lost", {"actor": prev, "body": b.id, "reason": "contest", "by": a.id})
			take_control(a, b, g.strength, g.verb)
		else:
			emit("control_fail", {"actor": a.id, "body": b.id, "reason": "contest"})
	_grips.clear()


func take_control(a: ActorState, b: MatBody, strength: float, verb: String) -> void:
	# Catching a moving body: its momentum goes into the catcher (pushback + Focus).
	var impulse := b.vel * b.mass
	if impulse.length() > 20.0:
		var push := impulse / Sim.ACTOR_MASS * 0.45
		push.y = 0.0
		a.vel += push
		spend_focus(a, minf(a.focus, impulse.length() * 0.02))
		emit("intercept", {"actor": a.id, "body": b.id, "impulse": impulse.length(), "verb": verb})
	if a.held_body >= 0 and a.held_body != b.id:
		release_body(a, Vector3.ZERO, false)
	if b.form != Sim.Form.WAVE and b.wave_path.size() > 0:
		b.wave_path = PackedVector3Array()   # a lifted ridge gathers into a chunk
		emit("reform", {"body": b.id})
	var caught := b.attack_id != 0 and b.attack_owner >= 0 and b.attack_owner != a.id
	b.controller = a.id
	b.authority = strength
	b.residual_owner = -1
	b.residual_authority = 0.0
	b.attack_id = 0
	b.attack_owner = -1
	b.hit_set.clear()
	b.on_ground = false
	b.rest_time = 0.0
	b.age = 0.0                      # remnant lifetime / trim order count from the last hold
	b.hold_point = a.hand_point()    # never home to a stale point before the action sets one
	b.touch(a.id, verb, tick)
	a.held_body = b.id
	emit("control_won", {"actor": a.id, "body": b.id, "verb": verb})
	if caught:
		reward_turn(a, "catch", b.id)


## Releases the held body; with a velocity it becomes a projectile (new attack instance).
func release_body(a: ActorState, v: Vector3, as_attack: bool, damage: float = 0.0, balance: float = 0.0) -> MatBody:
	var b := get_body(a.held_body)
	a.held_body = -1
	if b == null or not b.alive:
		return null
	b.controller = -1
	b.authority = 0.0
	b.vel = v
	b.residual_owner = a.id
	b.residual_authority = RESIDUAL_START
	b.touch(a.id, "release", tick)
	if as_attack:
		b.attack_id = new_attack_id()
		b.attack_owner = a.id
		b.hit_set.clear()
		b.hit_set[a.id] = true
		b.damage = damage
		b.balance_damage = balance
	emit("release", {"actor": a.id, "body": b.id, "attack": as_attack})
	return b


func held(a: ActorState) -> MatBody:
	var b := get_body(a.held_body)
	if b == null or not b.alive or b.controller != a.id:
		a.held_body = -1
		return null
	return b


# ============================================================== bodies

func _update_bodies() -> void:
	var dt := Sim.DT
	for b in bodies:
		if not b.alive:
			continue
		b.age += dt
		if b.residual_authority > 0.0:
			b.residual_authority = maxf(0.0, b.residual_authority - RESIDUAL_DECAY * dt)
			if b.residual_authority <= 0.0:
				b.residual_owner = -1
		# Most bodies are cold stones lying about: for them everything below comes to this.
		if b.on_ground and b.controller < 0 and b.mat == Sim.Mat.STONE and b.form == Sim.Form.CHUNK and b.phase == Sim.Phase.SOLID \
				and b.liquid <= 0.0 and b.temp - Sim.AMBIENT_C <= 0.5 and not b.static_body and b.vel.length() < 0.05 and b.rest_time > 0.0:
			b.rest_time += dt
			if b.max_life > 0.0 and b.age > b.max_life and b.attack_id == 0:
				decay_body(b, "lifetime")
			continue
		var held_by := get_actor(b.controller) if b.controller >= 0 else null
		# --- thermal
		var insulated := held_by != null and b.is_stone() and b.liquid > 0.0 and (held_by.has("magma") or held_by.has("heat_draw"))
		if insulated:
			if not spend_focus(held_by, Sim.HOLD_UPKEEP_FOCUS * dt):
				emit("control_lost", {"actor": held_by.id, "body": b.id, "reason": "focus"})
				release_body(held_by, Vector3.ZERO, false)
				held_by = null
		elif not b.static_body and b.form != Sim.Form.CLOUD and b.sheet < 0:
			# Slow Coals: a third of the time passes for the heat of a stone its bearer has touched.
			var slow := b.is_stone() and b.last_actor >= 0 and get_actor(b.last_actor) != null and get_actor(b.last_actor).boons.has("slow_coals")
			ledger.ambient += Thermal.ambient_step(b, dt / 3.0 if slow else dt)
		var old_phase := b.phase
		if Thermal.update_phase(b):
			emit("phase", {"body": b.id, "from": Sim.PHASE_NAMES[old_phase], "to": Sim.PHASE_NAMES[b.phase]})
			_on_phase_changed(b, old_phase)
		if not b.alive:
			continue
		# --- motion
		if held_by != null:
			b.wind = {}                    # out of the wind into somebody's hands
			var to := b.hold_point - b.pos
			var v := to * HOLD_PULL
			var most := 34.0 if arena.open else 22.0       # a ride out there is faster than that
			if v.length() > most:
				v = v.normalized() * most
			b.vel = v
			b.pos += v * dt
			if b.form == Sim.Form.WAVE:
				b.form = Sim.Form.CHUNK
			if held_by.chest().distance_to(b.pos) > 11.0:
				emit("control_lost", {"actor": held_by.id, "body": b.id, "reason": "range"})
				release_body(held_by, b.vel, false)
			continue
		match b.form:
			Sim.Form.WAVE:
				_update_wave(b, dt)
			Sim.Form.WALL:
				_update_wall(b, dt)
			Sim.Form.POOL, Sim.Form.PUDDLE:
				pass
			Sim.Form.CLOUD:
				b.pos += (b.vel + Vector3(0, 0.6, 0)) * dt
				b.vel *= 0.96
				var out := arena.half_size - 0.4           # wind drives it against the outer wall, not through
				if absf(b.pos.x) > out or absf(b.pos.z) > out:
					b.pos = Vector3(clampf(b.pos.x, -out, out), b.pos.y, clampf(b.pos.z, -out, out))
					b.vel *= 0.5
				if b.age > b.max_life:
					mass_ledger.vapor += b.mass
					remove_body(b, "dissipated")
			_:
				if b.wind.is_empty():
					_update_ballistic(b, dt)
				else:
					Gale.carry(self, b, dt)
		if b.max_life > 0.0 and b.age > b.max_life and b.alive and b.form != Sim.Form.CLOUD and b.attack_id == 0:
			decay_body(b, "lifetime")   # a live projectile is never removed mid-flight


func _on_phase_changed(b: MatBody, old_phase: int) -> void:
	if b.is_stone():
		if b.phase == Sim.Phase.SOLID and b.form == Sim.Form.WAVE:
			b.form = Sim.Form.CHUNK
			b.vel = Vector3.ZERO
			b.attack_id = 0
			b.on_ground = true
			b.max_life = Sim.REMNANT_LIFETIME
			b.age = 0.0
			emit("transform", {"body": b.id, "at": b.pos, "from": "wave", "to": "rock", "why": "cooled"})
		elif b.phase == Sim.Phase.SOLID and b.form == Sim.Form.BLOB:
			b.form = Sim.Form.CHUNK
			b.max_life = Sim.REMNANT_LIFETIME
			b.age = 0.0
			emit("transform", {"body": b.id, "at": b.pos, "from": "lava", "to": "rock", "why": "cooled"})
		elif b.phase == Sim.Phase.MOLTEN and old_phase != Sim.Phase.MOLTEN and b.form == Sim.Form.CHUNK:
			b.form = Sim.Form.BLOB
			emit("transform", {"body": b.id, "at": b.pos, "from": "stone", "to": "molten", "why": "heated"})
	elif b.is_water():
		if b.phase == Sim.Phase.LIQUID and old_phase == Sim.Phase.FROZEN:
			if b.controller >= 0:
				b.form = Sim.Form.STREAM         # ice thawed in the hands is water in the hands
			elif b.form == Sim.Form.SHARD or b.form == Sim.Form.CHUNK:
				b.form = Sim.Form.PUDDLE
				b.vel = Vector3.ZERO
				b.attack_id = 0
				b.pos.y = arena.ground_height(b.pos.x, b.pos.z, b.pos.y + 0.2)
				b.update_radius_puddle()
				emit("transform", {"body": b.id, "at": b.pos, "from": "ice", "to": "water", "why": "melted"})
				_merge_puddle(b)
			elif b.form == Sim.Form.PUDDLE:
				emit("transform", {"body": b.id, "at": b.pos, "from": "ice", "to": "water", "why": "melted"})
		elif b.phase == Sim.Phase.FROZEN:
			emit("transform", {"body": b.id, "at": b.pos, "from": "water", "to": "ice", "why": "frozen"})


func _update_ballistic(b: MatBody, dt: float) -> void:
	if b.static_body:
		return
	if b.on_ground and b.vel.length() < 0.05:
		var off := _off_others(b) if b.rest_time <= 0.0 else Vector3.ZERO
		if off == Vector3.ZERO:
			b.rest_time += dt
			_quench_contact(b, dt)   # lava at rest in water still quenches
			return
		b.vel = off
	b.vel.y -= Sim.GRAVITY * dt
	if b.vel.length() > b.max_speed:
		b.vel = b.vel.normalized() * b.max_speed
	var np := b.pos + b.vel * dt
	var bottom := b.radius * (0.25 if b.form == Sim.Form.BLOB else 0.8)
	# What lies under the body is ground (below), only the sides of a solid stop it.
	var feet := b.pos.y - bottom
	var t := arena.segment_hit(b.pos, np, b.radius * 0.8, feet + 0.02)
	if t == 0.0:
		# It overlaps a side already, let go or grown there: moved clear of it, or it would hang in the air for good.
		var out := arena.push_out(Vector3(b.pos.x, feet, b.pos.z), b.radius * 0.8 + 0.01, bottom + b.radius * 0.8, 0.02)
		out.y = b.pos.y
		np += out - b.pos
		t = arena.segment_hit(out, np, b.radius * 0.8, feet + 0.02)
		b.pos = out
		if t == 0.0:
			t = -1.0       # past a corner: nearer to it than the grown box, but clear of the stone itself
	if b.form == Sim.Form.SHARD and b.attack_id != 0:
		IceFloor.trail(self, b, np)
	if b.vel.length_squared() > Clash.MIN_SPEED * Clash.MIN_SPEED and Clash.takes_part(b):
		np = Clash.sweep(self, b, np)
	var hit_wall_body: MatBody = null
	for w in bodies:
		if w.alive and w.form == Sim.Form.WALL and w.wall_rise > 0.3 and w != b and point_in_wall(np, w, b.radius * 0.7):
			if b.attack_id != 0:
				if w.last_actor == b.attack_owner:
					continue   # a fighter's own wall launches, never blocks, their shot
				hit_wall_body = w
				break
			# Inert bodies are never stuck in or grinding a wall: they're pushed clear of it.
			np = _push_out_obb(np, b.radius, w)
	if hit_wall_body != null:
		_body_hits_wall(b, hit_wall_body)
		return
	if t >= 0.0:
		np = b.pos.lerp(np, maxf(0.0, t - 0.02))
		var thrown := b.attack_id != 0
		_body_impact(b, "wall", arena.face_at(np, Vector3(b.vel.x, 0.0, b.vel.z), b.radius * 1.4 + 0.1))
		if thrown and b.is_stone():
			Cover.struck(self, np, b.radius + 0.1, b.vel, b.mass * b.vel.length(), b.attack_owner)
		b.vel = Vector3(-b.vel.x * 0.15, maxf(b.vel.y, 0.0) * 0.2, -b.vel.z * 0.15)
	else:
		# Over the court's walls the air ends in line with them: a stone thrown that high comes down inside.
		var lim := arena.half_size - b.radius * 0.8
		if absf(np.x) > lim:
			np.x = signf(np.x) * (lim - 0.01)
			b.vel.x *= -0.15
		if absf(np.z) > lim:
			np.z = signf(np.z) * (lim - 0.01)
			b.vel.z *= -0.15
	if b.on_ground and arena.in_pool(np.x, np.z) and not arena.iced(np.x, np.z) and not arena.in_pool(b.pos.x, b.pos.z) and b.is_stone() and b.liquid <= 0.0 \
			and Vector2(np.x - b.rolls_from.x, np.z - b.rolls_from.z).length() > KERB:
		b.vel *= -0.15
		np = b.pos
	var g := arena.ground_height(np.x, np.z, np.y + 0.3)
	if np.y - bottom <= g:
		np.y = g + bottom
		if not arena.sheets.is_empty() and b.is_stone() and IceFloor.press(self, b, np, -b.vel.y):
			b.pos = np                    # through it, into the water
			b.on_ground = false
			return
		if b.vel.y < -2.0 and b.attack_id != 0:
			_body_impact(b, "ground", {"at": Vector3(np.x, g, np.z), "normal": Vector3.UP})
			if g > 1.0 and b.is_stone():
				Cover.struck(self, np, b.radius + 0.1, b.vel, b.mass * -b.vel.y, b.attack_owner)
		if b.mat == Sim.Mat.WATER and b.phase == Sim.Phase.LIQUID:
			b.pos = np
			_water_to_puddle(b)
			return
		if b.form == Sim.Form.SHARD:
			b.pos = np
			if b.attack_id != 0:
				IceFloor.ends(self, b, Vector3(np.x, g, np.z))
			_shatter(b)
			return
		if b.form == Sim.Form.CHUNK and b.is_stone() and b.liquid <= 0.0:
			np = _roll(b, np, dt)
		else:
			b.vel.y = 0.0
			b.vel *= 0.82 if b.form != Sim.Form.BLOB else 0.3
		b.on_ground = true
		if b.vel.length() < 0.4:
			b.vel = Vector3.ZERO
			b.attack_id = 0
	else:
		b.on_ground = false
	b.pos = np
	_quench_contact(b, dt)


## Stones lie beside each other, not in one another: one that has come to rest in another's place rolls off it, and the lighter one makes room as well.
## Zero once it lies free, or finds no room (`shoves`).
func _off_others(b: MatBody) -> Vector3:
	if b.shoves >= SHOVES or not Clash.takes_part(b) or b.attack_id != 0:
		return Vector3.ZERO
	var way := Vector3.ZERO
	var in_one := false
	for o in bodies:
		if o == b or not o.on_ground or not Clash.takes_part(o):
			continue
		var reach := (b.radius + o.radius) * LIES_FREE
		var d := b.pos - o.pos
		if d.length_squared() >= reach * reach:
			continue
		in_one = true
		d.y = 0.0
		var from := d.normalized() if d.length() > 0.02 else Vector3.RIGHT.rotated(Vector3.UP, b.id * 2.4)
		way += from * (reach - d.length())
		if o.mass < b.mass and o.rest_time > 0.0 and not o.static_body and o.shoves < SHOVES:
			o.shoves += 1
			o.vel = -from * PARTS
			o.rest_time = 0.0
	if not in_one:
		b.shoves = 0
		return Vector3.ZERO
	b.shoves += 1
	way = way.normalized() if way.length() > 0.02 else Vector3.RIGHT.rotated(Vector3.UP, b.id * 2.4)
	for turn: float in [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4]:      # along a side rather than into it, and not into the pool
		var to := b.pos + way.rotated(Vector3.UP, turn) * b.radius
		if arena.segment_hit(b.pos, to, b.radius * 0.8, b.pos.y - b.radius * 0.8 + 0.02) < 0.0 and (arena.in_pool(b.pos.x, b.pos.z) or not arena.in_pool(to.x, to.z)):
			return way.rotated(Vector3.UP, turn) * PARTS
	b.shoves = SHOVES
	return Vector3.ZERO


## A cold stone on the floor rolls out under a constant drag. It hurts nobody once it is slow, and the kerb keeps it out of the water unless it came
## down right beside it. Returns where it comes to.
func _roll(b: MatBody, np: Vector3, dt: float) -> Vector3:
	if not b.on_ground:
		b.rolls_from = np
		if b.vel.y < -LANDS_HARD:
			b.vel *= LAND_KEEP
	b.vel.y = 0.0
	b.vel = b.vel.move_toward(Vector3.ZERO, ROLL_DRAG * dt)
	if b.vel.length() < Clash.LIVE:
		b.attack_id = 0
	return np


## Molten/softened stone touching the pool or a puddle is quenched, moving or at rest.
func _quench_contact(b: MatBody, dt: float) -> void:
	if not arena.sheets.is_empty() and b.is_stone() and IceFloor.scorch(self, b, dt):
		return
	if not b.is_stone() or b.liquid <= 0.0:
		return
	if arena.in_pool(b.pos.x, b.pos.z) and b.pos.y < arena.pool_level + 0.1:
		_quench(b, pool, dt)
		return
	var pd := puddle_at(b.pos)
	if pd != null:
		_quench(b, pd, dt)


## `face`: where it struck (ArenaMap.face_at): {at, normal, room (of an upright face)}, empty when no side of a solid was found.
## The event is told before the body turns: `dir` is the way it came.
func _body_impact(b: MatBody, what: String, face: Dictionary) -> void:
	emit("impact", {"body": b.id, "on": what, "speed": b.vel.length(), "mass": b.mass, "dir": b.vel.normalized(),
		"at": face.get("at", b.pos), "normal": face.get("normal", Vector3.ZERO), "room": face.get("room", 0.0)})
	if b.form == Sim.Form.SHARD:
		_shatter(b)
		return
	b.attack_id = 0


func _body_hits_wall(b: MatBody, w: MatBody) -> void:
	if b.attack_id == 0:
		return
	var owner := get_actor(w.controller if w.controller >= 0 else w.last_actor)
	var perfect := owner != null and owner.guarding and owner.wall_body == w.id and perfect_guard(owner)
	if perfect and b.is_stone() and b.mass <= owner.max_control_mass and b.attack_owner != owner.id:
		var tgt := get_actor(b.attack_owner)
		var dir := (tgt.chest() - b.pos).normalized() if tgt != null else owner.forward()
		var spd := maxf(Vector2(b.vel.x, b.vel.z).length(), 12.0) * 1.05
		b.vel = ActEarth.launch_vel(b.pos, tgt.chest(), ActEarth.return_speed(b.pos, tgt, spd)) if tgt != null else dir * spd
		b.attack_id = new_attack_id()
		b.attack_owner = owner.id
		b.hit_set.clear()
		b.hit_set[owner.id] = true
		b.residual_owner = owner.id
		b.residual_authority = RESIDUAL_START
		b.pos += dir * 0.3
		b.touch(owner.id, "redirect", tick)
		emit("perfect_deflect", {"actor": owner.id, "body": b.id, "verb": "redirect", "kind": "stone"})
		reward_turn(owner, "redirect", b.id)
		return
	var momentum := b.vel.length() * b.mass
	w.wall_damage_add(momentum / 900.0)
	b.vel = -b.vel * 0.12
	b.vel.y = 1.0
	b.attack_id = 0
	if owner != null:
		owner.blocked_tick = tick
	emit("block", {"actor": owner.id if owner != null else -1, "body": b.id, "kind": "wall", "wall": w.id, "full_damage": b.damage, "full_balance": b.balance_damage})
	if b.is_stone() and b.liquid > 0.0:
		pass
	if w.wall_damage >= 1.0:
		_crumble_wall(w)


func _crumble_wall(w: MatBody) -> void:
	if w.attack_id != 0:
		w.attack_id = 0
		emit("shove_end", {"body": w.id, "at": w.pos})      # shot to pieces on its way
	emit("wall_crumble", {"body": w.id})
	var owner := get_actor(w.last_actor)
	if owner != null and owner.wall_body == w.id:
		owner.wall_body = -1
	# Rubble: two usable 20 kg stones split off, the rest sinks back into the ground.
	for k in 2:
		var off := Vector3(cos(w.wall_yaw), 0, -sin(w.wall_yaw)) * (0.5 if k == 0 else -0.5)
		var c := split_body(w, Sim.STONE_SHOT_MASS, w.pos + off + Vector3(0, 0.4, 0))
		c.form = Sim.Form.CHUNK
		c.vel = Vector3(0, 2.0, 0)
		c.max_life = Sim.REMNANT_LIFETIME
		c.update_radius()
	mass_ledger.ground_returned += w.mass
	ledger.removed += w.thermal_energy()
	w.mass = 0.0
	remove_body(w, "crumbled")


func _update_wall(w: MatBody, dt: float) -> void:
	if w.attack_id != 0:
		Ram.step(self, w, dt)
		return
	var owner := get_actor(w.last_actor)
	var keep := owner != null and owner.wall_body == w.id and (owner.guarding or (owner.action != null and int(owner.action.data.get("shove", -1)) == w.id))
	if keep:
		w.wall_rise = minf(1.0, w.wall_rise + dt / 0.14)
		w.age = 0.0
	else:
		w.wall_rise -= dt / 0.35
		if w.wall_rise <= 0.0:
			mass_ledger.ground_returned += w.mass
			ledger.removed += w.thermal_energy()
			if owner != null and owner.wall_body == w.id:
				owner.wall_body = -1
			remove_body(w, "sank")


func _update_wave(b: MatBody, dt: float) -> void:
	var pour_def: Dictionary = Moves.DEFS.pour
	var speed := float(pour_def.wave_speed) * Thermal.flow_factor(b)
	if b.wave_budget <= 0.0 or speed < 0.35:
		_settle_wave(b, "budget" if b.wave_budget <= 0.0 else "viscous")
		return
	# The pouring fighter keeps bending the wave toward their target while it is fluid
	# (fantasy rule: limited turn rate, fades as it cools).
	var owner := get_actor(b.attack_owner)
	if owner != null and b.liquid > 0.4:
		var tgt := get_actor(owner.lock_target)
		if tgt != null:
			var to := tgt.pos - b.pos
			to.y = 0.0
			if to.length() > 1.0:
				var want := atan2(to.x, to.z)
				var cur := atan2(b.wave_dir.x, b.wave_dir.z)
				var diff := wrapf(want - cur, -PI, PI)
				var max_turn := deg_to_rad(WAVE_TURN_RATE) * dt * Thermal.flow_factor(b)
				if absf(diff) < deg_to_rad(70.0):
					cur += clampf(diff, -max_turn, max_turn)
					b.wave_dir = Vector3(sin(cur), 0.0, cos(cur))
	var stepv := b.wave_dir * speed * dt
	var np := b.pos + stepv
	var g0 := b.pos.y
	var raw_top := arena.ground_height(np.x, np.z, g0, 100.0)
	var blocked := raw_top > g0 + Sim.WAVE_STEP
	for w in bodies:
		if w.alive and w.form == Sim.Form.WALL and w.wall_rise > 0.3 and point_in_wall(np + Vector3(0, 0.2, 0), w, b.wave_width * 0.3):
			blocked = true
			emit("block", {"actor": w.last_actor, "body": b.id, "kind": "wave_wall", "wall": w.id})
			break
	if blocked:
		emit("wave_blocked", {"body": b.id, "at": b.pos})
		_settle_wave(b, "blocked")
		return
	var g1 := arena.ground_height(np.x, np.z, g0, Sim.WAVE_STEP)
	if g1 < g0 - 0.1:
		b.wave_budget -= 1.0
		emit("wave_drop", {"body": b.id, "from": g0, "to": g1})
	np.y = g1
	b.vel = stepv / dt
	b.pos = np
	b.wave_budget -= stepv.length()
	if b.wave_path.is_empty() or b.wave_path[b.wave_path.size() - 1].distance_to(np) > 0.35:
		b.wave_path.append(np)
		if b.wave_path.size() > 28:
			b.wave_path.remove_at(0)
	if not arena.sheets.is_empty() and IceFloor.scorch(self, b, dt):
		return
	if arena.in_pool(np.x, np.z):
		_quench(b, pool, dt)
	var pd := puddle_at(np)
	if pd != null:
		_quench(b, pd, dt)


func _settle_wave(b: MatBody, why: String) -> void:
	b.form = Sim.Form.BLOB if b.liquid > 0.0 else Sim.Form.CHUNK
	b.vel = Vector3.ZERO
	b.attack_id = 0
	b.on_ground = true
	b.max_life = Sim.REMNANT_LIFETIME
	b.age = 0.0
	emit("wave_settle", {"body": b.id, "why": why})


## Lava touching water: rapid heat loss, water flashes to steam (bounded by both masses).
func _quench(lava: MatBody, water: MatBody, dt: float) -> void:
	var q := minf(Sim.QUENCH_RATE * dt, lava.thermal_energy())
	if q <= 0.0 or water.mass <= 0.0:
		return
	var applied := -Thermal.heat(lava, -q)
	var kg := boil_water(water, applied, lava.pos + Vector3(0, 0.3, 0))
	if water.form == Sim.Form.PUDDLE and water.mass <= 0.05:
		decay_body(water, "boiled")
	if tick % 6 == 0 or not water.alive:       # a small puddle is gone in one tick: that is told too
		emit("steam", {"body": lava.id, "water": water.id, "kg": kg})


## Applies heat to any body with full ledger accounting (vapour leaving water is
## recorded and spawns steam). Returns HU applied.
func heat_body(b: MatBody, energy: float) -> float:
	var applied := Thermal.heat(b, energy)
	var kg := Thermal.last_vapor
	if kg > 0.0:
		ledger.vapor += Thermal.vapor_energy(kg)
		_spawn_steam(b.pos + Vector3(0, 0.3, 0), kg)
		if b.mass <= 0.05 and b.form != Sim.Form.POOL:
			decay_body(b, "boiled")
	return applied


## Flash-boils water with `energy` HU at a contact surface; energy the water can't
## take (not enough mass) is lost to the air. Returns vaporised kg.
func boil_water(water: MatBody, energy: float, at: Vector3) -> float:
	var kg := Thermal.boil(water, energy)
	ledger.vapor += Thermal.vapor_energy(kg)
	ledger.ambient -= energy - Thermal.last_used
	_spawn_steam(at, kg)
	return kg


func _spawn_steam(p: Vector3, kg: float) -> void:
	if kg <= 0.0:
		return
	# Merge into a nearby young cloud to bound body count.
	for c in bodies:
		if c.alive and c.form == Sim.Form.CLOUD and c.pos.distance_to(p) < 2.0 and c.age < 1.5:
			c.mass += kg
			return
	var c := spawn_body(Sim.Mat.STEAM, Sim.Form.CLOUD, kg, p, "steam")
	c.max_life = 2.6
	c.phase = Sim.Phase.GAS


func _water_to_puddle(b: MatBody) -> void:
	b.form = Sim.Form.PUDDLE
	b.vel = Vector3.ZERO
	b.attack_id = 0
	b.on_ground = true
	b.pos.y = arena.ground_height(b.pos.x, b.pos.z, b.pos.y + 0.3)
	if arena.in_pool(b.pos.x, b.pos.z):
		merge_bodies(pool, b)
		return
	b.update_radius_puddle()
	emit("transform", {"body": b.id, "at": b.pos, "from": "stream", "to": "puddle", "why": "landed"})
	_merge_puddle(b)


func _merge_puddle(b: MatBody) -> void:
	if not b.alive:
		return
	if arena.in_pool(b.pos.x, b.pos.z):
		merge_bodies(pool, b)
		return
	for o in bodies:
		if o != b and o.alive and o.form == Sim.Form.PUDDLE and o.phase == b.phase:
			if Vector2(o.pos.x - b.pos.x, o.pos.z - b.pos.z).length() < (o.radius + b.radius) * 0.8:
				var into := o if o.mass >= b.mass else b
				var other := b if into == o else o
				merge_bodies(into, other)
				into.update_radius_puddle()
				return
	# cap puddles
	var puddles: Array[MatBody] = []
	for o in bodies:
		if o.alive and o.form == Sim.Form.PUDDLE:
			puddles.append(o)
	if puddles.size() > Sim.MAX_PUDDLES:
		var oldest := puddles[0]
		mass_ledger.evaporated += oldest.mass
		ledger.removed += oldest.thermal_energy()
		remove_body(oldest, "evaporated")


func _shatter(b: MatBody) -> void:
	# Ice shard breaks into two fragments with exact mass division.
	emit("shatter", {"body": b.id, "mass": b.mass})
	b.attack_id = 0
	b.form = Sim.Form.CHUNK
	b.vel = Vector3.ZERO
	b.on_ground = true
	b.pos.y = arena.ground_height(b.pos.x, b.pos.z, b.pos.y + 0.3) + 0.05
	if b.mass >= 1.0:
		var c := split_body(b, b.mass * 0.5, b.pos + Vector3(0.35, 0, 0.2))
		c.form = Sim.Form.CHUNK
		c.on_ground = true
		c.max_life = Sim.REMNANT_LIFETIME
	b.max_life = Sim.REMNANT_LIFETIME


## Removes a body that leaves the simulation, recording its mass and heat in the ledgers.
func decay_body(b: MatBody, why: String) -> void:
	if b.is_stone():
		mass_ledger.ground_returned += b.mass
	elif b.is_water():
		mass_ledger.evaporated += b.mass
	elif b.mat == Sim.Mat.STEAM:
		mass_ledger.vapor += b.mass   # its heat was booked as vapour when it boiled off
	ledger.removed += b.thermal_energy()
	remove_body(b, why)


# ============================================================== contacts

func _contacts() -> void:
	for b in bodies:
		if not b.alive:
			continue
		if b.is_projectile() and b.vel.length() > 2.0:
			for a in actors:
				if b.hit_set.has(a.id) or a.health <= 0.0:
					continue
				if _touches_actor(b, a, 0.0):
					_projectile_hits_actor(b, a)
					if not b.alive or b.attack_id == 0:
						break
		elif b.form == Sim.Form.WAVE and b.attack_id != 0:
			for a in actors:
				if b.hit_set.has(a.id) or a.health <= 0.0:
					continue
				var flat := Vector2(a.pos.x - b.pos.x, a.pos.z - b.pos.z).length()
				if flat < b.wave_width * 0.5 + Sim.ACTOR_RADIUS and a.pos.y < b.pos.y + 0.45:
					b.hit_set[a.id] = true
					hit_actor(a, {"attacker": b.attack_owner, "attack_id": b.attack_id, "damage": b.damage,
						"balance": b.balance_damage, "knock": b.wave_dir * 4.0 + Vector3(0, 3.0, 0),
						"kind": "lava", "from": b.pos - b.wave_dir, "body": b.id})
		if b.is_stone() and b.temp >= Sim.HOT_ROCK_C and b.controller < 0 and b.form != Sim.Form.WAVE:
			for a in actors:
				if a.burn_cd <= 0.0 and _touches_actor(b, a, 0.15):
					a.burn_cd = 0.8
					harm(a, 3.0)
					emit("burn", {"actor": a.id, "body": b.id})


func _touches_actor(b: MatBody, a: ActorState, pad: float) -> bool:
	var lo := a.pos.y + 0.2
	var hi := a.pos.y + Sim.ACTOR_HEIGHT
	var cy := clampf(b.pos.y, lo, hi)
	var d := Vector3(b.pos.x - a.pos.x, b.pos.y - cy, b.pos.z - a.pos.z).length()
	return d < b.radius + Sim.ACTOR_RADIUS + pad


func _projectile_hits_actor(b: MatBody, a: ActorState) -> void:
	b.hit_set[a.id] = true
	var to_src := -b.vel
	to_src.y = 0
	var facing_ok := a.forward().dot(to_src.normalized()) > -0.15 if to_src.length() > 0.01 else true
	if a.iframes > 0.0:
		emit("evaded", {"actor": a.id, "body": b.id})
		return
	if a.guarding and facing_ok:
		var perfect := perfect_guard(a)
		var ge := guard_element(a)
		# Like answers like: stone on a wall just raised, water and ice on a shield just raised go back where they came from.
		var like := (ge == Sim.Element.EARTH and b.is_stone()) or (ge == Sim.Element.WATER and b.is_water())
		if perfect and like and b.mass <= a.max_control_mass:
			var tgt := get_actor(b.attack_owner)
			var spd := maxf(Vector2(b.vel.x, b.vel.z).length(), 12.0) * 1.05
			b.vel = ActEarth.launch_vel(b.pos, tgt.chest(), ActEarth.return_speed(b.pos, tgt, spd)) if tgt != null else a.forward() * spd
			b.attack_id = new_attack_id()
			b.attack_owner = a.id
			b.hit_set.clear()
			b.hit_set[a.id] = true
			b.touch(a.id, "redirect", tick)
			a.blocked_tick = tick
			var verb := "redirect" if b.is_stone() else "water_return"
			emit("perfect_deflect", {"actor": a.id, "body": b.id, "verb": verb, "kind": "stone" if b.is_stone() else "water"})
			reward_turn(a, verb, b.id)
			return
		if perfect or (ge == Sim.Element.AIR and b.mass < 30.0):
			var side := a.forward().cross(Vector3.UP).normalized()
			if side.dot(b.vel) < 0.0:
				side = -side
			b.vel = side * b.vel.length() * 0.5 + Vector3(0, 2.5, 0)
			b.attack_id = 0
			a.blocked_tick = tick
			emit("deflect" if not perfect else "perfect_deflect", {"actor": a.id, "body": b.id, "verb": "deflect", "kind": "stone"})
			return
	var res := hit_actor(a, {"attacker": b.attack_owner, "attack_id": b.attack_id, "damage": b.damage,
		"balance": b.balance_damage, "knock": b.vel.normalized() * minf(b.mass * b.vel.length() / 70.0, 9.0),
		"kind": "stone" if b.is_stone() else "water", "from": b.pos - b.vel.normalized(), "body": b.id})
	if b.is_water() and b.phase == Sim.Phase.LIQUID:
		a.wetness = 1.0
	if b.is_stone() and b.temp >= Sim.HOT_ROCK_C and res != "block":
		harm(a, 4.0)
		emit("burn", {"actor": a.id, "body": b.id})
	if res == "block" or res == "hit" or res == "knockdown" or res == "guard_break":
		if b.is_stone() and b.form == Sim.Form.CHUNK:
			_glance(b, a)
		else:
			b.vel = -b.vel * 0.15 + Vector3(0, 1.5, 0)
		b.attack_id = 0
		if b.form == Sim.Form.SHARD:
			IceFloor.ends(self, b, a.pos)
			_shatter(b)
		elif b.is_water() and b.phase == Sim.Phase.LIQUID:
			_water_to_puddle(b)


## A stone that struck a fighter goes off to the side of him it struck, so that rocks do not pile up at anybody's feet. Not into water that lies
## further away than a step: then to the other side, or just down.
func _glance(b: MatBody, a: ActorState) -> void:
	var way := Vector3(b.vel.x, 0.0, b.vel.z).normalized()
	var side := way.cross(Vector3.UP)
	var off := (b.pos - a.pos).dot(side)
	if off < 0.0 or (off == 0.0 and b.id % 2 == 1):
		side = -side
	var out := lerpf(GLANCE_SIDE.x, GLANCE_SIDE.y, clampf(absf(off) / (b.radius + Sim.ACTOR_RADIUS), 0.0, 1.0))
	var back := -b.vel * GLANCE_BACK
	var n := arena.nearest_water(b.pos)
	if Vector2(n.x - b.pos.x, n.z - b.pos.z).length() > KERB:
		var ends := func(s: Vector3) -> bool: return arena.in_pool(b.pos.x + s.x * GLANCE_WAY, b.pos.z + s.z * GLANCE_WAY)
		if ends.call(side):
			side = -side
			if ends.call(side):
				out = 0.0
	b.vel = back + side * out + Vector3(0, 1.5, 0)


# ============================================================== cleanup & caps

func _cleanup() -> void:
	if tick % 30 == 0:
		trim_remnants()
	var any_dead := false
	for b in bodies:
		if not b.alive:
			any_dead = true
			break
	if any_dead:
		var keep: Array[MatBody] = []
		for b in bodies:
			if b.alive:
				keep.append(b)
			else:
				_body_by_id.erase(b.id)
		bodies = keep


func alive_count() -> int:
	var n := 0
	for b in bodies:
		if b.alive:
			n += 1
	return n


func _enforce_cap() -> void:
	if alive_count() < Sim.MAX_BODIES:
		return
	# Decay the oldest inert remnant (never a held/attacking/static body).
	for b in bodies:
		if b.alive and b.controller < 0 and b.attack_id == 0 and not b.static_body and b.form != Sim.Form.WALL:
			decay_body(b, "cap")
			return


## Counts remnants and trims the oldest beyond the cap (called by scenarios / periodically).
func trim_remnants() -> void:
	var rem: Array[MatBody] = []
	for b in bodies:
		if b.alive and b.is_stone() and b.controller < 0 and b.attack_id == 0 and b.on_ground and b.form != Sim.Form.WALL:
			rem.append(b)
	if rem.size() <= Sim.MAX_REMNANTS:
		return
	# Oldest first by age, which restarts whenever a body is seized or becomes rock: a reused
	# stone that just landed or freshly cooled lava outlives rubble that has lain untouched.
	rem.sort_custom(func(x: MatBody, y: MatBody) -> bool:
		if x.age != y.age:
			return x.age > y.age
		return x.id < y.id)
	while rem.size() > Sim.MAX_REMNANTS:
		decay_body(rem.pop_front(), "remnant_cap")


# ============================================================== accounting

func player_focus_low(a: ActorState) -> bool:
	return a.focus < 8.0


func system_energy() -> float:
	var e := 0.0
	for b in bodies:
		if b.alive:
			e += b.thermal_energy()
	for a in actors:
		e += a.heat_reserve
	return e


func ledger_balance() -> float:
	## Expected system energy change from the ledger (should equal actual change).
	return ledger.generated + ledger.ambient - ledger.vapor - ledger.reserve_dissipated - ledger.vented - ledger.spent + ledger.freeze_dump - ledger.removed + ledger.court


func water_mass() -> float:
	var m := 0.0
	for b in bodies:
		if b.alive and (b.mat == Sim.Mat.WATER or b.mat == Sim.Mat.STEAM):
			m += b.mass
	for a in actors:
		m += a.water_carried
	return m + mass_ledger.vapor + mass_ledger.evaporated


func stone_mass() -> float:
	var m := 0.0
	for b in bodies:
		if b.alive and b.mat == Sim.Mat.STONE:
			m += b.mass
	return m + mass_ledger.ground_returned - mass_ledger.ground_taken
