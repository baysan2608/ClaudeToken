class_name ArenaView
extends Node3D
## The visible court: dressed architecture, water, sky, light and ambient life. ArenaMap stays the single source of truth
## for collision; this node only draws it.
##
## Set `theme` (one of themes_for(arena id)), then call build(arena, quality). An arena whose collision signature has a dressed mesh
## in DRESSED uses it (built by tools/blender_env); any other ArenaMap gets clean textured boxes, so a new map is playable
## before it is dressed. Rebuilding the same arena and theme keeps every node, so scenario resets cost well under 1 ms.

const SHADER_DIR := "res://presentation/shaders/"
const TEX_DIR := "res://assets/textures/"
const ENV_DIR := "res://assets/environment/"
## collision signature -> dressed mesh (and its <name>_light / _tone / _inlay floor maps and _walls panorama)
const DRESSED := {"9d84c0e2": "court_lab", "f8080ad8": "court_cistern", "214f6401": "court_kiln"}

## Look presets. Colours are linear light. The sun direction is shared with the light baked into the meshes.
const THEMES := {
	# a low sun: pale stone where it reaches, clear cool sky light where it does not
	"dusk": {
		"sun_dir": Vector3(-0.80, 0.52, 0.32), "sun_color": Color(1.0, 0.81, 0.57), "sun_energy": 3.70, "sun_size": 0.6,
		"ambient": 0.74, "exposure": 1.02, "contrast": 1.38, "saturation": 1.07,
		"zenith": Vector3(0.075, 0.155, 0.380), "mid": Vector3(0.30, 0.37, 0.56), "horizon": Vector3(1.00, 0.74, 0.52),
		"glow": Vector3(1.15, 0.72, 0.38), "cloud_lit": Vector3(1.34, 1.00, 0.72), "cloud_shade": Vector3(0.37, 0.37, 0.50),
		"cloud_cover": 1.05, "sun_disc": 1.0, "ground_near": Vector3(0.30, 0.24, 0.18), "ground_far": Vector3(0.38, 0.33, 0.30),
		"bounce": Vector3(0.68, 0.47, 0.30), "lamp": Vector3(1.0, 0.50, 0.18), "lamp_power": 2.1, "lamp_spread": 0.12,
		"fog_color": Color(0.70, 0.64, 0.62), "fog_density": 0.0032, "fog_sun": 0.12,
		"water": Vector3(0.030, 0.105, 0.110), "caustic": Vector3(1.0, 0.80, 0.56),
		"amb": [Vector3(0.2699, 0.3204, 0.4732), Vector3(-0.0130, -0.0082, -0.0049), Vector3(0.0047, 0.0151, 0.0475), Vector3(0.0022, 0.0014, 0.0013)],
		"shadows": 1.0, "leaf_light": 0.9, "shadow_fill": Vector3(0.022, 0.027, 0.040), "ambient_tint": Color(0.62, 0.74, 0.94), "sky_share": 0.45, "through": Vector3(0.95, 0.84, 0.34),
		"haze": Vector4(0.27, 0.26, 0.30, 0.58), "wind": 1.0, "wetness": 0.0, "mirror": 1.25, "dust": 0.42, "vista": "vista_dusk", "vista_gain": 1.0},
	"storm": {
		"sun_dir": Vector3(-0.80, 0.52, 0.32), "sun_color": Color(0.80, 0.87, 1.0), "sun_energy": 0.85, "sun_size": 3.0,
		"ambient": 1.48, "exposure": 1.32, "contrast": 1.52, "saturation": 0.98,
		"zenith": Vector3(0.045, 0.062, 0.098), "mid": Vector3(0.120, 0.152, 0.198), "horizon": Vector3(0.40, 0.440, 0.465),
		"glow": Vector3(0.50, 0.48, 0.40), "cloud_lit": Vector3(0.350, 0.405, 0.460), "cloud_shade": Vector3(0.058, 0.074, 0.105),
		"cloud_cover": 1.5, "sun_disc": 0.0, "ground_near": Vector3(0.14, 0.145, 0.15), "ground_far": Vector3(0.20, 0.23, 0.26),
		"bounce": Vector3(0.20, 0.22, 0.25), "lamp": Vector3(1.0, 0.50, 0.18), "lamp_power": 5.2, "lamp_spread": 0.55,
		"fog_color": Color(0.40, 0.47, 0.54), "fog_density": 0.006, "fog_sun": 0.0,
		"water": Vector3(0.020, 0.060, 0.075), "caustic": Vector3(0.10, 0.13, 0.15), "far_glow": Vector3(0.55, 0.62, 0.85),
		"amb": [Vector3(0.2955, 0.3346, 0.3902), Vector3(-0.0206, -0.0199, -0.0167), Vector3(-0.0103, -0.0007, 0.0157), Vector3(0.0066, 0.0060, 0.0045)],
		"shadows": 0.68, "leaf_light": 0.35, "shadow_fill": Vector3(0.020, 0.022, 0.025), "ambient_tint": Color(0.60, 0.64, 0.70), "sky_share": 0.75, "through": Vector3(0.04, 0.05, 0.03),
		"haze": Vector4(0.135, 0.165, 0.195, 0.60), "wind": 2.3, "wetness": 0.70, "mirror": 0.62, "dust": 0.0, "vista": "vista_storm", "vista_gain": 1.0},
	# clean and cool, the sun still low and on the other side of the court; the bounce baked for the evening sun is kept low
	"morning": {
		"sun_dir": Vector3(0.80, 0.46, -0.38), "sun_color": Color(1.0, 0.87, 0.65), "sun_energy": 3.40, "sun_size": 0.6,
		"ambient": 0.86, "exposure": 0.98, "contrast": 1.50, "saturation": 1.14,
		"zenith": Vector3(0.050, 0.150, 0.470), "mid": Vector3(0.200, 0.400, 0.760), "horizon": Vector3(0.86, 0.96, 1.02),
		"glow": Vector3(0.85, 0.78, 0.60), "cloud_lit": Vector3(1.30, 1.30, 1.28), "cloud_shade": Vector3(0.62, 0.74, 0.92),
		"cloud_cover": 0.44, "sun_disc": 1.0, "ground_near": Vector3(0.32, 0.29, 0.24), "ground_far": Vector3(0.36, 0.38, 0.40),
		"bounce": Vector3(0.36, 0.33, 0.28), "lamp": Vector3(1.0, 0.50, 0.18), "lamp_power": 0.25, "lamp_spread": 0.0, "panes": 0.35,
		"fog_color": Color(0.66, 0.78, 0.92), "fog_density": 0.0016, "fog_sun": 0.08,
		"water": Vector3(0.026, 0.120, 0.140), "caustic": Vector3(0.95, 0.90, 0.75), "running": Vector3(0.36, 0.46, 0.60),      # the fountain stands in the shade of its wall
		"amb": [Vector3(0.3392, 0.4492, 0.6660), Vector3(0.0168, 0.0152, 0.0112), Vector3(-0.0224, 0.0047, 0.0706), Vector3(-0.0102, -0.0092, -0.0066)],
		"shadows": 1.0, "leaf_light": 0.8, "shadow_fill": Vector3(0.036, 0.044, 0.058), "ambient_tint": Color(0.70, 0.82, 1.0), "sky_share": 0.45, "through": Vector3(0.62, 0.78, 0.26),
		"haze": Vector4(0.30, 0.40, 0.54, 0.34), "wind": 1.7, "wetness": 0.0, "mirror": 0.90, "dust": 0.16, "mist": 0.50, "dew": 1.0, "vista": "vista_morning", "vista_gain": 1.0},
	# moonlight against fire. The Kiln Yard's meshes keep the light of the kiln mouths where the others keep the sun's bounce, so
	# "bounce" is fire here and this theme belongs to that court alone. "moon" is the disc on the sky; its light comes from higher up.
	# fires against a dark blue yard: the moon only draws the shapes, warm light ends a few metres from where it burns
	"night": {
		"sun_dir": Vector3(0.32, 0.62, -0.72), "sun_color": Color(0.66, 0.79, 1.0), "sun_energy": 0.45, "sun_size": 1.0,
		"ambient": 0.50, "exposure": 1.25, "contrast": 1.42, "saturation": 1.06,
		"zenith": Vector3(0.010, 0.020, 0.056), "mid": Vector3(0.026, 0.048, 0.112), "horizon": Vector3(0.080, 0.118, 0.200),
		"glow": Vector3(0.075, 0.098, 0.140), "cloud_lit": Vector3(0.100, 0.135, 0.205), "cloud_shade": Vector3(0.016, 0.025, 0.050),
		"cloud_cover": 0.72, "sun_disc": 0.0, "ground_near": Vector3(0.060, 0.050, 0.052), "ground_far": Vector3(0.050, 0.060, 0.090),
		"moon": Vector4(0.165, 0.260, -0.951, 0.030), "stars": 1.0, "bloom": Vector3(0.80, 0.95, 1.15), "fires": Vector3(2.40, 1.13, 0.47), "rim": Vector3(0.34, 0.55, 0.93),
		"bounce": Vector3(3.20, 1.05, 0.26), "lamp": Vector3(1.0, 0.55, 0.22), "lamp_power": 1.60, "lamp_spread": 0.30, "panes": 0.70,
		"fog_color": Color(0.20, 0.26, 0.38), "fog_density": 0.0034, "fog_sun": 0.0,
		"water": Vector3(0.007, 0.020, 0.032), "caustic": Vector3(0.030, 0.045, 0.070),
		"amb": [Vector3(0.0180, 0.0630, 0.1600), Vector3(0.0003, 0.0005, 0.0007), Vector3(-0.0022, -0.0014, 0.0041), Vector3(-0.0005, -0.0012, -0.0016)],      # half of what fit_ambient.py prints (the fires light this yard) and less red: the paving is rust-coloured and moonlight on it came out mauve
		"shadows": 0.95, "leaf_light": 0.12, "shadow_fill": Vector3(0.012, 0.016, 0.028), "ambient_tint": Color(0.36, 0.48, 0.80), "sky_share": 0.55, "through": Vector3(0.050, 0.076, 0.092),
		"haze": Vector4(0.026, 0.042, 0.082, 0.58), "wind": 0.6, "wetness": 0.0, "mirror": 1.0, "dust": 0.0, "sparks": 1.0, "embers": 1.0, "vista": "vista_night", "vista_gain": 1.0},
}
## Lights whose way through the town and its trees lies in the second of the two baked key channels (tools/blender_env/build_far.py, KEYS).
const KEY_B: Array[String] = ["morning", "night"]
## Elevation covered by the pictures of the land round the court, degrees (tools/blender_env/build_vista.py; <vista>_pool, for still water, has -6 to 30).
const VISTA_LAT := Vector2(-0.5, 10.75)
## How brightly the lamps burn behind the town's windows.
const TOWN_LAMPS := {"dusk": 0.55, "storm": 0.95, "morning": 0.0, "night": 0.80}
## The lights each court was dressed for, the usual one first.
const RAIN_SHOWN := [600, 1300, 3200]      # streaks, by tier: fine ones, then RAIN_NEAR before the lens and those at the lamps, then more fine ones
const RAIN_NEAR := 16
const RAIN_DRIPS := 260                   # ... and the last of the second tier fall from the copings
const DRIP_Y := 3.22
const GUTTERS := [[-10.0, 6.0], [-6.0, 10.0], [-10.0, 6.0], [-6.0, 10.0]]      # m along each side (SIDE_NAMES) at which one empties into the court; AmbiencePlaces has their sound
const LIGHTS := {"lab": ["dusk", "morning", "storm"], "cistern": ["dusk", "storm"], "kiln": ["night"], "wild": ["dusk", "morning", "storm"]}
## Paving sits a step darker and cooler than the walls, so fighters, effects and HUD text separate from it.
const PAVING := {"tint": Color(0.700, 0.711, 0.715), "mean_color": Vector3(0.400, 0.375, 0.345)}
## In the rain joints and stone tones begin to melt together closer to the camera than dry ones, but only by half, and the paving is a step
## lighter than the dark clothes on it.
const WET_PAVING := {"calm": 0.50, "calm_span": Vector2(5.0, 12.0), "lift": 1.18}
## surface name in the dressed mesh -> [kind (see SHADERS), texture set, metres per tile, shader parameters]
const SURFACES := {
	"drywall": ["stone", "drywall", 3.5, {"tone_range": 0.10, "moss": 0.55, "streaks": 0.42, "tint": Color(0.91, 0.90, 0.875)}],
	"ashlar": ["stone", "ashlar", 4.0, {"tone_range": 0.10, "moss": 0.50, "streaks": 0.46, "stone_tone": 0.12, "tint": Color(0.88, 0.885, 0.875)}],
	"dressed": ["stone", "dressed", 2.0, {"tone_range": 0.17, "moss": 0.30, "streaks": 0.32, "tint": Color(0.93, 0.92, 0.895)}],
	"basalt": ["stone", "basalt", 2.0, {"relief": 0.5, "wet_rough": 0.42, "tone_range": 0.22, "moss": 0.45, "streaks": 0.20, "tint": Color(1.10, 1.09, 1.06)}],
	"clay": ["stone", "dressed", 2.0, {"tide": -1.0, "tone_range": 0.30, "streaks": 0.20, "tint": Color(0.62, 0.50, 0.43)}],
	"paving": ["stone", "flagstone", 4.0, {"tone_range": 0.12, "streaks": 0.0, "stone_tone": 0.10, "tint": Color(0.735, 0.735, 0.73)}],
	# the kiln yard: brick clean and brick smoked black, fired tile, glaze, wrought iron
	"brick": ["stone", "brick", 2.0, {"tide": -1.0, "tone_range": 0.16, "streaks": 0.40, "stone_tone": 0.10, "tint": Color(0.80, 0.81, 0.82)}],
	"soot": ["stone", "brick", 2.0, {"tide": -1.0, "tone_range": 0.20, "streaks": 0.30, "stone_tone": 0.10, "tint": Color(0.50, 0.46, 0.46)}],
	"yardtop": ["stone", "yard", 4.0, {"tide": -1.0, "tone_range": 0.12, "streaks": 0.0, "tint": Color(0.74, 0.70, 0.68)}],
	"glaze": ["stone", "dressed", 2.0, {"tide": -1.0, "tone_range": 0.55, "streaks": 0.0, "relief": 0.3, "tint": Color(0.30, 0.46, 0.50)}],
	"iron": ["stone", "basalt", 1.0, {"tide": -1.0, "tone_range": 0.40, "streaks": 0.0, "relief": 0.6, "tint": Color(0.80, 0.78, 0.80)}],
	"rust": ["stone", "basalt", 1.0, {"tide": -1.0, "tone_range": 0.60, "streaks": 0.0, "relief": 0.8, "tint": Color(1.30, 0.94, 0.76)}],
	"sherd": ["stone", "yard", 4.0, {"tide": -1.0, "tone_range": 0.40, "streaks": 0.0, "tint": Color(0.90, 0.62, 0.50)}],      # broken pots, spilled slip
	"slip": ["stone", "dressed", 2.0, {"tide": -1.0, "relief": 0.4, "tone_range": 0.50, "streaks": 0.0, "tint": Color(0.68, 0.66, 0.64)}],
	"wood": ["stone", "wood", 1.0, {"tide": -1.0, "tone_range": 0.30, "streaks": 0.25}],
	# weathered boards and the split ends of firewood; brick under lime, the band of wall that dark clothes are seen against
	"oak": ["stone", "wood", 1.0, {"tide": -1.0, "tone_range": 0.40, "streaks": 0.25, "tint": Color(1.44, 1.60, 1.84)}],
	"limewash": ["stone", "limewash", 2.0, {"tide": -1.0, "tone_range": 0.62, "streaks": 0.30, "stone_tone": 0.06}],
	"bronze": ["metal", "bronze", 1.0, {"tone_range": 0.22}],
	"worn": ["metal", "bronze", 1.0, {"tone_range": 0.10, "tint": Color(1.45, 1.40, 1.28)}],      # edges kept bright by feet
	"plate": ["metal", "plate", 2.0, {"tone_range": 0.12, "tint": Color(0.72, 0.76, 0.82)}],
}
## kind -> shaders for quality 0, 1, 2 (one name: the same at every tier) and draw order among opaque things: near and small first,
## the floor behind them, then buildings, leaves and at the very end the sky, so hidden pixels are rejected before they are shaded.
const SHADERS := {
	"stone": [["env_surface_low", "env_surface_mid", "env_surface"], 0], "metal": [["env_metal"], 0], "grate": [["env_grate"], 0],
	"stone_fade": [["env_surface_fade_low", "env_surface_fade_mid", "env_surface_fade"], 0], "metal_fade": [["env_metal_fade"], 0],      # free-standing cover
	"loose": [["env_surface_loose_low", "env_surface_loose_mid", "env_surface_loose"], 0], "loose_fade": [["env_surface_loose_fade_low", "env_surface_loose_fade_mid", "env_surface_loose_fade"], 0], "lantern": [["env_lantern"], 0], "lantern_fade": [["env_lantern_fade"], 0],      # LooseField
	"stone_ruin": [["env_surface_ruin_low", "env_surface_ruin_mid", "env_surface_ruin"], 0], "metal_ruin": [["ruin_metal"], 0],      # the same once it is hurt (RuinField)
	"floor": [["env_ground_low", "env_ground_mid", "env_ground"], 1], "floor_wet": [["env_ground_low", "env_ground_wet_mid", "env_ground_wet"], 1],
	"find": [["env_find"], -6], "find_thing": [["env_find_thing"], 0],      # FindsView
	"basin": [["env_basin_low", "env_basin_mid", "env_basin"], 2], "far": [["env_far"], 3], "cloth": [["env_cloth"], 4], "foliage": [["env_foliage"], 5],
	"lamp": [["env_glow"], 0], "sky": [["env_sky_dome_low", "env_sky_dome_mid", "env_sky_dome"], 100],
	"water": [["env_water_low", "env_water_mid", "env_water"], -8],      # under every effect: splashes and ground marks draw over it
	"mouth": [["env_mouth"], 0], "smoke": [["env_smoke"], 0], "flow": [["env_flow"], 0], "flame": [["env_flame"], 0], "drift": [["env_drift"], 0], "rain": [["env_rain"], 0],
	"splash": [["env_splash"], 0], "birds": [["env_birds"], 4], "mist": [["env_mist"], 0], "glint": [["env_glint"], 0],
	# the sides of the court on their way down (_sink_sides)
	"basin_fade": [["env_basin_fade_low", "env_basin_fade_mid", "env_basin_fade"], 2], "lamp_fade": [["env_glow_fade"], 0], "mouth_fade": [["env_mouth_fade"], 0], "flow_fade": [["env_flow_fade"], 0],
	"beyond": [["env_beyond"], 3],
}
## What sets one dressed arena apart from another in the same theme: shader parameters by kind, or for one surface ("@name").
const LOOKS := {
	# the rubble masonry a little deeper than the paving and the pillars, or pale clothes and sunlit wall are one tone
	# paving further off, pale piers, coping and what the pool mirrors of them a step below Mason's cream mantle, which is seen against them from across the court
	"court_lab": {"paving": ["flagstone", {"tint": Color(0.700, 0.711, 0.715), "mean_color": Vector3(0.340, 0.320, 0.296)}],
		"@dressed": {"tint": Color(0.770, 0.765, 0.750)}, "wall_color": Vector3(0.66, 0.595, 0.48), "water_color": Vector3(1.04, 1.0, 0.84), "floor": {"star": 1.0, "marks": Vector3(2.369, 2.369, 1.2)}, "@drywall": {"tint": Color(0.73, 0.71, 0.68)}, "@wood": {"tint": Color(0.84, 0.82, 0.82)}},
	"court_cistern": {
		"floor": {"marks": Vector3(1.95, 2.9, 1.0)},
		"stone": {"tide": 1.02}, "@ashlar": {"tint": Color(0.99, 0.985, 0.965)},      # rain darkens it: a step up, or dark clothes sink into the wall
		"basin": {"algae": 1.0, "tint": Color(0.80, 0.90, 0.84), "absorb": Vector3(6.0, 2.3, 2.1)},
		"water": {"inlets": Vector4(12.0, 0.0, -12.0, 0.0), "shelf_depth": 0.8, "turbidity": 2.6}, "water_color": Vector3(0.80, 1.0, 0.80)},
	"court_kiln": {
		"paving": ["yard", {"tint": Color(0.84, 0.865, 0.875), "mean_color": Vector3(0.317, 0.271, 0.234), "calm": 0.70, "calm_span": Vector2(3.0, 12.0)}],
		"basin": {"tint": Color(0.60, 0.62, 0.62)}, "stone": {"moss": 0.0}, "water": {"turbidity": 3.2}, "wall_color": Vector3(1.0, 0.90, 0.80), "fire": true,
		# soft_wall: the moon's rise over the north and the east wall (night.sun_dir y / z, y / x); their shadow has no stand-in in the mesh
		# key_tint: moonlight on rust-red paving is mauve; the paving gives back less of its red, clothes under the same moon keep their colours apart
		"floor": {"key_tint": Vector3(0.41, 1.03, 1.0), "cut_tint": Vector3(0.66, 1.06, 1.04), "pale_stone": Vector3(0.255, 0.170, 0.128), "sign_light": 1.0, "ash": 0.80, "soft_wall": Vector4(0.861, 1.94, 1.6, 4.8)},
		# behind a fighter: the washed band of the walls is a grey dusk-tone and the tile racks go back to soot, so clothes and faces come forward
		"@limewash": {"tint": Color(0.565, 0.585, 0.645)}, "@oak": {"tint": Color(0.96, 1.06, 1.24)},
		"@cover_clay": {"tint": Color(0.61, 0.52, 0.50), "tone_range": 0.18}, "@cover_glaze": {"tint": Color(0.20, 0.25, 0.27)},
		"@cover_wood": {"tint": Color(0.52, 0.50, 0.50)}, "@cover_soot": {"tint": Color(0.36, 0.35, 0.36)},
		"@plate": {"tint": Color(0.56, 0.55, 0.56), "sheen": 0.18, "rough_min": 0.74}, "foliage": {"tint": Color(0.52, 0.56, 0.62)}},
}
## Loose rock per court (stones, guard walls), and what dust and rubble on its floor are multiplied with. In the Quarter Court the rock is darker
## and cooler than the honey-coloured walls, so a stone in the air is not taken for a piece of wall; the Kiln Yard's floor is dark rust.
const ROCK := {"lab": [Color(0.335, 0.335, 0.345), Vector3.ONE], "cistern": [Color(0.40, 0.375, 0.34), Vector3.ONE], "kiln": [Color(0.43, 0.38, 0.33), Vector3(0.92, 0.58, 0.36)]}
## Free-standing cover taller than this and low enough for the lens to pass over (CameraRig.LOW_COVER) can hide a fighter: it fades.
const FADE_FROM := 1.2
const FOOT := 0.246              # m: its foot stays that high, a hair under the line at which env_fade lets the stone go
const FADE_IN := 0.12            # s until such a piece has given way, and until it is back
const FADE_OUT := 0.40
## A side of the court that the lens has to pass (CameraRig.side_gone, the same order) sinks to a parapet of this height, the one env_fade keeps.
const SIDE_NAMES: Array[String] = ["north", "east", "south", "west"]
const PARAPET := 0.295           # a hair over the line at which env_fade lets the stone go
const WALL_THICK := 1.08         # m from the inner face to the outer one
const PARAPET_DEEP := 1.4        # m the outer face goes down from the floor of the court: into the ground beyond (Outskirts.GROUND)
const STRIP := AABB(Vector3(0.8, 0.8, 0.0), Vector3(2.3, 3.6, 3.2))      # where the lens may be out there: m beyond the inner face, m high, m past the corners
const SOFT: Array[String] = ["foliage", "leaf", "cloth", "sail", "runoff"]      # surfaces that do not fade but go at once, and stand on nothing
const WALL_OF := {"court_kiln": ["brick", "yardtop"], "court_cistern": ["ashlar", "paving"], "court_lab": ["drywall", "paving"]}      # what a side is walled up with at its ends and outside, and the slabs on its parapet
## The ground beyond the walls: the earth past the slabs, and where it is raised for feet that do not reach down to it (Outskirts.ground).
const BEYOND := {"court_lab": {"earth": Color(0.47, 0.41, 0.33)}, "court_cistern": {"earth": Color(0.42, 0.40, 0.32)},
	"court_kiln": {"earth": Color(0.27, 0.27, 0.27), "tint": Color(0.56, 0.68, 0.70)}}
