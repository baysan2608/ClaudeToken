class_name FallRoom
extends RefCounted
## Where a falling body finds room to lie. The simulation knows only an upright capsule, so whoever is thrown at a wall, a ledge or the
## rim of a pool would come to rest inside the stone. This finds how far the picture of the body has to slide back along its own line,
## and when that is not enough, how far it has to turn. Picture only: nobody's position changes.

const HALF_WIDTH := 0.18                  # m
const STEP := 0.08
const UP := 0.07                          # what the body lies over without anyone noticing
const DOWN := 0.10
const TALL := 1.0                         # what hangs higher than this over the floor is in nobody's way
const MAX_SLIDE := 0.85
const TURNS := [0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.4, -1.4]

var _arena: ArenaMap
var _near: Array[int] = []                # boxes that can matter for this fall
var level := 0.0                          # m, the floor he comes to lie on: thrown over an edge it is another one


## Before a fall from `p`: looks around once, everything else then only asks what was found.
func begin(arena: ArenaMap, p: Vector3) -> void:
	_arena = arena
	_near.clear()
	level = p.y
	if arena == null:
		return
	for i in arena._mn.size():
		var mn := arena._mn[i]
		var mx := arena._mx[i]
		if mn.y < p.y + TALL and p.x > mn.x - 3.0 and p.x < mx.x + 3.0 and p.z > mn.z - 3.0 and p.z < mx.z + 3.0:
			_near.append(i)


func _open(x: float, z: float) -> bool:
	var h := _arena.base_floor(x, z)
	for i in _near:
		var mn := _arena._mn[i]
		var mx := _arena._mx[i]
		if x > mn.x and x < mx.x and z > mn.z and z < mx.z:
			h = maxf(h, mx.y)
	return h < level + UP and h > level - DOWN


## Metres of level floor from `p` along `dir` (flat, unit), up to `want`.
func along(p: Vector3, dir: Vector3, want: float) -> float:
	if _arena == null:
		return want
	var side := Vector3(-dir.z, 0.0, dir.x) * HALF_WIDTH
	var t := STEP * 2.0
	while t < want + STEP:
		var q := p + dir * minf(t, want)
		if not _open(q.x + side.x, q.z + side.z) or not _open(q.x - side.x, q.z - side.z):
			return maxf(t - STEP, 0.0)
		t += STEP
	return want


## How far a body lying from `p` with its head `head` m along `dir` and its feet `feet` m the other way must move along `dir`
## (x; negative: back from what the head would be in), and what of it still has no room (y).
func slide(p: Vector3, dir: Vector3, head: float, feet: float) -> Vector2:
	var short_head := head - along(p, dir, head)
	var short_feet := feet - along(p, -dir, feet)
	if short_head <= 0.0 and short_feet <= 0.0:
		return Vector2.ZERO
	if short_head > 0.0 and short_feet > 0.0:
		return Vector2((short_feet - short_head) * 0.5, (short_head + short_feet) * 0.5)
	if short_head > 0.0:
		var free := along(p, -dir, feet + minf(short_head, MAX_SLIDE)) - feet
		return Vector2(-free, short_head - free)
	var room := along(p, dir, head + minf(short_feet, MAX_SLIDE)) - head
	return Vector2(room, short_feet - room)


## The turn (rad, about the vertical) of the fall along `dir` that finds the best place; 0 wherever there is room.
func turn(p: Vector3, dir: Vector3, head: float, feet: float) -> float:
	var best := 0.0
	var least := INF
	for a: float in TURNS:
		var s := slide(p, dir.rotated(Vector3.UP, a), head, feet)
		var cost := 4.0 * s.y + 0.35 * absf(s.x) + 0.45 * absf(a)
		if cost < least:
			least = cost
			best = a
		if a == 0.0 and cost < 0.3:
			break
	return best
