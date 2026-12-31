class_name FootPlanter
extends RefCounted
## Keeps one foot honest against the real ground. The clip says where the foot would like to be
## (`raw`, world space); the planter decides where it is:
##   FREE    the clip has the foot in the air (gait swing, kicks, stomps): follow it, letting any
##           leftover plant offset fade out.
##   LOCKED  the foot stands on a fixed world point while hips, torso and facing move over it.
##   STEP    a standing foot drifted too far from where the pose wants it (new stance, turning on
##           the spot, knockback, pose change into an attack): it takes a real step there, with an
##           arc, one foot at a time, instead of sliding.
## In a gait the clips already step at ground speed, so locks only absorb small errors and are
## dragged along beyond LOCK_DRIFT_GAIT. When something cuts into a run (a guard, a wall, a stop) no gait
## carries the feet any more while the body still slides on: each foot is then swung, one after the other, to
## where it will stand when the body has come to rest (`run_out`), and stands. In an evade (`leap`) the clip
## throws the feet itself; they only lock where they land. The planter never moves the fighter.

enum M { FREE, LOCKED, STEP }

const CONTACT_IN := 0.026         # m, height above its rest contact where a foot counts as down
const CONTACT_OUT := 0.045
const SOLE_SLACK := 0.02          # m, the most a planted sole may hover
const LOCK_DRIFT_GAIT := 0.13    # m
const SKID_MAX := 0.012         # m per frame a foot at the end of that drift may skid; more than that and it is picked up
const PUSH_REACH := 0.42              # m the standing foot may stay behind while the other one steps
const STEP_DRIFT := 0.075         # m, a standing foot steps when it is this far off ...
const STEP_DRIFT_BOTH := 0.24     # m, ... or this far while the other foot is still in the air
const STEP_YAW := 0.42            # rad
const STEP_MIN_T := 0.10          # s, step duration (short for urgent, long for idle adjustments)
const STEP_MAX_T := 0.24
const STEP_LIFT := 0.032          # m, + 0.20 m per metre of distance
const STEP_LIFT_MAX := 0.115
const CATCH_SPEED := 1.2          # m/s: faster than this outside a gait, the feet catch the body: quick high steps
const CATCH_T := Vector2(0.16, 0.12)     # s, at CATCH_SPEED and at a full run
const CATCH_LIFT := Vector2(0.06, 0.10)  # m, for a short and for a long step
const AIM_SPEED := 3.0            # m/s, on top of the body's own speed, that the end of a step may move while it is taken
const NEXT_FOOT := 0.6            # of a catching step done, and the other foot may go
const LEAP_DRIFT := 0.30          # m a foot that landed from a leap may be off before it steps
const DRAG_SPEED := 2.4           # m/s: braced feet slide (guard) instead of stepping above this
const ROOTED_REACH := 0.16        # m a foot hangs behind a body that is pushed away over it
const ROOTED_DOWN := 5.0          # m/s at which a foot that was in the air is put down
const ROOTED_PULL := 4.0          # m/s, more than the body goes, at which one that hangs further behind is drawn in
const DRAG_MAX := 0.15            # m it is dragged before he steps
const REACH_BACK := 0.42          # m, a foot left behind this far goes, whatever the other one does
const REACH_OUT := 0.50           # m from under the hips a catching foot is set down at most
const REACH_DOWN := 0.42          # m, deeper ground is a ledge drop, not a step
const FOOT_CLEAR := 0.07          # m, keep a standing foot this far out of walls
const HOLLOW := 0.15              # m: where the paving is torn open a standing foot looks for a place no deeper and no higher than this ...
const HOLLOW_REACH: Array[float] = [0.10, 0.20, 0.30]      # ... so far from where the pose has it
const HOLLOW_MOST := 0.24         # m it goes down at the most

