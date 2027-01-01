class_name Wild
extends RefCounted
## What goes on in the open land while a round runs: trees that go over, boulders and blocks that fly and roll, ruins that come down, fire that
## eats its way through grass and wood, and the great forms (Great). CombatWorld.wild, null in a court; the land itself is WildMap.

const MOST := 170                # things that may move at once; what comes on top stays where it is
const TREE_BURNS := 11.0         # s
const MOST_BURNING := 64         # trees at once
const GRASS_BURNS := 2.8         # s a cell of CELL metres burns ...
const CELL := 2.0
const PASSES := 0.62             # ... and the chance that it goes on to each neighbour
const FAR := 13                  # cells a fire gets from where it was lit
const MOST_CELLS := 230
const LEAPS := 6.5               # m from a burning tree to the next
const FELLS := 5.0               # m/s: slower than that nothing knocks over what stands
const REST := 1.1                # m/s
const FLIGHT := 14.0             # s after which it lies, whatever it does
const BURN_EVERY := 6            # ticks
const HOT := 5.0                 # damage a second in burning grass
const MOST_RUBBLE := 160         # boulders of broken teeth that stay; the oldest goes
const BREAKS := 4                # teeth of one blast that go to pieces on one tick
const AWAKE := 4                 # chunks round whoever walks there that are made in good time, one a tick

var map: WildMap
var moving: Array[WildThing] = []
var burning: Array[WildThing] = []
var grass := {}                  # Vector2i of CELL -> [s left, cells from where it was lit, by, may it go on]
var greats: Array[Great] = []
var teeth: Array[WildThing] = []
var next_great := 1              # ids of the great forms of this land
var rubble: Array[WildThing] = []
var _loose: Array = []           # [tick, thing]: blocks that have lost what they stood on
var _unsorted := false
var _breaking: Array = []        # [tooth, its speed, by]: teeth a blast has cracked, a few of them go each tick


func _init(m: WildMap) -> void:
	map = m


func step(w: CombatWorld) -> void:
	_wake(w)
	for t in map.undercut:
		t.by = -1
		_loose.append([w.tick, t])
		_unsorted = true
	map.undercut.clear()
	if _unsorted:                  # once a tick at most: a blast under a tower adds a hundred
		_unsorted = false
		_loose.sort_custom(_sooner)
	for i in mini(BREAKS, _breaking.size()):
		var q: Array = _breaking.pop_front()
		shatter(w, q[0], q[1], q[2])
	for g: Great in greats.duplicate():
		if not g.step(w):
			greats.erase(g)
			w.emit("great", {"id": g.id, "phase": "end", "great": g})
	while not _loose.is_empty() and int(_loose[0][0]) <= w.tick:
		var t: WildThing = _loose.pop_front()[1]
		if t.still() and not fling(w, t, Vector3(w.rng.randf_range(-1.0, 1.0), 0.0, w.rng.randf_range(-1.0, 1.0)), t.by):
			_loose.append([w.tick + 30, t])       # too much under way: it comes down in a moment
			_unsorted = true
	for i in range(moving.size() - 1, -1, -1):
		var t := moving[i]
		match t.state:
			WildThing.S.TIPS: _tip(w, t)
			WildThing.S.FLIES: _fly(w, t)
		if t.still() or t.state == WildThing.S.GONE:
			moving.remove_at(i)
	if w.tick % BURN_EVERY == 0:
		_burn(w)
	for a in w.actors:             # who stands on ground that heaves goes up with it: to walk on, half a metre of it at once is a wall
		a.pos.y = maxf(a.pos.y, map.height(a.pos.x, a.pos.z))


static func _sooner(a: Array, b: Array) -> bool:
	return a[0] < b[0] or a[0] == b[0] and (a[1] as WildThing).id < (b[1] as WildThing).id


## The land round whoever walks there is made a piece a tick, nearest first, so that no blow has to make much of it at once.
func _wake(w: CombatWorld) -> void:
	for a in w.actors:
		if a.is_dummy:
			continue
		var mid := Vector2i(floori(a.pos.x / WildMap.CHUNK), floori(a.pos.z / WildMap.CHUNK))
		for ring in AWAKE + 1:
			for z in range(-ring, ring + 1):
				for x in range(-ring, ring + 1):
					var k := mid + Vector2i(x, z)
					if maxi(absi(x), absi(z)) == ring and not map.chunks.has(k):
						map.chunk_of(k.x * WildMap.CHUNK, k.y * WildMap.CHUNK)
						return


