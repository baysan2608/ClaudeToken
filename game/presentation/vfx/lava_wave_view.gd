class_name LavaWaveView
extends VfxEffect
## Thick molten rock flowing over the ground, and the crusted ridge it leaves. One static grid shaped entirely in
## lava_flow.gdshader; a moving flow uploads 16 path vectors a frame, nothing is rebuilt.
##
##   set_path(points, widths)   points tail -> front on the ground (may step down ledges), FULL width per point in metres
##   set_state(melt, crust, flow_speed, heat)   heat 0..1 = temperature over the melting point; fissures glow until it is gone
##   pour_from(at, radius)      before the first set_path: the ball of melt it comes out of. It falls out of that place and opens (FALLS)
##   gather(at, radius, k)      every frame while somebody lifts it: the same way back, k 0..1, into a ball at `at` (GATHERS)
##
## The view also owns the flow's warm light, embers and drips off the front, the scorched trail under it and (quality 2)
## the heat shimmer above the front.

const SAMPLES: int = 16
## Fastest the drawn melt (and the glow left after it) may fall, per second: the flow skins over within a second, its
## last red goes with the simulated temperature or at the latest a second after it.
const SKIN_RATE: float = 1.1
const GLOW_RATE: float = 0.55
## s in which the ball of melt somebody held is down on the floor as a flow
const FALLS: float = 0.20
## s in which a ridge that is lifted has become the stone it is lifted as
const GATHERS: float = 0.24
## Yellower than the melt looks: the paving is grey-blue in the shade and turns any redder light pink. StoneView's lamp wants the same value.
const LIGHT_COLOR := Color(1.0, 0.68, 0.16)

@export var height_front: float = 0.42
@export var height_tail: float = 0.10

static var _flows: Array[LavaWaveView] = []       # those in use; steam comes off the whole front of the nearest

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _haze: MeshInstance3D
var _haze_mat: ShaderMaterial
var _light: VfxLight
var _path: Array[Vector4] = []
var _lay: Array[Vector4] = []     # the same when the floor began to take it back
var _melt: float = 1.0
var _heat: float = 1.0
var _hot: float = 1.0          # melt and heat as drawn: a skin needs time to close, however fast the body is quenched
var _warm: float = 1.0
var _fresh: bool = true
var _crust: float = 0.0
var _speed: float = 0.0
var _len: float = 0.0
var _travel: float = 0.0
var _roll: float = 0.0
var _time: float = 0.0
var _age: float = 0.0
var _front := Vector3.INF
var _dir := Vector3.FORWARD
var _hw: float = 0.5
var _emit: float = 0.0
var _scorch_at: float = 0.0
var _lump_at: float = 0.25      # metres of travel at which the next lump rolls off
var _scorch_gap: float = 0.15
var _ball: float = 0.0          # m, radius of what it is poured from; 0: nothing, or it is down
var _from := Vector3.ZERO
var _poured: bool = false
var _gathering: bool = false
var _down: float = 1.0          # how much of the way from the ball to the floor it is, 0..1


func _init() -> void:
	_mat = VfxMaterials.make("lava_flow")
	_mat.set_shader_parameter("crust_tex", VfxTextures.tex("lava_crust"))
	_mat.set_shader_parameter("detail_tex", VfxTextures.tex("rock_detail"))
	_mi = MeshInstance3D.new()
	_mi.layers = VfxLight.FIELD_LAYER       # it glows by itself: its own lamp hangs so close that it would wash the crust brown
	_mi.name = "Flow"
	_mi.mesh = VfxMesh.grid("lava_lobes", 60, 26)
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_mi)
	_light = VfxLight.new()
	_light.name = "Glow"
	add_child(_light)
	if VfxMaterials.quality >= 2 and VfxMaterials.screen_refraction:
		_haze_mat = VfxMaterials.make("heat_haze")
		_haze_mat.render_priority = 9
		var q := QuadMesh.new()
		_haze = MeshInstance3D.new()
		_haze.name = "Haze"
		_haze.mesh = q
		_haze.material_override = _haze_mat
		_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_haze.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
		_haze.visible = false
		add_child(_haze)
	_path.resize(SAMPLES)
	reset()


