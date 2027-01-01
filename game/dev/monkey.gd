class_name Monkey
extends Node
## Uses the whole app the way a careless, impatient, unlucky player would, and watches that nothing breaks: fingers on every
## control and on every visible button, keys, a pad, calls and app switches at any moment, a phone turned over, settings and
## quality changed, progress reset, the test lab with everything in it. Everything comes from one seed, so a run that fails
## can be repeated.
##   the long one: tools/scripts/godot.sh --headless --fixed-fps 60 -s res://dev/run_monkey.gd -- --seed=1 --minutes=30
##   the short one: game/tests/game/run_game_tests.gd (part of tools/scripts/test_all.sh)
## Pure chance hardly ever finishes a duel, so every BOUT_EVERY it goes for one through the menu and mostly keeps at it
## until the result card has been answered (_bout); a run that did not get past a knockout, a second round, a result, a
## rematch and the way on is itself a failure (MUST_SEE).
## It checks after every frame what must hold in any state (_look) and, back in the same quiet state once a minute,
## that nothing has piled up (_settle_and_count).

const SETTLE_EVERY := 3600         # frames
const SETTLE := 240                # frames of rest before counting
const GRACE := 45                  # frames a state may look wrong while it is on its way to being right
const MAX_TROUBLES := 12

## How much more there may be of something in the second half of a run than in the first.
const ROOM := {"nodes": 6, "kept_nodes": 120, "objects": 500, "resources": 20, "memory_kb": 16384}

const BOUT_EVERY := 1800           # frames from the end of one duel that was played through to the start of the next
const BOUT_LIMIT := 7200           # one that takes longer than this is let go
const STRAY := 0.03                # during it: the chance for each thing done to be any of the usual ones, calls and menus included
## What every ten minutes must contain at least: seconds in a state (`visits`), and how often something came to pass
## (`moments`). A run under four minutes must have seen a little of each.
const MUST_SEE := {"duel intro": 8.0, "duel fight": 40.0, "duel ko": 8.0, "duel intro, later round": 3.0, "duel fight, later round": 12.0,
	"duel result": 8.0, "lesson": 5.0, "title live": 5.0, "answers": 5.0}
const MUST_HAPPEN := {"knockout": 6, "a later round begins": 3, "duel decided": 3, "rematch": 1, "on from a duel": 1, "on to the next fight of a Gauntlet": 1}
const SHORT_SEE := {"duel fight": 3.0, "duel ko": 1.0, "duel fight, later round": 1.0, "duel result": 1.0}
const SHORT_HAPPEN := {"knockout": 2, "a later round begins": 1, "duel decided": 1}

const FREE := ["spar", "molten_exchange", "boulder", "lava_paths", "contest", "water_ice", "answers@stone", "answers@wave", "answers@lash", "answers"]

var g: Game
var host: SceneTree
var rng := RandomNumberGenerator.new()
var troubles: PackedStringArray = []
var frames := 0
var diary: PackedStringArray = []       # what was done last
var counts: Array[Dictionary] = []
var census: Array[Dictionary] = []      # kind of node -> how many, at the same moments
var visits := {}                        # what the run came past: state -> frames
var moments := {}                       # what came to pass, how often
var with_lab := true
var in_land := false                    # most of the time in the open land, where the Warden is awake
var verbose := false

var _ears := Ears.new()
var _wrong := {}                        # what looks wrong -> for how many frames
var _fingers := {}                      # index -> {pos, until, drift}
var _keys := {}                         # physical key -> frame of release
var _pads := {}
var _away := 0                          # frame at which the app comes back to the front
var _lab_until := 0
var _quiet_since := 0:                  # frame of the last touch or key ...
	set(v):
		_quiet_since = v
		_quiet_tick = Engine.get_physics_frames()
var _quiet_tick := 0                    # ... and the physics tick
var _next := 0
var _settling := 0
var _settle_at := SETTLE_EVERY
var _bout := false                      # on the way to a duel, or in one, that is to be played to its end
var _bout_at := 0                       # frame at which the next one is due
var _bout_from := 0
var _bouts := 0                         # every third is a run of the Gauntlet
var _pupil_until := 0                   # till then it stays with the lesson it began after a duel
var _phase := ""                        # of the duel, a frame ago
var _fight := 0                         # of the Gauntlet
var _answered := ""                     # "rematch" or "on": pressed on a result card, the court has not changed yet
var _answered_in := ""
var _told := {}
var _mem_peak := 0


## Collects every error the engine or a script reports.
class Ears extends Logger:
	var heard: PackedStringArray = []
	var _lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_WARNING:
			return
		var where := ""
		for tr in traces:
			if not tr.is_empty():
				where = "\n        " + tr.format(8).replace("\n", "\n        ")
		_lock.lock()
		if heard.size() < 40:
			heard.append("%s %s (%s:%d %s)%s" % [code, rationale, file, line, function, where])
		_lock.unlock()

	func take() -> PackedStringArray:
		_lock.lock()
		var out := heard
		heard = []
		_lock.unlock()
		return out


