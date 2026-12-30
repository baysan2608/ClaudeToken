class_name WorldForce
extends RefCounted
## What the court feels of the fight: the last few pushes (a gust, a wall coming down, a stone in the pool) and how old they are, for the shaders
## of cloth, leaves, lanterns and water (shaders/env_push.gdshaderinc). Presentation only, no nodes, no draws.
##
## FxDirector reports pushes and moves the clock on; the clock stands still while a contact is held, so banners freeze with everything else.
## Godot has no arrays among its global shader parameters: a mat4 holds four pushes as its columns.
##   push_at    pushes of air: x, z, radius (m), birth (s of push_clock)
##   push_ring  pushes of water, the same
##   push_how   strength of the air push of this column, strength of the water push of this column (0..1.5); zw: the blows the ground carries, two
##              columns to a blow: x, z | birth, strength. They are over in half a second, so two at a time are enough and no fourth matrix is needed
## Air, water and ground keep places of their own, so wading never costs a gust its place. A push stays in its column until it is over. One column is always
## empty or fading: what is weakest by now lets go over FADE seconds as soon as the others are taken, and nothing ever jumps back.

const SLOTS := 4
const LIFE := 4.5                # s after which nothing moves any more
const FADE := 0.4                # s in which a push lets go
const SPEED := 14.0              # m/s at which a push of air travels
const DECAY := 1.7               # per second
const SWING := 5.4               # rad/s of cloth that was pushed
const SHAKES := 2                # blows in the ground at a time ...
const RUN := 18.0                # m/s at which one runs out ...
const REACH := 4.0               # m, and how far
const HOP := 0.30                # s that what lies loose is off the floor
const SHAKE_LIFE := 0.7          # s
const WADE_S := 0.9              # s of way that make the wake of somebody who wades ...
const WADE_LIFE := 1.3           # s, and how long it is seen after he has stopped
const STRIDE := 6.0              # m of way it can hold


## The pushes of one kind. `hold`, `decay`: how long (s) and how fast (per s) what they moved stays moved; it decides which is the weakest.
class Lane:
	var slots := SLOTS
	var at: Array[Vector4] = []
	var power := PackedFloat32Array()
	var ends := PackedFloat32Array()      # when it will have let go
	var _hold := 0.0
	var _decay := 0.0
	var _life := LIFE
	var _fade := FADE
	var _next := Vector4.ZERO             # came while every column was taken, and waits for the one that is fading
	var _next_power := 0.0

	func _init(hold: float, decay: float, life := LIFE, fade := FADE, places := SLOTS) -> void:
		_hold = hold
		_decay = decay
		_life = life
		_fade = fade
		slots = places
		for i in SLOTS:
			at.append(Vector4.ZERO)
		power.resize(SLOTS)
		ends.resize(SLOTS)

	func clear() -> void:
		power.fill(0.0)
		_next_power = 0.0

	func count() -> int:
		return SLOTS - power.count(0.0)

	func add(p: Vector4, strength: float, now: float, life := _life) -> void:
		var free := power.find(0.0)
		if free < 0 or free >= slots:
			if strength > _next_power:
				_next = p
				_next_power = strength
			return
		at[free] = p
		power[free] = strength
		ends[free] = now + life
		var staying := 0
		var weakest := free
		for i in slots:
			if power[i] > 0.0 and ends[i] > now + _fade:
				staying += 1
				if _left(i, now) < _left(weakest, now):
					weakest = i
		if staying >= slots:
			ends[weakest] = now + _fade

	## Strength of push `i` as the shaders get it.
	func felt(i: int, now: float) -> float:
		return power[i] * clampf((ends[i] - now) / _fade, 0.0, 1.0)

	## Forgets what is over and lets in what waits; true while the shaders have to be told.
	func advance(now: float) -> bool:
		var news := false
		for i in SLOTS:
			if power[i] > 0.0 and now > ends[i] - _fade:
				news = true
				if now >= ends[i]:
					power[i] = 0.0
		if _next_power > 0.0 and power.find(0.0) >= 0 and power.find(0.0) < slots:
			var strength := _next_power
			_next_power = 0.0
			add(Vector4(_next.x, _next.y, _next.z, now), strength, now)
		return news

	func _left(i: int, now: float) -> float:
		return power[i] * exp(-_decay * maxf(now - at[i].w - _hold, 0.0))


static var air := Lane.new(0.7, 0.8)
static var water := Lane.new(0.0, 0.85)
static var ground := Lane.new(0.0, 2.0, SHAKE_LIFE, 0.12, SHAKES)
static var _clock := 0.0


## Something pushed at `p`: `air_power` (swings cloth and lifts leaves) and `water_power` (a ring on the pool) 0..1.5, felt out to `radius` metres.
static func push(p: Vector3, air_power: float, water_power: float, radius: float) -> void:
	if radius <= 0.0 or (air_power <= 0.0 and water_power <= 0.0):
		return
	var at := Vector4(p.x, p.z, radius, _clock)
	if air_power > 0.0:
		air.add(at, minf(air_power, 1.5), _clock)
	if water_power > 0.0:
		water.add(at, minf(water_power, 1.5), _clock)
	_send()


