extends Node3D
## Animation lab: drives real sim fighters through short scripted takes and films them close up, so
## the runtime layers can be judged frame by frame. Not part of the game.
##   game/tests/anim/film.sh <take> <outdir> [fps] [every] [-- --view=side|front|34|back|game --markers --plain --tails ...]
## --stage: only the fighters on a bare floor in the court's light (many times faster to render), --theme=storm the other court's.
## --outfit=<id>, --rival-outfit=<id>: who is filmed (player, mason, tide, ember, vane, warden, dummy).
## Interactive: tools/scripts/godot.sh res://tests/anim/anim_lab.tscn -- --take=run --animdebug

var world: CombatWorld                 # read by FighterView, like Game's
var quality := 2
var h := SimHarness.new(3)
var p: ActorState
var o: ActorState
var views := {}
var cam := Camera3D.new()
var take := "run"
var view := "side"
var dist := 4.6
var t := 0.0
var length := 4.0
var _cues: Array = []                  # [time, Callable]
var _cue := 0
var _focus := Vector3.ZERO
var _who := 0
var worn := ["player", "mason"]
var case := "stone"                    # which blow the take "fall" shows
var _flying: Array = []                # [body, what is drawn for it]: what the lab throws
var _seen_log := 0
var embedded := false                  # pose_strip steps the take by hand: no court, no camera, no arguments


func _ready() -> void:
	var plain := false
	var tails := false
	var stage := false
	var clip_falls := false
	var theme := "dusk"
	if embedded:
		_begin(false)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--take="):
			take = a.substr(7)
		elif a.begins_with("--view="):
			view = a.substr(7)
		elif a.begins_with("--dist="):
			dist = float(a.substr(7))
		elif a == "--markers":
			AnimRigSettings.debug_draw = true
		elif a == "--plain":
			plain = true
		elif a == "--tails":
			tails = true
		elif a == "--rival":
			_who = 1
		elif a.begins_with("--case="):
			case = a.substr(7)
		elif a == "--clip-falls":
			clip_falls = true
		elif a == "--stage":
			stage = true
		elif a.begins_with("--theme="):
			theme = a.substr(8)
		elif a.begins_with("--outfit="):
			worn[0] = a.substr(9)
		elif a.begins_with("--rival-outfit="):
			worn[1] = a.substr(15)
	AnimRigSettings.set_all(not plain)
	AnimRigSettings.falls = not clip_falls and not plain
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world = h.w
	var av := ArenaView.new()
	av.theme = theme
	add_child(av)
	av.build(world.arena, 1 if stage else 2)
	if stage:
		AnimLabTools.bare_stage(av, self)
	add_child(cam)
	cam.fov = 34.0
	_begin(tails)


func _begin(tails: bool) -> void:
	world = h.w
	p = h.actor("P", Vector3(0, 0, 4), 0, {"magma": true, "lightning": true}, Sim.Element.EARTH)
	o = h.actor("O", Vector3(0, 0, -4), 1, {}, Sim.Element.FIRE)
	call("_take_" + take)
	for a in world.actors:
		var fv := FighterView.new()
		add_child(fv)
		var id: String = worn[0 if a == p else 1]
		fv.setup(a.id, AnimLabTools.palette(id))
		fv.set_outfit(AnimLabTools.outfit(id))
		if tails:
			AnimTestRig.add_chains(fv.skel, true)
			fv.rig.bind_secondary(fv.skel)
		fv.snap(a)
		views[a.id] = fv
	h.step(1)
	for a in world.actors:
		views[a.id].snap(a)
	_focus = _target().pos
	if embedded:
		set_process(false)
		set_physics_process(false)
		return
	print("[lab] take %s, %.1f s" % [take, length])


func _target() -> ActorState:
	return o if _who == 1 else p


func cue(at: float, f: Callable) -> void:
	_cues.append([at, f])


func move(at: float, v: Vector3, who: ActorState = p) -> void:
	cue(at, func() -> void: h.it(who).move = v)


func tap(at: float, what: String, hold: float = 0.03, who: ActorState = p) -> void:
	cue(at, func() -> void: h.press(who, what))
	cue(at + hold, func() -> void: h.release(who, what))


func strike(at: float, victim: ActorState, dmg: float, bal: float, from: Vector3, knock: float) -> void:
	cue(at, func() -> void:
		world.hit_actor(victim, {"attack_id": world.new_attack_id(), "damage": dmg, "balance": bal, "attacker": -1,
			"from": victim.pos + from, "knock": -from.normalized() * knock, "kind": "lab"}))


