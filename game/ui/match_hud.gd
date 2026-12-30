class_name MatchHud
extends Control
## What a match, a trial or a lesson says outside the exchange of blows: the rival's name plate during their entrance,
## round calls, a trial's terms before its clock starts, the knockout call, the result card and the short beat when a
## lesson is done. A child of Hud, which hands
## it match_info, trial_info and lesson_info (contract: docs/GAME_DESIGN.md, "For the HUD"); the clock, the round pips and
## the lesson's steps stand with the gauges and are drawn by Hud and LessonCard.
##
## Input: a touch anywhere skips the entrance and a trial's terms, a touch on the plate of a finished lesson goes on at
## once; the result card has real buttons (touch, mouse, keyboard, gamepad).

signal skip_pressed
signal told_out                        # the line of tell() is over, by itself or for a touch
signal next_pressed
signal again_pressed
signal wear_pressed                   # the set of clothes that was opened (Looks.fresh)
signal try_pressed                    # the technique that was won
signal own_pressed                    # after a run of the day: to the player's own run
signal practise_pressed                # after a lost duel: at what beat the player
signal menu_pressed
signal relaxed_pressed                 # "Try on Relaxed", offered after the second loss in a row
signal boon_picked(id: String)

const KO_DELAY_S := 0.15           # match clock, which runs at 0.4 speed then: the blow is seen first
## Text beside the portrait: it leaves before the camera cuts away from the rival.
const PLATE_IN_S := 0.15
const CALL_MM := 9.4
const CALL_SHADE_A := 0.62         # behind the great words
const CALL_W_MM := 50.0
const CALL_FLOOR := 0.285          # share of the safe height: a round call ends above the head of the rival, who waits below
## headline_unit(): growth starts at this height of the screen (interface mm) and ends at this factor.
const TABLET_MM := 100.0
const TABLET_MAX := 1.45
const NAME_MM := 9.0
## A trial's terms: widest and narrowest card, title and goal.
const TERMS_W := Vector2(50.0, 74.0)
const TERMS_TITLE_MM := 5.4
const TERMS_GOAL_MM := 3.3

var match_info := {"active": false}
var trial_info := {"active": false}
var lesson_info := {"active": false}

## Left and right end of the space the touch controls leave free (Hud); zero without them.
var lane := Vector2.ZERO
## The player's fighter on the screen (Hud), and which device the words are for.
var figure := Rect2()
var device := "touch"
var touch: TouchControls = null

var _u := 8.0
var _sr := Rect2()
var _card: ResultCard = null
var _choice: BoonCard = null       # between two fights of the Gauntlet, where the result stands
var _card_key := ""
var _card_text := 9.0              # the largest text the card has room for, and how many frames it has stood there at that
var _card_n := 0
var _losses := 0                   # duels and Gauntlet runs lost in a row
var _result_up := false            # the result on show has been counted
var _reduced := false
var _spoke := false                # something was drawn last frame
var _done_t := 0.0                 # seconds the finished lesson's beat has been up
var _done_y := 0.0                 # top of its plate, settled when it appears
var _call_at := Vector2(0.06, 0.8)     # KO: baseline of the headline (share of the screen) and which way it reads
var _call_right := false
var _told := ""                    # a line told over the court (tell()), and for how long already
var _told_t := 0.0
var _count := 0.0                  # count_down()


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visibility_changed.connect(func() -> void:       # the menu closed again: back onto the result's primary button
		if is_visible_in_tree():
			grab_default_focus.call_deferred())


const TOLD_W_MM := 78.0
const TOLD_MM := 3.3                # Epilogue.caption's own size
const TOLD_TOP := 0.14             # share of the safe height above the line
const TOLD_WORD_S := 0.33          # tell(): how long a line stands ...
const TOLD_FADE_S := 0.35          # ... between coming and going
const TOLD_TAP_S := 0.5            # the tap that began the game does not take it away
const ANSWER_LEAD_S := 0.4         # the player's answer begins this long before the camera leaves the rival ...
const ANSWER_OUT_S := 0.8          # ... and is gone this long into the fight, which it never holds up
const SAY_IN_S := 0.7              # result clock: first line, and the answer SAY_NEXT_S later
const SAY_NEXT_S := 1.3
const WORDS_MM := 3.0
const WORDS_FACE_MM := 8.0
const WORDS_SOFT_MM := 2.4        # their backing ends this far beside and under them: 3 mm on is the winner
const WINNER_X := 0.302           # where CameraRig.play_win has the winner across the screen ...
const WINNER_HALF := 0.13         # ... and half the width of their head once it has come close, in screen heights: words stand beside it ...
const SHOULDER_Y := 0.54          # ... and above this, where the shoulders begin, which reach almost to the edge
const WORDS_LEAST_MM := 12.0      # narrower than this they are left out
const BESIDE_MM := 30.0           # what is said after a duel wants this much beside the winner, in a window higher than wide


## A line of the story over the open court, alone on the screen (GameActivity.tell_opening). A touch takes it away.
func tell(line: String) -> void:
	_told = line
	_told_t = 0.0


func telling() -> bool:
	return _told != ""


## Takes the line away without a word to anybody: it belonged to a court that is gone.
func forget() -> void:
	_told = ""


func hush() -> void:
	if _told != "":
		_told = ""
		told_out.emit()


## Back from the menu into a fight: `left` (1 .. 0) of the moment in which the court still stands (Game.RESUME_S).
func count_down(left: float) -> void:
	_count = left
	queue_redraw()


## Seconds tell() takes for `line`.
static func told_s(line: String) -> float:
	return line.split(" ", false).size() * TOLD_WORD_S + TOLD_FADE_S * 2.0


## Once per rendered frame, from Hud.
func show_state(m: Dictionary, t: Dictionary, l: Dictionary, dt: float) -> void:
	match_info = m
	trial_info = t
	lesson_info = l
	_reduced = GameSettings.current().reduced_motion
	_done_t = _done_t + dt if l.active and l.done else 0.0
	_measure()
	if l.active and l.done and _done_t <= dt:
		_done_y = _lesson_done_top()
	_update_card()
	# Most of a fight has nothing to say up here.
	if _told != "":
		_told_t += dt
		if _told_t >= told_s(_told):
			hush()
	var speaks: bool = _told != "" or (m.active and (m.phase != "fight" or m.headline != "" or not m.get("say", []).is_empty())) or (l.active and l.done) or t.active
	if speaks or _spoke:
		queue_redraw()
	_spoke = speaks


## True while the result card is up.
func result_up() -> bool:
	return _shown() != null and _shown().visible