func _init(seed_no: int = 1) -> void:
	name = "Monkey"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 10000             # looks after everybody has done their frame
	rng.seed = seed_no


## Plays `minutes` of 60 Hz frames on a fresh app. Returns what went wrong (empty = nothing).
func play(tree: SceneTree, minutes: float) -> PackedStringArray:
	host = tree
	seed(int(rng.seed))
	OS.add_logger(_ears)
	Haptics.hardware_enabled = false
	TitleScreen.forced = true
	UiScale.insets_override = Vector4(59, 0, 34, 21)
	tree.root.size = Vector2i(1280, 720)      # without a display the window starts out tiny
	g = (load("res://main.tscn") as PackedScene).instantiate()
	tree.root.add_child(g)
	tree.root.add_child(self)
	g.hub.force_touch_ui = true
	g.hub._touch_wanted = true
	g.hud.match_hud.again_pressed.connect(_on_answer.bind("rematch"))
	g.hud.match_hud.next_pressed.connect(_on_answer.bind("on"))
	if minutes > 4.0:
		await _tour()
	var until := int(minutes * 3600.0)
	while frames < until and troubles.size() < MAX_TROUBLES:
		await tree.process_frame
		frames += 1
		_step()
		_look()
	while _settling > 0:
		await tree.process_frame
	if counts.is_empty() or frames - int(counts[-1].at) > SETTLE:
		await _settle_and_count()
	_judge_counts()
	if troubles.size() < MAX_TROUBLES:
		for what in _missed(minutes):
			_trouble("this run proves little: " + what)
	_let_go()
	_come_back()
	tree.paused = false
	g.queue_free()
	await tree.process_frame
	await tree.process_frame
	for e in _ears.take():
		_trouble("while closing: " + e)
	if Engine.time_scale != 1.0:
		_trouble("time scale %.2f left behind" % Engine.time_scale)
	OS.remove_logger(_ears)
	OS.low_processor_usage_mode = false
	Engine.time_scale = 1.0
	TitleScreen.forced = false
	UiScale.insets_override = Vector4(-1, -1, -1, -1)
	return troubles


## One look at everything, so that what is loaded once and kept (courts, outfits, sounds, menu pages) is not taken for growth.
func _tour() -> void:
	for i in 30:
		await host.process_frame
	g.leave_title("spar")
	for i in 40:
		await host.process_frame
	for c: Dictionary in TrainingPath.CHAPTERS:
		for id: String in c.items:
			g.load_scenario(id)
			for i in 5:
				await host.process_frame
	for id: String in QuietHour.IDS:
		g.load_scenario(id)
		for i in 5:
			await host.process_frame
	g.load_scenario(OpenLand.ID)
	for i in 5:
		await host.process_frame
	for page in SettingsPanel.Page.size():
		g.open_menu(page)
		await host.process_frame
		await host.process_frame
		g._resume_and_close()
	g._quit_to_title()


## The same trouble is told once.
func _trouble(what: String) -> void:
	var kind := what.get_slice("\n", 0).left(90)
	if _told.has(kind):
		return
	_told[kind] = true
	troubles.append("[%s] %s\n      state: %s\n      before: %s" % [_clock(), what, _state(), "; ".join(diary.slice(maxi(0, diary.size() - 10)))])
	if verbose:
		print(troubles[-1])


func _clock() -> String:
	return "frame %d, %d:%04.1f" % [frames, frames / 3600, fmod(frames / 60.0, 60.0)]


func _did(what: String) -> void:
	diary.append("%d %s" % [frames, what])
	if diary.size() > 60:
		diary = diary.slice(30)


func _state() -> String:
	if not is_instance_valid(g) or g.world == null:
		return "no game"
	var a := g.activity
	var parts := PackedStringArray([g.scenario_id])
	if g.title:
		parts.append("title" + (" leaving" if g.title.is_leaving() else ""))
	if a.attract:
		parts.append("attract")
	if a.duel != null:
		parts.append("duel %s r%d %.2f" % [a.duel.phase, a.duel.round_no, a.duel.t])
	if a.lesson != null:
		parts.append("lesson done" if a.lesson.done() else "lesson")
	if a.trial_wait > 0.0:
		parts.append("trial terms")
	if a.trial_rank > 0:
		parts.append("trial result")
	if g.hub.settings_panel.is_open():
		parts.append("menu %d" % g.hub.settings_panel._page)
	if a._then.is_valid():
		parts.append("changing")
	if host.paused:
		parts.append("paused")
	if g.dev and g.dev.panel.is_open():
		parts.append("lab")
	return ", ".join(parts)


# ------------------------------------------------------------------ doing

