class_name UiStyle
extends RefCounted
## Visual system shared by the HUD, touch controls, title and menus: palette, type scale, fonts, glyphs and the Theme.
## Look: dark translucent basalt, thin bronze edges, warm bone-white text, one accent at a time (the active element).
## See docs/ART_DIRECTION.md (Interface) and docs/CONTROLS.md.

## Atlas cells, in order (tools/ui/build_ui_art.py GLYPHS).
enum Glyph { EARTH, WATER, FIRE, AIR, ATTACK, GUARD, EVADE, TARGET, PAUSE, CANCEL, HEALTH, BALANCE,
	FOCUS, FLAG, LOCK, CHECK, TAP, STICK, LOOK, SETTINGS, CHEVRON, PLAY, PATH, DEV,
	GRID, RESET, EXIT, DRAG, KEY, EMBLEM, BOLT, DIAMOND, DIAMOND_FILL, BOOK, PAD, BACK, GREAT }

const ELEMENT_COUNT := 4
const ELEMENT_NAMES: Array[String] = ["Earth", "Water", "Fire", "Air"]
## Element order matches Sim.Element: EARTH, WATER, FIRE, AIR (ochre, clear blue, orange, pale sage).
const ELEMENT_COLORS: Array[Color] = [
	Color(0.80, 0.60, 0.34),
	Color(0.36, 0.70, 0.86),
	Color(0.96, 0.50, 0.22),
	Color(0.75, 0.85, 0.80),
]

const INK := Color(0.955, 0.935, 0.885)            # bone white
const INK_DIM := Color(0.955, 0.935, 0.885, 0.70)  # still >= 4.5:1 on SURFACE
const INK_DARK := Color(0.07, 0.07, 0.08)          # on filled accents
const BRONZE := Color(0.48, 0.415, 0.27)
const BRONZE_HI := Color(0.80, 0.70, 0.47)
const VERDIGRIS := Color(0.44, 0.66, 0.60)
const SURFACE := Color(0.075, 0.08, 0.095, 0.94)
const SURFACE_RAISED := Color(0.145, 0.15, 0.17, 0.94)
const SURFACE_HOVER := Color(0.21, 0.21, 0.225, 0.96)
const LINE := Color(0.80, 0.70, 0.47, 0.22)
const ACCENT := BRONZE_HI
const DANGER := Color(0.95, 0.47, 0.38)
const WARN := Color(0.98, 0.76, 0.36)

const HEALTH := Color(0.94, 0.90, 0.82)
const RIVAL_HEALTH := Color(0.88, 0.46, 0.34)
const BALANCE := Color(0.66, 0.74, 0.84)
const FOCUS := Color(0.93, 0.78, 0.42)
const HEAT := Color(0.98, 0.56, 0.26)

## Type scale in interface millimetres (UiScale.ui_unit). 2.5 mm = 15 pt on an iPhone, 16 pt on an iPad.
const T_CAPTION := 2.5
const T_BODY := 2.7
const T_LABEL := 2.8
const T_HEAD := 3.7
const T_TITLE := 5.4
const T_DISPLAY := 11.0

const FONT_REGULAR := preload("res://assets/fonts/quarter_regular.ttf")
const FONT_BOLD := preload("res://assets/fonts/quarter_bold.ttf")
const FONT_TEXT := preload("res://assets/fonts/quarter_text.ttf")
const FONT_TEXT_BOLD := preload("res://assets/fonts/quarter_text_bold.ttf")

static var _fonts := {}
static var _icons := {}             # drawn once per kind and size: 45 ms of pixels for a page of settings


static func element_color(e: int) -> Color:
	return ELEMENT_COLORS[clampi(e, 0, ELEMENT_COUNT - 1)]


## Draw a glyph centred on `c`, fitting a circle of radius `r`. With `halo` > 0 it stands up from what is under it: a dark
## rim, a lower edge in its own shade, and the face, so that it reads on a bright sky and on every stone of matter.
static func draw_glyph(ci: CanvasItem, id: int, c: Vector2, r: float, color: Color, halo: float = 0.0) -> void:
	if halo > 0.0:
		UiArt.glyph(ci, id, c + Vector2(r * 0.02, r * 0.07), r * 1.12, Color(0, 0, 0, minf(0.85, halo * 1.7) * color.a))
		UiArt.glyph(ci, id, c + Vector2(r * 0.03, r * 0.055), r, Color(color.darkened(0.50), color.a))
	UiArt.glyph(ci, id, c, r, color)


