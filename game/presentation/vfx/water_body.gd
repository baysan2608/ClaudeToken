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
## Its volume is the mass in the simulation times SWELL. All arrays are made once; nothing is allocated while it runs.

enum S { IDLE, RISE, FLY, WHIP, POSE, FREE, POUR }

const N := 20
const DT := 1.0 / 60.0
const G := 9.81
const SWELL := 1.4e-3                # m3 drawn per kg: 1.4 times the true volume
const RUN := 4.6                     # m/s at which water climbs to the hands
const FOLD := 0.92                   # m along the fold that 12 kg make in the hands
const REST := 0.075                  # m between neighbours that nothing pulls apart ...
const TEAR := 2.2                    # ... and how many times that a link stands
const LEAST: Array[float] = [0.1, 0.045, 0.10, 0.23, 0.08, 0.16, 0.08]     # m a mass is spread over at the least, per state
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
const WHOLE := 0.15                  # s after a blow in which what bursts is still sheets and not yet strings

var state := S.IDLE
var count := 0
var age := 0.0                       # s in this state
var hand_at := Vector3.INF           # FxDirector: where the hand of a lash is in this picture
var arena: ArenaMap = null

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
var _wets := false                   # leaves marks of its own (a lash has no puddle in the simulation)

var _mi: MeshInstance3D
var _shade: MeshInstance3D
var _mat: ShaderMaterial
var _shade_mat: ShaderMaterial


func _init() -> void:
	top_level = true
	_p.resize(N); _q.resize(N); _c.resize(N); _cq.resize(N)
	_m.resize(N); _s.resize(N); _tear.resize(N); _rnd.resize(N); _gy.resize(N); _a.resize(N); _rest.resize(N); _len.resize(N); _arc.resize(N)
	_cut.resize(N); _wet.resize(N)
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
	count = 0
	age = 0.0
	_mass = 0.0
	_drawing = 0.0
	_planed = 0.0
	_struck = false
	_who = null
	_off = Vector3.ZERO
	_wets = false
	_drip = 0.0
	hand_at = Vector3.INF
	_cut.fill(0)
	_wet.fill(0)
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
	_reach_back = 0.5 * FOLD + _curve(-0.5 * FOLD).distance_to(_from) * 1.12


## Where the water that is `s` metres along the line belongs while hands hold it: a fold that hangs lowest in its middle, and behind it an arc back to
## the source.
func _curve(s: float) -> Vector3:
	var l := 0.5 * FOLD
	var h := clampf(s, -l, l)
	var k := h / l
	var fold := _at + _side * (h * 0.80) + Vector3(0.0, 0.17 * k * k - 0.03, 0.0) - _fwd * (0.16 * k * k)
	if s >= -l:
		return fold
	var u := clampf((-s - l) / maxf(_reach_back - l, 0.05), 0.0, 1.0)
	var mid := fold.lerp(_from, 0.45)
	mid.y = maxf(fold.y, _from.y) + 0.16 + 0.10 * (_reach_back - l)
	mid -= _side * 0.12
	return fold.lerp(mid, u).lerp(mid.lerp(_from, u), u)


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
			_s[i] = (float(i) / maxf(count - 1, 1) - 0.5) * FOLD
			_cut[i] = 0
	_fwd = fwd
	var side := fwd.cross(Vector3.UP).normalized()
	_side = side if side.dot(_side) >= 0.0 else -side
	_drawing -= DT
	_measure()
	var more := mass - _mass
	if more > 0.0:
		_m[0] += more
	elif more < 0.0:
		for i in count:
			_m[i] *= mass / maxf(_mass, 0.01)
	var flows := _drawing > 0.0
	# the last mass sits at the source until the next one has room behind it
	var gap := 0.21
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
	var full := pow(clampf(_mass / 12.0, 0.05, 1.0), 0.4)
	var end := 0.5 * FOLD * full
	var step := 2.0 * end / maxf(count - 1, 6)
	var k := count - 1
	_s[k] = minf(_s[k] + RUN * DT, end)
	for i in range(count - 2, -1, -1):
		var room := step * (0.62 + 1.1 * (_s[i + 1] / end) * (_s[i + 1] / end)) if _s[i + 1] > -end else 0.16
		var s := minf(_s[i] + RUN * DT, _s[i + 1] - room)
		_s[i] = maxf(s, _s[i]) if i > 0 or not flows else -_reach_back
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
		var out := clampf((-s - 0.5 * FOLD) * 3.0, 0.0, 1.0)          # 0 in the fold .. 1 in the strand
		var wide := 1.0 - minf(absf(s) / (0.5 * FOLD), 1.0)
		_tear[i] = lerpf(_tear[i], lerpf(0.13, 0.20, maxf(out, 1.0 - wide)) + 0.05 * _rnd[i], 0.12)       # it is in rags from the start, most of all at its ends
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
	_shed(5.0 + 4.0 * _vel.length() + (16.0 if flows else 0.0), 0.35)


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


