class_name Clash
extends RefCounted
## Stone meets stone. Every cold or merely warm chunk that moves is swept against every other; they share their momentum along the line between
## them. Two throws of two fighters that meet end each other, unless one is twice as heavy: that one comes on, slower and weaker. A loose stone struck hard flies on as a throw of whoever threw the first; a heavier
## one stops the throw and shifts. Lava, stones in somebody's hands and walls take no part here.

const MIN_SPEED := 3.0           # m/s: slower ones just lie down beside each other
const MIN_CLOSING := 2.0
const BOUNCE := 0.25             # of the speed along the line that comes back
const LIVE := 5.0                # m/s: what leaves faster than this is a throw of its own; what rolls slower hurts nobody
const LIVE_MASS := 60.0          # kg: heavier stones are cover, not a throw
const SHARE := Vector2(0.3, 1.0) # damage and Balance of the struck stone: its share of the first one's speed, within these
const HOP := Vector2(1.0, 0.08)  # m/s up: a stone struck on the floor jumps off it, by a part of its speed ...
const HOP_MAX := 1.9             # ... but comes down softly, or it would be spent there
const HEAVIER := 1.8             # times the other's mass: a heave (45 kg) against a shot (20) is not stopped by it, if it is still faster than LIVE
const REACH := 0.9               # of the two radii: rough stones, not balls

const SQUARE := 0.5              # ... of two throws in the air: they have to meet squarely (0.23 m for two of 20 kg). With more, everything thrown along one line ends there


static func takes_part(b: MatBody) -> bool:
	return b.alive and b.form == Sim.Form.CHUNK and b.is_stone() and b.liquid <= 0.5 and b.controller < 0 and b.wind.is_empty()


## Moves `b` on its way to `np` and lets it strike what lies there. Returns where it comes to in this tick.
static func sweep(w: CombatWorld, b: MatBody, np: Vector3) -> Vector3:
	var seg := np - b.pos
	var hit: MatBody = null
	var first := 2.0
	for o in w.bodies:
		if o == b or not takes_part(o):
			continue
		if o.attack_id != 0 and (b.attack_id == 0 or o.attack_owner == b.attack_owner):
			continue                   # one's own stones in flight leave each other alone; a live one does the striking itself
		var u := _touch(b.pos - o.pos, seg, (b.radius + o.radius) * (REACH if o.attack_id == 0 else SQUARE))
		if u < first and (b.vel - o.vel).dot(_line(b, o, b.pos + seg * u)) >= MIN_CLOSING:
			first = u
			hit = o
	if hit == null:
		return np
	var at := b.pos + seg * first
	_strike(w, b, hit, at)
	return at


## Share of `seg` after which a point starting at `from` (seen from the other's centre) is `reach` away from it; 2 when never.
static func _touch(from: Vector3, seg: Vector3, reach: float) -> float:
	var c := from.length_squared() - reach * reach
	if c <= 0.0:
		return 0.0
	var a := seg.length_squared()
	var half := from.dot(seg)
	var disc := half * half - a * c
	if a < 1e-9 or half >= 0.0 or disc < 0.0:
		return 2.0
	var u := (-half - sqrt(disc)) / a
	return u if u <= 1.0 else 2.0


## The line the blow goes along: between the centres, level when the other lies on the floor, which cannot give way downwards.
static func _line(b: MatBody, o: MatBody, at: Vector3) -> Vector3:
	var n := o.pos - at
	if o.on_ground:
		n.y = 0.0
	if n.length() < 0.3 * b.radius:
		n = Vector3(b.vel.x, 0.0, b.vel.z)
	return n.normalized() if n.length() > 1e-4 else Vector3.FORWARD


static func _strike(w: CombatWorld, b: MatBody, o: MatBody, at: Vector3) -> void:
	var n := _line(b, o, at)
	var closing := (b.vel - o.vel).dot(n)
	var before := maxf(b.vel.length(), 1.0)
	var came := o.vel
	var actor := b.attack_owner if b.attack_id != 0 else -1
	var both := b.attack_id != 0 and o.attack_id != 0
	var fixed := o.static_body
	var j := (1.0 + BOUNCE) * closing / (1.0 / b.mass + (0.0 if fixed else 1.0 / o.mass))
	b.vel -= n * (j / b.mass)
	if not fixed:
		o.vel += n * (j / o.mass)
		if o.on_ground and o.vel.length() > MIN_SPEED:
			o.vel.y = maxf(o.vel.y, minf(HOP_MAX, HOP.x + HOP.y * o.vel.length()))
		o.on_ground = false
		o.rest_time = 0.0
	if both:
		_after(w, b, b.mass / o.mass, before)
		_after(w, o, o.mass / b.mass, maxf(came.length(), 1.0))
	elif b.attack_id != 0:
		var fast := Vector2(o.vel.x, o.vel.z).length()
		if not fixed and o.mass <= LIVE_MASS and fast > LIVE:
			var k := clampf(fast / before, SHARE.x, SHARE.y)
			o.attack_id = w.new_attack_id()
			o.attack_owner = b.attack_owner
			o.hit_set.clear()
			o.hit_set[b.attack_owner] = true
			o.damage = b.damage * k
			o.balance_damage = b.balance_damage * k
			o.touch(b.attack_owner, "clash", w.tick)
			b.attack_id = 0
		elif fixed or o.mass > b.mass or b.vel.length() < LIVE:
			b.attack_id = 0
	w.emit("clash", {"body": b.id, "other": o.id, "at": at + n * b.radius, "speed": closing, "both": both, "actor": actor})


## What becomes of one of two throws that met. A lighter or an equal one is spent. A much heavier one that still flies is a throw for its share
## of the speed, with a new attack id: whoever had answered the first sees it coming on and has the time to answer again.
static func _after(w: CombatWorld, b: MatBody, times: float, before: float) -> void:
	var fast := Vector2(b.vel.x, b.vel.z).length()
	if times < HEAVIER or fast <= LIVE:
		b.attack_id = 0
		return
	var k := clampf(fast / before, SHARE.x, SHARE.y)
	b.attack_id = w.new_attack_id()
	b.damage *= k
	b.balance_damage *= k


# ------------------------------------------------------------------ aiming at one

const PICK := 4.0                # degrees between an aim and a lying stone that still mean that stone


## A stone that lies in the way of an aim and could be struck on towards somebody: cold, loose, light enough, nearer than they are.
static func lying(w: CombatWorld, a: ActorState, dir: Vector3, cone_deg: float, far: float, but: int = -1) -> MatBody:
	var best: MatBody = null
	var score := cos(deg_to_rad(cone_deg))
	for o in w.bodies:
		if o.id == but or not takes_part(o) or o.static_body or o.attack_id != 0 or o.mass > LIVE_MASS or not o.on_ground or o.vel.length() > 1.0:
			continue
		var to := Vector3(o.pos.x - a.pos.x, 0.0, o.pos.z - a.pos.z)
		var d := to.length()
		if d > 1.6 and d < far and to.normalized().dot(dir) > score:
			score = to.normalized().dot(dir)
			best = o
	return best


## Where a stone of radius `r` has to come to so that it drives `o` on towards `goal`: behind it, seen from there.
static func behind(o: MatBody, r: float, goal: Vector3) -> Vector3:
	var on := Vector3(goal.x - o.pos.x, 0.0, goal.z - o.pos.z)
	return o.pos - on.normalized() * (r + o.radius) * REACH * 0.8 + Vector3(0, 0.05, 0)
