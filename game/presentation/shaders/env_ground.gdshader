// Court paving. World-space flagstones, large-scale tone, and two baked maps per arena: light (sky, bounce, lamps) and
// wear (polished paths, damp and moss, dust). 7 texture reads; `detail` 0 drops the close-up grain read's effect.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "env_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform sampler2D grunge_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform sampler2D light_tex : hint_default_white, repeat_disable, filter_linear_mipmap;
uniform sampler2D wear_tex : hint_default_black, repeat_disable, filter_linear_mipmap;
uniform float tile_m = 4.0;
uniform float map_half = 17.0;                       // the baked maps cover +-this many metres
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 dust_color : source_color = vec3(0.72, 0.62, 0.47);
uniform float baked = 1.0;                           // 0 when the arena has no baked maps
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	vec2 uv = p / tile_m;
	vec3 a = texture(albedo_tex, uv).rgb * tint;
	vec3 orm = texture(orm_tex, uv).rgb;
	vec4 g1 = texture(grunge_tex, p * 0.043 + 0.21);
	vec4 g2 = texture(grunge_tex, p * 0.61);
	vec2 muv = p / (map_half * 2.0) + 0.5;
	vec3 lm = mix(vec3(1.0, 0.0, 0.0), texture(light_tex, muv).rgb, baked);
	vec3 wr = texture(wear_tex, muv).rgb * baked;
	float dist = length(VERTEX);
	float close = 1.0 - smoothstep(3.0, 12.0, dist);

	// each stone gets its own tone, re-drawn slowly across the court so the 4 m tile never reads as a pattern
	a *= 1.0 + 0.20 * sin(orm.b * 57.0 + g1.a * 9.0 + g1.r * 4.0);
	a *= 0.80 + 0.40 * g1.r;
	a *= 1.0 + (g2.b - 0.5) * 0.30 * close;
	float body = smoothstep(0.55, 0.95, orm.r);     // 1 on stone, 0 down in the joints
	// wear: feet polish and lighten the paths; damp darkens edges; dust gathers in still corners and joints
	float wear = wr.r;
	a = mix(a, a * 1.16 + vec3(0.012, 0.010, 0.007), wear * body);
	float dust = clamp(wr.b * (0.45 + 0.9 * g2.r) + (1.0 - body) * 0.35 * (1.0 - wr.g), 0.0, 1.0);
	a = mix(a, dust_color * (0.62 + 0.3 * g2.b), dust * 0.42);
	float damp = max(wr.g * (0.55 + 0.7 * g2.r), wetness * smoothstep(0.25, 0.65, g1.a + (1.0 - body) * 0.2));
	damp = clamp(damp, 0.0, 1.0);
	a *= mix(1.0, 0.50, damp);
	float moss = smoothstep(0.35, 0.8, wr.g) * clamp((1.0 - body) * 1.2 + smoothstep(0.6, 0.8, g2.r) * 0.35, 0.0, 1.0);
	a = mix(a, vec3(0.075, 0.090, 0.038) * (0.7 + 0.8 * g2.b), moss * 0.85);

	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = mix(1.15, 0.75, max(wear * 0.6, dust * 0.5)) * (1.0 - 0.4 * wetness);
	ALBEDO = a;
	ROUGHNESS = clamp(orm.g - 0.20 * wear * body - 0.42 * damp * (1.0 - moss) - 0.3 * wetness * damp + 0.10 * dust + (g2.b - 0.5) * 0.10, 0.12, 1.0);
	SPECULAR = 0.38 + 0.25 * damp;
	AO = orm.r * lm.r;
	AO_LIGHT_AFFECT = 0.22;
	EMISSION = a * orm.r * (bounce_color * lm.g + lamp_color * lm.b * lm.b * env_flicker(TIME));
}
