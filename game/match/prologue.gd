class_name Prologue
extends RefCounted
## The first minute of a new save: the storm over the Cistern, the Warden, and a player who knows one thing. He throws a
## stone, they catch it, it melts in their hands, they pour it. He goes over the first wave. The second catches him with the next stone
## in his hands and throws him back off the platform. The third he stops in front of his feet by drawing the heat out of it, and his bolt puts
## them down.
##
## Pure rules, no scene tree: GameActivity asks for his intent and filters the player's once per tick, tests drive it the same
## way. The simulation decides everything that happens. What is staged is only when he acts, and that nothing but the
## technique answers. The player comes to it with little health left (the scenario's "health"), so that one bolt is enough.
##
## However it goes it ends: a stone nobody catches strikes them and lies there to be picked up. He waits for PATIENCE_S at the most
## and throws another, past their shoulder when they could not take a second one. After THROWS stones, or when the hands never let go,
## the bolt comes.
##
## Every wave leaves its crust on the line between the two. He never stays behind it: he glides aside over the first and walks
## over to the other side after the second (SPOTS), so that the stone he lifts next is there to be seen.

const ID := "prologue"
const LIFT_S := 1.9                # the first stone hangs in the air in front of him this long ...
const LIFT_AGAIN_S := 1.1          # ... a later one this long
const PATIENCE_S := 4.6            # he waits this long for hands that do nothing
const HELD_S := 8.0                # ... and for hands that do not let go
const LOST_S := 1.6                # ... a stone that is past them and out of their reach
const THROWS := 5
const SPARE := 14.0                # health a player must have left before he throws again: a stone takes 13, and the end is the bolt's
const PASSES := 2                  # ... but the first ones he throws in any case, at somebody hurt just past the shoulder
const WIDE := 0.26                 # rad off the line for that
const COOL_S := 3.0                # what lies there hot would be in the way of the next one: he takes its heat first
const REACH := 6.4                 # m: held already, the technique goes out to a stone this near (it takes a moment to grip)
const OVER_AT := 3.4               # m: he rises before the first wave when it is this near
const SPOTS: Array[Vector3] = [Vector3(0, 0, -4.0), Vector3(2.2, 0, -4.0), Vector3(-2.2, 0, -4.0)]      # where he lifts a stone after so many waves
const ASIDE_S := 1.8               # and takes this long to get there at the most
const REST_S := 1.1                # the wave has set in front of him
const CHARGE_S := 1.25             # the crackle before the bolt
const DOWN_S := 3.8                # the player lies there
const BOWS_AT := 1.3               # ... and he lowers his hands
const SLOW_FLIGHT: Array[float] = [0.30, 0.48, 0.70]      # pace while a stone comes and nothing answers it yet: the first, second, third time
const SLOW_MELT: Array[float] = [0.4, 0.5, 0.6]           # ... and while the stone melts: the first time long enough to read and to see it
const SLOW_HIT := 0.7              # ... and while the second wave is on its way
const SLOW_WAVE := 0.55            # ... and while he stops the third

const LANDS := 2                   # the wave that reaches him ...
const STOPPED := 3                 # ... and the one he stops
const UP_S := 0.45                 # has caught himself, a moment before he goes on
const DOWN_AT_MOST := 6.0

var phase := "told"                # told, aside, lift, flight, melt, guard, cool, wave, hurt, up, rest, charge, down, over
var t := 0.0                       # seconds in this phase
var total := 0.0
var poured := 0                    # waves the player has sent
var throws := 0
var caught := false
var missed := false                # his stone went by unanswered and lies there now
var molten := false                # what the player holds has melted

var _stone := -1                   # the stone he has thrown last
var _wave := -1
var _hold := false                 # the player's technique, as it is passed on
var _aired := false
var _full := 0.0


static func scenario() -> Dictionary:
	return {"id": ID, "group": "Prologue", "title": "The Cistern", "arena": "cistern", "theme": "storm", "rival": "warden", "lesson_element": 2,
		"subtitle": "The night it began.", "objective": "",
		"player": {"element": 2, "kit": {"magma": true}, "pos": Vector3(0, 0.22, 4.0), "health": 20.0},
		"opponent": {"kit": {"heat_draw": true, "lightning": true, "glide": true}, "elements": [1, 2, 0, 3], "name": "Warden", "pos": Vector3(0, 0.22, -4.0), "ai": {"drill": "none"}},
		"steps": [{"text": "Catch his stone", "hint": "Hold the technique"}, {"text": "Keep holding", "hint": "It melts in your hands"},
			{"text": "Let go", "hint": "Pour it back at him"}]}


func _enter(p: String) -> void:
	phase = p
	t = 0.0


## The words and the one button are there: from the first stone in the air until the first wave is poured.
func teaching() -> bool:
	return poured == 0 and phase in ["lift", "flight", "melt", "guard"]


## The stone that went by and can be picked up now, null while there is none.
func lying(w: CombatWorld, p: ActorState) -> MatBody:
	return _nearest(w, p) if missed and phase in ["flight", "aside", "lift"] else null


## The technique is there to be used (it stays for the second stone, without words).
func hands_free() -> bool:
	return phase in ["lift", "flight", "melt", "guard"]


