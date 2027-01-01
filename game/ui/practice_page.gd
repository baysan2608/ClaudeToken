class_name PracticePage
extends VBoxContainer
## Practice: free play, the five rivals (and, once they come back, their second meetings) with their level, trials, open drills, and the lab switch. Built from
## Scenarios.practice_items; items without a group land with the drills. On a phone everything but the rivals is a small
## tile, two in a row, so that free play, the rivals and their level are in view at once and the rest is one swipe away; both meetings
## share one row of faces there, with a switch in its heading, and their level is one button beside it.

signal chosen(id: Variant)
signal difficulty_picked(level: int)
signal lab_mode_picked(on: bool)
signal place_picked(court: String, light: String)
signal land_light_picked(light: String)

const GROUPS: Array[String] = ["Free play", "Duels", SECOND, OpenLand.TITLE, QUIET, "Trials", Answers.TITLE, "Drills"]
const SECOND := "Second meetings"
const QUIET := "Quiet Hour"
const GROUP_NOTES := {OpenLand.TITLE: "No walls, and everything can be broken", QUIET: "Alone, and four finds in each", "Trials": "A medal and a technique each", Answers.TITLE: "One attack, every way out of it"}
const GAUNTLET_NOTE := "All five on one life, a boon after each."
const GAUNTLET_LOCKED := "Opens when you have beaten Mason"
const CONTINUE_RUN := "Continue the run"
const CONTINUE_DAY := "Continue the day's run"
const CONTINUE_OLD_DAY := "Run of an earlier day"
const VARIED_NOTE := "All five on one life, every run different."
const DAY_NOTE := "The same for everybody, new tomorrow."
const DAY_BEST := " Today's best: %d points."
const RUN_NOTE := "Fight %d of %d. %s, %d health, %d boon%s."
const LOCKED_NOTE := "Each one opens on the Training Path"
const FACE_MM := 10.6            # a rival's portrait, where the page is wide enough for five of them
const FACE_PHONE_MM := 8.5
const FACE_MIN_MM := 7.0
const PLACE_PHONE_MM := 13.4     # height of a court's picture on a phone, where the stamps under the faces must still show; elsewhere at least and at most
const PLACE_LOW_MM := 11.4       # large text on the smallest phone: free play is on the page then
const PLACE_MM := 10.0
const PLACE_MAX_MM := 17.0

var play: Container               # on a phone the tiles of free play: SettingsPanel seats them in the head of the page where they fit

var _u := 8.0
var _small := false

static var _shown := -1          # the meeting that was switched to last: 0 first, 1 second, -1 none in this session


