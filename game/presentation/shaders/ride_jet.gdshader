// The fire that pushes a rider: three jets in one draw, the strong one from the rear sole along the floor, a short one from each palm. Each is a tube of
// gas along a bow (so it bends with the curve), torn into tongues at its skin and its end. Colours and gas as in fire_jet.gdshader.
//   mesh RideFX.tubes(): UV.x root .. head, UV.y round the axis, UV2.x which jet
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_back, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;    // R fbm, G ridges, B cells (tileable)
uniform vec3 sole = vec3(0.0);          // where the jets come out, world
uniform vec3 palm_l = vec3(0.0);
uniform vec3 palm_r = vec3(0.0);
uniform vec3 dir = vec3(0.0, 0.0, -1.0);
uniform float turn = 0.0;       // -1 .. 1: how hard he turns, + to the left; the jets bend with it
uniform float grown = 1.0;      // share of their length
uniform float burn = 1.0;       // 0 .. 1
const float LONG[3] = {1.45, 0.62, 0.62};          // m
const float GIRTH[3] = {0.21, 0.105, 0.105};
uniform float run = 0.0;        // m the gas has moved
uniform float seed = 0.0;
uniform float floor_y = 0.0;

varying vec3 v_n;
varying vec4 v_q;               // u, round, m along, seed of this jet
varying vec2 v_b;               // burn, side

// The bow of a jet: that of the sole runs along the floor, those of the palms go back and down.
void bow(int id, out vec3 p0, out vec3 p1, out vec3 p2) {
	float l = LONG[id] * grown;
	p0 = id == 0 ? sole : id == 1 ? palm_l : palm_r;
	p2 = p0 - dir * l + cross(dir, vec3(0.0, 1.0, 0.0)) * (turn * l * 0.22);
	p2.y = id == 0 ? floor_y + 0.10 : p0.y - 0.16 * l;
	p1 = p0 - dir * (l * 0.5);
	p1.y = mix(p0.y, p2.y, 0.7);
}

vec3 skin(int id, float u, float a, out vec3 axis) {
	vec3 p0;
	vec3 p1;
	vec3 p2;
	bow(id, p0, p1, p2);
	float on = burn;
	float girth = GIRTH[id] * mix(0.4, 1.0, on);
	float len = distance(p0, p1) + distance(p1, p2);
	float sd = seed + float(id) * 0.37;
	float rnd = a / TAU;
	float t = textureLod(noise_tex, vec2(rnd * 2.0 + sd, u * len * 0.30 - run * 0.30), 4.0).r;
	float k = u * mix(0.35, 1.0, on) * (1.0 + smoothstep(0.35, 1.0, u) * (t - 0.45) * 0.9);
	vec3 c = mix(mix(p0, p1, k), mix(p1, p2, k), k);
	axis = normalize(mix(p1 - p0, p2 - p1, min(k, 1.0)) + vec3(1e-5));
	vec3 r0 = normalize(cross(axis, vec3(0.0, 1.0, 0.02)));
	vec3 r1 = cross(r0, axis);
	float n = textureLod(noise_tex, vec2(rnd * 2.0 + sd, u * len * 0.55 - run * 0.34), 1.0).r;
	float m = textureLod(noise_tex, vec2(rnd * 3.0 - sd * 1.7, u * len * 1.0 - run * 0.62), 1.0).r;
	float r = girth * (0.34 + 0.66 * pow(clamp(u * 1.5, 0.0, 1.0), 0.7)) * (0.45 + 0.80 * n + 0.42 * m);
	r *= sqrt(max(1.0 - pow(clamp((u - 0.45) / 0.55, 0.0, 1.0), 2.0), 0.0)) * smoothstep(0.0, 0.04, u + 0.012);
	c += vec3(0.0, 1.0, 0.0) * u * u * 0.16 * len;            // hot gas goes up
	vec3 p = c + (r0 * cos(a) + r1 * sin(a)) * r;
	p.y = max(p.y, floor_y + 0.015 + 0.10 * (p.y - floor_y));
	return p;
}

void vertex() {
	int id = int(UV2.x + 0.5);
	float a = UV.y * TAU;
	vec3 ax;
	vec3 a2;
	vec3 p = skin(id, UV.x, a, ax);
	vec3 pu = skin(id, min(UV.x + 0.03, 1.0), a, a2) - skin(id, max(UV.x - 0.03, 0.0), a, a2);
	vec3 pa = skin(id, clamp(UV.x, 0.02, 0.97), a + 0.15, a2) - skin(id, clamp(UV.x, 0.02, 0.97), a - 0.15, a2);
	vec3 r0 = normalize(cross(ax, vec3(0.0, 1.0, 0.02)));
	vec3 out_ = r0 * cos(a) + cross(r0, ax) * sin(a);
	vec3 n = cross(pu, pa);
	n = dot(n, n) > 1e-12 ? normalize(n) : out_;
	n = dot(n, out_) < 0.0 ? -n : n;
	vec3 b0;
	vec3 b1;
	vec3 b2;
	bow(id, b0, b1, b2);
	float len = distance(b0, b1) + distance(b1, b2);
	v_q = vec4(UV.x, UV.y, UV.x * len, seed + float(id) * 0.37);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	v_n = normalize(mat3(VIEW_MATRIX) * n);
	NORMAL = v_n;
	v_b = vec2(burn, 1.0 - smoothstep(0.55, 0.96, abs(dot(normalize(VERTEX), normalize(mat3(VIEW_MATRIX) * ax)))));
	if (burn < 0.02) {
		VERTEX = vec3(0.0, 0.0, 10.0);
	}
}

void fragment() {
	float nv = clamp(dot(normalize(v_n), normalize(VIEW)), 0.0, 1.0);
	float a = texture(noise_tex, vec2(v_q.y * 3.0 + v_q.w * 1.3, v_q.z * 0.95 - run * 0.74)).r;
	float b = texture(noise_tex, vec2(v_q.y * 7.0 - v_q.w, v_q.z * 2.3 - run * 1.45)).g;
	float c = texture(noise_tex, vec2(v_q.y * 5.0 + 0.4, v_q.z * 1.6 - run * 1.10 + v_q.w)).b;
	float gas = a * 0.58 + b * 0.28 + (1.0 - c) * 0.22;
	float end = smoothstep(0.30, 1.0, v_q.x);
	float streak = texture(noise_tex, vec2(v_q.y * 4.0 + v_q.w * 2.1, v_q.z * 0.6 - run * 0.66)).r;
	float eat = 0.02 + 0.80 * end * end + 0.55 * (1.0 - v_b.x);
	float m = pow(nv, 0.85) * 0.92 + (gas - 0.52) * mix(1.05, 1.40, v_b.y) + (streak - 0.50) * 1.6 * end - eat;
	float body = smoothstep(0.0, 0.42, m) * smoothstep(0.02, 0.26, nv + 0.10 * (1.0 - end));
	float heat = smoothstep(0.04, 0.95, m) * mix(1.0, 0.75, end);
	heat *= mix(mix(0.82, 0.62, v_b.y), 1.0, smoothstep(0.34, 0.62, b * 0.6 + a * 0.4));
	float core = smoothstep(0.50, 0.92, heat) * (1.0 - 0.85 * smoothstep(0.30, 0.85, v_q.x));
	vec3 col = vfx_blackbody(0.50 + 0.31 * smoothstep(0.0, 0.75, heat) + 0.19 * core);
	float al = body * mix(0.62, 0.93, smoothstep(0.0, 0.4, heat)) * smoothstep(0.7, 2.2, -VERTEX.z);
	ALBEDO = col * al;
	ALPHA = al;
}
