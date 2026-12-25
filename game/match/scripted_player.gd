class_name ScriptedPlayer
extends RefCounted
## A plain, average player for headless matches: throws stones on a rhythm, jabs up close, guards
## or sidesteps most of what it sees coming, circles in between. It uses only what a new player
## knows (no perfect timing on purpose, no techniques), so win rates against it say how hard a
## rival is, not how clever the script is. Used by DuelSim, tests and the attract mode.

var w: CombatWorld
var me: ActorState
var skill := 0.5              # 0 = first minutes, 1 = attentive
var intent := ActorIntent.new()
var rng := RandomNumberGenerator.new()
var foe_brain: AiBrain = null    # who announces quick strikes (AiBrain.readying); null: none are seen

var _t := 0.0
var _next := 1.2
var _hold := ""
var _hold_until := 0.0
var _seen := {}
var _side := 1.0
var _side_t := 0.0


func _init(world: CombatWorld, actor: ActorState, skill_value: float = 0.5, seed_value: int = 1) -> void:
	w = world
	me = actor
	skill = skill_value
	rng.seed = seed_value


func think(dt: float) -> ActorIntent:
	_t += dt
	intent.clear()
	var foe := w.get_actor(me.lock_target)
	if me.health <= 0.0 or me.stun > 0.0 or foe == null:
		_hold = ""
		return intent
	if _hold != "":
		var held := _t < _hold_until
		if _hold == "attack":
			intent.attack_held = held
			intent.attack_released = not held
		else:
			intent.guard_held = held
		if not held:
			_hold = ""
		_walk(foe, 0.3)
		return intent
	if _defend(foe):
		return intent
	if _t >= _next and me.action == null and foe.stun_kind != "knockdown" and foe.stun_kind != "getup":
		_attack(foe)
		return intent
	_walk(foe, 1.0)
	return intent


func _attack(foe: ActorState) -> void:
	_next = _t + lerpf(2.1, 1.25, skill) * rng.randf_range(0.8, 1.3)
	var close := me.pos.distance_to(foe.pos) < 4.3
	var el := Sim.Element.FIRE if close else Sim.Element.EARTH
	if me.element != el and me.elements[el]:
		intent.element_select = el
		_next = _t + 0.05
		return
	if me.focus < 12.0 or not w.los(me.chest(), foe.chest()):
		_next = _t + 0.4
		return
	intent.attack_pressed = true
	intent.attack_held = true
	_hold = "attack"
	_hold_until = _t + (0.6 if rng.randf() < 0.25 else 0.05)


func _notice(key: String) -> bool:
	if not _seen.has(key):
		_seen[key] = _t + lerpf(0.42, 0.26, skill) + rng.randf_range(-0.04, 0.1)
		if _seen.size() > 48:
			_seen.clear()
		return false
	return _t >= float(_seen[key]) and float(_seen[key]) > 0.0


func _defend(foe: ActorState) -> bool:
	for b in w.bodies:
		if not b.alive or b.attack_id == 0 or b.attack_owner == me.id or b.controller >= 0:
			continue
		var to := me.chest() - b.pos
		if to.length() > 13.0 or (b.form != Sim.Form.WAVE and b.vel.dot(to) <= 0.0):
			continue
		var key := "b%d" % b.attack_id
		if _notice(key):
			_seen[key] = -1.0        # one try per threat
			return _answer(b.form == Sim.Form.WAVE, b.pos)
	if foe.action != null and foe.action.phase == ActionInst.P.CHARGE and me.pos.distance_to(foe.pos) < 13.0:
		var key := "c%d" % foe.action.attack_id
		if _notice(key):
			_seen[key] = -1.0
			return _answer(false, foe.pos)
	if foe_brain != null and foe_brain.readying() != "" and me.pos.distance_to(foe.pos) < 5.5:
		var key := "q%d" % foe_brain.cue_no
		if _notice(key):
			_seen[key] = -1.0
			return _answer(false, foe.pos)
	return false


func _answer(must_move: bool, from: Vector3) -> bool:
	if rng.randf() > lerpf(0.45, 0.85, skill):
		return false
	if must_move or rng.randf() < 0.4:
		var d := (me.pos - from)
		d.y = 0.0
		intent.move = d.normalized().cross(Vector3.UP) * _side
		intent.evade_pressed = true
	else:
		intent.guard_pressed = true
		intent.guard_held = true
		_hold = "guard"
		_hold_until = _t + rng.randf_range(0.5, 0.9)
	return true


func _walk(foe: ActorState, amount: float) -> void:
	_side_t -= Sim.DT
	if _side_t <= 0.0:
		_side_t = rng.randf_range(1.0, 2.5)
		_side = -_side if rng.randf() < 0.5 else _side
	var to := foe.pos - me.pos
	to.y = 0.0
	var dist := to.length()
	if dist < 0.1:
		return
	var dir := to / dist
	var v := dir.cross(Vector3.UP) * _side * 0.6
	if dist > 8.5:
		v += dir
	elif dist < 3.2:
		v -= dir
	# Don't lean on the outer walls.
	var lim := w.arena.half_size - 2.0
	if absf(me.pos.x) > lim or absf(me.pos.z) > lim:
		v = -Vector3(me.pos.x, 0, me.pos.z).normalized()
	intent.move = v.limit_length(1.0) * amount * (0.9 if dist > 8.5 else 0.6)
