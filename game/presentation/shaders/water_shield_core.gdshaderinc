// Guarding water: the water a fighter has at hand, thrown up before the chest as a sheet and held there. It leaves the hand and is as wide as it
// gets within an eighth of a second, its rim first: a rope of water two or three centimetres thick that bends what is behind it most, and by which
// the guard is read. Inside it is a film that runs down in folds, clear enough to see the opponent through. Let go, it tears from the middle.
// VERTEX = unit dome patch, UV = (-1..1, -1..1) across the sheet.
#define PANE
#include "res://presentation/shaders/water_surface.gdshaderinc"
uniform float flow = 0.0;
uniform float open01 = 1.0;
uniform float torn = 0.0;        // 0 whole .. 1 gone
uniform float size = 0.9;        // m from the middle to the rim
uniform float hit01 = 0.0;       // impact ripple phase 0..1 (0 = none)
uniform vec2 hit_at = vec2(0.0);
const vec2 HAND = vec2(0.10, -0.22);       // where in the sheet the hand is

varying vec2 v_c;
varying vec3 v_right;
varying vec3 v_up;

float wave(vec2 c) {
	float w = sin(c.y * 7.0 - flow * 6.0 + sin(c.x * 4.0 + flow * 2.0)) * 0.014 + sin(c.x * 9.0 + c.y * 3.0 + flow * 4.0) * 0.010;
	if (hit01 > 0.0) {
		float d = distance(c, hit_at) - hit01 * 1.8;
		w += sin(d * 16.0) * exp(-d * d * 16.0) * 0.10 * (1.0 - hit01);
	}
	return w;
}

void vertex() {
	vec2 c = UV;
	VERTEX.xy = mix(HAND, VERTEX.xy, open01);
	VERTEX.y -= torn * torn * (0.35 + 0.3 * sin(c.x * 5.0 + 1.0));                   // what is let go falls
	VERTEX += NORMAL * wave(c);
	v_c = c;
	v_right = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_up = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	vec3 v = normalize(VIEW);
	vec3 n0 = normalize(NORMAL);
	if (dot(n0, v) < 0.0) {
		n0 = -n0;
	}
	vec2 c = v_c;
	vec4 a = texture(tear_tex, vec2(c.x * 0.62, c.y * 0.34 + flow * 0.42) * size);           // everything runs down
	vec4 b = texture(tear_tex, vec2(c.x * 1.7 + 0.4, c.y * 0.75 + flow * 0.95) * size);
	// outline: round but never even, lower on the sides, and it wanders
	float an = atan(c.y, c.x);
	float edge = 0.84 + 0.045 * sin(an * 3.0 + flow * 1.3) + 0.030 * sin(an * 5.0 - flow * 2.1 + 1.0) + 0.020 * sin(an * 11.0 + flow * 3.0);
	edge *= 1.0 + 0.16 * smoothstep(0.35, -0.95, c.y / max(length(c), 1e-3)) * sin(c.x * 13.0 + 1.7 * sin(c.x * 5.0 + flow));       // below it runs out in strings
	float d = (edge - length(c)) * size;                    // m inside the outline
	vec2 out_c = c / max(length(c), 1e-3);
	float hem = smoothstep(-0.25, -0.9, out_c.y);           // below, the rope is thinner and lets strings go
	float rope = mix(0.066, 0.034, hem) * (1.0 + 0.38 * sin(an * 9.0 - flow * 5.0) + 0.42 * sin(an * 4.0 + flow * 2.0 + 0.7 * sin(an * 2.0)));
	float k = d / rope;                                     // 0 at the outline .. 1 where the rope goes over into the film
	float film = step(1.0, k);
	float round_ = clamp(k * 2.0 - 1.0, -1.0, 1.0);           // across the rope: -1 .. 1
	float px = fwidth(d);
	float al = smoothstep(0.0, max(px, 0.004), d);
	// the end: it opens in the middle and the holes run outwards
	float cut = torn * 1.5 - 0.55 * length(c - HAND);
	// it is poured, not cast: the film breaks into holes that run down with it, few above, many below, where it ends in strings
	float gaps = (0.13 + 0.42 * smoothstep(0.25, -0.75, c.y)) * smoothstep(0.7, 1.8, k) * open01;
	float left = a.b * 0.65 + b.b * 0.35 - max(cut * step(0.001, torn), gaps);
	al *= smoothstep(0.0, fwidth(left) + 0.03, left);
	if (al < 0.02) {
		discard;
	}
	float rim = (1.0 - smoothstep(0.0, 0.16, left)) * step(0.001, gaps + torn);
	vec3 outward = v_right * out_c.x + v_up * out_c.y;
	float drift = a.a - 0.4;
	// the folds it runs down in: heavy ones, not evenly apart, and between them hardly anything
	float ph = c.x * 8.0 + drift * 2.0 + 1.4 * sin(c.x * 3.1 + 0.8 * sin(flow * 0.8)) + 0.5 * sin(c.y * 3.0 + flow * 2.6);
	float fold = smoothstep(0.35, 1.0, sin(ph));
	float slope = cos(ph) * smoothstep(0.0, 0.6, sin(ph)) * 0.75;
	vec3 n = n0 + v_right * (slope + (a.r - 0.5) * 0.9 + (b.r - 0.5) * 0.35) + v_up * ((a.g - 0.5) * 0.5 + (b.g - 0.5) * 0.25);
	n = mix(n0 - outward * round_ * 1.25 + v_right * (b.r - 0.5) * 1.3 + v_up * (b.g - 0.5) * 1.3, n, film);
	n = normalize(n);
	float thick = mix(rope * sqrt(max(1.0 - round_ * round_, 0.0)), 0.003 + 0.004 * b.b + 0.030 * fold, film) + 0.012 * rim;
	float foam = 0.45 * smoothstep(0.45, 0.95, b.a) * (0.25 + 0.75 * smoothstep(0.22, 0.0, d)) + 0.18 * rim + 0.5 * torn;
	if (hit01 > 0.0) {
		float r = distance(c, hit_at) - hit01 * 1.8;
		foam += exp(-r * r * 49.0) * (1.0 - hit01) * 0.7;
	}
	vec3 sun_v = normalize(mat3(VIEW_MATRIX) * sun_dir);
	vec4 w = clear_water(n, v, VERTEX, SCREEN_UV, vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]), thick, foam, b.a, sun_v, normalize(VIEW_MATRIX[1].xyz));
	// a little of the sky in the film, so that one sees from behind that something stands there
	vec3 c1 = mix(w.rgb, (sky_top * 0.75 + sky_low * 0.25) * 0.85, mix(0.05, 0.03 + 0.05 * fold, film) * (1.0 - torn));
	ALBEDO = c1;
	ALPHA = clamp(w.a * al, 0.0, 1.0);
}
