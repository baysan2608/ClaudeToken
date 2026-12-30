extends SceneTree
## Film strips of a court answering the fight (WorldForce): one push, a picture every few frames. Run with --fixed-fps 60.
##   tools/scripts/godot.sh --render --resolution 960x444 --fixed-fps 60 -s $PWD/tools/blender_env/force_strip.gd -- <outdir> <strip> [quality]
## The clock of the pushes is moved on by hand, as FxDirector does it.
const STRIPS := {      # court, theme, lens, target, field of view, where, air, water, radius, frames between two pictures
	"gust": ["lab", "dusk", Vector3(-4.4, 1.7, -10.6), Vector3(-7.4, 1.7, -16.0), 60.0, Vector3(-7.0, 1.2, -13.2), 0.9, 0.0, 6.5, 6],
	"cyclone": ["lab", "dusk", Vector3(-2.0, 1.8, -8.6), Vector3(-7.0, 1.4, -16.0), 62.0, Vector3(-6.0, 1.2, -12.0), 1.5, 0.0, 10.0, 8],
	"stone": ["lab", "dusk", Vector3(5.6, 1.9, 1.6), Vector3(10.0, -0.1, -1.4), 55.0, Vector3(9.6, 0.0, -1.0), 0.0, 1.2, 6.0, 8],
	"still": ["lab", "dusk", Vector3(-4.4, 1.7, -10.6), Vector3(-7.4, 1.7, -16.0), 60.0, Vector3(-7.0, 1.2, -13.2), 0.0, 0.0, 6.5, 6],
	"leaves": ["lab", "dusk", Vector3(11.0, 1.5, 12.0), Vector3(15.0, 0.0, 15.6), 55.0, Vector3(13.0, 0.6, 13.4), 1.2, 0.0, 6.0, 6]}
var _s: Array
var _cam := Camera3D.new()
var _view := ArenaView.new()
var _out := ""
var _nm := ""
var _f := -20
var _shot := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]
	_nm = a[1]
	_s = STRIPS[_nm]
	DirAccess.make_dir_recursive_absolute(_out)
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(_view)
	root.add_child(_cam)
	ArenaView._veiled = true      # no fade-in over the first pictures
	_view.theme = _s[1]
	_view.build(ArenaMap.make(_s[0]), int(a[2]) if a.size() > 2 else 2)
	_cam.near = 0.05
	_cam.far = 120.0
	_cam.fov = _s[4]
	_cam.look_at_from_position(_s[2], _s[3])
	_cam.current = true


func _process(dt: float) -> bool:
	_f += 1
	if _f == 0:
		WorldForce.push(_s[5], _s[6], _s[7], _s[8])
	WorldForce.advance(dt)
	if _f < 1 or _f % int(_s[9]) != 1:
		return false
	root.get_texture().get_image().save_png(_out.path_join("%s_%02d.png" % [_nm, _shot]))
	_shot += 1
	return _shot >= 9
