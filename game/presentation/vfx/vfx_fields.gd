class_name VfxFields
extends Node3D
## Shared GPU particle fields: every chip, droplet, ember, puff, flame, ground mark and contact flash of
## the game lives in one of seven MultiMeshes, i.e. at most seven draw calls however busy a fight gets.
##
## A particle is written ONCE (one instance transform + colour + custom) and its whole life is evaluated in
## the vertex shader from the `now` uniform (see shaders/vfx_field.gdshaderinc), so running particles
## cost no CPU and spawning allocates nothing. Fields are strictly capped (CAPS x quality scale); in a full one
## whoever has the least of his life left gives way (_place), and long before that bursts get thinner (thin) and
## what has lain longest is taken back early (_call_home). A field with nothing alive is hidden and costs nothing.
##
## Owned by VfxPool (`pool.fields`). Time runs in _process, so a paused tree freezes every particle;
## set manual_time and call advance(dt) to drive it from tests.

enum { PUFF, SPARK, DROP, CHIP, MARK, FLAME, FLASH }
const FIELD_COUNT: int = 7
const NAMES: Array[String] = ["Puffs", "Sparks", "Drops", "Chips", "Marks", "Flames", "Flashes"]
const SHADERS: Array[String] = ["field_puff", "field_spark", "field_drop", "field_chip", "field_mark", "field_flame", "field_flash"]
## Hard caps at quality 2; CAP_SCALE for quality 0 / 1 / 2. Flashes (combat readability) never shrink.
const CAPS: Array[int] = [200, 320, 260, 320, 44, 150, 16]
const CAP_SCALE: Array[float] = [0.45, 0.72, 1.0]
const SEEN: float = 0.75                # of its life a particle is worth keeping: afterwards it has almost faded
const CROWD: float = 0.40               # with less than this of a field free, bursts into it get thinner
const FULL: float = 0.20                # ... and with less than this the floor takes back what has lain longest: ...
const HOME_S: float = 1.0               # ... chips and marks go within so many seconds (a chip's way into the floor, field_chip)
## Fraction of the asked-for burst size actually emitted at each quality tier.
const DENSITY: Array[float] = [0.5, 0.75, 1.0]
const PRIORITY: Array[int] = [5, 6, 3, 0, -20, 3, 8]     # licks behind the jet body (4), smoke over both

# puff kinds
const DUST: float = 0.0
const DUST_OVER: float = 0.25           # dust over a hole in the paving: puff() chooses it
const STEAM: float = 1.0
const SMOKE: float = 2.0
const WHIRL: float = 3.0                # dust that turns in a whirl() ...
const CORE: float = 3.5                 # ... and its core, which stays as dense as it is
# spark kinds
const EMBER: float = 0.0
const HARD_SPARK: float = 1.0
const MOTE: float = 2.0
# drop kinds
const WATER: float = 0.0
const STRING: float = 0.25            # water drawn out long, as it leaves a sleeve
const MOLTEN: float = 1.0
# chip kinds
const STONE: float = 0.0
const CLOD: float = 1.0
const ICE: float = 2.0
const HOT: float = 3.0
const LEAF: float = 4.0
const WHIRL_LEAF: float = 5.0
const WHIRL_GRIT: float = 6.0

## Atlas tile pairs of tex/marks.png (a random one of the two is used).
const TILE: Dictionary = {"crack": 0, "crater": 2, "scorch": 4, "wet": 6, "frost": 8, "dust": 10, "web": 12, "splat": 14}

const CRATER: float = 0.517             # m, radius FxDirector asks for when a stone of a shot's 20 kg leaves the floor

const DUST_TINT := Color(0.47, 0.40, 0.31)
const ROCK_TINT := Color(0.27, 0.235, 0.195)
const SPRAY_TINT := Color(0.62, 0.72, 0.77)
const EMBER_TINT := Color(1.0, 0.52, 0.13)

## What a gust takes up (ground_at).
enum Ground { DUST, ASH, WET, WATER }
const WHIRL_PUFFS: float = 74.0         # of a cyclone at quality 2 ...
const CORE_SHARE: float = 0.29          # ... of them in the core, one above the other
const LIFT_PUFFS: float = 46.0          # of an updraft
const SHADE_PLACES: int = 12            # places on the floor that place_light() tries, ...
const WALLS_THROW: float = 0.30         # light from the court's sunlit walls, beside that of its floor
const SHADE_EVERY: int = 6              # ... one every so many frames
const WHIRL_CHIPS: float = 34.0         # leaves and grit of a cyclone

var manual_time: bool = false
var now: float = 0.0
var rng := RandomNumberGenerator.new()
var spots: StoneSpots = null            # contact shadows of the loose stones
var breaks: GroundBreak = null          # the paving torn open

var focus := Vector3.INF                # see set_focus

