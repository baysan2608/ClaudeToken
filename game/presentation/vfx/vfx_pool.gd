class_name VfxPool
extends Node
## Generic pool for VFX nodes (effects, views, decals).
##
##   var fx := pool.get_fx("fire_burst")        # or a PackedScene / Script key
##   fx.play(...)                               # effects release themselves when finished
##   pool.release(node)                         # manual release (views such as stones / waves)
##
## Keys: the built-in string names below, any registered name (register()), or a PackedScene /
## GDScript used directly (auto-registered with `default_cap`).
##
## Caps (per type, built-ins) -- when the cap is reached get_fx() recycles the OLDEST active
## instance (reset + reuse) if `recycle_oldest` is true, otherwise returns null:
##   stone 24, ruin_stone 4, earth_wall 6, debris 5, lava_wave 4, water_body 4, water_shield 2, ice 6,
##   fire_burst 4, fire_charge 2, lightning_arc 4, charge_aim 2, air_push 3, glide_trail 2, ride 6, heat_draw 2,
##   dust_puff 8, steam 6, splash 4, ember 4, impact 6, scorch_decal 8
## Particles and ground marks do not live in these nodes but in `fields` (VfxFields), shared by all of them.
## Pooled nodes stay children of the pool node (their own transform is global, so the pool can
## live anywhere in the tree, ideally a plain Node under the world root).

## True: at cap, steal the oldest active instance. False: return null at cap.
@export var recycle_oldest: bool = true
@export var default_cap: int = 8

## Emitted once when prewarm() is over and the cover starts to fade: the game may start its intro now.
signal warmed

## Longest time prewarm() keeps the cover up while pipelines compile; later variants finish in the background.
const COMPILE_BUDGET_MS: int = 3500
## At the first start the title is up and nobody waits for the cover: nothing should be left over for the first fight.
const PATIENT_BUDGET_MS: int = 21000
## Somebody has pressed Play and waits (hurry): this much longer at most.
const HURRY_BUDGET_MS: int = 2500
## Scripted captures (--autoplay) wait for everything, so their frames do not depend on how busy the machine is.
const CAPTURE_BUDGET_MS: int = 12000
## Added to every bound during the warm-up, in metres: larger than any court with its surroundings.
const EVERYWHERE: float = 500.0

## The node that runs the game. Frozen (process mode, not the tree's pause) while the cover is up, so nobody is attacked behind it.
var host: Node = null
## True from prewarm() until `warmed`.
var warming: bool = false
## Tools that only want one picture do without the warm-up (dev/wild_stills.gd).
static var cold: bool = false
## Set while the launch sheet is up (Game._launch): prewarm() may take PATIENT_BUDGET_MS.
var patient: bool = false
## What the cover says it is waiting for, once it has stood for WarmCover.AFTER_S ("" = only the line).
var cover_name: String = ""
var _until: int = 0              # Time.get_ticks_msec() at which warming up ends, done or not

var _types: Dictionary = {}  # key -> {factory: Callable, cap: int, free: Array, active: Array}
var _owner_of: Dictionary = {}  # instance_id -> type entry
var _fields: VfxFields = null

## The shared particle / mark fields. Built on first use, so VfxMaterials.quality and screen_refraction are known.
var fields: VfxFields:
	get:
		if _fields == null:
			_fields = VfxFields.new()
			add_child(_fields)
		return _fields


func _init() -> void:
	# In this order they are warmed. A slow device may run out of time on the way, so first what the first ten seconds of a fight show:
	# steps, the plain strike of each element and what it hits; then guard and charges; lava and lightning last.
	register("stone", func() -> Node: return StoneView.new(), 24)
	register("ruin_stone", func() -> Node: return RuinStone.new(), 4)
	register("dust_puff", func() -> Node: return DustPuffFX.new(), 8)
	register("impact", func() -> Node: return ImpactFX.new(), 6)
	register("water_body", func() -> Node: return WaterBody.new(), 4)
	register("splash", func() -> Node: return SplashFX.new(), 4)
	register("fire_burst", func() -> Node: return FireBurstFX.new(), 4)
	register("ember", func() -> Node: return EmberFX.new(), 4)
	register("air_push", func() -> Node: return AirPushFX.new(), 3)
	register("glide_trail", func() -> Node: return GlideTrailFX.new(), 2)
	register("ride", func() -> Node: return RideFX.new(), 6)
	register("earth_wall", func() -> Node: return EarthWallView.new(), 6)
	register("debris", func() -> Node: return WallDebris.new(), 5)
	register("fire_charge", func() -> Node: return FireChargeFX.new(), 2)
	register("charge_aim", func() -> Node: return ChargeAimFX.new(), 2)
	register("ice", func() -> Node: return IceView.new(), 6)
	register("ice_floor", func() -> Node: return IceFloorFX.new(), 1)
	register("wade", func() -> Node: return WadeFX.new(), 1)
	register("steam", func() -> Node: return SteamFX.new(), 6)
	register("heat_draw", func() -> Node: return HeatDrawFX.new(), 2)
	register("scorch_decal", func() -> Node: return ScorchDecal.new(), 8)
	register("water_shield", func() -> Node: return WaterShieldView.new(), 2)
	register("lava_wave", func() -> Node: return LavaWaveView.new(), 4)
	register("whirl", func() -> Node: return WhirlFX.new(), 4)
	register("lightning_arc", func() -> Node: return LightningArcFX.new(), 4)


