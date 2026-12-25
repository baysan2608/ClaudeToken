class_name Pads
extends RefCounted
## Which controller is in the player's hands, and its buttons as small shapes inside a sentence. The shapes live in
## res://ui/art/pad_glyphs.ttf (tools/ui/build_pad_font.py), a fallback of every interface font (UiStyle), so a prompt is
## ordinary text: it wraps, scales and takes the colour of its line. Nothing here carries a maker's mark.

enum Family { UNKNOWN, XBOX, PLAYSTATION, NINTENDO }

const FONT: FontFile = preload("res://ui/art/pad_glyphs.ttf")
## Buttons by where they sit (Godot names pad buttons by position), then the shoulders.
const BUTTONS: Array[String] = ["south", "east", "west", "north", "lb", "rb", "rt", "start"]
const SHARED := {"dpad": 0xE060, "ls": 0xE061, "rs": 0xE062}
## What the game does with them (DesktopInput).
const ROLES := {"attack": "west", "evade": "east", "target": "north", "guard": "rb", "tech": "rt", "cancel": "lb", "pause": "start"}
const VENDORS := {0x045E: Family.XBOX, 0x054C: Family.PLAYSTATION, 0x057E: Family.NINTENDO}
## Words in a pad's name, for systems that give no vendor id (iPadOS, some drivers).
const NAMES: Array = [
	[["xbox", "xinput", "x-box"], Family.XBOX],
	[["playstation", "dualsense", "dualshock", "ps3", "ps4", "ps5"], Family.PLAYSTATION],
	[["nintendo", "switch", "joy-con", "joycon", "pro controller"], Family.NINTENDO],
]

## The pad used last, and its family. `device` -1: none yet.
static var family: int = Family.UNKNOWN
static var device := -1


static func family_of(info: Dictionary, name: String) -> int:
	var id: Variant = info.get("vendor_id", 0)
	var text := str(id).strip_edges().to_lower()
	var vendor := text.hex_to_int() if text.begins_with("0x") else text.to_int()
	if VENDORS.has(vendor):
		return VENDORS[vendor]
	var words := (name + " " + str(info.get("raw_name", ""))).to_lower()
	for q: Array in NAMES:
		for w: String in q[0]:
			if words.contains(w):
				return q[1]
	return Family.UNKNOWN


## `id` pressed something: prompts follow it.
static func use(id: int) -> void:
	if id == device:
		return
	device = id
	var here := id in Input.get_connected_joypads()
	family = family_of(Input.get_joy_info(id) if here else {}, Input.get_joy_name(id) if here else "")


## A pad was taken away: the next one that is used names itself again.
static func forget() -> void:
	device = -1


static func glyph(button: String, fam: int = -1) -> String:
	if SHARED.has(button):
		return char(SHARED[button])
	var i := BUTTONS.find(String(ROLES.get(button, button)))
	return char(0xE000 + (family if fam < 0 else fam) * 16 + i) if i >= 0 else ""


## "Hold {guard}" with the shape of this pad's button in place of the braces.
static func fill(text: String, fam: int = -1) -> String:
	if not text.contains("{"):
		return text
	var out := text
	for key: String in ROLES.keys() + BUTTONS + SHARED.keys():
		out = out.replace("{%s}" % key, glyph(key, fam))
	return out
