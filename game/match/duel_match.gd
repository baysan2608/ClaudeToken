class_name DuelMatch
extends RefCounted
## Best of three against a rival: intro beat, rounds, KO beat, result with a medal. Pure rules, no
## scene tree: Game calls tick() once per simulation tick and acts on the returned command; tests and
## tools drive it the same way.
##
## Phases:  intro -> fight -> ko -> (intro of the next round ...) -> result
## Fighters only act in "fight": Game sends blank intents in every other phase, while the world keeps
## stepping so bodies settle and stances breathe.

const ROUNDS_TO_WIN := 2
const INTRO_S := 3.4            # first round: the rival, then the two of them
const ROUND_INTRO_S := 1.6      # later rounds
const FIGHT_FLASH_S := 0.8      # "Fight" stays up this long into the round
const KO_S := 2.6
const ROUND_LIMIT_S := 90.0     # then the healthier fighter takes the round
const GOLD := 78.0              # score() thresholds
const SILVER := 52.0

var rival_id := "mason"
var level := 1
var item_id := ""               # training-path item this duel belongs to
var phase := "intro"
var t := 0.0                    # seconds in this phase
var to_win := ROUNDS_TO_WIN     # Gauntlet: one round decides
var start_health := Sim.HEALTH_MAX      # ... and the player comes as the last fight left them
var title := ""                 # ... and the entrance says which fight it is
var round_no := 1
var wins_player := 0
var wins_rival := 0
var round_result := ""          # "player" | "rival" | "draw" (last finished round)
var round_reason := ""          # "ko" | "time"
var medal := 0                  # result phase: rank earned in this match
var first_on := false          # the first win on this level, and it was not the easiest one on offer (filled in by GameActivity)
var best_medal := 0             # best ever (filled in by Game from the save)
var next_id := ""               # what Game offers next (filled in at the result)
# Totals over the match, player's side.
var fight_time := 0.0
var damage_taken := 0.0
var damage_dealt := 0.0
var perfects := 0
var rounds: Array[Dictionary] = []


static func from_def(d: Dictionary) -> DuelMatch:
	if not d.has("duel"):
		return null
	var m := DuelMatch.new()
	m.rival_id = d.duel.rival
	m.level = clampi(int(d.duel.level), -1, 2)      # -1: Game fills in the difficulty setting
	m.item_id = d.id
	return m


func fighting() -> bool:
	return phase == "fight"


## Advance one tick after the world has stepped. Returns "" or what Game must do now:
## "fight" (round starts), "ko" (round over: play the beat), "reset" (put both fighters back for the
## next round), "result" (match over).
func tick(player: ActorState, rival: ActorState, evs: Array[Dictionary]) -> String:
	t += Sim.DT
	match phase:
		"intro":
			if t >= (INTRO_S if round_no == 1 else ROUND_INTRO_S):
				_enter("fight")
				return "fight"
		"fight":
			fight_time += Sim.DT
			for e in evs:
				_count(e, player.id)
			var over := player.health <= 0.0 or rival.health <= 0.0
			if over or t >= ROUND_LIMIT_S:
				_finish_round(player, rival, "ko" if over else "time")
				return "ko"
		"ko":
			if t >= KO_S:
				if over():
					medal = grade()
					_enter("result")
					return "result"
				round_no += 1
				_enter("intro")
				return "reset"
	return ""


func _enter(p: String) -> void:
	phase = p
	t = 0.0


func _count(e: Dictionary, player_id: int) -> void:
	if int(e.get("actor", -1)) != player_id:
		return
	if e.type == "perfect_deflect" or e.type == "lightning_redirect":
		perfects += 1


func _finish_round(player: ActorState, rival: ActorState, reason: String) -> void:
	round_reason = reason
	if is_equal_approx(player.health, rival.health):
		round_result = "draw"        # nobody scores; the round is fought again
	elif player.health > rival.health:
		round_result = "player"
		wins_player += 1
	else:
		round_result = "rival"
		wins_rival += 1
	var hurt := start_health - player.health
	damage_taken += hurt
	damage_dealt += Sim.HEALTH_MAX - rival.health
	rounds.append({"result": round_result, "reason": reason, "time": t, "damage_taken": hurt})
	_enter("ko")