func _fly() -> void:
	var speed := _vel.length()
	var ramp := clampf(age / 0.11, 0.0, 1.0)
	_off = _off * 0.62 if age < 0.12 else Vector3.ZERO
	_q[_lead] = _p[_lead]
	_p[_lead] = _at + _off
	for i in count:
		if i == _lead or _wet[i] != 0:
			continue
		var away := absi(i - _lead)
		var p := _p[i]
		var v := (p - _q[i]) / DT
		# the throw takes hold of the middle first; the ends come after, a little slower and each a little its own way
		var share := 1.0 - 0.020 * away * (1.0 + 0.5 * _rnd[i])
		var take := clampf((age - 0.006 * away) / 0.07, 0.0, 1.0) * (1.0 - clampf((age - 0.10) / 0.08, 0.0, 1.0))
		v = v.lerp(_vel * share, 0.38 * take)
		v.y -= G * DT * ramp
		_q[i] = p
		_p[i] = p + v * DT
	for i in count:                           # it tears from the ends towards the middle
		_tear[i] = minf(_tear[i] + DT * (2.6 + 0.16 * absi(i - _lead) + 1.0 * _rnd[i]), 0.56)
	_links(_lead, 0.16)
	if _planed > 0.0:
		_planed -= DT
		_behind_plane()
	_shed(speed * 7.0, 0.8)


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
	if l > most and state != S.RISE:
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
	if state == S.WHIP:
		_who = who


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
	return 0.18 + 0.04 * u + 0.28 * x * u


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


func _whip() -> void:
	var x := clampf(age / WHIP_S, 0.0, 1.0)
	_gy[0] = _floor_under(hand_at)
	for i in N:
		var u := float(i) / (N - 1)
		var goal := _whip_at(u, x, hand_at)
		var p := _p[i]
		_q[i] = p
		_p[i] = p.lerp(goal, lerpf(0.95, 0.72, u))
		_tear[i] = _whip_tear(u, x)
		if _who != null:                                # round whom it struck, and in rags behind him
			var away := Vector3(_p[i].x - _who.pos.x, 0.0, _p[i].z - _who.pos.z)
			var d := away.length()
			if d < 0.36 and _p[i].y < _who.pos.y + 1.75:
				_p[i] += (away / d if d > 0.01 else -_dir) * (0.36 - d)
				_tear[i] = maxf(_tear[i], 0.40)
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
		v += away.limit_length(1.0) * (1.6 * u) + Vector3(0.0, 0.6 + 0.8 * _rnd[i], 0.0)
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
		_:
			return false
	return state != S.IDLE


