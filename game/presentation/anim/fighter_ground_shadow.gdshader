shader_type spatial;
// Soft dark spot where a body keeps the light off the ground (see fighter_ground_shadow.gd). One quad per spot.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

varying flat float strength;

void vertex() {
	strength = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float k = clamp(1.0 - dot(p, p), 0.0, 1.0);
	ALBEDO = vec3(0.0);
	ALPHA = strength * k * k;
}
