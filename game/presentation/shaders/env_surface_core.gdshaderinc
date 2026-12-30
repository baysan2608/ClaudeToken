// Dressed stone, masonry and timber of the court. Mesh UVs are in metres, so texel density is the same on every piece.
// Baked vertex light (tools/blender_env/build_court.py): COLOR.r open sky, .g sun bounce x 2, .b lamps, .a per-piece tone.
//   ENV_TIER 2: 3 reads (colour, detail, grunge), relief, highlight, wet sheen
//   ENV_TIER 1: 2 reads (colour, grunge), vertex normals       ENV_TIER 0: 1 read, vertex normals
#include "env_common.gdshaderinc"
#if ENV_TIER == 2
#define ENV_GLOSS
#endif
#include "env_light.gdshaderinc"
#ifdef ENV_FADE
#include "env_fade.gdshaderinc"
#endif

#ifdef ENV_LOOSE
#include "loose.gdshaderinc"
#endif

uniform sampler2D color_tex : source_color, repeat_enable, filter_linear_mipmap;
#if ENV_TIER == 2
uniform sampler2D detail_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
#endif
#if ENV_TIER >= 1
uniform sampler2D grunge_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
#endif
uniform float tile_m = 2.0;                              // metres covered by one texture tile
uniform vec3 tint : source_color = vec3(1.0);
uniform float tone_range = 0.16;
uniform float stone_tone = 0.22;                         // difference between neighbouring stones of one texture
uniform float streaks : hint_range(0.0, 1.0) = 0.35;     // rain streaks and soot on vertical faces
uniform float moss : hint_range(0.0, 1.0) = 0.0;         // growth where walls meet damp ground
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float relief : hint_range(0.0, 1.0) = 1.0;       // strength of the normal map
uniform float wet_rough = 0.22;                          // how smooth the stone gets under a film of rain
uniform float tide = -1.0;                               // height of an old water line on the walls (m); below 0: none
uniform vec4 basin_rect = vec4(1e4, 1e4, -1e4, -1e4);    // outline of the basins (min xz, max xz): their kerbs stay wet for a hand's breadth
uniform vec3 wet_sky = vec3(0.3);

varying vec4 v_uv;                      // xy: texture, zw: slow grunge along the wall
varying vec4 v_pos;                     // x: height, y: 1 on upright faces, z: open sky, w: tone of the piece
varying mediump vec4 v_fog;
varying float v_brim;                   // metres from the water, on what lies as low as a kerb
varying mediump vec3 v_gi;              // bounce, fill and lamps
varying mediump vec3 v_amb;             // sky light along the face normal, and its change along tangent and binormal
#if ENV_TIER == 2
varying mediump vec3 v_amb_t;
varying mediump vec3 v_amb_b;
#endif

void vertex() {
#ifdef ENV_LOOSE      // small things that fall, and their shards
	vec4 paint;
	float differ;
	loose_step(VERTEX, NORMAL, TANGENT, BINORMAL, COLOR, UV2, INSTANCE_CUSTOM, paint, differ);
	v_skin = paint;
	v_differ = differ;
#endif
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef ENV_RUIN      // cover that has been hurt (ruin.gdshaderinc): its parts move first, everything below takes them where they are
	v_rest = VERTEX;
	v_fade = env_fade(w);
	vec4 lump;
	float broken;
	ruin_step(w, VERTEX, NORMAL, TANGENT, BINORMAL, COLOR, CUSTOM0, UV2, lump, broken);
	v_lump = lump;
	v_ruin = vec3(broken, ruin_state[int(CUSTOM0.w + 0.5)].y * smoothstep(0.35, 0.85, NORMAL.y), ruin_state[int(CUSTOM0.w + 0.5)].x);
	v_map = CUSTOM1.xy;
#endif
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
#ifdef ENV_LOOSE
	v_uv = vec4(UV / mix(tile_m, 1.0, v_skin.w), vec2(w.x + w.z, w.y * 0.62 - w.x * 0.31) * 0.118);
#else
	v_uv = vec4(UV / tile_m, vec2(w.x + w.z, w.y * 0.62 - w.x * 0.31) * 0.118);
#endif
	v_pos = vec4(w.y, 1.0 - smoothstep(0.35, 0.8, abs(n.y)), COLOR.r, COLOR.a);
	v_fog = env_fog(w, INV_VIEW_MATRIX[3].xyz);
	v_brim = basin_rect.x > 1e3 ? 9.0 : length(max(max(basin_rect.xy - w.xz, w.xz - basin_rect.zw), vec2(0.0))) + max(w.y - 0.06, 0.0) * 8.0;
#ifdef ENV_RUIN
	v_uv.zw = vec2(v_rest.x + v_rest.z, v_rest.y * 0.62 - v_rest.x * 0.31) * 0.118;      // stains stay on the stone they are on
	v_pos.x = v_rest.y;
#else
#ifdef ENV_FADE
	v_fade = env_fade(w);
#endif
#endif
	v_gi = bounce_color * COLOR.g * env_fires(w.xz) + shadow_fill * (0.4 + 0.6 * COLOR.r) + env_lamps(COLOR.b) * env_lamplit(w.xz) * env_flicker(TIME);
	v_amb = env_ambient(n);
#if ENV_TIER == 2
	vec3 t = (MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz;
	vec3 b = (MODEL_MATRIX * vec4(BINORMAL, 0.0)).xyz;
	v_amb_t = env_ambient(t) - amb_c;
	v_amb_b = env_ambient(b) - amb_c;
#endif
}

void fragment() {
#ifdef ENV_FADE
	if (env_faded(FRAGCOORD.xy)) discard;
#endif
	mediump vec4 c = texture(color_tex, v_uv.xy);
#ifdef ENV_LOOSE
	if (v_skin.w > 0.5) c = texture(wood_tex, v_uv.xy);
	mediump vec3 a = c.rgb * v_skin.rgb;
#else
	mediump vec3 a = c.rgb * tint;
#endif
	mediump float side = v_pos.y;
	mediump float open_sky = v_pos.z;
	mediump float low = (1.0 - smoothstep(0.0, 0.55, v_pos.x)) * side;
	mediump vec4 g = vec4(0.5);
	mediump vec3 amb = v_amb;
#if ENV_TIER >= 1
	g = texture(grunge_tex, v_uv.zw);
	a *= 1.0 - streaks * side * smoothstep(0.10, 0.45, open_sky) * smoothstep(0.48, 0.95, g.g);      // no rain inside alcoves
#endif
#if ENV_TIER == 2
	mediump vec4 d = texture(detail_tex, v_uv.xy);
#ifdef ENV_LOOSE
	if (v_skin.w > 0.5) d = texture(wood_detail_tex, v_uv.xy);
#endif
	a *= 1.0 + stone_tone * sin(d.a * 43.0 + g.a * 5.0);      // stones differ from each other and between repeats
	mediump vec2 nxy = (d.rg * 2.0 - 1.0) * (1.0 - 0.4 * wetness) * relief * mix(0.4, 1.0, smoothstep(0.5, 1.6, -VERTEX.z));      // calmer right in front of the lens
	mediump float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.05));
	NORMAL = normalize(TANGENT * nxy.x + BINORMAL * nxy.y + NORMAL * nz);
	amb = max(amb_c + (v_amb - amb_c) * nz + v_amb_t * nxy.x + v_amb_b * nxy.y, vec3(0.0));
