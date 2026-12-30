// What a ride leaves on the floor, one ribbon from its start to under the rider's feet: 0 Earth (a furrow between two banks of broken ground, a
// heap before the slab), 1 Water (a wet lane), 2 Fire (soot with embers in it), 3 Air (dust swept to both sides). Lit like the marks of field_mark.
//   mesh RideFX.ribbon(): UV.x along, UV.y across
#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/ride_path.gdshaderinc"

const float STEP = 0.42;                 // as RideFX.STEP
const float HEAD = 0.30;                 // share of the ribbon that goes along with the rider ...
const float HEAD_M = 1.1;                // ... so far behind him
uniform int kind = 0;
uniform float half_wide = 0.6;           // m
uniform float nose = 0.5;                // m it reaches before the middle of his feet
uniform float live = 1.0;                // 1 while he rides, 0 afterwards: the heap before the slab slumps
uniform float keep = 9.0;                // s a place stays as it is ...
uniform float leave = 3.0;               // ... and how long it takes to go
uniform float gone = 0.0;                // 0 .. 1: its place is needed
uniform vec3 ground_tint = vec3(1.0);
uniform vec3 rock = vec3(0.27, 0.235, 0.195);
uniform vec3 dust = vec3(0.47, 0.40, 0.31);
uniform float gloss = 1.0;               // of what is wet: next to none at night, or the lane is a pale ribbon on black stone
uniform float soaked = 0.0;              // 1: it rains here
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;        // rock_detail: RG slope, B height, A grain
uniform sampler2D tear_tex : filter_linear_mipmap, repeat_enable;           // water_tear: RG slope, B when it tears, A froth

varying vec3 v_world;
varying vec4 v_k;        // x -1 .. 1 across, y m from the start, z age, w m behind the rider
varying vec4 v_w;        // x turn, y on stone, z how much is left, w height
varying vec3 v_n;

float bank(vec2 p, float x, float back, float age, float turn) {
	float left = 1.0 - smoothstep(keep, keep + leave, age);
	float d = textureLod(detail_tex, p * 0.50, 4.5).b;
	float e = textureLod(detail_tex, p.yx * 0.9 + 0.3, 4.2).b;
	float lump = clamp(0.85 + 3.4 * (d - 0.5) + 2.2 * (e - 0.5), 0.25, 1.6);          // (nothing shorter than two rows of the ribbon, or it stands up in spikes)
	float ax = abs(x);
	float side = smoothstep(0.34, 0.60, ax) * (1.0 - smoothstep(0.62, 1.0, ax)) * (1.0 + 0.55 * turn * sign(x));
	float h = 0.085 * side * lump * mix(1.35, 1.0, smoothstep(0.0, 0.5, age)) * left;
	// pushed up before the slab, highest where it bites, and falling off to both banks
	float heap = smoothstep(-nose, -nose + 0.34, back) * (1.0 - smoothstep(-0.36, -0.04, back)) * (1.0 - smoothstep(0.35, 0.95, ax));
	h += live * 0.115 * heap * (0.55 + 0.6 * lump);
	return h;
}

