extends SceneTree
## Pictures of the Colours page with the fighter in the court behind it, as the game shows it:
##   tools/scripts/godot.sh --render --fixed-fps 30 -s res://tests/ui/render_colours.gd -- --out=/abs/dir [--device=phone,se,ipad,third]
##     [--courts=lab/dusk,cistern/dusk,kiln/night] [--set=moss] [--from=pause|title] [--film]
## --film writes every picture of the way there and back (30 a second) instead of the one at its end.

const DEVICE := {"phone": Vector2i(1266, 585), "se": Vector2i(1000, 563), "ipad": Vector2i(1376, 1032), "third": Vector2i(500, 1032)}
const PPI := {"phone": 460.0 * 1266.0 / 2532.0, "se": 326.0 * 1000.0 / 1334.0, "ipad": 264.0 * 1376.0 / 2752.0, "third": 264.0 * 1376.0 / 2752.0}
const SMALL := Vector2i(160, 90)

var game: Game


func _initialize() -> void:
	_run()


func _arg(nm: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return fallback


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _warmed() -> void:
	RenderingServer.render_loop_enabled = true
	var calm := 0
	while calm < 4:
		await process_frame
		calm = calm + 1 if not game.body_views.pool.warming and game.title == null and game.launch == null else 0
	await _frames(20)


func _save(to: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(to)


func _run() -> void:
	await process_frame
	var out := _arg("out", "/tmp")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = SMALL
	game = (load("res://main.tscn") as PackedScene).instantiate()
	game.quality = 2
	game._auto_quality = false
	root.add_child(game)
	game.settings = GameSettings.new()
	game.settings.storage_path = "user://colours_settings.cfg"
	GameSettings.set_current(game.settings)
	game.progress.path = "user://colours_progress.cfg"
	for d: Dictionary in TrainingPath.DUELS:
		game.progress.finish_item("duel_" + String(d.rival), 3)
	game.progress.lab_mode = true
	game.progress.seen["epilogue"] = true
	while game.launch != null or game.body_views.pool.warming:
		await process_frame
	game.leave_title("spar")
	await _warmed()
	var film := "--film" in OS.get_cmdline_user_args()
	for key in _arg("courts", "lab/dusk,cistern/dusk,kiln/night").split(","):
		game.settings.court = key.get_slice("/", 0)
		game.settings.light = key.get_slice("/", 1)
		root.size = SMALL
		game.load_scenario(_arg("scenario", "spar"))
		await _warmed()
		await _frames(int(_arg("wait", "40")))
		for dev in _arg("device", "phone").split(","):
			UiScale.dpi_override = PPI[dev]
			root.size = DEVICE[dev]
			game.open_menu()
			await _frames(3)
			var nm := "%s_%s" % [dev, key.replace("/", "_")]
			if film:
				await _film(out, nm)
				continue
			RenderingServer.render_loop_enabled = false
			var p := game.hub.settings_panel
			p.show_page(SettingsPanel.Page.LOOK)
			await _frames(45)
			for id in _arg("set", "").split(",", false):
				for b in p._look.buttons:
					if (b as LookPage.Swatch).id == id:
						b.pressed.emit()
						break
				await _frames(12)
			await _frames(int(_arg("then", "4")))
			RenderingServer.render_loop_enabled = true
			await _frames(3)
			await _save("%s/%s.png" % [out, nm])
			print("saved ", nm)
			p.close_panel()
			game._resume()
			root.size = SMALL
			await _frames(6)
	quit()


func _film(out: String, nm: String) -> void:
	var p := game.hub.settings_panel
	var n := 0
	for step in 2:
		p.show_page(SettingsPanel.Page.LOOK if step == 0 else SettingsPanel.Page.MAIN)
		for i in 34 if step == 0 else 20:
			await _save("%s/%s_%03d.png" % [out, nm, n])
			n += 1
	p.close_panel()
	game._resume()
	print("filmed ", nm, " ", n)