## What lies about, by kind (scatter.py): a surface of SURFACES, or "leaves" (the sheet scatter.png in env_foliage) with its shader parameters.
const SCATTER := {
	"tuft": ["leaves", {}], "weed": ["leaves", {}], "moss": ["leaves", {"tint": Color(0.80, 0.79, 0.70), "variety": 0.25, "variants": 2.0, "shine": 1.0}],
	"leaf": ["leaves", {"variety": 0.125, "loose": 1.0}], "flake": ["leaves", {"variety": 0.125, "loose": 0.7}],
	"chip": ["paving", {}], "shard": ["sherd", {}], "spill": ["slip", {}]}
const MOUTHS := 12                          # of kilns, as env_mouth ...
const DARK := 3                             # ... and fires whose light is missing, as env_common
const DARK_REACH := 4.2                     # m
const WIDE_SHADOW := [55.0, 105.0, 170.0]  # ... in the open land
const SHADOW_FAR := [42.0, 42.0, 42.0]      # metres, by quality tier; shorter would unshade the far side of the court
const SHADOW_ATLAS := [2048, 3072, 4096]

## Look preset; set before build().
var theme := "dusk"
var arena: ArenaMap
var sun: DirectionalLight3D
var env: WorldEnvironment

var _quality := 1
var _key := ""
var _mats := {}                 # this view's materials by surface name
var _rotor: Node3D
var _drift: Array[MultiMeshInstance3D] = []
var _flames: MultiMeshInstance3D
var _card_fire := PackedInt32Array()      # which fire of the arena each of its cards belongs to, -1: only there to be looked at
var _mouth_at := PackedVector4Array()     # what env_mouth knows of every mouth: x, z, how strongly it burns, how high ...
var _mouth_fire := PackedInt32Array()     # ... and whose it is
var _dark := {}                           # fire id -> how much of its light is missing (0..1)
var _dark_mine := {}                      # ... and whether it is a mouth of a kiln
var _scatter: Array[MultiMeshInstance3D] = []
var _laid: Resource              # where it all lies, kept in memory for as long as the court stands
var _full_leaves := {}           # trees as built, by mesh instance, while the lowest tier shows half their cards
var _wheel := false              # the rotor is a water wheel (turns about z) instead of a wind vane
var _look := {}                  # entry of LOOKS
var _covers: Array[AABB] = []   # the pieces that may fade
var _feet: MeshInstance3D       # what closes the feet that stay of them
var _cover_solid := PackedInt32Array()      # ... which solid each is,
var _gone := PackedFloat32Array()   # ... and how far each has
var ruins: RuinField = null      # the cover as it looks once it is hurt; null: nothing here breaks
var loose: LooseField = null     # jars, pots, lanterns: what falls, breaks and swings; null: a plain court
var _lamps_out := PackedVector4Array()   # lanterns that are out, as fire_dark (env_common)
var _sides: Array[CourtSide] = []        # the four sides of a dressed court
var _beyond: MeshInstance3D       # the ground out there, drawn while any side is down
var wild: WildView = null        # the open land (docs/OPEN_LAND.md); null: a court
var _priming := 0                # frames in which the sides still wear their fading materials, so that those are compiled behind the cover
var _cover_mats: Array[ShaderMaterial] = []      # the materials of those pieces, and what they were last told
var _sent_a := Vector4.ZERO
var _sent_b := Vector4.ZERO
static var _split := {}          # "<court>/<mesh>" -> [mesh without the cover, mesh of the cover]: cutting takes some ms, once a session
static var _litter := {}         # meshes of what lies about, by kind
static var _thinned := {}        # crowns with half the cards, by full mesh
static var _shaders := {}        # every shader used so far; keeps the tiers of this session compiled
static var current_light := "dusk"   # the theme of the court built last, for whoever stands in it (FighterView)
static var paving := {}          # the floor of the court built last, for GroundBreak: {material: ShaderMaterial, set: which flagstones (SURFACES)}
static var _veiled := false
static var _shadow_tier := -1    # the quality the engine's shadow settings were last set for


