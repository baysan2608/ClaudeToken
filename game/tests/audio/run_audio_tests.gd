extends SceneTree
## Audio checks: tools/scripts/godot.sh --headless -s res://tests/audio/run_audio_tests.gd
## Asset integrity (every entry present, levels, DC, loop seams, stem lengths), voice limits and priorities,
## loop lifetime, sim-driven cues, music intensity and layering, and the wiring into the real game scene.

const SFX_DIR := "res://assets/audio/"
const MUSIC_DIR := "res://assets/audio/music/"
const PEAK_LIMIT := 0.891            # -1 dBFS

var t := TestCase.new()
var total := 0
var failed := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	await process_frame
	var filter := ""
	for a in OS.get_cmdline_user_args():
		filter = a
	for m in get_script().get_script_method_list():
		var nm: String = m.name
		if not nm.begins_with("test_") or (filter != "" and not nm.contains(filter)):
			continue
		t = TestCase.new()
		t.current = nm
		await call(nm)
		total += 1
		for n in t.notes:
			print("  note  ", n)
		if t.failures.is_empty():
			print("PASS  ", nm)
		else:
			failed += 1
			print("FAIL  ", nm)
			for e in t.failures.slice(0, 12):
				print("      ", e)
	print("\n%d tests, %d failed (%d ms)" % [total, failed, Time.get_ticks_msec() - t0])
	# let the audio server release stopped voices before the engine counts what is left
	await create_timer(0.5, true, false, true).timeout
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------ helpers

func _manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SFX_DIR + "manifest.json"))


func _director() -> AudioDirector:
	var d := AudioDirector.new()
	root.add_child(d)
	return d


func _done(d: AudioDirector) -> void:
	d.free()


## 16-bit PCM samples of a source WAV as floats (interleaved).
func _pcm(path: String) -> PackedFloat32Array:
	var f := FileAccess.get_file_as_bytes(path)
	var out := PackedFloat32Array()
	var at := 12
	while at + 8 <= f.size():
		var id := f.slice(at, at + 4).get_string_from_ascii()
		var size := f.decode_u32(at + 4)
		if id == "data":
			out.resize(size / 2)
			for i in out.size():
				out[i] = f.decode_s16(at + 8 + i * 2) / 32768.0
			break
		at += 8 + size + (size & 1)
	return out


## Real seconds of running frames (a SceneTree timer is fooled by one long frame).
func _wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


# ------------------------------------------------------------ assets

func test_every_manifest_sound_loads() -> void:
	var man := _manifest()
	t.check(man.size() > 100, "manifest has the full library (%d)" % man.size())
	var bank := SfxBank.new()
	bank.load_library()
	for nm: String in man:
		var e: Dictionary = man[nm]
		var s := bank.stream(nm)
		if not t.check(s is AudioStreamWAV and s.get_length() > 0.01, "%s loads" % nm):
			continue
		t.check(float(e.suggested_volume_db) <= 0.0, "%s volume is not a boost" % nm)
		t.check(int(e.max_voices) >= 1 and int(e.priority) > 0 and int(e.priority) <= 100, "%s voice rules" % nm)
		if bool(e.loop):
			var w := s as AudioStreamWAV
			t.check(w.loop_mode == AudioStreamWAV.LOOP_FORWARD and w.loop_begin == 0
				and absi(w.loop_end - int(round(w.get_length() * w.mix_rate))) <= 1, "%s loops over its whole length" % nm)


## Every name the game asks for by string must exist (a typo would just be silence).
func test_requested_names_exist() -> void:
	var bank := SfxBank.new()
	bank.load_library()
	var call_re := RegEx.create_from_string("(?:audio\\.play|audio\\.ui|\\tui|\\tplay|bank\\.pick)\\(\\s*\"([a-z0-9_]+)\"")
	var loop_re := RegEx.create_from_string("\"([a-z_]+_loop)\"")
	var checked := 0
	for path: String in ["res://presentation/fx_director.gd", "res://audio/combat_cues.gd", "res://audio/audio_director.gd",
			"res://audio/ambience_bed.gd", "res://game.gd"]:
		var src := FileAccess.get_file_as_string(path)
		for re: RegEx in [call_re, loop_re]:
			for m in re.search_all(src):
				var nm := m.get_string(1)
				if nm.begins_with("_") or nm.ends_with("_") or nm.begins_with("amb_"):
					continue
				checked += 1
				t.check(bank.has(nm) or bank.groups.has(nm), "%s asks for '%s'" % [path.get_file(), nm])
	t.check(checked > 60, "the scan found the call sites (%d)" % checked)
	for nm: String in CombatCues.TELLS.values():
		t.check(bank.has(nm), "telegraph '%s'" % nm)
	for nm: String in AudioDirector.DUCKS:
		t.check(bank.groups.has(nm), "duck group '%s'" % nm)


func test_wav_sources_are_clean() -> void:
	var man := _manifest()
	var worst_peak := 0.0
	var worst_dc := 0.0
	for nm: String in man:
		var x := _pcm(SFX_DIR + nm + ".wav")
		if not t.check(x.size() > 100, "%s has samples" % nm):
			continue
		var peak := 0.0
		var sum := 0.0
		var step := 0.0
		for i in x.size():
			var v := x[i]
			peak = maxf(peak, absf(v))
			sum += v
			if i > 0:
				step = maxf(step, absf(v - x[i - 1]))
		var dc := absf(sum / x.size())
		worst_peak = maxf(worst_peak, peak)
		worst_dc = maxf(worst_dc, dc)
		t.check(peak < PEAK_LIMIT, "%s peak %.3f" % [nm, peak])
		t.check(dc < 0.003, "%s DC %.4f" % [nm, dc])
		if bool((man[nm] as Dictionary).loop):
			t.check(absf(x[0] - x[x.size() - 1]) <= step + 0.001, "%s loop seam" % nm)
		else:
			t.check(absf(x[0]) < 0.02 and absf(x[x.size() - 1]) < 0.02, "%s starts and ends at silence" % nm)
	t.note("worst peak %.2f dBFS, worst DC %.5f" % [linear_to_db(worst_peak), worst_dc])


