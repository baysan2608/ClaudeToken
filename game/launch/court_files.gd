class_name CourtFiles
extends Node
## Reads the files of the next court on the engine's loader threads while something else is on the screen, and keeps them until that
## court has been built, so its first visit does not stop to read them. LaunchLoader reads those of the first court itself.
## Game says what comes next (want) and when a court stands (built). The lists: assets/launch/preload.json.

const AT_ONCE := 4                       # the picture on the screen comes first

## Not without a renderer: the stand-in the engine draws with then hands out meshes and materials without a lock (its RID_Owner is not the
## thread-safe one, those of the real renderers are), and one made here and one there at the same moment showed up as a leak in 1 of 6 test runs.
static var threads := DisplayServer.get_name() != "headless"

signal arrived

## The court being fetched or held, "arena/theme", or "".
var key := ""

var _wait: Array[String] = []
var _open: Array[String] = []
var _held: Array[Resource] = []


func _init() -> void:
	name = "CourtFiles"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## The court `id` is played on: {arena, theme}, with the light ArenaView really gives it.
static func court_of(id: String, settings: GameSettings) -> Dictionary:
	var d := Scenarios.get_def(id)
	var place := settings.place_for(String(d.get("id", id)))
	var arena := String(place.get("arena", d.get("arena", "lab")))
	var theme := String(place.get("theme", d.get("theme", "")))
	if theme == "":
		theme = "dusk"
	if not ArenaView.THEMES.has(theme) or (theme == "night") != (arena == "kiln"):      # as ArenaView.build() decides it
		theme = ArenaView.themes_for(arena)[0]
	return {"arena": arena, "theme": theme}


static func key_of(court: Dictionary) -> String:
	return "%s/%s" % [court.arena, court.theme]


## Starts fetching what the court `id` needs. Asking again for the same one changes nothing.
func want(id: String, settings: GameSettings) -> void:
	var k := key_of(court_of(id, settings))
	if k == key:
		return
	_wait.clear()
	_held.clear()
	key = k
	_wait.assign(Array(LaunchLoader.list_files(k)))
	set_process(true)


func ready_for(id: String, settings: GameSettings) -> bool:
	return key == key_of(court_of(id, settings)) and not is_processing()


## The court holds its files itself now.
func built(k: String) -> void:
	if k == key:
		key = ""
		_wait.clear()
		_held.clear()


func _process(_dt: float) -> void:
	for i in range(_open.size() - 1, -1, -1):
		var st := ResourceLoader.load_threaded_get_status(_open[i])
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_held.append(ResourceLoader.load_threaded_get(_open[i]))
		_open.remove_at(i)
	while not _wait.is_empty() and _open.size() < AT_ONCE:
		var f: String = _wait.pop_front()
		if ResourceLoader.has_cached(f):
			_held.append(ResourceLoader.get_cached_ref(f))
		elif not threads:
			_held.append(load(f))
			break                        # one a frame
		elif ResourceLoader.load_threaded_request(f) == OK:
			_open.append(f)
	if _wait.is_empty() and _open.is_empty():
		set_process(false)
		if key == "":
			_held.clear()
		arrived.emit()


func _exit_tree() -> void:
	for f in _open:                      # the engine wants its files collected
		ResourceLoader.load_threaded_get(f)
	_open.clear()