var mode := M.FREE
var pos := Vector3.ZERO           # result: ball of the foot, x/z in the world (y unused)
var yaw := 0.0                    # result: extra yaw on the clip's foot orientation
var lift := 0.0                   # result: extra height (step arc)
var ground := 0.0                 # result: smoothed ground height under the foot (world y)
var tilt := 0.0                   # result: pitch, + toes down (over an edge)
var rooted := false               # held on the floor whatever the clip does with it, and dragged
var press := 0.0                  # result: height taken off the clip's foot so the sole meets the ground
var planted := false
var catching := false             # this step catches a body that is still moving
var pivot := false                # a kick is thrown over this foot: it turns on its ball and does not step for small drifts
var torn := Callable()            # (Vector2) -> m that the drawn ground is higher than the floor there, less than 0 in a hole (GroundBreak.height_at)
var _aside := Vector3.ZERO            # m from where the pose has the foot to a better place in a hole ...
var _aside_to := Vector3.ZERO
var _aside_n := 0                     # ... looked for again in so many frames
var _init_done := false
var _lock := Vector3.ZERO
var _h := 0.0                         # m the clip has it over the floor
var _lock_head := 0.0
var _off := Vector3.ZERO
var _from := Vector3.ZERO
var _to := Vector3(INF, 0, 0)         # where this step goes, a tick ago
var _from_yaw := 0.0
var _u := 0.0
var _t := 0.2
var _arc := 0.0
var _hang := 0.0                      # m the body has gone on over a rooted foot
var _landed := false                  # it took the floor out of a leap: he runs on over it
var _prev_raw := Vector3.ZERO
var _q_ball := Vector3(INF, 0, INF)   # cached ground queries
var _q_floor := INF
var _g_ball := 0.0
var _g_heel := 0.0


func reset() -> void:
	mode = M.FREE
	_off = Vector3.ZERO
	yaw = 0.0
	lift = 0.0
	tilt = 0.0
	press = 0.0
	planted = false
	catching = false
	_init_done = false
	_aside = Vector3.ZERO
	_aside_to = Vector3.ZERO
	_aside_n = 0
	_q_floor = INF


