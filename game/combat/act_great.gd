class_name ActGreat
extends RefCounted
## GREAT, in the open land: gather while it is held, let loose when it is let go. inst.data: power 0 to 1, at (where it will go), aim, steer (Air,
## while the button is still down after the storm has begun: that way it walks).

static func on_start(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	inst.data["power"] = 0.0
	inst.data["face"] = w.aim_dir(a, it)
	inst.data["at"] = Great.aim(w, a, inst.data.face, 0.0, it.aim_active)
	w.emit("great", {"id": 0, "phase": "gather", "actor": a.id, "element": inst.element, "at": inst.data.at})


static func after_startup(_w: CombatWorld, _a: ActorState, _inst: ActionInst, _it: ActorIntent) -> int:
	return ActionInst.P.CHARGE


static func on_phase(w: CombatWorld, a: ActorState, inst: ActionInst, p: int) -> void:
	if p == ActionInst.P.RECOVERY:
		a.great_tick = w.tick


static func on_tick(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	var d := inst.def
	# Called off (Esc, a pad's cancel, the app put away): what was gathered is lost, never let loose by itself.
	if it.tech_cancel and (inst.phase == ActionInst.P.STARTUP or inst.phase == ActionInst.P.CHARGE):
		w.interrupt_action(a, "cancel")
		return
	match inst.phase:
		ActionInst.P.STARTUP, ActionInst.P.CHARGE:
			inst.data["face"] = w.aim_dir(a, it)
			var was: float = inst.data.power
			inst.data["power"] = clampf((inst.total - float(d.least)) / (float(d.full) - float(d.least)), 0.0, 1.0)
			inst.data["at"] = Great.aim(w, a, inst.data.face, inst.data.power, it.aim_active)
			if was < 1.0 and float(inst.data.power) >= 1.0:
				w.emit("great", {"id": 0, "phase": "full", "actor": a.id, "element": inst.element, "at": inst.data.at})
			if not it.great_held and inst.phase == ActionInst.P.CHARGE and inst.total >= float(d.least):
				inst.data["active"] = float(d.active)
				w.set_phase(a, inst, ActionInst.P.ACTIVE)
		ActionInst.P.ACTIVE:
			if not inst.data.has("great") and inst.t >= float(d.contact):
				inst.data["great"] = Great.launch(w, a, inst.element, inst.data.power, inst.data.at)


static func on_interrupt(w: CombatWorld, a: ActorState, inst: ActionInst, _reason: String) -> void:
	a.great_tick = w.tick
	if not inst.data.has("great"):
		w.emit("great", {"id": 0, "phase": "lost", "actor": a.id, "element": inst.element, "at": inst.data.at, "power": inst.data.power})