func test_score_files_and_stem_lengths() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MUSIC_DIR + "music.json"))
	for nm: String in info.files:
		var s := load(MUSIC_DIR + nm + ".ogg") as AudioStreamOggVorbis
		if not t.check(s != null, "%s loads" % nm):
			continue
		var want := float(info.files[nm].samples) / float(info.sample_rate)
		t.near(s.get_length(), want, 0.001, "%s length" % nm)
		t.check(float(info.files[nm].peak_db) < -1.0, "%s peak" % nm)
	var beat := 60.0 / float(info.bpm)
	var loop_s := float(info.loop_samples) / float(info.sample_rate)
	t.near(loop_s, beat * float(info.beats_per_bar) * float(info.bars), 0.001, "loop is a whole number of bars")
	for nm in MusicDirector.STEMS:
		t.near((load(MUSIC_DIR + nm + ".ogg") as AudioStream).get_length(), loop_s, 0.001, "stem %s matches the grid" % nm)


## Decodes across each loop point with the engine's own player: no jump bigger than the material's own steps.
func test_score_loops_are_seamless() -> void:
	for nm: String in ["bed", "pulse", "drums", "tension", "amb_mesa", "amb_spout"]:
		var s := load(MUSIC_DIR + nm + ".ogg") as AudioStreamOggVorbis
		s.loop = true
		var pb := s.instantiate_playback()
		pb.start(s.get_length() - 0.05)
		var buf := pb.mix_audio(1.0, 4410)
		if not t.check(buf.size() == 4410, "%s decodes past its end" % nm):
			continue
		var worst := 0.0
		var peak := 0.0
		for i in range(1, buf.size()):
			worst = maxf(worst, maxf(absf(buf[i].x - buf[i - 1].x), absf(buf[i].y - buf[i - 1].y)))
			peak = maxf(peak, maxf(absf(buf[i].x), absf(buf[i].y)))
		t.check(worst < 0.12, "%s step across the seam %.3f" % [nm, worst])
		t.check(peak < PEAK_LIMIT, "%s peak at the seam %.3f" % [nm, peak])


# ------------------------------------------------------------ library and voices

func test_variants_do_not_repeat() -> void:
	var bank := SfxBank.new()
	bank.load_library()
	t.check((bank.groups.get("hit_light", PackedStringArray()) as PackedStringArray).size() >= 3, "hit_light has takes")
	var last := ""
	var seen := {}
	for i in 60:
		var nm := bank.pick("hit_light")
		t.check(nm != last, "no immediate repeat")
		last = nm
		seen[nm] = true
	t.check(seen.size() >= 3, "all takes get used")
	t.check(bank.pick("hit_light_2") == "hit_light_2", "a specific take stays itself")


func test_buses_are_created_once() -> void:
	AudioBuses.ensure()
	var n := AudioServer.bus_count
	var fx := AudioServer.get_bus_effect_count(0)
	AudioBuses.ensure()
	t.check(AudioServer.bus_count == n and AudioServer.get_bus_effect_count(0) == fx, "ensure() is idempotent")
	for b in AudioBuses.ALL:
		t.check(AudioServer.get_bus_index(b) > 0, "bus %s" % b)
	AudioBuses.set_volume(AudioBuses.MUSIC, 0.0)
	t.check(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioBuses.MUSIC)), "zero volume mutes")
	AudioBuses.set_volume(AudioBuses.MUSIC, 1.0)
	t.near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(AudioBuses.MUSIC)), 0.0, 0.01, "full volume")


func test_voice_cap_under_rapid_events() -> void:
	var d := _director()
	await process_frame
	var nodes := get_node_count()
	var names: Array = d.bank.groups.keys()
	for i in 600:
		var nm: String = names[i % names.size()]
		if not bool((d.bank.manifest.get(d.bank.groups[nm][0], {}) as Dictionary).get("loop", false)):
			d.play(nm, Vector3(i % 7, 1, i % 5))
		d.ui("ui_tap")
		d.loop("k%d" % (i % 40), "heat_crackle_loop", i % 3 != 0, Vector3.ZERO)
	t.check(d.pool.active_one_shots() <= VoicePool.ONE_SHOTS, "one-shots capped")
	t.check(d.pool.active_loops() <= VoicePool.LOOPS, "loops capped")
	var crackle := d.bank.cap("heat_crackle_loop")
	t.check(d.pool.loops_on("heat_crackle_loop") <= crackle,
		"crackle within its loop cap of %d (%d)" % [crackle, d.pool.loops_on("heat_crackle_loop")])
	for g: String in d.bank.groups:
		var cap := d.bank.cap(d.bank.groups[g][0])
		t.check(d.pool.playing_group(g) <= cap, "%s within its cap of %d (%d)" % [g, cap, d.pool.playing_group(g)])
	t.check(get_node_count() == nodes, "no players created while playing")
	_done(d)