# ================================================================ setting things going

## It leaves the ground with this speed. False when too much is under way already.
func fling(w: CombatWorld, t: WildThing, v: Vector3, by: int) -> bool:
	if t.state == WildThing.S.GONE or (t.still() and moving.size() >= MOST):
		return false
	if t.still() or t.state == WildThing.S.TIPS:
		_start(w, t, WildThing.S.FLIES)
	t.state = WildThing.S.FLIES
	t.vel = v
	t.by = by
	var across := Vector3(v.z, 0.0, -v.x)
	t.spin = (across + Vector3(w.rng.randf_range(-1, 1), w.rng.randf_range(-1, 1), w.rng.randf_range(-1, 1)) * 2.0) * (0.10 if t.kind == WildThing.K.TREE else 0.32 / maxf(0.5, t.r))
	return true


## A tree goes over towards `way`, on its foot. push: rad/s.
func fell(w: CombatWorld, t: WildThing, way: Vector3, by: int, push := 0.35) -> void:
	if t.kind != WildThing.K.TREE or t.state != WildThing.S.STANDS or moving.size() >= MOST:
		return
	var d := Vector3(way.x, 0.0, way.z)
	if d.length() < 0.01:
		d = Vector3(w.rng.randf_range(-1, 1), 0.0, w.rng.randf_range(-1, 1))
	_start(w, t, WildThing.S.TIPS)
	t.pos.y = map.height(t.pos.x, t.pos.z) - 0.1
	t.vel = d.normalized()
	t.lean = 0.03
	t.rate = push
	t.by = by
	w.emit("tree_cracks", {"thing": t, "at": t.pos})


func _start(w: CombatWorld, t: WildThing, state: int) -> void:
	var m := t.middle()
	map.lift(t)
	var was := t.state
	t.state = state
	if state != WildThing.S.TIPS:
		t.pos = m
	t.since = w.tick
	t.struck.clear()
	if was == WildThing.S.STANDS or was == WildThing.S.LIES:
		moving.append(t)
		w.emit("thing_loose", {"thing": t})
	if t.kind == WildThing.K.BLOCK:
		for u in map.near(m, 2.6):
			if u.kind == WildThing.K.BLOCK and u.rests_on.has(t.id):
				u.rests_on.clear()
				u.by = t.by
				_loose.append([w.tick + 2 + w.rng.randi() % 4, u])
				_unsorted = true
		t.rests_on.clear()


func _rest(w: CombatWorld, t: WildThing) -> void:
	t.state = WildThing.S.LIES
	t.since = w.tick
	t.vel = Vector3.ZERO
	t.spin = Vector3.ZERO
	if t.kind != WildThing.K.TREE:
		t.pos.y -= t.h * 0.5
	map.settle(t)
	w.emit("thing_rest", {"thing": t})


## A tooth of rock breaks into boulders; anything else is simply gone.
func shatter(w: CombatWorld, t: WildThing, v: Vector3, by: int) -> void:
	if t.state == WildThing.S.GONE:
		return
	var m := t.middle()
	var pieces: int = clampi(int(t.h / 3.0), 1, 4) if t.kind == WildThing.K.TOOTH else 0
	map.remove(t)
	teeth.erase(t)
	w.emit("thing_gone", {"thing": t, "at": m, "broken": true})
	for k in pieces:
		if moving.size() >= MOST:
			return
		var b := WildThing.new()
		b.kind = WildThing.K.BOULDER
		b.variant = w.rng.randi() % WildSeeds.BOULDERS
		b.size = clampf(t.r * w.rng.randf_range(0.45, 0.8), 0.35, 1.5)
		b.r = 0.92 * b.size
		b.h = 1.45 * b.size
		b.mass = 2400.0 * pow(b.size, 3.0)
		b.hp = 900.0 * b.size
		b.pos = t.pos + t.turn.y * t.h * (k + 0.5) / pieces - Vector3(0, b.h * 0.5, 0)
		map.add(b)
		fling(w, b, v * w.rng.randf_range(0.6, 1.1) + Vector3(w.rng.randf_range(-3, 3), w.rng.randf_range(1, 5), w.rng.randf_range(-3, 3)), by)
		rubble.append(b)
		_sweep(w)


## Broken rock does not pile up for ever: the oldest that lies still goes.
func _sweep(w: CombatWorld) -> void:
	var i := 0
	while rubble.size() > MOST_RUBBLE and i < rubble.size():
		var t := rubble[i]
		if t.state == WildThing.S.GONE:
			rubble.remove_at(i)
		elif t.still():
			rubble.remove_at(i)
			map.remove(t)
			w.emit("thing_gone", {"thing": t, "at": t.pos, "broken": false})
		else:
			i += 1


