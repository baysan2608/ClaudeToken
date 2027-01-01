class_name Great
extends RefCounted
## The great forms of the four elements, for the open land: a line of rock teeth that ends in a peak, a wave as high as a house, a sun that
## falls, a storm that walks. One object lives as long as the form does (Wild.greats); what it does to the ground, to what stands there and to
## people stays. power 0 to 1 is how long it was gathered (ActGreat). Whoever made it is never hurt by it.
##
## For the view: element, power, pos (the head of the line, the middle of the wave's front, the sun, the foot of the storm), dir, side, size,
## height, t (s since it was let loose), life, and what `data` says at each of them below.

const NEAR := 24.0               # m to where it goes when nobody is aimed at ...
const FAR := 62.0                # ... with nothing and with everything gathered; a target is taken up to REACH
const REACH := 85.0

# Earth
const TEETH_SPEED := 46.0        # m/s of the line under the ground
const PEAK := Vector2(14.0, 44.0)      # m, how high the last tooth is
const PEAK_REACH := Vector2(9.0, 17.0)

# Water
const WAVE_SPEED := 19.0
const WAVE_HALF := Vector2(12.0, 34.0)
const WAVE_HIGH := Vector2(6.0, 17.0)
const SWELL := 0.34              # of its height stands already while it is gathered (GreatFx shows it)
const WAVE_LIFE := Vector2(3.4, 5.4)
const COL := 3.0                 # m between two of its columns
const CLIFF := 1.5               # rise a metre at which a column breaks

# Fire
const SUN_R := Vector2(1.5, 6.0)
const SUN_UP := 11.0             # m over the hands while it grows ...
const BURST := Vector2(13.0, 36.0)     # m
const CRATER := Vector2(5.0, 16.0)
const DEEP := Vector2(1.6, 6.0)
const COOLS := 16.0              # s until the melt in the crater is rock

# Air
const STORM_REACH := Vector2(11.0, 27.0)
const STORM_HIGH := Vector2(34.0, 78.0)
const STORM_LIFE := Vector2(7.0, 13.0)
const STORM_SPEED := 8.5
const STORM_TURN := 50.0         # degrees/s after its master's aim
const STORM_TAKES := 75          # things at once

var id := 0
var element := 0
var owner := 0
var power := 1.0
var from := Vector3.ZERO
var at := Vector3.ZERO
var pos := Vector3.ZERO
var dir := Vector3.FORWARD
var side := Vector3.RIGHT
var size := 1.0
var height := 1.0
var t := 0.0
var life := 1.0
var attack := 0
var data := {}
var took: Array[WildThing] = []  # what the storm carries
var hit := {}                    # actor id -> tick


## Where a great form of this power goes: the one who is aimed at, else whoever stands that way, else so far along the aim.
static func aim(w: CombatWorld, a: ActorState, dir: Vector3, pow01: float, free: bool) -> Vector3:
	var tgt := w.get_actor(a.lock_target) if not free else null
	if tgt == null and not free:
		for t in w.actors:
			var to := Vector3(t.pos.x - a.pos.x, 0.0, t.pos.z - a.pos.z)
			if t.team != a.team and t.health > 0.0 and to.dot(dir) > to.length() * 0.95 and (tgt == null or to.length() < tgt.pos.distance_to(a.pos)):
				tgt = t
	if tgt != null and tgt.health > 0.0 and tgt.pos.distance_to(a.pos) < REACH:
		return tgt.pos
	var p := a.pos + dir * lerpf(NEAR, FAR, pow01)
	return Vector3(p.x, w.arena.base_floor(p.x, p.z), p.z)