## raw: ball of the foot from the clip (world), heading: world yaw of the foot, h: height of the
## foot above its own flat-contact pose, back: ankle offset behind the ball (world, horizontal),
## floor_y: the fighter's sim ground height, vel: ground velocity, center: the hips,
## run_out: how far the body still slides before it stands, m.
func update(dt: float, raw: Vector3, heading: float, h: float, back: Vector3, floor_y: float, vel: Vector3,
		center: Vector3, gait: bool, braced: bool, urgency: float, other: FootPlanter, arena: ArenaMap,
		run_out: Vector3 = Vector3.ZERO, leap: bool = false) -> void:
	if torn.is_valid():
		_look_aside(raw, gait or leap or rooted, dt)
		raw += _aside
	if not _init_done:
		_init_done = true
		_prev_raw = raw
		_off = Vector3.ZERO
		yaw = 0.0
		pos = raw
		_query(raw, back, floor_y, arena)
		ground = maxf(_g_ball, _g_heel)
		if h < CONTACT_IN and not gait:
			_plant(raw, heading)
	_h = h
	var spd := vel.length()
	var dx := raw.x - _prev_raw.x
	var dz := raw.z - _prev_raw.z
	var raw_v := sqrt(dx * dx + dz * dz) / maxf(dt, 1e-4)
	_prev_raw = raw
	var down := h < (CONTACT_OUT if mode == M.LOCKED else CONTACT_IN)
	if not rooted or mode == M.STEP:
		_hang = 0.0
	if rooted:
		down = true
		if mode == M.FREE:
			_plant(Vector3(pos.x, 0.0, pos.z), heading + yaw)
	elif gait:
		# Swing feet pass low over the ground: they also have to stop relative to it to count.
		down = down and raw_v < (0.75 if mode == M.LOCKED else 0.5) * spd + 0.35
	var catch := not gait and not leap and not braced and maxf(spd, run_out.length() * 4.0) > CATCH_SPEED
	var other_busy := other.mode == M.STEP and not (catch and other.catching and other._u > NEXT_FOOT)
	match mode:
		M.FREE:
			var k := exp(-11.0 * dt)
			_off *= k
			yaw *= k
			lift *= exp(-20.0 * dt)
			if down:
				_plant(raw + _off, heading + yaw)
				_landed = leap
				# It came down where the body only passes through: on, to where that will stand.
				if catch and run_out.length() > STEP_DRIFT and not other_busy:
					_begin_step(raw, run_out.length(), spd, 1.0, true)
		M.LOCKED:
			lift *= exp(-24.0 * dt)
			if not down:
				mode = M.FREE
		M.STEP:
			_u += dt / _t
			if h > CONTACT_OUT * 1.6 and not rooted:
				mode = M.FREE           # the clip lifts this foot itself: hand over mid-step
	if mode == M.LOCKED:
		if pivot:
			_lock_head = heading + yaw * exp(-16.0 * dt)
		_off = _lock - raw
		_off.y = 0.0
		yaw = wrapf(_lock_head - heading, -PI, PI)
		var d := (_off - run_out).length() if catch else _off.length()
		if rooted:
			# The floor holds it until the body is that far on. Then it is dragged along, not far, and he catches himself with one low step after the other.
			var far := _off.length()
			if far > ROOTED_REACH:
				var on := minf(far - ROOTED_REACH, sqrt(dx * dx + dz * dz) + ROOTED_PULL * dt)      # no faster than the body and a little
				_off *= (far - on) / far
				_lock = raw + _off
				_hang += on
				if _hang > DRAG_MAX and not other_busy:
					_begin_step(raw, d, spd, 1.0, true)
					_arc = 0.02
		elif gait:
			if d > LOCK_DRIFT_GAIT + SKID_MAX:
				# Still parked in the old stance: catch up with a step. One foot after the other, the one the clip has higher first; the other stands and pushes.
				# The one he landed on out of a leap stands until the other has swung through.
				if d > PUSH_REACH or other.mode != M.STEP and not (other.mode == M.LOCKED and other._h > h) and not (_landed and other.mode == M.FREE):
					_begin_step(raw, d, spd, 1.0, false)
			elif d > LOCK_DRIFT_GAIT:
				_off *= LOCK_DRIFT_GAIT / d
				_lock = raw + _off
			if absf(yaw) > 0.5:
				yaw = clampf(yaw, -0.5, 0.5)
				_lock_head = heading + yaw
		elif braced and spd > DRAG_SPEED * 0.4:
			if d > STEP_DRIFT:           # sliding back behind the guard: the feet drag, not hop
				_off *= STEP_DRIFT / d
				_lock = raw + _off
		elif leap:
			if d > LEAP_DRIFT and not other_busy:
				_begin_step(raw, d, spd, 1.0, false)
		elif (d > STEP_DRIFT_BOTH and not catch) or _off.length() > REACH_BACK or (not pivot and (d > STEP_DRIFT or absf(yaw) > STEP_YAW) and not other_busy):
			_begin_step(raw, d, spd, urgency, catch)
	if mode == M.STEP:
		var e := clampf(_u, 0.0, 1.0)
		var s := e * e * (3.0 - 2.0 * e)
		var ahead := minf((1.0 - e) * _t, 0.12)
		var lead := run_out if catching else vel * ahead
		var aim := Vector3(raw.x + lead.x, 0.0, raw.z + lead.z)
		if catching:                              # not further than the leg is long
			var out := Vector3(aim.x - center.x, 0.0, aim.z - center.z)
			aim -= out * maxf(1.0 - REACH_OUT / maxf(out.length(), 1e-4), 0.0)
		var to := _support(aim, center, floor_y, arena)
		if is_finite(_to.x):                      # who is stopped short of where he was going comes down near there and steps again: the foot is not put elsewhere in the last tick
			to = _to + (to - _to).limit_length((spd * (2.5 if gait else 1.0) + AIM_SPEED) * dt)
		_to = to
		_off = _from.lerp(to, s) - raw
		_off.y = 0.0
		yaw = _from_yaw * (1.0 - s)
		lift = _arc * 4.0 * e * (1.0 - e) * (1.0 - 0.25 * e)
		if _u >= 1.0:
			_plant(raw + _off, heading + yaw)
			_off = Vector3(_lock.x - raw.x, 0.0, _lock.z - raw.z)      # (it may stand ahead of where the clip has it)
	pos = Vector3(raw.x + _off.x, 0.0, raw.z + _off.z)
	planted = mode == M.LOCKED and _hang <= 0.0       # dragged along it does not stand
	# Blends and tiptoe poses leave a sole a little above or below the floor: close the gap while it
	# stands, and never let it sink in at any time.
	press = maxf(lerpf(press, h if planted else 0.0, 1.0 - exp(-30.0 * dt)), -0.1)
	if rooted:
		press = move_toward(press, h, ROOTED_DOWN * dt)
	if h < press:
		press = h
	elif planted and not rooted and h - press > SOLE_SLACK:      # a clip pulling away: the foot stays down until it is released
		press = h - SOLE_SLACK
	# ---- ground under the foot
	_query(pos, back, floor_y, arena)
	var ball := _g_ball
	var heel := _g_heel
	if torn.is_valid():               # the rules know a flat floor; the foot stands on the ground one sees
		ball += maxf(torn.call(Vector2(pos.x, pos.z)), -HOLLOW_MOST)
		heel += maxf(torn.call(Vector2(pos.x + back.x * 1.25, pos.z + back.z * 1.25)), -HOLLOW_MOST)
	var g := maxf(ball, heel)
	if mode != M.LOCKED and spd > 0.4 and raw_v > 1.0:      # clear a riser before the toes reach it
		var r := minf(raw_v * 0.045, 0.2) / maxf(sqrt(dx * dx + dz * dz), 1e-5)
		g = maxf(g, minf(arena.ground_height(pos.x + dx * r, pos.z + dz * r, floor_y + 0.02), floor_y + REACH_DOWN))
	ground = lerpf(ground, g, 1.0 - exp(-(34.0 if mode == M.LOCKED else 26.0) * dt))
	var tt := 0.0
	if mode == M.LOCKED:
		var dg := heel - ball
		if absf(dg) > 0.03 and absf(dg) < REACH_DOWN:
			tt = clampf(dg * 1.6, -0.2, 0.26)
	tilt = lerpf(tilt, tt, 1.0 - exp(-14.0 * dt))


