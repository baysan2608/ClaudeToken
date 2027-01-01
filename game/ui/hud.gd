class_name Hud
extends Control
## In-play HUD (read only, never takes input). Top corner on the stick side: one compact cluster with the active
## element, health, Focus, Balance and carried heat / water, and below it the only column for words: the objective banner
## that folds to a one-line reminder as soon as the fight starts, and toasts. Top centre: the locked rival. The middle of
## the screen stays free for the fight. Every fact is shown once. Also sparse outcome words, off-screen threat arrows, low-health and out-of-Focus
## warnings, an optional key strip (desktop, H) and the debug overlay (Settings > show debug).
##
## In a match it also carries the clock and the round pips under the rival's plate, in a trial the time against the next
## medal, in a lesson the step to do (LessonCard). Whatever is said while nobody can act (name plate, round calls, result)
## belongs to the MatchHud child; the gauges are away then (bars_visible).
##
## Everything is sized in interface millimetres (hud_unit) and drawn from UiArt's atlas in a few batches.

## Text sizes (mm). 2.5 mm = 15 pt on an iPhone.
const TEXT_MM := UiStyle.T_CAPTION
const LINE_MM := UiStyle.T_BODY
const TOAST_MM := 2.9
const BAR_MM := 1.5
## The objective banner: how long it stands when nothing happens, and its fade.
const BANNER_S := 2.5
const BANNER_FADE := 0.25
## How long a mastered challenge stays in the reminder.
const MASTERED_S := 4.0
const TOAST_S := 1.8
const FEED_S := 0.75
const LOW_HEALTH := 30.0
## Below this much Focus no charge or technique can start or be kept up for long.
const LOW_FOCUS := 15.0
const GLOW_STEPS := 7              # layers of the light round a gauge
const CLOCK_FREE_MM := 1.2         # what is said in the word column keeps this far from the trial's clock
const COMPACT_MM := 65.0           # a screen lower than this has no room for a heading on the lesson card
## Backing of every line of text over the scene: with the outline of UiStyle.text dark enough for 4.5:1 in front of a white sky.
const STRIP := Color(UiArt.SHADE, 0.66)
const CANCEL_FREE_MM := 4.0        # between a trial's clock and the technique's CANCEL zone
const STRIP_SOFT_MM := 4.4         # ... and how far it takes to fade
## Behind all gauges the picture itself is a little darker towards its upper edge, from side to side; what has letters gets
## an oval halo on top. Both are weak: the bars bring their own dark rim, the letters their outline.
const SKY := Color(UiArt.SHADE, 0.44)
const SKY_BELOW_MM := 11.0         # it reaches this far below the player's gauges
const HALO := Color(UiArt.SHADE, 0.48)
const FEED_A := 0.56
const CALM_S := 2.5                # free practice, nothing going on: the shade steps back, the gauges hardly
const CALM_GAUGES := 0.92
const CALM_SHADE := 0.6
const BALANCE_S := 1.2             # the balance bar stays this long after it is full again
const GAUGES_IN_S := 0.25          # gauges and controls come in together, from the edge of the screen ...
const GAUGES_OUT_S := 0.12         # ... and go
const GAUGES_SLIDE_MM := 5.0
## A gauge: an empty track that reads as "lost" against a near-black rim.
const TRACK_RIM := Color(0.012, 0.016, 0.024, 0.92)
const TRACK_LIP := Color(0.80, 0.84, 0.92, 0.20)       # the lower lip of the channel catches the light
const TRACK := Color(0.56, 0.61, 0.70, 0.30)
## Low-health vignette: width of each side band (fraction of the screen) and its colour.
## The edge warnings are a vignette: all four sides, fading towards the middle (see vignette()).
const EDGE_LOW := Color(0.20, 0.02, 0.015)   # dark madder: it darkens the edge, it does not haze it
const EDGE_PERFECT := Color(1.0, 0.88, 0.60)
## Attacks from further away than this get no arrow.
const THREAT_RANGE := 16.0
signal lesson_line_tapped            # the folded lesson card is asked for again

const KEYS: Array = [["WASD", "Move"], ["ARROWS", "Look"], ["J", "Attack"], ["K", "Guard"], ["SPACE", "Evade"],
	["L", "Technique"], ["1-4", "Element"], ["TAB", "Target"], ["ESC", "Pause"]]

var world: CombatWorld:
	set(v):
		world = v
		_lay_ok = false
var player_id := 1
var cam: CameraRig
var objective := ""
var challenge_text := "":
	set(v):
		if v != challenge_text and challenge_text != "" and v != "":
			_challenge_pop = 1.0
		if v != challenge_text and v.begins_with("✓"):
			_mastered_t = MASTERED_S
		if v != challenge_text:
			_challenge = UiText.parse_challenge(v)
			_lay_ok = false
		challenge_text = v
var show_debug := false
var debug_lines: PackedStringArray = []
var perf_text := ""
## The running scenario's definition (Scenarios.LIST entry). A new id shows the objective banner.
var scenario: Dictionary = {}:
	set(v):
		if String(v.get("id", "")) != String(scenario.get("id", "")):
			show_banner()
		scenario = v
		_lay_ok = false
var show_keys := false
## The touch controls, when there are any: the HUD keeps clear of them and mirrors with them.
var touch: TouchControls
## Set while the coach's card stands in the banner's place; `blocked_size` is its size.
var banner_blocked := false:
	set(v):
		banner_blocked = v
		_lay_ok = false
var blocked_size := Vector2.ZERO:
	set(v):
		blocked_size = v
		_lay_ok = false
## The running match, trial and lesson (docs/GAME_DESIGN.md, "For the HUD"), set every frame by GameActivity.
var match_info := {"active": false}
var trial_info := {"active": false}
var lesson_info := {"active": false}
var match_hud := MatchHud.new()
var lesson_card := LessonCard.new()
var _lesson_text := 1.0
var _lesson_card := lesson_card      # the two that take turns in it
var _answers_card := AnswersCard.new()
## Which words and keys the hints use: "touch", "keys" or "pad".
var device := "touch"
## Threat arrows on screen in the last frame.
var arrows_shown := 0

var _toast := "":
	set(v):
		_toast = v
		_lay_ok = false
var _toast_t := 0.0:
	set(v):
		_toast_t = v
		_lay_ok = false
var _flash := ""
var _flash_t := 0.0
static var _vignette: ImageTexture = null
var _feed := ""
var _feed_col := Color.WHITE
var _feed_t := 0.0
var _banner_t := 0.0:
	set(v):
		_banner_t = v
		_lay_ok = false
var _mastered_t := 0.0
var _challenge := {"done": false, "n": 0, "of": 0, "text": ""}    # challenge_text, parsed once when it changes
var _challenge_pop := 0.0
var _quiet := 0.0                 # 0..1: how far the gauges have stepped back
var _calm := 0.0
var _last_health := 100.0
var _time := 0.0
var _low_a := 0.0
var _nofocus_a := 0.0
var _turn_t := 0.0             # 1 .. 0 after turning the rival's matter: the Focus it paid lights up
var quiet := false             # the Quiet Hour and the open land: nothing to read, only the place
## The picture of a film while a great form is watched: this wide, by black bars of at most this share of the height each,
## that come in over FILM_IN_S.
const FILM_SHAPE := 2.39
const FILM_MOST := 0.09
const FILM_IN_S := 0.8
const LAND_IN_S := 0.9           # the open land's quiet words come and go
var _film := false
var _film_k := 0.0
var _land_line := ""
var _land_said := ""             # the line that is on the screen, also while it goes
var _land_control := -1          # TouchControls.HL_NONE
var _land_a := 0.0
var _gauge_a := 0.0            # the player's gauges as far as they are in, before easing
var _rest_a := 0.0             # the rival's, the clock and the words: once the top of the screen is free
var _balance_t := {}           # per actor id: s the balance bar still stands
var _balance_a := {}           # ... and how much of it is there
# Health shown by the trailing segment of each bar (recent damage), per actor id.
var _trail := {}
var _reduced := false
# This frame's layout, worked out once (_layout) by the first thing that asks and dropped by _process or by a change of
# what is on show. Everything below reads it: drawing, the lock marker's label, the threat arrows, the coach.
var _lay_ok := false
var _u := 7.0
var _sr := Rect2()
var _vitals_r := Rect2()
var _rival_r := Rect2()
var _strip_r := Rect2()          # clock and rounds, or the trial's time, under the rival's plate
var _lesson_r := Rect2()
var _pointing := false           # this HUD has set the touch controls' highlight
var _column_w := 0.0
var _lane := Vector2.ZERO       # left and right end of the room beside the touch cluster
var _end := 0.0                 # bottom of the word column above the toast
var _cards: Array[Rect2] = []
# Places an arrow may take, best first: [turn in radians, distance as a fraction of the ellipse].
static var _arrow_tries: Array[Vector2] = []