## Register (or replace) a type. `factory` returns a fresh Node.
func register(key: Variant, factory: Callable, cap: int) -> void:
	_types[key] = {"factory": factory, "cap": cap, "free": [], "active": []}


## The instances of `key` that are out, the oldest first.
func playing(key: Variant) -> Array:
	return _types[key].active if _types.has(key) else []


## Drop every running particle and mark (scenario reload).
func clear_fields() -> void:
	if _fields != null:
		_fields.clear()
		GasField.of(_fields).clear()


func set_cap(key: Variant, cap: int) -> void:
	if _types.has(key):
		_types[key].cap = cap


## Acquire an idle, reset instance of `key`. Returns null when the type is capped and
## recycle_oldest is false (or the key is unknown).
func get_fx(key: Variant) -> Node:
	var entry: Dictionary = _entry_for(key)
	if entry.is_empty():
		push_warning("VfxPool: unknown key %s" % [key])
		return null
	var node: Node = null
	var free: Array = entry.free
	var active: Array = entry.active
	while node == null and not free.is_empty():
		var cand: Node = free.pop_back()
		if is_instance_valid(cand):
			node = cand
	if node == null:
		if active.size() + free.size() < entry.cap:
			node = entry.factory.call()
			if node == null:
				return null
			add_child(node)
			_owner_of[node.get_instance_id()] = entry
		elif recycle_oldest and not active.is_empty():
			node = active.pop_front()
			if not is_instance_valid(node):
				return get_fx(key)
			_reset_node(node)
		else:
			return null
	active.append(node)
	if node is VfxEffect:
		(node as VfxEffect).pool = self
		(node as VfxEffect).on_acquire()
	elif node is Node3D:
		(node as Node3D).visible = true  # plain views such as StoneView
	return node


## Compile the pipelines of every built-in effect before the fight becomes visible.
##
## The Mobile renderer builds one pipeline per lit surface and number of omni lights on it (none / one / several) and draws a slower
## fallback until that variant exists. So all effects are placed in front of the camera and drawn behind a plain cover once per light count
## (this touches the arena and the fighters in view too), then the compile queue is waited for. One effect is set up per frame
## and the app keeps answering the system; `host` stands still meanwhile and `warmed` tells when it goes on.
## Without a GPU (headless tests) or a camera it only cycles the effects for `frames` frames at `at`.
func prewarm(at: Vector3, frames: int = 3) -> void:
	var gpu: bool = RenderingServer.get_rendering_device() != null and is_inside_tree() and get_viewport().get_camera_3d() != null
	warming = true
	if cold:
		await get_tree().process_frame
	elif gpu:
		await _warm_gpu(is_scripted())
	else:
		await _warm_cpu(at, frames)
	warming = false
	warmed.emit()


## Somebody waits now: what is not compiled within HURRY_BUDGET_MS compiles in the background.
func hurry() -> void:
	patient = false
	_until = mini(_until, Time.get_ticks_msec() + HURRY_BUDGET_MS)


func _warm_cpu(at: Vector3, frames: int) -> void:
	for v in VfxMesh.ROCK_VARIANTS:
		VfxMesh.rock_hull(v)
	var nodes: Array[Node] = []
	for key in _types.keys():
		if key is String:
			nodes.append(_warm_one(key, at))
	_prewarm_fields(at)
	for _i in frames:
		await get_tree().process_frame
		for node in nodes:
			if is_instance_valid(node) and node.has_method("advance") and not (node is StoneView):
				node.call("advance", 0.016)
	for node: Variant in nodes:
		if is_instance_valid(node):      # remake() may have come in between
			release(node)
	fields.clear()