static func launch(w: CombatWorld, a: ActorState, element_: int, pow01: float, at_: Vector3) -> Great:
	var g := Great.new()
	g.id = w.wild.next_great
	w.wild.next_great += 1
	g.element = element_
	g.owner = a.id
	g.power = clampf(pow01, 0.0, 1.0)
	g.at = at_
	g.attack = w.new_attack_id()
	var way := Vector3(at_.x - a.pos.x, 0.0, at_.z - a.pos.z)
	g.dir = way.normalized() if way.length() > 0.5 else a.forward()
	g.side = Vector3(-g.dir.z, 0.0, g.dir.x)
	g.from = a.pos
	match element_:
		Sim.Element.EARTH: g._earth_begins(way.length())
		Sim.Element.WATER: g._wave_begins(w, a)
		Sim.Element.FIRE: g._sun_begins(a)
		Sim.Element.AIR: g._storm_begins(w, a)
	w.wild.greats.append(g)
	w.emit("great", {"id": g.id, "phase": "loose", "great": g, "actor": a.id, "element": element_, "power": g.power, "at": g.at})
	return g


func step(w: CombatWorld) -> bool:
	t += Sim.DT
	match element:
		Sim.Element.EARTH: return _earth(w)
		Sim.Element.WATER: return _wave(w)
		Sim.Element.FIRE: return _sun(w)
	return _storm(w)


func _of(v: Vector2) -> float:
	return lerpf(v.x, v.y, power)


## People within `r` of p (on the ground plane, and not more than `up` above it): once for each form, thrown along knock.call(actor, 0 to 1).
## Nobody within `spare_r` of `spare`.
func _people(w: CombatWorld, p: Vector3, r: float, up: float, damage: float, kind: String, knock: Callable, spare := Vector3.ZERO, spare_r := 0.0) -> void:
	for a in w.actors:
		if a.id == owner or a.health <= 0.0 or hit.has(a.id):
			continue
		var d := Vector2(a.pos.x - p.x, a.pos.z - p.z).length()
		if d > r or absf(a.pos.y - p.y) > up or Vector2(a.pos.x - spare.x, a.pos.z - spare.z).length() < spare_r:
			continue
		hit[a.id] = w.tick
		var k := 1.0 - 0.7 * d / r
		w.hit_actor(a, {"attacker": owner, "attack_id": attack, "damage": damage * k, "balance": 160.0, "knock": knock.call(a, k),
			"kind": kind, "from": p, "unblockable": true})


# ================================================================ earth
# data: at (m the head has gone), long (m in all), teeth (Array[WildThing] in the order they came), peak (the last one, null until then)

func _earth_begins(far: float) -> void:
	data = {"at": 3.5, "next": 3.5, "long": clampf(far, 14.0, REACH), "teeth": [], "peak": null}
	size = data.long
	height = _of(PEAK)
	pos = from + dir * 3.5
	life = float(data.long) / TEETH_SPEED + 1.6


func _earth(w: CombatWorld) -> bool:
	var long: float = data.long
	if data.has("broke") and data.peak == null:
		_peak_rises(w)                    # the tick after the ground broke, so that neither costs much
	elif data.peak == null:
		data.at = minf(long, float(data.at) + TEETH_SPEED * Sim.DT)
		pos = from + dir * float(data.at)
		pos.y = w.wild.map.height(pos.x, pos.z)
		while float(data.next) < float(data.at) and float(data.next) < long - 5.0:
			_row(w, float(data.next))
			data.next = float(data.next) + lerpf(2.6, 4.4, float(data.next) / long)
		if float(data.at) >= long:
			_peak_breaks(w)
	return t < life


func _row(w: CombatWorld, s: float) -> void:
	var k := s / float(data.long)
	var high := lerpf(2.6, height * 0.42, pow(k, 1.25)) * w.rng.randf_range(0.8, 1.2)
	var c := from + dir * s
	var swing := side * sin(s * 0.55 + id) * 1.1
	for j in 3:
		var off := side * (j - 1) * (1.0 + high * 0.24) * w.rng.randf_range(0.8, 1.2) + swing
		var hh := high * (1.0 if j == 1 else w.rng.randf_range(0.45, 0.72))
		var lean := Vector3.UP + dir * 0.42 + side * (j - 1) * 0.5 + Vector3(w.rng.randf_range(-0.1, 0.1), 0, w.rng.randf_range(-0.1, 0.1))
		var p := c + off + dir * (0.0 if j == 1 else -0.8)
		data.teeth.append(w.wild.tooth(w, Vector2(p.x, p.z), hh, lean, owner))
	var here := Vector3(c.x, w.wild.map.height(c.x, c.z), c.z)
	w.wild.map.mound(here, 2.0 + high * 0.45, 0.10 * high)
	w.wild.map.paint(here, 2.2 + high * 0.5, WildMap.Tone.SOIL, 0.95)
	_heave(w, here, 2.6 + high * 0.35, 9.0 + 6.0 * k, 30.0)


