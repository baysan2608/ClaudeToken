class_name WildMap
extends ArenaMap
## The land beyond the walls. It has no end: hills, mesas, rivers, lakes, woods and ruins come out of a few layers of noise, 32 m at a time, as
## somebody walks there, and what is broken stays broken. It answers the same questions as a court (ground, water, what pushes, what is in sight).
##
## A chunk is CHUNK x CHUNK heights, one a metre, with the state of the ground and the things that stand on it. land() and make_chunk() are pure:
## a worker thread may call them. Everything that reads or writes `chunks` belongs to the main thread.

const CHUNK := 32
const LEVEL := 0.0               # of all open water
const WADE := 0.95               # m: no deeper does anybody sink
const STEEP := 1.25              # rise per metre up which nobody walks
const CELL := 8.0                # m, of the grid by which things are found
const WIDEST := 5.5              # m, the radius of the broadest thing there can be (the great tooth)
const DEEPEST := -16.0
const HOME := 120.0              # m round the start that are laid out by hand
const NOBODY := Vector3(1.0e5, LEVEL, 1.0e5)      # where the nearest water is when there is none

## What the ground has been through, 0 to 1 a sample: torn up, burnt, wet, frozen.
enum Tone { SOIL, CHAR, WET, FROST }


class Chunk:
	extends RefCounted
	var key := Vector2i.ZERO
	var h := PackedFloat32Array()
	var tone := PackedByteArray()      # four a sample (Tone)
	var things: Array[WildThing] = []
	var edited := false


var chunks := {}                 # Vector2i -> Chunk
var things := {}                 # id -> WildThing: all that are there now
var dirty := {}                  # Vector2i -> 1 stained, 2 of another shape: chunks that have changed since somebody looked (the view empties it)
var moved: Array[WildThing] = []      # things that went up or down with the ground under them (the view empties it)
var undercut: Array[WildThing] = []   # blocks the ground was dug away under: Wild lets them fall
var _cells := {}                 # Vector2i -> Array[WildThing]
var _last: Chunk = null
var _next := 1                   # ids of things nobody grew (teeth)
var _base := FastNoiseLite.new()
var _hills := FastNoiseLite.new()
var _mesa := FastNoiseLite.new()
var _river := FastNoiseLite.new()
var _fine := FastNoiseLite.new()
var _wood := FastNoiseLite.new()


static func make_wild(seed_value: int = 7) -> WildMap:
	return WildMap.new(seed_value)


func _init(seed_value: int = 7) -> void:
	id = "wild"
	open = true
	half_size = 1.0e7
	pool_min = Vector2.ZERO
	pool_max = Vector2.ZERO
	metal_min = Vector2.ZERO
	metal_max = Vector2.ZERO
	pool_level = LEVEL
	pool_floor = LEVEL - WADE
	player_spawn = Vector3(0, 0, 8)
	opponent_spawn = Vector3(0, 0, -8)
	for l: Array in [[_base, 0.0012, 2, 0], [_hills, 0.0075, 3, 1], [_mesa, 0.0027, 3, 2], [_river, 0.0016, 2, 3], [_fine, 0.09, 2, 4], [_wood, 0.013, 2, 5]]:
		var n: FastNoiseLite = l[0]
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = l[1]
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = l[2]
		n.seed = seed_value * 101 + int(l[3])


# ================================================================ the land as it was made

## Its height at x, z before anybody touched it. Pure.
func land(x: float, z: float) -> float:
	var near := 1.0 - smoothstep(HOME * 0.45, HOME, Vector2(x, z).length())
	var hl := _hills.get_noise_2d(x, z)
	var fine := _fine.get_noise_2d(x, z)
	var h := 6.0 + _base.get_noise_2d(x, z) * 11.0 + hl * 7.0
	# Mesas: a slope of rubble, then two or three walls of rock with ledges between them.
	var m := _mesa.get_noise_2d(x, z) + hl * 0.05 + fine * 0.012
	var rock := smoothstep(0.10, 0.24, m) * 9.0 + smoothstep(0.235, 0.262, m) * 24.0 + smoothstep(0.318, 0.340, m) * 19.0 + smoothstep(0.425, 0.445, m) * 15.0
	# Rivers wind through the lowland and cut their gorges through the rock.
	var r := absf(_river.get_noise_2d(x, z) + hl * 0.012)
	var bank := smoothstep(0.012, 0.050, r)
	h = lerpf(-3.4, maxf(h, 1.6), bank) + rock * smoothstep(0.030, 0.062, r + fine * 0.004)
	if h < 1.6 and bank >= 1.0:
		h = 1.6 - (1.6 - h) * 0.6
	if near > 0.0:
		h = lerpf(h, _home(x, z, hl), near)
	return h + fine * 0.28


