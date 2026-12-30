// The town beyond the walls (tools/blender_env/town.py): one read of its sheet, light baked per corner, evening air. No relief and no shadow lookup;
// nobody comes nearer than eight metres. COLOR = open sky, first and second baked key light (`key_b` chooses; with `fire` the first is the light of the
// kilns), tone of the piece. UV2.x: how brightly a lamp burns behind this window (1..2: fire in a kiln), the sheet's alpha where its light falls; UV2.y: dirt.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled, shadows_disabled;

#include "env_common.gdshaderinc"

uniform sampler2D sheet_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tone_range = 0.22;
uniform float contrast : hint_range(0.0, 1.0) = 0.72;    // the sheet sinks towards `mean_color`: the town stays behind the court
uniform vec3 mean_color = vec3(0.45, 0.375, 0.28);       // linear
uniform float wetness = 0.0;
uniform float key_b = 0.0;
uniform float fire = 0.0;
uniform float windows = 0.0;                             // lamps lit behind the windows

varying mediump vec4 v_fog;
varying mediump vec3 v_amb;
varying mediump vec3 v_tone;
varying mediump vec3 v_lamp;
varying mediump float v_key;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_fog = env_air(w, INV_VIEW_MATRIX[3].xyz);
	v_tone = tint * (1.0 + tone_range * (COLOR.a - 0.5) * 1.6) * (1.0 - 0.42 * wetness) * mix(vec3(1.0), vec3(0.50, 0.47, 0.42), UV2.y);
	v_key = mix(COLOR.g, COLOR.b, key_b);
	// light thrown back by streets and walls the sun reaches; the bake has the sky alone
	float up = 0.5 - 0.35 * n.y;
	v_amb = env_ambient(n) * (0.12 + 0.88 * COLOR.r) + shadow_fill * (0.3 + 0.7 * COLOR.r) + bounce_color * mix(0.24 * up * COLOR.r, COLOR.g, fire);
	// at night the yard's fires reach over the wall from below: what stands near keeps a warm foot, its crown is dark
	v_amb += bounce_color * (fire * 0.55 * (0.70 - 0.40 * n.y) * exp(-max(w.y - 2.5, 0.0) * 0.26) * exp(-max(length(w.xz) - 20.0, 0.0) * 0.07));
	float ember = step(1.001, UV2.x);
	v_lamp = mix(lamp_color, vec3(0.95, 0.30, 0.055), ember) * ((UV2.x - ember) * windows * v_fog.a);
}

void fragment() {
	mediump vec4 c = texture(sheet_tex, UV);
	mediump vec3 a = mix(mean_color, c.rgb, contrast) * v_tone;
	ALBEDO = a * v_fog.a;
	ROUGHNESS = 1.0;
	EMISSION = a * v_amb * v_fog.a + v_fog.rgb + v_lamp * (c.a * mix(0.55, 1.0, c.a)) * vec3(1.0, 0.86, 0.72);
}

void light() {
	mediump float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) nl *= v_key;
	DIFFUSE_LIGHT += LIGHT_COLOR * (nl * 0.31831);
}