func on_acquire() -> void:
	visible = true
	set_process(not manual_time)
	if not _flows.has(self):
		_flows.append(self)
	_mat.set_shader_parameter("seed", fields().rng.randf() * 8.0)


## The flow whose front lies within `r` metres of p, or null. Rock that has set and gone cold no longer steams.
static func nearest(p: Vector3, r: float) -> LavaWaveView:
	var best: LavaWaveView = null
	for v: LavaWaveView in _flows:
		if is_instance_valid(v) and v._front != Vector3.INF and (v._melt >= 0.15 or v._heat > 0.05):
			var d: float = v._front.distance_to(p)
			if d < r:
				r = d
				best = v
	return best


## [left end, right end, forward]: the line on the floor along which the front touches whatever it runs into.
func contact() -> Array[Vector3]:
	var side := Vector3(-_dir.z, 0.0, _dir.x) * _hw * 0.9
	var at: Vector3 = _front + _dir * 0.25
	return [at - side, at + side, _dir]


func pour_from(at: Vector3, radius: float) -> void:
	_from = at
	_ball = radius
	_poured = true
	_mat.set_shader_parameter("grow", 0.0)
	_hang(0.0)


func gather(at: Vector3, radius: float, k: float) -> void:
	_from = at
	_ball = radius
	_hang(1.0 - k)
	_mi.custom_aabb = _mi.custom_aabb.merge(AABB(at, Vector3.ZERO).grow(radius * 1.2))
	_push_light()
	if _gathering:
		return
	_gathering = true
	var f: VfxFields = fields()
	var side := Vector3(-_dir.z, 0.0, _dir.x)
	for i in f.amount(16.0):
		var s: Vector4 = _path[f.rng.randi() % SAMPLES]
		var p := Vector3(s.x, s.y + 0.06, s.z) + side * f.rng.randf_range(-0.8, 0.8) * s.w
		f.chip(VfxFields.HOT if _warm > 0.3 else VfxFields.STONE, p, (at - p) * f.rng.randf_range(1.6, 3.2) + Vector3.UP * f.rng.randf_range(0.6, 1.8),
			f.rng.randf_range(0.014, 0.044), f.rng.randf_range(0.6, 1.0), VfxFields.ROCK_TINT * 0.6, s.y, 7.0)
		if i % 2 == 0:
			f.puff(VfxFields.DUST, p, Vector3.UP * 0.5, 0.06, 0.26, 0.6, VfxFields.DUST_TINT, 0.30, 2.2, -0.1, s.y)


## Its time is over and the floor takes the ridge back, k 0..1.
func go_down(k: float) -> void:
	if _lay.is_empty():
		_lay = _path.duplicate()
	var d: float = height_front * 1.4 * smoothstep(0.0, 1.0, k)
	for i in SAMPLES:
		_path[i].y = _lay[i].y - d
	_mat.set_shader_parameter("path", _path)


func _hang(down: float) -> void:
	_down = down
	_mat.set_shader_parameter("poured_at", _from)
	_mat.set_shader_parameter("ball", _ball)
	_mat.set_shader_parameter("born", down)


func set_path(points: PackedVector3Array, widths: PackedFloat32Array) -> void:
	var n: int = points.size()
	if n < 2:
		return
	var total: float = 0.0
	for i in range(1, n):
		total += points[i].distance_to(points[i - 1])
	_len = maxf(total, 0.05)
	# resample evenly from the front (index n - 1) to the tail
	var k: int = n - 1
	var acc: float = 0.0
	var lo := points[n - 1]
	var hi := points[n - 1]
	for s in SAMPLES:
		var want: float = _len * float(s) / float(SAMPLES - 1)
		while k > 1 and acc + points[k].distance_to(points[k - 1]) < want:
			acc += points[k].distance_to(points[k - 1])
			k -= 1
		var seg: float = maxf(points[k].distance_to(points[k - 1]), 1e-5)
		var t: float = clampf((want - acc) / seg, 0.0, 1.0)
		var p: Vector3 = points[k].lerp(points[k - 1], t)
		var w: float = lerpf(widths[k], widths[k - 1], t) * 0.5
		_path[s] = Vector4(p.x, p.y, p.z, w)
		lo = lo.min(p)
		hi = hi.max(p)
	var front: Vector3 = points[n - 1]
	if _front != Vector3.INF:
		var d: float = front.distance_to(_front)
		if d < 2.0:
			_travel += d
			_roll += d * 1.35
	_front = front
	_dir = front - Vector3(_path[2].x, _path[2].y, _path[2].z)
	_dir.y = 0.0
	_dir = _dir.normalized() if _dir.length_squared() > 1e-6 else Vector3.FORWARD
	_hw = _path[0].w
	_mat.set_shader_parameter("path", _path)
	_mat.set_shader_parameter("len", _len)
	_mat.set_shader_parameter("travel", _travel)
	_mat.set_shader_parameter("roll", _roll)
	_mat.set_shader_parameter("h_front", height_front * clampf(_hw / 0.6, 0.35, 1.25))
	_mat.set_shader_parameter("h_tail", height_tail)
	var m := Vector3(1.6, 1.0, 1.6)
	_mi.custom_aabb = AABB(lo - m, hi - lo + m * 2.0)
	if _ball > 0.0:
		_mi.custom_aabb = _mi.custom_aabb.merge(AABB(_from, Vector3.ZERO).grow(_ball * 1.2))
	visible = true
	_push_light()


