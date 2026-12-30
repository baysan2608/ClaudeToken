class_name AiBrain
extends RefCounted
## Sparring opponent. Reads only observable world state (positions, bodies in
## flight, visible actions/telegraphs), reacts after a human-like delay, pays the
## same costs and is limited to its configured kit. Produces an ActorIntent per tick.
##
## cfg keys: aggression 0..1, counter 0..1 (chance to use the best counter),
## reaction s, elements Array[int], drill String ("" = free sparring,
## "stone_rain", "passive", "lightning"), interval s (drills).
## A config with "plays" (Rivals.ai_cfg) fights as a character instead: it plans a play from
## AiPlays, walks to that play's range, commits, sometimes chains, then leaves an opening; it
## answers threats from its own list and lapses now and then (keys documented in Rivals).

const EXPECTED := 0.4         # share of the reaction time saved when the blow has been seen coming
const FIRST_STRIKE := Vector2(1.0, 1.8)    # s after "Fight" (Standard, Expert)
const SOAKED_BOLT_S := 9.0                 # between two bolts at somebody who is wet
const STORM_BOLT_S := 4.0                  # ... at somebody who stands in what carries the current
const RUN_IN := 1.0                        # m further out a quick strike on the run is begun, and the band to stand in is wider
const RUN_UP := 0.16                       # s it takes to be fast enough for it
const SHOVE_FROM := Vector2(2.5, 7.0)      # m: from here a raised wall may be sent off ...
const AT_COVER := 2.0          # s before a blow is due that they stand still for it, when it goes at cover
const SHOVE_EVERY := 7.0                   # s between two of them, at the least
const SHOVE_FOCUS := 14.0
const SHOVE_SELDOM := 0.08                 # chance for whoever has no "shove" of their own in the config
const RIDE_FROM := Vector2(6.0, 11.0)      # m to the foe from which a gap is worth riding across; from further off they walk up first
const RIDE_BREATH := 2.5                   # s into the round before anybody rides
const RIDE_EVERY := 5.0                    # s between two rides, at the least
const RIDE_THINK := 1.5                    # s until the thought comes again when it has been let go
const RIDE_FOCUS := 26.0                   # nobody rides themselves out of breath
const HEARTH_EVERY := 12.0                 # s between two draws from a fire of the court (Hearth), and between two fires put out
const HEARTH_COLD := 100.0                 # HU: with less in the reserve a fire is worth the time ...
const HEARTH_AWAY := 6.0                   # m: ... when the foe is this far off
const HEARTH_STEPS := 4.0                  # m they would walk for it
const DOUSE_STEPS := 4.0                   # m Water goes for the foe's fire when it lies near the way to them (within DOUSE_ASIDE) ...
const DOUSE_ASIDE := 0.5                   # ... cosine, 60 degrees; as far, whatever the way, when their hands are in it
const DOUSE_ROOM := 4.0                    # m to the foe, or they are upon one in the middle of it
const DOUSE_AGAIN := 4.0                   # s after the last one before hands in a fire are worth another
const WHIRL_SEEN := 0.8                     # share of their lapses with a cyclone that carries fire or water: nobody overlooks that
const LADEN_BACK := 2.2                    # m behind a loose stone from which a cyclone takes it along (Gale) ...
const LADEN_STEPS := 4.0                   # ... and how far they would walk to get there
const ICE_AGAIN := Vector2(4.5, 8.0)       # s between two lances they throw because the foe is at the water (the feet are safe for 5 s anyway) ...
const ICE_THINK := 4.0                     # ... and until they think of it again when they have let it go
const CROSS_AGAIN := 15.0                  # s between two walks over the ice
const BRIDGE_S := 6.0                      # s they try to get the water between the foe and them for one
const SHOW_WITHIN := 14.0                  # s of the round in which whoever has it to show looks for a chance
const SHOW_WALK := 13.0                    # m they go for that
const NO_BOLT_S := 4.0                     # ... and no lightning before this

var w: CombatWorld
var me: ActorState
var cfg := {"aggression": 0.55, "counter": 0.75, "reaction": 0.28, "elements": [0, 2], "drill": "", "interval": 2.6}
var intent := ActorIntent.new()
var rng := RandomNumberGenerator.new()

var _t := 0.0
var _seen := {}            # threat key -> time first perceived
var _decided := {}         # threat key -> decision string (decide once per threat)
var _pour_body := -1       # body the foe is pouring: its wave is perceived from the pour wind-up
var _pour_seen := 0.0      # when that pour was first seen
var _next_attack := 2.0
var _strafe := 1.0
var _strafe_t := 0.0
var _hold := ""            # "tech", "guard", "attack" while holding; "ready": the stance before a quick strike, no button yet
var _hold_until := 0.0
var _hold_body := -1
var _hold_start := 0.0
var _hold_started := false # tech hold: our technique action has actually begun
var _hold_from: ActionInst = null  # action that was running when the tech hold was pressed
var _hold_draw := false    # the tech hold is a heat draw: stand still (_draw_sets_in_time assumes it)
var _guard_attack := 0     # foe attack instance a guard hold answers (kept up while it charges)
var _await_draw := -1      # wave we decided to draw from, waiting for range
var _pending_press := ""   # press after an element switch
var _guard_at := -1.0      # scheduled timed guard press
var debug_state := ""
var asleep := false        # match intro, KO, result: no clock runs, nothing is planned (GameActivity)

# --- character play (configs with "plays")
var nav: AiNav
var plan := ""             # play we are setting up (AiPlays.DEFS)
var last_play := ""
var errand := Vector3(INF, 0, 0)   # somewhere to walk to first (a stone, the water's edge)
var errand_body := -1      # ... and the stone it is about, if any
var _errands := 0          # walks for the same plan
var fly_side := 1.0        # which way round the foe an updraft carries us
var stats := {}            # play / answer -> times used (tests, tuning)
var _plan_t := 0.0         # seconds spent setting the current plan up
var _errand_t := 0.0
var _chain := ""           # queued follow-up
var _chain_at := 0.0
var _open_until := 0.0     # defence is down until then (after heavy plays: the punish window)
var _timed := ""           # answer scheduled for a precise moment: "guard", "attack:<el>", "magma"
var _timed_body := -1
var _bolts := {}           # health phase -> true once its lightning is spent
var _started := 0.0        # when the round began: no strike in the first breath, no bolt as an opener
var _wall_t := -1e9
var _shove_t := -1e9
var _bolt_t := -1e9
var _hearth_t := -1e9
var _hearth_walked := false        # over to it already, once is enough
var _hearth := -1          # the fire the technique in hand is about
var _ride_t := -1e9        # last ride, or the last time one was thought of
var _ride_to := Vector3.ZERO       # where it goes; ZERO: at the foe
var _end_guard := false    # the technique hold finishes in a guard (water returns to the skin)
var _spent := ""           # play in progress: its tempo and opening start when it really ends
var _at_water := INF       # since when the foe has been in or beside water ...
var _left_water := 0.0     # ... when they were seen there last
var _freezes := false      # the lance is the thing for that: decided once a stay
var _ice_from := 0.0       # no lance for that reason before this
var _crossing := false     # the errand goes over the ice (AiPlays.crossing)
var _shore := Vector3(INF, 0, 0)
var _shore_t := 0.0
var _lies_t := 0.0
var _facing_water := false # the foe is across the water from me now
var _cross_from := 0.0     # no other one before this
var _show := 0             # the ice to be shown in the first exchange: 2 still to do, 1 the water is on its way to their feet, 0 done
var _on_wet := INF         # since when the foe has been standing in something that carries a current
var _dash_id := 0          # the foe's last dash at me, and when I will have understood it
var _dash_at := INF
var _dashed := false       # a dash is part of the play in progress
var _draw_floor := 700.0   # keep drawing until the rock is this cool
var _windup := 0           # foe's throw we answered during its wind-up (attack id)
var _wind_body := -1       # stone in the foe's hands during a visible wind-up
var _wind_seen := 0.0      # when that wind-up was first seen
var _ready_from := INF     # since when the foe has been seen holding water to throw or a lance to loose
var _ready_until := -1.0
var _answered_body := -1   # that throw's stone: don't answer it again once it flies
var _blows: Array[Vector2] = []    # the foe's quick strikes at close quarters: [seen at, attack id]
var _rhythm_at := 0.0      # next look at that rhythm
var _riposte := false      # the guard we hold is there to answer the next blow that meets it
var _riposte_at := -1.0
var _press_on := false     # the next play is an answer to hammering or to empty hands: a second blow follows it
var _empty_id := 0         # the foe's last swing that had no Focus or water behind it
var _empty_at := INF       # when that will have been noticed
var _catching := false     # the technique in hand is there to take something out of the air and send it back
var _mine := -1            # my last throw in flight; when it turns against me I stand there and stare for a moment
var _wait_for := -1.0      # how long a charged blow may still be held back for the right moment
var _phrase := 1           # which play of the running phrase this is
var _beat_at := INF        # when the charged bolt goes: always the same beat after the crackle (Rivals.LEVELS "beat")
var _cue := ""             # the quick strike the ready stance announces
var cue_no := 0            # counts these announcements: what a watching stand-in player gets to see (readying())
var _to_send := false      # the wall being planned is there to be sent: from closer by, and it does not stand for long ...
var _sending := false      # ... and it stands
var _run_in := false       # the quick strike being planned comes out of a run: from RUN_IN further away
var _through := -1          # a stone lying on the way: the one in the hands is thrown at it, and it flies on at them
var _charging := false     # ... and it has begun
var foe_brain: AiBrain = null      # stand-in players only: whose announcements to watch
var _gap := 0              # 1 closing in, -1 backing off, 0 inside the preferred band
var _foot := "circle"      # footwork mood: "circle", "hold", "in", "out"
var _foot_t := 0.0


func _init(world: CombatWorld, actor: ActorState, config: Dictionary = {}, seed_value: int = 3) -> void:
	w = world
	me = actor
	cfg.merge(config, true)
	rng.seed = seed_value
	nav = AiNav.new(world, actor)
	_next_attack = 1.5 + rng.randf()


## "Fight": a clean slate. Nothing planned, seen or held before now counts, and the first strike of
## their own comes after a breath the player can use (longer on Relaxed). Answers are not held back.
func begin_round() -> void:
	asleep = false
	for a in w.actors:
		if a.team != me.team and a.met_at >= 0.0 and cfg.has("rival"):
			cfg.merge(Rivals.ai_cfg_at(cfg.rival, a.met_at), true)      # a fight of the Gauntlet
	_seen.clear()
	_decided.clear()
	_bolts.clear()
	stats.clear()
	_drop_hold()
	_hold_started = false
	_hold_draw = false
	_pending_press = ""
	_guard_attack = 0
	_guard_at = -1.0
	_await_draw = -1
	_pour_body = -1
	_wind_body = -1
	_answered_body = -1
	_windup = 0
	_timed = ""
	plan = ""
	last_play = ""
	errand = Vector3(INF, 0, 0)
	errand_body = -1
	_errands = 0
	_chain = ""
	_spent = ""
	_end_guard = false
	_open_until = 0.0
	_wall_t = -1e9
	_shove_t = -1e9
	_bolt_t = -1e9
	_ride_t = _t - RIDE_EVERY + RIDE_BREATH
	_hearth_t = -1e9
	_hearth = -1
	_blows.clear()
	_empty_at = INF
	_ready_from = INF
	_ready_until = -1.0
	_riposte = false
	_riposte_at = -1.0
	_press_on = false
	_dashed = false
	_dash_at = INF
	_on_wet = INF
	_at_water = INF
	_freezes = false
	_ice_from = _t
	_crossing = false
	_cross_from = _t
	_shore_t = _t
	_lies_t = _t
	_show = 2 if cfg.get("shows", false) else 0
	_catching = false
	_mine = -1
	_phrase = 1
	_started = _t
	_next_attack = _t + rng.randf_range(FIRST_STRIKE.x, FIRST_STRIKE.y) * (1.6 if int(cfg.get("level", 1)) == 0 else 1.0)