## `progress` may be null (no level and no lab switch then). `columns`: how many full cards fit side by side.
## `settings`: where free practice's court and light are kept (null: no choice of either).
func _init(items: Array[Dictionary], progress: Progression, u: float, columns: int, settings: GameSettings = null) -> void:
	_u = u
	_small = columns < 2
	add_theme_constant_override("separation", int((0.75 if _small else 1.2) * u))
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
			if g != SECOND or not _small:
				var head := MenuWidgets.section(g, u, LOCKED_NOTE if shut and not _small else ("Four finds in each" if g == QUIET and _small else ("" if g == OpenLand.TITLE and _small else GROUP_NOTES.get(g, ""))))
				head.name = "Head" + g.replace(" ", "")
				add_child(head)
				if g == "Duels" and _small and progress != null:
					head.add_child(_level_button(progress.difficulty))
		if g == "Duels":
			add_child(_rivals(list))
			if not list.all(func(it: Dictionary) -> bool: return it.locked):      # else the line under them says it all
				_tell(list, get_node("Rivals"), progress)
			_shelf(list, "MarksRivals")
			if _small and list.any(func(it: Dictionary) -> bool: return it.locked):      # the heading has the level in it
				add_child(MenuWidgets.body(LOCKED_NOTE, u, UiStyle.INK_DIM))
		if g == SECOND:
			add_child(_rivals(list, "Second"))
			_tell(list, get_node("Second"), progress)
			_shelf(list, "MarksSecond")
			if _small:
				_one_row(progress)
		if g == (SECOND if items.any(func(it: Dictionary) -> bool: return it.get("group", "") == SECOND) else "Duels"):
			if progress != null and not _small:
				add_child(level_row(progress.difficulty, u, func(i: int) -> void: difficulty_picked.emit(i)))
			for run in items.filter(func(it: Dictionary) -> bool: return it.get("group", "") == "Gauntlet"):
				add_child(_gauntlet(run))
		if g == "Duels" or g == SECOND:
			continue
		if g == OpenLand.TITLE:
			add_child(_open_land(list[0], settings))
			continue
		if g == QUIET:
			add_child(_quiet(list, settings))
			continue
		if g == Answers.TITLE:
			var room := answer_grid(list, u, columns, func(id: String) -> void: chosen.emit(id))
			room.name = "Answers"
			add_child(room)
			continue
		var cells: Array[Control] = []
		for it: Dictionary in list:
			cells.append(_tile(it) if _small else _card(it))
		var tiles := MenuWidgets.grid(maxi(2, columns), cells, u)
		tiles.name = g.replace(" ", "")
		add_child(tiles)
		if g == "Free play" and _small:
			play = tiles
		if g != "Free play":              # what those two are the pictures under them say
			_tell(list, tiles, progress)
		# Free play's court and light, right under the cards they are for.
		if g == "Free play" and settings != null:
			add_child(_place_row(settings))
	if progress != null:
		add_child(MenuWidgets.section("Lab", u))
		var lab := MenuWidgets.Switch.new("Every technique unlocked, for trying things out")
		lab.name = "LabMode"
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.custom_minimum_size.y = 7.6 * u
		lab.button_pressed = progress.lab_mode
		lab.toggled.connect(func(on: bool) -> void: lab_mode_picked.emit(on))
		add_child(lab)


## The attacks of the room of answers, one key each: whose element, its name, and how many answers were found, or the stamp for all of them. `now` is
## the one at hand (the pause page of the room).
static func answer_grid(list: Array, u: float, columns: int, on_pick: Callable, now: String = "") -> GridContainer:
	var cells: Array[Control] = []
	for it: Dictionary in list:
		var card := MenuWidgets.Card.new(0.72 * u)
		card.name = String(it.id).get_slice("@", 1)
		card.size_flags_vertical = Control.SIZE_FILL
		card.pressed.connect(func() -> void: on_pick.call(it.id))
		card.accessibility_name = "%s: %d of %d answers" % [it.title, it.found, it.of]
		var h := MenuWidgets.hbox(1.0 * u)
		card.content.add_child(h)
		h.add_child(MenuWidgets.Mark.new(int(it.element), UiStyle.element_color(int(it.element)), 3.6 * u))
		var l := MenuWidgets.label(it.title, UiStyle.body_font(true), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.BRONZE_HI if it.id == now else UiStyle.INK, true)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.custom_minimum_size.y = 5.6 * u
		h.add_child(l)
		if it.state == "done":
			h.add_child(MarkStamps.Row.new([{"key": it.id, "done": true}], 4.4 * u))
		else:
			var n := MenuWidgets.label("%d of %d" % [it.found, it.of], UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK_DIM)
			n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			h.add_child(n)
		cells.append(card)
	return MenuWidgets.grid(maxi(2, columns), cells, u)


## "Rivals: Relaxed | Standard | Expert". Also on the Settings page.
static func level_row(level: int, u: float, on_pick: Callable) -> HBoxContainer:
	var h := MenuWidgets.hbox(1.6 * u)
	h.name = "Level"
	var l := MenuWidgets.label("Rivals", UiStyle.body_font(), UiStyle.type_px(UiStyle.T_BODY, u), UiStyle.INK)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	h.add_child(MenuWidgets.segments(Rivals.LEVEL_NAMES, level, u, on_pick))
	return h


