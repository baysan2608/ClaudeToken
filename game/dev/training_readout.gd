class_name TrainingReadout
extends RefCounted
## Turns sim events into two training lines: the measured start-up / active /
## recovery of the fighter's last move, and how early or late the last guard was.

const LATE_WINDOW := 0.6    # a guard press this soon after a hit counts as "late"
const EARLY_WINDOW := 1.5   # a guard older than this is not about the hit

var move_line := "Make a move to see its timing"
var guard_line := "Guard an attack to see your timing"
var guard_kind := ""        # "perfect", "early", "late", "evaded", "hit"

var _move := ""
var _heavy := false
var _marks := {}            # phase name -> tick
var _contact_tick := -100000
var _press_tick := -100000


func reset() -> void:
	move_line = "Make a move to see its timing"
	guard_line = "Guard an attack to see your timing"
	guard_kind = ""
	_move = ""
	_marks = {}
	_contact_tick = -100000
	_press_tick = -100000


func observe(events: Array[Dictionary], player_id: int) -> void:
	for e in events:
		if int(e.get("actor", -1)) != player_id:
			continue
		match String(e.type):
			"action":
				_on_action(e)
			"interrupt":
				if String(e.move) == _move and _move != "":
					_finish(int(e.tick), " (%s)" % ("cancelled" if String(e.reason).begins_with("cancel") else "interrupted"))
			"guard":
				_on_guard(int(e.tick))
			"perfect_deflect":
				_on_contact(int(e.tick), "perfect")
			"block":
				if String(e.get("kind", "")) != "wall":
					_on_contact(int(e.tick), "block")
			"hit":
				_on_contact(int(e.tick), "hit")
			"evaded":
				guard_line = "Evaded"
				guard_kind = "evaded"


func _on_action(e: Dictionary) -> void:
	var move := String(e.move)
	var phase := String(e.phase)
	var tick := int(e.tick)
	if phase == "startup" and move != "guard":
		# A move that becomes another (heat -> pour, charge -> lightning) restarts.
		if _move != "":
			_finish(tick, "")
		_move = move
		_heavy = false
		_marks = {"startup": tick}
		return
	if move != _move:
		return
	if e.get("heavy", false):
		_heavy = true
	if not _marks.has(phase):
		_marks[phase] = tick
	if phase == "done":
		_finish(tick, "")


func _finish(tick: int, note: String) -> void:
	if _move == "" or not _marks.has("startup"):
		_move = ""
		return
	var held: int = -1
	for k in ["charge", "channel"]:
		if _marks.has(k):
			held = _marks[k]
	var t0: int = _marks.startup
	var act: int = _marks.get("active", -1)
	var rec: int = _marks.get("recovery", -1)
	var parts := PackedStringArray()
	var su_end := held if held >= 0 else (act if act >= 0 else (rec if rec >= 0 else tick))
	parts.append("start %d" % _ms(su_end - t0))
	if held >= 0:
		var held_end := act if act >= 0 else (rec if rec >= 0 else tick)
		parts.append("held %d" % _ms(held_end - held))
	if act >= 0:
		parts.append("active %d" % _ms((rec if rec >= 0 else tick) - act))
	if rec >= 0:
		parts.append("recover %d" % _ms(tick - rec))
	move_line = "%s%s: %s ms%s" % [_move.replace("_", " "), " (heavy)" if _heavy else "", " · ".join(parts), note]
	_move = ""


static func _ms(ticks: int) -> int:
	return int(round(ticks * Sim.DT * 1000.0))


func _on_guard(tick: int) -> void:
	_press_tick = tick
	var after := (tick - _contact_tick) * Sim.DT
	if after >= 0.0 and after <= LATE_WINDOW:
		guard_line = "Late: guard pressed %d ms after the hit" % _ms(tick - _contact_tick)
		guard_kind = "late"
		_contact_tick = -100000


func _on_contact(tick: int, result: String) -> void:
	_contact_tick = tick
	var since := (tick - _press_tick) * Sim.DT
	var window_ms := int(round(Moves.PERFECT_WINDOW * 1000.0))
	if result == "perfect":
		guard_line = "Perfect: %d ms before contact (window %d ms)" % [_ms(tick - _press_tick), window_ms]
		guard_kind = "perfect"
		_contact_tick = -100000
	elif result == "block" and since <= EARLY_WINDOW:
		var lead := _ms(tick - _press_tick)
		if lead > window_ms:
			guard_line = "Early by %d ms (pressed %d ms before, window %d ms)" % [lead - window_ms, lead, window_ms]
			guard_kind = "early"
		else:
			guard_line = "Blocked: %d ms before contact, no perfect (guard mashed)" % lead
			guard_kind = "early"
		_contact_tick = -100000
	elif result == "hit":
		guard_line = "Hit: no guard up"
		guard_kind = "hit"