func think(dt: float) -> ActorIntent:
	intent.clear()
	if asleep:
		return intent
	_t += dt
	_charging = _charging and _hold != ""
	var foe := w.get_actor(me.lock_target)
	if me.health <= 0.0:
		return intent
	if cfg.has("plays"):
		_watch_rhythm(foe)
		_watch_mine()
	if me.stun > 0.0:
		_hold = ""
		_riposte = false
		_riposte_at = -1.0
		_pending_press = ""
		_guard_at = -1.0
		_chain = ""
		_end_guard = false
		_windup = 0
		if _spent != "":
			_spent = ""               # interrupted: regroup briefly, no opening to pay
			_next_attack = _t + me.stun + float(cfg.tempo) * 0.35
		debug_state = "stunned"
		return intent
	nav.refresh(foe)
	if _strike_back(foe):
		return intent
	_continue_holds(foe)
	if _hearth >= 0:
		_point_at_fire()
	if _pending_press != "":
		_press(_pending_press)
		_pending_press = ""
		return intent
	if _guard_at >= 0.0 or _hold != "" or _await_draw >= 0:
		# Keep perceiving while busy; decide once free. A character may also bail out of an open
		# charge or channel to defend itself (guard and evade cancel those by the rules).
		if _can_bail():
			if _react_to_threats(foe):
				_count("bail")
				return intent
		else:
			_react_to_threats(foe, true)
	if _guard_at >= 0.0:
		if _windup != 0 and foe != null and (foe.action == null or foe.action.attack_id != _windup or foe.action.phase == ActionInst.P.CHARGE) \
				and _answered_body >= 0 and w.get_body(_answered_body) != null and w.get_body(_answered_body).attack_id == 0:
			_guard_at = -1.0          # they held it back (or dropped it): don't flinch
			_answered_body = -1
			_windup = 0
		elif _t >= _guard_at:
			_guard_at = -1.0
			_do_timed()
		else:
			_move_tactical(foe, 0.6)
		return intent
	if _hold != "":
		# No walking while drawing: approaching the foe (and so their wave) can make a draw
		# that was estimated to set the lava in time arrive too late.
		if not me.grounded and _hold == "tech":
			_fly(foe)
		elif _hold == "ride":
			intent.move = _ride_to if _ride_to != Vector3.ZERO else _ride_at(foe)
		else:
			# The stance before a quick strike is planted: standing still is part of the sign.
			if _charging:
				_charge_in(foe)           # ... or it is the run itself
			else:
				_move_tactical(foe, 0.0 if (_hold == "tech" and _hold_draw) or _hold == "ready" else 0.3)
		return intent
	if _await_draw >= 0:
		var wb := w.get_body(_await_draw)
		if wb == null or not wb.alive or wb.form != Sim.Form.WAVE:
			_await_draw = -1
		elif me.pos.distance_to(wb.pos) <= float(Moves.DEFS.fire_tech.draw_range) - 0.5:
			_await_draw = -1
			_start_draw(wb)
			return intent
		else:
			if me.element != Sim.Element.FIRE:
				intent.element_select = Sim.Element.FIRE
			return intent
	if _react_to_threats(foe, _t < _open_until):
		return intent
	if foe == null:
		return intent
	if cfg.has("plays") and _break_rhythm(foe):
		return intent
	if cfg.drill == "passive":
		debug_state = "passive"
		return intent
	if _opportunities(foe):
		return intent
	if cfg.has("plays"):
		_fight(foe)
	else:
		_offense(foe)
	_move_tactical(foe, 1.0)
	return intent


# ------------------------------------------------------------------ holds

func _continue_holds(foe: ActorState) -> void:
	match _hold:
		"guard":
			intent.guard_held = true
			# The strike we guard against is still visibly winding up (charges have no time
			# limit): keep the guard up until it is released.
			if _guard_attack != 0 and foe != null and foe.action != null and foe.action.attack_id == _guard_attack \
					and (foe.action.phase == ActionInst.P.STARTUP or foe.action.phase == ActionInst.P.CHARGE):
				_hold_until = maxf(_hold_until, _t + 0.15)
			if _t >= _hold_until:
				_hold = ""
				_guard_attack = 0
				intent.guard_held = false
				var meant := _sending and _spent == "wall"
				_sending = false
				if cfg.has("plays") and _sends_the_wall(foe, meant):
					_shove_t = _t
					_count("shove")
					_press("attack")
		"tech":
			intent.tech_held = true
			var b := w.get_body(_hold_body)
			var act := me.action
			if not _hold_started and act != null and act != _hold_from and (act.id == "fire_tech" or act.id == "earth_tech" or act.id == "water_tech" or act.id == "air_tech"):
				_hold_started = true
			var done := _t >= _hold_until
			if _through >= 0 and act != null and act.id == "earth_tech":
				_aim_through(act)
			if _catching and b != null and b.controller == me.id:
				done = act != null and float(act.data.get("in_hand", 0.0)) >= 0.16     # got it: straight back with it
			elif _catching and _hold_started and (b == null or not b.alive or b.attack_owner == me.id or b.attack_id == 0):
				done = true
			if not _hold_started:
				# Pressed while busy: the world buffers a press only briefly, so keep pressing
				# until the technique starts (give up after 1 s or once the target is gone).
				done = done or _t - _hold_start > 1.0 or (_hold_body >= 0 and (b == null or not b.alive))
				intent.tech_pressed = not done
			elif act == null:
				done = true
			elif act.id == "fire_tech" and act.data.has("fire"):
				if me.heat_reserve >= Sim.RESERVE_MAX - 5.0 or me.focus < 6.0:
					done = true
			elif act.id == "fire_tech" and String(act.data.get("mode", "")) == "DRAW":
				# Keep drawing until the lava has set (or we can't anymore).
				if b == null or not b.alive or (b.phase == Sim.Phase.SOLID and b.temp < _draw_floor) or me.heat_reserve >= Sim.RESERVE_MAX - 5.0 or me.focus < 2.0:
					done = true
			elif act.id == "fire_tech" and b != null and b.controller == me.id:
				done = _melt_done(b, foe, done)
			if done:
				_hold = ""
				if _end_guard and act != null:
					# Guard cancels the draw and keeps the water as a shield; letting the guard go
					# returns it to the waterskin.
					_press("guard")
					_hold = "guard"
					_hold_until = _t + 0.35
				else:
					intent.tech_held = false
					intent.tech_released = true
				_end_guard = false
		"ride":
			intent.evade_held = true
			var there := _ride_to == Vector3.ZERO and foe != null and me.pos.distance_to(foe.pos) < _ride_stop()
			if _t >= _hold_until or there or (_t - _hold_start > 0.4 and not Ride.on(me)):
				_hold = ""
				intent.evade_held = false
		"ready":
			if _t >= _hold_until:
				_hold = ""
				var reach := float(Moves.DEFS[AiPlays.QUICK[_cue]].range)
				if foe == null or (me.pos.distance_to(foe.pos) > reach + 0.5 and float(cfg.get("mercy", 0.0)) <= 0.0):
					_count("held_back")       # they saw it and stepped away: no use swinging (on Relaxed they swing all the same)
				else:
					hold_attack(int(AiPlays.DEFS[_cue].element), 0.05)
		"attack":
			intent.attack_held = true
			if cfg.has("beat") and me.action != null and me.action.id == "fire_attack" and me.action.data.get("bolt_ready", false):
				if _beat_at == INF:
					_beat_at = _t + float(cfg.beat)       # the crackle, a beat, the bolt: a rhythm that can be learned
				_hold_until = _beat_at
			else:
				_beat_at = INF
			if _wait_for >= 0.0 and _t >= _hold_until:
				if _t < _hold_until + _wait_for and not _committed(foe):
					return
				_wait_for = -1.0
			if _t >= _hold_until:
				_beat_at = INF
				_hold = ""
				intent.attack_held = false
				intent.attack_released = true


## The wall has done its work: now and then it goes at them instead of back into the floor.
func _sends_the_wall(foe: ActorState, meant: bool) -> bool:
	if foe == null or _t - _shove_t < SHOVE_EVERY or me.focus < SHOVE_FOCUS or foe.stun_kind in ["knockdown", "getup"]:
		return false
	var d := me.pos.distance_to(foe.pos)
	return d >= SHOVE_FROM.x and d <= SHOVE_FROM.y and Place.strike(w, me).get("verb", "") == "send" \
		and (meant or rng.randf() < float(cfg.get("shove", SHOVE_SELDOM)))


## The foe is in the middle of something and has been for long enough to notice it: the moment a slow blow waits for.
func _committed(foe: ActorState) -> bool:
	if foe == null or foe.stun > 0.0:
		return true
	var a := foe.action
	return a != null and a.id != "guard" and a.total >= float(cfg.reaction) and not (a.id == "evade" and a.phase == ActionInst.P.ACTIVE)


## Holding a stone we are melting: let go once it pours well (or no longer can), with the foe in
## reach of the wave and in sight.
func _melt_done(b: MatBody, foe: ActorState, timeout: bool) -> bool:
	if timeout or foe == null:
		return true
	var broke := me.focus < Sim.HOLD_UPKEEP_FOCUS * 2.0 + 1.0 and me.heat_reserve < 1.0
	if b.phase != Sim.Phase.MOLTEN:
		return broke
	if b.liquid < 0.96 and not broke:
		return false
	var reach := float(Moves.DEFS.pour.base_budget) + float(Moves.DEFS.pour.budget_per_kg) * b.mass
	return broke or (me.pos.distance_to(foe.pos) < reach and w.los(me.chest(), foe.chest()))


func _can_bail() -> bool:
	if _hold == "ready":
		return me.grounded and me.action == null
	if _hold == "ride":
		return Ride.on(me)
	return cfg.has("plays") and (_hold == "attack" or (_hold == "tech" and not _hold_draw)) and me.grounded and me.action != null \
		and me.action.id != "guard" and (me.action.phase == ActionInst.P.CHARGE or me.action.phase == ActionInst.P.CHANNEL)


func _press(what: String) -> void:
	if what == "evade" and IceFloor.holds(w, me):
		_hold = "guard"              # the ice has their feet: the arms are free
		_hold_until = _t + 0.45
		what = "guard"
	_hold_start = _t
	match what:
		"attack":
			intent.attack_pressed = true
			intent.attack_held = true
			intent.attack_released = false
		"guard":
			intent.guard_pressed = true
			intent.guard_held = true
		"tech":
			intent.tech_pressed = true
			intent.tech_held = true
		"evade":
			intent.evade_pressed = true
			intent.evade_held = true


func _switch_then(element: int, what: String) -> bool:
	## Switch element (if allowed) and press on the next tick. Returns false if unavailable.
	if not cfg.elements.has(element) or not me.elements[element]:
		return false
	if me.element != element:
		intent.element_select = element
		_pending_press = what
	else:
		_press(what)
	return true


# ------------------------------------------------------------------ threats

func _perceived(key: String) -> bool:
	if not _seen.has(key):
		_seen[key] = _t + rng.randf_range(-0.05, 0.08)
		return false
	return _t - float(_seen[key]) >= float(cfg.reaction)


