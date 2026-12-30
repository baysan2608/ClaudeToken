extends SceneTree
## Measurement tool, not a test: how fluid the bodies are, over AI duels with fixed seeds and with every runtime layer on.
##   godot.sh --headless -s res://tests/anim/flow.gd [-- --seconds=40 --duels=mason,vane,tide,ember,warden --csv=FILE]
## cuts   acceleration of the faster hand (m/s2) in the two frames around a change of clip, and in all others
## drops  how often a minute the hips sink from an upright walk (over 0.84 m) into a deep stance (under 0.74 m)
## run    speed over the ground 0.18 s after a light strike that began on the run, and how far a carrying foot slides
## hold   Water held for 6 s: correlation of the hands with the water sideways, and by how much they run ahead
## time   microseconds of view and rig per fighter and frame

const PLAYER_AI := {"elements": [0, 1, 2, 3], "aggression": 0.6, "counter": 0.6, "reaction": 0.3}
const HIGH := 0.84
const LOW := 0.74

var seconds := 40.0
var duels: PackedStringArray = ["mason", "vane", "tide", "ember", "warden"]
var csv: FileAccess = null
var at_cut: Array[float] = []
var elsewhere: Array[float] = []
const HARD := 1200.0                   # m/s2: a jolt of a hand, wherever it falls (the snap of a blow is one too)
var jolts := 0
var slid := 0                         # frames in which a planted sole of either slipped more than 13 mm
var looked := 0
var sinks := {}                         # ... at which the hips sank
var pairs := {}                         # "from > to" -> accelerations


func _init() -> void:
	AnimRigSettings.set_all(true)
	AnimRigSettings.force_lod = 0
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			seconds = float(a.substr(10))
		elif a.begins_with("--duels="):
			duels = a.substr(8).split(",", false)
		elif a.begins_with("--csv="):
			csv = FileAccess.open(a.substr(6), FileAccess.WRITE)
	for i in duels.size():
		_duel(duels[i], i)
	print("cuts: median %.0f, 90 %% under %.0f m/s2 (%d)   elsewhere: median %.0f, 90 %% under %.0f" % [_q(at_cut, 0.5), _q(at_cut, 0.9), at_cut.size(),
		_q(elsewhere, 0.5), _q(elsewhere, 0.9)])
	print("jolts of a hand over %d m/s2, at cuts and elsewhere: %d" % [HARD, jolts])
	print("planted soles hold in %.2f %% of the frames" % (100.0 - 100.0 * slid / maxf(looked, 1.0)))
	print("   sunk at: ", sinks)
	var names := pairs.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return pairs[a].size() * _q(pairs[a], 0.5) > pairs[b].size() * _q(pairs[b], 0.5))
	for n: String in names.slice(0, 12):
		print("   %-32s %3d times, median %.0f, 90 %% under %.0f" % [n, pairs[n].size(), _q(pairs[n], 0.5), _q(pairs[n], 0.9)])
	_hold()
	quit()


static func _q(x: Array, k: float) -> float:
	if x.is_empty():
		return 0.0
	var s := x.duplicate()
	s.sort()
	return s[mini(int(k * s.size()), s.size() - 1)]


