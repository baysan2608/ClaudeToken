class_name AmbiencePlaces
extends RefCounted
## What each court sounds like when nobody fights: a stereo bed, loops at the places that make them, and rare events.
## Positions are those of the courts' own marks and water (tests compare them with the .glb files). Files come from
## tools/audio/synth_ambience.py.

const DIR := "res://assets/audio/ambience/"

## at: metres. db: on top of the file's level. unit: distance at which the engine plays it at full level.
const LAB_SPOUT := {"file": "spout", "at": Vector3(15.8, 0.55, 0.0), "db": 0.0, "unit": 4.0, "mark": "spout"}
const COURTS := {
	"lab": {
		"beds": {"wind_court": 0.0, "dusk_life": 0.0},
		"places": [
			LAB_SPOUT,
			{"file": "lapping", "at": Vector3(10.0, 0.1, -1.0), "db": -3.0, "unit": 3.0, "water": true},
			{"file": "flame", "at": Vector3(13.0, 3.64, -13.0), "db": 0.0, "unit": 3.5, "mark": "flame"},
			{"file": "flame", "at": Vector3(-13.0, 3.64, 13.0), "db": 0.0, "unit": 3.5, "mark": "flame"},
			{"file": "banner", "at": Vector3(15.8, 2.2, -8.0), "db": -2.0, "unit": 4.0},
			{"file": "banner", "at": Vector3(-15.8, 2.2, 8.0), "db": -2.0, "unit": 4.0},
		],
		"events": {
			"vane": {"files": ["vane_creak"], "every": [14.0, 34.0], "at": [Vector3(10.5, 13.7, -31.0)], "db": 4.0, "unit": 26.0, "mark": "rotor"},
			"bird": {"files": ["bird_1", "bird_2", "bird_3", "bird_4"], "every": [11.0, 30.0], "db": 2.0, "unit": 34.0,
				"at": [Vector3(-30, 9, -26), Vector3(24, 12, -38), Vector3(-36, 6, 12), Vector3(33, 8, 24)]},
		},
	},
	"lab_morning": {      # Vane's hour: more wind and cloth, awake birds, no insects yet
		"beds": {"wind_court": 2.0},
		"places": [
			LAB_SPOUT,
			{"file": "lapping", "at": Vector3(10.0, 0.1, -1.0), "db": -3.0, "unit": 3.0, "water": true},
			{"file": "flame", "at": Vector3(13.0, 3.64, -13.0), "db": -2.0, "unit": 3.5, "mark": "flame"},
			{"file": "banner", "at": Vector3(15.8, 2.2, -8.0), "db": 1.0, "unit": 4.5},
			{"file": "banner", "at": Vector3(-15.8, 2.2, 8.0), "db": 1.0, "unit": 4.5},
		],
		"events": {
			"vane": {"files": ["vane_creak"], "every": [9.0, 22.0], "at": [Vector3(10.5, 13.7, -31.0)], "db": 4.0, "unit": 26.0, "mark": "rotor"},
			"bird": {"files": ["bird_1", "bird_2", "bird_3", "bird_4"], "every": [5.0, 15.0], "db": 2.0, "unit": 34.0,
				"at": [Vector3(-30, 9, -26), Vector3(24, 12, -38), Vector3(-36, 6, 12), Vector3(33, 8, 24)]},
		},
	},
	"lab_storm": {      # no rival waits here in the rain, but the practice page can ask for it
		"beds": {"rain_bed": 0.0},
		"places": [
			LAB_SPOUT,
			{"file": "gutter", "at": Vector3(-15.5, 0.5, -6.0), "db": 1.0, "unit": 4.5},
			{"file": "gutter", "at": Vector3(6.0, 0.5, -15.5), "db": 1.0, "unit": 4.5},
			{"file": "lapping", "at": Vector3(10.0, 0.1, -1.0), "db": 0.0, "unit": 3.0, "water": true},
			{"file": "flame", "at": Vector3(13.0, 3.64, -13.0), "db": 1.0, "unit": 3.5, "mark": "flame"},
			{"file": "banner", "at": Vector3(15.8, 2.2, -8.0), "db": 1.0, "unit": 4.5},
		],
		"events": {
			"vane": {"files": ["vane_creak"], "every": [9.0, 22.0], "at": [Vector3(10.5, 13.7, -31.0)], "db": 4.0, "unit": 26.0, "mark": "rotor"},
			"gust": {"files": ["gust_1", "gust_2", "gust_3"], "every": [9.0, 22.0], "db": 2.0, "wide": true},
			"thunder": {"files": ["thunder_1", "thunder_2", "thunder_3"], "every": [24.0, 55.0], "db": 1.0, "wide": true, "quiet": true, "flash": true},
		},
	},
	"wild": {      # the open land at dusk: wide wind over grass, a river when one is near
		"beds": {"wild_wind": 0.0, "dusk_life": -7.0},
		"places": [{"file": "river", "at": Vector3.ZERO, "db": 2.0, "unit": 9.0, "river": true}],
		"events": {
			"bird": {"files": ["bird_1", "bird_2", "bird_3", "bird_4"], "every": [16.0, 45.0], "db": -9.0, "wide": true},
			"gust": {"files": ["swell_1", "swell_2"], "every": [11.0, 26.0], "db": 1.0, "wide": true},
		},
	},
	"wild_morning": {     # birds far off by day
		"beds": {"wild_wind": 0.0},
		"places": [{"file": "river", "at": Vector3.ZERO, "db": 2.0, "unit": 9.0, "river": true}],
		"events": {
			"bird": {"files": ["bird_1", "bird_2", "bird_3", "bird_4"], "every": [3.0, 11.0], "db": -7.0, "wide": true},
			"gust": {"files": ["swell_1", "swell_2"], "every": [10.0, 24.0], "db": 1.0, "wide": true},
		},
	},
	"wild_storm": {
		"beds": {"rain_bed": -1.0, "wild_wind": 3.0},
		"places": [{"file": "river", "at": Vector3.ZERO, "db": 3.0, "unit": 9.0, "river": true}],
		"events": {
			"gust": {"files": ["swell_1", "swell_2"], "every": [7.0, 16.0], "db": 4.0, "wide": true},
			"thunder": {"files": ["thunder_1", "thunder_2", "thunder_3"], "every": [24.0, 55.0], "db": 1.0, "wide": true, "quiet": true, "flash": true},
		},
	},
	"kiln": {      # always night there
		"beds": {"kiln_night": 0.0, "crickets": 0.0},
		"places": [
			{"file": "fire_mouth", "at": Vector3(-12.5, 0.7, 0.0), "db": 1.0, "unit": 4.5, "mark": "kiln"},
			{"file": "fire_mouth", "at": Vector3(13.3, 0.9, 0.0), "db": 1.0, "unit": 4.0, "mark": "kiln"},
			{"file": "fire_mouth", "at": Vector3(8.0, 0.9, -15.9), "db": 0.0, "unit": 4.0, "mark": "kiln"},
			{"file": "fire_mouth", "at": Vector3(-8.0, 0.9, 15.9), "db": 0.0, "unit": 4.0, "mark": "kiln"},
			{"file": "lapping", "at": Vector3(8.8, 0.1, 0.0), "db": -4.0, "unit": 3.0, "water": true},
			{"file": "lapping", "at": Vector3(-8.8, 0.1, 0.0), "db": -4.0, "unit": 3.0, "water": true},
		],
		"events": {
			"settle": {"files": ["settle_1", "settle_2", "settle_3"], "every": [9.0, 24.0], "db": 2.0, "unit": 9.0,
				"at": [Vector3(-14.3, 1.0, -2.5), Vector3(14.7, 1.0, 1.0), Vector3(-9.5, 4.0, -24.0), Vector3(13.5, 4.0, -27.0)]},
		},
	},
	"cistern": {
		"beds": {"air_cistern": 0.0, "dusk_life": -5.0},
		"places": [
			{"file": "spout", "at": Vector3(16.0, 0.9, 0.0), "db": 0.0, "unit": 4.0, "water": true},
			{"file": "spout", "at": Vector3(-16.0, 0.9, 0.0), "db": 0.0, "unit": 4.0, "water": true},
			{"file": "lapping", "at": Vector3(0.0, 0.1, 0.0), "db": -2.0, "unit": 4.0, "water": true},
			{"file": "flame", "at": Vector3(15.6, 3.94, -7.4), "db": 0.0, "unit": 3.5, "mark": "flame"},
			{"file": "flame", "at": Vector3(-15.6, 3.94, 7.4), "db": 0.0, "unit": 3.5, "mark": "flame"},
			{"file": "wheel", "at": Vector3(8.4, 4.6, -24.6), "db": 4.0, "unit": 9.0, "mark": "noria"},
		],
		"events": {
			"drip": {"files": ["drip_1", "drip_2", "drip_3", "drip_4", "drip_5"], "every": [2.5, 8.0], "db": 2.0, "unit": 7.0,
				"at": [Vector3(-6, 0.2, -9), Vector3(7, 0.2, 8), Vector3(-11, 0.2, 3), Vector3(11, 0.2, -6), Vector3(0, 0.2, 13)]},
			"bird": {"files": ["bird_1", "bird_3"], "every": [24.0, 60.0], "db": 0.0, "unit": 34.0,
				"at": [Vector3(-30, 9, -26), Vector3(33, 8, 24)]},
		},
	},
	"cistern_storm": {
		"beds": {"rain_bed": 0.0},
		"places": [
			{"file": "spout", "at": Vector3(16.0, 0.9, 0.0), "db": 3.0, "unit": 4.5, "water": true},
			{"file": "spout", "at": Vector3(-16.0, 0.9, 0.0), "db": 3.0, "unit": 4.5, "water": true},
			{"file": "gutter", "at": Vector3(6.0, 0.5, -15.5), "db": 1.0, "unit": 4.5},       # ArenaView.GUTTERS
			{"file": "gutter", "at": Vector3(-10.0, 0.5, 15.5), "db": 1.0, "unit": 4.5},
			{"file": "lapping", "at": Vector3(0.0, 0.1, 0.0), "db": 1.0, "unit": 4.0, "water": true},
			{"file": "flame", "at": Vector3(15.6, 3.94, -7.4), "db": 1.0, "unit": 3.5, "mark": "flame"},
			{"file": "wheel", "at": Vector3(8.4, 4.6, -24.6), "db": 4.0, "unit": 9.0, "mark": "noria"},
		],
		"events": {
			"gust": {"files": ["gust_1", "gust_2", "gust_3"], "every": [9.0, 22.0], "db": 2.0, "wide": true},
			"thunder": {"files": ["thunder_1", "thunder_2", "thunder_3"], "every": [24.0, 55.0], "db": 1.0, "wide": true, "quiet": true, "flash": true},
			"drip": {"files": ["drip_1", "drip_3", "drip_5"], "every": [6.0, 14.0], "db": 1.0, "unit": 6.0,
				"at": [Vector3(-14.5, 0.2, -12), Vector3(14.5, 0.2, 12)]},
		},
	},
}


static func court(arena_id: String, theme: String) -> String:
	var id := arena_id + ("_" + theme if theme != "" else "")
	if COURTS.has(id):
		return id
	return arena_id if COURTS.has(arena_id) else "lab"