## What stands on the spot goes up. Who stands where the peak will come up is left for the peak.
func _heave(w: CombatWorld, p: Vector3, r: float, up: float, damage: float) -> void:
	for th in w.wild.map.near(p, r + 0.8):
		if th.kind == WildThing.K.TOOTH or not th.still():
			continue
		var out := Vector3(th.pos.x - p.x, 0.0, th.pos.z - p.z).normalized()
		if th.kind == WildThing.K.TREE:
			w.wild.fell(w, th, out + dir * 0.3, owner, 1.1)
		else:
			w.wild.fling(w, th, out * 4.0 + dir * 3.0 + Vector3(0, up * clampf(1500.0 / th.mass, 0.4, 1.2), 0), owner)
	_people(w, p, r + 0.5, 4.0, damage * (1.0 + power), "stone", func(a: ActorState, _k: float) -> Vector3:
		return (a.pos - p).slide(Vector3.UP).normalized() * 3.5 + dir * 3.0 + Vector3(0, up * 0.95, 0), from + dir * float(data.long), _of(PEAK_REACH))


func _peak_breaks(w: CombatWorld) -> void:
	var p := from + dir * float(data.long)
	p.y = w.wild.map.height(p.x, p.z)
	at = p
	var reach := _of(PEAK_REACH)
	w.wild.map.mound(p, reach * 1.25, height * 0.11)
	w.wild.map.paint(p, reach * 1.05, WildMap.Tone.SOIL, 1.0, 0.6)
	w.wild.blast(w, p, reach * 1.5, 13.0, 15.0, owner)
	_people(w, p, reach, 9.0, 62.0 + 30.0 * power, "stone", func(a: ActorState, k: float) -> Vector3:
		return (a.pos - p).slide(Vector3.UP).normalized() * (5.0 + 5.0 * k) + Vector3(0, 11.0 + 9.0 * k, 0))
	data["broke"] = true
	life = t + 1.6


func _peak_rises(w: CombatWorld) -> void:
	var p := at
	var reach := _of(PEAK_REACH)
	data.peak = w.wild.tooth(w, Vector2(p.x, p.z), height, Vector3.UP + dir * 0.12, owner)
	data.teeth.append(data.peak)
	for ring: Array in [[7, 0.30, 0.56, 0.42], [9, 0.62, 0.30, 0.75]]:
		for i in int(ring[0]):
			var a := TAU * (i + w.rng.randf_range(-0.25, 0.25)) / int(ring[0]) + float(ring[1]) * 9.0
			var out := Vector3(cos(a), 0, sin(a))
			var q := p + out * reach * float(ring[1])
			data.teeth.append(w.wild.tooth(w, Vector2(q.x, q.z), height * float(ring[2]) * w.rng.randf_range(0.75, 1.15), Vector3.UP + out * float(ring[3]), owner))
	w.emit("great", {"id": id, "phase": "hit", "great": self, "element": element, "power": power, "at": p, "size": reach})


# ================================================================ water
# data: cols (Array of [k 0 to 1: how much of the wave stands here, y of the ground under it]), n (columns to either hand), lake (it came out of
# open water), high (what its height is now)