func _measure() -> void:
	_u = Hud.hud_unit(get_viewport())
	_sr = UiScale.safe_rect(get_viewport())
	_u = headline_unit(_u, _sr.size.y)


## Unit for words that are few and stand alone (calls, result, title menu): on a tablet they grow with the screen.
static func headline_unit(u: float, height: float) -> float:
	return u * clampf(height / (TABLET_MM * u), 1.0, TABLET_MAX)


func _fs(mm: float) -> int:
	return UiStyle.type_px(mm, _u)


# --- the result card --------------------------------------------------------------------------

## The choice between two fights of the Gauntlet, {} when there is none.
func boon_data() -> Dictionary:
	if not match_info.active or match_info.phase != "result" or not match_info.has("gauntlet") or match_info.gauntlet.over:
		return {}
	var q: Dictionary = match_info.gauntlet
	if q.offer.is_empty():
		return {}
	return {"key": "boon %d" % q.fight, "t": match_info.phase_time, "fight": q.beaten, "fights": q.fights, "mended": q.mended,
		"next": UiText.item_name("duel_" + String(q.next_rival)) if Rivals.is_second(q.next_rival) else Rivals.get_def(q.next_rival).name, "offer": q.offer}


## The whole run on the ordinary result card.
func _run_data() -> Dictionary:
	var m := match_info
	var q: Dictionary = m.gauntlet
	var line := "%d on average. %s" % [roundi(q.score), {"gold": "Gold, nothing left to take", "silver": "Gold from %d" % int(DuelMatch.GOLD) if int(q.setting) > 0 else "Gold needs Standard or Expert",
		"bronze": "Silver from %d" % int(DuelMatch.SILVER)}.get(q.medal, "")]
	return {"key": "run %d" % q.beaten, "t": m.phase_time, "head": "Gauntlet run" if q.cleared else "Run over",
		"sub": (UiText.DAY_RUN + ", %d of %d beaten" % [q.beaten, q.fights]) if int(q.day) > 0 else ("All five beaten on one life" if q.cleared else "%d of %d beaten. %s was too much" % [q.beaten, q.fights, m.rival_name]),
		"accent": MatchArt.rival_color(m.rival), "medal": q.medal, "note": "" if q.cleared else m.rival_tell, "note_title": "" if q.cleared else "What to look for",
		"rows": [{"name": "Points", "value": q.points, "unit": "", "note": "New best" if m.new_best else ("Best today" if q.best_today else ("Best %d" % q.best if int(q.best) > 0 else "")), "best": m.new_best or q.best_today},
			{"name": "Time", "value": q.time, "unit": "s"}, {"name": "Damage taken", "value": q.damage_taken, "unit": ""}, {"name": "Perfect guards", "value": q.perfects, "unit": ""}] as Array[Dictionary],
		"scale": {"at": clampf(float(q.score) / 100.0, 0.0, 1.0), "silver": DuelMatch.SILVER / 100.0, "gold": DuelMatch.GOLD / 100.0, "line": line, "short": "%d on average" % roundi(q.score)} if q.cleared else {},
		"next": "", "again": "New run" if int(q.day) == 0 else ("Again today" if int(q.day) == Gauntlet.today() else "Today's run"),
		"again_short": "New run" if int(q.day) == 0 else ("Again" if int(q.day) == Gauntlet.today() else "Today's"),
		"own": "" if int(q.day) == 0 else ("Your run" if q.own_waits else "New run"), "lost": not q.cleared, "level": q.setting}


## What the card shows now, {} when there is no result.
func result_data() -> Dictionary:
	var d := _outcome()
	if d.is_empty():
		return d
	# Below full fight speed (Settings > Assist) the medal stops at silver, as it is saved.
	if FightSpeed.assisted() and (d.medal == "gold" or d.medal == "silver"):
		d.medal = "silver"
		if not (d.scale as Dictionary).is_empty():
			d.scale.line = "Gold needs full fight speed"
			d.scale.short = d.scale.line
	# What the medal opened takes the place of the advice line: the card has no room for one more.
	var gift: Dictionary = match_info.get("wear", {}) if d.has("lost") else {}
	d["wear"] = gift
	if Looks.fresh_news != "" and Looks.fresh.get("medal", "") != gift.get("id") and d.has("lost") and not (d.scale as Dictionary).is_empty():
		d.scale.line = "%s. %s" % [String(d.medal).capitalize(), Looks.fresh_news]
		d.scale.short = d.scale.line
	d["won_on"] = int(d.level) if d.has("level") and String(d.medal) != "" else -1
	d["relaxed"] = d.get("lost", false) and _losses >= 2 and int(d.get("level", 0)) > 0
	if d.relaxed:
		d["own"] = ""                    # four buttons in one row are one too many
	return d


func _outcome() -> Dictionary:
	if match_info.active and match_info.phase == "result" and match_info.has("gauntlet"):
		return _run_data() if match_info.gauntlet.over else {}
	if match_info.active and match_info.phase == "result":
		var m := match_info
		var won: bool = m.won
		var beaten: Dictionary = m.get("defeat", {})
		var sub := "%d – %d against %s" % [m.wins_player, m.wins_rival, m.rival_name]
		if won and m.get("first_on", false):
			sub = "First win on %s" % m.level_name
		var pts := rounded_points(m) if won else {}
		var rows: Array[Dictionary] = [{"name": "Time", "value": m.time, "unit": "s", "note": _best_note(m, true) if won else "", "best": won and m.new_best and not FightSpeed.assisted()},
			{"name": "Damage taken", "value": m.damage_taken, "unit": ""}, {"name": "Perfect guards", "value": m.perfects, "unit": ""}]
		if won:
			for i in 3:
				rows[i]["points"] = pts[["fight_time", "damage_taken", "perfects"][i]]
		return {"key": "duel %s %d" % [m.item_id, int(won)], "t": m.phase_time, "head": m.headline, "sub": sub, "accent": MatchArt.rival_color(m.rival),
			"medal": m.medal, "note": "" if won else (m.rival_tell if beaten.is_empty() else String(beaten.line)), "note_title": "" if won else ("What to look for" if beaten.is_empty() else "What beat you"),
			"practise": not beaten.is_empty(),
			"rows": rows,
			"scale": {"at": clampf(float(m.score) / 100.0, 0.0, 1.0), "silver": DuelMatch.SILVER / 100.0, "gold": DuelMatch.GOLD / 100.0, "line": _advice(m, pts), "short": _advice(m, pts, true)} if won else {},
			"next": _next_line(m) if won or QuietHour.is_id(String(m.get("next_id", ""))) else "", "again": "Rematch" if won else "Try again", "lost": not won, "level": m.level,
			"marks": m.get("marks", []), "marks_new": m.get("marks_new", [])}
	if trial_info.active and trial_info.done:
		var t := trial_info
		var far := float(t.silver) * 1.5
		var line := {"gold": "Gold. Only your own time is left to beat", "silver": "Gold: %s or less" % UiText.seconds(t.gold), "bronze": "Silver: %s or less" % UiText.seconds(t.silver)}
		return {"key": "trial %s" % t.id, "t": t.result_time, "head": t.title, "sub": "%s is now yours" % UiText.technique_name(t.unlock) if t.first else "Trial complete",
			"accent": UiStyle.ACCENT, "medal": t.medal, "note": "", "note_title": "", "technique": UiText.technique_name(t.unlock) if t.first else "",
			"rows": [{"name": "Time", "value": t.time, "unit": "s.", "note": _best_note(t, false), "best": t.new_best and not FightSpeed.assisted()}] as Array[Dictionary],
			"scale": {"at": clampf(1.0 - float(t.time) / far, 0.0, 1.0), "silver": 1.0 - float(t.silver) / far, "gold": 1.0 - float(t.gold) / far, "line": line.get(t.medal, ""), "short": "Gold. Your own time is left" if t.medal == "gold" else line.get(t.medal, "")},
			"next": _next_line(t), "again": "Try again", "again_short": "Again"}
	return {}