func _warm_one(key: String, at: Vector3) -> Node:
	var node: Node = get_fx(key)
	if node != null:
		_prewarm_node(key, node, at)
	return node


## Captures and autoplay: no covers or fades, everything is prepared inside the first frame.
static func is_scripted() -> bool:
	if Engine.get_write_movie_path() != "":
		return true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoplay="):
			return true
	return false


## `blocking`: everything inside the calling frame (captures); otherwise one effect per frame behind the cover.
func _warm_gpu(blocking: bool) -> void:
	var tree: SceneTree = get_tree()
	var cover: WarmCover = null
	var host_mode: Node.ProcessMode = host.process_mode if host != null else Node.PROCESS_MODE_INHERIT
	if not blocking:
		cover = WarmCover.new(cover_name)
		tree.root.add_child.call_deferred(cover)
		await tree.process_frame          # let the game place its camera and fighters once
		await tree.process_frame
		if host != null:
			host.process_mode = Node.PROCESS_MODE_DISABLED
	_until = Time.get_ticks_msec() + (CAPTURE_BUDGET_MS if blocking else (PATIENT_BUDGET_MS if patient else COMPILE_BUDGET_MS))
	process_mode = Node.PROCESS_MODE_DISABLED      # nothing may finish and hide before it has been drawn
	VfxMaterials.steady_sunlight(tree.root)
	var cam: Camera3D = get_viewport().get_camera_3d()
	var at: Vector3 = Vector3.ZERO
	if cam != null:
		cam.force_update_transform()
		at = cam.global_position - cam.global_transform.basis.z.normalized() * 6.0
	var nodes: Array[Node] = []
	for v in VfxMesh.ROCK_VARIANTS:                       # rest poses of every sculpt, or the first stone of each kind would cost a frame
		VfxMesh.rock_hull(v)
		if not blocking:
			cover.progress = 0.2 * (v + 1) / VfxMesh.ROCK_VARIANTS
			await tree.process_frame
	var made: int = 0
	for key in _types.keys():
		made += 1
		if cover != null:
			cover.progress = lerpf(0.2, 0.65, float(made) / _types.size())
		if not (key is String):
			continue
		if not blocking and Time.get_ticks_msec() > _until:
			break                             # a very slow start: play now, the rest compiles on first use
		nodes.append(_warm_one(key, at))
		if not blocking:                      # one effect per frame: its first draw compiles its pipelines
			await tree.process_frame
	_prewarm_fields(at)
	if blocking:       # nothing has been processed yet, so transforms are still queued: push them to the renderer now
		for n in tree.root.find_children("*", "Node3D", true, false):
			(n as Node3D).force_update_transform()
	var lamps: Array[OmniLight3D] = []
	for i in 2:
		var l := OmniLight3D.new()
		l.light_energy = 0.001
		l.omni_range = 60.0
		l.visible = false
		l.light_cull_mask = 0xFFFFF & ~VfxLight.FIELD_LAYER
		add_child(l)
		l.position = at + Vector3(0.0, 3.0, 0.0)
		l.force_update_transform()
		lamps.append(l)
	# The camera of the moment sees a part of the court only. What lies behind it (in the Cistern the grate and the cloths outside) would ask for
	# its pipelines when the fight's camera turns to it, so for these pictures nothing is left out for being out of view.
	var seen: Array[GeometryInstance3D] = []
	for n: GeometryInstance3D in tree.root.find_children("*", "GeometryInstance3D", true, false):
		if n.is_visible_in_tree():
			seen.append(n)
			RenderingServer.instance_set_extra_visibility_margin(n.get_instance(), EVERYWHERE)
	for lit in 3:
		for i in 2:
			lamps[i].visible = i < lit
		if blocking:
			RenderingServer.force_draw(false)
		else:
			await tree.process_frame
			await RenderingServer.frame_post_draw
	for n in seen:
		if is_instance_valid(n):
			RenderingServer.instance_set_extra_visibility_margin(n.get_instance(), n.extra_cull_margin)
	for l in lamps:
		l.visible = false
		l.queue_free()
	# Pipeline variants compile as low priority tasks of the engine's worker pool, in order: once tasks queued behind them have run, they are done.
	var waits: int = Time.get_ticks_msec()
	for _round in 2:
		var ids: Array[int] = []
		for _i in maxi(OS.get_processor_count(), 1):
			ids.append(WorkerThreadPool.add_task(OS.delay_msec.bind(4), false, "vfx pipeline barrier"))
		for id in ids:
			while not WorkerThreadPool.is_task_completed(id) and Time.get_ticks_msec() < _until:
				if blocking:
					OS.delay_msec(1)
				else:                 # nothing to count in here: the line runs towards the end of the time allowed
					cover.progress = lerpf(0.65, 1.0, float(Time.get_ticks_msec() - waits) / maxi(_until - waits, 1))
					await tree.process_frame
			if WorkerThreadPool.is_task_completed(id):
				WorkerThreadPool.wait_for_task_completion(id)
	for node: Variant in nodes:
		if is_instance_valid(node):      # remake() may have come in between
			release(node)
	fields.clear()
	process_mode = Node.PROCESS_MODE_INHERIT
	if not blocking:
		if is_instance_valid(host):
			host.process_mode = host_mode
		cover.leave()