func test_priorities_protect_telegraphs_and_feedback() -> void:
	var d := _director()
	var s := d.bank.stream("step_stone_1")
	for i in VoicePool.ONE_SHOTS:
		d.pool.play(s, "low%d" % i, 4, 10, Vector3.ZERO, 0.0, 1.0)
	t.check(d.pool.active_one_shots() == VoicePool.ONE_SHOTS, "pool full")
	for nm: String in ["tell_earth", "tell_lightning", "hit_heavy", "perfect_deflect"]:
		d.play(nm, Vector3.ZERO)
		t.check(d.pool.playing_group(d.bank.group_of(nm)) == 1, "%s takes a voice from filler" % nm)
	for v in d.pool.voices:
		v.player.stop()
	for i in VoicePool.ONE_SHOTS:
		d.pool.play(s, "high%d" % i, 4, 100, Vector3.ZERO, 0.0, 1.0)
	t.check(d.pool.play(s, "step", 4, 10, Vector3.ZERO, 0.0, 1.0) == null, "filler never displaces a warning")
	_done(d)


func test_loops_follow_state_and_are_released() -> void:
	var d := _director()
	d.loop("a", "fire_charge_loop", true, Vector3.ZERO)
	d.loop("a", "fire_charge_loop", true, Vector3(1, 0, 0))
	t.check(d.pool.active_loops() == 1 and d.pool.loop_name("a") == "fire_charge_loop", "one loop per key")
	d.loop("a", "", false, Vector3.ZERO)
	for i in 60:
		d.pool.update(1.0 / 60.0)
	t.check(d.pool.active_loops() == 0, "faded out and released")
	d.loop("b", "glide_loop", true, Vector3.ZERO)
	d.bind(CombatWorld.new(1), 0)
	t.check(d.pool.active_loops() == 0, "a new scenario starts clean")
	_done(d)


# ------------------------------------------------------------ cues from the sim

func _fight() -> Array:
	var h := SimHarness.new(3)
	var p := h.actor("P", Vector3(0, 0, 4), 0, {}, Sim.Element.WATER)
	var r := h.actor("R", Vector3(0, 0, -4), 1, {}, Sim.Element.EARTH)
	h.step(5)
	h.log.clear()
	return [h, p, r]


func test_rival_windup_is_audible() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var d := _director()
	d.bind(h.w, f[1].id)
	h.press(f[2], "attack")
	var told := false
	for i in 90:
		h.step(1)
		d.sim_tick(h.log)
		h.log.clear()
		told = told or d.pool.playing_group("tell_earth") > 0 or d.pool.playing_group("tell_earth_heavy") > 0
	t.check(told, "the rival's stone wind-up plays a warning")
	d.sim_tick([{"type": "charge_ready", "actor": f[2].id, "move": "lightning"}] as Array[Dictionary])
	t.check(d.pool.playing_group("charge_ready") == 1, "a ready bolt is announced")
	_done(d)


func test_incoming_projectiles_carry_sound() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var d := _director()
	d.bind(h.w, f[1].id)
	var b := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(0, 1.4, -3), "test")
	b.attack_id = 99
	b.attack_owner = f[2].id
	b.vel = Vector3(0, 0, 16)
	d.cues.update_flight(Vector3(0, 1.5, 4))
	t.check(d.pool.loop_name(b.id) == "stone_fly_loop", "hostile stone whistles in")
	b.vel = Vector3.ZERO
	d.cues.update_flight(Vector3(0, 1.5, 4))
	t.check(d.pool.loop_name(b.id) == "", "and stops when it stops")
	b.vel = Vector3(0, 0, 16)
	b.attack_owner = f[1].id
	d.cues.update_flight(Vector3(0, 1.5, 4))
	t.check(d.pool.loop_name(b.id) == "", "your own shots are not warnings")
	_done(d)


func test_impacts_are_sized_by_mass() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var d := _director()
	d.bind(h.w, f[1].id)
	for spec: Array in [[5.0, "stone_impact_small"], [20.0, "stone_impact"], [70.0, "stone_impact_heavy"]]:
		var at := Vector3(float(spec[0]) * 0.1, 0.5, 1)
		var b := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, spec[0], at, "test")
		d.sim_tick([{"type": "impact", "body": b.id, "speed": 8.0, "mass": b.mass, "on": -1}] as Array[Dictionary])
		var got := d.bank.group_of(d.resolve("stone_impact_1", b.pos))
		t.check(got == spec[1], "%.0f kg -> %s (got %s)" % [spec[0], spec[1], got])
	_done(d)


func test_footsteps_follow_the_surface() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var d := _director()
	d.bind(h.w, me.id)
	for spec: Array in [["stone", "step_stone"], ["water", "step_water"], ["puddle", "step_water"], ["metal", "step_metal"]]:
		me.surface = spec[0]
		d.pool.stop_all_loops()
		for v in d.pool.voices:
			v.player.stop()
		d.step(me.pos)
		t.check(d.pool.playing_group(spec[1]) == 1, "%s footstep" % spec[0])
	_done(d)


# ------------------------------------------------------------ music