# --- fonts --------------------------------------------------------------------

## Capitals for names, headings, buttons and numbers ("Quarter Court", tools/ui/build_ui_font.py). `track` = extra px per glyph.
static func display_font(bold: bool = true, track: int = 0) -> Font:
	return _variation("d%d_%d" % [int(bold), track], FONT_BOLD if bold else FONT_REGULAR, 0.0, track)


## Sentences ("Quarter Text", the same hand with a lower case), heavier when `strong`. Signs it lacks come from the engine's
## built-in sans.
static func body_font(strong: bool = false) -> Font:
	return _variation("b%d" % int(strong), FONT_TEXT_BOLD if strong else FONT_TEXT, 0.0, 0)


static func _variation(key: String, base: Font, embolden: float, track: int) -> Font:
	if not _fonts.has(key):
		var v := FontVariation.new()
		v.base_font = base
		v.variation_embolden = embolden
		v.spacing_glyph = track
		# Controller prompts (Pads) are letters of their own font, behind every other one.
		v.fallbacks = [ThemeDB.fallback_font, Pads.FONT] if base != ThemeDB.fallback_font else [Pads.FONT]
		_fonts[key] = v
	return _fonts[key]


## The text size of the settings (GameSettings.text_size keeps it up to date).
static var text_scale := 1.0
## How far the names may follow it: buttons, headings and the like have to stand in one line beside each other, and a small phone has no room for more than
## what they are (they are its largest type already). Sentences always get the whole of it. UiScale.ui_unit keeps it up to date.
static var names_max := 1.3


## The next smaller text size, for a card that has no room for the chosen one.
static func text_below(k: float) -> float:
	return 1.15 if k > 1.2 else 1.0


## `c` with the text at size `k`, whatever is chosen: for cards that are built or drawn smaller because they would not fit.
static func with_text(k: float, c: Callable) -> Variant:
	var chosen := text_scale
	text_scale = minf(k, chosen)
	var r: Variant = c.call()
	text_scale = chosen
	return r


## Type size in px for a T_* role; `unit` = UiScale.ui_unit(viewport). Sentences, names and buttons grow with the text size of the settings, headlines
## half as much: they are large already, and have one line to stand on.
static func type_px(mm: float, unit: float) -> int:
	return maxi(8, int(round(mm * unit * (text_scale if mm < T_HEAD else lerpf(1.0, text_scale, 0.5)))))


## The same for what is written in Quarter Court: names, headings, buttons.
static func name_px(mm: float, unit: float) -> int:
	return with_text(names_max, type_px.bind(mm, unit))


const OUTLINE := Color(0.02, 0.025, 0.03, 0.42)