func _wave_begins(w: CombatWorld, a: ActorState) -> void:
	size = _of(WAVE_HALF)
	height = _of(WAVE_HIGH)
	life = _of(WAVE_LIFE)
	from = a.pos + dir * 5.0
	pos = from
	var lake := w.wild.map.in_pool(a.pos.x, a.pos.z)
	for i in 10:
		var q := a.pos + dir * i * 4.0
		lake = lake or w.wild.map.in_pool(q.x, q.z)
	if lake:
		height *= 1.2
	var n := int(size / COL)
	var cols: Array = []
	for i in n * 2 + 1:
		cols.append([1.0 - pow(absf(i - n) / float(n + 1), 2.0), w.wild.map.height(pos.x + side.x * (i - n) * COL, pos.z + side.z * (i - n) * COL)])
	data = {"cols": cols, "n": n, "lake": lake, "high": 0.0, "speed": 3.0, "way": 0.0}


## Where column i stands: the outer ones lag behind.
func column(i: int) -> Vector3:
	var x := (i - int(data.n)) * COL
	return pos + side * x - dir * (x * x) * 0.16 / size


func _wave(w: CombatWorld) -> bool:
	var map: WildMap = w.wild.map
	var grown := lerpf(SWELL / (1.2 if data.lake else 1.0), 1.0, smoothstep(0.0, 0.75, t)) * (1.0 - smoothstep(life * 0.72, life, t))
	data.high = height * grown
	data.speed = move_toward(float(data.speed), WAVE_SPEED, 26.0 * Sim.DT)
	pos += dir * float(data.speed) * Sim.DT
	data.way = float(data.way) + float(data.speed) * Sim.DT
	pos.y = maxf(map.height(pos.x, pos.z), WildMap.LEVEL)
	var n: int = data.n
	var standing := 0
	for i in data.cols.size():
		var c: Array = data.cols[i]
		var p := column(i)
		var g := maxf(map.height(p.x, p.z), WildMap.LEVEL)
		var ahead := maxf(map.height(p.x + dir.x * 2.5, p.z + dir.z * 2.5), WildMap.LEVEL)
		if ahead - g > 2.5 * CLIFF and ahead - g > float(data.high) * 0.45:
			if c[0] > 0.3 and float(data.high) > 1.0:
				w.emit("wave_breaks", {"at": p + dir * 2.0, "k": c[0] * float(data.high) / 10.0, "dir": dir})
			c[0] = maxf(0.0, float(c[0]) - 3.5 * Sim.DT)
		else:
			c[0] = minf(1.0 - pow(absf(i - n) / float(n + 1), 3.0) * 0.75, float(c[0]) + 0.9 * Sim.DT)
		c[1] = move_toward(float(c[1]), g, (9.0 + absf(g - float(c[1])) * 3.0) * Sim.DT)
		standing += int(float(c[0]) > 0.15)
	if w.tick % 5 == 0 and float(data.high) > 0.8:
		map.wash(pos - dir * 3.0, side, size * 0.94, dir, 2.0, 0.95)
		w.wild.douse(w, pos, size * 0.5)
		w.wild.douse(w, pos + side * size * 0.6, size * 0.45)
		w.wild.douse(w, pos - side * size * 0.6, size * 0.45)
		_wave_takes(w)
	_wave_carries(w)
	return t < life and standing > 0


## How high the water stands over p, and how deep in it that is: x m of water over the ground, y -1 (at the back) to 1 (at the lip). x 0: outside.
func water_at(p: Vector3) -> Vector2:
	var to := p - pos
	var x := to.dot(side)
	var i := roundi(x / COL) + int(data.n)
	if i < 0 or i >= data.cols.size():
		return Vector2.ZERO
	var z := to.dot(dir) + x * x * 0.16 / size
	var high: float = float(data.high) * float(data.cols[i][0])
	var back := 5.0 + high * 1.1
	if z > 1.6 + high * 0.12 or z < -back or high < 0.4:
		return Vector2.ZERO
	return Vector2(high * (1.0 if z > -high * 0.4 else 1.0 - smoothstep(high * 0.4, back, -z) * 0.75), z / back)