func _step() -> void:
	_move_fingers()
	if _away > 0:
		if frames >= _away:
			_come_back()
		return
	if _settling > 0:
		return
	if frames >= _settle_at and not _bout:
		_settle_at = frames + SETTLE_EVERY
		_settle_and_count()
		return
	if frames < _next:
		return
	_next = frames + int(rng.randf_range(2.0, 34.0))
	if _bout_goes_on():
		return
	var menu := g.hub.settings_panel.is_open()
	var roll := rng.randf()
	if menu or (g.title and not g.title.is_leaving()):
		if roll < 0.70:
			_press_a_button()
		elif roll < 0.80:
			_move_a_slider()
		elif roll < 0.86:
			_key(KEY_ESCAPE, 2)
		elif roll < 0.92:
			_drag()
		elif roll < 0.96:
			_unlucky()
		else:
			_key([KEY_TAB, KEY_ENTER, KEY_DOWN, KEY_UP, KEY_SPACE][rng.randi() % 5], 3)
		return
	if g.activity.quiet_view() and roll < 0.12:
		_press_a_button()
	elif roll < 0.62:
		_use_a_control()
	elif roll < 0.72:
		_drag()
	elif roll < 0.80:
		_use_keys()
	elif roll < 0.84:
		_tap(g.hub.touch.get_layout().centers[TouchLayout.Id.PAUSE] if rng.randf() < 0.25 else _anywhere())
	elif roll < 0.89:
		_hurry()
	elif roll < 0.915:
		_unlucky()
	elif roll < 0.93:
		_fidget()
	elif roll < 0.955 and with_lab:
		_play_in_the_lab()
	elif roll < 0.96:
		_pad()


# ------------------------------------------------------------------ a duel from the menu to the way on

## One step towards the end of a duel. False: this time something else may happen.
func _bout_goes_on() -> bool:
	if not _bout:
		if frames < _pupil_until and (g.activity.lesson != null or g.activity.answers != null or g.activity.land != null) and g.hub.controls_shown():
			if rng.randf() < 0.8:
				_use_a_control()
			else:
				_use_keys()
			return true
		if frames < _bout_at:
			return false
		_did("wants a duel")
		_bout = true
		_bouts += 1
		_bout_from = frames
		_leave_the_lab()
		g.dev.set_quality_mode(2)
	if frames - _bout_from > BOUT_LIMIT * (2 if g.activity.gauntlet != null else 1):
		_did("gives the duel up")
		_end_bout()
		return false
	if rng.randf() < STRAY:
		return false
	var sp := g.hub.settings_panel
	var d := g.activity.duel if not g.activity.attract else null
	if g.title and not g.title.is_leaving() and not sp.is_open():
		_press("Practice")
	elif sp.is_open() and d != null and d.phase != "result" and not sp.opened_from_title():
		_press("Resume")
	elif sp.is_open():
		_pick_a_duel()
	elif d == null:
		if g.title == null:
			_tap(g.hub.touch.get_layout().centers[TouchLayout.Id.PAUSE])
			if not g.hub.controls_shown():
				_key(KEY_ESCAPE, 2)
	elif d.phase == "fight":
		var roll := rng.randf()
		if roll < 0.12 + d.t * 0.01:
			_hurry()
		elif roll < 0.8:
			_use_a_control()
		else:
			_use_keys()
	elif d.phase == "result":
		var run := g.activity.gauntlet
		if run != null and not run.offer.is_empty():
			_press(run.offer[rng.randi() % run.offer.size()])      # a boon, and on to the next fight
		else:
			_press("Next" if rng.randf() < 0.7 and run == null else "Again")       # there is no Next after a lost duel
	elif rng.randf() < 0.3:
		_tap(_anywhere())
	return true


func _end_bout() -> void:
	_bout = false
	_bout_at = frames + BOUT_EVERY
	var then := rng.randf() if not in_land else 0.55
	if then < 0.35:
		_did("to the title, and watches")
		g._quit_to_title()
		_next = frames + 300
	elif then < 0.5:
		var id: String = QuietHour.IDS[rng.randi() % QuietHour.IDS.size()] + ["", "@storm"][rng.randi() % 2]
		_did("walks about in " + id)
		g._on_practice_selected(id)
		_pupil_until = frames + 900
	elif then < 0.62:
		var id := OpenLand.start_id(ArenaView.themes_for("wild")[rng.randi() % 3])
		_did("walks the open land, " + id)
		g._on_practice_selected(id)
		_pupil_until = frames + 900
		if in_land:
			_pupil_until = frames + 5400
			_bout_at = _pupil_until
			if g.mind != null:
				g.mind.wake()
	elif then < 0.8:
		var ids := TrainingPath.LESSONS.map(func(l: Dictionary) -> String: return l.id)
		var id: String = ids[rng.randi() % ids.size()]
		_did("takes the lesson " + id)
		g._on_practice_selected(id)
		_pupil_until = frames + 480
	else:
		var rooms: Array = Answers.ATTACKS.keys()
		var id: String = "answers@" + String(rooms[rng.randi() % rooms.size()])
		_did("enters the room " + id)
		g._on_practice_selected(id)
		_pupil_until = frames + 600


## A button by what it says or by its name; elsewhere on the screen if it is not there yet.
func _press(what: String) -> void:
	for b in _buttons():
		if b.name == what or String(b.get("text")).to_lower() == what.to_lower():
			_did("button '%s'" % what)
			_tap(b.get_global_rect().get_center())
			return


