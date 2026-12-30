class_name FighterBuild
extends RefCounted
## Whose body it is: the one rig and the one set of clips worn by six people of different build.
##
## Limbs get longer by moving a bone's rest offset, thicker through the skin: every outfit mesh gets its own Skin whose bind
## poses are scaled in the space of the bone. The skeleton itself carries no scale, so nothing shears, the clothes and the shadow
## follow with their own weights, and it costs nothing per frame. The legs are scaled evenly (thigh, shin, foot), which keeps the
## angles of every clip valid; FighterAnimRig scales the height of the hips and the stride with them.
## The simulation's capsule (0.35 x 1.75 m) is the same for all: the builds stay within a hand's breadth of it.

## leg, torso, arm: lengths. shoulders, hips: how far out the joints sit. chest, waist, seat: width and depth of the trunk.
## arm_w, leg_w: girth. neck, neck_w, head, hand: sizes. All 1 for the player and for anyone not named here.
## Tide, Ember and Vane are modelled on a woman's body already (tools/blender/sculpt_woman.py: shoulders, ribs, waist, pelvis, bust, neck, arms);
## what is theirs here comes on top of it.
const BUILDS := {
	"mason": {"leg": 1.02, "torso": 1.07, "arm": 1.05, "shoulders": 1.18, "chest": Vector2(1.16, 1.13), "waist": Vector2(1.18, 1.17), "hips": 1.17,
		"seat": Vector2(1.17, 1.10), "arm_w": 1.20, "leg_w": 1.13, "neck": 0.94, "neck_w": 1.16, "head": 1.03, "hand": 1.12},
	"tide": {"leg": 1.00, "torso": 0.98, "arm": 0.98, "shoulders": 0.82, "chest": Vector2(0.91, 0.96), "waist": Vector2(0.94, 0.95), "hips": 1.00,
		"seat": Vector2(0.99, 0.96), "arm_w": 0.95, "leg_w": 0.94, "neck": 0.94, "neck_w": 0.95, "head": 0.97, "hand": 0.92},
	"ember": {"leg": 0.90, "torso": 0.95, "arm": 0.94, "shoulders": 0.96, "chest": Vector2(0.98, 1.00), "waist": Vector2(0.92, 0.94), "hips": 0.94,
		"seat": Vector2(0.95, 0.98), "arm_w": 0.97, "leg_w": 0.98, "neck": 0.92, "neck_w": 0.98, "head": 1.00, "hand": 0.98},
	"vane": {"leg": 1.08, "torso": 1.02, "arm": 1.05, "shoulders": 0.92, "chest": Vector2(0.94, 0.93), "waist": Vector2(0.92, 0.92), "hips": 0.88,
		"seat": Vector2(0.85, 0.89), "arm_w": 0.92, "leg_w": 0.88, "neck": 1.08, "neck_w": 0.96, "head": 0.97, "hand": 0.94},
	"warden": {"leg": 1.07, "torso": 1.06, "arm": 1.05, "shoulders": 1.04, "chest": Vector2(1.03, 1.02), "waist": Vector2(1.00, 1.00), "hips": 1.02,
		"seat": Vector2(1.02, 1.00), "arm_w": 1.02, "leg_w": 1.00, "neck": 1.04, "neck_w": 1.02, "head": 1.02, "hand": 1.03}}

static var _made := {}                    # "outfit|skin id" -> Skin


static func of(outfit: String) -> Dictionary:
	return BUILDS.get(outfit, {})


## How much longer everything between the hip and the floor is.
static func leg_scale(build: Dictionary) -> float:
	return build.get("leg", 1.0)


## Rest offset of a bone from its parent in this build.
static func offset(build: Dictionary, bone: String, rest: Vector3) -> Vector3:
	if build.is_empty():
		return rest
	var part := bone.get_slice(".", 0)
	match part:
		"spine", "chest":
			return rest * float(build.torso)
		"neck":
			return Vector3(rest.x, rest.y * build.torso, rest.z)
		"head":
			return rest * float(build.neck)
		"shoulder":
			return Vector3(rest.x * build.chest.x, rest.y * build.torso, rest.z * build.chest.y)
		"upper_arm":
			return rest * float(build.shoulders)
		"forearm", "hand":
			return rest * float(build.arm)
		"thigh":
			return Vector3(rest.x * build.hips, rest.y, rest.z)
		"shin", "foot", "toe":
			return rest * float(build.leg)
		"sash_tail":
			return Vector3(rest.x * build.seat.x, rest.y, rest.z * build.seat.y) if bone.ends_with("001") else rest
		"hair":
			return rest * float(build.head)
	return rest * float(build.hand) if part.begins_with("thumb") or part.begins_with("finger") else rest


## Size of what hangs on a bone, along its own axes (y runs along the bone; on the trunk x is its width and z its depth).
static func girth(build: Dictionary, bone: String) -> Vector3:
	if build.is_empty():
		return Vector3.ONE
	var part := bone.get_slice(".", 0)
	match part:
		"hips":
			return Vector3(build.seat.x, build.torso, build.seat.y)
		"spine":
			return Vector3(build.waist.x, build.torso, build.waist.y)
		"chest":
			return Vector3(build.chest.x, build.torso, build.chest.y)
		"neck":
			return Vector3(build.neck_w, build.neck, build.neck_w)
		"head", "hair":
			return Vector3.ONE * float(build.head)
		"shoulder":
			var w: float = lerpf(build.chest.y, build.arm_w, 0.5)
			return Vector3(w, build.shoulders, w)
		"upper_arm", "forearm":
			return Vector3(build.arm_w, build.arm, build.arm_w)
		"thigh":
			return Vector3(build.leg_w, build.leg, build.leg_w)
		"shin":
			var s: float = lerpf(build.leg_w, build.leg, 0.4)
			return Vector3(s, build.leg, s)
		"foot", "toe":
			return Vector3.ONE * float(build.leg)
		"sash_tail":
			return Vector3.ONE
	return Vector3.ONE * float(build.hand)


## The skin of one outfit (shared by everybody who wears it).
static func skin_for(outfit: String, base: Skin, sk: Skeleton3D) -> Skin:
	var build := of(outfit)
	if build.is_empty() or base == null:
		return base
	var key := "%s|%d" % [outfit, base.get_instance_id()]
	if not _made.has(key):
		var s := base.duplicate() as Skin
		for i in s.get_bind_count():
			var bone := String(s.get_bind_name(i))
			if bone == "":
				bone = sk.get_bone_name(s.get_bind_bone(i))
			s.set_bind_pose(i, Transform3D(Basis.from_scale(girth(build, bone)), Vector3.ZERO) * s.get_bind_pose(i))
		_made[key] = s
	return _made[key]