func _wave_takes(w: CombatWorld) -> void:
	for th in w.wild.map.near(pos - dir * 2.0, size + 2.0):
		if not th.still() or th.since == w.tick:
			continue
		var m := th.middle()
		var wet := water_at(m)
		if wet.x < 1.4:
			continue
		if th.kind == WildThing.K.TREE:
			if wet.x > th.h * 0.30 or th.hp < 500.0:
				if wet.x > th.h * 0.55:
					w.wild.fling(w, th, dir * 11.0 + Vector3(0, 4.5, 0), owner)
				else:
					w.wild.fell(w, th, dir, owner, 0.9)
		elif th.kind == WildThing.K.TOOTH:
			if th.h < wet.x * 0.8:
				w.wild.shatter(w, th, dir * 9.0, owner)
		elif th.mass < 900.0 * wet.x:
			w.wild.fling(w, th, dir * minf(14.0, 9000.0 * wet.x / th.mass + 4.0) + Vector3(0, 3.0, 0), owner)


func _wave_carries(w: CombatWorld) -> void:
	var speed: float = data.speed
	for th in w.wild.moving:
		if th.state != WildThing.S.FLIES:
			continue
		var wet := water_at(th.pos)
		var ground := maxf(w.wild.map.height(th.pos.x, th.pos.z), WildMap.LEVEL)
		if wet.x > 0.8 and th.pos.y < ground + wet.x * 0.8:
			var k := clampf(1800.0 / th.mass, 0.25, 1.0) * 0.12
			th.vel.x = lerpf(th.vel.x, dir.x * speed, k)
			th.vel.z = lerpf(th.vel.z, dir.z * speed, k)
			th.vel.y += (Sim.GRAVITY * 1.25 if th.kind == WildThing.K.TREE else Sim.GRAVITY * 0.7) * Sim.DT
			th.by = owner
	for a in w.actors:
		if a.id == owner or a.health <= 0.0:
			continue
		var wet := water_at(a.pos)
		if wet.x < 1.0 or a.pos.y > w.wild.map.height(a.pos.x, a.pos.z) + wet.x:
			continue
		a.wetness = 1.0
		if not hit.has(a.id):
			hit[a.id] = w.tick
			w.hit_actor(a, {"attacker": owner, "attack_id": attack, "damage": 34.0 + 22.0 * power, "balance": 160.0,
				"knock": dir * 9.0 + Vector3(0, 6.0, 0), "kind": "water", "from": a.pos - dir, "unblockable": true})
		a.grounded = false
		a.vel.x = lerpf(a.vel.x, dir.x * speed, 0.2)
		a.vel.z = lerpf(a.vel.z, dir.z * speed, 0.2)
		var top := maxf(w.wild.map.height(a.pos.x, a.pos.z), WildMap.LEVEL) + wet.x * 0.72
		a.vel.y = lerpf(a.vel.y, clampf((top - a.pos.y) * 3.0, -4.0, 9.0), 0.25)


# ================================================================ fire
# data: burst (false while it flies), way (0 to 1 of its flight), hot (1 to 0: the melt in the crater), crater (m), deep, water (it fell into some)

func _sun_begins(a: ActorState) -> void:
	size = _of(SUN_R)
	pos = sun_over(a, power)
	from = pos
	height = 9.0
	data = {"burst": false, "way": 0.0, "time": 0.75 + from.distance_to(at) / 62.0, "hot": 1.0, "crater": _of(CRATER), "deep": _of(DEEP), "water": false}
	life = 60.0


## Where the sun hangs over whoever gathers it.
static func sun_over(a: ActorState, pow01: float) -> Vector3:
	return a.pos + Vector3(0, SUN_UP + lerpf(SUN_R.x, SUN_R.y, pow01) * 0.7, 0) - a.forward() * 1.5