## Which of the three lines is up: what is in the player's hands decides it, so a stone that is lost begins again with the first.
func step(w: CombatWorld, p: ActorState) -> int:
	if poured > 0:
		return 2
	var b := w.held(p)
	return 0 if b == null else (2 if b.phase == Sim.Phase.MOLTEN else 1)


## Hands for a film: they catch late enough to be seen catching, and enjoy the glow for a moment.
func shown_hands(w: CombatWorld, p: ActorState) -> bool:
	var b := w.held(p)
	_full = _full + Sim.DT if b != null and b.phase == Sim.Phase.MOLTEN else 0.0
	return (phase == "flight" and t > 0.12 or phase == "melt") and _full < 0.9


func over() -> bool:
	return phase == "over"


## How fast the picture runs now: 1 is full pace.
func pace(p: ActorState) -> float:
	if phase == "flight" and p.action == null and p.stun <= 0.0 and not missed and t < 0.7:
		return SLOW_FLIGHT[mini(poured, SLOW_FLIGHT.size() - 1)]
	if phase == "melt" and not molten and t < 0.75:
		return SLOW_MELT[mini(poured, SLOW_MELT.size() - 1)]
	if phase == "wave" and poured >= LANDS:
		return SLOW_WAVE if poured >= STOPPED else SLOW_HIT
	return 1.0


## The player's hands: nothing but the technique, and a button that is down already closes when there is something to close on.
func filter(w: CombatWorld, p: ActorState, it: ActorIntent) -> ActorIntent:
	var out := ActorIntent.new()
	out.aim_dir = it.aim_dir
	var held := it.tech_held and hands_free()
	var starting := false
	if held and not _hold and p.action == null and p.stun <= 0.0 and _in_reach(w, p):
		starting = true
		_hold = true
	elif not held:
		out.tech_released = _hold
		_hold = false
	elif _hold and p.action == null and p.buffered == "":
		_hold = false                  # it came to nothing: again, as soon as there is something
	out.tech_pressed = starting
	out.tech_held = _hold
	return out


func _in_reach(w: CombatWorld, p: ActorState) -> bool:
	return _nearest(w, p) != null


func _nearest(w: CombatWorld, p: ActorState) -> MatBody:
	var best: MatBody = null
	var gap := INF
	for b in w.bodies:
		if b.alive and b.is_stone() and b.form == Sim.Form.CHUNK and b.controller < 0:
			var d := p.chest().distance_to(b.pos)
			if d < (REACH if b.attack_id != 0 else 4.4) and d < gap:
				best = b
				gap = d
	return best


## His intent for this tick.
func act(w: CombatWorld, me: ActorState, p: ActorState) -> ActorIntent:
	var it := ActorIntent.new()
	var wave := w.get_body(_wave)
	match phase:
		"lift":
			_choose(it, me, Sim.Element.EARTH)
			it.tech_pressed = me.action == null and me.element == Sim.Element.EARTH
			it.tech_held = true
			it.aim_dir = _past(me, p)
		"flight":
			it.aim_dir = _past(me, p) if t < Sim.DT * 3.0 else Vector3.ZERO      # it leaves his hands on the first of these ticks
		"aside":
			_choose(it, me, Sim.Element.EARTH)
			it.move = _to_spot(me)
		"cool":
			_choose(it, me, Sim.Element.FIRE)
			var hot := _in_the_way(w, me, p)
			if hot != null:
				it.tech_pressed = me.action == null and me.element == Sim.Element.FIRE
				it.tech_held = true
				it.aim_dir = _to(me, hot.pos)
		"melt":
			it.tech_cancel = w.held(me) != null        # they took one that lay there: he puts his own down and watches
			_choose(it, me, Sim.Element.AIR if poured + 1 < LANDS else (Sim.Element.EARTH if poured + 1 == LANDS else Sim.Element.FIRE))
		"guard":
			_choose(it, me, Sim.Element.AIR)
			it.guard_pressed = me.action == null
			it.guard_held = true
		"wave":
			if poured == LANDS:
				_choose(it, me, Sim.Element.EARTH)            # already at the next stone, and both hands full
				it.tech_pressed = me.action == null and me.element == Sim.Element.EARTH
				it.tech_held = true
			elif wave == null or not wave.alive or wave.form != Sim.Form.WAVE:
				pass
			elif poured < LANDS:
				var gap := Vector2(wave.pos.x - me.pos.x, wave.pos.z - me.pos.z).length()
				if not _aired and gap < OVER_AT:
					_aired = true
					it.tech_pressed = true
				it.tech_held = _aired and gap < OVER_AT + 1.0
				if _aired:
					it.move = _to_spot(me)
			else:
				it.tech_pressed = me.action == null and me.pos.distance_to(wave.pos) < float(Moves.DEFS.fire_tech.draw_range)
				it.tech_held = true
		"rest", "charge":
			_choose(it, me, Sim.Element.FIRE)
			it.aim_dir = _to(me, p.pos)
			it.attack_pressed = phase == "charge" and me.action == null and t < Sim.DT * 3.0
			it.attack_held = phase == "charge" and t < CHARGE_S
	it.aim_active = it.aim_dir != Vector3.ZERO
	return it if p.health > 0.0 else ActorIntent.new()


