class_name QuietHour
extends RefCounted
## The Quiet Hour: one walks through a court alone, in the light one likes, and the four elements open what it hides (core/finds.gd,
## docs/research/elements/quiet.md). No rival, no bars, no clock. Scenario ids: quiet_lab, quiet_cistern, quiet_kiln, each also with a light
## behind it ("quiet_lab@storm"). GameActivity makes one when such a scenario begins; presentation/finds_view.gd shows what is there.

const TITLE := "Quiet Hour"
const IDS: Array[String] = ["quiet_lab", "quiet_cistern", "quiet_kiln"]
const PLACES := {"lab": "The Quarter Court", "cistern": "The Cistern", "kiln": "The Kiln Yard"}
const LIGHTS := {"lab": "morning", "cistern": "dusk", "kiln": "night"}      # the one nobody asked to change
## Everything one can learn, whatever has been learned: nobody is to stand before a find without the hands for it.
const KIT := {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}

var finds: Finds
var view: FindsView = null


static func is_id(id: String) -> bool:
	return id.get_slice("@", 0) in IDS


static func scenario(id: String) -> Dictionary:
	var court := id.get_slice("@", 0).trim_prefix("quiet_")
	var light := id.get_slice("@", 1) if id.contains("@") else ""
	return {"id": id, "quiet": true, "group": TITLE, "title": PLACES[court], "subtitle": "", "objective": "", "arena": court,
		"theme": light if light in ArenaView.themes_for(court) else LIGHTS[court], "player": {"element": Sim.Element.EARTH, "kit": KIT}}


func _init(w: CombatWorld, book: Dictionary) -> void:
	finds = Finds.new(w, book)


## After every step. Writes down what was opened.
func tick(me: ActorState, evs: Array[Dictionary], progress: Progression) -> void:
	var fresh := finds.observe(me, evs)
	for el in fresh:
		progress.finds[Finds.key(finds.court, el)] = true
		if view != null:
			view.open(el)
	if not fresh.is_empty():
		progress.save()
