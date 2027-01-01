extends SceneTree
## Renders the real game with its interface at a device's resolution, density and safe area, and saves stills. Not part of
## the pass/fail suite (needs a renderer).
##   tools/scripts/godot.sh --render -s res://tests/ui/render_hud_screenshot.gd -- --device=phone --take=title,play --out=/tmp/shots
## --device  also square | tall | half | third (iPad windows) | long | duo_outer | duo_inner; phone (iPhone 12, 2532x1170) | se (1334x750) | ipad (12.9", 2732x2048) | ipad11 (2360x1640) | desktop (1600x900)
## --take    any of ALL below (not "--shots": that belongs to the game's own capture tool)   --scale=0.5  renders at half the pixels with the same layout (default 0.5)
## --flat    a plain background instead of the 3D court (fast)   --lefty --strong --preset=compact|wide --control-scale=1.4
## --back=<png>  this picture instead of the 3D court (as fast as --flat): a "plate" taken before, or any still
## --take=plate  the court alone, nothing of the interface over it   --light=morning|storm|night  the light of free practice
## --save    fresh | half (default) | done: how far the player's save is   --still  reduced motion
## --marks=<keys> marks the save has   --new=<keys> marks shown in the duel of "result" / "lost" (Marks.key)
## --padui=xbox|playstation|nintendo|unknown   prompts as with that controller in hand
## --tier=0|1|2 graphics quality of the court (default 1)
## --take=reel --device=film --until=12  the way through the pages, 30 pictures a second (with --fixed-fps 30), for tools/film
## A still whose moment does not come is not saved: "NOT TAKEN" says which and why, and the last line is "stills: all taken"
## or "stills: FAILED, missing ..." (exit code 1). The code after a success is 0 or 137: the software driver can hang at the end.
## Never add --autoplay / --scenario: those skip the title and coach.

const Id := TouchLayout.Id
const ALL := "title,coach,fold,banner,play,land,great,aim,threat,low,intro,round,call,fight,knockout,result,lost,trial,trialwon,lesson,lessondone,pause,pauseduel,pauselesson,pausetrial,practice,path,settings,assist,look,about,controls,keys,pad,moves,confirm,marks,pathmarks,markline,answers,answershalf,answerfly,answersdone,pauseanswers,answerspage,runs,runson,dayrun,boon,runend,dayend"
## name -> [window px, dpi, safe insets px l,t,r,b]
const DEVICES := {
	"phone": [Vector2i(2532, 1170), 460.0, Vector4(141, 0, 141, 63)],
	"se": [Vector2i(1334, 750), 326.0, Vector4(0, 0, 0, 0)],
	"ipad": [Vector2i(2732, 2048), 264.0, Vector4(0, 48, 0, 40)],
	"ipad11": [Vector2i(2360, 1640), 264.0, Vector4(0, 48, 0, 40)],
	"square": [Vector2i(1640, 1640), 264.0, Vector4(0, 48, 0, 20)],
	"tall": [Vector2i(1640, 2360), 264.0, Vector4(0, 48, 0, 40)],
	"half": [Vector2i(1366, 2048), 264.0, Vector4(0, 48, 0, 40)],
	"third": [Vector2i(800, 1668), 264.0, Vector4(0, 48, 0, 40)],
	"long": [Vector2i(2670, 1080), 440.0, Vector4(141, 0, 141, 63)],
	"duo_outer": [Vector2i(2034, 1398), 458.0, Vector4(252, 0, 0, 63)],
	"duo_inner": [Vector2i(2853, 2007), 401.0, Vector4(252, 0, 0, 63)],
	"desktop": [Vector2i(1600, 900), 0.0, Vector4(0, 0, 0, 0)],
	"film": [Vector2i(2560, 1184), 465.0, Vector4(143, 0, 143, 63)],      # a phone's screen in the size of a film (tools/film)
}