var _mm: Array[MultiMesh] = []
var _mi: Array[MultiMeshInstance3D] = []
var _mat: Array[ShaderMaterial] = []
var _used: PackedInt32Array = PackedInt32Array()
var _ends: Array[PackedFloat32Array] = []       # by field and place: when the one there is over, ...
var _lives: Array[PackedFloat32Array] = []      # ... and how long it lasts
var _line: Array[PackedInt32Array] = []         # of a full field: its places, those that can best be spared first, and ...
var _line_at: PackedInt32Array = PackedInt32Array()      # ... who is next
var _lined_up: PackedFloat32Array = PackedFloat32Array() # when that was asked last
var _alive: PackedInt32Array = PackedInt32Array()       # how many of a field are not over yet, ...
var _counted: PackedFloat32Array = PackedFloat32Array()  # ... when they were counted
var _homed: PackedFloat32Array = PackedFloat32Array()    # when the oldest of a field were called home last
var _chips: PackedColorArray = PackedColorArray()        # the chips and the marks as they were born (birth, life, kind, seed), ...
var _marks: PackedColorArray = PackedColorArray()
var _marks_at: Array[Transform3D] = []                   # ... and where the marks lie: they can be asked to go before their time
var robbed: PackedInt32Array = PackedInt32Array()        # by field: how many had to go while they were to be seen, of ...
var asked: PackedInt32Array = PackedInt32Array()         # ... so many that were born (checked by the tests)
var _dead_at: PackedFloat32Array = PackedFloat32Array()
## The court's shape (BodyViews): fragments lie only where there is a floor. null: everywhere.
var map: ArenaMap = null:
	set(m):
		map = m
		breaks.map = m
var _crack := -1                        # the last crack laid, its place and time: taken up again when the floor opens there
var _crack_at := Vector3.INF
var _crack_now := -1.0
var _sun: DirectionalLight3D = null
var _sun_dir := Vector3(0.62, 0.62, 0.48)
var _sun_checked: float = -1.0
var _sun_depth: float = 1.0             # how much of the sun a shadow of the court takes away
var _burst_shade: float = -1.0           # shade_at() of the burst whose puffs are being made, < 0: none
var _sky_fill := Vector3(0.10, 0.12, 0.16)      # what the sky and what the sunlit floor throw into a shadow, before the stone's own colour (see place_light)
var _floor_fill := Vector3(0.40, 0.27, 0.15)


func _init() -> void:
	name = "Fields"
	top_level = true
	rng.seed = 60221
	for a: PackedInt32Array in [robbed, asked, _line_at, _alive]:
		a.resize(FIELD_COUNT)
	for a: PackedFloat32Array in [_lined_up, _counted, _homed]:
		a.resize(FIELD_COUNT)
		a.fill(-1.0)              # (never)
	_used.resize(FIELD_COUNT)
	_dead_at.resize(FIELD_COUNT)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	for i in FIELD_COUNT:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = VfxMesh.shape("chip_0") if i == CHIP else quad
		var share: float = CAP_SCALE[VfxMaterials.quality]
		if i == MARK:
			share = lerpf(share, 1.0, 0.4)         # they lie flat and last long
		mm.instance_count = maxi(int(CAPS[i] * share), 1) if i != FLASH else CAPS[i]
		mm.visible_instance_count = 0
		var none := PackedFloat32Array()
		none.resize(mm.instance_count)
		_ends.append(none)
		_lives.append(none.duplicate())
		var line := PackedInt32Array()
		line.resize(mm.instance_count)
		_line.append(line)
		mm.custom_aabb = AABB(Vector3(-40, -12, -40), Vector3(80, 40, 80))
		var m: ShaderMaterial = VfxMaterials.make(SHADERS[i])
		m.render_priority = PRIORITY[i]
		var mi := MultiMeshInstance3D.new()
		mi.name = NAMES[i]
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i == CHIP and VfxMaterials.quality >= 1 \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i == CHIP or i == MARK:
			mi.layers = VfxLight.FIELD_LAYER       # sun and sky only: their bounds touch every omni in the arena
		mi.visible = false
		add_child(mi)
		_mm.append(mm)
		_mi.append(mi)
		_mat.append(m)
	_chips.resize(cap(CHIP))
	_marks.resize(cap(MARK))
	_marks_at.resize(cap(MARK))
	_mat[PUFF].set_shader_parameter("puff_tex", VfxTextures.tex("puff"))
	_mat[CHIP].set_shader_parameter("detail_tex", VfxTextures.tex("rock_detail"))
	_mat[MARK].set_shader_parameter("mark_tex", VfxTextures.tex("marks"))
	_mat[FLAME].set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	VfxMaterials._follow_court(_mat[MARK])
	spots = StoneSpots.new()
	add_child(spots)
	breaks = GroundBreak.new()
	add_child(breaks)
	_push_light()


func _process(delta: float) -> void:
	if not manual_time:
		advance(delta)


func advance(dt: float) -> void:
	now += dt
	breaks.advance(dt)
	var any: bool = false
	for i in FIELD_COUNT:
		if _used[i] == 0:
			continue
		if now >= _dead_at[i]:
			_used[i] = 0
			_mm[i].visible_instance_count = 0
			_mi[i].visible = false
			continue
		any = true
		_mat[i].set_shader_parameter("now", now)
	if not any and now > 60.0:
		now = 0.0                      # keep the clock small so vertex-shader ages stay precise
		_sun_checked = -1.0
	if is_inside_tree():
		if now - _sun_checked > 2.0 or _sun_checked < 0.0:
			_sun_checked = now
			_find_light()
		var cam: Camera3D = get_viewport().get_camera_3d()
		VfxLight.arbitrate(cam.global_position if cam else Vector3.ZERO, dt)