## One line of text with a soft drop shadow: legible over any part of the scene.
static func text(ci: CanvasItem, font: Font, pos: Vector2, s: String, fs: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var o := maxi(2, fs / 9)
	ci.draw_string_outline(font, pos + Vector2(0, o * 0.4), s, align as HorizontalAlignment, width, fs, o * 2, Color(OUTLINE, OUTLINE.a * col.a))
	ci.draw_string(font, pos, s, align as HorizontalAlignment, width, fs, col)


## Plain rounded box for dense tool panels (menus use the cut-corner UiBox).
static func flat_box(bg: Color, border: Color, radius: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s


# --- Theme --------------------------------------------------------------------

## Theme for the title and menu pages. `u` = viewport units per interface millimetre (UiScale.ui_unit).
## `forms` false leaves out sliders and switches, for a card with buttons only.
static func build_theme(u: float, forms: bool = true) -> Theme:
	var t := Theme.new()
	var line := maxf(1.0, 0.14 * u)
	var cut := 1.9 * u
	var body := type_px(T_BODY, u)
	t.default_font = body_font()
	t.default_font_size = body
	t.set_color("font_color", "Label", INK)
	t.set_constant("line_spacing", "Label", 0)

	var normal := UiBox.make(Color(0.155, 0.16, 0.18, 0.92), Color(0.105, 0.11, 0.125, 0.92), Color(BRONZE, 0.75), line, cut, 2.6 * u, 1.2 * u)
	var hover := UiBox.make(Color(0.21, 0.21, 0.225, 0.96), Color(0.14, 0.145, 0.16, 0.96), Color(BRONZE_HI, 0.85), line, cut, 2.6 * u, 1.2 * u)
	var pressed := UiBox.make(Color(0.075, 0.075, 0.085, 0.98), Color(0.13, 0.125, 0.12, 0.98), BRONZE_HI, line * 1.4, cut, 2.6 * u, 1.2 * u)
	var disabled := UiBox.make(Color(0.09, 0.095, 0.11, 0.6), Color(0.075, 0.08, 0.09, 0.6), Color(BRONZE, 0.25), line, cut, 2.6 * u, 1.2 * u)
	var focus := UiBox.make(Color.TRANSPARENT, Color.TRANSPARENT, Color(INK, 0.95), line * 2.0, cut, 2.6 * u, 1.2 * u)
	for ctl in ["Button", "OptionButton"]:
		t.set_font("font", ctl, display_font(true, 1))
		t.set_font_size("font_size", ctl, name_px(T_LABEL, u))
		t.set_color("font_color", ctl, INK)
		t.set_color("font_hover_color", ctl, Color.WHITE)
		t.set_color("font_pressed_color", ctl, BRONZE_HI)
		t.set_color("font_hover_pressed_color", ctl, BRONZE_HI)
		t.set_color("font_focus_color", ctl, Color.WHITE)
		t.set_color("font_disabled_color", ctl, Color(INK, 0.40))
		t.set_stylebox("normal", ctl, normal)
		t.set_stylebox("hover", ctl, hover)
		t.set_stylebox("pressed", ctl, pressed)
		t.set_stylebox("hover_pressed", ctl, pressed)
		t.set_stylebox("disabled", ctl, disabled)
		t.set_stylebox("focus", ctl, focus)

	# The one primary action of a page: solid bronze.
	t.set_type_variation("PrimaryButton", "Button")
	t.set_stylebox("normal", "PrimaryButton", UiBox.make(Color(0.80, 0.70, 0.47), Color(0.62, 0.53, 0.34), Color(0.93, 0.84, 0.62), line, cut, 2.6 * u, 1.2 * u))
	t.set_stylebox("hover", "PrimaryButton", UiBox.make(Color(0.88, 0.78, 0.55), Color(0.70, 0.60, 0.39), Color(1.0, 0.93, 0.74), line, cut, 2.6 * u, 1.2 * u))
	t.set_stylebox("pressed", "PrimaryButton", UiBox.make(Color(0.56, 0.48, 0.31), Color(0.66, 0.57, 0.37), Color(1.0, 0.93, 0.74), line, cut, 2.6 * u, 1.2 * u))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "PrimaryButton", INK_DARK)

	# Navigation rail / tabs: quiet until selected (toggle buttons).
	t.set_type_variation("NavButton", "Button")
	var nav := UiBox.make(Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0.0, cut, 2.6 * u, 1.0 * u)
	var nav_hover := UiBox.make(Color(INK, 0.07), Color(INK, 0.03), Color(0, 0, 0, 0), 0.0, cut, 2.6 * u, 1.0 * u)
	var nav_on := UiBox.make(Color(0.24, 0.225, 0.185, 0.95), Color(0.15, 0.145, 0.13, 0.95), Color(BRONZE, 0.9), line, cut, 2.6 * u, 1.0 * u)
	nav_on.accent_px = 0.6 * u
	nav_on.accent = BRONZE_HI
	t.set_stylebox("normal", "NavButton", nav)
	t.set_stylebox("hover", "NavButton", nav_hover)
	t.set_stylebox("pressed", "NavButton", nav_on)
	t.set_stylebox("hover_pressed", "NavButton", nav_on)
	t.set_color("font_color", "NavButton", Color(INK, 0.82))
	t.set_color("font_pressed_color", "NavButton", INK)
	t.set_color("font_hover_pressed_color", "NavButton", INK)

	# Tabs in a row: like navigation, tighter.
	t.set_type_variation("TabButton", "NavButton")
	for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var from := t.get_stylebox(st, "NavButton") as UiBox
		var tb := UiBox.make(from.fill_top, from.fill_bottom, from.edge, from.edge_px, cut, 1.3 * u, 1.0 * u)
		tb.accent_px = from.accent_px
		tb.accent = from.accent
		t.set_stylebox(st, "TabButton", tb)
	t.set_font_size("font_size", "TabButton", name_px(T_CAPTION, u))
	t.set_font("font", "TabButton", display_font(true, 0))

	# Segments of a choice: like buttons, tighter. The chosen one stays dark, with a bright edge and the bar of the menu rail: the gold plate is
	# for what starts something.
	t.set_type_variation("SegmentButton", "Button")
	var on := UiBox.make(nav_on.fill_top, nav_on.fill_bottom, BRONZE_HI, line * 1.6, cut, 1.3 * u, 1.0 * u)
	var on_hover := UiBox.make(nav_on.fill_top.lightened(0.05), nav_on.fill_bottom.lightened(0.05), BRONZE_HI.lightened(0.2), line * 1.6, cut, 1.3 * u, 1.0 * u)
	for q: Array in [["normal", normal], ["hover", hover], ["pressed", on], ["hover_pressed", on_hover]]:
		var sb := q[1] as UiBox
		var seg := UiBox.make(sb.fill_top, sb.fill_bottom, sb.edge, sb.edge_px, cut, 1.3 * u, 1.0 * u)
		if sb == on or sb == on_hover:
			seg.accent_px = nav_on.accent_px
			seg.accent = BRONZE_HI
		t.set_stylebox(q[0], "SegmentButton", seg)
	t.set_font_size("font_size", "SegmentButton", name_px(T_CAPTION, u))
	t.set_font("font", "SegmentButton", display_font(true, 0))
	t.set_color("font_pressed_color", "SegmentButton", INK)
	t.set_color("font_hover_pressed_color", "SegmentButton", Color.WHITE)

	# A row of a list with words of its own (the Look page): the chosen one stays dark, marked like the menu rail.
	t.set_type_variation("ChoiceRow", "Button")
	t.set_stylebox("normal", "ChoiceRow", normal)
	t.set_stylebox("hover", "ChoiceRow", hover)
	t.set_stylebox("pressed", "ChoiceRow", nav_on)
	t.set_stylebox("hover_pressed", "ChoiceRow", nav_on)

	# Toggle rows: flat, the switch carries the state.
	t.set_font("font", "CheckButton", body_font())
	t.set_font_size("font_size", "CheckButton", body)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "CheckButton", INK)
	var row := UiBox.make(Color.TRANSPARENT, Color.TRANSPARENT, Color.TRANSPARENT, 0.0, cut * 0.6, 1.4 * u, 0.6 * u)
	var row_hover := UiBox.make(Color(INK, 0.06), Color(INK, 0.03), Color.TRANSPARENT, 0.0, cut * 0.6, 1.4 * u, 0.6 * u)
	for st in ["normal", "pressed", "disabled"]:
		t.set_stylebox(st, "CheckButton", row)
	t.set_stylebox("hover", "CheckButton", row_hover)
	t.set_stylebox("hover_pressed", "CheckButton", row_hover)
	t.set_stylebox("focus", "CheckButton", focus)

	var panel := UiBox.make(Color(0.115, 0.12, 0.138, 0.93), Color(0.055, 0.06, 0.072, 0.95), Color(BRONZE, 0.95), line * 1.2, 4.2 * u, 3.2 * u, 3.0 * u)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "PopupPanel", panel)

	if forms:
		_add_forms(t, u)

	# Scrollbars: slim, only a position cue (pages scroll by dragging anywhere).
	var sb := UiBox.make(Color(INK, 0.05), Color(INK, 0.05), Color.TRANSPARENT, 0.0, 0.0, 0.45 * u, 0.0)
	var sg := UiBox.make(Color(BRONZE_HI, 0.55), Color(BRONZE_HI, 0.55), Color.TRANSPARENT, 0.0, 0.0, 0.45 * u, 0.0)
	t.set_stylebox("scroll", "VScrollBar", sb)
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(st, "VScrollBar", sg)
	t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	t.set_constant("separation", "VBoxContainer", int(round(1.4 * u)))
	t.set_constant("separation", "HBoxContainer", int(round(1.6 * u)))
	return t