func set_state(melt01: float, crust01: float, flow_speed: float, heat01: float = -1.0) -> void:
	_melt = clampf(melt01, 0.0, 1.0)
	_crust = clampf(crust01, 0.0, 1.0)
	_speed = maxf(flow_speed, 0.0)
	_heat = clampf(heat01, 0.0, 1.0) if heat01 >= 0.0 else smoothstep(0.0, 0.2, _melt)
	_cool(0.0)


func _cool(dt: float) -> void:
	var hot: float = _melt if _fresh else maxf(_melt, _hot - SKIN_RATE * dt)
	var warm: float = _heat if _fresh else maxf(_heat, _warm - GLOW_RATE * dt)
	if hot == _hot and warm == _warm and not _fresh:
		return
	_fresh = false
	_hot = hot
	_warm = warm
	_mat.set_shader_parameter("melt", _hot)
	_mat.set_shader_parameter("heat", _warm)
	_push_light()


func _push_light() -> void:
	if _front == Vector3.INF:
		return
	var g: float = _hot * (0.45 + 0.55 * _hot)
	_light.position = _front + _dir * 0.10 + Vector3(0.0, 0.50, 0.0)
	if _ball > 0.0:
		_light.position = _from.lerp(_light.position, smoothstep(0.0, 1.0, _down))
	if g > 0.08:
		_light.drive(4.0 * g, 3.8 + _hw * 1.6, LIGHT_COLOR)
	else:
		_light.off()
	if _haze != null:
		_haze.visible = g > 0.35
		_haze.position = _front - _dir * 0.5 + Vector3(0.0, 0.25, 0.0)
		_haze.scale = Vector3(_hw * 2.4, 1.5, 1.0)
		_haze_mat.set_shader_parameter("strength", smoothstep(0.35, 0.8, g))


func reset() -> void:
	_flows.erase(self)
	_melt = 1.0
	_heat = 1.0
	_hot = 1.0
	_warm = 1.0
	_fresh = true
	_crust = 0.0
	_speed = 0.0
	_travel = 0.0
	_roll = 0.0
	_age = 0.0
	_time = 0.0
	_emit = 0.0
	_scorch_at = 0.0
	_lump_at = 0.25
	_scorch_gap = 0.15
	_front = Vector3.INF
	_ball = 0.0
	_poured = false
	_lay.clear()
	_gathering = false
	_down = 1.0
	_mat.set_shader_parameter("ball", 0.0)
	_light.off()
	if _haze != null:
		_haze.visible = false
	visible = false
	set_process(false)


func _exit_tree() -> void:
	_flows.erase(self)


## The melt falls, opens, and what splashes out of it as it meets the floor.
func _come_down() -> void:
	var k: float = minf(_age / FALLS, 1.0)
	_hang(k)
	_push_light()
	if k < 1.0:
		return
	_ball = 0.0
	_mat.set_shader_parameter("ball", 0.0)
	var f: VfxFields = fields()
	var side := Vector3(-_dir.z, 0.0, _dir.x)
	for i in f.amount(9.0):
		var x: float = f.rng.randf_range(-1.0, 1.0)
		f.drop(VfxFields.MOLTEN, _front + side * x * _hw * 0.8 + _dir * 0.1 + Vector3.UP * 0.12, _dir * f.rng.randf_range(0.6, 2.2) + side * x * 1.6
			+ Vector3.UP * f.rng.randf_range(0.8, 2.2), f.rng.randf_range(0.016, 0.040), 0.9, Color.WHITE, 1.0, _front.y)


