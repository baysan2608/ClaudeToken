extends SceneTree
## Measures the balance over large batches of rounds: every rival at every level against stand-in players of several skills
## and styles (StylePlayer), with DuelStats watching. Numbers and reading: docs/BALANCE.md.
##   tools/scripts/godot.sh --headless -s res://match/balance_lab.gd -- [--rivals=mason,tide] [--levels=0,1,2]
##       [--styles=plain,earth,...] [--skills=0.3,0.7] [--seeds=6] [--first=701,5001] [--jobs=4] [--save=file.json | --load=file.json] [--sections=win,moves,...]
## first: where the seeds of a block begin; several blocks are pooled, because one block of 750 rounds puts a rival up to 8 points off.
## Sections: path (who wins, with the standard error, by rival and by style, all skills together), deep (the exchanges per minute, by rival), win, style,
## moves, matter, warn, pace, falls (knockdowns and broken guards a round), use (what moves people and
## uses the place, a round). Work is dealt to `jobs` processes of its own.

const KIT := {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}
const SECTIONS := ["path", "deep", "win", "style", "moves", "matter", "warn", "pace", "falls", "use"]
## What moves people and uses the place: how often a round, by the player and by the rival (DuelStats "hands").
const USES := {"run_strike": "on the run", "clash": "stone on stone", "shove": "wall sent", "ride": "rides", "hearth": "drawn from fires", "douse": "fires put out", "laden": "stones in the wind", "sprayed": "puddles torn up", "whirl": "whirls"}
## Exchanges in which matter changes state, comes back, or carries a current (DuelStats "hands").
const MOLTEN := ["melt", "pour"]
const RETURNED := ["redirect", "gust_return", "rethrown", "water_return"]
const SENT_HOME := ["bolt_return"]
const CURRENT := ["conduct"]

var rivals: Array = Rivals.ORDER.duplicate()
var levels := [0, 1, 2]
var styles: Array = StylePlayer.ALL.duplicate()
var skills := [0.3, 0.7]
var seeds := 4
var first := [1]
var jobs := 4
var shard := -1
var save := ""
var sections: Array = SECTIONS.duplicate()


func _init() -> void:
	var load_from := ""
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		match kv[0]:
			"rivals": rivals = Array(kv[1].split(","))
			"levels": levels = Array(kv[1].split(",")).map(func(x: String) -> int: return int(x))
			"styles": styles = Array(kv[1].split(","))
			"skills": skills = Array(kv[1].split(",")).map(func(x: String) -> float: return float(x))
			"seeds": seeds = int(kv[1])
			"first": first = Array(kv[1].split(",")).map(func(x: String) -> int: return int(x))
			"jobs": jobs = int(kv[1])
			"shard": shard = int(kv[1])
			"save": save = kv[1]
			"load": load_from = kv[1]
			"sections": sections = Array(kv[1].split(","))
	if shard >= 0:
		_store(save, _fight())
		quit()
		return
	var rows: Array = []
	if load_from != "":
		rows = JSON.parse_string(FileAccess.get_file_as_string(load_from))
	else:
		rows = _spread()
		if save != "":
			_store(save, rows)
	_report(rows)
	quit()


func _store(path: String, rows: Array) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(rows))


func _fight() -> Array:
	var rows: Array = []
	var k := 0
	for id: String in rivals:
		for lv: int in levels:
			for st: String in styles:
				for sk: float in _skills_of(st):
					for s in seeds * first.size():
						k += 1
						if shard >= 0 and k % jobs != shard:
							continue
						var sd: int = int(first[s / seeds]) + s % seeds
						var r := DuelSim.run({"rival": id, "level": lv, "style": st, "skill": sk, "seed": sd, "kit": KIT if st != "plain" else {}, "measure": true})
						rows.append({"rival": id, "level": lv, "style": st, "skill": sk, "seed": sd, "winner": r.winner, "time": r.time,
							"player": r.hp_player, "foe": r.hp_rival, "m": r.measure, "plays": r.stats, "own": r.stats_player})
	return rows


## Mashers and turtles have no skill to vary.
func _skills_of(st: String) -> Array:
	return [0.5] if st == "turtle" or st.begins_with("mash") else skills


func _spread() -> Array:
	var tmp := OS.get_user_data_dir() + "/balance_%d_" % OS.get_process_id()
	var pids: Array[int] = []
	for j in jobs:
		pids.append(OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://match/balance_lab.gd", "--",
			"--shard=%d" % j, "--jobs=%d" % jobs, "--seeds=%d" % seeds, "--first=" + ",".join(first.map(func(x: int) -> String: return str(x))), "--rivals=" + ",".join(rivals), "--styles=" + ",".join(styles),
			"--levels=" + ",".join(levels.map(func(x: int) -> String: return str(x))), "--skills=" + ",".join(skills.map(func(x: float) -> String: return str(x))),
			"--save=%s%d.json" % [tmp, j]]))
	var rows: Array = []
	for j in jobs:
		while OS.is_process_running(pids[j]):
			OS.delay_msec(100)
		var p := "%s%d.json" % [tmp, j]
		rows.append_array(JSON.parse_string(FileAccess.get_file_as_string(p)))
		DirAccess.remove_absolute(p)
	return rows