# ================================================================ how they move

func _tip(w: CombatWorld, t: WildThing) -> void:
	t.rate += 1.5 * Sim.GRAVITY / t.h * sin(t.lean) * Sim.DT
	var step_a := t.rate * Sim.DT
	t.lean += step_a
	t.turn = Basis(Vector3.UP.cross(t.vel).normalized(), step_a) * t.turn
	var crown := t.pos + t.turn.y * t.h * 0.85
	var near_top := t.pos + t.turn.y * t.h * 0.5
	if crown.y < map.height(crown.x, crown.z) + 0.55 * t.size or near_top.y < map.height(near_top.x, near_top.z) + t.r or t.lean > 2.2:
		var hit := _under(w, t)
		var way := t.vel
		t.state = WildThing.S.FLIES            # so that middle() is what it was
		t.pos = t.pos + t.turn.y * t.h * 0.5
		w.emit("tree_down", {"thing": t, "at": crown, "from": near_top, "dir": way, "hit": hit, "water": map.in_pool(crown.x, crown.z)})
		_rest(w, t)


## Who is under a falling tree.
func _under(w: CombatWorld, t: WildThing) -> Array[int]:
	var hit: Array[int] = []
	var end := t.pos + t.turn.y * t.h
	var attack := w.new_attack_id()
	for a in w.actors:
		var q := Geometry3D.get_closest_point_to_segment(a.chest(), t.pos, end)
		if a.health > 0.0 and a.id != t.by and q.distance_to(a.chest()) < 1.5 + t.r and q.distance_to(t.pos) > 1.0:
			w.hit_actor(a, {"attacker": t.by, "attack_id": attack, "damage": 24.0, "balance": 90.0, "knock": t.vel * 3.0 + Vector3(0, 2, 0),
				"kind": "stone", "from": a.pos - t.vel, "unblockable": true})
			hit.append(a.id)
	return hit


func _fly(w: CombatWorld, t: WildThing) -> void:
	var dt := Sim.DT
	t.vel.y -= Sim.GRAVITY * dt
	t.pos += t.vel * dt
	var turning := t.spin.length()
	if turning > 0.01:
		t.turn = (Basis(t.spin / turning, turning * dt) * t.turn).orthonormalized()
	var g := map.height(t.pos.x, t.pos.z)
	var under := t.h * 0.5 if t.kind != WildThing.K.TREE else maxf(t.r + 0.2, absf(t.turn.y.y) * t.h * 0.42)
	var wet := g < WildMap.LEVEL and t.pos.y < WildMap.LEVEL
	if wet:
		if not t.struck.has(-1):
			t.struck[-1] = true
			if t.vel.length() > 3.0:
				w.emit("splash", {"at": Vector3(t.pos.x, WildMap.LEVEL, t.pos.z), "k": clampf(t.vel.length() * sqrt(t.mass) / 700.0, 0.15, 1.5)})
		t.vel *= 0.90
		t.spin *= 0.92
		if t.kind == WildThing.K.TREE:
			t.vel.y += (WildMap.LEVEL - t.pos.y) * 22.0 * dt + Sim.GRAVITY * dt
			t.turn = _flat(t.turn, 0.06)
			if t.vel.length() < 0.6 and absf(t.pos.y - WildMap.LEVEL) < 0.4:
				t.fire = 0.0
				_rest(w, t)
				return
	if t.pos.y - under < g:
		t.pos.y = g + under
		var n := map.normal(t.pos.x, t.pos.z)
		var into := -t.vel.dot(n)
		if into > 0.0:
			var bounce := 0.32 if t.kind == WildThing.K.BOULDER else 0.18 if t.kind == WildThing.K.BLOCK else 0.06
			var along := t.vel + n * into
			along *= 0.94 if t.kind == WildThing.K.BOULDER else 0.80 if t.kind == WildThing.K.BLOCK else 0.72
			if into > 3.0:
				w.emit("thud", {"at": Vector3(t.pos.x, g, t.pos.z), "k": clampf(into * sqrt(t.mass) / 900.0, 0.05, 2.0), "thing": t, "wet": wet})
				if t.kind == WildThing.K.BOULDER and into * t.mass > 60000.0 and not wet:
					map.crater(t.pos, 1.3 * t.r, 0.4 * t.r)
			t.vel = along + n * (into * bounce if into > 1.5 else 0.0)
			t.spin = t.spin.lerp(n.cross(along) / maxf(0.4, under), 0.6)
		if t.kind == WildThing.K.TREE:
			t.turn = _flat(t.turn, 0.12)
		var steep := map.rise(t.pos.x, t.pos.z).length()
		if t.vel.length() < REST and (steep < 0.75 or t.kind == WildThing.K.TREE) and (t.kind != WildThing.K.TREE or absf(t.turn.y.y) < 0.35 + steep):
			_rest(w, t)
			return
	if float(w.tick - t.since) * dt > FLIGHT:
		t.pos.y = minf(t.pos.y, map.height(t.pos.x, t.pos.z) + under)     # not left in the air
		_rest(w, t)
		return
	var speed := t.vel.length()
	if speed > FELLS and (w.tick + t.id) % 2 == 0:
		_meets(w, t, speed)