func _pick_a_duel() -> void:
	var sp := g.hub.settings_panel
	if _bouts % 3 == 2:
		var id := [Gauntlet.ID, Gauntlet.day_id(Gauntlet.today()), "%s@0-1-s%d" % [Gauntlet.ID, rng.randi_range(1, Gauntlet.SEEDS - 1)]][rng.randi() % 3] as String
		_did("runs the Gauntlet: " + id)
		g._on_practice_selected(id)
		return
	if sp._page != SettingsPanel.Page.PRACTICE:
		_press("Practice")
		return
	var open := _buttons().filter(func(b: BaseButton) -> bool: return b.name.begins_with("duel_"))
	if open.is_empty():
		_did("every duel open")
		g.set_lab_mode(true)
	else:
		_press((open[rng.randi() % open.size()] as BaseButton).name)


func _on_answer(what: String) -> void:
	if g.activity._leaving and g.activity.duel != null:
		_answered = what
		_answered_in = g.scenario_id


func _came_to_pass(what: String) -> void:
	moments[what] = int(moments.get(what, 0)) + 1


func _watch_the_duel() -> void:
	var d := g.activity.duel if not g.activity.attract else null
	var now := d.phase if d != null else ""
	var fight := g.activity.gauntlet.fight if g.activity.gauntlet != null and d != null else 0
	if fight > _fight:
		_came_to_pass("on to the next fight of a Gauntlet")
	_fight = fight
	if now != _phase:
		if now == "ko" and d.round_reason == "ko":
			_came_to_pass("knockout")
		elif now == "fight" and d.round_no > 1:
			_came_to_pass("a later round begins")
		elif now == "result":
			_came_to_pass("duel decided")
			_came_to_pass("duel won" if d.won() else "duel lost")
		_phase = now
	if _answered != "" and not g.activity._leaving:
		if _answered == "rematch" and g.scenario_id == _answered_in and now == "intro" and d.round_no == 1:
			_came_to_pass("rematch")
		elif _answered == "on" and now != "result":
			_came_to_pass("on from a duel")
		_answered = ""
		if _bout:
			_end_bout()


## What a run of this length should have come past and did not.
func _missed(minutes: float) -> PackedStringArray:
	var out := PackedStringArray()
	var short := minutes < 4.0
	if minutes < 1.5 or in_land:
		return out
	var see: Dictionary = SHORT_SEE if short else MUST_SEE
	var happen: Dictionary = SHORT_HAPPEN if short else MUST_HAPPEN
	var share := 1.0 if short else minutes / 10.0
	for k: String in see:
		if visits.get(k, 0) / 60.0 < see[k] * share:
			out.append("%.1f s of '%s', %.1f wanted" % [visits.get(k, 0) / 60.0, k, see[k] * share])
	for k: String in happen:
		if moments.get(k, 0) < floorf(happen[k] * share):
			out.append("'%s' %d times, %d wanted" % [k, moments.get(k, 0), floorf(happen[k] * share)])
	return out


func _anywhere() -> Vector2:
	var s := host.root.get_visible_rect().size
	return Vector2(rng.randf() * s.x, rng.randf() * s.y)


## A finger in viewport units; `hold` in frames.
func _finger(at: Vector2, hold: int, drift: Vector2 = Vector2.ZERO) -> void:
	var i := 0
	while _fingers.has(i):
		i += 1
	if i > 4:
		return
	_fingers[i] = {"pos": at, "until": frames + hold, "drift": drift}
	_send_touch(i, at, true)
	_quiet_since = frames


func _tap(at: Vector2) -> void:
	_finger(at, 1 + rng.randi() % 5)


