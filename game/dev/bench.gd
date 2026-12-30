extends SceneTree
## What the main thread costs per frame, system by system, over a whole duel (docs/PERF.md):
##   tools/scripts/godot.sh --headless -s res://dev/bench.gd [-- --runs=7 --seconds=75 --duel=duel_tide@2 --csv=<file>]
## Both fighters are played by the game (rival AI, ScriptedPlayer), with HUD, touch controls, effects, camera and sound;
## a robot thumb works the stick and the buttons so the touch controls draw what they would for a player.
##
## The same seeded duel is played in `runs` processes, frame for frame. What the game does in a frame it does in every run,
## in the same system; what other programs did to a run hits another frame or another system each time. So a system counts
## with its fastest run, and a frame is a spike of the game only as far as the systems' fastest runs add up to one
## ("repeats"). What the fastest whole run took on top is shown beside it ("besides"), with the time the main thread was
## ready to run but had no core ("no core", Linux only): a frame somebody else interrupted. The dummy renderer draws
## nothing: this is the script and scene cost, without the GPU driver's share.
## --functions (with Godot's own -d before the --): one run, and the script functions that took the longest by themselves instead of the table. The
## profiler slows everything down: compare its lines with each other, not with the table.
##   tools/scripts/godot.sh --headless -d --fixed-fps 60 -s res://dev/bench.gd -- --functions --seconds=40 --duel=duel_tide@2 [--at=20.80,24.15]
## With --at only these frames (as the list of worst frames names them), each by itself.
## "deferred" is what the engine calls at the end of a frame: transform flushes, layout, bones without a script.

const SKIP_S := 1.0              # the first second is loading
const FRAME_BUDGET := {"mean": 5.0, "p99": 9.0, "max": 16.0}      # ms, docs/PERF.md
const SPIKE_MS := 8.0            # half a frame: worth a look
const NOT_THE_GAME := [&"stand-in player", &"wait for mix"]      # (the second only without a display: AudioDirector._outruns_mix)

var g: Game
var out := ""                    # this process is one run: write the frames here
var runs := 7
var seconds := 75.0
var duel := "duel_tide@2"
var csv := ""
var functions := false         # list them
var at_frames: PackedInt32Array = []
var _n := 0
var _names: Array[StringName] = []
var _rows: Array[PackedInt32Array] = []       # per frame: microseconds by system
var _what: PackedStringArray = []             # per frame: what happened
var _made: PackedInt32Array = []              # per frame: objects created
var _waits: PackedInt32Array = []             # per frame: microseconds without a core
var _wait0 := 0
var _serial := 0
var _drawing := &""          # "hud" or "touch" while an item of theirs draws itself
var _phase := ""
var _thumb := -1


## Charges the time since the last border to one system when the engine reaches it in the tree.
class Border extends Node:
	var what: StringName

	func _init(w: StringName, order: int) -> void:
		what = w
		process_priority = order
		process_physics_priority = order
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_dt: float) -> void:
		Probe.lap(what)

	func _physics_process(_dt: float) -> void:
		Probe.lap(what)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		match kv[0]:
			"runs": runs = maxi(1, int(kv[1]))
			"seconds": seconds = float(kv[1])
			"duel": duel = kv[1]
			"csv": csv = kv[1]
			"one": out = kv[1]
			"functions": functions = true
			"at":
				for t in kv[1].split(","):
					at_frames.append(roundi(float(t) * 60.0))
	if out == "" and not functions:
		_all_runs.call_deferred()
		return
	seed(1)
	Haptics.hardware_enabled = false
	g = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	_play.call_deferred()


# ------------------------------------------------------------------ one run

func _play() -> void:
	for i in 12:
		await process_frame          # the effects' warm-up
	if g.title != null:
		g.title.get_parent().queue_free()
		g.title = null
		g._begin_play(duel)
	g.progress = Progression.scratch()
	g._seed = 7
	g._auto_quality = false
	g.settings.coach_hints = false
	g.hub.force_touch_ui = true
	g.hub._touch_wanted = true
	g.hub.controls_visible = true
	g.activity.demo_skill = 0.75
	seed(1)
	g.load_scenario(duel)
	await process_frame
	_put_borders()
	physics_frame.connect(_frame_begins)
	if functions and at_frames.is_empty():
		EngineDebugger.profiler_enable(&"scripts", true)