var game: Game
var settings: GameSettings
var device := ""
var out_dir := ""
var _failed := ""                  # why the still at hand cannot be taken
var _missed: PackedStringArray = []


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
	settings.reduced_motion = "--still" in OS.get_cmdline_user_args()
	settings.show_debug = "--debug-hud" in OS.get_cmdline_user_args()
	settings.light = _arg("light", settings.light)
	GameSettings.set_current(settings)
	settings.text_size = float(_arg("text", "1.0"))
	game = (load("res://main.tscn") as PackedScene).instantiate()
	game.quality = int(_arg("tier", "1"))      # 2 = full quality, several seconds per frame here
	game._auto_quality = false
	root.add_child(game)
	game.progress.path = "user://shot_progress.cfg"
	_fill_save(_arg("save", "half"))
	game._refresh_menu()
	game.hub.force_touch_ui = device != "desktop"
	game.hub._touch_wanted = device != "desktop"
	game.hub.last_device = "touch" if device != "desktop" else "keys"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--padui="):
			game.hub.last_device = "pad"
			Pads.family = ["unknown", "xbox", "playstation", "nintendo"].find(a.get_slice("=", 1))
	game.hub._refresh_touch_visibility()
	var back := _arg("back", "")
	if back != "":
		var layer := CanvasLayer.new()
		layer.layer = -100
		var pic := TextureRect.new()
		pic.texture = ImageTexture.create_from_image(Image.load_from_file(back))
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		layer.add_child(pic)
		root.add_child(layer)
	if back != "" or "--flat" in OS.get_cmdline_user_args():
		game.get_viewport().disable_3d = true
		await _until(func() -> bool:      # nothing 3D is drawn, so the effects' pipelines are not waited for
			if game.body_views.pool.warming:
				game.body_views.pool.hurry()
			return game.launch == null and not game.body_views.pool.warming, 300.0)
		game._warm_tier = -1        # nothing 3D is drawn from here on: another court's pipelines are not waited for either
	elif game.body_views.pool.warming:
		await game.body_views.pool.warmed
	RenderingServer.render_loop_enabled = false      # from here on only _save draws
	print("device=%s window=%s viewport=%s ppm=%.2f unit=%.2f" % [device, root.size, root.get_visible_rect().size, UiScale.px_per_mm(root), UiScale.ui_unit(root)])
	for shot in _arg("take", ALL).split(","):
		_failed = ""
		await _shot(shot)
		if _failed != "":
			printerr("NOT TAKEN: %s (%s)" % [shot, _failed])
			_missed.append(shot)
			game._paused = false
	print("stills: all taken" if _missed.is_empty() else "stills: FAILED, missing %s" % ", ".join(_missed))
	# The stills are on disk. A normal quit can hang in the software driver's shutdown, so a helper ends the process
	# outright when it does; the exit code is 1 when a still is missing.
	if OS.get_name() != "Windows":
		OS.create_process("/bin/sh", ["-c", "sleep 8; kill -9 %d 2>/dev/null" % OS.get_process_id()])
	quit(0 if _missed.is_empty() else 1)


func _fill_save(how: String) -> void:
	var pr := game.progress
	var stop := {"fresh": "les_move", "half": "les_melt", "done": ""}[how] as String
	pr.look = _arg("look", pr.look)                                # --look=nightfall  the clothes that are worn
	for m: String in _arg("marks", "").split(",", false):      # --marks=mason.own_stone,tide.boil  marks already shown
		pr.marks[m] = true
	pr.seen["epilogue"] = true         # a finished path would begin with the ending
	var k := 0
	for it in Scenarios.path_items(pr):
		if it.id == stop:
			break
		k += 1
		var rank := 0 if it.kind == "lesson" else 1 + k % 3
		if it.kind == "trial":
			pr.complete(Scenarios.get_def(it.id).challenge.id, it.unlock)
		pr.finish_item(it.id, rank, 0.0 if it.kind == "lesson" else 21.0 + k)


