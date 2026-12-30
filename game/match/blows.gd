class_name Blows
extends RefCounted
## Reads the simulation's events as sentences: which blow it was (`what`), whose it was (`by`) and what is worth knowing about it. Pure logic, no
## scene tree and no draws. The marks (Marks), the room of answers (Answers) and the line after a defeat (Defeat) all judge from this one reading.
##
## read() takes a tick's events after step() and gives back those that concern a blow, each with
##   what    one of NAMES; by: the fighter whose blow it was
##   theirs  (hit) the matter had been in the victim's hands before          drawn    ... as lava, and the striker took its heat
##   walled  ... and the striker's wall had stopped it as lava
##   caught  ... and was caught in flight                                   carried  a cyclone brought it          struck  another stone sent it on
##   ran, rode   the strike came out of a run, out of a ride                hearth   the flame was paid with heat from a fire of the court
##   aloft       the victim was in the air by themselves
##   landed, changed   the victim had just come down or ended a dash, had just changed elements
##   open, down        the victim stood in the end of their own attack, lay on the floor or stood with a broken guard
##   wet         the victim dripped, or stood in water
## and some of its own: "shot_down" {actor}: a throw broke another in the air. "boiled" {actor}: water in flight was steam before it arrived.
## "bolt_stopped" {actor}: a bolt ended on their wall. "wade" {actor}: steps into the pool.

const NAMES := ["stone", "heavy", "hot", "wall", "lash", "ice", "stream", "flare", "blaze", "bolt", "wave", "gust", "cyclone", "burn", "slam"]
const JUST := 30                 # ticks that count as "just now"
const KEEPS := 360               # ticks for which heat from a fire of the court is still from there
const FROM_KIND := {"stone": "stone", "water": "lash", "fire": "flare", "air": "gust", "lightning": "bolt", "lava": "wave"}

var _w: CombatWorld
var _src := {}                   # attack id -> {what, by, ran, rode, hearth}
var _fly := {}                   # body id -> attack id, as long as it flies
var _hands := {}                 # body id -> {actor id: true}: who has held or thrown it
var _own := {}                   # body id -> {flag: actor id}: drawn, set, caught, carried, struck
var _heavy := {}                 # bodies thrown as heavy stones
var _at := {}                    # "landed" / "changed" / "hearth" -> {actor id: tick}
var _was := {}                   # actor id -> {id, phase, down}: a tick ago
var _wet := {}                   # actor id -> in the pool a tick ago


func _init(w: CombatWorld) -> void:
	_w = w
	_forget()


func _forget() -> void:
	for d: Dictionary in [_src, _fly, _hands, _own, _heavy, _was, _wet]:
		d.clear()
	_at = {"landed": {}, "changed": {}, "hearth": {}}


## Another round, with everything put back (the world may be a new one).
func begin_round(w: CombatWorld) -> void:
	_w = w
	_forget()


func read(evs: Array[Dictionary]) -> Array[Dictionary]:
	var now := _w.tick - 1
	var out: Array[Dictionary] = []
	for a in _w.actors:
		_strike(a, now)
	for e in evs:
		_event(e, evs, now, out)
	_bodies(now)
	for a in _w.actors:
		if a.in_water and not _wet.get(a.id, false):
			out.append({"type": "wade", "actor": a.id})
		_wet[a.id] = a.in_water
		_was[a.id] = {"id": a.action.id if a.action != null else "", "phase": a.action.phase if a.action != null else -1,
			"down": a.stun > 0.0 and a.stun_kind in ["knockdown", "guard_break"], "aloft": not a.grounded and a.stun <= 0.0, "wet": a.wetness > 0.3 or a.in_water, "bounced": a.stun > 0.0 and a.stun_kind == "rebuff"}
	return out


func _within(key: String, actor: int, now: int, ticks: int) -> bool:
	return now - int((_at[key] as Dictionary).get(actor, -100000)) <= ticks


## A close strike or a bolt is known by the action it comes from.
func _strike(a: ActorState, now: int) -> void:
	var was: Dictionary = _was.get(a.id, {"id": ""})
	if was.id == "air_dash" and (a.action == null or a.action.id != "air_dash") and a.stun <= 0.0:
		_at.landed[a.id] = now
	var inst := a.action
	if inst == null or inst.attack_id == 0:
		return
	var what := ""
	match inst.id:
		"water_attack":
			what = "lash"
		"fire_attack":
			what = "blaze" if inst.heavy else "flare"
		"lightning":
			what = "bolt"
		"air_attack":
			what = "cyclone" if inst.heavy else "gust"
	if what == "":
		return
	var s: Dictionary = _src.get_or_add(inst.attack_id, {"by": a.id, "hearth": false, "rode": _rode(a, now)})
	s["what"] = what
	s["ran"] = inst.data.has("run") and not inst.heavy