func _send_touch(i: int, at: Vector2, down: bool, canceled: bool = false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.pressed = down
	e.canceled = canceled
	e.position = host.root.get_final_transform() * at
	Input.parse_input_event(e)


func _move_fingers() -> void:
	for i: int in _fingers.keys():
		var f: Dictionary = _fingers[i]
		if frames >= int(f.until):
			_send_touch(i, f.pos, false, rng.randf() < 0.05)
			_fingers.erase(i)
			_quiet_since = frames
		elif f.drift != Vector2.ZERO:
			var e := InputEventScreenDrag.new()
			e.index = i
			var xf := host.root.get_final_transform()
			f.pos += f.drift
			e.position = xf * (f.pos as Vector2)
			e.relative = xf.basis_xform(f.drift)
			Input.parse_input_event(e)
			_quiet_since = frames
	for k: int in _keys.keys():
		if frames >= int(_keys[k]):
			_send_key(k, false)
			_keys.erase(k)
			_quiet_since = frames
	for b: int in _pads.keys():
		if frames >= int(_pads[b]):
			_send_pad(b, false)
			_pads.erase(b)
			_quiet_since = frames


func _key(k: Key, hold: int) -> void:
	if not _keys.has(k):
		_did("key %s" % OS.get_keycode_string(k))
		_send_key(k, true)
	_keys[k] = frames + hold
	_quiet_since = frames


func _send_key(k: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k as Key
	e.keycode = k as Key
	e.pressed = down
	Input.parse_input_event(e)


func _send_pad(b: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b as JoyButton
	e.pressed = down
	e.pressure = 1.0 if down else 0.0
	Input.parse_input_event(e)


func _pad() -> void:
	var b := rng.randi() % 12
	if not _pads.has(b):
		_did("pad %d" % b)
		_send_pad(b, true)
		_pads[b] = frames + 1 + rng.randi() % 30
		_quiet_since = frames


func _use_a_control() -> void:
	var l := g.hub.touch.get_layout()
	if rng.randf() < 0.35:
		var at := l.stick_ghost + Vector2.from_angle(rng.randf() * TAU) * 20.0
		_did("stick")
		_finger(at, 10 + rng.randi() % 100, Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.5, 6.0))
		return
	var id := rng.randi() % TouchLayout.Id.PAUSE
	if g.world.wild != null and rng.randf() < 0.18:
		id = TouchLayout.Id.GREAT         # gathered for a while and let go
	_did("control %d" % id)
	_finger(l.centers[id], 1 + rng.randi() % (8 if rng.randf() < 0.6 else 90), Vector2.from_angle(rng.randf() * TAU) * (rng.randf_range(0.0, 5.0) if rng.randf() < 0.4 else 0.0))


func _use_keys() -> void:
	var keys := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_J, KEY_K, KEY_L, KEY_SPACE, KEY_SHIFT, KEY_1, KEY_2, KEY_3, KEY_4, KEY_Q, KEY_E, KEY_TAB, KEY_F, KEY_H, KEY_R, KEY_R]
	_key(keys[rng.randi() % keys.size()], 1 + rng.randi() % 50)
	if rng.randf() < 0.1:
		_key(KEY_ESCAPE, 2)


func _drag() -> void:
	_did("drag")
	_finger(_anywhere(), 4 + rng.randi() % 30, Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 24.0))


func _buttons() -> Array[BaseButton]:
	var out: Array[BaseButton] = []
	var screen := host.root.get_visible_rect()
	for n in host.root.find_children("*", "BaseButton", true, false):
		var b := n as BaseButton
		if b.is_visible_in_tree() and not b.disabled and screen.has_point(b.get_global_rect().get_center()) and (with_lab or not g.dev.panel.is_ancestor_of(b)):
			out.append(b)
	return out


func _press_a_button() -> void:
	var all := _buttons()
	if all.is_empty():
		_tap(_anywhere())
		return
	var b := all[rng.randi() % all.size()]
	_did("button %s '%s'" % [b.name, b.get("text")])
	_tap(b.get_global_rect().get_center())


func _move_a_slider() -> void:
	var all: Array[Node] = host.root.find_children("*", "HSlider", true, false).filter(func(n: Node) -> bool: return (n as Control).is_visible_in_tree())
	if all.is_empty():
		_drag()
		return
	var s := all[rng.randi() % all.size()] as HSlider
	_did("slider")
	_finger(s.get_global_rect().get_center(), 12, Vector2(rng.randf_range(-12.0, 12.0), 0.0))


## Fights are short here, or the run would never see a result.
func _hurry() -> void:
	var a := g.opponent if g.opponent != null and rng.randf() < 0.65 else g.player
	if a.health > 2.0 and a.health > 0.0:
		_did("%s nearly down" % a.name)
		a.health = 1.0
	if rng.randf() < 0.3:
		_did("somebody plays")
		g.activity.demo_skill = 0.8 if g.activity.demo_skill < 0.0 else -1.0
	var ch: Dictionary = g.scen_def.get("challenge", {})
	if not ch.is_empty() and rng.randf() < 0.3:
		_did("trial all but done")
		g._challenge_n = int(ch.count) - 1
		g._challenges([{"type": "perfect_deflect", "actor": g.player.id, "verb": "redirect"}, {"type": "lightning_redirect", "actor": g.player.id}] as Array[Dictionary])
	if g.activity.lesson != null and not g.activity.lesson.done() and rng.randf() < 0.5:
		_did("lesson step done")
		var l := g.activity.lesson
		l.steps = l.steps.duplicate()
		var easy: Dictionary = l.steps[l.step].duplicate()
		easy["travel"] = 0.0
		l.steps[l.step] = easy


## A call, another app, a phone turned over, a window resized.
func _unlucky() -> void:
	var roll := rng.randf()
	if roll < 0.7:
		_did("away")
		_away = frames + 1 + rng.randi() % 60
		host.root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		if roll < 0.45:
			host.root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
		# Fingers and keys that come up while the app is away are never reported.
		if rng.randf() < 0.5:
			_forget()
	elif roll < 0.9:
		_did("turned over")
		var i := UiScale.insets_override
		UiScale.insets_override = Vector4(i.z, i.y, i.x, i.w)
	else:
		_did("resized")
		host.root.size = [Vector2i(1280, 720), Vector2i(1334, 750), Vector2i(1366, 1024), Vector2i(1560, 720)][rng.randi() % 4]


