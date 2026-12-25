class_name PracticePage
extends VBoxContainer
## Practice: free play, the five rivals with their level, trials, open drills, and the lab switch. Built from
## Scenarios.practice_items; items without a group land with the drills. On a phone everything but the rivals is a small
## tile, two in a row, so that free play, the rivals and their level are in view at once and the rest is one swipe away.

signal chosen(id: Variant)
signal difficulty_picked(level: int)
signal lab_mode_picked(on: bool)
signal place_picked(court: String, light: String)

const GROUPS: Array[String] = ["Free play", "Duels", "Trials", "Drills"]
const GROUP_NOTES := {"Trials": "A medal and a technique each"}
const GAUNTLET_NOTE := "All five on one life, a boon after each."
const GAUNTLET_LOCKED := "Opens when you have beaten Mason"
const LOCKED_NOTE := "Each one opens on the Training Path"
const FACE_MM := 10.6            # a rival's portrait, where the page is wide enough for five of them
const FACE_MIN_MM := 7.0

var _u := 8.0
var _small := false


## `progress` may be null (no level and no lab switch then). `columns`: how many full cards fit side by side.
## `settings`: where free practice's court and light are kept (null: no choice of either).
func _init(items: Array[Dictionary], progress: Progression, u: float, columns: int, settings: GameSettings = null) -> void:
	_u = u
	_small = columns < 2
	add_theme_constant_override("separation", int(1.2 * u))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if items.is_empty():
		add_child(MenuWidgets.body("No practice drills available yet.", u, UiStyle.INK_DIM))
		return
	for g in GROUPS:
		var list := items.filter(func(it: Dictionary) -> bool: return String(it.get("group", "Drills")) == g)
		if list.is_empty():
			continue
		if g != GROUPS[0]:
			var shut := g == "Duels" and list.any(func(it: Dictionary) -> bool: return it.locked)
			add_child(MenuWidgets.section(g, u, LOCKED_NOTE if shut else GROUP_NOTES.get(g, "")))
		if g == "Duels":
			add_child(_rivals(list))
			for run in items.filter(func(it: Dictionary) -> bool: return it.get("group", "") == "Gauntlet"):
				add_child(_gauntlet(run))
			if progress != null:
				add_child(level_row(progress.difficulty, u, func(i: int) -> void: difficulty_picked.emit(i)))
			continue
		var cells: Array[Control] = []
		for it: Dictionary in list:
			cells.append(_tile(it) if _small else _card(it))
		add_child(MenuWidgets.grid(maxi(2, columns), cells, u))
	# Free play's court and light, under everything that is played more often.
	if settings != null and items.any(func(it: Dictionary) -> bool: return it.get("group", "") == "Free play"):
		add_child(MenuWidgets.section("Free play court", u))
		add_child(_place_row(settings, columns > 1))
	if progress != null:
		add_child(MenuWidgets.section("Lab", u))
		var lab := CheckButton.new()
		lab.name = "LabMode"
		lab.text = "Every technique unlocked, for trying things out"
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.custom_minimum_size.y = 7.6 * u
		lab.mouse_filter = Control.MOUSE_FILTER_PASS
		lab.button_pressed = progress.lab_mode
		lab.toggled.connect(func(on: bool) -> void: lab_mode_picked.emit(on))
		add_child(lab)


## "Rivals: Relaxed | Standard | Expert". Also on the Settings page.
static func level_row(level: int, u: float, on_pick: Callable) -> HBoxContainer:
	var h := MenuWidgets.hbox(1.6 * u)
	h.name = "Level"
	var l := MenuWidgets.label("Rivals", UiStyle.body_font(), UiStyle.type_px(UiStyle.T_BODY, u), UiStyle.INK)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	h.add_child(MenuWidgets.segments(Rivals.LEVEL_NAMES, level, u, on_pick))
	return h


