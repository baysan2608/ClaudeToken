// Where rain hits the paving, for a fifth of a second at a time, each spot in its own rhythm: a ring running out in the film of water,
// or a short crown: a low wall of water that opens and throws off a handful of round droplets. One MultiMesh; a spot that is resting is folded away
// in the vertex shader. INSTANCE_CUSTOM = (phase, rhythm, size, 0 ring / 1 crown), origin = spot.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

uniform vec3 tint = vec3(0.70, 0.76, 0.82);
uniform float strength = 0.30;
const float ALIVE = 0.24;            // s

varying mediump float v_a;
varying mediump float v_k;
varying mediump float v_kind;
varying mediump float v_turn;
varying mediump float v_tilt;        // how much of a circle on the floor is seen from here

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
		float big = c.z > 0.72 ? 1.0 : 0.55;      // a heavy drop now and then, small ones otherwise
		vec3 q;
		if (c.w < 0.5) {
			q = p + vec3(VERTEX.x, 0.0, VERTEX.y) * mix(0.012, 0.085 * big + 0.02, sqrt(k)) + vec3(0.0, 0.006, 0.0);
		} else {
			vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), eye - p));
			q = p + (side * VERTEX.x + vec3(0.0, VERTEX.y + 0.62, 0.0)) * 0.062 * big;
		}
		v_a = strength * (0.75 + 0.25 * big) * smoothstep(1.5, 3.0, cam) * (1.0 - smoothstep(8.0, 14.0, cam));
		v_k = k;
		v_kind = c.w;
		v_turn = c.x * 40.0 + turn * 2.4;
		v_tilt = clamp((eye.y - p.y) / cam, 0.12, 0.8);
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(q, 1.0);
	}
}

void fragment() {
	mediump vec2 u = UV * 2.0 - 1.0;
	mediump float a;
	if (v_kind < 0.5) {
		a = (1.0 - smoothstep(0.0, 0.20, abs(length(u) - 0.78))) * (1.0 - v_k * v_k) * 0.8;
	} else {
		mediump vec2 q = vec2(u.x, -u.y + 0.62);      // origin at the foot, 1 = half the card
		mediump float r = mix(0.10, 0.52, sqrt(v_k));
		// the rim of the crown: an ellipse on the floor that rises a little and sinks back as it opens
		mediump float up = 0.26 * sin(min(v_k * 1.5, 1.0) * PI);
		mediump vec2 e = vec2(q.x, clamp(q.y, 0.0, up) - q.y) / vec2(1.0, v_tilt);
		a = (1.0 - smoothstep(0.0, 0.13, abs(length(e) - r))) * (1.0 - smoothstep(0.35, 0.85, v_k)) * 0.62;
		for (int i = 0; i < 5; i++) {
			float g = float(i) * 1.2566 + v_turn;
			mediump float own = 0.7 + 0.3 * sin(g * 3.7);
			mediump float far = r * (0.75 + 0.75 * v_k * own);
			mediump vec2 at = vec2(cos(g) * far, sin(g) * far * v_tilt + up + 2.6 * own * v_k * (0.92 - v_k));
			a = max(a, (1.0 - smoothstep(0.045, 0.115, distance(q, at))) * smoothstep(0.05, 0.2, v_k) * (1.0 - v_k * v_k));
		}
	}
	ALBEDO = tint;
	ALPHA = clamp(v_a * a * 1.5, 0.0, 1.0);
}
