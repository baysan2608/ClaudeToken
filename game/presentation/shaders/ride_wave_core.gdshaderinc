// The wave a rider on Water stands in: a low bow that closes before his front foot, two crests that peel off to both sides and are higher on the outer
// side of the curve, a shallow run of water under both soles, and a wake that opens behind him and tears. One sheet along the line of the ride
// (ride_path.gdshaderinc), in the same water as the skin of WaterBody (clear_water).
//   mesh RideFX.sheet(): UV.x 0 bow .. 1 end of the wake, UV.y across
#include "res://presentation/shaders/water_surface.gdshaderinc"
#include "res://presentation/shaders/ride_path.gdshaderinc"
const float STEP = 0.42;
const float BOW = 0.92;            // m it runs before the middle of his feet
const float WAKE = 2.7;            // m behind them
const float HIGH = 0.27;           // m, a crest
uniform float swell = 1.0;         // 0 .. 1: how much of it stands
uniform float spill = 0.0;         // 0 .. 1: he is off it and it falls and runs out
uniform float seed = 0.0;
uniform float flow = 0.0;          // s

varying vec3 v_q;        // m along, across (-1 .. 1), m behind the rider
varying vec4 v_s;        // thick, foam, tear, height
varying vec3 v_along;

float lumps(vec2 q) {
	q *= TAU;
	return 0.21 * sin(q.x + 1.3 * sin(q.y * 0.71 + 0.9)) + 0.17 * sin(q.y * 1.13 - 1.1 * sin(q.x * 0.63 + 2.1)) + 0.12 * sin(q.x * 1.71 + q.y * 1.37 + 4.0);
}

vec3 wave(float u, float v, out Way w, out vec4 s, out float back) {
	float len = min(WAKE, 0.5 + ridden) * mix(1.0, 0.75, spill);
	back = mix(-BOW * (1.0 + 0.35 * spill), len, u);
	w = way_behind(back, STEP);
	float x = v * 2.0 - 1.0;
	float ax = abs(x);
	float sg = x < 0.0 ? -1.0 : 1.0;
	float in_bow = clamp((back + BOW) / BOW, 0.0, 1.0);
	float aft = clamp(back / max(len, 0.3), 0.0, 1.0);
	// what is rough about it stands on the floor while he passes: it travels backwards under him, a little slower than the floor
	float m = ridden * 0.72 - back + seed * 7.0;
	float big = lumps(vec2(m * 0.75, sg * 0.31 + seed));
	float mid = lumps(vec2(m * 1.7 + 0.2 * x, sg * 0.77 + flow * 0.4));
	float fine = lumps(vec2(m * 3.3 - 0.5 * x, x * 1.9 - flow * 0.8 + seed));
	float side = clamp(1.0 + 0.55 * w.turn * sg, 0.45, 1.4);
	float crest = HIGH * sqrt(in_bow) * mix(1.0, 0.10, smoothstep(0.10, 1.0, aft)) * side * (1.0 + 0.45 * big + 0.40 * mid) * mix(1.25, 1.0, smoothstep(0.35, 0.8, in_bow));
	float half_ = (0.10 + 0.36 * sqrt(in_bow) + 0.42 * aft) * mix(1.0, side, 0.25) * (1.0 + 0.6 * spill);
	float under = mix(crest * 0.92, 0.085 * (1.0 - 0.75 * aft) * (1.0 + 0.9 * mid), smoothstep(0.30, 0.78, in_bow));
	const float TOP = 0.62;                  // share of the sheet from the middle to the crest
	float h;
	float out_;
	if (ax < TOP) {
		float k = ax / TOP;
		h = mix(under, crest, k * k * (1.6 - 0.6 * k));
		out_ = half_ * k;
	} else {
		float k = (ax - TOP) / (1.0 - TOP);
		// it curls over: first out, then down, and runs out on the floor
		h = crest * (cos(k * 1.5707963) + 0.16 * sin(k * PI));
		out_ = half_ + (0.10 + 0.55 * crest) * (1.0 - pow(1.0 - k, 1.6)) + 0.10 * k * (0.5 + mid);
	}
	h += fine * 0.055 * smoothstep(0.0, 0.10, h) * (1.0 - 0.5 * aft);
	h = h * swell * (1.0 - 0.94 * smoothstep(0.0, 1.0, spill));
	vec3 p = w.at + w.right * (out_ * sg) + vec3(0.0, 0.02 + h, 0.0);
	// the crests lean the way they came from
	p -= w.dir * h * 0.35 * smoothstep(0.3, 1.0, in_bow);
	float at_crest = 1.0 - smoothstep(0.0, 0.30, abs(ax - TOP));
	s.x = 0.012 + 0.34 * h * (0.45 + 0.55 * smoothstep(0.0, 0.4, ax));
	s.y = 0.30 * at_crest * smoothstep(0.10, 0.30, h) + 0.55 * smoothstep(0.86, 1.0, ax) + 0.40 * smoothstep(0.35, 1.0, aft) + 0.35 * (1.0 - smoothstep(0.0, 0.25, in_bow)) + 0.35 * spill
			+ 0.25 * at_crest * abs(w.turn) * step(0.0, w.turn * sg);
	s.z = max(max(smoothstep(0.30, 0.97, aft) * 1.25, smoothstep(0.80, 1.0, ax) * 0.8), max(spill * 0.95, 1.0 - smoothstep(0.0, 0.10, in_bow)));
	s.w = h;
	return p;
}