## "Best 0:26" beside a time that did not beat it, "New best" beside one that did.
func _best_note(d: Dictionary, minutes: bool) -> String:
	if d.new_best and not FightSpeed.assisted():
		return "New best"
	return "" if float(d.best_time) <= 0.0 else "Best %s" % (UiText.clock(d.best_time) if minutes else "%.1f" % d.best_time)


## match_info.points as whole numbers that add up to the score on the card (100 to begin with).
static func rounded_points(m: Dictionary) -> Dictionary:
	var out := {}
	var most := "damage_taken"
	var sum := 100
	for k: String in m.points:
		out[k] = roundi(m.points[k])
		sum += out[k]
		if absf(m.points[k]) > absf(m.points[most]):
			most = k
	out[most] += roundi(m.score) - sum
	return out


## The score, what the next medal takes, and what to do about the largest loss. `short`: without the last.
static func _advice(m: Dictionary, pts: Dictionary, short: bool = false) -> String:
	if short:
		return ("%s, gold from %d" % [roundi(m.score), int(DuelMatch.GOLD)] if int(m.level) > 0 else "%d points. Silver" % roundi(m.score)) if m.medal == "silver" else \
			("Gold. %d points" % roundi(m.score) if m.medal == "gold" else "%d, silver from %d" % [roundi(m.score), int(DuelMatch.SILVER)])
	var have := "%d points. " % roundi(m.score)
	if m.medal == "gold":
		return have + "Gold, nothing left to take"
	if m.medal == "silver" and int(m.level) == 0:
		return have + "Gold needs Standard or Expert"
	var next := "Gold from %d: " % int(DuelMatch.GOLD) if m.medal == "silver" else "Silver from %d: " % int(DuelMatch.SILVER)
	return have + next + ("take less damage" if int(pts.damage_taken) <= int(pts.fight_time) else "finish sooner")


## "Duel with Tide" / "Chapter 2, Water": where Next leads, "" when the path is finished.
func _next_line(d: Dictionary) -> String:
	return UiText.up_next(String(d.get("next_id", "")), String(d.get("item_id", d.get("id", ""))))


func _update_card() -> void:
	var choice := boon_data()
	var d := choice
	if choice.is_empty():
		d = result_data()
		_count_result(d)
	var key := "%s %.2f %s %s" % [d.get("key", ""), _u, _sr, UiStyle.text_scale]
	if d.is_empty() or key != _card_key:
		for c: PanelContainer in [_card, _choice]:
			if c != null:
				c.queue_free()
		_card = null
		_choice = null
		_card_key = ""
		_card_text = 9.0
	if d.is_empty():
		return
	if _shown() == null:
		_card_key = key
		_card_n = 0
		if choice.is_empty():
			_card = UiStyle.with_text(_card_text, ResultCard.new.bind(d, _u, _card_w()))
			_card.pressed.connect(func(what: String) -> void: emit_signal(what + "_pressed"))
		else:
			_choice = UiStyle.with_text(_card_text, BoonCard.new.bind(d, _u, _card_w()))
			_choice.picked.connect(func(id: String) -> void: boon_picked.emit(id))
		add_child(_shown())
	if _choice != null:
		_choice.advance(d, _reduced)
	else:
		_card.advance(d, _reduced)
	_place_card(_shown(), d.t)


## Once per result: the losses in a row, and the "new colours" line is used up when its card goes.
func _count_result(d: Dictionary) -> void:
	if d.is_empty():
		if _result_up:
			_result_up = false
			Looks.fresh_news = ""
			Looks.fresh.clear()
		return
	if _result_up:
		return
	_result_up = true
	if d.has("lost"):
		_losses = _losses + 1 if d.lost else 0
		d.relaxed = d.lost and _losses >= 2 and int(d.level) > 0


func _shown() -> PanelContainer:
	return _choice if _choice != null else _card


func _card_w() -> float:
	return minf(_sr.end.x - 2.0 * _u - (get_viewport_rect().size.x * 0.5 + 0.4 * _u), 64.0 * _u)


## Docked in the right half: the left one belongs to the winner (CameraRig.play_win).
func _place_card(c: PanelContainer, t: float) -> void:
	var u := _u
	var full := get_viewport_rect().size
	var w := _card_w()
	c.custom_minimum_size.x = w
	c.size = Vector2(w, 0)
	var h := c.get_combined_minimum_size().y
	c.size = Vector2(w, h)
	var room := _sr.size.y - 0.8 * u      # the edge it keeps to the top
	var spare := h <= room
	if c is ResultCard:
		spare = (c as ResultCard).squeeze(h, room)
	_card_n += 1
	if not spare and _card_n > 3 and minf(UiStyle.text_scale, _card_text) > 1.0:
		# Everything it can do without is gone: again with smaller text, from the next frame on.
		_card_text = UiStyle.text_below(minf(UiStyle.text_scale, _card_text))
		c.queue_free()
		if c is ResultCard:
			_card = null
		else:
			_choice = null
	var x := minf(full.x * 0.75 - w * 0.5, _sr.end.x - 2.0 * u - w)
	x += 0.0 if _reduced else (1.0 - smoothstep(0.0, 0.25, t)) * 4.0 * u
	var y := maxf(0.8 * u, (_sr.size.y - h) * 0.5)
	if _words_over() and match_info.active:
		# What is said stands over the card: it goes down as far as that needs.
		var words := last_words_rects()
		if not words.is_empty():
			y = clampf(words[-1].end.y - words[0].position.y + 5.0 * u, y, maxf(y, _sr.size.y - h - 0.8 * u))
	c.position = Vector2(x, _sr.position.y + y)