func test_intensity_follows_the_fight() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var rival: ActorState = f[2]
	var m := MusicIntensity.new()
	rival.pos = Vector3(0, 0, -12)
	var far := m.evaluate(h.w, me.id)
	rival.pos = me.pos + Vector3(0, 0, -2)
	var near := m.evaluate(h.w, me.id)
	t.check(far < 0.2 and near > far + 0.15, "closing in raises it (%.2f -> %.2f)" % [far, near])
	for i in 3:
		m.on_event({"type": "hit", "damage": 8.0, "result": "stagger"})
	var hot := m.evaluate(h.w, me.id)
	t.check(hot > near + 0.2, "trading blows raises it (%.2f)" % hot)
	me.health = 15.0
	t.check(m.evaluate(h.w, me.id) >= minf(1.0, hot + 0.2) - 0.001 and m.danger > 0.5, "low health raises it")
	for i in 120:
		m.advance(1.0 / 60.0)
	var peak := m.value
	t.check(peak > 0.7, "it gets there within two seconds (%.2f)" % peak)
	me.health = 100.0
	rival.pos = Vector3(0, 0, -14)
	m.heat = 0.0
	m.evaluate(h.w, me.id)
	m.advance(1.0)
	t.check(m.value > peak - 0.2, "and releases slowly")
	for i in 600:
		m.advance(1.0 / 60.0)
	t.check(m.value < 0.25, "but does come down (%.2f)" % m.value)
	m.knocked_out = true
	t.check(m.evaluate(h.w, me.id) <= 0.06, "a knockout empties the score")
	var practice := SimHarness.new(1)
	var p := practice.actor("P", Vector3.ZERO, 0, {}, Sim.Element.EARTH)
	var dummy := practice.actor("D", Vector3(0, 0, -9), 1, {}, Sim.Element.EARTH)
	dummy.is_dummy = true
	var q := MusicIntensity.new()
	t.check(q.evaluate(practice.w, p.id) < 0.05, "practising at range is calm")


func test_layers_stack_with_intensity() -> void:
	var g := PackedFloat32Array([0, 0, 0, 0])
	var last := PackedFloat32Array([0, 0, 0, 0])
	for i in 21:
		MusicIntensity.layer_gains(i / 20.0, 0.0, g)
		for k in range(1, 4):
			t.check(g[k] >= last[k] - 0.0001, "layer %d never drops as intensity rises" % k)
		last = g.duplicate()
	MusicIntensity.layer_gains(0.0, 0.0, g)
	t.check(g[0] == 1.0 and g[1] == 0.0 and g[2] == 0.0 and g[3] == 0.0, "calm is the bed alone")
	MusicIntensity.layer_gains(1.0, 0.0, g)
	t.check(g[1] == 1.0 and g[2] == 1.0 and g[3] == 1.0, "full intensity is everything")


## Exchanges alone, however busy, must leave the tension layer for a climax to bring in.
func test_only_a_climax_reaches_the_tension_layer() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var rival: ActorState = f[2]
	rival.pos = me.pos + Vector3(0, 0, -2)
	var b := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(0, 1.4, -3), "test")
	b.attack_id = 9
	b.attack_owner = rival.id
	b.vel = Vector3(0, 0, 16)
	var m := MusicIntensity.new()
	for i in 100:
		m.on_event({"type": "hit", "damage": 20.0, "result": "knockdown"})
	var g := PackedFloat32Array([0, 0, 0, 0])
	var flurry := m.evaluate(h.w, me.id)
	MusicIntensity.layer_gains(flurry, m.danger, g)
	t.check(flurry <= MusicIntensity.CALM_CEILING + 0.001 and g[3] == 0.0 and g[2] == 1.0,
		"a flurry is drums, not tension (%.2f)" % flurry)
	for case: String in ["rival near defeat", "rival charging", "low health"]:
		rival.health = 12.0 if case == "rival near defeat" else 100.0
		me.health = 15.0 if case == "low health" else 100.0
		rival.action = null
		if case == "rival charging":
			rival.action = ActionInst.new()
			rival.action.phase = ActionInst.P.CHARGE
		MusicIntensity.layer_gains(m.evaluate(h.w, me.id), m.danger, g)
		t.check(g[3] > 0.5, "%s brings the tension layer (%.2f)" % [case, g[3]])


## A minute of duel through the real director: opening, exchanges, a lull, exchanges with rival charges, a
## lull, a wounded rival. How long each layer is up is what tells the player anything.
func test_layer_share_over_a_scripted_fight() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var rival: ActorState = f[2]
	var m := MusicDirector.new()
	root.add_child(m)
	m.load_score()
	var clock := [0.0]
	m.position_source = func() -> float: return clock[0]
	var stone := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(0, 1.4, -3), "test")
	stone.attack_owner = rival.id
	stone.vel = Vector3(0, 0, 16)
	var charge := ActionInst.new()
	charge.phase = ActionInst.P.CHARGE
	me.pos = Vector3(0, 0, 4)
	var up := [0, 0, 0, 0]
	var tension_early := 0
	var drums_opening := 0
	var drums_lull := 0
	var ticks := 60 * 60
	for tick in ticks:
		var at := tick / 60.0
		var trading := (at >= 10.0 and at < 25.0) or (at >= 33.0 and at < 48.0) or at >= 54.0
		rival.pos = Vector3(0, 0, -8.0 if at < 8.0 else -3.0)
		rival.health = 14.0 if at >= 54.0 else 80.0
		rival.action = charge if at >= 33.0 and at < 48.0 and fmod(at, 5.0) < 0.6 else null
		stone.attack_id = 9 if trading and fmod(at, 1.4) < 0.5 else 0
		if trading:       # the rates of a recorded AI duel
			if tick % 84 == 0:
				m.intensity.on_event({"type": "launch"})
			if tick % 132 == 40:
				m.intensity.on_event({"type": "perfect_deflect"})
			if tick % 320 == 200:
				m.intensity.on_event({"type": "hit", "damage": 8.0, "result": "stagger"})
		if tick % 6 == 0:
			m.intensity.evaluate(h.w, me.id)
		clock[0] = fmod(at, 42.0)
		m.update(1.0 / 60.0)
		for i in 4:
			up[i] += 1 if m.gains[i] > 0.5 else 0
		tension_early += 1 if at < 33.0 and m.gains[3] > 0.1 else 0
		drums_opening += 1 if at < 10.0 and m.gains[2] > 0.1 else 0
		drums_lull += 1 if at >= 30.0 and at < 33.0 and m.gains[2] > 0.5 else 0
	var share := func(i: int) -> float: return 100.0 * up[i] / ticks
	t.note("layers up: pulse %.0f%%, drums %.0f%%, tension %.0f%%" % [share.call(1), share.call(2), share.call(3)])
	t.check(share.call(2) > 35.0 and share.call(2) < 70.0, "drums for the fighting (%.0f%%)" % share.call(2))
	t.check(share.call(3) > 8.0 and share.call(3) < 30.0, "tension only for the climaxes (%.0f%%)" % share.call(3))
	t.check(tension_early == 0, "plain exchanges never bring the tension layer (%d frames)" % tension_early)
	t.check(drums_opening == 0 and drums_lull == 0, "no drums before the first exchange or in a long lull")
	t.check(share.call(1) > share.call(2), "the pulse carries what the drums leave")
	m.free()