## Hide everything at once (scenario reload).
func clear() -> void:
	breaks.clear()
	_crack = -1
	for i in FIELD_COUNT:
		_used[i] = 0
		_dead_at[i] = 0.0
		_mm[i].visible_instance_count = 0
		_mi[i].visible = false
	_sun_checked = -1.0


## How much of a field is still to be had, 1 .. 0. Counted ten times a second.
func room(field: int) -> float:
	if absf(now - _counted[field]) > 0.1:
		_counted[field] = now
		_alive[field] = living(field)
	return maxf(1.0 - float(_alive[field]) / float(cap(field)), 0.0)


## The share of a burst that is made: all of it while there is room, about a third in a field that is full.
func thin(field: int) -> float:
	return clampf(room(field) / CROWD, 0.35, 1.0)


## The floor takes back what has lain on it longest, before its time: chips sink, marks fade, and a second later there is room. Nothing is seen to vanish.
func _call_home(field: int) -> void:
	if absf(now - _homed[field]) < 0.25:
		return
	_homed[field] = now
	var born: PackedColorArray = _chips if field == CHIP else _marks
	var old: PackedInt32Array = PackedInt32Array()
	for i in _used[field]:
		var age: float = now - born[i].r
		var left: float = born[i].g - age
		if field == CHIP and age > 3.0 and left > HOME_S * 1.2 and born[i].b < LEAF or field == MARK and age > 2.5 and left > _marks_at[i].basis.z.z:
			old.append(int(age * 10.0) * 1024 + i)
	old.sort()
	for k in mini(old.size(), maxi(cap(field) >> 3, 1)):
		var i: int = old[old.size() - 1 - k] & 1023
		var c: Color = born[i]
		c.g = now - c.r + HOME_S
		born[i] = c
		_ends[field][i] = now + HOME_S
		if field == MARK:
			_marks_at[i].basis.z.z = HOME_S            # it fades over the last so many seconds
			_mm[MARK].set_instance_transform(i, _marks_at[i])
		_mm[field].set_instance_custom_data(i, c)


## How many of a field are not over yet.
func living(field: int) -> int:
	var n: int = 0
	for i in _used[field]:
		if _ends[field][i] > now:
			n += 1
	return n


func alive_count(field: int) -> int:
	return _used[field]


func cap(field: int) -> int:
	return _mm[field].instance_count


## Direction toward the sun and its colour, read from the scene's DirectionalLight3D: puffs, droplets and
## the water shader are lit to match whatever the environment uses.
func sun_direction() -> Vector3:
	return _sun_dir


func _find_light() -> void:
	if _sun == null or not is_instance_valid(_sun) or not _sun.is_inside_tree():
		_sun = null
		var found: Array[Node] = get_tree().root.find_children("*", "DirectionalLight3D", true, false)
		for n in found:
			if (n as DirectionalLight3D).visible:
				_sun = n
				break
	var env: Environment = get_world_3d().environment
	if env != null:
		VfxMaterials.set_exposure(env.tonemap_exposure)
		var sky: Color = env.ambient_light_color.srgb_to_linear()
		_sky_fill = Vector3(sky.r, sky.g, sky.b).lerp(Vector3.ONE * sky.get_luminance(), 0.5) * env.ambient_light_energy      # (all of its blue beside the warm floor makes mauve)
	VfxLight.scene_scale = clampf(pow(0.92 / maxf(env.tonemap_exposure, 0.1), 1.3), 0.4, 1.2) if env != null else 1.0
	_push_light()


func _push_light() -> void:
	var col := Vector3(1.6, 1.38, 1.12)
	if _sun != null:
		_sun_dir = _sun.global_transform.basis.z.normalized()
		var c: Color = _sun.light_color.srgb_to_linear()
		col = Vector3(c.r, c.g, c.b) * _sun.light_energy
		_sun_depth = _sun.shadow_opacity
	_floor_fill = col * maxf(_sun_dir.y, 0.0) * NearLight.FLOOR_TONE
	for i in [PUFF, DROP]:
		_mat[i].set_shader_parameter("sun_dir", _sun_dir)
		_mat[i].set_shader_parameter("sun_color", col)
	VfxMaterials.set_sun(_sun_dir, col)


## 1 where the sun reaches, 0 in the shade of the court: one ray.
func in_sun(p: Vector3) -> float:
	return 1.0 if map == null or map.segment_hit(p, p + _sun_dir * NearLight.SUN_RAY) < 0.0 else 0.0