## Waits until `ok` holds; the simulation runs in real time here. In vain: the still at hand is not taken.
func _until(ok: Callable, limit_s: float = 600.0) -> void:
	if _failed != "":
		return
	var t0 := Time.get_ticks_msec()
	while not ok.call():
		# The warm-up waits for pictures that are really drawn: with the loop off it would never end.
		RenderingServer.render_loop_enabled = game.body_views.pool.warming
		if Time.get_ticks_msec() - t0 > limit_s * 1000.0:
			_failed = "waited %.0f s for nothing" % limit_s
			break
		await process_frame
	RenderingServer.render_loop_enabled = false


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Out of the title into scenario `id`.
func _enter(id: String) -> void:
	if game.title:
		game.leave_title(id)
		await _until(func() -> bool: return game.title == null)
	else:
		game.load_scenario(id)
	await _settled()


## The court stands in full light: no pipelines being compiled behind the cover, no fade.
func _settled() -> void:
	await _frames(3)
	var calm := [0]
	await _until(func() -> bool:
		calm[0] = calm[0] + 1 if game.launch == null and not game.body_views.pool.warming and game.activity._fade_a <= 0.0 else 0
		return calm[0] >= 4)


const STAGED := {"land": "open_land", "great": "open_land", "intro": "duel_ember", "round": "duel_mason", "call": "duel_mason", "fight": "duel_mason", "knockout": "duel_mason", "result": "duel_mason", "lost": "duel_warden",
	"trial": "stone_rain", "trialaim": "stone_rain", "trialwon": "cold_hands", "lesson": "les_guard", "lessonline": "les_guard", "terms": "stone_rain", "go": "stone_rain", "lessondone": "les_move", "pauseduel": "duel_tide", "pauselesson": "les_ice", "markline": "duel_mason", "pausetrial": "cold_hands",
	"answers": "answers@stone", "answershalf": "answers@ice", "answerfly": "answers@ice", "answersdone": "answers@heavy", "pauseanswers": "answers@ice",
	"dayrun": "gauntlet@1-1-d20261230", "boon": "gauntlet@0-1-s25", "runend": "gauntlet@4-1-s25", "dayend": "gauntlet@4-1-d20261230"}


