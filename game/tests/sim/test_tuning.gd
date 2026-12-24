extends TestCase
## Live tuning (Moves overrides + Tuning rules), dev spawns and the training
## readout. Tuning is global state: every test leaves it reset.

const CFG := "user://test_tuning.cfg"


func _shipped() -> bool:
	return var_to_str(Moves.DEFS) == var_to_str(Moves.BASE_DEFS) \
		and Moves.HOLD_THRESHOLD == Moves.BASE_HOLD_THRESHOLD and Moves.BUFFER_TIME == Moves.BASE_BUFFER_TIME \
		and Moves.PERFECT_WINDOW == Moves.BASE_PERFECT_WINDOW and Moves.GUARD_MASH_LOCK == Moves.BASE_GUARD_MASH_LOCK


func test_defaults_are_the_shipped_values() -> void:
	check(_shipped(), "with nothing tuned the live table equals the shipped one")
	check(Tuning.changed().is_empty(), "nothing reports as changed")
	check(Tuning.active_preset() == "Default", "active preset is Default")


func test_rules_are_valid() -> void:
	var seen := {}
	for r in Tuning.RULES:
		var id: String = r[1]
		check(not seen.has(id), "duplicate rule " + id)
		seen[id] = true
		check(Tuning.GROUPS.has(r[0]), "unknown group for " + id)
		check(r[3] < r[4] and r[5] > 0.0, "bad range for " + id)
		if not Tuning.is_external(id):
			check(Moves.has_value(id), "no such move value: " + id)
		if Tuning.available(id):
			var v := Tuning.value(id)
			check(v >= r[3] - 1e-6 and v <= r[4] + 1e-6, "%s: shipped %.3f is outside the slider" % [id, v])
			var steps: float = (v - r[3]) / r[5]
			check(absf(steps - round(steps)) < 1e-4, "%s: shipped %.3f is off the slider grid" % [id, v])
	for g in Tuning.GROUPS:
		check(not Tuning.rules_in(g).is_empty(), "empty group " + g)


func test_set_reset_and_clamp() -> void:
	var before := var_to_str(Moves.DEFS)
	for r in Tuning.RULES:
		var id: String = r[1]
		if not Tuning.available(id):
			check(not Tuning.set_value(id, r[4]), "a locked rule refuses writes: " + id)
			continue
		var base := Tuning.value(id)
		var other: float = r[4] if not is_equal_approx(base, r[4]) else r[3]
		check(Tuning.set_value(id, other), "set " + id)
		near(Tuning.value(id), other, 1e-4, "value after set " + id)
		check(Tuning.is_changed(id), "marked changed " + id)
		near(Tuning.default_value(id), base, 1e-9, "default survives a write " + id)
		Tuning.reset(id)
		check(not Tuning.is_changed(id), "reset " + id)
	check(var_to_str(Moves.DEFS) == before, "set + reset leaves the table byte-identical")
	Tuning.set_value("PERFECT_WINDOW", 99.0)
	near(Moves.PERFECT_WINDOW, 0.4, 1e-6, "clamped to the slider maximum")
	Tuning.set_value("fire_tech.reach", -5.0)
	near(Moves.get_def("fire_tech").reach, 2.0, 1e-6, "clamped to the slider minimum")
	check(Tuning.changed().size() == 2, "two changed values")
	Tuning.reset_all()
	check(_shipped(), "reset_all restores everything")


func test_presets() -> void:
	check(Tuning.locked_rules().is_empty(), "every listed rule is tunable")
	for preset in Tuning.PRESET_NAMES:
		for id in Tuning.PRESETS[preset]:
			var r := Tuning.rule(id)
			var v: float = Tuning.PRESETS[preset][id]
			check(not r.is_empty(), "%s names an unknown rule %s" % [preset, id])
			check(r.is_empty() or (v >= r[3] and v <= r[4]), "%s.%s outside the slider" % [preset, id])
		check(Tuning.apply_preset(preset), "apply " + preset)
		check(Tuning.active_preset() == preset, "active preset reads back as " + preset)
		# Every value of the preset that is not fixed in code is really in force,
		# the constants another file may expose later (GRIP_WINDOW) included.
		for id in Tuning.PRESETS[preset]:
			if Tuning.available(id):
				near(Tuning.value(id), float(Tuning.PRESETS[preset][id]), 1e-6, "%s sets %s" % [preset, id])
	Tuning.apply_preset("Forgiving")
	var easy := Moves.PERFECT_WINDOW
	Tuning.apply_preset("Strict")
	check(easy > Moves.BASE_PERFECT_WINDOW and Moves.PERFECT_WINDOW < Moves.BASE_PERFECT_WINDOW,
		"Forgiving widens and Strict narrows the perfect window")
	Tuning.set_value("pour.wave_speed", 12.0)
	check(Tuning.active_preset() == "Custom", "a hand edit reads as Custom")
	check(not Tuning.apply_preset("Nope"), "unknown preset is refused")
	Tuning.apply_preset("Default")
	check(_shipped(), "Default is the shipped table")


