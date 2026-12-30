// Bronze fittings and deck plates. Metal is what it reflects, so this one keeps the engine's sky reflection. 2 texture reads.
// Baked vertex light as in env_surface_core.gdshaderinc; detail alpha is metallic (verdigris and grime are not).
#include "env_common.gdshaderinc"
#ifdef ENV_FADE
#include "env_fade.gdshaderinc"
#endif

#ifdef ENV_LANTERN
#include "lantern.gdshaderinc"
#endif

uniform sampler2D color_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform float tile_m = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tone_range = 0.2;
uniform float sheen : hint_range(0.0, 1.0) = 1.0;        // how much of a mirror it is; less: forged iron, dark from every side
uniform float rough_min = 0.05;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec2 v_uv;
varying mediump vec4 v_fog;
varying mediump vec3 v_gi;

void vertex() {
#ifdef ENV_LANTERN
	vec2 pane;
	lantern_step(VERTEX, NORMAL, TANGENT, BINORMAL, UV2, pane);
	v_pane = pane;
#endif
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_uv = UV / tile_m;
#ifdef ENV_FADE
	v_fade = env_fade(w);
#endif
	v_fog = env_fog(w, INV_VIEW_MATRIX[3].xyz);
	v_gi = 0.55 * (bounce_color * COLOR.g + shadow_fill * (0.4 + 0.6 * COLOR.r) + env_lamps(COLOR.b) * env_lamplit(w.xz) * env_flicker(TIME));
}

void fragment() {
#ifdef ENV_FADE
	if (env_faded(FRAGCOORD.xy)) discard;
#endif
	mediump vec4 c = texture(color_tex, v_uv);
	mediump vec4 d = texture(detail_tex, v_uv);
	mediump vec3 a = c.rgb * tint * (1.0 + tone_range * (COLOR.a - 0.5) * 1.6);
	NORMAL_MAP = vec3(d.rg, 1.0);
	ALBEDO = a * v_fog.a;
	METALLIC = d.a * sheen;
	ROUGHNESS = clamp(d.b - 0.18 * wetness, rough_min, 1.0);
	SPECULAR = 0.5 * sheen * v_fog.a;
	AO = c.a * (0.25 + 0.75 * COLOR.r);
	AO_LIGHT_AFFECT = 0.22;
	EMISSION = a * c.a * v_gi * v_fog.a + v_fog.rgb;
#ifdef ENV_LANTERN
	if (v_pane.x > 0.5) {      // as env_glow_core
		mediump float core = 0.55 + 0.45 * abs(dot(normalize(NORMAL), VIEW));
		mediump vec3 hue = lamp_color / max(max(lamp_color.r, max(lamp_color.g, lamp_color.b)), 1e-3);
		EMISSION = mix(hue, vec3(1.0, 0.86, 0.62), pale * core) * 1.8 * COLOR.a * core * env_flicker(TIME + v_uv.x) * pane_power * mix(0.03, 1.0, v_pane.y);
		ALBEDO = vec3(0.0);
		METALLIC = 0.0;
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
	}
#endif
}