# ------------------------------------------------------------------ the tables

static func _median(v: Array, q: float = 0.5) -> float:
	if v.is_empty():
		return 0.0
	v.sort()
	return v[clampi(int(v.size() * q), 0, v.size() - 1)]


static func _sum(d: Dictionary) -> float:
	var s := 0.0
	for k: String in d:
		s += float(d[k])
	return s


static func _acc(into: Dictionary, d: Dictionary) -> void:
	for k: String in d:
		into[k] = float(into.get(k, 0.0)) + float(d[k])


func _report(rows: Array) -> void:
	print("%d rounds" % rows.size())
	if rows.is_empty():
		return
	if sections.has("path"):
		_path(rows)
	if sections.has("deep"):
		_deep(rows)
	if sections.has("win"):
		_wins(rows)
	if sections.has("pace"):
		_pace(rows)
	if sections.has("style"):
		_styles(rows)
	if sections.has("moves"):
		_moves(rows, "1", "Player's side, all styles")
		_moves(rows, "2", "Rivals")
	if sections.has("matter"):
		_matter(rows)
	if sections.has("warn"):
		_warn(rows)
	if sections.has("falls"):
		_falls(rows)
	if sections.has("use"):
		_use(rows)


## How often a round each of USES happens: the player / the rival.
func _use(rows: Array) -> void:
	var head := "\nA ROUND, player / rival "
	for k: String in USES:
		head += "%20s" % USES[k]
	print(head)
	for lv: int in levels:
		for id: String in rivals + ["all"]:
			var here := rows.filter(func(r: Dictionary) -> bool: return int(r.level) == lv and (id == "all" or r.rival == id) and _thinks(r))
			if here.is_empty():
				continue
			var line := "%-10s %d            " % [id, lv]
			for k: String in USES:
				var n := [0.0, 0.0]
				for r: Dictionary in here:
					for i in 2:
						n[i] += float((r.m.hands[str(i + 1)] as Dictionary).get(k, 0.0))
				line += "%20s" % ("%.2f / %.2f" % [n[0] / here.size(), n[1] / here.size()])
			print(line)


## How often somebody goes down, loses the guard, or is thrown off by a perfect guard, per round: the player / the rival.
func _falls(rows: Array) -> void:
	print("\nA ROUND, player / rival     knocked down        guard broken        thrown off by a perfect guard   perfect guards")
	for lv: int in levels:
		for id: String in rivals + ["all"]:
			var here := rows.filter(func(r: Dictionary) -> bool: return int(r.level) == lv and (id == "all" or r.rival == id) and _thinks(r))
			if here.is_empty():
				continue
			var line := "%-10s %d            " % [id, lv]
			for k: String in ["knockdown", "guard_break", "rebuff", "perfect"]:
				var n := [0.0, 0.0]
				for r: Dictionary in here:
					for i in 2:
						n[i] += float(((r.m.hands if k == "perfect" else r.m.falls)[str(i + 1)] as Dictionary).get(k, 0.0))
				line += "%6.2f / %-6.2f      " % [n[0] / here.size(), n[1] / here.size()]
			print(line)


static func _thinks(r: Dictionary) -> bool:
	return not String(r.style).begins_with("mash") and r.style != "turtle"


static func _share(rows: Array) -> String:
	return "   -" if rows.is_empty() else "%3d%%" % roundi(100.0 * rows.filter(func(r: Dictionary) -> bool: return r.winner == "player").size() / rows.size())


## The same with its standard error: "55±3%".
static func _share_se(rows: Array) -> String:
	if rows.is_empty():
		return "   -"
	var p := float(rows.filter(func(r: Dictionary) -> bool: return r.winner == "player").size()) / rows.size()
	return "%3d±%d%%" % [roundi(100.0 * p), ceili(100.0 * sqrt(p * (1.0 - p) / rows.size()))]


