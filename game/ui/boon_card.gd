class_name BoonCard
extends PanelContainer
## Between two fights of the Gauntlet: how the last one ended, the health carried over, who waits next, and three boons to
## choose from. Stands where the result card stands and wakes up like it (MatchHud builds and places both); the boons are
## real buttons, so a thumb, a mouse, the keyboard and a gamepad choose the same way.

signal picked(id: String)

const BUTTONS_AT := 1.3             # later than any blow still being mashed, and than GameActivity.RESULT_LOCK_S

var t := 0.0
var cards: Array[MenuWidgets.Card] = []

var _live := false


## d: {t, fight, fights, mended, next, offer} (MatchHud.boon_data).
func _init(d: Dictionary, u: float, _w: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	theme = UiStyle.build_theme(u, false)
	add_theme_stylebox_override("panel", UiBox.make(Color(0.115, 0.12, 0.138, 0.95), Color(0.055, 0.06, 0.072, 0.96), Color(UiStyle.BRONZE, 0.95), maxf(1.0, 0.17 * u), 3.6 * u, 2.2 * u, 1.4 * u))
	var col := MenuWidgets.vbox(0.7 * u)
	add_child(col)
	var top := MenuWidgets.hbox(1.4 * u)
	col.add_child(top)
	var words := MenuWidgets.vbox(0.2 * u)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(words)
	words.add_child(MenuWidgets.heading("Choose a boon", 3.3, u, UiStyle.INK, 1))
	words.add_child(MenuWidgets.body("Next: %s, with %d health" % [d.next, roundi(d.mended)], u))
	var pips := MenuWidgets.Pips.new(d.fight, d.fights, 2.4 * u)
	pips.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(pips)
	for id: String in d.offer:
		var b: Dictionary = Gauntlet.BOONS[id]
		var c := MenuWidgets.Card.new(0.7 * u)
		c.name = id
		c.disabled = true
		c.pressed.connect(func() -> void:
			if _live:
				picked.emit(id))
		var h := MenuWidgets.hbox(1.4 * u)
		c.content.add_child(h)
		h.add_child(MenuWidgets.Badge.new(int(b.element), UiStyle.element_color(int(b.element)), 5.8 * u))
		var v := MenuWidgets.vbox(0.1 * u)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(MenuWidgets.heading(b.name, UiStyle.T_LABEL, u, UiStyle.INK, 1))
		v.add_child(MenuWidgets.label(b.text, UiStyle.body_font(false), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK, true))
		col.add_child(c)
		cards.append(c)
	advance(d, false)


func live() -> bool:
	return _live


func focus_primary() -> void:
	if _live and is_inside_tree():
		MenuWidgets.focus(cards[0])


func advance(d: Dictionary, still: bool) -> void:
	t = d.t
	modulate.a = 1.0 if still else smoothstep(0.0, 0.2, t)
	for i in cards.size():
		cards[i].modulate.a = 1.0 if still else smoothstep(0.25 + 0.15 * i, 0.55 + 0.15 * i, t)
	if t >= BUTTONS_AT and not _live:
		_live = true
		for c in cards:
			c.disabled = false
		focus_primary()
