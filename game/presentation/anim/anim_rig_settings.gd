class_name AnimRigSettings
extends RefCounted
## Global switches for the procedural animation layers (FighterAnimRig). Toggled by the
## animation lab (tests/anim/anim_lab.tscn) and, in the game, by F5-F10 when started with
## `-- --animdebug` (AnimDebugHotkeys). Defaults are the shipping configuration.

static var loco_blend := true      # synced gait blend space (else the AnimationPlayer's single clip)
static var foot_ik := true         # foot planting, ground heights, pelvis drop
static var look_at := true         # head/chest look toward the lock target or an incoming threat
static var hit_springs := true     # additive spring-damper hit and block reactions
static var lean := true            # acceleration lean, turn banking, landing compression
static var presence := true        # breathing, weight shifts, readiness, exhaustion
static var secondary := true       # sash tails and hair, when the rig has those bones
static var falls := true            # a thrown body falls by its own weight (BodyFall), else the clip alone
static var debug_draw := false     # foot / look target markers
static var force_lod := -1         # >= 0 forces a detail level on every fighter
static var profile := false        # accumulate prof_usec / prof_calls (tests/anim)
static var prof_usec := 0
static var prof_calls := 0


static func set_all(on: bool) -> void:
	loco_blend = on
	foot_ik = on
	look_at = on
	hit_springs = on
	lean = on
	presence = on
	secondary = on


static func summary() -> String:
	return "blend %s  ik %s  look %s  hits %s  lean %s  presence %s  2nd %s  lod %s" % [
		_on(loco_blend), _on(foot_ik), _on(look_at), _on(hit_springs), _on(lean), _on(presence), _on(secondary),
		"auto" if force_lod < 0 else str(force_lod)]


static func _on(b: bool) -> String:
	return "on" if b else "off"
