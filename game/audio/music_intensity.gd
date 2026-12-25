class_name MusicIntensity
extends RefCounted
## How tense the fight is, 0..1, read from the simulation (never written back). Proximity, recent exchanges,
## live hazards and low health push it up quickly; it comes back down slowly so the score breathes instead
## of flickering. Pure logic: no scene tree, no audio.

const RISE_PER_S := 1.6
const FALL_PER_S := 0.14
const HEAT_HALF_LIFE := 3.0
# What a duel adds up to. Exchanges alone stop at CALM_CEILING, just under the tension layer; only a climax
# (low health, a rival near defeat, a rival winding a charge) goes past it.
const RIVAL_ADD := 0.12
const PROXIMITY_ADD := 0.2
const HAZARD_ADD := 0.12
const HEAT_WEIGHT := 0.45
const CALM_CEILING := 0.70
const CHARGE_ADD := 0.2
const RIVAL_LOW_ADD := 0.25
const RIVAL_LOW_HEALTH := 40.0     # the rival's part of the climax ramps in below this
const DANGER_ADD := 0.35

## Excitement added by one sim event (decays with HEAT_HALF_LIFE). Each adds its share of what is left to
## fill, so a flurry approaches 1 without sitting there.
const IMPULSE := {
	"hit": 0.26, "block": 0.14, "deflect": 0.2, "perfect_deflect": 0.3, "guard_break": 0.45,
	"lightning": 0.34, "lightning_redirect": 0.3, "flare": 0.1, "lash": 0.09, "gust": 0.07, "launch": 0.14,
	"wall": 0.1, "shatter": 0.12, "impact": 0.05, "rip": 0.06, "wave_blocked": 0.12, "vent": 0.1,
}

var value := 0.0
var target := 0.0
var heat := 0.0
var danger := 0.0            # 0..1 from the player's low health
var knocked_out := false     # a fighter is down: let the music fall away
var floor_value := 0.0        # a deciding round, a storm: never calmer than this


func reset() -> void:
	target = 0.0
	heat = 0.0
	danger = 0.0
	knocked_out = false


func on_event(e: Dictionary) -> void:
	var type: String = e.get("type", "")
	var add: float = IMPULSE.get(type, 0.0)
	if add == 0.0:
		if type == "transform" and e.get("to", "") == "wave":
			add = 0.22
		elif type == "stagger" and e.get("kind", "") == "guard_break":     # how the simulation reports it
			add = IMPULSE["guard_break"]
		else:
			return
	if type == "hit" and (e.get("result", "") == "knockdown" or float(e.get("damage", 0.0)) >= 15.0):
		add = 0.42
	if type == "impact" and float(e.get("speed", 0.0)) < 3.0:
		return
	heat += add * (1.0 - heat)


## Reads the current fight and sets `target`.
func evaluate(world: CombatWorld, player_id: int) -> float:
	var me := world.get_actor(player_id)
	if me == null:
		target = 0.0
		danger = 0.0
		return target
	var nearest := 1000.0
	var rival_present := false
	var rival_low := 0.0
	var charging := false
	for a in world.actors:
		if a.id == player_id or a.team == me.team or a.health <= 0.0:
			continue
		var d := a.pos.distance_to(me.pos)
		if a.is_dummy:
			d += 5.0       # practice targets only matter up close
		else:
			rival_present = true
			rival_low = maxf(rival_low, clampf((RIVAL_LOW_HEALTH - a.health) / 20.0, 0.0, 1.0))
			var act := a.action
			if act != null and act.phase == ActionInst.P.CHARGE:
				charging = true
		nearest = minf(nearest, d)
	var hazard := 0.0
	for b in world.bodies:
		if not b.alive or b.form == Sim.Form.POOL:
			continue
		if b.attack_id != 0 and b.attack_owner != player_id and b.controller < 0:
			if b.form == Sim.Form.WAVE or b.vel.length_squared() > 9.0:
				hazard = HAZARD_ADD
		if b.mat == Sim.Mat.STONE and b.liquid > 0.3 and b.pos.distance_squared_to(me.pos) < 30.0:
			hazard = maxf(hazard, HAZARD_ADD * 0.6)
	var t := clampf((11.0 - nearest) / 8.0, 0.0, 1.0) * PROXIMITY_ADD + hazard + heat * HEAT_WEIGHT
	if rival_present:
		t += RIVAL_ADD
	t = minf(t, CALM_CEILING)
	danger = clampf((40.0 - me.health) / 30.0, 0.0, 1.0) if me.health > 0.0 else 0.0
	t += danger * DANGER_ADD + rival_low * RIVAL_LOW_ADD
	if charging:
		t += CHARGE_ADD
	if knocked_out:
		t = 0.05
	elif rival_present:
		t = maxf(t, floor_value)
	target = clampf(t, 0.0, 1.0)
	return target


func advance(dt: float) -> float:
	heat *= pow(0.5, dt / HEAT_HALF_LIFE)
	if target > value:
		value = minf(target, value + RISE_PER_S * dt)
	else:
		value = maxf(target, value - FALL_PER_S * dt)
	return value


## Linear gains for the four stems (bed, pulse, drums, tension) at an intensity.
static func layer_gains(x: float, danger_level: float, out: PackedFloat32Array) -> void:
	out[0] = lerpf(1.0, 0.72, smoothstep(0.5, 0.9, x))
	out[1] = smoothstep(0.18, 0.38, x)
	out[2] = smoothstep(0.47, 0.67, x)
	out[3] = maxf(smoothstep(0.70, 0.86, x), 0.85 * smoothstep(0.35, 1.0, danger_level))
