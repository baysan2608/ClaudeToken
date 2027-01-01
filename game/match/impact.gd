class_name Impact
extends RefCounted
## How hard a contact was, on one scale for all four elements (0 a brush .. 1 the worst that can happen), and what the
## player gets to feel of it. Hit-stop, the camera's knock and the haptic pulse all come from this one number, so ten
## points of stone weigh what ten points of fire weigh. Reads the simulation's events, never changes anything.

const FULL := 38.0               # damage + a third of the balance damage that counts as 1
const DOWN := 0.85               # a fall is never less than this
const GUARD_BREAK := 0.8         # a broken guard costs little health and the exchange: it weighs like a heavy hit
const PERFECT := 0.9             # the best thing a player can do weighs like the worst that can happen to him: the full hold
const PERFECT_KNOCK := 0.55      # ... but the camera stands firm, as he does
const BLOCK := Vector2(0.18, 0.50)    # a guard under a tap .. under the heaviest blow there is: always less than the blow itself
const BLOCK_FROM := 0.25         # full strength (as an open body would feel it) at the lower end
const REFUSE_GAP := 24           # ticks between two "no" cues: a hammered button ticks, it doesn't rattle

static var _big_from := 0.0
var _refused_at := -1000
var _tick := 0
var great := GreatFeel.new()     # the great forms of the open land


## 0..1; 0 = nobody was struck.
static func power(e: Dictionary) -> float:
	var raw := (float(e.get("damage", 0.0)) + float(e.get("balance", 0.0)) / 3.0) / FULL
	match String(e.type):
		"hit":
			return clampf(maxf(raw, DOWN if e.get("result", "") == "knockdown" else 0.0), 0.1, 1.0)
		"slam":
			return clampf(0.35 + float(e.get("damage", 0.0)) / 14.0, 0.35, 1.0)
		"block":
			return lerpf(BLOCK.x, BLOCK.y, clampf(inverse_lerp(BLOCK_FROM, 1.0, full(e)), 0.0, 1.0)) if e.has("full_damage") else 0.15
		"stagger":
			return GUARD_BREAK if e.get("kind", "") == "guard_break" else 0.0    # the other staggers come with their hit
		"perfect_deflect", "lightning_redirect":
			return PERFECT
	return 0.0


## What a blow that met a guard would have been worth without it (the simulation says so with every block); 0 = not known.
static func full(e: Dictionary) -> float:
	return clampf((float(e.get("full_damage", 0.0)) + float(e.get("full_balance", 0.0)) / 3.0) / FULL, 0.0, 1.0)


## Does this blow sound and look like a heavy one? The line runs half-way between the strongest tap and the weakest charged move
## of the move table, so new numbers move it along; a knockdown is always above it.
static func big(e: Dictionary) -> bool:
	return power(e) >= big_from()


static func big_from() -> float:
	if _big_from <= 0.0:
		var tap := 0.0
		var charged := 1.0
		for m: Array in blows():
			var p := power({"type": "hit", "damage": m[2], "balance": m[3]})
			if m[1]:
				charged = minf(charged, p)
			else:
				tap = maxf(tap, p)
		_big_from = (tap + charged) * 0.5
	return _big_from


## Every blow of the move table: [name, charged or a technique, damage, balance].
static func blows() -> Array[Array]:
	var out: Array[Array] = []
	for id: String in Moves.BASE_DEFS:
		var d: Dictionary = Moves.BASE_DEFS[id]
		if d.has("damage"):
			out.append([id, not id.ends_with("_attack"), d.damage, d.balance])
		if d.has("heavy_damage"):
			out.append([id + " charged", true, d.heavy_damage, d.heavy_balance])
		if d.has("ice_damage"):
			out.append([id + " ice", true, d.ice_damage, d.ice_balance])
	return out


## Which way the struck body was pushed (flat), ZERO when unknown.
static func direction(w: CombatWorld, e: Dictionary) -> Vector3:
	if e.has("dir"):
		return (e.dir as Vector3).normalized()
	var a := w.get_actor(int(e.get("actor", -1)))
	var b := w.get_actor(int(e.get("attacker", -1)))
	if a == null or b == null or a == b:
		return Vector3.ZERO
	var d := Vector3(a.pos.x - b.pos.x, 0.0, a.pos.z - b.pos.z)
	return d.normalized() if d.length() > 0.05 else Vector3.ZERO


## Camera and hand, for this tick's events. Called before the effects, so these win over their fixed little shakes.
func feel(w: CombatWorld, evs: Array[Dictionary], player_id: int, cam: CameraRig, audio: Node) -> void:
	_tick += 1
	great.hand(w, evs, player_id)
	var best := 0.0
	var dir := Vector3.ZERO
	var hand := 0.0
	var broken := false
	var perfect := false
	for e in evs:
		if e.type == "refused":
			if int(e.actor) == player_id and e.why != "replaced" and _tick - _refused_at >= REFUSE_GAP:
				_refused_at = _tick
				Haptics.play("light")
				if audio != null and audio.has_method("ui"):
					audio.call("ui", "ui_back", -12.0)
			continue
		var p := power(e)
		if p <= 0.0:
			continue
		var took := int(e.get("actor", -1)) == player_id
		var gave := int(e.get("attacker", -1)) == player_id
		if not took and not gave:
			continue
		# What lands on you is felt whole; what you land, a little less.
		hand = maxf(hand, p * (1.0 if took else 0.7))
		broken = broken or took and e.type == "stagger"
		if gave and not took and (e.type == "stagger" or e.get("result", "") == "knockdown"):
			cam.punch(0.0, true)               # your blow broke their guard or threw them down: the lens leans in
		if e.type == "perfect_deflect" or e.type == "lightning_redirect":
			perfect = perfect or took
			p = PERFECT_KNOCK
		if p * (1.0 if took else 0.6) > best:
			best = p * (1.0 if took else 0.6)
			dir = direction(w, e)
	if best > 0.0:
		cam.impulse(dir, best)
	if broken:
		Haptics.play("guard_break")
	elif perfect:
		Haptics.play("perfect")
	elif hand > 0.0:
		Haptics.strike(hand)
