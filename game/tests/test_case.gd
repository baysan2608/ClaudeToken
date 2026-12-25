class_name TestCase
extends RefCounted
## Minimal assertion base for headless tests (no external framework).

var failures: Array[String] = []
var current := ""
var notes: Array[String] = []


func check(cond: bool, msg: String) -> bool:
	if not cond:
		failures.append("%s: %s" % [current, msg])
	return cond


func near(a: float, b: float, eps: float, msg: String) -> bool:
	return check(absf(a - b) <= eps, "%s (got %.4f, want %.4f ±%.4f)" % [msg, a, b, eps])


func note(s: String) -> void:
	notes.append("%s: %s" % [current, s])


## A clock for cost limits, in microseconds: wall time less the time this thread stood ready but without a core, so that other
## programs on a busy machine do not count (where the system does not tell, on macOS, it is plain wall time).
static func work_usec() -> int:
	var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ) if OS.get_name() == "Linux" else null
	return Time.get_ticks_usec() - (f.get_line().get_slice(" ", 1).to_int() / 1000 if f != null else 0)
