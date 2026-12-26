class_name LaunchLoader
extends CanvasLayer
## A normal start behind the title: a plain sheet in the colour of the launch picture (so nothing changes when the engine takes over
## from the system), then everything heavy, loaded while the title already answers, with a quiet line once that takes noticeably long.
##
## The order matters, not only the time. Every shader is created first and every mesh after that: the engine's mobile renderer can lock
## up for good when a mesh with a new shader arrives while the pipelines of an earlier mesh occupy all worker threads (docs/PERF.md,
## "The start"). `BAKE_DIR` holds one material per shader for that, and for baking the shaders into the app (tests/ship/launch_assets.gd).

## The launch picture, the engine's start colour (project.godot) and the first frame of the title. 8 bits exactly: #17191F.
const COLOR := Color8(0x17, 0x19, 0x1F)
const LAYER := 111               # over the effect warm-up's cover (110), under the title (112)
const BAKE_DIR := "res://assets/shader_bake/"
const LIST := "res://assets/launch/preload.json"
const SHADER_BUDGET_US := 6000   # per frame: the title keeps its 60 Hz
const AT_ONCE := 12              # files under way; the engine reads as many at a time as it has threads to spare
const LINE_AFTER_S := 0.5        # a start faster than this shows no line at all
const FADE_S := 0.45
const LOADED_SHARE := 0.9        # of the line; the rest is the court being set up and warmed (settle)
const SETTLE_S := 1.6
## Where the demonstration behind the title is fought (GameActivity.ATTRACT_DUEL).
const FIRST_COURT := "kiln/night"

signal loaded

## 0..1, never backwards.
var progress := 0.0
## What the start took, in ms since the engine began: {"title", "shaders", "loaded", "court", "ready"}.
var marks := {}
## The title shows the progress itself, on the button that was pressed.
var quiet := false

var _sheet := ColorRect.new()
var _line := Control.new()
var _shown := 0.0
var _t := 0.0
var _leaving := false
var _shaders: Array[String] = []
var _standards: Array[String] = []
var _flags: Array[int] = []      # empty tasks queued behind the shaders
var _files := PackedStringArray()
var _open: Array[String] = []    # files still being read
var _next := 0
var _whole := 1.0
var _stage := 0                  # 1 shaders asked for, 2 waited for, 3 standard materials, 4 files, 0 nothing to do
var _held: Array[Resource] = []  # keeps everything alive until the court has taken what it needs


func _init() -> void:
	name = "LaunchSheet"
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sheet.color = COLOR
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_sheet)
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.set_anchors_preset(Control.PRESET_FULL_RECT)
	_line.modulate.a = 0.0
	_line.draw.connect(_draw_line)
	_sheet.add_child(_line)


func mark(what: String) -> void:
	marks[what] = Time.get_ticks_msec()


## Starts loading: every shader, then every file of the list; `loaded` follows. `tier` is the quality the court will be built at.
func start(tier: int) -> void:
	var all := bake_files(tier)
	_shaders.assign(Array(all).filter(func(f: String) -> bool: return not _standard(f)))
	_standards.assign(Array(all).filter(_standard))
	_files = list_files()
	_whole = maxf(1.0, _shaders.size() * 2.0 + _standards.size() + _files.size()) / LOADED_SHARE
	_stage = 1


static func _standard(f: String) -> bool:
	return f.get_file().begins_with("std_")