func _shot(shot: String) -> void:
	var sp := game.hub.settings_panel
	if shot == "title" or shot == "reel":
		await _until(func() -> bool: return game.activity.duel == null or game.activity.duel.fighting() and game.activity.duel.t > 2.0 or not game.activity.attract)
		if shot == "reel":
			await _reel(sp)
		else:
			await _save(shot)
		return
	await _enter(STAGED.get(shot, "molten_exchange"))
	if not shot in ["coach", "fold"]:
		game.coach.stop(false)
	match shot:
		"banner":
			# Held: in play the card folds as soon as the first stone is on its way.
			game._paused = true
			game.load_scenario("molten_exchange")
			game.coach.stop(false)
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
		"play", "aim", "threat", "low":
			await _fight(shot)
		"land", "great":
			await _land(shot)
		"plate":
			await _frames(30)
			await _until(func() -> bool: return game.activity._fade_a <= 0.0)
			var seen := root.find_children("*", "CanvasLayer", true, false).filter(func(l: Node) -> bool: return (l as CanvasLayer).visible)
			for l: CanvasLayer in seen:
				l.visible = false
			await _save(shot + _arg("light", ""))
			for l: CanvasLayer in seen:
				l.visible = true
			return
		"motion":
			await _motion(sp)
			return
		"reel":
			return
		"pages":
			await _pages_film(sp)
			return
		"dayrun", "boon", "runend", "dayend", "intro", "round", "call", "fight", "knockout", "result", "lost", "markline", "trial", "trialaim", "trialwon", "lesson", "lessonline", "lessondone", "terms", "go", "answers", "answershalf", "answerfly", "answersdone":
			await _stage(shot)
		_:
			_calm()
			if shot == "pauseduel":
				game.activity.duel.wins_rival = 1
				game.activity.duel.round_no = 2
				await _until(func() -> bool: return game.activity.duel.fighting())
			elif shot == "pauselesson":
				game.activity.lesson.step = 1
				await _frames(3)
			elif shot == "pauseanswers":
				_found(3)
				await _frames(3)
			game.open_menu()
			match shot:
				"practice":
					sp._on_nav(SettingsPanel.Page.PRACTICE)
				"path":
					sp._on_nav(SettingsPanel.Page.PATH)
				"marks", "pathmarks":          # the words of one rival's marks, on Practice and on the Path
					sp._on_nav(SettingsPanel.Page.PRACTICE if shot == "marks" else SettingsPanel.Page.PATH)
					if shot == "pathmarks" and sp._way != null:
						await _frames(6)
						for w in sp._way.items.size():
							if sp._way.items[w].kind == "duel" and sp._way.items[w].state == "done":
								sp._way.choose(w)
						await _frames(6)
					await _frames(10)
					var tabs := (sp._practice_box if shot == "marks" else sp._path_box).find_children("*", "", true, false).filter(
						func(n: Node) -> bool: return n is MarkStamps.Tab and (n as Control).is_visible_in_tree())
					if tabs.is_empty():
						_failed = "no stamps on the page"
						sp.close_panel()
						return
					(tabs[-1 if shot == "pathmarks" else 0] as Button).button_pressed = true
				"answerspage":
					game.progress.answers["lash.guard"] = true
					for x: String in Answers.ATTACKS.stone.answers:
						game.progress.answers["stone." + x] = true
					sp.set_practice_items(Scenarios.practice_items(game.progress))
					sp._on_nav(SettingsPanel.Page.PRACTICE)
					await _frames(12)
					var room := sp._practice_box.find_child("Answers", true, false) as Control
					if room != null:
						sp._practice_scroll.scroll_vertical = int(room.global_position.y - sp._practice_scroll.global_position.y - 60.0)
					else:
						_failed = "no room on the page"
				"runs", "runson":              # the Gauntlet's cards, without and with a run that waits
					game.progress.runs = 4
					game.progress.day_best = {"day": Gauntlet.today(), "points": 214}
					game.progress.best_score[Gauntlet.ID] = 287
					if shot == "runson":
						var kept := Gauntlet.create(1, 1, 25)
						kept.fight = 2
						kept.beaten = 2
						kept.health = 63.0
						kept.boons.assign(["rolling_wall", "deep_skin"])
						game.progress.run = kept.to_dict()
						var of_today := Gauntlet.create(1, 1, 0, Gauntlet.today())
						of_today.fight = 1
						of_today.beaten = 2
						of_today.health = 41.0
						of_today.boons.assign(["long_ride"])
						of_today.offer.assign(["quarry", "deep_skin", "slow_coals"])
						game.progress.run_aside = of_today.to_dict()
					sp.set_practice_items(Scenarios.practice_items(game.progress))
					sp._on_nav(SettingsPanel.Page.PRACTICE)
					await _frames(12)
					var cards := sp._practice_box.find_child("Runs", true, false) as Control
					sp._practice_scroll.scroll_vertical = int(cards.global_position.y - sp._practice_scroll.global_position.y - 90.0)
				"about":
					sp._on_nav(SettingsPanel.Page.ABOUT)
				"report":            # what the page About says about this device (RunReport), here with a minute that nobody played
					for i in 3600:
						game.report.frame(game.court_key(), 16.6 if i % 400 != 0 else 41.0)
					game.report.step(1)
					sp._on_nav(SettingsPanel.Page.ABOUT)
					await _frames(3)
					sp._about.scroll_vertical = int(sp._about._runs.global_position.y - sp._about.global_position.y - 6.0)
				"look":
					sp._on_nav(SettingsPanel.Page.LOOK)
					await _frames(40)
				"assist":
					SettingsPanel.jump = "assist"
					sp._on_nav(SettingsPanel.Page.SETTINGS)
				"settings", "confirm":
					sp._on_nav(SettingsPanel.Page.SETTINGS)
					if shot == "confirm":
						sp._on_reset_progress_pressed()
				"controls", "keys", "pad", "moves":
					sp._on_nav(SettingsPanel.Page.CONTROLS)
					(sp._pages[SettingsPanel.Page.CONTROLS] as ControlsPage).show_tab(["controls", "keys", "pad", "moves"].find(shot))
			await _frames(20)
			await create_timer(0.3, true, false, true).timeout        # pictures of the courts have come up
			await _save(shot)
			sp.close_panel()
			await _frames(2)
			return
	await _save(shot)
	game._paused = false
	game.hub.release_all()
	await _frames(2)


