class_name AudioMoments
extends RefCounted
## Reads the course of the game (title, menu, duel phases, results, the credits page) a few times a second and tells the
## score and the ambience about it, so that the rest of the game needs no calls for music. It only reads.
##
## Game connects it with one line: `audio.follow(self)`. Reward sounds that Game and GameActivity ask for with
## ui("unlock") are heard as what they mean here: a round begins, a medal, a technique, a chapter.

const PERIOD := 0.1
const RIVAL_DELAY_S := 0.35         # into the entrance of the rival
const RESULT_DELAY_S := 0.25

var audio: AudioDirector
var game: Game

var _t := 0.0
var _phase := ""
var _round := -1
var _duel: DuelMatch = null
var _beaten := {}                     # duels that end a chapter and were won before this one began


func _init(director: AudioDirector, g: Game) -> void:
	audio = director
	game = g


func in_duel() -> bool:
	return _match() != null


## The duel the player is in; the demonstration behind the title is none.
func _match() -> DuelMatch:
	if game.activity == null or game.activity.attract:
		return null
	return game.activity.duel


func update(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = PERIOD
	var arena := game.world.arena.id if game.world != null else "lab"
	audio.music.set_place(arena, light())
	audio.ambient.set_court(arena, light())
	audio.music.set_state(state())
	_watch_duel()


## The light on the court as it stands there: free practice may have another one than the scenario names.
func light() -> String:
	return String(game.arena_view.theme) if game.world != null and game.arena_view != null else ""


func state() -> String:
	var sp := game.hub.settings_panel if game.hub != null else null
	if sp != null and sp.is_open() and sp._page == SettingsPanel.Page.ABOUT:
		return "credits"
	if game.title != null and is_instance_valid(game.title) and not game.title.is_leaving():
		return "menu" if sp != null and sp.is_open() else "title"
	var d := _match()
	if d == null and game.world != null and game.world.wild != null:
		return "great" if GreatCues.lives(game.world) else "quiet"      # the open land: still, until a great form is abroad
	if d == null:
		return "quiet" if game.hud != null and game.hud.quiet else "fight"
	if d.phase == "result":
		return "victory" if d.won() else "defeat"
	var last := DuelMatch.ROUNDS_TO_WIN - 1
	return "tense" if d.wins_player == last and d.wins_rival == last else "fight"


func _watch_duel() -> void:
	var d := _match()
	if d != _duel:
		_duel = d
		_phase = ""
		_round = -1
	if d == null or (d.phase == _phase and d.round_no == _round):
		return
	_phase = d.phase
	_round = d.round_no
	match _phase:
		"intro":
			if d.round_no == 1:
				remember_wins()
				var el := int(Rivals.get_def(d.rival_id).elements[0])
				audio.music.stinger(MusicSets.RIVAL_STINGERS[el], RIVAL_DELAY_S)
		"ko":
			audio.music.stinger("knockout" if d.round_reason == "ko" else "round_start")
		"result":
			audio.music.stinger(result_stinger(d), RESULT_DELAY_S)


## A win that opens the next chapter says so; else a medal, else a plain win.
func result_stinger(d: DuelMatch) -> String:
	if not d.won():
		return "defeat"
	if opens_chapter(d.item_id):
		return "chapter"
	return "medal" if d.medal >= 3 else "victory"


## True when this duel ends a chapter, there is a next one, and it was won for the first time just now.
func opens_chapter(item_id: String) -> bool:
	for i in TrainingPath.CHAPTERS.size() - 1:
		if (TrainingPath.CHAPTERS[i].items as Array).back() == item_id:
			return not _beaten.has(item_id)
	return false


## Which chapters were finished before this duel: the save already has the win when the result is announced.
func remember_wins() -> void:
	for c in TrainingPath.CHAPTERS:
		var last: String = (c.items as Array).back()
		if TrainingPath.is_done(game.progress, last):
			_beaten[last] = true


## A reward or go signal asked for by its old name. Returns the interface sound to play instead ("" = none).
func translate(nm: String) -> String:
	if nm != "unlock" and nm != "tick" and nm != "challenge_fail":
		return nm
	var act := game.activity
	var d := _match()
	if d != null:
		if d.phase == "result":
			return ""                                  # the result has its own stinger
		audio.music.stinger("round_start")
		return ""
	if nm != "unlock" or act == null:
		return nm
	if act.trial_rank > 0:
		audio.music.stinger("technique" if act.get("_first_time") == true else "medal", 0.2)
	elif act.lesson != null and act.lesson.done():
		audio.music.stinger("medal", 0.25)
	elif act.lesson == null and act.trial_wait_s > 0.0:
		audio.music.stinger("round_start")                 # a trial begins
		return ""
	return nm
