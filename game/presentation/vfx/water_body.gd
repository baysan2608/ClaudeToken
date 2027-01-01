class_name WaterBody
extends VfxEffect
## One body of water, from the pool to the wet floor: up to 20 masses along a line, each with a place, its last place and a chord (the way the water is
## spread out there), under one skin (shaders/water_tube_core.gdshaderinc). It reads the simulation and never tells it anything.
##
##   begin(mass, at, from, fwd, side)   water comes out of `from` (pool, puddle, waterskin) and climbs to `at`
##   tick(at, vel, mass, held, fwd)     once per simulation tick while the body lives; draws(at) says that more is being drawn from there
##   swing(hand, dir, reach, left, dt)  a lash in the last WHIP_LEAD s before its blow counts; `left`: how long that still is
##   lash(hand, dir, reach)             the blow counts: the whip lies where the rules strike, and swings on. No body in the simulation; the hand is
##                                      told by `hand_at`
##   meets(who)                         the whip has struck `who`: it goes round him and comes apart there
##   pose(points, mass, chord)          every place given from outside (the ring round the fist that announces a lash)
##   strike(at, normal, who)            the body met something: it bursts, `who` (ActorState) is flowed round, a plane is never crossed
##   let_go()                           the body of the simulation is gone; pour_to(p): it runs into something else (guard, ice)
##   run()                              one tick of what is left on its own; false when nothing is left
##   show_at(alpha)                     once per drawn frame, between the last two ticks like everything else
##
## Everything steps with the simulation (60 per second of the fight), so it stands still while a contact is held and slows down with it.
## What is drawn follows the mass in the simulation, but is larger: a player sees it from 4 to 10 m on a phone. All arrays are made once; nothing is allocated while it runs.

enum S { IDLE, RISE, FLY, WHIP, POSE, FREE, POUR }

const N := 20
const DT := 1.0 / 60.0
const G := 9.81
const SWELL := 4.6e-3                # m3 drawn per kg. Four and a half times the true volume: 12 kg are a strand of 2.9 m, as thick as a thigh, and can be
                                     # seen from the player's seat; true to scale they were a thread
const SMALL := 1.4e-3                # the same for what is close about a hand (a ring, a lance)
const RUN := 4.6                     # m/s at which water climbs to the hands
const SPAN := 2.9                    # m along the arc that 12 kg make from hand to hand and beyond
const CROWN := Vector3(0.0, 1.94, 0.60)      # its middle, from the feet of who holds it (side, up, ahead): over the head and before it
const COLLAR := 1.46                 # m above the feet: no lower than this in front of a chest
const REST := 0.075                  # m between neighbours that nothing pulls apart ...
const TEAR := 2.2                    # ... and how many times that a link stands
const LEAST: Array[float] = [0.1, 0.045, 0.085, 0.23, 0.08, 0.16, 0.08]     # m a mass is spread over at the least, per state
const CAP := 0.06                    # m of water in the round end of a piece
const LIFE := 1.3                    # s after which the last of it is gone, wherever it is
const WHIP_S := 0.28                 # s of a lash
const WHIP_RUN := 0.74               # share of it after which the water is on its own
const WHIP_HIT := 0.26               # share of it that is over when the blow counts: the bend is in the middle, at full reach
const WHIP_LEAD := 0.075             # s before the blow at which the water starts forward out of the hand
const WHIP_SKIN := 0.08              # m of skin on a link of it: it is flung out to three times that, and everything on it is drawn out into streaks
const WHIP_KG := 15.0                 # what a lash throws, for the eye
const FINGERS: Array[float] = [0.55, 2.70, 1.35, -0.25, 3.45]      # rad round the face it met (0 = along the floor, PI / 2 = up)
const FINGER := 4                    # masses that stay together in one of them
const WHOLE := 0.16                  # s after a blow in which what bursts is still sheets and not yet strings
const BURST_S := 0.30                # ... and in which it is white with air
const HEAD := 6                      # masses to either side of the leading one that fly as one lump
const RUNS := 0.62                   # s that what fell off somebody runs on along the floor

const FAN_M := 2.2                   # m it runs as one fan ...
const FAN_S := 0.95                  # ... and s until that is dry

var state := S.IDLE
var count := 0
var age := 0.0                       # s in this state
var hand_at := Vector3.INF           # FxDirector: where the hand of a lash is in this picture
var arena: ArenaMap = null
var foot := Vector3.INF              # BodyViews: where whoever holds it stands

var _p := PackedVector3Array()       # place ...
var _q := PackedVector3Array()       # ... and the one before
var _c := PackedVector3Array()       # chord, lead -> hem
var _cq := PackedVector3Array()
var _m := PackedFloat32Array()       # kg
var _s := PackedFloat32Array()       # m along the line, 0 = where the body of the simulation is
var _rest := PackedFloat32Array()    # m, length of the link to the next one that nothing pulls apart
var _len := PackedFloat32Array()     # m of water in the link to the next one, whatever it is stretched to just now
var _arc := PackedFloat32Array()
var _cut := PackedByteArray()        # 1: the link to the next one is broken
var _wet := PackedByteArray()        # 1: gone (landed, or left as drops)
var _bold := 0.0                      # how much of the light it takes (see the shader)
var _burst := 0.0                     # 1: it has just broken on something (see the shader) ...
var _broke := INF                     # ... so many s ago
var _low := PackedFloat32Array()     # s since it came down and runs along the floor; < 0: in the air
var _small := PackedFloat32Array()   # 0 .. 1: how much a piece this short still counts as a body of water
var _tear := PackedFloat32Array()    # 0 whole .. 1 only threads
var _rnd := PackedFloat32Array()     # -1..1, one per mass, for what must not be even
var _gy := PackedFloat32Array()      # the floor under it, looked up in turn
var _a := PackedFloat32Array()       # m2, section at each mass
var _node := PackedVector4Array()
var _chord := PackedVector4Array()

var _mass := 0.0
var _at := Vector3.ZERO
var _vel := Vector3.ZERO
var _from := Vector3.ZERO
var _fwd := Vector3.FORWARD
var _side := Vector3.RIGHT           # towards the hand the water leaves the fold by (away from the source)
var _drawing := 0.0                  # s it still flows out of the source
var _reach_back := 0.0               # m of line from the fold back to the source
var _lead := 0                       # the mass that is where the simulation says
var _dir := Vector3.FORWARD
var _reach := 4.6
var _plane := Plane()
var _planed := 0.0                   # s the plane still holds
var _struck := false                 # it broke on something: it goes on as fingers
var _who: ActorState = null
var _to := Vector3.ZERO
var _clock := 0.0
var _turn := 0
var _drip := 0.0
var _off := Vector3.ZERO             # what the leading mass is off the simulation when it is let go; worked off within 0.1 s
var _swell := SWELL
var _hands := [Vector3(0.5, 1.6, 0.4), Vector3(-0.5, 1.6, 0.4)]      # along the side it leaves by and against it (side, up, ahead), as the arc uses them
var _hands_to := _hands.duplicate()
var _blow := Vector3.FORWARD         # along the floor, the way it was going when it struck
var _half := 0                       # the mass that parts what goes round one side from what goes round the other
var _wets := false                   # leaves marks of its own (a lash has no puddle in the simulation)

