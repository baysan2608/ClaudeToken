// The body of a flame: one closed tube of burning gas along a line, torn into tongues at its skin and its head. The gas is thick where
// the eye looks through the middle and thin at the rim, so the middle burns yellow-orange, the skin deep orange and the last wisps go dark
// red-brown. It covers what is behind it (premultiplied): against a bright court the flame keeps its colour and gets a dark edge
// instead of bleaching to cream. One layer (back faces culled).
//   VfxMesh.fire_tube(): UV.x = 0 root .. 1 head, UV.y = round the axis. Node: +Y is the axis, metres.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_back, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;    // R fbm, G ridges, B cells (tileable)
uniform float root = 0.0;            // metres from the origin to the burning end nearest the hand
uniform float head = 1.0;            // metres to the head
uniform float girth = 0.3;           // radius of the fattest part
uniform float run = 0.0;             // metres the gas has moved (scrolls the tongues)
uniform float burn = 0.0;            // 0 fresh .. 1 burnt out
uniform float seed = 0.0;
uniform float lift = 0.0;            // metres the hot gas has risen at the head
uniform float splay = 0.0;           // 1 = pressed flat against something at the head
uniform float bright = 1.0;
uniform float grain = 1.0;           // finer tongues for a small flame
uniform vec3 up_local = vec3(0.0, 1.0, 0.0);     // world up in the node's space

varying float v_u;
varying vec2 v_q;                    // noise space: x round the axis, y metres along the gas
varying float v_tip;
varying vec3 v_n;
varying float v_side;                // 1 = seen from the side, 0 = looking along the jet, where the same noise is squeezed into grain

vec3 skin(float u, float a, out float tip) {
	float len = max(head - root, 0.02);
	float s = u * len;
	vec2 dir = vec2(cos(a), sin(a));
	// big lobes rolling along the skin, stretched with the flow
	float turn = a / 6.2831853;
	float n = textureLod(noise_tex, vec2(turn * 2.0 + seed, (root + s) * 0.34 * grain - run * 0.30), 1.0).r;
	float m = textureLod(noise_tex, vec2(turn * 3.0 - seed * 1.7, (root + s) * 0.62 * grain - run * 0.52), 1.0).r;
	float swell = pow(clamp(u * 1.08, 0.0, 1.0), 0.62);
	float r = girth * (0.20 + 0.80 * swell);
	r *= 0.50 + 0.72 * n + 0.38 * m;
	r *= sqrt(max(1.0 - pow(clamp((u - 0.62) / 0.38, 0.0, 1.0), 2.0), 0.0)) * smoothstep(0.0, 0.05, u + 0.012);
	r *= mix(1.0, 1.0 + 1.5 * smoothstep(0.70, 0.97, u), splay);
	// the head runs out in tongues of different reach
	tip = smoothstep(0.35, 1.0, u);
	// read from a small mip: a tongue is several segments wide. One vertex pulled out alone is a flat splinter.
	float t = textureLod(noise_tex, vec2(turn * 2.0 + seed, (root + s) * 0.20 * grain - run * 0.30), 4.0).r;
	s += tip * (t - 0.45) * 0.95 * (1.0 - splay) * len;
	vec3 p = vec3(dir.x * r, root + s, dir.y * r);
	// the column snakes a little and its hot end floats up
	float w = (root + s) * 2.6 * grain - run * 1.6 + seed * 6.0;
	p.xz += vec2(sin(w), cos(w * 0.83 + 1.0)) * girth * 0.20 * u;
	p += up_local * lift * u * u;
	return p;
}