## Nobody stands in the deepest place of a hole, nor on the edge of a slab: the nearest place that is good enough, or the best in reach. It is kept
## as long as it is good.
func _look_aside(raw: Vector3, passing: bool, dt: float) -> void:
	_aside_n -= 1
	if _aside_n <= 0:
		_aside_n = 6
		var p := Vector2(raw.x, raw.z)
		var off := 0.0 if passing else absf(torn.call(p))
		if off <= HOLLOW:
			_aside_to = Vector3.ZERO
		elif _aside_to == Vector3.ZERO or absf(torn.call(p + Vector2(_aside_to.x, _aside_to.z))) > HOLLOW + 0.02:
			for r in HOLLOW_REACH:
				for k in 8:
					var q := Vector2.from_angle(k * TAU / 8.0) * r
					var d := absf(torn.call(p + q))
					if d < off - 0.005:
						off = d
						_aside_to = Vector3(q.x, 0.0, q.y)
				if off <= HOLLOW:
					break
			if off > HOLLOW:
				_aside_n = 20
	_aside = _aside.lerp(_aside_to, 1.0 - exp(-14.0 * dt))


func _plant(p: Vector3, head: float) -> void:
	mode = M.LOCKED
	_landed = false
	_lock = p
	_lock_head = head
	_off = Vector3.ZERO


func _begin_step(raw: Vector3, d: float, spd: float, urgency: float, catch: bool) -> void:
	mode = M.STEP
	catching = catch
	_from = _lock
	_to = Vector3(INF, 0, 0)
	_from_yaw = yaw
	_u = 0.0
	_t = clampf(lerpf(STEP_MAX_T, STEP_MIN_T, maxf(urgency, maxf(spd * 0.28, d * 1.4))), STEP_MIN_T, STEP_MAX_T)
	_arc = minf(STEP_LIFT + d * 0.20, STEP_LIFT_MAX)
	if catch:
		_t = lerpf(CATCH_T.x, CATCH_T.y, smoothstep(CATCH_SPEED, 5.0, spd))
		_arc = lerpf(CATCH_LIFT.x, CATCH_LIFT.y, clampf(d * 2.0, 0.0, 1.0))
	_q_floor = INF
	if raw == _from:
		_arc *= 0.5


## Where a foot can actually stand: out of walls, and back onto the ledge when the pose puts it
## past an edge that is too deep to reach.
func _support(p: Vector3, center: Vector3, floor_y: float, arena: ArenaMap) -> Vector3:
	var q := p
	if arena.ground_height(p.x, p.z, floor_y + 0.02) < floor_y - REACH_DOWN:
		for k in 4:
			q = Vector3(lerpf(p.x, center.x, 0.25 * (k + 1)), 0.0, lerpf(p.z, center.z, 0.25 * (k + 1)))
			if arena.ground_height(q.x, q.z, floor_y + 0.02) >= floor_y - REACH_DOWN:
				break
		return q
	q.y = floor_y
	q = arena.push_out(q, FOOT_CLEAR, 0.3, Sim.STEP_HEIGHT)
	q.y = 0.0
	return q


func _query(p: Vector3, back: Vector3, floor_y: float, arena: ArenaMap) -> void:
	var dx := p.x - _q_ball.x
	var dz := p.z - _q_ball.z
	if dx * dx + dz * dz < 0.0004 and absf(floor_y - _q_floor) < 0.005:
		return
	_q_ball = p
	_q_floor = floor_y
	var top := floor_y + 0.02
	_g_ball = arena.ground_height(p.x, p.z, top)
	_g_heel = arena.ground_height(p.x + back.x * 1.25, p.z + back.z * 1.25, top)
	# Past a ledge edge: the foot hangs level with the body instead of reaching into the void.
	if _g_ball < floor_y - REACH_DOWN:
		_g_ball = _g_heel if _g_heel >= floor_y - REACH_DOWN else floor_y
	if _g_heel < floor_y - REACH_DOWN:
		_g_heel = _g_ball