## Some answers of the attack in the room, found before; the next one helped with.
func _found(n: int) -> void:
	var room := game.activity.answers
	for x: String in (Answers.ATTACKS[room.attack].answers as Dictionary).keys().slice(0, n):
		game.progress.answers[Answers.key(room.attack, x)] = true
		room.got[x] = true
		room.last = x
	room.last_t = 0.25
	room.fresh = room.last
	room._help()


func _calm() -> void:
	game.hud._banner_t = 0.0
	game.hud._toast_t = 0.0


## The moments of a match, a trial and a lesson, reached by playing up to them.
func _stage(shot: String) -> void:
	var a := game.activity
	match shot:
		"dayrun":
			await _until(func() -> bool: return a.duel.t > 1.3)
		"boon", "runend", "dayend":
			a.duel.skip_intro()
			await _until(func() -> bool: return a.duel.fighting())
			if shot != "boon":
				a.gauntlet.beaten = 4
				a.gauntlet.marks = 290.0
				a.gauntlet.points = 262.0
				a.gauntlet.time = 118.0
				a.gauntlet.damage = 131.0
			game.player.health = 58.0
			game.opponent.health = 0.0
			await _until(func() -> bool: return a.duel.phase == "result")
			if shot == "boon":
				a.gauntlet.offer.assign(["rolling_wall", "kiln_hands", "long_ride"])
			await _until(func() -> bool: return a.duel.t > 2.2)
		"intro":
			await _until(func() -> bool: return a.duel.t > 1.3)
		"round", "call", "fight", "knockout", "result", "lost", "markline":
			a.duel.skip_intro()
			a.duel.wins_player = 1 if shot != "lost" else 0
			a.duel.wins_rival = 1
			await _until(func() -> bool: return a.duel.fighting() and a.duel.t > (0.0 if shot == "round" else 2.5))
			a.duel.fight_time = 71.0
			a.duel.damage_taken = 46.0
			a.duel.perfects = 3
			a.duel.rounds = [{}, {}] as Array[Dictionary]
			if shot == "fight":
				a.duel.t = 82.4
				game.opponent.health = 44.0
				game.player.health = 71.0
			elif shot == "round":
				a.duel._enter("intro")
				a.duel.round_no = 2
				a.duel.wins_rival = 0
				game.reset_round(2)
				await _until(func() -> bool: return a.duel.t > 1.2)
			elif shot == "call":
				a.duel._enter("intro")
				game.reset_round(2)
				await _until(func() -> bool: return a.duel.fighting() and a.duel.t > 0.3)
			elif shot == "markline":
				a._marked(game, ["mason.own_stone"] as Array[String])
				await _until(func() -> bool: return game.hud._toast_t > 0.0 and game.hud._toast_t < 1.3)
			else:
				for m: String in _arg("new", "").split(",", false):      # --new=mason.own_stone  shown in this duel
					a.marks.fresh.append(m)
					a._marked(game, [m] as Array[String])
				if shot == "lost":
					for i in 4:
						a.defeat.read([{"type": "hit", "actor": game.player.id, "what": "ice", "damage": 14.0}, {"type": "hit", "actor": game.player.id, "what": "lash", "damage": 6.0}] as Array[Dictionary], game.player.id)
				(game.opponent if shot != "lost" else game.player).health = 0.0
				await _until(func() -> bool: return a.duel.phase == "ko" and a.duel.t > 1.2)
				if shot != "knockout":
					await _until(func() -> bool: return a.duel.phase == "result" and a.duel.t > 2.2)
		"trial", "trialaim", "trialwon":
			a.trial_wait = 0.0
			a.trial_time = 17.3
			game._challenge_n = 1
			game._update_challenge_text()
			_calm()
			await _until(func() -> bool: return a.trial_time > 17.6)
			if shot == "trialaim":                      # the CANCEL zone is up
				var c := game.hub.touch
				var l := c.get_layout()
				c._input(_ev(2, l.centers[Id.TECH], true))
				c._input(_drag(2, l.centers[Id.TECH] + Vector2(0.6 if l.left_handed else -0.6, -0.5) * l.aim_radius))
				await _frames(20)
			if shot == "trialwon":
				a.trial_done(game)
				await _until(func() -> bool: return a.trial_end > 1.8)
		"lesson":
			a.lesson.count = 1
			await _until(func() -> bool: return a.lesson.time > 0.8)
		"lessonline":
			# Folded, with a stone on its way.
			a._read_t = 0.0
			await _until(func() -> bool: return game.world.bodies.any(func(b: MatBody) -> bool: return b.alive and b.attack_id != 0 and b.pos.distance_to(game.player.pos) < 5.0))
		"terms":
			await _until(func() -> bool: return a.trial_wait_s - a.trial_wait > 0.7)
		"go":
			await _until(func() -> bool: return a.trial_wait < 0.4)
		"answers", "answershalf", "answerfly":
			if shot == "answerfly":            # an attack on its way, and the card helps with it
				_found(5)
			await _until(func() -> bool: return a.answers.partner.loosed and a.answers.partner._since > 9)
			if shot == "answershalf":            # between two throws, when the card is open on a phone too
				_found(5)
				await _until(func() -> bool: return not a.answers.partner.throwing and a.answers.partner._wait < 0.9)
				a.answers.last_t = 0.25
		"answersdone":
			_found(20)
			a.answers.done = true
			a.answers.next_t = 1.9
			await _until(func() -> bool: return a.answers.next_t < 1.2)
		"lessondone":
			a.lesson.step = 2
			game.world.emit("evaded", {"actor": game.player.id})
			await _until(func() -> bool: return a.lesson.done() and a._next_t < 2.4)
	game._paused = true
	await _frames(2)