## "Court: Terrace | Cistern" and "Light: Dusk | Storm", for the two free play cards at the top.
func _place_row(settings: GameSettings, wide: bool) -> BoxContainer:
	var u := _u
	var box: BoxContainer = MenuWidgets.hbox(3.0 * u) if wide else MenuWidgets.vbox(0.8 * u)
	box.name = "Place"
	for q: Array in [["Court", GameSettings.COURT_NAMES, GameSettings.COURTS.find(settings.court)],
			["Light", GameSettings.LIGHT_NAMES, GameSettings.LIGHTS.find(settings.light)]]:
		var h := MenuWidgets.hbox(1.6 * u)
		h.name = q[0]
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l := MenuWidgets.label(q[0], UiStyle.body_font(), UiStyle.type_px(UiStyle.T_BODY, u), UiStyle.INK)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.custom_minimum_size.x = 8.0 * u
		h.add_child(l)
		var court: bool = q[0] == "Court"
		var seg := MenuWidgets.segments(q[1], q[2], u, func(i: int) -> void:
			place_picked.emit(GameSettings.COURTS[i] if court else settings.court, settings.light if court else GameSettings.LIGHTS[i]))
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(seg)
		box.add_child(h)
	return box


## The five, side by side: face, name, best medal. Faces and names are as large as a fifth of the page allows.
func _rivals(list: Array) -> HBoxContainer:
	var u := _u
	var h := MenuWidgets.hbox(0.8 * u)
	h.name = "Rivals"
	h.resized.connect(_fit_rivals.bind(h))
	for it: Dictionary in list:
		var locked: bool = it.locked
		var card := MenuWidgets.Card.new(0.6 * u)
		card.name = String(it.id)
		card.disabled = locked
		card.pressed.connect(func() -> void: chosen.emit(it.id))
		var v := MenuWidgets.vbox(0.4 * u)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		card.content.add_child(v)
		v.add_child(Face.new(it, FACE_MIN_MM * u))
		var n := MenuWidgets.heading(it.title, UiStyle.T_CAPTION, u, UiStyle.INK_DIM if locked else UiStyle.INK, 0)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.clip_text = true       # its width does not push the card's
		v.add_child(n)
		h.add_child(card)
	return h


func _fit_rivals(h: HBoxContainer) -> void:
	var n := h.get_child_count()
	var card := h.get_child(0) as MenuWidgets.Card
	var pad := card.content.get_theme_constant("margin_left") * 2.0
	var room := (h.size.x - (n - 1) * h.get_theme_constant("separation")) / n - pad
	if room < FACE_MIN_MM * _u:
		return                   # not laid out yet
	var type := UiStyle.type_px(UiStyle.T_CAPTION, _u)
	var names := h.find_children("", "Label", true, false)
	for l: Label in names:
		var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, type).x
		type = mini(type, floori(type * room / (w + 1.0)))
	for l: Label in names:
		l.add_theme_font_size_override("font_size", type)
	for f: Face in h.find_children("", "Control", true, false).filter(func(c: Node) -> bool: return c is Face):
		f.fit(minf(FACE_MM * _u, room))


