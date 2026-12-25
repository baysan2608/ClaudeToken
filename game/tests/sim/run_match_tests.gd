extends SceneTree
## Suite for tools/scripts/test_all.sh: what the simulation tests cannot reach. The layout of the match card
## (it needs a running tree), then the real game played headless (match/match_smoke.gd) in its own process,
## because it needs a fixed frame rate to run faster than the clock: result screens, rematch at another
## difficulty, the first seconds of rounds, the trial's clock, retry and next, attract mode.

var _bad := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	await _panel_holds_its_buttons()
	await _ko_headline_takes_the_free_corner()
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--fixed-fps", "60", "-s", "res://match/match_smoke.gd"], out, true)
	print("".join(out))
	print("%d passed" % 3 if code == 0 and _bad == 0 else "FAIL match smoke (exit %d, %d layout checks)" % [code, _bad])
	quit(1 if _bad > 0 else code)


func _must(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
		print("FAIL ", what)


func _finished(won: bool) -> Dictionary:
	var m := DuelMatch.new()
	m.rival_id = "warden"
	m.level = 1
	m.wins_player = 2 if won else 0
	m.wins_rival = 1 if won else 2
	m.fight_time = 95.0
	m.damage_taken = 120.0
	m.perfects = 3
	for k in m.wins_player + m.wins_rival:
		m.rounds.append({})
	m.medal = m.grade()
	m.phase = "result"
	return m.info()


## The panel grows with its content: both buttons lie inside it on phones and a tablet; it stays in the
## right half and on the screen, from the first frame on.
func _panel_holds_its_buttons() -> void:
	# Pixels and the height of the glass in mm (0: a desktop window).
	for screen: Array in [[Vector2i(1557, 720), 0], [Vector2i(1280, 592), 0], [Vector2i(1557, 720), 58], [Vector2i(2532, 1170), 64], [Vector2i(1280, 720), 58], [Vector2i(960, 720), 119]]:
		var size: Vector2i = screen[0]
		UiScale.dpi_override = size.y / float(screen[1]) * 25.4 * UiScale.window_scale(root) if screen[1] > 0 else 0.0
		for won: bool in [true, false]:
			var vp := SubViewport.new()
			vp.size = size
			root.add_child(vp)
			var card := MatchCard.new()
			vp.add_child(card)
			var d := _finished(won)
			var what := "%s, %d mm, %s" % [size, screen[1], "won" if won else "lost"]
			for k in 4:
				d.phase_time = 1.5 * k
				card.show_state(d, {"active": false})
				await process_frame
				var panel := card.panel_rect()
				_must(Rect2(Vector2.ZERO, Vector2(size)).encloses(panel) or k == 0, "%s: on the screen %s" % [what, panel])
				if k == 0:
					continue
				_must(panel.position.x > size.x * 0.5 - 24.0, "%s: right half %s" % [what, panel])
				_must(panel.encloses(card.next_rect()) and card.next_rect().size.y >= 40.0, "%s: Next inside (%s in %s)" % [what, card.next_rect(), panel])
				if won:
					_must(panel.encloses(card.again_rect()) and card.again_rect().has_area(), "%s: Rematch inside" % what)
					_must(not card.again_rect().intersects(card.next_rect()), "%s: apart" % what)
			vp.queue_free()
	UiScale.dpi_override = 0.0


func _ko_headline_takes_the_free_corner() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1557, 720)
	root.add_child(vp)
	var card := MatchCard.new()
	vp.add_child(card)
	await process_frame
	card.match_info = {"active": true, "phase": "ko", "headline": "Warden down"}
	for at: Rect2 in [Rect2(-0.9, -0.9, 0.7, 0.7), Rect2(0.2, -0.9, 0.7, 0.7), Rect2(-0.3, -0.8, 0.5, 1.4)]:
		card.place_call([at, Rect2(-0.2, 0.0, 0.1, 0.4)])
		_must(card.call_box(card._call_right, card._call_at.y).intersection(at).get_area() == 0.0, "KO headline clear of the fallen fighter at %s" % at)
	card.place_call([])
	_must(not card._call_right and card._call_at.y > 0.5, "KO headline low left when nothing is in the way")
	vp.free()
