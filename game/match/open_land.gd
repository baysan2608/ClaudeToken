class_name OpenLand
extends RefCounted
## The open land as a place to be (docs/OPEN_LAND.md): no walls, no clock, nobody to beat. Straw figures stand in the meadow for whoever wants
## to see what a great form does. Scenario ids: "open_land", also with a light behind it ("open_land@storm").

const TITLE := "The Open Land"
const ID := "open_land"
const LIGHT := "dusk"            # the one nobody asked to change
const FIGURES: Array[Vector3] = [Vector3(-3.0, 0, -26.0), Vector3(3.5, 0, -30.0), Vector3(9.5, 0, -25.0), Vector3(0.5, 0, -35.0)]


static func is_id(id: String) -> bool:
	return id.get_slice("@", 0) == ID


static func scenario(id: String) -> Dictionary:
	var light := QuietHour.asked_light(id)
	return {"id": id, "open": true, "group": TITLE, "title": TITLE, "subtitle": "", "objective": "", "arena": "wild",
		"theme": light if light in ArenaView.themes_for("wild") else LIGHT, "dummies": FIGURES,
		"player": {"element": Sim.Element.EARTH, "kit": QuietHour.KIT}}
