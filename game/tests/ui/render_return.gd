extends "res://tests/ui/render_hud_screenshot.gd"
## Stills of what brings somebody back: a Gauntlet run that was left (title, Practice, its choice, its pause page), the second meetings and
## the levels won on (path page, Practice, the result card of a first win on Expert, the Look page).
##   tools/scripts/godot.sh --render -s res://tests/ui/render_return.gd -- --device=se --take=runtitle,runpractice --out=/tmp/shots
## --take  night (the first night: its line, the button with the first stone in the air, the stone melting, the wave that lands)
##         | runtitle | runpractice | runchoice | runpause | lvpath | lvpractice | lvlook | lvresult | lvrelaxed (each works by itself)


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


## A save far on: the first five won on every level there is, two of the second meetings done.
func _levels(experts: int = 3) -> void:
	var pr := game.progress
	for ch in TrainingPath.CHAPTERS.slice(0, 5):
		for id: String in ch.items:
			pr.items[id] = true
	for i in Rivals.ORDER.size():
		var id: String = "duel_" + Rivals.ORDER[i]
		pr.won_on[id] = 2 if i < experts else (1 if i == 3 else 0)
		pr.medals[id] = [3, 2, 1, 3, 2][i]
	pr.items["duel_mason_2"] = true
	pr.won_on["duel_mason_2"] = 1
	pr.medals["duel_mason_2"] = 2
	for k: String in ["opening", "epilogue", "prologue"]:
		pr.seen[k] = true
	pr.last_scenario = "duel_mason_2"


## Straight into a court: its effects are not prepared beforehand (that takes minutes on the software renderer, and with --flat it never ends).
func _open_court(id: String) -> void:
	game._warm_tier = game.quality
	for a in ArenaMap.ids():
		for t in ArenaView.themes_for(a):
			game._warmed["%s/%s" % [a, t]] = true
	if game.title:
		game._drop_title()
		game.cam.cam.transform = Transform3D.IDENTITY      # the title had taken it along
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
		"lvpath", "lvpractice", "lvlook":
			_levels()
			await _open_court("molten_exchange")
			_levels()
			sp.set_practice_items(Scenarios.practice_items(game.progress))
			game.open_menu({"lvpath": SettingsPanel.Page.PATH, "lvpractice": SettingsPanel.Page.PRACTICE, "lvlook": SettingsPanel.Page.LOOK}[shot])
			await _frames(20)
			for sc: ScrollContainer in sp.find_children("*", "ScrollContainer", true, false):
				if sc.is_visible_in_tree() and shot != "lvlook":
					await _save(shot)
					sc.scroll_vertical = 100000
					await _frames(12)
					await _save(shot + "_end")
					break
			if shot == "lvlook":
				await _save(shot)
			sp.close_panel()
			await _frames(2)
		"lvresult", "lvrelaxed":
			_levels(4 if shot == "lvresult" else 0)
			var level := 2 if shot == "lvresult" else 0
			await _open_court("duel_warden_2@%d" % level)
			if shot == "lvresult":
				game.progress.medals.erase("duel_warden")
			var a := game.activity
			a.duel.skip_intro()
			a.duel.wins_player = 1
			await _until(func() -> bool: return a.duel.fighting() and a.duel.t > 2.5)
			a.duel.fight_time = 71.0
			a.duel.damage_taken = 46.0
			a.duel.perfects = 3
			a.duel.rounds = [{}, {}] as Array[Dictionary]
			game.opponent.health = 0.0
			await _until(func() -> bool: return a.duel.phase == "result" and a.duel.t > 2.2)
			await _save(shot)
		"night":
			game.activity.demo_skill = 0.8
			await _open_court(Prologue.ID)
			var p: Prologue = game.activity.prologue
			await _until(func() -> bool: return game.activity._staged.t > 2.0)
			await _save(shot + "_1")
			await _until(func() -> bool: return p.phase == "lift" and p.t > 0.9)
			await _save(shot + "_2")
			await _until(func() -> bool: return p.phase == "melt" and p.step(game.world, game.player) == 2 and not game.hud.lesson_card.ticked())
			await _save(shot + "_3")
			await _until(func() -> bool: return p.phase == "hurt" and p.t > 0.1)
			await _save(shot + "_4")
			game.activity.demo_skill = -1.0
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
