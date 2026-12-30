extends SceneTree
## Measurement tool, not a test: how long each score layer is up over AI-against-AI duels, run faster than
## real time through the real sim and the real MusicDirector. Retune MusicIntensity against this.
##   godot.sh --headless -s res://tests/audio/measure_layers.gd [-- --minutes=1.5 --seeds=8 --set=kiln]

const SCENARIOS: Array[String] = ["spar", "molten_exchange"]
const PLAYER_AI := {"elements": [0, 2], "aggression": 0.5, "counter": 0.6, "reaction": 0.34}
const NEW_ROUND_S := 2.5         # Game.KO_RESET_S


func _initialize() -> void:
	var minutes := 1.5
	var seeds := 8
	var set_id := "court"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--minutes="):
			minutes = float(a.substr(10))
		elif a.begins_with("--seeds="):
			seeds = int(a.substr(8))
		elif a.begins_with("--set="):
			set_id = a.substr(6)
	var m := MusicDirector.new()
	root.add_child(m)
	m.force(set_id)
	var clock := [0.0]
	m.position_source = func() -> float: return clock[0]
	var loop_s := m.deck.loop_s
	var progress := Progression.new()
	progress.path = "user://measure_progress.cfg"
	for scenario in SCENARIOS:
		var up := [0, 0, 0, 0]
		var frames := 0
		var rounds := 0
		for sd in seeds:
			var r := {}
			var rival: AiBrain
			var me: AiBrain
			var down_t := NEW_ROUND_S
			for i in 4:
				m.deck.gains[i] = 0.0
				m.deck.hold[i] = 0.0
				m.deck.entering[i] = 0
			m.intensity.reset()
			m.intensity.value = 0.0
			for tick in int(minutes * 60.0 * Sim.HZ):
				if down_t >= NEW_ROUND_S:
					down_t = 0.0
					rounds += 1
					r = Scenarios.build(scenario, progress, sd * 13 + 1 + rounds * 101)
					rival = AiBrain.new(r.world, r.opponent, r.ai_cfg, sd * 7 + 3 + rounds)
					me = AiBrain.new(r.world, r.player, PLAYER_AI, sd * 11 + 5 + rounds)
					r.player.lock_target = r.opponent.id
					r.opponent.lock_target = r.player.id
					m.intensity.reset()
				var w: CombatWorld = r.world
				w.step({r.player.id: me.think(Sim.DT), r.opponent.id: rival.think(Sim.DT)})
				for e: Dictionary in w.take_events():
					m.intensity.on_event(e)
				var down: bool = r.player.health <= 0.0 or r.opponent.health <= 0.0
				if tick % 6 == 0:
					m.intensity.knocked_out = down
					m.intensity.evaluate(w, r.player.id)
				clock[0] = fmod(tick * Sim.DT, loop_s)
				m.update(Sim.DT)
				frames += 1
				for i in 4:
					up[i] += 1 if m.gains[i] > 0.5 else 0
				if down:
					down_t += Sim.DT
		print("%-16s %4.1f min, %2d rounds: layer up (gain over 0.5)  pulse %4.1f%%  drums %4.1f%%  tension %4.1f%%" % [
			scenario, frames * Sim.DT / 60.0, rounds, 100.0 * up[1] / frames, 100.0 * up[2] / frames,
			100.0 * up[3] / frames])
	m.free()
	quit()