func _forget() -> void:
	for i: int in _fingers.keys():
		_send_touch(i, _fingers[i].pos, false, true)
	_fingers.clear()
	for k: int in _keys.keys():
		_send_key(k, false)
	_keys.clear()
	for b: int in _pads.keys():
		_send_pad(b, false)
	_pads.clear()
	_quiet_since = frames


func _come_back() -> void:
	if _away > 0:
		_away = 0
		host.root.propagate_notification(NOTIFICATION_APPLICATION_RESUMED)
		host.root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)


## Settings and shortcuts that would take the monkey long to find.
func _fidget() -> void:
	var s := g.settings
	match rng.randi() % 9:
		0:
			s.left_handed = not s.left_handed
			s.changed.emit()
			_did("left handed %s" % s.left_handed)
		1:
			s.reduced_motion = not s.reduced_motion
			s.changed.emit()
			_did("reduced motion %s" % s.reduced_motion)
		2:
			var q := rng.randi() % 4 - 1
			g.dev.set_quality_mode(q)
			_did("quality %d" % q)
		3:
			_did("reset progress")
			g.open_menu()
			g.hub.settings_panel.reset_progress_requested.emit()
		4:
			_did("to the title")
			g._quit_to_title()
		5:
			s.slowmo_assist = not s.slowmo_assist
			_did("slow-motion assist %s" % s.slowmo_assist)
		6:
			_did("pause twice")
			g.open_menu()
			g.open_menu()
		7:
			var chapter: Array = TrainingPath.CHAPTERS[rng.randi() % TrainingPath.CHAPTERS.size()].items
			var id: String = chapter[rng.randi() % chapter.size()] if rng.randf() < 0.75 else FREE[rng.randi() % FREE.size()]
			_did("play " + id)
			g._on_practice_selected(id)
		8:
			s.show_debug = not s.show_debug
			s.changed.emit()


func _play_in_the_lab() -> void:
	var d := g.dev
	match rng.randi() % 13:
		0:
			_did("lab panel")
			d.toggle_panel()
		1:
			_did("lab freeze")
			d.set_frozen(not d.frozen)
		2:
			_did("lab step")
			d.step(1 + rng.randi() % 4)
		3:
			_did("lab slow")
			d.set_time_scale([0.1, 0.25, 0.5, 1.0][rng.randi() % 4])
		4:
			_did("lab free camera")
			d.set_free_camera(not d.free_camera)
		5:
			_did("lab orbit")
			d.set_orbit(not d.orbit)
		6:
			_did("lab hide controls")
			d.set_hide_controls(not d.hide_controls)
		7:
			_did("lab spawn")
			d.spawn(["stone20", "stone45", "stone200", "lava", "puddle", "ice"][rng.randi() % 6])
		8:
			_did("lab clear")
			d.clear_bodies()
		9:
			_did("lab rival")
			d.set_ai(not d.ai_on)
		10:
			_did("lab drill")
			d.set_drill(DevTools.DRILLS[rng.randi() % DevTools.DRILLS.size()])
		11:
			_did("lab all techniques")
			d.set_all_techniques(not d.all_techniques)
		12:
			_did("lab debug draw")
			d.set_debug_draw(not d.debug_draw)
	_lab_until = frames + 600


func _leave_the_lab() -> void:
	var d := g.dev
	d.set_frozen(false)
	d.set_time_scale(1.0)
	d.set_free_camera(false)
	d.set_orbit(false)
	d.set_hide_controls(false)
	d.set_all_techniques(false)
	d.set_debug_draw(false)
	d.set_ai(true)
	d.reset_ai_settings()
	if d.panel.is_open():
		d.close_panel()


func _let_go() -> void:
	for i: int in _fingers.keys():
		_send_touch(i, _fingers[i].pos, false)
	_fingers.clear()
	for k: int in _keys.keys():
		_send_key(k, false)
	_keys.clear()
	for b: int in _pads.keys():
		_send_pad(b, false)
	_pads.clear()


# ------------------------------------------------------------------ looking

## True for longer than its grace: something is stuck.
func _stuck(what: String, bad: bool, grace: int = GRACE) -> void:
	if not bad:
		_wrong.erase(what)
		return
	_wrong[what] = int(_wrong.get(what, 0)) + 1
	if _wrong[what] == grace:
		_trouble("%s, for %d frames" % [what, grace])