## The light in the shadows of a stone or a wall at `at`: sky from above, and what the floor round it throws back where the sun lies on it.
## One ray to one place on that floor each time it is asked (every SHADE_EVERY frames is enough), all of them the first time.
func place_light(m: ShaderMaterial, at: Vector3, s: Shade) -> void:
	for i in (SHADE_PLACES if s.asked == 0 else 1):
		var a: float = s.asked * 2.4                   # the golden angle, near and further away in turn
		var out := Vector3(cos(a), 0.0, sin(a))
		var sun: float = in_sun(Vector3(at.x, at.y + 0.08, at.z) + out * (0.8 + 0.7 * (s.asked % 3)))
		var k: float = 1.0 / minf(s.asked + 1.0, SHADE_PLACES)
		s.share = lerpf(s.share, sun, k)
		s.from = s.from.lerp(out * sun, k)
		s.asked += 1
	if absf(s.share - s.told.w) + (s.from - Vector3(s.told.x, 0.0, s.told.z)).length() > 0.04 or _floor_fill != s.fill:
		s.told = Vector4(s.from.x, 0.0, s.from.z, s.share)
		# the walls of the court that face the sun throw it back, too
		var walls := Vector2(_sun_dir.x, _sun_dir.z).normalized() * WALLS_THROW
		s.fill = _floor_fill
		m.set_shader_parameter("shade_sky", _sky_fill)
		m.set_shader_parameter("shade_floor", _floor_fill)
		m.set_shader_parameter("shade_from", s.told - Vector4(walls.x, 0.0, walls.y, 0.0))


## What place_light() knows about one place.
class Shade extends RefCounted:
	var asked := 0
	var share := 0.0                       # of the floor near by that lies in the sun
	var from := Vector3.ZERO               # where that floor is; short where it lies all round
	var told := Vector4(0.0, 0.0, 0.0, -1.0)
	var fill := Vector3.ZERO


## The fighter the player is watching. Dust, steam and smoke between the camera and this point turn thin, so the locked
## opponent stays readable through any burst. INF = nobody.
func set_focus(p: Vector3) -> void:
	focus = p
	_mat[PUFF].set_shader_parameter("focus", Vector4(p.x, p.y, p.z, 1.0) if p != Vector3.INF else Vector4.ZERO)


# ---------------------------------------------------------------- raw spawning

## The place for the next one: behind the last as long as there is room. In a full field everybody is asked, ten times a second, how much of his life is left,
## and the one with the least goes first. (By age, a cloud that hangs in the air for three seconds went for a crumb that lives for half a one: gone at once.)
func _place(f: int) -> int:
	if _used[f] < _mm[f].instance_count:
		return _used[f]
	if absf(now - _lined_up[f]) > 0.1 or _line_at[f] >= _line[f].size():
		_lined_up[f] = now
		_line_at[f] = 0
		var ends: PackedFloat32Array = _ends[f]
		var lives: PackedFloat32Array = _lives[f]
		var line: PackedInt32Array = _line[f]
		for i in line.size():
			line[i] = int(clampf((ends[i] - now) / lives[i], 0.0, 1.0) * 1000.0) * 1024 + i
		line.sort()
		_line[f] = line
	_line_at[f] += 1
	return _line[f][_line_at[f] - 1] & 1023


func _put(f: int, xf: Transform3D, col: Color, birth: float, life: float, kind: float) -> int:
	var i: int = _place(f)
	var mm: MultiMesh = _mm[f]
	asked[f] += 1
	if i < _used[f] and _ends[f][i] - now > _lives[f][i] * (1.0 - SEEN):
		robbed[f] += 1
	_ends[f][i] = birth + life
	_lives[f][i] = maxf(life, 0.001)
	_alive[f] += 1
	var born := Color(birth, life, kind, rng.randf())
	if f == CHIP:
		_chips[i] = born
	elif f == MARK:
		_marks[i] = born
		_marks_at[i] = xf
	mm.set_instance_transform(i, xf)
	mm.set_instance_color(i, col)
	mm.set_instance_custom_data(i, born)
	if i >= _used[f]:
		_used[f] = i + 1
		mm.visible_instance_count = i + 1
		_mi[f].visible = true
		_mat[f].set_shader_parameter("now", now)
	_dead_at[f] = maxf(_dead_at[f], birth + life + 0.02)
	return i


## Tint and opacity of a puff with two more numbers packed into the alpha: its stretch and how much of the sun is missing where it is born (0..1).
func _puff_color(tint: Color, alpha: float, stretch: float, shade: float) -> Color:
	return Color(tint.r, tint.g, tint.b, clampf(alpha, 0.0, 0.99) + floorf(clampf(stretch, 0.0, 1.0) * 50.0) + 64.0 * roundf(clampf(shade, 0.0, 1.0) * 7.0))


## How much of the sun is missing at `p`: one ray. Bursts ask once for all their puffs.
func shade_at(p: Vector3) -> float:
	return (1.0 - in_sun(p)) * _sun_depth


## Soft puff. lift > 0 rises. `delay` staggers births inside a burst. `stretch` smears it along its flight (per m/s).
## Dust asks for the light of its place (a burst once for all of it: _burst_shade), steam and smoke are lit as in the sun.
func puff(kind: float, pos: Vector3, vel: Vector3, size0: float, size1: float, life: float, tint: Color, alpha: float,
		drag: float = 2.0, lift: float = 0.25, floor_y: float = -1000.0, spin: float = 0.0, delay: float = 0.0, stretch: float = 0.0) -> void:
	var shade: float = 0.0
	if kind == DUST:
		shade = _burst_shade if _burst_shade >= 0.0 else shade_at(pos + Vector3.UP * 0.3)
	if kind == DUST and absf(floor_y) < 0.03 and breaks.loose_at(pos):
		kind = DUST_OVER                 # slabs stand up there, they would cut it in straight lines
	_put(PUFF, Transform3D(vel, Vector3(size0, size1, drag), Vector3(-lift, floor_y, spin), pos),
		_puff_color(tint, alpha, stretch, shade), now + delay, life, kind)


