// Court paving. World-space flagstones, large-scale tone, and two baked maps per arena: light (sky, bounce, lamps) and
// wear (polished paths, damp and moss, dust). The inlay (ring, duel line, element discs, gutter) is a signed-distance map, so its
// lines stay sharp underfoot and dissolve at range instead of breaking into dashes. 8 texture reads.
// Beyond a few metres the joints, cracks and stone-to-stone tone sink into one calm tone: fighters read first, paving last.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "env_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform sampler2D grunge_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform sampler2D light_tex : hint_default_white, repeat_disable, filter_linear_mipmap;
uniform sampler2D wear_tex : hint_default_black, repeat_disable, filter_linear_mipmap;
uniform sampler2D inlay_tex : hint_default_black, repeat_disable, filter_linear_mipmap_anisotropic;  // tools/blender_env/build_inlay.py
uniform float tile_m = 4.0;
uniform float map_half = 17.0;                       // the baked maps cover +-this many metres
uniform vec3 tint : source_color = vec3(1.0);
uniform float calm : hint_range(0.0, 1.0) = 0.62;    // how far joints and stone tones fade out at range
uniform float cool : hint_range(0.0, 1.0) = 0.0;     // pulls the limestone towards grey, away from skin and cloth
uniform vec3 shadow_fill = vec3(0.0);                // light scattered around the court into its shadows (linear)
uniform vec3 dust_color : source_color = vec3(0.72, 0.62, 0.47);
uniform float baked = 1.0;                           // 0 when the arena has no baked maps
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec4 lamps[20];                              // position and strength of every flame and lantern in the court
uniform int lamp_count = 0;                          // 0 unless the stone is wet: their long reflections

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

	float body = smoothstep(0.55, 0.95, orm.r);     // 1 on stone, 0 down in the joints
	float ease = calm * smoothstep(5.0, 15.0, dist);
	a = mix(vec3(0.27, 0.225, 0.16) * tint, a, mix(0.35, 1.0, body));     // pale mortar, so the grid is quiet
	a = mix(a, vec3(0.435, 0.345, 0.225) * tint, ease);
	a = mix(a, vec3(dot(a, vec3(0.30, 0.59, 0.11))) * vec3(1.02, 1.0, 0.98), cool);
	// each stone gets its own tone, re-drawn slowly across the court so the 4 m tile never reads as a pattern
	a *= 1.0 + 0.10 * (1.0 - ease) * sin(orm.b * 57.0 + g1.a * 9.0 + g1.r * 4.0);
	a *= 0.86 + 0.28 * g1.r;
	a *= 1.0 + (g2.b - 0.5) * 0.30 * close;
	// wear: feet polish and lighten the paths; damp darkens edges; dust gathers in still corners and joints
	float wear = wr.r;
	a = mix(a, a * 1.16 + vec3(0.012, 0.010, 0.007), wear * body);
	float dust = clamp(wr.b * (0.45 + 0.9 * g2.r) + (1.0 - body) * 0.35 * (1.0 - wr.g), 0.0, 1.0);
	a = mix(a, dust_color * (0.62 + 0.3 * g2.b), dust * 0.30);
	float damp = max(wr.g * (0.55 + 0.7 * g2.r), wetness * smoothstep(0.25, 0.65, g1.a + (1.0 - body) * 0.2));
	damp = clamp(damp, 0.0, 1.0);
	a *= mix(1.0, 0.50, damp);
	float moss = smoothstep(0.35, 0.8, wr.g) * clamp((1.0 - body) * 1.2 + smoothstep(0.6, 0.8, g2.r) * 0.35, 0.0, 1.0);
	a = mix(a, vec3(0.075, 0.090, 0.038) * (0.7 + 0.8 * g2.b), moss * 0.85);

	vec3 nm = texture(normal_tex, uv).rgb;
	float relief = mix(1.15, 0.75, max(wear * 0.6, dust * 0.5)) * (1.0 - 0.4 * wetness) * (1.0 - 0.6 * ease);
	float rough = orm.g;
	float occ = mix(orm.r, 1.0, 0.7 * ease);

	// inlay: dressed stones set flush in the paving, so its joints and cracks stop at their edge
	vec4 sd = (texture(inlay_tex, muv) - 0.5) * 0.24 * baked - (1.0 - baked);
	vec4 cov = clamp(sd / max(fwidth(sd), vec4(0.004)) + 0.5, 0.0, 1.0);
	float set = max(cov.r, max(cov.g, cov.b));
	float seam = 1.0 - smoothstep(0.0, 0.016, abs(max(sd.r, sd.g))) * 1.0;
	vec3 dark = vec3(0.052, 0.053, 0.057) * (0.72 + 0.56 * g2.b) * (0.86 + 0.28 * g1.a);
	dark = mix(dark, vec3(0.26, 0.235, 0.19), cov.a * 0.75);
	vec3 lime = vec3(0.50, 0.46, 0.38) * (0.80 + 0.36 * g2.b) * (1.0 - 0.45 * cov.a);
	vec3 metal_c = vec3(0.34, 0.235, 0.105) * (0.75 + 0.5 * g2.r);
	vec3 ia = mix(mix(dark, lime, cov.b), metal_c, cov.g);
	ia = mix(ia, ia * 1.12 + 0.008, wear);
	a = mix(a, mix(ia, dust_color * 0.6, dust * 0.18), set) * (1.0 - 0.30 * seam * close);
	a *= mix(1.0, mix(1.0, 0.62, damp), set);
	nm = mix(nm, vec3(0.5 + (g2.r - 0.5) * 0.05, 0.5 + (g2.b - 0.5) * 0.05, 1.0), set);
	rough = mix(rough, mix(0.66 - 0.18 * wear, 0.40, cov.g) + (g2.b - 0.5) * 0.12, set);
	occ = mix(occ, 1.0, set);
	body = mix(body, 1.0, set);

	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = relief;
	METALLIC = cov.g * 0.75;
	float shine = 0.0;
	if (lamp_count > 0) {
		vec3 v = normalize(INV_VIEW_MATRIX[3].xyz - v_world);
		vec2 tilt = (nm.rg - 0.5) * 0.05 + (vec2(g2.r, g2.a) - 0.5) * 0.035;
		vec3 r = reflect(-v, normalize(vec3(tilt.x, 1.0, tilt.y)));
		vec2 rh = normalize(r.xz);
		for (int i = 0; i < lamp_count; i++) {
			vec3 d = lamps[i].xyz - v_world;
			float len = length(d);
			vec2 dh = d.xz / max(length(d.xz), 0.01);
			float across = rh.x * dh.y - rh.y * dh.x;
			float up = r.y - d.y / len;
			shine += lamps[i].w * exp(-across * across * 700.0 - up * up * 22.0) * step(0.0, dot(rh, dh)) / (1.0 + 0.09 * len);
		}
		shine *= smoothstep(0.05, 0.6, damp) * (0.05 + 0.95 * pow(1.0 - clamp(v.y, 0.0, 1.0), 4.0)) * body;
	}
	ALBEDO = a;
	ROUGHNESS = clamp(rough - 0.20 * wear * body - 0.42 * damp * (1.0 - moss) - 0.3 * wetness * damp + 0.10 * dust + (g2.b - 0.5) * 0.10, 0.12, 1.0);
	SPECULAR = 0.38 + 0.25 * damp;
	float open_sky = lm.r;
	AO = occ * (0.25 + 0.75 * open_sky);
	AO_LIGHT_AFFECT = 0.22;
	EMISSION = a * occ * (bounce_color * lm.g + shadow_fill * (0.4 + 0.6 * open_sky) + env_lamps(lm.b) * env_flicker(TIME)) + lamp_color * shine * 0.42;
}
