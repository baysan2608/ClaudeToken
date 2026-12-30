extends "res://tests/vfx/vfx_stage.gd"
## The small things in the walls of a court (LooseField) in the real court: whole, rocked, tipped, burst and as they stay, and the lanterns.
##   tools/scripts/godot.sh --render --fixed-fps 60 --resolution 960x444 -s res://tests/vfx/loose_stage.gd -- --scenario=spar --out=/abs/dir
##     [--arena=lab|cistern|kiln] [--theme=...] [--quality=0|1|2] [--spots=0,1: which groups, see SPOTS] [--views=game,close,near]
##     [--show=whole,rock,gust,tip,burst,end,lamp,rest]
## Every picture says how many draws and triangles it has more than the first one (whole). rest: only counts, whole, from the four middles of the court.

const DRAWS := 4
const MORE := 5000
## side, u of the middle of the group, y of the blow
const SPOTS := {"lab": [[0, -12.0, 0.9], [2, 4.0, 1.2], [1, 4.0, 1.0], [3, 12.0, 1.7]], "cistern": [[2, -12.0, 1.0], [1, -9.7, 1.0]], "kiln": [[0, -4.0, 1.3], [0, 12.0, 0.9], [2, 4.0, 2.05], [1, -8.0, 0.8]]}

var _first := Vector2i.ZERO
var _most := Vector2i.ZERO
var _group: Array = []
var _where: Array[Vector3] = []


func _initialize() -> void:
	var s := GameSettings.current()
	s.court = _arg("arena", "lab")
	s.light = _arg("theme", ArenaView.themes_for(s.court)[0])
	super()


func _cues() -> void:
	g.ai = null
	var l := g.arena_view.loose
	l.heard = func(nm: String, _at: Vector3, db: float, _p: float) -> void: print("    hears %s %.0f dB" % [nm, db])
	var fx: FxDirector = g.fx
	fx._loose_field()
	for si in _arg("spots", "0").split(","):
		_group = SPOTS[g.world.arena.id][int(si)]
		var side: int = _group[0]
		_where = [l.world_of(side, Vector3(_group[1] + 0.5, 0.0, -6.2)), l.world_of(side, Vector3(_group[1] + 2.3, 0.0, -1.5))]
		_first = Vector2i.ZERO
		await _wait(150)
		var at := l.world_of(side, Vector3(_group[1], _group[2], -0.1))
		for what in _arg("show", "whole,burst,end").split(","):
			var nm := "%s_%s" % [si, what]
			match what:
				"whole", "end":
					await _wait(1 if what == "whole" else 170)
					_views(nm)
				"rock":
					l.blow(at, 0.36, 1.6)
					await _wait(9)
					_views(nm)
					await _wait(110)
				"gust":
					l.gust(at + LooseField.WALL_W[side] * -2.5, LooseField.WALL_W[side], 1.0, 6.0)
					await _wait(40)
					_views(nm)
					await _wait(170)
				"tip":
					l.blow(at, 0.85, 1.6)
					for f: int in [14, 16, 30]:
						await _wait(f)
						_views("%s_%d" % [nm, f])
				"burst":
					l.blow(at, 1.6, 1.4, LooseField.WALL_W[side])
					var t := 0
					for f: int in [4, 10, 22, 45]:
						await _wait(f - t)
						t = f
						_views("%s_%02d" % [nm, f])
				"lamp":
					var best: LooseField.Lamp = null
					for q in l.lamps:
						if best == null or q.pane().distance_to(at) < best.pane().distance_to(at):
							best = q
					_group = [side, l.wall_of(side, best.pane()).x, best.pane().y]
					_views(nm + "_0")
					l.blow(best.pane() + Vector3(0.12, 0, 0.12), 1.0, 0.8)
					for f: int in [14, 20, 200, 60]:
						await _wait(f)
						_views("%s_%d" % [nm, f])
				"rest":
					for k in 4:
						_group = [k, 0.0, 1.2]
						_views("%s_%d" % [nm, k])
	print("most in any picture: draws %+d, triangles %+d%s" % [_most.x, _most.y, "  OVER" if _most.x > DRAWS or _most.y > MORE else ""])


func _wait(frames: int) -> void:
	for i in frames:
		for x: Array in [[g.player, _where[0], _where[1]], [g.opponent, _where[1], _where[0]]]:
			var ac: ActorState = x[0]
			if ac != null:
				ac.pos = Vector3(x[1].x, g.world.arena.ground_height(x[1].x, x[1].z, 0.5), x[1].z)
				ac.vel = Vector3.ZERO
				ac.facing = atan2(x[2].x - x[1].x, x[2].z - x[1].z)
		await physics_frame
		await process_frame


func _views(nm: String) -> void:
	var l := g.arena_view.loose
	var cam := root.get_camera_3d()
	var was := cam.global_transform
	for v in _arg("views", "game,close").split(","):
		if v != "game":
			var at := l.world_of(_group[0], Vector3(_group[1], maxf(_group[2] * 0.9, 0.7), 0.2))
			var eye := l.world_of(_group[0], Vector3(_group[1] + 0.8, maxf(_group[2], 1.5), -2.6 if v == "close" else -1.4) if v != "wide" else Vector3(_group[1], 2.2, -14.0))
			cam.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP)
		cam.force_update_transform()
		_still("%s_%s" % [nm, v])
		var now := Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		if v == "game":
			if _first == Vector2i.ZERO:
				_first = now
			now -= _first
			_most = _most.max(now)
			print("  more: draws %+d, triangles %+d" % [now.x, now.y])
	cam.global_transform = was
	cam.force_update_transform()
