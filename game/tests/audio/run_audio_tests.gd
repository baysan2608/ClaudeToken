extends SceneTree
## Audio checks: tools/scripts/godot.sh --headless -s res://tests/audio/run_audio_tests.gd
## Asset integrity (every entry present, levels, DC, loop seams, stem lengths), voice limits and priorities,
## loop lifetime, sim-driven cues, music intensity and layering, and the wiring into the real game scene.

const SFX_DIR := "res://assets/audio/"
const MUSIC_DIR := "res://assets/audio/music/"
const PEAK_LIMIT := 0.891            # -1 dBFS
const QUICK: Array[String] = ["tell_flare", "tell_gust", "tell_lash"]      # short and quiet on purpose

var t := TestCase.new()
var total := 0
var failed := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	AudioDirector.waits_at_exit = false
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
	AudioDirector.wait_for_mixer()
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


## How long to wait for a file read in the background: a busy machine takes many seconds, and that is no fault of the game.
const PATIENCE := 40.0


## Runs frames until something holds or `limit` real seconds are over.
func _until(done: Callable, limit: float) -> bool:
	var stop := Time.get_ticks_msec() + int(limit * 1000.0)
	while Time.get_ticks_msec() < stop:
		if done.call():
			return true
		await process_frame
	return done.call()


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
				and w.loop_end == int(round(w.get_length() * w.mix_rate)) - 1, "%s loops over its whole length" % nm)


## What goes round must not tick once in every round. It did, twice over: the end lay one sample behind the last, where there is nothing; and at its start
## the compressed sound knows nothing of its end, so it has to begin near zero.
func test_a_loop_comes_round_without_a_tick() -> void:
	var bank := SfxBank.new()
	bank.load_library()
	var man := _manifest()
	var rate := AudioServer.get_mix_rate()
	for nm: String in man:
		if not bool((man[nm] as Dictionary).loop):
			continue
		var s: AudioStream = bank.stream(nm)
		var pb := s.instantiate_playback()
		pb.start(s.get_length() - 0.06)
		var x := pb.mix_audio(1.0, int(rate * 0.12))
		var seam := 0.0                          # how far a sample lies off the curve through its neighbours: where the loop begins again ...
		var else_ := 0.0                         # ... and everywhere else
		var peak := 0.001
		for i in range(8, x.size() - 2):
			var e := absf(x[i].x - (-x[i - 2].x + 4.0 * x[i - 1].x + 4.0 * x[i + 1].x - x[i + 2].x) / 6.0)
			peak = maxf(peak, absf(x[i].x))
			if absf(i - rate * 0.06) < 40.0:
				seam = maxf(seam, e)
			else:
				else_ = maxf(else_, e)
		t.check(seam < else_ * 2.0 + peak * 0.004, "%s comes round without a tick (%.4f, elsewhere %.4f, peak %.2f)" % [nm, seam, else_, peak])


## Every name the game asks for by string must exist (a typo would just be silence).
func test_requested_names_exist() -> void:
	var bank := SfxBank.new()
	bank.load_library()
	var call_re := RegEx.create_from_string("(?:audio\\.play|audio\\.ui|\\tui|\\tplay|bank\\.pick)\\(\\s*\"([a-z0-9_]+)\"")
	var loop_re := RegEx.create_from_string("\"([a-z_]+_loop)\"")
	var checked := 0
	for path: String in ["res://presentation/fx_director.gd", "res://audio/combat_cues.gd", "res://audio/audio_director.gd",
			"res://audio/ambience_bed.gd", "res://audio/audio_moments.gd", "res://audio/great_cues.gd", "res://game.gd"]:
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
	for nm: String in CombatCues.STRUCK.values() + AudioDirector.ENERGY.keys() + CombatCues.RIDES.values().map(func(r: Dictionary) -> String: return r.on[0]) \
			+ CombatCues.RIDES.values().map(func(r: Dictionary) -> String: return r.off[0]):
		t.check(bank.groups.has(nm), "'%s'" % nm)
	for nm: String in GreatCues.LOST + GreatCues.ELEMENTS.map(func(e: String) -> String: return "great_gather_%s_loop" % e) \
			+ ["great_loose_earth", "great_loose_water", "great_loose_air"]:
		t.check(bank.has(nm) or bank.groups.has(nm), "'%s'" % nm)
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


func _fights() -> Array[String]:
	var out: Array[String] = []
	for id: String in MusicSets.SETS:
		if MusicSets.is_fight(id):
			out.append(id)
	return out


func _music_info() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(MUSIC_DIR + "music.json"))


## The generator's table and the director's are the same, every stem of a set is equally long and a whole number of bars.
func test_score_files_and_stem_lengths() -> void:
	var info := _music_info()
	for nm: String in info.files:
		var s := load(MUSIC_DIR + nm + ".ogg") as AudioStreamOggVorbis
		if not t.check(s != null, "%s loads" % nm):
			continue
		var want := float(info.files[nm].samples) / float(info.sample_rate)
		t.near(s.get_length(), want, 0.001, "%s length" % nm)
		t.check(float(info.files[nm].peak_db) < -1.0, "%s true peak %.1f" % [nm, info.files[nm].peak_db])
	for f in DirAccess.get_files_at(MUSIC_DIR):
		if f.ends_with(".ogg"):
			t.check((info.files as Dictionary).has(f.get_basename()), "%s is made by the script" % f)
	for id: String in MusicSets.SETS:
		var d: Dictionary = MusicSets.SETS[id]
		if d.has("once"):
			continue
		var j: Dictionary = info.sets[id]
		t.check(j.stems == d.roles and float(j.bpm) == d.bpm and int(j.beats_per_bar) == d.beats and int(j.bars) == d.bars
			and int(j.section_bars) == d.section, "%s: music_sets.gd says what music.json says" % id)
		var loop_s := float(j.loop_samples) / float(info.sample_rate)
		t.near(loop_s, MusicSets.beat_s(id) * int(d.beats) * int(d.bars), 0.001, "%s is a whole number of bars" % id)
		for f in MusicSets.files(id):
			t.near((load(f) as AudioStream).get_length(), loop_s, 0.0005, "%s on the grid" % f.get_file())
		t.check(float(j.full_true_peak_db) <= -1.0, "%s: every layer together peaks at %.1f dB" % [id, j.full_true_peak_db])
		t.near(float(j.full_lufs), -16.0, 0.5, "%s is mixed to -16 LUFS" % id)
		t.check(int(j.cell_count) >= 2, "%s states the motif (%d times)" % [id, j.cell_count])
	for id: String in _fights():
		t.check(float(info.sets[id].loop_samples) / float(info.sample_rate) >= 90.0, "%s runs at least 90 s before it repeats" % id)
	t.check(MusicSets.STINGERS.size() == (info.stingers as Array).size(), "all stingers are known")
	var ending := (load(MUSIC_DIR + "ending.ogg") as AudioStream).get_length()
	t.check(ending >= 45.0 and ending <= 60.0, "the ending lasts %.0f s" % ending)
	for nm in MusicSets.STINGERS:
		var len_s := (load(MUSIC_DIR + nm + ".ogg") as AudioStream).get_length()
		t.check(len_s >= 1.0 and len_s <= 2.5, "%s lasts %.1f s with its tail" % [nm, len_s])


## Every court has a score, no two of them the same, and nobody can take one for another: tempo, metre and file all differ.
func test_three_courts_three_scores() -> void:
	t.check(_fights().size() == 3, "three fight scores (%s)" % ", ".join(_fights()))
	var seen := {}
	for arena: String in ["lab", "cistern", "kiln"]:
		var id := MusicSets.for_place(arena)
		t.check(MusicSets.is_fight(id) and not seen.has(id), "%s plays %s" % [arena, id])
		seen[id] = true
	t.check(MusicSets.for_place("unknown") == "court", "a court without a score gets the first one's")
	var tempi := {}
	for id in _fights():
		tempi[MusicSets.beat_s(id)] = id
	t.check(tempi.size() == 3, "three tempi")
	t.check(int(MusicSets.SETS.kiln.beats) == 5 and int(MusicSets.SETS.kiln.enter) == 5, "the yard counts five quarters (2+3+2+3 eighths) and hands over on a bar line")
	var info := _music_info()
	for id in _fights():
		var d: Dictionary = info.sets[id]
		t.near(float(d.full_lufs), float(info.sets.court.full_lufs), 0.3, "%s is as loud as the others" % id)
		for role in MusicSets.ROLES:
			var a := float(info.files["%s_%s" % [id, role]].lufs)
			t.near(a, float(info.files["court_" + role].lufs), 2.0, "%s_%s sits where that layer sits (%.1f LUFS)" % [id, role, a])