func _physics_process(_dt: float) -> void:
	_cues.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0]) if _cue == 0 else null
	while _cue < _cues.size() and t >= float(_cues[_cue][0]):
		(_cues[_cue][1] as Callable).call()
		_cue += 1
	h.step(1)
	t += Sim.DT
	for i in range(_seen_log, h.log.size()):
		if h.log[i].type == "hit":
			views[int(h.log[i].actor)].struck(h.log[i])
	_seen_log = h.log.size()
	for a in world.actors:
		views[a.id].push_state(a)
	for f: Array in _flying:
		f[1].global_position = (f[0] as MatBody).pos + Vector3(0, f[0].wall_half.y if f[0].form == Sim.Form.WALL else 0.0, 0)
		f[1].visible = f[0].alive


## One tick by hand (embedded): sim, view, clip, and the rig's pose left on the skeleton to be read.
func advance() -> void:
	_physics_process(Sim.DT)
	for a in world.actors:
		var fv: FighterView = views[a.id]
		fv.ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		fv.skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
		fv.render(a, 1.0, Sim.DT)
		fv.ap.advance(Sim.DT)
		if fv.rig.active:
			fv.rig._process_modification_with_delta(Sim.DT)


func _process(dt: float) -> void:
	var al := Engine.get_physics_interpolation_fraction()
	for a in world.actors:
		views[a.id].render(a, al, dt)
	var fv: FighterView = views[_target().id]
	_focus = _focus.lerp(fv.global_position, 1.0 - exp(-10.0 * dt)) if _focus.distance_to(fv.global_position) < 2.0 else fv.global_position
	var c := _focus + Vector3(0, 0.86, 0)
	var dir: Vector3 = {"side": Vector3(1, 0.12, 0), "front": Vector3(0.12, 0.12, -1), "34": Vector3(0.8, 0.22, -0.8),
		"back": Vector3(0.5, 0.2, 1.0), "lens": Vector3(0.16, 0.24, -1.0), "lens_side": Vector3(-1.0, 0.24, 0.16), "left": Vector3(-1, 0.12, 0), "top": Vector3(0.7, 0.9, 0.5), "low": Vector3(0.9, -0.12, -0.5)}[view]
	cam.global_position = c + dir.normalized() * dist
	cam.look_at(c)
	if t >= length:
		get_tree().quit()


# ------------------------------------------------------------------ takes (the player starts at z=+4 facing -Z)

func _take_run() -> void:
	length = 4.2
	o.pos = Vector3(0, 0, -14)
	p.pos = Vector3(0, 0, 8)
	move(0.4, Vector3(0, 0, -1))
	move(2.0, Vector3.ZERO)
	move(2.8, Vector3(0, 0, -0.5))
	move(3.8, Vector3.ZERO)


func _take_strafe() -> void:
	length = 4.6
	move(0.3, Vector3(0.55, 0, 0))
	move(1.7, Vector3(-0.55, 0, 0))
	move(3.0, Vector3(0, 0, 0.55))
	move(4.0, Vector3.ZERO)


func _take_turns() -> void:
	length = 4.0
	o.pos = Vector3(0, 0, -14)
	for i in 34:
		var a := i * 0.24
		move(0.2 + i * 0.1, Vector3(sin(a), 0, -cos(a)))
	move(3.7, Vector3.ZERO)


func _take_pivot() -> void:
	length = 3.6
	o.pos = Vector3(4, 0, 4)
	for i in 30:
		cue(0.4 + i * 0.08, func() -> void:
			var a := i * 0.2
			o.pos = Vector3(cos(a) * 4.0, 0, 4 - sin(a) * 4.0))


func _take_idle() -> void:
	length = 4.0


func _take_stances() -> void:
	length = 5.0
	for i in 4:
		cue(0.6 + i * 1.0, func() -> void: h.element(p, [1, 2, 3, 0][i]))


func _take_attacks() -> void:
	length = 5.2
	tap(0.4, "attack")
	cue(1.4, func() -> void: h.element(p, 1))
	tap(1.6, "attack")
	cue(2.6, func() -> void: h.element(p, 2))
	tap(2.8, "attack")
	tap(3.1, "attack")
	cue(3.8, func() -> void: h.element(p, 3))
	tap(4.0, "attack")


func _take_run_attack() -> void:
	length = 2.6
	p.pos = Vector3(0, 0, 9)
	o.pos = Vector3(0, 0, -10)
	move(0.2, Vector3(0, 0, -1))
	tap(1.0, "attack")


func _take_guard_walk() -> void:
	length = 3.4
	cue(0.3, func() -> void: h.press(p, "guard"))
	move(0.8, Vector3(0.9, 0, 0))
	move(1.8, Vector3(0, 0, -0.9))
	strike(2.4, p, 10, 24, Vector3(0, 0, -1), 5.0)
	cue(3.0, func() -> void: h.release(p, "guard"))