func _evade_distance() -> float:
	var h := SimHarness.new(3)
	var a := h.actor("A", Vector3(0, 0, 4), 0, {}, Sim.Element.FIRE)
	h.step(10)
	var from := a.pos
	h.it(a).move = Vector3(1, 0, 0)
	h.press(a, "evade")
	h.step(1)
	h.it(a).move = Vector3.ZERO
	h.step(45)
	return Vector2(a.pos.x - from.x, a.pos.z - from.z).length()


func test_a_tuned_value_changes_the_sim() -> void:
	var base := _evade_distance()
	Tuning.set_value("evade.distance", 5.0)
	var far := _evade_distance()
	Tuning.reset_all()
	check(far > base + 1.0, "longer evade travels farther (%.2f -> %.2f)" % [base, far])
	near(_evade_distance(), base, 1e-6, "and resetting restores the exact distance")


func test_save_load_and_export() -> void:
	Tuning.delete_saved(CFG)
	check(Tuning.load_saved(CFG) == -1, "no file yet")
	Tuning.set_value("PERFECT_WINDOW", 0.25)
	Tuning.set_value("pour.wave_speed", 9.5)
	check(Tuning.save(CFG) == OK and Tuning.has_saved(CFG), "saved")
	var text := Tuning.export_text(PackedStringArray(["rival aggression = 0.80"]))
	check(text.contains("PERFECT_WINDOW = 0.25") and text.contains("pour.wave_speed = 9.5"), "export lists the values")
	check(text.contains("shipped 0.18") and text.contains("rival aggression"), "export shows shipped values and notes")
	check(not text.contains("fire_tech"), "export lists only changed values")
	Tuning.reset_all()
	Tuning.set_value("evade.distance", 4.0)
	check(Tuning.load_saved(CFG) == 2, "two values loaded")
	near(Moves.PERFECT_WINDOW, 0.25, 1e-6, "loaded window")
	near(Moves.value("pour.wave_speed"), 9.5, 1e-6, "loaded wave speed")
	check(not Tuning.is_changed("evade.distance"), "loading replaces the current tuning")

	var cfg := ConfigFile.new()
	cfg.set_value(Tuning.SECTION, "PERFECT_WINDOW", 50.0)
	cfg.set_value(Tuning.SECTION, "no.such_rule", 1.0)
	cfg.set_value(Tuning.SECTION, "pour.wave_speed", "fast")
	cfg.set_value(Tuning.SECTION, "lightning.kind", 1.0)
	cfg.save(CFG)
	check(Tuning.load_saved(CFG) == 1, "junk is skipped")
	near(Moves.PERFECT_WINDOW, 0.4, 1e-6, "out-of-range numbers are clamped")

	Tuning.reset_all()
	check(Tuning.save(CFG) == OK and not Tuning.has_saved(CFG), "saving an untuned state removes the file")
	check(_shipped(), "left as shipped")


# ---------------------------------------------------------------- spawns

func _lab() -> CombatWorld:
	return Scenarios.build("spar", Progression.new(), 11).world


func test_spawns_keep_the_ledgers_balanced() -> void:
	var w := _lab()
	var intents := {}
	var stone0 := w.stone_mass()
	var water0 := w.water_mass()
	var energy0 := w.system_energy() - w.ledger_balance()
	var at := Vector3(0, 0, 0)
	var k := 0
	for kind in DevSpawn.KINDS:
		var b := DevSpawn.spawn(w, kind, at + Vector3(2.2 * k - 5.0, 0, 0))
		check(b != null, "spawned " + kind)
		k += 1
	near(w.stone_mass(), stone0, 1e-6, "stone came out of the ground ledger")
	near(w.water_mass(), water0, 1e-6, "water came out of the pool")
	near(w.system_energy() - w.ledger_balance(), energy0, 0.05, "heat is booked")
	for i in 240:
		w.step(intents)
		DevSpawn.keep_hot(w)
	near(w.stone_mass(), stone0, 1e-4, "stone after 4 s")
	near(w.water_mass(), water0, 1e-4, "water after 4 s")
	near(w.system_energy() - w.ledger_balance(), energy0, 0.05, "energy after 4 s")
	var molten := false
	for b in w.bodies:
		if b.alive and b.origin == DevSpawn.LAVA_ORIGIN:
			molten = b.phase == Sim.Phase.MOLTEN
	check(molten, "the lava pool stays molten")
	check(DevSpawn.clear_bodies(w) > 0, "cleared")
	check(w.alive_count() <= 1, "only the pool is left")
	near(w.stone_mass(), stone0, 1e-4, "stone after clearing")
	near(w.water_mass(), water0, 1e-4, "water after clearing")
	near(w.system_energy() - w.ledger_balance(), energy0, 0.05, "energy after clearing")