## In five the clock still finds every beat, bar and section, over the loop point too: layers enter just before a beat, the voice changes at
## the lines, and a hand-over waits for the bar.
func test_the_yard_counts_in_five() -> void:
	var m := _score("kiln")
	m.force("kiln")
	t.check(m.deck.id == "kiln" and m.deck.beats() == 200, "200 beats (%d)" % m.deck.beats())
	t.near(m.bpm, 112.5, 0.001, "bpm")
	var clock := [0.0]
	m.position_source = func() -> float: return clock[0]
	var beat := MusicSets.beat_s("kiln")
	var bar := beat * 5.0
	var sections := {}
	var entered := -1.0
	var lines: Array[float] = []
	var was := ""
	for i in int((m.deck.loop_s + bar * 2.0) * 30.0):
		clock[0] = fposmod(i / 30.0, m.deck.loop_s)
		m.intensity.value = 0.6 if i > 45 else 0.0
		m.intensity.target = m.intensity.value
		m.update(1.0 / 30.0)
		if entered < 0.0 and m.gains[MusicSets.DRUMS] > 0.0:
			entered = clock[0]
		sections[m._section] = true
		if was != "" and m.voice != was:
			lines.append(clock[0])
		was = m.voice
	t.check(sections.size() == 5, "five sections (%d)" % sections.size())
	var off := beat - fposmod(entered, beat)
	t.check(entered > 1.5 and off <= MusicDirector.ENTRY_LEAD_S + 0.001 and off >= 0.0, "the drums come in %.0f ms before a beat" % (off * 1000.0))
	t.check(lines.size() == 5, "five changes of voice in one round and a bit (%d)" % lines.size())
	for c in lines:
		var d := fposmod(c + bar, bar * 8.0)
		t.check(absf(d - bar) < 0.2, "at a section line (%.2f s)" % c)
	m.free()


## All ways between the three courts: the old set is let go before the next is read, and one is in memory at the end.
func test_every_way_between_the_courts() -> void:
	var m := _score("kiln")
	for arena: String in ["lab", "kiln", "cistern", "kiln"]:
		m.set_place(arena, "")
		var want := MusicSets.for_place(arena)
		var together := [0]
		var got := await _until(func() -> bool:
			m.update(0.05)
			var fights := 0
			for d in m.decks:
				fights += 1 if d.id != "" and MusicSets.is_fight(d.id) else 0
			together[0] = maxi(together[0], fights)
			return m.deck.id == want and m.deck.level >= 1.0, 20.0)
		t.check(got and together[0] == 1, "to %s, never two fight scores at once (%d)" % [arena, together[0]])
	m.free()


## Decodes across each loop point with the engine's own player: no jump bigger than the material's own steps.
func test_loops_are_seamless() -> void:
	var paths := PackedStringArray()
	for id: String in _fights() + (["theme"] as Array[String]):
		paths.append_array(MusicSets.files(id))
	for f: String in ["wind_court", "air_cistern", "rain_bed", "dusk_life", "wild_wind", "river", "spout", "gutter", "lapping", "flame", "banner", "wheel"]:
		paths.append(AmbienceBed.path(f))
	for path in paths:
		var s := load(path) as AudioStreamOggVorbis
		s.loop = true
		var pb := s.instantiate_playback()
		pb.start(s.get_length() - 0.2)
		var buf := pb.mix_audio(1.0, 17640)
		if not t.check(buf.size() == 17640, "%s decodes past its end" % path):
			continue
		# the seam is where the file's own end falls: compare the steps there with the steps all around it
		var at := int(0.2 * 44100)
		var seam := 0.0
		var usual := 0.0
		for i in range(1, buf.size()):
			var step := maxf(absf(buf[i].x - buf[i - 1].x), absf(buf[i].y - buf[i - 1].y))
			if absi(i - at) <= 3:
				seam = maxf(seam, step)
			else:
				usual = maxf(usual, step)
		t.check(seam <= usual * 1.05 + 0.0005, "%s step across the seam %.4f (elsewhere %.4f)" % [path.get_file(), seam, usual])


## What the app carries and what it holds in memory, from the imported files (WAV as QOA, OGG as it is).
func test_audio_budgets() -> void:
	var size := func(path: String) -> int:
		var cfg := ConfigFile.new()
		cfg.load(path + ".import")
		return FileAccess.get_file_as_bytes(cfg.get_value("remap", "path", "")).size()
	var total := 0
	var fx := 0
	for f in DirAccess.get_files_at(SFX_DIR):
		if f.ends_with(".wav"):
			fx += size.call(SFX_DIR + f)
	var sets := {}
	for id: String in MusicSets.SETS:
		sets[id] = 0
		for f in MusicSets.files(id):
			sets[id] += size.call(f)
	var stings := 0
	for nm in MusicSets.STINGERS:
		stings += size.call(MUSIC_DIR + nm + ".ogg")
	var airs := {}
	var air_all := {}
	for c: String in AmbiencePlaces.COURTS:
		airs[c] = 0
		for f in AmbienceBed.files_of(c):
			var n: int = size.call(AmbienceBed.path(f))
			airs[c] += n
			air_all[f] = n
	total = fx + stings
	for id: String in sets:
		total += sets[id]
	for f: String in air_all:
		total += air_all[f]
	var held: int = fx + stings + (airs.values() as Array).max()
	var by_size: Array = sets.values()
	by_size.sort()
	var others := 0                                        # a fight score while the theme or the ending hands over; never two fight scores
	for id: String in sets:
		if MusicSets.is_fight(id):
			t.check(sets[id] <= 4_825_000, "%s: %.2f MB of 4.6 MiB" % [id, sets[id] / 1e6])
		else:
			others = maxi(others, sets[id])
	var worst: int = held + by_size[-1] + others
	t.note("effects %.2f, stingers %.2f, sets %s, air %.2f: in the app %.1f MB, in memory at most %.1f MB" % [fx / 1e6, stings / 1e6,
		by_size.map(func(v: int) -> String: return "%.2f" % (v / 1e6)), (airs.values() as Array).max() / 1e6, total / 1e6, worst / 1e6])
	t.check(total <= 25_000_000, "all audio in the app: %.1f MB of 25" % (total / 1e6))          # the great forms: +2 MB
	t.check(worst <= 13_500_000, "held in memory at most: %.1f MB of 13.5" % (worst / 1e6))


# ------------------------------------------------------------ library and voices

