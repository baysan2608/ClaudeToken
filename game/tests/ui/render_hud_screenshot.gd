extends SceneTree
## Renders the real game with its interface at a device's resolution, density and safe area, and saves stills. Not part of
## the pass/fail suite (needs a renderer).
##   tools/scripts/godot.sh --render -s res://tests/ui/render_hud_screenshot.gd -- --device=phone --shots=title,play --out=/tmp/shots
## --device  phone (iPhone 12, 2532x1170) | se (1334x750) | ipad (12.9", 2732x2048) | ipad11 (2360x1640) | desktop (1600x900)
## --shots   any of ALL below   --scale=0.5  renders at half the pixels with the same layout (default 0.5)
## --flat    a plain background instead of the 3D court (fast)   --lefty --strong --preset=compact|wide --control-scale=1.4
## Never add --autoplay / --scenario: those skip the title and coach.

const Id := TouchLayout.Id
const ALL := "title,coach,fold,banner,play,aim,threat,low,ko,pause,practice,path,settings,controls,keys,pad,moves,confirm"
## name -> [window px, dpi, safe insets px l,t,r,b]
const DEVICES := {
	"phone": [Vector2i(2532, 1170), 460.0, Vector4(141, 0, 141, 63)],
	"se": [Vector2i(1334, 750), 326.0, Vector4(0, 0, 0, 0)],
	"ipad": [Vector2i(2732, 2048), 264.0, Vector4(0, 48, 0, 40)],
	"ipad11": [Vector2i(2360, 1640), 264.0, Vector4(0, 48, 0, 40)],
	"desktop": [Vector2i(1600, 900), 0.0, Vector4(0, 0, 0, 0)],
}

var game: Game
var settings: GameSettings
var device := ""
var out_dir := ""