## Plain cover over the court, HUD and touch controls while the pipelines compile: the colour of the opening fade, swallows taps, fades
## out in a third of a second. When it has stood for AFTER_S it says what is coming, over the same thin line as at the start.
class WarmCover extends CanvasLayer:
	const FADE: float = 0.35
	const AFTER_S: float = 0.4
	## 0..1 of what is to be done.
	var progress: float = 0.0
	var _shown: float = 0.0
	var _says := Control.new()
	var _what: String = ""
	var _born: int = Time.get_ticks_msec()
	var _r := ColorRect.new()
	var _f: float = -1.0

	func _init(what: String = "") -> void:
		_what = what.to_upper()
		name = "WarmCover"
		layer = 110
		process_mode = Node.PROCESS_MODE_ALWAYS
		_r.color = LaunchLoader.COLOR
		_r.mouse_filter = Control.MOUSE_FILTER_STOP
		_r.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_r)
		_says.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_says.set_anchors_preset(Control.PRESET_FULL_RECT)
		_says.modulate.a = 0.0
		_says.draw.connect(_draw_line)
		_r.add_child(_says)

	func _draw_line() -> void:
		LaunchLoader.draw_progress(_says, _shown, _what)

	func leave() -> void:
		progress = 1.0
		_f = 0.0
		_r.mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		# On a slow device the time allowed runs out before the work does: the line then follows the time.
		var spent := minf(float(Time.get_ticks_msec() - _born) / COMPILE_BUDGET_MS, 0.95)
		_shown = maxf(_shown, lerpf(_shown, clampf(maxf(progress, spent), 0.0, 1.0), 1.0 - exp(-10.0 * dt)))
		if _f < 0.0:
			var late := (Time.get_ticks_msec() - _born) / 1000.0 - AFTER_S      # by the clock: frames are long in here
			if late > 0.0:
				_says.modulate.a = minf(late / 0.25, 1.0)
				_says.queue_redraw()
			return
		_f += minf(dt, 0.1) / FADE
		_r.color.a = 1.0 - smoothstep(0.0, 1.0, _f)
		_says.modulate.a = minf(_says.modulate.a, _r.color.a)
		_says.queue_redraw()
		if _f >= 1.0:
			queue_free()


## One live particle per field (and per lit variant that has its own branch) so all seven pipelines compile.
func _prewarm_fields(at: Vector3) -> void:
	var f: VfxFields = fields
	f.puff(VfxFields.DUST, at, Vector3.ZERO, 0.05, 0.05, 9.0, Color.WHITE, 0.5)
	f.spark(VfxFields.EMBER, at, Vector3.ZERO, 0.02, 9.0, Color.WHITE, 1.0, 1.0, 0.0)
	f.drop(VfxFields.WATER, at, Vector3.ZERO, 0.02, 9.0, Color.WHITE, 1.0, -1000.0, 0.0, 0.5)
	f.chip(VfxFields.STONE, at, Vector3.ZERO, 0.02, 9.0, Color.WHITE, at.y)
	f.mark("scorch", at, 0.05, 9.0)
	f.flame(at, Vector3.ZERO, 0.05, 0.05, 9.0, 0.5)
	f.flash(ImpactFX.HIT, at, Vector3.UP, 0.05, 9.0, Color.WHITE, 0.5)
	GasField.of(f).warm(at)
	f.breaks.warm()


