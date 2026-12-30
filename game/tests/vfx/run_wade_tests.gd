extends SceneTree
## People in the pool and what falls into it (WadeFX, told by FxDirector): a patch for each while they are in the water, one draw for all, gone after.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_wade_tests.gd [-- --time]      --time: prints microseconds a frame with everything in it
## Exits with code 0 on success, 1 on failure.

const DT := 1.0 / 60.0

var _fails := 0
var _checks := 0
var _h: SimHarness
var _a: ActorState
var _views: BodyViews
var _fx: FxDirector
var _fv: FighterView
var _mid: Vector3


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	_stage()
	_wades()
	_by_weight()
	_stones()
	_kerb()
	_wall_comes_up()
	_runs_off()
	_never_too_many()
	_bound_anew()
	if "--time" in OS.get_cmdline_user_args():
		_time()
	_views.free()
	_fx.free()
	_fv.free()
	print("%s: people in water, %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _stage() -> void:
	_h = SimHarness.new(3)
	_a = _h.actor("A", Vector3(0, 0, 8), 0, {}, Sim.Element.WATER)
	_h.actor("B", Vector3(-8, 0, 8), 1, {}, Sim.Element.EARTH)
	var ar := _h.w.arena
	_mid = Vector3((ar.pool_min.x + ar.pool_max.x) * 0.5, ar.pool_level, (ar.pool_min.y + ar.pool_max.y) * 0.5)
	_views = BodyViews.new()
	root.add_child(_views)
	_views.bind(_h.w)
	_fv = FighterView.new()
	root.add_child(_fv)
	_fx = FxDirector.new()
	_fx.views = _views
	_fx.audio = AudioDirector.new()
	_fx.add_child(_fx.audio)
	root.add_child(_fx)
	_fx.bind(_h.w)
	_fx.fighters = {_a.id: _fv}
	_fx.audio.bind(_h.w, 1)


func _pass(secs: float) -> void:
	for i in roundi(secs / DT):
		_fx._update_wade(DT)


func _wades() -> void:
	_pass(0.1)
	_check(_fx._wade == null, "nobody in the water, nothing is held")
	_a.pos = _mid + Vector3(0, -0.25, 0)
	_a.in_water = true
	_a.vel = Vector3(3, 0, 0)
	_pass(0.3)
	var n := _fx._wade
	_check(n != null and n.visible and n._mm.visible_instance_count == 1, "one patch for one who wades")
	_check(n.get_children().filter(func(c: Node) -> bool: return c is GeometryInstance3D).size() == 1, "one draw")
	_check((n._in[_a.id].way as Vector2).x > 0.9, "it looks where they go")
	var skel := _fv.skel
	_check(skel == null or skel.skeleton_updated.get_connections().size() >= 1, "it hears the pose")
	_a.pos = Vector3(0, 0, 8)
	_a.in_water = false
	_pass(0.7)
	_check(_fx._wade == null, "out of the water: its place in the pool is free again")
	_check(n._skels.is_empty(), "and it listens to nobody")


func _by_weight() -> void:
	_fx._plunge(_mid, 72.0, 5.5)
	var man: float = _fx._wade._holes[-1].power
	_fx._plunge(_mid, 6.0, 5.5)
	var pebble: float = _fx._wade._holes[-1].power
	_fx._plunge(_mid, 72.0, 2.0)
	var slow: float = _fx._wade._holes[-1].power
	_check(man > 0.9 and pebble < man * 0.5 and slow < man * 0.5, "a crown by weight and by speed (%.2f, %.2f, %.2f)" % [man, pebble, slow])
	_pass(WadeFX.CLOSE_S + 0.1)
	_check(_fx._wade == null, "the water closes over it")


func _stones() -> void:
	var b := _h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 40.0, _mid + Vector3(0, 1.5, 0), "conjured")
	b.vel = Vector3(0, -5, 0)
	_pass(0.1)
	_check(_fx._wade == null, "a stone above the pool is not in it")
	b.pos.y = _mid.y
	_pass(0.1)
	_check(_fx._wade != null and _fx._wade._holes.size() == 1, "it goes in once")
	b.vel = Vector3(3, 0, 0)
	b.on_ground = true
	_pass(0.1)
	_check(_fx._wade._holes.size() == 1 and _fx._wade._in.size() == 1, "dragged through, it has a bow and a wake and no second crown")
	b.alive = false
	_pass(WadeFX.CLOSE_S + 0.1)
	_check(_fx._wade == null, "still again")