func test_spawn_refuses_water_the_pool_does_not_have() -> void:
	var w := _lab()
	w.pool.mass = 2.0
	var n := w.alive_count()
	check(DevSpawn.spawn(w, "puddle", Vector3.ZERO) == null and DevSpawn.spawn(w, "ice", Vector3.ZERO) == null,
		"no water, no puddle")
	check(w.alive_count() == n, "nothing was added")
	check(DevSpawn.spawn(w, "nonsense", Vector3.ZERO) == null, "unknown kind")


func test_spawn_point_stays_in_the_arena_and_short_of_walls() -> void:
	var w := _lab()
	var lim := w.arena.half_size - 1.0
	for i in 16:
		var d := Vector3(sin(i * TAU / 16.0), 0, cos(i * TAU / 16.0))
		var p := DevSpawn.aim_point(w, d * (w.arena.half_size - 1.5), d, 30.0)
		check(absf(p.x) <= lim + 1e-6 and absf(p.z) <= lim + 1e-6, "inside the arena")
	var open := DevSpawn.aim_point(w, w.arena.player_spawn, Vector3(0, 0, -1))
	near(open.distance_to(Vector3(w.arena.player_spawn.x, open.y, w.arena.player_spawn.z)), DevSpawn.AHEAD, 0.01,
		"the usual distance on open ground")


# ---------------------------------------------------------------- readout

func _ev(type: String, tick: int, extra: Dictionary = {}) -> Dictionary:
	var d := {"type": type, "tick": tick, "actor": 1}
	d.merge(extra)
	return d


func test_readout_measures_a_real_move() -> void:
	var h := SimHarness.new(4)
	var a := h.actor("A", Vector3(0, 0, 4), 0, {}, Sim.Element.EARTH)
	h.step(10)
	h.log.clear()
	h.press(a, "attack")
	h.step(2)
	h.release(a, "attack")
	h.step(120)
	var r := TrainingReadout.new()
	r.observe(h.log, a.id)
	check(r.move_line.begins_with("earth attack"), "names the move: " + r.move_line)
	check(r.move_line.contains("start ") and r.move_line.contains("recover "), "has the parts: " + r.move_line)


func test_readout_guard_timing() -> void:
	var r := TrainingReadout.new()
	r.observe([_ev("guard", 100), _ev("perfect_deflect", 105)], 1)
	check(r.guard_kind == "perfect" and r.guard_line.contains("83 ms"), r.guard_line)
	r.observe([_ev("guard", 200), _ev("block", 230)], 1)
	check(r.guard_kind == "early" and r.guard_line.contains("Early by 320 ms"), r.guard_line)
	r.observe([_ev("hit", 400)], 1)
	check(r.guard_line == "Hit: no guard up", r.guard_line)
	r.note_guard_press(406)
	check(r.guard_kind == "late" and r.guard_line.contains("100 ms"), r.guard_line)
	r.guard_up = true
	r.hit_from_front = false
	r.observe([_ev("hit", 500)], 1)
	check(r.guard_line.contains("behind"), r.guard_line)
	r.note_guard_press(503)
	check(r.guard_line.contains("behind"), "a press after a guarded hit is not late")
	r.hit_from_front = true
	r.observe([_ev("hit", 520)], 1)
	check(r.guard_line.contains("Unblockable"), r.guard_line)
	r.guard_up = false
	r.observe([_ev("hit", 540)], 1)
	r.note_guard_press(546)
	r.observe([_ev("hit", 600)], 2)
	check(r.guard_kind == "late", "another fighter's events are ignored")
	r.reset()
	check(r.guard_kind == "", "reset")