## The action began right after a ride (or cut it short).
func _rode(a: ActorState, now: int) -> bool:
	var began := now - roundi(a.action.total * Sim.HZ) if a.action != null else now
	return absi(began - a.ride_tick) <= JUST


## The blow a body is, or was a moment ago.
func _of(body: int) -> Dictionary:
	return _src.get(_fly.get(body, 0), {})


func _shape(b: MatBody) -> String:
	if b.form == Sim.Form.WAVE:
		return "wave"
	if b.form == Sim.Form.WALL:
		return "wall"
	if b.is_water():
		return "ice" if b.phase == Sim.Phase.FROZEN or b.form == Sim.Form.SHARD else "stream"
	if b.temp >= Sim.HOT_ROCK_C:
		return "hot"
	return "heavy" if _heavy.has(b.id) else "stone"


func _note(b: MatBody, now: int) -> void:
	_fly[b.id] = b.attack_id
	if _src.has(b.attack_id):
		return
	var a := _w.get_actor(b.attack_owner)
	_src[b.attack_id] = {"what": _shape(b), "by": b.attack_owner, "ran": a != null and a.action != null and a.action.data.has("run"),
		"rode": a != null and _rode(a, now), "hearth": false}


func _bodies(now: int) -> void:
	for b in _w.bodies:
		if not b.alive:
			continue
		if b.attack_id != 0:
			_note(b, now)
			_hold(b.id, b.attack_owner)
		else:
			_fly.erase(b.id)
			if b.form == Sim.Form.WALL:
				_hold(b.id, b.last_actor)
		if b.controller >= 0:
			_hold(b.id, b.controller)


func _hold(body: int, actor: int) -> void:
	if actor >= 0:
		(_hands.get_or_add(body, {}) as Dictionary)[actor] = true


func _flag(body: int, key: String, actor: int) -> void:
	(_own.get_or_add(body, {}) as Dictionary)[key] = actor


func _has(body: int, key: String, actor: int) -> bool:
	return int((_own.get(body, {}) as Dictionary).get(key, -1)) == actor


func _event(e: Dictionary, evs: Array[Dictionary], now: int, out: Array[Dictionary]) -> void:
	var actor := int(e.get("actor", -1))
	var body := int(e.get("body", -1))
	match String(e.type):
		"launch":
			if e.get("heavy", false):
				_heavy[body] = true
		"land":
			var a := _w.get_actor(actor)
			if a != null and a.stun <= 0.0:
				_at.landed[actor] = now
		"element":
			_at.changed[actor] = now
		"hearth_draw":
			_at.hearth[actor] = now
		"flare":
			var a := _w.get_actor(actor)
			if e.get("from_reserve", false) and a != null and a.action != null and _src.has(a.action.attack_id):
				_src[a.action.attack_id]["hearth"] = _within("hearth", actor, now, KEEPS)
		"drawing":
			_flag(body, "drawn", actor)
		"transform":
			var by := int((_own.get(body, {}) as Dictionary).get("drawn", -1))
			if e.to == "rock" and by >= 0:
				_flag(body, "set", by)
			elif e.to == "molten" or e.to == "wave":
				(_own.get_or_add(body, {}) as Dictionary).erase("set")
				(_own[body] as Dictionary).erase("drawn")
		"split":
			if _hands.has(e.parent):
				_hands[e.child] = (_hands[e.parent] as Dictionary).duplicate()
		"carried":
			_flag(body, "carried", actor)
		"turned", "deflect", "perfect_deflect", "evaded", "block", "steam_block", "intercept":
			out.append(_told(e, _blow(e, body)))
			if e.type == "turned" and e.verb == "catch":
				_flag(body, "caught", actor)
			if e.type == "block" and e.get("kind", "") == "wave_wall":
				_flag(body, "walled", actor)
			if e.type == "block" and e.has("damage"):
				_victim(out[out.size() - 1], actor, now)
		"lightning_redirect":
			out.append(_told(e, {"what": "bolt", "by": int(e.from)}))
		"grounded", "wall", "shove", "wave_blocked", "gust", "updraft", "ride", "stagger", "control_won":
			out.append(e.merged(_blow(e, body) if body >= 0 else {}, false))
		"clash":
			_clash(e, now, out)
		"despawn":
			if e.reason == "boiled" and not _of(body).is_empty():
				for s in evs:
					if s.type == "steam_block" and int(s.body) == body and int(s.actor) != int(_of(body).by):
						out.append(_told({"type": "boiled", "actor": s.actor, "body": body}, _of(body)))
						break
		"lightning":
			if e.get("blocked", false):
				_stopped(e, out)
			elif not e.get("redirected", false):
				out.append(_told(e, {"what": "bolt", "by": actor}))
		"hit":
			out.append(_hit(e, actor, body, now))
		"burn":
			var held: Dictionary = _hands.get(body, {})
			var by := -1
			for id: int in held:
				by = id if id != actor or by < 0 else by
			out.append(_victim({"type": "hit", "actor": actor, "attacker": by, "by": by, "body": body, "what": "burn", "damage": 3.0}, actor, now))
		"slam":
			out.append(_victim({"type": "hit", "actor": actor, "attacker": int(e.attacker), "by": int(e.attacker), "what": "slam", "damage": e.damage}, actor, now))


