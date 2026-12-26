class_name Coach
extends Control
## First-run coach: one short hint at a time, ticked off by what the player actually does (never by reading or waiting).
## Order: move, look, attack, guard, evade, technique, switch element. Anything done early is skipped. It never blocks or
## consumes input except on its own small Skip button, and it switches GameSettings.coach_hints off when finished or
## skipped. Game feeds it one InputFrame per simulation tick through observe().
## The first hints are given in peace: hold_fire() keeps the rival from attacking until GUARD, then lets one light stone
## at a time through. While an attack is on its way the card folds to a single line.

signal finished

enum Step { MOVE, LOOK, ATTACK, GUARD, EVADE, TECHNIQUE, ELEMENT, DONE }

const DONE_HOLD := 0.55     # the tick stays this long before the next hint
const OUTRO_S := 3.0
## Widest the card gets (interface mm).
const CARD_MM := 58.0
const SKIP_MM := 9.4
## Rival attacks during the lesson: none before GUARD, the first this long after its hint appears, then one per GAP_S,
## and none while the player is at or below SPARE_HEALTH.
const FIRST_S := 2.0
const GAP_S := 6.0
const SPARE_HEALTH := 50.0
## The card stays folded this long after the last attack has passed.
const FOLD_S := 0.6
## What counts as having done it.
const MOVE_S := 0.7
const LOOK_RAD := 0.45
const GUARD_S := 0.3
const TECH_S := 0.2

const TITLES: Array[String] = ["Move", "Look around", "Attack", "Guard", "Evade", "Technique", "Switch element", "You have the basics"]
const GLYPHS: Array[int] = [UiStyle.Glyph.STICK, UiStyle.Glyph.LOOK, UiStyle.Glyph.ATTACK, UiStyle.Glyph.GUARD, UiStyle.Glyph.EVADE, -1, UiStyle.Glyph.EMBLEM, UiStyle.Glyph.CHECK]
const LINES := {
	"touch": ["Drag anywhere on the left half.", "Drag on empty space on the right half.", "Tap to strike, hold to charge.",
		"Hold to block, or time it to deflect.", "Steer, then tap to slip aside.", "Hold, drag to aim, lift to release.",
		"Tap one of the four chips.", "All moves: Pause, then Controls."],
	"keys": ["Use W A S D.", "Arrow keys, or drag the middle button.", "Press J or left click. Hold to charge.",
		"Hold K, or time it to deflect.", "Steer, then press Space.", "Hold L or right click, aim, release.",
		"Press 1, 2, 3 or 4.", "All moves: Pause, then Controls."],
	"pad": ["Use {ls}.", "Use {rs}.", "Press {attack}. Hold to charge.",
		"Hold {guard}, or time it to deflect.", "Steer, then press {evade}.", "Hold {tech}, aim with {rs}, release.",
		"Use the {dpad} pad.", "All moves: Pause, then Controls."],
}
## Guard and technique when Settings > Assist has them tapped on and off.
const TAP_GUARD := {"touch": "Tap to block or deflect, tap to lower.",
	"keys": "K blocks or deflects, K again lowers.",
	"pad": "{guard} blocks or deflects, again lowers."}
const TAP_TECH := {"touch": "Tap, drag to aim, lift to release.",
	"keys": "Press L, aim, press L to release.",
	"pad": "Press {tech}, aim with {rs}, press {tech}."}
## What is left of a hint while an attack is on its way.
const FOLDED: Array[String] = ["Move", "Look around", "Attack", "Hold Guard", "Steer and evade", "Technique", "Switch element", "Stay sharp"]

var hub: PlayerInputHub
var hud: Hud
var settings: GameSettings

var step: int = Step.MOVE
var active := false
var _did := PackedByteArray()
var _move_t := 0.0
var _look := 0.0
var _guard_t := 0.0
var _tech_t := 0.0
var _done_t := -1.0
var _outro := 0.0
var _alpha := 0.0
var _element := 0
var _card := Rect2()
var _skip := Rect2()
var _skip_finger := -1
var _rest := FIRST_S          # seconds until the rival may attack again
var _fold_t := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_did.resize(Step.DONE)