## Legs in the pool draw a wake behind them, and none at all when fewer than two columns would be left for what strikes the water. Returns the column
## (-1: none), for wade_on().
static func wade(p: Vector3, strength: float) -> int:
	if water.count() + 2 < water.slots or water.count() == 0:
		var i := water.power.find(0.0)
		if i >= 0 and i < water.slots:
			water.add(Vector4(p.x, p.z, -1.0, _clock), strength, _clock, WADE_LIFE)
			_send()
			return i
	return -1


## The wader of column `i` was at `from` `span` s ago (WADE_S at most) and is at `to` now. Where the radius of a blow stands, his way does, below zero: one of
## 128 directions, and its length as the part behind the point (shares of STRIDE). False: the column is no longer his, or is letting go.
static func wade_on(i: int, from: Vector3, to: Vector3, span: float) -> bool:
	if i < 0 or water.power[i] <= 0.0 or water.at[i].z >= 0.0 or water.ends[i] <= _clock + FADE:
		return false
	var way := Vector2(to.x - from.x, to.z - from.z)
	water.at[i] = Vector4(from.x, from.z, -(1.0 + float(posmod(roundi(way.angle() / TAU * 128.0), 128)) + clampf(way.length() / STRIDE, 0.0, 0.99)), _clock - span)
	water.ends[i] = _clock + WADE_LIFE
	_send()
	return true


## A blow of `strength` (0..1) goes into the floor at `p` and runs out through it: what lies loose hops as it passes, up to REACH metres away.
static func shake(p: Vector3, strength: float) -> void:
	if strength > 0.0:
		ground.add(Vector4(p.x, p.z, REACH, _clock), minf(strength, 1.0), _clock)
		_send()


## Once per drawn frame, with the time that passes in the picture (0 while it is held).
static func advance(dt: float) -> void:
	if count() == 0:
		return
	_clock += dt
	var news := air.advance(_clock)
	news = water.advance(_clock) or news
	news = ground.advance(_clock) or news
	if count() == 0:
		_clock = 0.0             # the clock never grows large enough to lose precision
	if news:
		_send()
	else:
		RenderingServer.global_shader_parameter_set(&"push_clock", _clock)


## How many columns the shaders of this tier look at; one of them is kept for the push that is letting go.
static func look_at(air_slots: int, water_slots: int) -> void:
	if air.slots != air_slots or water.slots != water_slots:
		air.slots = air_slots
		water.slots = water_slots
		still()


## A new court, a new fight: everything hangs still.
static func still() -> void:
	air.clear()
	water.clear()
	ground.clear()
	_clock = 0.0
	_send()


static func count() -> int:
	return air.count() + water.count() + ground.count()


## How far cloth and leaves at `p` are pushed (m, before their own freedom), the same as env_pushed() in the shader. For tests and tools.
static func swing_at(p: Vector3) -> Vector3:
	return _sum(p, func(age: float) -> float: return exp(-DECAY * age) * sin(SWING * age))


## Where something that lay loose at `p` has been carried by now, along the floor; `drift` of env_pushed().
static func drift_at(p: Vector3) -> Vector3:
	return _sum(p, func(age: float) -> float: return minf(age * 1.6, 1.0) * exp(-0.8 * maxf(age - 0.7, 0.0)))


## How high (0..1) something loose at `p` is off the floor from the blows that run through it: env_shaken() in the shader. A stone jumps by a centimetre of it.
static func hop_at(p: Vector3) -> float:
	var out := 0.0
	for i in SHAKES:
		var power := ground.felt(i, _clock)
		if power <= 0.0:
			continue
		var g := ground.at[i]
		var d := Vector2(p.x - g.x, p.z - g.y).length()
		var u := (_clock - g.w - d / RUN) / HOP
		if u > 0.0 and u < 1.0:
			out = maxf(out, power * (1.0 - smoothstep(REACH * 0.55, REACH, d)) * 4.0 * u * (1.0 - u))
	return out


static func _sum(p: Vector3, course: Callable) -> Vector3:
	var out := Vector3.ZERO
	for i in air.slots:
		var a := air.at[i]
		var d := Vector3(p.x - a.x, 0.0, p.z - a.y)
		var r := d.length()
		var age := _clock - a.w - r / SPEED
		var power := air.felt(i, _clock)
		if power > 0.0 and age > 0.0:
			out += d / maxf(r, 0.3) * (power * (1.0 - smoothstep(0.3 * a.z, a.z, r)) * float(course.call(age)))
	return out


static func _send() -> void:
	var at := Projection(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO)
	var ring := at
	var how := at
	for i in SLOTS:
		at[i] = air.at[i]
		ring[i] = water.at[i]
		var g := ground.at[i / 2]
		var strong := ground.felt(i / 2, _clock)
		how[i] = Vector4(air.felt(i, _clock), water.felt(i, _clock), g.x if i % 2 == 0 else g.w, g.y if i % 2 == 0 else strong)
	RenderingServer.global_shader_parameter_set(&"push_at", at)
	RenderingServer.global_shader_parameter_set(&"push_ring", ring)
	RenderingServer.global_shader_parameter_set(&"push_how", how)
	RenderingServer.global_shader_parameter_set(&"push_clock", _clock)