func _put_borders() -> void:
	var by := {"AudioDirector": &"audio", "ArenaView": &"arena", "BodyViews": &"effects", "CameraRig": &"camera", "HandedCamera": &"camera",
		"FxDirector": &"effects", "PlayerInputHub": &"touch", "FighterView": &"fighters", "DevTools": &"lab"}
	for c in g.get_children():
		var s := c.get_script() as Script
		var what: StringName = by.get(String(s.get_global_name()) if s != null else "", &"hud")
		var b := Border.new(what, 0)
		g.add_child(b)
		g.move_child(b, c.get_index() + 1)
	root.add_child(Border.new(&"other", 1000))
	# What draws or poses at the end of the frame names itself.
	_watch(g)


func _watch(n: Node) -> void:
	if n is CanvasItem:
		var what := &"touch" if g.hub.is_ancestor_of(n) else &"hud"
		(n as CanvasItem).draw.connect(_drawn.bind(what))
	elif n is Skeleton3D:
		(n as Skeleton3D).skeleton_updated.connect(func() -> void: _drawn(&"", &"fighters"))
	for c in n.get_children():
		_watch(c)


## The engine sends `draw` BEFORE the script's own _draw(), so the time since the last border belongs to the item before this one
## (to `idle` if none was being drawn; a skeleton posed right after an item is charged to that item).
func _drawn(what: StringName, idle: StringName = &"deferred") -> void:
	Probe.lap(_drawing if _drawing != &"" else idle)
	_drawing = what


## The end of one frame is the start of the next: without a display nothing waits in between (--fixed-fps).
func _frame_begins() -> void:
	if Probe.on:
		_frame_ends()
	Probe.on = false
	if at_frames.has(_n - 1):
		EngineDebugger.profiler_enable(&"scripts", false)
	if at_frames.has(_n):
		print("[bench] functions of the frame at %.2f s" % (_n / 60.0))
		EngineDebugger.profiler_enable(&"scripts", true)
	_robot_thumb()
	Probe.on = true
	Probe.take()
	_serial = _object_serial()
	_wait0 = _waited()
	Probe.skip()


func _frame_ends() -> void:
	_drawn(&"")
	_waits.append(_waited() - _wait0)
	var made := _object_serial() - _serial
	var got := Probe.take()
	var row := PackedInt32Array()
	for k: StringName in got:
		if not _names.has(k):
			_names.append(k)
	row.resize(_names.size())
	for i in _names.size():
		row[i] = got.get(_names[i], 0)
	_rows.append(row)
	_made.append(made)
	var d := g.activity.duel
	var now := "%s%d" % [d.phase, d.round_no] if d != null else "-"
	_what.append(("%s -> %s " % [_phase, now] if now != _phase else now + " ") + _events())
	_phase = now
	_n += 1
	if _n >= int(seconds * 60.0):
		if functions and at_frames.is_empty():
			EngineDebugger.profiler_enable(&"scripts", false)
		elif not functions:
			_write()
		physics_frame.disconnect(_frame_begins)
		quit()


## What the fighters and the bodies are doing in this frame, for the list of worst frames.
func _events() -> String:
	var s := PackedStringArray()
	for a in g.world.actors:
		if a.action != null:
			s.append("%s:%s/%s" % [a.name, a.action.id, a.action.phase_name()])
	s.append("%d bodies" % g.world.alive_count())
	return " ".join(s)


## Objects get ever growing serial numbers: two samples tell how many were made in between.
static func _object_serial() -> int:
	return (RefCounted.new().get_instance_id() & 0x7FFFFFFFFFFFFFFF) >> 24