## One line a level: how hard each rival is, how long a round takes, how the styles and skills do. Thinking styles only.
func _path(rows: Array) -> void:
	var all := rows.filter(_thinks)
	for lv: int in levels:
		var here := all.filter(func(r: Dictionary) -> bool: return int(r.level) == lv)
		var line := "\nLEVEL %d  %d rounds, player wins %s\n  rival:" % [lv, here.size(), _share(here)]
		for id: String in rivals:
			var q := here.filter(func(r: Dictionary) -> bool: return r.rival == id)
			line += "  %s %s %2.0f s" % [id, _share_se(q), _median(q.map(func(r: Dictionary) -> float: return float(r.time)))]
		line += "\n  style:"
		for st: String in styles:
			line += "  %s %s" % [st, _share_se(here.filter(func(r: Dictionary) -> bool: return r.style == st))]
		for st: String in styles:
			line += "\n  %-6s" % st
			for id: String in rivals:
				line += "  %s %s" % [id, _share_se(here.filter(func(r: Dictionary) -> bool: return r.style == st and r.rival == id))]
		line += "\n  skill:"
		for sk: float in skills:
			line += "  %.1f %s" % [sk, _share(here.filter(func(r: Dictionary) -> bool: return absf(float(r.skill) - sk) < 0.01))]
		print(line)


## Exchanges per minute, both sides, counted only in duels where somebody has the element for them.
func _deep(rows: Array) -> void:
	print("\nDEEP EXCHANGES a minute, both sides (in duels where a kit allows it)\n%-14s%22s%22s%22s%22s" % ["", "melts + pours", "sent back, rethrown", "bolts back", "conducted"])
	var all := rows.filter(_thinks)
	for lv: int in levels:
		for id: String in rivals + ["all"]:
			var line := "%-10s %d  " % [id, lv]
			for keys: Array in [MOLTEN, RETURNED, SENT_HOME, CURRENT]:
				var secs := 0.0
				var n := 0.0
				for r: Dictionary in all:
					if int(r.level) != lv or (id != "all" and r.rival != id):
						continue
					if keys != RETURNED and not (r.style in ["fire", "combiner"] or r.rival in ["ember", "warden"]):
						continue
					secs += float(r.time)
					for who: String in ["1", "2"]:
						for k: String in keys:
							n += float(r.m.hands[who].get(k, 0.0))
				line += "%22s" % ("-" if secs <= 0.0 else "%.2f" % (60.0 * n / secs))
			print(line)


## Player wins in % by style (rows) and rival@level (columns).
func _wins(rows: Array) -> void:
	print("\nPLAYER WINS %")
	var head := "%-16s" % ""
	for id: String in rivals:
		for lv: int in levels:
			head += "%5s%d" % [id.left(4), lv]
	print(head + "    all")
	for st: String in styles:
		for sk: float in _skills_of(st):
			var line := "%-11s %.1f " % [st, sk]
			var all := [0, 0]
			for id: String in rivals:
				for lv: int in levels:
					var n := 0
					var win := 0
					for r: Dictionary in rows:
						if r.style == st and absf(float(r.skill) - sk) < 0.01 and r.rival == id and int(r.level) == lv:
							n += 1
							win += int(r.winner == "player")
					line += "%6s" % ("-" if n == 0 else str(roundi(100.0 * win / n)))
					all[0] += win
					all[1] += n
			print(line + "%7d" % roundi(100.0 * all[0] / maxf(1, all[1])))


func _pace(rows: Array) -> void:
	print("\nPACE            time med  p10  p90  >80 s  quiet med  max  stun % of time (player)  worst chain dmg p95 max  secs max  (thinking styles only)")
	for id: String in rivals:
		for lv: int in levels:
			var t := []
			var q := []
			var c := []
			var cs := []
			var stun := 0.0
			var secs := 0.0
			for r: Dictionary in rows:
				if r.rival == id and int(r.level) == lv and not String(r.style).begins_with("mash") and r.style != "turtle":
					t.append(float(r.time))
					q.append(float(r.m.quiet))
					c.append(float(r.m.chain["1"].damage))
					cs.append(float(r.m.chain["1"].secs))
					stun += float(r.m.stuck["1"])
					secs += float(r.time)
			if t.is_empty():
				continue
			print("%-8s %d %12.1f %5.1f %5.1f %5.1f%% %8.1f %6.1f %12.1f%% %24.0f %4.0f %9.1f" % [id, lv, _median(t), _median(t, 0.1), _median(t, 0.9),
				100.0 * t.filter(func(x: float) -> bool: return x > 80.0).size() / t.size(), _median(q), _median(q, 1.0), 100.0 * stun / secs, _median(c, 0.95), _median(c, 1.0), _median(cs, 1.0)])


func _styles(rows: Array) -> void:
	print("\nSTYLES       skill  dmg/s dealt  taken   dealt with (share of damage)")
	for st: String in styles:
		for sk: float in _skills_of(st):
			var secs := 0.0
			var d := {}
			var tk := {}
			for r: Dictionary in rows:
				if r.style == st and absf(float(r.skill) - sk) < 0.01:
					secs += float(r.time)
					_acc(d, r.m.dealt["1"])
					_acc(tk, r.m.taken["1"])
			print("%-11s  %.1f %10.2f %8.2f   %s" % [st, sk, _sum(d) / secs, _sum(tk) / secs, _shares(d, 6)])


