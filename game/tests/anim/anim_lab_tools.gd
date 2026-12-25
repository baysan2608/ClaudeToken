class_name AnimLabTools
extends RefCounted
## Shared by the animation lab and the pose strips: who wears what, and the quick bare stage.


static func palette(id: String) -> Dictionary:
	if id == "player":
		return Game.PLAYER_COLORS.duplicate()
	if id == "dummy":
		return Game.DUMMY_COLORS.duplicate()
	return (Rivals.get_def(id).palette as Dictionary).duplicate()


static func outfit(id: String) -> String:
	return String(Rivals.get_def(id).outfit) if Rivals.has(id) else id


## Keeps the court's light and drops everything that costs time to draw; a plain floor takes its place.
static func bare_stage(av: ArenaView, host: Node) -> void:
	for n in av.find_children("*", "", true, false):
		if n is GeometryInstance3D or n is CanvasLayer:
			n.set("visible", false)
	av.process_mode = Node.PROCESS_MODE_DISABLED
	av.env.environment.glow_enabled = false
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#8d8375") if av.theme == "dusk" else Color("#5a5d60")
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	ground.material_override = m
	host.add_child(ground)