func _react_to_threats(foe: ActorState, stamp_only: bool = false) -> bool:
	## stamp_only: busy (holding) - start the reaction clock on new threats, decide nothing yet.
	# The foe's pour wind-up is the wave's telegraph (the wave is the same body).
	if foe != null and foe.action != null and foe.action.id == "pour" and foe.held_body >= 0:
		var pk := "pour%d" % foe.action.attack_id
		_perceived(pk)
		_pour_body = foe.held_body
		_pour_seen = _seen[pk]
	# A lance being frozen, water held in the air: whoever has watched that needs only the moment of release, not the
	# time it takes to understand what is coming.
	if foe != null and foe.action != null and cfg.has("plays") and ((foe.action.id == "water_attack" and foe.action.phase == ActionInst.P.CHARGE) \
			or (foe.action.id == "water_tech" and foe.action.phase == ActionInst.P.CHANNEL and foe.held_body >= 0)):
		if _t > _ready_until:
			_ready_from = _t
		_ready_until = _t + 0.3
	# A wall that is being pushed off is seen from the first push.
	if foe != null and foe.action != null and foe.action.data.has("shove"):
		_perceived("shove%d" % int(foe.action.data.shove))
	# Incoming material attacks.
	for b in w.bodies:
		if not b.alive or b.attack_id == 0 or b.attack_owner == me.id or b.controller >= 0:
			continue
		if b.form == Sim.Form.WALL:
			var wk := "shove%d" % b.id
			if _perceived(wk) and not stamp_only and not _decided.has(wk) and _in_the_way(b):
				_decided[wk] = "none" if rng.randf() < float(cfg.get("lapse", 0.1)) else "dodge"
				if _decided[wk] == "none":
					_count("lapse")
					continue
				_count("from_wall")
				return _act_on("dodge", b)
			continue
		var key := "b%d:%d" % [b.id, b.attack_id]
		if b.form == Sim.Form.WAVE:
			if b.id == _pour_body:
				_pour_body = -1
				if not _seen.has(key):
					_seen[key] = _pour_seen   # seen coming since the pour began
			var to := me.pos - b.pos
			to.y = 0
			if to.length() > 16.0 or to.normalized().dot(b.wave_dir) < 0.5:
				continue
			if not _perceived(key) or stamp_only:
				continue
			if _decided.has(key):
				continue
			_decided[key] = _choose_wave_response(b, to.length()) if not cfg.has("plays") else _answer_wave(b, to.length())
			return _act_on(_decided[key], b, to.length() / maxf(b.vel.length(), 1.0))
		elif b.is_projectile():
			var rel := me.chest() - b.pos
			var closing := b.vel.dot(rel.normalized())
			if closing < 2.0 or rel.length() > 18.0:
				continue
			# Will it pass close to me?
			var tti := rel.length() / closing
			var miss := (b.pos + b.vel * tti - me.chest())
			miss.y *= 0.5
			if miss.length() > 1.6:
				continue
			if b.id == _wind_body:
				_wind_body = -1
				if not _seen.has(key):
					_seen[key] = _wind_seen      # seen coming since the wind-up
			if not _seen.has(key) and _t <= _ready_until and _t - _ready_from >= float(cfg.reaction) and foe != null and b.attack_owner == foe.id:
				_seen[key] = _t - float(cfg.reaction) * EXPECTED
			if b.id == _answered_body:
				_answered_body = -1
				_windup = 0
				_decided[key] = "read"   # already answered from its wind-up
			if not _perceived(key) or stamp_only:
				continue
			if _decided.has(key):
				continue
			_decided[key] = _choose_projectile_response(b, tti) if not cfg.has("plays") else _answer_projectile(b, tti)
			return _act_on(_decided[key], b, tti)
	# A stone being torn up close by: the wind-up is the telegraph, the flight is too short to react to.
	if cfg.has("plays") and foe != null and foe.action != null and foe.action.id == "earth_attack" \
			and foe.action.phase == ActionInst.P.STARTUP and foe.held_body >= 0:
		var gap := foe.pos.distance_to(me.pos)
		var key := "wind%d" % foe.action.attack_id
		_perceived(key)
		_wind_body = foe.held_body
		_wind_seen = _seen[key]
		if gap < 9.0 and _perceived(key) and not stamp_only and not _decided.has(key):
			var sb := w.get_body(foe.held_body)
			var tti := maxf(0.0, float(foe.action.def.startup) - foe.action.total) + maxf(0.1, gap - 1.2) / float(foe.action.def.speed)
			_decided[key] = _answer_projectile(sb, tti)
			if _decided[key] == "dodge":
				_drop_hold()
				_schedule("evade", tti - 0.1)
			elif _decided[key] != "none":
				_act_on(_decided[key], sb, tti)
			else:
				return false
			_windup = foe.action.attack_id
			_answered_body = sb.id
			return true
	# Visible lightning charge from the foe.
	if foe != null and foe.action != null and foe.action.id == "fire_attack" and foe.action.phase == ActionInst.P.CHARGE and foe.has("lightning"):
		var key := "bolt%d" % foe.action.attack_id
		if _perceived(key) and not stamp_only and not _decided.has(key):
			_decided[key] = "bolt"
			if cfg.has("plays"):
				return _answer_bolt(foe)
			if me.surface != "stone":
				intent.move = Vector3(-1, 0, 0) if me.pos.x > 0.0 else Vector3(1, 0, 0)
				_press("evade")
			elif me.element == Sim.Element.EARTH or _switch_then(Sim.Element.EARTH, "guard"):
				if me.element == Sim.Element.EARTH:
					_press("guard")
				_hold = "guard"
				_hold_until = _t + 0.9
				_guard_attack = foe.action.attack_id
			return true
	# Close-range strikes still winding up, within their reach: taps (< 0.2 s) end before any
	# reaction, held blaze / gust / lance charges do not. Lightning charges are handled above.
	if foe != null and foe.action != null:
		var mid: String = foe.action.id
		var charging := foe.action.phase == ActionInst.P.CHARGE
		var winding := foe.action.phase == ActionInst.P.STARTUP or (charging and not (mid == "fire_attack" and foe.has("lightning")))
		var reach := float(foe.action.def.get("heavy_range" if charging else "range", 4.5)) + 0.5
		if winding and mid in ["fire_attack", "air_attack", "water_attack"] and foe.pos.distance_to(me.pos) < reach:
			var key := "m%d" % foe.action.attack_id
			if _perceived(key) and not stamp_only and not _decided.has(key):
				_decided[key] = "melee"
				if cfg.has("plays"):
					return _answer_strike(foe)
				if rng.randf() < float(cfg.counter):
					_press("guard")
					_hold = "guard"
					_hold_until = _t + 0.4
					_guard_attack = foe.action.attack_id
				else:
					intent.move = (me.pos - foe.pos).normalized()
					_press("evade")
				return true
	# The stance before a quick strike (stand-in players: a rival never gets to see one, players don't announce theirs).
	if foe_brain != null and foe_brain.readying() != "" and foe != null \
			and me.pos.distance_to(foe.pos) < float(Moves.DEFS[AiPlays.QUICK[foe_brain.readying()]].range) + 0.5:
		var key := "cue%d" % foe_brain.cue_no
		if _perceived(key) and not stamp_only and not _decided.has(key):
			_decided[key] = "melee"
			if _answer_strike(foe):
				return true
	# Somebody dashing in is about to strike: the gust at the end of it is too quick to see, the dash is not.
	if cfg.has("plays") and foe != null:
		if foe.action != null and foe.action.id == "air_dash" and foe.action.phase == ActionInst.P.ACTIVE and foe.action.attack_id != _dash_id:
			var to := me.pos - foe.pos
			to.y = 0.0
			if to.length() < DASH_READ and to.normalized().dot(foe.action.data.dir) > 0.6:
				_dash_id = foe.action.attack_id
				_dash_at = _t + float(cfg.reaction) + rng.randf_range(-0.05, 0.05)
		if _t >= _dash_at and not stamp_only:
			var late := _t - _dash_at > 0.15
			_dash_at = INF
			if not late and me.pos.distance_to(foe.pos) < RHYTHM_REACH and rng.randf() > float(cfg.lapse) and rng.randf() < float(cfg.counter):
				_drop_hold()
				_count("read_dash")
				_press("guard")
				_hold = "guard"
				_hold_until = _t + 0.45
				_riposte = true
				return true
	# Somebody riding in on their element comes in a line and cannot stop at once: a wall in the way, or cover and strike back.
	if cfg.has("plays") and foe != null and Ride.on(foe):
		var to := me.pos - foe.pos
		to.y = 0.0
		var key := "ride%d" % foe.action.attack_id
		if to.length() < DASH_READ and to.normalized().dot(foe.action.data.dir) > 0.6 and _perceived(key) and not stamp_only and not _decided.has(key):
			_decided[key] = "ride"
			if rng.randf() > float(cfg.lapse) and rng.randf() < float(cfg.counter):
				_drop_hold()
				_count("read_ride")
				if cfg.elements.has(Sim.Element.EARTH) and to.length() > 3.0 and me.focus >= 10.0:
					hold_guard(Sim.Element.EARTH, 0.7)
				else:
					_press("guard")
					_hold = "guard"
					_hold_until = _t + 0.5
				_riposte = true
				return true
	# Forget threats perceived long ago (undecided ones too, e.g. taps nobody can react to).
	if _seen.size() > 64:
		for k in _seen.keys():
			if _t - float(_seen[k]) > 8.0:
				_seen.erase(k)
				_decided.erase(k)
	return false


## Would this sliding wall reach me if I stayed here?
func _in_the_way(b: MatBody) -> bool:
	if b.vel == Vector3.ZERO:
		return false
	var to := me.pos - b.pos
	var on := to.dot(b.wave_dir)
	return on > 0.0 and on < b.wave_budget + 1.0 and absf(to.dot(b.wave_dir.cross(Vector3.UP))) < b.wall_half.x + Sim.ACTOR_RADIUS + 0.2


func _choose_wave_response(b: MatBody, dist: float) -> String:
	var counter := rng.randf() < float(cfg.counter)
	if counter and me.has("heat_draw") and cfg.elements.has(Sim.Element.FIRE) and me.focus >= 10.0 and me.heat_reserve < Sim.RESERVE_MAX - 60.0:
		if w.los(me.chest(), b.pos + Vector3(0, 0.3, 0)) and _draw_sets_in_time(b):
			return "draw"
	if counter and cfg.elements.has(Sim.Element.EARTH) and me.focus >= 10.0 and dist > 3.0:
		return "wall"
	return "dodge"


func _draw_sets_in_time(b: MatBody) -> bool:
	## Can a heat draw decided now stop this wave short of us? Tick-by-tick estimate with the
	## sim's own rules, standing still from now on: finish the current action (and switch to
	## Fire), wait for draw range, wind up; then the draw (rate falls off with range, bounded
	## by reserve room and Focus) and passive loss cool a scratch copy of the wave while it
	## flows at its fluidity-scaled speed, straight at us (worst case). Lava damage is
	## all-or-nothing: a late draw is no draw.
	var fd: Dictionary = Moves.DEFS.fire_tech
	var c := MatBody.new()
	c.mat = b.mat
	c.mass = b.mass
	c.temp = b.temp
	c.liquid = b.liquid
	var reach := b.wave_width * 0.5 + Sim.ACTOR_RADIUS + 0.1
	# Measured from where I come to rest: I stop walking once committed (no steps while
	# drawing), but momentum still carries me v^2 / 2a further, often toward the wave.
	var hv := Vector3(me.vel.x, 0, me.vel.z)
	var rest := me.pos + hv * (hv.length() / (2.0 * CombatWorld.DECEL))
	var flat := Vector2(rest.x - b.pos.x, rest.z - b.pos.z).length()
	var dy := me.chest().y - b.pos.y
	var budget := b.wave_budget
	var cap := minf(Sim.RESERVE_MAX - me.heat_reserve, me.focus * Sim.DRAW_HU_PER_FOCUS)
	var free := roundi(_busy_time() / Sim.DT) + (0 if me.element == Sim.Element.FIRE else 1)
	var first := -1   # tick of the first draw
	for i in 4 * Sim.HZ:
		if first < 0 and flat <= float(fd.draw_range) - 0.5:
			first = maxi(i, free) + roundi(float(fd.draw_startup) / Sim.DT)
		if first >= 0 and i >= first and cap > 0.0:
			var d := sqrt(flat * flat + dy * dy)
			var rate := float(fd.draw_rate) * (1.0 - 0.5 * clampf((d - 3.0) / (float(fd.draw_range) - 3.0), 0.0, 1.0))
			cap += Thermal.heat(c, -minf(rate * Sim.DT, cap))
		Thermal.ambient_step(c, Sim.DT)
		var speed := float(Moves.DEFS.pour.wave_speed) * Thermal.flow_factor(c)
		if speed < 0.35 or budget <= 0.0:
			return true   # set (or spent) short of us
		flat -= speed * Sim.DT
		budget -= speed * Sim.DT
		if flat < reach:
			return false
	return true