## Where one steps out: a meadow that falls to a lake in the north, a rise with a ruin on the left, the foot of the woods on the right.
func _home(x: float, z: float, hl: float) -> float:
	var h := 3.6 + hl * 2.6 + smoothstep(-10.0, 90.0, z) * 5.0
	h += 5.5 * exp(-(pow(x + 46.0, 2.0) + pow(z + 34.0, 2.0)) / 900.0)
	var lake := 1.0 - smoothstep(0.55, 1.15, Vector2((x - 14.0) / 62.0, (z + 84.0) / 44.0).length() + hl * 0.35)
	return lerpf(h, -5.0, lake)


## Rise per metre at x, z of the untouched land. Pure.
func land_slope(x: float, z: float) -> float:
	return Vector2(land(x + 1.0, z) - land(x - 1.0, z), land(x, z + 1.0) - land(x, z - 1.0)).length() * 0.5


## How thick the woods are here, 0 to 1. Pure.
func woods(x: float, z: float) -> float:
	var t := smoothstep(0.02, 0.34, _wood.get_noise_2d(x, z))
	var d := Vector2(x, z).length()
	if d < HOME:
		t = maxf(t * smoothstep(24.0, 60.0, d), smoothstep(22.0, 40.0, x - 0.15 * z + 60.0 * _wood.get_noise_2d(z * 0.6, x * 0.3)) * smoothstep(-52.0, -34.0, z) * 0.9)
	return t


## A piece of the land with everything on it, as it was made. Pure: a worker thread may ask for it, adopt() lays it down.
func make_chunk(key: Vector2i) -> Chunk:
	var c := Chunk.new()
	c.key = key
	c.h.resize(CHUNK * CHUNK)
	c.tone.resize(CHUNK * CHUNK * 4)
	var x0 := key.x * CHUNK
	var z0 := key.y * CHUNK
	for iz in CHUNK:
		for ix in CHUNK:
			c.h[iz * CHUNK + ix] = land(x0 + ix, z0 + iz)
	WildSeeds.sow(self, c)
	return c


func adopt(c: Chunk) -> void:
	if chunks.has(c.key):
		return
	chunks[c.key] = c
	for t in c.things:
		things[t.id] = t
		_enter(t)


## The chunk that holds this sample; made on the spot when nobody was here before.
func chunk_of(ix: int, iz: int) -> Chunk:
	var key := Vector2i(ix >> 5, iz >> 5)
	if _last != null and _last.key == key:
		return _last
	var c: Chunk = chunks.get(key)
	if c == null:
		c = make_chunk(key)
		adopt(c)
	_last = c
	return c


## Everything within `reach` of p is there from now on (the view makes what is further off in good time, on a worker).
func wake(p: Vector3, reach: float) -> void:
	for kz in range(floori((p.z - reach) / CHUNK), floori((p.z + reach) / CHUNK) + 1):
		for kx in range(floori((p.x - reach) / CHUNK), floori((p.x + reach) / CHUNK) + 1):
			chunk_of(kx * CHUNK, kz * CHUNK)


# ================================================================ the ground as it is now

func sample(ix: int, iz: int) -> float:
	return chunk_of(ix, iz).h[(iz & 31) * CHUNK + (ix & 31)]


## The height of the ground (under water: of its bed). Between the samples it is what the mesh draws: two triangles, cut from 0,0 to 1,1.
func height(x: float, z: float) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - ix
	var fz := z - iz
	var lx := ix & 31
	var lz := iz & 31
	var c := chunk_of(ix, iz)
	var i := lz * CHUNK + lx
	var h00 := c.h[i]
	var h11: float
	if lx < 31 and lz < 31:
		h11 = c.h[i + CHUNK + 1]
		if fx > fz:
			var h10 := c.h[i + 1]
			return h00 + (h10 - h00) * fx + (h11 - h10) * fz
		var h01 := c.h[i + CHUNK]
		return h00 + (h11 - h01) * fx + (h01 - h00) * fz
	h11 = sample(ix + 1, iz + 1)
	if fx > fz:
		var h10 := sample(ix + 1, iz)
		return h00 + (h10 - h00) * fx + (h11 - h10) * fz
	var h01 := sample(ix, iz + 1)
	return h00 + (h11 - h01) * fx + (h01 - h00) * fz


