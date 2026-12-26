extends "res://tests/ui/render_hud_screenshot.gd"
## Stills of what brings somebody back: a Gauntlet run that was left (title, Practice, its choice, its pause page).
##   tools/scripts/godot.sh --render -s res://tests/ui/render_return.gd -- --device=se --take=runtitle,runpractice --out=/tmp/shots
## --take  runtitle | runpractice | runchoice | runpause (each works by itself)


## A Standard run after three wins; `choosing`: the third boon is still to be chosen.
func _left_run(choosing: bool) -> void:
	var r := Gauntlet.create(1, 12)
	var m := DuelMatch.new()
	m.to_win = 1
	m.wins_player = 1
	m.fight_time = 31.0
	m.damage_taken = 28.0
	m.rounds.append({})
	for i in 3:
		r.record(m, 58.0)
		if i < 2 or not choosing:
			r.choose(r.offer[0])
	game.progress.seen["epilogue"] = true
	game.progress.run = r.to_dict()
	game.progress.last_scenario = Gauntlet.ID


## Straight into a court: its effects are not prepared beforehand (that takes minutes on the software renderer, and with --flat it never ends).
func _open_court(id: String) -> void:
	game._warm_tier = game.quality
	for a in ArenaMap.ids():
		for t in ArenaView.themes_for(a):
			game._warmed["%s/%s" % [a, t]] = true
	if game.title:
		game._drop_title()
		game._paused = false
		game.hub.process_mode = Node.PROCESS_MODE_INHERIT
		game.hub.controls_visible = true
		game.activity.stop_attract(game, id)
		game._apply_settings()
	else:
		game.load_scenario(id)
	await _frames(3)


func _shot(shot: String) -> void:
	var sp := game.hub.settings_panel
	match shot:
		"runtitle":
			_left_run(false)
			game._refresh_menu()
			await _until(func() -> bool: return game.activity.duel == null or game.activity.duel.fighting() and game.activity.duel.t > 2.0 or not game.activity.attract)
			await _save(shot)
		"runpractice":
			_left_run(false)
			await _open_court("molten_exchange")
			_left_run(false)
			sp.set_practice_items(Scenarios.practice_items(game.progress))
			game.open_menu(SettingsPanel.Page.PRACTICE)
			await _frames(20)
			await _save(shot)
			sp.close_panel()
			await _frames(2)
		"runchoice", "runpause":
			_left_run(shot == "runchoice")
			await _open_court(game.next_up())
			if shot == "runpause":
				game.activity.duel.skip_intro()
				await _until(func() -> bool: return game.activity.duel.fighting())
				game.open_menu()
				await _frames(20)
				await _save(shot)
				sp.close_panel()
				await _frames(2)
				return
			await _until(func() -> bool: return game.activity.duel.t > 2.2)
			game._paused = true
			await _frames(2)
			await _save(shot)
			game._paused = false
		_:
			await super(shot)