const SWITCH_MM := Vector2(8.0, 4.2)


## Sliders and switches of a theme.
static func _add_forms(t: Theme, u: float) -> void:
	# Sliders: thin track, bronze fill, large diamond grab.
	var track := UiBox.make(Color(INK, 0.20), Color(INK, 0.20), Color.TRANSPARENT, 0.0, 0.0, 0.0, 0.45 * u)
	var filled := UiBox.make(BRONZE_HI, BRONZE_HI, Color.TRANSPARENT, 0.0, 0.0, 0.0, 0.45 * u)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	var d := int(round(5.6 * u))
	var grab := _diamond_icon(d, INK)
	var grab_hi := _diamond_icon(d, Color(1.0, 0.90, 0.66))
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", grab_hi)
	t.set_icon("grabber_disabled", "HSlider", grab)
	t.set_constant("center_grabber", "HSlider", 0)

	var sw := int(round(SWITCH_MM.x * u))
	var sh := int(round(SWITCH_MM.y * u))
	for on in [false, true]:
		var ic := _switch_icon(sw, sh, on)
		var nm := "checked" if on else "unchecked"
		for suffix in ["", "_disabled", "_mirrored", "_disabled_mirrored"]:
			t.set_icon(nm + suffix, "CheckButton", ic)
	t.set_constant("h_separation", "CheckButton", int(round(2.0 * u)))


