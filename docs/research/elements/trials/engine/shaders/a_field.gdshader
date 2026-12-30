// Sample A: draws the summed splats (thickness, depth, speed) as one body of water. One quad, one layer.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
//VARIANT
#include "res://shaders/water_look.gdshaderinc"
uniform sampler2D field : filter_linear, repeat_disable;   // R thickness m, G depth*w, B speed*w, A w
uniform vec4 rect = vec4(-1.0, -1.0, 1.0, 1.0);            // part of the picture (clip space) the field covers
uniform vec2 px_m = vec2(256.0);                           // field pixels per metre at the water
uniform float edge = 0.012;                                // thinner than this: no water
varying vec2 v_uv;
void vertex() {
	v_uv = UV;
	vec2 c = mix(rect.xy, rect.zw, UV) * vec2(1.0, -1.0);          // clip space points down here, the rectangle was reckoned upwards
	POSITION = vec4(c, 0.5, 1.0);
}
void fragment() {
	vec4 f = texture(field, v_uv);
	if (f.r < edge) { discard; }
	vec2 t = 1.5 / vec2(textureSize(field, 0));
	float l = texture(field, v_uv - vec2(t.x, 0.0)).r;
	float r = texture(field, v_uv + vec2(t.x, 0.0)).r;
	float u = texture(field, v_uv - vec2(0.0, t.y)).r;
	float d = texture(field, v_uv + vec2(0.0, t.y)).r;
	// half the thickness bulges to the eye; near the rim a drop is round, so the slope runs to infinity there
	float hgt = max(f.r - edge, 0.0);
	vec2 g = vec2(r - l, d - u) / 3.0 * px_m * 0.5;
	g *= 1.0 + 0.030 / (hgt + 0.012);
	vec3 n = normalize(vec3(-g.x, g.y, 1.0));
	float z = f.g / f.a;
	vec3 p = vec3((SCREEN_UV * 2.0 - 1.0) * vec2(1.0, -1.0) / vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * z, -z);
	vec3 v = normalize(-p);
	float sp = f.b / f.a;
	float foam = smoothstep(3.5, 9.0, sp) * smoothstep(0.050, 0.014, f.r) * 0.75;
	ALBEDO = water_look(n, v, p, hgt * 0.9, foam, SCREEN_UV, VIEW_MATRIX, INV_VIEW_MATRIX);
	ALPHA = smoothstep(edge, edge * 1.35, f.r);
	vec4 c = PROJECTION_MATRIX * vec4(p + vec3(0.0, 0.0, hgt * 0.5), 1.0);
	DEPTH = c.z / c.w;
}
