extends "res://actors/showcase_quiet.gd"
## Somebody is there: in the Quiet Hour one walks up to Mason, who looks up, says a word and, struck beside, bows: the duel begins where they
## stand. Driven by --autoplay=show_challenge (17 s). The path counts as finished, because nobody waits whom one may not duel yet.

const MASON := Vector3(9.5, 0.35, 9.6)


func bind(g: Game) -> void:
	super(g)
	if g.has_meta("challenge"):              # on the game, not a static: that kept the scripts alive at exit
		return
	g.set_meta("challenge", true)
	for it in Scenarios.path_items(g.progress):
		g.progress.finish_item(it.id, 2, 30.0)
	g.progress.seen["epilogue"] = true
	g.load_scenario.call_deferred("quiet_lab")


func _steps() -> Array:
	return [["put", Vector3(-1.2, 0, 4.6), MASON], ["wait", 1.2], ["walk", MASON, 2.4], ["look", MASON], ["wait", 2.2], ["hold", "attack", 0.05], ["wait", 9.0]]
