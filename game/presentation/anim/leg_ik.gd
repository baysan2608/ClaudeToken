class_name LegIK
extends RefCounted
## Analytic two-bone IK (hip > knee > ankle) on plain vectors and quaternions, no skeleton calls.
## Keeps the animated knee plane: the knee only folds or unfolds in the plane the clip authored,
## then the whole leg swings minimally about the hip. A target equal to the animated ankle therefore
## reproduces the clip exactly and fading the target never pops. Extension is softened near full
## reach so a leg that has to stretch eases into straight instead of snapping.

const SOFT := 0.014           # m, softening zone before full extension

var thigh_q := Quaternion.IDENTITY   # result: global (skeleton-space) thigh rotation
var shin_q := Quaternion.IDENTITY    # result: global shin rotation
var knee := Vector3.ZERO             # result: knee position
var ankle := Vector3.ZERO            # result: reached ankle position
var error := 0.0                     # result: distance left to the target


## a/b/c: current hip, knee and ankle positions; tq/sq: current global thigh and shin rotations.
func solve(a: Vector3, b: Vector3, c: Vector3, tq: Quaternion, sq: Quaternion, target: Vector3) -> void:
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
	var theta0 := acos(clampf(u1.dot(u2), -1.0, 1.0))
	var theta1 := acos(clampf((l1 * l1 + l2 * l2 - lat * lat) / (2.0 * l1 * l2), -1.0, 1.0))
	var n := u2.cross(u1)
	if n.length_squared() < 1e-8:
		n = tq * Vector3.RIGHT            # straight leg: fold about the thigh's own side axis
	n = n.normalized()
	# Positive rotation about n = bc x ba turns bc toward ba (closes the knee).
	var r1 := Quaternion(n, theta0 - theta1)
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