## Which way it rises, and by how much a metre: x and z of the ground's gradient, over a metre and a half.
func rise(x: float, z: float) -> Vector2:
	const E := 0.75
	return Vector2(height(x + E, z) - height(x - E, z), height(x, z + E) - height(x, z - E)) / (2.0 * E)


func normal(x: float, z: float) -> Vector3:
	var g := rise(x, z)
	return Vector3(-g.x, 1.0, -g.y).normalized()


func tone_at(x: float, z: float, what: Tone) -> float:
	var ix := roundi(x)
	var iz := roundi(z)
	return chunk_of(ix, iz).tone[((iz & 31) * CHUNK + (ix & 31)) * 4 + what] / 255.0


## What one stands on, for sounds and dust: "water", "ice", "rock", "char", "soil", "sand" or "grass".
func ground_kind(x: float, z: float) -> String:
	if in_pool(x, z):
		return "ice" if iced(x, z) else "water"
	if tone_at(x, z, Tone.CHAR) > 0.5:
		return "char"
	if rise(x, z).length() > 0.85:
		return "rock"
	if tone_at(x, z, Tone.SOIL) > 0.45:
		return "soil"
	return "sand" if height(x, z) < 0.55 else "grass"


# ================================================================ changing it

## Calls f(ix, iz, height) for every sample within `reach` of p and writes down what it returns.
func shape(p: Vector3, reach: float, f: Callable) -> void:
	var on: Array[WildThing] = near(p, reach + 1.0)
	var was_at := PackedFloat32Array()
	for t in on:
		was_at.append(height(t.pos.x, t.pos.z))
	for iz in range(floori(p.z - reach), ceili(p.z + reach) + 1):
		for ix in range(floori(p.x - reach), ceili(p.x + reach) + 1):
			var c := chunk_of(ix, iz)
			var i := (iz & 31) * CHUNK + (ix & 31)
			var was := c.h[i]
			var now := maxf(DEEPEST, float(f.call(ix, iz, was)))
			if now != was:
				c.h[i] = now
				c.edited = true
				dirty[c.key] = 2
	for i in on.size():
		var t := on[i]
		var now_at := height(t.pos.x, t.pos.z)
		var by := now_at - was_at[i]
		if absf(by) < 1e-4 or not t.still():
			continue
		if t.kind == WildThing.K.TOOTH and by > 0.0:
			continue                              # buried a little deeper
		if t.kind == WildThing.K.BLOCK and t.state == WildThing.S.STANDS:
			# What lies on others stays with them; what stood on the ground falls into the hole.
			if t.rests_on.is_empty() and t.pos.y > now_at + 0.35 and not undercut.has(t):
				undercut.append(t)
			continue
		if t.kind == WildThing.K.TREE and t.state == WildThing.S.LIES and now_at < LEVEL:
			continue                              # it floats
		t.pos.y += by
		if not moved.has(t):
			moved.append(t)


## A hole of radius r and `deep` metres with its rim thrown up, ragged at the edge.
func crater(p: Vector3, r: float, deep: float) -> void:
	shape(p, r * 1.7, func(ix: int, iz: int, h: float) -> float:
		var d := Vector2(ix - p.x, iz - p.z)
		var t := d.length() / (r * (1.0 + 0.30 * _fine.get_noise_2d(ix * 1.6 + 71.0, iz * 1.6)))
		if t >= 1.7:
			return h
		var bowl := -deep * pow(maxf(0.0, 1.0 - t * t), 0.8)
		var rim := deep * 0.30 * exp(-pow((t - 1.08) * 4.2, 2.0))
		return h + bowl + rim)
	paint(p, r * 1.45, Tone.SOIL, 1.0, 0.55)


## The ground heaved up round p, in clods.
func mound(p: Vector3, r: float, up: float) -> void:
	var clods := minf(up, 1.2) * 0.17
	shape(p, r, func(ix: int, iz: int, h: float) -> float:
		var t := Vector2(ix - p.x, iz - p.z).length() / r
		var k := 1.0 - smoothstep(0.15, 1.0, t)
		return h + k * (up * (1.0 + 0.5 * _fine.get_noise_2d(ix * 2.3, iz * 2.3 + 40.0)) + clods * _fine.get_noise_2d(ix * 5.7 + 13.0, iz * 5.7)))


