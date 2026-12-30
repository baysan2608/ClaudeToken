class_name Story
extends RefCounted
## Every spoken or told line of the game, one table, one key each: translate or rewrite it here and nowhere else.
## Who says what when is decided by GameActivity (before and after a duel) and Epilogue; nothing here is a hint about
## how to fight, that is Rivals' "line" and "tell". The one exception: after a third defeat in a row they give a true piece of advice ("help").
##
## Keys:  prologue                   over the storm, before the staged first fight of a new save (Prologue)
##        opening                    once, as the first court of a new save opens
##        <rival>.before.them/you    the entrance of a duel, first meeting of a session with this rival
##        <rival>.won.them/you       the player has beaten them
##        <rival>.lost.them          they have beaten the player
##        <rival>_2.*                the same at their second meeting (Rivals.SECOND)
##        <rival>.<when>.<why>.*     what they say when they remember (WHYS, pick()); a second meeting without its own takes the first's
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

	# The second meetings: they remember the first.
	"mason_2.before.them": "I've stopped letting them cool down first.",
	"mason_2.before.you": "I could smell them.",
	"mason_2.won.them": "Well. That's tomorrow's wall, then.",
	"mason_2.won.you": "Make it a low one.",
	"mason_2.lost.them": "Sit by the kiln a while. It does the stones good.",

	"tide_2.before.them": "I brought the rain. Your floor was dusty.",
	"tide_2.before.you": "It needed it.",
	"tide_2.won.them": "Look, it drains. I never knew it had a drain.",
	"tide_2.won.you": "Mason thinks of everything.",
	"tide_2.lost.them": "You've stopped arguing with the rain. Good.",

	"ember_2.before.them": "You're late! I said early!",
	"ember_2.before.you": "It's evening.",
	"ember_2.won.them": "Fine. The evenings are yours.",
	"ember_2.won.you": "And the mornings?",
	"ember_2.lost.them": "Go to bed. I'll come and wake you.",

	"vane_2.before.them": "It told me you'd come. It can't keep a secret.",
	"vane_2.before.you": "Did it say why?",
	"vane_2.won.them": "All that water about, and I land on the stone.",
	"vane_2.won.you": "You missed the puddles, too.",
	"vane_2.lost.them": "That wasn't the wind, this time. That was me.",

	"warden_2.before.them": "I slept. It's a strange thing, sleep.",
	"warden_2.before.you": "You look taller.",
	"warden_2.won.them": "So this is what the mornings were like.",
	"warden_2.won.you": "They come by themselves, too.",
	"warden_2.lost.them": "No storm to blame today.",

	# What they remember. "you" is missing where they have the last word.
	"mason.before.lost.them": "You came back. Good stones do that.",
	"mason.before.lost.you": "So do I.",
	"mason.before.twice.them": "Twice now. I've measured my footing again.",
	"mason.before.twice.you": "And?",
	"mason.before.hair.them": "A hand's breadth, last time. I kept the hand.",
	"mason.before.hair.you": "Keep it up.",
	"mason.before.back.them": "Moss grew where you stood. I left it for you.",
	"mason.before.back.you": "Kind of you.",
	"mason.before.storm.them": "It rains at the Cistern. Only there. For years.",
	"mason.before.storm.you": "Who's down there?",
	"mason.before.earth.them": "My own stones, last time. They looked surprised.",
	"mason.before.fire.them": "You melted a good boulder. I had plans for it.",
	"mason.before.water.them": "Water wears stone. I thought I had more time.",
	"mason.before.air.them": "Beaten by air. I can't even build with air.",
	"mason.won.twice.them": "That's no luck. That's laid stone on stone.",
	"mason.won.twice.you": "With mortar.",
	"mason.won.hair.them": "One more stone and it held. One more.",
	"mason.won.hair.you": "It was a good wall.",
	"mason.lost.again.them": "You stood longer this time. I counted.",
	"mason.lost.help1.them": "After the big stone I stand open. Come then.",
	"mason.lost.help2.them": "Don't meet the big ones. Step off the line.",

	"tide.before.lost.them": "You're dry again. That was quick.",
	"tide.before.lost.you": "I had help.",
	"tide.before.twice.them": "The pool keeps your face by now. Twice over.",
	"tide.before.twice.you": "Does it mind?",
	"tide.before.hair.them": "One drop more, last time. I went looking for it.",
	"tide.before.hair.you": "Found it?",
	"tide.before.back.them": "The water got so still. I nearly missed you.",
	"tide.before.back.you": "Nearly.",
	"tide.before.storm.them": "Upstream the rain never stops. Someone wants that.",
	"tide.before.storm.you": "Someone?",
	"tide.before.earth.them": "I'm still finding gravel in my sleeves.",
	"tide.before.fire.them": "You boiled my pool. The fish had just moved in.",
	"tide.before.water.them": "You won with my own water. It speaks well of you.",
	"tide.before.air.them": "You blew the waves right back at me. Rude. Clever.",
	"tide.won.twice.them": "Again so quiet. I begin to like it.",
	"tide.won.twice.you": "It suits the place.",
	"tide.won.hair.them": "That was one ripple between us. One.",
	"tide.won.hair.you": "I felt it.",
	"tide.lost.again.them": "You sank more slowly. That's how swimming starts.",
	"tide.lost.help1.them": "When my skin is empty, I go to the pool. Be there.",
	"tide.lost.help2.them": "Stand between me and the water. I hate that.",

	"ember.before.first.them": "Finally! That storm keeps eating my sparks!",
	"ember.before.first.you": "Stand closer, then.",
	"ember.before.lost.them": "You came back! I kept the fire in!",
	"ember.before.lost.you": "I saw the smoke.",
	"ember.before.twice.them": "Twice! I haven't slept! Isn't it wonderful?",
	"ember.before.twice.you": "Try sleeping.",
	"ember.before.hair.them": "So close! I still have the spark. Look!",
	"ember.before.hair.you": "That's your sleeve.",
	"ember.before.back.them": "A whole week! I nearly burned down the yard!",
	"ember.before.back.you": "Only nearly?",
	"ember.before.storm.them": "He could stop that rain. He won't. He just sits!",
	"ember.before.storm.you": "Who sits?",
	"ember.before.earth.them": "I spat dust for a day! Do that one again!",
	"ember.before.fire.them": "My fire, in your hands! I'm not even angry!",
	"ember.before.water.them": "You put me out! Do you know how long I dried?",
	"ember.before.air.them": "You blew, and I went up like a kiln! Again!",
	"ember.won.twice.them": "I had it! I had it! Did you see that I had it?",
	"ember.won.twice.you": "For a while.",
	"ember.won.hair.them": "One spark! One! It's still glowing somewhere!",
	"ember.won.hair.you": "On your collar.",
	"ember.lost.again.them": "Better! Nearly! Eat something and come back!",
	"ember.lost.help1.them": "When I crackle, my feet are rooted. Off the line!",
	"ember.lost.help2.them": "Leave no hot stones about. I live off them.",

	"vane.before.lost.them": "The wind said you'd be back. It was smug.",
	"vane.before.lost.you": "It knows me.",
	"vane.before.twice.them": "Two landings. I've begun to notice the floor.",
	"vane.before.twice.you": "It's a good floor.",
	"vane.before.hair.them": "You had me by a feather. I counted them all.",
	"vane.before.hair.you": "How many?",
	"vane.before.back.them": "The dust has asked for you. All week.",
	"vane.before.back.you": "What did it say?",
	"vane.before.storm.them": "One wind won't turn for me. It circles his chair.",
	"vane.before.storm.you": "Whose chair?",
	"vane.before.earth.them": "I flew well, last time. The stone flew better.",
	"vane.before.fire.them": "My hem still smells of smoke. I rather like it.",
	"vane.before.water.them": "You rained on me. From below. How?",
	"vane.before.air.them": "You asked my own wind, and it went with you.",
	"vane.won.first.them": "Go down to the Cistern. He never sleeps.",
	"vane.won.first.you": "Then I'll knock.",
	"vane.won.twice.them": "The ground again. We should be introduced.",
	"vane.won.twice.you": "It knows you.",
	"vane.won.hair.them": "A breath. That was all of it. A breath.",
	"vane.won.hair.you": "I'm out of it.",
	"vane.lost.again.them": "You looked up this time. It's a start.",
	"vane.lost.help1.them": "I must land sometime. That's when you want me.",
	"vane.lost.help2.them": "After a dash I need a breath. Take it from me.",

	"warden.before.lost.them": "You again. The door was open.",
	"warden.before.lost.you": "It's always open.",
	"warden.before.twice.them": "Twice you made it ease. It frightens me.",
	"warden.before.twice.you": "It needn't.",
	"warden.before.hair.them": "For a moment no rain fell. I heard you breathe.",
	"warden.before.hair.you": "And you.",
	"warden.before.back.them": "Seven days of rain. I counted them for you.",
	"warden.before.back.you": "I heard it.",
	"warden.before.storm.them": "They all sent you. Even the girl with the fire.",
	"warden.before.storm.you": "They worry.",
	"warden.before.earth.them": "You stood like the pillars. They too have stayed.",
	"warden.before.fire.them": "You brought fire into this place. It stayed warm.",
	"warden.before.water.them": "The water listened to you. It never listens.",
	"warden.before.air.them": "You parted the rain. I saw the wall behind it.",
	"warden.won.twice.them": "Nothing left to hold, and my hands still close.",
	"warden.won.twice.you": "Give them time.",
	"warden.won.hair.them": "One drop. I would have held it with one drop.",
	"warden.won.hair.you": "I know.",
	"warden.lost.again.them": "You lasted into the second thunder. Few do.",
	"warden.lost.help1.them": "If you are wet, leave the water before I turn.",
	"warden.lost.help2.them": "First the water, then the bolt. Watch my hands.",

	"mason_2.lost.help1.them": "When my hands glow, stand somewhere else.",
	"mason_2.lost.help2.them": "What I haul up may come as lava. Keep walking.",

	"tide_2.lost.help1.them": "Behind the dash I'm open. Turn, don't run.",
	"tide_2.lost.help2.them": "After the shove comes the lance. Expect it.",

	"ember_2.lost.help1.them": "Meet me in the dash! The flame comes after!",
	"ember_2.lost.help2.them": "I send bolts back! Keep yours to yourself!",

	"vane_2.lost.help1.them": "Ice costs me water. When it's gone, I come down.",
	"vane_2.lost.help2.them": "I drink at the pool. Even I have to stand there.",

	"warden_2.lost.help1.them": "I change hands between two blows. Strike there.",
	"warden_2.lost.help2.them": "Four elements, but only two hands. Watch them.",

	"epilogue.1": "The Warden had held the storm for so long that no one remembered the sky.",
	"epilogue.2": "Then there was nothing left to hold it for, and he let it go.",
	"epilogue.3": "By evening the water was still, and the sky was in it.",

	"credits.made": "Design, code, models, animation, sound, music, typeface and interface: original work made for Fourfold.",
	"credits.engine": "Made with Godot Engine. Its licence is on the About page.",
	"credits.thanks": "Thank you for playing.",
}

