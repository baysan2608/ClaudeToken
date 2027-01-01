// Grass of the open land (WildGrass). Instances only say where in its patch a tuft stands; its height above the sea, whether it is there at all and
// how it bends comes from the picture of the ground (wild_common). UV.y runs from root to tip, COLOR.r is a number of every blade.
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "wild_common.gdshaderinc"
#include "env_push.gdshaderinc"
#include "env_wind.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform float patch_m = 8.0;
uniform float reach = 30.0;
uniform float flower = 0.0;
uniform float wind = 1.0;
uniform float wetness = 0.0;
uniform vec3 through = vec3(0.0);
uniform vec3 dry_tip = vec3(0.56, 0.46, 0.22);
uniform vec3 green_tip = vec3(0.24, 0.33, 0.10);
uniform vec3 dry_root = vec3(0.16, 0.14, 0.065);
uniform vec3 green_root = vec3(0.075, 0.115, 0.038);
uniform vec4 feet[4];
uniform vec4 storm = vec4(0.0);              // x, z, reach, how strong

varying mediump vec3 v_a;
varying mediump vec3 v_e;
varying mediump vec4 v_air;
varying mediump float v_up;

void vertex() {
	vec3 cell = MODEL_MATRIX[3].xyz;
	mat3 turn = mat3(MODEL_MATRIX);
	// every patch of the meadow has the tufts in another order
	vec2 id = floor(cell.xz / patch_m);
	vec2 lot = fract(sin(vec2(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)))) * 43758.5453);
	vec2 foot = (id + fract(cell.xz / patch_m + lot)) * patch_m;
	// the ground there: how high, how steep, what has happened to it
	vec2 c = floor(foot);
	vec2 f = foot - c;
	ivec2 i = ivec2(mod(c, GROUND));
	ivec2 j = ivec2(mod(c + 1.0, GROUND));
	float h00 = texelFetch(ground_tex, i, 0).r;
	float h11 = texelFetch(ground_tex, j, 0).r;
	float h10 = texelFetch(ground_tex, ivec2(j.x, i.y), 0).r;
	float h01 = texelFetch(ground_tex, ivec2(i.x, j.y), 0).r;
	float h = f.x > f.y ? h00 + (h10 - h00) * f.x + (h11 - h10) * f.y : h00 + (h11 - h01) * f.x + (h01 - h00) * f.y;
	vec2 slope = vec2(h10 + h11 - h00 - h01, h01 + h11 - h00 - h10) * 0.5;
	vec4 tone = wild_tone(foot);
	vec4 g1 = textureLod(grunge_tex, foot * 0.0061, 0.0);
	vec4 g2 = textureLod(grunge_tex, foot * 0.093, 1.0);
	float rag = g2.r - 0.5;
	float d = distance(foot, eye.xz);
	float there = 1.0 - smoothstep(reach * 0.72, reach * 0.97, d + reach * 0.16 * (INSTANCE_CUSTOM.y - 0.5));
	there *= 1.0 - smoothstep(0.55, 0.95, length(slope) + rag * 0.25);
	there *= smoothstep(0.45, 1.20, h + rag * 0.7);
	there *= 1.0 - smoothstep(0.18, 0.45, tone.r + rag * 0.4);
	float burnt = smoothstep(0.05, 0.45, tone.g + rag * 0.3);
	there *= mix(1.0, 0.42, burnt) * (1.0 - step(0.72, tone.g) * step(0.35, INSTANCE_CUSTOM.x));
	float patchy = smoothstep(0.22, 0.60, g1.g * 0.6 + g2.g * 0.55);
	float tall = mix(0.45, 1.25, patchy) * (1.0 - 0.45 * flower);
	if (flower > 0.5) there *= smoothstep(0.50, 0.62, g1.b * 0.5 + g2.b * 0.6);
	there *= smoothstep(1.3, 3.4, distance(vec3(foot.x, h + 0.3, foot.y), INV_VIEW_MATRIX[3].xyz));      // none right before the lens
	float k = there * tall;

	vec3 p = turn * VERTEX * k;
	float up = UV.y;
	float bend = up * up;
	vec3 w = vec3(foot.x, h, foot.y) + p;
	float t = TIME * (0.9 + 0.6 * wind);
	float gust = env_gust(vec3(foot.x, 0.0, foot.y), TIME);
	float wave = sin(t * 2.3 + dot(foot, vec2(0.55, 0.31)) + COLOR.r * 2.0);
	vec2 blow = WIND * (0.10 + 0.34 * gust + 0.10 * wave * (0.3 + gust)) * wind;
	blow += vec2(0.3, 0.9) * sin(t * 5.3 + COLOR.r * 31.0 + foot.x * 3.0) * 0.045 * (0.4 + gust);
	vec3 drift;
	vec4 thrown = env_pushed(vec3(foot.x, h, foot.y), drift);
	blow += thrown.xz * 0.9 + vec2(sin(push_clock * 31.0 + foot.x * 9.0), cos(push_clock * 27.0 + foot.y * 9.0)) * min(thrown.w, 1.0) * 0.25;
	if (storm.w > 0.0) {
		vec2 to = storm.xy - foot;
		float r = length(to);
		float s = storm.w * (1.0 - smoothstep(0.1 * storm.z, storm.z * 2.0, r));
		vec2 n = to / max(r, 1.0);
		blow += (vec2(n.y, -n.x) * 0.9 + n * 0.5) * s * (1.4 + 0.5 * sin(t * 13.0 + foot.x * 2.0 + COLOR.r * 6.0));
	}
	float trodden = 0.0;
	for (int q = 0; q < 4; q++) {
		vec2 from = foot - feet[q].xy;
		float r = length(from);
		float s = feet[q].w * (1.0 - smoothstep(0.35 * feet[q].z, feet[q].z, r));
		blow += from / max(r, 0.05) * s * 1.1;
		trodden = max(trodden, s);
	}
	float len = length(blow);
	blow *= min(1.0, 1.5 / max(len, 0.01));
	float high = p.y;
	w.xz += blow * bend * k * 0.42 * (turn[1].y);
	w.y -= min(len, 1.5) * bend * high * 0.34 + trodden * high * 0.45;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(there < 0.06 ? vec3(foot.x, h - 2.0, foot.y) : w, 1.0)).xyz;

	float dry = smoothstep(0.30, 0.72, g1.r + 0.35 * (g2.g - 0.5) + 0.22 * (COLOR.r - 0.5));
	vec3 root = mix(green_root, dry_root, dry);
	vec3 tip = mix(green_tip, dry_tip, dry) * (0.8 + 0.4 * COLOR.r);
	vec3 a = mix(root, tip, up);
	if (flower > 0.5) {
		vec3 bloom = INSTANCE_CUSTOM.z < 0.45 ? vec3(0.86, 0.80, 0.66) : (INSTANCE_CUSTOM.z < 0.8 ? vec3(0.85, 0.55, 0.10) : vec3(0.60, 0.24, 0.42));
		a = mix(a, bloom, step(0.80, up));
	}
	a = mix(a, vec3(0.018, 0.016, 0.015), burnt);
	a *= mix(vec3(1.0), vec3(0.62, 0.62, 0.60), max(tone.b, wetness * 0.6));
	a = mix(a, vec3(0.78, 0.84, 0.90), smoothstep(0.2, 0.7, tone.a) * (0.35 + 0.6 * up));
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 view = normalize(w - cam);
	v_air = wild_air(w, cam);
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y) + 0.35 * normalize(turn * NORMAL + 1e-4));
	float against = clamp(dot(view, sun_dir) * 0.5 + 0.5, 0.0, 1.0);
	against *= against * against;
	float deep = mix(0.30, 1.0, up);
	v_a = a * v_air.a * deep;
	v_e = a * (wild_ambient(vec3(0.0, 1.0, 0.0)) + shadow_fill) * deep * v_air.a + v_air.rgb;
	v_up = (0.25 + 0.75 * up) * (1.0 + 2.6 * against * (1.0 - burnt));
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(n, 0.0)).xyz);
}

void fragment() {
	ALBEDO = v_a;
	EMISSION = v_e;
	ROUGHNESS = 1.0;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}

void light() {
	mediump float nl = clamp((dot(NORMAL, LIGHT) + 0.5) * 0.6667, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * 0.31831 * nl * v_up);
}