## Leaves a trace of `what` round p, full within `core` of the radius. Never less than what is there; `amount` below 0 takes it away.
func paint(p: Vector3, r: float, what: Tone, amount: float, core := 0.5) -> void:
	for iz in range(floori(p.z - r), ceili(p.z + r) + 1):
		for ix in range(floori(p.x - r), ceili(p.x + r) + 1):
			var t := Vector2(ix - p.x, iz - p.z).length() / r + 0.22 * _fine.get_noise_2d(ix * 1.9, iz * 1.9 + 9.0)
			if t >= 1.0:
				continue
			var c := chunk_of(ix, iz)
			var i := ((iz & 31) * CHUNK + (ix & 31)) * 4 + what
			var k := roundi(255.0 * absf(amount) * (1.0 - smoothstep(core, 1.0, t)))
			var now := maxi(c.tone[i], k) if amount >= 0.0 else mini(c.tone[i], 255 - k)
			if now != c.tone[i]:
				c.tone[i] = now
				c.edited = true
				dirty[c.key] = maxi(1, int(dirty.get(c.key, 0)))


# ================================================================ things

func _enter(t: WildThing) -> void:
	var k := Vector2i(floori(t.pos.x / CELL), floori(t.pos.z / CELL))
	if not _cells.has(k):
		_cells[k] = [] as Array[WildThing]
	_cells[k].append(t)


func _leave(t: WildThing) -> void:
	var k := Vector2i(floori(t.pos.x / CELL), floori(t.pos.z / CELL))
	if _cells.has(k):
		(_cells[k] as Array).erase(t)


## It leaves its place in the grid: from now on it moves (Wild), and settle() gives it a new one.
func lift(t: WildThing) -> void:
	_leave(t)


func settle(t: WildThing) -> void:
	chunk_of(floori(t.pos.x), floori(t.pos.z))       # its own things come first, whenever the view made it
	_enter(t)


## A row of ground across `side`, `half` to either hand of p and `deep` along `along`, gets this wet.
func wash(p: Vector3, side: Vector3, half: float, along: Vector3, deep: float, amount: float) -> void:
	var k := roundi(255.0 * amount)
	for i in range(-ceili(half), ceili(half) + 1):
		for j in ceili(deep) + 1:
			var ix := roundi(p.x + side.x * i + along.x * j)
			var iz := roundi(p.z + side.z * i + along.z * j)
			var c := chunk_of(ix, iz)
			var at := ((iz & 31) * CHUNK + (ix & 31)) * 4 + Tone.WET
			if c.tone[at] < k:
				c.tone[at] = k
				c.edited = true
				dirty[c.key] = maxi(1, int(dirty.get(c.key, 0)))


## Something new that nobody grew.
func add(t: WildThing) -> void:
	t.id = _next
	_next += 1
	things[t.id] = t
	var c := chunk_of(floori(t.pos.x), floori(t.pos.z))
	t.chunk = c.key
	c.things.append(t)
	settle(t)


func remove(t: WildThing) -> void:
	_leave(t)
	t.state = WildThing.S.GONE
	things.erase(t.id)
	(chunks[t.chunk] as Chunk).things.erase(t)


## What stands or lies within r of p (measured on the ground, to its middle axis), in a stable order.
func near(p: Vector3, r: float) -> Array[WildThing]:
	var out: Array[WildThing] = []
	_have(p.x - r, p.z - r, p.x + r, p.z + r)
	for kz in range(floori((p.z - r) / CELL), floori((p.z + r) / CELL) + 1):
		for kx in range(floori((p.x - r) / CELL), floori((p.x + r) / CELL) + 1):
			for t: WildThing in _cells.get(Vector2i(kx, kz), []):
				if Vector2(t.pos.x - p.x, t.pos.z - p.z).length_squared() <= r * r:
					out.append(t)
	return out


## Whatever is asked about a place is answered with everything that stands there, whether or not somebody (the view) made it before.
func _have(x0: float, z0: float, x1: float, z1: float) -> void:
	for kz in range(floori(z0 / CHUNK), floori(z1 / CHUNK) + 1):
		for kx in range(floori(x0 / CHUNK), floori(x1 / CHUNK) + 1):
			if not chunks.has(Vector2i(kx, kz)):
				chunk_of(kx * CHUNK, kz * CHUNK)