func _busy_time() -> float:
	## Seconds until my current action ends and a technique press can start (a guard is
	## cancelled at once; held charges/channels are ours to release).
	var a := me.action
	if a == null or a.id == "guard" or a.phase == ActionInst.P.CHARGE or a.phase == ActionInst.P.CHANNEL:
		return 0.0
	var left := float(a.def.get("recovery", 0.0))
	if a.phase == ActionInst.P.RECOVERY:
		return maxf(0.0, left - a.t)
	left += float(a.data.get("active", a.def.get("active", 0.0)))
	if a.phase == ActionInst.P.ACTIVE:
		return maxf(0.0, left - a.t)
	return left + maxf(0.0, float(a.data.get("startup", a.def.get("startup", 0.0))) - a.total)


func _choose_projectile_response(b: MatBody, tti: float) -> String:
	var r := rng.randf()
	var counter := float(cfg.counter)
	if b.is_stone() and b.mass <= me.max_control_mass and cfg.elements.has(Sim.Element.EARTH) and r < counter * 0.55 and tti > 0.18:
		return "redirect"
	if r < counter * 0.85:
		return "block"
	return "dodge"


func _act_on(decision: String, b: MatBody, tti: float = 1.0) -> bool:
	debug_state = decision
	if decision != "none":
		_drop_hold()
	match decision:
		"draw":
			if me.pos.distance_to(b.pos) > float(Moves.DEFS.fire_tech.draw_range) - 0.5:
				_await_draw = b.id   # wait for range (switching to Fire meanwhile)
				if me.element != Sim.Element.FIRE:
					intent.element_select = Sim.Element.FIRE
				return true
			_start_draw(b)
			return true
		"wall":
			_switch_then(Sim.Element.EARTH, "guard")
			_hold = "guard"
			_hold_until = _t + 1.6
			return true
		"mirror":
			# Water on a shield just raised goes back: the press belongs right before the contact.
			if me.element != Sim.Element.WATER:
				intent.element_select = Sim.Element.WATER
			_timed = "guard"
			_guard_at = _t + maxf(0.0, tti - 0.09 - rng.randf_range(0.0, 0.06))
			return true
		"redirect":
			if me.element != Sim.Element.EARTH:
				intent.element_select = Sim.Element.EARTH
			# Time the guard press so the stone meets the rising wall inside the perfect window.
			var wall_lead := 1.25 / _speed_of(b)
			_timed = "guard"
			_guard_at = _t + maxf(0.0, tti - wall_lead - 0.09 - rng.randf_range(0.0, 0.06))
			return true
		"block":
			_press("guard")
			_hold = "guard"
			_hold_until = _t + tti + 0.25
			return true
		"dodge":
			_sidestep(b.pos)
			if b.form == Sim.Form.WAVE:
				_ride_on(intent.move)            # out of its way altogether
			return true
		"clash":
			if me.element != Sim.Element.EARTH:
				intent.element_select = Sim.Element.EARTH
			_schedule("attack:%d" % Sim.Element.EARTH, 0.0)
			return true
		"gust", "lash", "scorch":
			# Swat it (or melt the ice): the strike must be active while it is still a few metres out.
			var el: int = {"gust": Sim.Element.AIR, "lash": Sim.Element.WATER, "scorch": Sim.Element.FIRE}[decision]
			if me.element != el:
				intent.element_select = el
			var su := float(Moves.DEFS[["", "water_attack", "fire_attack", "air_attack"][el]].startup)
			_schedule("attack:%d" % el, tti - 2.6 / _speed_of(b) - su)
			return true
		"magma":
			# Catch it: the grip window (0.25 s, 5 m reach) opens after the 0.12 s startup.
			if me.element != Sim.Element.FIRE:
				intent.element_select = Sim.Element.FIRE
			_timed_body = b.id
			_schedule("magma", tti - 4.2 / _speed_of(b) - float(Moves.DEFS.fire_tech.startup))
			return true
		"catch":
			# Out of the air and back: the technique reaches 7.5 m, so it is up as soon as the thought is there.
			var ce: int = Sim.Element.EARTH if b.is_stone() else Sim.Element.WATER
			if me.element != ce:
				intent.element_select = ce
			_timed_body = b.id
			_schedule("catch", tti - 5.0 / _speed_of(b) - float(Moves.DEFS.earth_tech.startup))
			return true
		"updraft":
			fly_side = 1.0 if rng.randf() < 0.5 else -1.0
			if me.element != Sim.Element.AIR:
				intent.element_select = Sim.Element.AIR
			_schedule("lift", tti - 0.35)
			return true
	return false


## Flight speed of an incoming stone (one still in the thrower's hands: the speed it will leave with).
func _speed_of(b: MatBody) -> float:
	return maxf(b.vel.length(), 1.0) if b.attack_id != 0 else float(Moves.DEFS.earth_attack.speed)


# --- riding (Ride): EVADE kept down

## May a ride along dir begin now, and does the thought come? One in RIDE_EVERY seconds at the most.
func _rides(dir: Vector3) -> bool:
	var fond := float(cfg.get("ride", 0.0))
	if fond <= 0.0 or IceFloor.holds(w, me) or _t - _ride_t < RIDE_EVERY or me.focus < RIDE_FOCUS or not me.grounded or me.in_water or nav.room(dir, 4.0) < 3.5:
		return false
	if rng.randf() >= fond:
		_ride_t = _t - RIDE_EVERY + RIDE_THINK
		return false
	return true


## Where they step off on their way to the foe: in the middle of where they like to stand, ready to strike.
func _ride_stop() -> float:
	var band := _band()
	return (band.x + band.y) * 0.5


## The step just pressed goes on as a ride, away from what comes.
func _ride_on(dir: Vector3) -> void:
	if _rides(dir):
		_start_ride(dir, 0.75)


func _start_ride(dir: Vector3, secs: float) -> void:
	_ride_t = _t
	_ride_to = dir
	_hold = "ride"
	_hold_start = _t
	_hold_until = _t + secs
	_count("rode")


## Across the open floor to them, a little to one side, so that nobody is run into.
func _ride_at(foe: ActorState) -> Vector3:
	if foe == null:
		return me.forward()
	var to := foe.pos - me.pos
	to.y = 0.0
	var side := to.normalized().cross(Vector3.UP) * _strafe
	return nav.steer((to + side * 2.0).normalized())


## A defensive decision replaces the charge or technique in hand.
func _drop_hold() -> void:
	if _hold == "":
		return
	_hold = ""
	_end_guard = false
	_chain = ""
	intent.attack_held = false
	intent.attack_released = false
	intent.tech_held = false
	intent.tech_released = false
	intent.evade_held = false


## Evade off the line of something coming from `from`, toward the side with room.
func _sidestep(from: Vector3) -> void:
	var line := me.pos - from
	line.y = 0.0
	var side := (line.normalized() if line.length() > 0.1 else me.forward()).cross(Vector3.UP)
	var l := nav.room(-side, 3.0)
	var r := nav.room(side, 3.0)
	if l > r + 0.3 or (absf(l - r) <= 0.3 and rng.randf() < 0.5):
		side = -side
	intent.move = side
	_press("evade")


func _schedule(what: String, delay: float) -> void:
	_timed = what
	_guard_at = _t + maxf(0.0, delay + rng.randf_range(-0.03, 0.03) * (2.0 - float(cfg.counter)))


## A scheduled answer comes due.
func _do_timed() -> void:
	var what := _timed
	_timed = ""
	if what.begins_with("attack:"):
		hold_attack(int(what.substr(7)), 0.05)
	elif what == "magma":
		hold_technique(Sim.Element.FIRE, _timed_body, 5.0)
	elif what == "catch":
		var cb := w.get_body(_timed_body)
		if cb != null and hold_technique(Sim.Element.EARTH if cb.is_stone() else Sim.Element.WATER, _timed_body, 1.2):
			_catching = true
	elif what == "evade":
		var foe := w.get_actor(me.lock_target)
		_sidestep(foe.pos if foe != null else me.pos + me.forward())
	elif what == "lift":
		hold_technique(Sim.Element.AIR, -1, 0.7)
	else:
		_press("guard")
		_hold = "guard"
		_hold_until = _t + 0.45


# ------------------------------------------------------------------ character answers

func _count(key: String) -> void:
	stats[key] = int(stats.get(key, 0)) + 1


func _weighted(options: Dictionary) -> String:
	var sum := 0.0
	for k in options:
		sum += float(options[k])
	if sum <= 0.0:
		return ""
	var r := rng.randf() * sum
	for k in options:
		r -= float(options[k])
		if r <= 0.0:
			return k
	return options.keys().back()


func _answer_projectile(b: MatBody, tti: float) -> String:
	if rng.randf() < float(cfg.get("flight", cfg.lapse)):
		_count("lapse")
		return "none"
	var opts := {}
	if rng.randf() < float(cfg.counter):
		for k in cfg.answers:
			if _can_answer(k, b, tti):
				opts[k] = cfg.answers[k]
	# Outside its favourite counters (or when none fits) it just gets out of the way or covers up.
	var pick := _weighted(opts)
	if pick == "":
		pick = "dodge" if rng.randf() < 0.65 else "block"
	_count(pick)
	return pick


func _can_answer(k: String, b: MatBody, tti: float) -> bool:
	match k:
		"redirect":
			return b.is_stone() and b.mass <= me.max_control_mass and cfg.elements.has(Sim.Element.EARTH) and tti > 0.18
		"gust":
			return b.mass < ActAir.LIGHT_MASS and tti > 0.3 and me.focus >= 6.0
		"lash":
			return b.mass <= 25.0 and tti > 0.34 and me.focus >= 6.0 and me.water_carried >= 1.0
		"scorch":
			return b.is_water() and b.phase == Sim.Phase.FROZEN and tti > 0.3 and me.focus + me.heat_reserve * 0.1 >= 8.0
		"clash":
			# A stone of one's own out of the air into theirs: only when it can be up and away in time.
			return b.is_stone() and b.liquid <= 0.5 and b.mass >= 12.0 and cfg.elements.has(Sim.Element.EARTH) and me.focus >= 8.0 \
				and tti > float(Moves.DEFS.earth_attack.startup) + 0.1
		"catch":
			return tti > 0.3 and me.focus >= 8.0 and b.mass <= me.max_control_mass and ((b.is_stone() and cfg.elements.has(Sim.Element.EARTH)) \
				or (b.is_water() and b.phase == Sim.Phase.FROZEN and cfg.elements.has(Sim.Element.WATER)))
		"mirror":
			return b.is_water() and cfg.elements.has(Sim.Element.WATER) and tti > 0.18
		"magma":
			return b.is_stone() and b.mass <= 25.0 and tti > 0.4 and me.has("magma") and me.focus + me.heat_reserve * 0.1 > 48.0
	return true


