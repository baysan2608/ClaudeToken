extends SceneTree
## Measures what the player gets to see of the rival over whole simulated duels, on three screens and for both hands:
## share of the time the rival's upper body is more than 40 % hidden behind the player's own, out of the picture or under the buttons, or behind
## a pillar (cut: a pillar that stands between the fighters themselves); the same at close quarters (under 4 m); how fast the view turns and how hard it starts; damage that came from
## outside the picture. Every duel is simulated once and replayed for each camera.
##   tools/scripts/godot.sh --headless -s res://match/frame_lab.gd -- [--rivals=mason,ember] [--styles=plain,fire] [--seeds=2] [--first=1] [--level=1]

## name -> [size in points, safe-area insets (left, top, right, bottom), points per mm]
const SCREENS := {
	"SE": [Vector2(667, 375), Vector4.ZERO, 6.4],
	"phone": [Vector2(852, 393), Vector4(59, 0, 59, 21), 6.1],
	"iPad": [Vector2(1194, 834), Vector4(0, 24, 0, 20), 5.2],
}
const CLOSE := 4.0
const MINE := 0.36               # m: half the width of the player in a fighting stance, arms and cloth included
const HIDDEN := 0.4                # more of the rival's upper body than this out of sight counts as unseen


func _init() -> void:
	var rivals: Array = Rivals.ORDER
	var styles := ["plain", "fire", "earth"]
	var seeds := 2
	var first := 1
	var level := 1
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		match kv[0]:
			"rivals": rivals = Array(kv[1].split(","))
			"styles": styles = Array(kv[1].split(","))
			"seeds": seeds = int(kv[1])
			"first": first = int(kv[1])
			"level": level = int(kv[1])
	print("%-8s %-5s %-5s | %7s = %7s %7s %14s | %7s %9s | %8s %8s %8s | %9s" % ["rival", "", "hand", "unseen%", "covered", "outside", "pillar (cut)", "close%", "of close", "turn p99", "turn max", "acc p99", "blind dmg"])
	var total := {}
	for id: String in rivals:
		var reels: Array = []
		for st: String in styles:
			for s in seeds:
				reels.append(film(id, level, st, s + first))
		for sc: String in SCREENS:
			for side: float in [1.0, -1.0]:
				var r := {}
				for reel: Dictionary in reels:
					add(r, watch(reel, sc, side))
				_row(id, sc, side, r)
				add(total.get_or_add(sc + str(side), {}), r)
	for sc: String in SCREENS:
		for side: float in [1.0, -1.0]:
			_row("ALL", sc, side, total[sc + str(side)])
	quit()


static func add(into: Dictionary, r: Dictionary) -> void:
	for k: String in r:
		if r[k] is PackedFloat32Array:
			var v: PackedFloat32Array = into.get(k, PackedFloat32Array())
			v.append_array(r[k])
			into[k] = v
		else:
			into[k] = float(into.get(k, 0.0)) + float(r[k])


func _row(id: String, sc: String, side: float, r: Dictionary) -> void:
	var n := maxf(r.n, 1.0)
	print("%-8s %-5s %-5s | %6.1f%% = %6.1f%% %6.1f%% %6.1f%% (%4.1f) | %6.1f%% %8.1f%% | %8.2f %8.2f %8.1f | %4.0f/%4.0f" % [id, sc, "right" if side > 0.0 else "left",
		100.0 * r.unseen / n, 100.0 * r.covered / n, 100.0 * r.outside / n, 100.0 * r.pillar / n, 100.0 * r.cut / n, 100.0 * r.close / n, 100.0 * r.close_unseen / maxf(r.close, 1.0),
		quantile(r.turn, 0.99), quantile(r.turn, 1.0), quantile(r.acc, 0.99), r.blind, r.damage])


static func quantile(v: PackedFloat32Array, q: float) -> float:
	if v.is_empty():
		return 0.0
	v.sort()
	return v[mini(int(v.size() * q), v.size() - 1)]


## One round: where everything was at every tick, and what hit the player from where.
static func film(rival: String, level: int, style: String, seed_value: int, secs: float = 60.0) -> Dictionary:
	var pr := Progression.new()
	pr.path = "user://frame_lab.cfg"
	var r := Scenarios.build("duel_%s@%d" % [rival, level], pr, seed_value)
	var w: CombatWorld = r.world
	var p: ActorState = r.player
	var o: ActorState = r.opponent
	p.kit = {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}
	var ai := AiBrain.new(w, o, r.ai_cfg, seed_value * 31 + 7)
	ai.begin_round()
	var pilot := StylePlayer.create(style, w, p, 0.6, seed_value * 17 + 3)
	var out := {"arena": w.arena, "p": PackedVector3Array(), "o": PackedVector3Array(), "threat": [], "hits": []}
	var trail := {}
	for k in int(secs * 60.0):
		w.step({p.id: pilot.call("think", Sim.DT), o.id: ai.think(Sim.DT)})
		for e in w.take_events():
			if e.type == "hit" and int(e.actor) == p.id:
				var t: Array = trail.get(int(e.get("body", -1)), [])
				out.hits.append({"k": k, "damage": e.damage, "from": t[maxi(0, t.size() - 21)] if not t.is_empty() else o.pos})
		out.p.append(p.pos)
		out.o.append(o.pos)
		# The threat the game shows the camera (Game._threat_pos).
		var threat: Variant = null
		for b in w.bodies:
			if b.alive and b.attack_id != 0 and b.attack_owner != p.id:
				(trail.get_or_add(b.id, []) as Array).append(b.pos)
				var to := p.chest() - b.pos
				if threat == null and to.length() < 14.0 and b.vel.dot(to) > 0.0:
					threat = b.pos
		out.threat.append(threat)
		if p.health <= 0.0 or o.health <= 0.0:
			break
	return out


