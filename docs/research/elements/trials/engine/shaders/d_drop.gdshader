shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
void vertex() {
	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz; vec2 d = (mat3(VIEW_MATRIX) * INSTANCE_CUSTOM.xyz).xy; float s = length(d) + 1e-4; d /= s;
	float r = INSTANCE_CUSTOM.w; vec2 q = d * VERTEX.x * (r + s * 0.006) + vec2(-d.y, d.x) * VERTEX.y * r;
	VERTEX = c + vec3(q, 0.0) * 2.0; NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() { vec2 q = UV * 2.0 - 1.0; float r = dot(q, q); ALBEDO = mix(vec3(0.30, 0.36, 0.40), vec3(1.0, 0.97, 0.9), smoothstep(0.5, 0.0, length(q - vec2(0.3, -0.4)))); ALPHA = smoothstep(1.0, 0.55, r) * 0.8; }