void vertex() {
	float u = UV.x;
	float x = UV.y * 2.0 - 1.0;
	Way w;
	float back;
	if (u < 1.0 - HEAD) {
		// places that are laid lie still: the ribbon does not slide under them while it grows
		float f = u / (1.0 - HEAD) * float(SPOTS - 1);
		float last = float(spots - 1);
		float upto = HEAD_M < reach ? last - HEAD_M / max(reach, 1e-3) : last - 1.0 - (HEAD_M - reach) / STEP;
		f = min(f, max(upto, 0.0));
		w = way_at(f);
		back = f >= last - 1.0 ? (last - f) * reach : reach + (last - 1.0 - f) * STEP;
		w.m = ridden - back;
	} else {
		back = mix(min(HEAD_M, ridden), -nose, (u - 1.0 + HEAD) / HEAD);
		w = way_behind(back, STEP);
	}
	float wide = half_wide * mix(0.45, 1.0, smoothstep(0.0, 0.9, w.m)) * mix(0.60, 1.0, smoothstep(-nose, -nose + 0.45, back));
	// never two straight lines: it is wider and narrower, and begins as a point
	wide *= 0.86 + 0.75 * (textureLod(detail_tex, vec2(w.m * 0.23, w.at.x * 0.1 + 0.4 * step(0.0, x)), 4.0).b - 0.3);
	wide *= smoothstep(-0.05, 0.75, w.m);
	if (kind == 0) {
		wide *= 1.0 + 0.40 * live * smoothstep(-0.62, -0.30, back) * (1.0 - smoothstep(0.35, 0.90, back));      // room for the dark gap round the slab
	}
	if (kind == 3) {
		wide *= mix(0.7, 1.25, 1.0 - exp(-w.age * 2.0));
	}
	vec3 p = w.at + w.right * x * wide;
	float h = 0.0;
	vec3 n = vec3(0.0, 1.0, 0.0);
	if (kind == 0) {
		h = bank(p.xz, x, back, w.age, w.turn);
		float e = 0.05;
		float hr = bank(p.xz + w.right.xz * e, x + e / wide, back, w.age, w.turn);
		float hf = bank(p.xz + w.dir.xz * e, x, back - e, w.age, w.turn);
		n = normalize(vec3(0.0, 1.0, 0.0) - (w.right * (hr - h) + w.dir * (hf - h)) / e);
	}
	p.y += 0.014 + h;
	v_world = p;
	v_k = vec4(x, w.m, w.age, back);
	v_w = vec4(w.turn, w.stone, (1.0 - smoothstep(keep, keep + leave, w.age)) * (1.0 - gone), h);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	v_n = NORMAL;
	TANGENT = normalize(mat3(VIEW_MATRIX) * vec3(1.0, 0.0, 0.0));
	BINORMAL = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 0.0, 1.0));
}