# ================================================================ what a court answers too

func in_pool(x: float, z: float) -> bool:
	return height(x, z) < LEVEL


func nearest_water(p: Vector3) -> Vector3:
	if in_pool(p.x, p.z):
		return Vector3(p.x, LEVEL, p.z)
	for r: float in [1.0, 2.0, 3.5, 5.0, 7.0, 9.5]:
		for i in 12:
			var a := TAU * i / 12.0
			var q := Vector3(p.x + cos(a) * r, LEVEL, p.z + sin(a) * r)
			if in_pool(q.x, q.z):
				return q
	return NOBODY


func circle_touches_pool(x: float, z: float, r: float) -> bool:
	if in_pool(x, z):
		return true
	for i in 8:
		if in_pool(x + cos(TAU * i / 8.0) * r, z + sin(TAU * i / 8.0) * r):
			return true
	return false


func pool_centre() -> Vector3:
	return Vector3(0.0, LEVEL, -72.0)        # the lake in the north


func on_metal(_x: float, _z: float) -> bool:
	return false


func base_floor(x: float, z: float) -> float:
	var h := height(x, z)
	if h >= LEVEL:
		return h
	return LEVEL if not sheets.is_empty() and iced(x, z) else maxf(h, LEVEL - WADE)


func ground_height(x: float, z: float, from_y: float = INF, step: float = Sim.STEP_HEIGHT) -> float:
	var g := base_floor(x, z)
	_have(x - WIDEST, z - WIDEST, x + WIDEST, z + WIDEST)
	for kz in range(floori((z - WIDEST) / CELL), floori((z + WIDEST) / CELL) + 1):
		for kx in range(floori((x - WIDEST) / CELL), floori((x + WIDEST) / CELL) + 1):
			for t: WildThing in _cells.get(Vector2i(kx, kz), []):
				var top := t.pos.y + t.h
				if t.kind != WildThing.K.TREE and top > g and top <= from_y + step and t.solid() \
						and Vector2(t.pos.x - x, t.pos.z - z).length_squared() < t.r * t.r * 0.8:
					g = top
	return g


func surface_at(x: float, z: float, y: float) -> String:
	if y < LEVEL + 0.15 and in_pool(x, z):
		return "ice" if y > LEVEL - 0.05 and not sheets.is_empty() and iced(x, z) else "water"
	return "stone"


## Things push like the walls of a court; so does ground that rises too steeply to be walked.
func push_out(p: Vector3, r: float, h: float = Sim.ACTOR_HEIGHT, step: float = Sim.STEP_HEIGHT) -> Vector3:
	var out := p
	var pad := WIDEST + r
	_have(p.x - pad, p.z - pad, p.x + pad, p.z + pad)
	for kz in range(floori((p.z - pad) / CELL), floori((p.z + pad) / CELL) + 1):
		for kx in range(floori((p.x - pad) / CELL), floori((p.x + pad) / CELL) + 1):
			for t: WildThing in _cells.get(Vector2i(kx, kz), []):
				if not t.solid() or t.pos.y + t.h <= out.y + step or t.pos.y >= out.y + h:
					continue
				var d := Vector2(out.x - t.pos.x, out.z - t.pos.z)
				var gap := t.r + r
				if d.length_squared() < gap * gap:
					d = d.normalized() * gap if d.length_squared() > 1e-8 else Vector2(gap, 0.0)
					out.x = t.pos.x + d.x
					out.z = t.pos.z + d.y
	for k in 3:
		var up := height(out.x, out.z) - out.y
		if up <= 0.0:
			break
		var g := rise(out.x, out.z)
		var s := g.length()
		if s < STEEP and up < step + 0.4:
			break
		out.x -= g.x / maxf(s, 0.01) * minf(up / maxf(s, 0.01) + 0.01, 0.5)
		out.z -= g.y / maxf(s, 0.01) * minf(up / maxf(s, 0.01) + 0.01, 0.5)
	return out


## Things and faces of rock: what flies into a cliff stops at it (ground one can walk stops it from below, ground_height).
func segment_hit(a: Vector3, b: Vector3, radius: float = 0.0, floor_y: float = -INF) -> float:
	var t := thing_hit(a, b, radius, floor_y)
	var face := _face_hit(a, b, floor_y)
	if t.is_empty():
		return face
	return minf(float(t.t), face) if face >= 0.0 else float(t.t)


