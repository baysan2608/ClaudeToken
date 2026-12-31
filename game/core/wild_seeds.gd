class_name WildSeeds
extends RefCounted
## What grows and stands on a piece of the open land before anybody came: woods and lone trees, boulders under the cliffs, ruins. Pure and
## the same every time (WildMap.make_chunk); a worker thread may run it.

const TREES := 5                 # models: 0 and 1 pines, 2 a round crown, 3 a cypress, 4 a young tree
const TREE_H := [12.5, 14.5, 9.5, 11.0, 5.0]       # m, at size 1
const TREE_R := [0.42, 0.50, 0.40, 0.30, 0.18]     # m, of the trunk
const BOULDERS := 4
const BLOCKS := 3
const CLEAR := 17.0              # m round the start that stay open
const RUIN := Vector2i(-2, -2)   # the chunk with the tower one sees from the start


static func sow(m: WildMap, c: WildMap.Chunk) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(c.key) ^ 0x5bd1e995
	var x0 := c.key.x * WildMap.CHUNK
	var z0 := c.key.y * WildMap.CHUNK
	var mid := Vector2(x0 + 16, z0 + 16)
	var ruin := c.key == RUIN or (mid.length() > 90.0 and rng.randf() < 0.075)
	if ruin and not _ruin(m, c, rng, mid if c.key != RUIN else Vector2(-46, -34)):
		ruin = false
	for gz in 4:
		for gx in 4:
			var ox := x0 + gx * 8.0
			var oz := z0 + gz * 8.0
			var thick := m.woods(ox + 4.0, oz + 4.0)
			var many := int(thick * 2.9 + rng.randf()) if thick > 0.04 else int(rng.randf() < 0.055)
			for k in many:
				var x := ox + rng.randf() * 8.0
				var z := oz + rng.randf() * 8.0
				var kind := _tree_for(rng, thick)
				var size := rng.randf_range(0.78, 1.22)
				if Vector2(x, z).length() < CLEAR or (ruin and Vector2(x, z).distance_to(mid) < 13.0):
					continue
				var y := _h(m, c, x, z)
				if y < 0.7 or m.land_slope(x, z) > 0.75:
					continue
				var t := _thing(c, WildThing.K.TREE, kind, Vector3(x, y - 0.1, z), rng.randf() * TAU, size)
				t.r = TREE_R[kind] * size
				t.h = TREE_H[kind] * size
				t.mass = 60.0 * t.h * size
				t.hp = 260.0 + 1100.0 * t.r
	for k in 3:
		var x := x0 + rng.randf() * 32.0
		var z := z0 + rng.randf() * 32.0
		var steep := m.land_slope(x, z)
		var near_rock := smoothstep(0.5, 2.0, absf(m.land(x + 14.0, z) - m.land(x - 14.0, z)) * 0.1 + absf(m.land(x, z + 14.0) - m.land(x, z - 14.0)) * 0.1)
		if rng.randf() > 0.16 + 0.8 * near_rock or steep > 0.8 or Vector2(x, z).length() < CLEAR:
			continue
		var y := _h(m, c, x, z)
		var size := rng.randf_range(0.5, 1.1) + rng.randf() * rng.randf() * (0.8 + 1.6 * near_rock)
		_boulder(c, rng, Vector3(x, y, z), size)
	if c.key == Vector2i(-1, -1):
		_boulder(c, rng, Vector3(-13.0, m.land(-13.0, -19.0), -19.0), 1.5)
		_boulder(c, rng, Vector3(-15.4, m.land(-15.4, -17.2), -17.2), 0.8)
	elif c.key == Vector2i(0, -1):
		_boulder(c, rng, Vector3(12.0, m.land(12.0, -23.0), -23.0), 1.15)


static func _boulder(c: WildMap.Chunk, rng: RandomNumberGenerator, p: Vector3, size: float) -> void:
	var t := _thing(c, WildThing.K.BOULDER, rng.randi() % BOULDERS, p - Vector3(0, 0.25 * size, 0), rng.randf() * TAU, size)
	t.r = 0.92 * size
	t.h = 1.45 * size
	t.mass = 2400.0 * size * size * size
	t.hp = 900.0 * size


static func _tree_for(rng: RandomNumberGenerator, thick: float) -> int:
	var k := rng.randf()
	if thick < 0.04:
		return 0 if k < 0.35 else (2 if k < 0.75 else 4)
	return 0 if k < 0.30 else (1 if k < 0.52 else (2 if k < 0.70 else (3 if k < 0.80 else 4)))