func spark(kind: float, pos: Vector3, vel: Vector3, size: float, life: float, tint: Color, bright: float,
		drag: float = 1.2, gravity: float = 5.0, floor_y: float = -1000.0, flutter: float = 0.05, delay: float = 0.0) -> void:
	_put(SPARK, Transform3D(vel, Vector3(size, size * 0.35, drag), Vector3(gravity, floor_y, flutter), pos),
		Color(tint.r, tint.g, tint.b, bright), now + delay, life, kind)


func drop(kind: float, pos: Vector3, vel: Vector3, size: float, life: float, tint: Color, alpha: float = 0.9,
		floor_y: float = -1000.0, delay: float = 0.0, gravity: float = 11.0) -> void:
	var place: int = _put(DROP, Transform3D(vel, Vector3(size, size * 0.6, 0.25), Vector3(gravity, floor_y, 0.0), pos),
		Color(tint.r, tint.g, tint.b, alpha), now + delay, life, kind)
	# it is over as soon as it is through the floor, mostly long before its time
	var down: float = (vel.y + sqrt(maxf(vel.y * vel.y + 2.0 * gravity * (pos.y - floor_y), 0.0))) / gravity
	_ends[DROP][place] = now + delay + minf(life, down * 1.1 + 0.03)


## `life`: seconds in the air and until it lies; what is stone or earth stays lying longer by itself (_stay), then sinks. Its tint is a
## brightness only, measured by ROCK_TINT: the colour is that of the loose stone of this court.
func chip(kind: float, pos: Vector3, vel: Vector3, size: float, life: float, tint: Color, floor_y: float,
		spin: float = 14.0, delay: float = 0.0, gravity: float = 13.0) -> void:
	_chip(kind, pos, vel, size, life, tint, floor_y, spin, delay, gravity, -1.0, false)


func _chip(kind: float, pos: Vector3, vel: Vector3, size: float, life: float, tint: Color, floor_y: float, spin: float, delay: float, gravity: float,
		stay: float, own_tint: bool) -> void:
	if kind == STONE or kind == CLOD or kind == HOT:
		var end: Vector2 = _landing(pos, vel, gravity, floor_y)
		if absf(floor_y) < 0.03 and breaks.is_open(end):
			floor_y -= 0.4                       # down the hole
			life = minf(life, 1.5)
		elif not _lies(end, floor_y):
			life = minf(life, 1.2)               # over the edge of a ledge or into the pool: nothing may lie on air
		else:
			life += _stay(size) if stay < 0.0 else stay
		if not own_tint:
			tint = stone_tint(tint)
	if room(CHIP) < FULL:
		_call_home(CHIP)
	_put(CHIP, Transform3D(vel, Vector3(size, 0.0, 1.6), Vector3(gravity, floor_y, spin), pos),
		tint, now + delay, life, kind)


## Where what flies like this comes to rest (x, z).
func _landing(pos: Vector3, vel: Vector3, gravity: float, floor_y: float) -> Vector2:
	var up: float = sqrt(maxf(vel.y * vel.y + 2.0 * gravity * maxf(pos.y - floor_y, 0.0), 0.0))
	var t: float = (vel.y + up) / gravity + 0.55 * 2.0 * 0.38 * up / gravity * 1.3        # as field_bounce() has it, near enough
	return Vector2(pos.x + vel.x * t, pos.z + vel.z * t)


## Whether there is a floor at the height it is told of.
func _lies(at: Vector2, floor_y: float) -> bool:
	return map == null or not map.in_pool(at.x, at.y) and absf(map.ground_height(at.x, at.y, floor_y + 0.1, 0.0) - floor_y) < 0.06


## How long a fragment lies: one in four for as long as a round lasts in the mind, the others a few seconds, grit less. Where many lie, less.
func _stay(size: float) -> float:
	if size < 0.014:
		return rng.randf_range(0.8, 2.0) * thin(CHIP)
	return rng.randf_range(25.0, 40.0) if rng.randi() % 4 == 0 else rng.randf_range(2.6, 4.2) * thin(CHIP)


## The colour of the loose stone in this court, as bright as `like` is beside ROCK_TINT (1.4 times that: a fresh face of the stone itself).
static func stone_tint(like: Color) -> Color:
	var t: Color = (VfxMaterials._court.tint as Color).srgb_to_linear()
	var k: float = (like.r + like.g + like.b) / (ROCK_TINT.r + ROCK_TINT.g + ROCK_TINT.b) / 1.4 * 1.25
	return Color(t.r * k, t.g * k, t.b * k, like.a)


