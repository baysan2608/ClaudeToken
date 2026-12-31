class_name SfxBank
extends RefCounted
## The sound-effect library described by assets/audio/manifest.json: streams, mix levels, voice caps,
## priorities and variant groups (several takes of one sound that are picked without immediate repeats).

const DIR := "res://assets/audio/"

var manifest := {}
var groups := {}             # group -> PackedStringArray of sound names, manifest order
var rng := RandomNumberGenerator.new()
var _streams := {}
var _last := {}              # group -> index of the take played last


func load_library() -> void:
	manifest = {}
	groups = {}
	rng.randomize()
	if FileAccess.file_exists(DIR + "manifest.json"):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "manifest.json"))
		if j is Dictionary:
			manifest = j
	for nm: String in manifest:
		var g := String((manifest[nm] as Dictionary).get("group", nm))
		if not groups.has(g):
			groups[g] = PackedStringArray()
		var list: PackedStringArray = groups[g]
		list.append(nm)
		groups[g] = list


## Loads every stream up front so no sound ever hits the disk in the middle of a fight.
func preload_all() -> void:
	for nm: String in manifest:
		stream(nm)


func stream(nm: String) -> AudioStream:
	if _streams.has(nm):
		return _streams[nm]
	var path := DIR + nm + ".wav"
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	if s is AudioStreamWAV and bool((manifest.get(nm, {}) as Dictionary).get("loop", false)):
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(round(w.get_length() * w.mix_rate)) - 1        # the last sample itself: one further there is nothing, and that ticks in every round
	_streams[nm] = s
	return s


func has(nm: String) -> bool:
	return manifest.has(nm)


func group_of(nm: String) -> String:
	var e: Dictionary = manifest.get(nm, {})
	return String(e.get("group", nm))


## Asking for a group's base name ("hit_light") picks one of its takes; asking for a specific take
## ("hit_light_2") returns it unchanged.
func pick(nm: String) -> String:
	if not groups.has(nm):
		return nm
	var list: PackedStringArray = groups[nm]
	var n := list.size()
	if n == 1:
		return list[0]
	var last: int = _last.get(nm, -1)
	var i := rng.randi_range(0, n - 1)
	if i == last:
		i = (i + 1 + rng.randi_range(0, n - 2)) % n
	_last[nm] = i
	return list[i]


func volume(nm: String) -> float:
	var e: Dictionary = manifest.get(nm, {})
	return float(e.get("suggested_volume_db", -6.0))


func category(nm: String) -> String:
	var e: Dictionary = manifest.get(nm, {})
	return String(e.get("category", ""))


## The file's own level (loudest 100 ms, K-weighted, phone high-pass), before volume and distance.
func loudness(nm: String) -> float:
	var e: Dictionary = manifest.get(nm, {})
	return float(e.get("loudness_db", -15.0))


func cap(nm: String) -> int:
	var e: Dictionary = manifest.get(nm, {})
	return int(e.get("max_voices", 3))


func priority(nm: String) -> int:
	var e: Dictionary = manifest.get(nm, {})
	return int(e.get("priority", 40))