#endif
#ifdef ENV_LOOSE
	a *= 1.0 + v_differ * (v_pos.w - 0.5) * 1.6;
#endif
	a *= 1.0 + tone_range * ((v_pos.w - 0.5) * 1.6 + (g.r - 0.5) * 1.7);
	// an old water line: stone below it stays darker and greener, a pale crust of lime marks where the surface stood
	mediump float line = tide + (g.r - 0.5) * 0.12;
	mediump float below = side * (1.0 - smoothstep(line - 0.14, line + 0.02, v_pos.x)) * step(0.0, tide);
	a *= mix(vec3(1.0), vec3(0.70, 0.75, 0.70), below);
	a = mix(a, vec3(0.56, 0.53, 0.46), side * step(0.0, tide) * smoothstep(0.30, 0.75, g.b) * 0.40 * (1.0 - smoothstep(0.0, 0.06, abs(v_pos.x - line - 0.01))));
	a = mix(a, vec3(0.050, 0.075, 0.028) * (0.5 + c.g * 2.0), side * step(0.0, tide) * 0.8 * (1.0 - smoothstep(-0.03, 0.05 + 0.05 * g.r, v_pos.x)));     // slime where basin water laps
	mediump float m = moss * clamp((low * 1.6 + below * 0.35) * smoothstep(0.42, 0.75, g.r) + (1.0 - open_sky) * 0.15, 0.0, 1.0);
	a = mix(a, vec3(0.085, 0.095, 0.045) * (0.6 + 0.9 * g.b), m * 0.8) * (1.0 - 0.22 * low);
#ifdef ENV_RUIN
	float bare;
	a = ruin_skin(a, c, g.b, bare);
#endif
	mediump float ao = c.a * (0.25 + 0.75 * open_sky);     // niches keep their masonry readable
	mediump float wet = wetness * (0.4 + 0.6 * smoothstep(0.3, 0.7, g.a));
	mediump float lap = 1.0 - smoothstep(0.10, 0.17, v_brim + (c.g - 0.40) * 0.30 + (g.b - 0.5) * 0.09);      // lapped by the pool: dark, with a ragged edge
#if ENV_TIER == 2
	if (wetness > 0.0) {      // rain running down from the coping: dark tongues that never stand still, broad at the top and thin at the foot
		mediump float run = texture(grunge_tex, vec2((v_uv.x + v_uv.z * 2.0) * 0.55, v_pos.x * 0.055 + TIME * 0.030)).g;
		mediump float tongue = side * open_sky * smoothstep(0.62 - 0.05 * v_pos.x, 0.74 - 0.05 * v_pos.x, run + 0.10 * (g.a - 0.5) + 0.06 * weather.w);
		a *= 1.0 - 0.34 * tongue;
		wet = max(wet, tongue * 1.25 * wetness);
	}
#endif
	a *= 1.0 - 0.50 * max(wet, lap);
	mediump vec3 e = (a + 0.020) * amb * ao + a * c.a * v_gi;
#ifdef ENV_RUIN
	e = max(e, a * bare * (0.6 + 0.4 * c.a) * (amb_c * ruin_floor.x + bounce_color * ruin_floor.y));
	if (v_lump.w > 0.0) {
		e += ruin_rim(NORMAL, VIEW, VIEW_MATRIX);
	}
#endif
#if ENV_TIER == 2
	v_gloss = 0.024 * (1.0 - 0.4 * wet);
	ROUGHNESS = clamp(mix(d.b + 0.12 * (g.b - 0.5), wet_rough, max(wet, lap * 0.7) * 0.8), 0.12, 1.0);
	if (wetness > 0.0) {
		mediump float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		f *= f;
		e += wet_sky * mix(0.04 + 0.9 * f * f, 0.06 + 0.9 * f, 1.0 - side) * wet * ao;      // tops carry a film, sides only a gloss
	}
#else
	ROUGHNESS = 1.0;
#endif
	ALBEDO = a * mix(1.0, ao, 0.22) * v_fog.a;
	EMISSION = e * v_fog.a + v_fog.rgb;
}