## What it runs into on its way: trees go over, blocks are knocked out, people are hit.
func _meets(w: CombatWorld, t: WildThing, speed: float) -> void:
	for u in map.near(t.pos, t.r + 1.4):
		if u == t or not u.solid() or t.pos.y - t.r > u.pos.y + u.h or t.pos.y + t.r < u.pos.y \
				or Vector2(u.pos.x - t.pos.x, u.pos.z - t.pos.z).length() > t.r + u.r + 0.15 or (u.by == t.by and u.kind == WildThing.K.BLOCK and u.since == w.tick):
			continue
		_blow(w, u, t.vel, t.mass * speed * 0.5, t.by)
		if u.mass > t.mass * 0.4:
			t.vel *= 0.72
	for a in w.actors:
		if a.health <= 0.0 or a.id == t.by or t.struck.has(a.id) or a.chest().distance_to(t.pos) > t.r + 0.75:
			continue
		t.struck[a.id] = true
		var k := clampf(sqrt(t.mass) * speed / 500.0, 0.15, 1.4)
		w.hit_actor(a, {"attacker": t.by, "attack_id": w.new_attack_id(), "damage": 30.0 * k, "balance": 90.0 * k,
			"knock": t.vel * minf(0.7, k) + Vector3(0, 3.0 * k, 0), "kind": "stone", "from": t.pos})


static func _flat(b: Basis, k: float) -> Basis:
	var y := b.y
	var flat := Vector3(y.x, 0.0, y.z)
	if flat.length() < 0.05:
		flat = b.x * Vector3(1, 0, 1)
	var axis := y.cross(flat.normalized())
	if axis.length() < 1e-4:
		return b
	return (Basis(axis.normalized(), minf(1.0, axis.length()) * k) * b).orthonormalized()


# ================================================================ blows

## A blow of kgms along `dir` against one thing.
func _blow(w: CombatWorld, t: WildThing, dir: Vector3, kgms: float, by: int) -> void:
	t.hp -= kgms
	var way := dir.normalized()
	match t.kind:
		WildThing.K.TREE:
			if t.hp <= 0.0:
				fell(w, t, way, by, clampf(kgms / 1500.0, 0.25, 1.4))
			else:
				w.emit("thing_shakes", {"thing": t, "at": t.pos, "k": clampf(kgms / 900.0, 0.1, 1.0), "dir": way})
		WildThing.K.TOOTH:
			if t.hp <= 0.0:
				shatter(w, t, way * minf(9.0, kgms / 700.0), by)
		_:
			var v := kgms / t.mass
			if v > 0.45:
				fling(w, t, way * minf(14.0, v * 3.0 + 1.5) + Vector3(0, minf(5.0, 1.0 + v), 0), by)


## A flying stone, a sent wall or the like meets something here (Cover.struck asks this first in the open land).
func struck(w: CombatWorld, p: Vector3, pad: float, dir: Vector3, kgms: float, by: int) -> bool:
	for t in map.near(p, pad + 3.0):
		if t.solid() and p.y < t.pos.y + t.h + pad and Vector2(p.x - t.pos.x, p.z - t.pos.z).length() < t.r + pad:
			_blow(w, t, dir if Vector2(dir.x, dir.z).length() > 0.1 else t.pos - p, kgms * 1.6, by)
			return true
	return false