func _step() -> void:
	if _stage == 1:
		# Only the shader, not the material: the next frame drawn would wait for a new material's shader.
		var until := Time.get_ticks_usec() + SHADER_BUDGET_US
		while _next < _shaders.size() and Time.get_ticks_usec() < until:
			var m := load(_shaders[_next]) as ShaderMaterial
			if m != null and m.shader != null:
				m.shader.get_rid()           # this is what starts the compiler, on the engine's worker threads
				_held.append(m)
				_flag()
			_next += 1
		if _next == _shaders.size():
			for i in maxi(OS.get_processor_count(), 1):
				_flag()
			_next = 0
			_stage = 2
	elif _stage == 2:
		# Tasks run in the order they came: when a flag has been seen to, the shaders before it are through.
		while not _flags.is_empty() and WorkerThreadPool.is_task_completed(_flags[0]):
			WorkerThreadPool.wait_for_task_completion(_flags.pop_front())
			_next += 1
			progress = minf(_next, _shaders.size()) * 2.0 / _whole
		if _flags.is_empty():
			_next = 0
			_stage = 3
	elif _stage == 3:
		# The engine's own materials have no shader to ask for: one per frame, and that frame waits for it.
		if _next < _standards.size():
			var m := load(_standards[_next]) as Material
			if m != null:
				m.get_rid()
				_held.append(m)
			_next += 1
			progress = (_shaders.size() * 2.0 + _next) / _whole
			return
		mark("shaders")
		_stage = 4
		_next = 0
	elif _stage == 4:
		for i in range(_open.size() - 1, -1, -1):
			var st := ResourceLoader.load_threaded_get_status(_open[i])
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				_held.append(ResourceLoader.load_threaded_get(_open[i]))
			_open.remove_at(i)
		# The models first and by themselves: they bring most of the textures along.
		var models := _open.any(func(f: String) -> bool: return f.ends_with(".glb"))
		while _next < _files.size() and _open.size() < AT_ONCE and (not models or _files[_next].ends_with(".glb")):
			var f := _files[_next]
			_next += 1
			if ResourceLoader.has_cached(f):         # came along with a model
				_held.append(ResourceLoader.get_cached_ref(f))
			elif ResourceLoader.load_threaded_request(f) == OK:
				_open.append(f)
		progress = maxf(progress, (_shaders.size() * 2.0 + _standards.size() + _next - _open.size()) / _whole)
		if _open.is_empty():
			_stage = 0
			mark("loaded")
			loaded.emit()
	elif _stage == 5:
		progress = lerpf(progress, 0.995, 1.0 - exp(-get_process_delta_time() / SETTLE_S))


func _flag() -> void:
	_flags.append(WorkerThreadPool.add_task(func() -> void: pass, true, "launch flag"))


func _exit_tree() -> void:
	for id in _flags:
		WorkerThreadPool.wait_for_task_completion(id)
	_flags.clear()
	for f in _open:                      # closed in the middle of it: the engine wants its files collected
		ResourceLoader.load_threaded_get(f)
	_open.clear()


## One material per shader that has been compiled: whoever goes on holding them keeps the shaders.
func shaders_held() -> Array[Resource]:
	return _held.filter(func(r: Resource) -> bool: return r is ShaderMaterial and r.resource_path.begins_with(BAKE_DIR))


## The same for another tier, not compiled yet.
static func materials(tier: int) -> Array[Resource]:
	var out: Array[Resource] = []
	for f in bake_files(tier):
		out.append(load(f))
	return out


## Everything is read; what is left has no parts to count, so the line creeps on towards its end.
func settle() -> void:
	_stage = 5


## The court is there and warmed up: the sheet goes, and with it the hold on whatever the court did not take.
func leave(calm: bool) -> void:
	if _leaving:
		return
	_leaving = true
	progress = 1.0
	_held.clear()
	if calm or not is_inside_tree():
		queue_free()
		return
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_sheet, "modulate:a", 0.0, FADE_S).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(queue_free)


## The same order for a start without a title (captures, benchmarks, stills): compiles every shader and comes back when that is done.
static func compile_now(tier: int) -> void:
	if RenderingServer.get_rendering_device() == null:
		return
	var held: Array[Resource] = []
	for f in bake_files(tier):
		var m := load(f) as ShaderMaterial
		if m != null and m.shader != null:
			m.shader.get_rid()
			held.append(m)
	var flags: Array[int] = []
	for i in maxi(OS.get_processor_count(), 1) * 2:
		flags.append(WorkerThreadPool.add_task(OS.delay_msec.bind(1), true, "launch flag"))
	for id in flags:
		while not WorkerThreadPool.is_task_completed(id):
			OS.delay_msec(2)
		WorkerThreadPool.wait_for_task_completion(id)


