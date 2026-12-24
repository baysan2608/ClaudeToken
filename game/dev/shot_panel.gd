extends SceneTree
## Screenshots of the running game with the dev panel, at the real window size
## (tools/scripts/capture.sh records 1280x720 movies, which crops device sizes).
##   tools/scripts/godot.sh --render --resolution 2532x1170 --fixed-fps 10 -s res://dev/shot_panel.gd -- \
##       --autoplay=flagship:9999 --touchui --devdpi=460 --out=/abs/dir --panels=fight,tuning
## Add --notch=1 to lay the panel out with an iPhone's landscape safe area.
## iPad: --resolution 2732x2048 and --devdpi=264. The window must fit the X screen
## (docs/DEV_TOOLS.md has the Xvfb line). --autoplay keeps saved progress and tuning out.
## Panels: closed, fight, rival, spawn, scenario, view, tuning, tuned, debug, badge, lefty, paused,
## readout (panel closed, timing readout on), overlay (the same with the HUD's debug text), leftread (mirrored)

const WARMUP_FRAMES := 24


func _initialize() -> void:
	_run()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="):
			return a.substr(name.length() + 3)
	return fallback


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await process_frame
	var out := _arg("out", "user://shots")
	var shots := _arg("panels", "fight,spawn,tuning").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _frames(WARMUP_FRAMES)
	var dev := game.dev
	dev.tuning_path = "user://shot_tuning.cfg"
	if _arg("notch", "") != "":
		# Landscape iPhone safe area (47 pt sides, 21 pt home bar) on the panel.
		var vp := root.get_visible_rect().size
		var k := vp.y / 390.0
		dev.panel.configure(vp, Vector4(47.0 * k, 0, 47.0 * k, 21.0 * k), UiScale.px_per_mm(root))
	for shot in shots:
		dev.close_panel()
		match shot:
			"closed":
				pass
			"readout":
				dev.readout_on = true
				dev.apply_preset("Strict")
				dev.no_damage = true
			"overlay":
				dev.readout_on = true
				dev.no_damage = true
				dev.set_debug_overlay(true)
			"leftread":
				dev.set_debug_overlay(false)
				game.settings.left_handed = true
				game.settings.changed.emit()
				dev.readout_on = true
				dev.no_damage = true
			"fight":
				dev.open_panel()
				dev.panel.show_sections(PackedStringArray(["fight"]))
			"rival", "spawn", "scenario", "view":
				dev.open_panel()
				dev.panel.show_sections(PackedStringArray([shot]))
				if shot == "spawn":
					dev.spawn("lava")
					dev.spawn("stone45")
			"tuning":
				dev.open_panel()
				dev.panel.show_sections(PackedStringArray(["tuning"]))
			"tuned":
				dev.apply_preset("Forgiving")
				dev.tune("pour.wave_speed", 9.5)
				dev.open_panel()
				dev.panel.show_sections(PackedStringArray(["Fire / Lava"]))
				dev.readout_on = true
			"debug":
				dev.set_debug_draw(true)
				dev.spawn("stone200")
				dev.spawn("puddle")
				dev.set_time_scale(0.25)
				dev.infinite_focus = true
				dev.readout_on = true
			"badge":
				dev.apply_preset("Strict")
				dev.set_time_scale(0.25)
				dev.no_damage = true
				dev.infinite_focus = true
				dev.set_ai(false)
				dev.set_debug_overlay(true)
				dev.set_debug_overlay(false)
				dev.open_panel()
				dev.panel.show_sections(PackedStringArray(["Guard"]))
			"lefty":
				game.settings.left_handed = true
				game.settings.changed.emit()
				dev.set_debug_draw(true)
				dev.open_panel()
				dev.panel.show_sections(PackedStringArray(["Movement"]))
				game.world.start_action(game.player, "fire_attack", ActorIntent.new())
				dev.set_frozen(true)
			"paused":
				game.hub._on_pause()
				dev.open_panel()
				dev.panel.show_sections(PackedStringArray(["fight"]))
		await _frames(int(_arg("settle", "8")))
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var path := out.path_join(shot + ".png")
		img.save_png(path)
		print("shot %s %dx%d" % [path, img.get_width(), img.get_height()])
		if shot == "badge":
			dev.set_time_scale(1.0)
			dev.no_damage = false
			dev.infinite_focus = false
			dev.set_ai(true)
			dev.reset_tuning()
		if shot == "overlay":
			dev.set_debug_overlay(false)
		if shot == "leftread":
			game.settings.left_handed = false
			game.settings.changed.emit()
		if shot == "lefty":
			dev.set_frozen(false)
			dev.set_debug_draw(false)
			game.settings.left_handed = false
			game.settings.changed.emit()
		if shot == "paused":
			game._resume_and_close()
		if shot == "debug":
			dev.set_debug_draw(false)
			dev.set_time_scale(1.0)
	quit()
