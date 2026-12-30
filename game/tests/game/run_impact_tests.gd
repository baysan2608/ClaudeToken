extends SceneTree
## What the player gets of a contact, in the running game: event by event, what sounds, what the hand feels, how long the world
## stands still. The simulation's part is in tests/sim (test_weight, test_warnings, test_perfect_guard).
##   tools/scripts/godot.sh --headless -s res://tests/game/run_impact_tests.gd [-- --only=knockout]
## Plays in a process of its own with a fixed frame rate, like run_game_tests.gd.

const DIR := "user://impact_tests/"
const ELEMENTS := ["earth", "water", "fire", "air"]

var g: Game
var fails: Array[String] = []
var checks := 0
var now := ""


func _initialize() -> void:
	if not "--child" in OS.get_cmdline_user_args():
		var args: Array = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--fixed-fps", "60", "-s",
			"res://tests/game/run_impact_tests.gd", "--", "--child"]
		args.append_array(OS.get_cmdline_user_args())
		var out: Array = []
		var code := OS.execute(OS.get_executable_path(), args, out, true)
		var said := "".join(out)
		print(said)
		quit(code if code != 0 or not said.contains("SCRIPT ERROR") else 1)
		return
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	DirAccess.make_dir_recursive_absolute(DIR)
	root.size = Vector2i(1280, 720)
	Haptics.hardware_enabled = false
	var s := GameSettings.new()
	s.storage_path = DIR + "settings.cfg"
	GameSettings.set_current(s)
	g = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(5)
	var n := 0
	for m in get_script().get_script_method_list():
		if not String(m.name).begins_with("test_") or only != "" and not String(m.name).contains(only):
			continue
		now = m.name
		var before := fails.size()
		await call(m.name)
		n += 1
		print("  %s  %s" % ["ok   " if fails.size() == before else "FAIL ", m.name])
	g.queue_free()
	await _frames(3)
	print("")
	for f in fails:
		print("FAIL  ", f)
	print("Impact tests: %d tests, %d checks, %d failures" % [n, checks, fails.size()])
	AudioDirector.wait_for_mixer()
	quit(0 if fails.is_empty() else 1)