## "Level: Standard", which goes from level to level like the light above it. Beside the switch of the meetings the word "Level" is left out (meta "bare").
func _level_button(level: int) -> HBoxContainer:
	var now := [level]
	var seg := MenuWidgets.segments(["Level: " + Rivals.LEVEL_NAMES[level]], -1, _u, Callable())
	seg.name = "Level"
	seg.size_flags_horizontal = Control.SIZE_SHRINK_END
	var b := seg.get_child(0) as Button
	b.toggle_mode = false
	b.accessibility_name = "Level: " + Rivals.LEVEL_NAMES[level]
	b.set_meta("level", level)
	b.pressed.connect(func() -> void:
		now[0] = (now[0] + 1) % Rivals.LEVEL_NAMES.size()
		_name_level(b, now[0])
		difficulty_picked.emit(now[0]))
	return seg


static func _name_level(b: Button, level: int) -> void:
	b.set_meta("level", level)
	b.accessibility_name = "Level: " + Rivals.LEVEL_NAMES[level]
	b.text = (String(Rivals.LEVEL_NAMES[level]) if b.has_meta("bare") else b.accessibility_name).to_upper()


## How wide the tiles of free play are when their names stand in one line, with the signs of their elements or without.
func play_width(signs: bool) -> float:
	var w := 0.0
	for card: Control in play.get_children():
		var l := card.find_children("*", "Label", true, false)[0] as Label
		card.custom_minimum_size.x = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x + (3.6 * 0.72 + 0.8 + (4.8 if signs else 0.0)) * _u
		((l.get_parent() as Control).get_child(0) as Control).visible = signs
		w += card.custom_minimum_size.x
	return w + play.get_theme_constant("h_separation")


## The three courts as they look, and on the chosen one the lights it has: where the two free play cards above are played.
func _place_row(settings: GameSettings) -> BoxContainer:
	var u := _u
	var box := MenuWidgets.vbox(0)
	box.name = "Place"
	var row := MenuWidgets.hbox(0.9 * u)
	row.name = "Court"
	box.add_child(row)
	var lights := PlaceArt.Lights.new(u)
	var group := ButtonGroup.new()
	var cards := {}
	for id in GameSettings.COURTS:
		var known := ArenaView.themes_for(id)
		var card := PlaceArt.CourtCard.new(id, GameSettings.COURT_NAMES[id], settings.light if settings.light in known else known[0], u)
		card.button_group = group
		card.button_pressed = id == settings.court
		card.custom_minimum_size.y = PLACE_MM * u
		card.pressed.connect(func() -> void:
			if settings.court == id:
				return
			place_picked.emit(id, settings.light)
			card.picture.show_place(id, settings.light)
			row.queue_sort()
			lights.card = card
			lights.offer(known, settings.light))
		row.add_child(card)
		cards[id] = card
	row.sort_children.connect(func() -> void:
		var room := get_viewport_rect().size
		var h := (PLACE_PHONE_MM if play.get_parent() != self else PLACE_LOW_MM) * u if _small and room.y < room.x else clampf((cards[settings.court] as Control).size.x * 0.5, PLACE_MM * u, PLACE_MAX_MM * u)
		for c: Control in cards.values():
			c.custom_minimum_size.y = h
			c.size_flags_stretch_ratio = 2.0 if _small and c == cards[settings.court] else 1.0      # on a phone the chosen one has half the row
		lights._place.call_deferred())
	box.add_child(lights)
	lights.card = cards[settings.court]
	lights.offer(ArenaView.themes_for(settings.court), settings.light)
	lights.picked.connect(func(l: String) -> void:
		place_picked.emit(settings.court, l)
		(cards[settings.court] as PlaceArt.CourtCard).picture.show_place(settings.court, settings.light))
	return box