func _look() -> void:
	for e in _ears.take():
		_trouble(e)
	if g.world == null:
		return
	if verbose:
		var mem := int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
		if mem > _mem_peak + 7:
			print("  memory %d -> %d MB [%s] %s; %s" % [_mem_peak, mem, _clock(), _state(), "; ".join(diary.slice(-3))])
		_mem_peak = maxi(_mem_peak, mem)
	_watch_the_duel()
	var s := _state_word()
	visits[s] = int(visits.get(s, 0)) + 1
	var sp := g.hub.settings_panel
	var title_up := g.title != null and not g.title.is_leaving()
	var menu := sp.is_open() and not sp.opened_from_title()
	_stuck("the tree is paused without a menu", host.paused and not menu, 3)
	_stuck("the menu is open over a running fight", menu and not host.paused, 3)
	_stuck("the game is held without a menu or a title", g._paused and not menu and not title_up and _away == 0, 3)
	_stuck("a menu over the title's demonstration", menu and g.activity.attract, 3)
	var playing := not menu and not title_up and not g.activity.attract
	_stuck("no HUD in play", playing and not g.hud.visible and not g.dev.free_camera, 3)
	_stuck("the HUD over a menu or a title", not playing and g.hud.visible, 3)
	var acting := playing and not g.activity.quiet_view() and not g.dev.frozen
	_stuck("no controls in play", acting and not g.hub.controls_shown() and not g.dev.free_camera and not g.dev.hide_controls)
	_stuck("no touch controls in play", acting and g.hub.touch_in_use() and g.hub.controls_shown() and not g.hub.touch.visible, 3)
	_stuck("the controls stay faint", acting and g.hub.touch.modulate.a < 0.99 and not (g.activity.lesson != null and g.activity.lesson.done()))
	_stuck("the picture stays covered", g.activity._fade_a > 0.0 and not host.paused, 90)
	_stuck("a change of scene hangs", g.activity._leaving and not host.paused, 90)
	_stuck("slow motion without a reason", Engine.time_scale < FightSpeed.chosen() - 0.001 and g.dev.time_scale > 0.999 and not g.dev.frozen and not host.paused,
		150 if g.cam.film == null else 400)         # in the open land two great blows can follow each other
	_stuck("the menu runs in slow motion", Engine.time_scale < 0.999 and host.paused, 3)
	_stuck("play input is switched off", playing and g.hub.process_mode == Node.PROCESS_MODE_DISABLED, 3)
	_stuck("fighters hold their pose", acting and not g.activity.hit_stop.held and g.fighters[g.player.id].process_mode == Node.PROCESS_MODE_DISABLED, 20)
	_stuck("fighters move while the lab is frozen", g.dev.frozen and not menu and g.fighters[g.player.id].process_mode != Node.PROCESS_MODE_DISABLED, 20)
	# Nothing is held once every finger and key is up.
	if _fingers.is_empty() and _keys.is_empty() and _pads.is_empty() and frames - _quiet_since > 4 and playing:
		var f := g.hub._frame
		# Behind a closing curtain nobody asks for input: what was read before the quiet says nothing.
		_stuck("held without a finger: %s" % _held(f), _held(f) != "" and g.hub.polled_at > _quiet_tick, 3)
	_places()
	_sounds()


func _state_word() -> String:
	var a := g.activity
	if g.hub.settings_panel.is_open():
		return "menu page %d%s" % [g.hub.settings_panel._page, " from the title" if g.hub.settings_panel.opened_from_title() else ""]
	if g.title:
		return "title leaving" if g.title.is_leaving() else ("title live" if a.attract else "title still")
	if a.duel != null:
		return "duel " + a.duel.phase + (", later round" if a.duel.round_no > 1 and a.duel.phase in ["intro", "fight"] else "")
	if a.answers != null:
		return "answers"
	if a.lesson != null:
		return "lesson done" if a.lesson.done() else "lesson"
	if g.trial_info().active:
		return "trial result" if a.trial_rank > 0 else ("trial terms" if a.trial_wait > 0.0 else "trial")
	return "free"


func _held(f: InputFrame) -> String:
	var out := PackedStringArray()
	for k: String in ["attack_held", "guard_held", "tech_held", "tech_aim_active", "evade_held", "great_held"]:
		# With the assists a tap holds these until the next one.
		if f.get(k) and not (g.settings.guard_tap if k == "guard_held" else g.settings.tech_tap and k.begins_with("tech")):
			out.append(k)
	if f.move.length() > 0.01:
		out.append("move")
	return ", ".join(out)


func _places() -> void:
	var half := g.world.arena.half_size + 0.6
	for a in g.world.actors:
		_must_be_near(a.pos, half, a.name)
		if not (is_finite(a.health) and is_finite(a.balance) and is_finite(a.focus) and a.vel.is_finite() and is_finite(a.facing)):
			_trouble("%s has a number that is none" % a.name)
		var v: Node3D = g.fighters.get(a.id)
		if v == null or not is_instance_valid(v):
			_trouble("%s is not on the stage" % a.name)
		elif not v.global_transform.is_finite() or absf(v.global_transform.basis.determinant()) < 1e-6:
			_trouble("%s's view has a broken transform" % a.name)
	for b in g.world.bodies:
		if b.alive:
			_must_be_near(b.pos, half, "body %s" % b.describe())
	var c := g.cam.cam.global_transform
	var land := g.world.arena.open
	if not c.is_finite() or c.origin.distance_to(g.player.pos if land else Vector3.ZERO) > (150.0 if land else 80.0):
		_trouble("the camera is at %s" % c.origin)
	_stuck("the lens is under the ground", land and g.world.arena.base_floor(c.origin.x, c.origin.z) > c.origin.y + 0.05, 3)