func _init() -> void:
	match_hud.name = "MatchHud"
	add_child(match_hud)          # freed with the HUD, also one that never came into the tree


func _ready() -> void:
	# Built while the game loads; both used to fall on the first guard, blow or warning of a fight (4 to 5 ms each).
	vignette()
	if _arrow_tries.is_empty():
		_list_arrow_tries()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# --- public API --------------------------------------------------------------------------------

## The camera's call: a great form is let loose (true), and it is over (false). `at_once` clears it with a new scenario.
func film(on: bool, at_once: bool = false) -> void:
	_film = on
	if at_once:
		_film_k = 1.0 if on else 0.0
	if touch != null:
		touch.film = on


func film_on() -> bool:
	return _film


## How high each bar is on a picture of `view`.
static func film_bar(view: Vector2) -> float:
	return clampf((view.y - view.x / FILM_SHAPE) * 0.5, 0.0, view.y * FILM_MOST)


## One quiet line at the foot of the picture (the open land's welcome), "" for none; the control it speaks of glows.
func land_line(text: String, control: int = -1) -> void:
	_land_line = text
	_land_control = control


func toast(text: String) -> void:
	_toast = text
	_toast_t = TOAST_S


## Outcome cue from the effects layer: "perfect", "evade", "lightning".
func flash(kind: String) -> void:
	_flash = kind
	_flash_t = 0.18
	match kind:
		"perfect":
			feedback("PERFECT", Color(1.0, 0.90, 0.62))
		"evade":
			feedback("EVADED", Color(UiStyle.INK, 0.9))


## One word above the fighter. Kept for outcomes that change what the player should do next.
func feedback(word: String, col: Color) -> void:
	_feed = word
	_feed_col = col
	_feed_t = FEED_S


## Shows the objective banner again (a new scenario, or leaving the title).
func show_banner() -> void:
	_banner_t = BANNER_S


## The objective in plain words (UiText), or the scenario's own line where there are none.
func objective_text() -> String:
	return UiText.objective(String(scenario.get("id", "")), objective)


## Duels name themselves, trials state their terms before they start and lessons have their card: only a drill needs the
## banner. A trial keeps the reminder.
func banner_visible() -> bool:
	return _banner_t > 0.0 and not banner_blocked and not _own_words() and not trial_info.active and not match_hud.telling()


func _own_words() -> bool:
	return quiet or match_info.active or lesson_info.active


## The gauges are up: always, except while a match is between rounds, a trial shows its terms or its result, a lesson says
## that it is done, or "Fight" and "Go" have the top of the screen.
func bars_visible() -> bool:
	return not quiet and not match_hud.telling() and not (match_info.active and (match_info.phase != "fight" or match_info.headline != "")) and not (trial_info.active and (trial_info.done or trial_info.wait > 0.0)) \
		and not (lesson_info.active and lesson_info.done)


## The player's own gauges are up as soon as the controls are: GameActivity.HANDS_S before anybody may act, with "Fight" or
## "Go" still to be said in the middle.
func gauges_up() -> bool:
	if bars_visible():
		return true
	if match_hud.telling():
		return false
	if match_info.active:
		return match_info.phase == "fight" or match_info.phase == "intro" \
			and float(match_info.phase_time) > (DuelMatch.INTRO_S if int(match_info.round) == 1 else DuelMatch.ROUND_INTRO_S) - GameActivity.HANDS_S
	return trial_info.active and not trial_info.done and float(trial_info.wait) > 0.0 and float(trial_info.wait) < GameActivity.HANDS_S


## The state of play for this frame.
func show_activity(m: Dictionary, t: Dictionary, l: Dictionary, dt: float) -> void:
	match_info = m
	trial_info = t
	lesson_info = l
	lesson_card = _answers_card if l.has("places") else _lesson_card
	lesson_card.device = device
	lesson_card.update(l, dt)
	_layout()
	match_hud.lane = _lane
	match_hud.figure = fighter_rect()
	match_hud.device = device
	match_hud.touch = touch
	match_hud.show_state(m, t, l, dt)
	var real := dt / maxf(Engine.time_scale, 0.01)
	_gauge_a = move_toward(_gauge_a, 1.0, real / GAUGES_IN_S) if gauges_up() else move_toward(_gauge_a, 0.0, real / GAUGES_OUT_S)
	_rest_a = move_toward(_rest_a, 1.0, real / GAUGES_IN_S) if bars_visible() else move_toward(_rest_a, 0.0, real / GAUGES_OUT_S)
	if _still():
		_gauge_a = 1.0 if gauges_up() else 0.0
		_rest_a = 1.0 if bars_visible() else 0.0
	_point()
	_lay_ok = false


## The control the current lesson step needs glows; while the wrong element is in hand, the right element's chip.
func _point() -> void:
	if touch == null:
		return
	var want := TouchControls.HL_NONE
	if lesson_card.visible() and not lesson_card.ticked():
		var steps: Array = UiText.LESSON_CONTROLS.get(String(lesson_info.id), [])
		if int(lesson_info.step) < steps.size():
			var q: Array = steps[lesson_info.step]
			var p := world.get_actor(player_id) if world else null
			want = q[0] if int(q[1]) < 0 or p == null or p.element == int(q[1]) else TouchLayout.Id.ELEM_0 + int(q[1])
	if _land_line != "" and not _film:
		want = _land_control
	if want != TouchControls.HL_NONE or _pointing:
		touch.highlight = want
	_pointing = want != TouchControls.HL_NONE


## This tick's simulation events (after the effects layer has handled them).
func observe(events: Array[Dictionary]) -> void:
	PlayerInputHub.note_blow(events, player_id)
	for e in events:
		var mine: bool = e.get("actor", -1) == player_id
		match String(e.type):
			"perfect_deflect":
				if mine and e.get("verb", "") in ["redirect", "water_return", "wind"]:
					feedback("SENT BACK", Color(1.0, 0.90, 0.62))
			"turned":
				if mine:
					_turn_t = 1.0            # the Focus bar shows what it paid
					if e.get("verb", "") == "catch":
						feedback("CAUGHT", Color(1.0, 0.90, 0.62))
			"deflect":
				if mine and e.get("verb", "") != "lash":
					feedback("DEFLECTED", UiStyle.INK)
			"lightning_redirect":
				if mine:
					feedback("RETURNED", Color(0.80, 0.88, 1.0))
			"stagger":
				if e.get("kind", "") == "guard_break":
					feedback("GUARD BROKEN", UiStyle.DANGER if mine else UiStyle.INK)
			"hit":
				if e.get("attacker", -1) == player_id and e.get("result", "") == "knockdown":
					feedback("KNOCKDOWN", UiStyle.INK)


## Viewport units per interface millimetre. Real density on a device (or a pinned DPI); on a desktop it follows the window.
static func hud_unit(vp: Viewport) -> float:
	if vp == null:
		return 7.0
	if OS.has_feature("mobile") or UiScale.dpi_override > 0.0:
		return UiScale.ui_unit(vp)
	return vp.get_visible_rect().size.y * 0.0092


## Everything on this layer that can be touched. True = the event is used up here. The touch controls hand over every event
## before they look at it themselves (TouchControls.first_look); without them it comes from the tree.
func tapped(e: InputEvent) -> bool:
	if not is_visible_in_tree():
		return false
	if match_hud.offered(e):
		return true
	if bars_visible() and lesson_card.tapped(e, _lesson_r, _u):
		lesson_line_tapped.emit()
		return e is InputEventMouseButton
	return false


func _input(e: InputEvent) -> void:
	if (e is InputEventMouseButton or e is InputEventScreenTouch) and bars_visible() and is_visible_in_tree() and lesson_card.tapped(e, _lesson_r, _u):
		lesson_line_tapped.emit()
		if e is InputEventMouseButton:
			get_viewport().set_input_as_handled()


# --- per frame ---------------------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode == KEY_H:
		show_keys = not show_keys