## Keyboard / controller: onto the primary button.
func grab_default_focus() -> void:
	if result_up():
		if _choice != null:
			_choice.focus_primary()
		else:
			_card.focus_primary()


# --- skipping the entrance --------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if offered(e):
		get_viewport().set_input_as_handled()


## A touch, click or key for whatever stands here. True = it is used up. While the touch controls are up they get every
## touch first and ask here (TouchControls.first_look, through Hud).
func offered(e: InputEvent) -> bool:
	if not is_visible_in_tree():
		return false
	var done: bool = lesson_info.active and lesson_info.done
	if not telling() and not done and not (match_info.active and match_info.phase == "intro") and not terms_up():
		return false
	var tap: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.device != InputEvent.DEVICE_ID_EMULATION)
	if telling():
		if (tap or e.is_action_pressed("ui_accept")) and _told_t >= TOLD_TAP_S:
			hush()
			# The controls are back with it, and the same thumb is already on them.
			if tap and touch != null and touch.is_visible_in_tree():
				touch._input(e)
				return e is InputEventScreenTouch
		return false
	if tap and done and not lesson_done_rect().grow(1.0 * _u).has_point(e.position):
		return false
	if tap or e.is_action_pressed("ui_accept"):
		skip_pressed.emit()
		return done
	return false


# --- drawing ------------------------------------------------------------------------------------

func _draw() -> void:
	if _told != "":
		var a := smoothstep(0.0, TOLD_FADE_S, _told_t) * (1.0 - smoothstep(told_s(_told) - TOLD_FADE_S, told_s(_told), _told_t))
		Epilogue.caption(self, _told, "", UiStyle.BRONZE_HI, told_foot(), _told_w(), _u, a)
	if _count > 0.0:
		_ready_call()
	if match_info.active:
		match String(match_info.phase):
			"intro":
				if int(match_info.round) == 1:
					_plate()
					_answer()
				else:
					_call(match_info.headline, true, match_info.phase_time, INF)
			"fight":
				_answer()
				if match_info.headline != "":
					_call(match_info.headline, false, match_info.phase_time, DuelMatch.FIGHT_FLASH_S)
			"ko":
				_ko_call()
			"result":
				_last_words()
	elif lesson_info.active and lesson_info.done:
		_lesson_done()
	elif terms_up():
		_terms()
	elif trial_info.active and trial_info.wait > 0.0:
		_call("Go", false, GameActivity.HANDS_S - trial_info.wait, GameActivity.HANDS_S)      # gone when the clock runs


