extends SceneTree
## One body of water (WaterBody): it is where the simulation says, as much as there is, stops at what stops it, ends on the floor, and costs nothing new
## while it runs.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_water_tests.gd [-- --time]      --time: prints microseconds per tick and picture
## Exits with code 0 on success, 1 on failure.

const AT := Vector3(-2.0, 0.0, 6.0)       # open paving of the lab
const KG := 12.0

var _fails: int = 0
var _checks: int = 0
var _litres := {}


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	_shaders()
	_drawn_and_thrown()
	_nothing_left()
	_behind_wall()
	_behind_guard()
	_round_somebody()
	_lash()
	_lash_in_time()
	_ring_and_lance()
	_no_more_than_that()
	_guard_sheet()
	_allocates_nothing()
	if "--time" in OS.get_cmdline_user_args():
		_time()
	print("litres drawn at the most for %.0f kg: %s" % [KG, _litres])
	print("water: %d passed, %d failed" % [_checks - _fails, _fails])
	quit(1 if _fails > 0 else 0)


## A world with two people, and its views.
class Stage:
	var w := CombatWorld.new(5)
	var views := BodyViews.new()
	var me: ActorState
	var rival: ActorState
	var intents := {}
	var host := Node3D.new()

	func _init(tree: SceneTree, away: float = 9.0) -> void:
		me = w.add_actor("a", AT, 0, {}, Sim.Element.WATER)
		rival = w.add_actor("b", AT + Vector3(0, 0, -away), 1, {}, Sim.Element.WATER)
		me.facing = atan2(0.0, -1.0)
		rival.facing = 0.0
		for a in w.actors:
			intents[a.id] = ActorIntent.new()
		tree.root.add_child(host)
		host.add_child(views)
		views.bind(w)

	## Water in the hands, drawn out of the floor beside them in `n` ticks.
	func hold(kg: float, n: int = 60) -> MatBody:
		var b := w.spawn_body(Sim.Mat.WATER, Sim.Form.STREAM, kg, me.pos + Vector3(0.6, 0.2, 0.2), "draw")
		b.controller = me.id
		b.hold_point = me.hand_point()
		me.held_body = b.id
		for i in n:
			b.pos = b.pos.lerp(me.hand_point() + Vector3(0.0, 0.0, -0.4), 0.2)
			b.vel = Vector3.ZERO
			views.push_state()
			views.render(1.0)
		return b

	func throw(b: MatBody, v: Vector3) -> void:
		w.release_body(me, v, true, 10.0, 10.0)
		b.form = Sim.Form.STREAM

	func step() -> void:
		w.step(intents)
		views.observe(w.take_events())
		views.push_state()
		views.render(1.0)

	func water(b: MatBody) -> WaterBody:
		return views.view_of(b.id) as WaterBody

	func end() -> void:
		host.free()


## m3 as it is drawn: every link with the mean of its two sections, and the caps of every end (see place_at() in water_tube_core.gdshaderinc: they
## reach 0.20 to 0.42 of the chord out, and hold about two thirds of a straight piece as long).
func _volume(wb: WaterBody) -> float:
	var o := 0.0
	for i in wb.count:
		if wb._wet[i] != 0:
			continue
		var a: float = wb._node[i].w
		var r := maxf(sqrt(a * 0.32) * 1.7, 0.20 * Vector3(wb._chord[i].x, wb._chord[i].y, wb._chord[i].z).length())
		if i + 1 < wb.count and wb._cut[i] == 0:
			o += 0.5 * (a + wb._node[i + 1].w) * wb._p[i].distance_to(wb._p[i + 1])
		else:
			o += a * r * 0.67
		if i == 0 or wb._cut[i - 1] != 0:
			o += a * r * 0.67
	return o