func _process(dt: float) -> void:
	_time += dt
	_lay_ok = false
	_toast_t = maxf(0.0, _toast_t - dt)
	_flash_t = maxf(0.0, _flash_t - dt)
	_feed_t = maxf(0.0, _feed_t - dt)
	_turn_t = maxf(0.0, _turn_t - dt / 0.7)
	_challenge_pop = maxf(0.0, _challenge_pop - dt * 0.8)
	var real := dt / maxf(Engine.time_scale, 0.01)
	_film_k = move_toward(_film_k, 1.0 if _film else 0.0, real / FILM_IN_S)
	# A new line waits until the one before has gone.
	var same := _land_line == _land_said
	_land_a = move_toward(_land_a, 1.0 if same and _land_line != "" and not _film else 0.0, real / LAND_IN_S)
	if not same and _land_a <= 0.0:
		_land_said = _land_line
	var p := world.get_actor(player_id) if world else null
	if not banner_blocked:
		if _banner_t > 0.0 and p != null and _engaged(p):
			# The fight is on: fold now, or never unfold when it had not appeared yet.
			_banner_t = minf(_banner_t, BANNER_FADE) if _banner_t < BANNER_S - BANNER_FADE else 0.0
		if _banner_t <= 0.0:
			_mastered_t = maxf(0.0, _mastered_t - dt)
		_banner_t = maxf(0.0, _banner_t - dt)
	_reduced = GameSettings.current().reduced_motion
	if p:
		var busy := p.action != null or p.stun > 0.0 or p.health < _last_health - 0.01 or p.focus < 99.0 or p.heat_reserve > 0.0 or p.health < Sim.HEALTH_MAX - 0.5
		_last_health = p.health
		_calm = 0.0 if busy or match_info.active or trial_info.active or lesson_info.active or not bars_visible() else _calm + dt
		_low_a = move_toward(_low_a, 1.0 if p.health > 0.0 and p.health <= LOW_HEALTH else 0.0, dt * 3.0)
		_nofocus_a = move_toward(_nofocus_a, 1.0 if p.focus < LOW_FOCUS else 0.0, dt * 5.0)
		_follow(p, dt)
		_note_balance(p, dt)
		var t := world.get_actor(p.lock_target)
		if t:
			_follow(t, dt)
			_note_balance(t, dt)
	_quiet = lerpf(_quiet, 1.0 if _calm > CALM_S else 0.0, 1.0 - exp(-6.0 * dt))
	if touch != null:
		# A tall card on a small phone may reach down to where the idle stick is sketched: the sketch steps down.
		_layout()
		var low := _end if banner_blocked or banner_visible() or _lesson_r.has_area() else 0.0
		if _toast_t > 0.0:
			low = maxf(low, toast_rect().end.y)
		touch.ghost_top = low + 0.8 * _u if low > 0.0 else 0.0
		touch.ghost_veiled = lesson_info.get("bare", false) or lesson_info.active and lesson_info.done      # the prologue is one button
	queue_redraw()                   # (_draw() uses the places worked out here, and ends them)


## The player strikes, guards or uses a technique, or an attack is on its way: no time for a card.
func _engaged(p: ActorState) -> bool:
	if p.action != null and p.action.id != "evade" and p.action.id != "air_dash":
		return true
	return threatened()


## True while any attack is on its way to the player.
func threatened() -> bool:
	var p := world.get_actor(player_id) if world else null
	if p == null:
		return false
	for b in world.bodies:
		if is_threat(b, p):
			return true
	return false


## An attack by someone else that is live and coming closer.
func is_threat(b: MatBody, p: ActorState) -> bool:
	if not b.alive or b.attack_id == 0 or b.attack_owner == p.id:
		return false
	var to := p.chest() - b.pos
	return to.length() <= THREAT_RANGE and (b.form == Sim.Form.WAVE or b.vel.dot(to) > 0.0)


## The trailing segment waits, then drains to the real value; healing snaps.
func _follow(a: ActorState, dt: float) -> void:
	var v: float = _trail.get(a.id, a.health)
	_trail[a.id] = a.health if a.health >= v or _reduced else move_toward(v, a.health, dt * maxf(14.0, (v - a.health) * 2.2))


func _fs(mm: float) -> int:
	return UiStyle.type_px(mm, _u)


## 0..1 slow pulse; steady with reduced motion.
func _pulse(rate: float) -> float:
	return 0.75 if _reduced else 0.5 + 0.5 * sin(_time * rate)


func _ease(x: float) -> float:
	return 1.0 if _reduced and x > 0.0 else clampf(x, 0.0, 1.0)


# --- drawing -----------------------------------------------------------------------------------

func _draw() -> void:
	if world == null:
		return
	var p := world.get_actor(player_id)
	if p == null:
		return
	if _film_k > 0.0:
		_draw_film()
	if _land_a > 0.0:
		_draw_land_line()
	if _gauge_a <= 0.0 and _rest_a <= 0.0 and not bars_visible():
		return
	_layout()
	_draw_all(p)
	_lay_ok = false                  # whoever asks after this frame gets them worked out anew


## The bars slide in from above and below; with reduced motion they only darken into their places.
func _draw_film() -> void:
	var view := get_viewport_rect().size
	var h := film_bar(view)
	if h <= 0.0:
		return
	var out := h * (1.0 if _still() else ease(_film_k, -2.0))
	var black := Color(0, 0, 0, _film_k if _still() else 1.0)
	draw_rect(Rect2(0, 0, view.x, out), black)
	draw_rect(Rect2(0, view.y - out, view.x, out), black)


## The room for the open land's words: at the foot, as near the middle as the thumbs' controls that reach down there allow.
func land_rect() -> Rect2:
	var u := hud_unit(get_viewport())
	var view := get_viewport_rect().size
	var fs := UiStyle.type_px(UiStyle.T_BODY, u)
	var font := UiStyle.body_font(true)
	var foot := view.y - film_bar(view) * _film_k - 3.2 * u
	var left := view.x * 0.12
	var right := view.x * 0.88
	if _touch_there():
		var l := touch.get_layout()
		var reach := foot - font.get_height(fs) * 3.0
		var spots: Array[Vector3] = [Vector3(l.stick_ghost.x, l.stick_ghost.y, l.stick_radius * 1.1)]
		for id in TouchLayout.COUNT:
			if id != TouchLayout.Id.CANCEL and id != TouchLayout.Id.PAUSE:
				spots.append(Vector3(l.centers[id].x, l.centers[id].y, l.radii[id]))
		for c in spots:
			if c.y + c.z < reach:
				continue
			if c.x < view.x * 0.5:
				left = maxf(left, c.x + c.z + 2.0 * u)
			else:
				right = minf(right, c.x - c.z - 2.0 * u)
	var w := minf(right - left, 88.0 * u)
	var high := font.get_multiline_string_size(_land_said, HORIZONTAL_ALIGNMENT_CENTER, w, fs).y
	return Rect2(clampf((view.x - w) * 0.5, left, right - w), foot - high, w, high)


func _draw_land_line() -> void:
	var u := hud_unit(get_viewport())
	var r := land_rect()
	var fs := UiStyle.type_px(UiStyle.T_BODY, u)
	var font := UiStyle.body_font(true)
	var at := r.position + Vector2(0, font.get_ascent(fs))
	UiArt.plate(self, r.grow(1.2 * u), 0.46 * _land_a)
	draw_multiline_string_outline(font, at, _land_said, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, -1, int(0.5 * u), Color(0, 0, 0, 0.45 * _land_a))
	draw_multiline_string(font, at, _land_said, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, -1, Color(UiStyle.INK, 0.95 * _land_a))


func _draw_all(p: ActorState) -> void:
	var u := _u
	var on := bars_visible()
	if on and lesson_info.get("bare", false):       # the prologue: words and one button, no gauges to read
		_lesson(u)
		return
	if on:
		_edges(p)      # first, so it lies under the cluster; the touch controls are a layer above
	UiArt.sky(self, sky_rect(), SKY.a * maxf(_gauge_a, _rest_a) * lerpf(1.0, CALM_SHADE, _quiet))
	draw_set_transform(Vector2((1.0 if mirrored() else -1.0) * (1.0 - ease(_gauge_a, 0.35)) * GAUGES_SLIDE_MM * u, 0.0))
	var below := _vitals(p, _vitals_r, _gauge_a)
	draw_set_transform(Vector2.ZERO)
	if _rest_a > 0.0:
		_top_shade(p, _rest_a)
		_rival(world.get_actor(p.lock_target), _rest_a)
		if match_info.active:
			_match_strip(_strip_r, _rest_a)
		elif trial_info.active:
			_trial_strip(_strip_r, _rest_a)
	if not on:
		return
	if _lesson_r.has_area():
		_lesson(u)
	elif banner_visible():
		_banner()
	elif not banner_blocked:
		_reminder(below)
	_toast_card()
	below = column_end()
	_feedback(p)
	_threat_arrows()
	if show_keys:
		_key_strip()
	if show_debug:
		_debug_overlay(_sr.position.x + 2.4 * u, below)


func _lesson_size() -> Vector2:
	if lesson_card.folded():
		return lesson_card.line_size(_column_w, _u)
	var w := lesson_card.width(card_width(), _u)
	return Vector2(w, lesson_card.height(w, _u))


func _lesson(u: float) -> void:
	if not _lesson_r.has_area():
		return
	if lesson_card.folded():
		_strip(_lesson_r, 1.0)
		UiStyle.with_text(_lesson_text, lesson_card.draw_line.bind(self, _lesson_r, u))
	else:
		_card(_lesson_r, 1.0)
		UiStyle.with_text(_lesson_text, lesson_card.draw.bind(self, _lesson_r, u))


# --- places ----------------------------------------------------------------------------------------

