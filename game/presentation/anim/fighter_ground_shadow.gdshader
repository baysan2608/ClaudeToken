shader_type spatial;
// Soft dark spot where a body keeps the light off the ground (see fighter_ground_shadow.gd). One quad per spot.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

const float NEARER = 0.03;      // m towards the lens it counts as: the ice one stands on lies half a finger over the ground of the rules, and writes depth

varying flat float strength;

void vertex() {
	strength = INSTANCE_CUSTOM.x;
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(v * (1.0 - NEARER / max(length(v), 0.5)), 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float k = clamp(1.0 - dot(p, p), 0.0, 1.0);
	ALBEDO = vec3(0.0);
	ALPHA = strength * k * k;
}
