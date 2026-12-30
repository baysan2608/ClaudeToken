class_name DuelSim
extends RefCounted
## Headless rounds for tests and tuning: a rival's brain against a ScriptedPlayer (or another
## rival), with the measurements that say whether the fight is any good.


## opts: rival, level, seed, skill, arena ("" = the duel's own), limit s, foe ("" = scripted player,
## or a rival id), foe_level, style (a StylePlayer in the player's place), kit (what the player has unlocked),
## scenario (a fight of the Gauntlet by its id, instead of the rival's duel),
## health, boons and met_at (a fight of the Gauntlet: what the player comes in with),
## marks (true: "marks" in the result holds the marks shown in this one round, Marks.key),
## defeat (true: "defeat" is the Defeat of this one round),
## measure (true: "measure" in the result holds DuelStats.out; the player is actor 1).
static func run(opts: Dictionary) -> Dictionary:
	var id := String(opts.get("rival", "mason"))
	var seed_value := int(opts.get("seed", 1))
	var pr := Progression.new()
	pr.path = "user://duel_sim.cfg"
	var r := Scenarios.build(String(opts.get("scenario", "duel_%s@%d" % [id, int(opts.get("level", 1))])), pr, seed_value, String(opts.get("arena", "")))
	var w: CombatWorld = r.world
	var p: ActorState = r.player
	var o: ActorState = r.opponent
	var ai := AiBrain.new(w, o, r.ai_cfg, seed_value * 31 + 7)
	p.met_at = float(opts.get("met_at", -1.0))
	ai.begin_round()
	if opts.has("kit"):
		p.kit = (opts.kit as Dictionary).duplicate()
	p.health = float(opts.get("health", Sim.HEALTH_MAX))
	for b: String in opts.get("boons", []):
		p.boons[b] = true
	Gauntlet.fit(p)
	var pilot: RefCounted
	if String(opts.get("foe", "")) != "":
		var fd := Rivals.get_def(opts.foe)
		p.kit = (fd.kit as Dictionary).duplicate()
		pilot = AiBrain.new(w, p, Rivals.ai_cfg(opts.foe, int(opts.get("foe_level", 1))), seed_value * 17 + 3)
		(pilot as AiBrain).begin_round()
	elif String(opts.get("style", "")) != "":
		pilot = StylePlayer.create(opts.style, w, p, float(opts.get("skill", 0.5)), seed_value * 17 + 3)
	else:
		pilot = ScriptedPlayer.new(w, p, float(opts.get("skill", 0.5)), seed_value * 17 + 3)
	pilot.set("foe_brain", ai)       # mashers and turtles have no use for it
	var out := {"rival": id, "level": int(opts.get("level", 1)), "seed": seed_value, "winner": "draw", "time": 0.0,
		"idle": 0.0, "wall": 0.0, "wet": 0.0, "burnt": 0, "rev": 0.0, "far": 0.0, "bad": "", "launches": 0, "events": {}}
	var meter := DuelStats.new(w, [p.id, o.id]) if opts.get("measure", false) else null
	var blows := Blows.new(w) if opts.get("marks", false) or opts.get("defeat", false) else null
	var defeat := Defeat.new()
	var marks := Marks.Tracker.new(id)
	var limit := int(float(opts.get("limit", 90.0)) * Sim.HZ)
	var hist: Array[Vector3] = []
	var still := 0
	var last_move := Vector3.ZERO
	var rev := 0
	var n := 0
	for k in limit:
		var mine: ActorIntent = pilot.call("think", Sim.DT)
		BoonHand.tick(w, p, mine)
		w.step({p.id: mine, o.id: ai.think(Sim.DT)})
		n = k + 1
		var it := ai.intent
		if it.move.length() > 0.1 and last_move.length() > 0.1 and it.move.normalized().dot(last_move.normalized()) < -0.5:
			rev += 1
		last_move = it.move
		# Walking into something: the stick asks for speed, the body does not move.
		if it.move.length() > 0.4 and o.action == null and o.stun <= 0.0 and o.grounded and Vector2(o.vel.x, o.vel.z).length() > 1.0 \
				and not hist.is_empty() and o.pos.distance_to(hist[hist.size() - 1]) < 0.004:
			out.wall += Sim.DT
		hist.append(o.pos)
		if hist.size() > 180:
			# 3 s without moving a metre or doing anything = stuck / idle.
			var lo: Vector3 = hist.pop_front()
			if o.action == null and o.stun <= 0.0 and lo.distance_to(o.pos) < 0.7 and p.health > 0.0:
				still += 1
		if o.action != null:
			hist.clear()
		if o.in_water:
			out.wet += Sim.DT
		if o.pos.distance_to(p.pos) > 14.0:
			out.far += Sim.DT
		var evs := w.take_events()
		if meter != null:
			meter.observe(evs)
		if blows != null:
			var told := blows.read(evs)
			marks.read(told, p.id)
			defeat.read(told, p.id)
		for e in evs:
			var a := int(e.get("actor", -1))
			if e.type == "burn" and a == o.id:
				out.burnt += 1
			if a == o.id and e.type in ["launch", "lightning", "transform", "perfect_deflect", "deflect", "gust", "flare", "lash", "shield", "wall", "updraft", "drawing", "heating"]:
				out.events[e.type] = int(out.events.get(e.type, 0)) + 1
		if not o.pos.is_finite():
			out.bad = "non-finite position"
			break
		if p.health <= 0.0 or o.health <= 0.0:
			out.winner = "rival" if p.health <= 0.0 else "player"
			break
	out.time = n * Sim.DT
	out.idle = still * Sim.DT
	out.rev = rev / maxf(out.time, 0.1)
	out.hp_player = p.health
	out.hp_rival = o.health
	if out.winner == "draw" and p.health != o.health:
		out.winner = "player" if p.health > o.health else "rival"
	if blows != null:
		marks.end_round(out.winner == "player")
		out.marks = marks.fresh
		defeat.end_round(out.winner == "rival")
		out.defeat = defeat
	out.stats = ai.stats
	out.stats_player = (pilot as AiBrain).stats if pilot is AiBrain else {}
	if meter != null:
		out.measure = meter.out
	out.margin = o.health - p.health
	return out