## Ground / wall residue. kind: a TILE key. A "crater" opens the paving itself where it can (GroundBreak) and is a flat mark elsewhere. Fades over the last 45 % of its life.
func mark(kind: String, pos: Vector3, radius: float, life: float, normal: Vector3 = Vector3.UP, tint: Color = DUST_TINT,
		alpha: float = 1.0, glow_life: float = 0.0, grow: float = 0.0, yaw: float = INF, delay: float = 0.0) -> void:
	if kind == "crater" and normal == Vector3.UP and breaks.rip(pos, radius / CRATER):
		if _crack >= 0 and _crack_now == now and _crack_at == pos:
			_mm[MARK].set_instance_custom_data(_crack, Color(-9.0, 0.0, 0.0, 0.0))      # the cracks that came with it lie on the slabs now
			_ends[MARK][_crack] = now
			_crack = -1
		return
	var t: float = float(int(TILE[kind]) + rng.randi() % 2)
	var y: float = rng.randf() * TAU if yaw == INF else yaw
	var lift: float = 0.012 + 0.010 * rng.randf()
	if room(MARK) < FULL:
		_call_home(MARK)
	var place: int = _put(MARK, Transform3D(Vector3(radius, y, grow), normal, Vector3(glow_life, lift, life * 0.45), pos), tint_a(tint, alpha), now + delay, life, t)
	if kind == "crack":
		_crack = place
		_crack_at = pos
		_crack_now = now


## A tongue of flame that burns out into soot. stretch elongates it along its velocity; core 0..1 lets its densest gas go yellow-white.
func flame(pos: Vector3, vel: Vector3, size0: float, size1: float, life: float, bright: float, drag: float = 3.0,
		lift: float = 1.2, stretch: float = 0.0, smoke: float = 0.5, delay: float = 0.0, core: float = 1.0) -> void:
	_put(FLAME, Transform3D(vel, Vector3(size0, size1, drag), Vector3(-lift, stretch, smoke), pos),
		Color(core, 1, 1, bright), now + delay, life, 0.0)


## Contact flash (FLASH_* kinds in ImpactFX). dir aims directional kinds; screen-aligned.
func flash(kind: float, pos: Vector3, dir: Vector3, size: float, life: float, tint: Color, bright: float, delay: float = 0.0) -> void:
	_put(FLASH, Transform3D(dir, Vector3(size, 0.0, 0.0), Vector3.ZERO, pos), Color(tint.r, tint.g, tint.b, bright), now + delay, life, kind)


## Dry leaf: sunlit yellow, madder red or almost black green. Never the tan of the paving, against which it has to be seen.
func leaf_tint() -> Color:
	var g: float = rng.randf_range(0.85, 1.15)
	match rng.randi() % 5:
		0, 1:
			return Color(0.80, 0.50, 0.10) * g
		2, 3:
			return Color(0.075, 0.095, 0.030) * g
	return Color(0.42, 0.085, 0.030) * g


static func tint_a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)


# ---------------------------------------------------------------- burst recipes

## What a gust finds there to take up.
func ground_at(p: Vector3) -> Ground:
	if map != null and map.surface_at(p.x, p.z, p.y) == "water":
		return Ground.WATER
	if ArenaView.current_light == "storm":
		return Ground.WET
	return Ground.ASH if map != null and map.id == "kiln" else Ground.DUST


func dust_of(g: Ground) -> Color:
	match g:
		Ground.WATER: return SPRAY_TINT
		Ground.WET: return Color(0.33, 0.315, 0.29)
		Ground.ASH: return Color(0.33, 0.305, 0.285)
	return DUST_TINT