## The open land: one walks and reads the first words, or gathers a great form (the picture is a film then, and only its button is left).
func _land(shot: String) -> void:
	var c := game.hub.touch
	var l := c.get_layout()
	await _frames(20)
	if shot == "land":
		await _until(func() -> bool: return game.hud._land_a > 0.95)
		c._input(_ev(0, l.stick_ghost, true))
		c._input(_drag(0, l.stick_ghost + Vector2(0.1, -0.8) * l.stick_radius))
		await _frames(24)
		return
	game.player.element = int(_arg("element", "2")) as Sim.Element
	var t := l.centers[Id.GREAT]
	c._input(_ev(2, t, true))
	c._input(_drag(2, t + Vector2(-0.3, -0.5) * l.aim_radius))
	await _until(func() -> bool: return game.player.action != null and float(game.player.action.data.get("power", 0.0)) > 0.85)
	await _frames(10)


## A staged moment of play: fingers down, gauges part spent, one challenge step done.
func _fight(shot: String) -> void:
	game.load_scenario("stone_rain")
	await _settled()
	game.activity.trial_wait = 0.0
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
			_failed = "%d live attacks, %d arrows" % [live, game.hud.arrows_shown]
		print("threat: %d live attacks, %d arrows" % [live, game.hud.arrows_shown])
	game.hud.queue_redraw()


## A rival's stone in flight towards the player.
func _stone(from: Vector3, speed: float, temp: float = Sim.AMBIENT_C) -> void:
	var b := game.world.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, from, "shot", temp)
	b.attack_id = game.world.new_attack_id()
	b.attack_owner = game.opponent.id
	b.vel = (game.player.chest() - from).normalized() * speed