func test_variants_do_not_repeat() -> void:
	var bank := SfxBank.new()
	bank.load_library()
	t.check((bank.groups.get("hit_light", PackedStringArray()) as PackedStringArray).size() >= 5, "hit_light has takes")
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
	m.force("court")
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
	await _until(func() -> bool: return d.music.player.playing and d.ambient.wind.playing, 6.0)
	t.check(d.music.player.playing and d.ambient.wind.playing, "score and wind are running")
	t.check(d.music.deck.id == "court" and d.ambient.court == "lab", "the first court's")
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
	t.check(d.music.last_stinger == "technique", "a technique has its own")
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
	var info := _music_info()
	var score := maxf(float(info.sets.court.full_mix_loudness_db), float(info.sets.cistern.full_mix_loudness_db)) + MusicDirector.HEADROOM_DB \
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
		var quick := group in QUICK
		t.check(margin >= (1.5 if quick else 4.0), "%s is %.1f dB over the score at 12 m" % [nm, margin])
		t.check(VoicePool.distance_db(12.0, true) >= -3.0, "warnings lose at most 3 dB at 12 m")
	t.check(checked >= 12, "all warnings were found (%d)" % checked)
	for group: String in bank.groups:
		if group.begins_with("tell_"):
			t.check(AudioDirector.DUCKS.has(group) and float(AudioDirector.DUCKS[group][0]) <= (-2.0 if group in QUICK else -3.0),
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
	for id: String in ["court", "cistern"]:
		_layers_enter_on_beats(id)


func _layers_enter_on_beats(id: String) -> void:
	var m := MusicDirector.new()
	root.add_child(m)
	m.set_place("cistern" if id == "cistern" else "lab", "")
	m.force(id)
	var clock := [0.0]
	m.position_source = func() -> float: return clock[0]
	var beat := 60.0 / m.bpm
	var loop_s := m.deck.loop_s
	# run frames of `dt` from `from`, with one hitch of `hitch` seconds, and report when the drum layer
	# starts and when it is full
	var enter := func(from: float, dt: float, hitch: float) -> Vector2:
		m.intensity.value = 0.0
		m.intensity.target = 0.0
		for i in 4:
			m.deck.gains[i] = 0.0
			m.deck.entering[i] = 0
			m.deck.hold[i] = 0.0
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
			var label := "%s, %s at %.0f fps" % [id, spec[2], fps]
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
	m.start()
	m.force("court")
	await _wait(0.7)
	var at := m.song_time()
	t.check(at > 0.3 and at < 1.5, "clock runs with playback (%.2f s)" % at)
	# The closest of a few reads: on a busy machine a mix can fall between the two.
	var off := INF
	for i in 8:
		off = minf(off, absf(m.song_time() - m.player.get_playback_position() - AudioServer.get_time_since_last_mix()))
		await process_frame
	t.near(off, 0.0, 0.02, "and is the mix position")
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
	var loop_s := m.deck.loop_s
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
	for nm: String in ["victory", "defeat", "knockout"]:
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
		t.check(late <= -100.0 or loudest - late >= 9.0, "%s is %.1f dB down when the round resets" % [nm, loudest - late])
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
	d.music.force("court")
	for i in 60:
		d.music.update(1.0 / 60.0)
	d.music.stinger("victory")
	d.music.update(0.1)
	t.check(d.music.stinger_player.playing and d.music._stinger_cover > 1.0, "stinger over a held-down score")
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


# ------------------------------------------------------------ sets, states, hand-overs

func _score(place: String, theme: String = "", state: String = "fight") -> MusicDirector:
	var m := MusicDirector.new()
	root.add_child(m)
	m.set_place(place, theme)
	m.set_state(state)
	m.start()
	return m


func test_place_and_state_choose_the_set() -> void:
	var m := MusicDirector.new()
	for spec: Array in [["lab", "", "fight", "court"], ["kiln", "night", "fight", "kiln"], ["kiln", "night", "victory", "kiln"], ["kiln", "night", "title", "theme"], ["cistern", "", "fight", "cistern"], ["cistern", "storm", "tense", "cistern"],
			["cistern", "storm", "title", "theme"], ["lab", "", "menu", "theme"], ["lab", "", "victory", "court"], ["lab", "", "credits", "ending"]]:
		m.set_place(spec[0], spec[1])
		m.set_state(spec[2])
		t.check(m.wanted_set() == spec[3], "%s %s %s plays %s (got %s)" % [spec[0], spec[1], spec[2], spec[3], m.wanted_set()])
	m._ending_done = true
	t.check(m.wanted_set() == "theme", "after the ending the theme goes on")
	m.set_state("nonsense")
	t.check(m.state == "credits", "an unknown state changes nothing")
	m.free()


## The new set starts on a line of the old one, both fade at equal power, and the old one leaves memory.
func test_the_title_hands_over_to_the_fight_on_a_bar() -> void:
	var m := _score("cistern", "storm", "title")
	m.force("theme")
	var clock := [0.0]
	m.position_source = func() -> float: return clock[0]
	for i in 90:
		clock[0] += 1.0 / 60.0
		m.update(1.0 / 60.0)
	var old := m.deck
	m.set_state("fight")
	# let the background read finish while the song stands still in the middle of a bar
	var ready := await _until(func() -> bool:
		m.update(0.0)
		return m._ready_set == "cistern", PATIENCE)
	t.check(ready and m.deck == old, "read in the background; the old set goes on until the bar is over")
	var at := -1.0
	var dip := INF
	var others := 0
	for i in 60 * 6:
		clock[0] += 1.0 / 60.0
		m.update(1.0 / 60.0)
		if m.deck != old and at < 0.0:
			at = clock[0]
			clock[0] = 0.0
		if at >= 0.0 and old.id != "":
			dip = minf(dip, pow(sin(m.deck.level * PI * 0.5), 2.0) + pow(sin(old.level * PI * 0.5), 2.0))
			others += 1
	var line := MusicSets.beat_s("theme") * float(MusicSets.SETS.theme.enter)
	var off := minf(fposmod(at, line), line - fposmod(at, line))
	t.check(at > 0.0 and off <= MusicDirector.ENTRY_LEAD_S + 0.02, "handed over %.0f ms from a bar line" % (off * 1000.0))
	t.check(dip > 0.98, "no hole and no bump on the way (power %.2f)" % dip)
	t.check(others > 60 and others < 100, "within %.1f s" % (others / 60.0))
	t.check(m.deck.id == "cistern" and old.id == "" and old.player.stream == null, "the old set is let go")
	m.free()


## Two fight scores have different tempos: the first goes out from its bar line, the second begins right after, and they are
## never in memory together.
func test_one_court_goes_out_before_the_next_comes_in() -> void:
	var m := _score("lab")
	m.force("court")
	var clock := [0.0]
	m.position_source = func() -> float: return clock[0]
	for i in 90:
		clock[0] += 1.0 / 60.0
		m.update(1.0 / 60.0)
	var old := m.deck
	m.set_place("cistern", "")
	var out_at := -1.0
	var gone_at := -1.0
	for i in 60 * 6:
		clock[0] += 1.0 / 60.0
		m.update(1.0 / 60.0)
		if old.goal <= 0.0 and out_at < 0.0:
			out_at = clock[0]
		if out_at >= 0.0 and old.id == "" and gone_at < 0.0:
			gone_at = clock[0]
			break
		t.check(m._loading == "" and m._ready_set == "", "nothing is read while the first still sounds")
	var bar := MusicSets.beat_s("court") * 4.0
	var off := minf(fposmod(out_at, bar), bar - fposmod(out_at, bar))
	t.check(out_at > 0.0 and off <= MusicDirector.ENTRY_LEAD_S + 0.02, "goes out %.0f ms from a bar line" % (off * 1000.0))
	t.near(gone_at - out_at, MusicDirector.CROSS_S, 0.1, "in a fade")
	var t0 := Time.get_ticks_msec()
	var got := await _until(func() -> bool:
		m.update(0.016)
		return m.deck.id == "cistern" and m.deck.goal > 0.0, PATIENCE)
	t.check(got, "and the next one is there")
	t.note("read and started %d ms after the first was gone" % (Time.get_ticks_msec() - t0))
	# called back in the middle of the fade
	m.force("court")
	m.position_source = Callable()
	m.set_place("cistern", "")
	m.deck.goal = 0.0
	m.deck.level = 0.5
	m.set_place("lab", "")
	m.update(0.016)
	t.check(m.deck.id == "court" and m.deck.goal == 1.0, "or stays, if the player turns back")
	m.free()


func test_a_change_of_mind_does_not_pile_up_sets() -> void:
	var m := _score("lab")
	for i in 40:
		m.set_place("cistern" if i % 3 == 0 else "lab", "")
		m.set_state(["title", "fight", "credits", "menu"][i % 4])
		m.update(0.03)
		if i % 5 == 0:
			await process_frame
	m.set_place("cistern", "")
	m.set_state("fight")
	var got := await _until(func() -> bool:
		m.update(0.05)
		return m.deck.id == "cistern" and m.deck.level >= 1.0, 10.0)
	t.check(got, "it ends up where it was last sent (%s)" % m.deck.id)
	var kept := 0
	for d in m.decks:
		kept += 1 if d.id != "" else 0
	t.check(kept == 1 and m._streams.is_empty() and m._loading == "", "one set in memory (%d)" % kept)
	m.set_state("title")
	m.update(0.05)
	m.stop()
	t.check(m._loading == "" and m.decks[0].id == "" and m.decks[1].id == "", "stopping in the middle of a read drops it")
	m.free()


## Reading a set may not hold up a frame: the calls that start and collect it are timed.
func test_switching_sets_does_not_stop_a_frame() -> void:
	var m := _score("lab")
	await _until(func() -> bool:
		m.update(0.016)
		return m.deck.level >= 1.0, PATIENCE)
	var worst := 0
	var calls: Array[int] = []
	m.set_place("cistern", "")
	var stop := Time.get_ticks_msec() + 8000
	while m.deck.id != "cistern" and Time.get_ticks_msec() < stop:
		var t0 := Time.get_ticks_usec()
		m.update(0.016)
		calls.append(Time.get_ticks_usec() - t0)
		await process_frame
	t.check(m.deck.id == "cistern", "switched")
	calls.sort()
	worst = calls[-1]
	t.note("longest update while switching %.1f ms, typical %.2f ms" % [worst / 1000.0, calls[calls.size() / 2] / 1000.0])
	t.check(worst < 60_000, "never as long as reading the files would take (%.1f ms)" % (worst / 1000.0))
	m.free()


## A leading voice hands over at the ends of sections, never to itself, and the storm leans to the dark one.
func test_the_leading_voice_changes_with_the_sections() -> void:
	var shares := {}
	for theme: String in ["", "storm"]:
		var m := _score("cistern", theme)
		m.rng.seed = 11
		var seen := {}
		var last := m.voice
		for i in 400:
			m._new_section((m._section + 1) % 5)
			t.check(m.voice != last, "a new voice every section")
			last = m.voice
			seen[last] = int(seen.get(last, 0)) + 1
		t.check(seen.size() == 4, "lead, alt, both and nobody all get a turn")
		shares[theme] = float(seen.alt) / 400.0
		m.free()
	t.check(shares.storm > shares[""] + 0.03, "the dark voice leads more in the storm (%.2f, %.2f)" % [shares.storm, shares[""]])
	# in time: the gains follow, and only across a section line
	var m2 := _score("lab")
	m2.force("court")
	var clock := [0.0]
	m2.position_source = func() -> float: return clock[0]
	m2.intensity.value = 0.5
	m2.intensity.target = 0.5
	var bar := MusicSets.beat_s("court") * 4.0
	var changes: Array[float] = []
	var was := ""
	var i := 0
	while clock[0] < bar * 23.5:
		clock[0] += 0.05
		m2.update(0.05)
		m2.intensity.value = 0.5
		if m2.voice != was and was != "":
			changes.append(clock[0])
		was = m2.voice
		var off: int = MusicSets.ALT if was == "lead" else MusicSets.LEAD
		if fposmod(clock[0], bar * 8.0) > 3.0 and fposmod(clock[0], bar * 8.0) < bar * 8.0 - 1.0 and was in ["lead", "alt"]:
			t.check(m2.gains[off] <= MusicDeck.SILENT and m2.gains[MusicSets.LEAD + MusicSets.ALT - off] > 0.6, "only the %s sings" % was)
		i += 1
	t.check(changes.size() == 2, "two changes in 23 bars (%d)" % changes.size())
	for c in changes:
		t.check(absf(c - roundf(c / (bar * 8.0)) * bar * 8.0) < 0.2, "at a section line (%.2f s)" % c)
	m2.free()


func test_the_deciding_round_and_the_storm_never_go_slack() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	f[2].pos = me.pos + Vector3(0, 0, -14)
	var m := MusicDirector.new()
	var g := PackedFloat32Array([0, 0, 0, 0])
	m.set_place("cistern", "storm")
	m.set_state("fight")
	var storm := m.intensity.evaluate(h.w, me.id)
	m.set_place("lab", "")
	var dusk := m.intensity.evaluate(h.w, me.id)
	m.set_state("tense")
	var tense := m.intensity.evaluate(h.w, me.id)
	MusicIntensity.layer_gains(tense, 0.0, g)
	t.check(storm > dusk and tense > 0.7 and g[1] == 1.0 and g[2] == 1.0, "dusk %.2f, storm %.2f, deciding round %.2f" % [dusk, storm, tense])
	m.intensity.knocked_out = true
	t.check(m.intensity.evaluate(h.w, me.id) < 0.1, "a knockout still empties it")
	m.free()


# ------------------------------------------------------------ the air

func test_every_court_has_its_own_air() -> void:
	t.check(AmbiencePlaces.court("cistern", "storm") == "cistern_storm" and AmbiencePlaces.court("cistern", "") == "cistern"
		and AmbiencePlaces.court("lab", "") == "lab" and AmbiencePlaces.court("unknown", "storm") == "lab", "found by arena and theme")
	t.check(AmbiencePlaces.court("kiln", "night") == "kiln" and AmbiencePlaces.court("lab", "morning") == "lab_morning" and MusicSets.for_place("kiln") == "kiln", "the yard and the morning too")
	var yard := AmbienceBed.files_of("kiln")
	t.check(yard.has("kiln_night") and yard.has("crickets") and yard.has("fire_mouth") and not yard.has("wind_court") and not yard.has("dusk_life"), "fires and a still night in the yard")
	var rain := AmbienceBed.files_of("cistern_storm")
	t.check(rain.has("rain_bed") and rain.has("gutter") and rain.has("thunder_1"), "the storm rains")
	for c: String in ["lab", "cistern"]:
		var f := AmbienceBed.files_of(c)
		t.check(not f.has("rain_bed") and not f.has("thunder_1") and f.has("dusk_life"), "%s at dusk is dry and alive" % c)
	for c: String in AmbiencePlaces.COURTS:
		var d: Dictionary = AmbiencePlaces.COURTS[c]
		t.check((d.places as Array).size() <= AmbienceBed.EMITTERS and (d.beds as Dictionary).size() <= AmbienceBed.BEDS, "%s fits the players" % c)
		for f in AmbienceBed.files_of(c):
			t.check(ResourceLoader.exists(AmbienceBed.path(f)), "%s: %s exists" % [c, f])


## Positions belong to what is built: each marked place lies at a mark of the court's model, water at the edge of a pool.
func test_places_match_the_courts() -> void:
	for c: String in AmbiencePlaces.COURTS:
		var arena := c.get_slice("_", 0)
		if arena == "wild":
			continue                 # the open land has no built marks: wind, and a river that goes with the listener
		var scene: Node = (load("res://assets/environment/court_%s.glb" % arena) as PackedScene).instantiate()
		var marks := {}
		for n in scene.find_children("mark_*", "", true, false):
			var kind := String(n.name).trim_prefix("mark_").rstrip("0123456789").trim_suffix("_")
			if not marks.has(kind):
				marks[kind] = []
			marks[kind].append((n as Node3D).position)
		var d: Dictionary = AmbiencePlaces.COURTS[c]
		var all: Array = (d.places as Array).duplicate()
		for e: String in d.events:
			if d.events[e].has("mark"):
				all.append({"file": e, "mark": d.events[e].mark, "at": d.events[e].at[0]})
		var checked := 0
		for p: Dictionary in all:
			if not p.has("mark"):
				continue
			checked += 1
			var near := INF
			for at: Vector3 in marks.get(p.mark, []):
				near = minf(near, at.distance_to(p.at))
			t.check(near < 0.6, "%s: %s is %.1f m from a %s mark" % [c, p.file, near, p.mark])
		t.check(checked >= 2, "%s: %d places checked" % [c, checked])
		scene.free()


func test_the_air_follows_the_court_and_steps_back() -> void:
	var d := _director()
	d.ambient.set_court("cistern", "storm")
	d.ambient.set_on(true)
	var a := d.ambient
	var step := func() -> bool:
		a.update(0.05)
		return a.court == "cistern_storm" and a._fade >= 0.0
	t.check(await _until(step, PATIENCE), "the storm fades in")
	t.check(a.wind.playing and a.wind.stream.resource_path.ends_with("rain_bed.ogg"), "rain is the bed")
	var n := 0
	for e in a.emitters:
		n += 1 if e.playing else 0
	t.check(n == (AmbiencePlaces.COURTS.cistern_storm.places as Array).size(), "all %d places sound" % n)
	var open := a.wind.volume_db
	a.warned = true
	for i in 6:
		a.update(1.0 / 60.0)
	t.check(a.wind.volume_db <= open + AmbienceBed.WARN_DB + 0.1, "it steps back %.1f dB within 0.1 s of a warning" % (open - a.wind.volume_db))
	# no thunder may begin while there is a warning or shortly after one
	a.events_played.clear()
	for i in 4000:
		a.update(0.05)
	t.check(not a.events_played.has("thunder"), "no thunder in 200 s of warnings")
	a.warned = false
	a._next["thunder"] = 0.0
	a.event_wide.stop()
	a.update(0.05)
	t.check(not a.events_played.has("thunder"), "nor right after one")
	for i in 3000:
		a.event_wide.stop()
		a.update(0.05)
	t.check(int(a.events_played.get("thunder", 0)) >= 2 and int(a.events_played.get("gust", 0)) >= 5, "but it does roll later (%s)" % a.events_played)
	a.set_court("lab", "")
	step = func() -> bool:
		a.update(0.05)
		return a.court == "lab" and a._fade >= 0.0
	t.check(await _until(step, PATIENCE), "and another court replaces it")
	t.check(a.wind.stream.resource_path.ends_with("wind_court.ogg") and not a._streams.has("rain_bed"), "the rain has left memory")
	a.paused_look = true
	for i in 60:
		a.update(0.05)
	t.near(a.wind.volume_db, float(AmbiencePlaces.COURTS.lab.beds.wind_court) + AmbienceBed.PAUSED_DB, 0.1, "quieter in the pause menu")
	a.set_court("cistern", "")
	a.update(3.0)
	a.update(0.05)
	a.set_on(false)
	t.check(a._loading.is_empty() and a.court == "" and not a.wind.playing, "switching off in the middle of a read drops it")
	_done(d)


## Courts share files (a spout, a flame). A read that ends after another court was asked for must not start that one in part.
func test_a_court_sounds_only_when_all_its_files_are_there() -> void:
	var a := AmbienceBed.new()
	root.add_child(a)
	a.on = true
	for from: String in AmbiencePlaces.COURTS:
		for to: String in AmbiencePlaces.COURTS:
			if from == to:
				continue
			a._stop_all()
			for f in AmbienceBed.files_of(from):
				a._streams[f] = load(AmbienceBed.path(f))
			a._want = to
			a._take()
			var whole := true
			for f in AmbienceBed.files_of(to):
				whole = whole and AmbienceBed.files_of(from).has(f)
			t.check((a.court == to) == whole and (a.court == "") == not whole, "%s asked for with the files of %s: %s" % [to, from, a.court if a.court != "" else "silent"])
			var silent := 0
			for i in a.emitters.size():
				silent += 1 if a.court != "" and i < (AmbiencePlaces.COURTS[a.court].places as Array).size() and a.emitters[i].stream == null else 0
			t.check(silent == 0, "and no place without its sound")
	# And then it is read after all.
	a._stop_all()
	var step := func() -> bool:
		a.update(0.05)
		return a.court == a._want
	t.check(await _until(step, PATIENCE), "%s is read next" % a._want)
	a.set_on(false)
	a.free()


## Thunder starts slowly and stays dark; the lightning warning is quick and bright (also measured by check_masking.py).
func test_thunder_is_no_warning() -> void:
	for k in 3:
		var s := load(AmbienceBed.path("thunder_%d" % (k + 1))) as AudioStreamOggVorbis
		s.loop = false
		var pb := s.instantiate_playback()
		pb.start(0.0)
		var buf := pb.mix_audio(1.0, 44100 * 3)
		var loud := 0.0
		var first := 0.0
		var steps := 0.0
		var energy := 0.0
		for i in range(1, buf.size()):
			loud = maxf(loud, absf(buf[i].x))
			if i < 4410:
				first = maxf(first, absf(buf[i].x))
			steps += pow(buf[i].x - buf[i - 1].x, 2.0)
			energy += pow(buf[i].x, 2.0)
		t.check(first < loud * 0.45, "thunder %d swells: %.0f%% of its height in the first 0.1 s" % [k + 1, 100.0 * first / loud])
		# rms step over rms = 2 sin(pi f / rate) for a tone: an average frequency
		var hz := asin(minf(sqrt(steps / energy) * 0.5, 1.0)) / PI * 44100.0
		t.check(hz < 500.0, "and stays dark (%.0f Hz)" % hz)


# ------------------------------------------------------------ hits

func _heard(d: AudioDirector) -> Array[String]:
	var out: Array[String] = []
	for v in d.pool.voices:
		if v.player.playing:
			out.append(v.group)
	return out


func test_every_element_hurts_in_its_own_voice() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var rival: ActorState = f[2]
	var d := _director()
	d.bind(h.w, me.id)
	var quiet := func() -> void:
		for v in d.pool.voices:
			v.player.stop()
	for spec: Array in [["stone", "hit_stone"], ["water", "hit_water"], ["fire", "hit_fire"], ["air", "hit_air"], ["lightning", "hit_bolt"],
			["lava", "hit_fire"]]:
		quiet.call()
		var levels := PackedFloat32Array()
		for dmg: float in [4.0, 24.0]:
			quiet.call()
			d.sim_tick([{"type": "hit", "actor": me.id, "attacker": rival.id, "damage": dmg, "kind": spec[0], "result": "hit"}] as Array[Dictionary])
			t.check(_heard(d).has(spec[1]), "%s is heard as %s (%s)" % [spec[0], spec[1], _heard(d)])
			for v in d.pool.voices:
				if v.player.playing and v.group == spec[1]:
					levels.append(v.player.volume_db)
		t.check(levels.size() == 2 and levels[1] > levels[0] + 3.0, "%s: a strong one is louder" % spec[1])
	quiet.call()
	d.sim_tick([{"type": "shatter", "body": 77, "actor": -1}, {"type": "hit", "actor": me.id, "damage": 9.0, "kind": "water", "body": 77}] as Array[Dictionary])
	t.check(_heard(d).has("hit_ice"), "a shard that breaks on you is ice")
	quiet.call()
	d.sim_tick([{"type": "stagger", "actor": me.id, "kind": "guard_break"}] as Array[Dictionary])
	t.check(_heard(d).has("guard_break"), "a broken guard is heard: the simulation reports it as a stagger")
	t.check(d.music.intensity.heat > 0.3, "and moves the score")
	quiet.call()
	d.sim_tick([{"type": "stagger", "actor": rival.id, "kind": "knockdown"}] as Array[Dictionary])
	t.check(_heard(d).has("knockdown"), "so is an attacker thrown by a perfect guard")
	quiet.call()
	d.sim_tick([{"type": "stagger", "actor": me.id, "kind": "knockdown"}, {"type": "hit", "actor": me.id, "damage": 9.0, "kind": "air",
		"result": "knockdown"}] as Array[Dictionary])
	t.check(not _heard(d).has("knockdown"), "a hit brings its own (effect layer): not twice")
	_done(d)


func test_quick_strikes_have_a_quiet_warning() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var d := _director()
	d.bind(h.w, f[1].id)
	for mv: String in ["flare", "gust", "lash"]:
		d.sim_tick([{"type": "telegraph", "actor": f[2].id, "move": mv, "time": 0.3}] as Array[Dictionary])
		t.check(_heard(d).has("tell_" + mv), "a rival's %s is announced" % mv)
		t.check(d._warn_t > 0.0, "and counts as a warning")
		var len_s := d.bank.stream("tell_" + mv).get_length()
		t.check(len_s <= 0.31, "short (%.2f s)" % len_s)
		for big: String in ["tell_earth", "tell_lightning"]:
			t.check(d.bank.loudness("tell_" + mv) + d.bank.volume("tell_" + mv) < d.bank.loudness(big) + d.bank.volume(big) - 1.0, "%s is quieter than %s" % [mv, big])
	for v in d.pool.voices:
		v.player.stop()
	d.sim_tick([{"type": "telegraph", "actor": f[1].id, "move": "flare"}] as Array[Dictionary])
	t.check(not _heard(d).has("tell_flare"), "your own are not")
	_done(d)


## Each heavy attack of a rival has a warning of its own, two takes of it, between the quiet ones and the bolt in level; your own charge is
## silent in that voice but ticks when it is full, and the ice is heard forming while it is held, not again as it flies.
func test_charged_moves_are_announced_and_your_own_answers() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var rival: ActorState = f[2]
	var d := _director()
	d.bind(h.w, me.id)
	var used := {}
	for mv: String in ["earth_heavy", "ice_lance", "blaze", "cyclone", "lightning"]:
		var tell: String = CombatCues.TELLS[mv]
		t.check(not used.has(tell), "%s has a voice of its own" % mv)
		used[tell] = true
		for v in d.pool.voices:
			v.player.stop()
		d.sim_tick([{"type": "telegraph", "actor": rival.id, "move": mv, "time": 0.3}] as Array[Dictionary])
		t.check(_heard(d).has(tell), "a rival's %s is announced (%s)" % [mv, _heard(d)])
		t.check(d.pool.playing_group("freeze") == (1 if mv == "ice_lance" else 0), "and the ice is heard forming, nothing else")
		for v in d.pool.voices:
			v.player.stop()
		d.sim_tick([{"type": "telegraph", "actor": me.id, "move": mv, "time": 0.3}] as Array[Dictionary])
		t.check(not _heard(d).has(tell), "your own is not")
		t.check(d.pool.playing_group("freeze") == 0, "nor does ice form before it is sure to be a charge")
	for tell: String in ["tell_ice", "tell_cyclone", "tell_blaze"]:
		t.check((d.bank.groups[tell] as PackedStringArray).size() >= 2, "%s has two takes" % tell)
		var level := d.bank.loudness(tell) + d.bank.volume(tell)
		t.check(level > d.bank.loudness("tell_flare") + d.bank.volume("tell_flare") + 1.0 and level < d.bank.loudness("tell_lightning") + d.bank.volume("tell_lightning"),
			"%s stands between a quick strike and the bolt (%.1f dB)" % [tell, level])
	for mv: String in CombatCues.FULL:
		for v in d.pool.voices:
			v.player.stop()
		d.sim_tick([{"type": "charge_full", "actor": rival.id, "move": mv}] as Array[Dictionary])
		t.check(_heard(d).is_empty(), "a rival's full %s says nothing more" % mv)
		d.sim_tick([{"type": "charge_full", "actor": me.id, "move": mv}] as Array[Dictionary])
		t.check(d.pool.playing_group(CombatCues.FULL[mv]) == 1, "yours ticks: %s" % mv)
	for v in d.pool.voices:
		v.player.stop()
	d.sim_tick([{"type": "launch", "actor": me.id, "body": -1, "kind": "ice"}] as Array[Dictionary])
	t.check(d.pool.playing_group("freeze") == 0, "no second frost as it leaves")
	_done(d)


func _tick_with(d: AudioDirector, e: Array[Dictionary] = []) -> void:
	d.sim_tick(e)
	d.cues.update_flight(Vector3(0, 1.5, 6))


## Rides, by made-up events: a start, a loop of its own for each element that follows the fighter's speed, an end; and an end also when nobody
## tells it: the rider is down, the round is new, the simulation stands still.
func test_a_ride_is_heard_as_long_as_it_lasts() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var d := _director()
	d.bind(h.w, me.id)
	var key := "ride%d" % me.id
	for el: int in 4:
		var how: Dictionary = CombatCues.RIDES[["earth", "water", "fire", "air"][el]]
		for v in d.pool.voices:
			v.player.stop()
		me.vel = Vector3(0, 0, -how.top)
		_tick_with(d, [{"type": "ride", "actor": me.id, "element": el, "dir": Vector3.FORWARD}])
		t.check(d.pool.loop_name(key) == how.loop, "%s (%s)" % [how.loop, d.pool.loop_name(key)])
		t.check(_heard(d).has(how.on[0]), "it starts with %s" % how.on[0])
		var l: VoicePool.Loop = d.pool._by_key[key]
		var fast := Vector2(l.target, l.player.pitch_scale)
		me.vel *= 0.4
		_tick_with(d)
		t.check(l.target < fast.x - 3.0 and l.player.pitch_scale < fast.y - 0.05, "slower is quieter and lower (%.1f dB, %.2f)" % [l.target - fast.x, l.player.pitch_scale / fast.y])
		for v in d.pool.voices:
			v.player.stop()
		_tick_with(d, [{"type": "ride_end", "actor": me.id, "element": el, "at": me.pos}])
		t.check(d.pool.loop_name(key) == "" and _heard(d).has(how.off[0]), "it ends with %s (%s)" % [how.off[0], _heard(d)])
	var ride: Array[Dictionary] = [{"type": "ride", "actor": me.id, "element": Sim.Element.WATER, "dir": Vector3.FORWARD}]
	_tick_with(d, ride)
	me.health = 0.0
	_tick_with(d)
	t.check(d.pool.loop_name(key) == "", "over when the rider is down")
	me.health = 100.0
	_tick_with(d, ride)
	for i in CombatCues.RIDE_TICKS:
		_tick_with(d)
	t.check(d.pool.loop_name(key) == "", "over when the end was never told")
	_tick_with(d, ride)
	for i in CombatCues.SILENT_FRAMES + 1:
		d.cues.update_flight(Vector3.ZERO)
	t.check(d.pool.loop_name(key) == "", "over when the simulation stands still")
	_tick_with(d, ride)
	d.bind(_fight()[0].w, me.id)
	_tick_with(d)
	t.check(d.pool.active_loops() == 0 and d.cues._moving.is_empty(), "a new scenario starts without it")
	_done(d)


func test_a_sent_wall_grinds_and_breaks_off() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var me: ActorState = f[1]
	var rival: ActorState = f[2]
	var d := _director()
	d.bind(h.w, me.id)
	d.sim_tick([{"type": "telegraph", "actor": rival.id, "move": "shove", "time": 0.24}] as Array[Dictionary])
	t.check(_heard(d).has("tell_shove") and d._warn_t > 0.0, "a rival's wall trembles first")
	var wall := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.WALL, 90.0, Vector3(0, 0, -2), "test")
	var key := "shove%d" % wall.id
	wall.vel = Vector3(0, 0, 10)
	_tick_with(d, [{"type": "shove", "actor": rival.id, "body": wall.id, "at": wall.pos, "dir": Vector3.BACK}])
	t.check(_heard(d).has("wall_shove") and d.pool.loops_on("wall_shove_loop", true) == 1, "it breaks loose and grinds, as a warning")
	var l: VoicePool.Loop = d.pool._by_key[key]
	var fast := Vector2(l.target, l.player.pitch_scale)
	wall.vel = Vector3(0, 0, 4)
	_tick_with(d)
	t.check(l.target < fast.x - 3.0 and l.player.pitch_scale < fast.y - 0.05, "and slows down in what you hear")
	_tick_with(d, [{"type": "shove_end", "body": wall.id, "at": wall.pos}])
	t.check(d.pool.loop_name(key) == "" and _heard(d).has("wall_shove_end"), "it stops with a jolt")
	_tick_with(d, [{"type": "shove", "actor": me.id, "body": wall.id, "at": wall.pos, "dir": Vector3.FORWARD}])
	t.check(d.pool.loops_on("wall_shove_loop") == 1, "your own is no warning")
	wall.alive = false
	_tick_with(d)
	t.check(d.pool.loop_name(key) == "", "no wall, no grinding")
	_done(d)