## The cyclone of `a`: what is light goes, trees bend, flames leap up.
func blown(w: CombatWorld, a: ActorState, dir: Vector3, reach: float, cone: float, kgms: float) -> void:
	for t in map.near(a.pos, reach + 1.0):
		var to := Vector3(t.pos.x - a.pos.x, 0.0, t.pos.z - a.pos.z)
		if t.still() and to.length() < reach and to.normalized().dot(dir) >= cos(deg_to_rad(cone)):
			_blow(w, t, dir, kgms * 2.2, a.id)


## Everything within r of p is thrown off, the nearer the harder. push, up: m/s at the middle.
func blast(w: CombatWorld, p: Vector3, r: float, push: float, up: float, by: int, burns := false) -> void:
	for t in map.near(p, r):
		if not t.still():
			continue
		var to := Vector3(t.pos.x - p.x, 0.0, t.pos.z - p.z)
		var k := 1.0 - to.length() / r
		var way := to.normalized() if to.length() > 0.1 else Vector3(w.rng.randf_range(-1, 1), 0, w.rng.randf_range(-1, 1)).normalized()
		if burns and t.kind == WildThing.K.TREE:
			light(w, t, by)
		if t.kind == WildThing.K.TOOTH:
			if k > 0.35:
				_breaking.append([t, way * push * k, by])
		elif t.kind == WildThing.K.TREE and k < 0.45:
			if t.state == WildThing.S.STANDS and k > 0.12:
				fell(w, t, way, by, 0.4 + 2.2 * k)
		else:
			var light_k := clampf(1500.0 / t.mass, 0.35, 1.25)
			fling(w, t, (way * push * (0.35 + k) + Vector3(0, up * (0.3 + k), 0)) * light_k * w.rng.randf_range(0.75, 1.2), by)


# ================================================================ fire

func light(w: CombatWorld, t: WildThing, by: int) -> void:
	if t.kind != WildThing.K.TREE or t.fire > 0.0 or t.burnt >= 1.0 or t.state == WildThing.S.GONE or burning.size() >= MOST_BURNING:
		return
	t.fire = TREE_BURNS * w.rng.randf_range(0.7, 1.2)
	t.by = by if t.still() else t.by
	burning.append(t)
	w.emit("thing_lit", {"thing": t, "at": t.pos})


## Fire over r metres round p: the grass and what stands in it.
func kindle(w: CombatWorld, p: Vector3, r: float, by: int, fresh := 0) -> void:
	for t in map.near(p, r):
		light(w, t, by)
	var n := ceili(r / CELL)
	var mid := cell(p)
	for z in range(-n, n + 1):
		for x in range(-n, n + 1):
			if Vector2(x, z).length() * CELL <= r:
				_catch(w, mid + Vector2i(x, z), fresh, by)


## The flame out of somebody's hands: what is in its cone burns.
func flame(w: CombatWorld, a: ActorState, dir: Vector3, reach: float, cone: float) -> void:
	for t in map.near(a.pos + dir * reach * 0.5, reach * 0.5 + 1.0):
		var to := Vector3(t.pos.x - a.pos.x, 0.0, t.pos.z - a.pos.z)
		if to.length() < reach + t.r and (to.length() < 0.8 or to.normalized().dot(dir) > cos(deg_to_rad(cone))):
			light(w, t, a.id)
	for k: float in [0.45, 0.7, 0.95]:
		kindle(w, a.pos + dir * reach * k, 0.8, a.id, 5)


func lash(w: CombatWorld, a: ActorState, dir: Vector3, reach: float) -> void:
	var p := a.pos + dir * reach * 0.6
	douse(w, p, reach * 0.55)
	map.paint(p, reach * 0.5, WildMap.Tone.WET, 0.6)


static func cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


static func cell_at(k: Vector2i) -> Vector2:
	return Vector2((k.x + 0.5) * CELL, (k.y + 0.5) * CELL)


func _catch(w: CombatWorld, k: Vector2i, far: int, by: int) -> bool:
	if grass.has(k) or far > FAR or grass.size() >= MOST_CELLS:
		return false
	var p := cell_at(k)
	if map.tone_at(p.x, p.y, WildMap.Tone.CHAR) > 0.3 or map.tone_at(p.x, p.y, WildMap.Tone.WET) > 0.35 or map.tone_at(p.x, p.y, WildMap.Tone.SOIL) > 0.6:
		return false
	var kind := map.ground_kind(p.x, p.y)
	if kind != "grass":
		return false
	grass[k] = [GRASS_BURNS * w.rng.randf_range(0.7, 1.3), far, by, true]
	return true


