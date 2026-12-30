class_name MusicSets
extends RefCounted
## What the score is made of, for the director. The numbers repeat assets/audio/music/music.json, which is written by
## tools/audio/synth_music.py and is not exported with the app; tests keep the two in step.

const DIR := "res://assets/audio/music/"
const ROLES: Array[String] = ["bed", "pulse", "drums", "tension", "lead", "alt"]
enum { BED, PULSE, DRUMS, TENSION, LEAD, ALT }

## roles: the stems a set has. section: bars after which the leading voice may change. enter: beats between two places
## where this music can hand over to another (a bar; half a bar in the slow title music). once: plays through and ends.
const SETS := {
	"court": {"roles": ["bed", "pulse", "drums", "tension", "lead", "alt"], "bpm": 90.0, "beats": 4, "bars": 40, "section": 8, "enter": 4},
	"cistern": {"roles": ["bed", "pulse", "drums", "tension", "lead", "alt"], "bpm": 72.0, "beats": 4, "bars": 32, "section": 8, "enter": 4},
	"kiln": {"roles": ["bed", "pulse", "drums", "tension", "lead", "alt"], "bpm": 112.5, "beats": 5, "bars": 40, "section": 8, "enter": 5},
	"theme": {"roles": ["bed", "lead"], "bpm": 60.0, "beats": 4, "bars": 20, "section": 4, "enter": 2},
	"ending": {"roles": ["bed"], "file": "ending", "bpm": 72.0, "beats": 4, "bars": 16, "section": 16, "enter": 4, "once": true},
}
const STINGERS: Array[String] = ["round_start", "knockout", "victory", "defeat", "medal", "chapter", "technique",
	"rival_earth", "rival_water", "rival_fire", "rival_air"]
const RIVAL_STINGERS: Array[String] = ["rival_earth", "rival_water", "rival_fire", "rival_air"]    # by Sim.Element

## Who carries a section: relative chances of lead, alt, both, nobody. The storm prefers the dark voice.
const VOICES := {"": [0.40, 0.30, 0.16, 0.14], "storm": [0.18, 0.46, 0.24, 0.12]}
const VOICE_NAMES: Array[String] = ["lead", "alt", "both", "none"]


## The set for a court: frame drums and flute for the Quarter Court, wet stone and struck strings for the Cistern, clay, hammers and a
## reed that limps in ten for the Kiln Yard. A court without a score of its own gets the Quarter Court's.
static func for_place(arena_id: String) -> String:
	return arena_id if arena_id in ["cistern", "kiln"] else "court"


## A full fight score with all six layers (the three courts'), as against the theme and the ending.
static func is_fight(id: String) -> bool:
	return ((SETS[id] as Dictionary).roles as Array).size() == ROLES.size()


static func files(id: String) -> PackedStringArray:
	var d: Dictionary = SETS[id]
	var out := PackedStringArray()
	for r: String in d.roles:
		out.append(DIR + (String(d.file) if d.has("file") else "%s_%s" % [id, r]) + ".ogg")
	return out


static func beat_s(id: String) -> float:
	return 60.0 / float((SETS[id] as Dictionary).bpm)