## The open land: one wide picture of it with its lights. A tap goes there, in the light that was picked last.
func _open_land(it: Dictionary, settings: GameSettings) -> BoxContainer:
	var u := _u
	var box := MenuWidgets.vbox(0)
	box.name = "Land"
	var lights_of := ArenaView.themes_for("wild")
	var now := [settings.land_light if settings != null else OpenLand.LIGHT]
	var card := PlaceArt.CourtCard.new("wild", it.title, now[0], u)
	card.name = String(it.id)
	card.toggle_mode = false
	var least := (PLACE_PHONE_MM + 1.6 if _small else PLACE_MAX_MM + 3.0) * u
	card.custom_minimum_size.y = least
	card.picture.lit = 1.0
	card.picture.focus = Vector2(0.5, 0.75)
	card.pressed.connect(func() -> void: chosen.emit(OpenLand.start_id(now[0])))
	box.add_child(card)
	var lights := PlaceArt.Lights.new(u)
	box.add_child(lights)
	lights.card = card
	lights.offer(lights_of, now[0])
	card.resized.connect(func() -> void:
		card.custom_minimum_size.y = maxf(least, roundf(card.size.x * 0.4))      # wide, but high enough for the river and the one who looks out
		lights._place.call_deferred())
	lights.picked.connect(func(l: String) -> void:
		now[0] = l
		card.picture.show_place("wild", l)
		land_light_picked.emit(l))
	return box


## The courts to walk through alone, side by side: how each looks, and how much of what it hides was found. A tap goes there, in the light that free
## play has chosen for that court, else in its own.
func _quiet(list: Array, settings: GameSettings) -> HBoxContainer:
	var u := _u
	var h := MenuWidgets.hbox(0.8 * u)
	h.name = "Quiet"
	for it: Dictionary in list:
		var light := func() -> String: return settings.light if settings != null and settings.court == it.arena and settings.light in ArenaView.themes_for(it.arena) else ""
		var card := MenuWidgets.Card.new(0.6 * u)
		card.name = String(it.id)
		card.accessibility_name = "%s: %s, %d of %d found" % [QUIET, it.title, it.found, it.of]
		card.pressed.connect(func() -> void: chosen.emit(it.id if light.call() == "" else it.id + "@" + light.call()))
		var look := PlaceArt.Picture.new([it.arena, it.light if light.call() == "" else light.call()], PlaceArt.Shade.FOOT, 0.42 * u)
		look.lit = PlaceArt.REST
		card.add_child(look)
		card.move_child(look, 0)
		if settings != null:
			place_picked.connect(func(_c: String, _l: String) -> void: look.show_place(it.arena, it.light if light.call() == "" else light.call()))
		var row := MenuWidgets.hbox(0.6 * u)
		row.custom_minimum_size.y = (PLACE_MM - 2.6) * u       # the edges of the card make up the rest
		card.content.add_child(row)
		var n := MenuWidgets.heading(it.title, UiStyle.T_CAPTION, u, UiStyle.INK, 0)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		n.size_flags_vertical = Control.SIZE_FILL
		row.add_child(n)
		if it.found >= it.of:
			row.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK, UiStyle.BRONZE_HI, 3.0 * u))
		else:
			var c := MenuWidgets.label("%d of %d" % [it.found, it.of], UiStyle.body_font(true), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK)
			c.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			c.size_flags_vertical = Control.SIZE_FILL
			row.add_child(c)
		h.add_child(card)
	return h


## The five, side by side: face, name, best medal. Faces and names are as large as a fifth of the page allows.
func _rivals(list: Array, nm: String = "Rivals") -> HBoxContainer:
	var u := _u
	var h := MenuWidgets.hbox(0.8 * u)
	h.name = nm
	h.resized.connect(_fit_rivals.bind(h))
	for it: Dictionary in list:
		var locked: bool = it.locked
		var card := MenuWidgets.Card.new(0.6 * u)
		card.name = String(it.id)
		card.disabled = locked
		card.pressed.connect(func() -> void: chosen.emit(it.id))
		var home := PlaceArt.Picture.new(PlaceArt.home(it.rival), PlaceArt.Shade.FOOT, 0.42 * u)       # the court they are at home in
		home.lit = 0.3 if locked else PlaceArt.REST
		card.add_child(home)
		card.move_child(home, 0)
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


## Under each face what was shown to that rival; a tap brings up the words. Not there before the first win, and on a phone not before the first
## mark: a row of empty places says nothing there, and the line under the faces counts them (_tell).
func _shelf(list: Array, nm: String) -> void:
	if not list.any(func(it: Dictionary) -> bool: return it.has("marks")) or _small and not _any_mark(list):
		return
	var shelf := MarkStamps.Shelf.new(list.map(func(it: Dictionary) -> Dictionary: return {"name": it.title, "marks": it.get("marks", [])}), _u, 0.8 * _u)
	shelf.name = nm
	add_child(shelf)


