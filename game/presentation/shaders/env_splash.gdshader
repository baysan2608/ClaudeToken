// Where rain hits the paving, for a fifth of a second at a time, each spot in its own rhythm: a small ring running out in the film of water,
// or three fine drops thrown up. One MultiMesh; a spot that is resting is folded away in the vertex shader.
// INSTANCE_CUSTOM = (phase, rhythm, size, 0 ring / 1 drops), origin = spot.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

uniform vec3 tint = vec3(0.74, 0.80, 0.86);
uniform float strength = 0.32;
const float ALIVE = 0.22;            // s

varying mediump float v_a;
varying mediump float v_k;
varying mediump float v_kind;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float beat = 0.7 + 1.1 * c.y;                 // s between two drops on the same spot
	float t = TIME / beat + c.x;
	float turn = floor(t);
	float k = (t - turn) * beat / ALIVE;
	vec3 p = MODEL_MATRIX[3].xyz;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float cam = distance(p, eye);
	if (k >= 1.0 || cam > 14.0) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		p.xz += (fract(sin(turn * vec2(12.99, 78.23) + c.xy * 43.0) * 437.58) - 0.5) * 0.8;       // never twice in the same place
		vec3 q;
		if (c.w < 0.5) {
			q = p + vec3(VERTEX.x, 0.0, VERTEX.y) * mix(0.015, 0.055 + 0.045 * c.z, sqrt(k)) + vec3(0.0, 0.006, 0.0);
		} else {
			vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), eye - p));
			q = p + side * VERTEX.x * (0.030 + 0.020 * c.z) + vec3(0.0, (VERTEX.y * 0.5 + 0.5) * (0.070 + 0.050 * c.z), 0.0);
		}
		v_a = strength * (1.0 - k * k) * smoothstep(1.5, 3.0, cam) * (1.0 - smoothstep(8.0, 14.0, cam));
		v_k = k;
		v_kind = c.w;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(q, 1.0);
	}
}

void fragment() {
	mediump vec2 u = UV * 2.0 - 1.0;
	mediump float a;
	if (v_kind < 0.5) {
		a = 1.0 - smoothstep(0.0, 0.22, abs(length(u) - 0.76));
	} else {
		mediump float y = 1.0 - UV.y;
		mediump float x = abs(u.x + 0.08) ;
		mediump float line = max(1.0 - smoothstep(0.0, 0.16, abs(x - y * 0.75)), 0.8 - smoothstep(0.0, 0.14, x));       // two leaning out, one straight up
		mediump float at = v_k * 0.75;
		a = line * smoothstep(at - 0.30, at, y) * (1.0 - smoothstep(at + 0.05, at + 0.30, y)) * 1.5;
	}
	ALBEDO = tint;
	ALPHA = clamp(v_a * a, 0.0, 1.0);
}
