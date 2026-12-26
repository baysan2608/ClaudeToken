extends SceneTree
## Stills of the fighters in the real game: a scripted duel runs without drawing, and at the chosen moments one picture is taken
## per camera. Close cameras follow the fighters, so clothes, hands and faces can be judged in poses that really happen.
##   tools/scripts/godot.sh --render --resolution 960x444 --fixed-fps 60 -s res://tests/anim/fight_stills.gd -- --scenario=duel_tide[,..] --at=1.4,3,6.5
##     --out=/abs/dir [--cams=game,player,rival,player_face,rival_face,player_side,pair] [--quality=1] [--skill=0.85] [--hud]
##     [--when=<clip>[@s][,<clip>..]]  also when either fighter is s (0.1) into one of these clips (first time each)
##     [--do=2.0:attack,2.3:attack,3:evade_l,4:evade_back,..]  the player waits, except for these taps (attack, guard, evade_<l|r|fwd|back>, element_<0..3>)
##     [--trace]  prints every clip as it begins
##     [--result=win,loss]  the duel is decided as soon as it starts; times then count from the result card. [--calm] the rival only stands there
##     [--touchui --devdpi=460]  with the touch controls, as on a device
## Prints draw calls and triangles per picture, and what the two fighters alone cost (visible against hidden).

var game: Game
var out := "/tmp/stills"
var full := Vector2i.ZERO                # the size of the pictures; what goes on between them is drawn small (warming up a court takes minutes otherwise)
const SMALL := Vector2i(320, 180)


func _initialize() -> void:
	_run()


