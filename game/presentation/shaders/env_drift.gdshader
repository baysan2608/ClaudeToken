// Dust motes and drifting leaves: a MultiMesh of small quads moved entirely in the vertex shader (no particle simulation).
// INSTANCE_CUSTOM = random phase; each quad wraps inside the box, so nothing is ever spawned.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "env_push.gdshaderinc"

uniform vec3 box = vec3(30.0, 5.0, 30.0);
uniform vec3 velocity = vec3(0.45, -0.05, -0.20);
uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.65, 0.5);
uniform float size = 0.02;
uniform float leaf : hint_range(0.0, 1.0) = 0.0;     // 0 soft round mote, 1 tumbling leaf
uniform float light = 1.0;

varying float v_a;
varying vec4 v_id;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	v_id = c;
	float t = TIME;
	vec3 p = c.xyz * box + velocity * t * (0.6 + 0.8 * c.w);
	p += vec3(sin(t * 0.7 + c.x * 40.0), sin(t * 0.9 + c.y * 50.0) * 0.6, cos(t * 0.6 + c.z * 45.0)) * mix(0.25, 0.7, leaf);
	p = mod(p, box);
	vec3 e = min(p, box - p);
	v_a = smoothstep(0.0, 0.8, min(e.x, min(e.y * 2.0, e.z)));
	p -= vec3(box.x * 0.5, -0.05, box.z * 0.5);
	vec3 drift;
	env_pushed(p, drift);
	p += drift * mix(vec3(0.7, 0.3, 0.7), vec3(1.5, 0.9, 1.5), leaf);
	vec3 q;
	float s = size * (0.6 + 0.8 * c.w);
	if (leaf > 0.5) {
		float a = t * (1.0 + 2.0 * c.y) + c.x * 30.0;
		vec3 ax = vec3(cos(a), sin(a * 0.7) * 0.6, sin(a));
		vec3 ay = normalize(cross(ax, vec3(sin(a * 0.5), 1.0, 0.3)));
		q = p + (normalize(ax) * VERTEX.x + ay * VERTEX.y * 0.55) * s;
	} else {
		q = p + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	}
	v_a *= smoothstep(1.2, 3.0, distance(p, INV_VIEW_MATRIX[3].xyz));      // nothing sails past right in front of the lens
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(q, 1.0);
}

void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float m = 1.0 - smoothstep(0.1, 1.0, length(u));
	float l = 1.0 - step(1.0, abs(u.y) / max(0.75 * (1.0 - u.x * u.x), 1e-3));
	ALBEDO = tint.rgb * light * (0.7 + 0.6 * v_id.w);
	ALPHA = tint.a * v_a * mix(m * m, l, leaf);
}