func _burn(w: CombatWorld) -> void:
	var dt := BURN_EVERY * Sim.DT
	for t: WildThing in burning.duplicate():
		t.fire -= dt
		t.burnt = minf(1.0, t.burnt + dt / (TREE_BURNS * 0.75))
		if t.fire <= 0.0 or t.state == WildThing.S.GONE:
			t.fire = 0.0
			burning.erase(t)
			w.emit("thing_out", {"thing": t})
			if t.state == WildThing.S.STANDS and w.rng.randf() < 0.35:
				fell(w, t, Vector3.ZERO, t.by, 0.1)
		elif t.still() and w.rng.randf() < 0.09:
			var m := t.middle()
			for u in map.near(m, LEAPS):
				if u.kind == WildThing.K.TREE and u.fire <= 0.0 and u.burnt <= 0.0 and w.rng.randf() < 0.4:
					light(w, u, t.by)
			kindle(w, m, 1.0, t.by, 7)
	for k: Vector2i in grass.keys():
		var c: Array = grass[k]
		c[0] -= dt
		if c[3] and c[0] < GRASS_BURNS * 0.62:
			c[3] = false
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if w.rng.randf() < PASSES:
					_catch(w, k + d, int(c[1]) + 1, int(c[2]))
			var here := cell_at(k)
			for t in map.near(Vector3(here.x, 0, here.y), 1.6):
				if w.rng.randf() < 0.4:
					light(w, t, int(c[2]))
		if c[0] <= 0.0:
			grass.erase(k)
			var p := cell_at(k)
			map.paint(Vector3(p.x, 0, p.y), 1.9, WildMap.Tone.CHAR, 0.92, 0.6)
	for a in w.actors:
		if a.health > 0.0 and a.grounded and a.element != Sim.Element.FIRE and grass.has(cell(a.pos)) and not Ride.on(a):
			w.harm(a, HOT * dt)


## Water, or no air left: fires within r of p go out.
func douse(w: CombatWorld, p: Vector3, r: float) -> int:
	var n := 0
	for t: WildThing in burning.duplicate():
		if Vector2(t.pos.x - p.x, t.pos.z - p.z).length() < r + 1.0:
			t.fire = 0.0
			burning.erase(t)
			w.emit("thing_out", {"thing": t, "doused": true})
			n += 1
	for k: Vector2i in grass.keys():
		var q := cell_at(k)
		if Vector2(q.x - p.x, q.y - p.z).length() < r + 1.0:
			grass.erase(k)
			map.paint(Vector3(q.x, 0, q.y), 1.7, WildMap.Tone.CHAR, 0.6, 0.5)
			n += 1
	return n


## Is there fire within r of p?
func burns_at(p: Vector3, r: float) -> bool:
	var n := ceili(r / CELL)
	var mid := cell(p)
	for z in range(-n, n + 1):
		for x in range(-n, n + 1):
			if grass.has(mid + Vector2i(x, z)):
				return true
	for t in burning:
		if Vector2(t.pos.x - p.x, t.pos.z - p.z).length() < r:
			return true
	return false


# ================================================================ teeth of rock

const MOST_TEETH := 90
const TOOTH_KINDS := 3


## A tooth `high` metres long breaks out of the ground here, leaning along `lean` (its own axis, up is 1).
func tooth(w: CombatWorld, at: Vector2, high: float, lean: Vector3, by: int) -> WildThing:
	if teeth.size() >= MOST_TEETH:
		var old: WildThing = teeth.pop_front()
		map.remove(old)
		w.emit("thing_gone", {"thing": old, "at": old.pos, "broken": false})
	var t := WildThing.new()
	t.kind = WildThing.K.TOOTH
	t.variant = w.rng.randi() % TOOTH_KINDS
	t.size = high
	t.r = high * 0.17
	t.h = high * 0.92
	t.mass = 3000.0 * t.r * t.r * high
	t.hp = 1500.0 + 700.0 * high * maxf(1.0, pow(high / 6.0, 2.0))      # as strong as it is thick: what falls back on a peak does not fell it
	t.born = w.tick
	t.by = by
	var y := lean.normalized()
	var x := Vector3(cos(at.x * 7.3), 0.0, sin(at.y * 5.1))
	x = (x - y * x.dot(y)).normalized()
	t.turn = Basis(x, y, x.cross(y)).orthonormalized()
	t.pos = Vector3(at.x, map.height(at.x, at.y) - high * 0.08, at.y)
	map.add(t)
	teeth.append(t)
	w.emit("tooth", {"thing": t, "at": t.pos})
	return t