func _shaders() -> void:
	for kind: String in ["water_tube", "water_crown", "water_shield"]:
		for lite: String in ["", "_lite"]:
			var sh: Shader = load("res://presentation/shaders/%s%s.gdshader" % [kind, lite])
			_check(sh != null and not sh.get_shader_uniform_list().is_empty(), "%s%s compiles" % [kind, lite])
			var reads := sh != null and not sh.code.contains("#define WATER_LITE")
			_check(reads == (lite == ""), "%s%s %s the screen" % [kind, lite, "reads" if lite == "" else "does not read"])
	for nm: String in ["water_body_shadow", "puddle", "field_drop", "ice"]:
		_check(not (load("res://presentation/shaders/%s.gdshader" % nm) as Shader).get_shader_uniform_list().is_empty(), "%s compiles" % nm)
	var img := (load("res://presentation/vfx/tex/water_tear.png") as Texture2D)
	_check(img.get_width() * img.get_height() * 4 <= 256 * 1024, "the tear texture is not larger than 256 KB")


func _drawn_and_thrown() -> void:
	var s := Stage.new(self)
	var b := s.hold(KG, 10)
	var wb := s.water(b)
	_check(wb != null and wb.state == WaterBody.S.RISE, "water in the hands is one body of water")
	if wb == null:
		s.end()
		return
	b.controller = s.me.id
	s.me.held_body = b.id
	for i in 60:
		s.views.push_state()
		s.views.render(1.0)
		_check(_volume(wb) <= 1.5e-3 * KG, "held: %.1f litres drawn for %.0f kg" % [_volume(wb) * 1e3, KG])
	_check(_volume(wb) >= 0.6e-3 * KG, "and not much less than there is (%.1f)" % (_volume(wb) * 1e3))
	var low := 0
	for i in wb.count:
		if wb._p[i].y < wb._p[low].y:
			low = i
	_check(low > wb.count / 4 and low < wb.count * 3 / 4, "the fold hangs lowest near its middle (%d of %d)" % [low, wb.count])
	s.throw(b, Vector3(0, 1.5, -16.0))
	var worst := 0.0
	var fat := 0.0
	var ticks := 0
	while b.alive and s.water(b) == wb and wb.state in [WaterBody.S.RISE, WaterBody.S.FLY] and b.is_projectile() and ticks < 60:
		s.step()
		if s.water(b) != wb or wb.state != WaterBody.S.FLY:
			break
		ticks += 1
		if ticks > 7:
			worst = maxf(worst, wb._p[wb._lead].distance_to(b.pos))
		fat = maxf(fat, _volume(wb))
	_check(ticks > 12, "it flies (%d ticks)" % ticks)
	_check(worst <= 0.05, "in flight the head is where the simulation says (%.3f m off)" % worst)
	_litres["flying"] = snappedf(fat * 1e3, 0.1)
	_check(fat <= 1.5e-3 * KG, "flying: %.1f litres drawn for %.0f kg" % [fat * 1e3, KG])
	s.end()


func _nothing_left() -> void:
	var s := Stage.new(self)
	var b := s.hold(KG)
	var wb := s.water(b)
	s.throw(b, Vector3(0, 1.0, -12.0))
	for i in 10:
		s.step()
	s.w.remove_body(b, "test")
	var ticks := 0
	while (wb.visible or not s.views._loose.is_empty()) and ticks < 200:
		s.step()
		ticks += 1
	_check(ticks >= 12, "water without a body falls, it does not vanish (%d ticks)" % ticks)
	_check(ticks <= 90, "nothing remains after 1.5 s (%d ticks)" % ticks)
	_check(s.views.pool.get_stats()["water_body"][0] == 0, "and it is back in the pool")
	s.end()


## A wall of earth stops it: no part of the water that is drawn is behind the wall's face while the wall is in the way.
func _behind_wall() -> void:
	var s := Stage.new(self)
	var wall := s.w.spawn_body(Sim.Mat.STONE, Sim.Form.WALL, Sim.WALL_MASS, AT + Vector3(0, 0, -3.0), "test")
	wall.wall_half = Vector3(1.4, 0.95, 0.28)
	wall.wall_rise = 1.0
	wall.static_body = true
	wall.touch(s.rival.id, "wall", s.w.tick)
	var b := s.hold(KG)
	var wb := s.water(b)
	s.throw(b, Vector3(0, 0.0, -16.0))
	var face := wall.pos.z + wall.wall_half.z
	var deep := 0.0
	var met := false
	for i in 90:
		s.step()
		met = met or wb.state == WaterBody.S.FREE
		if not wb.visible:
			break
		for k in wb.count:
			var p := wb._p[k]
			if wb._wet[k] == 0 and absf(p.x - wall.pos.x) < wall.wall_half.x and p.y < wall.wall_half.y * 1.8:
				deep = maxf(deep, face - p.z)
	_check(met, "the wall stopped the water")
	_check(deep <= 0.10, "no water is drawn behind the wall that stopped it (%.2f m)" % deep)
	s.end()


