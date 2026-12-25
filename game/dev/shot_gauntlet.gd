extends SceneTree
## Stills of the Gauntlet's screens in the running game: the Practice page, the entrance, the choice between two fights,
## the end of a run.
##   tools/scripts/godot.sh --render --resolution 1334x750 --fixed-fps 10 -s res://dev/shot_gauntlet.gd -- --out=/abs/dir --touchui --devdpi=326

var g: Game
var out := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, nm], 0.9)
	print("saved ", nm)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	g = (load("res://main.tscn") as PackedScene).instantiate() as Game
	root.add_child(g)
	await _frames(4)
	g.progress = Progression.new()
	g.progress.path = "user://shot_gauntlet.cfg"
	for it in Scenarios.path_items(g.progress):
		g.progress.finish_item(it.id, 0 if it.kind == "lesson" else 2)
	g.leave_title(Gauntlet.ID)
	await _frames(26)
	await _shot("entrance")
	await _decide(true, 46.0)
	await _frames(26)
	await _shot("choice")
	g.activity.take_boon(g, g.activity.gauntlet.offer[1])
	await _frames(20)
	g.activity.gauntlet.beaten = 4
	g.activity.gauntlet.fight = 4
	g.activity.gauntlet.marks = 280.0
	g.activity.gauntlet.points = 290.0
	await _decide(true, 61.0)
	await _frames(26)
	await _shot("end")
	g.hub.settings_panel.set_practice_items(Scenarios.practice_items(g.progress))
	g.hub.settings_panel.open_page(SettingsPanel.Page.PRACTICE)
	await _frames(12)
	await _shot("practice")
	quit()


func _decide(won: bool, health: float) -> void:
	var d := g.activity.duel
	d._enter("fight")
	await _frames(12)
	g.player.health = health if won else 0.0
	g.opponent.health = 0.0 if won else 50.0
	for i in 200:
		await process_frame
		if d.phase == "result":
			return