func _answer_wave(b: MatBody, dist: float) -> String:
	if rng.randf() < float(cfg.lapse):
		_count("lapse")
		return "none"
	var opts := {}
	if rng.randf() < float(cfg.counter):
		for k in cfg.waves:
			match String(k):
				"draw":
					if me.has("heat_draw") and me.focus >= 10.0 and me.heat_reserve < Sim.RESERVE_MAX - 60.0 \
							and w.los(me.chest(), b.pos + Vector3(0, 0.3, 0)) and _draw_sets_in_time(b):
						opts[k] = cfg.waves[k]
				"wall":
					if me.focus >= 10.0 and dist > 3.0:
						opts[k] = cfg.waves[k]
				"updraft":
					if me.focus >= 15.0 and me.grounded:
						opts[k] = cfg.waves[k]
				_:
					opts[k] = cfg.waves[k]
	var pick := _weighted(opts)
	if pick == "":
		pick = "dodge"
	_count("wave_" + pick)
	return pick


func _answer_strike(foe: ActorState) -> bool:
	if rng.randf() < float(cfg.lapse) * (WHIRL_SEEN if Whirl.coming(foe) != "" else 1.0):
		_count("lapse")
		return false
	_drop_hold()
	if rng.randf() < float(cfg.close):
		_count("cover")
		_press("guard")
		_hold = "guard"
		_hold_until = _t + 0.4
		_guard_attack = foe.action.attack_id if foe.action != null else 0
	else:
		_count("slip")
		var away := (me.pos - foe.pos).normalized()
		var side := away.cross(Vector3.UP) * (1.0 if rng.randf() < 0.5 else -1.0)
		var d := (away + side * 0.8).normalized()
		if nav.room(d, 2.5) < 2.0:
			d = side
		intent.move = d
		_press("evade")
		if foe.action != null and foe.action.id == "air_attack" and foe.action.phase == ActionInst.P.CHARGE:
			_ride_on(d)                          # a cyclone reaches further than a step
	return true


## The foe is charging lightning: get off conductors, then ground it, return it, or break the line.
func _answer_bolt(foe: ActorState) -> bool:
	if rng.randf() < float(cfg.lapse):
		_count("lapse")
		return false
	_drop_hold()
	if Conduction.actor_surface_node(w, me) != "":
		_count("off_conductor")
		var out := nav.escape()
		intent.move = out if out != Vector3.ZERO else (me.pos - foe.pos).normalized()
		_press("evade")
		return true
	if me.has("redirect_current") and rng.randf() < float(cfg.counter) * 0.7:
		_count("return_bolt")
		if me.element != Sim.Element.FIRE:
			intent.element_select = Sim.Element.FIRE
		# The crackle can be heard, the release can't be seen: a rival's comes one beat after it (stand-ins have learned that
		# beat), a person's whenever they like, so this is a read.
		var to_crackle := float(Moves.DEFS.fire_attack.lightning_min) - foe.action.total
		if foe_brain != null and foe_brain.cfg.has("beat"):
			var slip := 0.05 + 0.2 * (1.0 - float(cfg.counter))
			_timed = "guard"
			_guard_at = _t + maxf(0.0, to_crackle + float(foe_brain.cfg.beat) - 0.09 + rng.randf_range(-slip, slip))
		else:
			_schedule("guard", maxf(0.0, to_crackle) + rng.randf_range(0.02, 0.3))
		return true
	_count("cover")
	if cfg.elements.has(Sim.Element.EARTH):
		hold_guard(Sim.Element.EARTH, 0.9)
	else:
		_press("guard")
		_hold = "guard"
		_hold_until = _t + 0.9
	_guard_attack = foe.action.attack_id
	return true


## The stone I threw comes back, or hangs in their hands: nobody has a plan for that. A moment without a defence, and
## it is theirs to use (a third of what a heavy play leaves open).
func _watch_mine() -> void:
	var b := w.get_body(_mine) if _mine >= 0 else null
	if b != null and ((b.attack_owner >= 0 and b.attack_owner != me.id) or (b.controller >= 0 and b.controller != me.id)):
		_mine = -1
		_open_until = maxf(_open_until, _t + float(cfg.openings) * STARE)
		_next_attack = maxf(_next_attack, _open_until)
		_count("stare")
		return
	if b == null or b.attack_id == 0:
		_mine = -1
	for x in w.bodies:
		if x.alive and x.attack_owner == me.id and x.attack_id != 0 and x.controller < 0:
			_mine = x.id


# --- pressure: a single tap up close is too fast to answer, a row of them is not

const STARE := 0.35
const PHRASE := 3                 # plays in one breath at the most, however good the dice are: then comes a pause
const RHYTHM_S := 2.2             # how far back a rhythm is felt
const RHYTHM_REACH := 6.0
const DASH_READ := 10.0


## Notes every quick strike the foe starts at close quarters, once it can have been seen.
func _watch_rhythm(foe: ActorState) -> void:
	if foe == null:
		return
	var act := foe.action
	if act != null and act.id.ends_with("_attack") and me.pos.distance_to(foe.pos) < float(act.def.get("range", RHYTHM_REACH)) + 0.4 \
			and (_blows.is_empty() or int(_blows[-1].y) != act.attack_id):
		_blows.append(Vector2(_t, act.attack_id))
	# Empty hands: the swing comes, nothing leaves it. Whoever sees that needn't wait for a better moment.
	if act != null and bool(act.data.get("fizzle", false)) and act.attack_id != _empty_id and act.phase == ActionInst.P.RECOVERY:
		_empty_id = act.attack_id
		if rng.randf() < float(cfg.get("read", 0.6)) and float(cfg.get("mercy", 0.0)) <= 0.0:
			_empty_at = _t + float(cfg.reaction)
	while not _blows.is_empty() and _t - _blows[0].x > RHYTHM_S:
		_blows.pop_front()


func under_pressure() -> bool:
	return _blows.size() >= 2 and _t - _blows[-1].x < 1.2


## Somebody who keeps swinging gives themselves away: cover up and strike back off the block, or step out of the line.
## How many blows it takes and how surely it is read are the level's (Rivals.LEVELS: rhythm, read).
func _break_rhythm(foe: ActorState) -> bool:
	if _t < _rhythm_at or not me.grounded or (me.action != null and me.action.phase != ActionInst.P.RECOVERY):
		return false
	var n := 0
	for b in _blows:
		n += int(_t - b.x >= float(cfg.reaction))
	if n < int(cfg.get("rhythm", 3)) or me.pos.distance_to(foe.pos) > RHYTHM_REACH:
		return false
	_rhythm_at = _t + rng.randf_range(0.35, 0.6)
	if rng.randf() > float(cfg.get("read", 0.6)):
		return false
	_open_until = 0.0
	# Out of breath, stepping aside is no answer either; and nobody hides behind the guard all round.
	if rng.randf() < lerpf(0.5, 0.9, float(cfg.close)) or me.focus < 30.0:
		_rhythm_at += 0.5
		_count("ride")
		_press("guard")
		_hold = "guard"
		_hold_until = _t + rng.randf_range(0.6, 1.0)
		_riposte = true
	elif AiPlays.usable(self, "flank", foe) and _spent == "":
		_count("slip_past")
		_commit("flank", foe, me.pos.distance_to(foe.pos))    # the wind goes round and strikes from the side
	else:
		_rhythm_at += 1.0
		_count("step_off")
		_sidestep(foe.pos)
		_next_attack = minf(_next_attack, _t + 0.4)
	return true


## The blow met the guard: down with it and hit back while they recoil.
func _strike_back(foe: ActorState) -> bool:
	if not _riposte or foe == null:
		return false
	if _hold != "guard":
		_riposte = false
		_riposte_at = -1.0
		return false
	if _riposte_at < 0.0:
		if w.tick - me.blocked_tick <= 2:
			_riposte_at = _t + rng.randf_range(0.1, 0.18) * (1.0 + float(cfg.reaction))
		return false
	if _t < _riposte_at:
		return false
	_riposte = false
	_riposte_at = -1.0
	_hold = ""
	var dist := me.pos.distance_to(foe.pos)
	for id: String in ["flare", "lash", "gust", "stone"]:
		if cfg.plays.has(id) and AiPlays.usable(self, id, foe) and dist <= float(AiPlays.DEFS[id].range[1]):
			if id == "stone" and Place.strike(w, me).get("verb", "") == "send":
				if _t - _shove_t < SHOVE_EVERY:
					_chain = id               # the wall down first: struck out of the guard it would go itself
					_chain_at = _t
					return true
				_shove_t = _t
				_count("shove")
			_count("riposte")
			_commit(id, foe, dist)
			_press_on = rng.randf() < float(cfg.get("read", 0.6))
			return true
	return false


# ------------------------------------------------------------------ character offence

## Plan -> walk to its range -> commit -> maybe chain -> leave an opening.
func _fight(foe: ActorState) -> void:
	_plan_t += Sim.DT
	if me.action != null:
		return
	var dist := me.pos.distance_to(foe.pos)
	if _spent != "" and _t >= _next_attack:
		_after_play(foe, dist)
	if _spent != "":
		return
	if _chain != "":
		if _t >= _chain_at - quick_wait(_chain):       # announced during the pause, not after it
			var c := _chain
			_chain = ""
			if AiPlays.DEFS.has(c) and AiPlays.usable(self, c, foe):
				_commit(c, foe, dist)
		return
	if not me.grounded:
		return
	if errand.x != INF:
		# On the way to a stone or to the water: no second thoughts until there, unless somebody else has taken it.
		if plan == "bridge" and shore_for(foe).x != INF and not _facing_water:
			errand = _shore          # the shore opposite them is another one when they walk
			return
		var eb := w.get_body(errand_body) if errand_body >= 0 else null
		if errand_body < 0 and plan != "bridge" or (eb != null and eb.controller < 0 and eb.attack_id == 0):
			return
		errand = Vector3(INF, 0, 0)
		if plan != "bridge" or not _facing_water:
			plan = ""
	# Nobody swings at a rising or falling fighter: it is wasted and unfair.
	if foe.stun_kind == "knockdown" or foe.stun_kind == "getup":
		_next_attack = maxf(_next_attack, _t + 0.35)
		return
	# On Relaxed they let somebody they have just hit find their feet and come closer first.
	if foe.stun > 0.0 and float(cfg.get("mercy", 0.0)) > 0.0:
		_next_attack = maxf(_next_attack, _t + float(cfg.mercy))
	_look_for_punish(foe, dist)
	if _tend_fires(foe, dist):
		return
	if plan == "" or not AiPlays.usable(self, plan, foe) or _plan_t > (BRIDGE_S if plan == "bridge" else lerpf(2.2, 4.5, float(cfg.patience))):
		_pick_plan(foe, dist)
		if plan == "":
			debug_state = "breathe"
			return
	if _ice_can_take(foe, dist):
		if plan != "lance":
			_count("at_water")
		plan = "lance"
		if AiPlays.wades(self, foe) and _t >= _open_until:
			_next_attack = minf(_next_attack, _t)       # now, while they stand in it: as with the bolt
	elif _cross_what_lies(foe, dist):
		return
	elif _storm_can_find(foe, dist):
		plan = "bolt"
		_next_attack = minf(_next_attack, _t)
	debug_state = "plan " + plan
	if plan == "bridge":
		# The way there is made while the last blow is still being rested from; once the water lies between us, it is time.
		if shore_for(foe).x == INF:
			plan = ""
			return
		if not _facing_water:
			errand = _shore
			_errand_t = me.pos.distance_to(errand) / 3.0 + 0.5
			return
		_next_attack = minf(_next_attack, _t + 0.2)
	if _t >= _empty_at:
		_empty_at = INF
		_next_attack = minf(_next_attack, _t)
		_count("empty_hands")
		_press_on = true
	if _t < _next_attack:
		return
	var at_cover := AiPlays.for_cover(self, foe, dist)
	if at_cover != "":
		_count("at_cover")
		_commit(at_cover, foe, dist)
		return
	var d: Dictionary = AiPlays.DEFS[plan]
	var r := _range_of(plan)
	var far := float(r[1])
	if _run_in:
		if dist > far + RUN_IN:
			return
		if dist < far - 0.4:
			_run_in = false          # they came closer meanwhile: from the stance
		far += RUN_IN
	if dist < float(r[0]) or dist > far:
		return                       # _move_tactical is taking us there
	if bool(d.get("los", true)) and not w.los(me.chest(), foe.chest()):
		return
	_commit(plan, foe, dist)