func _initialize() -> void:
	_run()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="):
			return a.substr(name.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	device = _arg("device", "phone")
	out_dir = _arg("out", "/tmp/shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var dev: Array = DEVICES[device]
	var k := float(_arg("scale", "0.5"))
	UiScale.dpi_override = float(dev[1]) * k
	UiScale.insets_override = (dev[2] as Vector4) * k
	root.size = Vector2i(Vector2(dev[0]) * k)
	settings = GameSettings.new()
	settings.storage_path = "user://shot_settings.cfg"
	settings.left_handed = "--lefty" in OS.get_cmdline_user_args()
	settings.strong_labels = "--strong" in OS.get_cmdline_user_args()
	settings.layout_preset = _arg("preset", "default")
	settings.control_scale = float(_arg("control-scale", "1.0"))
	settings.show_debug = "--debug-hud" in OS.get_cmdline_user_args()
	GameSettings.set_current(settings)
	RenderingServer.render_loop_enabled = false
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	game.hub.force_touch_ui = device != "desktop"
	game.hub._touch_wanted = device != "desktop"
	game.hub.last_device = "touch" if device != "desktop" else "keys"
	game.hub._refresh_touch_visibility()
	game.progress.path = "user://shot_progress.cfg"
	game.progress.unlocked = {"magma": true, "heat_draw": true}
	game.progress.done = {"m_stone_reader": true, "m_cold_hands": true}
	game.hub.settings_panel.set_practice_items(Scenarios.practice_items(game.progress))
	if "--flat" in OS.get_cmdline_user_args():
		game.get_viewport().disable_3d = true
	print("device=%s window=%s viewport=%s ppm=%.2f unit=%.2f" % [device, root.size, root.get_visible_rect().size, UiScale.px_per_mm(root), UiScale.ui_unit(root)])
	for shot in _arg("shots", ALL).split(","):
		await _shot(shot)
	# The stills are on disk. A normal quit can hang in the software driver's shutdown, so end the process outright.
	OS.kill(OS.get_process_id())


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(shot: String) -> void:
	var sp := game.hub.settings_panel
	if game.coach.active and not shot in ["coach", "fold"]:
		game.coach.stop(false)
	if game.title and shot != "title":
		game.leave_title()
		if not shot in ["coach", "fold"]:
			game.coach.stop(false)
		game.title._blend = 1.0
	match shot:
		"title":
			await _frames(30)
			await _save(shot)
			return
		"banner":
			# Held: in play the card folds as soon as the first stone is on its way.
			game._paused = true
			game.load_scenario("stone_rain")
			await _frames(3)
			game.hud._banner_t = Hud.BANNER_S * 0.5
		"coach":
			game.hud._banner_t = 0.0
			await _frames(20)
			game.coach._did[Coach.Step.MOVE] = 1
			game.coach._did[Coach.Step.LOOK] = 1
			await _frames(90)
		"fold":
			# The guard hint with a stone in the air: take it after "coach", or straight from the title.
			game.hud._banner_t = 0.0
			await _frames(4)
			game.coach.step = Coach.Step.GUARD
			_stone(game.opponent.chest(), 5.0)
			await _frames(3)
			game._paused = true      # held, so that the stone is still in the air when the still is taken
			await _frames(4)
			print("fold: folded %s, health %.0f" % [game.coach.folded(), game.player.health])
		"play", "aim", "threat", "low", "ko":
			await _fight(shot)
		_:
			_calm()
			game.hub.open_settings()
			game.hub.paused_requested.emit()
			sp.close_panel()
			game.hub._on_pause()
			match shot:
				"practice":
					sp._on_nav(SettingsPanel.Page.PRACTICE)
				"path":
					sp._on_nav(SettingsPanel.Page.PATH)
				"settings", "confirm":
					sp._on_nav(SettingsPanel.Page.SETTINGS)
					if shot == "confirm":
						sp._on_reset_progress_pressed()
				"controls", "keys", "pad", "moves":
					sp._on_nav(SettingsPanel.Page.CONTROLS)
					(sp._pages[SettingsPanel.Page.CONTROLS] as ControlsPage).show_tab(["controls", "keys", "pad", "moves"].find(shot))
			await _frames(20)
			await _save(shot)
			sp.close_panel()
			await _frames(2)
			return
	await _save(shot)
	game._paused = false
	game.hub.release_all()
	await _frames(2)


func _calm() -> void:
	game.hud._banner_t = 0.0
	game.hud._toast_t = 0.0


## A staged moment of play: fingers down, gauges part spent, one challenge step done.
func _fight(shot: String) -> void:
	game.load_scenario("stone_rain")
	_calm()
	var c := game.hub.touch
	var l := c.get_layout()
	var vis := root.get_visible_rect().size
	var sx := -1.0 if l.left_handed else 1.0
	await _frames(4)
	var p := game.player
	p.element = Sim.Element.FIRE if shot != "aim" else Sim.Element.EARTH
	p.health = 64.0 if shot != "low" else 18.0
	p.focus = 58.0 if shot != "low" else 6.0
	p.balance = 80.0 if shot != "low" else 24.0
	p.heat_reserve = 240.0 if shot == "play" else 0.0
	game.opponent.health = 72.0
	game._challenge_n = 1
	game._update_challenge_text()
	if shot == "ko":
		game.hud.toast(Game.mastery_toast({"title": "Return the Current", "unlock": "redirect_current"}))
		game.hud.feedback("PERFECT", Color(1.0, 0.90, 0.62))
		await _frames(8)
		return
	if device != "desktop":
		var s := Vector2(l.stick_ghost.x + 30.0 * sx, l.stick_ghost.y - 20.0)
		c._input(_ev(0, s, true))
		c._input(_drag(0, s + Vector2(0.7 * sx, -0.55) * l.stick_radius))
		if shot == "aim":
			var t := l.centers[Id.TECH]
			c._input(_ev(2, t, true))
			c._input(_drag(2, t + Vector2(-0.75 * sx, -0.5) * l.aim_radius))
			game.hub.touch.set_context({"holding": true})
		elif shot == "play":
			c._input(_ev(3, l.centers[Id.ATTACK], true))
	else:
		game.hud.show_keys = true
	await _frames(11 if shot == "play" else 24)
	if shot == "low":
		p.health = 18.0
		p.focus = 6.0
	if shot == "threat":
		# Two stones in flight from behind the camera, one of them hot; the simulation is held for the still so that they
		# are really in the air when it is taken.
		game._paused = true
		var back := game.cam.forward_flat() * -1.0
		for i in 2:
			var from := p.pos + back.rotated(Vector3.UP, 0.45 - 1.1 * i) * (7.0 + 3.0 * i) + Vector3(0, 2.0, 0)
			_stone(from, 4.0, 900.0 if i == 0 else Sim.AMBIENT_C)
		await _frames(2)
		var live := game.world.bodies.filter(func(b: MatBody) -> bool: return game.hud.is_threat(b, p)).size()
		if live < 2 or game.hud.arrows_shown < 2:
			push_error("threat shot: %d live attacks, %d arrows" % [live, game.hud.arrows_shown])
		print("threat: %d live attacks, %d arrows" % [live, game.hud.arrows_shown])
	game.hud.queue_redraw()


## A rival's stone in flight towards the player.
func _stone(from: Vector3, speed: float, temp: float = Sim.AMBIENT_C) -> void:
	var b := game.world.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, from, "shot", temp)
	b.attack_id = game.world.new_attack_id()
	b.attack_owner = game.opponent.id
	b.vel = (game.player.chest() - from).normalized() * speed


func _save(shot: String) -> void:
	RenderingServer.render_loop_enabled = true
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	var path := "%s/%s_%s.png" % [out_dir, device, shot]
	img.save_png(path)
	print("saved ", path, " ", img.get_size(), "  draw calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


func _ev(idx: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = pressed
	return e


func _drag(idx: int, pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	return e
