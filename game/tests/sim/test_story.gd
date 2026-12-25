extends TestCase
## The words of the game: complete, short enough for where they stand, and told once.


func test_every_rival_has_their_words() -> void:
	for id: String in Rivals.ORDER:
		for k in Story.RIVAL_KEYS:
			var line := Story.text("%s.%s" % [id, k])
			check(line != "", "%s.%s is written" % [id, k])
			# The answer is read in the 1.2 s after the cut, the first line in the 1.9 s before it.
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