func test_a_wall_let_go_is_heard_going_down_once() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var d := _director()
	d.bind(h.w, (f[1] as ActorState).id)
	var wall := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.WALL, 90.0, Vector3(0, 0, -2), "test")
	for up in [0.3, 0.7, 1.0, 1.0]:
		wall.wall_rise = up
		_tick_with(d)
	t.check(not _heard(d).has("wall_raise"), "nothing of its own on the way up: the event says that")
	var plays := 0
	for down in [0.95, 0.88, 0.5, 0.2]:
		wall.wall_rise = down
		_tick_with(d)
		for v in d.pool.voices:
			if v.player.playing and v.group == "wall_raise":
				plays += 1
				v.player.stop()
	t.check(plays == 1, "it grinds back into the floor, once (%d)" % plays)
	h.w.remove_body(wall, "sank")
	_tick_with(d)
	t.check(d.cues._walls.is_empty(), "and is forgotten")
	_done(d)


func test_stone_on_stone_is_more_than_an_impact() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var d := _director()
	d.bind(h.w, f[1].id)
	var got := PackedFloat32Array()
	for spec: Array in [[9.0, 6.0], [9.0, 20.0], [80.0, 20.0]]:
		for v in d.pool.voices:
			v.player.stop()
		d.pool._stack_at = -1000
		var one := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, spec[0], Vector3(0, 1, 1), "test")
		var two := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, spec[0], Vector3(0, 1, 1.4), "test")
		d.sim_tick([{"type": "clash", "body": one.id, "other": two.id, "at": Vector3(0, 1, 1.2), "speed": spec[1], "both": false, "actor": f[1].id}] as Array[Dictionary])
		t.check(d.pool.playing_group("stone_clash") == 1, "a clash of %.0f kg" % spec[0])
		t.check(d.pool.playing_group("stone_impact_heavy") == (1 if spec[0] >= 40.0 else 0), "only boulders shake the ground with it")
		for v in d.pool.voices:
			if v.player.playing and v.group == "stone_clash":
				got.append(v.player.volume_db)
				got.append(v.player.pitch_scale)
	t.check(got[2] > got[0] + 2.0, "faster is louder (%.1f, %.1f dB)" % [got[0], got[2]])
	t.check(got[4] > got[2] + 2.0 and got[5] < got[3], "heavier is louder and lower (%.1f, %.1f dB)" % [got[2], got[4]])
	var bank := d.bank
	t.check(bank.loudness("stone_clash") + bank.volume("stone_clash") + CombatCues.CLASH_DB.y > bank.loudness("stone_impact_1") + bank.volume("stone_impact_1") + 2.0, "a hard one stands over an impact")
	_done(d)