func _sun(w: CombatWorld) -> bool:
	if not data.burst:
		data.way = minf(1.0, float(data.way) + Sim.DT / float(data.time))
		var k: float = data.way
		k = k * k * (1.6 - 0.6 * k)               # it hangs for a moment, then it falls
		var was := pos
		pos = from.lerp(at, k) + Vector3(0, height * 4.0 * k * (1.0 - k) * (1.0 - k), 0)
		data["vel"] = (pos - was) / Sim.DT
		if w.tick % 4 == 0:
			for th in w.wild.map.near(pos, size * 2.0):
				if th.kind == WildThing.K.TREE and th.pos.y + th.h > pos.y - size * 1.6:
					w.wild.light(w, th, owner)
		if float(data.way) >= 1.0 or w.wild.map.height(pos.x, pos.z) > pos.y - size * 0.4:
			_sun_bursts(w)
		return true
	if data.has("after"):
		_sun_after(w)
	data.hot = maxf(0.0, float(data.hot) - Sim.DT / COOLS)
	if not data.water and w.tick % 6 == 0:
		if (w.wild.map.tone_at(at.x, at.z, WildMap.Tone.WET) > 0.6 or w.wild.map.in_pool(at.x, at.z)) and float(data.hot) > 0.12:
			data.hot = 0.12                       # a wave has gone over it, or the water has broken in
			w.emit("great", {"id": id, "phase": "quenched", "great": self, "at": at, "size": data.crater})
		if float(data.hot) > 0.25:
			for a in w.actors:
				if a.id != owner and a.health > 0.0 and Vector2(a.pos.x - at.x, a.pos.z - at.z).length() < float(data.crater) * 0.55 and a.grounded:
					w.harm(a, 1.4)
					a.vel = Vector3(a.pos.x - at.x, 0, a.pos.z - at.z).normalized() * 4.0 + Vector3(0, 7.0, 0)
					a.grounded = false
	return float(data.hot) > 0.0


func _sun_bursts(w: CombatWorld) -> void:
	data.burst = true
	at = Vector3(pos.x, w.wild.map.height(pos.x, pos.z), pos.z)
	var p := at
	var reach := _of(BURST)
	data.water = p.y < WildMap.LEVEL - 1.0
	if data.water:
		p.y = WildMap.LEVEL
		data.hot = 0.05
	w.wild.map.crater(p, data.crater, data.deep)
	data["after"] = 0
	_people(w, p, reach, reach, 95.0, "fire", func(a: ActorState, k: float) -> Vector3:
		return (a.pos - p).slide(Vector3.UP).normalized() * 17.0 * k + Vector3(0, 12.0 * k, 0))
	pos = at
	w.emit("great", {"id": id, "phase": "hit", "great": self, "element": element, "power": power, "at": p, "size": reach, "water": data.water})


## What one tick would be too short for: first what stood there flies, then the ground is black and the ring round it burns.
func _sun_after(w: CombatWorld) -> void:
	var reach := _of(BURST)
	var p := Vector3(at.x, WildMap.LEVEL if data.water else at.y, at.z)
	data.after = int(data.after) + 1
	if data.after == 1:
		w.wild.blast(w, p, reach, 17.0, 13.0, owner, not data.water)
		return
	data.erase("after")
	w.wild.map.paint(p, reach * 0.62, WildMap.Tone.CHAR, 1.0, 0.55)
	w.wild.map.paint(p, float(data.crater) * 1.4, WildMap.Tone.WET, -1.0)
	if not data.water:
		var n := int(reach * 1.3)
		for i in n:
			var a := TAU * i / n
			var r := reach * w.rng.randf_range(0.55, 0.95)
			w.wild.kindle(w, p + Vector3(cos(a) * r, 0, sin(a) * r), 1.2, owner)


# ================================================================ air
# data: fire 0 to 1 (it has fire in it), water 0 to 1 (it stands on water), strong 0 to 1 (it gathers and fades)

func _storm_begins(w: CombatWorld, a: ActorState) -> void:
	size = _of(STORM_REACH)
	height = _of(STORM_HIGH)
	life = _of(STORM_LIFE)
	pos = a.pos + dir * minf(9.0 + size * 0.45, maxf(6.0, Vector2(at.x - a.pos.x, at.z - a.pos.z).length()))
	pos.y = maxf(w.wild.map.height(pos.x, pos.z), WildMap.LEVEL)
	data = {"fire": 0.0, "water": 0.0, "strong": 0.0}