static func _shares(d: Dictionary, n: int) -> String:
	var keys := d.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return float(d[a]) > float(d[b]))
	var out := PackedStringArray()
	var all := maxf(_sum(d), 0.001)
	for k: String in keys.slice(0, n):
		out.append("%s %d" % [k, roundi(100.0 * float(d[k]) / all)])
	return ", ".join(out)


func _moves(rows: Array, who: String, title: String) -> void:
	print("\nMOVES: %s\n%-22s uses/min  land%%  dmg/use  dmg/Focus  dmg/s of its time" % [title, ""])
	var u := {}
	var l := {}
	var d := {}
	var f := {}
	var s := {}
	var secs := 0.0
	for r: Dictionary in rows:
		secs += float(r.time)
		_acc(u, r.m.uses[who])
		_acc(l, r.m.landed[who])
		_acc(d, r.m.dealt[who])
		_acc(f, r.m.focus[who])
		_acc(s, r.m.secs[who])
	var base := {}
	for k: String in s:
		base[k] = true
	for k: String in d:
		base[k] = true
	var keys := base.keys()
	keys.sort()
	for k: String in keys:
		var uses := float(u.get(k, 0.0))
		print("%-22s %7.2f %6s %7.2f %9s %12.2f" % [k, 60.0 * uses / secs, "%d" % roundi(100.0 * float(l.get(k, 0.0)) / uses) if uses > 0.0 else "-",
			float(d.get(k, 0.0)) / maxf(uses, 1.0), "%.2f" % (float(d.get(k, 0.0)) / float(f[k])) if float(f.get(k, 0.0)) > 1.0 else "-", float(d.get(k, 0.0)) / maxf(float(s.get(k, 0.0)), 0.01) if s.has(k) else 0.0])


func _matter(rows: Array) -> void:
	print("\nMATTER CHANGING HANDS, per minute (both sides)")
	for st: String in ["all"] + styles:
		var h := {}
		var secs := 0.0
		for r: Dictionary in rows:
			if st == "all" or r.style == st:
				secs += float(r.time)
				_acc(h, r.m.hands["1"])
				_acc(h, r.m.hands["2"])
		var line := PackedStringArray()
		var keys := h.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return float(h[a]) > float(h[b]))
		for k: String in keys:
			line.append("%s %.2f" % [k, 60.0 * float(h[k]) / secs])
		print("%-11s %s" % [st, ", ".join(line)])


func _warn(rows: Array) -> void:
	print("\nDAMAGE TO THE PLAYER BY LEVEL: share that could be answered at 0.25 / 0.30 / 0.35 s, and why not at 0.30 s")
	for lv: int in levels:
		var could := [0.0, 0.0, 0.0]
		var why := {}
		var all := 0.0
		for r: Dictionary in rows:
			if int(r.level) != lv or String(r.style).begins_with("mash"):
				continue
			for x: Dictionary in r.m.warn:
				if int(x.on) == 1 and int(x.by) == 2:
					all += float(x.damage)
					for k in 3:
						could[k] += float(x.damage) if x.could[k] else 0.0
					_acc(why, {x.why: float(x.damage)})
		if all > 0.0:
			print("level %d  %3d %% %3d %% %3d %%   %s" % [lv, roundi(100.0 * could[0] / all), roundi(100.0 * could[1] / all), roundi(100.0 * could[2] / all), _shares(why, 5)])
	print("\nWARNING GIVEN BY RIVALS' HITS ON THE PLAYER, s from the first sign to the blow: hits / shortest tenth / median / share under 0.35 s")
	print("%-34s%s" % ["", "".join(levels.map(func(lv: int) -> String: return "%-28s" % Rivals.LEVEL_NAMES[lv]))])
	var by := {}
	for r: Dictionary in rows:
		for x: Dictionary in r.m.warn:
			if int(x.by) == 2 and int(x.on) == 1:
				var k := String(x.move) + (" (heavy)" if x.heavy else "")
				((by.get_or_add(k, {}) as Dictionary).get_or_add(int(r.level), []) as Array).append(float(x.lead))
	var keys := by.keys()
	keys.sort()
	for k: String in keys:
		var line := "%-34s" % k
		for lv: int in levels:
			var v: Array = by[k].get(lv, [])
			line += "%-28s" % ("-" if v.is_empty() else "%5d  %.2f  %.2f  %3d %%" % [v.size(), _median(v, 0.1), _median(v), roundi(100.0 * v.filter(func(q: float) -> bool: return q < 0.345).size() / v.size())])
		print(line)