## Where he aims: ZERO is straight at them.
func _past(me: ActorState, p: ActorState) -> Vector3:
	return _to(me, p.pos).rotated(Vector3.UP, WIDE) if p.health < SPARE else Vector3.ZERO


## Towards the place he lifts the next stone from, slower on the last step; ZERO when he is there.
func _to_spot(me: ActorState) -> Vector3:
	var to := SPOTS[mini(poured, SPOTS.size() - 1)] - me.pos
	to.y = 0.0
	return Vector3.ZERO if to.length() < 0.25 else to.limit_length(1.0)


static func _to(me: ActorState, at: Vector3) -> Vector3:
	return Vector3(at.x - me.pos.x, 0.0, at.z - me.pos.z).normalized()


## A hot stone that the player's hands would go for instead of the next one: their technique takes the hottest thing first.
func _in_the_way(w: CombatWorld, me: ActorState, p: ActorState) -> MatBody:
	for b in w.bodies:
		if b.alive and b.is_stone() and b.controller < 0 and (b.liquid > 0.0 or b.temp >= Sim.HOT_ROCK_C) and b.pos.distance_to(p.pos) < float(Moves.DEFS.fire_tech.draw_range) + 0.5 \
				and b.pos.distance_to(me.pos) < float(Moves.DEFS.fire_tech.draw_range):
			return b
	return null


static func _choose(it: ActorIntent, me: ActorState, el: int) -> void:
	if me.element != el:
		it.element_select = el


## After the step, with its events. `told`: the line over the court is still up.
func tick(w: CombatWorld, me: ActorState, p: ActorState, evs: Array[Dictionary], told: bool) -> void:
	t += Sim.DT
	total += Sim.DT
	var had := w.held(p)
	molten = had != null and had.phase == Sim.Phase.MOLTEN
	for e in evs:
		match String(e.type):
			"launch":
				if e.get("actor", -1) == me.id:
					_stone = int(e.body)
				elif e.get("actor", -1) == p.id and String(e.get("kind", "")) == "hot_stone":
					_enter("guard")            # let go too early: a hot stone flies at him, and he turns it aside
			"control_won":
				if e.get("actor", -1) == p.id:
					caught = true
					missed = false
					_enter("melt")
			"transform":
				if e.get("to", "") == "wave":
					poured += 1
					_wave = int(e.body)
					_enter("wave")
			"hit":
				if phase == "wave" and poured == LANDS and e.get("actor", -1) == me.id:
					_enter("hurt")
	if p.health <= 0.0 and not phase in ["down", "over"]:
		_enter("down")
	match phase:
		"told":
			if not told and t > 0.5:
				_enter("lift")
		"aside":
			if _to_spot(me) == Vector3.ZERO and me.vel.length() < 1.0 or t >= ASIDE_S:
				_enter("lift")
		"lift":
			missed = missed and _in_reach(w, p)        # he may take back the one that lay there
			if t >= (LIFT_S if throws == 0 else LIFT_AGAIN_S) and w.held(me) != null:
				throws += 1
				missed = false
				_enter("flight")               # and with it the button is let go
		"flight":
			var b := w.get_body(_stone)
			missed = _in_reach(w, p) and (missed or b != null and b.alive and b.controller < 0 and t > 0.4 and b.vel.length() < 1.5)
			if t >= (PATIENCE_S if _in_reach(w, p) else LOST_S) and p.action == null:
				_next(w, me, p)
		"melt":
			if w.held(p) == null and p.action == null:
				_enter("flight")               # lost it: it lies there
			elif t >= HELD_S:
				_enter("charge")
		"guard":
			if t >= 1.4:
				_next(w, me, p)
		"cool":
			if t >= COOL_S or _in_the_way(w, me, p) == null and me.action == null:
				_again(p)
		"wave":
			var b := w.get_body(_wave)
			if b == null or not b.alive or b.form != Sim.Form.WAVE or t > 6.0:
				if poured >= STOPPED:
					_enter("rest")
				elif me.grounded and me.stun <= 0.0 and (me.action == null or w.held(me) != null):
					_next(w, me, p)
		"hurt":
			if t >= UP_S and me.stun <= 0.0 and me.grounded and me.action == null or t >= DOWN_AT_MOST:
				_enter("up")
		"up":
			if t >= UP_S:
				_next(w, me, p)
		"rest":
			if t >= REST_S:
				_enter("charge")
		"charge":
			if t >= CHARGE_S + 2.5:
				_enter("rest")                 # something was in the way: once more
		"down":
			if t >= DOWN_S:
				_enter("over")


func _next(w: CombatWorld, me: ActorState, p: ActorState) -> void:
	if _throws_again(p) and _in_the_way(w, me, p) != null:
		_enter("cool")
	else:
		_again(p)


func _again(p: ActorState) -> void:
	_enter("aside" if _throws_again(p) else "rest")


func _throws_again(p: ActorState) -> bool:
	return throws < (THROWS if p.health >= SPARE else PASSES)