## Microseconds this thread has spent ready to run, waiting for a core (0 where the system does not tell).
static func _waited() -> int:
	var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ) if OS.get_name() == "Linux" else null
	return f.get_line().get_slice(" ", 1).to_int() / 1000 if f != null else 0


## The stick is always being moved a little; every half second a button is pressed.
func _robot_thumb() -> void:
	var l := g.hub.touch.get_layout()
	var vp := l.viewport_size
	var at := Vector2(vp.x * 0.16, vp.y * 0.72)
	if _thumb < 0:
		_touch(0, at, true)
		_thumb = 0
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = at + Vector2.from_angle(_n * 0.03) * 60.0
	e.relative = Vector2(1, 1)
	g.hub.touch._input(e)
	if _n % 30 == 0 or _n % 30 == 9:
		var id := [TouchLayout.Id.ATTACK, TouchLayout.Id.GUARD, TouchLayout.Id.TECH, TouchLayout.Id.EVADE][(_n / 30) % 4] as int
		_touch(1, l.centers[id], _n % 30 == 0)


func _touch(i: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at
	e.pressed = down
	g.hub.touch._input(e)


func _write() -> void:
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_var({"names": _names, "rows": _rows, "what": _what, "made": _made, "waits": _waits,
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT)})


# ------------------------------------------------------------------ all runs together

func _all_runs() -> void:
	var data: Array[Dictionary] = []
	for i in runs:
		var path := OS.get_user_data_dir().path_join("bench_%d_%d.bin" % [OS.get_process_id(), i])
		var said := []
		OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--fixed-fps", "60", "-s", "res://dev/bench.gd",
			"--", "--one=" + path, "--seconds=%f" % seconds, "--duel=" + duel], said, true)
		if not FileAccess.file_exists(path):
			printerr("run %d failed:\n%s" % [i, "".join(said)])
			quit(1)
			return
		if "SCRIPT ERROR" in String(said[0]):
			printerr("".join(said))
		data.append(FileAccess.open(path, FileAccess.READ).get_var())
		DirAccess.remove_absolute(path)
	_report(data)
	quit()


