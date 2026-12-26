// One surface for the whole fighter, so that everything baked into one atlas is one draw call.
// The post-import script stores per vertex (COLOR): r = material slot / 8 (skin, cloth_main, cloth_accent, wraps, hair, eye),
// g = height inside the eye opening (0 lower lid .. 1 upper lid), b = +x side of the face (0 or 1). Tints come per slot.
// Lighting is the engine's own; the extras are cheap and calm: a little light through thin cloth and skin, a sky-coloured
// sheen at grazing angles so a fighter seen from the shaded side keeps its colour, combed highlights in the hair, eyelids.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D weave_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 tint[6] : source_color;
// theme light, set by FighterView: colour and strength of the sky sheen, lift of the shaded side
uniform vec3 sheen_color = vec3(0.50, 0.58, 0.72);
uniform float sheen = 0.16;
uniform float lift = 0.05;
// the same for a fighter across the court: both grow from 6 to 14 m, so the rival stands out from what is behind them and close-ups stay natural
uniform vec3 rim_color = vec3(0.0);       // light from behind along the outline, strength included
uniform float far_lift = 0.0;
uniform float wet = 0.0;
// eyes: u and v change of the eye's own map per metre to the side and up, blink 0 open .. 1 shut, gaze in metres on the eyeball
uniform vec4 eye_axes = vec4(0.0);
uniform float blink = 0.0;
uniform vec2 gaze = vec2(0.0);

varying vec3 v_tint;
varying vec3 v_lid;           // skin tint for closed lids
varying vec4 v_mat;           // specular, light through, weave amount, sheen gain
varying vec3 v_kind;          // hair, eye, far

const float SPEC[6] = float[](0.30, 0.26, 0.32, 0.24, 0.42, 0.60);
const float THROUGH[6] = float[](0.10, 0.07, 0.10, 0.10, 0.05, 0.0);
const float WEAVE[6] = float[](0.0, 26.0, 34.0, 20.0, 0.0, 0.0);
const float SHEEN[6] = float[](0.55, 1.0, 1.0, 0.55, 1.5, 0.0);

void vertex() {
	int slot = int(COLOR.r * 8.0 + 0.5);
	v_tint = tint[slot].rgb;
	v_lid = tint[0].rgb;
	v_mat = vec4(SPEC[slot], THROUGH[slot], step(1.0, WEAVE[slot]), SHEEN[slot]);
	v_kind = vec3(slot == 4 ? 1.0 : 0.0, slot == 5 ? 1.0 : 0.0, smoothstep(6.0, 14.0, -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z));
	UV2 *= WEAVE[slot];
	if (slot == 5) {
		float side = COLOR.b * 2.0 - 1.0;
		UV -= eye_axes.xy * gaze.x * side + eye_axes.zw * gaze.y;
	}
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	vec3 nm = texture(normal_tex, UV).rgb;
	vec3 weave = texture(weave_normal, UV2).rgb;
	vec3 base = tex * v_tint;
	nm.xy += (weave.xy - 0.5) * 0.45 * v_mat.z;
	base *= 1.0 - 0.10 * v_mat.z;                 // the threads' own shade, averaged
	float rough = orm.g * 0.9;
	float ao = orm.r;
	float through = v_mat.y;
	if (v_kind.y > 0.5) {
		// The lid sweeps down over the ball: skin above its edge, a dark lash line at it.
		float edge = 1.06 - blink * 1.16;
		float shut = smoothstep(edge - 0.02, edge + 0.02, COLOR.g);
		float lash = shut * (1.0 - smoothstep(edge + 0.05, edge + 0.20, COLOR.g)) * step(0.02, blink);
		base = mix(base, v_lid * (0.86 - 0.62 * lash), shut);
		rough = mix(0.22, 0.75, shut);
		nm = mix(nm, vec3(0.5, 0.5, 1.0), shut);
		ao = mix(ao, 1.0, shut * 0.5);
	}
	float grazing = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float up = 0.5 + 0.5 * (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float hair = v_kind.x;
	rough = mix(rough, 0.55, hair * 0.6);
	ALBEDO = base * (1.0 - 0.30 * wet);
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 1.2;
	AO = ao;
	AO_LIGHT_AFFECT = 0.10;
	ROUGHNESS = mix(rough, 0.35, wet);
	SPECULAR = mix(v_mat.x, 0.6, wet);
	BACKLIGHT = v_tint * through;
	EMISSION = (base * lift * (0.4 + 0.6 * up) + sheen_color * (base * 0.8 + 0.03) * grazing * grazing * grazing * sheen * up * v_mat.w * 4.0) * ao;
	float edge_light = smoothstep(0.30, 0.95, grazing);
	EMISSION += v_kind.z * (base * far_lift * (0.55 + 0.45 * up) + rim_color * (base * 0.6 + 0.10) * edge_light * (0.25 + 0.75 * up)) * (0.4 + 0.6 * ao);
}
