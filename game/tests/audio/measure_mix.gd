extends SceneTree
## Measurement tool, not a test (test_all.sh does not run it): records the real engine mix just before and just
## after the master limiter, so levels and gain reduction can be read from numbers.
##   godot.sh --headless -s res://tests/audio/measure_mix.gd -- [--out=DIR]                 single and stacked hits
##   godot.sh --headless -s res://tests/audio/measure_mix.gd -- --fight=60 --autoplay=soak:90  a real fight
##   godot.sh --headless -s res://tests/audio/measure_mix.gd -- --warnings --out=DIR  warnings at 12 m, then the score
##   godot.sh --headless -s res://tests/audio/measure_mix.gd -- --sounds=hit_water,stone_clash   these, 2.3 m and 11 m away
##   ... --warnings --court=kiln     with the score of that court
## Writes DIR/<name>_{pre,post}.f32 (interleaved stereo floats at the mix rate) when --out is given.
## Runs in real time.

var _pre := AudioEffectCapture.new()
var _post := AudioEffectCapture.new()
var _a := PackedVector2Array()
var _b := PackedVector2Array()
var _out := ""
var _sounds := PackedStringArray()
var _court := "lab"


func _initialize() -> void:
	_run()


func _run() -> void:
	var fight := 0.0
	var warnings := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fight="):
			fight = float(a.substr(8))
		elif a == "--warnings":
			warnings = true
		elif a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--court="):
			_court = a.substr(8)
		elif a.begins_with("--sounds="):
			_sounds = a.substr(9).split(",")
	await process_frame
	AudioBuses.ensure()
	for c: AudioEffectCapture in [_pre, _post]:
		c.buffer_length = 2.0
	AudioServer.add_bus_effect(0, _pre, 0)
	AudioServer.add_bus_effect(0, _post)
	print("rate %d" % int(AudioServer.get_mix_rate()))
	if fight > 0.0:
		var g: Node = load("res://main.tscn").instantiate()
		root.add_child(g)
		await _record(fight)
		_report("fight")
		g.free()
	else:
		await _singles(warnings)
	AudioDirector.wait_for_mixer()
	quit()


func _singles(warnings: bool) -> void:
	root.audio_listener_enable_3d = true
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var d := AudioDirector.new()
	root.add_child(d)
	d.listener.make_current()
	await _record(0.3)
	if warnings:
		await _warnings(d)
		d.free()
		return
	var cases := []
	for nm: String in _sounds if _sounds.size() > 0 else PackedStringArray(["hit_heavy", "hit_light", "dash_air", "evade_whoosh", "step_stone_1", "tell_earth", "tell_lightning"]):
		for dist: float in [2.3, 11.0]:
			cases.append(["%s@%.1f" % [nm, dist], [nm], dist])
	if _sounds.is_empty():
		cases.append(["stack_3", ["hit_heavy", "guard_break", "knockdown"], 2.3])
		cases.append(["stack_6", ["hit_heavy", "guard_break", "knockdown", "stone_impact_heavy", "lightning_strike",
			"perfect_deflect"], 2.3])
	for c: Array in cases:
		_a.clear()
		_b.clear()
		_pre.clear_buffer()
		_post.clear_buffer()
		for nm: String in c[1]:
			d.play(nm, Vector3(0, 0, -float(c[2])), 0.0, 0.0)
		await _record(1.4)
		_report(c[0])
		for v in d.pool.voices:
			v.player.stop()
		await _record(0.7)
	d.free()


## Every warning 12 m straight ahead, then the score alone with every layer up (default volumes).
func _warnings(d: AudioDirector) -> void:
	var at := Vector3(0, 0, -12)
	for nm: String in ["tell_earth", "tell_earth_heavy", "tell_heat", "tell_lightning", "tell_launch", "charge_ready",
			"stone_fly_loop", "water_fly_loop", "ice_fly_loop", "fire_charge_loop", "lightning_charge_loop",
			"lava_wave_loop"]:
		_clear()
		var take := nm
		if nm.ends_with("_fly_loop"):
			d.keyed_loop("m", nm, true, at, -1.0)
		elif nm.ends_with("_loop"):
			# a rival's: no sim here to say whose it is, so ask the pool for what the director would
			var boost := AudioDirector.RIVAL_WAVE_DB if nm == "lava_wave_loop" else AudioDirector.RIVAL_CHARGE_DB
			d.pool.loop("m", nm, d.bank.stream(nm), d.bank.priority(nm), true, at, d.bank.volume(nm) + boost,
				1.0, 1, true)
		else:
			d.pool.play(d.bank.stream(take), nm, 2, 100, at, d.bank.volume(take), 1.0, true)
		await _record(1.6)      # the director fades the loop in itself, every frame
		_report("warn_" + nm)
		d.pool.stop_all_loops()
		for v in d.pool.voices:
			v.player.stop()
		await _record(0.6)
	d.music.set_place(_court, "")
	d.ambience(true)
	d.ambient.set_on(false)
	d.music.intensity.value = 1.0
	d.music.intensity.target = 1.0
	await _record(4.0)
	_clear()
	await _record(12.0)
	_report("score_full")


