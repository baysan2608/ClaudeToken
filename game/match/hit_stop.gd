class_name HitStop
extends RefCounted
## Weight on contact: Game holds the simulation for a few ticks on heavy hits and perfect deflects.
## The simulation itself is untouched (it runs the same ticks with the same inputs, only later), so
## results are identical with or without it. Input is still read every tick: frames that arrive while
## the world is held are queued so no press, release or tap is ever lost and their order is kept.

const MAX_FREEZE := 5
const GAP := 14                  # ticks between freezes: flurries stay fluid ...
const STRONGER := 2              # ... but a contact worth this many ticks more than the last hold needn't wait for it
const FROM := 0.2                # Impact.power below this is a brush: a splinter, a burn, spray
const LEAST := 2                 # a clean blow you give or take holds this long at least: one tick can't be felt

const GUARD_WHOLE := 0.8         # a blow of this strength on a guard holds two ticks, the other heavy ones one

var strength := 1.0              # 0..1; 0 = off (also set to 0 for reduced motion)
var held := false                # the current physics tick is held (GameActivity freezes the views)

var _freeze := 0
var _cool := 0
var _last := 0                   # ticks the last hold was worth, at full strength
var _queue: Array[InputFrame] = []


## Look at this tick's events and decide whether they deserve weight. player_id: contacts that do not
## involve the player get less.
func feel(evs: Array[Dictionary], player_id: int) -> void:
	if strength <= 0.0:
		return
	var want := 0
	var best := false            # the player turned a blow with a perfect guard: that is always felt, whatever came just before
	for e in evs:
		var mine: bool = int(e.get("actor", -1)) == player_id or int(e.get("attacker", -1)) == player_id
		best = best or String(e.type) in ["perfect_deflect", "lightning_redirect"] and int(e.get("actor", -1)) == player_id
		if String(e.type) == "block":
			want = maxi(want, guard_ticks(Impact.full(e)) if mine else 0)
			continue
		want = maxi(want, ticks(Impact.power(e) * (1.0 if mine else 0.7)))      # a blow from FROM up: LEAST at least
	if want > 0 and (best or _cool <= 0 and _freeze <= 0 or want >= _last + STRONGER):
		_freeze = maxi(_freeze, mini(MAX_FREEZE, int(round(want * strength))))
		_cool = GAP
		_last = want


## Ticks a contact of this strength (Impact.power) holds the world: nothing for a brush, MAX_FREEZE for the worst.
static func ticks(power: float) -> int:
	return clampi(LEAST + int(round((power - 0.24) * 4.4)), LEAST, MAX_FREEZE) if power >= FROM else 0


## The same for a guard, by what the blow would have been worth without it: only the heavy ones, and never as long as a hit.
static func guard_ticks(full: float) -> int:
	return 0 if full < Impact.big_from() else 2 if full >= GUARD_WHOLE else 1


## The world stands still for `n` ticks, whatever was before (a knockout). Nothing when hit-stop is off.
func knock(n: int) -> void:
	if strength > 0.0:
		_freeze = maxi(_freeze, maxi(MAX_FREEZE, int(round(n * strength))))
		_cool = GAP
		_last = MAX_FREEZE


## True while the world is held or about to be.
func busy() -> bool:
	return held or _freeze > 0


func clear() -> void:
	_freeze = 0
	_cool = 0
	_last = 0
	held = false
	_queue.clear()


## Call once per physics tick before stepping. True = do not step this tick.
func holding() -> bool:
	_cool -= 1
	held = _freeze > 0
	if held:
		_freeze -= 1
	return held


## Queue a frame read while the world is held.
func keep(f: InputFrame) -> void:
	if not _queue.is_empty() and _can_merge(_queue[-1], f):
		_merge(_queue[-1], f)
		return
	var c := InputFrame.new()
	c.copy_from(f)
	c.cam_delta = Vector2.ZERO    # the camera already used it
	_queue.append(c)


## The frame to simulate now: `f` itself, or the oldest queued one with f folded in behind it.
func take(f: InputFrame) -> InputFrame:
	if _queue.is_empty():
		return f
	var look := f.cam_delta
	keep(f)
	var out: InputFrame = _queue.pop_front()
	out.cam_delta = look          # looking around is never queued: it belongs to now
	return out


## Folding keeps order: a frame that starts a new press can't join one that already pressed or
## released that button, and a cancel or element switch keeps its place.
static func _can_merge(a: InputFrame, b: InputFrame) -> bool:
	if b.attack_pressed and (a.attack_pressed or a.attack_released):
		return false
	if b.tech_pressed and (a.tech_pressed or a.tech_released or a.tech_cancel):
		return false
	if b.guard_pressed and (a.guard_pressed or a.guard_released):
		return false
	if b.evade_pressed and a.evade_pressed:
		return false
	if b.great_pressed and (a.great_pressed or a.great_released):
		return false
	if b.tech_cancel and (a.tech_released or a.great_released):
		return false
	if b.element_select >= 0 and (a.attack_pressed or a.tech_pressed or a.guard_pressed or a.evade_pressed or a.element_select >= 0):
		return false
	# A long hold released: the tick that shows the button held and the one that lets go stay apart
	# only if the press itself is still waiting in `a` (tap: press and release may share a tick).
	return not (b.target_cycle and a.target_cycle)


static func _merge(a: InputFrame, b: InputFrame) -> void:
	a.move = b.move
	a.attack_pressed = a.attack_pressed or b.attack_pressed
	a.attack_held = b.attack_held
	a.attack_released = a.attack_released or b.attack_released
	a.guard_pressed = a.guard_pressed or b.guard_pressed
	a.guard_held = b.guard_held
	a.guard_released = a.guard_released or b.guard_released
	a.evade_pressed = a.evade_pressed or b.evade_pressed
	a.evade_held = b.evade_held
	a.great_pressed = a.great_pressed or b.great_pressed
	a.great_held = b.great_held
	# The release tick carries the final aim (see below).
	var aimed_release := a.tech_released or a.great_released
	a.great_released = a.great_released or b.great_released
	a.tech_pressed = a.tech_pressed or b.tech_pressed
	a.tech_held = b.tech_held
	a.tech_released = a.tech_released or b.tech_released
	a.tech_cancel = a.tech_cancel or b.tech_cancel
	# The release tick carries the final aim: keep it if the later frame no longer aims.
	if b.tech_aim_active or not aimed_release:
		a.tech_aim = b.tech_aim
		a.tech_aim_active = b.tech_aim_active
	if b.element_select >= 0:
		a.element_select = b.element_select
	a.target_cycle = a.target_cycle or b.target_cycle
	a.pause_pressed = a.pause_pressed or b.pause_pressed