func test_the_hearths_and_the_loaded_wind() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var d := _director()
	d.bind(h.w, f[1].id)
	var at := Vector3(3, 1, 0)
	var draw: Array[Dictionary] = [{"type": "hearth_draw", "actor": f[1].id, "fire": 1, "at": at, "amount": 21.0}]
	var none: Array[Dictionary] = []
	for i in 24:
		_tick_with(d, draw if i % 8 == 0 else none)
		t.check(d.pool.loop_name("hearth1") == "hearth_draw_loop", "fire is sucked out without a gap (%d)" % i)
	for i in CombatCues.HEARTH_TICKS:
		_tick_with(d)
	t.check(d.pool.loop_name("hearth1") == "", "over when nobody draws any more")
	_tick_with(d, draw)
	_tick_with(d, [{"type": "hearth_out", "fire": 1, "at": at}])
	t.check(d.pool.loop_name("hearth1") == "" and _heard(d).has("hearth_out"), "quenched")
	_tick_with(d, [{"type": "hearth_lit", "fire": 1, "at": at}])
	t.check(_heard(d).has("fire_ignite"), "and it catches again")
	var stone := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 14.0, Vector3(1, 0.3, 0), "test")
	var pud := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, 3.0, Vector3(1, 0, 1), "test")
	_tick_with(d, [{"type": "carried", "actor": f[1].id, "body": stone.id}, {"type": "spray", "actor": f[1].id, "body": pud.id, "at": pud.pos}])
	t.check(_heard(d).has("carried") and _heard(d).has("spray"), "the cyclone takes stones and water along")
	_done(d)