func _ready() -> void:
	if hud != null:      # away with the rest of the HUD: under the title and the menu
		hud.visibility_changed.connect(func() -> void: visible = hud.visible)


## Starts from the first hint. Does nothing when the player already finished or skipped it.
func start() -> void:
	if settings == null:
		settings = GameSettings.current()
	if active or not settings.coach_hints:
		return
	active = true
	step = Step.MOVE
	_did.fill(0)
	_move_t = 0.0
	_look = 0.0
	_done_t = -1.0
	_outro = 0.0
	_rest = FIRST_S
	_fold_t = 0.0


func stop(remember: bool) -> void:
	if not active:
		return
	active = false
	if hub != null:
		hub.touch.highlight = TouchControls.HL_NONE
	if hud != null:
		hud.banner_blocked = false
	if remember:
		settings.coach_hints = false
		settings.save()
	finished.emit()
	queue_redraw()


## One simulation tick of player input. Detects every step at once, so doing a later one early counts.
func observe(f: InputFrame, element: int) -> void:
	if not active:
		return
	_element = element
	if f.move.length() > 0.35:
		_move_t += Sim.DT
	_look += f.cam_delta.length()
	_guard_t = _guard_t + Sim.DT if f.guard_held else 0.0
	_tech_t = _tech_t + Sim.DT if f.tech_held else (_tech_t if f.tech_released else 0.0)
	if _move_t >= MOVE_S:
		_did[Step.MOVE] = 1
	if _look >= LOOK_RAD:
		_did[Step.LOOK] = 1
	if f.attack_pressed:
		_did[Step.ATTACK] = 1
	if _guard_t >= GUARD_S:
		_did[Step.GUARD] = 1
	if f.evade_pressed:
		_did[Step.EVADE] = 1
	if f.tech_released and _tech_t >= TECH_S:
		_did[Step.TECHNIQUE] = 1
	if f.element_select >= 0:
		_did[Step.ELEMENT] = 1
	_fold_t = maxf(0.0, _fold_t - Sim.DT)
	if hud != null and hud.threatened():
		_fold_t = FOLD_S
		_rest = GAP_S
	elif step < Step.GUARD:
		_rest = FIRST_S
	else:
		_rest = maxf(0.0, _rest - Sim.DT)


## True while nobody may start an attack on the player.
func holds_fire() -> bool:
	if not active or step >= Step.DONE:
		return false
	var p := hud.world.get_actor(hud.player_id) if hud != null and hud.world != null else null
	return _rest > 0.0 or (p != null and p.health <= SPARE_HEALTH)


## The rival's intent for this tick during the lesson: it moves and defends as it likes, but only starts an attack when
## one is due, and never charges it. Works on the intent alone, so the rules and the AI know nothing about it.
func tame(it: ActorIntent, rival: ActorState) -> void:
	if not active or step >= Step.DONE:
		return
	it.attack_held = false
	if rival.action != null and TouchControls.ATTACK_MOVES.has(rival.action.id):
		_rest = GAP_S
	elif holds_fire():
		it.attack_pressed = false
		it.tech_pressed = false
		it.tech_held = false


## One line instead of the card: an attack is on its way (or has only just passed).
func folded() -> bool:
	return _fold_t > 0.0


## Hints wait while the opening line or the objective banner is up.
func waiting() -> bool:
	return hud != null and hud.match_hud.telling() or hud != null and hud._banner_t > 0.0 and step == Step.MOVE and _alpha <= 0.0


func _process(dt: float) -> void:
	if not active:
		if _alpha > 0.0:
			_alpha = maxf(0.0, _alpha - dt * 5.0)
			queue_redraw()
		return
	if waiting():
		return
	if hud != null:
		hud.banner_blocked = true
		hud.blocked_size = card_rect().size
	_alpha = 1.0 if settings.reduced_motion else minf(1.0, _alpha + dt * 5.0)
	if step == Step.DONE:
		_outro += dt
		if _outro >= OUTRO_S:
			stop(true)
	elif _done_t >= 0.0:
		_done_t += dt
		if _done_t >= DONE_HOLD:
			_done_t = -1.0
			_advance()
	elif _did[step] == 1:
		_done_t = 0.0
		Haptics.play("light")
	if hub != null:
		hub.touch.highlight = _target_control()
	queue_redraw()