## The same for a guard somebody holds up (its plane is told by BodyViews).
func _behind_guard() -> void:
	var s := Stage.new(self)
	var b := s.hold(KG)
	var wb := s.water(b)
	s.throw(b, Vector3(0, 1.0, -16.0))
	for i in 10:
		s.step()
	var at := b.pos + Vector3(0, 0, -0.1)
	s.w.remove_body(b, "test")
	wb.strike(at, Vector3(0, 0, 1))
	var deep := 0.0
	var speed := 0.0
	for i in 40:
		s.step()
		if not wb.visible:
			break
		for k in wb.count:
			if wb._wet[k] == 0:
				deep = maxf(deep, at.z - wb._p[k].z)
				speed = maxf(speed, (wb._p[k] - wb._q[k]).length() * 60.0)
	_check(deep <= 0.05, "no water is drawn behind a guard (%.2f m)" % deep)
	_check(speed > 2.0, "it runs on along the guard (%.1f m/s)" % speed)
	s.end()


## Somebody struck: the water goes round them and not through them, and stays in the air for a while.
func _round_somebody() -> void:
	var s := Stage.new(self, 4.0)
	var b := s.hold(KG)
	var wb := s.water(b)
	s.throw(b, Vector3(0, 1.0, -15.0))
	var struck := false
	var after := 0
	var fat := 0.0
	var inside := 0.0
	var torn := 0.0                             # on the average of what is in the air, in the first 0.15 s after the blow
	var longest := 0                            # masses in one piece in that time
	var tear := -1.0                            # as it left the hand
	for i in 120:
		s.step()
		if tear < 0.0 and wb.state == WaterBody.S.FLY:
			tear = 0.0
			for k in wb.count:
				tear += wb._tear[k] / wb.count
		if wb.state == WaterBody.S.FREE:
			struck = true
			after += 1
			if after <= 8:
				var sum := 0.0
				var n := 0
				var run := 0
				for k in wb.count:
					if wb._wet[k] == 0:
						sum += wb._tear[k]
						n += 1
					run = run + 1 if wb._wet[k] == 0 else 0
					longest = maxi(longest, run if after > 4 else 0)
					if wb._cut[k] != 0:
						run = 0
				torn = maxf(torn, sum / maxi(n, 1))
			fat = maxf(fat, _volume(wb))
			for k in wb.count:
				var d := wb._p[k] - s.rival.pos
				if wb._wet[k] == 0 and d.y > 0.0 and d.y < 1.7 and after > 1:
					inside = maxf(inside, 0.35 - Vector2(d.x, d.z).length())
		elif struck:
			break
	_check(struck, "the water met the rival")
	_check(after >= 18, "and goes on for at least 0.3 s (%d ticks)" % after)
	_litres["torn"] = snappedf(fat * 1e3, 0.1)
	_check(fat <= 1.5e-3 * KG, "torn: %.1f litres drawn for %.0f kg" % [fat * 1e3, KG])
	_check(tear >= 0.18, "thrown water is torn as it leaves the hand (%.2f)" % tear)
	_check(torn < 0.30, "for 0.15 s after the blow it is sheets, not strings (torn %.2f)" % torn)
	_check(longest >= 3 and longest <= 5, "in fingers of several masses each (%d)" % longest)
	_check(inside <= 0.08, "round them, not through them (%.2f m)" % inside)
	s.end()