## Short fade-in over the very first court of a session: hides shaders still being compiled in the first frames. Covers the HUD as
## well, takes no input, and does not delay the game. (Cloud captures without GALLIVM_PERF=nopt also open sunless: docs/ENVIRONMENT.md.)
class Veil extends CanvasLayer:
	const HOLD_FRAMES := 6
	const HOLD := 0.45
	const FADE := 0.45
	var _t := 0.0
	var _f := 0.0
	var _n := 0
	var _r := ColorRect.new()

	func _init() -> void:
		name = "Veil"
		layer = 100      # over HUD and touch controls (70, 80), under the settings panel (120)
		process_mode = Node.PROCESS_MODE_ALWAYS
		_r.color = LaunchLoader.COLOR
		_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_r.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_r)

	func _process(dt: float) -> void:
		_n += 1
		dt = minf(dt, 0.1)       # a long first frame must not use up the hold or the fade
		if _n <= HOLD_FRAMES or _t < HOLD:
			_t += dt
			return
		_f += dt / FADE
		_r.color.a = 1.0 - smoothstep(0.0, 1.0, _f)
		if _f >= 1.0:
			queue_free()


func build(a: ArenaMap, quality: int = 1) -> void:
	arena = a
	if not THEMES.has(theme) or (theme == "night") != (a.id == "kiln"):      # the fire baked into one court is sunlight in the others
		theme = themes_for(a.id)[0]
	current_light = theme
	WorldForce.still()
	var key := "%s/%s" % [arena_signature(a), theme]
	if key != _key:
		_key = key
		_clear()
		_build_light()
		_build_sky()
		var nm: String = DRESSED.get(arena_signature(a), "")
		if a.open:
			_build_wild()
		elif nm != "" and ResourceLoader.exists(ENV_DIR + nm + ".glb"):
			_build_dressed(nm)
			_build_water(_tex(nm + "_walls"))
		else:
			_build_plain()
			_build_water()
		if wild == null:
			_build_life()
		_lend_look()
		if not _veiled and DisplayServer.get_name() != "headless" and not VfxPool.is_scripted():
			_veiled = true
			add_child(Veil.new())
	elif loose != null:
		loose.renew()      # the same court entered anew; the rounds of a duel do not come through here
	elif wild != null:
		remove_child(wild)
		wild.queue_free()
		_build_wild()      # a land nobody has touched yet
	set_quality(quality)


## 0 low, 1 medium, 2 high. Never touches geometry a player reads (walls, cover, telegraph surfaces).
func set_quality(q: int) -> void:
	_quality = clampi(q, 0, 2)
	if sun == null:
		return
	# Shadows stay on at every tier (they ground the fighters); only reach, splits and filtering change.
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = SHADOW_FAR[_quality]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if _quality == 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	if wild != null:
		sun.directional_shadow_max_distance = WIDE_SHADOW[_quality]
		sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][_quality]
		sun.directional_shadow_split_1 = [0.22, 0.16, 0.08][_quality]
		sun.directional_shadow_split_2 = 0.22
		sun.directional_shadow_split_3 = 0.50
		sun.directional_shadow_pancake_size = 60.0
		wild.set_quality(_quality)
	if _shadow_tier != _quality:      # said again, even with the same values, both throw every compiled pipeline away
		_shadow_tier = _quality
		RenderingServer.directional_shadow_atlas_set_size(SHADOW_ATLAS[_quality], true)
		# (the soft filters turn a few samples differently in every pixel: each edge becomes a comb of dots. One look between four texels does not.)
		RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD,
			RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW][_quality])
	for d in _drift:
		d.visible = _quality == 2 or (_quality == 1 and d.name != "Motes")
		if d.name == "Rain":           # the lowest tier keeps the fine rain
			d.visible = true
			d.multimesh.visible_instance_count = RAIN_SHOWN[_quality]
		elif d.name == "Splashes":
			d.multimesh.visible_instance_count = -1 if _quality == 2 else d.multimesh.instance_count / 2
	for s in _scatter:      # in random order, so half of them are spread as evenly
		s.multimesh.visible_instance_count = -1 if _quality >= 1 else s.multimesh.instance_count / 2
	if loose != null:
		loose.rolls = _quality > 0
	var felt := 3 if _quality == 0 else WorldForce.SLOTS
	WorldForce.look_at(felt, mini(2 + _quality, WorldForce.SLOTS))      # as env_water_core
	for k: String in ["cloth", "sail", "foliage", "leaf", "drift_Motes", "drift_Leaves", "drift_Sparks", "drift_Mist"] + _mats.keys().filter(func(k: String) -> bool: return k.contains("lantern")):
		_param(k, "pushes", felt)
	for m: ShaderMaterial in _mats.values():
		var tiers: Array = m.get_meta("tiers")
		var sh := _shader(tiers[mini(_quality, tiers.size() - 1)])
		if m.shader != sh:
			m.shader = sh
	var move := 1.0 if _quality >= 1 else 0.0
	_param("cloth", "sway", move)
	_param("foliage", "sway", move)
	_param("leaf", "sway", move)
	_param("sail", "sway", move)
	_thin_leaves()
	_param("flame", "motion", move)
	for s in _scatter:
		_param("scatter_" + String(s.name), "sway", move)
		_param("scatter_" + String(s.name), "pushes", felt)
	set_process((_quality >= 1 and _rotor != null) or not _covers.is_empty() or not _sides.is_empty())


## The lowest tier draws every other card of the trees, a half larger about its middle: the same cover, half the triangles.
func _thin_leaves() -> void:
	var court := get_node_or_null("Court")
	if court == null:
		return
	for c in court.get_children():
		var mi := c as MeshInstance3D
		if mi == null or not String(mi.name).ends_with("__leaf"):
			continue
		if _quality > 0:
			if _full_leaves.has(mi):
				mi.mesh = _full_leaves[mi]
				_full_leaves.erase(mi)
		elif not _full_leaves.has(mi):
			_full_leaves[mi] = mi.mesh
			if not _thinned.has(mi.mesh):
				_thinned[mi.mesh] = thin_cards(mi.mesh)
			mi.mesh = _thinned[mi.mesh]


## Cards are quads of their own (four corners, two triangles; UV2.y not below 0); everything else, bark, is kept as it is.
static func thin_cards(full: Mesh) -> ArrayMesh:
	var arr := full.surface_get_arrays(0)
	var at: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var how: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var out := PackedInt32Array()
	var i := 0
	var card := 0
	while i < idx.size():
		if how[idx[i]].y < 0.0 or i + 5 >= idx.size():
			out.append_array(idx.slice(i, i + 3))
			i += 3
			continue
		card += 1
		if card % 2 == 0:
			var four := {}
			var mid := Vector3.ZERO
			for j in 6:
				four[idx[i + j]] = true
				out.append(idx[i + j])
			for v: int in four:
				mid += at[v] / four.size()
			for v: int in four:
				at[v] = mid + (at[v] - mid) * 1.38
		i += 6
	arr[Mesh.ARRAY_VERTEX] = at
	arr[Mesh.ARRAY_INDEX] = out
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _process(dt: float) -> void:
	if not _covers.is_empty():
		_fade_covers(dt)
	if not _sides.is_empty():
		_sink_sides()
	if _rotor == null or _quality == 0:      # the engine switches processing back on when the node becomes ready
		return
	if _wheel:
		_rotor.rotate_z(-dt * 0.16)
	else:
		_rotor.rotate_y(dt * 0.55 * float(THEMES[theme].wind))


## Cover the lens looks over (CameraRig) gives way while it stands between the lens and the player.
func _fade_covers(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var rig := cam.get_parent() as CameraRig if cam != null else null
	var first := -1                  # the two that have gone furthest
	var second := -1
	for i in _covers.size():
		var want := 1.0 if rig != null and arena.solids[_cover_solid[i]].stage < 2 and rig.screens(_covers[i]) else 0.0      # one looks over a stump
		_gone[i] = move_toward(_gone[i], want, dt / (FADE_IN if want > _gone[i] else FADE_OUT))
		if _gone[i] > 0.0:
			if first < 0 or _gone[i] > _gone[first]:
				second = first
				first = i
			elif second < 0 or _gone[i] > _gone[second]:
				second = i
	var a := _fade_of(first)
	var b := _fade_of(second)
	if a == _sent_a and b == _sent_b:
		return
	_feet.visible = first >= 0
	var feet := Vector2(_foot_of(first), _foot_of(second))
	for m in _cover_mats:
		if a != _sent_a:
			m.set_shader_parameter(&"fade_a", a)
		if b != _sent_b:
			m.set_shader_parameter(&"fade_b", b)
		m.set_shader_parameter(&"fade_foot", feet)
	_sent_a = a
	_sent_b = b


# ---------------------------------------------------------------- the sides of the court

## One side of the court: what goes when the lens has to pass it. Its shadow, its light on the floor and its collision stay.
class CourtSide:
	var gone := 0.0
	var meshes: Array[MeshInstance3D] = []      # each with the material it wears while the side stands, and the one that can fade
	var plain: Array[Material] = []
	var fading: Array[ShaderMaterial] = []
	var hidden: Array[Node3D] = []      # leaves and banners, and what stands close behind the wall: gone from half way on
	var parapet: MeshInstance3D         # dressed stone over the footprint of the wall, drawn only while the side is down
	var ends: Array[MeshInstance3D] = []      # its two ends walled up, seen only while the side next to it is down: north or west, south or east

	func wear(fade: bool) -> void:
		for i in meshes.size():
			meshes[i].material_override = fading[i] if fade else plain[i]


## Sorts what the court is made of by the side it belongs to: the meshes of that side, what leans on it (wall pillars and what burns on
## them), what stands on top of it, and the strip behind it.
func _find_sides(nm: String, court: Node3D) -> void:
	var rig := CameraRig.new()      # it knows which solid stands against which wall
	rig.arena = arena
	var h := arena.half_size
	for i in SIDE_NAMES.size():
		if arena.solid_named(CameraRig.SIDES[i]).is_empty():
			_sides.clear()
			rig.free()
			return
		_sides.append(CourtSide.new())
	var all := court.get_children()
	var made: Array = WALL_OF.get(nm, WALL_OF.court_lab)
	for i in SIDE_NAMES.size():
		var side := _sides[i]
		var on: Array[AABB] = [_over(i, h - 0.5, h + WALL_THICK, 3.6, 8.0)]
		var st := {}
		var out := _over(i, h - 0.07, h + WALL_THICK, -PARAPET_DEEP, PARAPET)
		_add_box(st, made[1], Vector3(out.position.x, 0.03, out.position.z), out.end)
		for s: Dictionary in arena.solids:
			if rig.leans_on(s) == i:
				on.append(AABB(s.min, s.max - s.min))
				_add_box(st, made[1], Vector3(s.min.x - 0.05, 0.0, s.min.z - 0.05), Vector3(s.max.x + 0.05, PARAPET, s.max.z + 0.05))
		var there: Array[MeshInstance3D] = []
		for c in all:
			var mi := c as MeshInstance3D
			if mi == null:
				continue
			var part := String(mi.name).split("__")
			var surf := part[1] if part.size() > 1 else "dressed"
			if surf == "shadow":
				continue
			if part[0] == SIDE_NAMES[i]:
				_give(side, i, mi, surf)
			elif part[0] in ["court", "lights"] and surf not in ["floor", "paving", "lantern"]:
				var piece := _cut_side("%s/%s/%d" % [nm, mi.name, i], mi, on)
				if piece != null:
					_give(side, i, piece, surf)
			elif part[0] == "storm":      # what runs down this wall
				var falls := _cut_side("%s/%s/%d" % [nm, mi.name, i], mi, [_over(i, h - 0.6, h + WALL_THICK, -0.1, 8.0, -0.7)])
				if falls != null:
					_give(side, i, falls, "runoff")
			elif part[0] == "outside_" + SIDE_NAMES[i][0]:
				there.append(mi)
		_clear_strip("%s/%s" % [nm, SIDE_NAMES[i]], side, there, _over(i, h + STRIP.position.x, h + STRIP.end.x, STRIP.position.y, STRIP.end.y, STRIP.size.z))
		side.parapet = _box_mesh(st, made[1], "Parapet_" + SIDE_NAMES[i])
		var below := {}
		var back := _over(i, h, h + WALL_THICK - 0.06, -PARAPET_DEEP, 0.1, WALL_THICK - 0.06)
		_add_box(below, made[0], back.position, back.end)
		for s: Dictionary in arena.solids:      # what is built against the wall has no back of its own
			var reach := CameraRig.OUTWARD[i] * h
			if s.kind == "ledge" and s.max.y > PARAPET and maxf(reach.dot(s.min), reach.dot(s.max)) > h * (h - 0.05):
				var closed := AABB(s.min, s.max - s.min).intersection(_over(i, h - 0.14, h - 0.01, 0.0, 8.0, 0.0))
				if closed.has_volume():
					_add_box(below, made[0], closed.position, closed.end - Vector3(0.0, 0.05, 0.0))
		var foot := _box_mesh(below, made[0], "Foot")
		if not _mats.has("parapet"):      # no old water line and no growth on it: that would be measured from the floor of the court
			_mats["parapet"] = foot.material_override.duplicate()
			_param("parapet", "tide", -1.0)
			_param("parapet", "moss", 0.0)
		foot.material_override = _mats["parapet"]
		foot.visible = true
		side.parapet.add_child(foot)
		court.add_child(side.parapet)
		# the ends: north and south lie between x = -h and h, east and west between z = -h and h
		for k: float in [-1.0, 1.0]:
			var across := Vector3(CameraRig.OUTWARD[i].z, 0.0, CameraRig.OUTWARD[i].x).abs() * k * (h + 0.13)
			var from := CameraRig.OUTWARD[i] * (h + 0.10) + across - Vector3(0.09, 0.0, 0.09)
			var to := CameraRig.OUTWARD[i] * (h + WALL_THICK - 0.05) + across + Vector3(0.09, 3.36, 0.09)
			var wall := {}
			_add_box(wall, made[0], from.min(to), from.max(to))
			var end := _box_mesh(wall, made[0], "End_%s_%d" % [SIDE_NAMES[i], int(k > 0.0)])
			court.add_child(end)
			_give(side, i, end, made[0])
			side.ends.append(end)
		side.wear(true)
	rig.free()
	_build_beyond(nm, court)
	_prime(4)


## The ground out there, once a session for each court. It has no part in the light of the court and throws no shadow.
func _build_beyond(nm: String, court: Node3D) -> void:
	var own: Dictionary = BEYOND.get(nm, {})
	if not _split.has(nm + "/beyond"):
		var feet := {}
		for c in court.get_children():
			if c is MeshInstance3D and String(c.name).begins_with("outside_") and not String(c.name).get_slice("__", 1) in SOFT:
				for mi: MeshInstance3D in [c] + c.get_children():
					Outskirts.feet_of(mi.mesh, feet)
		_split[nm + "/beyond"] = Outskirts.ground(feet, own.get("mounds", []))
	var paved: Array = _look.get("paving", ["flagstone", PAVING])
	var t: Dictionary = THEMES[theme]
	_beyond = MeshInstance3D.new()
	_beyond.name = "Beyond"
	_beyond.mesh = _split[nm + "/beyond"]
	_beyond.material_override = _shader_mat("beyond", "beyond", {"color_tex": _tex(paved[0] + "_color"), "grunge_tex": _tex("grunge"), "tint": own.get("tint", (paved[1].tint as Color).darkened(0.1)),
		"earth": _lin(own.get("earth", Color(0.45, 0.40, 0.33))), "vista_tex": _tex(t.vista), "vista_tint": Vector3.ONE * float(t.vista_gain)})
	_beyond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beyond.visible = false
	court.add_child(_beyond)


## For `frames` frames everything that only shows while a side is down is drawn as well, wherever the lens looks: its pipelines are compiled behind
## the cover of the first frames and not in the middle of a duel. 0: that is over.
func _prime(frames: int) -> void:
	_priming = frames
	var all := AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0) if frames > 0 else AABB()
	for s in _sides:
		s.wear(frames > 0 or s.gone > 0.0)
		for mi: MeshInstance3D in s.meshes + s.ends + [s.parapet, s.parapet.get_node("Foot")]:
			mi.custom_aabb = all
		s.parapet.visible = frames > 0 or s.gone > 0.0
	_beyond.custom_aabb = all
	_show_ends(frames > 0)
	if ruins != null:
		ruins.prime(frames > 0)
	if loose != null:
		loose.prime(frames > 0)