func _take_hits() -> void:
	length = 5.0
	strike(0.5, p, 8, 10, Vector3(0, 0, -1), 2.0)
	strike(1.4, p, 8, 10, Vector3(1, 0, -0.3), 2.0)
	strike(2.3, p, 14, 28, Vector3(-1, 0, -0.6), 5.0)
	strike(3.6, p, 10, 28, Vector3(0, 0, 1), 5.0)


## Same blow from the front, the left and the right (watch with --view=front), then three quick ones.
func _take_hit_sides() -> void:
	length = 3.6
	strike(0.4, p, 8, 10, Vector3(0, 0, -1), 0.0)
	strike(1.1, p, 8, 10, Vector3(1, 0, 0), 0.0)
	strike(1.8, p, 8, 10, Vector3(-1, 0, 0), 0.0)
	for i in 3:
		strike(2.5 + i * 0.2, p, 5, 6, Vector3(0, 0, -1), 0.0)


## A light and a heavy blow on the guard.
func _take_block() -> void:
	length = 2.2
	cue(0.2, func() -> void: h.press(p, "guard"))
	strike(0.8, p, 4, 6, Vector3(0, 0, -1), 0.0)
	strike(1.5, p, 12, 28, Vector3(0, 0, -1), 0.0)


## A long charged air gust: wound up and held, then released.
func _take_gust() -> void:
	length = 3.2
	p.element = Sim.Element.AIR
	cue(0.3, func() -> void: h.press(p, "attack"))
	cue(2.3, func() -> void: h.release(p, "attack"))


func _take_knockdown() -> void:
	length = 3.6
	strike(0.4, p, 20, 120, Vector3(-0.7, 0, -1), 7.0)


## A blow that throws, thrown by the simulation as in a fight (--case=): what the blind pairs of the falls are filmed from (--clip-falls: the clips alone).
func _take_fall() -> void:
	length = 2.5
	o.pos = Vector3(0, 0, -3.5)
	var from := Vector3(0, 0, -1)
	match case:
		"stone":
			_throw(20.0, from, 17.0, 1.2, 1.4)
		"stone_hip":
			_throw(45.0, Vector3(-1, 0, 0), 14.0, 0.75, 1.45)
		"lash":
			cue(0.4, _hit.bind(from, "water", 2.5, 0.0, 8.0))
		"blaze":
			cue(0.4, _hit.bind(from, "fire", 3.0, 0.0, 14.0))
		"bolt":
			cue(0.4, _hit.bind(from, "lightning", 2.0, 0.0, 14.0))
		"cyclone":
			cue(0.4, _hit.bind(from, "air", 11.0, 1.5, 7.0))
		"ko":                                                     # the last blow
			length = 4.0
			p.health = 1.0
			cue(0.4, _hit.bind(from, "fire", 4.0, 0.0, 14.0))
		"at_wall":                                                # a wall behind him
			p.pos = Vector3(0, 0, 15.2)
			p.pos.x = 6.0
			cue(0.4, _hit.bind(from, "fire", 5.0, 0.0, 14.0))
		"off_terrace":
			p.pos = Vector3(0, 0.6, 10.45)
			p.facing = PI
			cue(0.4, _hit.bind(-from, "fire", 5.0, 0.0, 14.0))
		"into_pool":
			p.pos = Vector3(6.5, 0, 0)
			p.facing = PI * 0.5
			cue(0.4, _hit.bind(Vector3(-1, 0, 0), "fire", 6.0, 0.0, 14.0))
		"again":                                                  # struck once more while he lies there
			cue(0.4, _hit.bind(from, "fire", 3.0, 0.0, 14.0))
			cue(1.1, _hit.bind(from, "stone", 1.5, 0.0, 5.0))
		"wall":
			var b := world.spawn_body(Sim.Mat.STONE, Sim.Form.WALL, 200.0, p.pos + from * 0.75, "lab")
			b.wall_half = Vector3(0.9, 0.75, 0.16)
			b.wall_rise = 1.0
			b.attack_id = world.new_attack_id()
			var mi := MeshInstance3D.new()
			mi.mesh = BoxMesh.new()
			(mi.mesh as BoxMesh).size = b.wall_half * 2.0
			_show(b, mi)
			cue(0.4, func() -> void:
				world.hit_actor(p, {"attacker": o.id, "attack_id": b.attack_id, "damage": 12.0, "balance": 150.0, "knock": -from * 6.0 + Vector3(0, 1.2, 0),
					"kind": "stone", "from": b.pos + from, "body": b.id}))