func _report(data: Array[Dictionary]) -> void:
	var n: int = data[0].rows.size()
	for d in data:
		if d.what != data[0].what:
			print("note: the runs differ (%d frames alike); worst frames may be blurred" % _alike(d.what, data[0].what))
			break
	var names: Array[StringName] = []
	for d in data:
		for k: StringName in d.names:
			if not names.has(k) and not NOT_THE_GAME.has(k):
				names.append(k)
	var fastest := PackedFloat64Array()      # per frame: the whole frame in its fastest run
	var waited := PackedFloat64Array()       # ... and how long that run had no core
	var over_in: PackedInt32Array = []       # ... and in how many runs it took longer than SPIKE_MS
	var hurt := 0.0                          # everything beyond that, over all runs, and how much of it was waiting
	var hurt_waiting := 0.0
	var hurt_frames := 0
	var repeats := PackedFloat64Array()      # per frame: the systems' fastest runs added up
	var by := {}
	for k in names:
		by[k] = PackedFloat64Array()
	var from := int(SKIP_S * 60.0)
	for i in n:
		var best := INF
		var best_wait := 0.0
		var over := 0
		var row := {}
		for d in data:
			var sum := 0.0
			for k in names:
				var at: int = d.names.find(k)
				var v: float = d.rows[i][at] / 1000.0 if at >= 0 and at < d.rows[i].size() else 0.0
				sum += v
				row[k] = minf(row.get(k, INF), v)
			var wait: float = d.waits[i] / 1000.0
			if sum < best:
				best = sum
				best_wait = wait
			if sum > SPIKE_MS and i >= from:
				over += 1
				hurt += sum
				hurt_waiting += minf(wait, sum)
		fastest.append(best)
		waited.append(best_wait)
		over_in.append(over)
		hurt_frames += int(over > 0)
		var every := 0.0
		for k in names:
			by[k].append(row[k])
			every += row[k]
		repeats.append(every)
	print("%s, %.0f s, %d runs: ms per frame on the main thread" % [duel, seconds, data.size()])
	print("  %-13s %7s %7s %7s %7s" % ["system", "mean", "p95", "p99", "max"])
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return _mean(by[a], from) > _mean(by[b], from))
	for k in names:
		_line(k, by[k], from)
	_line(&"all, repeats", repeats, from)
	_line(&"fastest run", fastest, from)
	var made: PackedInt32Array = data[0].made
	var sum_made := 0
	for i in range(from, n):
		sum_made += made[i]
	var all := fastest.slice(from)
	all.sort()
	var worst := 0.0
	for i in range(from, n):
		worst = maxf(worst, repeats[i])
	# Mean and p99 include whatever else ran on this machine; the spike is the game's own.
	var got := {"mean": _mean(fastest, from), "p99": all[int(0.99 * (all.size() - 1))], "max": worst}
	var missed: Array = FRAME_BUDGET.keys().filter(func(k: String) -> bool: return got[k] > FRAME_BUDGET[k])
	print("  budget: mean %.0f, p99 %.0f, no frame that repeats over %.0f ms: %s" % [FRAME_BUDGET.mean, FRAME_BUDGET.p99, FRAME_BUDGET.max, "kept" if missed.is_empty() else "MISSED (%s)" % ", ".join(missed)])
	print("  objects made per frame: %.0f; at the end %d objects, %d nodes" % [sum_made / float(n - from), data[0].objects, data[0].nodes])
	var order := range(from, n)
	order.sort_custom(func(a: int, b: int) -> bool: return repeats[a] > repeats[b])
	print("  worst frames that repeat (ms):")
	print("    %8s %7s %8s %8s   %s" % ["at", "repeats", "besides", "no core", "runs over %.0f ms" % SPIKE_MS])
	for i: int in order.slice(0, 12):
		var top := names.duplicate()
		top.sort_custom(func(a: StringName, b: StringName) -> bool: return by[a][i] > by[b][i])
		var parts := PackedStringArray()
		for k: StringName in top.slice(0, 3):
			parts.append("%s %.1f" % [k, by[k][i]])
		print("    %6.2f s %7.1f %8.1f %8.1f   %d of %d   %-46s %s" % [i / 60.0, repeats[i], fastest[i] - repeats[i], waited[i], over_in[i], data.size(), ", ".join(parts), data[0].what[i]])
	var real := 0
	for i in range(from, n):
		real += int(repeats[i] > SPIKE_MS)
	print("  %d frames took over %.0f ms in some run; %d of them repeat, the rest did not come back at the same frame of the same duel%s" % [hurt_frames, SPIKE_MS, real,
		" (waiting for a core explains %.0f%% of the time of all such frames)" % (100.0 * hurt_waiting / hurt) if hurt_waiting > 0.0 else ""])
	if csv != "":
		var f := FileAccess.open(csv, FileAccess.WRITE)
		f.store_line("frame,repeats,fastest,no core," + ",".join(names) + ",what")
		for i in n:
			var cells := PackedStringArray([str(i), "%.3f" % repeats[i], "%.3f" % fastest[i], "%.3f" % waited[i]])
			for k in names:
				cells.append("%.3f" % by[k][i])
			f.store_line(",".join(cells) + "," + String(data[0].what[i]))


static func _alike(a: PackedStringArray, b: PackedStringArray) -> int:
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return mini(a.size(), b.size())


static func _mean(v: PackedFloat64Array, from: int) -> float:
	var s := 0.0
	for i in range(from, v.size()):
		s += v[i]
	return s / maxf(1.0, v.size() - from)


static func _line(what: StringName, v: PackedFloat64Array, from: int) -> void:
	var s := v.slice(from)
	s.sort()
	var n := s.size()
	print("  %-13s %7.2f %7.2f %7.2f %7.2f" % [what, _mean(v, from), s[int(0.95 * (n - 1))], s[int(0.99 * (n - 1))], s[n - 1]])