func _clear() -> void:
	_a.clear()
	_b.clear()
	_pre.clear_buffer()
	_post.clear_buffer()


func _record(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame
		_a.append_array(_pre.get_buffer(_pre.get_frames_available()))
		_b.append_array(_post.get_buffer(_post.get_frames_available()))


static func _peak(x: PackedVector2Array, from: int, to: int) -> float:
	var p := 0.0
	for i in range(from, to):
		p = maxf(p, maxf(absf(x[i].x), absf(x[i].y)))
	return p


## The limiter looks ahead, so its output lags its input by a few ms: the lag that lines the two up.
func _lag() -> int:
	var loudest := 0
	for i in _a.size():
		if absf(_a[i].x) > absf(_a[loudest].x):
			loudest = i
	var from := maxi(loudest - 4000, 0)
	var best := 0
	var best_err := INF
	for lag in 512:
		var err := 0.0
		for i in range(from, mini(from + 2000, _b.size() - lag)):
			err += absf(_b[i + lag].x - _a[i].x)
		if err < best_err:
			best_err = err
			best = lag
	return best


## Gain reduction per 50 ms block is the drop in that block's peak across the limiter.
func _report(nm: String) -> void:
	var rate := int(AudioServer.get_mix_rate())
	var block := rate / 20
	var lag := _lag()
	var n := mini(_a.size(), _b.size() - lag)
	var worst := 0.0
	var reduced := 0
	var blocks := 0
	for at in range(0, n - block, block):
		var i := _peak(_a, at, at + block)
		var o := _peak(_b, at + lag, at + lag + block)
		blocks += 1
		if i > 0.01 and o > 0.0:
			var gr := linear_to_db(i) - linear_to_db(o)
			worst = maxf(worst, gr)
			reduced += 1 if gr > 0.5 else 0
	# loudest 100 ms, mean power over both channels, unweighted
	var loud := 0.0
	var w := rate / 10
	for at in range(0, n - w, w / 4):
		var sum := 0.0
		for i in range(at, at + w):
			sum += (_a[i].x * _a[i].x + _a[i].y * _a[i].y) * 0.5
		loud = maxf(loud, sum / w)
	# the first 200 ms after the sound starts: what a short flight or wind-up actually gets
	var onset := 0
	while onset < n and maxf(absf(_a[onset].x), absf(_a[onset].y)) < 0.001:
		onset += 1
	var early := 0.0
	var until := mini(onset + rate / 5, n)
	for i in range(onset, until):
		early += (_a[i].x * _a[i].x + _a[i].y * _a[i].y) * 0.5
	early /= maxi(until - onset, 1)
	print("%-24s in_peak %6.2f dBFS  out_peak %6.2f  max_gr %4.1f dB  blocks_over_0.5dB %d/%d  loud100 %6.1f  first200 %6.1f" % [
		nm, linear_to_db(_peak(_a, 0, n)), linear_to_db(_peak(_b, 0, n)), worst, reduced, blocks,
		10.0 * log(maxf(loud, 1e-12)) / log(10.0), 10.0 * log(maxf(early, 1e-12)) / log(10.0)])
	if _out != "":
		for pair: Array in [["pre", _a], ["post", _b]]:
			var f := FileAccess.open("%s/%s_%s.f32" % [_out, nm.replace("@", "_"), pair[0]], FileAccess.WRITE)
			for v: Vector2 in (pair[1] as PackedVector2Array):
				f.store_float(v.x)
				f.store_float(v.y)