func _advance() -> void:
	step += 1
	while step < Step.DONE and _did[step] == 1:
		step += 1


func _target_control() -> int:
	if _done_t >= 0.0:
		return TouchControls.HL_NONE
	match step:
		Step.MOVE:
			return TouchControls.HL_STICK
		Step.ATTACK:
			return TouchLayout.Id.ATTACK
		Step.GUARD:
			return TouchLayout.Id.GUARD
		Step.EVADE:
			return TouchLayout.Id.EVADE
		Step.TECHNIQUE:
			return TouchLayout.Id.TECH
		Step.ELEMENT:
			return TouchLayout.Id.ELEM_0 + (_element + 1) % UiStyle.ELEMENT_COUNT
	return TouchControls.HL_NONE


func _device() -> String:
	return hub.last_device if hub != null else "touch"


## The hint in full, for the device and the way its buttons work.
func line() -> String:
	var dev := _device()
	var text: String = LINES[dev][step]
	var s := settings if settings != null else GameSettings.current()
	if step == Step.GUARD and s.guard_tap:
		text = TAP_GUARD[dev]
	elif step == Step.TECHNIQUE and s.tech_tap:
		text = TAP_TECH[dev]
	return Pads.fill(text)


## ... and what is left of it while an attack is on its way.
func short_line() -> String:
	var s := settings if settings != null else GameSettings.current()
	return "Tap Guard" if step == Step.GUARD and s.guard_tap else FOLDED[step]


# --- skip button: the only place the coach takes input ----------------------------------------------------

func _input(event: InputEvent) -> void:
	if not active or _alpha <= 0.0 or not is_visible_in_tree():
		return
	var pos := Vector2.INF
	var down := false
	var finger := 0
	if event is InputEventScreenTouch:
		pos = (event as InputEventScreenTouch).position
		down = (event as InputEventScreenTouch).pressed
		finger = (event as InputEventScreenTouch).index
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
		down = (event as InputEventMouseButton).pressed
		finger = TouchControls.MOUSE_FINGER
	else:
		return
	if down and _skip.has_point(pos):
		_skip_finger = finger
		get_viewport().set_input_as_handled()
	elif not down and finger == _skip_finger:
		_skip_finger = -1
		get_viewport().set_input_as_handled()
		if _skip.grow(_skip.size.y * 0.5).has_point(pos):
			stop(true)


# --- drawing ------------------------------------------------------------------------------------------------