## What is seen of the ends of the sides, and of the ground beyond: those of north and south when west (0) or east (1) is down, those of the other
## two beside north or south.
func _show_ends(all: bool = false) -> void:
	_beyond.visible = all
	for i in _sides.size():
		_beyond.visible = _beyond.visible or _sides[i].gone > 0.0
		_sides[i].ends[0].visible = all or _sides[3 if i % 2 == 0 else 0].gone > 0.0
		_sides[i].ends[1].visible = all or _sides[1 if i % 2 == 0 else 2].gone > 0.0


## Takes what stands in the way of the lens out of the meshes beyond a side: whole things, never pieces of them.
func _clear_strip(key: String, side: CourtSide, there: Array[MeshInstance3D], strip: AABB) -> void:
	if not _split.has(key):
		var meshes: Array[Mesh] = []
		var leaves: Array[bool] = []
		var at := PackedInt32Array()
		for k in there.size():
			if there[k].get_aabb().intersects(strip.grow(3.0)):
				at.append(k)
				meshes.append(there[k].mesh)
				leaves.append(String(there[k].name).get_slice("__", 1) == "leaf")
		var found := {}      # which mesh -> [what stays of it, what goes]; null: nothing stays
		var parts := Outskirts.in_the_way(meshes, leaves, strip)
		for k in at.size():
			var stay: PackedInt32Array = parts[k][0]
			var go: PackedInt32Array = parts[k][1]
			if go.is_empty():
				continue
			var arr := meshes[k].surface_get_arrays(0)
			var flags := (meshes[k] as ArrayMesh).surface_get_format(0) & (Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			found[at[k]] = [null, null] if stay.is_empty() else [_with_indices(arr, stay, flags), _with_indices(arr, go, flags)]
		_split[key] = found
	for k: int in _split[key]:
		side.hidden.append(_part_of(there[k], _split[key][k]))


## The room over and behind the wall of side `i`, from `near` to `far` metres out, past the corners.
func _over(i: int, near: float, far: float, low: float, high: float, past: float = WALL_THICK) -> AABB:
	var out := CameraRig.OUTWARD[i]
	var along := Vector3(absf(out.z), 0.0, absf(out.x)) * (arena.half_size + past)
	var a := out * near - along
	var b := out * far + along
	return AABB(Vector3(minf(a.x, b.x), low, minf(a.z, b.z)), Vector3(absf(a.x - b.x), high - low, absf(a.z - b.z)))


func _box_mesh(st: Dictionary, surf: String, nm: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	(st[surf] as SurfaceTool).generate_tangents()
	mi.mesh = (st[surf] as SurfaceTool).commit()
	mi.material_override = _surface(surf)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return mi


## `mi` goes with side `i`.
func _give(side: CourtSide, i: int, mi: MeshInstance3D, surf: String) -> void:
	var plain := mi.material_override as ShaderMaterial
	var kind := surf if SHADERS.has(surf + "_fade") else String((SURFACES.get(surf, SURFACES["dressed"]) as Array)[0])
	if surf in SOFT or not SHADERS.has(kind + "_fade"):
		side.hidden.append(mi)
		return
	var key := "side_%s_%s" % [SIDE_NAMES[i], surf]
	if not _mats.has(key):
		var m := plain.duplicate() as ShaderMaterial
		var tiers: Array = SHADERS[kind + "_fade"][0]
		m.set_meta("tiers", tiers)
		m.shader = _shader(tiers[mini(_quality, tiers.size() - 1)])
		_mats[key] = m
	side.meshes.append(mi)
	side.plain.append(plain)
	side.fading.append(_mats[key])


## Takes the triangles in `boxes` out of a merged mesh and gives them a node of their own; null: there are none.
func _cut_side(key: String, mi: MeshInstance3D, boxes: Array[AABB]) -> MeshInstance3D:
	if not _split.has(key):
		_split[key] = _cut(mi.mesh as ArrayMesh, boxes)
	return null if (_split[key] as Array).is_empty() else _part_of(mi, _split[key])


## `mi` keeps the first of two meshes, a node of its own gets the second; [null, null]: all of `mi` goes.
func _part_of(mi: MeshInstance3D, cut: Array) -> MeshInstance3D:
	if cut[0] == null:
		return mi
	mi.mesh = cut[0]
	var c := MeshInstance3D.new()
	c.name = String(mi.name) + "_part"
	c.mesh = cut[1]
	c.material_override = mi.material_override
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.extra_cull_margin = mi.extra_cull_margin
	mi.add_child(c)
	return c


## The sides sink and rise as the camera says; while another lens looks (the title, a fixed one of the capture tools) they all stand.
func _sink_sides() -> void:
	if _priming > 0:
		_priming -= 1
		if _priming == 0:
			_prime(0)
	var cam := get_viewport().get_camera_3d()
	var rig := cam.get_parent() as CameraRig if cam != null else null
	if rig != null and (rig.arena != arena or cam.global_position.distance_to(rig.view.origin) > 0.6):
		rig = null
	var changed := false
	for i in _sides.size():
		var gone := rig.side_gone[i] if rig != null else 0.0
		var side := _sides[i]
		if gone == side.gone:
			continue
		changed = true
		if (gone > 0.0) != (side.gone > 0.0):
			if _priming == 0:
				side.wear(gone > 0.0)
			side.parapet.visible = gone > 0.0 or _priming > 0
		if loose != null and (gone >= 0.5) != (side.gone >= 0.5):
			loose.sunk(i, gone >= 0.5)
		side.gone = gone
		for n in side.hidden:
			n.visible = gone < 0.5
		var v := Vector4(0.0, 0.0, 1e4, smoothstep(0.0, 1.0, gone))
		for m in side.fading:
			m.set_shader_parameter(&"fade_a", v)
	if not changed:
		return
	_show_ends(_priming > 0)
	_param("flame", "sunk", Vector4(_sides[0].gone, _sides[1].gone, _sides[2].gone, _sides[3].gone))


## Where piece `i` of the cover stands and how far it has gone, as env_fade.gdshaderinc wants it.
func _fade_of(i: int) -> Vector4:
	if i < 0:
		return Vector4.ZERO
	var box := _covers[i]
	var c := box.get_center()
	return Vector4(c.x, c.z, Vector2(box.size.x, box.size.z).length() * 0.5 + 0.2, smoothstep(0.0, 1.0, _gone[i]))


## The height of the floor piece `i` stands on: over that its foot stays in sight.
func _foot_of(i: int) -> float:
	if i < 0:
		return 0.0
	var c := _covers[i].get_center()
	return arena.ground_height(c.x, c.z, 0.0)


## The lights (THEMES) that suit a court, the usual one first; build() falls back to that one.
static func themes_for(arena_id: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(LIGHTS.get(arena_id, ["dusk"]))
	return out


## Hash of everything the dressed mesh depends on; a changed ArenaMap falls back to plain boxes instead of lying about cover.
static func arena_signature(a: ArenaMap) -> String:
	var s := "%.2f|%s|%s|%.2f|%.2f|%s|%s|%.2f" % [a.half_size, a.pool_min, a.pool_max, a.pool_floor, a.pool_level, a.metal_min, a.metal_max, a.metal_top]
	for b in a.solids:
		s += "|%s:%s:%s:%s" % [b.name, b.kind, b.min, b.max]
	return s.md5_text().substr(0, 8)


# ---------------------------------------------------------------- resources

static func _tex(nm: String) -> Texture2D:
	return load(TEX_DIR + nm + ".png") as Texture2D


static func _shader(nm: String) -> Shader:
	if not _shaders.has(nm):
		_shaders[nm] = load(SHADER_DIR + nm + ".gdshader")
	return _shaders[nm]


static func _lin(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)


## A shader material of one kind (SHADERS) with the theme's shared light terms already set.
## A material in the light of this court for something that is put into it (FindsView).
func material_for(key: String, kind: String, params: Dictionary = {}) -> ShaderMaterial:
	return _shader_mat(key, kind, params)


func _shader_mat(key: String, kind: String, params: Dictionary = {}) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	var t: Dictionary = THEMES[theme]
	var m := ShaderMaterial.new()
	var tiers: Array = SHADERS[kind][0]
	m.set_meta("tiers", tiers)
	m.shader = _shader(tiers[mini(_quality, tiers.size() - 1)])
	m.render_priority = SHADERS[kind][1]
	var fog := _lin(t.fog_color)
	var shared := {"bounce_color": t.bounce, "shadow_fill": t.shadow_fill, "haze": t.haze, "lamp_spread": t.lamp_spread,
		"lamp_color": (t.lamp as Vector3) * float(t.lamp_power), "amb_c": t.amb[0], "amb_x": t.amb[1], "amb_y": t.amb[2], "amb_z": t.amb[3],
		"fog": Vector4(fog.x, fog.y, fog.z, t.fog_density), "fog_glow": _lin(t.sun_color) * float(t.sun_energy) * float(t.fog_sun),
		"sun_dir": (t.sun_dir as Vector3).normalized(), "wetness": t.wetness, "wet_sky": t.mid, "wet_cloud": t.cloud_lit}
	shared.merge(_look.get(kind.trim_suffix("_wet").trim_suffix("_fade"), {}), true)
	shared.merge(params, true)
	shared.merge(_look.get("@" + key.trim_prefix("cover_"), {}), true)
	shared.merge(_look.get("@" + key, {}), true)
	for k: String in shared:
		m.set_shader_parameter(k, shared[k])
	if kind.trim_suffix("_wet").trim_suffix("_fade") in ["floor", "stone"]:
		m.set_meta("firelit", true)
	_mats[key] = m
	if key.begins_with("cover_"):
		_cover_mats.append(m)
	return m


func _sky_params() -> Dictionary:
	var t: Dictionary = THEMES[theme]
	return {"sky_zenith": t.zenith, "sky_mid": t.mid, "sky_horizon": t.horizon, "sun_glow": t.glow, "sun_dir": (t.sun_dir as Vector3).normalized(),
		"cloud_lit": t.cloud_lit, "cloud_shade": t.cloud_shade, "cloud_cover": t.cloud_cover, "sun_disc": t.sun_disc, "cloud_tex": _tex("clouds")}


func _param(key: String, nm: String, v: Variant) -> void:
	if _mats.has(key):
		(_mats[key] as ShaderMaterial).set_shader_parameter(nm, v)


## Material for a surface of the dressed mesh (or of the plain boxes); `cover`: on free-standing cover, which may fade.
func _surface(nm: String, cover: bool = false) -> Material:
	var t: Dictionary = THEMES[theme]
	match nm:
		"floor":
			var own: Array = _look.get("paving", ["flagstone", PAVING])
			var fp := {"color_tex": _tex(own[0] + "_color"), "detail_tex": _tex(own[0] + "_detail"), "baked": 0.0}
			fp.merge(own[1])
			if float(t.wetness) > 0.0:
				fp.merge(WET_PAVING)
			paving = {"material": _shader_mat("floor", "floor_wet" if float(t.wetness) > 0.0 else "floor", fp), "set": own[0]}
			return paving.material
		"basin":
			return _shader_mat("basin", "basin", {"color_tex": _tex("basin_color"), "ripple_tex": _tex("water_ripple"), "water_level": arena.pool_level,
				"caustic_color": t.caustic})
		"grate":
			return _shader_mat("grate", "grate", {"color_tex": _tex("bronze_color"), "ripple_tex": _tex("water_ripple"),
				"water_drop": arena.metal_top - arena.pool_level, "water_glow": (t.water as Vector3) * 0.9})
		"runoff":      # rain running off the copings: thin and grey, or a row of bright bars stands behind the fighters
			return _shader_mat("runoff", "flow", {"ripple_tex": _tex("water_ripple"), "grunge_tex": _tex("grunge"), "light": (t.cloud_lit as Vector3) * 0.42, "deep": (t.mid as Vector3) * 0.16, "speed": 1.6, "shed": 1.0, "lip": (t.mid as Vector3) * 0.30})
		"flow":
			return _shader_mat("flow", "flow", {"ripple_tex": _tex("water_ripple"), "grunge_tex": _tex("grunge"), "light": t.get("running", (t.cloud_lit as Vector3) * 0.75), "deep": (t.water as Vector3) * 1.4})
		"cloth", "sail":
			return _shader_mat(nm, "cloth", {"albedo_tex": _tex("cloth_albedo"), "wind": t.wind, "far": float(nm == "sail"), "key_b": float(theme in KEY_B)})
		"town":
			return _shader_mat("town", "far", {"sheet_tex": _tex("far_town"), "key_b": float(theme in KEY_B), "fire": float(theme == "night"), "windows": TOWN_LAMPS[theme]})
		"foliage", "leaf":      # shrubs and creepers in the walls; trees beyond them, whose light is baked their own way (build_far.py) and who are paler
			return _shader_mat(nm, "foliage", {"albedo_tex": _tex("foliage"), "packed": 1.0, "wind": t.wind, "through": t.through, "far": float(nm == "leaf"),
				"tint": Color(1.26, 1.20, 1.12) if nm == "leaf" else Color(1, 1, 1), "key_b": float(theme in KEY_B)})
		"pane":      # lit windows and chimney mouths beyond the walls: deep amber, never white
			return _shader_mat("pane", "lamp", {"power": 0.95, "pale": 0.0, "lamp_color": Vector3(1.0, 0.34, 0.055)})
		"lamp":
			return _shader_mat("lamp", "lamp", {"power": t.get("panes", clampf(sqrt(float(t.lamp_power)), 0.95, 1.1)), "pale": 0.35 if theme != "night" else 0.08})
		"mouth":
			for f in arena.fires:
				for m: Vector3 in f.mouths:
					if _mouth_at.size() < MOUTHS:
						_mouth_at.append(Vector4(m.x, m.z, 1.0, 1.0))
						_mouth_fire.append(int(f.id))
			_mouth_at.resize(MOUTHS)
			return _shader_mat("mouth", "mouth", {"grunge_tex": _tex("grunge"), "mouth_at": _mouth_at, "mouths": _mouth_fire.size()})
	var s: Array = SURFACES.get(nm, SURFACES["dressed"])
	var p := {"color_tex": _tex(s[1] + "_color"), "detail_tex": _tex(s[1] + "_detail"), "tile_m": s[2]}
	if s[0] == "stone":
		p["grunge_tex"] = _tex("grunge")
		if arena.pool_max.x - arena.pool_min.x > 0.1:
			p["basin_rect"] = Vector4(arena.pool_min.x, arena.pool_min.y, arena.pool_max.x, arena.pool_max.y)
	p.merge(s[3])
	return _shader_mat("cover_" + nm, s[0] + "_fade", p) if cover else _shader_mat(nm, s[0], p)


# ---------------------------------------------------------------- light and sky

func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_mats.clear()
	_drift.clear()
	_scatter.clear()
	_laid = null
	_covers.clear()
	_cover_solid.clear()
	_gone.clear()
	ruins = null
	loose = null
	_lamps_out.clear()
	_dark_mine.clear()
	_sides.clear()
	_beyond = null
	_cover_mats.clear()
	_sent_a = Vector4.ZERO
	_sent_b = Vector4.ZERO
	wild = null
	_rotor = null
	_full_leaves.clear()
	_flames = null
	_card_fire.clear()
	_mouth_at.clear()
	_mouth_fire.clear()
	_dark.clear()
	_wheel = false
	_look = {}


## What the effects lying in this court take from it: mirrored sky and walls, the light from everywhere, the tint of rock and rubble.
func _lend_look() -> void:
	var t: Dictionary = THEMES[theme]
	var rock: Array = ROCK.get(arena.id, ROCK.lab)
	VfxMaterials.set_court({"sky_top": t.zenith, "sky_mid": t.mid, "sky_low": t.horizon, "fill": (t.amb as Array)[0], "mirror": t.get("mirror", 1.0),
		"tint": rock[0], "ground_tint": rock[1], "wall_c": Vector3(0.30, 0.20, 0.15) if arena.id == "kiln" else Vector3(0.45, 0.37, 0.27)})


## The open land instead of a court: everything in it takes its light from the same theme, only the air is that of a wide country.
func _build_wild() -> void:
	var t: Dictionary = THEMES[theme]
	var shared := _sky_params()
	var near: Vector4 = t.haze
	shared.merge({"bounce_color": t.bounce, "shadow_fill": t.shadow_fill, "amb_c": t.amb[0], "amb_x": t.amb[1], "amb_y": t.amb[2], "amb_z": t.amb[3],
		"air": t.get("wide_air", Vector4(0.00042, 0.0011, 26.0, 0.92)), "near_air": Vector3(near.x, near.y, near.z)}, true)
	wild = WildView.new()
	wild.name = "Wild"
	add_child(wild)
	wild.env = env.environment
	env.environment.fog_density = float(t.fog_density) * 0.22      # for what is not the land itself: fighters, effects
	wild.setup(arena as WildMap, t, shared, _quality)


func _build_light() -> void:
	var t: Dictionary = THEMES[theme]
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.basis = Basis.looking_at(-(t.sun_dir as Vector3).normalized(), Vector3.UP)
	sun.light_color = t.sun_color
	sun.light_energy = t.sun_energy
	sun.light_angular_distance = 0.0
	sun.light_specular = 0.7
	sun.shadow_blur = 0.5 + 0.2 * float(t.sun_size)      # about two texels: more only spreads the filter's dither
	sun.shadow_bias = 0.035
	sun.shadow_normal_bias = 1.2
	sun.shadow_opacity = t.shadows
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.86
	sun.directional_shadow_pancake_size = 12.0
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)


func _build_sky() -> void:
	var t: Dictionary = THEMES[theme]
	env = WorldEnvironment.new()
	env.name = "WorldEnv"
	var e := Environment.new()
	# The sky resource only feeds ambient light and reflections (baked once); the dome below is what the camera sees.
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load(SHADER_DIR + "env_sky.gdshader")
	var sp := _sky_params()
	for k: String in sp:
		sm.set_shader_parameter(k, sp[k])
	sm.set_shader_parameter("ground_near", t.ground_near)
	sm.set_shader_parameter("ground_far", t.ground_far)
	sm.set_shader_parameter("fires", t.get("fires", Vector3.ZERO))
	sm.set_shader_parameter("rim", t.get("rim", Vector3.ZERO))
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME   # fast filter, runs once: the shader has no TIME
	e.sky = sky
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color((t.horizon as Vector3).x, (t.horizon as Vector3).y, (t.horizon as Vector3).z).linear_to_srgb()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = t.ambient
	# part of the fill is one neutral colour, so shaded walls and shaded floor share a hue
	e.ambient_light_color = t.ambient_tint
	e.ambient_light_sky_contribution = t.sky_share
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = t.exposure
	e.tonemap_agx_contrast = t.contrast
	e.glow_enabled = _quality >= 1
	var bloom: Vector3 = t.get("bloom", Vector3(1.15, 0.4, 1.0))      # threshold, intensity, strength
	e.glow_hdr_threshold = bloom.x
	e.glow_intensity = bloom.y
	e.glow_strength = bloom.z
	e.glow_bloom = 0.03
	e.fog_enabled = true
	e.fog_light_color = t.fog_color
	e.fog_light_energy = 1.0
	e.fog_sun_scatter = t.fog_sun
	e.fog_density = t.fog_density
	e.fog_sky_affect = 0.0
	e.adjustment_enabled = true
	e.adjustment_saturation = t.saturation
	e.adjustment_color_correction = load(TEX_DIR + "grade_%s.png" % theme) as Texture3D      # tools/textures/build_grades.py; the interface is drawn after it
	env.environment = e
	add_child(env)

	var dome := MeshInstance3D.new()
	dome.name = "SkyDome"
	dome.mesh = _dome_mesh()
	sp["vista_tex"] = _tex(t.vista)
	sp["vista_lat"] = VISTA_LAT
	sp["vista_tint"] = Vector3.ONE * float(t.vista_gain)
	sp["far_glow"] = t.get("far_glow", Vector3.ZERO)
	sp["rain_air"] = (t.horizon as Vector3) * 0.42
	var moon: Vector4 = t.get("moon", Vector4.ZERO)
	var at := Vector3(moon.x, moon.y, moon.z).normalized()
	sp["moon"] = Vector4(at.x, at.y, at.z, moon.w)
	sp["stars"] = t.get("stars", 0.0)
	dome.material_override = _shader_mat("sky", "sky", sp)
	dome.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)


## Unit sphere whose U runs with the azimuth (north in the middle, east at 0.75), matching the rendered backdrop.
static func _dome_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var lats := [-90.0, -30.0, -8.0, 0.0, 6.0, 14.0, 26.0, 42.0, 62.0, 90.0]
	var n := 48
	for la: float in lats:
		for i in n + 1:
			var u := float(i) / n
			var az := (u - 0.5) * TAU
			var y := deg_to_rad(la)
			v.append(Vector3(sin(az) * cos(y), sin(y), -cos(az) * cos(y)))
			uv.append(Vector2(u, 0.0))
	for j in lats.size() - 1:
		for i in n:
			var a := j * (n + 1) + i
			ix.append_array(PackedInt32Array([a, a + 1, a + n + 2, a, a + n + 2, a + n + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# ---------------------------------------------------------------- court

func _build_dressed(nm: String) -> void:
	_look = LOOKS.get(nm, {})
	var court: Node3D = (load(ENV_DIR + nm + ".glb") as PackedScene).instantiate()
	court.name = "Court"
	add_child(court)
	_find_covers()
	var beyond := ENV_DIR + nm.replace("court_", "far_") + ".glb"
	if ResourceLoader.exists(beyond):      # the town and its trees (build_far.py); what runs off the copings only while it rains
		var far: Node3D = (load(beyond) as PackedScene).instantiate()
		for c in far.get_children():
			far.remove_child(c)
			if String(c.name).begins_with("storm__") and theme != "storm":
				c.free()
				continue
			c.owner = null
			court.add_child(c)
		far.free()
	var spots: Array[Node3D] = []
	for c in court.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var part := String(mi.name).split("__")
			var surf := part[1] if part.size() > 1 else "dressed"
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if surf == "shadow":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				continue
			mi.material_override = _loose_mat(part[0], surf) if surf in ["loose", "lantern"] else _surface("runoff" if part[0] == "storm" else surf)
			if part[0] == "storm":
				mi.mesh = _with_gutters(nm, mi.mesh as ArrayMesh)
			if part[0] == "court" and surf != "paving" and SURFACES.has(surf) and not _covers.is_empty():
				_cut_covers(nm, mi, surf)
			if surf in ["cloth", "sail", "foliage", "leaf"]:
				mi.extra_cull_margin = 1.0      # wind and pushes (WorldForce)
		elif String(c.name).begins_with("mark_"):
			spots.append(c)
	_close_feet(nm, court)
	for map: String in ["light", "tone", "inlay", "walls"]:
		_param("floor", map + "_tex", _tex(nm + "_" + map))
	_param("floor", "baked", 1.0)
	var fires: Array[Node3D] = []
	var stacks: Array[Node3D] = []
	var perches: Array[Node3D] = []
	for s in spots:
		if String(s.name).contains("flame"):
			fires.append(s)
		elif String(s.name).contains("smoke"):
			stacks.append(s)
		elif String(s.name).contains("perch"):
			perches.append(s)
		elif String(s.name).contains("rotor") or String(s.name).contains("noria"):
			_wheel = String(s.name).contains("noria")
			_rotor = Node3D.new()
			_rotor.name = "Rotor"
			_rotor.position = s.position
			court.add_child(_rotor)
	if _rotor:
		for c in court.get_children():
			if String(c.name).begins_with("rotor__"):
				court.remove_child(c)
				c.owner = null
				_rotor.add_child(c)
	_lay_ruins(nm, court)
	_find_sides(nm, court)
	_lay_loose(nm, court)
	_build_scatter(nm)
	_build_flames(fires)
	_build_smoke(stacks)
	_build_birds(perches)


func _find_covers() -> void:
	for i in arena.solids.size():
		var s := arena.solids[i]
		if CameraRig.is_low_cover(s) and float(s.max.y) > FADE_FROM:
			_covers.append(AABB(s.min, s.max - s.min))
			_cover_solid.append(i)
	_gone.resize(_covers.size())


## The same cover in the parts it breaks into (RuinField): ready, but not drawn before somebody hurts it. tools/blender_env/ruins.py makes the file
## from the very triangles that _cut_covers finds.
func _lay_ruins(nm: String, court: Node3D) -> void:
	var file := ENV_DIR + nm.replace("court_", "ruins_") + ".res"
	if arena.cover.is_empty() or not ResourceLoader.exists(file):
		return
	var mesh := load(file) as ArrayMesh
	if mesh.get_meta("ruin").signature != arena_signature(arena):
		push_warning("%s is of another court: tools/blender_env/ruins.py" % file)
		return
	var whole: Array[MeshInstance3D] = []
	var mats := {}
	for i in mesh.get_surface_count():
		var surf := mesh.surface_get_name(i)
		var node := court.find_child("cover__" + surf, true, false) as MeshInstance3D
		var n := node if node != null else court.get_node("court__" + surf) as MeshInstance3D
		whole.append(n)
		mats[surf] = _ruined(surf, n.material_override as ShaderMaterial)
	var shade := court.get_node_or_null("shadow__shadow") as MeshInstance3D
	var rest: Mesh = null
	if shade != null:
		var key := nm + "/shadow"
		if not _split.has(key):
			var boxes: Array[AABB] = []
			for i in arena.cover:
				boxes.append(AABB(arena.solids[i].min, arena.solids[i].max - arena.solids[i].min))
			_split[key] = _cut(shade.mesh as ArrayMesh, boxes)
		rest = _split[key][0] if not (_split[key] as Array).is_empty() else null
	ruins = RuinField.new()
	ruins.lay(mesh, arena, whole, mats, shade, rest)
	court.add_child(ruins)


## What can fall, break and swing (tools/blender_env/loose.py, LooseField): a material for each side, because each keeps the places of its own things.
func _loose_mat(side: String, surf: String) -> ShaderMaterial:
	var t: Dictionary = THEMES[theme]
	var p: Dictionary = {}
	if surf == "loose":
		var tints := PackedVector4Array()
		for skin: String in ["clay", "glaze", "wood", "oak"]:
			var s: Dictionary = SURFACES[skin][3]
			var c: Color = _look.get("@" + skin, {}).get("tint", s.get("tint", Color.WHITE))
			var l := c.srgb_to_linear()
			tints.append(Vector4(l.r, l.g, l.b, s.tone_range))
		tints.append(Vector4(0.36, 0.34, 0.31, 0.2))      # ash and grain
		p = {"color_tex": _tex("dressed_color"), "detail_tex": _tex("dressed_detail"), "wood_tex": _tex("wood_color"), "wood_detail_tex": _tex("wood_detail"), "grunge_tex": _tex("grunge"),
			"tile_m": 2.0, "tide": -1.0, "moss": 0.0, "tone_range": 0.0, "streaks": 0.15, "relief": 0.6, "skin_tint": tints}
	else:
		var b: Array = SURFACES["bronze"]
		p = {"color_tex": _tex(b[1] + "_color"), "detail_tex": _tex(b[1] + "_detail"), "tile_m": b[2],
			"pane_power": t.get("panes", clampf(sqrt(float(t.lamp_power)), 0.95, 1.1)), "pale": 0.35 if theme != "night" else 0.08,
			"wind": 0.012 * float(t.wind) if theme != "storm" else 0.11, "calm": 0.3 if GameSettings.current().reduced_motion else 1.0}
		p.merge(b[3])
	var m := _shader_mat("%s_%s" % [surf, side], surf, p)
	m.set_meta("firelit", true)
	return m


## Reduced motion, whenever it is switched.
func calm(on: bool) -> void:
	for k: String in _mats:
		if k.contains("lantern"):
			(_mats[k] as ShaderMaterial).set_shader_parameter(&"calm", 0.3 if on else 1.0)


func _lay_loose(nm: String, court: Node3D) -> void:
	var file := ENV_DIR + nm + "_loose.tres"
	if not ResourceLoader.exists(file):
		return
	var mats := []
	var lamp_mats := []
	for side: String in SIDE_NAMES + ["lights"]:
		if side != "lights":
			mats.append([_mats.get("loose_" + side), _mats.get("side_%s_loose" % side)].filter(func(m: Variant) -> bool: return m != null))
		lamp_mats.append([_mats.get("lantern_" + side), _mats.get("side_%s_lantern" % side)].filter(func(m: Variant) -> bool: return m != null))
	loose = LooseField.new()
	loose.lay(load(file), arena, mats, lamp_mats, _scatter_mesh("shard"), _loose_mat("shards", "loose"), _tex("grunge"))
	loose.rolls = _quality > 0
	loose.dimmed = func(told: PackedVector4Array) -> void:
		_lamps_out = told
		_tell_dark()
	court.add_child(loose)
	loose.prime(_priming > 0)


## The material of a surface of the cover for its parts: the same numbers, another vertex step.
func _ruined(surf: String, of: ShaderMaterial) -> ShaderMaterial:
	var kind: String = SURFACES.get(surf, SURFACES["dressed"])[0]
	var m := _shader_mat("cover_ruin_" + surf, kind + "_ruin")
	for u: Dictionary in _shader(SHADERS[kind + "_ruin"][0][-1]).get_shader_uniform_list():      # (the best tier knows them all)
		var v: Variant = of.get_shader_parameter(u.name)
		if v != null and not String(u.name).begins_with("fade_"):
			m.set_shader_parameter(u.name, v)
	if of.has_meta("firelit"):
		m.set_meta("firelit", true)
	return m


## Gives the free-standing cover in a merged court mesh a mesh (one for all pieces) and a material of its own.
func _cut_covers(court_nm: String, mi: MeshInstance3D, surf: String) -> void:
	var key := court_nm + "/" + String(mi.name)
	if not _split.has(key):
		_split[key] = _cut(mi.mesh as ArrayMesh, _covers)
	var cut: Array = _split[key]
	if cut.is_empty():
		return
	if cut[0] == null:      # nothing else in the court is made of it
		mi.material_override = _surface(surf, true)
		return
	mi.mesh = cut[0]
	var c := MeshInstance3D.new()
	c.name = "cover__" + surf
	c.mesh = cut[1]
	c.material_override = _surface(surf, true)
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(c)


## Closes the feet that stay of cover which gives way (env_fade.gdshaderinc) with a slab: else one looks into a hollow, down to the black floor below
## the stone. A fan from the middle of a piece to every edge in which its faces cross that height.
func _close_feet(nm: String, court: Node3D) -> void:
	if _covers.is_empty():
		return
	if not _split.has(nm + "/feet"):
		var boxes: Array[AABB] = []
		var mids := PackedVector3Array()
		for i in _covers.size():
			boxes.append(_covers[i].grow(0.1))
			mids.append(_covers[i].get_center())
			mids[i].y = _foot_of(i) + FOOT
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi: MeshInstance3D in court.find_children("*", "MeshInstance3D", true, false):
			if not _cover_mats.has(mi.material_override):
				continue
			var faces := (mi.mesh as ArrayMesh).get_faces()
			for t in range(0, faces.size(), 3):
				var low := minf(faces[t].y, minf(faces[t + 1].y, faces[t + 2].y))
				var high := maxf(faces[t].y, maxf(faces[t + 1].y, faces[t + 2].y))
				if high < FOOT or low > FOOT + Sim.STEP_HEIGHT:
					continue
				for i in _covers.size():
					var mid := mids[i]
					if high < mid.y or low > mid.y or not boxes[i].has_point(faces[t]):
						continue
					var edge := _crossing(faces[t], faces[t + 1], faces[t + 2], mid.y)
					if edge.size() < 2:
						continue
					if (edge[1] - mid).cross(edge[0] - mid).y < 0.0:
						edge.reverse()
					for p: Vector3 in [mid, edge[0], edge[1]]:
						st.set_normal(Vector3.UP)
						st.set_color(Color(1.0, 0.12, 0.0, 0.5))      # as _add_box
						st.set_uv(Vector2(p.x, p.z))
						st.set_uv2(Vector2.ZERO)
						st.add_vertex(p)
		st.generate_tangents()
		_split[nm + "/feet"] = st.commit()
	_feet = MeshInstance3D.new()
	_feet.name = "Feet"
	_feet.mesh = _split[nm + "/feet"]
	_feet.material_override = _surface((WALL_OF.get(nm, WALL_OF.court_lab) as Array)[1])
	_feet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_feet.visible = false
	court.add_child(_feet)


## Where a face crosses the height `y`: two points, or none.
static func _crossing(a: Vector3, b: Vector3, c: Vector3, y: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for e: Array in [[a, b], [b, c], [c, a]]:
		var from: Vector3 = e[0]
		var to: Vector3 = e[1]
		if (from.y < y) != (to.y < y):
			out.append(from.lerp(to, (y - from.y) / (to.y - from.y)))
	return out


## [the mesh without the triangles that lie in one of the boxes, a mesh of those], or [] if there are none. Paving relief stays.
static func _cut(mesh: ArrayMesh, boxes: Array[AABB]) -> Array:
	var grown: Array[AABB] = []
	var bounds := mesh.get_aabb()
	for b in boxes:
		var g := AABB(b.position - Vector3(0.2, -0.03, 0.2), b.size + Vector3(0.4, 0.2, 0.4))
		if bounds.intersects(g):
			grown.append(g)
	if grown.is_empty():
		return []
	var arr := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var in_box := PackedByteArray()
	in_box.resize(v.size())
	var found := false
	for i in v.size():
		var p := v[i]
		for g in grown:
			if g.has_point(p):
				in_box[i] = 1
				found = true
				break
	if not found:
		return []
	var rest := PackedInt32Array()
	var mine := PackedInt32Array()
	for t in range(0, ix.size(), 3):
		# A foot that goes below the paving counts by its upper corners.
		if in_box[ix[t]] + in_box[ix[t + 1]] + in_box[ix[t + 2]] >= 1 and _near_box(v[ix[t]], v[ix[t + 1]], v[ix[t + 2]], grown):
			mine.append_array(ix.slice(t, t + 3))
		else:
			rest.append_array(ix.slice(t, t + 3))
	if mine.is_empty():
		return []
	if rest.is_empty():
		return [null, null]
	var flags := mesh.surface_get_format(0) & (Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	var out := []
	for part: PackedInt32Array in [rest, mine]:
		out.append(_with_indices(arr, part, flags))
	return out


static func _near_box(a: Vector3, b: Vector3, c: Vector3, boxes: Array[AABB]) -> bool:
	for g in boxes:
		var w := g.grow(0.12)
		w.position.y -= 1.0
		w.size.y += 1.0
		if w.has_point(a) and w.has_point(b) and w.has_point(c):
			return true
	return false


## The surface `arr` with other triangles and only the vertices they use.
static func _with_indices(arr: Array, ix: PackedInt32Array, flags: int) -> ArrayMesh:
	var n := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var at := PackedInt32Array()
	at.resize(n)
	at.fill(-1)
	var used := PackedInt32Array()
	for k in ix.size():
		var i := ix[k]
		if at[i] < 0:
			at[i] = used.size()
			used.append(i)
		ix[k] = at[i]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_MAX:
		if arr[a] == null or a == Mesh.ARRAY_INDEX:
			continue
		var from: Variant = arr[a]
		var wide: int = from.size() / n       # tangents: four numbers a vertex
		var to: Variant = from.duplicate()
		to.resize(used.size() * wide)
		if wide == 1:
			for k in used.size():
				to[k] = from[used[k]]
		else:
			for k in used.size():
				for j in wide:
					to[k * wide + j] = from[used[k] * wide + j]
		out[a] = to
	out[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, flags)
	return m


## Undressed arenas: the collision boxes themselves, bevel-free, with metre-scaled UVs and the same materials.
func _build_plain() -> void:
	var st := {}
	var broken: Array[MeshInstance3D] = []
	var h := arena.half_size
	var p0 := arena.pool_min
	var p1 := arena.pool_max
	for r: Rect2 in [Rect2(-h, -h, 2 * h, p0.y + h), Rect2(-h, p1.y, 2 * h, h - p1.y), Rect2(-h, p0.y, p0.x + h, p1.y - p0.y), Rect2(p1.x, p0.y, h - p1.x, p1.y - p0.y)]:
		if r.size.x > 0.01 and r.size.y > 0.01:
			_add_box(st, "floor", Vector3(r.position.x, -0.5, r.position.y), Vector3(r.end.x, 0.0, r.end.y))
	for r in arena.dry:      # paving between the basins; a hair lower, so a platform or a deck lying there wins
		_add_box(st, "floor", Vector3(r.position.x, -0.5, r.position.y), Vector3(r.end.x, -0.004, r.end.y))
	for s in arena.solids:
		var k: String = {"wall": "drywall", "pillar": "dressed", "ledge": "dressed"}.get(s.kind, "dressed")
		if arena.cover.has(arena.solids.find(s)):      # it can break: a box of its own, standing on its foot
			var own := {}
			var foot := Vector3(s.min.x, s.min.y, s.min.z)
			_add_box(own, k if s.name != "cover_wall" else "basalt", Vector3.ZERO, s.max - s.min)
			var bm := _plain_box(own)
			bm.position = foot
			broken.append(bm)
			continue
		_add_box(st, k if s.name != "cover_wall" else "basalt", s.min, s.max)
	if p1.x > p0.x and p1.y > p0.y:
		_add_box(st, "basin", Vector3(p0.x, arena.pool_floor - 0.3, p0.y), Vector3(p1.x, arena.pool_floor, p1.y))
	if arena.metal_max.x > arena.metal_min.x:
		_add_box(st, "plate", Vector3(arena.metal_min.x, -0.02, arena.metal_min.y), Vector3(arena.metal_max.x, arena.metal_top, arena.metal_max.y))
	for k: String in st:
		_plain_box({k: st[k]})
	if not broken.is_empty():
		ruins = RuinField.new()
		ruins.lay_plain(arena, broken)
		add_child(ruins)


func _plain_box(st: Dictionary) -> MeshInstance3D:
	var k: String = st.keys()[0]
	var mi := MeshInstance3D.new()
	mi.name = "plain__" + k
	(st[k] as SurfaceTool).generate_tangents()
	mi.mesh = (st[k] as SurfaceTool).commit()
	mi.material_override = _surface(k)
	add_child(mi)
	return mi


static func _add_box(st: Dictionary, surf: String, mn: Vector3, mx: Vector3) -> void:
	if not st.has(surf):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		st[surf] = s
	var t: SurfaceTool = st[surf]
	for ax in 3:
		for sgn: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sgn
			var u := Vector3.UP.cross(n) if ax != 1 else Vector3.RIGHT
			var v := Vector3.UP if ax != 1 else Vector3(0, 0, -sgn)
			var c := (mn + mx) * 0.5
			var e := (mx - mn) * 0.5
			var q: Array[Vector3] = []
			for k: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1)]:
				q.append(c + (n + u * k.x + v * k.y) * e)
			for p in q:
				t.set_normal(n)
				t.set_color(Color(1.0, 0.12, 0.0, 0.5))
				t.set_uv(Vector2(p.x, p.z) if ax == 1 else Vector2(p.dot(u), -p.y))
				t.set_uv2(Vector2.ZERO)
				t.add_vertex(p)


func _build_water(walls_tex: Texture2D = null) -> void:
	var p0 := arena.pool_min
	var p1 := arena.pool_max
	if p1.x - p0.x < 0.1 or p1.y - p0.y < 0.1:
		return
	var t: Dictionary = THEMES[theme]
	var w := MeshInstance3D.new()
	w.name = "PoolWater"
	w.mesh = _water_mesh(p0, p1, arena.dry)
	w.position = Vector3((p0.x + p1.x) * 0.5, arena.pool_level, (p0.y + p1.y) * 0.5)
	var sp := _sky_params()
	var walls := (_look.get("wall_color", Vector3(1.12, 1.0, 0.80)) as Vector3) / 1.6      # limestone hue; the panorama is stored 1.6 times brighter
	sp.merge({"ripple_tex": _tex("water_ripple"), "vista_tex": _tex(t.vista + "_pool"), "pool_rect": Vector4(p0.x, p0.y, p1.x, p1.y),
		"wall_dist": arena.half_size, "wall_sky": walls * (t.amb[0] as Vector3),
		"wall_sun": walls * _lin(t.sun_color) * float(t.sun_energy), "wall_lamp": (t.lamp as Vector3) * float(t.lamp_power),
		"water_color": (t.water as Vector3) * (_look.get("water_color", Vector3.ONE) as Vector3), "water_depth": arena.pool_level - arena.pool_floor,
		"ripple": 0.075 + 0.035 * float(t.wind), "rain": 1.0 if float(t.wetness) > 0.0 else 0.0})
	if _look.has("fire"):
		sp["wall_sun"] = (t.bounce as Vector3) * 0.8
	if float(t.get("stars", 0.0)) > 0.0:      # the moon breaks into glitter like the sun
		sp["sun_disc"] = 1.0
		sp["sun_glow"] = _lin(t.sun_color) * 0.07
		var moon: Vector4 = t.moon
		sp["sun_dir"] = Vector3(moon.x, moon.y, moon.z).normalized()
	if walls_tex:
		sp["walls_tex"] = walls_tex
	else:      # plain arenas have no panorama: evenly sky-lit walls
		sp["wall_sun"] = Vector3.ZERO
		sp["wall_lamp"] = Vector3.ZERO
	var isles := PackedVector4Array()
	for r in arena.dry.slice(0, 4):      # array size in env_water_core
		isles.append(Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
	sp["dry_count"] = isles.size()
	isles.resize(4)
	sp["dry"] = isles
	w.material_override = _shader_mat("water", "water", sp)
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(w)


## The pool outline minus the dry rectangles: exactly what ArenaMap.in_pool() calls water, centred on the outline.
static func _water_mesh(p0: Vector2, p1: Vector2, dry: Array[Rect2]) -> ArrayMesh:
	var xs: Array[float] = [p0.x, p1.x]
	var zs: Array[float] = [p0.y, p1.y]
	for r in dry:
		for x: float in [r.position.x, r.end.x]:
			if x > p0.x and x < p1.x and not xs.has(x):
				xs.append(x)
		for z: float in [r.position.y, r.end.y]:
			if z > p0.y and z < p1.y and not zs.has(z):
				zs.append(z)
	xs.sort()
	zs.sort()
	var c := (p0 + p1) * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var m := Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) * 0.5
			if dry.any(func(r: Rect2) -> bool: return r.has_point(m)):
				continue
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				st.add_vertex(Vector3(xs[i + q.x] - c.x, 0.0, zs[j + q.y] - c.y))
	return st.commit()


# ---------------------------------------------------------------- ambient life

func _build_flames(spots: Array[Node3D]) -> void:
	if spots.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true          # how strongly it burns, which way it lies (m at the tip, x and z), how high it stands
	var qm := QuadMesh.new()
	qm.size = Vector2(1.10, 1.70)      # the shader's card space: 0.55 m to each side, from 0.10 m below the embers upwards
	qm.center_offset = Vector3(0, 0.75, 0)
	mm.mesh = qm
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(spots[i].scale), spots[i].position))
		mm.set_instance_custom_data(i, Color(1, 0, 0, 1))
		var whose := -1
		for f in arena.fires:
			for m: Vector3 in f.mouths:
				if m.distance_to(spots[i].position) < 1.2:
					whose = int(f.id)
		_card_fire.append(whose)
	_flames = MultiMeshInstance3D.new()
	_flames.name = "Flames"
	_flames.multimesh = mm
	_flames.material_override = _shader_mat("flame", "flame", {"grunge_tex": _tex("grunge"), "power": 1.0, "rim": arena.half_size - 0.6})
	_flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flames.custom_aabb = AABB(Vector3(-20, 0, -20), Vector3(40, 6, 40))
	add_child(_flames)


## A fire of the arena burns differently now (CourtAnswers): `power` 0 dark .. 1 as it is .. 1.4; `lean`: m its tip hangs over, x and z; `rise`: how high
## it stands, 0..1; `light`: how much it gives. Its cards, its mouths and the light it lays on the court follow.
func burn(id: int, power: float, lean: Vector2, rise: float, light: float) -> void:
	for i in _card_fire.size():
		if _card_fire[i] == id:
			_flames.multimesh.set_instance_custom_data(i, Color(power, lean.x, lean.y, rise))
	var mine := false
	for i in _mouth_fire.size():
		if _mouth_fire[i] == id:
			_mouth_at[i] = Vector4(_mouth_at[i].x, _mouth_at[i].y, power, rise)
			mine = true
	if mine:
		_param("mouth", "mouth_at", _mouth_at)
		for side: String in SIDE_NAMES:      # and what the lens looks through
			_param("side_%s_mouth" % side, "mouth_at", _mouth_at)
	var gone := snappedf(1.0 - minf(light, 1.0), 0.02)
	if gone == float(_dark.get(id, 0.0)):
		return
	_dark[id] = gone
	_dark_mine[id] = mine
	_tell_dark()


## Fires and lanterns that give less light than was baked, the darkest first.
func _tell_dark() -> void:
	var order := _dark.keys()
	order.sort_custom(func(a: int, b: int) -> bool: return _dark[a] > _dark[b])
	var told := PackedVector4Array()
	for k: int in order:
		if float(_dark[k]) > 0.0 and told.size() < DARK:
			var mid := Vector3.ZERO
			for m: Vector3 in arena.fires[k].mouths:
				mid += m / float((arena.fires[k].mouths as Array).size())
			told.append(Vector4(mid.x, mid.z, 0.92 * float(_dark[k]), DARK_REACH * (1.0 if _dark_mine.get(k, false) else 0.6)))
	for l in _lamps_out:
		if told.size() < DARK:
			told.append(l)
	var n := told.size()
	told.resize(DARK)
	for m: ShaderMaterial in _mats.values():
		if m.has_meta("firelit"):
			m.set_shader_parameter("fire_dark", told)
			m.set_shader_parameter("fires_dark", n)


## Seven puffs over every chimney, one draw for the whole court.
func _build_smoke(spots: Array[Node3D]) -> void:
	if spots.is_empty():
		return
	const PUFFS := 7
	var t: Dictionary = THEMES[theme]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	mm.mesh = qm
	mm.instance_count = spots.size() * PUFFS
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in mm.instance_count:
		var s := spots[i / PUFFS]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(s.scale), s.position))
		mm.set_instance_custom_data(i, Color((float(i % PUFFS) + 0.4 * r.randf()) / PUFFS + 0.13 * (i / PUFFS), r.randf(), r.randf(), 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Smoke" if arena.id == "kiln" else "Chimneys"      # the kilns burn all night; a house has its kitchen fire
	mi.multimesh = mm
	mi.material_override = _shader_mat("smoke", "smoke", {"grunge_tex": _tex("grunge"), "wind": t.wind, "smoke_color": (t.cloud_lit as Vector3) * 0.75, "fire_color": (t.bounce as Vector3) * 0.30})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-46, 0, -40), Vector3(92, 28, 80))
	add_child(mi)
	_drift.append(mi)


