extends "res://tests/ui/ui_test_case.gd"
## Comfort: health at a glance and thumb safety, the Assist group, looks, controller prompts.


# ------------------------------------------------------------------ thumbs

func test_chips_keep_their_distance_from_the_buttons() -> void:
	var fights := [TouchLayout.Id.ATTACK, TouchLayout.Id.GUARD, TouchLayout.Id.EVADE, TouchLayout.Id.TECH, TouchLayout.Id.TARGET]
	for screen: String in SCREENS:
		for preset: String in GameSettings.PRESETS:
			for scale: float in [0.8, 1.0, 1.4]:
				for lefty: bool in [false, true]:
					var l := TouchLayout.new()
					var spec: Array = SCREENS[screen]
					l.configure(spec[0], spec[2], spec[1], scale, preset, lefty)
					var tag := "%s %s x%.1f%s" % [screen, preset, scale, " lefty" if lefty else ""]
					for e in 4:
						var c := TouchLayout.Id.ELEM_0 + e
						for b: int in fights:
							var gap := (l.centers[c].distance_to(l.centers[b]) - l.radii[c] - l.radii[b]) / l.ppm
							check(gap >= TouchLayout.CHIP_GAP_MM - 0.02, "%s: chip %d is %.2f mm from control %d" % [tag, e, gap, b])
						for f in range(e + 1, 4):
							var o := TouchLayout.Id.ELEM_0 + f
							check(l.centers[c].distance_to(l.centers[o]) >= l.radii[c] + l.radii[o], "%s: chips %d and %d apart" % [tag, e, f])
						check(l.hit_test(l.centers[c]) == c, "%s: chip %d is pressed at its centre" % [tag, e])
					# The thumb on its way from EVADE to the Air chip.
					var air := l.centers[TouchLayout.Id.ELEM_3]
					var evade := l.centers[TouchLayout.Id.EVADE]
					var at := evade + (air - evade).normalized() * 7.0 * l.ppm
					check_eq(l.hit_test(at), TouchLayout.Id.EVADE, "%s: 7 mm from EVADE towards Air is EVADE" % tag)


# ------------------------------------------------------------------ health at a glance

## What a stack of translucent layers looks like over `ground` (the canvas blends in sRGB).
static func over(ground: Color, layers: Array) -> Color:
	var c := ground
	for l: Color in layers:
		c = c.lerp(Color(l, 1.0), l.a)
	return c


## Contrast as WCAG counts it (1 .. 21).
static func contrast(a: Color, b: Color) -> float:
	var x := a.srgb_to_linear().get_luminance() + 0.05
	var y := b.srgb_to_linear().get_luminance() + 0.05
	return maxf(x, y) / minf(x, y)


func test_health_reads_over_the_brightest_and_darkest_sky() -> void:
	var grounds := {"white": Color.WHITE, "black": Color.BLACK}
	for theme: String in ArenaView.THEMES:
		for key: String in ["zenith", "horizon", "cloud_lit"]:
			if (ArenaView.THEMES[theme] as Dictionary).has(key):
				var v: Vector3 = ArenaView.THEMES[theme][key]
				grounds["%s %s" % [theme, key]] = Color(v.x, v.y, v.z).clamp().linear_to_srgb()
	for name: String in grounds:
		var plate := over(grounds[name], [Hud.VITALS_PLATE])
		var rim := over(plate, [Hud.TRACK_RIM])
		var track := over(rim, [Hud.TRACK])
		for fill: Color in [UiStyle.HEALTH, UiStyle.DANGER]:
			check(contrast(fill, track) >= 3.0, "%s: fill against the empty track %.1f" % [name, contrast(fill, track)])
			check(contrast(fill, plate) >= 2.5, "%s: fill against the plate %.1f" % [name, contrast(fill, plate)])
		check(contrast(track, rim) >= 1.35, "%s: the empty track shows on its rim %.2f" % [name, contrast(track, rim)])


func test_edge_warning_is_a_vignette_and_obeys_flashes() -> void:
	var img := Hud.vignette().get_image()
	if img == null:
		img = await _vignette_image()
	if img != null:
		var w := img.get_width() - 1
		var h := img.get_height() - 1
		check_near(img.get_pixel(w / 2, h / 2).a, 0.0, 0.01, "clear in the middle")
		for at: Vector2i in [Vector2i(0, h / 2), Vector2i(w, h / 2), Vector2i(w / 2, 0), Vector2i(w / 2, h)]:
			var side := img.get_pixelv(at).a
			check(side > 0.3 and side < img.get_pixel(0, 0).a + 0.01, "every side carries it, the corners most (%.2f at %s)" % [side, at])
		check(img.get_pixel(w / 4, h / 2).a < 0.02, "gone a quarter of the way in")
	var hud := make_hud("phone")
	var p := ActorState.new()
	p.health = 5.0
	hud._low_a = 1.0
	check(hud.edge_tint(p).a > 0.4, "low health")
	hud.flash("perfect")
	settings.flashes = 0.0
	check_eq(hud.edge_tint(p).a, 0.0, "Flashes at 0: no edge at all")
	hud._low_a = 0.0
	check_eq(hud.edge_tint(p).a, 0.0, "and none after a perfect guard")
	settings.flashes = 1.0
	check(hud.edge_tint(p).a > 0.3 and hud.edge_tint(p).g > 0.6, "the pale edge of a perfect guard")


func _vignette_image() -> Image:
	for i in 10:
		await host.process_frame
		var img := Hud.vignette().get_image()
		if img != null:
			return img
	return null