func test_music_plays_ducks_and_stings() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var rival: ActorState = f[2]
	var d := _director()
	d.bind(h.w, me.id)
	d.ambience(true)
	await process_frame
	t.check(d.music.player.playing and d.ambient.wind.playing, "score and wind are running")
	d.music.intensity.value = 1.0
	d.music.intensity.target = 1.0
	var clock := [0.0]
	d.music.position_source = func() -> float: return clock[0]
	for i in 200:
		clock[0] = i / 60.0
		d.music.update(1.0 / 60.0)
		d.music.intensity.value = 1.0
	for k in 4:
		t.check(d.music.mix.get_sync_stream_volume(k) > -12.0, "stem %d is up" % k)
	d.play("knockdown", me.pos)
	for i in 8:
		d.music.update(1.0 / 60.0)
	t.check(d.music.duck_db < -3.0, "a knockdown ducks the score (%.1f)" % d.music.duck_db)
	for i in 120:
		d.music.update(1.0 / 60.0)
	t.check(d.music.duck_db > -0.5, "and it comes back")
	rival.health = 0.0
	d.sim_tick([] as Array[Dictionary])
	t.check(d.music.last_stinger == "victory", "winning is marked")
	d.music.last_stinger = ""
	d.sim_tick([] as Array[Dictionary])
	t.check(d.music.last_stinger == "", "only once")
	rival.health = 100.0
	d.sim_tick([] as Array[Dictionary])
	me.health = 0.0
	d.sim_tick([] as Array[Dictionary])
	t.check(d.music.last_stinger == "defeat", "losing is marked")
	d.ui("unlock")
	t.check(d.music.last_stinger == "mastery", "mastery has its own")
	d.ambience(false)
	t.check(not d.music.player.playing and not d.ambient.wind.playing, "and everything stops")
	_done(d)


class Volumes:
	var music_volume := 0.0
	var sfx_volume := 0.5


func test_settings_volumes_are_applied_when_present() -> void:
	var d := _director()
	d.apply_settings(Volumes.new())
	t.check(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioBuses.MUSIC)), "music off")
	t.check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(AudioBuses.SFX)) < -10.0, "effects at half slider")
	d.apply_settings(GameSettings.new())
	t.check(not AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioBuses.MUSIC)), "defaults without the fields")
	_done(d)


# ------------------------------------------------------------ levels as heard

## Level of a sound at `dist` metres: the file's own loudness, the manifest volume and the distance loss.
## (VoicePool adds back exactly what the engine's pan law takes from a centred source.)
func _level(bank: SfxBank, nm: String, dist: float, warning: bool = false, offset: float = 0.0) -> float:
	return bank.loudness(nm) + bank.volume(nm) + offset + VoicePool.distance_db(dist, warning)


## [quietest, loudest] take of a group.
func _span(bank: SfxBank, group: String, dist: float) -> Vector2:
	var out := Vector2(INF, -INF)
	for nm: String in bank.groups[group]:
		var v := _level(bank, nm, dist)
		out = Vector2(minf(out.x, v), maxf(out.y, v))
	return out


func test_levels_keep_the_mix_order_with_distance() -> void:
	var bank := SfxBank.new()
	bank.load_library()
	for nm: String in bank.manifest:
		t.check((bank.manifest[nm] as Dictionary).has("loudness_db"), "%s has a measured loudness" % nm)
	t.near(VoicePool.distance_db(0.2), 0.0, 0.001, "nothing is boosted up close")
	t.near(VoicePool.distance_db(2.3), 0.0, 0.001, "neutral where the player hears themselves")
	t.check(VoicePool.distance_db(11.0) < -5.0 and VoicePool.distance_db(11.0) > -8.0, "a rival is further off")
	for dist: float in [2.3, 11.0]:
		var order := [["hit_heavy"], ["hit_light"], ["dash_air", "evade_whoosh"], ["step_stone", "step_water", "step_metal"]]
		for i in order.size() - 1:
			for above: String in order[i]:
				for below: String in order[i + 1]:
					var a := _span(bank, above, dist)
					var b := _span(bank, below, dist)
					t.check(a.x > b.y + 0.5, "%.1f m: %s (%.1f) over %s (%.1f)" % [dist, above, a.x, below, b.y])


