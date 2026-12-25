class_name Probe
extends RefCounted
## Stopwatch for the benchmark (dev/bench.gd): one running clock whose time goes to whoever calls lap(). Game marks the
## borders between its systems with `if Probe.on: Probe.lap(...)`; switched off that is one flag test per border.

static var on := false
static var spent := {}           # system -> microseconds since the last take()
static var _t := 0


## Everything since the previous lap was `what`.
static func lap(what: StringName) -> void:
	var now := Time.get_ticks_usec()
	spent[what] = int(spent.get(what, 0)) + now - _t
	_t = Time.get_ticks_usec()


## Starts the clock again without charging anybody.
static func skip() -> void:
	_t = Time.get_ticks_usec()


static func take() -> Dictionary:
	var d := spent
	spent = {}
	return d