func _lash() -> void:
	var s := Stage.new(self)
	var wb := s.views.water()
	var hand := AT + Vector3(0.2, 1.2, -0.3)
	wb.lash(hand, Vector3(0, 0, -1), 4.6)
	s.views.leave(wb)
	var far := 0.0
	var crossed := -1.0
	for i in 100:
		wb.hand_at = hand
		s.step()
		if not wb.visible:
			break
		var tip := wb._p[wb.count - 1] - hand
		far = maxf(far, Vector2(tip.x, tip.z).length()) if wb.state == WaterBody.S.WHIP else far
		if crossed < 0.0 and tip.x > 0.0 and i > 3:
			crossed = (i + 1) / 60.0
	_check(far > 4.6 * 0.80 and far <= 4.6 + 0.1, "the whip reaches as far as the rules, and no further (%.2f m of 4.6)" % far)
	_check(crossed > 0.0 and crossed <= 0.14, "its tip crosses the middle at once (%.2f s)" % crossed)
	_check(not wb.visible and s.views._loose.is_empty(), "and it has fallen in the end")
	s.end()


## A tapped lash played as the game plays it: when the blow counts the water is where it strikes, at whatever distance, and there all but at once
## (it was at the hand still, and came 0.05 to 0.1 s after its own hit).
func _lash_in_time() -> void:
	for held: int in [2, 6, 9]:                      # ticks the button is down
		for away: float in [2.0, 3.0, 4.2]:
			var s := Stage.new(self, away)
			var fx := FxDirector.new()
			s.host.add_child(fx)
			fx.world = s.w
			fx.views = s.views
			var it: ActorIntent = s.intents[s.me.id]
			it.aim_dir = Vector3(0, 0, -1)
			it.aim_active = true
			var near := INF
			var way := 0.0                              # how far the water had come before that
			for i in 40:
				it.attack_pressed = i == 1
				it.attack_held = i >= 1 and i < 1 + held
				s.w.step(s.intents)
				var evs := s.w.take_events()
				var counts := false
				for e in evs:
					if e.type == "lash":
						counts = true
						fx._whip(s.me.id, e)
				if counts:
					var chest := s.rival.pos + Vector3.UP
					for wb: WaterBody in s.views._loose:
						for k in wb.count:
							var d := wb._p[k] - chest
							near = minf(near, Vector2(d.x, d.z).length())
					break
				s.views.push_state()
				fx._lance_visual(s.me, s.me.action, 1.0 / 60.0)
				if fx._lances.has(s.me.id):
					var wb: WaterBody = fx._lances[s.me.id]
					way = maxf(way, Vector2(wb._p[wb.count - 1].x - s.me.pos.x, wb._p[wb.count - 1].z - s.me.pos.z).length())
			_check(near <= 0.5, "the lash is there when it counts: %.2f m off somebody %.1f m away, button down %d ticks" % [near, away, held])
			if held <= 6:
				_check(way > 1.5, "and it set out before that (%.1f m, button down %d ticks)" % [way, held])
			s.end()


## The ring that announces a lash, the water of an attack that is held: one body, given place by place; it goes into the whip without a jump.
func _ring_and_lance() -> void:
	var s := Stage.new(self)
	var wb := s.views.water()
	var pts := PackedVector3Array()
	for i in WaterBody.N:
		var a := TAU * 0.9 * i / (WaterBody.N - 1)
		pts.append(AT + Vector3(0.45 * cos(a), 1.2 + 0.45 * sin(a), -0.3))
	wb.pose(pts, 3.0, 0.15, Vector3(0, 0, -1))
	wb.show_at(1.0)
	_check(wb.visible and wb.is_playing(), "the ring is water")
	_check(_volume(wb) <= 1.5e-3 * 3.0, "no more of it than there is (%.1f litres)" % (_volume(wb) * 1e3))
	wb.pose(pts, 3.0, 0.15, Vector3(0, 0, -1), 0.3, Vector3(0.1, 0, 0))
	_check(wb._p[3].distance_to(pts[3]) > 0.05 and wb._p[3].distance_to(pts[3]) < 0.08, "it is carried with the hand and comes after")
	var was := wb._p[10]
	wb.lash(AT + Vector3(0, 1.2, -0.3), Vector3(0, 0, -1), 4.6)
	_check(wb._q[10].is_equal_approx(was), "the whip begins where the water is")
	wb.ice_from_tip(0.3)
	s.views.leave(wb)
	for i in 100:
		s.step()
	_check(not wb.visible, "gone at last")
	s.end()