func _must(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		fails.append("%s: %s" % [now, what])
	return ok


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(ok: Callable, limit: int) -> bool:
	for i in limit:
		if ok.call():
			return true
		await process_frame
	return ok.call()


## A round of a duel against a rival who only stands there.
func _fight(id: String = "duel_mason") -> void:
	if g.title:
		g.leave_title(id)
	else:
		g.load_scenario(id)
	await _until(func() -> bool: return g.title == null and g.scenario_id == id and g.activity._fade_a <= 0.0, 300)
	g.activity.skip()
	await _until(func() -> bool: return g.activity.duel != null and g.activity.duel.phase == "fight", 400)
	_still()
	await _frames(30)


func _still() -> void:
	g.ai.cfg["elements"] = []
	g.ai._next_attack = 1e9


func _hush() -> void:
	g.audio.stop_all_loops()
	for v in g.audio.pool.voices:
		v.player.stop()


## What plays now, loops left out: group -> how many.
func _heard() -> Dictionary:
	var out := {}
	for v in g.audio.pool.voices:
		if v.player.playing and v.group != "" and not v.group.ends_with("_loop"):
			out[v.group] = int(out.get(v.group, 0)) + 1
	return out


func _give(evs: Array[Dictionary]) -> void:
	g.audio.sim_tick(evs)
	g.activity.impact.feel(g.world, evs, g.player.id, g.cam, g.audio)
	g.fx.handle(evs)


func test_every_contact_that_weighs_something_is_heard() -> void:
	await _fight()
	var me := g.player.id
	var him := g.opponent.id
	var kinds: Array[Dictionary] = [
		{"type": "hit", "damage": 8.0, "balance": 14.0, "kind": "stone", "result": "hit"},
		{"type": "hit", "damage": 14.0, "balance": 40.0, "kind": "air", "result": "knockdown"},
		{"type": "slam", "damage": 5.0, "speed": 9.0, "at": Vector3(3, 0.2, 3), "dir": Vector3(1, 0, 0)},
		{"type": "block", "damage": 1.0, "full_damage": 14.0, "full_balance": 40.0, "kind": "stone", "attack": 1},
		{"type": "stagger", "kind": "guard_break"},
		{"type": "perfect_deflect", "kind": "stone", "attack": 1},
		{"type": "lightning_redirect"},
	]
	for k in kinds:
		for sides: Array in [[me, him], [him, me]]:
			var e := k.duplicate()
			e["actor"] = sides[0]
			e["attacker"] = sides[1]
			e["tick"] = g.world.tick
			_must(Impact.power(e) > 0.3, "%s weighs %.2f" % [e.type, Impact.power(e)])
			_hush()
			_give([e] as Array[Dictionary])
			_must(not _heard().is_empty(), "%s on %s is heard" % [e.type, "me" if sides[0] == me else "them"])
			await _frames(3)
	# and a guard is heard and held according to what it stopped
	var light := {"type": "block", "actor": me, "attacker": him, "full_damage": 6.0, "full_balance": 8.0}
	var heavy := {"type": "block", "actor": me, "attacker": him, "full_damage": 15.0, "full_balance": 40.0}
	_must(Impact.power(heavy) > Impact.power(light) + 0.15 and Impact.power(heavy) <= 0.5, "a guard under a heavy blow weighs more (%.2f, %.2f), never as much as a hit" % [Impact.power(light), Impact.power(heavy)])
	_must(HitStop.guard_ticks(Impact.full(light)) == 0 and HitStop.guard_ticks(Impact.full(heavy)) in [1, 2], "and holds for %d" % HitStop.guard_ticks(Impact.full(heavy)))


func test_an_evade_through_an_attack_tells_of_it_once() -> void:
	await _fight()
	_hush()
	var p := g.player
	var o := g.opponent
	p.iframes = 0.3
	Haptics.reset_for_tests()
	for k in 5:                # a flurry: five blows of it go past
		g.world.hit_actor(p, {"attacker": o.id, "attack_id": g.world.new_attack_id(), "damage": 9.0, "balance": 12.0, "kind": "fire", "from": o.chest()})
		await _frames(2)
	await _frames(4)
	var h := _heard()
	_must(int(h.get("near_miss", 0)) == 1, "one rush past the ear (%s)" % h)
	_must(Haptics.pulse_count == 1 and Haptics.last_kind == "near", "one pulse (%d, %s)" % [Haptics.pulse_count, Haptics.last_kind])
	await _until(func() -> bool: return g.fx._slowmo <= 0.0, 30)
	_must(FightSpeed.beat() == 1.0, "and the beat is over again")
	await _frames(30)
	p.iframes = 0.0


func test_a_knockout_stands_still_and_is_felt_twice() -> void:
	for lose: bool in [false, true]:
		await _fight()
		var loser := g.player if lose else g.opponent
		var by := g.opponent if lose else g.player
		# A flurry has only just held the world: the knockout holds it all the same.
		g.activity.hit_stop._cool = HitStop.GAP
		loser.health = 1.0
		var kinds: Array[String] = []
		Haptics.reset_for_tests()
		g.world.hit_actor(loser, {"attacker": by.id, "attack_id": g.world.new_attack_id(), "damage": 9.0, "balance": 12.0, "kind": "air", "from": by.chest()})
		await _until(func() -> bool: return g.activity.duel.phase == "ko", 20)
		kinds.append(Haptics.last_kind)
		var tick := g.world.tick
		var held := 0
		while g.world.tick == tick and held < 40:
			_must(FightSpeed.pace() == 1.0, "the slow fall waits for the hold")
			await physics_frame
			held += 1
		_must(held >= 5 and held <= 9, "%s: the world stands still for %d ticks" % ["lost" if lose else "won", held])
		await _frames(3)
		_must(is_equal_approx(FightSpeed.pace(), GameActivity.KO_SCALE), "then it goes slowly (%.2f)" % FightSpeed.pace())
		_must(Engine.physics_ticks_per_second == 24, "the body with it (%d ticks a second)" % Engine.physics_ticks_per_second)
		_must(kinds[0] == "knockout", "%s: the strongest pulse (%s)" % ["lost" if lose else "won", kinds[0]])
		Haptics._last_ms = -100000                 # the test runs faster than the clock the gap between pulses is counted on
		_must(await _until(func() -> bool: return Haptics.last_kind == "body_down", 200), "and another when the body lands (%s)" % Haptics.last_kind)
		var fall: BodyFall = (g.fighters[loser.id] as FighterView).rig.fall
		_must(await _until(func() -> bool: return fall.trunk_down() and FightSpeed.pace() == 1.0, 200), "slow until he lies, then at its own pace again (%.2f)" % FightSpeed.pace())
		var other := g.fighters[by.id] as FighterView
		_must(await _until(func() -> bool: return other.rig.stance == LocomotionBlender.C.IDLE, 60), "and whoever won stands easy")


## Keeps in `out` where head and hands are drawn (after every layer of the rig), in the fighter's own space.
func _watch(fv: FighterView, out: Array[Vector3]) -> void:
	var sk := fv.rig.get_skeleton()
	sk.skeleton_updated.connect(func() -> void:
		var k := 0
		for s: int in [FighterAnimRig.S.HEAD, FighterAnimRig.S.HAND_L, FighterAnimRig.S.HAND_R]:
			out[k] = sk.get_bone_global_pose(fv.rig._bi[s]).origin
			k += 1)


## How far they are, on average, from the nearest moment of the stance (m).
static func _apart(now_: Array[Vector3], stance: Array[Array]) -> float:
	var best := INF
	for b in stance:
		best = minf(best, ((b[0] as Vector3).distance_to(now_[0]) + (b[1] as Vector3).distance_to(now_[1]) + (b[2] as Vector3).distance_to(now_[2])) / 3.0)
	return best


## Thrown off by your perfect guard he looks open for as long as he is: nothing like his stance until a tenth of a second before he is free.
func test_a_striker_thrown_off_looks_open_until_he_is_free() -> void:
	for id: String in ["duel_mason", "duel_ember", "duel_vane"]:
		await _fight(id)
		var p := g.player
		var o := g.opponent
		p.pos = Vector3(0, p.pos.y, 4.0)
		o.pos = Vector3(0, o.pos.y, 1.2)
		var fv: FighterView = g.fighters[o.id]
		var drawn: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
		_watch(fv, drawn)
		await _frames(40)
		var stance: Array[Array] = []               # it breathes: a whole round of it
		for k in 320:
			await _frames(1)
			stance.append(drawn.duplicate())
		g.world.start_action(o, "fire_attack", ActorIntent.new())
		o.action.phase = ActionInst.P.ACTIVE
		var secs := g.world.open_after(o.action)
		g.world.rebuff(o, p, secs)
		_must(o.stun_kind == "rebuff" and secs > 0.4, "%s: he stands open for %.2f s" % [id, secs])
		var least := 9.0
		var early := 0.0
		var said: Array[String] = []
		while o.stun > 0.0:
			await _frames(1)
			var d := _apart(drawn, stance)
			if secs - o.stun > 0.25 and o.stun > 0.12:      # after the swing from back to front
				least = minf(least, d)
			if secs - o.stun < 0.2:
				early = maxf(early, d)
			if int(o.stun * 60.0) % 6 == 0:
				said.append("%.2f" % d)
		_must(early > 0.3, "%s: he is thrown (%.2f m; %s)" % [id, early, said])
		_must(least > 0.15, "%s: and stays out of his stance (%.2f m at the least; %s)" % [id, least, said])
		await _frames(4)
		_must(fv._one_shot_t <= 0.0 and g.fx._reeling.is_empty() and fv._cur != "stagger", "%s: then the body is his again (%s)" % [id, fv._cur])
		# Struck while he stands open: the blow is what is seen.
		g.world.rebuff(o, p, secs)
		await _frames(12)
		_must(fv._cur == "stagger", "%s: thrown off again (%s)" % [id, fv._cur])
		g.world.hit_actor(o, {"attacker": p.id, "attack_id": g.world.new_attack_id(), "damage": 14.0, "balance": 30.0, "kind": "fire", "from": p.chest()})
		await _until(func() -> bool: return g.fx._reeling.is_empty(), 12)
		await _frames(2)
		_must(fv._cur != "stagger", "%s: the answer lands on him, not on the reeling (%s)" % [id, fv._cur])
		await _frames(60)


## Your perfect guard right after another contact: held all the same, and the slow beat begins with the first tick after the hold.
func test_a_perfect_guard_in_a_flurry_is_felt() -> void:
	await _fight()
	var p := g.player
	var o := g.opponent
	g.settings.slowmo_assist = false
	for before: bool in [false, true]:
		await _frames(40)
		if before:
			g.world.hit_actor(o, {"attacker": p.id, "attack_id": g.world.new_attack_id(), "damage": 9.0, "balance": 12.0, "kind": "fire", "from": p.chest()})
			await _until(func() -> bool: return g.activity.hit_stop._freeze > 0, 5)
			await _until(func() -> bool: return not g.activity.hit_stop.busy(), 10)
			for k in 5:
				await physics_frame
		g.world.emit("perfect_deflect", {"actor": p.id, "attacker": o.id, "attack": g.world.new_attack_id(), "kind": "fire"})
		await _until(func() -> bool: return g.activity.hit_stop.busy(), 5)
		var tick := g.world.tick
		var held := 0
		while g.world.tick == tick and held < 20:
			_must(FightSpeed.beat() == 1.0, "the slow beat waits for the hold")
			await _frames(1)
			held += 1
		_must(held >= 4 and held <= 6, "%s: the world stands still for %d ticks" % ["after a hit" if before else "alone", held])
		await _frames(1)
		_must(FightSpeed.beat() < 1.0, "%s: and goes slowly at once (%.2f)" % ["after a hit" if before else "alone", FightSpeed.beat()])
		await _until(func() -> bool: return FightSpeed.beat() == 1.0, 60)
		_must(FightSpeed.beat() == 1.0, "until it is over")


func test_your_blow_that_throws_them_down_closes_the_lens_for_a_moment() -> void:
	await _fight()
	var cam := g.cam
	var give := func() -> void: g.world._stagger(g.opponent, "guard_break", 0.7, {"attacker": g.player.id})
	await _frames(200)                     # the camera has come to rest
	cam._punch_t = 100.0
	var wide := cam.view_fov
	give.call()
	var least := 200.0
	var eye := cam.view.origin
	for k in 60:
		await _frames(1)
		least = minf(least, cam.view_fov)
		for p: Vector3 in [g.fighters[g.player.id].global_position, g.opponent.pos]:
			var box := cam.screen_box(p)
			_must(box.position.x >= -1.0 and box.end.x <= 1.0, "both stay in the frame (%s)" % box)
	_must(wide - least >= 4.0 and wide - least <= 6.5, "it closes by %.1f degrees" % (wide - least))
	_must(absf(cam.view_fov - wide) < 0.6, "and opens again (%.1f, %.1f)" % [cam.view_fov, wide])
	_must(cam.view.origin.distance_to(eye) < 0.15, "the eye stays (%.2f m)" % cam.view.origin.distance_to(eye))
	give.call()
	await _frames(6)
	_must(cam._punch_deg < 0.1, "not twice within two seconds")
	cam._punch_t = 100.0
	give.call()
	await _frames(4)
	_must(cam._punch_deg > 1.0, "later again (%.1f)" % cam._punch_deg)
	cam.add_input(Vector2(0.02, 0.0))
	await _frames(10)
	_must(cam._punch_deg < 0.1, "the player's drag ends it")
	cam._punch_t = 100.0
	cam.reduced_motion = true
	give.call()
	await _frames(4)
	_must(cam._punch_deg == 0.0, "none with reduced motion")
	cam.reduced_motion = false


## Hold the attack of every element: something sounds all the way, and one tick in the hand when it is full.
func test_your_own_charge_is_heard_and_felt() -> void:
	await _fight()
	for el in 4:
		var p := g.player
		p.element = el
		p.focus = 100.0
		p.pos = Vector3(0, p.pos.y, 5)
		g.opponent.pos = Vector3(0, g.opponent.pos.y, -9)
		await _frames(40)
		_hush()
		Haptics.reset_for_tests()
		var pulses: Array[String] = []
		var froze := 0
		var quiet := 0
		var full := -1
		var count := Haptics.pulse_count
		var seen: Array = []
		var listen := func(evs: Array[Dictionary]) -> void: seen.append_array(evs.duplicate())
		g.stepped.connect(listen)
		Input.action_press(&"ff_attack")
		for k in 60:
			await _frames(1)
			if Haptics.pulse_count > count:
				count = Haptics.pulse_count
				pulses.append(Haptics.last_kind)
			if p.action != null and p.action.phase == ActionInst.P.CHARGE:
				if g.audio.pool.active_loops() == 0:
					quiet += 1
			froze = maxi(froze, g.audio.pool.playing_group("freeze"))
			if full < 0 and seen.any(func(e: Dictionary) -> bool: return e.type == "charge_full"):
				full = k
				_must(g.audio.pool.playing_group("full_" + ELEMENTS[el]) == 1, "%s: the tick that says it is ready" % ELEMENTS[el])
		Input.action_release(&"ff_attack")
		await _frames(3)
		froze = maxi(froze, g.audio.pool.playing_group("freeze"))
		g.stepped.disconnect(listen)
		_must(full >= 0, "%s: it was charged (%s)" % [ELEMENTS[el], p.action.id if p.action else "nothing"])
		_must(quiet <= 1, "%s: never silent while it is held (%d frames)" % [ELEMENTS[el], quiet])
		_must(pulses.count("ready") == 1, "%s: one pulse when it is full (%s)" % [ELEMENTS[el], pulses])
		if el == Sim.Element.WATER:
			_must(froze == 1, "the ice freezes once (%d)" % froze)
		await _frames(60)