var _fan := -1.0                      # s the fan along the floor has run, < 0: there is none
var _fan_at := Vector3.ZERO
var _fan_mi: MeshInstance3D
var _fan_mat: ShaderMaterial
var _mi: MeshInstance3D
var _shade: MeshInstance3D
var _mat: ShaderMaterial
var _shade_mat: ShaderMaterial


func _init() -> void:
	top_level = true
	_p.resize(N); _q.resize(N); _c.resize(N); _cq.resize(N)
	_m.resize(N); _s.resize(N); _tear.resize(N); _rnd.resize(N); _gy.resize(N); _a.resize(N); _rest.resize(N); _len.resize(N); _arc.resize(N)
	_cut.resize(N); _wet.resize(N); _low.resize(N); _small.resize(N)
	_node.resize(N); _chord.resize(N)
	_mat = VfxMaterials.make_water("water_tube")
	_mat.set_shader_parameter("tear_tex", VfxTextures.tex("water_tear"))
	_mi = MeshInstance3D.new()
	_mi.name = "Skin"
	_mi.mesh = skin_mesh(120, 14, 14)
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	_shade_mat = VfxMaterials.make("water_body_shadow")
	_shade_mat.set_shader_parameter("tear_tex", VfxTextures.tex("water_tear"))
	_shade = MeshInstance3D.new()
	_shade.name = "Shadow"
	_shade.mesh = skin_mesh(40, 6, 0)
	_shade.material_override = _shade_mat
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(_shade)
	_fan_mat = VfxMaterials.make_water("water_run")
	_fan_mat.set_shader_parameter("tear_tex", VfxTextures.tex("water_tear"))
	_fan_mi = MeshInstance3D.new()
	_fan_mi.name = "Fan"
	_fan_mi.mesh = RideFX.tubes(1, 22, 44)
	_fan_mi.material_override = _fan_mat
	_fan_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fan_mi)
	reset()


static var _meshes := {}

## Body: `along` x `round_` quads; `threads` thin tubes of 7 x 4. UV, UV2 as in the shader.
static func skin_mesh(along: int, round_: int, threads: int) -> ArrayMesh:
	var key := Vector3i(along, round_, threads)
	if _meshes.has(key):
		return _meshes[key]
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for id in threads + 1:
		var a := along if id == 0 else 7
		var r := round_ if id == 0 else 4
		var base := uv.size()
		for i in a + 1:
			for k in r + 1:
				uv.append(Vector2(float(i) / a, float(k) / r))
				uv2.append(Vector2(id, 0.0))
		for i in a:
			for k in r:
				var v := base + i * (r + 1) + k
				idx.append_array(PackedInt32Array([v, v + 1, v + r + 1, v + 1, v + r + 2, v + r + 1]))
	var verts := PackedVector3Array()
	verts.resize(uv.size())
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = mesh
	return mesh


# ---------------------------------------------------------------- pooling

func reset() -> void:
	state = S.IDLE
	arena = null
	count = 0
	age = 0.0
	_mass = 0.0
	_drawing = 0.0
	_planed = 0.0
	_struck = false
	_who = null
	_off = Vector3.ZERO
	_wets = false
	_swell = SWELL
	foot = Vector3.INF
	_drip = 0.0
	hand_at = Vector3.INF
	_cut.fill(0)
	_wet.fill(0)
	_low.fill(-1.0)
	_bold = 0.0
	_burst = 0.0
	_broke = INF
	_fan = -1.0
	_fan_mi.visible = false
	_mi.visible = true
	_small.fill(1.0)
	_tear.fill(0.0)
	_len.fill(0.12)
	_mat.set_shader_parameter("frozen", 0.0)
	_mat.set_shader_parameter("iced", 1000.0)
	visible = false
	set_process(false)


func on_acquire() -> void:
	visible = false
	set_process(false)
	var f := fields()
	for i in N:
		_rnd[i] = f.rng.randf_range(-1.0, 1.0)
	var sd := f.rng.randf()
	for m: ShaderMaterial in [_mat, _shade_mat]:
		m.set_shader_parameter("seed", sd)
	light_of_court(_mat)
	light_of_court(_fan_mat)
	_fan_mat.set_shader_parameter("seed", sd)


## What clear water (clear_water in water_surface.gdshaderinc) mirrors in this court: its sky and its walls.
static func light_of_court(m: ShaderMaterial) -> void:
	var court := VfxMaterials._court
	m.set_shader_parameter("sky_top", (court.sky_top as Vector3).lerp(court.sky_mid, 0.35))
	m.set_shader_parameter("sky_low", (court.sky_low as Vector3).lerp(court.sky_mid, 0.4))
	m.set_shader_parameter("ground_c", (court.wall_c as Vector3) * ((court.fill as Vector3) + 0.35 * VfxMaterials._sun_col))


func is_playing() -> bool:
	return state != S.IDLE


## The last `m` metres (towards the last mass) are ice.
func ice_from_tip(m: float) -> void:
	var l := 0.0
	for i in range(count / 2, count - 1):
		l += _len[i]
	_mat.set_shader_parameter("iced", l - m if m > 0.0 else 1000.0)


func set_frozen(k: float) -> void:
	_mat.set_shader_parameter("frozen", k)


# ---------------------------------------------------------------- where it comes from

func begin(mass: float, at: Vector3, from: Vector3, fwd: Vector3, side: Vector3) -> void:
	state = S.RISE
	age = 0.0
	visible = true
	_mass = mass
	_at = at
	_from = from
	_fwd = fwd
	_side = side if side.dot(from - at) <= 0.0 else -side
	_measure()
	# What is there at once comes out one after the other; what is still to come follows from the source.
	count = clampi(int(mass / 0.42), 2, N - 4) if mass > 1.0 else 2
	for i in count:
		_s[i] = -_reach_back - 0.10 * (count - 1 - i)
		_m[i] = mass / count
		_p[i] = from
		_q[i] = from
		_c[i] = Vector3.UP * 0.03
		_cq[i] = _c[i]


## More is being drawn from `at` (the simulation says so every 8 ticks).
func draws(at: Vector3) -> void:
	_from = at
	_drawing = 0.17


func _measure() -> void:
	var l := _half_span()
	_reach_back = l + _curve(-l).distance_to(_from) * 1.12


## Half the length of the arc: little water makes a short one, and a thin one as well.
func _half_span() -> float:
	return 0.5 * SPAN * pow(clampf(_mass / 12.0, 0.05, 1.0), 0.4)


## Where the hands of whoever holds it are in this picture (FxDirector). The arc follows them softly, but stays clear of chest and face.
func hands_at(right: Vector3, left: Vector3) -> void:
	if state != S.RISE or foot == Vector3.INF:
		return
	var right_first := _side.dot(_fwd.cross(Vector3.UP)) > 0.0
	for k in 2:
		var h := (right if (k == 0) == right_first else left) - foot
		var out := h.dot(_side) * (1.0 if k == 0 else -1.0)
		var goal := Vector3(clampf(out, 0.40, 0.80), clampf(h.y + 0.06, COLLAR + 0.10, 1.95), clampf(h.dot(_fwd), 0.05, 0.65))
		if k == 1:
			goal.x = -goal.x
		_hands_to[k] = goal