const RIVAL_KEYS: Array[String] = ["before.them", "before.you", "won.them", "won.you", "lost.them"]


## Why a line is said, by the moment it stands in. "first" is the first meeting or the first win while the storm still hangs; only some have words for it.
const WHYS := {"before": ["first", "lost", "twice", "hair", "back", "storm", "earth", "fire", "water", "air"], "won": ["first", "twice", "hair"], "lost": ["again", "help1", "help2"]}
const HANDS: Array[String] = ["earth", "water", "fire", "air"]        # by Sim.Element
const AWAY_DAYS := 7
const RECENT := 3                    # so many lines back nobody repeats themselves while there is another one


static func text(key: String) -> String:
	return TEXT.get(key, "")


## The key of a line, the rival's own or, at a second meeting, that of the first.
static func _key(rival: String, tail: String) -> String:
	tail = tail.replace("before.help", "lost.help")
	var own := "%s.%s" % [rival, tail]
	return own if TEXT.has(own) or not Rivals.is_second(rival) else "%s.%s" % [Rivals.base(rival), tail]


## An exchange as [{who, them, text}], in the order it is said; `when` is "before", "won" or "lost", `why` one of WHYS or "" for the plain one.
static func exchange(rival: String, when: String, why: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for side: String in ["them", "you"]:
		var line := text(_key(rival, "%s.%s%s" % [when, "" if why == "" else why + ".", side]))
		if line != "":
			out.append({"who": Rivals.get_def(rival).name if side == "them" else text("you"), "them": side == "them", "text": line})
	return out


## The storm over the Cistern is on their minds from the chapter of fire on, until the Warden lets it go.
static func rains(p: Progression) -> bool:
	return p.items.has("duel_tide") and not p.items.has("duel_warden")


## What fits now, the best first. `m` is what this rival remembers (Progression.met, after a duel with this one already in it), `storm`: the chapter
## of fire has begun, and the Warden still holds the rain.
static func reasons(when: String, m: Dictionary, today: int, storm: bool) -> Array[String]:
	var out: Array[String] = []
	var streak := int(m.get("streak", 0))
	match when:
		"before":
			if m.is_empty():
				return ["first", ""] if storm else [""]
			if today - int(m.day) >= AWAY_DAYS:
				out.append("back")
			if streak < 0:
				out.append("lost")
			else:
				if m.hair:
					out.append("hair")
				if storm:
					out.append("storm")
				if streak >= 2:
					out.append("twice")
				if int(m.with) >= 0:
					out.append(HANDS[int(m.with)])
			if storm and not "storm" in out:
				out.append("storm")
			if streak > -3:
				out.append("")
			else:                                # what helps is said before the fight as well
				out.append_array(["help1", "help2"])
		"won":
			if int(m.get("won", 1)) > 1:
				if m.hair:
					out.append("hair")
				if streak >= 2:
					out.append("twice")
			elif storm:
				out.append("first")
			out.append("")
			if int(m.get("won", 1)) > 1 and not "twice" in out:
				out.append("twice")
		"lost":
			if streak <= -3:
				return ["help1", "help2"]
			out.append_array(["again", ""] if streak == -2 else ["", "again"])
	return out


## One of the reasons: the first that was not among the last few, else the one that is longest ago. `said`: "when.why", the newest last.
static func pick(rival: String, when: String, m: Dictionary, today: int, storm: bool, said: Array) -> String:
	var list := reasons(when, m, today, storm).filter(func(why: String) -> bool: return TEXT.has(_key(rival, "%s.%sthem" % [when, "" if why == "" else why + "."])))
	said = said.filter(func(k: String) -> bool: return k.begins_with(when + "."))
	var best: String = list[0]
	var age := -1
	for why: String in list:
		var at := said.rfind("%s.%s" % [when, why])
		if at < 0 or said.size() - at > RECENT:
			return why
		if said.size() - at > age:
			age = said.size() - at
			best = why
	return best


## `said` with one line more; of each moment the last few stay.
static func noted(said: Array, when: String, why: String) -> Array:
	var same := said.filter(func(k: String) -> bool: return k.begins_with(when + "."))
	return said.filter(func(k: String) -> bool: return not k.begins_with(when + ".")) + same.slice(-RECENT) + ["%s.%s" % [when, why]]