## A whirl of air shown by what it takes up: a narrow core of dust from the floor to the top, round it three arms that wind up it, one of them darker,
## leaves and grit, all turning about one axis that runs from `at` along `to` (m) and stays there until it throws off what it carries. Over water it is
## spray, in the kiln yard ash and embers, in the rain wet grit. Without `to` it is an updraft: many small puffs that go up with whom it lifts.
func whirl(at: Vector3, to: Vector3, radius: float, height: float, strength: float = 1.0) -> void:
	const SENSE: float = -1.0
	var g: Ground = ground_at(at + to)
	var dust: Color = dust_of(g)
	var dense: float = {Ground.WATER: 0.75, Ground.WET: 0.70, Ground.ASH: 0.95, Ground.DUST: 1.0}[g]
	var arm0: float = rng.randf() * TAU
	var lifts: bool = to == Vector3.ZERO
	var few: bool = VfxMaterials.quality == 0        # fewer, but larger and thinner, or they are single blobs
	var wide: float = 1.35 if few else 1.0
	dense *= 0.72 if few else 1.0
	var n: int = amount(LIFT_PUFFS if lifts else WHIRL_PUFFS * strength)
	var core: int = 0 if lifts else roundi(n * CORE_SHARE)
	var shade := PackedFloat32Array()      # at four heights: the head of a column may reach into the sun
	for i in 4:
		shade.append(shade_at(at + to * 0.6 + Vector3.UP * height * (0.12 + 0.25 * i)))
	for i in n:
		var in_core: bool = i < core
		var arm: int = i % 3
		var u: float = (float(i) + rng.randf()) / float(core) if in_core else (float((i - core) / 3) + rng.randf()) / ceilf(float(n - core) / 3.0)
		u = minf(u, 1.0)
		var away: float
		var s1: float
		var alpha: float
		var born: float
		var life: float
		if lifts:
			away = radius * rng.randf_range(0.55, 1.1) * (1.0 - 0.35 * u)
			s1 = lerpf(0.22, 0.29, u) * rng.randf_range(0.8, 1.15) * (1.2 if few else 1.0)
			alpha = lerpf(0.36, 0.30, u)
			born = (1.0 - u) * 0.30 * rng.randf()
			life = rng.randf_range(0.50, 0.82)
		elif in_core:
			away = radius * rng.randf_range(0.20, 0.38)
			s1 = lerpf(0.26, 0.44, u) * rng.randf_range(0.9, 1.1)
			alpha = lerpf(0.82, 0.58, u)
			born = 0.06 * rng.randf()
			life = rng.randf_range(1.45, 1.70)
		else:
			away = radius * rng.randf_range(0.82, 1.06)
			s1 = lerpf(0.17, 0.30, u) * rng.randf_range(0.85, 1.2)
			alpha = lerpf(0.90, 0.72, u)
			born = 0.14 * rng.randf()
			life = rng.randf_range(1.15, 1.6)
		var hgt: float = height * lerpf(0.02, 1.0, u)
		var th: float = arm0 + float(arm) * TAU / 3.0 + rng.randfn() * (0.10 if not lifts else 0.35) + SENSE * hgt * 1.0
		var tone: float = (0.30 if arm == 0 and not in_core else 1.0) * rng.randf_range(0.88, 1.12)
		s1 *= wide
		_put(PUFF, Transform3D(Vector3(to.x, hgt, to.z), Vector3(s1 * 0.45, s1, SENSE * rng.randf_range(10.5, 13.0)), Vector3(away, at.y, th), at),
			_puff_color(Color(dust.r * tone, dust.g * tone, dust.b * tone), alpha * dense, 0.06 if lifts else 0.40, _between(shade, u + 0.16 * rng.randfn())),
			now + born, life, CORE if in_core else WHIRL)
	for i in amount(WHIRL_CHIPS * strength):
		var leaf: bool = i % 3 != 2 if g == Ground.DUST else (i % 3 == 0 and g != Ground.WATER)
		if g == Ground.WATER and i % 2 == 0:
			continue
		var c: Color = leaf_tint() if leaf else stone_tint(ROCK_TINT)
		if g == Ground.WET:
			c = Color(c.r * 0.55, c.g * 0.55, c.b * 0.55)
		_put(CHIP, Transform3D(Vector3(to.x, height * rng.randf_range(0.1, 1.0), to.z), Vector3(rng.randf_range(0.060, 0.090) if leaf else rng.randf_range(0.02, 0.04), 0.0, SENSE * rng.randf_range(8.0, 12.0)),
			Vector3(radius * rng.randf_range(0.8, 1.35), at.y, rng.randf() * TAU), at), c, now + rng.randf() * 0.15, rng.randf_range(1.8, 2.8), WHIRL_LEAF if leaf else WHIRL_GRIT)
	if g == Ground.DUST:
		return
	# what cannot be carried round is flung off the column's skirt as it turns
	for i in amount((34.0 if g != Ground.ASH else 40.0) * strength):
		var a: float = rng.randf() * TAU
		var o := Vector3(cos(a), 0.0, sin(a))
		var t: float = rng.randf_range(0.08, 1.1)
		var way: Vector3 = o.cross(Vector3.UP) * -SENSE * rng.randf_range(1.6, 3.4) + o * 0.9
		var p: Vector3 = at + to * (1.0 - exp(-t * 7.0)) + o * radius * rng.randf_range(0.3, 0.6)
		if g == Ground.ASH:
			spark(EMBER, p + Vector3.UP * rng.randf_range(0.1, height * 0.5), way * 0.8 + Vector3.UP * rng.randf_range(0.8, 2.4), rng.randf_range(0.018, 0.034), rng.randf_range(0.6, 1.2), EMBER_TINT, 2.4, 1.3, 0.4, at.y, 0.12, t)
		else:
			drop(WATER, p + Vector3.UP * 0.06, way + Vector3.UP * rng.randf_range(1.2, 3.4 if g == Ground.WATER else 2.2), rng.randf_range(0.02, 0.05), 0.9, SPRAY_TINT, 0.75, at.y, t)


## The value of `v` at 0..1 along it.
static func _between(v: PackedFloat32Array, u: float) -> float:
	var x: float = clampf(u, 0.0, 1.0) * (v.size() - 1)
	var i: int = mini(int(x), v.size() - 2)
	return lerpf(v[i], v[i + 1], x - i)


## How many of a burst of n are made: by the quality, and fewer where the field they go to is crowded (thin): what hangs there would have to go for them.
func amount(n: float, field: int = -1) -> int:
	return maxi(int(round(n * DENSITY[VfxMaterials.quality] * (thin(field) if field >= 0 else 1.0))), 1)


func in_cone(n: Vector3, spread: float) -> Vector3:
	var v := Vector3(rng.randfn(), rng.randfn(), rng.randfn())
	return (n + v * spread * 0.6).normalized()