## The touch layout is in the player's hands, also while the controls are away for a moment: nothing the HUD says may move
## when they come.
func _touch_there() -> bool:
	return touch != null and (touch.visible or touch.in_use)


## The HUD mirrors with a left-handed touch layout: its corner is always the stick side.
func mirrored() -> bool:
	return _touch_there() and touch.get_layout().left_handed


## Works out this frame's places once. The steps build on each other, so the order matters.
func _layout() -> void:
	if _lay_ok:
		return
	_lay_ok = true
	_u = hud_unit(get_viewport())
	_sr = UiScale.safe_rect(get_viewport())
	_vitals_r = _place_vitals()
	_column_w = _measure_column()
	_rival_r = _place_rival()
	_cards.clear()
	_cards.append(_vitals_r)
	var p := world.get_actor(player_id) if world else null
	if p != null and world.get_actor(p.lock_target) != null:
		_cards.append(_rival_r)
	_strip_r = _place_strip(p != null and world.get_actor(p.lock_target) != null)
	if _strip_r.has_area():
		_cards.append(_strip_r)
	_end = column_top()
	_lesson_r = Rect2()
	if lesson_card.visible():
		if p != null and warning(p) != "":
			_cards.append(warning_rect(p))
			_end = _cards[-1].end.y + 0.3 * _u
		lesson_card.open_list = _sr.size.y > 100.0 * _u
		lesson_card.compact = _sr.size.y < lesson_card.low_mm(COMPACT_MM) * _u
		# The largest text that keeps the card off the fighter.
		_lesson_text = UiStyle.text_scale
		while true:
			var ls: Vector2 = UiStyle.with_text(_lesson_text, _lesson_size)
			_lesson_r = Rect2(Vector2(column_x(ls.x), _end), ls)
			if _lesson_text <= 1.0 or not _lesson_r.grow(0.4 * _u).intersects(fighter_rect()) and _lesson_r.end.y < _sr.end.y:
				break
			_lesson_text = UiStyle.text_below(_lesson_text)
		_cards.append(_lesson_r)
		_end = _lesson_r.end.y
	elif banner_blocked:
		_cards.append(Rect2(Vector2(column_x(blocked_size.x), _end), blocked_size))
		_end += blocked_size.y
	elif banner_visible():
		_cards.append(banner_rect())
		_end = _cards[-1].end.y
	else:
		if p != null and warning(p) != "":
			_cards.append(warning_rect(p))
			_end = _cards[-1].end.y + 0.3 * _u
		var rr := reminder_rect(_end)
		if rr.has_area():
			_cards.append(rr)
			_end = rr.end.y + 0.8 * _u
	if _toast_t > 0.0:
		_cards.append(toast_rect())


## Medallion and gauges.
func vitals_rect() -> Rect2:
	_layout()
	return _vitals_r


func _place_vitals() -> Rect2:
	var w := (13.9 + clampf(_sr.size.x * 0.5 / _u - 36.0, 19.0, 30.0)) * _u
	var x := _sr.end.x - 2.4 * _u - w if mirrored() else _sr.position.x + 2.4 * _u
	return Rect2(x, _sr.position.y + 2.2 * _u, w, 9.4 * _u)


func column_top() -> float:
	return vitals_rect().end.y + 0.9 * _u


## Widest a card in the word column may be: from the corner to the touch cluster (or the middle of the screen).
func column_width() -> float:
	_layout()
	return _column_w


func _measure_column() -> float:
	var edge := _sr.position.x + 2.4 * _u
	var limit := _sr.get_center().x - 2.0 * _u
	if _touch_there():
		var x := touch.get_layout().inner_edge()
		limit = (_sr.position.x + _sr.end.x - x if mirrored() else x) - 1.6 * _u
	_lane = Vector2(edge, limit)
	if not _touch_there():
		_lane = Vector2.ZERO
	elif mirrored():
		_lane = Vector2(_sr.position.x + _sr.end.x - limit, _sr.position.x + _sr.end.x - edge)
	return clampf(limit - edge, 40.0 * _u, 80.0 * _u)


## Bottom of what stands in the word column above the toast.
func column_end() -> float:
	_layout()
	return _end


## Every rect in use by the HUD right now. The lock marker's label and the threat arrows keep clear of them.
func cards() -> Array[Rect2]:
	_layout()
	return _cards


## True when `r` lies inside the safe area and touches no card, no touch control and not the stick or cancel zone in use.
func is_clear(r: Rect2, taken: Array[Rect2] = cards()) -> bool:
	if not _sr.encloses(r):
		return false
	for c in taken:
		if c.intersects(r):
			return false
	if _touch_there():
		var l := touch.get_layout()
		for i in TouchLayout.Id.CANCEL:
			var c := l.centers[i]
			if c.clamp(r.position, r.end).distance_to(c) < l.radii[i]:
				return false
		for q: Array in touch.live_shapes():
			var c: Vector2 = q[0]
			if c.clamp(r.position, r.end).distance_to(c) < q[1]:
				return false
	return true


## Widest an opaque card may be: short of the middle of the screen, where the rival stands.
func card_width() -> float:
	return minf(column_width(), clampf(_sr.size.x * 0.5 - 3.0 * _u, 44.0 * _u, 66.0 * _u))


## Left edge of a column card of width `w`.
func column_x(w: float) -> float:
	var vr := vitals_rect()
	return vr.end.x - w if mirrored() else vr.position.x


## Rival plate: centred, and no wider than the gap between the vitals and whatever control reaches up beside it.
func rival_rect() -> Rect2:
	_layout()
	return _rival_r


func _place_rival() -> Rect2:
	var vr := _vitals_r
	var u := _u
	var cx := _sr.get_center().x
	var top := _sr.position.y + 1.2 * u
	var h := 7.4 * u
	var half := 21.0 * u
	half = minf(half, (vr.position.x - cx if mirrored() else cx - vr.end.x) - 2.8 * u)
	if _touch_there():
		var l := touch.get_layout()
		for i in TouchLayout.Id.CANCEL:
			if l.centers[i].y - l.radii[i] < top + h:
				half = minf(half, absf(l.centers[i].x - cx) - l.radii[i] - 1.2 * u)
	if half < 12.0 * u:
		# No room at the centre (test panel docked, narrow window): use the gap beside the vitals instead.
		var lo := _sr.position.x if mirrored() else vr.end.x + 2.8 * u
		var hi := vr.position.x - 2.8 * u if mirrored() else _sr.end.x
		if _touch_there():
			var l := touch.get_layout()
			for i in TouchLayout.Id.CANCEL:
				if l.centers[i].y - l.radii[i] < top + h:
					if mirrored():
						lo = maxf(lo, l.centers[i].x + l.radii[i] + 1.2 * u)
					else:
						hi = minf(hi, l.centers[i].x - l.radii[i] - 1.2 * u)
		half = maxf(half, minf(21.0 * u, (hi - lo) * 0.5))
		cx = (lo + hi) * 0.5
	return Rect2(cx - half, top, half * 2.0, h)


## Under the rival's plate, or in its place while nobody is locked.
func _place_strip(plate: bool) -> Rect2:
	if not match_info.active and not trial_info.active:
		return Rect2()
	var u := _u
	var sz := Vector2(25.0, 4.0) * u if match_info.active else Vector2(27.0, 5.4) * u
	sz.x = minf(sz.x, _rival_r.size.x)
	var r := Rect2(Vector2(_rival_r.get_center().x - sz.x * 0.5, _rival_r.end.y + 0.8 * u if plate else _rival_r.position.y), sz)
	if trial_info.active and _touch_there():
		# The zone that aborts a technique comes up out there: the clock and the medal stand well away from it from the start, as far as the vitals let them.
		var l := touch.get_layout()
		var c := l.centers[TouchLayout.Id.CANCEL]
		var far := l.radii[TouchLayout.Id.CANCEL] + CANCEL_FREE_MM * u
		if c.y - far < r.end.y and c.y + far > r.position.y:
			var lo := _sr.position.x if mirrored() else _vitals_r.end.x + 1.2 * u
			var hi := _vitals_r.position.x - 1.2 * u if mirrored() else _sr.end.x
			if c.x > r.get_center().x:
				hi = minf(hi, c.x - far)
			else:
				lo = maxf(lo, c.x + far)
			r.size.x = clampf(hi - lo, 18.0 * u, r.size.x)
			r.position.x = clampf(r.position.x, minf(lo, hi - r.size.x), maxf(lo, hi - r.size.x))
	return r


# --- parts ------------------------------------------------------------------------------------------

func _card(r: Rect2, a: float) -> void:
	UiBox.make(Color(0.115, 0.12, 0.138, 0.86 * a), Color(0.055, 0.06, 0.072, 0.86 * a), Color(UiStyle.BRONZE, 0.95 * a),
		maxf(1.0, 0.16 * _u), 2.0 * _u, 0, 0).draw(get_canvas_item(), r)