## Where the water that is `s` metres along the line belongs while hands hold it: one arc from end to end, over the head and before it, through the
## places above both hands and past them, where it trails outwards and down; and behind it a strand back to the source. It has to be seen from behind
## whoever holds it, so it is not where the simulation has its body (a point before the chest), it only moves with that.
func _curve(s: float) -> Vector3:
	var l := _half_span()
	var k := clampf(s / l, -1.0, 1.0)
	var o := foot if foot != Vector3.INF else _at - Vector3(0.0, 1.3, 0.0) - _fwd * 0.8
	var sway := (_at - o - Vector3(0.0, 1.3, 0.0) - _fwd * 0.8).limit_length(0.35) * 0.45
	var hand: Vector3 = _hands[0 if k >= 0.0 else 1]
	var u := absf(k)
	# the free end is carried higher than the one towards the source: it is a run of water, not a yoke
	var far := (0.58 if k >= 0.0 else 0.68) * l
	var end := Vector3(hand.x + signf(hand.x) * maxf(far, 0.40), 1.36 if k >= 0.0 else 1.10, hand.z * 0.4 - 0.10)
	var q: Vector3
	var way := (end - CROWN) * 0.42
	const AT := 0.40
	if u < AT:
		q = CROWN.bezier_interpolate(CROWN + Vector3(signf(k) * 0.32, 0.0, 0.0), hand - way * 0.33 + Vector3(0.0, 0.06, 0.0), hand, u / AT)
	else:
		q = hand.bezier_interpolate(hand + way * 0.5, end + Vector3(-signf(hand.x) * 0.22, 0.10, 0.0), end, (u - AT) / (1.0 - AT))
	q.y += 0.045 * sin(_clock * 2.1 - k * 4.2)
	var fold := o + sway + _side * q.x + Vector3(0.0, q.y, 0.0) + _fwd * q.z
	if s >= -l:
		return fold
	var v := clampf((-s - l) / maxf(_reach_back - l, 0.05), 0.0, 1.0)
	var mid := fold.lerp(_from, 0.45)
	mid.y = maxf(fold.y, _from.y) + 0.10 + 0.08 * (_reach_back - l)
	mid -= _side * 0.12
	return fold.lerp(mid, v).lerp(mid.lerp(_from, v), v)


# ---------------------------------------------------------------- one tick

func tick(at: Vector3, vel: Vector3, mass: float, held: bool, fwd: Vector3) -> void:
	if state == S.FREE and not held:          # it has burst; what the simulation still calls a body falls in there somewhere
		run()
		return
	age += DT
	_clock += DT
	_turn += 1
	_vel = vel
	_at = at
	if held:
		_hold(mass, fwd)
	else:
		if state == S.RISE:
			_loose()
		_fly()
	_mass = mass
	_chords()


func _hold(mass: float, fwd: Vector3) -> void:
	if state != S.RISE:                       # caught again in the air: gathered from where it is
		state = S.RISE
		age = 0.0
		_drawing = 0.0
		for i in count:
			_s[i] = (float(i) / maxf(count - 1, 1) - 0.5) * 2.0 * _half_span()
			_cut[i] = 0
	_fwd = fwd
	var side := fwd.cross(Vector3.UP).normalized()
	_side = side if side.dot(_side) >= 0.0 else -side
	_drawing -= DT
	_swell = lerpf(_swell, SWELL, 0.2)
	for k in 2:
		_hands[k] = (_hands[k] as Vector3).lerp(_hands_to[k], 0.10)
	var more := mass - _mass
	if more > 0.0:
		_m[0] += more
	elif more < 0.0:
		for i in count:
			_m[i] *= mass / maxf(_mass, 0.01)
	_mass = mass
	_measure()
	var flows := _drawing > 0.0
	# the last mass sits at the source until the next one has room behind it
	var gap := 0.27
	if flows and count < N and count > 1 and _s[1] - _s[0] > gap and _s[1] > -_reach_back + gap:
		for i in range(count, 0, -1):
			_p[i] = _p[i - 1]; _q[i] = _q[i - 1]; _c[i] = _c[i - 1]; _cq[i] = _cq[i - 1]
			_m[i] = _m[i - 1]; _s[i] = _s[i - 1]; _tear[i] = _tear[i - 1]; _len[i] = _len[i - 1]
		count += 1
		_s[0] = -_reach_back
		_m[0] = 0.02
		_p[0] = _from
		_q[0] = _from
	# In the hands the water lies closest in the middle.
	var end := _half_span()
	var step := 2.0 * end / maxf(count - 1, 6)
	var k := count - 1
	_s[k] = minf(_s[k] + RUN * DT, end)
	for i in range(count - 2, -1, -1):
		var room := step * (0.62 + 1.1 * (_s[i + 1] / end) * (_s[i + 1] / end)) if _s[i + 1] > -end else 0.19
		var s := minf(_s[i] + RUN * DT, _s[i + 1] - room)
		_s[i] = maxf(s, _s[i]) if i > 0 or not flows else -_reach_back
	# it is heaviest in the middle of the arc and runs out to its ends: what is too much in one place flows to the next
	for i in count - 1:
		var a := _s[i] / end
		var b := _s[i + 1] / end
		var wa := 0.55 if a < -1.0 else 1.25 - 0.95 * a * a
		var wb := 0.55 if b < -1.0 else 1.25 - 0.95 * b * b
		var j := (_m[i] / wa - _m[i + 1] / wb) * 0.10
		_m[i] -= j
		_m[i + 1] += j
	for i in count:
		var s := _s[i]
		var goal := _curve(s)
		var p := _p[i]
		var v := p - _q[i]
		_q[i] = p
		if s <= -_reach_back + 0.01:
			_p[i] = _from + Vector3(0.0, 0.03, 0.0)
			_q[i] = _p[i]
			_tear[i] = 0.10
			continue
		var out := clampf((-s - end) * 3.0, 0.0, 1.0)                 # 0 in the arc .. 1 in the strand
		var wide := 1.0 - minf(absf(s) / end, 1.0)
		# whole where it is heavy, in rags at its ends; and all of it is torn a little here and there, in places that travel with the water: whole
		# from end to end it was a silk scarf
		var loose := 0.09 * maxf(sin(_clock * 2.3 - s * 6.1 + _rnd[0] * 3.0), 0.0) + 0.05 * _rnd[i]
		_tear[i] = lerpf(_tear[i], lerpf(0.09, 0.30, maxf(out * 0.7, (1.0 - wide) * (1.0 - wide))) + loose, 0.12)
		# the hands carry its ends, the middle hangs on them: softer, later, lower
		var hold := lerpf(lerpf(190.0, 95.0, wide), 120.0, out)
		var damp := lerpf(0.80, 0.74, out)
		var way := goal - p
		if out > 0.0:                                    # along the strand it is carried, across it it wanders
			goal += _side * (0.045 * out * sin(_clock * 3.1 + s * 3.7)) + Vector3(0.0, 0.03 * out * sin(_clock * 4.3 - s * 5.1), 0.0)
			way = goal - p
			_p[i] = p + v * 0.5 + way * 0.40
		else:
			_p[i] = p + v * damp + way * (hold * DT * DT) + Vector3(0.0, -1.2 * DT * DT, 0.0)
	_shed(26.0 + 4.0 * _vel.length() + (16.0 if flows else 0.0), 0.45)