## Beside the figure: which round and how hard, the name, how they fight, their elements.
func _plate() -> void:
	var t: float = match_info.phase_time
	var cut := DuelMatch.INTRO_S * CameraRig.INTRO_CUT       # gone before the picture changes
	var a := smoothstep(PLATE_IN_S, PLATE_IN_S + 0.3, t) * (1.0 - smoothstep(cut - 0.22, cut - 0.02, t))
	if a <= 0.0:
		return
	var u := _u
	var r := plate_rect()
	var slide := 0.0 if _reduced else (1.0 - smoothstep(PLATE_IN_S, PLATE_IN_S + 0.45, t)) * 3.0 * u
	r.position.x += slide
	var col := MatchArt.rival_color(match_info.rival)
	# A shade that is solid behind the words and gone before the figure and the edge of the screen.
	var pad := Vector2(5.0, 3.0) * u
	var back := Rect2(r.position - pad, r.size + pad * 2.0)
	var mid := back.position.x + back.size.x * 0.62
	UiArt.fill(self, Rect2(back.position, Vector2(mid - back.position.x, back.size.y)), Color(0.03, 0.035, 0.045, 0.62 * a))
	UiArt.part(self, UiArt.FADE_R, Rect2(mid, back.position.y, back.end.x - mid + 6.0 * u, back.size.y), Color(0.03, 0.035, 0.045, 0.62 * a))
	UiArt.fill(self, Rect2(back.position, Vector2(0.55 * u, back.size.y * smoothstep(PLATE_IN_S, PLATE_IN_S + 0.35, t))), Color(col, a))
	var cap := UiStyle.display_font(true, 2)
	var cs := _fs(UiStyle.T_LABEL)
	var x := r.position.x
	var y := r.position.y
	draw_string(cap, Vector2(x, y + cs * 0.86), ("%s    %s" % [match_info.headline, match_info.level_name]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, cs, Color(UiStyle.BRONZE_HI, a))
	y += cs * 1.05 + 1.2 * u
	var ns := _fs(NAME_MM)
	draw_string(UiStyle.display_font(true, 3), Vector2(x - ns * 0.04, y + ns * 0.78), String(match_info.rival_name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, ns, Color(UiStyle.INK, a))
	y += ns * 0.84 + 1.6 * u
	var gx := x + 1.7 * u
	for el: int in match_info.rival_elements:
		var ec := UiStyle.element_color(el)
		UiStyle.draw_glyph(self, el, Vector2(gx, y + 1.6 * u), 1.7 * u, Color(ec, a), 0.5)
		var nm := UiStyle.ELEMENT_NAMES[el].to_upper()
		draw_string(cap, Vector2(gx + 2.8 * u, y + 1.6 * u + cs * 0.35), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, Color(ec.lightened(0.15), a))
		gx += 2.8 * u + cap.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x + 4.4 * u
	y += 5.0 * u
	var bf := UiStyle.body_font(true)
	var bs := _fs(3.1)
	draw_multiline_string(bf, Vector2(x, y + bf.get_ascent(bs)), _plate_line(), HORIZONTAL_ALIGNMENT_LEFT, r.size.x, bs, -1, Color(UiStyle.INK, a))
	var show := _plate_mark()
	if show != "":
		y = r.end.y - _mark_h(r.size.x)
		MarkStamps.stamp(self, false, Vector2(x + 1.4 * u, y + cs * 0.62), 1.4 * u, a)
		draw_multiline_string(UiStyle.body_font(), Vector2(x + 4.2 * u, y + UiStyle.body_font().get_ascent(cs)), show, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 4.2 * u, cs, -1, Color(UiStyle.BRONZE_HI.lightened(0.25), a))


## On a first meeting what they say, afterwards how they fight.
func _plate_line() -> String:
	var say: Array = match_info.get("say", [])
	return String(match_info.get("rival_line", "")) if say.is_empty() else "\u201c%s\u201d" % say[0].text


## The next of their three marks, for somebody who has beaten them once.
func _plate_mark() -> String:
	return String(match_info.get("mark_next", ""))


func _mark_h(w: float) -> float:
	return UiStyle.body_font().get_multiline_string_size(_plate_mark(), HORIZONTAL_ALIGNMENT_LEFT, w - 4.2 * _u, _fs(UiStyle.T_LABEL)).y


## Middle of the lower edge between the controls: speech stands on this point.
## tell() speaks of the fighter on the court: it stands in the sky above them, in the middle of the screen, and not over
## their legs like what somebody says.
func told_foot() -> Vector2:
	return Vector2(get_viewport_rect().size.x * 0.5, _sr.position.y + TOLD_TOP * _sr.size.y + Epilogue.caption_height(_told, _told_w(), _u, TOLD_MM))


## Widest it gets: clear of "Skip" in the corner beside it (Prologue, Epilogue), however small the phone.
func _told_w() -> float:
	return minf(TOLD_W_MM * _u, get_viewport_rect().size.x - 2.0 * (_sr.position.x + 19.0 * _u))


## The line and the dark part of the shade behind it.
func told_rect() -> Rect2:
	var foot := told_foot()
	var h := Epilogue.caption_height(_told, _told_w(), _u, TOLD_MM)
	var f := UiStyle.body_font(true)
	var fs := _fs(TOLD_MM)
	var wide := minf(f.get_string_size(_told, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, Epilogue.balanced(f, _told, fs, _told_w()))
	var w := wide + 3.0 * _u
	return Rect2(foot.x - w * 0.5, foot.y - h - 1.4 * _u, w, h + 2.8 * _u)


func _speech_foot() -> Vector2:
	var x := (lane.x + lane.y) * 0.5 if lane.y > lane.x else get_viewport_rect().size.x * 0.5
	return Vector2(x, _sr.end.y - 3.0 * _u)


## How much of the player's answer is there at `t` of the entrance or of the fight: long enough to be read (two seconds).
static func answer_alpha(phase: String, t: float) -> float:
	if phase == "fight":
		return 1.0 - smoothstep(ANSWER_OUT_S - 0.35, ANSWER_OUT_S, t)
	var from := DuelMatch.INTRO_S * CameraRig.INTRO_CUT - ANSWER_LEAD_S
	return smoothstep(from, from + 0.15, t)


## The player's answer: it begins under the rival's portrait and goes on over the player's shoulder.
func _answer() -> void:
	var say: Array = match_info.get("say", [])
	var a := answer_alpha(match_info.phase, match_info.phase_time)
	if say.size() > 1 and a > 0.0:
		Epilogue.caption(self, say[1].text, say[1].who, UiStyle.BRONZE_HI, _speech_foot(), 60.0 * _u, _u, a)


## Beside the winner, on the side away from the result card (CameraRig.play_win stands them WINNER_X across): one line of the
## rival, with their face because the picture may show the other one, and, after a win, the player's under it.
func _last_words() -> void:
	if _shown() == null:
		return
	var u := _u
	var t: float = match_info.phase_time
	var i := 0
	for r in last_words_rects():
		var q: Dictionary = match_info.say[i]
		var from := SAY_IN_S + i * SAY_NEXT_S
		var a := smoothstep(from, from + 0.3, t)
		i += 1
		if a <= 0.0:
			continue
		var cs := _fs(UiStyle.T_CAPTION)
		var fs := _fs(WORDS_MM)
		var f := UiStyle.body_font(true)
		var col := MatchArt.rival_color(match_info.rival).lightened(0.15) if q.them else UiStyle.BRONZE_HI
		UiArt.shade(self, r, 0.70 * a, 6.0 * u, 6.0 * u if _words_over() else WORDS_SOFT_MM * u)
		var y := r.position.y
		var x := r.position.x
		if q.them:
			var fr := WORDS_FACE_MM * 0.5 * u
			MatchArt.portrait(self, match_info.rival, Vector2(x + fr, y + fr), fr, a)
			x += 2.0 * fr + 1.4 * u
			UiStyle.text(self, UiStyle.display_font(true, 2), Vector2(x, y + fr + cs * 0.36), String(q.who).to_upper(), cs, Color(col, a))
			y += 2.0 * fr + 0.8 * u
		else:
			UiStyle.text(self, UiStyle.display_font(true, 2), Vector2(x, y + cs * 0.86), String(q.who).to_upper(), cs, Color(col, a))
			y += cs * 1.35
		draw_multiline_string(f, Vector2(r.position.x, y + f.get_ascent(fs)), q.text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, fs, -1, Color(UiStyle.INK, a))


## Where the lines after a duel stand, first to last; each from the start where it will be. A window higher than wide has no place beside the winner: there
## they stand over the card, as wide as the screen. No place at all (the outer screen of a phone that folds): nothing is said.
func last_words_rects() -> Array[Rect2]:
	_measure()
	var out: Array[Rect2] = []
	var u := _u
	var x := _sr.position.x + 2.0 * u
	var room := _words_room()
	var over := _words_over()
	if over:
		room = minf(_sr.size.x - 4.0 * u, 60.0 * u)
	elif room < WORDS_LEAST_MM * u:
		return out
	var f := UiStyle.body_font(true)
	var fs := _fs(WORDS_MM)
	var y := 0.0
	for q: Dictionary in match_info.get("say", []):
		var w := Epilogue.balanced(f, q.text, fs, room)
		var h := f.get_multiline_string_size(q.text, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y
		h += WORDS_FACE_MM * u + 0.8 * u if q.them else _fs(UiStyle.T_CAPTION) * 1.35
		out.append(Rect2(x, y, w, h))
		y += h + 2.6 * u
	y = maxf(0.0, y - 2.6 * u)
	var low := _sr.position.y + 1.0 * u
	var top := maxf(low, minf(_sr.get_center().y - y * 0.42, get_viewport_rect().size.y * SHOULDER_Y - y - WORDS_SOFT_MM * u))
	if over:
		top = maxf(low, (_shown().position.y if _shown() != null else _sr.get_center().y) - y - 5.0 * u)
	for i in out.size():
		out[i].position.y += top
	return out


func _words_room() -> float:
	var full := get_viewport_rect().size
	return minf(full.x * WINNER_X - full.y * WINNER_HALF - _sr.position.x - 3.0 * _u, 46.0 * _u)


func _words_over() -> bool:
	return get_viewport_rect().size.y > get_viewport_rect().size.x and _words_room() < BESIDE_MM * _u


## The name plate's text block: right of the portrait, inside the safe area.
func plate_rect() -> Rect2:
	_measure()
	var u := _u
	var full := get_viewport_rect().size
	var x := full.x * 0.5 + 1.0 * u
	var w := minf(_sr.end.x - 3.0 * u - x, 62.0 * u)
	var bs := _fs(3.1)
	var h := _fs(UiStyle.T_LABEL) * 1.05 + 1.2 * u + _fs(NAME_MM) * 0.84 + 1.6 * u + 5.0 * u
	h += UiStyle.body_font(true).get_multiline_string_size(_plate_line(), HORIZONTAL_ALIGNMENT_LEFT, w, bs).y
	if _plate_mark() != "":
		h += 1.4 * u + _mark_h(w)
	return Rect2(x, _sr.position.y + (_sr.size.y - h) * 0.46, w, h)


## A call's type size: large, but a long word stays between the controls in the upper corners.
func _call_fs(head: String) -> int:
	var w := UiStyle.display_font(true, 4).get_string_size(head.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(CALL_MM)).x
	return floori(_fs(CALL_MM) * minf(1.0, CALL_W_MM * _u / w))


## Where a call stands: the word and, `with_line`, the score under it. Top middle, the word always at the same height; it
## moves aside only as far as a button reaches in at that height.
func call_parts(head: String, with_line: bool) -> Array[Rect2]:
	_measure()
	var u := _u
	var w := UiStyle.display_font(true, 4).get_string_size(head.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _call_fs(head)).x
	var top := maxf(_sr.position.y + 0.6 * u, _sr.position.y + _sr.size.y * CALL_FLOOR - (CALL_MM + 6.4) * u)
	var x := get_viewport_rect().size.x * 0.5
	var out: Array[Rect2] = [Rect2(x - w * 0.5, top + 1.2 * u, w, (CALL_MM - 0.2) * u)]
	if with_line:
		var reach := score_reach()
		out.append(Rect2(x - reach.x, top + (CALL_MM + 2.0) * u, reach.x + reach.y, 3.6 * u))
	if touch != null and device == "touch":
		var l := touch.get_layout()
		var lo := -INF
		var hi := INF
		for i in TouchLayout.Id.CANCEL:
			var c := l.centers[i]
			for r in out:
				if c.y - l.radii[i] > r.end.y or c.y + l.radii[i] < r.position.y:
					continue
				if c.x < x:
					lo = maxf(lo, c.x + l.radii[i] + 0.8 * u - r.position.x)
				else:
					hi = minf(hi, c.x - l.radii[i] - 0.8 * u - r.end.x)
		var shift := clampf(0.0, lo, hi) if lo <= hi else 0.0
		for i in out.size():
			out[i].position.x += shift
	return out


## One word up there, in fast and gone after `secs`, on a soft band; `with_line`: and the score under it.
func _call(head: String, with_line: bool, t: float, secs: float) -> void:
	var a := smoothstep(0.0, 0.10, t)
	if secs < INF:
		a *= 1.0 - smoothstep(secs - 0.2, secs, t)
	var u := _u
	var parts := call_parts(head, with_line)
	var c := parts[0].get_center()
	var wide := maxf(parts[0].size.x, 24.0 * u)
	# Dark behind the letters, gone a type size away from them; one bronze line under the word.
	var dark := parts[0]
	for q in parts:
		dark = dark.merge(q)
	UiArt.shade(self, dark, CALL_SHADE_A * a, CALL_MM * 0.8 * u)
	UiArt.rule(self, Vector2(c.x, parts[0].end.y + 0.5 * u), wide * 2.0, maxf(1.0, 0.24 * u), 0.9 * a)
	# The word arrives a little larger: drawn larger, not set larger (every type size is a new set of glyphs: 8 MB a frame here).
	var fs := _call_fs(head)
	var f := UiStyle.display_font(true, 4)
	var w := f.get_string_size(head.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_set_transform(c, 0.0, Vector2.ONE * (1.0 if _reduced else lerpf(1.22, 1.0, smoothstep(0.0, 0.16, t))))
	UiStyle.text(self, f, Vector2(-w * 0.5, fs * 0.36), head.to_upper(), fs, Color(UiStyle.INK, a))
	draw_set_transform(Vector2.ZERO)
	if with_line:
		_score_line(Vector2(parts[1].position.x, parts[1].get_center().y), a, -1.0)


## How far the score line reaches to the left and right of its middle.
func score_reach() -> Vector2:
	var f := UiStyle.display_font(true, 1)
	var fs := _fs(UiStyle.T_LABEL)
	var half := (2.6 + 3.0 * int(match_info.rounds_to_win)) * _u
	return Vector2(half + f.get_string_size("YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x,
		half + f.get_string_size(String(match_info.rival_name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)


## "YOU <> <>   <> <> MASON". `side` -1: starts at `c`, 1: ends there.
func _score_line(c: Vector2, a: float, side: float) -> void:
	var u := _u
	var f := UiStyle.display_font(true, 1)
	var fs := _fs(UiStyle.T_LABEL)
	var them := String(match_info.rival_name).to_upper()
	var reach := score_reach()
	var n := int(match_info.rounds_to_win)
	var half := (2.6 + 3.0 * n) * u
	var x := c.x + (reach.x if side < 0.0 else -reach.y)
	Hud.pips(self, Vector2(x - 2.6 * u, c.y), n, int(match_info.wins_player), 1.35 * u, -3.0 * u, UiStyle.BRONZE_HI, a)
	Hud.pips(self, Vector2(x + 2.6 * u, c.y), n, int(match_info.wins_rival), 1.35 * u, 3.0 * u, UiStyle.RIVAL_HEALTH, a)
	UiStyle.text(self, f, Vector2(x - reach.x, c.y + fs * 0.35), "YOU", fs, Color(UiStyle.INK, a))
	UiStyle.text(self, f, Vector2(x + half, c.y + fs * 0.35), them, fs, Color(UiStyle.INK, a))


## The knockout (or the end of the clock): once the blow has landed, in the corner the fighters leave free.
func _ko_call() -> void:
	var t: float = float(match_info.phase_time) - KO_DELAY_S
	if t <= 0.0:
		return
	var u := _u
	var a := smoothstep(0.0, 0.08, t)
	var box := call_rect(_call_right, _call_at.y)
	box.position.x += 0.0 if _reduced else (1.0 - smoothstep(0.0, 0.16, t)) * 5.0 * u * (1.0 if _call_right else -1.0)
	var back := box.grow_individual(3.0 * u, 1.6 * u, 3.0 * u, 1.6 * u)
	UiArt.shade(self, box, CALL_SHADE_A * a, CALL_MM * 0.8 * u)
	var lost: bool = match_info.round_result == "rival"
	var bar := UiStyle.DANGER if lost else UiStyle.BRONZE_HI
	UiArt.fill(self, Rect2(back.end.x - 0.55 * u if _call_right else back.position.x, back.position.y, 0.55 * u, back.size.y), Color(bar, a))
	var align := HORIZONTAL_ALIGNMENT_RIGHT if _call_right else HORIZONTAL_ALIGNMENT_LEFT
	var fs := _fs(CALL_MM * 0.92)
	UiStyle.text(self, UiStyle.display_font(true, 3), box.position + Vector2(0, fs * 0.80), ko_word().to_upper(), fs, Color(UiStyle.INK, a), align, box.size.x)
	var cs := _fs(3.1)
	var y := box.position.y + fs * 0.92 + 1.0 * u
	UiStyle.text(self, UiStyle.body_font(true), Vector2(box.position.x, y + cs * 0.95), ko_line(), cs, Color(UiStyle.INK, a), align, box.size.x)
	_score_line(Vector2(box.end.x if _call_right else box.position.x, y + cs * 1.4 + 2.6 * u), a, 1.0 if _call_right else -1.0)


func ko_word() -> String:
	if match_info.get("round_result", "") == "draw":
		return "Draw"
	return "Time" if match_info.get("round_reason", "") == "time" else "Knockout"


func ko_line() -> String:
	var what := "match" if maxi(match_info.get("wins_player", 0), match_info.get("wins_rival", 0)) >= int(match_info.get("rounds_to_win", 9)) else "round"
	match String(match_info.get("round_result", "")):
		"draw":
			return "Nobody takes the round"
		"player":
			return "The %s is yours" % what
		"rival":
			return "%s takes the %s" % [match_info.get("rival_name", "Your rival"), what]
	return ""


## Picks the quarter of the picture for the call that the fighters (boxes from CameraRig.screen_box)
## leave free, low left if nothing speaks against it.
func place_call(fighters: Array[Rect2]) -> void:
	_measure()
	var best := INF
	for right: bool in [false, true]:
		for y: float in [0.80, 0.20]:
			var box := call_box(right, y)
			var cost := (0.15 if right else 0.0) + (0.1 if y < 0.5 else 0.0)
			for f in fighters:
				cost += 20.0 * f.grow(0.03).intersection(box).get_area()
			if cost < best:
				best = cost
				_call_right = right
				_call_at = Vector2(0.94 if right else 0.06, y)


## The call's text block on the screen for one of the four corners (`y`: its middle, share of the safe height).
func call_rect(right: bool, y: float) -> Rect2:
	var u := _u
	var fs := _fs(CALL_MM * 0.92)
	var w := maxf(UiStyle.display_font(true, 3).get_string_size(ko_word().to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x,
		maxf(UiStyle.body_font(true).get_string_size(ko_line(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(3.1)).x, 40.0 * u))
	var h := fs * 0.92 + 1.0 * u + _fs(3.1) * 1.4 + 4.4 * u
	var top := clampf(_sr.position.y + _sr.size.y * y - h * 0.5, _sr.position.y + 2.6 * u, _sr.end.y - h - 2.6 * u)
	return Rect2(_sr.end.x - 5.0 * u - w if right else _sr.position.x + 5.0 * u, top, w, h)


## The same in the coordinates of CameraRig.screen_box (-1..1, y up).
func call_box(right: bool, y: float) -> Rect2:
	var r := call_rect(right, y).grow(2.0 * _u)
	var s := get_viewport_rect().size
	return Rect2(r.position.x / s.x * 2.0 - 1.0, 1.0 - r.end.y / s.y * 2.0, r.size.x / s.x * 2.0, r.size.y / s.y * 2.0)


## A trial is about to start: its terms stand in the middle and the clock waits.
func terms_up() -> bool:
	return trial_info.active and float(trial_info.wait) > GameActivity.HANDS_S


## Lines of the card from top to bottom: [text, font, size, wrapped height].
func _terms_lines(w: float) -> Array[Array]:
	var out: Array[Array] = []
	for q: Array in [[String(trial_info.title).to_upper(), UiStyle.display_font(true, 3), minf(TERMS_TITLE_MM, w / _u * 0.105)],
			[UiText.trial_goal(trial_info.id), UiStyle.body_font(true), TERMS_GOAL_MM], [UiText.trial_how(trial_info.id), UiStyle.body_font(), UiStyle.T_BODY]]:
		var fs := _fs(q[2])
		out.append([q[0], q[1], fs, (q[1] as Font).get_multiline_string_size(q[0], HORIZONTAL_ALIGNMENT_CENTER, w, fs).y])
	return out


func terms_rect() -> Rect2:
	_measure()
	var u := _u
	var w := clampf(_sr.size.x * 0.5, TERMS_W.x * u, TERMS_W.y * u)
	var h := 4.4 * u + 14.6 * u
	for q in _terms_lines(w - 7.0 * u):
		h += float(q[3])
	return Rect2(get_viewport_rect().size.x * 0.5 - w * 0.5, _sr.position.y + (_sr.size.y - h) * 0.44, w, h)


## Name, what counts, how it is done, the time each medal takes, and how soon it starts.
func _terms() -> void:
	var u := _u
	var left: float = trial_info.wait - GameActivity.HANDS_S
	var t: float = trial_info.wait_s - trial_info.wait
	var a := smoothstep(0.0, 0.18, t) * smoothstep(0.0, 0.16, left)
	var r := terms_rect()
	UiBox.make(Color(0.115, 0.12, 0.138, 0.93 * a), Color(0.055, 0.06, 0.072, 0.94 * a), Color(UiStyle.BRONZE, 0.95 * a), maxf(1.0, 0.17 * u), 3.4 * u, 0, 0).draw(get_canvas_item(), r)
	var x := r.position.x + 3.5 * u
	var w := r.size.x - 7.0 * u
	var y := r.position.y + 2.2 * u
	var lines := _terms_lines(w)
	for i in lines.size():
		var q := lines[i]
		var f: Font = q[1]
		draw_multiline_string(f, Vector2(x, y + f.get_ascent(q[2])), q[0], HORIZONTAL_ALIGNMENT_CENTER, w, q[2], -1, Color([UiStyle.INK, UiStyle.BRONZE_HI.lightened(0.25), UiStyle.INK][i], a))
		y += float(q[3]) + ([1.2, 0.9, 0.0][i]) * u
	# The limits, side by side.
	y += 1.2 * u + 2.4 * u
	var bf := UiStyle.body_font(true)
	var fs := _fs(UiStyle.T_BODY)
	var limits: Array[String] = [UiText.seconds(trial_info.gold), UiText.seconds(trial_info.silver), "Any time"]
	var widths: Array[float] = []
	var gap := w
	for words in limits:
		widths.append(5.2 * u + bf.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		gap -= widths[-1]
	gap = minf(gap * 0.5, 6.0 * u)
	var cx := r.get_center().x - (widths[0] + widths[1] + widths[2] + 2.0 * gap) * 0.5
	for i in 3:
		MatchArt.medal(self, ["gold", "silver", "bronze"][i], Vector2(cx + 2.2 * u, y), 2.2 * u, a)
		draw_string(bf, Vector2(cx + 5.2 * u, y + fs * 0.35), limits[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiStyle.INK, a))
		cx += widths[i] + gap
	y += 2.4 * u + 1.6 * u
	var cs := _fs(UiStyle.T_CAPTION)
	var how: String = {"touch": "Tap to start", "keys": "Attack (J) to start", "pad": "Attack (X) to start"}[device]
	draw_string(UiStyle.body_font(), Vector2(x, y + cs * 0.95), how, HORIZONTAL_ALIGNMENT_CENTER, w, cs, Color(UiStyle.INK, 0.8 * a))
	y += cs * 1.5
	_countdown(r.get_center().x, y, clampf(left / maxf(trial_info.wait_s - GameActivity.HANDS_S, 0.01), 0.0, 1.0), a)


## "READY" over a bar that runs out: small and high, so that the fight under it can be read.
func _ready_call() -> void:
	var u := _u
	var fs := _fs(5.0)
	var c := Vector2(_sr.get_center().x, _sr.position.y + _sr.size.y * 0.30)
	var a := 1.0 if _reduced else smoothstep(0.0, 0.12, 1.0 - _count) * smoothstep(0.0, 0.08, _count)
	UiArt.plate(self, Rect2(c.x - 24.0 * u, c.y - 5.6 * u, 48.0 * u, 9.6 * u), 0.72 * a)
	UiStyle.text(self, UiStyle.display_font(true, 3), Vector2(c.x - 24.0 * u, c.y), "READY", fs, Color(UiStyle.INK, a), HORIZONTAL_ALIGNMENT_CENTER, 48.0 * u)
	_countdown(c.x, c.y + 1.8 * u, _count, a)


## A short bar that runs out.
func _countdown(cx: float, y: float, left: float, a: float) -> void:
	var w := 26.0 * _u
	UiArt.fill(self, Rect2(cx - w * 0.5, y, w, 0.5 * _u), Color(UiStyle.INK, 0.18 * a))
	UiArt.fill(self, Rect2(cx - w * 0.5, y, w * left, 0.5 * _u), Color(UiStyle.BRONZE_HI, a))


## "LESSON COMPLETE", its name, what comes next and how soon.
func _lesson_done() -> void:
	var t := _done_t
	var r := lesson_done_rect()
	var u := _u
	var a := smoothstep(0.0, 0.14, t)
	UiArt.shade(self, r.grow_individual(0, -1.4 * u, 0, -1.4 * u), CALL_SHADE_A * a, 6.4 * u)
	var cx := r.get_center().x
	var y := r.position.y + 1.8 * u
	var cs := _fs(UiStyle.T_LABEL)
	var f := UiStyle.display_font(true, 2)
	var green := UiStyle.VERDIGRIS.lightened(0.3)
	var word := "LESSON COMPLETE" if not lesson_info.has("places") else "EVERY ANSWER FOUND"
	var ww := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x
	var x := cx - (ww + 4.4 * u) * 0.5
	var pop := 1.0 if _reduced else lerpf(1.7, 1.0, smoothstep(0.0, 0.18, t))
	UiArt.glyph(self, UiStyle.Glyph.CHECK, Vector2(x + 1.5 * u, y + cs * 0.45), 1.5 * u * pop, Color(green, a))
	UiStyle.text(self, f, Vector2(x + 4.4 * u, y + cs * 0.80), word, cs, Color(green, a))
	y += cs * 1.0 + 1.0 * u
	var ts := _fs(6.4)
	UiStyle.text(self, UiStyle.display_font(true, 3), Vector2(r.position.x, y + ts * 0.80), String(lesson_info.title).to_upper(), ts, Color(UiStyle.INK, a), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += ts * 0.92 + 1.0 * u
	var line := lesson_next_line()
	if line == "":
		return
	var b := smoothstep(0.35, 0.6, t)
	var bs := _fs(3.1)
	# It starts by itself when the bar has run out; the arrow says that a tap on the plate does it now.
	var lw := UiStyle.body_font(true).get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, bs).x
	UiStyle.text(self, UiStyle.body_font(true), Vector2(cx - lw * 0.5 - 1.6 * u, y + bs * 0.95), line, bs, Color(UiStyle.INK, b))
	UiArt.glyph(self, UiStyle.Glyph.CHEVRON, Vector2(cx + lw * 0.5 + 0.8 * u, y + bs * 0.62), 1.5 * u, Color(UiStyle.BRONZE_HI, b))
	_countdown(cx, y + bs * 1.5, clampf(float(lesson_info.get("next_in", 0.0)) / GameActivity.AUTO_NEXT_S, 0.0, 1.0), b)


func lesson_next_line() -> String:
	var s := UiText.up_next(String(lesson_info.get("next_id", "")), String(lesson_info.get("id", "")))
	return "Next: %s" % s if s != "" else ""


## In the lane beside the touch controls, above the player's head.
func lesson_done_rect() -> Rect2:
	var sz := _lesson_done_size()
	var x := get_viewport_rect().size.x * 0.5 - sz.x * 0.5
	if lane.y > lane.x:
		x = clampf(x, lane.x, maxf(lane.x, lane.y - sz.x))
	return Rect2(Vector2(x, _done_y), sz)


func _lesson_done_size() -> Vector2:
	_measure()
	var u := _u
	var w := maxf(UiStyle.display_font(true, 3).get_string_size(String(lesson_info.get("title", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(6.4)).x,
		UiStyle.body_font(true).get_string_size(lesson_next_line(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(3.1)).x + 5.0 * u) + 4.0 * u
	return Vector2(w, 1.8 * u + _fs(UiStyle.T_LABEL) + 1.0 * u + _fs(6.4) * 0.92 + 1.0 * u + (_fs(3.1) * 1.5 + 2.0 * u if lesson_next_line() != "" else 0.6 * u))


func _lesson_done_top() -> float:
	var h := _lesson_done_size().y
	var top := _sr.position.y + _sr.size.y * 0.24
	if figure.has_area():
		top = minf(top, figure.position.y - h - 1.5 * _u)
	return maxf(top, _sr.position.y + 1.2 * _u)
