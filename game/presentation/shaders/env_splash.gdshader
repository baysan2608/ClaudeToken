// Where rain hits the paving, for a fifth of a second at a time, each spot in its own rhythm: a ring running out in the film of water,
// (basis.x.x: how far apart its places lie; next to nothing under a joint that drips.) Or a short crown: a low wall of water that opens and throws off a handful of round droplets. One MultiMesh; a spot that is resting is folded away
// in the vertex shader. Rings belong to standing water: on merely wet stone they are faint. INSTANCE_CUSTOM = (phase, rhythm, size, 0 ring / 1 crown), origin = spot.
// With `clock` >= 0 the spots are born by Weather instead, on whatever moves: heads, shoulders, loose stones, the tops of cover (basis.x.x = birth, basis.y.y = size).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

uniform vec3 tint = vec3(0.70, 0.76, 0.82);
uniform float strength = 0.55;
uniform sampler2D tone_tex : hint_default_white, repeat_disable, filter_linear;      // alpha: where water stands (env_ground_core), read once a corner
uniform float map_half = 17.0;
uniform vec3 sun_dir = vec3(-0.8, 0.52, 0.32);
const float ALIVE = 0.24;            // s, a ring; a crown lasts half as long
uniform float clock = -1.0;
global uniform vec4 weather;

varying mediump float v_a;
varying mediump float v_k;
varying mediump float v_kind;
varying mediump float v_few;         // 1: on people and stones, seen from close by: a ring and three soft drops
varying mediump float v_turn;
varying mediump float v_tilt;        // how much of a circle on the floor is seen from here
varying mediump vec2 v_lit;          // from the ring towards the bright part of the sky

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float beat = 0.7 + 1.1 * c.y;                 // s between two drops on the same spot
	float t = TIME / beat + c.x;
	float turn = floor(t);
	float alive = c.w < 0.5 ? ALIVE : 0.13;
	float k = (t - turn) * beat / alive;
	if (clock >= 0.0) {
		k = (clock - MODEL_MATRIX[0].x) / alive;
		turn = floor(MODEL_MATRIX[0].x * 7.0);
	}
	vec3 p = MODEL_MATRIX[3].xyz;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float cam = distance(p, eye);
	bool rests = clock < 0.0 && fract(c.y * 7.7 + c.x) > mix(1.0, 0.72, smoothstep(6.0, 12.0, cam));       // thick where the lens is near
	if (k >= 1.0 || k < 0.0 || cam > 14.0 || rests) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		p.xz += (clock >= 0.0 ? 0.0 : 1.0) * (fract(sin(turn * vec2(12.99, 78.23) + c.xy * 43.0) * 437.58) - 0.5) * 0.8 * MODEL_MATRIX[0].x;       // never twice in the same place
		float big = clock >= 0.0 ? MODEL_MATRIX[1].y : (c.z > 0.72 ? 1.0 : 0.55);      // a heavy drop now and then, small ones otherwise
		vec3 q;
		if (c.w < 0.5) {
			q = p + vec3(VERTEX.x, 0.0, VERTEX.y) * mix(0.012, 0.085 * big + 0.02, sqrt(k)) + vec3(0.0, 0.006, 0.0);
		} else {
			vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), eye - p));
			q = p + (side * VERTEX.x + vec3(0.0, VERTEX.y + 0.62, 0.0)) * 0.098 * big;
		}
		v_a = strength * (clock >= 0.0 ? 0.45 : 1.0) * (0.75 + 0.25 * big) * smoothstep(1.5, 3.0, cam) * (1.0 - smoothstep(8.0, 14.0, cam));
		float deep = smoothstep(0.44, 0.58, textureLod(tone_tex, p.xz / (map_half * 2.0) + 0.5, 0.0).a + weather.w * 0.050);
		v_a *= c.w < 0.5 ? mix(0.22, 1.25, deep) : mix(0.8, 1.2, deep);
		v_lit = normalize(normalize(p.xz - eye.xz) + 0.7 * normalize(sun_dir.xz));
		v_k = k;
		v_kind = c.w;
		v_few = clock >= 0.0 ? 1.0 : 0.0;
		v_turn = c.x * 40.0 + turn * 2.4;
		v_tilt = clamp((eye.y - p.y) / cam, 0.12, 0.8);
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(q, 1.0);
	}
}

void fragment() {
	mediump vec2 u = UV * 2.0 - 1.0;
	mediump float a;
	if (v_kind < 0.5) {
		// a wave shows where it leans towards the light: bright on that side, gone on the other, broken up on the way round, thinner as it opens
		mediump float r = length(u);
		mediump float side = dot(u, v_lit) / max(r, 0.05);
		mediump float way = atan(u.y, u.x);
		a = (1.0 - smoothstep(0.0, mix(0.22, 0.10, v_k), abs(r - 0.78)));
		a *= smoothstep(-0.35, 0.95, side + 0.35 * sin(way * 3.0 + v_turn) + 0.2 * sin(way * 7.0 - v_turn * 2.0)) * (1.0 - v_k * v_k);
	} else {
		mediump vec2 q = vec2(u.x, -u.y + 0.62);      // origin at the foot, 1 = half the card
		mediump float r = mix(0.10, 0.52, sqrt(v_k));
		float px = fwidth(q.x);                       // a dot smaller than a pixel would turn into a scrawl: it is widened to two and pales as much
		mediump float wide = max(0.115 + 0.055 * v_few, 2.0 * px);
		mediump float pale = (0.115 + 0.055 * v_few) / wide;
		// the rim of the crown: an ellipse on the floor that rises a little and sinks back as it opens
		mediump float up = 0.26 * sin(min(v_k * 1.5, 1.0) * PI);
		mediump vec2 e = vec2(q.x, clamp(q.y, 0.0, up) - q.y) / vec2(1.0, v_tilt);
		a = (1.0 - smoothstep(0.0, max(mix(0.13, 0.22, v_few), 2.0 * px / v_tilt), abs(length(e) - r))) * (1.0 - smoothstep(0.35, 0.85, v_k)) * 0.62;
		int drops = v_few > 0.5 ? 3 : 5;
		for (int i = 0; i < drops; i++) {
			float g = float(i) * (v_few > 0.5 ? 2.0944 : 1.2566) + v_turn;
			mediump float own = 0.7 + 0.3 * sin(g * 3.7);
			mediump float far = r * (0.75 + 0.75 * v_k * own);
			mediump vec2 at = vec2(cos(g) * far, sin(g) * far * v_tilt + up + 2.6 * own * v_k * (0.92 - v_k));
			a = max(a, (1.0 - smoothstep(0.045 - 0.045 * v_few, wide, distance(q, at))) * pale * smoothstep(0.05, 0.2, v_k) * (1.0 - v_k * v_k));
		}
	}
	ALBEDO = tint;
	ALPHA = clamp(v_a * a * 1.5, 0.0, 1.0);
}