## What is stretched when the hands let go is not whole and at rest either: it goes on from there.
func _slack() -> void:
	for i in range(0, count - 1):
		_rest[i] = clampf(0.8 * _p[i].distance_to(_p[i + 1]), REST, 0.20 if _wets else 0.14)


## The hands let go: from here every mass keeps the speed it has, and the one nearest the body of the simulation goes with it.
func _loose() -> void:
	state = S.FLY
	age = 0.0
	_slack()
	_lead = 0
	for i in count:
		if absf(_s[i]) < absf(_s[_lead]):
			_lead = i
	_off = _p[_lead] - _at


## Thrown, the arc closes behind the mass that leads: both arms of it fold back and run after it, so that most of the water arrives as one lump with a tail.
func _fly() -> void:
	var speed := _vel.length()
	_off = _off * 0.62 if age < 0.12 else Vector3.ZERO
	_q[_lead] = _p[_lead]
	_p[_lead] = _at + _off
	_tear[_lead] = lerpf(_tear[_lead], 0.05, 0.2)
	var dir := _vel / maxf(speed, 0.1)
	var side := dir.cross(Vector3.UP).normalized()
	var up := side.cross(dir)
	for i in count:
		if i == _lead or _wet[i] != 0:
			continue
		var away := absi(i - _lead)
		var far := maxf(away - HEAD, 0.0)
		var p := _p[i]
		var v := (p - _q[i]) / DT
		# the throw takes hold of the middle first; the ends come after
		var take := clampf((age - 0.004 * away) / 0.06, 0.0, 1.0)
		v = v.lerp(_vel, 0.30 * take)
		v.y -= G * DT * minf(0.35 + 0.1 * far, 1.0) * take
		var turn := age * 7.0 + 0.45 * away + (0.0 if i > _lead else PI)
		var goal := _p[_lead] - dir * (0.050 * away + 0.012 * away * away) + (side * cos(turn) + up * sin(turn)) * (0.045 + 0.008 * away)
		_q[i] = p
		_p[i] = p + v * DT
		_p[i] += (goal - _p[i]) * (0.34 * take * (1.0 - 0.05 * far))
		_p[i] -= dir * maxf((_p[i] - _p[_lead]).dot(dir), 0.0)           # nothing gets there before the simulation does
		# whole at the head; the tail thins and tears, late in a long flight most of all
		var torn := 0.07 + 0.03 * _rnd[i] + clampf(far / 4.0, 0.0, 1.0) * clampf((age - 0.08) / 0.30, 0.0, 1.0) * 0.45 + 0.10 * clampf(age - 0.6, 0.0, 1.0)
		_tear[i] = lerpf(_tear[i], torn, 0.15 if torn > _tear[i] else 0.60)         # what hung in rags closes as the throw takes hold
	_links(_lead, 0.10)
	if _planed > 0.0:
		_planed -= DT
		_behind_plane()
	_shed(speed * 6.0, 0.8)


## Neighbours hold on to each other, each to the one nearer to `lead`; one that is pulled too far lets go for good.
func _links(lead: int, pull: float) -> void:
	for i in range(lead, count - 1):
		_link(i, i + 1, i, pull)
	for i in range(lead - 1, -1, -1):
		_link(i + 1, i, i, pull)


func _link(near: int, far: int, link: int, pull: float) -> void:
	if _cut[link] != 0:
		return
	var d := _p[near] - _p[far]
	var l2 := d.length_squared()
	var rest := _rest[link]
	if l2 <= rest * rest:
		return
	var l := sqrt(l2)
	var most := rest * TEAR * (1.0 + 0.30 * _rnd[link])
	if l > most and state != S.RISE and not (state == S.FLY and absi(link - _lead) <= HEAD + 1):
		_cut[link] = 1
		_part(near, far)
		return
	_p[far] += d * (pull * (l - rest) / l)


## Two pieces come apart: the neck between them is a few drops.
func _part(a: int, b: int) -> void:
	if not is_inside_tree():
		return
	var f := fields()
	var v := (_p[a] - _q[a] + _p[b] - _q[b]) * (0.5 / DT)
	for i in f.amount(2.0):
		var u := f.rng.randf()
		_drop(f, _p[a].lerp(_p[b], u), v * lerpf(0.75, 1.0, u) + f.in_disc(Vector3.UP) * 0.5, 0.007 + 0.010 * f.rng.randf())


func _drop(f: VfxFields, at: Vector3, v: Vector3, size: float, life: float = 0.9) -> void:
	f.drop(VfxFields.WATER, at, v, size, life, Color(0.86, 0.94, 0.98), 0.95, _floor_under(at) if at.y < 0.6 else _gy[0])


## Drops that leave the hem, `rate` per second.
func _shed(rate: float, spread: float) -> void:
	_drip += rate * DT * VfxFields.DENSITY[VfxMaterials.quality]
	if _drip < 1.0 or not is_inside_tree():
		return
	var f := fields()
	while _drip >= 1.0:
		_drip -= 1.0
		var i := f.rng.randi() % maxi(count, 1)
		if _wet[i] != 0:
			continue
		var v := (_p[i] - _q[i]) / DT
		_drop(f, _p[i] + _c[i] * f.rng.randf_range(0.5, 1.0), v * 0.92 + Vector3(f.rng.randfn(), f.rng.randfn(), f.rng.randfn()) * spread,
			0.005 + 0.019 * pow(f.rng.randf(), 3.0))


# ---------------------------------------------------------------- the whip

## Before the blow: the water that is in the hand runs out and round, so that it is there when the blow counts.
func swing(hand: Vector3, dir: Vector3, reach: float, left: float, dt: float) -> void:
	if state != S.POSE or count != N:
		return
	_aim_whip(hand, dir, reach)
	var x := WHIP_HIT * clampf(1.0 - left / WHIP_LEAD, 0.0, 1.0)
	var follow := 1.0 - exp(-dt * lerpf(22.0, 90.0, x / WHIP_HIT))
	_mass = lerpf(_mass, WHIP_KG, follow)
	_swell = lerpf(_swell, SWELL, follow)
	for i in N:
		var u := float(i) / (N - 1)
		_p[i] = _p[i].lerp(_whip_at(u, x, hand), follow)
		_q[i] = _p[i]
		_m[i] = lerpf(_m[i], _whip_share(i), follow)
		_c[i] = _c[i].lerp(Vector3.DOWN * _whip_wide(u, sqrt(_area(i) * 0.32), 12.0), follow * 0.6)
		_cq[i] = _c[i]
		_tear[i] = lerpf(_tear[i], _whip_tear(u, x), follow)
		_len[i] = lerpf(_len[i], WHIP_SKIN, follow)


