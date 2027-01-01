class_name RideFX
extends VfxEffect
## What carries a rider (Ride in game/core), and what stays of it on the floor. It reads the rider's way and never tells the simulation anything.
##   Earth  the slab itself is the stone of the rules (BodyViews); here the furrow it ploughs, two banks of broken ground and the heap before it
##   Water  a wave under both soles: a bow before him, two crests that peel off, higher on the outer side of the curve; behind it a wet lane
##   Fire   three jets, from the rear sole and both palms, their light, and a line of soot with embers in it
##   Air    one low whirl of dust under his feet, and the dust swept to both sides of his way; the same under a dash (0.26 s)
##
##   begin(element, at, dir, map, ground)   the ride starts (`ground`: VfxFields.Ground, what lies on the floor there)
##   move(at, dir, speed, dt)               every drawn frame, where he is in this picture
##   wear(skeleton)                         Fire: the jets sit on his rear sole and his palms, taken from his pose as it is drawn (after every layer of the rig)
##   limbs(rear, left, right)               the same, told by hand
##   sun(k)                                 whether he rides in the sun
##   over(ground)                           what lies on the floor where he is now
##   end()                                  he is off it: the wave falls and runs out, the jets go out, the whirl opens; the track stays, then goes
##   hurry()                                its place is needed: the track goes at once
##
## Everything lies along one line of places on the floor (shaders/ride_path.gdshaderinc), so nothing is laid in blocks. At most two draws and one lamp
## a rider; drops, dust, grit and embers go to the shared fields.

const SPOTS := 32                    # as in the shader ...
const STEP := 0.42                   # ... m between two places: 13 m of way, more than the longest ride
const IN_S := 0.09                   # s until what carries him stands
const OUT_S := [0.0, 0.50, 0.16, 0.45]     # s in which it is over, by element
const RUN_ON := 0.9                  # m a wave runs on without him
const HURRY := 0.6                   # s
const TURN_AT := 10.5                # m/s2 across at which a curve is as hard as it gets (FighterView leans him by the same number)
## Of the track, by element: half its width and how far before his feet it begins (m), how long a place stays and how long it takes to go (s).
const WIDE: Array[float] = [0.60, 0.62, 0.30, 0.72]
const NOSE: Array[float] = [0.72, 0.10, -0.25, 0.05]
const KEEP: Array[float] = [6.0, 7.0, 10.0, 1.6]
const LEAVE: Array[float] = [4.0, 5.0, 4.0, 2.4]
const LIMBS: Array[StringName] = [&"foot.L", &"foot.R", &"hand.L", &"hand.R"]
const ANKLE := 0.05                  # m the sole lies below the bone of the foot
const SWAP_M := 0.14                 # m one foot has to be behind the other before the jet goes over to it
const SKY := Vector3(0.34, 0.38, 0.44)      # light from everywhere on the dust of the whirl ...
const SKY_NIGHT := Vector3(0.86, 0.95, 1.12)      # ... at night there is hardly any other, and it stands before black stone
const LIGHT := Color(1.0, 0.62, 0.20)       # towards yellow: in blue shade a redder light turns pink

var element := -1
var riding := false
var map: ArenaMap = null
var _now := 0.0
var _off := 0.0                      # s since he got off
var _gone := 0.0
var _hurried := false
var _spot := PackedVector4Array()
var _way := PackedVector4Array()
var _n := 0
var _ridden := 0.0
var _at := Vector3.ZERO
var _dir := Vector3.FORWARD
var _speed := 0.0
var _turn := 0.0
var _ground := VfxFields.Ground.DUST
var _owed := 0.0                     # particles
var _laid := false                   # a place was added: only then the whole line is sent, else just where he is now
var _box := AABB()
var _skel: Skeleton3D = null         # of who is carried by Fire ...
var _bones: Array[int] = [-1, -1, -1, -1]      # ... his feet and hands, left and right
var _rear := -1                      # which foot is behind
var _sole := Vector3.ZERO            # the roots of the jets
var _palm_l := Vector3.ZERO
var _palm_r := Vector3.ZERO
var _spin := 0.0
var _sunlit := 1.0
var _tint := VfxFields.DUST_TINT