void vertex() {
	Way w;
	Way w2;
	vec4 s;
	vec4 s2;
	float back;
	float b2;
	vec3 p = wave(UV.x, UV.y, w, s, back);
	vec3 pu = wave(UV.x + 0.012, UV.y, w2, s2, b2) - wave(UV.x - 0.012, UV.y, w2, s2, b2);
	vec3 pv = wave(UV.x, UV.y + 0.014, w2, s2, b2) - wave(UV.x, UV.y - 0.014, w2, s2, b2);
	vec3 n = cross(pu, pv);
	n = dot(n, n) > 1e-14 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	n = n.y < -0.25 ? -n : n;
	v_q = vec3(ridden * 0.72 - back, UV.y * 2.0 - 1.0, back);
	v_s = s;
	v_along = normalize(mat3(VIEW_MATRIX) * w.dir);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}

void fragment() {
	vec3 v = normalize(-VERTEX);
	vec3 n0 = normalize(NORMAL);
	n0 = dot(n0, v) < 0.0 ? -n0 : n0;
	vec2 q = vec2(v_q.y * 0.55, v_q.x * 0.80) + seed;
	vec4 a = texture(tear_tex, q * vec2(1.0, 0.8) + vec2(flow * 0.10 * sign(v_q.y), 0.0));
	vec4 b = texture(tear_tex, q * vec2(2.7, 2.1) + vec2(0.3 + flow * 0.22 * sign(v_q.y), 0.6));
	float left = a.b * 0.75 + b.b * 0.35 - v_s.z * 1.02 + 0.10;
	float al = smoothstep(0.0, 0.05 + fwidth(left), left);
	if (al < 0.02) {
		discard;
	}
	float rim = 1.0 - smoothstep(0.0, 0.26, left);
	vec3 along = normalize(v_along - n0 * dot(v_along, n0) + vec3(1e-5));
	vec3 across = cross(n0, along);
	vec2 sl = (a.gr - 0.5) * 1.3 + (b.gr - 0.5) * 0.7;
	vec3 n = normalize(n0 + along * sl.x + across * sl.y);
	float foam = clamp(v_s.y + 0.35 * rim, 0.0, 1.0);
	float froth = mix(b.a, a.a, clamp((-VERTEX.z - 3.0) / 6.0, 0.0, 1.0));
	foam *= smoothstep(0.15, 0.75, froth * 0.8 + 0.6 * foam);
	float thick = v_s.x * (0.65 + 0.7 * a.b);
	vec4 w = clear_water(n, v, VERTEX, SCREEN_UV, vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]), thick, foam, froth,
			normalize(mat3(VIEW_MATRIX) * sun_dir), normalize(VIEW_MATRIX[1].xyz));
#ifdef WATER_LITE
	// the floor cannot be seen through it here, only the warm sky on it: as thick as it is it keeps the teal that quality 1 and 2 get from below
	float body = (1.0 - foam * 0.8) * (0.35 + 0.65 * smoothstep(0.01, 0.10, thick));
	w.rgb = mix(w.rgb, dot(w.rgb, vec3(0.30, 0.55, 0.15)) * vec3(0.40, 1.16, 1.28), 0.58 * body);
#endif
	ALBEDO = w.rgb;
	ALPHA = w.a * al;
}