func lash(hand: Vector3, dir: Vector3, reach: float) -> void:
	var had := state == S.POSE and count == N       # the water that was in the hand before the blow goes into the whip
	state = S.WHIP
	_struck = false
	age = WHIP_HIT * WHIP_S
	visible = true
	_wets = true
	_swell = SWELL
	_who = null
	_aim_whip(hand, dir, reach)
	_mass = WHIP_KG
	hand_at = hand
	count = N
	_cut.fill(0)
	_wet.fill(0)
	for i in N:
		var u := float(i) / (N - 1)
		_m[i] = _whip_share(i)
		_q[i] = _p[i] if had else _whip_at(u, WHIP_HIT * 0.6, hand)
		_p[i] = _whip_at(u, WHIP_HIT, hand)
		_tear[i] = _whip_tear(u, WHIP_HIT)
		_len[i] = WHIP_SKIN
		if not had:
			_c[i] = Vector3.DOWN * 0.10
			_cq[i] = _c[i]


func meets(who: ActorState) -> void:
	if state != S.WHIP or who == null:
		return
	_who = who
	for i in N:                                      # it lies on them in the very picture in which they are struck
		_p[i] = _whip_on(float(i) / (N - 1), hand_at)


func _aim_whip(hand: Vector3, dir: Vector3, reach: float) -> void:
	_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	_side = _dir.cross(Vector3.UP)
	_reach = reach
	_gy[0] = _floor_under(hand)


## Thin where it leaves the hand, heaviest past its middle, running out at the tip.
func _whip_share(i: int) -> float:
	var u := float(i) / (N - 1)
	return WHIP_KG / N * (0.35 + 1.65 * smoothstep(0.1, 0.55, u) * (1.0 - smoothstep(0.80, 1.0, u)) + 0.25 * _rnd[i])


func _whip_tear(u: float, x: float) -> float:
	return 0.07 + 0.10 * u * u + 0.26 * x * u * u


## The curtain it drags behind it: broad in the middle, narrow at the hand and running out to a point.
func _whip_wide(u: float, r: float, speed: float) -> float:
	return clampf(speed * 0.022, r * 3.0, r * 6.0) * (0.40 + 0.60 * smoothstep(0.05, 0.45, u)) * (1.0 - 0.62 * smoothstep(0.55, 1.0, u))


## Where the water at share `u` of the whip belongs, `x` of its time gone. The hand leads, the tip arrives last; it crosses the middle when the blow
## counts, as far out as the rules reach.
func _whip_at(u: float, x: float, hand: Vector3) -> Vector3:
	var turned := 1.0 - pow(1.0 - x, 2.0) + (1.0 - u) * 0.22 * minf(x * 6.0, 1.0)
	var ang := lerpf(-1.05, 1.15, minf(turned, 1.05))
	var out := _reach * u * (0.32 + 0.68 * smoothstep(0.0, 0.34, x)) * lerpf(1.0, 0.94, u * maxf(x - 0.5, 0.0))
	var drop := clampf(hand.y - _gy[0] - 0.14, 0.0, 0.45)
	return hand + (_dir * cos(ang) + _side * sin(ang)) * out + Vector3(0.0, -drop * u * u + 0.22 * sin(u * PI) * (1.0 - x), 0.0)


## The same once it has struck somebody: it is stopped there. A bow from the hand to them, and what is past them goes round them and slides down.
func _whip_on(u: float, hand: Vector3) -> Vector3:
	var to := Vector3(_who.pos.x - hand.x, 0.0, _who.pos.z - hand.z)
	var d := maxf(to.length(), 0.5)
	to /= d
	var side := to.cross(Vector3.UP)
	var reach := maxf(d - 0.42, 0.3)
	var s := u * maxf(_reach * 0.96, reach + 1.1)
	var chest := _who.pos.y + 1.22 - 0.9 * maxf(age - WHIP_HIT * WHIP_S, 0.0)
	if s < reach:
		var k := s / reach
		var bow := 0.55 * sin(k * PI) * clampf((age - WHIP_HIT * WHIP_S) / 0.10, 0.0, 1.0)
		return hand + to * s + side * bow + Vector3(0.0, (chest - hand.y) * k * k + 0.10 * sin(k * PI), 0.0)
	var ang := (s - reach) / 0.42
	return Vector3(_who.pos.x, chest - 0.10 * ang, _who.pos.z) + (-to * cos(ang) + side * sin(ang)) * 0.42


func _whip() -> void:
	var x := clampf(age / WHIP_S, 0.0, 1.0)
	_gy[0] = _floor_under(hand_at)
	for i in N:
		var u := float(i) / (N - 1)
		var goal := _whip_at(u, x, hand_at) if _who == null else _whip_on(u, hand_at)
		var p := _p[i]
		_q[i] = p
		_p[i] = p.lerp(goal, lerpf(0.95, 0.72, u))
		_tear[i] = _whip_tear(u, x)
	_shed(60.0 + 260.0 * x, 1.0)
	if x >= WHIP_RUN:
		_free_whip()


## The hand stops, the water does not: it runs on, the tip fastest, and comes apart from there inwards.
func _free_whip() -> void:
	_go(S.FREE)
	_slack()
	for i in N:
		var u := float(i) / (N - 1)
		var v := ((_p[i] - _q[i]) / DT).limit_length(3.0 + 8.0 * u)
		var away := _p[i] - hand_at
		away.y = 0.0
		v += away.limit_length(1.0) * (1.6 * u) + Vector3(0.0, (0.6 if _who == null else -0.6) + 0.8 * _rnd[i], 0.0)
		_q[i] = _p[i] - v * DT
		_tear[i] = maxf(_tear[i], 0.25 * u)


# ---------------------------------------------------------------- on its own

## `wide`: length of the chord, out of the plane the line runs in (`axis`). `follow` < 1: the water comes after the places it is given;
## `carry`: what it is moved by first, with the hand that holds it.
func pose(points: PackedVector3Array, mass: float, wide: float, axis: Vector3 = Vector3.UP, follow: float = 1.0,
		carry: Vector3 = Vector3.ZERO) -> void:
	if state != S.POSE or count != mini(points.size(), N):
		_go(S.POSE)
		follow = 1.0
	visible = true
	count = mini(points.size(), N)
	_mass = mass
	for i in count:
		_p[i] = points[i] if follow >= 1.0 else (_p[i] + carry).lerp(points[i], follow)
		_q[i] = _p[i]
		var u := float(i) / maxf(count - 1, 1)
		_m[i] = mass / count * (0.3 + 1.1 * sin(u * PI))
		_c[i] = axis * wide if follow >= 1.0 else _c[i].lerp(axis * wide, follow)
		_tear[i] = 0.12
		_swell = SMALL
		_len[i] = points[i].distance_to(points[mini(i + 1, count - 1)])
		_cq[i] = _c[i]