static func _h(m: WildMap, c: WildMap.Chunk, x: float, z: float) -> float:
	var ix := clampi(roundi(x) - c.key.x * WildMap.CHUNK, 0, 31)
	var iz := clampi(roundi(z) - c.key.y * WildMap.CHUNK, 0, 31)
	return minf(c.h[iz * WildMap.CHUNK + ix], m.land(x, z))


static func _thing(c: WildMap.Chunk, kind: int, variant: int, p: Vector3, yaw: float, size: float) -> WildThing:
	var t := WildThing.new()
	t.kind = kind
	t.variant = variant
	t.pos = p
	t.turn = Basis(Vector3.UP, yaw)
	t.size = size
	t.chunk = c.key
	t.id = (1 << 50) | ((c.key.x & 0xFFFFF) << 29) | ((c.key.y & 0xFFFFF) << 9) | c.things.size()
	c.things.append(t)
	return t


# ---- ruins: every block of them is a thing of its own, lying on those below

const BLOCK_R := 0.62
const BLOCK_H := 0.86


static func _ruin(m: WildMap, c: WildMap.Chunk, rng: RandomNumberGenerator, at: Vector2) -> bool:
	var y := m.land(at.x, at.y)
	if y < 1.2:
		return false
	for i in 8:
		if absf(m.land(at.x + cos(TAU * i / 8.0) * 5.0, at.y + sin(TAU * i / 8.0) * 5.0) - y) > 1.7:
			return false
	if c.key == RUIN or rng.randf() < 0.6:
		_tower(m, c, rng, at, 13 if c.key == RUIN else rng.randi_range(6, 12))
	else:
		_row(m, c, rng, at)
	return true


## A round tower, broken off slantwise at the top, with a door.
static func _tower(m: WildMap, c: WildMap.Chunk, rng: RandomNumberGenerator, at: Vector2, rows: int) -> void:
	const RING := 9
	var ro := BLOCK_R * 1.04 / sin(PI / RING)
	var base := INF
	for i in RING:
		base = minf(base, m.land(at.x + cos(TAU * i / RING) * ro, at.y + sin(TAU * i / RING) * ro))
	base -= 0.2
	var door := rng.randi() % RING
	var torn := rng.randf() * TAU
	var below: Array = []
	for j in rows:
		var here: Array = []
		for i in RING:
			var a := TAU * (i + 0.5 * (j % 2)) / RING
			var top := rows - 1.5 - 2.8 * (0.5 + 0.5 * cos(a - torn))
			if (j < 3 and i == door) or j > top:
				here.append(null)
				continue
			var p := Vector3(at.x + cos(a) * ro, base + j * BLOCK_H, at.y + sin(a) * ro)
			var t := _block(c, rng, p, PI * 0.5 - a)
			if j > 0:
				for k in ([i, (i + RING - 1) % RING] if j % 2 == 0 else [i, (i + 1) % RING]):
					if below[k] != null:
						t.rests_on.append((below[k] as WildThing).id)
			here.append(t)
		below = here
	for k in 5:
		var a := rng.randf() * TAU
		var r := ro + rng.randf_range(1.2, 5.0)
		var q := Vector2(at.x + cos(a) * r, at.y + sin(a) * r)
		var t := _block(c, rng, Vector3(q.x, m.land(q.x, q.y) - 0.15, q.y), rng.randf() * TAU)
		t.turn = Basis(Vector3(rng.randf() - 0.5, 0.2, rng.randf() - 0.5).normalized(), rng.randf_range(0.1, 0.5)) * t.turn


## A row of columns with some of its lintels left.
static func _row(m: WildMap, c: WildMap.Chunk, rng: RandomNumberGenerator, at: Vector2) -> void:
	var a := rng.randf() * PI
	var way := Vector2(cos(a), sin(a))
	for i in 5:
		var q := at + way * (i - 2) * 3.1
		var y := m.land(q.x, q.y) - 0.2
		var high := rng.randi_range(2, 6)
		var under: WildThing = null
		for j in high:
			var t := _block(c, rng, Vector3(q.x, y + j * BLOCK_H, q.y), -a)
			if under != null:
				t.rests_on.append(under.id)
			under = t


static func _block(c: WildMap.Chunk, rng: RandomNumberGenerator, p: Vector3, yaw: float) -> WildThing:
	var t := _thing(c, WildThing.K.BLOCK, rng.randi() % BLOCKS, p, yaw, 1.0)
	t.r = BLOCK_R
	t.h = BLOCK_H
	t.mass = 900.0
	t.hp = 420.0
	return t