## The same round through one camera.
static func watch(reel: Dictionary, screen: String, side: float) -> Dictionary:
	var sc: Array = SCREENS[screen]
	var l := TouchLayout.new()
	l.configure(sc[0], sc[1], sc[2], 1.0, "default", side < 0.0)
	var rig := HandedCamera.new()
	rig.arena = reel.arena
	rig.aspect = sc[0].x / sc[0].y
	rig.side = side
	rig.room = absf(l.inner_edge() / l.viewport_size.x * 2.0 - 1.0) - 0.02
	rig.snap_to(reel.p[0], reel.o[0])
	var out := {"n": 0, "unseen": 0, "covered": 0, "outside": 0, "pillar": 0, "cut": 0, "close": 0, "close_unseen": 0, "blind": 0.0, "damage": 0.0,
		"turn": PackedFloat32Array(), "acc": PackedFloat32Array()}
	var seen_at := {}
	for h: Dictionary in reel.hits:
		out.damage += h.damage
		(seen_at.get_or_add(maxi(0, int(h.k) - 21), []) as Array).append(h)
	var look := -rig.view.basis.z
	var v := 0.0
	for k in reel.p.size():
		var p: Vector3 = reel.p[k]
		var o: Vector3 = reel.o[k]
		rig.update_rig(Sim.DT, p, o, reel.threat[k])
		var why := hidden(rig, p, o, l)
		var close := p.distance_to(o) < CLOSE
		out.n += 1
		out.close += int(close)
		if why != "":
			out.unseen += 1
			out[why] += 1
			out.cut += int(why == "pillar" and not (reel.arena as ArenaMap).has_los(p + Vector3(0, 1.3, 0), o + Vector3(0, 1.3, 0)))
			out.close_unseen += int(close)
		for h: Dictionary in seen_at.get(k, []):
			if not in_picture(rig, h.from + Vector3(0, 0.9, 0)):
				out.blind += h.damage
		var now := -rig.view.basis.z
		var turn := wrapf(atan2(now.x, now.z) - atan2(look.x, look.z), -PI, PI) / Sim.DT
		look = now
		if k > 0:
			out.turn.append(absf(turn))
			out.acc.append(absf(turn - v) / Sim.DT)
		v = turn
	rig.free()
	return out


static func in_picture(rig: CameraRig, at: Vector3) -> bool:
	var q := rig.view.affine_inverse() * at
	var t := tan(deg_to_rad(rig.view_fov) * 0.5)
	return q.z < -0.05 and absf(q.y) < -q.z * t and absf(q.x) < -q.z * t * rig._aspect()


## Why the rival's upper body (hips to head) can't be made out: "covered" by the player, "outside" the picture or under one
## of the buttons, behind a "pillar", or "" when more than half of it can. `l`: the touch layout of that screen.
static func hidden(rig: CameraRig, p: Vector3, o: Vector3, l: TouchLayout) -> String:
	var torso := rig.screen_box(o + Vector3(0, 0.9, 0), 0.25, 0.9)
	if torso.get_area() <= 0.0:
		return "outside"
	var me := rig.screen_box(p, MINE, 1.75)
	var out := 0
	var behind := 0
	for i in 5:
		for j in 8:
			var q := torso.position + torso.size * Vector2((i + 0.5) / 5.0, (j + 0.5) / 8.0)
			var px := Vector2((q.x + 1.0) * 0.5, (1.0 - q.y) * 0.5) * l.viewport_size
			var gone := absf(q.x) > 1.0 or absf(q.y) > 1.0
			for id in TouchLayout.COUNT:
				gone = gone or (id != TouchLayout.Id.CANCEL and id != TouchLayout.Id.GREAT and px.distance_to(l.centers[id]) < l.radii[id])
			if gone:
				out += 1
			elif me.has_point(q):
				behind += 1
	if out + behind > HIDDEN * 40.0:
		return "outside" if out > behind else "covered"
	var arena: ArenaMap = rig.arena
	if not arena.has_los(rig.view.origin, o + Vector3(0, 1.6, 0)) and not arena.has_los(rig.view.origin, o + Vector3(0, 1.1, 0)):
		return "pillar"
	return ""