func _go(to: S) -> void:
	state = to
	age = 0.0


func let_go() -> void:
	if state == S.RISE:
		_loose()
	if state != S.FREE and state != S.IDLE and state != S.POUR:
		_go(S.FREE)


func pour_to(p: Vector3) -> void:
	_to = p
	_go(S.POUR)


## It met something at `at`, whose face looks along `normal`. `who`: a fighter it flows round; null: a plane.
func strike(at: Vector3, normal: Vector3, who: ActorState = null) -> void:
	if state == S.IDLE:
		return
	_plane = Plane(normal, at)
	_planed = 0.6
	_who = who
	_struck = true
	_half = _lead
	_blow = Vector3(_vel.x, 0.0, _vel.z).normalized() if Vector2(_vel.x, _vel.z).length() > 0.5 else -Vector3(normal.x, 0.0, normal.z).normalized()
	if state != S.FREE:
		_go(S.FREE)


## Thrown back, still one body: nothing of it may get behind the guard it met.
func turned(at: Vector3, normal: Vector3) -> void:
	_plane = Plane(normal, at)
	_planed = 0.35
	age = 0.0
	_off = Vector3.ZERO


## True as long as something is left.
func run() -> bool:
	_clock += DT
	age += DT
	_broke += DT
	_turn += 1
	match state:
		S.WHIP:
			_whip()
			_chords()
		S.POSE:
			pass
		S.POUR:
			for i in count:
				_q[i] = _p[i]
				_p[i] = _p[i].lerp(_to, 0.28)
				_c[i] *= 0.80
				_m[i] *= 0.74
			if age > 0.16:
				_go(S.IDLE)
		S.FREE:
			_free()
			_chords()
			_pieces()
		_:
			return false
	return state != S.IDLE


func _free() -> void:
	var left := 0
	_planed -= DT
	var round_him := _who != null and _struck
	for i in count:
		if _wet[i] != 0:
			continue
		if _low[i] >= 0.0:
			if _run_on(i):
				left += 1
			continue
		var p := _p[i]
		var v := (p - _q[i]) * (0.992 / DT)
		v.y -= G * DT * (2.6 if _who != null and age > 0.06 else 1.0)          # (a bucketful comes down at once, it does not hang about them)
		if round_him:
			# what struck somebody is slowed by them, and clings to them on its way round
			v.x *= 0.93
			v.z *= 0.93
		var n := p + v * DT
		if _who != null:
			var c := _who.pos
			var ax := n.x - c.x
			var az := n.z - c.z
			var d2 := ax * ax + az * az
			if d2 < 0.1225 and n.y > c.y and n.y < c.y + 1.75:
				var out := Vector3(-v.x, 0.0, -v.z).normalized() if d2 < 1e-4 else Vector3(ax, 0.0, az) / sqrt(d2)
				v = _part_on(i, v, out) if _struck else _round(i, v, out)
				n = Vector3(c.x, n.y, c.z) + out * 0.36 + v * (DT * 0.5)
			elif round_him and age < 0.22 and d2 < 0.45:
				v -= Vector3(ax, 0.0, az) * (26.0 * DT / sqrt(d2))
				n = p + v * DT
		if _planed > 0.0 and _who == null and _plane.distance_to(n) < 0.05:
			v = _round(i, v, _plane.normal)
			n += _plane.normal * (0.06 - _plane.distance_to(n))
		_q[i] = n - v * DT
		_p[i] = n
		if (_turn + i) % 5 == 0 or age < 0.03:
			_gy[i] = _floor_under(n)
		if n.y < _gy[i] + 0.04 or age > LIFE:
			_land(i, v)
			left += 1 if _wet[i] == 0 else 0
			continue
		# a blow drives the water together before it bursts
		if _struck and age < WHOLE:
			_tear[i] = lerpf(_tear[i], 0.12, 0.75)
		else:
			_tear[i] = minf(_tear[i] + DT * ((1.5 if _struck else 1.25) + 0.7 * _rnd[i]), 1.0)
		left += 1
	_links(clampi(count / 2, 0, count - 1), 0.05)
	if round_him:                                     # (a link may have drawn one into them)
		for i in count:
			var d := Vector3(_p[i].x - _who.pos.x, 0.0, _p[i].z - _who.pos.z)
			var l := d.length()
			if l > 0.01 and l < 0.35 and _wet[i] == 0 and _p[i].y < _who.pos.y + 1.75:
				d *= (0.35 - l) / l
				_p[i] += d
				_q[i] += d
	_scatter()
	_shed(38.0 if left > 0 else 0.0, 0.9)
	if _fan >= 0.0:
		_fan += DT
		_mi.visible = left > 0
	if left == 0 and (_fan < 0.0 or _fan > FAN_S):
		_go(S.IDLE)


## It has come down off somebody and runs on along the floor the way the blow went: a low tongue that gets thinner and stands still as a wet patch.
func _run_on(i: int) -> bool:
	_low[i] += DT
	var v := (_p[i] - _q[i]) * (0.945 / DT)
	_q[i] = _p[i]
	_p[i] += v * DT
	if (_turn + i) % 4 == 0:
		_gy[i] = _floor_under(_p[i])
	if (roundi(_low[i] / DT) + i) % 9 == 0:
		_soak(i, 0.26)
	_p[i].y = _gy[i] + 0.07
	_m[i] *= 0.993
	_tear[i] = 0.05 + 0.50 * (_low[i] / RUNS) * (_low[i] / RUNS) + 0.08 * _rnd[i]
	if _low[i] < RUNS and age < LIFE:
		return true
	_wet[i] = 1
	_cut[i] = 1
	if i > 0:
		_cut[i - 1] = 1
	return false


## All that comes down off him runs outward as one fan, as far as the floor goes: neither into the pool nor up a wall.
func _fan_out() -> void:
	_fan = 0.0
	var c := _who.pos
	_fan_at = Vector3(c.x, _floor_under(c), c.z) - _blow * 0.30
	var side := _blow.cross(Vector3.UP)
	var most := FAN_M * clampf(sqrt(_mass / 9.0), 0.6, 1.0)
	var far := Vector3.ZERO
	for k in 3:
		var way := [(_blow * 0.35 - side).normalized(), _blow, (_blow * 0.35 + side).normalized()][k] as Vector3
		var m := 0.4
		while m < most:
			var p := _fan_at + way * (m + 0.3)
			if arena != null and arena.in_pool(p.x, p.z) or absf(_floor_under(p) - _fan_at.y) > 0.10:
				break
			m += 0.3
		far[k] = minf(m, most)
	_fan_mat.set_shader_parameter("at", _fan_at)
	_fan_mat.set_shader_parameter("dir", _blow)
	_fan_mat.set_shader_parameter("room", far)
	_fan_mi.custom_aabb = AABB(_fan_at - Vector3(3.0, 0.3, 3.0), Vector3(6.0, 1.0, 6.0))
	_fan_mi.visible = true
	if is_inside_tree():               # the stone is dark from the first moment: that shape is seen from afar, and it stays
		fields().mark("wet", _fan_at + _blow * (0.50 * far.y), 0.62 * maxf(far.y, 0.8), 10.0, Vector3.UP, Color.WHITE, 1.0)