func _storm(w: CombatWorld) -> bool:
	var map: WildMap = w.wild.map
	data.strong = smoothstep(0.0, 1.1, t) * (1.0 - smoothstep(life - 1.0, life, t))
	var a := w.get_actor(owner)
	if a != null and a.health > 0.0:
		var want := at - pos
		if a.action != null and a.action.id == "great" and a.action.data.has("steer"):
			want = a.action.data.steer
		elif t > 1.0 and a.stun <= 0.0:
			var tgt := w.get_actor(a.lock_target)
			want = tgt.pos - pos if tgt != null and tgt.health > 0.0 else a.forward()
		want.y = 0.0
		if want.length() > 1.0:
			var most := deg_to_rad(STORM_TURN) * Sim.DT
			dir = dir.rotated(Vector3.UP, clampf(dir.signed_angle_to(want.normalized(), Vector3.UP), -most, most)).normalized()
			side = Vector3(-dir.z, 0.0, dir.x)
	pos += dir * STORM_SPEED * float(data.strong) * Sim.DT
	pos.y = move_toward(pos.y, maxf(map.height(pos.x, pos.z), WildMap.LEVEL), 14.0 * Sim.DT)
	if w.tick % 5 == 0:
		var over := map.in_pool(pos.x, pos.z)
		data.water = move_toward(float(data.water), 1.0 if over else 0.0, 0.10)
		var burns := not over and w.wild.burns_at(pos, 5.0 + size * 0.25)
		for g in w.wild.greats:
			burns = burns or (g.element == Sim.Element.FIRE and g.data.burst and float(g.data.hot) > 0.3 and g.at.distance_to(pos) < float(g.data.crater) + 4.0)
		data.fire = move_toward(float(data.fire), 1.0, 0.07) if burns else maxf(0.0, float(data.fire) - 0.012)
		if float(data.fire) > 0.4:
			w.wild.kindle(w, pos + Vector3(w.rng.randf_range(-1, 1), 0, w.rng.randf_range(-1, 1)) * 5.0, 1.5, owner, 6)
		if not over:
			map.paint(pos, 2.2 + 1.8 * power, WildMap.Tone.SOIL, 0.85)
		_storm_takes(w)
	_storm_turns(w)
	_storm_pulls(w)
	if t >= life:
		for th in took:
			if th.state == WildThing.S.WHIRLS:
				var out := Vector3(cos(th.angle), 0, sin(th.angle))
				th.state = WildThing.S.FLIES
				th.since = w.tick
				th.vel = (Vector3(-out.z, 0, out.x) * 11.0 + out * 6.0 + Vector3(0, 4.0, 0)) * w.rng.randf_range(0.7, 1.3)
		took.clear()
		return false
	return true


func _storm_takes(w: CombatWorld) -> void:
	var reach := size * (0.30 + 0.32 * float(data.strong))
	if float(data.strong) < 0.35:
		return
	for th in w.wild.map.near(pos, reach):
		if took.size() >= STORM_TAKES or w.wild.moving.size() >= Wild.MOST:
			return
		var d := Vector2(th.pos.x - pos.x, th.pos.z - pos.z).length()
		var pull := (1.0 - d / reach) * (0.5 + power) * float(data.strong)
		var holds := clampf(th.mass / 2600.0, 0.15, 3.0) if th.kind != WildThing.K.TREE else 0.32 + th.r * 0.5
		if th.kind == WildThing.K.TOOTH:
			if th.h < 5.0 and pull > 0.7:
				w.wild.shatter(w, th, Vector3.UP * 4.0, owner)
			continue
		if pull * w.rng.randf_range(0.4, 1.3) < holds * 0.55 or not w.wild.fling(w, th, Vector3(0, 3.0, 0), owner):
			continue
		_take(w, th)
	for th in w.wild.moving:
		if th.state == WildThing.S.FLIES and w.tick - th.since > 12 and took.size() < STORM_TAKES and Vector2(th.pos.x - pos.x, th.pos.z - pos.z).length() < reach and th.pos.y < pos.y + height * 0.7:
			_take(w, th)


