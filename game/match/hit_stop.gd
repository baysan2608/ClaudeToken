class_name HitStop
extends RefCounted
## Weight on contact: Game skips a few simulation steps on heavy hits and perfect deflects, and steps
## at half rate through a KO. The simulation itself is untouched (it runs the same ticks with the same
## inputs, only later), so results are identical with or without it. Input is still read every tick:
## frames that arrive while the world is held are queued so no press, release or tap is ever lost and
## their order is kept.

const MAX_FREEZE := 5
const GAP := 14                  # ticks between freezes: flurries stay fluid

var strength := 1.0              # 0..1; 0 = off (also set to 0 for reduced motion)

var _freeze := 0
var _cool := 0
var _slow := 0                   # ticks of half-rate stepping left
var _phase := 0
var _queue: Array[InputFrame] = []


## Look at this tick's events and decide whether they deserve weight. player_id: contacts that do not
## involve the player get less.
func feel(evs: Array[Dictionary], player_id: int) -> void:
	if strength <= 0.0:
		return
	var want := 0
	for e in evs:
		var mine: bool = int(e.get("actor", -1)) == player_id or int(e.get("attacker", -1)) == player_id
		match String(e.type):
			"hit":
				if e.get("result", "") == "knockdown":
					want = maxi(want, 5)
				elif float(e.get("damage", 0.0)) >= 14.0:
					want = maxi(want, 4)
				elif float(e.get("damage", 0.0)) >= 7.0 and mine:
					want = maxi(want, 2)
			"perfect_deflect", "lightning_redirect":
				want = maxi(want, 4 if mine else 2)
			"guard_break", "wall_crumble":
				want = maxi(want, 3)
	if want > 0 and _cool <= 0 and _freeze <= 0:
		_freeze = mini(MAX_FREEZE, int(round(want * strength)))
		_cool = GAP


## Half-rate stepping for a decisive moment.
func slow(ticks: int) -> void:
	if strength > 0.0:
		_slow = ticks


func clear() -> void:
	_freeze = 0
	_slow = 0
	_cool = 0
	_queue.clear()


## Call once per physics tick before stepping. True = do not step this tick.
func holding() -> bool:
	_cool -= 1
	if _freeze > 0:
		_freeze -= 1
		return true
	if _slow > 0:
		_slow -= 1
		_phase ^= 1
		return _phase == 1
	return false


## Fighter animation speed right now (1 normal, 0 frozen).
func time_scale() -> float:
	if _freeze > 0:
		return 0.0
	return 0.5 if _slow > 0 else 1.0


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
	keep(f)
	return _queue.pop_front()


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
	if b.tech_cancel and a.tech_released:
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
	a.tech_pressed = a.tech_pressed or b.tech_pressed
	a.tech_held = b.tech_held
	a.tech_released = a.tech_released or b.tech_released
	a.tech_cancel = a.tech_cancel or b.tech_cancel
	# The release tick carries the final aim: keep it if the later frame no longer aims.
	if b.tech_aim_active or not a.tech_released:
		a.tech_aim = b.tech_aim
		a.tech_aim_active = b.tech_aim_active
	if b.element_select >= 0:
		a.element_select = b.element_select
	a.target_cycle = a.target_cycle or b.target_cycle
	a.pause_pressed = a.pause_pressed or b.pause_pressed