## The players really get the level the table above assumes.
func test_voices_are_set_to_the_computed_level() -> void:
	var d := _director()
	var s := d.bank.stream("hit_heavy")
	for dist: float in [1.0, 2.3, 11.0]:
		var p := d.pool.play(s, "x%d" % int(dist * 10), 4, 50, Vector3(0, 0, -dist), -3.0, 1.0)
		t.near(p.volume_db, -3.0 + VoicePool.distance_db(dist) + VoicePool.PAN_COMP_DB, 0.001, "at %.1f m" % dist)
		t.check(p.attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED and p.max_distance == 0.0,
			"the engine adds no distance gain of its own")
	_done(d)


func test_stacked_impacts_give_way() -> void:
	var d := _director()
	var s := d.bank.stream("hit_heavy")
	var got := PackedFloat32Array()
	for i in 6:
		got.append(d.pool.play(s, "big%d" % i, 4, 92, Vector3.ZERO, -3.0, 1.0).volume_db)
	t.near(got[0], -3.0 + VoicePool.PAN_COMP_DB, 0.001, "a single hit is untouched")
	for i in range(1, 6):
		t.check(got[i] <= got[0] - VoicePool.STACK_STEP_DB + 0.001 and got[i] >= got[0] - VoicePool.STACK_MAX_DB - 0.001,
			"hit %d of the stack gives way (%.1f dB)" % [i + 1, got[i] - got[0]])
	var w := d.pool.play(s, "warn", 4, 100, Vector3.ZERO, -3.0, 1.0, true)
	t.near(w.volume_db, -3.0 + VoicePool.PAN_COMP_DB, 0.001, "warnings never give way")
	await _wait(0.15)
	t.near(d.pool.play(s, "later", 4, 92, Vector3.ZERO, -3.0, 1.0).volume_db, got[0], 0.001, "and a later hit is full again")
	_done(d)


## Telegraphs, incoming projectiles and a rival's charge stand above the whole score across the court.
func test_warnings_carry_over_the_score() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MUSIC_DIR + "music.json"))
	var score := float(info.full_mix_loudness_db) + MusicDirector.HEADROOM_DB \
		+ linear_to_db(AudioDirector.DEFAULT_MUSIC_VOLUME * AudioDirector.DEFAULT_MUSIC_VOLUME)
	var bank := SfxBank.new()
	bank.load_library()
	var worst := INF
	var checked := 0
	for nm: String in bank.manifest:
		var group := bank.group_of(nm)
		var offset := 0.0
		if nm.ends_with("_fly_loop"):
			offset = -1.0                        # the slowest projectile CombatCues sends
		elif nm.ends_with("_charge_loop"):
			offset = AudioDirector.RIVAL_CHARGE_DB
		elif nm == "lava_wave_loop":
			offset = AudioDirector.RIVAL_WAVE_DB
		elif not AudioDirector.is_warning(group):
			continue
		var margin := _level(bank, nm, 12.0, true, offset) - score
		worst = minf(worst, margin)
		checked += 1
		t.check(margin >= 4.0, "%s is %.1f dB over the score at 12 m" % [nm, margin])
		t.check(VoicePool.distance_db(12.0, true) >= -3.0, "warnings lose at most 3 dB at 12 m")
	t.check(checked >= 12, "all warnings were found (%d)" % checked)
	for group: String in bank.groups:
		if group.begins_with("tell_"):
			t.check(AudioDirector.DUCKS.has(group) and float(AudioDirector.DUCKS[group][0]) <= -3.0,
				"%s ducks the score" % group)
	t.note("score at full intensity %.1f dB, closest warning %.1f dB above it" % [score, worst])


func test_warnings_push_foley_back_and_rival_charges_are_loud() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var rival: ActorState = f[2]
	var d := _director()
	d.bind(h.w, me.id)
	var step_db := func() -> float:
		for v in d.pool.voices:
			v.player.stop()
		d.play("evade_whoosh", me.pos, 0.0, 0.0)
		for v in d.pool.voices:
			if v.player.playing:
				return v.player.volume_db - d.bank.volume((v.player.stream.resource_path.get_file()).get_basename())
		return 0.0
	var before: float = step_db.call()
	d.play("tell_earth", rival.chest())
	var during: float = step_db.call()
	t.check(before - during > 4.0, "foley steps back under a warning (%.1f dB)" % (before - during))
	for i in 90:
		d._process(1.0 / 60.0)
	d.pool.listener_pos = Vector3.ZERO
	var after: float = step_db.call()
	t.near(after, before, 1.5, "and returns")
	d.loop("mine", "fire_charge_loop", true, me.chest(), -4.0)
	d.loop("theirs", "fire_charge_loop", true, rival.chest(), -4.0)
	t.check(d.pool.loops_on("fire_charge_loop") == 1 and d.pool.loops_on("fire_charge_loop", true) == 1,
		"your charge and the rival's do not share one voice")
	var mine := 0.0
	var theirs := 0.0
	for l in d.pool.loops:
		if l.key is String and l.key == "mine":
			mine = l.level
		elif l.key is String and l.key == "theirs":
			theirs = l.level
	t.check(theirs > mine + 5.0, "the rival's charge is the louder one (%.1f, %.1f)" % [theirs, mine])
	_done(d)