func test_water_in_the_hand_laps_and_drips() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var d := _director()
	d.bind(h.w, f[1].id)
	var b := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.BLOB, 8.0, Vector3(0, 1.4, 3), "test")
	b.controller = f[1].id
	d.cues.update_flight(Vector3.ZERO)
	t.check(d.pool.loops_on("water_shield_loop") == 1, "held")
	b.controller = -1
	d.cues.update_flight(Vector3.ZERO)
	t.check(d.pool.loops_on("water_shield_loop") == 0, "let go")
	_done(d)


func test_big_things_sound_bigger() -> void:
	var f := _fight()
	var h: SimHarness = f[0]
	var d := _director()
	d.bind(h.w, f[1].id)
	for g: String in AudioDirector.ENERGY:
		var span: Array = AudioDirector.ENERGY[g]
		var got := PackedFloat32Array()
		for m: float in [span[0], sqrt(float(span[0]) * float(span[1])), span[1]]:
			var at := Vector3(m, 0, 3)
			d.cues.remember(at, m)
			got.append(d.energy(g, at))
		t.check(is_equal_approx(got[0], -1.0) and absf(got[1]) < 0.01 and is_equal_approx(got[2], 1.0), "%s grows with mass %s" % [g, got])
		t.check(d.energy(g, Vector3(500, 0, 0)) == 0.0, "%s without a known mass is as mixed" % g)
	_done(d)