## The five of them in one go: a card as wide as the row of faces above it.
func _gauntlet(it: Dictionary) -> MenuWidgets.Card:
	var u := _u
	var card := MenuWidgets.Card.new(0.9 * u)
	card.name = str(it.id)
	card.disabled = it.locked
	card.pressed.connect(func() -> void: chosen.emit(it.id))
	var h := MenuWidgets.hbox(1.4 * u)
	card.content.add_child(h)
	h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.LOCK if it.locked else UiStyle.Glyph.FLAG, UiStyle.INK_DIM if it.locked else UiStyle.BRONZE_HI, 4.4 * u))
	var v := MenuWidgets.vbox(0.1 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(MenuWidgets.heading(it.title, UiStyle.T_LABEL, u, UiStyle.INK_DIM if it.locked else UiStyle.INK, 1))
	v.add_child(MenuWidgets.body(GAUNTLET_LOCKED if it.locked else (GAUNTLET_NOTE if int(it.best) == 0 else "%s Best: %d points." % [GAUNTLET_NOTE, it.best]), u, UiStyle.INK_DIM))
	if it.medal != "":
		h.add_child(MatchArt.Medal.new(it.medal, 5.6 * u))
	return card


## Element, name, and for a trial its medal or the place for one.
func _tile(it: Dictionary) -> MenuWidgets.Card:
	var u := _u
	var card := MenuWidgets.Card.new(0.72 * u)
	card.name = str(it.get("id", ""))
	card.disabled = bool(it.get("locked", false))
	card.size_flags_vertical = Control.SIZE_FILL
	card.pressed.connect(func() -> void: chosen.emit(it.get("id", "")))
	var h := MenuWidgets.hbox(1.0 * u)
	card.content.add_child(h)
	var el := int(it.get("element", -1))
	h.add_child(MenuWidgets.Mark.new(el if el >= 0 else UiStyle.Glyph.DEV, UiStyle.element_color(el) if el >= 0 else UiStyle.INK, 3.8 * u))
	var l := MenuWidgets.label(str(it.get("title", "")), UiStyle.body_font(true), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK, true)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size.y = 5.6 * u
	h.add_child(l)
	if it.get("kind", "") == "trial":
		h.add_child(MatchArt.Medal.new(it.medal, 4.6 * u))
	return card


func _card(it: Dictionary) -> MenuWidgets.Card:
	var u := _u
	var id := str(it.get("id", ""))
	var locked := bool(it.get("locked", false))
	var card := MenuWidgets.Card.new(u)
	card.name = id
	card.disabled = locked
	card.pressed.connect(func() -> void: chosen.emit(it.get("id", "")))
	var h := MenuWidgets.hbox(1.6 * u)
	card.content.add_child(h)
	var trial: bool = it.get("kind", "") == "trial"
	var el := int(it.get("element", -1))
	if trial:
		h.add_child(PathPage.Dial.new(MatchArt.Glyph.TRIAL, UiStyle.element_color(el), 8.0 * u))
	else:
		h.add_child(MenuWidgets.Badge.new(el if el >= 0 else UiStyle.Glyph.DEV, UiStyle.element_color(el) if el >= 0 else UiStyle.INK, 8.0 * u))
	var v := MenuWidgets.vbox(0.2 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(MenuWidgets.heading(str(it.get("title", "")), UiStyle.T_LABEL, u, UiStyle.INK, 1))
	var words: String = "%s. %s %s" % [UiText.trial_goal(id), "You have" if it.state == "done" else "Earns", UiText.technique_name(it.unlock)] if trial else UiText.CARD.get(id, str(it.get("subtitle", "")))
	if words != "":
		v.add_child(MenuWidgets.body(words, u, UiStyle.INK_DIM))
	if locked:
		h.modulate.a = 0.6
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.LOCK, UiStyle.INK_DIM, 3.8 * u))
	elif trial:
		h.add_child(MatchArt.Medal.new(it.medal, 6.2 * u))
	else:
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHEVRON, UiStyle.BRONZE_HI, 3.4 * u))
	return card


## A rival's portrait with the best medal at its foot, or a lock.
class Face extends Control:
	var it := {}

	func _init(item: Dictionary, d: float) -> void:
		it = item
		custom_minimum_size = Vector2(d, d)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Everything drawn, medal included, stays inside a width of `d`.
	func fit(d: float) -> void:
		custom_minimum_size = Vector2(d, d)
		queue_redraw()

	func _draw() -> void:
		var r := size.x * 0.46
		var c := Vector2(size.x * 0.5, r)
		MatchArt.portrait(self, it.rival, c, r, 1.0, it.locked)
		var at := c + Vector2(r * 0.72, r * 0.72)
		if it.locked:
			UiArt.glyph(self, UiStyle.Glyph.LOCK, c, r * 0.38, UiStyle.INK)
		elif it.medal != "":
			MatchArt.medal(self, it.medal, at, r * 0.36)
