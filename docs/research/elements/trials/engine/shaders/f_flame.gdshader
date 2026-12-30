// Live fire on one card: colour from heat, premultiplied, soot covers. A second look into the same field, mirrored and shifted, gives the body depth.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D field : filter_linear, repeat_disable;
vec3 bb(float t) { return vec3(smoothstep(0.08, 0.50, t), smoothstep(0.24, 0.92, t) * 0.74, smoothstep(0.60, 1.30, t) * 0.40) * (0.35 + 1.05 * t); }
void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec4 a = texture(field, uv);
	vec4 b = texture(field, uv + vec2(-0.018, 0.014) - a.xy * 0.0016);
	float t = max(a.z, b.z * 0.9);
	vec3 c = bb(t) * smoothstep(0.14, 0.42, t);
	float cover = smoothstep(0.16, 0.46, t) * 0.94;
	float soot = clamp(a.w + b.w * 0.5, 0.0, 1.0) * 0.38 * (1.0 - cover);
	float rim = smoothstep(0.0, 0.03, UV.x) * smoothstep(1.0, 0.95, UV.x) * smoothstep(0.0, 0.06, UV.y);
	ALBEDO = (c * 1.15 + vec3(0.10, 0.075, 0.06) * soot) * rim;
	ALPHA = clamp(cover + soot, 0.0, 1.0) * rim;
}
