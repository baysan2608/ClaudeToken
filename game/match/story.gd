class_name Story
extends RefCounted
## Every spoken or told line of the game, one table, one key each: translate or rewrite it here and nowhere else.
## Who says what when is decided by GameActivity (before and after a duel) and Epilogue; nothing here is a hint about
## how to fight, that is Rivals' "line" and "tell".
##
## Keys:  prologue                   over the storm, before the staged first fight of a new save (Prologue)
##        opening                    once, as the first court of a new save opens
##        <rival>.before.them/you    the entrance of a duel, first meeting of a session with this rival
##        <rival>.won.them/you       the player has beaten them
##        <rival>.lost.them          they have beaten the player
##        epilogue.1 to .3           after the first win over the Warden
##        credits.*                  the lines over the open court
const TEXT := {
	"you": "You",
	"prologue": "First there was the storm, and the man who kept it.",
	"opening": "Every court begins the same way: with someone standing in it.",

	"mason.before.them": "I laid half these stones. Mind them.",
	"mason.before.you": "They'll hold.",
	"mason.won.them": "Hm. Good footing. Who taught you?",
	"mason.won.you": "The floor did.",
	"mason.lost.them": "Rest. The stones aren't going anywhere.",

	"tide.before.them": "Dusty feet. In my water.",
	"tide.before.you": "I'll rinse them.",
	"tide.won.them": "It's so quiet when I lose. I'd forgotten.",
	"tide.won.you": "Listen. It's dripping.",
	"tide.lost.them": "Dry off before you go. The evenings are cold.",

	"ember.before.them": "Finally! I've been warm since sunrise.",
	"ember.before.you": "It shows.",
	"ember.won.them": "Again! No, wait. Tomorrow. Early.",
	"ember.won.you": "Not that early.",
	"ember.lost.them": "Don't sulk. You outlasted most of the candles.",

	"vane.before.them": "Shh. The wind was telling me something.",
	"vane.before.you": "Tell it I'm here.",
	"vane.won.them": "So that's what the ground feels like.",
	"vane.won.you": "It grows on you.",
	"vane.lost.them": "Nothing personal. The wind changed.",

	"warden.before.them": "Whatever falls here, I keep.",
	"warden.before.you": "Not tonight.",
	"warden.won.them": "Listen. The rain is easing.",
	"warden.won.you": "You can sit down now.",
	"warden.lost.them": "The rain is patient. So am I.",

	"epilogue.1": "The Warden had held the storm for so long that no one remembered the sky.",
	"epilogue.2": "Then there was nothing left to hold it for, and he let it go.",
	"epilogue.3": "By evening the water was still, and the sky was in it.",

	"credits.made": "Design, code, models, animation, sound, music, typeface and interface: original work made for Fourfold.",
	"credits.engine": "Made with Godot Engine. Its licence is on the About page.",
	"credits.thanks": "Thank you for playing.",
}

const RIVAL_KEYS: Array[String] = ["before.them", "before.you", "won.them", "won.you", "lost.them"]


static func text(key: String) -> String:
	return TEXT.get(key, "")


## An exchange as [{who, them, text}], in the order it is said; `when` is "before", "won" or "lost".
static func exchange(rival: String, when: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for side: String in ["them", "you"]:
		var line := text("%s.%s.%s" % [rival, when, side])
		if line != "":
			out.append({"who": Rivals.get_def(rival).name if side == "them" else text("you"), "them": side == "them", "text": line})
	return out