## One material for every shader the court may use at this tier. A shader that comes in two or three weights is only needed in one.
static func bake_files(tier: int) -> PackedStringArray:
	var out := PackedStringArray()
	var used: Array = _list().get("shaders", [])
	var all := {}
	for f in ResourceLoader.list_directory(BAKE_DIR):
		if f.ends_with(".tres"):
			all[f.get_basename()] = true
	for n: String in all:
		var root := n.trim_suffix("_lite").trim_suffix("_low").trim_suffix("_mid")
		var weight := n.trim_prefix(root)
		var needed := used.is_empty() or n.begins_with("std_") or used.has(root)
		if weight == "_lite":
			needed = needed and tier < 1
		elif all.has(root + "_lite"):
			needed = needed and tier >= 1
		elif weight == "_low":
			needed = needed and tier == 0
		elif weight == "_mid":
			needed = needed and tier == 1
		elif all.has(root + "_low") or all.has(root + "_mid"):
			needed = needed and (tier == 2 or tier == 0 and not all.has(root + "_low"))
		if needed:
			out.append(BAKE_DIR + n + ".tres")
	return out


## Files a court needs ("arena/theme"), the heaviest first; for any but FIRST_COURT only what that one does not have.
## "" is what the start loads. Written by tests/ship/launch_assets.gd; one that is gone is skipped.
static func list_files(court: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	var j := _list()
	var courts: Variant = j.get("courts", {})
	var names := []
	if court in ["", FIRST_COURT] and j.get("files") is Array:
		names.append_array(j.files)
	if courts is Dictionary and (courts as Dictionary).get(court) is Array:
		names.append_array(courts[court])
	for f: Variant in names:
		if ResourceLoader.exists(String(f)):
			out.append(String(f))
	return out


static func _list() -> Dictionary:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST)) if FileAccess.file_exists(LIST) else null
	return j if j is Dictionary else {}


func _process(dt: float) -> void:
	_t += dt
	_step()
	_shown = maxf(_shown, lerpf(_shown, progress, 1.0 - exp(-10.0 * dt)))
	_line.modulate.a = move_toward(_line.modulate.a, 1.0 if _t > LINE_AFTER_S and not _leaving and not quiet else 0.0, dt / 0.4)
	if _line.modulate.a > 0.0:
		_line.queue_redraw()


## Low in the open part of the picture, where the court will be: a hair of bronze that fills from the left.
func _draw_line() -> void:
	draw_progress(_line, _shown)


## The line itself, `share` (0..1) of it filled, with a word over it if there is one.
static func draw_progress(ci: Control, share: float, word: String = "") -> void:
	var vp := ci.get_viewport()
	var u := UiScale.ui_unit(vp)
	var safe := UiScale.safe_rect(vp, 4.0 * u)
	var w := minf(40.0 * u, safe.size.x * 0.28)
	var h := maxf(1.0, roundf(0.22 * u))
	var at := Vector2(safe.end.x - w, safe.end.y - h).round()
	ci.draw_rect(Rect2(at, Vector2(w, h)), Color(UiStyle.INK, 0.14))
	ci.draw_rect(Rect2(at, Vector2(roundf(w * clampf(share, 0.0, 1.0)), h)), Color(UiStyle.BRONZE_HI, 0.9))
	if word != "":
		ci.draw_string(UiStyle.display_font(true, 2), at - Vector2(0, 1.6 * u), word, HORIZONTAL_ALIGNMENT_LEFT, w, UiStyle.type_px(UiStyle.T_CAPTION, u), Color(UiStyle.INK, 0.9))