func _commit(id: String, foe: ActorState, dist: float) -> void:
	errand = Vector3(INF, 0, 0)
	errand_body = -1
	_crossing = false
	if id != plan:
		_errands = 0                 # a follow-up of its own, not another walk for the plan
	if not AiPlays.start(self, id, foe):
		_next_attack = _t + 0.2
		plan = ""
		return
	if errand.x != INF:
		_errand_t = 2.0              # not there yet: walk first, then try again, but only once
		_errands += 1
		if _errands > 2:
			errand = Vector3(INF, 0, 0)
			plan = ""
			_errands = 0
		return
	_errands = 0
	debug_state = id
	_count(id)
	if _show == 2 and id == "stream":
		_show = 1
	_charging = _run_in and _hold in ["ready", "attack"] and AiPlays.QUICK.has(id)
	_run_in = false
	if _charging:
		_count("run_strike")
	last_play = id
	plan = ""
	if id == "lance" and _freezes:
		_freezes = false
		_at_water = INF
		_ice_from = _t + rng.randf_range(ICE_AGAIN.x, ICE_AGAIN.y)
	_spent = id
	_next_attack = _t + 0.3


## The play is over (its action has ended): chain on, or rest for the character's tempo. Heavy plays
## that are not chained leave the defence down for a moment: the punish window.
func _after_play(foe: ActorState, dist: float) -> void:
	var id := _spent
	_spent = ""
	if _chain != "":
		return
	if id == "bridge":
		_press_on = false
		_lies_t = _t
		_phrase = 1
		_next_attack = _t + float(cfg.tempo) * rng.randf_range(0.7, 1.25)
		_cross_what_lies(foe, dist)
		return
	if _show == 1 and id == "stream":
		_show = 2                        # it missed, or they stepped out: once more, another way
		if AiPlays.at_water(self, foe) and AiPlays.usable(self, "lance", foe):
			_count("show")
			_show = 0
			_phrase += 1
			_chain = "lance"             # the water they stand in now
			_chain_at = _t + 0.15
			return
	# A wall is raised to throw from: what follows it is the point.
	var go := _press_on
	_press_on = false
	if _phrase < PHRASE and (go or rng.randf() < float(cfg.combo) or (id == "wall" and rng.randf() < 0.75)):
		var f := AiPlays.follow_up(self, id, foe, dist)
		if f != "":
			_phrase += 1
			_chain = f
			_chain_at = _t + rng.randf_range(0.05, 0.22)
			return
	_phrase = 1
	_next_attack = _t + float(cfg.tempo) * rng.randf_range(0.7, 1.25)
	# Landing after a dash (and the blow it carried) is as open as the end of a heavy play.
	var landed := _dashed
	_dashed = false
	if bool(AiPlays.DEFS[id].get("heavy", false)) or landed:
		_open_until = _t + float(cfg.openings) * rng.randf_range(0.8, 1.2)
		_next_attack = maxf(_next_attack, _open_until + 0.05)


## The foe is in the water, or a step from it, and has been long enough for me to notice: of what I could do now, the lance. Decided once
## a stay, and not again soon after one.
func _ice_can_take(foe: ActorState, dist: float) -> bool:
	var fond := float(cfg.get("ice", 0.0))
	if fond <= 0.0 or not cfg.plays.has("lance") or plan == "bolt":
		return false                 # whoever has set their mind on lightning stays with it: it is as good there, and seldom
	if not AiPlays.at_water(self, foe):
		if _t - _left_water > 1.0:
			_at_water = INF
		return false
	_left_water = _t
	if _t < _ice_from:
		return false
	if _at_water == INF:
		_at_water = _t
		_freezes = rng.randf() < fond
	if not _freezes:
		if _t - _at_water > ICE_THINK:
			_at_water = INF
		return false
	var r: Array = AiPlays.DEFS.lance.range
	return _t - _at_water >= float(cfg.reaction) and dist >= float(r[0]) and dist <= float(r[1]) and AiPlays.usable(self, "lance", foe) \
		and w.los(me.chest(), foe.chest())


func may_cross() -> bool:
	return _t >= _cross_from


## AiPlays.shore, looked for twice a second: where I would stand to have the water between us; where I am when it is so already.
func shore_for(foe: ActorState) -> Vector3:
	if _t >= _shore_t:
		_shore_t = _t + 0.5
		_facing_water = not AiPlays.crossing(self, foe).is_empty()
		_shore = me.pos if _facing_water else AiPlays.shore(self, foe, AiPlays.WALK if _show == 0 else SHOW_WALK)
	return _shore


## Ice lies over the water beside me and leads where I would rather be: over it, instead of round the pool.
func _cross_what_lies(foe: ActorState, dist: float) -> bool:
	if not cfg.plays.has("bridge") or not may_cross() or w.arena.sheets.is_empty() or _t < _lies_t:
		return false
	_lies_t = _t + 0.25
	var over := AiPlays.crossing(self, foe, true)
	if over.is_empty():
		return false
	plan = ""
	errand = over.to
	errand_body = -1
	_errand_t = me.pos.distance_to(errand) / 3.0 + 0.5
	_crossing = true
	if IceFloor.flat(errand, foe.pos) < dist:
		_next_attack = _t + 0.3          # she comes over it to strike: the lance was only the way there
	_cross_from = _t + CROSS_AGAIN
	_count("cross")
	return true


## Whoever has the bolt waits for this: they stand in what carries a current, and I don't. Seen after the
## usual delay; the crackle and its beat still give them the time to step off.
func _storm_can_find(foe: ActorState, dist: float) -> bool:
	if not cfg.plays.has("bolt") or Conduction.actor_surface_node(w, foe) == "":
		_on_wet = INF
		return false
	if _on_wet == INF:
		_on_wet = _t
	if _t - _on_wet < float(cfg.reaction) or _t < _open_until or Conduction.actor_surface_node(w, me) != "" or not AiPlays.usable(self, "bolt", foe):
		return false
	var r: Array = AiPlays.DEFS.bolt.range
	return dist >= float(r[0]) and dist <= float(r[1]) and w.los(me.chest(), foe.chest())


func _pick_plan(foe: ActorState, dist: float) -> void:
	_plan_t = 0.0
	_errands = 0
	var opts := {}
	for id in cfg.plays:
		if AiPlays.usable(self, id, foe):
			opts[id] = float(cfg.plays[id]) * AiPlays.fit(self, id, foe, dist)
	# Patient fighters keep Focus in hand for defence.
	if me.focus < lerpf(10.0, 34.0, float(cfg.patience)):
		for id in opts:
			if float(AiPlays.DEFS[id].focus) > 0.4 * me.focus:
				opts[id] *= 0.25
	plan = _weighted(opts)
	if _show == 2:
		for s in w.arena.sheets:
			if s.by == me.id:
				_show = 0            # seen
		if _t > _started + SHOW_WITHIN:
			_show = 0
	if _show == 2:
		for id: String in ["bridge", "stream"]:       # over the pool where the water lies right for it, else water at their feet and what comes of that
			if cfg.plays.has(id) and AiPlays.usable(self, id, foe):
				plan = id
				break
	_to_send = plan == "wall" and _t - _shove_t >= SHOVE_EVERY and me.focus >= SHOVE_FOCUS + ActCommon.WALL_COST and rng.randf() < float(cfg.get("shove", SHOVE_SELDOM))
	_run_in = AiPlays.QUICK.has(plan) and float(cfg.get("run_in", 0.0)) > 0.0 and rng.randf() < float(cfg.run_in)


func _range_of(id: String) -> Array:
	return [SHOVE_FROM.x, SHOVE_FROM.y - 0.6] if id == "wall" and _to_send else AiPlays.DEFS[id].range as Array


## The wall that is raised now is meant to go: takes the thought with it.
func wall_to_send() -> bool:
	var yes := _to_send
	_to_send = false
	_sending = yes
	return yes


## A visible heavy recovery or stagger is an invitation: react to it (after the usual delay).
func _look_for_punish(foe: ActorState, dist: float) -> void:
	var key := ""
	if float(cfg.get("mercy", 0.0)) > 0.0 and foe.stun > 0.0:
		return
	if foe.stun_kind == "guard_break" or foe.stun_kind == "heavy":
		key = "open_s%d" % (w.tick / 60)
	elif foe.action != null and foe.action.phase == ActionInst.P.CHANNEL and foe.action.data.has("fire"):
		key = "open%d" % foe.action.attack_id          # both hands in a fire
	elif foe.action != null and foe.action.phase == ActionInst.P.RECOVERY and (foe.action.heavy or foe.action.id in ["pour", "lightning"]):
		key = "open%d" % foe.action.attack_id
	if key == "" or _decided.has(key) or not _perceived(key) or _t < _started + FIRST_STRIKE.x:
		return
	_decided[key] = "punish" if rng.randf() < float(cfg.punish) else "skip"
	if _decided[key] == "punish":
		_next_attack = minf(_next_attack, _t)
		_pick_plan(foe, dist)


# --- button helpers used by AiPlays

## wait: having held it that long, up to so many seconds more until the foe commits to something.
func hold_attack(el: int, secs: float, wait: float = -1.0) -> bool:
	if not _switch_then(el, "attack"):
		return false
	_hold = "attack"
	_hold_until = _t + secs
	_wait_for = wait
	return true


## How long a quick strike is announced before the button goes down (Rivals.LEVELS "warn"), 0 for every other play.
func quick_wait(id: String) -> float:
	var warn := float(cfg.get("warn", 0.0))
	return maxf(0.0, warn - float(Moves.DEFS[AiPlays.QUICK[id]].startup)) if warn > 0.0 and AiPlays.QUICK.has(id) else 0.0


## Flare, lash, gust: a planted stance and a sound first, then the tap. No Focus is spent before the tap, and a threat can
## still turn it into a defence.
func quick_strike(id: String, el: int) -> bool:
	var wait := quick_wait(id)
	var told := wait >= Sim.DT
	if _run_in:
		wait = maxf(wait, RUN_UP)
	elif not told:
		return hold_attack(el, 0.05)
	if not cfg.elements.has(el) or not me.elements[el]:
		return false
	if me.element != el:
		intent.element_select = el
	_hold = "ready"
	_hold_until = _t + wait
	_cue = id
	if told:
		cue_no += 1
		w.emit("telegraph", {"actor": me.id, "move": id, "time": wait})
	return true


## The quick strike being announced right now, "" for none.
func readying() -> String:
	return _cue if _hold == "ready" else ""


func hold_guard(el: int, secs: float) -> bool:
	if not _switch_then(el, "guard"):
		return false
	_hold = "guard"
	_hold_until = _t + secs
	return true


func hold_technique(el: int, body_id: int, secs: float) -> bool:
	if not _switch_then(el, "tech"):
		return false
	_hold_tech(body_id, secs)
	_end_guard = false
	return true


func draw_down_to(temp: float) -> bool:
	_draw_floor = temp
	return true


func hold_ends_in_guard() -> void:
	_end_guard = true


func dash(dir: Vector3) -> void:
	_dashed = true
	intent.move = nav.steer(dir)
	if me.element != Sim.Element.AIR and cfg.elements.has(Sim.Element.AIR):
		me_select(Sim.Element.AIR)
	_press("evade")


func me_select(el: int) -> void:
	intent.element_select = el


func chain(id: String, delay: float) -> void:
	_chain = id
	_chain_at = _t + maxf(0.0, _hold_until - _t if _hold != "" else 0.0) + delay


func bolt_phase() -> int:
	return clampi(int((1.0 - me.health / Sim.HEALTH_MAX) * 3.0), 0, 2)