func test_a_phone_mixes_fewer_voices() -> void:
	var p := VoicePool.new(true)
	t.check(p.voices.size() == 16 and p.loops.size() == 10, "16 and 10 on a phone (%d, %d)" % [p.voices.size(), p.loops.size()])
	p.free()


func test_playback_comes_back_after_an_interruption() -> void:
	var d := _director()
	d.ambience(true)
	await _until(func() -> bool: return d.music.player.playing and d.ambient.wind.playing, 8.0)
	d.music.player.stop()
	d.ambient.wind.stop()
	for e in d.ambient.emitters:
		e.stop()
	d.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await process_frame
	await process_frame
	t.check(d.music.player.playing and d.ambient.wind.playing and d.ambient.emitters[0].playing, "score, bed and places play again")
	d.ambience(false)
	d.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await process_frame
	await process_frame
	t.check(not d.music.player.playing and not d.ambient.wind.playing, "but not what was switched off")
	_done(d)


# ------------------------------------------------------------ in the game

func test_the_game_tells_the_score_where_it_is() -> void:
	var g: Game = load("res://main.tscn").instantiate()
	root.add_child(g)
	for i in 20:
		await process_frame
	var d := g.audio
	var mo := d.moments
	if not t.check(mo != null, "Game lets the audio follow it"):
		g.free()
		return
	var look := func() -> void:
		mo._t = 0.0
		mo.update(0.1)
	g.load_scenario("duel_warden")
	await process_frame
	look.call()
	t.check(d.music.place == "cistern" and d.music.mood == "storm" and d.ambient._want == "cistern_storm", "the Warden waits in the storm")
	g.load_scenario("sandbox")
	await process_frame
	look.call()
	t.check(d.music.place == "court" and d.music.mood == "" and d.ambient._want == "lab", "the sandbox is the first court at dusk")
	# Free practice may stand on any court in any light: what is heard is what is seen, not what the scenario names.
	var heard := {}
	for arena: String in ArenaView.LIGHTS:
		for theme in ArenaView.themes_for(arena):
			g.settings.court = arena
			g.settings.light = theme
			# the open land is no court one can spar on: it has its own scenario, in the same lights
			g.load_scenario("open_land@" + theme if arena == "wild" else "spar")
			await process_frame
			look.call()
			var key := "%s/%s" % [arena, theme]
			t.check(g.world.arena.id == arena and String(g.arena_view.theme) == theme, "free practice on %s" % key)
			t.check(d.ambient._want == AmbiencePlaces.court(arena, theme), "%s sounds like %s" % [key, d.ambient._want])
			t.check((d.music.mood == "storm") == (theme == "storm"), "%s: its score is %s" % [key, d.music.mood if d.music.mood != "" else "calm"])
			heard[d.ambient._want] = true
	for c: String in AmbiencePlaces.COURTS:
		t.check(heard.has(c), "%s can be heard" % c)
	var duel := DuelMatch.new()
	t.check(mo.result_stinger(duel) == "defeat", "a lost duel")
	duel.wins_player = DuelMatch.ROUNDS_TO_WIN
	t.check(mo.result_stinger(duel) == "victory", "a won one")
	duel.medal = 3
	t.check(mo.result_stinger(duel) == "medal", "one with a medal")
	var last: String = (TrainingPath.CHAPTERS[0].items as Array).back()
	duel.item_id = last
	mo._beaten.clear()
	t.check(mo.result_stinger(duel) == "chapter", "the first win over %s opens a chapter" % last)
	mo._beaten[last] = true
	t.check(mo.result_stinger(duel) == "medal", "the second does not")
	paused = false
	g.free()


func test_wired_into_the_game() -> void:
	var g: Node = load("res://main.tscn").instantiate()
	root.add_child(g)
	for i in 30:
		await process_frame
	var d: AudioDirector = g.get("audio")
	if t.check(d != null and d.world == g.get("world"), "director is bound to the sim"):
		await _until(func() -> bool: return d.music.player.playing, 8.0)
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


# ------------------------------------------------------------ the open land

## A fighter alone in the open land, a director that listens, and what has sounded.
func _wild() -> Array:
	var h := SimHarness.new(5)
	h.w.arena = ArenaMap.make("wild")
	var p := h.actor("P", Vector3(0, h.w.arena.base_floor(0, 8), 8), 0, {}, Sim.Element.EARTH)
	var d := _director()
	d.bind(h.w, p.id)
	d.listener.position = p.pos + Vector3(0, 2, 4)
	d.pool.listener_pos = d.listener.position
	h.step(5)
	h.log.clear()
	return [h, p, d]