## Doves over the town: one MultiMesh, one draw; env_birds.gdshader flies them. In rain and at night they are elsewhere.
func _build_birds(seats: Array[Node3D]) -> void:
	if seats.is_empty() or theme in ["storm", "night"]:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, ua: float = 0.0, ub: float = 0.0, uc: float = 0.0) -> void:
		for q: Array in [[a, ua], [b, ub], [c, uc]]:
			st.set_uv(Vector2(q[1], 0.0))
			st.add_vertex(q[0])
	var nose := Vector3(0, 0.01, -0.20)
	var rump := Vector3(0, 0.0, 0.12)
	for a in 3:      # the body: three long faces
		var b := TAU * a / 3.0
		var c := TAU * (a + 1) / 3.0
		var pb := Vector3(sin(b) * 0.055, cos(b) * 0.055, -0.04)
		var pc := Vector3(sin(c) * 0.055, cos(c) * 0.055, -0.04)
		tri.call(nose, pb, pc)
		tri.call(rump, pc, pb)
	tri.call(Vector3(0, 0, 0.08), Vector3(-0.07, 0, 0.26), Vector3(0.07, 0, 0.26))
	for x: float in [-1.0, 1.0]:
		var fore := Vector3(0.03 * x, 0.02, -0.09)
		var aft := Vector3(0.03 * x, 0.02, 0.07)
		var bend := Vector3(0.19 * x, 0.02, -0.13)
		var trail := Vector3(0.17 * x, 0.02, 0.04)
		tri.call(fore, bend, trail, 0.0, 0.5, 0.5)
		tri.call(fore, trail, aft, 0.0, 0.5, 0.0)
		tri.call(bend, Vector3(0.38 * x, 0.02, 0.03), trail, 0.5, 1.0, 0.5)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = seats.size()
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var mid := Vector3.ZERO
	for i in seats.size():
		mid += seats[i].position / seats.size()
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, seats[i].position))
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), r.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Birds"
	mi.multimesh = mm
	mi.material_override = _shader_mat("birds", "birds", {"centre": mid * Vector3(1.15, 1.0, 0.6) + Vector3(0, 6.0, 0)})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(mid - Vector3(26, 6, 26), Vector3(52, 26, 52))
	add_child(mi)