func _free() -> void:
	var left := 0
	_planed -= DT
	for i in count:
		if _wet[i] != 0:
			continue
		var p := _p[i]
		var v := (p - _q[i]) * (0.992 / DT)
		v.y -= G * DT
		var n := p + v * DT
		if _who != null:
			var c := _who.pos
			var ax := n.x - c.x
			var az := n.z - c.z
			var d2 := ax * ax + az * az
			if d2 < 0.1225 and n.y > c.y and n.y < c.y + 1.75:
				var out := Vector3(-v.x, 0.0, -v.z).normalized() if d2 < 1e-4 else Vector3(ax, 0.0, az) / sqrt(d2)
				v = _round(i, v, out)
				n = Vector3(c.x, n.y, c.z) + out * 0.36 + v * (DT * 0.5)
		if _planed > 0.0 and _who == null and _plane.distance_to(n) < 0.05:
			v = _round(i, v, _plane.normal)
			n += _plane.normal * (0.06 - _plane.distance_to(n))
		_q[i] = n - v * DT
		_p[i] = n
		if (_turn + i) % 5 == 0 or age < 0.03:
			_gy[i] = _floor_under(n)
		if n.y < _gy[i] + 0.02 or age > LIFE:
			_land(i, v)
			continue
		# a blow drives the water together before it bursts
		if _struck and age < WHOLE:
			_tear[i] = lerpf(_tear[i], 0.16, 0.75)
		else:
			_tear[i] = minf(_tear[i] + DT * ((2.0 if _struck else 1.25) + 0.7 * _rnd[i]), 1.0)
		left += 1
	_links(clampi(count / 2, 0, count - 1), 0.05)
	_scatter()
	_shed(38.0 if left > 0 else 0.0, 0.9)
	if left == 0:
		_go(S.IDLE)


## Speed after a mass has met a face that looks along `out`: a third to a half of it stays, along the face, parted into fingers of FINGER masses that
## hold on to each other: the first of each runs ahead and draws the others out into a tongue.
func _round(i: int, v: Vector3, out: Vector3) -> Vector3:
	var into := -v.dot(out)
	if into <= 0.3:
		return v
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
		if _wet[i] != 0 or _cut[i] == 0 and i < count - 1 or i > 0 and _cut[i - 1] == 0 or age < (WHOLE if _struck else 0.05):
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
		var v := (_p[i] - _q[i]) / DT
		var a := _area(i)
		var r := sqrt(a * 0.32)                        # radius if it were round
		var want: Vector3
		if state == S.RISE:
			var turn := _clock * 0.8 + _s[i] * 1.5
			want = (_fwd * sin(turn) + Vector3.DOWN * cos(turn)) * (r * 3.2)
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
			if _struck and state == S.FREE:
				# a tongue that runs along what it met is spread out across its own way
				var line := _p[mini(i + 1, count - 1)] - _p[maxi(i - 1, 0)]
				var flat := line.cross(_plane.normal)
				if flat.length_squared() > 1e-5:
					want = flat.normalized() * minf(wide * 1.3, 0.55)
		if i == 0 or i == count - 1 or _cut[i - 1] != 0 or _cut[i] != 0:          # a piece runs out, it does not end as a plate
			want = want.limit_length(maxf(r * 2.2, 0.05)) if state == S.FREE and not _struck else want * 0.62
		_c[i] = _c[i].lerp(want, 0.20)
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
	return _m[i] * SWELL / maxf(l, LEAST[state])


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
		_a[i] = _area(i) if _wet[i] == 0 else 0.0
	for i in count:
		# evened out between neighbours, so that the line shows no beads
		var a := _a[i]
		var before := _a[i - 1] if i > 0 and _cut[i - 1] == 0 else a
		var after := _a[i + 1] if i + 1 < count and _cut[i] == 0 else a
		var p := _q[i].lerp(_p[i], alpha)
		var c := _cq[i].lerp(_c[i], alpha)
		_node[i] = Vector4(p.x, p.y, p.z, 0.5 * a + 0.25 * (before + after))
		_chord[i] = Vector4(c.x, c.y, c.z, minf(_tear[i], 0.99) + (2.0 if _cut[i] != 0 else 0.0))
		lo = lo.min(p)
		hi = hi.max(p)
	for m: ShaderMaterial in [_mat, _shade_mat]:
		m.set_shader_parameter("node", _node)
		m.set_shader_parameter("chord", _chord)
		m.set_shader_parameter("arc", _arc)
		m.set_shader_parameter("count", count)
		m.set_shader_parameter("flow", _clock + alpha * DT)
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
