extends SceneTree
# close side film of the player in the real game, several scripted scenes in one run; 1 picture every N ticks
var game: Game
var out := ""
const EVERY := 3
class Hands:
	var cmds: Array = []
	var t := 0.0
	var ends := {}
	var dir := Vector3.ZERO
	func frame(g: Game, f: InputFrame, _t: float) -> void:
		t += Sim.DT
		f.move = Vector2.ZERO
		for w in ends.keys():
			if t >= ends[w]:
				ends.erase(w); f.set(w+"_held", false)
				if w != "evade": f.set(w+"_released", true)
		while not cmds.is_empty() and t >= cmds[0][0]:
			var c: Array = cmds.pop_front()
			match c[1]:
				"move": dir = c[2]
				"element": f.element_select = c[2]
				"hit":
					var foe := g.opponent
					g.world.hit_actor(g.player, {"attack_id": g.world.new_attack_id(), "damage": 14.0, "balance": 30.0, "attacker": foe.id, "from": foe.pos, "knock": (g.player.pos - foe.pos).normalized() * float(c[2]), "kind": "air"})
				_:
					f.set(c[1]+"_pressed", true); f.set(c[1]+"_held", true); ends[c[1]] = t + float(c[2])
		if dir != Vector3.ZERO:
			var fwd := Vector3(sin(g.cam.yaw), 0, cos(g.cam.yaw))
			f.move = Vector2(dir.dot(fwd.cross(Vector3.UP)), dir.dot(fwd)).limit_length(1.0)
func _initialize(): _run()
func _arg(nm: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"+nm+"="): return a.substr(nm.length()+3)
	return d
func put(a: ActorState, at: Vector3, face: Vector3):
	a.pos = Vector3(at.x, game.world.arena.ground_height(at.x, at.z, 0.5), at.z); a.ground_y = a.pos.y; a.vel = Vector3.ZERO
	a.facing = atan2(face.x-at.x, face.z-at.z); game.fighters[a.id].snap(a)
# name: element, start, foe, cmds, film from, to, camera offset (relative to him, world), 
func scenes() -> Dictionary:
	var F := Vector3(0,0,-1)
	return {
	"tap3": [0, Vector3(-3,0,5), Vector3(-3,0,-3), [[0.1,"attack",0.05],[0.72,"attack",0.05],[1.34,"attack",0.05]], 0.05, 1.45, Vector3(3.0,0.5,-0.6)],
	"dashwater": [1, Vector3(-3,0,8), Vector3(-3,0,-8), [[0.0,"move",F],[0.633,"attack",0.04]], 0.55, 1.35, Vector3(3.2,0.3,-0.4)],
	"hit": [1, Vector3(-3,0,2), Vector3(-3,0,-2), [[0.1,"hit",11.0]], 0.08, 0.72, Vector3(3.4,0.3,0.0)],
	"ridewater": [1, Vector3(-3,0,8), Vector3(5,0,0), [[0.0,"move",F],[0.4,"evade",1.0],[0.9,"move",Vector3(1,0,-0.2).normalized()],[1.4,"attack",0.04]], 0.75, 1.85, Vector3(1.0,0.4,-3.2)],
	"ridefire": [2, Vector3(-3,0,8), Vector3(5,0,0), [[0.0,"move",F],[0.4,"evade",1.0],[0.9,"move",Vector3(1,0,-0.2).normalized()],[1.4,"attack",0.04]], 0.75, 1.75, Vector3(1.0,0.4,-3.2)],
	"rideearth": [0, Vector3(-3,0,8), Vector3(5,0,0), [[0.0,"move",F],[0.4,"evade",1.0],[0.9,"move",Vector3(1,0,-0.2).normalized()],[1.4,"attack",0.04]], 0.45, 1.85, Vector3(1.0,0.4,-3.2)],
	"send": [0, Vector3(-3,0,4), Vector3(-3,0,-4), [[0.1,"guard",1.0],[0.9,"attack",0.04]], 0.8, 1.6, Vector3(3.2,0.5,-0.8)],
	}
func _run():
	await process_frame
	out = _arg("out","/tmp/x")
	game = (load("res://main.tscn") as PackedScene).instantiate()
	game.quality = 1; game._auto_quality = false
	root.add_child(game)
	game.progress.path = "user://film.cfg"
	for i in 4: await process_frame
	while game.body_views.pool.warming or root.get_node_or_null(^"WarmCover") != null: await process_frame
	RenderingServer.render_loop_enabled = false
	var S := scenes()
	for nm in _arg("scenes","tap3").split(","):
		var s: Array = S[nm]
		RenderingServer.render_loop_enabled = true
		game.load_scenario("spar")
		for i in 4: await process_frame
		while game.body_views.pool.warming or root.get_node_or_null(^"WarmCover") != null: await process_frame
		RenderingServer.render_loop_enabled = false
		game.progress.lab_mode = true; game.player.kit = game.progress.kit()
		game.hud.visible = false
		for c in game.hub.get_children():
			if c is CanvasLayer: c.visible = false
		game.ai = null
		var hands := Hands.new()
		game.autoplay.show = hands
		hands.cmds = [[0.0, "element", s[0]]]; game.player.water_carried = 8.0
		put(game.player, s[1], s[2]); put(game.opponent, s[2], s[1])
		for i in 40: await physics_frame; await process_frame
		game.player.water_carried = 8.0; put(game.player, s[1], s[2]); game.player.focus = Sim.FOCUS_MAX
		hands.cmds = s[3]; hands.t = 0.0
		DirAccess.make_dir_recursive_absolute(out+"/"+nm)
		var cam := Camera3D.new(); cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; cam.fov = 38.0; root.add_child(cam)
		var tick := 0
		while hands.t < s[5]:
			await physics_frame; await process_frame
			tick += 1
			game.opponent.health = 100.0
			if hands.t < s[4] or tick % EVERY != 0: continue
			var c: Vector3 = game.fighters[game.player.id].global_position + Vector3(0,0.9,0)
			cam.global_position = c + s[6]; cam.look_at(c, Vector3.UP); cam.current = true
			RenderingServer.force_draw(false)
			root.get_texture().get_image().save_jpg("%s/%s/t_%07.3f.jpg" % [out, nm, hands.t], 0.93)
			print(nm, " %.3f %s" % [hands.t, game.fighters[game.player.id]._cur])
		cam.queue_free()
	OS.kill(OS.get_process_id())