func _take(w: CombatWorld, th: WildThing) -> void:
	th.state = WildThing.S.WHIRLS
	th.by = owner
	th.ring = maxf(1.5, Vector2(th.pos.x - pos.x, th.pos.z - pos.z).length())
	th.angle = atan2(th.pos.z - pos.z, th.pos.x - pos.x)
	th.rate = 0.0
	th.top = height * w.rng.randf_range(0.16, 0.62) * clampf(1500.0 / th.mass, 0.45, 1.15)
	th.spin = Vector3(w.rng.randf_range(-1, 1), w.rng.randf_range(-1, 1), w.rng.randf_range(-1, 1)) * (1.4 if th.kind == WildThing.K.TREE else 3.0)
	took.append(th)


## The funnel's radius at y metres over its foot.
func funnel(y: float) -> float:
	return (1.1 + 1.2 * power) + pow(maxf(0.0, y) / height, 1.35) * size * 0.62


func _storm_turns(w: CombatWorld) -> void:
	for i in range(took.size() - 1, -1, -1):
		var th := took[i]
		if th.state != WildThing.S.WHIRLS:
			took.remove_at(i)
			continue
		var up := th.pos.y - pos.y
		var want := funnel(up) + 1.0 + 0.6 * th.r
		th.ring = lerpf(th.ring, want, 0.02)
		th.rate = move_toward(th.rate, clampf(17.0 / maxf(2.0, th.ring), 0.9, 4.2), 2.2 * Sim.DT)
		th.angle += th.rate * Sim.DT
		var rises := 9.0 * float(data.strong) * clampf((th.top - up) / 6.0, -0.6, 1.0) - 1.5 * (1.0 - float(data.strong))
		var was := th.pos
		var y := maxf(was.y + rises * Sim.DT, w.wild.map.height(was.x, was.z) + th.r)
		th.pos = Vector3(pos.x + cos(th.angle) * th.ring, y, pos.z + sin(th.angle) * th.ring)
		th.vel = (th.pos - was) / Sim.DT
		var s := th.spin.length()
		if s > 0.01:
			th.turn = (Basis(th.spin / s, s * Sim.DT) * th.turn).orthonormalized()


func _storm_pulls(w: CombatWorld) -> void:
	for a in w.actors:
		if a.id == owner or a.health <= 0.0:
			continue
		var to := Vector3(pos.x - a.pos.x, 0.0, pos.z - a.pos.z)
		var d := to.length()
		var strong: float = data.strong
		if d > size or strong < 0.1:
			continue
		var n := to / maxf(0.1, d)
		var tangent := Vector3(-n.z, 0.0, n.x) * -1.0
		var k := (1.0 - d / size) * strong
		a.vel += (n * 26.0 + tangent * 17.0) * k * Sim.DT * (1.0 if a.grounded else 1.5)
		if d < 3.2 + 2.0 * power:
			if w.tick - int(hit.get(a.id, -999)) > 30:
				var first := not hit.has(a.id)
				hit[a.id] = w.tick
				if first:
					w.hit_actor(a, {"attacker": owner, "attack_id": attack, "damage": 12.0, "balance": 160.0, "knock": Vector3(0, 8, 0),
						"kind": "air", "from": pos, "unblockable": true})
				else:
					w.harm(a, 5.0 + 6.0 * float(data.fire))
			var up := a.pos.y - pos.y
			a.grounded = false
			a.vel.y = lerpf(a.vel.y, 9.0 if up < height * 0.32 else 0.0, 0.12) + Sim.GRAVITY * Sim.DT
			a.vel += tangent * 30.0 * Sim.DT
			var flat := Vector3(a.vel.x, 0, a.vel.z).limit_length(13.0)
			a.vel.x = flat.x + dir.x * STORM_SPEED * 0.12
			a.vel.z = flat.z + dir.z * STORM_SPEED * 0.12