func _must_be_near(p: Vector3, half: float, who: String) -> void:
	if not p.is_finite() or absf(p.x) > half or absf(p.z) > half or p.y < -3.0 or p.y > 40.0:
		_trouble("%s is out of the court, at %s" % [who, p])


## Every loop belongs to something that is still there.
func _sounds() -> void:
	if host.paused:
		return
	for l in g.audio.pool.loops:
		if l.key == null or not l.on:
			continue
		var id := -1
		if l.key is int:
			id = l.key
		elif String(l.key).begins_with("b"):
			id = String(l.key).substr(1).to_int()
		if id < 0:
			continue
		var b := g.world.get_body(id)
		_stuck("a loop goes on for a body that is gone: %s %s" % [l.key, l.name], b == null or not b.alive, 20)


# ------------------------------------------------------------------ counting

## Back to the same quiet court, everything released, a few seconds of rest, then the books.
func _settle_and_count() -> void:
	_settling += 1
	_let_go()
	_come_back()
	_leave_the_lab()
	g.activity.demo_skill = -1.0
	g.dev.set_quality_mode(2)
	g.settings.reduced_motion = false
	g.settings.left_handed = false
	g.settings.show_debug = false
	g.settings.control_scale = 1.0
	g.settings.changed.emit()
	host.root.size = Vector2i(1280, 720)
	UiScale.insets_override = Vector4(59, 0, 34, 21)
	for i in 60:                          # the title may still be handing over
		await host.process_frame
	if g.title and not g.title.is_leaving():
		g.hub.settings_panel.close_panel()
		g.leave_title("spar")
	for i in 90:
		await host.process_frame
	if g.hub.settings_panel.is_open():
		g._resume_and_close()
	g.settings.court = "lab"           # always in the same court: each has its own number of nodes
	g.settings.light = "dusk"
	g.load_scenario("spar")
	g.dev.set_ai(false)
	for i in SETTLE:
		await host.process_frame
	var orphans := Node.get_orphan_node_ids().size()
	# Pools fill up to their caps and the menu's lists follow the progress: counted, but apart from the rest.
	var all := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var kept := _count(g.body_views.pool) + _count(g.hub.settings_panel)
	var now := {"at": frames, "nodes": all - kept, "kept_nodes": kept, "objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), "orphans": orphans,
		"memory_kb": int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1024.0), "loops": g.audio.pool.loops.filter(func(l: VoicePool.Loop) -> bool: return l.key != null).size()}
	counts.append(now)
	census.append(_census(host.root, {}))
	if verbose:
		print("  ", now)
	if orphans > 0:
		for id in Node.get_orphan_node_ids().slice(0, 5):
			_trouble("orphan node %s" % instance_from_id(id))
	if now.loops > 0:
		_trouble("%d loops still play on a quiet court: %s" % [now.loops, g.audio.pool.loops.map(func(l: VoicePool.Loop) -> Variant: return l.key)])
	g.dev.set_ai(true)
	_settling -= 1


static func _count(n: Node) -> int:
	var sum := 1
	for c in n.get_children(true):
		sum += _count(c)
	return sum


func _census(n: Node, into: Dictionary) -> Dictionary:
	var kind := n.get_class()
	var sc := n.get_script() as Script
	if sc != null:
		kind = sc.resource_path.get_file() if sc.resource_path != "" else "inner script"
	into[kind] = int(into.get(kind, 0)) + 1
	for c in n.get_children(true):
		_census(c, into)
	return into


## Which kinds of node there are more of at the end than half way.
func _what_grew() -> String:
	var a: Dictionary = census[census.size() / 2]
	var b: Dictionary = census[-1]
	var out := PackedStringArray()
	for k: String in b:
		if int(b[k]) > int(a.get(k, 0)):
			out.append("%s %d -> %d" % [k, a.get(k, 0), b[k]])
	return ", ".join(out)


## Nothing may grow from minute to minute. The first readings still fill caches (menu pages, fonts, sounds).
func _judge_counts() -> void:
	if counts.size() < 4:
		return
	var from := counts.size() / 2
	for k: String in ROOM:
		# A page that happens to be open lifts one reading; what leaks lifts all that follow.
		var early := 0
		for i in range(1, from):
			early = maxi(early, counts[i][k])
		var late := mini(counts[-1][k], mini(counts[-2][k], counts[-3][k])) if counts.size() >= 8 else int(counts[-1][k])
		if k == "memory_kb" or k == "resources":
			# One single step is a pool or a cache that grew once (the skins of broken cover, one set a court and light); a leak goes on.
			var step := 0
			for i in range(from, counts.size()):
				step = maxi(step, counts[i][k] - counts[i - 1][k])
			late -= step
		if late > early + ROOM[k]:
			_trouble("%s grow: %s %s" % [k, counts.map(func(q: Dictionary) -> int: return q[k]), _what_grew()])