static func _told(e: Dictionary, s: Dictionary) -> Dictionary:
	return e.merged({"what": s.get("what", ""), "by": s.get("by", -1)}, true)


## The blow an answer was given to.
func _blow(e: Dictionary, body: int) -> Dictionary:
	if e.has("attack") and _src.has(e.attack):
		return _src[e.attack]
	var s := _of(body)
	if s.is_empty() and e.has("attacker"):
		return {"what": FROM_KIND.get(e.get("kind", ""), ""), "by": e.attacker}
	return s


func _hit(e: Dictionary, actor: int, body: int, now: int) -> Dictionary:
	var s: Dictionary = _src.get(e.attack, {})
	if s.is_empty():
		var b := _w.get_body(body)
		s = {"what": _shape(b) if b != null else String(FROM_KIND.get(e.kind, "")), "by": int(e.attacker)}
	var by := int(e.attacker)
	var d := _told(e, s)
	for k: String in ["ran", "rode", "hearth"]:
		d[k] = s.get(k, false)
	d["theirs"] = body >= 0 and (_hands.get(body, {}) as Dictionary).has(actor)
	d["drawn"] = d.theirs and _has(body, "set", by)
	d["walled"] = _has(body, "walled", by)
	d["caught"] = _has(body, "caught", by)
	d["carried"] = _has(body, "carried", by)
	d["struck"] = _has(body, "struck", by)
	return _victim(d, actor, now)


func _victim(d: Dictionary, actor: int, now: int) -> Dictionary:
	var was: Dictionary = _was.get(actor, {})
	d["landed"] = _within("landed", actor, now, JUST)
	d["changed"] = _within("changed", actor, now, JUST)
	d["aloft"] = was.get("aloft", false)
	d["wet"] = was.get("wet", false)
	d["down"] = was.get("down", false)
	d["open"] = not d.down and (was.get("bounced", false) or (was.get("phase", -1) == ActionInst.P.RECOVERY or was.get("phase", -1) == ActionInst.P.ACTIVE) and not was.get("id", "") in ["guard", "evade", "air_dash", ""])
	return d


## Two throws that met: whichever flies no more was shot down by the other. A stone at rest that was sent on is the striker's throw now.
func _clash(e: Dictionary, now: int, out: Array[Dictionary]) -> void:
	for pair: Array in [[int(e.body), int(e.other)], [int(e.other), int(e.body)]]:
		var hit := _of(pair[1])
		var by := _of(pair[0])
		if by.is_empty():
			var b := _w.get_body(pair[0])
			if b != null and b.attack_id != 0:       # thrown on this very tick
				_note(b, now)
				by = _of(pair[0])
		if not e.both:
			if pair[0] == int(e.body) and int(e.actor) >= 0:
				_flag(pair[1], "struck", int(e.actor))
			continue
		if hit.is_empty() or by.is_empty() or int(hit.by) == int(by.by):
			continue
		var o := _w.get_body(pair[1])
		if o == null or not o.alive or o.attack_id == 0:
			out.append(_told({"type": "shot_down", "actor": int(by.by), "body": pair[1], "with": by.what}, hit))


## Whose wall the bolt ended on.
func _stopped(e: Dictionary, out: Array[Dictionary]) -> void:
	var path: PackedVector3Array = e.path
	var at := path[path.size() - 1]
	for b in _w.bodies:
		if b.alive and b.form == Sim.Form.WALL and b.last_actor != int(e.actor) and Vector2(b.pos.x - at.x, b.pos.z - at.z).length() < b.wall_half.x + 0.5:
			out.append({"type": "bolt_stopped", "actor": b.last_actor, "what": "bolt", "by": int(e.actor), "body": b.id})
			return