func advance(dt: float) -> void:
	_age += dt
	_cool(dt)
	if _ball > 0.0 and not _gathering:
		_come_down()
	if _melt > 0.01 or _age < 1.0:
		_time += dt * (0.3 + 0.7 * _melt)
		_roll += dt * 0.05 * _melt * minf(_speed, 1.0)
		_mat.set_shader_parameter("u_time", _time)
		_mat.set_shader_parameter("roll", _roll)
		_mat.set_shader_parameter("grow", 1.0 - pow(1.0 - clampf((_age - (FALLS * 0.5 if _poured else 0.0)) / 0.32, 0.0, 1.0), 3.0))
	if _front == Vector3.INF or _melt < 0.15:
		return
	var f: VfxFields = fields()
	var side := Vector3(-_dir.z, 0.0, _dir.x)
	# floor scorched where the front passed. Only a front that really advances burns the floor: a settled ridge that gets a new
	# view (picked up, put down, drawn from) must not relight the ground under it.
	if _speed > 0.3 and _travel - _scorch_at > _scorch_gap:
		_scorch_at = _travel
		_scorch_gap = f.rng.randf_range(0.80, 1.20)
		f.mark("scorch", _front + _dir * 0.10 + side * f.rng.randfn() * _hw * 0.18, _hw * f.rng.randf_range(0.95, 1.35), 13.0, Vector3.UP, Color.WHITE,
			f.rng.randf_range(0.50, 0.68), 0.45, 0.0)
	# lumps of skin break off the steep front and roll ahead of it
	if _speed > 0.3 and _travel > _lump_at:
		_lump_at = _travel + f.rng.randf_range(0.12, 0.38) / VfxFields.DENSITY[VfxMaterials.quality]
		var l: float = f.rng.randf_range(-0.85, 0.85)
		f.chip(VfxFields.HOT, _front + side * l * _hw + _dir * (0.40 - 0.12 * l * l) + Vector3.UP * 0.14,
			_dir * (_speed + f.rng.randf_range(0.4, 1.4)) + side * (l * 0.5 + f.rng.randfn() * 0.3) + Vector3.UP * 0.6,
			f.rng.randf_range(0.04, 0.09), f.rng.randf_range(0.9, 1.5), VfxFields.ROCK_TINT * 0.35, _front.y, 7.0)
	_emit += dt * (4.0 + 9.0 * minf(_speed, 3.0) / 3.0) * _melt * VfxFields.DENSITY[VfxMaterials.quality]
	while _emit > 1.0:
		_emit -= 1.0
		var x: float = f.rng.randf_range(-0.85, 0.85)
		var p: Vector3 = _front + side * x * _hw + _dir * 0.15 + Vector3(0.0, 0.10 + 0.25 * f.rng.randf(), 0.0)
		var roll: float = f.rng.randf()
		if roll < 0.55:
			f.spark(VfxFields.EMBER, p, Vector3(f.rng.randfn() * 0.3, 0.9 + 1.2 * f.rng.randf(), f.rng.randfn() * 0.3) + _dir * 0.4, 0.010 + 0.010 * f.rng.randf(),
				0.8 + 0.9 * f.rng.randf(), VfxFields.EMBER_TINT, 2.0, 1.2, -0.7, _front.y, 0.35)
		elif roll < 0.80:
			f.drop(VfxFields.MOLTEN, p, _dir * (0.8 + _speed * 0.5) + side * x * 0.8 + Vector3.UP * (0.8 + f.rng.randf()), 0.020 + 0.028 * f.rng.randf(), 0.9, Color.WHITE, 1.0, _front.y)
		else:
			f.puff(VfxFields.SMOKE, p, Vector3.UP * 0.6, 0.10, 0.45, 1.3, Color(0.10, 0.09, 0.085), 0.16, 1.0, 0.5)
