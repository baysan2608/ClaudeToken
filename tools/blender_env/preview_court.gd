extends SceneTree
## Renders the court alone (no fighters, no HUD) from a list of cameras in one run, with draw/primitive counts per view.
##   tools/scripts/godot.sh --render --resolution 1280x592 -s $PWD/tools/blender_env/preview_court.gd -- <outdir> [theme] [quality] [view,view..] [lab|cistern|kiln]
const VIEWS := {
	"spawn": [Vector3(0, 3.2, 12.3), Vector3(0, 1.6, 7), 62.0], "duel": [Vector3(2.5, 2.1, 6.5), Vector3(-0.5, 1.1, -3), 62.0],
	"north": [Vector3(-2, 1.7, -4), Vector3(1, 3.0, -16), 62.0], "west": [Vector3(3, 2.4, 1), Vector3(-10, 1.6, -1), 62.0],
	"pool": [Vector3(5.2, 2.0, 4.6), Vector3(11, 0.0, -1.5), 60.0], "spout": [Vector3(11.2, 1.5, 2.2), Vector3(16, 0.9, 0), 55.0],
	"terrace": [Vector3(-5.5, 2.2, 6.0), Vector3(1, 0.8, 13), 62.0], "south": [Vector3(0, 3.0, -9), Vector3(0, 1.8, 10), 62.0],
	"ledge": [Vector3(-6.5, 2.6, -6), Vector3(-13, 1.2, -13), 62.0], "vista_ne": [Vector3(-6, 1.9, 4), Vector3(9, 5.5, -16), 62.0],
	"vista_w": [Vector3(6, 1.9, 5), Vector3(-10, 4.6, 0), 62.0], "floor": [Vector3(1.8, 1.7, 3.4), Vector3(-0.6, 0, 0.2), 55.0],
	"wall": [Vector3(6.2, 1.6, -12.2), Vector3(4.6, 1.7, -16), 55.0], "top": [Vector3(0, 26, 0.1), Vector3(0, 0, 0), 66.0],
	"corner_se": [Vector3(14.5, 2.6, 14.5), Vector3(-2, 0.9, -2), 66.0], "plate": [Vector3(-5.2, 2.2, 3.6), Vector3(-9, 0, -1), 60.0],
	"base": [Vector3(-12.5, 1.5, 6), Vector3(-16, 0.1, 3), 50.0], "tree": [Vector3(0, 2.2, -7), Vector3(-6, 5, -18), 35.0], "flame": [Vector3(9, 2.5, -9), Vector3(13, 3.9, -13), 35.0],
	"roof": [Vector3(3, 2.4, 1), Vector3(-26, 7.6, 11.5), 6.0], "coping": [Vector3(3, 2.4, 1), Vector3(-16, 3.4, -6), 14.0],
	"rack": [Vector3(3.5, 1.5, 14.2), Vector3(5.6, 1.2, 16.4), 70.0], "poolside": [Vector3(6.4, 1.2, 1.5), Vector3(9.5, -0.3, -1), 55.0], "fall": [Vector3(13.4, 1.4, 1.3), Vector3(16, 0.8, 0), 50.0],
	"gate": [Vector3(0, 2.2, -7), Vector3(0.3, 2.7, -16), 16.0], "star": [Vector3(0.8, 1.7, 2.0), Vector3(0, 0, 0), 50.0], "pennant": [Vector3(0, 2.2, -7), Vector3(0, 5.3, -16), 34.0],
}
const CISTERN_VIEWS := {
	"spawn": [Vector3(0, 3.2, 12.3), Vector3(0, 1.6, 7), 62.0], "duel": [Vector3(2.6, 2.1, 9.2), Vector3(-0.5, 1.0, -3), 62.0],
	"north": [Vector3(-2.5, 1.7, -6), Vector3(1, 2.9, -16), 62.0], "south": [Vector3(2.5, 1.9, 5), Vector3(-1, 2.7, 16), 62.0],
	"west": [Vector3(1.5, 2.3, 0.4), Vector3(-14, 1.3, -1), 62.0], "east": [Vector3(4.2, 2.0, 0.6), Vector3(16, 1.4, 0), 62.0],
	"grate": [Vector3(3.4, 2.1, 3.4), Vector3(0, 0.1, 0), 55.0], "platform": [Vector3(-7.4, 2.0, 7.6), Vector3(-1.5, 0.3, 1.0), 62.0],
	"column": [Vector3(2.4, 1.6, 6.6), Vector3(4.4, 0.9, 3.6), 50.0], "cover": [Vector3(2.8, 1.7, 11), Vector3(5.2, 0.9, 7.8), 55.0],
	"ledge": [Vector3(6, 2.6, -6.5), Vector3(13.4, 1.2, -13.6), 62.0], "ledge_sw": [Vector3(-7, 2.6, 7), Vector3(-13.6, 1.2, 13.4), 62.0],
	"spout": [Vector3(10.8, 1.7, 2.4), Vector3(16, 1.0, 0), 58.0], "basin": [Vector3(-6.4, 1.7, 5.6), Vector3(-10, -0.1, 0.5), 60.0],
	"low": [Vector3(9.5, 0.9, 6.6), Vector3(-6, 0.7, -2), 62.0], "corner_se": [Vector3(14.5, 2.8, 14.5), Vector3(-2, 0.7, -2), 66.0],
	"top": [Vector3(0, 26, 0.1), Vector3(0, 0, 0), 66.0], "vista_n": [Vector3(-3, 1.9, 6), Vector3(5, 5.0, -16), 62.0],
	"vista_e": [Vector3(-8, 1.9, 6.4), Vector3(16, 5.0, 2), 62.0], "vista_s": [Vector3(2, 1.9, -7), Vector3(-3, 5.0, 16), 62.0], "vista_w": [Vector3(8, 1.9, -6.4), Vector3(-16, 5.0, 0), 62.0],
	"spawn_cam": [Vector3(0.35, 2.05, 11.2), Vector3(0, 1.0, 0), 62.0], "niche": [Vector3(2.4, 1.6, 6.6), Vector3(-6, 1.7, 16), 40.0],
	"wall12": [Vector3(4, 1.8, -3), Vector3(16, 1.5, -4), 62.0], "wall8": [Vector3(7.5, 1.8, -3.4), Vector3(16, 1.5, -4), 62.0], "wall6": [Vector3(10, 1.8, -3.7), Vector3(16, 1.5, -4), 62.0],
	"columns": [Vector3(0, 2.0, 10.4), Vector3(0, 0.9, 0), 62.0], "col_nw": [Vector3(-2.2, 1.6, -0.9), Vector3(-4.3, 0.9, -3.6), 50.0], "col_ne": [Vector3(2.2, 1.6, -0.9), Vector3(4.3, 0.9, -3.6), 50.0],
	"col_sw": [Vector3(-2.2, 1.6, 6.4), Vector3(-4.3, 0.9, 3.6), 50.0], "col_se": [Vector3(2.2, 1.6, 6.4), Vector3(4.3, 0.9, 3.6), 50.0], "flame": [Vector3(-9, 2.2, 1), Vector3(-15.6, 4.2, 7.4), 40.0],
	"coping": [Vector3(4.1, 2.25, 9.3), Vector3(5.6, 1.3, 7.2), 62.0], "arch": [Vector3(-5.5, 1.7, -11.6), Vector3(-6.5, 1.7, -16), 58.0], "floor": [Vector3(1.8, 1.7, 11.0), Vector3(-0.4, 0, 7.4), 55.0],
}
const KILN_VIEWS := {
	"spawn": [Vector3(0.35, 2.05, 11.2), Vector3(0, 1.0, 0), 62.0], "duel": [Vector3(2.4, 2.1, 8.4), Vector3(-0.6, 1.1, -3), 62.0],
	"north": [Vector3(-2.5, 1.7, -5), Vector3(1, 3.0, -16), 62.0], "south": [Vector3(2.5, 1.9, 5), Vector3(-1, 2.8, 16), 62.0],
	"west": [Vector3(1.5, 2.3, 1.4), Vector3(-14, 1.4, -1), 62.0], "east": [Vector3(-1.5, 2.2, 1.6), Vector3(16, 1.4, 0), 62.0],
	"ledge": [Vector3(-6.0, 1.9, 4.6), Vector3(-13, 0.8, 0), 62.0], "forge": [Vector3(8.0, 1.8, 3.2), Vector3(13.6, 0.9, 0), 58.0],
	"terrace": [Vector3(-1.0, 2.0, 5.4), Vector3(-5.0, 0.1, 0.5), 60.0], "plate": [Vector3(1.6, 2.1, 4.6), Vector3(6, 0, -0.6), 60.0],
	"mouth": [Vector3(-6.0, 1.6, -11.0), Vector3(-8, 1.2, -16), 50.0], "gate": [Vector3(1.4, 1.8, -10), Vector3(0.0, 1.8, -16), 60.0],
	"pots": [Vector3(-3.0, 1.6, -11.8), Vector3(-4, 1.4, -16), 55.0], "tools": [Vector3(4.6, 1.6, -11.8), Vector3(4, 1.4, -16), 55.0],
	"tiles": [Vector3(-4.6, 1.7, 12.4), Vector3(-6.2, 0.7, 8.9), 55.0], "shoulder": [Vector3(4.0, 1.6, 11.4), Vector3(6.2, 0.4, 8.3), 55.0],
	"pallet": [Vector3(8.0, 1.8, 13.6), Vector3(10.8, 0.1, 10.8), 55.0], "wood": [Vector3(-11.0, 1.6, -11.8), Vector3(-12, 1.2, -16), 55.0],
	"trough": [Vector3(-6.9, 1.6, 6.4), Vector3(-9.0, -0.1, 0.0), 58.0], "low": [Vector3(5.5, 0.9, 6.4), Vector3(-8, 1.0, -4), 62.0],
	"corner_se": [Vector3(14.5, 2.8, 14.5), Vector3(-2, 0.9, -2), 66.0], "top": [Vector3(0, 26, 0.1), Vector3(0, 0, 0), 66.0],
	"vista_n": [Vector3(-1, 1.9, 6), Vector3(3, 5.6, -16), 62.0], "vista_w": [Vector3(8, 1.9, 4.4), Vector3(-16, 5.4, -1), 62.0],
	"vista_e": [Vector3(-8, 1.9, 5.4), Vector3(16, 5.0, 0), 62.0], "vista_s": [Vector3(2, 1.9, -7), Vector3(-3, 5.0, 16), 62.0],
	"floor": [Vector3(1.8, 1.7, 3.4), Vector3(-0.4, 0, 0.2), 55.0],
	"plate_s": [Vector3(5.2, 2.6, 9.5), Vector3(5.2, 0, 0), 50.0], "plate_n": [Vector3(5.2, 2.6, -9.5), Vector3(5.2, 0, 0), 50.0],
	"plate_w": [Vector3(-4.6, 2.6, 0.3), Vector3(5.2, 0, 0), 50.0], "plate_e": [Vector3(12.6, 2.6, 3.4), Vector3(5.2, 0, 0), 50.0],
	"gate_n": [Vector3(0.6, 1.7, -12.6), Vector3(0, 0.4, -16), 55.0], "gate_s": [Vector3(-0.8, 1.7, 9.0), Vector3(0, 0.6, 16), 40.0],
	"corner_nw": [Vector3(-10.5, 1.8, -10.5), Vector3(-16, 0.8, -16), 60.0], "corner_ne": [Vector3(10.5, 1.8, -8.5), Vector3(16, 0.8, -16), 60.0],
	"corner_sw": [Vector3(-10.5, 1.8, 10.5), Vector3(-16, 0.8, 16), 60.0], "corner_s_e": [Vector3(10.5, 1.8, 10.5), Vector3(16, 0.8, 16), 60.0],
}
var _views: Dictionary = VIEWS
var _arena := "lab"
var _cam := Camera3D.new()
var _view := ArenaView.new()
var _names: Array = []
var _i := -1
var _wait := 14
var _out := ""


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]
	if a.size() > 1:
		_view.theme = a[1]
	var q := int(a[2]) if a.size() > 2 else 2
	if a.size() > 4:
		_arena = a[4]
		_views = {"cistern": CISTERN_VIEWS, "kiln": KILN_VIEWS}.get(_arena, VIEWS)
	_names = Array(a[3].split(",")) if a.size() > 3 and a[3] != "all" else _views.keys()
	DirAccess.make_dir_recursive_absolute(_out)
	_cam.near = 0.05
	_cam.far = 120.0
	root.msaa_3d = Viewport.MSAA_4X      # 2 samples look like none on the software renderer
	root.add_child(_view)
	root.add_child(_cam)
	for k in 3:
		var t := Time.get_ticks_usec()
		_view.build(ArenaMap.make(_arena), q)
		print("[build %d] %.2f ms" % [k, (Time.get_ticks_usec() - t) / 1000.0])
	# a full teardown with warm resource caches: what switching theme or arena costs
	var t2 := Time.get_ticks_usec()
	_view._key = ""
	_view.build(ArenaMap.make(_arena), q)
	print("[rebuild, warm cache] %.2f ms" % ((Time.get_ticks_usec() - t2) / 1000.0))
	_next()


func _next() -> void:
	_i += 1
	if _i < _names.size():
		var v: Array = _views[_names[_i]]
		_cam.fov = v[2]
		_cam.look_at_from_position(v[0], v[1], Vector3.UP if absf((v[1] - v[0]).normalized().y) < 0.95 else Vector3.FORWARD)
		_cam.current = true


func _process(_dt: float) -> bool:
	_wait -= 1
	if _wait > 0:
		return false
	var nm: String = _names[_i]
	root.get_texture().get_image().save_jpg(_out.path_join(nm + ".jpg"), 0.9)
	print("[view] %-10s draws %3d  prims %6d  tex %.1f MB" % [nm, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])
	_next()
	_wait = 3
	return _i >= _names.size()