## The hint card, in the HUD's word column.
func card_rect() -> Rect2:
	var u := Hud.hud_unit(get_viewport())
	if folded():
		var cs := UiStyle.type_px(UiStyle.T_CAPTION, u)
		var lw := 6.0 * u + UiStyle.display_font(true, 1).get_string_size(short_line().to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x
		return Rect2(hud.column_x(lw), hud.column_top(), lw, cs * 1.45)
	var w := minf(hud.column_width(), CARD_MM * u)
	var th := UiStyle.body_font(true).get_multiline_string_size(line(), HORIZONTAL_ALIGNMENT_LEFT, _text_width(w, u), UiStyle.type_px(UiStyle.T_BODY, u)).y
	return Rect2(hud.column_x(w), hud.column_top(), w, maxf(5.6 * u + th, 10.4 * u))


func _text_width(card_w: float, u: float) -> float:
	return card_w - 12.4 * u - ((SKIP_MM + 1.6) * u if step != Step.DONE else 0.0)


func _draw() -> void:
	if _alpha <= 0.01 or hud == null:
		return
	var u := Hud.hud_unit(get_viewport())
	var a := _alpha
	var fs := UiStyle.type_px(UiStyle.T_BODY, u)
	var hs := UiStyle.type_px(UiStyle.T_CAPTION, u)
	var body := UiStyle.body_font(true)
	var head := UiStyle.display_font(true, 2)
	_card = card_rect()
	if folded():
		_draw_folded(u, a)
		return
	var said := line()
	_card.position.y -= (1.0 - a) * u
	var h := _card.size.y
	var inner := _text_width(_card.size.x, u)
	UiBox.make(Color(0.115, 0.12, 0.138, 0.90 * a), Color(0.055, 0.06, 0.072, 0.90 * a), Color(UiStyle.BRONZE, 0.95 * a), maxf(1.0, 0.16 * u), 2.0 * u, 0, 0).draw(get_canvas_item(), _card)
	var c := _card.position + Vector2(5.5 * u, h * 0.5)
	var ticked := _done_t >= 0.0 or step == Step.DONE
	var glyph := UiStyle.Glyph.CHECK if ticked else (GLYPHS[step] if GLYPHS[step] >= 0 else _element)
	var col := UiStyle.VERDIGRIS.lightened(0.3) if ticked else (UiStyle.element_color(_element) if step == Step.TECHNIQUE else UiStyle.INK)
	UiArt.round_part(self, UiArt.DISC, c, 4.3 * u, Color(1, 1, 1, a))
	UiArt.round_part(self, UiArt.RING, c, 4.3 * u, Color(col, 0.8 * a))
	UiArt.glyph(self, glyph, c, 2.2 * u, Color(col, a))
	var x := _card.position.x + 11.2 * u
	draw_string(head, Vector2(x, _card.position.y + 3.9 * u), TITLES[step].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, hs, Color(UiStyle.BRONZE_HI, a))
	draw_multiline_string(body, Vector2(x, _card.position.y + 4.4 * u + body.get_ascent(fs)), said, HORIZONTAL_ALIGNMENT_LEFT, inner, fs, -1, Color(UiStyle.INK, a))
	# Steps done, as pips on the title line.
	if step < Step.DONE:
		var px := x + head.get_string_size(TITLES[step].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x + 2.6 * u
		for i in Step.DONE:
			UiArt.glyph(self, UiStyle.Glyph.DIAMOND_FILL if i < step or _did[i] == 1 else UiStyle.Glyph.DIAMOND, Vector2(px + i * 1.9 * u, _card.position.y + 3.0 * u),
				0.8 * u, Color(UiStyle.BRONZE_HI if i <= step else UiStyle.INK_DIM, a))
		_skip = Rect2(_card.end.x - (SKIP_MM + 1.4) * u, _card.position.y + (h - 7.6 * u) * 0.5, SKIP_MM * u, 7.6 * u)
		var hot := _skip_finger != -1
		UiBox.make(Color(0.21, 0.205, 0.19, a), Color(0.15, 0.148, 0.142, a), Color(UiStyle.BRONZE_HI, (1.0 if hot else 0.6) * a), maxf(1.0, 0.14 * u), 1.6 * u, 0, 0).draw(get_canvas_item(), _skip)
		draw_string(head, Vector2(_skip.position.x, _skip.get_center().y + hs * 0.35), "SKIP", HORIZONTAL_ALIGNMENT_CENTER, _skip.size.x, hs, Color(UiStyle.INK, a))
	else:
		_skip = Rect2()


func _draw_folded(u: float, a: float) -> void:
	_skip = Rect2()
	var fs := UiStyle.type_px(UiStyle.T_CAPTION, u)
	var r := _card
	UiArt.fill(self, r, Color(Hud.STRIP, Hud.STRIP.a * a))
	var glyph := GLYPHS[step] if GLYPHS[step] >= 0 else _element
	UiArt.glyph(self, glyph, Vector2(r.position.x + 2.3 * u, r.get_center().y), 1.35 * u, Color(UiStyle.BRONZE_HI, a))
	draw_string(UiStyle.display_font(true, 1), Vector2(r.position.x + 4.6 * u, r.position.y + fs * 1.05), short_line().to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiStyle.INK, a))
