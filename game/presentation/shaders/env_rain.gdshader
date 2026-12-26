// Rain in the storm theme: a MultiMesh of thin streaks moved entirely in the vertex shader, wrapped inside a box around the camera.
// Pale, thin and out of reach of the lens, so it reads as weather and never as a projectile. Near streaks are few and clear, the far ones many
// and faint: together they give the air depth.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

uniform vec3 box = vec3(19.0, 7.5, 19.0);
uniform vec3 velocity = vec3(1.6, -10.5, -0.7);
uniform vec3 tint = vec3(0.62, 0.68, 0.74);
uniform float strength = 0.26;
uniform float stretch = 0.050;       // seconds of fall one streak shows

varying mediump float v_a;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 vel = velocity * (0.85 + 0.3 * c.w);
	vec3 p = c.xyz * box + vel * TIME;
	vec3 lo = vec3(cam.x - box.x * 0.5, 0.0, cam.z - box.z * 0.5) - INV_VIEW_MATRIX[2].xyz * vec3(1.0, 0.0, 1.0) * box * 0.36;
	p = lo + mod(p - lo, box);
	float d = distance(p, cam);
	vec3 dir = normalize(vel);
	vec3 across = normalize(cross(dir, p - cam)) * (0.0030 + 0.00070 * d);
	vec3 q = p + across * VERTEX.x + dir * VERTEX.y * length(vel) * stretch * 0.5;
	v_a = strength * smoothstep(1.4, 3.5, d) * mix(1.0, 0.45, smoothstep(4.0, 9.0, d)) * (1.0 - smoothstep(10.0, 15.0, d)) * (0.5 + 0.5 * c.w);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(q, 1.0);
}

void fragment() {
	mediump vec2 u = abs(UV * 2.0 - 1.0);
	ALBEDO = tint;
	ALPHA = v_a * (1.0 - u.x) * (1.0 - u.y * u.y);
}