## Somebody has the rounds they need.
func over() -> bool:
	return wins_player >= to_win or wins_rival >= to_win


## The player doesn't want to look at the entrance again: half a second to the start.
func skip_intro() -> void:
	t = maxf(t, (INTRO_S if round_no == 1 else ROUND_INTRO_S) - 0.5)


func won() -> bool:
	return wins_player >= to_win


## 0..100+: start from full marks, lose them for damage and dawdling, win some back for perfect
## defences. Averages are per round, so a lost round costs what it should.
func score() -> float:
	var n := maxf(1.0, rounds.size())
	return 100.0 - 0.65 * damage_taken / n - 0.5 * maxf(0.0, fight_time / n - 25.0) + 6.0 * minf(perfects, 5)


## Medal rank: 0 lost, 1 won, 2 and 3 by score. Relaxed rivals give silver at most.
func grade() -> int:
	if not won():
		return 0
	var s := score()
	var rank := 3 if s >= GOLD else (2 if s >= SILVER else 1)
	return mini(rank, 2) if level == 0 else rank


func headline() -> String:
	match phase:
		"intro":
			if title != "":
				return title
			if round_no == 1 and Rivals.is_second(rival_id):
				return "Second meeting"
			return "Round %d" % round_no if wins_player + wins_rival < 2 else "Final round"
		"fight":
			return "Fight" if t < FIGHT_FLASH_S else ""
		"ko":
			if round_result == "draw":
				return "Both down" if round_reason == "ko" else "Even"
			if round_reason == "time":
				return "Time"
			return "%s down" % Rivals.get_def(rival_id).name if round_result == "player" else "You're down"
		"result":
			return "Victory" if won() else "Defeated"
	return ""


func detail() -> String:
	var rv := Rivals.get_def(rival_id)
	match phase:
		"intro":
			return String(rv.line) if round_no == 1 else "%d - %d" % [wins_player, wins_rival]
		"ko":
			if round_result == "draw":
				return "The round is fought again"
			return "%d - %d" % [wins_player, wins_rival]
		"result":
			return "%d - %d against %s" % [wins_player, wins_rival, rv.name] if won() else String(rv.tell)
	return ""


## Result: what the next medal would have taken ("" when there is nothing better to get).
func medal_hint() -> String:
	if phase != "result" or not won() or medal >= 3:
		return ""
	var s := roundi(score())
	if medal == 2 and level == 0:
		return "Gold is for Standard and Expert"
	return "%d points, %s from %d" % ([s, "gold", int(GOLD)] if medal == 2 else [s, "silver", int(SILVER)])


## Everything a HUD needs (contract documented in docs/GAME_DESIGN.md).
func info() -> Dictionary:
	var rv := Rivals.get_def(rival_id)
	return {"active": true, "phase": phase, "phase_time": t, "round": round_no, "rounds_to_win": to_win,
		"wins_player": wins_player, "wins_rival": wins_rival, "headline": headline(), "detail": detail(),
		"medal": Progression.MEDALS[medal], "best_medal": Progression.MEDALS[best_medal], "won": phase == "result" and won(),
		"rival": rival_id, "rival_name": rv.name, "rival_line": rv.line, "rival_tell": rv.tell,
		"rival_element": int(rv.elements[0]), "rival_elements": rv.elements,
		"score_line": "%d - %d" % [wins_player, wins_rival] if round_no > 1 else "", "level": level, "level_name": Rivals.LEVEL_NAMES[maxi(level, 0)],
		"time_left": maxf(0.0, ROUND_LIMIT_S - t) if phase == "fight" else ROUND_LIMIT_S,
		"time": fight_time, "damage_taken": damage_taken, "damage_dealt": damage_dealt, "perfects": perfects,
		"score": score(), "medal_hint": medal_hint(), "next_id": next_id, "item_id": item_id}


## Fight the same rival again from round one.
func restart() -> void:
	wins_player = 0
	wins_rival = 0
	round_no = 1
	medal = 0
	next_id = ""
	fight_time = 0.0
	damage_taken = 0.0
	damage_dealt = 0.0
	perfects = 0
	rounds.clear()
	round_result = ""
	_enter("intro")