func _no_more_than_that() -> void:
	var s := Stage.new(self)
	for i in 9:
		var wb := s.views.water()
		wb.lash(AT + Vector3(i * 0.2, 1.2, 0), Vector3(0, 0, -1), 4.0)
		s.views.leave(wb)
		s.step()
	_check(s.views._loose.size() <= BodyViews.WATER_LEFT + 1, "only the last few bodies are kept (%d)" % s.views._loose.size())
	_check(s.views.pool.get_stats()["water_body"][0] <= 4, "never more than four")
	s.views.clear()
	_check(s.views.pool.get_stats()["water_body"][0] == 0, "clear() takes all of them")
	s.end()


func _guard_sheet() -> void:
	var s := Stage.new(self)
	var g: WaterShieldView = s.views.pool.get_fx("water_shield")
	g.manual_time = true
	g.setup(0.16)
	_check(g.visible, "the guard is there at once")
	g.advance(WaterShieldView.GROW)
	_check(is_equal_approx(float(g._mat.get_shader_parameter("open01")), 1.0), "and as wide as it gets after 0.12 s")
	g.let_go(0.0)
	g.advance(WaterShieldView.FALL * 0.5)
	_check(g.visible and float(g._mat.get_shader_parameter("torn")) > 0.3, "let go, it tears")
	g.advance(WaterShieldView.FALL)
	_check(not g.visible, "and has fallen after 0.25 s")
	s.end()


func _allocates_nothing() -> void:
	var s := Stage.new(self)
	var wb := s.views.water()
	var before := 0
	var things := 0
	for lap in 6:
		if lap == 3:
			before = OS.get_static_memory_usage()
			things = int(Performance.get_monitor(Performance.OBJECT_COUNT))
		wb.reset()
		wb.on_acquire()
		var at := AT + Vector3(0, 1.2, 0)
		wb.begin(KG, at, at + Vector3(1, -1, 0), Vector3(0, 0, -1), Vector3.RIGHT)
		for i in 60:
			if i < 30:
				wb.draws(at + Vector3(1, -1, 0))
			wb.tick(at, Vector3.ZERO, KG, true, Vector3(0, 0, -1))
			wb.show_at(0.5)
		for i in 30:
			at += Vector3(0, 0, -12.0 / 60.0)
			wb.tick(at, Vector3(0, 0, -12.0), KG, false, Vector3(0, 0, -1))
			wb.show_at(0.5)
		wb.strike(at, Vector3(0, 0, 1))
		while wb.run():
			wb.show_at(0.5)
	var more := OS.get_static_memory_usage() - before
	_check(int(Performance.get_monitor(Performance.OBJECT_COUNT)) == things, "no object is made while water runs")
	_check(more <= 4096, "nothing is allocated after the first laps (%d bytes in 3)" % more)
	s.end()


func _time() -> void:
	var s := Stage.new(self)
	var wb := s.views.water()
	var at := AT + Vector3(0, 1.2, 0)
	var best := {}
	for lap in 40:
		wb.reset()
		wb.on_acquire()
		at = AT + Vector3(0, 1.2, 0)
		wb.begin(KG, at, at + Vector3(1, -1, 0), Vector3(0, 0, -1), Vector3.RIGHT)
		for part: String in ["held", "flying", "falling", "whip"]:
			if part == "falling":
				wb.strike(at, Vector3(0, 0, 1))
			elif part == "whip":
				wb.lash(AT + Vector3.UP, Vector3(0, 0, -1), 4.6)
				wb.hand_at = AT + Vector3.UP
			var ticks := 0
			var pics := 0
			for i in 12:
				if part == "flying":
					at.z -= 0.2
				var t0 := Time.get_ticks_usec()
				if part == "held" or part == "flying":
					wb.tick(at, Vector3(0, 0, -12) if part == "flying" else Vector3.ZERO, KG, part == "held", Vector3(0, 0, -1))
				else:
					wb.run()
				var t1 := Time.get_ticks_usec()
				wb.show_at(0.5)
				ticks += t1 - t0
				pics += Time.get_ticks_usec() - t1
			var was: Array = best.get(part, [INF, INF])
			best[part] = [minf(was[0], ticks / 12.0), minf(was[1], pics / 12.0)]
	for part: String in best:
		print("[time] %-8s tick %.0f us, picture %.0f us" % [part, best[part][0], best[part][1]])
	s.end()