## Anti-aliased icon from a signed distance function (px, negative inside), kept for the next page.
static func _sdf_icon(key: String, w: int, h: int, shade: Callable) -> Texture2D:
	if _icons.has(key):
		return _icons[key]
	if _icons.size() >= 24:             # a desktop window being resized
		_icons.clear()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, shade.call(Vector2(x + 0.5, y + 0.5)))
	_icons[key] = ImageTexture.create_from_image(img)
	return _icons[key]


static func _over(dst: Color, src: Color, cover: float) -> Color:
	var a := src.a * cover
	var out_a := a + dst.a * (1.0 - a)
	if out_a <= 0.0:
		return Color(src, 0.0)
	var c := (Color(src, 1.0) * a + Color(dst, 1.0) * dst.a * (1.0 - a)) / out_a
	return Color(c.r, c.g, c.b, out_a)


static func _diamond_icon(d: int, col: Color) -> Texture2D:
	d = maxi(d, 10)
	var c := Vector2(d, d) * 0.5
	return _sdf_icon("diamond %d %s" % [d, col.to_html()], d, d, func(p: Vector2) -> Color:
		var q := (p - c).abs()
		var dist := (q.x + q.y - d * 0.42) * 0.7071
		var o := _over(Color(0, 0, 0, 0), Color(0.04, 0.04, 0.05, 0.85), clampf(1.0 - (dist - d * 0.045), 0.0, 1.0))
		o = _over(o, col, clampf(0.5 - dist, 0.0, 1.0))
		return _over(o, Color(BRONZE, 0.9), clampf(0.5 - (dist + d * 0.20), 0.0, 1.0)))


## Slanted switch: hollow and grey when off, filled bronze with a dark check side when on (readable without colour).
## `part` "": all of it, "box": without the knob, "knob": the knob alone.
static func _switch_icon(w: int, h: int, on: bool, part: String = "") -> Texture2D:
	w = maxi(w, 20)
	h = maxi(h, 10)
	var lw := maxf(1.2, h * 0.07)
	return _sdf_icon("switch %d %d %s %s" % [w, h, on, part], w, h, func(p: Vector2) -> Color:
		var skew := (h * 0.5 - p.y) * 0.5
		var x := p.x - skew
		var pad := h * 0.27 + 1.0
		var box := maxf(absf(x - w * 0.5) - (w * 0.5 - pad), absf(p.y - h * 0.5) - (h * 0.5 - 1.0))
		var o := Color(0, 0, 0, 0)
		if part != "knob":
			if on:
				o = _over(o, Color(BRONZE_HI, 1.0), clampf(0.5 - box, 0.0, 1.0))
			else:
				o = _over(o, Color(0.03, 0.035, 0.04, 0.8), clampf(0.5 - box, 0.0, 1.0))
				o = _over(o, Color(INK, 0.62), clampf(0.5 - (absf(box + lw * 0.5) - lw * 0.5), 0.0, 1.0))
		if part == "box":
			return o
		var kw := (w * 0.5 - pad) * 0.44
		var kx := w * 0.5 + switch_way(w, h) * (0.5 if on else -0.5)
		var knob := maxf(absf(x - kx) - kw, absf(p.y - h * 0.5) - (h * 0.5 - 1.0 - h * 0.14))
		return _over(o, Color(0.09, 0.09, 0.10) if on else Color(INK, 0.75), clampf(0.5 - knob, 0.0, 1.0)))


## How far the knob of a switch of that size travels.
static func switch_way(w: int, h: int) -> float:
	var pad := h * 0.27 + 1.0
	return ((w * 0.5 - pad) * 0.56 - h * 0.14) * 2.0


## The switch in pieces, for its way from one side to the other: box off, box on, knob off, knob on.
static func switch_parts(u: float) -> Array[Texture2D]:
	var w := int(round(SWITCH_MM.x * u))
	var h := int(round(SWITCH_MM.y * u))
	return [_switch_icon(w, h, false, "box"), _switch_icon(w, h, true, "box"), _switch_icon(w, h, false, "knob"), _switch_icon(w, h, true, "knob")]