## What grows in the joints and lies about where nobody walks (tools/blender_env/scatter.py): one MultiMesh, one draw, for each kind.
func _build_scatter(nm: String) -> void:
	var path := ENV_DIR + nm + "_scatter.tres"
	if not ResourceLoader.exists(path):
		return
	_laid = load(path)
	var all := Node3D.new()
	all.name = "Scatter"
	var h := arena.half_size + 1.0
	for kind: String in _laid.get_meta_list():
		var mi := MultiMeshInstance3D.new()
		mi.name = kind
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.multimesh = _laid.get_meta(kind)
		var look: Array = SCATTER[kind]
		mi.multimesh.mesh = _scatter_mesh(kind)
		if look[0] == "leaves":
			var p := {"albedo_tex": _tex("scatter"), "wind": THEMES[theme].wind, "through": (THEMES[theme].through as Vector3) * 0.5}
			p.merge(look[1])
			mi.material_override = _shader_mat("scatter_" + kind, "foliage", p)
		else:
			var of: String = look[0]
			if of == "paving" and (_look.get("paving", [""]) as Array)[0] == "yard":      # chips of the floor they lie on
				of = "yardtop"
			mi.material_override = _surface(of)
		mi.custom_aabb = AABB(Vector3(-h, -0.5, -h), Vector3(h * 2.0, 2.5, h * 2.0))
		all.add_child(mi)
		_scatter.append(mi)
	add_child(all)