## Backing for a line of text; it starts to fade only past the last glyph (`r` is the text's extent).
func _strip(r: Rect2, a: float) -> void:
	UiArt.shade(self, r.grow_individual(0.6 * _u, 0, 0.6 * _u, 0), STRIP.a * a, STRIP_SOFT_MM * _u)


## A gauge: a channel cut into the shade, shadowed under its upper lip, and in it the fill, lit along its upper third.
func _bar(r: Rect2, frac: float, trail: float, col: Color, a: float) -> void:
	var b := maxf(1.0, 0.24 * _u)
	var rim := r.grow(b)
	UiArt.bar(self, Rect2(rim.position + Vector2(0, b * 0.55), rim.size), Color(TRACK_LIP, TRACK_LIP.a * a))
	UiArt.bar(self, rim, Color(TRACK_RIM, TRACK_RIM.a * a))
	UiArt.bar(self, r, Color(TRACK, TRACK.a * a), UiArt.BAR_TRACK)
	if trail > frac + 0.002:
		UiArt.bar(self, Rect2(r.position, Vector2(r.size.x * clampf(trail, 0.0, 1.0), r.size.y)), Color(0.93, 0.42, 0.28, 0.85 * a), UiArt.BAR_FILL)
	UiArt.bar(self, Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), Color(col.r * 1.12, col.g * 1.12, col.b * 1.12, a), UiArt.BAR_FILL)


## Where the picture is darker behind the gauges.
func sky_rect() -> Rect2:
	return Rect2(0.0, 0.0, get_viewport_rect().size.x, _vitals_r.end.y + SKY_BELOW_MM * _u)


## How dark the sky() is at height `y`.
func sky_a(y: float) -> float:
	return SKY.a * (1.0 - smoothstep(0.0, sky_rect().end.y, y))


## One halo for all that stands top middle: name, bars, rounds or the trial's time.
func _top_shade(p: ActorState, a: float) -> void:
	var r := _strip_r
	if world.get_actor(p.lock_target) != null:
		r = _rival_r.merge(_strip_r) if _strip_r.has_area() else _rival_r
	if r.has_area():
		UiArt.halo(self, r.grow_individual(11.0 * _u, 8.0 * _u, 11.0 * _u, 8.0 * _u), HALO.a * a)


## The balance bar is there only while it says something: not full, just full again, or named by the lesson.
func _note_balance(a: ActorState, dt: float) -> void:
	var t: float = _balance_t.get(a.id, 0.0)
	t = BALANCE_S if a.balance < Sim.BALANCE_MAX - 0.5 or gauge() == "balance" else maxf(0.0, t - dt)
	_balance_t[a.id] = t
	var now: float = _balance_a.get(a.id, 0.0)
	_balance_a[a.id] = (1.0 if t > 0.0 else 0.0) if _still() else move_toward(now, 1.0 if t > 0.0 else 0.0, dt * (8.0 if t > 0.0 else 3.0))


func _still() -> bool:
	return GameSettings.current().reduced_motion


## Medallion (element, carried heat / water around it) with the three gauges. Returns the y below the cluster.
func _vitals(p: ActorState, vr: Rect2, come: float) -> float:
	var u := _u
	var o := vr.position
	var a := lerpf(1.0, CALM_GAUGES, _quiet) * come
	var col := UiStyle.element_color(p.element)
	var r := 4.7 * u
	var c := o + Vector2(r, r)
	UiArt.round_part(self, UiArt.DISC, c, r, Color(1, 1, 1, a))
	UiArt.matter(self, p.element, c, r * 0.925, 0.86, a)
	UiStyle.draw_glyph(self, p.element, c, r * 0.46, Color(UiStyle.INK, a), 0.5)
	# What the fighter carries fills the medallion's rim: heat drawn from lava, or the waterskin.
	var frac := 0.0
	if p.heat_reserve > 1.0:
		frac = p.heat_reserve / Sim.RESERVE_MAX
		col = UiStyle.HEAT
	elif p.element == Sim.Element.WATER:
		frac = p.water_carried / 6.0
	if frac > 0.0:
		draw_arc(c, r * 0.80, -PI * 0.5, PI * 1.5, 40, Color(0, 0, 0, 0.45 * a), 0.85 * u, true)
		if frac > 0.01:
			draw_arc(c, r * 0.80, -PI * 0.5, -PI * 0.5 + TAU * minf(frac, 1.0), 40, Color(col, a), 0.62 * u, true)

	var x := o.x + r * 2.0 + 2.6 * u
	var bx := x + 1.9 * u
	var w := vr.end.x - bx
	var hy := o.y + 0.9 * u
	if gauge() == "focus":
		_gauge_glow(Rect2(bx, hy + 3.5 * u, w * 0.80, 0.95 * u), Vector2(x, hy + 3.5 * u + 0.475 * u), UiStyle.FOCUS)
	var hcol := UiStyle.HEALTH.lerp(UiStyle.DANGER, _low_a)
	var beat := _low_a * _pulse(7.0)
	var ha := maxf(a, _low_a * come)
	_icon(UiStyle.Glyph.HEALTH, Vector2(x, hy + BAR_MM * u * 0.5), (1.12 + 0.18 * beat) * u, Color(hcol, ha))
	_bar(Rect2(bx, hy, w, BAR_MM * u), p.health / Sim.HEALTH_MAX, float(_trail.get(p.id, p.health)) / Sim.HEALTH_MAX, hcol, ha)
	# Focus: quarter marks make "enough for one more" readable at a glance.
	var fy := hy + 3.5 * u
	var fh := 0.95 * u
	var fw := w * 0.80
	var fa := maxf(maxf(a, _nofocus_a * come), _turn_t * come)
	var fcol := UiStyle.FOCUS.lerp(Color(1.0, 0.55, 0.30), _nofocus_a * _pulse(9.0)).lerp(Color(1.0, 0.96, 0.80), _turn_t)
	if _turn_t > 0.0:
		UiArt.fill(self, Rect2(bx - 0.3 * u, fy - 0.3 * u, fw + 0.6 * u, fh + 0.6 * u), Color(1.0, 0.90, 0.62, 0.55 * _turn_t))
	_icon(UiStyle.Glyph.FOCUS, Vector2(x, fy + fh * 0.5), 1.10 * u, Color(fcol, fa))
	_bar(Rect2(bx, fy, fw, fh), p.focus / Sim.FOCUS_MAX, 0.0, fcol, fa)
	for k in range(1, 4):
		UiArt.fill(self, Rect2(bx + fw * 0.25 * k, fy, maxf(1.0, 0.18 * u), fh), Color(0.03, 0.035, 0.045, 0.75 * fa))
	var by := fy + 2.8 * u
	var bh := 0.62 * u
	var bfrac := p.balance / Sim.BALANCE_MAX
	var shaky := bfrac < 0.35
	var bcol := UiStyle.WARN if shaky else UiStyle.BALANCE
	var ba: float = a * _balance_a.get(p.id, 0.0)
	if ba > 0.0:
		_icon(UiStyle.Glyph.BALANCE, Vector2(x, by + bh * 0.5), 1.05 * u, Color(bcol, ba))
		_bar(Rect2(bx, by, fw, bh), bfrac, 0.0, bcol, ba)

	var line := warning(p)
	if line == "" or not bars_visible():
		return column_top()
	var fs := _fs(TEXT_MM)
	var wr := warning_rect(p)
	_strip(wr, 1.0)
	UiStyle.text(self, UiStyle.display_font(true, 1), Vector2(wr.position.x + 1.2 * u, wr.position.y + fs * 0.98), line, fs,
		UiStyle.DANGER if p.health <= LOW_HEALTH else UiStyle.WARN)
	return wr.end.y + 0.3 * u


## The one warning that matters most now, "" when all is well. Health first: it is what ends the round, and little Focus
## still shows on its own gauge and around the technique dial.
func warning(p: ActorState) -> String:
	if p.health <= 0.0:
		return ""
	if p.health <= LOW_HEALTH:
		return "HEALTH LOW"
	if _nofocus_a > 0.3:
		return "OUT OF FOCUS" if p.focus < 3.0 else "LOW FOCUS"
	return ""