## A sent wall breaks at the kerb: its rubble goes in a moment later. In the middle of the court nothing does.
func _kerb() -> void:
	var ar := _h.w.arena
	_fx._over_the_kerb(Vector3(_mid.x, 0, ar.pool_max.y + 0.4), Vector3.RIGHT)
	_pass(0.2)
	_check(_fx._wade == null, "rubble takes its time to fall")
	_pass(0.5)
	_check(_fx._wade != null and _fx._wade._holes.size() == 3, "three pieces go over the edge")
	_pass(WadeFX.CLOSE_S + 0.1)
	_fx._over_the_kerb(Vector3(_mid.x, 0, ar.pool_max.y + 4.0), Vector3.RIGHT)
	_check(_fx._late.is_empty(), "none does from a wall that breaks far away")


## Raised out of the pool a wall brings up water and no dust; on dry ground it is the other way round.
func _wall_comes_up() -> void:
	for dry: bool in [false, true]:
		var at := _mid if not dry else Vector3(_mid.x, 0, _h.w.arena.pool_max.y + 5.0)
		var b := _h.w.spawn_body(Sim.Mat.STONE, Sim.Form.WALL, 60.0, at, "raised")
		b.wall_rise = 0.05
		_views.push_state()
		_views.render(1.0)
		_pass(0.06)
		var v := _views.view_of(b.id) as EarthWallView
		_check(v != null and v.wet == not dry, "a wall %s is %s" % ["on the paving" if dry else "in the pool", "dry" if dry else "wet"])
		_check((_fx._wade == null) == dry, "water is heaved up only in the pool")
		b.wall_rise = 1.0
		_pass(0.3)
		if not dry:
			_check(_fx._wade._holes.size() == 4 and float(_fx._sunk[b.id]) > 0.5, "before both faces, and it still runs off (%d, %.2f)" % [_fx._wade._holes.size(), _fx._sunk[b.id]])
		b.alive = false
		_pass(WadeFX.CLOSE_S + 0.1)


## Whoever water strikes stands there dripping for a while, and the stone below goes dark. In every court, with a pool or without.
func _runs_off() -> void:
	_a.pos = Vector3(0, 0, 8)
	_a.vel = Vector3.ZERO
	_a.in_water = false
	_a.grounded = true
	if _fv.skel == null:
		_fv.setup(_a.id, {})
	_fv.global_position = _a.pos
	_pass(3.0)
	var ar := _h.w.arena
	var pool := [ar.pool_min, ar.pool_max]
	ar.pool_max = ar.pool_min
	_fx._batch = []
	_fx._event({"type": "hit", "actor": _a.id, "attacker": 2, "kind": "water", "damage": 9.0, "result": "stagger", "at": _a.chest(), "dir": Vector3(0, 0, -1)})
	_check(float(_fx._drip.get(_a.id, 0.0)) > 1.0, "water has struck somebody: it runs off them")
	var f: VfxFields = _fx._fields()
	var marks := f._cursor[VfxFields.MARK]
	var drops := 0
	for i in roundi((FxDirector.RUN_OFF_S + 0.1) / DT):
		var at := f._cursor[VfxFields.DROP]
		_pass(DT)
		drops += posmod(f._cursor[VfxFields.DROP] - at, f._mm[VfxFields.DROP].instance_count)
	_check(not _fx._drip.has(_a.id), "until it is over")
	_check(f._cursor[VfxFields.MARK] == marks + 2, "and it has wetted the stone (%d marks)" % (f._cursor[VfxFields.MARK] - marks))
	_check(drops > 40, "in strings and drops (%d)" % drops)
	ar.pool_min = pool[0]
	ar.pool_max = pool[1]


func _never_too_many() -> void:
	for i in 12:
		_fx._plunge(_mid, 60.0, 5.0)
	var n := _fx._wade
	for i in 12:
		n.push_through("b%d" % i, _mid, 0.3, Vector3(2, 0, 0))
	n.step(DT)
	_check(n._mm.visible_instance_count <= WadeFX.MOST and n._holes.size() <= 4, "never more than there is room for")
	_pass(WadeFX.CLOSE_S + 0.1)


func _bound_anew() -> void:
	_fx._plunge(_mid, 60.0, 5.0)
	_views.bind(_h.w)
	_fx.bind(_h.w)
	_check(_fx._wade == null and _views.pool.playing("wade").is_empty(), "a new round begins with still water")


func _time() -> void:
	_a.pos = _mid + Vector3(0, -0.25, 0)
	_a.in_water = true
	var took := 0
	for i in 1200:
		if i % 100 == 0:
			_fx._plunge(_mid, 60.0, 5.0)
		var t := Time.get_ticks_usec()
		_fx._update_wade(DT)
		took += Time.get_ticks_usec() - t
	print("in the water: %.0f us a frame" % (took / 1200.0))
