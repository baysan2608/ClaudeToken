extends TestCase
## The rule showcases still show their rule: played headless in the real game (`--autoplay=show_...`), read from their trace.

const WANT := {
	"ram:16": [["\"shove\"", 4], ["\"hit\"", 2], ["\"wall_crumble\"", 5]],
	"ride:20": [["\"ride\"", 4], ["\"element\": 0", 2], ["\"element\": 1", 2], ["\"element\": 2", 2], ["\"element\": 3", 2]],
	"ice:18": [["\"freeze\"", 7], ["\"feet_frozen\"", 1], ["\"weight\"", 1], ["\"fire\"", 1]],
	"ruin:18": [["\"cover_hit\"", 5], ["\"cover_break\"", 3], ["\"shove\"", 1], ["\"hit\": [2]", 2], ["\"kind\": \"wall\"", 1]],
	"wade:15": [["\"land\"", 1], ["\"stagger\"", 1]],
	"hearth:19": [["\"hearth_draw\"", 8], ["\"hearth_out\"", 2], ["\"hearth_lit\"", 1]],
	"quiet_kiln:50": [["open now", 4]],
}


func test_they_show_what_they_say() -> void:
	OS.set_environment("SHOW_TRACE", "1")
	for show: String in WANT:
		var out: Array = []
		OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--fixed-fps", "60", "--", "--autoplay=show_" + show], out, true)
		var said := "".join(out)
		check(not said.contains("SCRIPT ERROR"), show + ": no errors")
		for w: Array in WANT[show]:
			check(said.count(w[0]) >= int(w[1]), "%s: %s %d times, wanted %d" % [show, w[0], said.count(w[0]), w[1]])
	OS.unset_environment("SHOW_TRACE")