func warning_rect(p: ActorState) -> Rect2:
	var fs := _fs(TEXT_MM)
	var w := UiStyle.display_font(true, 1).get_string_size(warning(p), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2.4 * _u
	return _off_the_clock(Rect2(column_x(w), column_top() - 0.3 * _u, w, fs * 1.32))


func _icon(id: int, c: Vector2, r: float, col: Color) -> void:
	UiStyle.draw_glyph(self, id, c, r, col, 0.55)


func _rival(t: ActorState, a: float) -> void:
	if t == null:
		return
	var u := _u
	var rr := rival_rect()
	var cx := rr.get_center().x
	var fs := _fs(TEXT_MM)
	var font := UiStyle.display_font(true, 2)
	var nm := t.name.to_upper()
	var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var gw := 0.0 if t.is_dummy else 3.4 * u
	var x := cx - (tw + gw) * 0.5
	if not t.is_dummy:
		_icon(t.element, Vector2(x + 1.2 * u, rr.position.y + fs * 0.44), 1.3 * u, Color(UiStyle.element_color(t.element), a))
	UiStyle.text(self, font, Vector2(x + gw, rr.position.y + fs * 0.80), nm, fs, Color(UiStyle.INK, a))
	var hy := rr.position.y + 3.4 * u
	_bar(Rect2(rr.position.x, hy, rr.size.x, 1.35 * u), t.health / Sim.HEALTH_MAX, float(_trail.get(t.id, t.health)) / Sim.HEALTH_MAX, UiStyle.RIVAL_HEALTH, a)
	var bf := t.balance / Sim.BALANCE_MAX
	var bw := rr.size.x * 0.74
	if gauge() == "balance":
		_gauge_glow(Rect2(cx - bw * 0.5, hy + 2.3 * u, bw, 0.62 * u), Vector2.INF, UiStyle.BALANCE)
	var ba: float = 0.95 * a * _balance_a.get(t.id, 0.0)
	if ba > 0.0:
		_bar(Rect2(cx - bw * 0.5, hy + 2.3 * u, bw, 0.62 * u), bf, 0.0, UiStyle.WARN if bf < 0.35 else UiStyle.BALANCE, ba)


## The gauge the lesson step is about ("focus", "balance"), or "".
func gauge() -> String:
	if not lesson_info.active or lesson_info.done or int(lesson_info.step) >= lesson_info.steps.size():
		return ""
	return String(lesson_info.steps[lesson_info.step].get("gauge", ""))


## Light behind a gauge and its icon while a lesson speaks of it.
func _gauge_glow(r: Rect2, icon_at: Vector2, col: Color) -> void:
	var k := _pulse(4.2)
	var light := col.lightened(0.45)
	# In the bar's own slant, fainter with every step outwards; the nearest one is almost solid.
	for i in range(GLOW_STEPS, 0, -1):
		var g := lerpf(0.42, 1.5 + 0.35 * k, float(i - 1) / (GLOW_STEPS - 1)) * _u
		UiArt.bar(self, r.grow_individual(minf(g, 0.75 * _u), g, g, g), Color(light, lerpf(0.2, 0.03, float(i - 1) / (GLOW_STEPS - 1)) * (0.6 + 0.4 * k) if i > 1 else 0.6 + 0.35 * k))
	if icon_at.is_finite():
		UiArt.round_part(self, UiArt.GLOW, icon_at, 1.9 * _u, Color(light, 0.3 + 0.3 * k), 0.62)


## `n` diamonds from `at` onwards, `step` apart, the first `have` filled.
static func pips(ci: CanvasItem, at: Vector2, n: int, have: int, r: float, step: float, col: Color, a: float = 1.0) -> void:
	for i in n:
		var c := at + Vector2(step * i, 0)
		UiArt.glyph(ci, UiStyle.Glyph.DIAMOND_FILL, c, r * 1.35, Color(0.03, 0.035, 0.045, 0.55 * a))
		UiArt.glyph(ci, UiStyle.Glyph.DIAMOND_FILL if i < have else UiStyle.Glyph.DIAMOND, c, r, Color(col if i < have else UiStyle.INK, a if i < have else 0.75 * a))


## Rounds taken left and right of the clock: yours on the left, theirs on the right. The clock warns in its last ten seconds.
func _match_strip(r: Rect2, a: float) -> void:
	var u := _u
	var c := r.get_center()
	var left: float = match_info.time_left
	var late := left <= 10.0
	var n := int(match_info.rounds_to_win)
	pips(self, c + Vector2(-5.8 * u, 0), n, match_info.wins_player, 1.25 * u, -3.0 * u, UiStyle.BRONZE_HI, a)
	pips(self, c + Vector2(5.8 * u, 0), n, match_info.wins_rival, 1.25 * u, 3.0 * u, UiStyle.RIVAL_HEALTH, a)
	var fs := _fs(3.3)
	# Pulses by being drawn larger: another type size would mean another set of glyphs, made in the middle of the fight.
	draw_set_transform(c, 0.0, Vector2.ONE * (1.0 + 0.106 * _pulse(6.3) if late else 1.0))
	UiStyle.text(self, UiStyle.display_font(true, 0), Vector2(-6.0 * u, fs * 0.35), "%d" % ceili(left), fs, Color(UiStyle.WARN if late else UiStyle.INK, a), HORIZONTAL_ALIGNMENT_CENTER, 12.0 * u)
	draw_set_transform(Vector2.ZERO)


## The trial's clock, the medal it is still good for and how much of that is left.
func _trial_strip(r: Rect2, a: float) -> void:
	var u := _u
	var q := trial_standing(trial_info)
	var col: Color = MatchArt.MEDAL_COLORS[q.medal]
	var from := _clear_of_cancel(r.position.x, r)
	r = Rect2(from, r.position.y, _clear_of_cancel(r.end.x, r) - from, r.size.y)
	var y := r.position.y + 2.0 * u
	MatchArt.medal(self, q.medal, Vector2(r.position.x + 2.0 * u, y), 1.9 * u, a)
	var fs := _fs(3.3)
	var clock := UiStyle.display_font(true, 0)
	UiStyle.text(self, clock, Vector2(r.position.x + 4.8 * u, y + fs * 0.35), "%.1f" % trial_info.time, fs, Color(UiStyle.INK, a))
	var cs := _fs(TEXT_MM)
	var right := r.end.x - 0.4 * u
	var limit := "%s %d" % [String(q.medal).to_upper(), int(q.limit)] if q.limit > 0.0 else "BRONZE"
	var f := UiStyle.display_font(true, 1)
	from = r.position.x + 5.6 * u + clock.get_string_size("%.1f" % trial_info.time, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var free := right - f.get_string_size(limit, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x - from
	if free < 0.0 and q.limit > 0.0:
		# The medal beside the clock says which one it is.
		limit = "%d s" % int(q.limit)
		free = right - f.get_string_size(limit, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x - from
	# Where the smallest phone leaves no room for that either, the clock stays and the words come back with the finger's lift.
	var la := a * clampf(1.0 + free / (0.8 * u), 0.0, 1.0)
	if la > 0.0:
		UiStyle.text(self, f, Vector2(r.position.x, y + cs * 0.35), limit, cs, Color(col.lightened(0.15), la), HORIZONTAL_ALIGNMENT_RIGHT, right - r.position.x)
	_bar(Rect2(r.position.x + 0.4 * u, r.position.y + 4.3 * u, right - r.position.x - 0.4 * u, 0.7 * u), q.left, 0.0, col, a)


## While the technique's CANCEL zone is up and reaches into the strip `r`, what is at that end of it moves out of its way: `x`, its right end or its left.
func _clear_of_cancel(x: float, r: Rect2) -> float:
	if not _touch_there():
		return x
	for q: Array in touch.live_shapes():
		var c: Vector2 = q[0]
		if c.is_equal_approx(touch.get_layout().centers[TouchLayout.Id.CANCEL]) and absf(c.y - r.get_center().y) < q[1] + r.size.y * 0.5 and (c.x > r.get_center().x) == (x > r.get_center().x):
			var away: float = q[1] + 1.6 * _u
			x = lerpf(x, minf(x, c.x - away) if x > r.get_center().x else maxf(x, c.x + away), smoothstep(0.0, 0.6, touch.cancel_alpha()))
	return x


## {medal: what the trial's time is still good for, limit: seconds it takes (0: none), left: share of that stretch not used up}.
static func trial_standing(t: Dictionary) -> Dictionary:
	var from := 0.0
	for m: String in ["gold", "silver"]:
		var limit: float = t[m]
		if float(t.time) <= limit:
			return {"medal": m, "limit": limit, "left": (limit - float(t.time)) / maxf(limit - from, 0.01)}
		from = limit
	return {"medal": "bronze", "limit": 0.0, "left": 1.0}


## Where the objective banner stands: short of the middle of the screen, because the rival is already coming.
func banner_rect() -> Rect2:
	var top := column_top()
	var width := card_width()
	var line := objective_text()
	var th := UiStyle.body_font().get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, width - 5.0 * _u, _fs(LINE_MM)).y if line != "" else 0.0
	var head := _fs(UiStyle.T_HEAD * 0.92) * 1.12 if scenario.has("title") else 0.0
	return Rect2(column_x(width), top, width, head + th + 2.6 * _u)


## Scenario name and objective at the head of the word column; folds away after BANNER_S or when the fight starts.
func _banner() -> void:
	var u := _u
	var k := 1.0 if _reduced else _ease((BANNER_S - _banner_t) / BANNER_FADE) * _ease(_banner_t / BANNER_FADE)
	var title := String(scenario.get("title", "")).to_upper()
	var body := UiStyle.body_font()
	var fs := _fs(LINE_MM)
	var hs := _fs(UiStyle.T_HEAD * 0.92)
	var tf := UiStyle.display_font(true, 3)
	var r := banner_rect()
	var inner := r.size.x - 5.0 * u
	var head := hs * 1.12
	var x := r.position.x
	_card(r, k)
	var y := r.position.y + 1.4 * u
	if title != "":
		_icon(UiStyle.Glyph.FLAG, Vector2(x + 3.6 * u, y + hs * 0.44), 1.5 * u, Color(UiStyle.BRONZE_HI, k))
		draw_string(tf, Vector2(x + 6.2 * u, y + hs * 0.78), title, HORIZONTAL_ALIGNMENT_LEFT, inner - 3.7 * u, hs, Color(UiStyle.BRONZE_HI.lightened(0.15), k))
		y += head
	draw_multiline_string(body, Vector2(x + 2.5 * u, y + body.get_ascent(fs)), objective_text(), HORIZONTAL_ALIGNMENT_LEFT, inner, fs, -1, Color(UiStyle.INK, k))


## What the reminder says: {line, done, n, of}. A mastered challenge says so for MASTERED_S, then nothing is left to say.
func reminder() -> Dictionary:
	if _own_words():
		return {"line": "", "done": false, "n": 0, "of": 0}
	if trial_info.active:       # fought again for a better time it still counts, mastered or not
		return {"line": UiText.short_objective(trial_info.id, ""), "done": false, "n": trial_info.count, "of": trial_info.goal if int(trial_info.goal) > 1 else 0}
	var ch := _challenge
	var line := UiText.short_objective(String(scenario.get("id", "")), objective)
	if ch.done:
		line = String(ch.text) if _mastered_t > 0.0 else ""
	return {"line": line, "done": ch.done, "n": ch.n, "of": ch.of if int(ch.of) <= 6 else 0}


## Extent of the reminder strip with its top at `y`; empty when there is nothing to say.
func reminder_rect(y: float) -> Rect2:
	var q := reminder()
	if q.line == "":
		return Rect2()
	var fs := _fs(TEXT_MM)
	var pw := _pips_w(q.of)
	var tw := minf(UiStyle.body_font(true).get_string_size(q.line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, column_width() - pw - 5.4 * _u)
	var w := 5.4 * _u + tw + pw
	return _off_the_clock(Rect2(column_x(w), y, w, fs * 1.45))


## A line of the word column that would reach the trial's clock (a small phone, large text) stands under it instead.
func _off_the_clock(r: Rect2) -> Rect2:
	if trial_info.active and _strip_r.has_area() and r.grow(CLOCK_FREE_MM * _u).intersects(_strip_r):
		r.position.y = _strip_r.end.y + CLOCK_FREE_MM * _u
	return r


func _pips_w(of: int) -> float:
	return of * 2.5 * _u + 0.8 * _u if of > 0 else 0.0


## The small standing reminder: pennant, a few words, challenge pips. One line on a solid strip.
func _reminder(y: float) -> void:
	var r := reminder_rect(y)
	if not r.has_area():
		return
	var u := _u
	var q := reminder()
	var fs := _fs(TEXT_MM)
	var body := UiStyle.body_font(true)
	var a := _ease(_mastered_t / 0.5) if q.done else 1.0
	var pop := UiStyle.BRONZE_HI.lightened(0.2)
	_strip(r, a)
	var cy := r.get_center().y
	var x := r.position.x + 1.2 * u
	_icon(UiStyle.Glyph.CHECK if q.done else UiStyle.Glyph.FLAG, Vector2(x + 1.0 * u, cy), 1.2 * u, Color(UiStyle.VERDIGRIS.lightened(0.25) if q.done else UiStyle.BRONZE_HI, a))
	var pw := _pips_w(q.of)
	UiStyle.text(self, body, Vector2(x + 3.2 * u, r.position.y + (r.size.y + body.get_ascent(fs) - body.get_descent(fs)) * 0.5), q.line, fs,
		Color(UiStyle.INK.lerp(pop, _challenge_pop), a), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - pw - 5.0 * u)
	for i in int(q.of):
		var on: bool = i < int(q.n)
		var s := 1.15 * u * (1.0 + (0.7 * _challenge_pop if on and i == int(q.n) - 1 else 0.0))
		UiArt.glyph(self, UiStyle.Glyph.DIAMOND_FILL if on else UiStyle.Glyph.DIAMOND, Vector2(r.end.x - pw + (0.9 + i * 2.5) * u, cy), s, Color(UiStyle.BRONZE_HI if on else UiStyle.INK, a))


## One outcome word above the fighter.
func _feedback(p: ActorState) -> void:
	if _feed_t <= 0.0:
		return
	var u := _u
	var k := _ease(_feed_t / 0.25)
	var pop := 0.0 if _reduced else clampf((_feed_t - FEED_S + 0.12) / 0.12, 0.0, 1.0)
	var pos := Vector2(_sr.get_center().x, _sr.position.y + _sr.size.y * 0.42)
	if cam != null and cam.is_inside_tree():
		var sp: Variant = cam.world_to_screen(p.pos + Vector3(0, 2.15, 0))
		if sp != null:
			pos = sp
	pos.x = clampf(pos.x, _sr.position.x + 20.0 * u, _sr.end.x - 20.0 * u)
	pos.y = clampf(pos.y, _sr.position.y + 16.0 * u, _sr.end.y - 20.0 * u) - (0.0 if _reduced else (1.0 - k) * 1.6 * u)
	var fs := _fs(UiStyle.T_HEAD)
	var fw := UiStyle.display_font(true, 3).get_string_size(_feed, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 1.5
	draw_set_transform(pos, 0.0, Vector2.ONE * (1.0 + 0.18 * pop))
	UiArt.plate(self, Rect2(-fw * 0.5, -fs * 0.94, fw, fs * 1.22), FEED_A * k)
	UiStyle.text(self, UiStyle.display_font(true, 3), Vector2(-40.0 * u, 0), _feed, fs, Color(_feed_col, k), HORIZONTAL_ALIGNMENT_CENTER, 80.0 * u)
	draw_set_transform(Vector2.ZERO)


## Size of the toast card for `text` (wraps inside the word column).
func toast_size(text: String) -> Vector2:
	var f := UiStyle.body_font(true)
	var fs := _fs(TOAST_MM)
	var inner := card_width() - 5.0 * _u
	var ts := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, inner, fs)
	return Vector2(minf(ts.x + 0.5, inner) + 5.0 * _u, ts.y + 2.2 * _u)


func toast_rect() -> Rect2:
	var sz := toast_size(_toast)
	return Rect2(Vector2(column_x(sz.x), column_end() + 1.0 * _u), sz)


func _toast_card() -> void:
	if _toast_t <= 0.0:
		return
	var u := _u
	var k := _ease((TOAST_S - _toast_t) / 0.16) * _ease(_toast_t / 0.35)
	var f := UiStyle.body_font(true)
	var fs := _fs(TOAST_MM)
	var r := toast_rect()
	_card(r, k)
	draw_multiline_string(f, Vector2(r.position.x + 2.5 * u, r.position.y + 1.1 * u + f.get_ascent(fs)), _toast, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 5.0 * u + 1.0, fs, -1, Color(UiStyle.INK, k))


## Side-edge cues only (never a full-screen flash): low health closes in dark madder, a perfect deflect glints. On a
## notched phone the band lies almost wholly in the margin beside the controls.
## How strongly the edges warn, and in what colour. Flashes (Settings) scales both kinds; at 0 there is none.
func edge_tint(p: ActorState) -> Color:
	var flashes := GameSettings.current().flashes
	var a := 0.0
	var col := EDGE_LOW
	if _low_a > 0.0:
		var depth := 1.0 - clampf(p.health / LOW_HEALTH, 0.0, 1.0)
		a = _low_a * lerpf(0.50, 0.74, depth) * lerpf(0.78, 1.0, _pulse(3.2)) * flashes
	if _flash_t > 0.0 and _flash == "perfect":
		var k := 0.42 * flashes * _flash_t / 0.18
		if k > a:
			a = k
			col = EDGE_PERFECT
	return Color(col, a)


func _edges(p: ActorState) -> void:
	var tint := edge_tint(p)
	if tint.a <= 0.005:
		return
	draw_texture_rect(vignette(), get_viewport_rect(), false, tint)


## Clear over the middle three quarters, soft towards all four sides, deepest in the corners, and light along the bottom
## middle, where the player's own feet are. Built once, stretched over the screen.
static func vignette() -> ImageTexture:
	if _vignette == null:
		const N := 128
		var img := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
		for j in N:
			var v := 2.0 * j / (N - 1) - 1.0
			for i in N:
				var h := absf(2.0 * i / (N - 1) - 1.0)
				# A rounded rectangle rather than a circle: the sides begin as late as the corners do.
				var d := pow(pow(h, 6.0) + pow(absf(v), 6.0), 1.0 / 6.0)
				var a := pow(clampf((d - 0.76) / 0.32, 0.0, 1.0), 1.6)
				a *= lerpf(1.0, lerpf(0.5, 1.0, smoothstep(0.5, 0.95, h)), smoothstep(0.4, 0.8, v))
				img.set_pixel(i, j, Color(1, 1, 1, a))
		_vignette = ImageTexture.create_from_image(img)
	return _vignette


## Direction on screen (unit, y down) from the fighter to something `d` metres away in the world, for a camera that looks
## along `forward` (flat). Ahead is up, behind is down.
static func threat_dir(forward: Vector3, d: Vector3) -> Vector2:
	return Vector2(d.dot(forward.cross(Vector3.UP)), -d.dot(forward)).normalized()


## A fighter on screen, the player unless `id` says who; empty when there is none to see. Arrows keep off the player.
func fighter_rect(id: int = player_id) -> Rect2:
	var p := world.get_actor(id) if world else null
	if p == null or cam == null or not cam.is_inside_tree():
		return Rect2()
	var top: Variant = cam.world_to_screen(p.pos + Vector3(0, Sim.ACTOR_HEIGHT, 0))
	var foot: Variant = cam.world_to_screen(p.pos)
	if top == null or foot == null:
		return Rect2()
	var h := (top as Vector2).distance_to(foot)
	return Rect2(((top as Vector2) + foot) * 0.5 - Vector2(h * 0.27, h * 0.5), Vector2(h * 0.54, h))


## Upright box around an arrow of half length `half` at `at` that points along `v`.
static func arrow_rect(at: Vector2, v: Vector2, half: float) -> Rect2:
	var a := v.abs()
	var e := Vector2(a.x + a.y * UiArt.ARROW_WIDTH, a.y + a.x * UiArt.ARROW_WIDTH) * half
	return Rect2(at - e, e * 2.0)


## Where the arrow for screen direction `v` stands: on an ellipse around the middle, moved in or out and along it as
## little as it takes to touch no card, no touch control and not the fighter. The arrow's own rotation stays exact.
func arrow_spot(v: Vector2, half: float) -> Vector2:
	_layout()
	var reach := Vector2(_sr.size.x * 0.32, _sr.size.y * 0.36)
	var mid := _sr.get_center()
	var taken := _cards.duplicate()
	var body := fighter_rect()
	if body.has_area():
		taken.append(body)
	for q in _arrow_tries:
		var at := mid + v.rotated(q.x) * reach * q.y
		if is_clear(arrow_rect(at, v, half), taken):
			return at
	return mid + v * reach * 0.7


## Every turn up to 88 degrees and distance from 0.45 to 1.35, sorted by how far it strays: 8 degrees of turn weigh as
## much as 0.16 of distance.
static func _list_arrow_tries() -> void:
	var cost := func(q: Vector2) -> float: return absf(q.x) / deg_to_rad(8.0) + absf(1.0 - q.y) / 0.16 + 0.001 * q.x
	for turn in range(-22, 23):
		for i in range(-7, 12):
			_arrow_tries.append(Vector2(deg_to_rad(4.0) * turn, 1.0 - 0.05 * i))
	_arrow_tries.sort_custom(func(a: Vector2, b: Vector2) -> bool: return cost.call(a) < cost.call(b))


## Half size of an arrow for an attack `dist` metres away; nearer ones are larger.
func arrow_half(dist: float) -> float:
	return lerpf(3.1, 4.2, 1.0 - clampf(dist / THREAT_RANGE, 0.0, 1.0)) * _u


## Incoming attacks that are off screen get an arrow pointing at them.
func _threat_arrows() -> void:
	arrows_shown = 0
	if cam == null:
		return
	var p := world.get_actor(player_id)
	for b in world.bodies:
		if not is_threat(b, p):
			continue
		var sp: Variant = cam.world_to_screen(b.pos)
		if sp != null and _sr.has_point(sp):
			continue
		var d := b.pos - p.chest()
		var v := threat_dir(cam.forward_flat(), d)
		var half := arrow_half(d.length())
		var at := arrow_spot(v, half)
		var s := half * 2.0 * (1.0 + 0.10 * _pulse(14.0))
		var box := Rect2(-s * 0.5 * UiArt.ARROW_WIDE, -s * 0.5, s * UiArt.ARROW_WIDE, s)
		draw_set_transform(at, v.angle() + PI * 0.5, Vector2.ONE)
		UiArt.part(self, UiArt.ARROW_EDGE, box, Color(0.04, 0.045, 0.05, 0.75))
		UiArt.part(self, UiArt.ARROW, box, UiStyle.HEAT if b.is_hot() else UiStyle.INK)
		draw_set_transform(Vector2.ZERO)
		arrows_shown += 1


## Desktop reference, bottom centre: key caps and what they do (H toggles).
func _key_strip() -> void:
	var u := _u
	var fs := _fs(TEXT_MM * 0.92)
	var kf := UiStyle.display_font(true, 1)
	var bf := UiStyle.body_font()
	var pad := 1.0 * u
	var gap := 2.6 * u
	var total := -gap
	for k: Array in KEYS:
		total += kf.get_string_size(k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + pad * 2.0 + 0.8 * u + bf.get_string_size(k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + gap
	var h := 4.4 * u
	var x := _sr.get_center().x - total * 0.5
	var y := _sr.end.y - h - 1.4 * u
	UiArt.plate(self, Rect2(x - total * 0.16, y - 0.8 * u, total * 1.32, h + 1.6 * u), 0.62)
	for k: Array in KEYS:
		var kw := kf.get_string_size(k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + pad * 2.0
		UiArt.fill(self, Rect2(x, y + 0.2 * u, kw, h - 0.4 * u), Color(UiStyle.BRONZE, 0.95))
		UiArt.fill(self, Rect2(x + 0.18 * u, y + 0.38 * u, kw - 0.36 * u, h - 1.0 * u), Color(0.10, 0.105, 0.12, 1.0))
		draw_string(kf, Vector2(x + pad, y + h * 0.5 + fs * 0.30), k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.INK)
		x += kw + 0.8 * u
		draw_string(bf, Vector2(x, y + h * 0.5 + fs * 0.34), k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.INK_DIM)
		x += bf.get_string_size(k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + gap


# --- debug ---------------------------------------------------------------------------------------

func _debug_overlay(x: float, y: float) -> void:
	_timing_bars()
	var f := UiStyle.body_font()
	var fs := _fs(1.7)
	var dy := y + fs * 1.2
	for line in debug_lines:
		UiStyle.text(self, f, Vector2(x, dy), line, fs, Color(0.85, 1.0, 0.85, 0.95))
		dy += fs * 1.28
	UiStyle.text(self, f, Vector2(_sr.position.x, _sr.end.y - fs * 0.5), perf_text, fs, Color(0.85, 1.0, 0.85, 0.95), HORIZONTAL_ALIGNMENT_CENTER, _sr.size.x)


func _timing_bars() -> void:
	## Practice overlay: each fighter's current move as startup / active / recovery segments.
	if cam == null:
		return
	var s := _u / 7.0
	for a in world.actors:
		var inst := a.action
		if inst == null or inst.id == "guard":
			continue
		var sp: Variant = cam.world_to_screen(a.pos + Vector3(0, 2.1, 0))
		if sp == null:
			continue
		var su := float(inst.data.get("startup", inst.def.startup))
		var ac := float(inst.data.get("active", inst.def.active))
		var rc := float(inst.def.recovery)
		var tot := maxf(su + ac + rc, 0.01)
		var w := 90.0 * s
		var o: Vector2 = (sp as Vector2) - Vector2(w * 0.5, 0)
		UiArt.fill(self, Rect2(o, Vector2(w * su / tot, 5 * s)), Color(1.0, 0.85, 0.3, 0.85))
		UiArt.fill(self, Rect2(o + Vector2(w * su / tot, 0), Vector2(w * ac / tot, 5 * s)), Color(1.0, 0.35, 0.3, 0.9))
		UiArt.fill(self, Rect2(o + Vector2(w * (su + ac) / tot, 0), Vector2(w * rc / tot, 5 * s)), Color(0.6, 0.6, 0.65, 0.8))
		var elapsed := inst.total
		if inst.phase == ActionInst.P.CHARGE or inst.phase == ActionInst.P.CHANNEL:
			elapsed = su
		UiArt.fill(self, Rect2(o + Vector2(w * clampf(elapsed / tot, 0.0, 1.0) - 1.0, -3 * s), Vector2(2, 11 * s)), Color.WHITE)
		UiStyle.text(self, UiStyle.body_font(), o + Vector2(0, -5 * s), "%s %s" % [inst.id, inst.phase_name()], int(12 * s), Color(1, 1, 1, 0.9))
