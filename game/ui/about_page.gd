class_name AboutPage
extends MenuWidgets.Scroll
## About: the game's name and version, credits, and the licences of the engine and of everything built into it, read from
## the running engine (Engine.get_license_text, get_copyright_info, get_license_info). That is a few hundred kilobytes of
## text, so it is laid out piece by piece: enough for the screen at first, more as the reader gets near its end.

const PIECE := 1400                 # characters per label
const PIECES_PER_FRAME := 3
const AHEAD := 1.5                  # pages of text kept ready below the visible one

## The Game (weakly): has ending_open(), watch_ending(), prologue_open(), watch_prologue() and how_it_runs(). Null in tools that show the menu alone.
static var host: WeakRef = null

var _box: VBoxContainer
var _ending: VBoxContainer          # "Watch the ending", there once the Warden is beaten
var _first: VBoxContainer           # "Play the first night", there once it was played or passed by
var _runs: VBoxContainer            # "How it runs on this device", there once something was played (RunReport)
var _runs_text: Label
var _queue: Array[Array] = []       # [text, is a heading]
var _at := 0


func _init(unit: float, panel: Control) -> void:
	super(unit, panel)
	focus_mode = Control.FOCUS_ALL   # arrow keys and the D-pad scroll it
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.add_theme_constant_override("margin_right", int(1.4 * u))
	m.add_theme_constant_override("margin_bottom", int(2.0 * u))
	add_child(m)
	_box = MenuWidgets.vbox(1.2 * u)
	m.add_child(_box)


## Fills the page the first time it is shown.
func open() -> void:
	if _queue.is_empty():
		_head()
		_queue = texts()
		_more()
	var g: Object = host.get_ref() if host != null else null
	_ending.visible = g != null and bool(g.call("ending_open"))
	_first.visible = g != null and g.has_method("prologue_open") and bool(g.call("prologue_open"))
	var runs: PackedStringArray = g.call("how_it_runs") if g != null and g.has_method("how_it_runs") else PackedStringArray()
	_runs.visible = not runs.is_empty()
	_runs_text.text = "\n".join(runs)


func _head() -> void:
	var h := MenuWidgets.hbox(1.8 * u)
	h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.EMBLEM, UiStyle.BRONZE_HI, 9.0 * u))
	var v := MenuWidgets.vbox(0.2 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(MenuWidgets.heading(String(ProjectSettings.get_setting("application/config/name")), UiStyle.T_HEAD, u, UiStyle.INK, 3))
	v.add_child(MenuWidgets.body("Version %s" % ProjectSettings.get_setting("application/config/version", ""), u, UiStyle.INK_DIM))
	h.add_child(v)
	_box.add_child(h)
	_box.add_child(MenuWidgets.body("Game design, code, models, animation, sound, music, typeface and interface: original work made for Fourfold.", u))
	_ending = MenuWidgets.vbox(0.6 * u)
	var b := MenuWidgets.button("Watch the ending", UiStyle.Glyph.PLAY, u)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void: host.get_ref().call("watch_ending"))
	_ending.add_child(b)
	_ending.add_child(MenuWidgets.body("Under a minute, and you can leave at any time. A duel, lesson or trial in progress starts over.", u, UiStyle.INK_DIM))
	_box.add_child(_ending)
	_first = MenuWidgets.vbox(0.6 * u)
	var f := MenuWidgets.button("Play the first night", UiStyle.Glyph.PLAY, u)
	f.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	f.pressed.connect(func() -> void: host.get_ref().call("watch_prologue"))
	_first.add_child(f)
	_first.add_child(MenuWidgets.body("How it begins: under a minute, one button. What is in progress starts over.", u, UiStyle.INK_DIM))
	_box.add_child(_first)
	_runs = MenuWidgets.vbox(0.6 * u)
	_runs.add_child(MenuWidgets.section("How it runs on this device", u))
	_runs_text = MenuWidgets.label("", UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK, true)
	_runs.add_child(_runs_text)
	_runs.add_child(MenuWidgets.label("Counted since the app was started. It stays on this device.", UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK_DIM, true))
	_box.add_child(_runs)
	_box.add_child(MenuWidgets.body("Made with Godot Engine %s. Its licence and those of the parts it contains follow." % Engine.get_version_info().string, u))


## Every licence as [text, heading?] pieces, in reading order.
static func texts() -> Array[Array]:
	var out: Array[Array] = [["Godot Engine", true]]
	_cut(Engine.get_license_text(), out)
	out.append(["Third-party parts", true])
	for part: Dictionary in Engine.get_copyright_info():
		var lines: PackedStringArray = [part.name]
		for q: Dictionary in part.parts:
			for c: String in q.copyright:
				lines.append("(c) " + c)
			lines.append("Licence: " + String(q.license))
		_cut("\n".join(lines), out)
	var full := Engine.get_license_info()
	for id: String in full:
		out.append([id, true])
		_cut(full[id], out)
	return out


## Cuts long text at line ends, so that no single label takes long to lay out.
static func _cut(text: String, out: Array[Array]) -> void:
	text = text.strip_edges()
	while text.length() > PIECE:
		var at := text.rfind("\n", PIECE)
		if at <= 0:
			at = PIECE
		out.append([text.substr(0, at), false])
		text = text.substr(at).trim_prefix("\n")
	out.append([text, false])


## The licences come with their rows already broken. A row that is full and goes on becomes one with the next, so that the text wraps where the page does.
static func _flow(text: String) -> String:
	var out := ""
	var full := false
	for line: String in text.split("\n"):
		var first := line.strip_edges().left(1)
		var goes_on := full and first != "" and not first in ["*", "-", "(", "=", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
		out += (" " + line.strip_edges() if goes_on else ("" if out == "" else "\n") + line)
		full = line.length() >= 55
	return out


func finished() -> bool:
	return _at >= _queue.size()


func _process(_dt: float) -> void:
	if not is_visible_in_tree() or _queue.is_empty() or finished():
		return
	var bar := get_v_scroll_bar()
	if bar.max_value - bar.value - bar.page < size.y * AHEAD:
		_more()


func _more() -> void:
	for i in mini(PIECES_PER_FRAME, _queue.size() - _at):
		var q := _queue[_at]
		_at += 1
		_box.add_child(MenuWidgets.section(q[0], u) if q[1] else MenuWidgets.label(_flow(q[0]), UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK_DIM, true))


func _gui_input(e: InputEvent) -> void:
	for q: Array in [["ui_down", 1.0], ["ui_up", -1.0]]:
		if e.is_action_pressed(q[0], true) and (q[1] > 0.0 or scroll_vertical > 0):
			scroll_vertical += int(12.0 * u * q[1])
			accept_event()