## `n` ticks of sim and sound; adds the loops and one-shot groups that sounded to `heard`, and the deepest silence.
func _listen(h: SimHarness, d: AudioDirector, n: int, heard: Dictionary) -> void:
	for i in n:
		h.log.clear()
		h.step(1)
		for x: ActorIntent in h.intents.values():
			x.great_pressed = false
		d.sim_tick(h.log)
		for e in h.log:
			heard["event " + String(e.type) + (" " + String(e.phase) if e.type == "great" else "")] = true
		for nm: String in d.great.sounding().values():
			heard[nm] = true
			if d.pool.loops_on(nm) == 0:
				heard["missing " + nm] = true
		for v in d.pool.voices:
			if v.player.playing:
				heard[v.group] = true
		if d.great.hush_left > 0.0:
			heard["hush"] = true
		d.great.update(Sim.DT, false)
		d.pool.update(Sim.DT)
		for v in d.pool.voices:
			v.player.stop()


func _hush_db() -> float:
	var bus := AudioServer.get_bus_index(AudioBuses.SFX)
	for i in AudioServer.get_bus_effect_count(bus):
		var e := AudioServer.get_bus_effect(bus, i) as AudioEffectAmplify
		if e != null:
			return e.volume_db
	return NAN


func test_every_great_form_is_heard_and_falls_silent() -> void:
	var wants := {
		Sim.Element.EARTH: ["great_gather_earth_loop", "great_full", "great_loose_earth", "great_earth_run_loop", "great_tooth", "great_earth_peak", "hush"],
		Sim.Element.WATER: ["great_gather_water_loop", "great_full", "great_loose_water", "great_wave_loop", "hush"],
		Sim.Element.FIRE: ["great_gather_fire_loop", "great_full", "great_sun_fall", "great_sun_burst", "hush"],
		Sim.Element.AIR: ["great_gather_air_loop", "great_full", "great_loose_air", "great_storm_low_loop", "great_storm_high_loop", "great_storm_end", "hush"],
	}
	for el: int in wants:
		var made := _wild()
		var h: SimHarness = made[0]
		var p: ActorState = made[1]
		var d: AudioDirector = made[2]
		await process_frame
		p.element = el
		h.it(p).great_pressed = true
		h.it(p).great_held = true
		var heard := {}
		_listen(h, d, 200, heard)
		h.it(p).great_held = false
		_listen(h, d, 960, heard)
		for nm: String in wants[el]:
			t.check(heard.has(nm), "%s: %s sounds (%s)" % [Sim.Element.keys()[el], nm, heard.keys()])
		for nm: String in heard:
			t.check(not nm.begins_with("missing"), "%s got a player" % nm)
		t.check(h.w.wild.greats.all(func(g: Great) -> bool: return g.element == Sim.Element.FIRE), "the form is over")
		for nm: String in d.great.sounding().values():
			t.check(nm == "great_wildfire_loop" or nm == "lava_bubble_loop", "%s: only what burns still sounds, not %s" % [Sim.Element.keys()[el], nm])
		t.check(d.great.hush_left == 0.0 and _hush_db() == 0.0, "no silence is left over")
		# leaving the round stops what is left
		d.bind(h.w, p.id)
		t.check(d.great.sounding().is_empty() and d.pool.active_loops() == 0, "a new round is quiet (%d loops)" % d.pool.active_loops())
		_done(d)


func test_the_land_itself_is_heard_and_crowds_are_thinned() -> void:
	var made := _wild()
	var h: SimHarness = made[0]
	var p: ActorState = made[1]
	var d: AudioDirector = made[2]
	await process_frame
	var th := WildThing.new()
	th.kind = WildThing.K.BLOCK
	th.h = 9.0
	th.pos = p.pos + Vector3(0, 0, -10)
	var at := th.pos
	var ev: Array[Dictionary] = []
	for i in 40:
		ev.append({"type": "thud", "at": at, "k": 0.3 + i * 0.03, "thing": th, "wet": false})
		ev.append({"type": "thing_loose", "thing": th})
	ev.append_array([{"type": "tree_cracks", "thing": th, "at": at}, {"type": "tree_down", "thing": th, "at": at, "from": at, "water": true},
		{"type": "splash", "at": at, "k": 1.0}, {"type": "wave_breaks", "at": at, "k": 1.0, "dir": Vector3.FORWARD}, {"type": "thing_lit", "thing": th, "at": at}])
	d.sim_tick(ev)
	for nm: String in ["great_rock_thud", "great_tree_crack", "great_tree_fall", "great_big_splash", "great_wave_break", "great_ruin_collapse", "fire_ignite"]:
		t.check(d.pool.playing_group(d.bank.group_of(d.bank.pick(nm))) >= 1, "%s sounds" % nm)
	t.check(d.pool.playing_group("great_rock_thud") == 1, "forty thuds at once are one, the strongest")
	# a fire: one or two loops while it burns, none when it is out
	h.w.wild.kindle(h.w, p.pos + Vector3(0, 0, -6), 6.0, p.id)
	var heard := {}
	_listen(h, d, 20, heard)
	t.check(heard.has("great_wildfire_loop") and d.pool.loops_on("great_wildfire_loop") <= 2, "the wildfire roars")
	h.w.wild.douse(h.w, p.pos, 80.0)
	_listen(h, d, 20, heard)
	t.check(d.great.sounding().is_empty(), "doused, it is still")
	# a world that stops (a result card) falls quiet by itself, and a pause lets go of the silence
	d.great.hush("x")
	t.check(_hush_db() == GreatCues.HUSH_DB, "held down")
	d.great.update(0.01, true)
	t.check(_hush_db() == 0.0, "the pause menu is not muted")
	_done(d)


func test_great_blows_carry_far_and_are_felt() -> void:
	t.check(VoicePool.distance_db(60.0, false, true) > VoicePool.distance_db(60.0) + 6.0, "a great blow carries across the land")
	t.check(GreatFeel.strength(10.0, 1.0) > GreatFeel.strength(60.0, 1.0) and GreatFeel.strength(500.0, 0.0) > 0.0, "weaker further off, never nothing")
	var made := _wild()
	var h: SimHarness = made[0]
	var p: ActorState = made[1]
	var d: AudioDirector = made[2]
	var was := Haptics.hardware_enabled
	Haptics.hardware_enabled = false
	Haptics.reset_for_tests()
	var feel := GreatFeel.new()
	h.it(p).great_pressed = true
	h.it(p).great_held = true
	var pulses := 0
	for i in 60:
		h.step(1)
		h.it(p).great_pressed = false
		feel.hand(h.w, [], p.id)
		OS.delay_msec(4)
	pulses = Haptics.pulse_count
	t.check(pulses >= 2 and Haptics.last_kind == "tremble", "the ground trembles while it gathers (%d)" % pulses)
	await _wait(0.1)
	feel.hand(h.w, [{"type": "great", "phase": "hit", "at": p.pos, "power": 1.0}], p.id)
	t.check(Haptics.last_kind == "quake", "the blow is one long pulse")
	t.check(not Haptics.tremble(1.0), "and no tremble cuts into it")
	Haptics.reset_for_tests()
	Haptics.hardware_enabled = was
	_done(d)


func test_the_open_land_has_its_own_air_and_music() -> void:
	t.check(AmbiencePlaces.court("wild", "dusk") == "wild" and AmbiencePlaces.court("wild", "morning") == "wild_morning"
		and AmbienceBed.files_of("wild").has("wild_wind") and AmbienceBed.files_of("wild").has("river"), "wind over grass and a river")
	var map := WildMap.make_wild()
	var chunks := map.chunks.size()
	var water: Variant = AudioDirector.nearest_water(map, Vector3(14.0, 0.0, -84.0))
	t.check(water != null and map.chunks.size() == chunks, "water near the lake is found without growing the land")
	var g: Game = load("res://main.tscn").instantiate()
	root.add_child(g)
	for i in 20:
		await process_frame
	g.load_scenario("open_land")
	await process_frame
	var mo := g.audio.moments
	var look := func() -> void:
		mo._t = 0.0
		mo.update(0.1)
	look.call()
	t.check(g.audio.music.place == "court" and g.audio.music.state == "quiet" and g.audio.ambient._want.begins_with("wild"), "the calm of the Quiet Hour")
	Great.launch(g.world, g.player, Sim.Element.AIR, 1.0, g.player.pos + Vector3(0, 0, -30))
	for i in 30:
		await process_frame
		await physics_frame
	look.call()
	t.check(g.audio.music.state == "great" and g.audio.great.sounding().size() >= 2, "the drums swell while the storm walks (%s)" % g.audio.great.sounding())
	g.load_scenario("sandbox")
	await process_frame
	look.call()
	t.check(g.audio.music.state != "great" and g.audio.great.sounding().is_empty(), "left, nothing of it sounds")
	g.free()