func test_loop_caps_keep_the_nearest() -> void:
	var d := _director()
	var cap := d.bank.cap("lava_bubble_loop")
	for i in 10:
		d.loop("lava%d" % i, "lava_bubble_loop", true, Vector3(0, 0, -20.0 + i * 1.9))
	t.check(d.pool.loops_on("lava_bubble_loop") == cap, "capped at %d (%d)" % [cap, d.pool.loops_on("lava_bubble_loop")])
	for i in 60:
		d.pool.update(1.0 / 60.0)
	t.check(d.pool.active_loops() == cap, "the rest faded away (%d)" % d.pool.active_loops())
	t.check(d.pool.loop_name("lava9") != "" and d.pool.loop_name("lava8") != "", "the nearest are kept")
	# two equally distant newcomers must not take turns
	d.pool.stop_all_loops()
	var changes := 0
	var last := ""
	for frame in 40:
		for k: String in ["a", "b", "c"]:
			d.loop(k, "lava_bubble_loop", true, Vector3(0, 0, -8.0 - 0.1 * sin(frame + k.unicode_at(0))))
		var held := ""
		for k: String in ["a", "b", "c"]:
			held += k if d.pool.loop_name(k) != "" else ""
		changes += 1 if last != "" and held != last else 0
		last = held
		d.pool.update(1.0 / 60.0)
	t.check(changes == 0 and last.length() == cap, "no swapping between near equals (%d changes, %s)" % [changes, last])
	_done(d)


## A layer starts in the lead-in before a beat and is full when the beat strikes, so the strike is whole.
func test_layers_enter_just_before_a_beat() -> void:
	var m := MusicDirector.new()
	root.add_child(m)
	m.load_score()
	var clock := [0.0]
	m.position_source = func() -> float: return clock[0]
	var beat := 60.0 / m.bpm
	var loop_s := (load(MUSIC_DIR + "bed.ogg") as AudioStream).get_length()
	# run frames of `dt` from `from`, with one hitch of `hitch` seconds, and report when the drum layer
	# starts and when it is full
	var enter := func(from: float, dt: float, hitch: float) -> Vector2:
		m.intensity.value = 0.0
		m.intensity.target = 0.0
		for i in 4:
			m.gains[i] = 0.0
			m._entering[i] = 0
			m._hold[i] = 0.0
		clock[0] = fposmod(from - dt, loop_s)
		m.update(dt)
		m.intensity.target = 1.0
		var started := -1.0
		var elapsed := 0.0
		for i in 150:
			var step := hitch if i == 3 and hitch > 0.0 else dt
			elapsed += step
			clock[0] = fposmod(from + elapsed, loop_s)
			m.update(minf(step, 0.1))        # the director clamps long frames
			if m.gains[2] > 0.0 and started < 0.0:
				started = clock[0]
			if m.gains[2] >= 0.95:
				return Vector2(started, clock[0])
		return Vector2(started, -1.0)
	var cases := [[beat * 4.0 + 0.3, 0.0, "steady"], [beat * 8.0 + 0.3, 0.5, "after a 0.5 s hitch"],
		[loop_s - 0.2, 0.0, "across the loop point"], [beat * 12.0 + 0.5, 0.11, "hitch landing right on a beat"]]
	for fps: float in [60.0, 30.0]:
		for spec: Array in cases:
			var got: Vector2 = enter.call(spec[0], 1.0 / fps, spec[1])
			var lead := beat - fposmod(got.x, beat)      # how long before the next beat it started
			var label := "%s at %.0f fps" % [spec[2], fps]
			t.check(got.x >= 0.0 and lead <= MusicDirector.ENTRY_LEAD_S + 0.001
				and lead >= MusicDirector.ENTRY_MIN_LEAD_S - 0.001, "%s: starts %.0f ms before a beat" % [label, lead * 1000.0])
			# full no later than one frame past the strike at 30 fps, before it at 60
			var full := fposmod(got.y - got.x, loop_s) - lead
			t.check(got.y >= 0.0 and full <= (0.0 if fps > 45.0 else 0.025), "%s: full %.0f ms after the beat" % [label,
				full * 1000.0])
	m.free()


## The real clock: the player's own mix position, past the loop point, and where in the stem a layer comes
## in. Output latency delays the gain and the strike alike, so it must not enter the sum (the headless
## driver reports none, so the source is checked for it).
func test_song_clock_follows_the_player() -> void:
	var src := FileAccess.get_file_as_string("res://audio/music_director.gd")
	t.check(not src.contains("get_output_latency"), "output latency is not subtracted from the entry clock")
	var m := MusicDirector.new()
	root.add_child(m)
	m.load_score()
	m.start()
	await _wait(0.7)
	var at := m.song_time()
	var mixed := m.player.get_playback_position() + AudioServer.get_time_since_last_mix()
	t.check(at > 0.3 and at < 1.5, "clock runs with playback (%.2f s)" % at)
	t.near(at, mixed, 0.02, "and is the mix position")
	m.intensity.value = 1.0
	m.intensity.target = 1.0
	var beat := 60.0 / m.bpm
	var until := Time.get_ticks_msec() + 2000
	var last := Time.get_ticks_usec()
	while m.gains[2] <= 0.0 and Time.get_ticks_msec() < until:
		await process_frame
		var now := Time.get_ticks_usec()
		m.update(minf((now - last) / 1.0e6, 0.1))
		last = now
	var lead := beat - fposmod(m.player.get_playback_position() + AudioServer.get_time_since_last_mix(), beat)
	t.check(m.gains[2] > 0.0 and lead < MusicDirector.ENTRY_LEAD_S + 0.02,
		"drums come in %.0f ms ahead of a beat in the stem" % (lead * 1000.0))
	var loop_s := (load(MUSIC_DIR + "bed.ogg") as AudioStream).get_length()
	m.player.seek(loop_s - 0.2)
	await _wait(0.7)
	at = m.song_time()
	t.check(at >= 0.0 and at < 1.5, "and wraps with the loop (%.2f s)" % at)
	m.stop()
	t.check(m.song_time() < 0.0, "no beat while stopped")
	m.free()


