extends "res://tests/vfx/vfx_stage.gd"
## Every piece of cover that breaks, in every state, in the real court: by the game's own lens (the player before it, the rival behind it), from close by
## and from the side. The rules do the breaking (Cover.struck), the pictures follow as in a fight.
##   tools/scripts/godot.sh --render --fixed-fps 60 --resolution 960x444 -s res://tests/vfx/ruin_stage.gd -- --scenario=spar --out=/abs/dir
##     [--arena=lab|cistern|kiln] [--theme=dusk|morning|storm|night] [--quality=0|1|2] [--piece=0] [--from=1|-1: the side the player stands on]
##     [--show=whole,hit,cracked,stump,break,taken,warm,film] [--views=game,close,side,back]
## break: 0.1, 0.3, 0.6 and 1.2 s after the blow; film: --fps stills a second from 0.3 s before the blow (24), --secs of it (2).
## taken: a stone is taken up, warm: and heated until it is drawn by itself; the mean colour of it is printed for each picture. With the view "game" every
## picture is also counted against the first one: at most MORE triangles and DRAWS more ("OVER" when not).

const VIEWS := {"game": Vector3.ZERO, "close": Vector3(0.9, 1.55, 2.7), "side": Vector3(3.2, 1.2, 0.5), "back": Vector3(-1.6, 1.7, -3.4), "top": Vector3(0.4, 2.6, 1.5)}
const APART := 4.6                   # m from the cover to the player
const BEHIND := 1.35                 # m from its face to the rival

const MORE := 9000
const DRAWS := 4

var _first := Vector2i.ZERO          # draws and primitives of the first picture
var _most := Vector2i.ZERO           # ... most that any picture has had more than that
var _i := 0
var _side := 1.0
var _spots: Array[Vector3] = []


func _initialize() -> void:
	var s := GameSettings.current()          # free practice in the court that is asked for
	s.court = _arg("arena", "lab")
	s.light = _arg("theme", ArenaView.themes_for(s.court)[0])
	super()


func _cues() -> void:
	var a := g.world.arena
	_i = a.cover[int(_arg("piece", "0"))]
	_side = float(_arg("from", "1"))
	g.ai = null
	var s: Dictionary = a.solids[_i]
	var mid: Vector3 = (s.min + s.max) * 0.5
	_spots = [Vector3(mid.x + 0.25, 0, mid.z + _side * ((s.max.z - s.min.z) * 0.5 + APART)), Vector3(mid.x, 0, mid.z - _side * ((s.max.z - s.min.z) * 0.5 + BEHIND))]
	for i in 150:
		_stand()
		await physics_frame
	var shows := _arg("show", "whole,cracked,stump").split(",")
	for what in shows:
		match what:
			"whole":
				await _wait(2)
				_views(what)
			"hit":
				_strike(0.2)
				await _wait(6)
				_views("hit_0.1")
				await _wait(90)
				_views(what)
			"cracked":
				_strike(0.42 - float(s.wear))
				await _wait(120)
				_views(what)
			"worn":
				_strike(0.9 - float(s.wear))
				await _wait(120)
				_views(what)
			"stump":
				if int(s.stage) < 2:
					_strike(1.0)
				await _wait(150)
				_views(what)
			"break":
				_strike(1.0)
				var t := 0
				for at: int in [6, 18, 36, 72]:
					await _wait(at - t)
					t = at
					_views("break_%.1f" % (at / 60.0))
			"taken":      # the stone in front is taken up: the last picture of the part, the first of the stone, then on its way
				var front: MatBody = null
				for b in g.world.bodies:
					if g.arena_view.ruins.keeps(b.id) and (front == null or b.pos.z * _side > front.pos.z * _side):
						front = b
				var r := g.arena_view.ruins
				var part: Array = r._kept[front.id]
				_views("taken_0", part)
				front.controller = g.player.id
				await _wait(2)
				_views("taken_1", part)
				await _wait(16)
				_views("taken_2", part)
				if shows.has("warm"):
					front.temp = 280.0
					await _wait(1)
					_views("warm_0", part)
					await _wait(6)
					_views("warm_1", part)
					await _wait(40)
					_views("warm_2", part)
			"film":
				var fps := int(_arg("fps", "24"))
				var n := int(float(_arg("secs", "2")) * fps)
				var done := 0
				var frame := 0
				for k in n:
					while done < int(k * 60.0 / fps):
						if done == 18:
							_strike(1.0)
						await _wait(1)
						done += 1
					frame += 1
					_views("film_%03d" % frame)
	print("most in any picture: draws %+d, triangles %+d%s" % [_most.x, _most.y, "  OVER" if _most.x > DRAWS or _most.y > MORE else ""])