## One bolt in each third of their health; whoever fights with water as well (Warden) may ask again when the foe stands wet.
func bolt_used(soaked: bool = false) -> bool:
	return _t < _started + NO_BOLT_S or (_bolts.has(bolt_phase()) and not (soaked and _t - _bolt_t > (SOAKED_BOLT_S if _on_wet == INF else STORM_BOLT_S)))


## Seconds since the last wall that was raised as a move of its own.
func since_wall() -> float:
	return _t - _wall_t


func note_wall() -> void:
	_wall_t = _t


func note_bolt() -> void:
	_bolts[bolt_phase()] = true
	_bolt_t = _t


## Wet through, or with their feet in something that carries a current.
func soaked(foe: ActorState) -> bool:
	return cfg.elements.has(Sim.Element.WATER) and (foe.wetness > 0.6 or Conduction.actor_surface_node(w, foe) != "")


# --- what is lying around

func pool_distance() -> float:
	var n := w.arena.nearest_water(me.pos)
	return Vector2(n.x - me.pos.x, n.z - me.pos.z).length()


## What the technique of `el` would take or do here if it were pressed now, as the dial tells a player (Place); {} when it would do nothing.
func offered(el: int, dir := Vector3.ZERO) -> Dictionary:
	var o := Place.technique(w, me, dir if dir != Vector3.ZERO else w.aim_dir(me, intent), el)
	return o if o.ok else {}


## The body in such an offer when its verb is one of these and it lies within r, null otherwise.
func _offered_body(el: int, verbs: Array, r: float) -> MatBody:
	var o := offered(el)
	var b := w.get_body(int(o.body)) if o.get("verb", "") in verbs else null
	return b if b != null and b.controller < 0 and me.pos.distance_to(b.pos) <= r else null


## The loose stone within r that the hands would seize.
func loose_stone(r: float) -> MatBody:
	var b := _offered_body(Sim.Element.EARTH, ["lift"], r)
	return b if b != null and b.attack_id == 0 and b.phase != Sim.Phase.MOLTEN else null


## A piece of ice within r that the water technique would take in hand.
func loose_ice(r: float) -> MatBody:
	var b := _offered_body(Sim.Element.WATER, ["seize"], r)
	return b if b != null and b.attack_id == 0 else null


## A cold stone within r that could be reached with a few steps, whatever side it lies on.
func stone_to_walk_to(r: float) -> MatBody:
	var best: MatBody = null
	var bd := r
	for b in w.bodies:
		if b.alive and b.is_stone() and b.form == Sim.Form.CHUNK and b.controller < 0 and b.attack_id == 0 and b.mass <= 26.0 and b.temp < Sim.HOT_ROCK_C - 40.0 and b.vel.length() < 1.5:
			var d := me.pos.distance_to(b.pos)
			if d < bd and walk_ok(b.pos):
				bd = d
				best = b
	return best


func walk_ok(p: Vector3) -> bool:
	return nav.walkable(p.x, p.z) and not nav.hurts(p.x, p.z)


## A stone the thermal technique would pick to heat right now, within r (cold, light, in front).
func meltable(r: float) -> MatBody:
	var b := _offered_body(Sim.Element.FIRE, ["heat"], r)
	return b if b != null and b.is_stone() and b.mass <= 26.0 and b.attack_id == 0 else null


## A hot one whose heat it would draw.
func hot_rock(r: float) -> MatBody:
	return _offered_body(Sim.Element.FIRE, ["drain"], r)


# --- the loaded wind (Gale)

## Light loose stones from which a cyclone would reach the foe: [stone, where to stand so that it lies in between], or empty.
func litter(foe: ActorState) -> Array:
	var light := ActAir.OPEN_WIND_MASS if me.boons.has("open_wind") else ActAir.LIGHT_MASS
	var best := []
	var bd := LADEN_STEPS
	for b in w.bodies:
		if not b.alive or b.form != Sim.Form.CHUNK or not b.is_stone() or b.controller >= 0 or b.attack_id != 0 or b.mass > light or not b.on_ground or absf(b.pos.y - me.pos.y) > 1.0:
			continue
		var out := Vector3(b.pos.x - foe.pos.x, 0.0, b.pos.z - foe.pos.z)
		if out.length() < 1.2 or out.length() > float(Moves.DEFS.air_attack.heavy_range) - LADEN_BACK:
			continue
		var spot := foe.pos + out.normalized() * (out.length() + LADEN_BACK)
		spot.y = me.pos.y
		var d := me.pos.distance_to(spot)
		if d < bd:
			bd = d
			best = [b, spot]
	return best


## Before the wind is called: over to where a stone lies between them and the foe. True while there is somewhere to go.
func walk_behind_litter(foe: ActorState) -> bool:
	if plan != "cyclone" or _errands > 0 or rng.randf() >= float(cfg.get("laden", 0.0)):
		return false
	var l := litter(foe)
	if l.is_empty() or me.pos.distance_to(l[1]) < 1.0 or not walk_ok(l[1]):
		return false
	errand = l[1]
	errand_body = l[0].id
	return true


# --- the fires of the court (Hearth)

## Cold hands and room to breathe: heat out of a fire. The other side's fire within reach: out with it.
func _tend_fires(foe: ActorState, dist: float) -> bool:
	if _douses_a_draw(foe):
		return true
	if w.fires.is_empty() or _t - _hearth_t < HEARTH_EVERY or _t < _started + 3.0 or me.focus < 20.0 or foe.stun > 0.0:
		return false
	if float(cfg.get("hearth", 0.0)) > 0.0 and me.has("heat_draw") and me.heat_reserve < HEARTH_COLD and dist > HEARTH_AWAY:
		return _go_to_fire(Sim.Element.FIRE, float(cfg.hearth), Hearth.REACH - 0.8, me.pos, 1.6)
	if float(cfg.get("douse", 0.0)) > 0.0 and foe.element == Sim.Element.FIRE and foe.has("heat_draw") and _has_water() and dist > DOUSE_ROOM:
		return _go_to_fire(Sim.Element.WATER, float(cfg.douse), Hearth.REACH, foe.pos, 0.45, DOUSE_STEPS)
	return false


## Their hands are in a fire, for everybody to see: Water puts it out under them, once it has understood.
func _douses_a_draw(foe: ActorState) -> bool:
	if float(cfg.get("douse", 0.0)) <= 0.0 or foe.action == null or foe.action.id != "fire_tech" or String(foe.action.data.get("mode", "")) != "DRAW" \
			or not foe.action.data.has("fire"):
		return false
	var key := "draws%d" % foe.action.attack_id
	if not _perceived(key) or _decided.has(key) or _t - _hearth_t < DOUSE_AGAIN or not _has_water() or me.focus < 14.0:
		return false
	_decided[key] = "douse" if rng.randf() < float(cfg.douse) else "skip"
	return _decided[key] == "douse" and _go_to_fire(Sim.Element.WATER, 1.0, Hearth.REACH, foe.action.data.at, 0.35, DOUSE_STEPS)


## Enough for one throw, on the skin or out of the pool.
func _has_water() -> bool:
	return me.water_carried >= 3.0 or pool_distance() < 6.0


## The burning fire nearest to `near`: taken in hand from here when it is in reach, walked to when it is a few steps away.
func _go_to_fire(el: int, fond: float, reach: float, near: Vector3, secs: float, steps := HEARTH_STEPS) -> bool:
	var best := {}
	var there := Vector3.ZERO
	var bd := INF
	for f in w.fires:
		if not f.lit:
			continue
		for p: Vector3 in f.mouths:
			var d := Vector2(p.x - near.x, p.z - near.z).length()
			if d < bd:
				bd = d
				best = f
				there = p
	if best.is_empty():
		return false
	var far := me.chest().distance_to(there)
	if far > reach + steps:
		return false
	var on := Vector3(there.x - me.pos.x, 0.0, there.z - me.pos.z).normalized()
	if el == Sim.Element.WATER and far > reach and fond < 1.0 and on.dot((near - me.pos).normalized()) < DOUSE_ASIDE:
		return false                          # out of the way: not worth turning one's side to them
	_hearth_t = _t
	if rng.randf() >= fond:
		if el == Sim.Element.WATER:
			_hearth_t += RIDE_THINK - HEARTH_EVERY         # it costs little: the thought comes again soon
		return false                          # not this time: the thought comes again when the clock has run
	var m := Hearth.mouth(w, me, best, Vector3.ZERO, reach)
	if m.is_empty():
		if _hearth_walked:
			_hearth_walked = false
			return false
		_hearth_walked = true
		errand = me.pos + on * maxf(far - reach + 0.8, 1.2)
		if not walk_ok(errand):
			errand = Vector3(INF, 0, 0)
			return false
		_errand_t = 2.0
		_hearth_t = _t - HEARTH_EVERY        # and then it is in reach
		return true
	if el == Sim.Element.FIRE and int(offered(el, Vector3(m.at.x - me.pos.x, 0.0, m.at.z - me.pos.z).normalized()).get("fire", -1)) != int(best.id):
		return false                          # a stone in the way: the hands would go to that one
	if not hold_technique(el, -1, secs):
		return false
	_hearth = int(best.id)
	_hearth_walked = false
	_point_at_fire()
	_count("hearth" if el == Sim.Element.FIRE else "douse")
	return true


func _point_at_fire() -> void:
	# Until the water has left the hands: what is let go early still takes a moment to gather.
	if _hold != "tech" and not intent.tech_released and (me.action == null or me.action.id != "water_tech" or me.action.phase != ActionInst.P.CHANNEL):
		_hearth = -1
		return
	var f := Hearth.get_fire(w, _hearth)
	var m := Hearth.mouth(w, me, f, Vector3.ZERO, Hearth.REACH + 1.0) if not f.is_empty() else {}
	if m.is_empty():
		_hearth = -1
		return
	intent.aim_dir = Vector3(m.at.x - me.pos.x, 0.0, m.at.z - me.pos.z).normalized()
	intent.aim_active = true


func _start_draw(b: MatBody) -> void:
	debug_state = "draw"
	_draw_floor = 700.0
	_hold_tech(b.id, 4.0)
	_hold_draw = true
	if me.element != Sim.Element.FIRE:
		intent.element_select = Sim.Element.FIRE
		_pending_press = "tech"
	else:
		_press("tech")


func _hold_tech(body_id: int, secs: float) -> void:
	## Hold the technique button; _continue_holds re-presses until the action really starts.
	_hold = "tech"
	_hold_body = body_id
	_hold_start = _t
	_hold_until = _t + secs
	_hold_started = false
	_hold_from = me.action
	_hold_draw = false
	_catching = false
	_through = -1


## With a stone in hand and another lying within this many degrees of the way to them, one can be thrown at them with the other.
const THROUGH := 15.0


func aim_through(foe: ActorState, but: int) -> void:
	if rng.randf() >= float(cfg.get("through", 0.0)):
		return
	var to := foe.pos - me.pos
	to.y = 0.0
	var o := Clash.lying(w, me, to.normalized(), THROUGH, to.length() - 1.5, but)
	if o != null:
		_through = o.id
		_count("through")


func _aim_through(act: ActionInst) -> void:
	var o := w.get_body(_through)
	var mine := w.held(me)
	if o == null or not o.alive or o.controller >= 0 or o.vel.length() > 1.0 or act.phase != ActionInst.P.CHANNEL:
		return
	if mine != null and mine.id != _through:
		intent.aim_dir = Vector3(o.pos.x - me.pos.x, 0.0, o.pos.z - me.pos.z).normalized()
		intent.aim_active = true


# ------------------------------------------------------------------ opportunities / offense

