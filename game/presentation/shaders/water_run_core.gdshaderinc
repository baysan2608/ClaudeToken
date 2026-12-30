// What fell off somebody and runs on along the floor the way the blow went: ONE fan, a film of water behind a low swell that rolls outward, torn from
// within as it runs dry. Seen from nine metres off and nearly flat it is the swell that tells, dark in its body and pale along its crest.
//   mesh RideFX.tubes(): UV.x 0 where he stands .. 1 the swell, UV.y across the fan
#include "res://presentation/shaders/water_surface.gdshaderinc"
uniform vec3 at = vec3(0.0);            // on the floor, a little before his feet
uniform vec3 dir = vec3(0.0, 0.0, -1.0);
uniform vec3 room = vec3(2.0);           // m it may run: to the left, ahead, to the right (a wall or the pool ends it)
uniform float run = 0.0;                // 0 .. 1 of that
uniform float fall = 0.0;               // 0 .. 1: it runs dry
uniform float seed = 0.0;
const float SPAN = 1.40;                // rad to either side
const float HIGH = 0.17;                // m, the swell

varying vec4 v_s;        // thick, foam, tear, height
varying vec2 v_q;        // m, for what lies on the skin
varying vec3 v_out;

float lumps(float a) {
	a *= TAU;
	return 0.5 * sin(a + 1.4 * sin(a * 0.43 + 1.0)) + 0.35 * sin(a * 1.9 + 2.0) + 0.15 * sin(a * 3.7 + 0.6);
}

vec3 fan(float u, float v, out vec4 s, out vec3 out_, out float m) {
	float x = v * 2.0 - 1.0;
	float phi = x * SPAN;
	out_ = dir * cos(phi) + cross(dir, vec3(0.0, 1.0, 0.0)) * sin(phi);
	float l = lumps(x * 0.9 + seed * 5.0);
	float l2 = lumps(x * 2.3 - seed * 3.0);
	float reach = x < 0.0 ? mix(room.y, room.x, -x) : mix(room.y, room.z, x);
	m = reach * run * (1.0 - 0.22 * x * x + 0.13 * l + 0.05 * l2) * u;
	float side = 1.0 - smoothstep(0.80, 1.0, abs(x));
	float lip = smoothstep(0.55, 0.84, u + 0.05 * l2) * (1.0 - smoothstep(0.88, 1.0, u));
	float h = HIGH * lip * (0.85 + 0.45 * l + 0.25 * l2) * mix(0.35, 1.0, side) * (1.0 - 0.88 * fall) * smoothstep(0.0, 0.25, run);
	h = max(h, 0.0);
	s.x = 0.012 + 0.95 * h;
	s.y = 0.65 * smoothstep(0.90, 1.0, u) + 0.50 * smoothstep(0.62, 1.0, h / HIGH) + 0.10;
	s.z = max(max((1.0 - smoothstep(0.10, 0.62, u)) * (0.45 + 0.55 * run), smoothstep(0.90, 1.0, u) * 0.75), max(fall, smoothstep(0.82, 1.0, abs(x))));
	s.w = h;
	return at + out_ * m + vec3(0.0, 0.022 + h, 0.0);
}

void vertex() {
	vec4 s;
	vec4 s2;
	vec3 o;
	vec3 o2;
	float m;
	float m2;
	vec3 p = fan(UV.x, UV.y, s, o, m);
	vec3 n = cross(fan(UV.x + 0.02, UV.y, s2, o2, m2) - fan(UV.x - 0.02, UV.y, s2, o2, m2), fan(UV.x, UV.y + 0.02, s2, o2, m2) - fan(UV.x, UV.y - 0.02, s2, o2, m2));
	n = dot(n, n) > 1e-14 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	v_s = s;
	v_q = vec2((UV.y * 2.0 - 1.0) * SPAN * 1.2, m - run * 1.4);
	v_out = normalize(mat3(VIEW_MATRIX) * o);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (n.y < 0.0 ? -n : n));
}

void fragment() {
	vec3 v = normalize(-VERTEX);
	vec3 n0 = normalize(NORMAL);
	n0 = dot(n0, v) < 0.0 ? -n0 : n0;
	vec4 a = texture(tear_tex, v_q * vec2(0.9, 0.7) + seed);
	vec4 b = texture(tear_tex, v_q * vec2(2.3, 1.7) + vec2(0.3, 0.6) + seed);
	float left = a.b * 0.75 + b.b * 0.35 - v_s.z * 1.02 + 0.10;
	float al = smoothstep(0.0, 0.05 + fwidth(left), left);
	if (al < 0.02) {
		discard;
	}
	float rim = 1.0 - smoothstep(0.0, 0.22, left);
	vec3 along = normalize(v_out - n0 * dot(v_out, n0) + vec3(1e-5));
	vec2 sl = (a.gr - 0.5) * 1.2 + (b.gr - 0.5) * 0.6;
	vec3 n = normalize(n0 + along * sl.x + cross(n0, along) * sl.y);
	float froth = mix(b.a, a.a, clamp((-VERTEX.z - 3.0) / 6.0, 0.0, 1.0));
	float foam = clamp(v_s.y + 0.45 * rim, 0.0, 1.0);
	foam *= smoothstep(0.10, 0.70, froth * 0.8 + 0.6 * foam);
	vec4 w = clear_water(n, v, VERTEX, SCREEN_UV, vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]), v_s.x * (0.65 + 0.7 * a.b), foam, froth,
			normalize(mat3(VIEW_MATRIX) * sun_dir), normalize(VIEW_MATRIX[1].xyz));
#ifdef WATER_LITE
	w.rgb = mix(w.rgb, dot(w.rgb, vec3(0.30, 0.55, 0.15)) * vec3(0.40, 1.16, 1.28), 0.62 * (1.0 - foam * 0.8));          // (as in ride_wave_core: nothing under it to give it its teal)
#endif
	ALBEDO = w.rgb;
	ALPHA = w.a * al;
}