## A KO resets the round after KO_RESET_S and fades the stinger: both cues must be over by then.
func test_stingers_resolve_before_the_round_resets() -> void:
	var cut := Game.KO_RESET_S - 0.35       # the later of the two stingers starts this long after the KO
	for nm: String in ["victory", "defeat"]:
		var s := load(MUSIC_DIR + nm + ".ogg") as AudioStreamOggVorbis
		var pb := s.instantiate_playback()
		pb.start(0.0)
		var rate := 44100
		var buf := pb.mix_audio(1.0, int(s.get_length() * rate))
		var w := rate / 10
		var loudest := -200.0
		var late := -200.0
		var end := -200.0
		for at in range(0, buf.size() - w + 1, w):
			var sum := 0.0
			for i in range(at, at + w):
				sum += buf[i].length_squared() * 0.5
			var db := 10.0 * log(maxf(sum / w, 1e-12)) / log(10.0)
			loudest = maxf(loudest, db)
			if at >= int(cut * rate):
				late = maxf(late, db)
			if at >= int((s.get_length() - 0.2) * rate):
				end = maxf(end, db)
		t.check(s.get_length() <= 3.01, "%s is short (%.2f s)" % [nm, s.get_length()])
		t.check(loudest - late >= 9.0, "%s is %.1f dB down when the round resets" % [nm, loudest - late])
		t.check(loudest - end >= 30.0, "%s has rung out by its end (%.1f dB down)" % [nm, loudest - end])


func test_warning_loops_arrive_at_once() -> void:
	var d := _director()
	var at := Vector3(0, 1, -9)
	d.keyed_loop(1, "stone_fly_loop", true, at)
	d.loop("amb", "heat_crackle_loop", true, at)
	var warn: VoicePool.Loop = d.pool._by_key[1]
	var other: VoicePool.Loop = d.pool._by_key["amb"]
	t.check(warn.player.volume_db >= warn.target - VoicePool.WARN_ATTACK_DB - 0.01, "a warning starts close to its level")
	for i in 4:
		d.pool.update(0.015)
	t.near(warn.player.volume_db, warn.target, 3.0, "and is there 60 ms after it starts")
	t.check(other.player.volume_db < other.target - 6.0, "an ordinary loop still swells in (%.1f of %.1f)" % [
		other.player.volume_db, other.target])
	d.keyed_loop(1, "", false, at)
	for i in 12:
		d.pool.update(1.0 / 60.0)
	d.keyed_loop(1, "stone_fly_loop", true, at)
	for i in 4:
		d.pool.update(0.015)
	t.near(warn.player.volume_db, warn.target, 3.0, "also when taken up again while fading")
	_done(d)


func test_a_rival_lava_wave_is_a_warning() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var rival: ActorState = f[2]
	var d := _director()
	d.bind(h.w, me.id)
	var b := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.WAVE, 25.0, Vector3(0, 0.2, -6), "test")
	b.attack_id = 7
	b.attack_owner = rival.id
	d.loop("w", "lava_wave_loop", true, b.pos)
	t.check(d.pool.loops_on("lava_wave_loop", true) == 1 and d._warn_t > 0.0, "a hostile wave warns")
	var theirs: float = (d.pool._by_key["w"] as VoicePool.Loop).level
	b.attack_owner = me.id
	d.loop("w", "lava_wave_loop", true, b.pos)
	var mine: float = (d.pool._by_key["w"] as VoicePool.Loop).level
	t.check(d.pool.loops_on("lava_wave_loop") == 1 and d.pool.loops_on("lava_wave_loop", true) == 0, "your own does not")
	t.check(theirs > mine + 9.0, "and it is well above yours (%.1f, %.1f)" % [theirs, mine])
	b.attack_owner = rival.id
	b.attack_id = 0
	d.loop("w", "lava_wave_loop", true, b.pos)
	t.check(d.pool.loops_on("lava_wave_loop", true) == 0, "nor does a spent one")
	_done(d)


func test_a_new_round_ends_the_stinger() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var d := _director()
	d.bind(h.w, f[1].id)
	d.ambience(true)
	await process_frame
	d.music.stinger("victory")
	d.music.update(0.1)
	t.check(d.music.stinger_player.playing and d.music._stinger_cover > 1.5, "stinger over a held-down score")
	d.bind(h.w, f[1].id)
	for i in 40:
		d.music.update(1.0 / 60.0)
	t.check(not d.music.stinger_player.playing and d.music._stinger_cover == 0.0, "faded out within 0.6 s")
	t.check(d.music.player.volume_db > MusicDirector.HEADROOM_DB - 1.0, "and the score is back")
	d.music.stinger("defeat", 0.25)
	d.bind(h.w, f[1].id)
	for i in 40:
		d.music.update(1.0 / 60.0)
	t.check(not d.music.stinger_player.playing, "a queued stinger is dropped too")
	_done(d)


# ------------------------------------------------------------ in the game

func test_wired_into_the_game() -> void:
	var g: Node = load("res://main.tscn").instantiate()
	root.add_child(g)
	for i in 30:
		await process_frame
	var d: AudioDirector = g.get("audio")
	if t.check(d != null and d.world == g.get("world"), "director is bound to the sim"):
		t.check(d.music.player.playing, "the score runs")
		var nodes := d.find_children("*", "", true, false).size()
		for i in 3:
			g.call("load_scenario", g.get("scenario_id") if g.get("scenario_id") != null else "sandbox")
			await process_frame
		t.check(d.world == g.get("world"), "rebinds on every reset")
		t.check(d.find_children("*", "", true, false).size() == nodes, "resets leak no players")
		t.check(d.pool.active_loops() <= VoicePool.LOOPS, "no orphaned loops")
	paused = false
	g.free()