## Where water runs the stone goes dark at once: that is what one sees of it from afar, and what stays.
func _soak(i: int, r: float) -> void:
	if i % 3 == 0 and is_inside_tree():
		fields().mark("wet", Vector3(_p[i].x, _gy[i], _p[i].z), r + 0.08 * absf(_rnd[i]), 10.0, Vector3.UP, Color.WHITE, 0.9, 0.0, 0.25)


## The first touch of a mass on somebody: one half of the water goes round the one side of them, one round the other, some of it up over the shoulder and
## most of it down. All of it stays one sheet as long as it can.
func _part_on(i: int, v: Vector3, out: Vector3) -> Vector3:
	var into := -v.dot(out)
	if into <= 0.3:
		return v
	var along := v + out * into
	if into < 4.0:                                  # it is running round them already
		return along
	if _broke == INF:
		_broke = 0.0
	var way := _blow.cross(Vector3.UP) * (1.0 if i >= _half else -1.0)
	way = (way - out * way.dot(out)).normalized()
	var share := float(absi(i - _half)) / maxf(maxf(_half, count - 1 - _half), 1.0)
	if i % 3 == 0 and is_inside_tree():
		fields().droplet_burst(_p[i], (out + way + Vector3.UP * 0.5).normalized(), 5.0, 3.0, _gy[i], 1.0, 0.024)
	return way * minf(into, 15.0) * lerpf(0.24, 0.50, share + 0.15 * _rnd[i]) + Vector3.UP * (lerpf(1.5, -1.5, share) + 0.7 * _rnd[i]) + out * 0.4


## Speed after a mass has met a face that looks along `out`: a third to a half of it stays, along the face, parted into fingers of FINGER masses that
## hold on to each other: the first of each runs ahead and draws the others out into a tongue.
func _round(i: int, v: Vector3, out: Vector3) -> Vector3:
	var into := -v.dot(out)
	if into <= 0.3:
		return v
	if into > 3.0 and _broke == INF:
		_broke = 0.0
	var along := v + out * into
	var side := out.cross(Vector3.UP).normalized()
	var g := i / FINGER
	var ang := FINGERS[g % FINGERS.size()] + 0.25 * _rnd[g * FINGER]
	var ahead := float(i % FINGER) / (FINGER - 1)
	along = along * 0.45 + (side * cos(ang) + Vector3.UP * sin(ang)) * minf(into, 14.0) * lerpf(0.20, 0.44, ahead)
	if i % FINGER == 0 and i > 0:
		_cut[i - 1] = 1
	if i % FINGER == FINGER - 1:
		_cut[i] = 1
	if i % 2 == 0 and v.length_squared() > 9.0 and is_inside_tree():
		var f := fields()
		f.droplet_burst(_p[i], (out + Vector3.UP * 0.4).normalized(), 5.0, 3.0, _gy[i], 1.3, 0.024)
	return along + out * (0.10 * into)


func _land(i: int, v: Vector3) -> void:
	if _who != null and _struck and age < LIFE - RUNS and not (arena != null and arena.in_pool(_p[i].x, _p[i].z)):
		_low[i] = 0.0
		if _fan < 0.0:
			_fan_out()
		_m[i] *= 1.35                               # (seen flat, from a low place)
		var on := _blow * (6.4 + 1.6 * _rnd[i]) + Vector3(v.x, 0.0, v.z) * 0.35 \
				+ _blow.cross(Vector3.UP) * (2.6 * float(i - _half) / maxf(_half, 1.0))              # (a fan: one tongue, not two balls)
		_soak(i, 0.20)
		_p[i].y = _gy[i] + 0.035
		_q[i] = _p[i] - on * DT
		# what still runs down them is not strung to it
		if i > 0 and _p[i - 1].y > _gy[i] + 0.45:
			_cut[i - 1] = 1
		if i < count - 1 and _p[i + 1].y > _gy[i] + 0.45:
			_cut[i] = 1
		return
	_wet[i] = 1
	if i > 0:
		_cut[i - 1] = 1
	_cut[i] = 1
	if not is_inside_tree():
		return
	var f := fields()
	var at := Vector3(_p[i].x, _gy[i], _p[i].z)
	f.droplet_burst(at + Vector3(0.0, 0.03, 0.0), (Vector3.UP + Vector3(v.x, 0.0, v.z) * 0.10).normalized(), 3.0, 1.7, at.y, 1.0, 0.014)
	if arena != null and arena.in_pool(at.x, at.z):
		if i % 4 == 0:
			WorldForce.push(at, 0.0, 0.35, 5.0)
	elif _wets and i % 2 == 0:
		f.mark("wet", at, 0.16 + 0.10 * absf(_rnd[i]), 9.0, Vector3.UP, Color.WHITE, 0.9, 0.0, 0.3)


## A mass that hangs on to nothing any more is no sheet: it goes on as a few large drops, at once.
func _scatter() -> void:
	if not is_inside_tree():
		return
	for i in count:
		if _wet[i] != 0 or _cut[i] == 0 and i < count - 1 or i > 0 and _cut[i - 1] == 0 or _low[i] >= 0.0 or age < (WHOLE if _struck else 0.05):
			continue
		_wet[i] = 1
		var f := fields()
		var v := (_p[i] - _q[i]) / DT
		for k in f.amount(7.0):
			_drop(f, _p[i] + _c[i] * f.rng.randf() * 0.8, v + Vector3(f.rng.randfn(), f.rng.randfn(), f.rng.randfn()) * 0.6, 0.008 + 0.018 * f.rng.randf(), 1.0)


func _behind_plane() -> void:
	for i in count:
		var d := _plane.distance_to(_p[i])
		if d < 0.05:
			_p[i] += _plane.normal * (0.05 - d)


func _floor_under(p: Vector3) -> float:
	if arena == null:
		return 0.0
	if arena.in_pool(p.x, p.z):
		return arena.pool_level
	return arena.ground_height(p.x, p.z, p.y + 0.2)