func _duel(id: String, nr: int) -> void:
	var progress := Progression.new()
	progress.path = "user://flow_progress.cfg"
	var r := Scenarios.build("duel_" + id, progress, 17 + nr * 13)
	var st := AnimTestStage.new()
	root.add_child(st)
	st.world = r.world
	var who: Array[ActorState] = [r.player, r.opponent]
	var brains: Array[AiBrain] = [AiBrain.new(r.world, r.player, PLAYER_AI, 31 + nr), AiBrain.new(r.world, r.opponent, r.ai_cfg, 7 + nr)]
	for i in 2:
		who[i].lock_target = who[1 - i].id
		st.add(who[i]).set_outfit(["player", id][i])
	var past := [[], []]
	var clip := ["", ""]
	var cut := [-9, -9]
	var pair := ["", ""]
	var worst := [0.0, 0.0]
	var jolt := [-99, -99]
	var was_high := [false, false]
	var drops := [0, 0]
	var floor_ := [0.0, 0.0]
	var runs: Array[float] = []
	var ran := [-1, -1]
	var usec := 0
	var pops := [0.0, ""]
	var slide := 0.0
	var ticks := int(seconds * Sim.HZ)
	for k in ticks:
		for a in who:
			a.health = maxf(a.health, 60.0)              # the fight goes on
		r.world.step({who[0].id: brains[0].think(Sim.DT), who[1].id: brains[1].think(Sim.DT)})
		r.world.take_events()
		for a in who:
			st.views[a.id].push_state(a)
		var t0 := Time.get_ticks_usec()
		st.draw(Sim.DT)
		usec += Time.get_ticks_usec() - t0
		for i in 2:
			var fv: FighterView = st.views[who[i].id]
			var hands: Array = fv.rig.hand_world.duplicate()
			past[i].append(hands)
			if past[i].size() > 3:
				past[i].pop_front()
			var down: bool = who[i].stun > 0.0
			if fv._cur != clip[i] and not (LocomotionBlender.CLIPS.has(fv._cur) and LocomotionBlender.CLIPS.has(clip[i])):   # gaits turn into one another by weight
				if cut[i] > k - 2 and worst[i] > 0.0:
					_note(pair[i], worst[i])
				cut[i] = k
				worst[i] = 0.0
				pair[i] = "%s > %s" % [clip[i], fv._cur]
			clip[i] = fv._cur
			if past[i].size() == 3 and not down:
				var acc := 0.0
				for s in 2:
					acc = maxf(acc, ((past[i][2][s] as Vector3) - past[i][1][s] * 2.0 + past[i][0][s]).length() / (Sim.DT * Sim.DT))
				if acc > HARD and k - jolt[i] > 12:
					jolts += 1
				if acc > HARD:
					jolt[i] = k
				if k - cut[i] <= 1:
					worst[i] = maxf(worst[i], acc)
					if k - cut[i] == 1:
						_note(pair[i], worst[i])
				else:
					elsewhere.append(acc)
				if csv != null and nr == 0 and i == 0:
					csv.store_line("%.3f,%s,%.1f,%.3f,%.2f" % [k * Sim.DT, fv._cur, acc, _hips(fv), Vector2(who[0].vel.x, who[0].vel.z).length()])
			if absf(fv.rig.floor_y - floor_[i]) > 0.02:          # a step of the court under him, not a stance
				was_high[i] = false
			floor_[i] = fv.rig.floor_y
			var hips := _hips(fv) / (fv.rig.leg_k if "leg_k" in fv.rig else 1.0)          # for legs of the usual length
			if down or not who[i].grounded or (who[i].action != null and who[i].action.id in ["evade", "air_dash", "air_tech"]):
				was_high[i] = false
			elif hips > HIGH:
				was_high[i] = true
			elif hips < LOW and was_high[i]:
				was_high[i] = false
				drops[i] += 1
				sinks[pair[i]] = sinks.get(pair[i], 0) + 1
			var act := who[i].action
			if act != null and act.data.has("run") and act.data.get("ride") == null and act.attack_id != ran[i] and act.total >= 0.18:
				ran[i] = act.attack_id
				runs.append(Vector2(who[i].vel.x, who[i].vel.z).length())
		if st.max_added > pops[0]:
			pops = [st.max_added, st.added_what]
		slide = maxf(slide, st.max_slide)
		looked += 1
		slid += int(st.max_slide > 0.013)
		st.max_slide = 0.0
	print("%-7s drops a minute: %.1f and %.1f   running strikes %d, median %.2f m/s   slide %.1f mm a frame   added %.1f deg (%s)   %.0f us" % [id,
		drops[0] * 60.0 / seconds, drops[1] * 60.0 / seconds, runs.size(), _q(runs, 0.5), slide * 1000.0, rad_to_deg(pops[0]), pops[1], float(usec) / ticks / 2.0])
	st.free()


func _note(what: String, acc: float) -> void:
	at_cut.append(acc)
	if not pairs.has(what):
		pairs[what] = []
	pairs[what].append(acc)


static func _hips(fv: FighterView) -> float:
	return (fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[0]).origin).y - fv.rig.floor_y


## [correlation at the best lead, lead in s] of hands and water, sideways.
static func hold(st: AnimTestStage, p: ActorState, secs: float) -> Vector2:
	var fv: FighterView = st.views[p.id]
	st.h.press(p, "tech")
	st.run(50)
	var hand: Array[float] = []
	var water: Array[float] = []
	for k in int(secs * 60.0):
		st.run(1)
		var b := st.world.held(p)
		if b == null:
			break
		var side := p.forward().cross(Vector3.UP)
		hand.append((((fv.rig.hand_world[0] as Vector3) + fv.rig.hand_world[1]) * 0.5 - p.pos).dot(side))
		water.append((b.pos - p.pos).dot(side))
	st.h.release(p, "tech")
	var best := Vector2(-2.0, 0.0)
	for lag in range(-30, 31):
		var x: Array[float] = []
		var y: Array[float] = []
		for k in range(30, hand.size() - 30):
			x.append(hand[k - lag])
			y.append(water[k])
		var c := _corr(x, y)
		if c > best.x:
			best = Vector2(c, lag * Sim.DT)
	return best


static func _corr(x: Array[float], y: Array[float]) -> float:
	var mx := 0.0
	var my := 0.0
	for i in x.size():
		mx += x[i] / x.size()
		my += y[i] / x.size()
	var a := 0.0
	var b := 0.0
	var c := 0.0
	for i in x.size():
		a += (x[i] - mx) * (y[i] - my)
		b += (x[i] - mx) * (x[i] - mx)
		c += (y[i] - my) * (y[i] - my)
	return a / sqrt(maxf(b * c, 1e-12))


func _hold() -> void:
	var st := AnimTestStage.new()
	root.add_child(st)
	var p := st.h.actor("P", Vector3(0, 0, 4), 0, {}, Sim.Element.WATER)
	p.water_carried = 6.0
	st.add(st.h.actor("O", Vector3(0, 0, -6), 1, {}, Sim.Element.FIRE))
	st.add(p)
	st.run(30)
	var got := hold(st, p, 6.0)
	print("hold: hands and water correlate %.2f with the hands %.2f s ahead" % [got.x, got.y])
	st.free()