static func _any_mark(list: Array) -> bool:
	return list.any(func(it: Dictionary) -> bool: return MarkStamps.done_count(it.get("marks", [])) > 0)


## On a phone, where tiles and faces have no room for words: one line under them about the one at hand. That is the one under the finger or the focus, before
## that the one played last, or the first that is open.
func _tell(list: Array, cards: Control, progress: Progression) -> void:
	if not _small or list.is_empty():
		return
	var l := MenuWidgets.label("", UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, _u), UiStyle.INK_DIM, true)
	l.name = "About" + cards.name
	add_child(l)
	var bare := not _any_mark(list)          # no row of stamps then
	var words := func(it: Dictionary) -> String:
		var marks: Array = it.get("marks", [])
		return about(it) + (". %d of %d marks" % [MarkStamps.done_count(marks), marks.size()] if bare and not marks.is_empty() else "")
	var at: Dictionary = list[0]
	for it: Dictionary in list:
		var say := func() -> void: l.text = words.call(it)
		var c := cards.get_node(NodePath(String(it.id))) as BaseButton
		c.button_down.connect(say)
		c.focus_entered.connect(say)
		c.mouse_entered.connect(say)
		if progress != null and progress.last_scenario == it.id and not it.locked or at.locked and not it.locked:
			at = it
	l.text = words.call(at)


## One sentence about an item.
static func about(it: Dictionary) -> String:
	if it.get("locked", false) and not UiText.CARD.has(it.id):      # how the rivals open stands under them already
		return "%s: %s" % [it.title, LOCKED_NOTE.to_lower().replace("training path", "Training Path")]
	var words := UiText.trial_goal(it.id) if it.get("kind", "") == "trial" else String(UiText.CARD.get(it.id, it.get("subtitle", "")))
	return "%s: %s" % [it.title, words.get_slice(". ", 0).trim_suffix(".")]


## First and second meetings take turns in one row. It opens on those the player is at.
func _one_row(progress: Progression) -> void:
	var rows: Array[Control] = [get_node("Rivals"), get_node("Second")]
	var shelves: Array[Control] = [get_node_or_null("MarksRivals"), get_node_or_null("MarksSecond")]
	var at := _shown
	if at < 0:
		at = 1 if progress != null and (TrainingPath.next_open(progress).ends_with("_2") or progress.last_scenario.get_slice("@", 0).ends_with("_2")) else 0
	var told: Array[Control] = [get_node_or_null("AboutRivals"), get_node_or_null("AboutSecond")]
	var turn := func(i: int) -> void:
		for k in 2:
			if told[k] != null:
				told[k].visible = k == i
			rows[k].visible = k == i
			if shelves[k] != null:
				shelves[k].visible = k == i
	var show := func(i: int) -> void:
		_shown = i
		turn.call(i)
	turn.call(at)
	var seg := MenuWidgets.segments(["First meeting", "Second"], at, _u, show)
	seg.name = "Meeting"
	seg.size_flags_horizontal = Control.SIZE_SHRINK_END
	var head := get_node("HeadDuels")
	head.add_theme_constant_override("separation", int(0.8 * _u))        # three keys in one row on the narrowest screens
	head.add_child(seg)
	if head.has_node("Level"):
		head.move_child(seg, head.get_node("Level").get_index())
		var b := head.get_node("Level").get_child(0) as Button
		b.set_meta("bare", true)
		_name_level(b, b.get_meta("level"))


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
		f.fit(minf((FACE_PHONE_MM if _small else FACE_MM) * _u, room))