## A mesh about one metre in half size, made once a session. Vertex colour and UV2 as env_foliage.gdshader and env_surface_core want them.
static func _scatter_mesh(kind: String) -> ArrayMesh:
	if _litter.has(kind):
		return _litter[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(v: Vector3, n: Vector3, c: Color, uv: Vector2, uv2: Vector2) -> void:
		st.set_normal(n)
		st.set_color(c)
		st.set_uv(uv)
		st.set_uv2(uv2)
		st.add_vertex(v)
	const QUAD: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
	match kind:
		"tuft", "weed":      # four cards; rooted at the lower edge, darker there
			for card in 4:
				var a := card * PI / 4.0 + 0.2
				var along := Vector3(cos(a), 0, sin(a))
				var off := Vector3(-along.z, 0, along.x) * (card - 1.5) * 0.12
				var cell := Vector2(0.0, 0.5) if kind == "weed" else Vector2(0.5 * (card % 2), 0.0)
				for u in QUAD:
					put.call(along * (u.x - 0.5) * 1.15 + off + Vector3.UP * (1.0 - u.y), (Vector3.UP + along * (u.x - 0.5) * 0.8).normalized(),
						Color(1, 1, 1, lerpf(1.0, 0.42, u.y)), cell + (u * 0.98 + Vector2.ONE * 0.01) * 0.5, Vector2((1.0 - u.y) * 0.6, 0.35))
		"moss":      # a low cushion of eight triangles, its rim on the ground; the shader picks one of the sheet's variants
			for i in 8:
				for q: Vector2 in [Vector2.ZERO, _rim(i), _rim(i + 1)]:
					put.call(Vector3(q.x, 0.30 - 0.30 * minf(q.length(), 1.0), q.y), Vector3(q.x * 0.9, 1.0, q.y * 0.9).normalized(), Color(1, 1, 1, lerpf(1.0, 0.45, minf(q.length(), 1.0))),
						Vector2(0.5, 0.75) + (q * 0.48 + Vector2.ONE * 0.5) * 0.25, Vector2(0.0, 0.5))
		"leaf", "flake":      # one card lying down; the shader picks one of the sheet's variants
			var cell := Rect2(0.5, 0.5 if kind == "leaf" else 0.625, 0.125, 0.125)
			for u in QUAD:
				put.call(Vector3(u.x - 0.5, 0.0, u.y - 0.5) * 2.0, Vector3.UP, Color(1, 1, 1, 0.80), cell.position + (u * 0.96 + Vector2.ONE * 0.02) * cell.size, Vector2(0.0, 0.5))
		"chip":      # a split pebble: a box with its corners pushed about, flat facets
			var r := RandomNumberGenerator.new()
			r.seed = 23
			var c: Array[Vector3] = []
			for i in 8:
				c.append(Vector3(1.0 if i & 1 else -1.0, 1.0 if i & 2 else -1.0, 1.0 if i & 4 else -1.0) * Vector3(r.randf_range(0.45, 1.0), r.randf_range(0.5, 1.0), r.randf_range(0.45, 1.0)))
			for q: Array in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 4, 6, 2], [1, 3, 7, 5], [2, 6, 7, 3], [0, 1, 5, 4]]:
				_facet(put, c[q[0]], c[q[1]], c[q[2]])
				_facet(put, c[q[0]], c[q[2]], c[q[3]])
		"shard":      # a piece of a pot: a bent plate with broken edges
			var rim: Array[Vector2] = [Vector2(-1.0, -0.55), Vector2(-0.35, -0.95), Vector2(0.45, -0.70), Vector2(1.0, -0.90), Vector2(-0.80, 0.70), Vector2(-0.30, 0.50), Vector2(0.35, 0.95), Vector2(0.85, 0.35)]
			var top: Array[Vector3] = []
			var low: Array[Vector3] = []
			for q in rim:
				var y := 0.45 - 0.45 * q.x * q.x
				top.append(Vector3(q.x, y, q.y))
				low.append(Vector3(q.x * 0.94, y - 0.16, q.y))
			for i in 3:
				_facet(put, top[i], top[i + 1], top[i + 5])
				_facet(put, top[i], top[i + 5], top[i + 4])
				_facet(put, top[i + 1], top[i], low[i])
				_facet(put, top[i + 1], low[i], low[i + 1])
				_facet(put, top[i + 4], top[i + 5], low[i + 5])
				_facet(put, top[i + 4], low[i + 5], low[i + 4])
			for e: Vector2i in [Vector2i(0, 4), Vector2i(7, 3)]:
				_facet(put, top[e.x], top[e.y], low[e.y])
				_facet(put, top[e.x], low[e.y], low[e.x])
		"spill":      # slip that ran out and dried: a low cake with a rounded, wandering rim
			const N := 14
			var at := func(i: int, k: float, y: float) -> Vector3:
				var a := TAU * float(i % N) / N
				return Vector3(cos(a), 0.0, sin(a)) * k * (0.78 + 0.22 * sin(a * 3.0 + 1.0) * cos(a * 2.0)) + Vector3(0, y, 0)
			for i in N:
				for ring: Array in [[0.0, 0.20, 0.72, 0.17], [0.72, 0.17, 0.93, 0.10], [0.93, 0.10, 1.0, 0.0]]:
					var a: Vector3 = at.call(i, ring[0], ring[1])
					var b: Vector3 = at.call(i + 1, ring[0], ring[1])
					var c: Vector3 = at.call(i + 1, ring[2], ring[3])
					var d: Vector3 = at.call(i, ring[2], ring[3])
					var tilt := clampf((float(ring[2]) - 0.72) * 3.0, 0.0, 0.8)
					for v: Vector3 in [a, c, b, a, d, c] if ring[0] > 0.0 else [a, d, c]:
						put.call(v, (Vector3.UP + Vector3(v.x, 0, v.z) * tilt).normalized(), Color(1, 1, 1, 0.9), Vector2(v.x, v.z) * 0.4, Vector2.ZERO)
	if (SCATTER[kind] as Array)[0] != "leaves":
		st.generate_tangents()
	_litter[kind] = st.commit()
	return _litter[kind]