func in_disc(n: Vector3) -> Vector3:
	var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	v -= n * v.dot(n)
	return v.normalized() if v.length_squared() > 1e-5 else Vector3.RIGHT


## Low ring of dust pushed out along the surface plus a few lofted puffs.
func dust_burst(pos: Vector3, n: Vector3, strength: float, tint: Color = DUST_TINT) -> void:
	var fy: float = pos.y
	_burst_shade = shade_at(pos + n * 0.35)
	for i in amount(5.5 + 5.0 * strength, PUFF):
		var out: Vector3 = in_disc(n)
		var sp: float = (0.9 + 1.7 * rng.randf()) * (0.6 + 0.8 * strength)
		var low: bool = i % 3 != 0
		var v: Vector3 = out * sp + n * (0.15 if low else 0.9) * (0.5 + strength * 0.8)
		var s1: float = (0.30 + 0.28 * rng.randf()) * (0.70 + 0.40 * strength)
		puff(DUST, pos + out * 0.10 * strength + n * 0.05, v, s1 * 0.35, s1, 0.7 + 0.7 * rng.randf() * (0.7 + 0.5 * strength),
			tint, (0.50 if low else 0.36) * minf(0.7 + 0.4 * strength, 1.1), 3.4, 0.10, fy, rng.randf_range(-0.8, 0.8), rng.randf() * 0.04)
	_burst_shade = -1.0


## Bouncing fragments thrown off a surface. stay: s they lie (< 0: some for long, most for a moment); own_tint: the tint is a colour after all.
func chip_burst(kind: float, pos: Vector3, n: Vector3, count: float, speed: float, size: float, tint: Color, floor_y: float, spread: float = 0.9,
		stay: float = -1.0, own_tint: bool = false) -> void:
	for i in amount(count, CHIP):
		var v: Vector3 = in_cone(n, spread) * speed * (0.35 + 0.9 * rng.randf())
		var s: float = size * (0.35 + 1.0 * rng.randf() * rng.randf() + 0.15)
		var g: float = rng.randf_range(0.82, 1.15)
		var c := Color(tint.r * g, tint.g * g, tint.b * g)
		if stay < 0.0 and not own_tint:
			chip(kind, pos + n * 0.03, v, s, 1.1 + 1.1 * rng.randf(), c, floor_y, 8.0 + 14.0 * rng.randf())
		else:
			_chip(kind, pos + n * 0.03, v, s, 1.1 + 1.1 * rng.randf(), c, floor_y, 8.0 + 14.0 * rng.randf(), 0.0, 13.0, stay, own_tint)


func ember_burst(pos: Vector3, n: Vector3, count: float, speed: float, floor_y: float, bright: float = 2.4) -> void:
	for i in amount(count):
		spark(EMBER, pos, in_cone(n, 0.9) * speed * (0.3 + rng.randf()), 0.010 + 0.014 * rng.randf(), 0.5 + 0.8 * rng.randf(),
			EMBER_TINT, bright * (0.6 + 0.7 * rng.randf()), 1.6, rng.randf_range(-0.6, 4.0), floor_y, 0.25)


func hard_sparks(pos: Vector3, n: Vector3, count: float, speed: float, tint: Color, floor_y: float, spread: float = 0.6, bright: float = 3.0) -> void:
	for i in amount(count):
		spark(HARD_SPARK, pos, in_cone(n, spread) * speed * (0.35 + 0.9 * rng.randf()), 0.007 + 0.007 * rng.randf(), 0.22 + 0.35 * rng.randf(),
			tint, bright, 0.0, 12.0, floor_y)


func molten_burst(pos: Vector3, n: Vector3, count: float, speed: float, floor_y: float) -> void:
	for i in amount(count):
		drop(MOLTEN, pos, in_cone(n, 0.8) * speed * (0.4 + 0.8 * rng.randf()), 0.022 + 0.040 * rng.randf() * rng.randf(), 0.9, Color.WHITE, 1.0, floor_y)


func droplet_burst(pos: Vector3, n: Vector3, count: float, speed: float, floor_y: float, spread: float = 0.55, size: float = 0.026) -> void:
	for i in amount(count, DROP):
		drop(WATER, pos, in_cone(n, spread) * speed * (0.4 + 0.8 * rng.randf()), size * (0.4 + 1.1 * rng.randf() * rng.randf()), 0.9,
			Color(0.80, 0.92, 0.98), 0.95, floor_y, rng.randf() * 0.03)


func steam_burst(pos: Vector3, amount01: float, floor_y: float, spread: float = 0.20) -> void:
	for i in amount(3.0 + 4.0 * amount01):
		var o := Vector3(rng.randfn(), 0.3 * rng.randfn(), rng.randfn()) * spread
		var s1: float = (0.28 + 0.20 * rng.randf()) * (0.7 + 0.4 * amount01)
		puff(STEAM, pos + o, Vector3(o.x * 1.6, 0.5 + 0.6 * rng.randf(), o.z * 1.6), s1 * 0.3, s1, 0.6 + 0.4 * rng.randf(),
			Color(0.92, 0.95, 0.98), 0.20, 1.5, 0.35, floor_y, rng.randf_range(-0.35, 0.35), rng.randf() * 0.15)