void fragment() {
	float x = v_k.x;
	float ax = abs(x);
	float age = v_k.z;
	vec2 p = v_world.xz;
	float left = v_w.z * smoothstep(0.35, 0.65, v_w.y);
	float ends = smoothstep(0.0, 0.5, v_k.y) * smoothstep(-nose, -nose + 0.16, v_k.w);
	vec4 d = texture(detail_tex, p * 1.15);
	vec4 e = texture(detail_tex, p.yx * 0.37 + 0.2);
	vec3 alb;
	vec2 slope = vec2(0.0);
	float a;
	float rough = 0.95;
	float spec = 0.15;
	vec3 em = vec3(0.0);
	if (kind == 0) {
		float open = 1.0 - smoothstep(0.26 + 0.20 * e.b, 0.52 + 0.20 * e.b, ax / max(left, 0.05));
		float crumbs = smoothstep(0.004, 0.022, v_w.w);
		vec3 broken = rock * ground_tint * (1.15 + 1.6 * d.b * d.a + 1.0 * smoothstep(0.55, 0.9, d.a));
		alb = mix(broken, vec3(0.085, 0.070, 0.055) * (0.6 + 0.9 * d.b), open * (1.0 - 0.8 * crumbs));
		a = max(open * 0.90, max(crumbs, 0.80 * smoothstep(0.52, 0.78, d.b + 0.35 * (e.b - 0.5) + 0.55 * (1.0 - ax))));
		// the open ground it has just broken lies dark all round the slab, so its rim shows on pale paving
		float gap = live * smoothstep(-0.60, -0.42, v_k.w) * (1.0 - smoothstep(0.35, 0.85, v_k.w)) * (1.0 - smoothstep(0.62, 0.90, ax + 0.30 * (e.b - 0.5)));
		alb = mix(alb, vec3(0.034, 0.027, 0.021) * (0.6 + 0.9 * d.b), 0.92 * gap);
		a = max(a, 0.95 * gap);
		a *= smoothstep(1.0, 0.80 - 0.25 * e.b, ax) * smoothstep(0.0, 0.25, left);
		slope = (d.rg - 0.5) * 2.4 + (e.rg - 0.5) * 1.2;
		alb *= mix(1.0, 0.62, soaked);
		rough = mix(0.95, 0.45, soaked);
	} else if (kind == 1) {
		vec4 t = texture(tear_tex, vec2(x * 0.42 + 0.03 * v_k.y, v_k.y * 0.50));
		vec4 s = texture(tear_tex, vec2(v_k.y * 1.3, x * 0.8 + 0.4));
		float dry = 1.0 - left;
		float shore = 0.80 + 0.30 * (e.b - 0.5) + 0.22 * (t.b - 0.5) - 0.75 * dry;
		float wet = smoothstep(shore + 0.05, shore - 0.24, ax);
		float film = smoothstep(shore - 0.12, shore - 0.34, ax) * (1.0 - smoothstep(1.5, 5.0, age));
		float fresh = 1.0 - smoothstep(0.15, 1.1, age);
		float foam = fresh * smoothstep(0.42, 0.80, t.a * 0.7 + s.a * 0.5 + 0.25 * smoothstep(0.35, 0.80, ax) - 0.35 * (1.0 - fresh)) * wet;
		alb = mix(vec3(0.010, 0.012, 0.013), vec3(0.62, 0.68, 0.72), foam);
		a = max(wet * mix(0.56, 0.72, film), foam * 0.75) * min(left * 1.6, 1.0);
		slope = (t.rg - 0.5) * 0.35 * fresh + (d.rg - 0.5) * 0.10 * (1.0 - film);
		rough = mix(0.42, mix(0.30, 0.10, gloss), film) + 0.5 * foam;
		spec = mix(0.10, 0.75, gloss);
	} else if (kind == 2) {
		float edge = 0.72 + 0.75 * (e.b - 0.5) + 0.45 * (d.b - 0.5);
		float soot = smoothstep(edge + 0.18, edge - 0.40, ax);
		float hot = exp(-age * 2.6);
		float seam = smoothstep(0.58, 0.86, d.a * 0.55 + e.b * 0.45 + 0.30 * hot) * smoothstep(0.75, 0.1, ax);
		alb = vec3(0.013, 0.011, 0.010);
		a = soot * mix(0.86, 0.70, d.b) * left;
		float T = clamp(seam * (0.25 + 0.95 * hot) * exp(-age * 0.9), 0.0, 1.0);
		em = vfx_blackbody(T * 0.92) * smoothstep(0.05, 0.35, T) * 1.1;
	} else {
		// bare in the middle, and what lay there in two low lines beside it that thin out as they settle
		vec4 t = texture(tear_tex, vec2(v_k.y * 0.33, x * 0.30 + 0.2));
		float line_ = smoothstep(0.38, 0.66, ax + 0.18 * (e.b - 0.5)) * smoothstep(1.0, 0.72, ax);
		float bare = 1.0 - smoothstep(0.15, 0.62, ax + 0.25 * (e.b - 0.5));
		alb = mix(dust * ground_tint * (0.85 + 0.35 * d.b), dust * 0.16, bare / max(bare + line_, 1e-3));
		a = (line_ * smoothstep(0.10, 0.95, t.b * 0.5 + d.b * 0.6) * 0.50 + bare * 0.26 * (0.6 + 0.6 * e.b)) * left;
		rough = 1.0;
		spec = 0.0;
	}
	if (kind == 0 && a * ends < 0.03) {
		discard;                     // (it writes depth: banks and heap stand before one another)
	}
	NORMAL = normalize(v_n + (TANGENT * slope.x + BINORMAL * slope.y));
	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = em;
	ALPHA = clamp(a * ends * (kind == 0 ? 1.0 - gone : 1.0), 0.0, 1.0);
}
