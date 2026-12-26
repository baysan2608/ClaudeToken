extends "res://tests/ui/render_hud_screenshot.gd"
## Stills of the first minutes on a new save: the title, Play pressed while the court is loaded, the opening line, and every step of the
## first three lessons as its card opens and once it has folded. The steps are ticked off for the player.
##   tools/scripts/godot.sh --render -s res://tests/ui/render_start.gd -- --device=se --save=fresh --take=start --out=/tmp/shots
## --take   start (all of it) | loading | opening | les_move | les_guard | les_earth | cover | resume | trialskip | gauges | marks

const LESSONS: Array[String] = ["les_move", "les_guard", "les_earth"]


func _shot(shot: String) -> void:
	match shot:
		"start":
			for s: String in ["title", "loading", "opening", "les_move", "les_guard", "les_earth"]:
				await _shot(s)
		"title":
			await super(shot)
		"loading":
			game.title.hold(game.title.target)
			game.title.loaded = 0.45
			game.title._shown = 0.45
			await _save(shot)
			game.title.waiting = ""
			game.title._build()
		"opening":
			game.leave_title()
			await _until(func() -> bool: return game.title == null and not game.body_views.pool.warming and game.activity.telling)
			for at: float in [0.5, 1.6, 3.6]:
				await _until(func() -> bool: return game.hud.match_hud._told_t >= at or not game.activity.telling)
				await _held("opening_%02d" % int(at * 10.0))
		"les_move", "les_guard", "les_earth":
			await _lesson(shot)
		"cover":
			# Another court for the first time: what stands there while its effects are prepared.
			if game.title != null:
				game.leave_title("les_guard")
			await _until(func() -> bool: return game.title == null and not game.body_views.pool.warming and root.get_node_or_null(^"WarmCover") == null)
			game.load_scenario("duel_tide")
			RenderingServer.render_loop_enabled = true
			var t0 := Time.get_ticks_msec()
			while game.body_views.pool.warming and (root.get_node_or_null(^"WarmCover") == null or root.get_node(^"WarmCover")._shown < 0.4):
				await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, device, shot])
			print("cover: %d ms after the call, still warming: %s" % [Time.get_ticks_msec() - t0, game.body_views.pool.warming])
		"resume":
			await _enter("duel_mason")
			game.activity.duel.skip_intro()
			await _until(func() -> bool: return game.activity.duel.fighting() and game.activity.duel.t > 1.0)
			game.open_menu()
			await _frames(20)
			game.hub.settings_panel.close_panel()
			await _until(func() -> bool: return game._count < Game.RESUME_S * 0.55)
			await _held(shot)
		"trialskip":
			await super("pausetrial")
		"gauges":
			await _enter("spar")
			game.coach.stop(false)
			_calm()
			game.open_menu()
			var sp := game.hub.settings_panel
			sp._on_nav(SettingsPanel.Page.CONTROLS)
			await _frames(10)
			for sc in sp.find_children("*", "ScrollContainer", true, false):
				(sc as ScrollContainer).scroll_vertical = 100000
			await _frames(10)
			await _save(shot)
			sp.close_panel()
		"marks":
			# Fire in hand, a stone to melt and the rival elsewhere: both are framed.
			await _enter("duel_ember")
			game.activity.duel.skip_intro()
			await _until(func() -> bool: return game.activity.duel.fighting() and game.activity.duel.t > 0.4)
			game.player.element = Sim.Element.FIRE
			await _frames(12)
			await _held(shot)
		_:
			await super(shot)


## A court's first visit is warmed up behind a cover, which needs frames that are really drawn.
func _until(ok: Callable, limit_s: float = 90.0) -> void:
	var t0 := Time.get_ticks_msec()
	var warm := -1
	while not ok.call():
		var now := Time.get_ticks_msec()
		if game.body_views.pool.warming and warm < 0:
			warm = now
		elif warm >= 0 and not game.body_views.pool.warming:
			print("behind the cover for %d ms" % (now - warm))
			warm = -1
			t0 = now
		if warm < 0 and now - t0 > limit_s * 1000.0:
			push_error("waited %.0f s for nothing" % limit_s)
			break
		RenderingServer.render_loop_enabled = warm >= 0
		await process_frame
	RenderingServer.render_loop_enabled = false


func _held(shot: String) -> void:
	game._paused = true
	await _frames(2)
	await _save(shot)
	game._paused = false


func _lesson(id: String) -> void:
	if game.title != null:
		game.leave_title(id)
		await _until(func() -> bool: return game.title == null)
	elif game.scenario_id != id:
		game.load_scenario(id)
	await _until(func() -> bool: return not game.body_views.pool.warming and not game.activity.telling)
	var a := game.activity
	for i in a.lesson.steps.size():
		var from := a.lesson.time
		await _until(func() -> bool: return a.lesson.step == i and a._shown_t >= 0.6 or a.lesson.time - from > 6.0)
		await _held("%s_%d_a" % [id, i + 1])
		if i == 0 or a.under_fire():
			from = a.lesson.time
			await _until(func() -> bool: return a.lesson.time - from > a.read_time() + 0.8 or a.lesson.step > i)
			await _held("%s_%d_b" % [id, i + 1])
		if a.lesson.step == i:
			for k in a.lesson.goal() - a.lesson.count:
				_fulfil(a.lesson.current())
				await _frames(4)
		await _until(func() -> bool: return a.lesson.step > i, 10.0)
	await _until(func() -> bool: return a.lesson.time > 0.0 and a._next_t < 1.2, 10.0)
	await _held("%s_done" % id)


## Does what a step asks for, as far as the lesson can tell.
func _fulfil(s: Dictionary) -> void:
	var p := game.player
	if s.has("travel"):
		game.activity.lesson._travel = 1000.0
	elif s.has("focus_below"):
		p.focus = 4.0
	elif s.has("focus_above"):
		p.focus = 70.0
	elif s.has("element"):
		p.element = int(s.element)
	else:
		var e: Dictionary = (s.get("is", {}) as Dictionary).duplicate()
		e[s.get("by", "actor")] = p.id
		if e.get("move", "") == "water_attack":
			p.element = Sim.Element.WATER
		if s.has("by"):
			e["actor"] = game.world.actors[1].id
		e.merge({"body": -1, "pos": p.chest()})
		game.world.emit(s.on, e)
