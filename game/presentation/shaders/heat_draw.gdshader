// Visible heat flowing along a curve between matter and hands: five wavering filaments and a stream of embers riding the
// same curve, in one premultiplied mesh animated entirely here. UV.x along (0 matter .. 1 hands), UV.y across,
// COLOR = (lane, phase, kind: 0 filament / 1 ember, size).
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"

uniform vec3 p0;           // at the matter
uniform vec3 p1;           // control
uniform vec3 p2;           // at the hands
uniform float radius = 0.2;     // of the matter: lanes leave its whole surface
uniform float flow = 0.0;       // signed: + toward the hands, - toward the matter
uniform float gain = 1.0;
uniform float fire = 0.0;       // 1: it is flame that is drawn, not heat: the lanes are broad, torn and lie one over the other, wide at the matter, thin at the hands
uniform float head = 1.0;       // ... how far the rope has come,
uniform float tail = 0.0;       // and where its last end is by now
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec2 v_uv;
varying vec4 v_c;
varying float v_u;

vec3 bez(float u) {
	float m = 1.0 - u;
	return p0 * m * m + p1 * 2.0 * m * u + p2 * u * u;
}

vec3 lane(float u, float ln, float ph) {
	vec3 t = normalize(p2 - p0 + vec3(1e-4));
	vec3 s = normalize(cross(t, vec3(0.13, 0.98, 0.07)));
	vec3 b = cross(s, t);
	float a = ln * 6.2831 + u * (2.2 + ln) - flow * 0.8;
	float spread = radius * (1.0 - smoothstep(0.0, 0.85, u)) + 0.035;
	spread *= 0.75 + 0.35 * sin(u * 9.0 + ph * 20.0 - flow * 3.0);
	spread = mix(spread, mix(0.12, 0.035, smoothstep(0.0, 1.0, u)) * (0.7 + 0.5 * sin(u * 7.0 + ph * 20.0 - flow * 6.0)), fire);
	return bez(u) + (s * cos(a) + b * sin(a)) * spread;
}

void vertex() {
	float ln = COLOR.r;
	float ph = COLOR.g;
	vec3 p;
	vec3 d;
	float w;
	if (COLOR.b < 0.5) {
		p = lane(UV.x, ln, ph);
		d = lane(min(UV.x + 0.03, 1.0), ln, ph) - lane(max(UV.x - 0.03, 0.0), ln, ph);
		w = mix(0.011 + 0.016 * COLOR.a, mix(0.185, 0.050, pow(UV.x, 0.7)) * (0.75 + 0.5 * COLOR.a), fire);
		v_u = UV.x;
	} else {
		float u = fract(ph + flow * (0.55 + 0.5 * ln));
		u = u * u * (1.6 - 0.6 * u);        // embers accelerate into the hands
		vec3 a = lane(u, fract(ph * 7.0), ph);
		vec3 b = lane(min(u + 0.03, 1.0), fract(ph * 7.0), ph);
		d = b - a;
		p = a + normalize(d + vec3(1e-5)) * (UV.x - 0.5) * (0.05 + 0.09 * u);
		w = 0.006 + 0.009 * COLOR.a;
		v_u = u;
	}
	vec3 vp = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec2 dv = (mat3(VIEW_MATRIX) * d).xy;
	dv = length(dv) > 1e-5 ? normalize(dv) : vec2(1.0, 0.0);
	vp.xy += vec2(-dv.y, dv.x) * (UV.y - 0.5) * 2.0 * max(w, -vp.z * 0.0016);
	v_uv = UV;
	v_c = COLOR;
	VERTEX = vp;
	POSITION = PROJECTION_MATRIX * vec4(vp, 1.0);
}

void fragment() {
	float c = 1.0 - abs(v_uv.y * 2.0 - 1.0);
	float ends = smoothstep(0.0, 0.10, v_u) * (1.0 - smoothstep(0.90, 1.0, v_u));
	float T;
	float a;
	if (fire > 0.5 && v_c.b < 0.5) {
		// flame that runs along the rope: its folds travel faster than it widens, its border is frayed and never a line
		float n = texture(noise_tex, vec2(v_u * 0.55 - flow * 0.62 + v_c.g * 3.0, v_uv.y * 0.16 + v_c.r)).r;
		float n2 = texture(noise_tex, vec2(v_u * 1.55 - flow * 1.35 + v_c.g * 5.0, v_uv.y * 0.34 + v_c.r * 2.0)).g;
		float there = smoothstep(0.0, 0.05, v_u) * smoothstep(0.0, 0.10, head - v_u + 0.05) * smoothstep(-0.02, 0.12, v_u - tail + 0.10 * step(tail, 0.0)) * (1.0 - smoothstep(0.93, 1.0, v_u));
		float heat = clamp(c * 1.15 - 0.30 + (n - 0.5) * 2.1 + (n2 - 0.5) * 1.5, 0.0, 1.0);
		a = smoothstep(0.12, 0.60, heat) * there * gain * mix(0.95, 0.62, v_u);
		ALBEDO = vfx_blackbody(0.42 + 0.50 * heat * heat) * a;
		ALPHA = a * 0.72;
	} else {
	if (v_c.b < 0.5) {
		float pulse = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(v_u * 16.0 - flow * 13.0 + v_c.g * 30.0), 3.0);
		a = c * c * pulse * ends * 0.75;
		T = 0.42 + 0.34 * pulse;
	} else {
		float l = 1.0 - abs(v_uv.x * 2.0 - 1.0);
		a = c * c * l * l * ends * 2.2;
		T = 0.52 + 0.24 * c * l;
	}
	a = clamp(a * gain, 0.0, 1.0);
	ALBEDO = vfx_blackbody(T + 0.10) * a;
	ALPHA = a * 0.85;
	}
}