func _opportunities(foe: ActorState) -> bool:
	# Foe holding molten material near us: maybe draw its heat (contest the conversion).
	# The chance is rolled once per hold (the foe's action instance), not every tick.
	var held := w.get_body(foe.held_body)
	var act := foe.action
	if held != null and act != null and act.id != "pour" and held.is_stone() and held.liquid > 0.3 and me.has("heat_draw") and cfg.elements.has(Sim.Element.FIRE):
		var key := "molten%d:%d" % [held.id, act.attack_id]
		if _perceived(key) and not _decided.has(key) and me.pos.distance_to(held.pos) < 8.5:
			_decided[key] = "draw" if rng.randf() < float(cfg.counter) * 0.35 else "skip"
			if _decided[key] == "draw":
				return _act_on("draw", held)
	return false


func _offense(foe: ActorState) -> void:
	var drill: String = cfg.drill
	var dist := me.pos.distance_to(foe.pos)
	if _t < _next_attack or me.action != null:
		return
	if not w.arena.has_los(me.chest(), foe.chest()):
		# Behind cover: don't throw into it (_move_tactical steps out); a guard wall doesn't count.
		_next_attack = _t + 0.3
		return
	var interval := float(cfg.interval) if drill != "" else lerpf(3.2, 1.1, float(cfg.aggression))
	_next_attack = _t + interval * rng.randf_range(0.8, 1.25)
	if drill == "stone_rain":
		_switch_then(Sim.Element.EARTH, "attack")
		_hold = "attack"
		_hold_until = _t + (0.6 if rng.randf() < 0.25 else 0.05)
		return
	if drill == "seize":
		var loose := _nearest_loose(9.0)
		if loose != null:
			debug_state = "seize"
			if _switch_then(Sim.Element.EARTH, "tech"):
				_hold_tech(loose.id, 0.9)
		return
	if drill == "lightning" and me.has("lightning"):
		_switch_then(Sim.Element.FIRE, "attack")
		_hold = "attack"
		_hold_until = _t + 0.85
		return
	# Free sparring: pick by range and resources.
	var hot := _nearby_rock()
	if hot != null and cfg.elements.has(Sim.Element.EARTH) and rng.randf() < 0.6:
		debug_state = "seize rock"
		if _switch_then(Sim.Element.EARTH, "tech"):
			_hold_tech(hot.id, 0.75)
		return
	if dist < 4.2 and cfg.elements.has(Sim.Element.FIRE) and me.focus > 8.0:
		debug_state = "flare"
		_switch_then(Sim.Element.FIRE, "attack")
		_hold = "attack"
		_hold_until = _t + (0.5 if rng.randf() < 0.3 else 0.05)
		return
	if cfg.elements.has(Sim.Element.EARTH) and me.focus > 10.0:
		debug_state = "stone"
		_switch_then(Sim.Element.EARTH, "attack")
		_hold = "attack"
		_hold_until = _t + (0.65 if rng.randf() < 0.25 * float(cfg.aggression) + 0.1 else 0.05)
		return
	if cfg.elements.has(Sim.Element.WATER) and me.water_carried > 2.0:
		_switch_then(Sim.Element.WATER, "attack")
		_hold = "attack"
		_hold_until = _t + 0.05
	elif cfg.elements.has(Sim.Element.AIR):
		_switch_then(Sim.Element.AIR, "attack")
		_hold = "attack"
		_hold_until = _t + 0.05


func _nearest_loose(r: float) -> MatBody:
	var best: MatBody = null
	for b in w.bodies:
		if b.alive and b.is_stone() and b.controller != me.id and b.attack_id == 0 and b.form == Sim.Form.CHUNK and b.mass <= me.max_control_mass:
			var d := me.pos.distance_to(b.pos)
			if d < r and (best == null or d < me.pos.distance_to(best.pos)):
				best = b
	return best


func _nearby_rock() -> MatBody:
	for b in w.bodies:
		if b.alive and b.is_stone() and b.controller < 0 and b.attack_id == 0 and b.on_ground and b.phase == Sim.Phase.SOLID \
				and b.form == Sim.Form.CHUNK and b.mass <= me.max_control_mass and me.pos.distance_to(b.pos) < 6.5:
			var to := b.pos - me.pos
			to.y = 0
			if to.normalized().dot(me.forward()) > 0.3:
				return b
	return null


# ------------------------------------------------------------------ footwork

## Distance band to stand at: the plan's own range when a strike is due, else the preferred one.
func _band() -> Vector2:
	if not cfg.has("plays"):
		var ag := float(cfg.aggression)
		return Vector2(6.5 - 2.0 * ag, 11.0 - 2.0 * ag)
	var pref: Array = cfg.range
	var band := Vector2(float(pref[0]), float(pref[1]))
	if plan != "" and _t > _next_attack - 0.5:
		var r := _range_of(plan)
		if _run_in:
			r = [float(r[0]) + RUN_IN, float(r[1]) + RUN_IN]
		# Step just inside the play's range: near its far edge when closing, its near edge when backing off.
		if band.x > float(r[1]) - 0.4:
			band = Vector2(maxf(float(r[0]), float(r[1]) - 1.6), float(r[1]) - 0.4)
		elif band.y < float(r[0]) + 0.4:
			band = Vector2(float(r[0]) + 0.4, float(r[0]) + 2.0)
		else:
			# Both agree on part of the way: that part. (Without this a flare was planned from where it can't reach, and
			# they stood there until the plan had gone stale.)
			var near := maxf(band.x, float(r[0]) + 0.4)
			band = Vector2(minf(near, float(r[1]) - 0.9), minf(band.y, float(r[1]) - 0.4))
	return band


## Footwork: hold the right distance, circle with intent, keep the foe in sight, stay on good ground.
## amount scales the stick (0 = stand still). Walking gaits keep facing the foe; it only runs to
## close a real gap or to get out of trouble.
func _move_tactical(foe: ActorState, amount: float) -> void:
	if foe == null or amount <= 0.0:
		return
	var out := nav.escape()
	if out != Vector3.ZERO:
		intent.move = out            # standing in something that hurts beats everything else
		return
	if errand.x != INF:
		_errand_t -= Sim.DT
		nav.allow_wet = cfg.elements.has(Sim.Element.WATER) and plan != "bridge"
		var there := Vector2(errand.x - me.pos.x, errand.z - me.pos.z).length() < (0.3 if plan == "bridge" or _crossing else 1.0)
		var hv := nav.toward(errand)
		nav.allow_wet = false
		if _crossing and me.in_water and me.pos.distance_to(errand) > AiPlays.LAST_STEP + AiPlays.LAND + 0.3:
			there = true             # the ice has gone from under it
		if there or _errand_t <= 0.0:
			errand = Vector3(INF, 0, 0)
			_crossing = false
		else:
			intent.move = hv * minf(1.0, amount * 1.2)
			return
	var to := foe.pos - me.pos
	to.y = 0
	var dist := to.length()
	if dist < 0.01:
		return
	var dir := to / dist
	var across := dir.cross(Vector3.UP)
	var band := _band()
	# Cover between us (arena geometry, not guard walls): side-step toward whichever side
	# regains sight and don't flip strafe until it does; pushing toward the foe only grinds into the wall.
	var blind := not w.arena.has_los(me.chest(), foe.chest())
	if blind:
		if cfg.has("plays") and me.action == null and _next_attack - _t < AT_COVER and AiPlays.for_cover(self, foe, dist) != "":
			return                   # what they hide behind comes down: planted, so that it can be seen coming
		var pos_ok := w.arena.has_los(me.chest() + across * 2.0, foe.chest())
		if pos_ok != w.arena.has_los(me.chest() - across * 2.0, foe.chest()):
			_strafe = 1.0 if pos_ok else -1.0
			intent.move = nav.steer(across * _strafe) * amount * 0.95
		else:
			intent.move = nav.steer(nav.toward(foe.pos)) * amount * 0.95   # deep behind cover: walk round it
		return
	_choose_footwork(across, dist, band)
	# Backed into a corner of the court: out of it, along the wall that leads away from them.
	var c := nav.corner(me.pos)
	if c != Vector2.ZERO and dist < 9.0 and cfg.has("plays"):
		intent.move = nav.steer(nav.toward(nav.out_of_corner(c, foe.pos))) * 0.95 * amount
		return
	var want := Vector3.ZERO
	var gait := 0.55
	var side := across * _strafe
	# Hysteresis on both edges of the band: once closing (or backing off), finish the job.
	var slack := minf(0.5, (band.y - band.x) * 0.3)
	if dist > band.y:
		_gap = 1
	elif dist < band.x:
		_gap = -1
	elif (_gap > 0 and dist < band.y - slack) or (_gap < 0 and dist > band.x + slack):
		_gap = 0
	if _gap > 0:
		if dist > RIDE_FROM.x and dist < RIDE_FROM.y and dist > _ride_stop() + (4.5 if me.element == Sim.Element.AIR else 2.5) and amount >= 1.0 and _hold == "" and _pending_press == "" and me.action == null and _t >= _open_until:
			var way := _ride_at(foe)
			if _rides(way):
				intent.move = way
				_press("evade")
				_start_ride(Vector3.ZERO, 1.4)
				return
		want = nav.toward(foe.pos) + side * 0.35
		# Run to close a real gap, or when a strike is due and strolling isn't getting us there.
		var due := plan != "" and _t > _next_attack - 0.5 and (float(cfg.get("risk", 0.0)) >= 0.5 or _plan_t > 1.2)
		gait = 0.95 if dist > band.y + 1.2 or due else 0.58
	elif _gap < 0:
		want = -dir + side * 0.45
		if nav.room(want, 2.5) < 2.2 or nav.corner(me.pos + want.normalized() * 2.5) != Vector2.ZERO:
			want = side - dir * 0.2    # backed up against something: slide out along it
			if nav.room(want, 2.5) < 1.5:
				_strafe = -_strafe
				want = -side - dir * 0.2
		gait = 0.95 if dist < band.x - 1.8 else 0.58
		if float(cfg.get("mercy", 0.0)) > 0.0:
			gait = 0.42                # Relaxed: whoever comes for them gets there
	else:
		match _foot:
			"circle":
				want = side
			"in":
				want = side * 0.7 + dir * 0.7
			"out":
				want = side * 0.7 - dir * 0.7
			_:
				return                 # stand and watch
	want = nav.steer(want.normalized())
	intent.move = want.limit_length(1.0) * gait * amount


## At them, with the stick right over: a strike on the run.
func _charge_in(foe: ActorState) -> void:
	if foe == null:
		return
	var to := foe.pos - me.pos
	to.y = 0.0
	if to.length() > 1.4:
		intent.move = nav.steer(nav.toward(foe.pos))


## Changes mood every second or two: circling, drifting in or out, or planting the feet. Direction
## only flips with the mood, or when the chosen side runs out of floor.
func _choose_footwork(across: Vector3, dist: float, band: Vector2) -> void:
	_strafe_t -= Sim.DT
	_foot_t -= Sim.DT
	if _foot_t <= 0.0:
		var restless := float(cfg.get("restless", 0.75))
		var r := rng.randf()
		if r > restless:
			_foot = "hold"
			_foot_t = rng.randf_range(0.5, 1.3)
		else:
			var mid := (band.x + band.y) * 0.5
			_foot = "circle" if rng.randf() < 0.55 else ("in" if dist > mid else "out")
			_foot_t = rng.randf_range(1.0, 2.4)
			if rng.randf() < 0.35:
				_strafe = -_strafe
				_strafe_t = 1.2
	if _strafe_t <= 0.0 and nav.room(across * _strafe, 2.0) < 1.6 and nav.room(across * -_strafe, 2.0) > 1.6:
		_strafe = -_strafe
		_strafe_t = 1.5


## Airborne on an updraft: swing round the foe instead of hanging in front of them.
func _fly(foe: ActorState) -> void:
	if foe == null:
		return
	var to := foe.pos - me.pos
	to.y = 0.0
	if to.length() < 0.1:
		return
	var dir := to.normalized()
	var v := dir.cross(Vector3.UP) * fly_side + dir * clampf((to.length() - 4.0) * 0.4, -0.8, 0.8)
	intent.move = v.normalized()