func _strike(share: float) -> void:
	var s: Dictionary = g.world.arena.solids[_i]
	var face: float = s.max.z if _side > 0.0 else s.min.z
	Cover.struck(g.world, Vector3((s.min.x + s.max.x) * 0.5 + 0.15, 1.12, face + _side * 0.1), 0.2, Vector3(0.05, 0, -_side), share * Cover.BEARS, 1)


func _wait(frames: int) -> void:
	for i in frames:
		_stand()
		await physics_frame
	await process_frame


func _stand() -> void:
	for x: Array in [[g.player, _spots[0], _spots[1]], [g.opponent, _spots[1], _spots[0]]]:
		var ac: ActorState = x[0]
		if ac == null or ac.stun > 0.0:
			continue
		ac.pos = Vector3(x[1].x, g.world.arena.ground_height(x[1].x, x[1].z, 0.5), x[1].z)
		ac.vel = Vector3.ZERO
		ac.facing = atan2(x[2].x - x[1].x, x[2].z - x[1].z)


## The mean colour of a part on the screen.
func _tone(nm: String, part: Array) -> void:
	var r := g.arena_view.ruins
	var p: RuinField.Piece = part[0]
	var at := r._place[p.slot + int(part[1])]
	for id: int in r._freed:
		if r._freed[id].get("id", -1) == id and g.body_views.view_of(id) != null and r._freed[id].mesh == p.looks[part[1]].mesh:
			var v := g.body_views.view_of(id).global_position
			at = Vector4(v.x, v.y, v.z, 1.0)
	var cam := root.get_camera_3d()
	var im := root.get_texture().get_image()
	var k := Vector2(im.get_size()) / root.get_visible_rect().size
	var mid := cam.unproject_position(Vector3(at.x, at.y, at.z)) * k
	var wide := maxf((cam.unproject_position(Vector3(at.x, at.y, at.z) + cam.global_basis.x * 0.09) * k).distance_to(mid), 1.0)
	var sum := Vector3.ZERO
	var n := 0
	for y in range(int(mid.y - wide), int(mid.y + wide) + 1):
		for x in range(int(mid.x - wide), int(mid.x + wide) + 1):
			if x >= 0 and y >= 0 and x < im.get_width() and y < im.get_height():
				var c := im.get_pixel(x, y)
				sum += Vector3(c.r, c.g, c.b)
				n += 1
	if n > 0:
		sum *= 255.0 / n
		print("%s  tone %.0f %.0f %.0f" % [nm, sum.x, sum.y, sum.z])


func _views(nm: String, part: Array = []) -> void:
	var s: Dictionary = g.world.arena.solids[_i]
	var at := Vector3((s.min.x + s.max.x) * 0.5, 0.75, (s.min.z + s.max.z) * 0.5)
	var cam := root.get_camera_3d()
	var was := cam.global_transform
	for v in _arg("views", "game,close").split(","):
		if v == "game":
			cam.global_transform = was
		else:
			var o: Vector3 = VIEWS[v]
			cam.global_transform = Transform3D(Basis.IDENTITY, at + Vector3(o.x, o.y - 0.75, o.z * _side)).looking_at(at, Vector3.UP)
		cam.force_update_transform()
		_still("%s_%s" % [nm, v])
		if not part.is_empty():
			_tone("%s_%s" % [nm, v], part)
		if v == "game":
			var now := Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			if _first == Vector2i.ZERO:
				_first = now
			now -= _first
			_most = _most.max(now)
			print("%s  more: draws %+d, triangles %+d%s" % [nm, now.x, now.y, "  OVER" if now.x > DRAWS or now.y > MORE else ""])
	cam.global_transform = was
	cam.force_update_transform()