func _throw(mass: float, from: Vector3, speed: float, up: float, rise: float) -> void:
	cue(0.15, func() -> void:
		var b := world.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, mass, p.pos + from * 4.0 + Vector3(0, up, 0), "lab")
		b.vel = -from * speed + Vector3(0, rise, 0)
		b.attack_id = world.new_attack_id()
		b.attack_owner = o.id
		b.damage = 12.0
		b.balance_damage = 150.0
		var mi := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.62 * pow(mass / 2600.0, 1.0 / 3.0)
		ball.height = ball.radius * 2.0
		mi.mesh = ball
		_show(b, mi))


func _show(b: MatBody, mi: MeshInstance3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.38, 0.34)
	mi.material_override = mat
	add_child(mi)
	_flying.append([b, mi])


func _hit(from: Vector3, kind: String, knock: float, lift: float, dmg: float) -> void:
	world.hit_actor(p, {"attacker": o.id, "attack_id": world.new_attack_id(), "damage": dmg, "balance": 150.0, "knock": -from * knock + Vector3(0, lift, 0),
		"kind": kind, "from": p.pos + from + Vector3(0, 1.2, 0)})


## Thrown down from behind (knock_side: from the right).
func _take_knock_back() -> void:
	length = 2.4
	strike(0.3, p, 10, 120, Vector3(0, 0, 1), 7.0)


func _take_knock_side() -> void:
	length = 2.4
	strike(0.3, p, 10, 120, Vector3(1, 0, 0), 7.0)


## Struck again while lying on the floor.
func _take_knock_twice() -> void:
	length = 2.4
	strike(0.3, p, 10, 120, Vector3(1, 0, 0), 7.0)
	strike(1.0, p, 5, 8, Vector3(1, 0, 0), 1.0)


## A quick fire tap, a slower one (released after the authored contact), then three in a row.
func _take_jab() -> void:
	length = 2.9
	p.element = Sim.Element.FIRE
	tap(0.4, "attack", 0.03)
	tap(1.0, "attack", 0.13)
	for i in 3:
		tap(1.6 + i * 0.42, "attack", 0.05)


func _take_mash() -> void:
	length = 3.4
	p.element = Sim.Element.FIRE
	for i in 14:
		tap(0.4 + i * 0.2, "attack", 0.07)


func _take_edges() -> void:
	# Terrace edge (0.6 m), step block (0.35 m), pool rim, metal plate.
	length = 4.0
	p.pos = Vector3(0, 0.6, 10.12)
	o.pos = Vector3(0, 0, 2)
	cue(1.0, func() -> void: _put(Vector3(9.1, 0.35, 10.5), Vector3(4, 0, 10.5)))
	cue(2.0, func() -> void: _put(Vector3(8.8, 0.0, 10.5), Vector3(14, 0, 10.5)))
	cue(3.0, func() -> void: _put(Vector3(7.1, -0.3, 0), Vector3(2, 0, 0)))


func _put(a: Vector3, b: Vector3) -> void:
	p.pos = a
	p.vel = Vector3.ZERO
	p.ground_y = a.y
	o.pos = b
	p.facing = atan2(b.x - a.x, b.z - a.z)
	views[p.id].snap(p)


func _take_steps() -> void:
	length = 3.2
	p.pos = Vector3(6.6, 0, 10.5)
	o.pos = Vector3(15, 0, 10.5)
	o.is_dummy = true
	move(0.2, Vector3(0.6, 0, 0))
	move(2.6, Vector3.ZERO)


func _take_jump() -> void:
	length = 3.0
	p.element = Sim.Element.AIR
	cue(0.4, func() -> void: h.press(p, "tech"))
	cue(1.4, func() -> void: h.release(p, "tech"))


func _take_evade() -> void:
	length = 3.0
	cue(0.4, func() -> void:
		h.it(p).move = Vector3(1, 0, 0)
		h.press(p, "evade"))
	move(0.5, Vector3.ZERO)
	cue(1.6, func() -> void:
		h.it(p).move = Vector3(0, 0, 1)
		h.press(p, "evade"))
	move(1.7, Vector3.ZERO)


func _take_tired() -> void:
	length = 4.0
	cue(0.0, func() -> void: p.health = 20.0)
	for i in 240:
		cue(i / 60.0, func() -> void:
			p.focus = 3.0
			p.balance = 15.0)


## The presentation poses: --take=win / lose; --take=entrance plays the flourish of the rival worn (--outfit=).
func _take_win() -> void:
	length = 4.4
	cue(0.3, func() -> void: views[p.id].play_victory())


func _take_lose() -> void:
	length = 3.0
	cue(0.3, func() -> void: views[p.id].play_defeat())


func _take_entrance() -> void:
	length = 2.4
	p.element = {"tide": 1, "ember": 2, "vane": 3, "warden": 1}.get(worn[0], 0)
	cue(0.3, func() -> void: views[p.id].play_entrance(worn[0]))