var _track: MeshInstance3D           # the one of this ride, of:
var _tracks: Array[MeshInstance3D] = []
var _body: Array[MeshInstance3D] = [null, null, null, null]      # what stands, by element (Earth: nothing)
var _track_mat: ShaderMaterial
var _floors: Array[ShaderMaterial] = []      # furrow, flat
var _mats: Array[ShaderMaterial] = [null, null, null, null]
var _light: VfxLight


func _init() -> void:
	top_level = true
	_spot.resize(SPOTS)
	_way.resize(SPOTS)
	for nm: String in ["ride_furrow", "ride_track"]:
		_track_mat = VfxMaterials.make(nm)
		_track_mat.set_shader_parameter("detail_tex", VfxTextures.tex("rock_detail"))
		_track_mat.set_shader_parameter("tear_tex", VfxTextures.tex("water_tear"))
		_track_mat.render_priority = -19          # over the marks of the fields, under everything that stands
		_floors.append(_track_mat)
		_track = _add("Furrow" if _tracks.is_empty() else "Track", tubes(1, 160, 18), _track_mat)
		_track.layers = VfxLight.FIELD_LAYER       # (as the marks: sun and sky only)
		_tracks.append(_track)
	var wave := VfxMaterials.make_water("ride_wave")
	wave.set_shader_parameter("tear_tex", VfxTextures.tex("water_tear"))
	var jet := VfxMaterials.make("ride_jet")
	jet.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	jet.render_priority = 4
	var whirl := VfxMaterials.make("ride_whirl")
	whirl.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	whirl.render_priority = 4
	VfxMaterials._follow_sun(whirl)
	_mats = [null, wave, jet, whirl]
	_body[Sim.Element.WATER] = _add("Wave", tubes(1, 56, 30), wave)
	_body[Sim.Element.FIRE] = _add("Jets", tubes(3, 22, 14), jet)
	_body[Sim.Element.AIR] = _add("Whirl", tubes(2, 10, 48), whirl)
	_light = VfxLight.new()
	add_child(_light)
	reset()


