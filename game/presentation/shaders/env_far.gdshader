// Buildings beyond the walls: one texture read, vertex light, evening air. No relief and no shadow lookup; nobody gets near them.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled, shadows_disabled;

#include "env_common.gdshaderinc"
#include "env_light.gdshaderinc"

uniform sampler2D color_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float tile_m = 4.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tone_range = 0.12;
uniform float contrast : hint_range(0.0, 1.0) = 0.5;     // the texture sinks towards `mean_color`
uniform vec3 mean_color = vec3(0.40, 0.33, 0.23);        // linear
uniform float wetness = 0.0;

varying vec2 v_uv;
varying mediump vec4 v_fog;
varying mediump vec3 v_amb;
varying mediump float v_tone;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_uv = UV / tile_m;
	v_fog = env_air(w, INV_VIEW_MATRIX[3].xyz);
	v_tone = (1.0 + tone_range * (COLOR.a - 0.5) * 1.6) * (1.0 - 0.55 * wetness);
	v_amb = env_ambient(n) * (0.25 + 0.75 * COLOR.r) + bounce_color * COLOR.g + shadow_fill * (0.4 + 0.6 * COLOR.r) + env_lamps(COLOR.b);
}

void fragment() {
	mediump vec3 a = mix(mean_color, texture(color_tex, v_uv).rgb, contrast) * tint * v_tone;
	ALBEDO = a * v_fog.a;
	ROUGHNESS = 1.0;
	EMISSION = a * v_amb * v_fog.a + v_fog.rgb;
}