void vertex() {
	float a = UV.y * 6.2831853;
	float tip;
	float t2;
	vec3 p = skin(UV.x, a, tip);
	vec3 pu = skin(min(UV.x + 0.03, 1.0), a, t2) - skin(max(UV.x - 0.03, 0.0), a, t2);
	vec3 pa = skin(clamp(UV.x, 0.02, 0.97), a + 0.15, t2) - skin(clamp(UV.x, 0.02, 0.97), a - 0.15, t2);
	vec3 n = cross(pu, pa);
	n = dot(n, n) > 1e-12 ? normalize(n) : vec3(cos(a), 0.0, sin(a));
	n = dot(n, vec3(cos(a), 0.0, sin(a))) < 0.0 ? -n : n;
	v_u = UV.x;
	v_tip = tip;
	v_q = vec2(UV.y, p.y * grain);
	VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz;
	v_n = normalize(mat3(MODELVIEW_MATRIX) * n);
	NORMAL = v_n;
	v_side = 1.0 - smoothstep(0.55, 0.96, abs(dot(normalize(VERTEX), normalize(mat3(MODELVIEW_MATRIX) * vec3(0.0, 1.0, 0.0)))));
}

void fragment() {
	float nv = clamp(dot(normalize(v_n), normalize(VIEW)), 0.0, 1.0);
	// licking tongues: ridged noise drawn out along the flow, two sizes, the small one faster
	float a = texture(noise_tex, vec2(v_q.x * 3.0 + seed * 1.3, v_q.y * 0.62 - run * 0.74)).r;
	float b = texture(noise_tex, vec2(v_q.x * 7.0 - seed, v_q.y * 1.55 - run * 1.45)).g;
	float c = texture(noise_tex, vec2(v_q.x * 5.0 + 0.4, v_q.y * 1.10 - run * 1.10 + seed)).b;
	float gas = a * 0.58 + b * 0.28 + (1.0 - c) * 0.22;
	float thick = pow(nv, 0.85);
	// The head has no outline of its own: long streaks decide how far each tongue reaches, so the end of the mesh is never seen.
	float end = smoothstep(0.48, 1.0, v_u) * (1.0 - 0.7 * splay);
	float streak = texture(noise_tex, vec2(v_q.x * 4.0 + seed * 2.1, v_q.y * 0.40 - run * 0.66)).r;
	float eat = mix(0.04, 0.55, smoothstep(0.12, 1.0, burn)) + 0.78 * end * end;       // burns out from the head and the thin places,
	eat += 0.80 * smoothstep(0.10, 0.75, burn) * (1.0 - smoothstep(0.0, 0.45, v_u));      // and from the end that has let go of the hand
	float m = thick * 0.92 + (gas - 0.52) * mix(1.05, 1.40, v_side) + (streak - 0.50) * 1.6 * end - eat;
	float body = smoothstep(0.0, 0.42, m) * smoothstep(0.02, 0.26, nv + 0.10 * (1.0 - end));      // a wide ramp: gas thins out, it has no cut edge
	float heat = smoothstep(0.04, 0.95, m) * mix(1.0, 0.60, smoothstep(0.35, 1.0, burn)) * mix(1.0, 0.80, v_tip);
	heat *= mix(mix(0.82, 0.62, v_side), 1.0, smoothstep(0.34, 0.62, b * 0.6 + a * 0.4));       // folds in the gas: from the side the jet is not one pale sheet
	// colour script: maroon rim, red-orange skin, orange body, yellow in the core until most of the gas has burnt
	float core = smoothstep(0.55, 0.95, heat) * (1.0 - 0.75 * smoothstep(0.35, 0.95, v_u)) * (1.0 - smoothstep(0.50, 0.78, burn));
	vec3 col = vfx_blackbody(0.32 + 0.44 * smoothstep(0.0, 0.85, heat) + 0.22 * core);
	float smoke = smoothstep(0.45, 1.0, burn) * (1.0 - heat);
	col = mix(col, vec3(0.045, 0.030, 0.024) * expo, smoke * 0.8);
	float al = body * mix(0.93, 0.55, smoothstep(0.55, 1.0, burn));
	al *= smoothstep(0.7, 2.2, -VERTEX.z) * (1.0 - smoothstep(0.72, 1.0, burn));
	ALBEDO = col * bright * al;
	ALPHA = al;
}