## The chord of every mass: in the hands and in the strand a short one that turns slowly, in fast water one that trails behind.
func _chords() -> void:
	for i in count:
		_cq[i] = _c[i]
		if _wet[i] != 0:
			continue
		if _low[i] >= 0.0:
			_c[i] = _c[i].lerp(_blow * -0.58 + _blow.cross(Vector3.UP) * (0.14 * _rnd[i]), 0.45)
			continue
		var v := (_p[i] - _q[i]) / DT
		var a := _area(i)
		var r := sqrt(a * 0.32)                        # radius if it were round
		var want: Vector3
		if state == S.RISE:
			var turn := 0.55 * sin(_clock * 1.1 + _s[i] * 1.7)
			want = (_fwd * sin(turn) + Vector3.DOWN * cos(turn)) * (r * 2.9)
			_c[i] = _c[i].lerp(want, 0.10)
			continue
		var speed := v.length()
		var wide: float
		var back := v / maxf(speed, 0.1)
		if state == S.WHIP:
			# a curtain that the band drags behind it and that falls out of it
			wide = _whip_wide(float(i) / (N - 1), r, speed)
			want = (Vector3.DOWN * 0.88 - back * 0.48) * wide
		else:
			# it trails, and it is flung up and down as well: a bucketful is as high as it is wide
			var turn := 0.9 * sin(_arc[i] * 3.2 + 6.0 * _rnd[0]) + 0.35 * _rnd[i]
			wide = minf(clampf(speed * 0.036, r * 2.6, r * (4.6 if _wets else 9.0)), 0.62)
			want = (Vector3.UP * sin(turn) - back * cos(turn)) * wide
			if state == S.FLY:
				# the head is as round as a lump of water is, the tail a band on edge
				var across := back.cross(Vector3.UP).normalized()
				var lie := age * 5.0 + 0.5 * absi(i - _lead)
				want = (across * cos(lie) + Vector3.UP * sin(lie)) * (r * lerpf(2.7, 3.4, clampf((absi(i - _lead) - HEAD) / 4.0, 0.0, 1.0)))
			elif _struck and _who != null:
				# a sheet that lies on them and stands out behind them as it leaves
				var out := Vector3(_p[i].x - _who.pos.x, 0.0, _p[i].z - _who.pos.z)
				var flat := (_p[mini(i + 1, count - 1)] - _p[maxi(i - 1, 0)]).cross(out)
				if flat.length_squared() > 1e-6:
					flat = flat.normalized()
					want = (flat if flat.y < 0.0 else -flat) * lerpf(0.34, 0.60, clampf(age / 0.15, 0.0, 1.0))
			elif _struck and state == S.FREE:
				# a tongue that runs along what it met is spread out across its own way
				var line := _p[mini(i + 1, count - 1)] - _p[maxi(i - 1, 0)]
				var flat := line.cross(_plane.normal)
				if flat.length_squared() > 1e-5:
					want = flat.normalized() * minf(wide * 1.3, 0.55)
		if i == 0 or i == count - 1 or _cut[i - 1] != 0 or _cut[i] != 0:          # a piece runs out, it does not end as a plate
			want = want.limit_length(maxf(r * 2.2, 0.05)) if state == S.FREE and not _struck else want * (0.62 if state != S.FLY else 1.0)
		_c[i] = _c[i].lerp(want, 0.20 if not _struck or age > 0.1 else 0.45)
	for i in count - 1:
		_len[i] = lerpf(_len[i], _p[i].distance_to(_p[i + 1]), 0.05)
	# one skin: neighbours turn and spread together
	for i in range(1, count):
		if _cut[i - 1] == 0 and _wet[i] == 0:
			var mid := (_c[i] + _c[i - 1]) * 0.5
			_c[i] = _c[i].lerp(mid, 0.45)
			_c[i - 1] = _c[i - 1].lerp(mid, 0.45)


## Section of the water at mass `i`: its share of the volume over its share of the length.
func _area(i: int) -> float:
	var l := 0.0
	l += 0.5 * _p[i].distance_to(_p[i - 1]) if i > 0 and _cut[i - 1] == 0 else CAP
	l += 0.5 * _p[i].distance_to(_p[i + 1]) if i < count - 1 and _cut[i] == 0 else CAP
	# never shorter than what a mass is drawn as when it is alone (its two caps): crowded or cut off it would else be a plate as thick as a hand.
	# (A whip is not yet stretched when it starts: no lump for that.)
	return _m[i] * _swell / maxf(l, LEAST[state])


## A scrap is no body of water: what is left of a piece shorter than a hand and a half thins to nothing while its drops fly on.
func _pieces() -> void:
	var from := 0
	for i in count:
		if i < count - 1 and _cut[i] == 0:
			continue
		var l := 0.0
		for k in range(from, i):
			l += _p[k].distance_to(_p[k + 1])
		var goal := smoothstep(0.06, 0.32, l)
		for k in range(from, i + 1):
			_small[k] += ((goal if _low[k] < 0.0 else 1.0) - _small[k]) * 0.35
		from = i + 1


# ---------------------------------------------------------------- the picture

func show_at(alpha: float) -> void:
	if state == S.IDLE or count < 1:
		visible = false
		return
	var lo := _p[0]
	var hi := lo
	var mid := count / 2
	_arc[mid] = 0.0
	for i in range(mid + 1, count):
		_arc[i] = _arc[i - 1] + _len[i - 1]
	for i in range(mid - 1, -1, -1):
		_arc[i] = _arc[i + 1] - _len[i]
	for i in count:
		_a[i] = _area(i) * _small[i] if _wet[i] == 0 else 0.0
	for i in count:
		# evened out between neighbours, so that the line shows no beads
		var a := _a[i]
		var before := _a[i - 1] if i > 0 and _cut[i - 1] == 0 else a
		var after := _a[i + 1] if i + 1 < count and _cut[i] == 0 else a
		var p := _q[i].lerp(_p[i], alpha)
		var c := _cq[i].lerp(_c[i], alpha) * (sqrt(_small[i]) if _wet[i] == 0 else 0.0)      # (a film with nothing in it would still be seen)
		_node[i] = Vector4(p.x, p.y, p.z, 0.5 * a + 0.25 * (before + after))
		_chord[i] = Vector4(c.x, c.y, c.z, minf(_tear[i], 0.99) + (2.0 if _cut[i] != 0 else 0.0))
		lo = lo.min(p)
		hi = hi.max(p)
	_bold = move_toward(_bold, 1.0 if state == S.FLY or _struck and _who != null else 0.0, 0.12)
	_mat.set_shader_parameter("bold", _bold)
	_burst = move_toward(_burst, float(_broke < BURST_S), 0.34 if _broke < BURST_S else 0.05)
	_mat.set_shader_parameter("burst", _burst)
	_mat.set_shader_parameter("froth", lerpf(1.0, 0.35, clampf((age - 0.05) / 0.12, 0.0, 1.0)) if state == S.FREE else 0.55 if state == S.FLY else 1.0)
	for m: ShaderMaterial in [_mat, _shade_mat]:
		m.set_shader_parameter("node", _node)
		m.set_shader_parameter("chord", _chord)
		m.set_shader_parameter("arc", _arc)
		m.set_shader_parameter("count", count)
		m.set_shader_parameter("flow", _clock + alpha * DT)
	if _fan >= 0.0:
		var t := _fan + (alpha - 1.0) * DT
		_fan_mat.set_shader_parameter("run", 1.0 - exp(-4.6 * maxf(t, 0.02)))
		_fan_mat.set_shader_parameter("fall", smoothstep(0.42, FAN_S, t))
	var box := AABB(lo - Vector3.ONE * 0.6, hi - lo + Vector3.ONE * 1.2)
	_mi.custom_aabb = box
	_shade.custom_aabb = box
	visible = true


## The middle of what is drawn (tools).
func middle() -> Vector3:
	var o := Vector3.ZERO
	for i in count:
		o += _p[i]
	return o / maxf(count, 1)


## Where the water was going when the simulation last said so.
func way() -> Vector3:
	return _vel
