extends SceneTree
## Which marks do the stand-in players show, and how often?
##   tools/scripts/godot.sh --headless -s res://match/marks_lab.gd -- --rounds=40 --styles=plain,combiner [--rivals=mason,tide] [--level=1] [--skill=0.5] [--first=1]
## Prints for every mark the rounds in which each style showed it, and the first seed that did.

func _initialize() -> void:
	var o := {"rounds": "40", "styles": "plain", "rivals": ",".join(Marks.RIVAL_ORDER), "level": "1", "skill": "0.5", "first": "1"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			o[a.get_slice("=", 0).substr(2)] = a.get_slice("=", 1)
	for rival: String in o.rivals.split(","):
		var got := {}
		for style: String in o.styles.split(","):
			for k in int(o.rounds):
				var r := DuelSim.run({"rival": rival, "level": int(o.level), "seed": int(o.first) + k, "skill": float(o.skill), "style": style, "marks": true,
					"kit": {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}})
				for m: String in r.marks:
					var g: Dictionary = (got.get_or_add(m, {}) as Dictionary).get_or_add(style, {"n": 0, "seed": int(o.first) + k})
					g.n += 1
		for m: Dictionary in Marks.of(rival):
			var line := ""
			for style: String in o.styles.split(","):
				var g: Dictionary = (got.get(Marks.key(rival, m.id), {}) as Dictionary).get(style, {"n": 0, "seed": 0})
				line += "%10s" % ("%d (%d)" % [g.n, g.seed] if g.n > 0 else "-")
			print("%-26s%s" % [Marks.key(rival, m.id), line])
	quit()
