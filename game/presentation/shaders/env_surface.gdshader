// Dressed stone, masonry, timber and metal of the court. Mesh UVs are in metres, so texel density is the same on every piece.
// Baked vertex light (tools/blender_env/build_court.py): COLOR.r open sky, .g sun bounce x 2, .b lamps, .a per-piece tone.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

#include "env_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D orm_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform sampler2D grunge_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform float tile_m = 2.0;                              // metres covered by one texture tile
uniform vec3 tint : source_color = vec3(1.0);
uniform float metal : hint_range(0.0, 1.0) = 0.0;        // 1: ORM.b is metallic; 0: ORM.b is a per-stone id
uniform float tone_range = 0.16;
uniform float stone_tone = 0.22;                         // difference between neighbouring stones of one texture
uniform float streaks : hint_range(0.0, 1.0) = 0.35;     // rain streaks and soot on vertical faces
uniform float moss : hint_range(0.0, 1.0) = 0.0;         // growth where walls meet damp ground
uniform float normal_depth = 1.0;
uniform float contrast : hint_range(0.0, 1.0) = 1.0;     // below 1 the texture sinks towards `mean_color` (backdrop buildings)
uniform vec3 mean_color = vec3(0.40, 0.33, 0.23);        // linear
uniform float joint_lift : hint_range(0.0, 1.0) = 0.0;   // fills open masonry joints with light, so the wall is no black grid
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec3 shadow_fill = vec3(0.0);                    // light scattered around the court into its shadows (linear)

varying vec3 v_world;
varying float v_up;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y;
}

void fragment() {
	vec2 uv = UV / tile_m;
	vec3 a = texture(albedo_tex, uv).rgb;
	vec3 orm = texture(orm_tex, uv).rgb;
	a = mix(a, mean_color * 0.62, joint_lift * (1.0 - smoothstep(0.35, 0.85, orm.r)));
	a = mix(mean_color, a, contrast) * tint;
	orm.r = mix(1.0, orm.r, contrast * (1.0 - joint_lift));
	vec2 wp = vec2(v_world.x + v_world.z, v_world.y);
	vec4 g1 = texture(grunge_tex, vec2(wp.x, wp.y - v_world.x * 0.31) * 0.071);
	float side = 1.0 - smoothstep(0.35, 0.8, abs(v_up));
	// large, slow change of tone hides the tile; stones also differ from each other and between repeats
	a *= 1.0 + tone_range * ((COLOR.a - 0.5) * 1.6 + (g1.r - 0.5) * 1.7);
	a *= mix(1.0 + stone_tone * sin(orm.b * 43.0 + g1.a * 5.0), 1.0, metal);
	float leak = texture(grunge_tex, wp * vec2(0.23, 0.11)).g;
	a *= 1.0 - streaks * side * smoothstep(0.10, 0.45, COLOR.r) * smoothstep(0.48, 0.95, leak);      // no rain inside alcoves
	float low = (1.0 - smoothstep(0.0, 0.55, v_world.y)) * side;
	float m = moss * clamp(low * 1.6 * smoothstep(0.42, 0.75, g1.r) + (1.0 - COLOR.r) * 0.15, 0.0, 1.0);
	a = mix(a, vec3(0.085, 0.095, 0.045) * (0.6 + 0.9 * g1.b), m * 0.8);
	a *= 1.0 - 0.22 * low;
	float ao = orm.r * (0.25 + 0.75 * COLOR.r);     // niches keep their masonry readable
	float wet = wetness * (0.4 + 0.6 * smoothstep(0.3, 0.7, g1.a));
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = normal_depth * (1.0 - 0.4 * wet);
	float air = env_haze(v_world);
	ALBEDO = a * mix(1.0, 0.62, wet) * (1.0 - air);
	METALLIC = orm.b * metal * (1.0 - 0.7 * m);
	ROUGHNESS = clamp(mix(orm.g + 0.12 * (g1.b - 0.5), 0.16, wet * 0.8), 0.05, 1.0);
	SPECULAR = mix(0.35, 0.5, metal + wet) * (1.0 - air);
	AO = ao;
	AO_LIGHT_AFFECT = 0.22;
	// baked indirect light: metals show it through their colour as well, just weaker
	EMISSION = a * orm.r * (bounce_color * COLOR.g + shadow_fill * (0.4 + 0.6 * COLOR.r) + env_lamps(COLOR.b) * env_flicker(TIME)) * mix(1.0, 0.55, metal) * (1.0 - air) + haze.rgb * air;
}
