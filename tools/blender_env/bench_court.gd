extends SceneTree
## Repeatable fragment-cost test of the court: fixed cameras, fixed size, one material at a time.
##
##   tools/scripts/godot.sh --render --resolution 1280x592 -s $PWD/tools/blender_env/bench_court.gd -- [lab|cistern] [dusk|storm] [quality] [rounds]
##
## Every surface is first given a flat shader ("flat"). Then one group after the other gets its real material back; the group's cost is
## the time that adds. "all" is the full court. The groups are visited in turn, round after round, and the median is reported, so slow
## drift hits all of them alike. On Linux (software renderer) the unit is processor time per frame, which other programs hardly disturb;
## elsewhere it is GPU time. Compare ratios between runs on the same machine, never the times.
## To compare against an older commit: git archive <commit> game tools | tar -x -C build/scratch/old, import it there with
## tools/scripts/godot.sh --headless --import, and run this file with that checkout's godot.sh.

const VIEWS := {
	"duel": [Vector3(2.5, 2.1, 6.6), Vector3(-1.0, 0.9, -4.0), 62.0],
	"wall": [Vector3(9.5, 1.8, -9.0), Vector3(4.5, 1.6, -16.0), 62.0],
	"wide": [Vector3(0.0, 3.2, 12.3), Vector3(0.0, 1.6, 7.0), 62.0],
	"west": [Vector3(3.0, 2.4, 1.0), Vector3(-16.0, 1.6, -2.0), 62.0],
}
const GROUPS := {
	"floor": ["floor"], "walls": ["drywall", "ashlar", "dressed", "basalt", "clay", "paving", "wood"], "metal": ["bronze", "plate", "grate"],
	"far": ["farwall", "farplain", "fartrim"], "leaves": ["foliage", "cloth"], "pool": ["basin", "PoolWater", "flow"], "sky": ["SkyDome"],
}
const FRAMES := 4
const FLAT := "shader_type spatial;\nrender_mode unshaded, fog_disabled, shadows_disabled;\nvoid fragment() { ALBEDO = vec3(0.4); }"

var _view: Node3D
var _cam := Camera3D.new()
var _own := {}        # mesh -> its real material
var _group := {}      # mesh -> group
var _flat := ShaderMaterial.new()
var _jobs: Array = []
var _times := {}
var _left := 0
var _wait := 0
var _start := 0.0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var arena := a[0] if a.size() > 0 else "lab"
	var q := int(a[2]) if a.size() > 2 else 2
	_view = load("res://presentation/arena_view.gd").new()
	_view.theme = a[1] if a.size() > 1 else "dusk"
	_cam.far = 120.0
	_cam.current = true
	root.add_child(_view)
	root.add_child(_cam)
	_view.build(ArenaMap.make(arena), q)
	root.msaa_3d = Viewport.MSAA_DISABLED
	_view.env.environment.glow_enabled = false
	for d: Node3D in _view._drift:
		d.visible = false
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	_flat.shader = Shader.new()
	_flat.shader.code = FLAT
	_collect(_view)
	for r in (int(a[3]) if a.size() > 3 else 5):
		for v: String in VIEWS:
			for g: String in ["flat"] + GROUPS.keys() + ["all"]:
				_jobs.append([v, g])
	print("[bench] %s %s quality %d %s" % [arena, _view.theme, q, root.size])


func _collect(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D and c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			c.visible = false      # the lookups are measured, drawing the shadow map is not
		elif c is MeshInstance3D:
			var key := String(c.name)
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for g: String in GROUPS:
				for s: String in GROUPS[g]:
					if key == s or key.ends_with("__" + s):
						_own[c] = c.material_override
						_group[c] = g
		_collect(c)


func _process(_dt: float) -> bool:
	if _wait > 0:
		_wait -= 1
		_start = _cpu_ms()
		return false
	if _left > 0:
		_left -= 1
		if OS.get_name() != "Linux":
			_start -= RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		if _left > 0:
			return false
		var k := "%s/%s" % _jobs[0]
		if not _times.has(k):
			_times[k] = []
		_times[k].append((_cpu_ms() - _start) / FRAMES)
		_jobs.pop_front()
	if _jobs.is_empty():
		_report()
		return true
	var v: Array = VIEWS[_jobs[0][0]]
	_cam.look_at_from_position(v[0], v[1])
	_cam.fov = v[2]
	for m: MeshInstance3D in _own:
		m.material_override = _own[m] if _jobs[0][1] in ["all", _group[m]] else _flat
	_wait = 2
	_left = FRAMES
	return false


## Processor time this program has used so far, ms (0 where /proc does not exist).
func _cpu_ms() -> float:
	if OS.get_name() != "Linux":
		return 0.0
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	var w := f.get_line().get_slice(") ", 1).split(" ")
	return (float(w[11]) + float(w[12])) * 10.0


func _report() -> void:
	var sum := {}
	for v: String in VIEWS:
		var line := "%-5s" % v
		var flat := _median(_times[v + "/flat"])
		for g: String in GROUPS.keys() + ["all"]:
			var ms := maxf(_median(_times["%s/%s" % [v, g]]) - flat, 0.0)
			sum[g] = float(sum.get(g, 0.0)) + ms
			line += "  %s %6.1f" % [g, ms]
		print(line + "  (flat %.2f)" % flat)
	var total := "sum  "
	for g: String in sum:
		total += "  %s %6.1f" % [g, sum[g]]
	print(total + "   floor+walls %.1f" % (sum.floor + sum.walls))


func _median(a: Array) -> float:
	var b := a.duplicate()
	b.sort()
	return b[b.size() / 2]