func _add(nm: String, mesh: Mesh, m: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


static var _meshes := {}

## `count` sheets of `along` x `across` quads in one mesh. UV as laid out, UV2.x: which of them. The shaders give them their shape.
static func tubes(count: int, along: int, across: int) -> ArrayMesh:
	var key := Vector3i(count, along, across)
	if _meshes.has(key):
		return _meshes[key]
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for id in count:
		var base := uv.size()
		for i in along + 1:
			for k in across + 1:
				uv.append(Vector2(float(i) / along, float(k) / across))
				uv2.append(Vector2(id, 0.0))
		for i in along:
			for k in across:
				var v := base + i * (across + 1) + k
				idx.append_array(PackedInt32Array([v, v + 1, v + across + 1, v + 1, v + across + 2, v + across + 1]))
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


func reset() -> void:
	element = -1
	riding = false
	map = null              # the open land is 25 MB: nothing that lies in the pool keeps it
	_now = 0.0
	_off = 0.0
	_gone = 0.0
	_hurried = false
	_n = 0
	_ridden = 0.0
	_owed = 0.0
	_let_go_of_him()
	_light.off()
	for t in _tracks:
		t.visible = false
	for b in _body:
		if b != null:
			b.visible = false
	visible = false
	set_process(false)


func is_playing() -> bool:
	return element >= 0


func begin(el: int, at: Vector3, dir: Vector3, arena: ArenaMap = null, ground: int = VfxFields.Ground.DUST) -> void:
	reset()
	_place(Transform3D.IDENTITY)
	element = el
	riding = true
	map = arena
	_ground = ground as VfxFields.Ground
	_at = _on_floor(at)
	_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	_turn = 0.0
	_speed = 0.0
	_n = 2
	for i in 2:                                  # the place he starts from, and where he is now
		_spot[i] = Vector4(_at.x, _at.y, _at.z, 0.0)
		_way[i] = _way_now()
	var f := fields()
	var seed_ := f.rng.randf()
	_spin = f.rng.randf() * TAU
	_track_mat = _floors[mini(el, 1)]
	_track = _tracks[mini(el, 1)]
	_track.visible = true
	var m := _track_mat
	m.set_shader_parameter("kind", el)
	m.set_shader_parameter("half_wide", WIDE[el])
	m.set_shader_parameter("nose", NOSE[el])
	m.set_shader_parameter("keep", KEEP[el])
	m.set_shader_parameter("leave", LEAVE[el])
	m.set_shader_parameter("live", 1.0)
	m.set_shader_parameter("gone", 0.0)
	m.set_shader_parameter("ground_tint", VfxMaterials._court.ground_tint)
	var t := VfxFields.stone_tint(VfxFields.ROCK_TINT)
	m.set_shader_parameter("rock", Vector3(t.r, t.g, t.b))
	_tint = f.dust_of(_ground)
	m.set_shader_parameter("dust", Vector3(_tint.r, _tint.g, _tint.b))
	m.set_shader_parameter("soaked", 1.0 if _ground == VfxFields.Ground.WET else 0.0)
	m.set_shader_parameter("gloss", 0.0 if ArenaView.current_light == "night" else 1.0)
	if _mats[el] != null:
		_mats[el].set_shader_parameter("seed", seed_)
		_body[el].visible = true
	if el == Sim.Element.WATER:
		WaterBody.light_of_court(_mats[el])
		_mats[el].set_shader_parameter("spill", 0.0)
	elif el == Sim.Element.AIR:
		_mats[el].set_shader_parameter("dust", Vector3(_tint.r, _tint.g, _tint.b))
		_mats[el].set_shader_parameter("sky_color", SKY_NIGHT if ArenaView.current_light == "night" else SKY)
	_sole = _at + Vector3(0.0, 0.08, 0.0)
	_palm_l = _sole
	_palm_r = _sole
	_box = AABB(_at, Vector3.ZERO)
	_laid = true
	visible = true
	set_process(true)
	_start_burst(f)
	_push()


func move(at: Vector3, dir: Vector3, speed: float, dt: float) -> void:
	if not riding:
		return
	var to := Vector3(dir.x, 0.0, dir.z).normalized()
	if dt > 0.0:
		var pull := _dir.signed_angle_to(to, Vector3.UP) / dt * speed / TURN_AT
		_turn = lerpf(_turn, clampf(pull, -1.0, 1.0), 1.0 - exp(-14.0 * dt))
	_dir = to
	_speed = speed
	_advance_to(_on_floor(at))
	if dt > 0.0:
		_shed(dt)
	_push()


## 1: he rides in the sun, 0: in the shade of a wall. Asked for now and then, eased here.
func sun(k: float) -> void:
	_sunlit = lerpf(_sunlit, k, 0.35)
	if element == Sim.Element.WATER or element == Sim.Element.AIR:
		_mats[element].set_shader_parameter("sunlit", _sunlit)


## What lies on the floor there changes on the way: over the pool the whirl is spray, beyond it dust again.
func over(ground: int) -> void:
	_ground = ground as VfxFields.Ground
	if element == Sim.Element.AIR:
		_tint = _tint.lerp(fields().dust_of(_ground), 0.45)
		_mats[element].set_shader_parameter("dust", Vector3(_tint.r, _tint.g, _tint.b))


## The skeleton says when its pose is final. Read any earlier, a hand is where it was a picture ago and a foot where no layer has moved it yet.
func wear(skel: Skeleton3D) -> void:
	_let_go_of_him()
	if element != Sim.Element.FIRE or skel == null:
		return
	_skel = skel
	for i in 4:
		_bones[i] = skel.find_bone(LIMBS[i])
	_rear = -1
	skel.skeleton_updated.connect(_posed)


func _let_go_of_him() -> void:
	if _skel != null and is_instance_valid(_skel) and _skel.skeleton_updated.is_connected(_posed):
		_skel.skeleton_updated.disconnect(_posed)
	_skel = null


func _limb(i: int) -> Vector3:
	return _skel.global_transform * _skel.get_bone_global_pose(_bones[i]).origin


func _posed() -> void:
	if not riding or _bones.has(-1):
		return
	var l := _limb(0)
	var r := _limb(1)
	var ahead := (l - r).dot(_dir)          # the foot behind; both under him, it stays the one it was
	if _rear < 0 or absf(ahead) > SWAP_M:
		_rear = 1 if ahead > 0.0 else 0
	limbs((l if _rear == 0 else r) + Vector3(0.0, -ANKLE, 0.0), _limb(2), _limb(3))


func limbs(rear: Vector3, left: Vector3, right: Vector3) -> void:
	if element != Sim.Element.FIRE or not riding:
		return
	_sole = Vector3(rear.x, maxf(rear.y, _at.y + 0.05), rear.z)
	_palm_l = left
	_palm_r = right
	_push_body()
	var flick := 1.0 + 0.22 * sin(_now * 41.0) + 0.14 * sin(_now * 67.0 + 1.0)
	_light.drive(minf(_now / IN_S, 1.0) * flick, 3.4, LIGHT)
	_light.position = _sole - _dir * 0.35 + Vector3(0.0, 0.34, 0.0)


func end() -> void:
	if not riding:
		return
	riding = false
	_let_go_of_him()
	_off = 0.0
	_end_burst(fields())


func hurry() -> void:
	_hurried = true


func advance(dt: float) -> void:
	if element < 0:
		return
	_now += dt
	_track_mat.set_shader_parameter("now", _now)
	if riding:
		return
	_off += dt
	var out: float = OUT_S[element]
	var k := clampf(_off / maxf(out, 0.001), 0.0, 1.0)
	_track_mat.set_shader_parameter("live", 1.0 - smoothstep(0.0, 0.35, _off))
	if k < 1.0:
		_run_out(k, dt)
	elif _body[element] != null and _body[element].visible:
		_body[element].visible = false
		_light.off()
		if element == Sim.Element.FIRE:            # the smoke comes when the flame is gone: never both at once
			_smoke(fields())
	if _hurried:
		_gone = minf(_gone + dt / HURRY, 1.0)
		_track_mat.set_shader_parameter("gone", _gone)
	if _gone >= 1.0 or _off > KEEP[element] + LEAVE[element]:
		_light.off()
		element = -1
		_finish()


## Off the wave, off the jets: what carried him goes on for a moment without him.
func _run_out(k: float, dt: float) -> void:
	match element:
		Sim.Element.WATER:
			_advance_to(_on_floor(_at + _dir * (RUN_ON / OUT_S[1] * 2.0 * (1.0 - k) * dt)))
			_mats[1].set_shader_parameter("spill", k)
			_push()
		Sim.Element.FIRE:
			var on := _dir * (_speed * dt)                 # they go out at his heels, not where he was
			_sole += on
			_palm_l += on
			_palm_r += on
			_light.drive(1.0 - k, 3.4, LIGHT)
			_push_body(k)
		Sim.Element.AIR:
			_at += _dir * (2.4 * (1.0 - k) * dt)
			_push_body(k)


func _way_now() -> Vector4:
	return Vector4(_dir.x, _dir.z, _turn, 0.0 if map != null and map.in_pool(_at.x, _at.z) else 1.0)


func _on_floor(p: Vector3) -> Vector3:
	if map == null:
		return p
	return Vector3(p.x, map.pool_level if map.in_pool(p.x, p.z) else map.ground_height(p.x, p.z, p.y + 0.2), p.z)


## The last place goes with him; every STEP m it stays where it is and the next one goes on.
func _advance_to(p: Vector3) -> void:
	_ridden += Vector2(p.x - _at.x, p.z - _at.z).length()
	_at = p
	var last := _n - 1
	var before := Vector3(_spot[last - 1].x, _spot[last - 1].y, _spot[last - 1].z)
	var gap := before.distance_to(p)
	while gap >= STEP:
		var on := before.lerp(p, STEP / gap)
		_spot[last] = Vector4(on.x, on.y, on.z, _now)
		_way[last] = _way_now()
		if _n == SPOTS:
			for i in SPOTS - 1:
				_spot[i] = _spot[i + 1]
				_way[i] = _way[i + 1]
		else:
			_n += 1
		_laid = true
		last = _n - 1
		before = on
		gap = before.distance_to(p)
	_spot[last] = Vector4(p.x, p.y, p.z, _now)
	_way[last] = _way_now()


func _push() -> void:
	var last := _n - 1
	var reach := Vector3(_spot[last].x, _spot[last].y, _spot[last].z).distance_to(Vector3(_spot[last - 1].x, _spot[last - 1].y, _spot[last - 1].z))
	if _laid:
		_box = AABB(_at, Vector3.ZERO)
		for i in _n:
			_box = _box.expand(Vector3(_spot[i].x, _spot[i].y, _spot[i].z))
	_line(_track_mat, reach)
	if element == Sim.Element.WATER:
		_line(_mats[1], reach)
	_laid = false
	_track.custom_aabb = _box.expand(_at).grow(1.6)
	_push_body()


## The line of places is sent when one was laid, every STEP m; the last one, that goes with him, on its own.
func _line(m: ShaderMaterial, reach: float) -> void:
	if _laid:
		m.set_shader_parameter("spot", _spot)
		m.set_shader_parameter("way", _way)
		m.set_shader_parameter("spots", _n)
	m.set_shader_parameter("tip", _spot[_n - 1])
	m.set_shader_parameter("tip_way", _way[_n - 1])
	m.set_shader_parameter("reach", reach)
	m.set_shader_parameter("ridden", _ridden)
	m.set_shader_parameter("now", _now)


## `k`: how far it is over (Fire, Air).
func _push_body(k: float = 0.0) -> void:
	var m := _mats[element]
	if m == null:
		return
	var on := minf(_now / IN_S, 1.0)
	match element:
		Sim.Element.WATER:
			m.set_shader_parameter("swell", 0.25 + 0.75 * on)
			m.set_shader_parameter("flow", _now)
		Sim.Element.FIRE:
			m.set_shader_parameter("sole", _sole)
			m.set_shader_parameter("palm_l", _palm_l)
			m.set_shader_parameter("palm_r", _palm_r)
			m.set_shader_parameter("dir", _dir)
			m.set_shader_parameter("turn", _turn)
			m.set_shader_parameter("grown", 0.6 + 0.4 * on)
			m.set_shader_parameter("burn", on * (1.0 - k))
			m.set_shader_parameter("run", _now * 9.0)
			m.set_shader_parameter("floor_y", _at.y)
		Sim.Element.AIR:
			m.set_shader_parameter("at", _at + _dir * 0.10)
			m.set_shader_parameter("lean", -_dir * 0.22)
			m.set_shader_parameter("radius", 0.98 * (0.5 + 0.5 * on) * (1.0 + 1.1 * k))
			m.set_shader_parameter("high", 0.60 * (0.4 + 0.6 * on) * (1.0 - 0.45 * k))
			m.set_shader_parameter("turned", _spin + _now * 15.0)
			m.set_shader_parameter("dense", on * (1.0 - k))
	_body[element].custom_aabb = AABB(_at - Vector3(3.6, 0.6, 3.6), Vector3(7.2, 2.4, 7.2))


## Everything it can show at once, for one picture while loading.
func warm(at: Vector3) -> void:
	begin(Sim.Element.WATER, at, Vector3.FORWARD)
	for el in [Sim.Element.FIRE, Sim.Element.AIR]:
		element = el
		_push_body()
		_body[el].visible = true
	element = Sim.Element.WATER
	for t in _tracks:
		t.visible = true
		t.custom_aabb = AABB(at - Vector3.ONE, Vector3.ONE * 2.0)


# ---------------------------------------------------------------- what flies off it

func _start_burst(f: VfxFields) -> void:
	match element:
		Sim.Element.EARTH:
			f.chip_burst(VfxFields.CLOD, _at + _dir * 0.4, (Vector3.UP + _dir * 0.5).normalized(), 9.0, 2.4, 0.045, VfxFields.ROCK_TINT * 1.2, _at.y, 0.9)
			f.dust_burst(_at + _dir * 0.3, Vector3.UP, 0.45, f.dust_of(_ground))
		Sim.Element.WATER:
			f.droplet_burst(_at + _dir * 0.5 + Vector3(0.0, 0.15, 0.0), (Vector3.UP + _dir).normalized(), 12.0, 2.6, _at.y, 0.8, 0.022)
		Sim.Element.FIRE:
			f.ember_burst(_at - _dir * 0.4 + Vector3(0.0, 0.1, 0.0), (Vector3.UP * 0.5 - _dir).normalized(), 9.0, 3.4, _at.y)
		Sim.Element.AIR:                             # in the first picture, before the whirl stands: what lies round his feet goes up and his way with him
			var side := _dir.cross(Vector3.UP)
			var n := f.amount(16.0)
			for i in n:
				var ang := TAU * float(i) / n + 0.4 * f.rng.randf()
				var out := side * cos(ang) + _dir * sin(ang)
				var on := f.rng.randf()
				var vel := _dir * (3.0 + 11.0 * on) + out.cross(Vector3.UP) * 1.6 + Vector3(0.0, 0.7 + 1.5 * on, 0.0)
				f.puff(VfxFields.DUST, _at + out * (0.26 + 0.22 * on) + Vector3(0.0, 0.06 + 0.16 * on, 0.0), vel, 0.10, 0.30 + 0.14 * f.rng.randf(),
					0.42 + 0.30 * f.rng.randf(), f.dust_of(_ground), 0.50 if _ground != VfxFields.Ground.WET else 0.28, 3.4, 0.05, _at.y, 0.0, 0.0, 0.7)
			for i in f.amount(3.0):
				if _ground != VfxFields.Ground.WATER:
					var vel := _dir * f.rng.randf_range(9.0, 13.0) + Vector3(0.6 * f.rng.randfn(), f.rng.randf_range(1.6, 2.8), 0.6 * f.rng.randfn())
					f.chip(VfxFields.LEAF, _at + side * (0.45 * f.rng.randfn()) + Vector3(0.0, 0.12, 0.0), vel, 0.055 + 0.025 * f.rng.randf(), 1.8,
						f.leaf_tint(), _at.y, 9.0, 0.0, 4.0)


func _end_burst(f: VfxFields) -> void:
	match element:
		Sim.Element.EARTH:
			f.chip_burst(VfxFields.CLOD, _at + _dir * 0.6, (Vector3.UP + _dir).normalized(), 7.0, 2.2, 0.04, VfxFields.ROCK_TINT * 1.2, _at.y, 0.8)
			f.dust_burst(_at + _dir * 0.5, Vector3.UP, 0.40, f.dust_of(_ground))
		Sim.Element.WATER:
			f.droplet_burst(_at + _dir * 0.7 + Vector3(0.0, 0.2, 0.0), (Vector3.UP * 0.7 + _dir).normalized(), 22.0, 3.6, _at.y, 0.9, 0.024)
		Sim.Element.FIRE:
			f.ember_burst(_at - _dir * 0.5 + Vector3(0.0, 0.1, 0.0), (Vector3.UP - _dir * 0.4).normalized(), 8.0, 2.0, _at.y)
		Sim.Element.AIR:
			for i in f.amount(8.0):
				var out := f.in_disc(Vector3.UP)
				f.puff(VfxFields.DUST, _at + out * 0.45, out.cross(Vector3.UP) * -1.6 + out * 1.2 + _dir * 1.4, 0.12, 0.40, 1.1 + 0.6 * f.rng.randf(), f.dust_of(_ground), 0.34, 2.6, 0.06, _at.y, 0.5)


func _smoke(f: VfxFields) -> void:
	for i in f.amount(3.0):
		f.puff(VfxFields.SMOKE, _at + _dir * (_speed * OUT_S[2] - 0.3 - 0.4 * i) + Vector3(0.0, 0.1, 0.0), _dir * 0.8 + Vector3(0.0, 0.7, 0.0), 0.10, 0.34, 0.9, Color(0.10, 0.09, 0.085), 0.30, 1.6, 0.6, _at.y, 0.4, 0.05 * i)


## Drops off the crests, grit and dust off the slab, embers, dust and leaves in the wake: as much for every metre, whatever the frame rate.
func _shed(dt: float) -> void:
	var f := fields()
	_owed += _speed * dt * VfxFields.DENSITY[VfxMaterials.quality]
	var side := _dir.cross(Vector3.UP)
	var go := _dir * _speed
	while _owed > 0.0:
		_owed -= 0.115 if element != Sim.Element.AIR else 0.075
		var s := 1.0 if f.rng.randf() < 0.5 + 0.42 * _turn else -1.0        # more on the outer side of the curve
		var r := f.rng.randf()
		match element:
			Sim.Element.EARTH:
				var at := _at + _dir * f.rng.randf_range(-0.1, 0.6) + side * (s * f.rng.randf_range(0.22, 0.42)) + Vector3(0.0, 0.10, 0.0)
				if r < 0.55:
					f.chip(VfxFields.CLOD if r < 0.3 else VfxFields.STONE, at, side * (s * f.rng.randf_range(0.8, 2.4)) + go * 0.35 + Vector3(0.0, f.rng.randf_range(1.0, 2.6), 0.0), 0.018 + 0.040 * f.rng.randf() * f.rng.randf(), 1.0,
						VfxFields.ROCK_TINT * f.rng.randf_range(0.8, 1.3), _at.y)
				if r > 0.5:
					f.puff(VfxFields.DUST, at - _dir * 0.5, side * (s * f.rng.randf_range(0.5, 1.1)) + go * 0.12 + Vector3(0.0, 0.25, 0.0), 0.14, 0.42 + 0.20 * f.rng.randf(), 0.8 + 0.5 * f.rng.randf(), f.dust_of(_ground),
						0.26 if _ground != VfxFields.Ground.WET else 0.12, 2.6, 0.08, _at.y, f.rng.randf_range(-0.6, 0.6))
			Sim.Element.WATER:
				for i in 2:
					var out := 0.46 + 0.20 * f.rng.randf()
					var at := _at + _dir * f.rng.randf_range(-0.9, 0.45) + side * (s * out) + Vector3(0.0, 0.20 + 0.16 * absf(_turn), 0.0)
					f.drop(VfxFields.WATER, at, side * (s * f.rng.randf_range(0.7, 2.2)) + go * f.rng.randf_range(0.35, 0.75) + Vector3(0.0, f.rng.randf_range(0.9, 2.5), 0.0), 0.007 + 0.021 * pow(f.rng.randf(), 2.5), 0.9,
						Color(0.86, 0.94, 0.98), 0.95, _at.y)
			Sim.Element.FIRE:
				if r < 0.5:
					f.spark(VfxFields.EMBER, _at - _dir * f.rng.randf_range(0.5, 1.3) + side * (0.12 * f.rng.randfn()) + Vector3(0.0, 0.08, 0.0), -go * 0.12 + Vector3(0.6 * f.rng.randfn(), 0.5 + 1.4 * f.rng.randf(), 0.6 * f.rng.randfn()),
						0.010 + 0.012 * f.rng.randf(), 0.5 + 0.6 * f.rng.randf(), VfxFields.EMBER_TINT, 2.4, 1.6, 0.8, _at.y, 0.25)
			Sim.Element.AIR:
				if r < 0.85:
					var out := side * s
					f.puff(VfxFields.DUST, _at - _dir * f.rng.randf_range(0.3, 0.9) + out * f.rng.randf_range(0.25, 0.5) + Vector3(0.0, 0.04, 0.0), out * f.rng.randf_range(0.5, 1.2) + go * 0.30 + Vector3(0.0, 0.10, 0.0), 0.07, 0.20 + 0.16 * f.rng.randf(),
						1.0 + 0.7 * f.rng.randf(), f.dust_of(_ground), 0.20 if _ground != VfxFields.Ground.WET else 0.10, 2.4, 0.03, _at.y, f.rng.randf_range(-1.5, 1.5), 0.0, 0.10)
				elif r < 0.93 and _ground != VfxFields.Ground.WATER:
					f.chip(VfxFields.LEAF, _at - _dir * 0.6 + side * (s * 0.4) + Vector3(0.0, 0.12, 0.0), go * 0.55 + Vector3(0.4 * f.rng.randfn(), 1.2, 0.4 * f.rng.randfn()), 0.05 + 0.03 * f.rng.randf(), 2.2, f.leaf_tint(), _at.y)