## How far along a to b (0 to 1) it runs into ground too steep to walk, -1 when it does not.
func _face_hit(a: Vector3, b: Vector3, floor_y: float) -> float:
	if height(a.x, a.z) > a.y:
		return -1.0                  # in the ground already
	var n := maxi(1, ceili(Vector2(b.x - a.x, b.z - a.z).length() / 0.5))
	for i in range(1, n + 1):
		var q := a.lerp(b, float(i) / n)
		if height(q.x, q.z) > maxf(q.y, floor_y + 0.1) and rise(q.x, q.z).length() >= STEEP:
			return maxf(0.001, float(i - 1) / n)       # never 0: that means it overlaps a side of something
	return -1.0


## The first thing on the way from a to b: {t: 0 to 1, thing}, {} for none.
func thing_hit(a: Vector3, b: Vector3, radius: float = 0.0, floor_y: float = -INF) -> Dictionary:
	var best := {}
	var d := Vector2(b.x - a.x, b.z - a.z)
	var dd := d.length_squared()
	var pad := radius + WIDEST
	_have(minf(a.x, b.x) - pad, minf(a.z, b.z) - pad, maxf(a.x, b.x) + pad, maxf(a.z, b.z) + pad)
	for kz in range(floori((minf(a.z, b.z) - pad) / CELL), floori((maxf(a.z, b.z) + pad) / CELL) + 1):
		for kx in range(floori((minf(a.x, b.x) - pad) / CELL), floori((maxf(a.x, b.x) + pad) / CELL) + 1):
			for t: WildThing in _cells.get(Vector2i(kx, kz), []):
				var top := t.pos.y + t.h
				if not t.solid() or top < floor_y:
					continue
				var f := Vector2(a.x - t.pos.x, a.z - t.pos.z)
				var rr := t.r + radius
				var c := f.length_squared() - rr * rr
				var k := 0.0
				if c > 0.0:
					var e := f.dot(d)
					if e >= 0.0 or dd < 1e-9:
						continue
					var disc := e * e - dd * c
					if disc < 0.0:
						continue
					k = (-e - sqrt(disc)) / dd
					if k > 1.0:
						continue
				var y := lerpf(a.y, b.y, k)
				if y > top + radius or y < t.pos.y - radius:
					continue
				if best.is_empty() or k < best.t:
					best = {"t": k, "thing": t}
	return best


func has_los(a: Vector3, b: Vector3) -> bool:
	return thing_hit(a, b).is_empty() and hidden_at(a, b) < 0.0


## How far along a to b (0 to 1) the ground rises over the line, -1 when it never does.
func hidden_at(a: Vector3, b: Vector3) -> float:
	var n := ceili(Vector2(b.x - a.x, b.z - a.z).length() / 1.5)
	for i in range(1, n):
		var q := a.lerp(b, float(i) / n)
		if height(q.x, q.z) > q.y:
			return float(i) / n
	return -1.0


func face_at(p: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var hit := thing_hit(p, p + dir.normalized() * reach, reach * 0.5)
	if hit.is_empty():
		return {}
	var t: WildThing = hit.thing
	var n := Vector3(p.x - t.pos.x, 0.0, p.z - t.pos.z).normalized()
	return {"at": Vector3(t.pos.x, p.y, t.pos.z) + n * t.r, "normal": n, "room": t.r * 0.5}


func _in_solid(p: Vector3, _but: int = -1) -> bool:
	for t in near(p, WIDEST):
		if t.solid() and p.y > t.pos.y and p.y < t.pos.y + t.h and Vector2(p.x - t.pos.x, p.z - t.pos.z).length() < t.r:
			return true
	return false


func floor_room(p: Vector3, want: float) -> float:
	var here := in_pool(p.x, p.z)
	for k: float in [1.0, 0.6, 0.3]:
		var whole := true
		for i in 6:
			var x := p.x + cos(TAU * i / 6.0) * want * k
			var z := p.z + sin(TAU * i / 6.0) * want * k
			if in_pool(x, z) != here or absf(height(x, z) - p.y) > 0.35 * want * k + 0.05:
				whole = false
				break
		if whole:
			return want * k
	return 0.0