## The five of them in one go: a card as wide as the row of faces above it. A run that was left goes on from this card, and
## a small button beside it starts another. Once Gauntlet.day_open the run of the day has a card of its own, which works the same way: both can wait at once.
func _gauntlet(it: Dictionary) -> Control:
	var today: Dictionary = it.get("today", {})
	var first := _run_row(_run_card(it), it.get("run", {}), "New run", func() -> String: return Gauntlet.ID)
	if today.is_empty():
		return first
	# The date is read when the button is pressed: the page may have been open since before midnight.
	var begin := func() -> String: return Gauntlet.day_id(Gauntlet.today())
	var waits: Dictionary = today.run
	var second := _run_row(_day_card(today, begin), waits, "Again" if int(waits.get("day", 0)) == int(today.day) else "Today's", begin)
	var both := MenuWidgets.grid(1 if _small or not (it.get("run", {}) as Dictionary).is_empty() or not waits.is_empty() else 2, [first, second], _u)
	both.name = "Runs"
	return both


func _day_card(d: Dictionary, begin: Callable) -> MenuWidgets.Card:
	var u := _u
	var on: Dictionary = d.run
	var card := MenuWidgets.Card.new(0.9 * u)
	card.name = "RunOfTheDay"
	card.pressed.connect(func() -> void: chosen.emit(on.get("id", begin.call())))
	var h := MenuWidgets.hbox(1.4 * u)
	card.content.add_child(h)
	h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.FLAG, UiStyle.BRONZE_HI, 4.4 * u))
	var v := MenuWidgets.vbox(0.1 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(MenuWidgets.heading(UiText.DAY_RUN if on.is_empty() else (CONTINUE_DAY if int(on.day) == int(d.day) else CONTINUE_OLD_DAY), UiStyle.T_LABEL, u, UiStyle.INK, 1))
	v.add_child(MenuWidgets.body(DAY_NOTE + (DAY_BEST % d.best if int(d.best) > 0 else "") if on.is_empty() else _where(on), u, UiStyle.INK_DIM))
	return card


static func _where(on: Dictionary) -> String:
	return RUN_NOTE % [on.fight, Gauntlet.fight_count(), on.level, on.health, on.boons, "" if int(on.boons) == 1 else "s"]


## The card of a run, and beside one that waits the button that begins another: `id` tells which.
func _run_row(card: MenuWidgets.Card, on: Dictionary, word: String, id: Callable) -> Control:
	if on.is_empty():
		return card
	var h := MenuWidgets.hbox(0.8 * _u)
	h.name = "Run" if word == "New run" else "DayRun"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(card)
	var b := MenuWidgets.button(word, -1, _u, &"SegmentButton")
	b.name = "NewRun" if word == "New run" else "NewDayRun"
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(func() -> void: chosen.emit(id.call()))
	h.add_child(b)
	return h


func _run_card(it: Dictionary) -> MenuWidgets.Card:
	var u := _u
	var on: Dictionary = it.get("run", {})
	var card := MenuWidgets.Card.new(0.9 * u)
	card.name = str(it.id)
	card.disabled = it.locked
	card.pressed.connect(func() -> void: chosen.emit(on.get("id", it.id)))
	var h := MenuWidgets.hbox(1.4 * u)
	card.content.add_child(h)
	h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.LOCK if it.locked else UiStyle.Glyph.FLAG, UiStyle.INK_DIM if it.locked else UiStyle.BRONZE_HI, 4.4 * u))
	var v := MenuWidgets.vbox(0.1 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(MenuWidgets.heading(it.title if on.is_empty() else CONTINUE_RUN, UiStyle.T_LABEL, u, UiStyle.INK_DIM if it.locked else UiStyle.INK, 1))
	if not on.is_empty():
		v.add_child(MenuWidgets.body(_where(on), u, UiStyle.INK_DIM))
	else:
		var note := VARIED_NOTE if it.get("varied", false) else GAUNTLET_NOTE
		v.add_child(MenuWidgets.body(GAUNTLET_LOCKED if it.locked else (note if int(it.best) == 0 else "%s Best: %d points." % [note, it.best]), u, UiStyle.INK_DIM))
	if it.medal != "":
		h.add_child(MatchArt.Medal.new(it.medal, 5.6 * u, int(it.get("level", -1))))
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
		h.add_child(WayPage.Dial.new(MatchArt.Glyph.TRIAL, UiStyle.element_color(el), 8.0 * u))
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
			MatchArt.medal(self, it.medal, at, r * 0.36, 1.0, int(it.get("level", -1)))