## What moves in the menus, held at a few steps: slab, leaf, segment, switch.
func _motion(sp: SettingsPanel) -> void:
	_calm()
	sp.opened_at = Vector2(root.get_visible_rect().size.x * 0.92, 60.0)
	game.open_menu()
	sp._anim.pause()
	for k: float in [0.25, 0.55, 0.8]:
		sp._fold(k)
		await _save("motion_slab%02d" % roundi(k * 100))
	sp._anim.kill()
	sp._fold(1.0)
	await _frames(2)
	sp._on_nav(SettingsPanel.Page.SETTINGS)
	sp._turn.pause()
	sp._turn.custom_step(0.06)
	await _save("motion_leaf1")
	sp._turn.custom_step(0.05)
	await _save("motion_leaf2")
	sp._end_turn()
	var seg := sp.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text.to_upper() == "EXPERT" and b.is_visible_in_tree())
	if not seg.is_empty():
		(seg[0] as Button).button_pressed = true
		(seg[0] as Button).pressed.emit()
		for plate in (seg[0] as Button).get_children():
			if plate is MenuWidgets.Plate:
				plate.set_process(false)
				plate._t = MenuWidgets.SLIDE_S * 0.14
				plate.queue_redraw()
	await _save("motion_segment")
	sp.close_panel()
	await _frames(2)


## Two seconds of page changes as single pictures, 30 a second (--fixed-fps 30): opening, Practice, the Path, a step on it, Settings, and away.
## The way through the pages from the title, 30 pictures a second (--fixed-fps 30) up to --until seconds; the second stands
## in the name. What is pressed when: REEL.
const REEL := [[2.4, "page", SettingsPanel.Page.PRACTICE], [4.2, "page", SettingsPanel.Page.PATH], [5.2, "step", 7], [6.0, "step", 4],
	[7.0, "page", SettingsPanel.Page.LOOK], [7.9, "cloth", 2], [8.7, "cloth", 3], [9.5, "cloth", 1], [10.4, "page", SettingsPanel.Page.SETTINGS]]


func _reel(sp: SettingsPanel) -> void:
	RenderingServer.render_loop_enabled = true
	var due := REEL.duplicate()
	for i in int(float(_arg("until", "12.0")) * 30.0):
		while not due.is_empty() and i / 30.0 >= float(due[0][0]):
			var what: Array = due.pop_front()
			match what[1]:
				"page":
					if game.title and not sp.is_open():
						game.title.page_requested.emit(what[2])
					else:
						sp._on_nav(what[2])
				"step": sp._way.steps[what[2]].pressed.emit()
				"cloth": sp._look.buttons[what[2]].pressed.emit()
		OS.low_processor_usage_mode = false
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/reel_%07.3f.jpg" % [out_dir, i / 30.0], 0.93)
	RenderingServer.render_loop_enabled = false


func _pages_film(sp: SettingsPanel) -> void:
	_calm()
	await _frames(4)
	RenderingServer.render_loop_enabled = true
	var press := func(b: Button) -> void:
		b.button_down.emit()
		b.button_up.emit()
		b.pressed.emit()
	for i in 72:
		match i:
			2:
				sp.opened_at = Vector2(root.get_visible_rect().size.x * 0.92, 60.0)
				game.open_menu()
			14: press.call(sp._nav[SettingsPanel.Page.PRACTICE])
			26: press.call(sp._nav[SettingsPanel.Page.PATH])
			38: press.call(sp._way.steps[7])
			48: press.call(sp._way.steps[4])
			58: press.call(sp._nav[SettingsPanel.Page.SETTINGS])
		OS.low_processor_usage_mode = false      # the game turns it on for a page that stands still (see _save)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_pages_%03d.png" % [out_dir, device, i])
	RenderingServer.render_loop_enabled = false
	sp.close_panel()
	await _frames(2)


func _save(shot: String) -> void:
	if game.activity._fade_a > 0.0 and shot != "title" or game.body_views.pool.warming and not game.get_viewport().disable_3d:
		_failed = "the court is still covered" if _failed == "" else _failed
	if _failed != "":
		return
	OS.low_processor_usage_mode = false      # the game saves power on a page that stands still: nothing is drawn then, and the wait below never ends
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
