class_name LegIK
extends RefCounted
## Analytic two-bone IK (hip > knee > ankle) on plain vectors and quaternions, no skeleton calls.
## Keeps the animated knee plane: the knee only folds or unfolds in the plane the clip authored, never backward,
## then the whole leg swings minimally about the hip. A target equal to the animated ankle therefore
## reproduces the clip exactly and fading the target never pops. Extension is softened near full
## reach so a leg that has to stretch eases into straight instead of snapping.

const SOFT := 0.014           # m, softening zone before full extension
const KNEE := Vector3.LEFT
const ELBOW_L := Vector3(0.921, 0.0, -0.389)
const ELBOW_R := Vector3(0.921, 0.0, 0.389)
const CLEAR := 0.2            # sine of the bend from which a knee's plane is taken from the pose alone

var thigh_q := Quaternion.IDENTITY   # result: global (skeleton-space) thigh rotation
var shin_q := Quaternion.IDENTITY    # result: global shin rotation
var knee := Vector3.ZERO             # result: knee position
var ankle := Vector3.ZERO            # result: reached ankle position
var error := 0.0                     # result: distance left to the target


## a/b/c: current hip, knee and ankle positions; tq/sq: current global thigh and shin rotations.
## axis: the joint's own hinge, seen from the bone above it (an elbow: ELBOW_L, ELBOW_R).
func solve(a: Vector3, b: Vector3, c: Vector3, tq: Quaternion, sq: Quaternion, target: Vector3, axis: Vector3 = KNEE) -> void:
	var ab := b - a
	var bc := c - b
	var l1 := ab.length()
	var l2 := bc.length()
	var to := target - a
	var d := to.length()
	if l1 < 1e-4 or l2 < 1e-4 or d < 1e-4:
		thigh_q = tq
		shin_q = sq
		knee = b
		ankle = c
		error = (target - c).length()
		return
	var reach := l1 + l2
	var lat := d
	if d > reach - SOFT:
		lat = reach - SOFT * exp(-(d - reach + SOFT) / SOFT)
	lat = clampf(lat, absf(l1 - l2) + 1e-3, reach - 1e-4)
	var u1 := -ab / l1
	var u2 := bc / l2
	var theta1 := acos(clampf((l1 * l1 + l2 * l2 - lat * lat) / (2.0 * l1 * l2), -1.0, 1.0))
	# The plane the knee is bent in (its length: how much). A leg that is all but straight has none, or in a blend of two poses one the wrong
	# way round: there it is the knee's own hinge.
	var n := u2.cross(u1)
	var hinge := tq * axis
	var fwd := n.dot(hinge)
	n += hinge * (maxf(CLEAR - 0.5 * (fwd + n.length()), 0.0) - minf(fwd, 0.0))
	n = (n - u1 * n.dot(u1)).normalized()
	# Positive rotation about n turns bc toward ba (closes the knee).
	var shin := Quaternion(n, -theta1) * u1
	var r1 := Quaternion.IDENTITY
	if u2.dot(shin) < 0.9999999:
		r1 = Quaternion(u2, shin) if u2.dot(shin) > -0.9999 else Quaternion(n, PI)
	var from := (ab + r1 * bc).normalized()
	var tn := to / d
	var r2 := Quaternion.IDENTITY
	var dt := from.dot(tn)
	if dt < 0.9999999:
		r2 = Quaternion(from, tn) if dt > -0.9999 else Quaternion(n, PI)
	thigh_q = r2 * tq
	shin_q = r2 * r1 * sq
	knee = a + r2 * ab
	ankle = knee + r2 * (r1 * bc)
	error = (target - ankle).length()