## Corner or middle of a side of the square of half size 1, eight of them round it.
static func _rim(i: int) -> Vector2:
	var a := i * PI / 4.0
	return Vector2(signf(snappedf(cos(a), 0.01)), signf(snappedf(sin(a), 0.01)))


static func _facet(put: Callable, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	for v: Vector3 in [a, b, c]:
		put.call(v, n, Color(1, 1, 1, 0.9), Vector2(v.x + v.y * 0.7, v.z + v.y * 0.5) * 0.12 + Vector2(1.3, 0.5), Vector2.ZERO)


func _build_life() -> void:
	var t: Dictionary = THEMES[theme]
	var w := float(t.wind)
	if float(t.dust) > 0.0:
		_add_drift("Motes", 110, {"size": 0.016, "leaf": 0.0, "tint": Color(1.0, 0.84, 0.62, t.dust), "velocity": Vector3(0.22, -0.02, -0.09) * w})
	_add_drift("Leaves", 16, {"size": 0.055, "leaf": 1.0, "tint": Color(0.60, 0.42, 0.20, 1.0), "velocity": Vector3(0.75, -0.16, -0.32) * w,
		"light": t.leaf_light})
	if float(t.get("sparks", 0.0)) > 0.0:      # from the chimneys, burning out as they rise
		_add_drift("Sparks", 44, {"size": 0.013, "leaf": 0.0, "tint": Color(1.0, 0.55, 0.20, 0.9), "light": 3.2, "velocity": Vector3(0.30, 0.62, -0.10)})
	if float(t.get("mist", 0.0)) > 0.0:
		_add_mist(t)
	if t.has("dew") or t.has("embers"):
		_add_glints()
	if float(t.wetness) > 0.0:
		var rain := _add_rain()
		_add_splashes(3200)
		var sky := Weather.new()
		sky.name = "Weather"
		sky.sun = sun
		sky.setup(arena, rain, _shader_mat("splashes_on", "splash", {"clock": 0.0}))
		add_child(sky)


func _add_mist(t: Dictionary) -> void:
	var fog := _lin(t.fog_color)
	_add_drift("Mist", WeatherMist.BANKS, {"grunge_tex": _tex("grunge"), "density": t.mist, "tint": fog * 0.62, "glow": _lin(t.sun_color) * 0.55, "room": arena.half_size * 1.9,
		"wind": Vector2(0.16, -0.07) * float(t.wind)}, "mist")
	var m := WeatherMist.new()
	m.name = "MistParts"
	m.setup(_mats["drift_Mist"])
	add_child(m)


## Dew on the edges of the copings and the kerb of the pool in the morning; moths at the lamps and embers out of the kiln mouths at night.
func _add_glints() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 31
	var at := PackedVector3Array()
	var kind := PackedFloat32Array()
	if THEMES[theme].has("dew"):
		var h := arena.half_size
		for i in 420:
			var o := CameraRig.OUTWARD[r.randi() % 4]
			at.append(o * (h + r.randf_range(-0.09, 0.0)) + Vector3(absf(o.z), 0.0, absf(o.x)) * r.randf_range(-h, h) + Vector3(0, r.randf_range(3.44, 3.52), 0))
			kind.append(0.0)
		for i in 160:
			var a := r.randf()
			var p := arena.pool_min.lerp(arena.pool_max, 0.5)
			var e := (arena.pool_max - arena.pool_min) * 0.5 + Vector2.ONE * r.randf_range(0.05, 0.30)
			p += Vector2(lerpf(-e.x, e.x, a), e.y * signf(r.randf() - 0.5)) if r.randf() < e.x / (e.x + e.y) else Vector2(e.x * signf(r.randf() - 0.5), lerpf(-e.y, e.y, a))
			at.append(Vector3(p.x, arena.ground_height(p.x, p.y) + 0.012, p.y))
			kind.append(0.0)
	else:
		for c in find_children("mark_*", "Node3D", true, false):
			var p := (c as Node3D).position
			if maxf(absf(p.x), absf(p.z)) > arena.half_size + 0.2:
				continue
			var many := 5 if String(c.name).contains("lamp") else (12 if String(c.name).contains("kiln") and p.y < 1.0 else 0)
			for i in many:
				at.append(p + (Vector3.ZERO if many == 12 else Vector3(0, 0.05, 0)))
				kind.append(2.0 if many == 12 else 1.0)
	var mi := _add_drift("Glints", at.size(), {}, "glint")
	for i in at.size():
		mi.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i]))
		mi.multimesh.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), kind[i]))


## What streak `i` is: 0 fine rain, 1 a long drop before the lens, 2 in the light of a lamp.
static func rain_kind(i: int, lamps: bool) -> float:
	if i < RAIN_SHOWN[0] or i >= RAIN_SHOWN[1]:
		return 0.0
	if i < RAIN_SHOWN[0] + RAIN_NEAR:
		return 1.0
	return 3.0 if i >= RAIN_SHOWN[1] - RAIN_DRIPS else (2.0 if lamps else 0.0)


## Points under the edge of the copings, on joints of their own: where it drips, as high as the edge.
func _drips(count: int) -> Array[Transform3D]:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var out: Array[Transform3D] = []
	while out.size() < count:
		var i := r.randi() % 4
		var o := CameraRig.OUTWARD[i]
		var p := o * (arena.half_size - 0.10) + Vector3(absf(o.z), 0.0, absf(o.x)) * (snappedf(r.randf_range(-15.0, 15.0), 0.62) + r.randf_range(-0.05, 0.05))
		var floor_y := arena.ground_height(p.x, p.z)
		p.y = DRIP_Y
		if floor_y < 2.0:
			out.append(Transform3D(Basis.from_scale(Vector3(1.0, DRIP_Y - floor_y, 1.0)), p))
	return out


## The runoff of a court (tools/blender_env/far_parts.py) and its gutters: a bronze lip under the string course, a stream that leaves it in a bow, what it throws up where it lands. One mesh, one draw.
func _with_gutters(nm: String, falls: ArrayMesh) -> ArrayMesh:
	if _split.has("gutters/" + nm):
		return _split["gutters/" + nm][0]
	var st := SurfaceTool.new()
	st.create_from(falls, 0)
	var add := SurfaceTool.new()
	add.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(p: Array, n: Vector3, uv: Array, uv2: Array) -> void:
		for k: int in [0, 1, 2, 0, 2, 3]:
			add.set_color(Color(1, 0, 0, 0.5))
			add.set_normal(n)
			add.set_tangent(Plane(Vector3(n.z, 0, -n.x) if absf(n.y) < 0.9 else Vector3.RIGHT, 1.0))
			add.set_uv(uv[k])
			add.set_uv2(uv2[k])
			add.add_vertex(p[k])
	for i in 4:
		var o := CameraRig.OUTWARD[i]
		var side := Vector3(absf(o.z), 0.0, absf(o.x))
		for u: float in GUTTERS[i]:
			var at := func(along: float, y: float, off: float) -> Vector3: return o * (arena.half_size - off) + side * (u + along) + Vector3(0, y, 0)
			var foot: float = arena.ground_height(at.call(0.0, 0.0, 0.52).x, at.call(0.0, 0.0, 0.52).z)
			var none := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
			var solid := [Vector2(3, 0), Vector2(3, 0), Vector2(3, 0), Vector2(3, 0)]
			const TOP := 2.90
			for k: float in [-1.0, 1.0]:      # a trough: two cheeks, a bottom, its bed
				put.call([at.call(k * 0.09, TOP - 0.10, 0.0), at.call(k * 0.09, TOP - 0.07, 0.34), at.call(k * 0.09, TOP + 0.03, 0.30), at.call(k * 0.09, TOP + 0.05, 0.0)], side * k, none, solid)
			put.call([at.call(-0.09, TOP - 0.10, 0.0), at.call(0.09, TOP - 0.10, 0.0), at.call(0.09, TOP - 0.07, 0.34), at.call(-0.09, TOP - 0.07, 0.34)], Vector3.DOWN, none, solid)
			put.call([at.call(-0.09, TOP - 0.02, 0.0), at.call(0.09, TOP - 0.02, 0.0), at.call(0.09, TOP - 0.04, 0.32), at.call(-0.09, TOP - 0.04, 0.32)], Vector3.UP, none, solid)
			var fall := sqrt((TOP - foot) / 4.9)      # two cards across each other, so it has a body from every side
			for turn: float in [0.0, 1.0]:
				var was_p: Array = []
				for s in 7:
					var t := fall * s / 6.0
					var w := 0.075 + 0.055 * s / 6.0
					var y := TOP - 0.02 - 4.9 * t * t if s < 6 else foot
					var out := 0.30 + 0.17 * t / fall
					var a: Vector3 = at.call(-w * (1.0 - turn * 0.8), y, out - w * turn * 0.8)
					var b: Vector3 = at.call(w * (1.0 - turn * 0.8), y, out + w * turn * 0.8)
					if not was_p.is_empty():
						var v0: float = was_p[2]
						put.call([was_p[0], was_p[1], b, a], -o, [Vector2(u, v0), Vector2(u + 0.3, v0), Vector2(u + 0.3, TOP - y), Vector2(u, TOP - y)], [Vector2(0.45, -1), Vector2(0.45, 1), Vector2(0.55, 1), Vector2(0.55, -1)])
					was_p = [a, b, TOP - y]
			for turn: Vector3 in [side, o]:
				var c: Vector3 = at.call(0.0, foot, 0.50)
				put.call([c - turn * (0.42 if turn == side else 0.09), c + turn * (0.42 if turn == side else 0.09), c + turn * (0.42 if turn == side else 0.09) + Vector3(0, 0.46, 0), c - turn * (0.42 if turn == side else 0.09) + Vector3(0, 0.46, 0)],
					-o, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], [Vector2(2, 0), Vector2(2, 0), Vector2(2, 0), Vector2(2, 0)])
	add.index()
	st.append_from(add.commit(), 0, Transform3D.IDENTITY)
	_split["gutters/" + nm] = [st.commit()]
	return _split["gutters/" + nm][0]


## Fine rain, long drops before the lens, rain in the light of the lamps, more fine rain: a tier shows the first so many (env_rain).
func _add_rain() -> ShaderMaterial:
	var r := RandomNumberGenerator.new()
	r.seed = 1201
	var lamps: Array[Vector3] = []
	for c in find_children("mark_*", "Node3D", true, false):
		if (String(c.name).contains("lamp") or String(c.name).contains("flame")) and absf((c as Node3D).position.y) < 5.0 and lamps.size() < 14:
			lamps.append((c as Node3D).position)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	mm.mesh = qm
	mm.instance_count = RAIN_SHOWN[2]
	var drips := _drips(RAIN_DRIPS)
	for i in RAIN_SHOWN[2]:
		var kind := rain_kind(i, not lamps.is_empty())
		mm.set_instance_transform(i, drips[i % RAIN_DRIPS] if kind == 3.0 else Transform3D(Basis.IDENTITY, lamps[i % lamps.size()] if kind == 2.0 else Vector3.ZERO))
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), kind + r.randf() * 0.99))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Rain"
	mi.multimesh = mm
	var mat := _shader_mat("drift_Rain", "rain", {})
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-20, -1, -20), Vector3(40, 10, 40))
	add_child(mi)
	_drift.append(mi)
	return mat


## Drops hitting the paving, on every level of it; the pool has rings of its own.
func _add_splashes(count: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var h: float = arena.half_size - 0.6
	var at := PackedVector3Array()
	while at.size() < count:
		var p := Vector3(r.randf_range(-h, h), 0.0, r.randf_range(-h, h))
		p.y = arena.ground_height(p.x, p.z)
		if p.y < 1.3 and not _on_cover(p) and arena.surface_at(p.x, p.z, p.y) != "water":
			at.append(p)
		elif r.randf() < 0.0005:
			break
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	mm.mesh = qm
	mm.instance_count = at.size()
	var under := _drips(RAIN_DRIPS)
	for i in under.size():
		var p := under[i].origin
		under[i] = Transform3D(Basis.from_scale(Vector3(0.12, 1.0, 1.0)), Vector3(p.x, p.y - under[i].basis.y.y, p.z))
	for i in 4:      # ... and where the gutters pour out
		for u: float in GUTTERS[i]:
			var o := CameraRig.OUTWARD[i]
			var p := o * (h + 0.6 - 0.54) + Vector3(absf(o.z), 0.0, absf(o.x)) * u
			p.y = arena.ground_height(p.x, p.z)
			for k in 7:
				under[r.randi() % under.size()] = Transform3D(Basis.from_scale(Vector3(0.6, 1.0, 1.0)), p)
	for i in at.size():
		var drips := i % 12 == 5      # the drip line under the copings
		mm.set_instance_transform(i, under[i / 12 % under.size()] if drips else Transform3D(Basis.IDENTITY, at[i]))
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf() * (0.3 if drips else 1.0), r.randf(), float(i % 3 == 0 or drips)))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Splashes"
	mi.multimesh = mm
	var nm: String = DRESSED.get(arena_signature(arena), "")
	mi.material_override = _shader_mat("splashes", "splash", {"tone_tex": _tex(nm + "_tone")} if nm != "" else {})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-h, -0.5, -h), Vector3(h * 2.0, 2.5, h * 2.0))
	add_child(mi)
	_drift.append(mi)


## Cover may be broken down: Weather puts drops on it as high as it stands.
func _on_cover(p: Vector3) -> bool:
	return arena.solids.any(func(s: Dictionary) -> bool: return CameraRig.is_low_cover(s) and p.x > s.min.x and p.x < s.max.x and p.z > s.min.z and p.z < s.max.z)


func _add_drift(nm: String, count: int, params: Dictionary, kind: String = "drift") -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	mm.mesh = qm
	mm.instance_count = count
	var r := RandomNumberGenerator.new()
	r.seed = hash(nm)
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), r.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	params["box"] = Vector3(arena.half_size * 1.9, 5.5, arena.half_size * 1.9)
	mi.material_override = _shader_mat("drift_" + nm, kind, params)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-20, -1, -20), Vector3(40, 8, 40))
	add_child(mi)
	_drift.append(mi)
	return mi