func _arg(nm: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	full = root.size
	root.size = SMALL
	out = _arg("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	game = (load("res://main.tscn") as PackedScene).instantiate()
	game.quality = int(_arg("quality", "1"))
	game._auto_quality = false
	root.add_child(game)
	game.progress.path = "user://stills_progress.cfg"
	await _ready_to_show()
	RenderingServer.render_loop_enabled = false
	game.activity.demo_skill = float(_arg("skill", "0.85")) if _arg("do", "") == "" else -1.0
	for id in _arg("scenario", "duel_mason").split(","):
		for result in _arg("result", "").split(","):
			await _fight(id, result)
	print("done")
	OS.kill(OS.get_process_id())           # a normal quit can hang in the software driver's shutdown


## A new court comes up behind a cover, for as long as its effects need to be drawn once.
func _ready_to_show() -> void:
	for i in 4:
		await process_frame
	while game.body_views.pool.warming or root.get_node_or_null(^"WarmCover") != null:
		await process_frame


func _fight(id: String, result: String) -> void:
	RenderingServer.render_loop_enabled = true
	game.load_scenario(id)
	await _ready_to_show()
	RenderingServer.render_loop_enabled = false
	game.hud.visible = "--hud" in OS.get_cmdline_user_args()
	var script := _arg("do", "")
	if script != "":
		game.autoplay = Autoplay.new("stills:9999")
		game.autoplay.show = Hands.new(script)
	var calm := "--calm" in OS.get_cmdline_user_args()
	if result != "":
		await _decide(result == "win")
		id += "_" + result
	var times := PackedFloat32Array()
	for s in _arg("at", "3").split(","):
		times.append(float(s))
	times.sort()
	var cams := _arg("cams", "game").split(",")
	var want := _arg("when", "").split(",", false)
	var trace := "--trace" in OS.get_cmdline_user_args()
	var seen := {}
	var tick := 0
	var next := 0
	while next < times.size():
		await physics_frame
		await process_frame
		tick += 1
		var t := tick / 60.0
		if calm and game.activity.duel != null and game.activity.duel.phase == "fight":
			game.ai = null
		for fv: FighterView in game.fighters.values():
			if trace and seen.get(fv, "") != fv._cur:
				seen[fv] = fv._cur
				print("%6.2f  fighter %d  %s  (duel: %s)" % [t, fv.actor_id, fv._cur, game.activity.duel.phase if game.activity.duel != null else "-"])
			for k in want.size():
				var at := want[k].get_slice("@", 1) if "@" in want[k] else "0.1"
				if want[k].get_slice("@", 0) == fv._cur and fv.ap.current_animation_position > float(at) - 0.001:
					want.remove_at(k)
					await _shoot("%s_%s@%s" % [id, fv._cur, at], cams, fv)
					break
		if t >= times[next]:
			next += 1
			await _shoot("%s_%.1f" % [id, t], cams, game.fighters[game.player.id])


## Has the running duel end now, one way or the other, by a last blow.
func _decide(won: bool) -> void:
	var d := game.activity.duel
	for i in 600:
		await physics_frame
		if d.phase == "fight":
			break
	d.wins_player = d.to_win - 1
	d.wins_rival = d.to_win - 1
	for i in 900:
		var lost := game.opponent if won else game.player
		if d.phase == "fight" and lost.health > 0.0:
			var win := game.player if won else game.opponent
			game.world.hit_actor(lost, {"attack_id": game.world.new_attack_id(), "damage": 500.0, "balance": 200.0, "attacker": win.id,
				"from": win.pos, "knock": (lost.pos - win.pos).normalized() * 6.0, "kind": "t"})
		await physics_frame
		await process_frame
		if d.phase == "result":
			return


## The player's hands: taps at given moments.
class Hands:
	var taps: Array = []
	var held := ""
	var left := 0

	func _init(script: String) -> void:
		for one in script.split(","):
			taps.append([float(one.get_slice(":", 0)), one.get_slice(":", 1)])

	func frame(_g: Game, f: InputFrame, t: float) -> void:
		f.move = Vector2.ZERO
		if held != "":
			left -= 1
			if left <= 0:
				f.set(held + "_held", false)
				f.set(held + "_released", true)
				held = ""
		if taps.is_empty() or t < taps[0][0]:
			return
		var what: String = taps.pop_front()[1]
		if what.begins_with("element_"):
			f.element_select = int(what.get_slice("_", 1))
		elif what.begins_with("evade"):
			f.move = {"l": Vector2(-1, 0), "r": Vector2(1, 0), "fwd": Vector2(0, 1), "back": Vector2(0, -1)}.get(what.get_slice("_", 1), Vector2.ZERO)
			f.evade_pressed = true
		else:
			f.set(what + "_pressed", true)
			f.set(what + "_held", true)
			held = what
			left = 3


func _shoot(nm: String, cams: PackedStringArray, who: FighterView) -> void:
	game.set_physics_process(false)
	Engine.time_scale = 0.0                # nobody moves on while the picture is made ready
	root.size = full
	for i in 8:
		await process_frame               # the interface lays itself out anew
	var own := root.get_camera_3d()
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	for c in cams:
		if c == "game":
			own.current = true
		else:
			var foe: FighterView = game.fighters[game.opponent.id] if game.opponent else who
			var me: FighterView = game.fighters[game.player.id]
			var fv: FighterView = foe if c.begins_with("rival") else (me if c.begins_with("player") else who)
			var f := Vector3(sin(fv.rotation.y), 0, cos(fv.rotation.y))
			var r := Vector3(-f.z, 0, f.x)
			var at := fv.global_position + Vector3(0, 0.9, 0)
			var from := at + f * 2.4 - r * 1.6 + Vector3(0, 0.35, 0)
			cam.fov = 40.0
			if c.ends_with("face"):
				at = fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.skel.find_bone("head")).origin + Vector3(0, 0.05, 0)
				from = at + f * 1.1 - r * 0.45 + Vector3(0, 0.05, 0)
				cam.fov = 26.0
			elif c.ends_with("back"):
				from = at - f * 2.6 + r * 1.3 + Vector3(0, 0.5, 0)
			elif c.ends_with("side"):
				at.y -= 0.1
				from = at + r * 4.2 + f * 0.8 + Vector3(0, 0.35, 0)
			elif c == "pair":
				var mid := (foe.global_position + me.global_position) * 0.5 + Vector3(0, 0.9, 0)
				var ax := (foe.global_position - me.global_position)
				at = mid
				from = mid + Vector3(-ax.z, 0, ax.x).normalized() * maxf(ax.length() * 1.1, 3.4) + Vector3(0, 0.5, 0)
			cam.look_at_from_position(from, at)
			cam.current = true
			cam.force_update_transform()
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_jpg(out.path_join("%s_%s.jpg" % [nm, c]), 0.92)
		var all := _cost()
		for fv: FighterView in game.fighters.values():
			fv.visible = false
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		var rest := _cost()
		for fv: FighterView in game.fighters.values():
			fv.visible = true
		print("%s %s  draws %d  triangles %d  fighters alone: %d draws, %d triangles   clips %s" % [nm, c, all.x, all.y,
			all.x - rest.x, all.y - rest.y, ", ".join(game.fighters.values().map(func(v: FighterView) -> String: return v._cur))])
	own.current = true
	cam.free()
	root.size = SMALL
	Engine.time_scale = 1.0
	game.set_physics_process(true)
	await process_frame


func _cost() -> Vector2i:
	var n := Vector2i.ZERO
	for pass_: RenderingServer.ViewportRenderInfoType in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		n.x += RenderingServer.viewport_get_render_info(root.get_viewport_rid(), pass_, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		n.y += RenderingServer.viewport_get_render_info(root.get_viewport_rid(), pass_, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	return n
