class_name SteamFX
extends VfxEffect
## Steam released where water meets hot rock: play(pos, amount01). One or two clouds from the book of baked steam (GasField), sun-lit and gone
## below head height, plus a few condensing droplets. Where a flow of lava is quenched it comes off the whole width of its front. No draw call
## of its own.

## How far a flow's front may lie from the place where the water boils.
const NEAR_FLOW: float = 1.8

var _left: float = 0.0


func on_acquire() -> void:
	visible = true


func play(pos: Vector3, amount01: float = 1.0) -> void:
	amount01 = clampf(amount01, 0.05, 1.0)
	_place_at(pos)
	var f: VfxFields = fields()
	burst(f, pos, amount01, pos.y - 0.35)
	if amount01 > 0.4:
		f.droplet_burst(pos, Vector3.UP, 8.0 * amount01, 2.4, pos.y - 0.35, 0.9, 0.013)
	_left = 1.6
	set_process(true)


func is_playing() -> bool:
	return _left > 0.0


func reset() -> void:
	super()
	_left = 0.0


func advance(dt: float) -> void:
	if _left > 0.0:
		_left -= dt
		if _left <= 0.0:
			_finish()


## Used by the clouds of the simulation as well (MatterTrails.steam).
static func burst(f: VfxFields, pos: Vector3, amount01: float, floor_y: float) -> void:
	var g: GasField = GasField.of(f)
	var r: RandomNumberGenerator = f.rng
	var size: float = lerpf(0.42, 0.68, amount01)
	var cover: float = lerpf(0.38, 0.62, amount01)
	var flow: LavaWaveView = LavaWaveView.nearest(pos, NEAR_FLOW)
	if flow != null:
		var line: Array[Vector3] = flow.contact()
		var wide: float = line[0].distance_to(line[1])
		var n: int = clampi(ceili(wide / (1.1 * size)), 1, 3)
		for i in n:
			var at: Vector3 = line[0].lerp(line[1], (float(i) + 0.5) / float(n))
			g.wisp(GasField.STEAM, at, Vector3(r.randfn() * 0.15, 0.10, r.randfn() * 0.15) + line[2] * 0.25, size * 0.80, size * 1.05, r.randf_range(0.85, 1.05), cover,
				0.05, 0.9, true, at.y, 0.05 * i)
		return
	# out of the floor, or out of the air where the water was hit
	var y: float = maxf(pos.y - 0.45, floor_y + 0.02)
	g.wisp(GasField.STEAM, Vector3(pos.x, y, pos.z), Vector3(r.randfn() * 0.15, 0.12, r.randfn() * 0.15), size * 0.75, size, r.randf_range(0.80, 1.0), cover, 0.09, 0.9, false, minf(floor_y, y))
	if amount01 > 0.5:
		var o := Vector3(r.randfn(), 0.0, r.randfn()) * 0.22
		g.wisp(GasField.STEAM, Vector3(pos.x, y, pos.z) + o, o * 0.8 + Vector3.UP * 0.1, size * 0.5, size * 0.75, r.randf_range(0.8, 1.1), cover * 0.7, 0.05, 0.95, true, minf(floor_y, y), 0.12)