func _prewarm_node(key: String, node: Node, at: Vector3) -> void:
	var tiny: float = 0.05
	match key:
		"stone", "ruin_stone":
			node.setup(1, tiny)
			node.position = at
			node.set_thermal(1.0, 1.0)
		"earth_wall":
			node.setup(1, tiny * 2.0, tiny, tiny)
			node.position = at
			node.set_rise(0.5)
		"debris":
			for nm: String in ["wall_pieces", "rock_pieces", "ice_piece"]:
				VfxMesh.pieces(nm)                # measured once; not when the first wall breaks
			node.take_rock(at, tiny, Vector3.UP)
			node.scale = Vector3.ONE * 0.1
			node.get_node("Splinters").visible = true      # of stone or of ice: here both, or the first ice that breaks asks for a pipeline
		"lava_wave":
			node.set_path(PackedVector3Array([at, at + Vector3(tiny, 0, 0)]), PackedFloat32Array([tiny, tiny]))
			node.set_state(1.0, 0.3, 1.0)
		"water_body":
			node.pose(PackedVector3Array([at, at + Vector3(tiny, 0, 0), at + Vector3(tiny, tiny, 0)]), 0.05, tiny)
			node.show_at(1.0)
			node._fan_mi.visible = true
			node._fan_mat.set_shader_parameter("at", at)
			node._fan_mat.set_shader_parameter("room", Vector3.ONE * tiny)
			node._fan_mat.set_shader_parameter("run", 1.0)
			node._fan_mi.custom_aabb = AABB(at - Vector3.ONE * tiny, Vector3.ONE * tiny * 2.0)
		"water_shield":
			node.setup(tiny)
			node.position = at
		"ice":
			node.setup(tiny, true)
			node.position = at
		"heat_draw":
			node.connect_points(at, at + Vector3(tiny, tiny, 0.0), tiny, true)
		"impact":
			pass
		"fire_burst":
			node.play(at, Vector3.UP, tiny, 0.3)
		"fire_charge":
			node.position = at
			node.set_charge(0.2)
		"lightning_arc":
			node.strike(PackedVector3Array([at, at + Vector3(tiny, tiny, 0)]), 1)
		"charge_aim":
			node.set_aim(at, at + Vector3(tiny, 0, 0), 0.5)
		"air_push":
			node.play(at, Vector3.FORWARD, tiny, tiny * 2.0)      # not upward: an updraft has no front and no cone
		"glide_trail":
			node.begin(null)
			node.push(at)
			node.push(at + Vector3(tiny, 0, 0))
			node.advance(0.0)                     # the ribbon is built as it moves, and nothing moves while warming up
		"ride":
			node.warm(at)
		"ice_floor", "wade", "whirl":
			node.warm(at)
		"dust_puff", "splash", "ember":
			node.play(at, Vector3.UP, 0.1)
		"steam":
			node.play(at, 0.1)
		"scorch_decal":
			node.place(at, tiny, "wet", 5.0)


## Return a node to its pool (safe to call twice).
func release(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var entry: Dictionary = _owner_of.get(node.get_instance_id(), {})
	if entry.is_empty():
		return
	var active: Array = entry.active
	var i: int = active.find(node)
	if i < 0:
		return
	active.remove_at(i)
	_reset_node(node)
	if node is Node3D:
		(node as Node3D).visible = false
	entry.free.append(node)


func release_all() -> void:
	for key in _types:
		var entry: Dictionary = _types[key]
		for node in entry.active.duplicate():
			release(node)


## Forgets every effect made so far, so that the next ones are made for the present quality: an effect decides once whether it reads
## the screen. Only between two courts (Game._effects_quality): whoever still holds an effect lets go of it in the same frame.
func remake() -> void:
	release_all()
	for e: Dictionary in _types.values():
		for n: Node in e.free:
			_owner_of.erase(n.get_instance_id())
			n.queue_free()
		e.free.clear()
	if _fields != null:
		_fields.queue_free()
		_fields = null


## {key: [active, free]} for debug overlays.
func get_stats() -> Dictionary:
	var out: Dictionary = {}
	for key in _types:
		var e: Dictionary = _types[key]
		out[key] = [e.active.size(), e.free.size(), e.cap]
	return out


func _reset_node(node: Node) -> void:
	if node.has_method("reset"):
		node.call("reset")
	elif node is Node3D:
		(node as Node3D).visible = false


func _entry_for(key: Variant) -> Dictionary:
	if _types.has(key):
		return _types[key]
	if key is PackedScene:
		var scene: PackedScene = key
		register(key, func() -> Node: return scene.instantiate(), default_cap)
		return _types[key]
	if key is GDScript:
		var script: GDScript = key
		register(key, func() -> Node: return script.new(), default_cap)
		return _types[key]
	return {}
