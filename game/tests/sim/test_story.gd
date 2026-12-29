extends TestCase
## The words of the game: complete, short enough for where they stand, and told once.


func test_every_rival_has_their_words() -> void:
	var said := {}
	for id: String in Rivals.ORDER + Rivals.SECOND.keys():
		for k in Story.RIVAL_KEYS:
			var line := Story.text("%s.%s" % [id, k])
			check(line != "" and not said.has(line), "%s.%s is written, and nobody else says it" % [id, k])
			said[line] = true
			# The answer is read in about two seconds around the cut, the first line in the 1.9 s before it.
			check(line.length() <= (20 if k == "before.you" else 50), "%s.%s is short (%d letters)" % [id, k, line.length()])
		for when: String in ["before", "won", "lost"]:
			var ex := Story.exchange(id, when)
			check(ex.size() == (1 if when == "lost" else 2) and ex[0].them, "%s %s: at most two lines, theirs first" % [id, when])


func test_the_endings_lines_and_shots_fit_their_time() -> void:
	var last := -1.0
	for q in Epilogue.LINES:
		var words := Story.text(q.key).split(" ").size()
		var secs: float = q.to - q.from - 0.8
		check(words > 0 and words / secs < 3.4, "%s can be read in its time (%.1f words a second)" % [q.key, words / secs])
		check(q.from > last and not (q.from < Epilogue.CLEAR_AT and q.to > Epilogue.CLEAR_AT), "%s: one after the other, none over the cover" % q.key)
		last = q.to
	var a := ArenaMap.make("cistern")
	for q in Epilogue.SHOTS:
		for k in 21:
			var eye: Vector3 = (q.eye as Vector3).lerp(q.eye_to, k / 20.0)
			check(a.push_out(eye, 0.2).distance_to(eye) < 0.001 and eye.y > a.ground_height(eye.x, eye.z, eye.y) + 0.3, "the shot at %.0f s stays out of walls and floor (%s)" % [q.at, eye])


## Heads and shoulders of both inside the picture, clear of the bars, at both ends of the first three shots (the last one is
## the court's), on every shape of screen.
func test_the_endings_shots_hold_both_of_them_on_every_screen() -> void:
	var places := [[Vector3(-0.35, 0.22, 0.0), Vector3(1.15, 0.22, -0.75)], [Vector3(1.25, 0.22, -0.5), Vector3(1.05, 0.22, 0.65)]]
	for screen: Vector2 in [Vector2(1366, 1024), Vector2(1280, 800), Vector2(1334, 750), Vector2(2556, 1179), Vector2(2778, 1284)]:
		var edge := 1.0 - 2.0 * Epilogue.bar(screen)
		check(edge > 0.6 and screen.x / (screen.y * edge) < 2.6, "%s: bars of a sensible height (%.2f)" % [screen, edge])
		for i in 3:
			var q := Epilogue.SHOTS[i]
			var rig := CameraRig.new()
			rig.arena = ArenaMap.make("cistern")
			rig.aspect = screen.x / screen.y
			rig.play_scene(q.eye, q.look, q.fov, 8.0, q.eye_to, q.look_to)
			for k in 2:
				rig.update_rig(0.01, Vector3.ZERO, null, null)
				for at: Vector3 in places[0 if q.at < Epilogue.CLEAR_AT else 1]:
					var b := rig.screen_box(at + Vector3(0, 1.3, 0), 0.32, 0.5)
					check(b.has_area() and b.position.x > -0.95 and b.end.x < 0.95 and b.position.y > -edge and b.end.y < edge, "%s, shot %d, %s: head and shoulders in the picture (%s)" % [screen, i + 1, "start" if k == 0 else "end", b])
				rig._shot_t = 8.0
			rig.free()


func test_an_ending_is_owed_until_it_is_shown() -> void:
	var p := Progression.scratch()
	check(not p.ending_owed() and not p.ending_earned(), "not before the Warden is beaten")
	p.finish_item("duel_warden", 1, 90.0)
	check(p.ending_owed() and p.ending_earned() and Progression.load_from(p.path).ending_owed(), "from then on, also after a restart")
	p.tell_once("epilogue")
	check(not p.ending_owed() and p.ending_earned(), "shown: only the About page has it")
	DirAccess.remove_absolute(p.path)


func test_the_answer_can_be_read() -> void:
	var full := 0.0
	for k in int(DuelMatch.INTRO_S * 60.0):
		full += Sim.DT if MatchHud.answer_alpha("intro", k * Sim.DT) > 0.95 else 0.0
	for k in 60:
		full += Sim.DT if MatchHud.answer_alpha("fight", k * Sim.DT) > 0.95 else 0.0
	check(full > 1.9, "the player's answer stands for %.1f s" % full)
	check(MatchHud.answer_alpha("fight", MatchHud.ANSWER_OUT_S) == 0.0, "and is gone early in the fight")


func test_a_story_is_told_once_and_a_reset_forgets_it() -> void:
	var p := Progression.scratch()
	check(p.tell_once("epilogue") and not p.tell_once("epilogue"), "once")
	check(Progression.load_from(p.path).seen.has("epilogue"), "also after a restart")
	p.reset()
	check(p.seen.is_empty() and Progression.load_from(p.path).seen.is_empty(), "a new start is a new start")
	var cf := ConfigFile.new()
	cf.set_value("path", "seen", {"epilogue": 3})
	cf.save(p.path)
	check(Progression.load_from(p.path).seen.is_empty(), "damage reads as nothing seen")
	DirAccess.remove_absolute(p.path)
